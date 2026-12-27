import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { SubPostResponse, ThreadDetailResponse } from '../api/ApiResponses';
import { ForumApi } from '../api/ForumApi';
import { MessageApi, NotifyResponse } from '../api/MessageApi';
import { ThreadApi } from '../api/ThreadApi';
import { authSession } from '../auth/AuthSession';
import { NotifyAuthor, NotifyCursor, NotifyItem, NotifyKind } from '../model/Notify';
import { notifyActionPreview } from '../model/NotifyUnread';
import {
  forgetCachedForumAvatar, getForumAvatar, getForumAvatarId, putForumAvatar
} from '../model/ForumAvatarStore';
import {
  ContentKind, ContentPiece, PostItem, ReplySortType, SubPostItem, SubPostPage, ThreadDetail
} from '../model/ThreadDetail';
import { AgreeObjType, TiebaDevice, TiebaSession } from '../net/TiebaParams';
import { DeviceIdentity } from '../utils/DeviceIdentity';
import {
  evictLocalForumAvatar, lookupLocalForumAvatar, warmLocalForumAvatar, warmLocalForumAvatarIndex
} from '../utils/ForumAvatarDiskCache';
import { backfillForumAvatars, ForumAvatarBackfillPlan, ForumAvatarNeed } from '../utils/ForumAvatarBackfill';
import { AgreeActionVM, AgreeState, AgreeTarget } from './AgreeActionVM';
import { notifyUnreadVM } from './NotifyUnreadVM';
import { sessionWithPortrait } from './SessionOwner';
import { threadLikeStore } from './ThreadLikeStore';

class NotifyContextSnapshot {
  targetIsThread: boolean = false;
  targetIsSubPost: boolean = false;
  targetPid: number = 0;
  targetParentPid: number = 0;
  targetAuthorId: number = 0;
  targetAuthorName: string = '';
  targetAuthorPortrait: string = '';
  targetAuthorAvatar: string = '';
  targetAgreeCount: number = -1;
  targetHasAgree: boolean = false;
  forumId: number = 0;
  forumName: string = '';
  forumAvatar: string = '';
}

function summarizePieces(pieces: ContentPiece[]): string {
  let out: string = '';
  for (let i: number = 0; i < pieces.length && out.length < 160; i++) {
    const piece: ContentPiece = pieces[i];
    if (piece.kind === ContentKind.TEXT || piece.kind === ContentKind.REPLY_TARGET ||
      piece.kind === ContentKind.LINK || piece.kind === ContentKind.TOPIC) {
      out += piece.text;
    } else if (piece.kind === ContentKind.EMOJI && piece.emojiName.length > 0) {
      out += piece.emojiName.startsWith('#(')
        ? piece.emojiName
        : (piece.emojiName.startsWith('(') ? `#${piece.emojiName}` : `#(${piece.emojiName})`);
    }
  }
  return out.replace(/\s+/g, ' ').trim();
}

function normalizeMatchText(text: string): string {
  return text.replace(/^回复\s*[^：:\r\n]{1,64}[：:]\s*/, '').replace(/\s+/g, '').trim();
}

function copyAuthorFromUser(uid: number, displayName: string, portrait: string, avatar: string): NotifyAuthor {
  const author: NotifyAuthor = new NotifyAuthor();
  author.userId = uid;
  author.userIdText = uid > 0 ? String(uid) : '';
  author.nameShow = displayName;
  author.portrait = portrait;
  author.avatar = avatar;
  return author;
}

