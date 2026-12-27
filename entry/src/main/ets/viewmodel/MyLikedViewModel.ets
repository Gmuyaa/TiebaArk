import { common } from '@kit.AbilityKit';
import { MyLikedResult, UserApi } from '../api/UserApi';
import { authSession } from '../auth/AuthSession';
import { ListDataSource } from '../model/ListDataSource';
import {
  LIKED_ERROR_AUTH, LIKED_TAB_ALL, LIKED_TAB_REPLY, LIKED_TAB_THREAD, MyLikedReply, MyLikedThread
} from '../model/MyLikedThreads';
import { AgreeObjType } from '../net/TiebaParams';
import { AgreeActionVM, AgreeState, AgreeTarget } from './AgreeActionVM';
import { threadLikeStore } from './ThreadLikeStore';

export type MyLikedErrorType = 'none' | 'auth' | 'network';

function parsePositiveId(text: string): number {
  if (text.length === 0) {
    return 0;
  }
  const parsed: number = Number(text);
  return Number.isSafeInteger(parsed) && parsed > 0 ? parsed : 0;
}

/** 单个筛选 Tab 的独立状态切片（含数据、分页、错误态与独立 Scroller）。 */
@ObservedV2
export class MyLikedTabState {
  readonly tab: number;
  @Trace items: MyLikedThread[] = [];
  @Trace pn: number = 0;
  @Trace hasMore: boolean = false;
  @Trace isLoading: boolean = false;
  @Trace isLoadingMore: boolean = false;
  @Trace isRefreshing: boolean = false;
  @Trace errorType: MyLikedErrorType = 'none';
  @Trace errorMessage: string = '';
  loaded: boolean = false;
  readonly scroller: Scroller = new Scroller();
  readonly dataSource: ListDataSource<MyLikedThread> = new ListDataSource<MyLikedThread>();
  requestSeq: number = 0;

  constructor(tab: number) {
    this.tab = tab;
  }

  syncDataSource(): void {
    this.dataSource.sync(this.items, (item: MyLikedThread): string => item.key);
  }

  reset(): void {
    this.requestSeq++;
    this.items = [];
    this.syncDataSource();
    this.pn = 0;
    this.hasMore = false;
    this.isLoading = false;
    this.isLoadingMore = false;
    this.isRefreshing = false;
    this.errorType = 'none';
    this.errorMessage = '';
    this.loaded = false;
  }
}

/**
 * 「我的点赞」页面 ViewModel：
 * - 维护 0(全部) / 1(主贴) / 2(回贴) 三套独立状态池；
 * - 主贴点赞接入 ThreadLikeStore 跨页同步；
 * - 回贴点赞接入 AgreeActionVM(AgreeObjType.POST) 独立乐观切换；
 * - 取消点赞仅切换高亮态与计数，不立即从列表删除条目。
 */
@ObservedV2
export class MyLikedViewModel {
  @Trace activeTab: number = LIKED_TAB_ALL;
  readonly tabs: MyLikedTabState[] = [
    new MyLikedTabState(LIKED_TAB_ALL),
    new MyLikedTabState(LIKED_TAB_THREAD),
    new MyLikedTabState(LIKED_TAB_REPLY)
  ];

  private api: UserApi = new UserApi();
  private agreeActions: AgreeActionVM = new AgreeActionVM();
  private replyStates: Map<string, AgreeState> = new Map();
  @Trace private replyStateVersion: number = 0;
  private owner: string = authSession.sessionKey();
  private generation: number = 0;

  tabState(tab: number): MyLikedTabState {
    if (tab >= 0 && tab < this.tabs.length) {
      return this.tabs[tab];
    }
    return this.tabs[LIKED_TAB_ALL];
  }

  currentState(): MyLikedTabState {
    return this.tabState(this.activeTab);
  }

  private ensureSession(): void {
    const currentOwner: string = authSession.sessionKey();
    if (this.owner !== currentOwner) {
      this.owner = currentOwner;
      this.generation++;
      this.replyStates.clear();
      this.replyStateVersion++;
      for (let i = 0; i < this.tabs.length; i++) {
        this.tabs[i].reset();
      }
    }
  }

