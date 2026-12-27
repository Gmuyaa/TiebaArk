import { common } from '@kit.AbilityKit';
import { authSession } from '../auth/AuthSession';
import { ThreadApi } from '../api/ThreadApi';
import { ReplySortType, ThreadDetail } from '../model/ThreadDetail';
import { AgreeObjType, TiebaDevice } from '../net/TiebaParams';
import { DeviceIdentity } from '../utils/DeviceIdentity';
import { AgreeActionVM, AgreeState, AgreeTarget } from './AgreeActionVM';

const MAX_CACHED_THREADS: number = 128;

class ThreadLikeEntry {
  state: AgreeState;
  target: AgreeTarget | undefined = undefined;
  preparing: boolean = false;
  desiredWhilePreparing: boolean | undefined = undefined;
  generation: number = 0;

  constructor(agreed: boolean, count: number) {
    this.state = new AgreeState(agreed, count);
  }

  isBusy(): boolean {
    return this.preparing || this.state.pending;
  }
}

/**
 * 跨页共享的帖子（主帖）点赞状态缓存。
 * 列表卡片（ThreadPreviewCard）与帖子详情页（ThreadDetailVM）读写同一份 AgreeState，
 * 保证“列表点赞 → 进帖子页”和“帖子页点赞 → 返回列表”状态实时一致；
 * 同时为列表卡片提供“点击即刻乐观切换 + 后台静默补齐主帖 pid/发请求 + 失败回滚 + 连点末态收敛”能力。
 */
@ObservedV2
export class ThreadLikeStore {
  private entries: Map<number, ThreadLikeEntry> = new Map();
  private api: ThreadApi = new ThreadApi();
  private actions: AgreeActionVM = new AgreeActionVM();
  private owner: string = '';
  /** 仅在新增条目或切换账号时递增，用于触发已挂载卡片对新条目的 V2 观察订阅。 */
  @Trace private version: number = 0;

  private ensureSession(): void {
    const currentOwner: string = authSession.sessionKey();
    if (this.owner !== currentOwner) {
      for (const entry of this.entries.values()) {
        entry.generation++;
        entry.preparing = false;
        entry.desiredWhilePreparing = undefined;
        entry.target = undefined;
      }
      this.entries.clear();
      this.owner = currentOwner;
      this.version++;
    }
  }

  private touch(tid: number, entry: ThreadLikeEntry): void {
    this.entries.delete(tid);
    this.entries.set(tid, entry);
  }

  private trim(protectedTid: number = 0): void {
    for (const pair of this.entries) {
      if (this.entries.size <= MAX_CACHED_THREADS) {
        break;
      }
      if (pair[0] !== protectedTid && !pair[1].isBusy()) {
        this.entries.delete(pair[0]);
      }
    }
  }

  /** 读取帖子当前点赞态（供列表卡片观察）。 */
  liked(tid: number): boolean {
    const _v: number = this.version;
    if (_v < 0 || tid <= 0) {
      return false;
    }
    if (this.owner !== authSession.sessionKey()) {
      return false;
    }
    const entry: ThreadLikeEntry | undefined = this.entries.get(tid);
    return entry !== undefined ? entry.state.liked() : false;
  }

  /** 读取帖子当前点赞数（供列表卡片观察，未缓存时回退到列表项计数）。 */
  displayCount(tid: number, fallback: number): number {
    const _v: number = this.version;
    if (_v < 0 || tid <= 0) {
      return fallback;
    }
    if (this.owner !== authSession.sessionKey()) {
      return fallback;
    }
    const entry: ThreadLikeEntry | undefined = this.entries.get(tid);
    return entry !== undefined ? entry.state.displayCount() : fallback;
  }

  /**
   * 获取或创建主帖共享 AgreeState（供 ThreadDetailVM 绑定到 mainPostId）。
   * 若列表卡片已有在途点赞请求，不覆盖其乐观 toggled 态，由在途请求/读回自然收敛。
   */
  getOrCreateState(tid: number, serverAgreed: boolean, serverCount: number,
    pid: number = 0, forumId: number = 0): AgreeState {
    this.ensureSession();
    let entry: ThreadLikeEntry | undefined = this.entries.get(tid);
    if (entry === undefined) {
      entry = new ThreadLikeEntry(serverAgreed, serverCount);
      this.entries.set(tid, entry);
      this.trim(tid);
      this.version++;
    } else {
      this.touch(tid, entry);
      if (!entry.isBusy()) {
        entry.state.isAgreed = serverAgreed;
        entry.state.count = serverCount;
        entry.state.toggled = false;
      }
    }
    if (pid > 0) {
      entry.target = {
        tid: tid,
        pid: pid,
        forumId: forumId,
        objType: AgreeObjType.THREAD,
        parentPid: 0,
        generation: entry.generation
      };
    }
    return entry.state;
  }