@ObservedV2
export class NotifyVM {
  /** 通知种类（构造后由页面设置一次；运行中不切换 —— 切种类就换一个新的 VM 实例） */
  readonly kind: NotifyKind;
  @Trace items: NotifyItem[] = [];
  @Trace loading: boolean = false;
  @Trace loadingMore: boolean = false;
  @Trace loadedOnce: boolean = false;
  @Trace error: string = '';
  /** 翻页失败的一次性提示（不打断已有列表） */
  @Trace loadMoreError: string = '';
  @Trace hasMore: boolean = false;
  @Trace private agreeStateVersion: number = 0;
  /** reply：当前页码；agree：游标。两者合并在一个游标对象里 */
  private cursor: NotifyCursor = new NotifyCursor();
  /** 异步代次：刷新/翻页期间又触发新的加载时，旧结果一律丢弃 */
  private epoch: number = 0;
  private messageApi: MessageApi = new MessageApi();
  private threadApi: ThreadApi = new ThreadApi();
  private forumApi: ForumApi = new ForumApi();
  private account: string = '';
  private disposed: boolean = false;
  private retrying: Set<string> = new Set<string>();
  private agreeActions: AgreeActionVM = new AgreeActionVM();
  private agreeStates: Map<string, AgreeState> = new Map();
  private static readonly MAX_AVATAR_FETCH: number = 20;
  private static readonly MAX_CONTEXT_FETCH: number = 20;
  private static contextCache: Map<string, NotifyContextSnapshot> = new Map();

  constructor(kind: NotifyKind) {
    this.kind = kind;
  }

  hasItems(): boolean {
    return this.items.length > 0;
  }

  isTargetLiked(item: NotifyItem): boolean {
    const _v: number = this.agreeStateVersion;
    if (_v < 0) { return false; }
    if (item.targetIsThread && item.threadId > 0) {
      return threadLikeStore.liked(item.threadId);
    }
    const state: AgreeState | undefined = this.agreeStates.get(item.key());
    return state !== undefined ? state.liked() : item.targetHasAgree;
  }

  targetAgreeCount(item: NotifyItem): number {
    const _v: number = this.agreeStateVersion;
    if (_v < 0) { return -1; }
    if (item.targetIsThread && item.threadId > 0) {
      if (item.targetAgreeCount < 0 && !item.contextLoaded) {
        return -1;
      }
      return threadLikeStore.displayCount(item.threadId, Math.max(0, item.targetAgreeCount));
    }
    const state: AgreeState | undefined = this.agreeStates.get(item.key());
    if (state !== undefined) {
      return state.displayCount();
    }
    return item.targetAgreeCount;
  }

  async toggleTargetLike(context: common.UIAbilityContext, item: NotifyItem): Promise<string> {
    if (item.deleted) {
      return item.kind === 'reply' ? '原帖已删除' : '原内容已删除';
    }
    if (item.threadId <= 0) {
      return '帖子标识无效，无法点赞';
    }
    if (item.targetIsThread) {
      return threadLikeStore.toggleCardLike(context, item.threadId, Math.max(0, item.targetAgreeCount));
    }
    if (item.targetPid <= 0 || (item.targetIsSubPost && item.targetParentPid <= 0)) {
      return '内容信息加载中，请稍后再试';
    }
    const stateKey: string = item.key();
    let state: AgreeState | undefined = this.agreeStates.get(stateKey);
    if (state === undefined) {
      state = new AgreeState(item.targetHasAgree, Math.max(0, item.targetAgreeCount));
      this.agreeStates.set(stateKey, state);
      this.agreeStateVersion++;
    }
    const gen: number = this.epoch;
    const owner: string = this.account;
    const target: AgreeTarget = {
      tid: item.threadId,
      pid: item.targetPid,
      forumId: item.forumId,
      objType: item.targetIsSubPost ? AgreeObjType.SUB_POST : AgreeObjType.POST,
      parentPid: item.targetIsSubPost ? item.targetParentPid : 0,
      generation: gen
    };
    return this.agreeActions.toggle(context, target, state,
      (): boolean => !this.disposed && gen === this.epoch && owner === sessionWithPortrait());
  }