  /** 切换 Tab：首次切入自动触发首屏加载；点击已选中 Tab 由页面平滑滚回顶部。 */
  selectTab(tab: number): void {
    if (tab < LIKED_TAB_ALL || tab > LIKED_TAB_REPLY) {
      return;
    }
    this.ensureSession();
    this.activeTab = tab;
    void this.ensureTabLoaded(tab);
  }

  async ensureTabLoaded(tab: number = this.activeTab): Promise<void> {
    this.ensureSession();
    const state: MyLikedTabState = this.tabState(tab);
    if (state.loaded || state.isLoading || state.isRefreshing) {
      return;
    }
    await this.fetchFirstPage(tab, false);
  }

  async refreshTab(tab: number = this.activeTab): Promise<void> {
    this.ensureSession();
    await this.fetchFirstPage(tab, true);
  }

  async retryTab(tab: number = this.activeTab): Promise<void> {
    this.ensureSession();
    await this.fetchFirstPage(tab, false);
  }

  private async fetchFirstPage(tab: number, isPullRefresh: boolean): Promise<void> {
    const state: MyLikedTabState = this.tabState(tab);
    const seq: number = ++state.requestSeq;
    const owner: string = this.owner;

    state.errorType = 'none';
    state.errorMessage = '';
    if (isPullRefresh) {
      state.isRefreshing = true;
    } else if (state.items.length === 0) {
      state.isLoading = true;
    }

    try {
      const result: MyLikedResult = await this.api.fetchMyLikedThreads(authSession.session(), tab, 1);
      if (seq !== state.requestSeq || owner !== authSession.sessionKey()) {
        return;
      }
      if (!result.ok) {
        state.errorType = result.errorCode === LIKED_ERROR_AUTH ? 'auth' : 'network';
        state.errorMessage = result.describeFailure();
        return;
      }
      const visible: MyLikedThread[] = this.filterAndSyncItems(result.items);
      state.items = visible;
      state.syncDataSource();
      state.pn = 1;
      state.hasMore = result.hasMore;
      state.loaded = true;
    } catch (_err) {
      if (seq !== state.requestSeq || owner !== authSession.sessionKey()) {
        return;
      }
      state.errorType = 'network';
      state.errorMessage = '网络异常，请稍后重试';
    } finally {
      if (seq === state.requestSeq) {
        state.isLoading = false;
        state.isRefreshing = false;
      }
    }
  }

  async loadMoreTab(tab: number = this.activeTab): Promise<void> {
    this.ensureSession();
    const state: MyLikedTabState = this.tabState(tab);
    if (state.isLoading || state.isRefreshing || state.isLoadingMore || !state.hasMore) {
      return;
    }
    const nextPn: number = state.pn + 1;
    const seq: number = state.requestSeq;
    const owner: string = this.owner;
    state.isLoadingMore = true;

    try {
      const result: MyLikedResult = await this.api.fetchMyLikedThreads(authSession.session(), tab, nextPn);
      if (seq !== state.requestSeq || owner !== authSession.sessionKey()) {
        return;
      }
      if (!result.ok) {
        if (result.errorCode === LIKED_ERROR_AUTH) {
          state.errorType = 'auth';
          state.errorMessage = result.describeFailure();
        }
        return;
      }
      const incoming: MyLikedThread[] = this.filterAndSyncItems(result.items);
      const seen: Set<string> = new Set<string>();
      for (let i = 0; i < state.items.length; i++) {
        seen.add(state.items[i].key);
      }
      for (let i = 0; i < incoming.length; i++) {
        const entry: MyLikedThread = incoming[i];
        if (!seen.has(entry.key)) {
          seen.add(entry.key);
          state.items.push(entry);
        }
      }
      state.syncDataSource();
      state.pn = nextPn;
      state.hasMore = result.hasMore;
    } catch (_err) {
      // 触底加载静默失败，保留已有列表并允许再次触底重试
    } finally {
      if (seq === state.requestSeq) {
        state.isLoadingMore = false;
      }
    }
  }