  /** 将服务端确认后的主帖点赞真值写回共享缓存。 */
  syncFromServer(tid: number, pid: number, forumId: number, agreed: boolean, count: number): void {
    if (tid <= 0) {
      return;
    }
    this.ensureSession();
    let entry: ThreadLikeEntry | undefined = this.entries.get(tid);
    if (entry === undefined) {
      entry = new ThreadLikeEntry(agreed, count);
      this.entries.set(tid, entry);
      this.trim(tid);
      this.version++;
    } else {
      this.touch(tid, entry);
      entry.state.isAgreed = agreed;
      entry.state.count = count;
      entry.state.toggled = false;
    }
    if (pid > 0) {
      entry.target = {
        tid: tid,
        pid: pid,
        forumId: forumId,
        objType: AgreeObjType.THREAD,
        parentPid: 0,
        generation: entry.generation
      };
    }
  }

  /**
   * 列表卡片点赞入口：点击立即乐观切换图标与数字，无转圈、无禁用态；
   * 若尚未获取主帖 pid，后台静默拉取详情补齐后再发点赞请求，连点自动收敛到末态，失败回滚。
   */
  async toggleCardLike(context: common.UIAbilityContext, tid: number, fallbackCount: number): Promise<string> {
    if (!Number.isSafeInteger(tid) || tid <= 0) {
      return '帖子身份无效，无法点赞';
    }
    if (!authSession.isLoggedIn()) {
      return '需要登录后才能点赞';
    }
    this.ensureSession();
    const owner: string = authSession.sessionKey();
    let entry: ThreadLikeEntry | undefined = this.entries.get(tid);
    if (entry === undefined) {
      entry = new ThreadLikeEntry(false, Math.max(0, fallbackCount));
      this.entries.set(tid, entry);
      this.trim(tid);
      this.version++;
    } else {
      this.touch(tid, entry);
    }

    // 已有目标身份：直接走与帖子页一致的 AgreeActionVM 乐观更新与末态收敛状态机
    if (entry.target !== undefined && !entry.preparing) {
      return this.runAgreeToggle(context, entry, owner);
    }

    // 尚无主帖 pid：先立刻乐观翻转 UI，再后台静默补齐目标身份
    entry.state.toggled = !entry.state.toggled;
    const desired: boolean = entry.state.liked();
    if (entry.preparing) {
      entry.desiredWhilePreparing = desired;
      return '';
    }

    const generation: number = ++entry.generation;
    entry.preparing = true;
    entry.desiredWhilePreparing = desired;

    let serverAgreed: boolean = false;
    let serverCount: number = Math.max(0, fallbackCount);
    try {
      const device: TiebaDevice = await DeviceIdentity.ensure(context);
      if (owner !== authSession.sessionKey() || generation !== entry.generation) {
        return '账号已变化，未继续点赞';
      }
      const response = await this.api.fetchThreadDetail(device, authSession.session(), tid, 1, 30, ReplySortType.ASC);
      if (owner !== authSession.sessionKey() || generation !== entry.generation) {
        return '账号已变化，未继续点赞';
      }
      if (!response.ok) {
        entry.state.toggled = false;
        return response.describeFailure();
      }
      const main = ThreadDetail.locateMainPost(response.data);
      if (main === undefined) {
        entry.state.toggled = false;
        return '暂未取得主帖，无法点赞';
      }
      serverAgreed = response.data.mainPostId === main.pid ? response.data.isAgreed : main.isAgreed;
      serverCount = response.data.mainPostId === main.pid ? response.data.agreeCount : main.agreeCount;
      entry.target = {
        tid: tid,
        pid: main.pid,
        forumId: response.data.forumId,
        objType: AgreeObjType.THREAD,
        parentPid: 0,
        generation: generation
      };
    } catch (_err) {
      if (generation === entry.generation) {
        entry.state.toggled = false;
      }
      return '点赞失败，请稍后重试';
    } finally {
      if (generation === entry.generation) {
        entry.preparing = false;
      }
    }

    const finalDesired: boolean = entry.desiredWhilePreparing ?? desired;
    entry.desiredWhilePreparing = undefined;
    entry.state.isAgreed = serverAgreed;
    entry.state.count = serverCount;
    entry.state.toggled = false;

    if (finalDesired === serverAgreed) {
      return '';
    }
    return this.runAgreeToggle(context, entry, owner);
  }

  private runAgreeToggle(context: common.UIAbilityContext, entry: ThreadLikeEntry, owner: string): Promise<string> {
    const target: AgreeTarget | undefined = entry.target;
    if (target === undefined) {
      return Promise.resolve('暂未取得主帖，无法点赞');
    }
    const generation: number = entry.generation;
    return this.actions.toggle(
      context,
      target,
      entry.state,
      (): boolean => generation === entry.generation && owner === authSession.sessionKey()
    );
  }
}

export const threadLikeStore: ThreadLikeStore = new ThreadLikeStore();