  /** 首次加载 / 下拉刷新：清空重来，页码/游标复位 */
  async refresh(context: common.UIAbilityContext): Promise<void> {
    if (this.disposed || (this.loading && this.account === sessionWithPortrait())) { return; }
    const changed: boolean = this.account !== sessionWithPortrait();
    this.account = sessionWithPortrait();
    const mine: number = ++this.epoch;
    this.loading = true;
    this.loadingMore = false;
    this.error = '';
    this.loadMoreError = '';
    if (changed) {
      this.items = [];
      this.hasMore = false;
      this.loadedOnce = false;
      this.cursor = new NotifyCursor();
      this.agreeStates.clear();
      this.agreeStateVersion++;
    }
    if (this.account.length === 0) { this.loading = false; this.error = '登录后才能读取通知'; return; }
    try {
      await this.fetch(context, mine, true, new NotifyCursor());
    } finally {
      this.finish(mine);
    }
  }

  /** 触底加载下一页（reply 推进页码 / agree 推进游标） */
  async loadMore(context: common.UIAbilityContext): Promise<void> {
    if (this.disposed) { return; }
    if (this.account !== sessionWithPortrait()) { await this.refresh(context); return; }
    if (this.loading || this.loadingMore || !this.hasMore) { return; }
    const mine: number = ++this.epoch;
    this.loadingMore = true;
    this.loadMoreError = '';
    try {
      // 候选游标与已确认游标分离，只有当前代次成功时才提交。
      const request: NotifyCursor = new NotifyCursor();
      request.page = this.cursor.page + (this.kind !== 'agree' ? 1 : 0);
      request.agreeId = this.cursor.agreeId;
      await this.fetch(context, mine, false, request);
    } finally {
      this.finish(mine);
    }
  }

  private async fetch(context: common.UIAbilityContext, mine: number, replace: boolean,
    request: NotifyCursor): Promise<boolean> {
    const previewAccount: string = authSession.isLoggedIn() ? authSession.sessionKey() : '';
    const session = authSession.session();
    const uid: number = authSession.snapshot.uid;
    try {
      const device = await DeviceIdentity.ensure(context);
      if (!this.current(mine)) { return false; }
      const response: NotifyResponse = await this.messageApi.fetchNotifyFeed(
        device, session, this.kind, request.page, request.agreeId, uid);
      if (!this.current(mine)) { return false; }
      if (!response.ok) {
        if (replace) {
          this.error = response.describeFailure();
        } else {
          this.loadMoreError = response.describeFailure();
        }
        return false;
      }
      if (this.kind === 'at' && response.page > 0 && response.page !== request.page) {
        if (replace) { this.error = '返回页码不一致，请重试'; } else { this.loadMoreError = '返回页码不一致，请重试'; }
        return false;
      }
      if (replace) {
        const seen: Set<string> = new Set<string>();
        const nextItems: NotifyItem[] = response.items.filter((item: NotifyItem): boolean => {
          const key: string = this.keyOf(item);
          if (seen.has(key)) { return false; }
          seen.add(key); return true;
        });
        this.hydrateFromCaches(context, nextItems);
        this.items = nextItems;
        notifyUnreadVM.acceptPreview(this.kind,
          notifyActionPreview(this.items.length > 0 ? this.items[0] : undefined), previewAccount);
      } else {
        // 三类通知统一使用模型的精确记录键，点赞优先使用 AgreeList.id。
        const seen: Set<string> = new Set<string>();
        for (const item of this.items) { seen.add(this.keyOf(item)); }
        const appended: NotifyItem[] = [];
        for (const item of response.items) {
          const key: string = this.keyOf(item);
          if (!seen.has(key)) { seen.add(key); appended.push(item); }
        }
        if (appended.length === 0) {
          // 服务端给了重复内容：按"没有更多"处理，避免死循环续页
          this.hasMore = false;
          return false;
        }
        this.hydrateFromCaches(context, appended);
        this.items = this.items.concat(appended);
      }
      this.cursor = request;
      if (this.kind !== 'agree') {
        this.hasMore = response.hasMore && response.items.length > 0;
      } else {
        this.hasMore = response.agreeHasMore && response.items.length > 0 &&
          response.nextAgreeId > 0 && response.nextAgreeId !== request.agreeId;
        this.cursor.agreeId = response.nextAgreeId;
      }
      this.loadedOnce = true;
      void this.resolveAvatars(context, mine);
      if (this.kind === 'reply' || this.kind === 'agree') {
        void this.enrichTargetContexts(context, mine);
      }
      return response.items.length > 0;
    } catch (err) {
      if (this.current(mine)) {
        if (replace) { this.error = '加载失败，请重试'; } else { this.loadMoreError = '加载更多失败'; }
      }
      return false;
    }
  }