  /** 过滤广告项（不干扰原始 hasMore）并同步主贴/回贴初始点赞态。 */
  private filterAndSyncItems(rawItems: MyLikedThread[]): MyLikedThread[] {
    const visible: MyLikedThread[] = [];
    for (let i = 0; i < rawItems.length; i++) {
      const item: MyLikedThread = rawItems[i];
      if (item.isAd) {
        continue;
      }
      visible.push(item);
      const tidNum: number = parsePositiveId(item.tid);
      if (tidNum > 0) {
        const pidNum: number = parsePositiveId(item.firstPostId);
        const fidNum: number = parsePositiveId(item.fid);
        threadLikeStore.syncFromServer(tidNum, pidNum, fidNum, item.hasAgree, item.agreeCount);
      }
      if (item.topAgree !== null) {
        this.syncReplyState(item.key, item.topAgree);
      }
    }
    return visible;
  }

  private syncReplyState(key: string, reply: MyLikedReply): void {
    const existing: AgreeState | undefined = this.replyStates.get(key);
    if (existing === undefined) {
      this.replyStates.set(key, new AgreeState(reply.hasAgree, reply.agreeCount));
      this.replyStateVersion++;
    } else if (!existing.pending) {
      existing.isAgreed = reply.hasAgree;
      existing.count = reply.agreeCount;
      existing.toggled = false;
    }
  }

  /** 主贴当前点赞态（优先读取跨页共享 ThreadLikeStore）。 */
  isThreadLiked(item: MyLikedThread): boolean {
    const tidNum: number = parsePositiveId(item.tid);
    if (tidNum > 0) {
      return threadLikeStore.liked(tidNum);
    }
    return item.hasAgree;
  }

  /** 主贴当前点赞数（优先读取跨页共享 ThreadLikeStore）。 */
  threadAgreeCount(item: MyLikedThread): number {
    const tidNum: number = parsePositiveId(item.tid);
    if (tidNum > 0) {
      return threadLikeStore.displayCount(tidNum, item.agreeCount);
    }
    return item.agreeCount;
  }

  /** 主贴乐观点赞切换：取消点赞不移除卡片。 */
  async toggleThreadLike(context: common.UIAbilityContext, item: MyLikedThread): Promise<string> {
    const tidNum: number = parsePositiveId(item.tid);
    if (tidNum <= 0) {
      return '帖子身份无效，无法点赞';
    }
    return threadLikeStore.toggleCardLike(context, tidNum, item.agreeCount);
  }

  /** 回贴当前点赞态（与主贴点赞态完全独立）。 */
  isReplyLiked(item: MyLikedThread): boolean {
    const _v: number = this.replyStateVersion;
    if (_v < 0 || item.topAgree === null) {
      return false;
    }
    const state: AgreeState | undefined = this.replyStates.get(item.key);
    return state !== undefined ? state.liked() : item.topAgree.hasAgree;
  }

  /** 回贴当前点赞数（与主贴点赞数完全独立）。 */
  replyAgreeCount(item: MyLikedThread): number {
    const _v: number = this.replyStateVersion;
    if (_v < 0 || item.topAgree === null) {
      return 0;
    }
    const state: AgreeState | undefined = this.replyStates.get(item.key);
    return state !== undefined ? state.displayCount() : item.topAgree.agreeCount;
  }

  /** 回贴乐观点赞切换（走 AgreeActionVM + AgreeObjType.POST）：取消点赞不移除卡片。 */
  async toggleReplyLike(context: common.UIAbilityContext, item: MyLikedThread): Promise<string> {
    const reply: MyLikedReply | null = item.topAgree;
    if (reply === null) {
      return '';
    }
    const tidNum: number = parsePositiveId(item.tid);
    const pidNum: number = parsePositiveId(reply.id);
    const fidNum: number = parsePositiveId(item.fid);
    if (tidNum <= 0 || pidNum <= 0) {
      return '回复身份无效，无法点赞';
    }
    this.ensureSession();
    let state: AgreeState | undefined = this.replyStates.get(item.key);
    if (state === undefined) {
      state = new AgreeState(reply.hasAgree, reply.agreeCount);
      this.replyStates.set(item.key, state);
      this.replyStateVersion++;
    }
    const target: AgreeTarget = {
      tid: tidNum,
      pid: pidNum,
      forumId: fidNum,
      objType: AgreeObjType.POST,
      parentPid: 0,
      generation: this.generation
    };
    const gen: number = this.generation;
    return this.agreeActions.toggle(context, target, state, (): boolean => gen === this.generation);
  }
}