  private syncAgreeState(stateKey: string, liked: boolean, count: number): void {
    const existing: AgreeState | undefined = this.agreeStates.get(stateKey);
    const safeCount: number = Math.max(0, count);
    if (existing === undefined) {
      this.agreeStates.set(stateKey, new AgreeState(liked, safeCount));
      this.agreeStateVersion++;
    } else if (!existing.pending) {
      existing.isAgreed = liked;
      existing.count = safeCount;
      existing.toggled = false;
      this.agreeStateVersion++;
    }
  }

  private hydrateFromCaches(context: common.UIAbilityContext, rows: NotifyItem[]): void {
    warmLocalForumAvatarIndex(context);
    for (const item of rows) {
      if (item.forumName.length > 0 && item.forumAvatar.length === 0) {
        const known: string = getForumAvatar(item.forumName);
        if (known.length > 0) {
          item.forumAvatar = known;
        } else {
          const local: string = lookupLocalForumAvatar(context, item.forumName);
          if (local.length > 0) {
            item.forumAvatar = local;
          }
        }
      }
      const snap: NotifyContextSnapshot | undefined = NotifyVM.contextCache.get(`${this.account}:${item.key()}`);
      if (snap !== undefined) {
        this.applyContextSnapshot(item, snap);
      } else if (item.targetIsThread && item.threadId > 0 && item.targetAgreeCount >= 0) {
        threadLikeStore.syncFromServer(item.threadId, item.targetPid, item.forumId, item.targetHasAgree, item.targetAgreeCount);
      }
    }
  }

  private applyContextSnapshot(item: NotifyItem, snap: NotifyContextSnapshot): void {
    item.targetIsThread = snap.targetIsThread;
    item.targetIsSubPost = snap.targetIsSubPost;
    if (snap.targetPid > 0) { item.targetPid = snap.targetPid; }
    if (snap.targetParentPid > 0) { item.targetParentPid = snap.targetParentPid; }
    if (snap.targetAuthorName.length > 0 || snap.targetAuthorAvatar.length > 0) {
      item.targetAuthor = copyAuthorFromUser(
        snap.targetAuthorId, snap.targetAuthorName, snap.targetAuthorPortrait, snap.targetAuthorAvatar
      );
    }
    if (snap.targetAgreeCount >= 0) {
      item.targetAgreeCount = snap.targetAgreeCount;
      item.targetHasAgree = snap.targetHasAgree;
    }
    if (snap.forumId > 0 && item.forumId <= 0) { item.forumId = snap.forumId; }
    if (snap.forumName.length > 0 && item.forumName.length === 0) { item.forumName = snap.forumName; }
    if (snap.forumAvatar.length > 0 && item.forumAvatar.length === 0) { item.forumAvatar = snap.forumAvatar; }
    item.contextLoaded = true;
    if (item.targetIsThread && item.threadId > 0 && item.targetAgreeCount >= 0) {
      threadLikeStore.syncFromServer(item.threadId, item.targetPid, item.forumId, item.targetHasAgree, item.targetAgreeCount);
    } else if (!item.targetIsThread && item.targetAgreeCount >= 0) {
      this.syncAgreeState(item.key(), item.targetHasAgree, item.targetAgreeCount);
    }
  }

  /**
   * 后台补齐「收到的赞 / 回复我的」灰色当前层级对象的作者头像、昵称与实时点赞数：
   * - 主帖走 `fetchThreadDetail`（同帖并发去重）；
   * - 楼层优先在 `fetchThreadDetail(targetPid)` 中匹配，未命中（或楼中楼回复）再走 `fetchSubPostsBySpid`。
   */
  private async enrichTargetContexts(context: common.UIAbilityContext, mine: number): Promise<void> {
    const targets: NotifyItem[] = [];
    for (const item of this.items) {
      if (item.contextLoaded || item.deleted || item.threadId <= 0) { continue; }
      targets.push(item);
      if (targets.length >= NotifyVM.MAX_CONTEXT_FETCH) { break; }
    }
    if (targets.length === 0) { return; }
    try {
      const device = await DeviceIdentity.ensure(context);
      if (!this.current(mine)) { return; }
      const session = authSession.session();
      const detailMemo: Map<string, Promise<ThreadDetail | undefined>> = new Map();
      const loadDetail = (tid: number, targetPid: number): Promise<ThreadDetail | undefined> => {
        const memoKey: string = `${tid}:${targetPid}`;
        const existing: Promise<ThreadDetail | undefined> | undefined = detailMemo.get(memoKey);
        if (existing !== undefined) { return existing; }
        const pending: Promise<ThreadDetail | undefined> = this.threadApi
          .fetchThreadDetail(device, session, tid, 1, 15, ReplySortType.ASC, targetPid > 0 ? targetPid : undefined)
          .then((res: ThreadDetailResponse): ThreadDetail | undefined => res.ok ? res.data : undefined)
          .catch((): ThreadDetail | undefined => undefined);
        detailMemo.set(memoKey, pending);
        return pending;
      };

      const recordForum = (fid: number, name: string, avatar: string): void => {
        if (name.length > 0 && avatar.length > 0) {
          putForumAvatar(name, avatar, fid);
          warmLocalForumAvatar(context, name, avatar);
        }
      };

      let cursor: number = 0;
      const worker = async (): Promise<void> => {
        while (cursor < targets.length) {
          if (!this.current(mine)) { return; }
          const item: NotifyItem = targets[cursor++];
          try {
            const snap: NotifyContextSnapshot | undefined = await this.resolveSingleContext(
              item, device, session, loadDetail, mine);
            if (!this.current(mine) || snap === undefined) { continue; }
            recordForum(snap.forumId > 0 ? snap.forumId : item.forumId, snap.forumName || item.forumName, snap.forumAvatar);
            NotifyVM.contextCache.set(`${this.account}:${item.key()}`, snap);
            this.applyContextSnapshot(item, snap);
            if (snap.forumAvatar.length > 0 && (snap.forumName.length > 0 || item.forumName.length > 0)) {
              const targetForum: string = snap.forumName || item.forumName;
              for (const sibling of this.items) {
                if (sibling.forumName === targetForum && sibling.forumAvatar.length === 0) {
                  sibling.forumAvatar = snap.forumAvatar;
                }
              }
            }
            this.refreshItems();
          } catch {
            // 单条上下文补齐失败不影响基础展示
          }
        }
      };

      const workers: Promise<void>[] = [];
      const poolSize: number = Math.min(3, targets.length);
      for (let i: number = 0; i < poolSize; i++) {
        workers.push(worker());
      }
      await Promise.all(workers);
    } catch {
      // 设备指纹/会话失败时保留基础列表展示
    }
  }

  private async resolveSingleContext(
    item: NotifyItem,
    device: TiebaDevice,
    session: TiebaSession,
    loadDetail: (tid: number, targetPid: number) => Promise<ThreadDetail | undefined>,
    mine: number
  ): Promise<NotifyContextSnapshot | undefined> {
    const snap: NotifyContextSnapshot = new NotifyContextSnapshot();
    snap.targetIsThread = item.targetIsThread;
    snap.targetPid = item.targetPid;
    snap.forumId = item.forumId;
    snap.forumName = item.forumName;
    snap.forumAvatar = item.forumAvatar;

    if (item.kind === 'agree') {
      if (item.hasPost && item.postId > 0) {
        // 先尝试按楼层反查，若不在主楼层列表中则按楼中楼 spid 反查。
        const detail: ThreadDetail | undefined = await loadDetail(item.threadId, item.postId);
        if (!this.current(mine)) { return undefined; }
        if (detail !== undefined) {
          snap.forumId = detail.forumId > 0 ? detail.forumId : snap.forumId;
          snap.forumName = detail.forumName.length > 0 ? detail.forumName : snap.forumName;
          snap.forumAvatar = detail.forumAvatar.length > 0 ? detail.forumAvatar : snap.forumAvatar;
          const post: PostItem | undefined = detail.posts.find((p: PostItem): boolean => p.pid === item.postId);
          if (post !== undefined) {
            snap.targetIsThread = false;
            snap.targetIsSubPost = false;
            snap.targetPid = post.pid;
            snap.targetAuthorId = post.author.id;
            snap.targetAuthorName = post.author.displayName;
            snap.targetAuthorPortrait = post.author.portraitUrl;
            snap.targetAuthorAvatar = post.author.portraitUrl;
            snap.targetAgreeCount = post.agreeCount;
            snap.targetHasAgree = post.isAgreed;
            return snap;
          }
        }
        const subRes: SubPostResponse = await this.threadApi.fetchSubPostsBySpid(device, session, item.threadId, item.postId, 0, 20);
        if (!this.current(mine)) { return undefined; }
        if (subRes.ok) {
          const page: SubPostPage = subRes.data;
          if (page.forumName.length > 0) { snap.forumName = page.forumName; }
          if (page.forumAvatar.length > 0) { snap.forumAvatar = page.forumAvatar; }
          const sub: SubPostItem | undefined = page.subPosts.find((s: SubPostItem): boolean => s.pid === item.postId);
          if (sub !== undefined) {
            snap.targetIsThread = false;
            snap.targetIsSubPost = true;
            snap.targetPid = sub.pid;
            snap.targetParentPid = page.parentPid;
            snap.targetAuthorId = sub.author.id;
            snap.targetAuthorName = sub.author.displayName;
            snap.targetAuthorPortrait = sub.author.portraitUrl;
            snap.targetAuthorAvatar = sub.author.portraitUrl;
            snap.targetAgreeCount = sub.agreeCount;
            snap.targetHasAgree = sub.isAgreed;
            return snap;
          }
        }
        return snap;
      }

      const detail: ThreadDetail | undefined = await loadDetail(item.threadId, 0);
      if (!this.current(mine) || detail === undefined) { return undefined; }
      snap.targetIsThread = true;
      snap.targetIsSubPost = false;
      snap.targetPid = detail.mainPostId;
      snap.targetAuthorId = detail.author.id;
      snap.targetAuthorName = detail.author.displayName;
      snap.targetAuthorPortrait = detail.author.portraitUrl;
      snap.targetAuthorAvatar = detail.author.portraitUrl;
      snap.targetAgreeCount = detail.agreeCount;
      snap.targetHasAgree = detail.isAgreed;
      snap.forumId = detail.forumId > 0 ? detail.forumId : snap.forumId;
      snap.forumName = detail.forumName.length > 0 ? detail.forumName : snap.forumName;
      snap.forumAvatar = detail.forumAvatar.length > 0 ? detail.forumAvatar : snap.forumAvatar;
      return snap;
    }

    // kind === 'reply'
    if (item.quoteContent.trim().length > 0 && item.isFloor === 1 && item.postId > 0) {
      const subRes: SubPostResponse = await this.threadApi.fetchSubPostsBySpid(device, session, item.threadId, item.postId, 0, 20);
      if (!this.current(mine)) { return undefined; }
      if (subRes.ok) {
        const page: SubPostPage = subRes.data;
        if (page.forumName.length > 0) { snap.forumName = page.forumName; }
        if (page.forumAvatar.length > 0) { snap.forumAvatar = page.forumAvatar; }
        const quoteNorm: string = normalizeMatchText(item.quoteContent);
        const matchedSub: SubPostItem | undefined = quoteNorm.length > 0
          ? page.subPosts.find((s: SubPostItem): boolean => {
            if (s.pid === item.postId) { return false; }
            const subNorm: string = normalizeMatchText(summarizePieces(s.contents));
            return subNorm.length > 0 && (subNorm === quoteNorm || subNorm.includes(quoteNorm) || quoteNorm.includes(subNorm));
          })
          : undefined;
        if (matchedSub !== undefined) {
          snap.targetIsThread = false;
          snap.targetIsSubPost = true;
          snap.targetPid = matchedSub.pid;
          snap.targetParentPid = page.parentPid;
          snap.targetAuthorId = matchedSub.author.id;
          snap.targetAuthorName = matchedSub.author.displayName;
          snap.targetAuthorPortrait = matchedSub.author.portraitUrl;
          snap.targetAuthorAvatar = matchedSub.author.portraitUrl;
          snap.targetAgreeCount = matchedSub.agreeCount;
          snap.targetHasAgree = matchedSub.isAgreed;
          return snap;
        }
        const parent: PostItem | undefined = page.parentPost;
        if (parent !== undefined && parent.pid > 0 &&
          (parent.author.displayName.length > 0 || parent.agreeCount >= 0)) {
          snap.targetIsThread = false;
          snap.targetIsSubPost = false;
          snap.targetPid = parent.pid;
          snap.targetAuthorId = parent.author.id;
          snap.targetAuthorName = parent.author.displayName;
          snap.targetAuthorPortrait = parent.author.portraitUrl;
          snap.targetAuthorAvatar = parent.author.portraitUrl;
          snap.targetAgreeCount = parent.agreeCount;
          snap.targetHasAgree = parent.isAgreed;
          return snap;
        }
        if (page.parentPid > 0) {
          const detail: ThreadDetail | undefined = await loadDetail(item.threadId, page.parentPid);
          if (!this.current(mine)) { return undefined; }
          if (detail !== undefined) {
            snap.forumId = detail.forumId > 0 ? detail.forumId : snap.forumId;
            snap.forumName = detail.forumName.length > 0 ? detail.forumName : snap.forumName;
            snap.forumAvatar = detail.forumAvatar.length > 0 ? detail.forumAvatar : snap.forumAvatar;
            const matchedParent: PostItem | undefined = detail.posts.find((p: PostItem): boolean => p.pid === page.parentPid);
            if (matchedParent !== undefined) {
              snap.targetIsThread = false;
              snap.targetIsSubPost = false;
              snap.targetPid = matchedParent.pid;
              snap.targetAuthorId = matchedParent.author.id;
              snap.targetAuthorName = matchedParent.author.displayName;
              snap.targetAuthorPortrait = matchedParent.author.portraitUrl;
              snap.targetAuthorAvatar = matchedParent.author.portraitUrl;
              snap.targetAgreeCount = matchedParent.agreeCount;
              snap.targetHasAgree = matchedParent.isAgreed;
              return snap;
            }
          }
        }
      }
      return snap;
    }

    const detail: ThreadDetail | undefined = await loadDetail(item.threadId, 0);
    if (!this.current(mine) || detail === undefined) { return undefined; }
    snap.targetIsThread = true;
    snap.targetIsSubPost = false;
    snap.targetPid = detail.mainPostId;
    snap.targetAuthorId = detail.author.id;
    snap.targetAuthorName = detail.author.displayName;
    snap.targetAuthorPortrait = detail.author.portraitUrl;
    snap.targetAuthorAvatar = detail.author.portraitUrl;
    snap.targetAgreeCount = detail.agreeCount;
    snap.targetHasAgree = detail.isAgreed;
    snap.forumId = detail.forumId > 0 ? detail.forumId : snap.forumId;
    snap.forumName = detail.forumName.length > 0 ? detail.forumName : snap.forumName;
    snap.forumAvatar = detail.forumAvatar.length > 0 ? detail.forumAvatar : snap.forumAvatar;
    return snap;
  }

  private async resolveAvatars(context: common.UIAbilityContext, mine: number): Promise<void> {
    const needs: ForumAvatarNeed[] = [];
    for (const item of this.items) {
      if (item.forumName.length === 0 || item.forumAvatar.length > 0) { continue; }
      const known: number = item.forumId > 0 ? item.forumId : getForumAvatarId(item.forumName);
      needs.push(new ForumAvatarNeed(item.forumName, known));
    }
    if (needs.length === 0) { return; }
    try {
      const device = await DeviceIdentity.ensure(context);
      if (!this.current(mine)) { return; }
      const session = authSession.session();
      const plan: ForumAvatarBackfillPlan = new ForumAvatarBackfillPlan();
      plan.label = 'NotifyVM';
      plan.maxFetch = NotifyVM.MAX_AVATAR_FETCH;
      plan.stopped = (): boolean => !this.current(mine);
      plan.fetch = async (name: string, forumId: number): Promise<string> =>
        this.forumApi.fetchForumAvatar(device, session, name, forumId, 'notify');
      plan.apply = (name: string, _forumId: number, url: string): void => {
        warmLocalForumAvatar(context, name, url);
        this.applyAvatar(name, url);
      };
      await backfillForumAvatars(needs, plan);
    } catch {
      // 头像补取失败不影响通知列表展示
    }
  }

  /** 落盘吧头像签名失效时作废并重取一次，与 MyListVM 自愈策略一致。 */
  async retryAvatar(context: common.UIAbilityContext, forumName: string): Promise<void> {
    const name: string = forumName.trim();
    if (name.length === 0 || this.disposed || this.retrying.has(name)) { return; }
    const owner: string = this.account;
    this.retrying.add(name);
    try {
      evictLocalForumAvatar(context, name);
      forgetCachedForumAvatar(name);
      let touched: boolean = false;
      for (const item of this.items) {
        if (item.forumName === name && item.forumAvatar.length > 0) {
          item.forumAvatar = '';
          touched = true;
        }
      }
      if (touched) { this.refreshItems(); }
      const device = await DeviceIdentity.ensure(context);
      if (this.disposed || owner !== sessionWithPortrait()) { return; }
      const known: number = getForumAvatarId(name);
      const avatar: string = await this.forumApi.fetchForumAvatar(device, authSession.session(), name, known, 'notify-retry');
      if (this.disposed || owner !== sessionWithPortrait() || avatar.length === 0) { return; }
      putForumAvatar(name, avatar, known);
      warmLocalForumAvatar(context, name, avatar);
      this.applyAvatar(name, avatar);
    } catch (err) {
      hilog.info(0x0000, 'NotifyVM', 'avatar retry %{public}s threw %{public}s', name, (err as Error).message);
    } finally {
      this.retrying.delete(name);
    }
  }

  private applyAvatar(forumName: string, avatarUrl: string): void {
    if (this.disposed || avatarUrl.length === 0) { return; }
    let touched: boolean = false;
    for (const item of this.items) {
      if (item.forumAvatar.length === 0 && item.forumName === forumName) {
        item.forumAvatar = avatarUrl;
        touched = true;
      }
    }
    if (touched) { this.refreshItems(); }
  }

  private refreshItems(): void {
    const next: NotifyItem[] = [];
    for (const item of this.items) { next.push(item); }
    this.items = next;
  }

  private keyOf(item: NotifyItem): string {
    return item.key();
  }

  private current(mine: number): boolean { return !this.disposed && mine === this.epoch && this.account === sessionWithPortrait(); }

  private finish(mine: number): void {
    if (mine !== this.epoch) { return; }
    this.loading = false; this.loadingMore = false;
    if (this.account !== sessionWithPortrait()) {
      this.items = []; this.hasMore = false; this.loadedOnce = false; this.cursor = new NotifyCursor();
      this.agreeStates.clear(); this.agreeStateVersion++;
      this.error = '账号已变化，请重新读取'; this.loadMoreError = '';
    }
  }

  dispose(): void {
    this.disposed = true; this.epoch++; this.items = []; this.hasMore = false; this.loadedOnce = false;
    this.loading = false; this.loadingMore = false; this.agreeStates.clear();
  }
}
