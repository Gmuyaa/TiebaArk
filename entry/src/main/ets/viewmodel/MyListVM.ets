/** 个人内容列表的取数 VM，按列表类型管理加载、刷新与分页状态。 */

import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { authSession } from '../auth/AuthSession';
import { ForumApi } from '../api/ForumApi';
import { ThreadApi } from '../api/ThreadApi';
import { UserApi, UserPostsResponse } from '../api/UserApi';
import { ApiResult } from '../api/ApiResult';
import { DirectoryResponse, SubPostResponse, ThreadDetailResponse } from '../api/ApiResponses';
import { mergeUserReplies, StoredThread, UserPostItem, userReplyKey } from '../model/MyContent';
import {
  ContentKind, ContentPiece, PostItem, ReplySortType, SubPostItem, SubPostPage, ThreadDetail
} from '../model/ThreadDetail';
import { UserProfileInfo } from '../model/UserProfile';
import { AgreeObjType, TiebaDevice, TiebaSession } from '../net/TiebaParams';
import { AgreeActionVM, AgreeState, AgreeTarget } from './AgreeActionVM';
import { threadLikeStore } from './ThreadLikeStore';
import { DeviceIdentity } from '../utils/DeviceIdentity';
import {
  addBrowseHistory, BrowseItem, clearBrowseHistory, loadBrowseHistory, markBrowseDeleted
} from '../utils/BrowseHistory';
import {
  forgetCachedForumAvatar, getForumAvatarId, isForumAvatarUrlExpired, putForumAvatar
} from '../model/ForumAvatarStore';
import {
  evictLocalForumAvatar, lookupLocalForumAvatar, warmLocalForumAvatar, warmLocalForumAvatarIndex
} from '../utils/ForumAvatarDiskCache';
import { backfillForumAvatars, ForumAvatarBackfillPlan, ForumAvatarNeed } from '../utils/ForumAvatarBackfill';
import { formatFeedTime, resolveDateDividers } from '../model/TimeFormatter';
import { noteContentDeleted } from './ContentDeletionRevision';


/** 列表类型（页面路由参数传字符串，这里做归一） */
export type MyListKind = 'history' | 'fav' | 'reply' | 'thread' | 'like';

export function parseKind(raw: string): MyListKind {
  if (raw === 'fav' || raw === 'reply' || raw === 'thread' || raw === 'like') {
    return raw;
  }
  return 'history';
}

export function kindTitle(kind: MyListKind): string {
  if (kind === 'fav') {
    return '我的收藏';
  }
  if (kind === 'like') {
    return '我的点赞';
  }
  if (kind === 'reply') {
    return '我的回复';
  }
  if (kind === 'thread') {
    return '我的帖子';
  }
  return '浏览历史';
}

/** 交给界面渲染的一行 */
export class MyListItem {
  key: string = '';
  pid: number = 0;
  pieces: ContentPiece[] = [];
  isComment: boolean = false;
  tid: number = 0;
  title: string = '';
  /** 回帖场景下的原帖摘要（服务端 field 15 下发且与标题不重复时有值） */
  threadSummary: string = '';
  /** 帖子/回复正文摘要（回帖、帖子、以及带摘要的历史记录有值） */
  content: string = '';
  authorName: string = '';
  forumName: string = '';
  forumId: number = 0;
  postedTime: string = '';
  images: string[] = [];
  originImages: string[] = [];
  agreeCount: number = -1;
  replyCount: number = 0;
  shareCount: number = -1;
  /** 吧头像完整地址；收藏的 JSON 信封不带，由 VM 按吧名懒解析补上 */
  forumAvatar: string = '';
  /** 封面图（收藏、浏览历史、带图回帖有值，其余为空） */
  coverUrl: string = '';
  coverIsGif: boolean = false;
  /** 缩略图对应的总图数（>1 时在缩略图右下角显示 +N 角标） */
  imageCount: number = 0;
  /** 副信息：回复数 / 浏览时间，由 VM 拼好 */
  meta: string = '';
  /** 浏览历史按天分组的日期标签（`yyyy-MM-dd`），仅当天首条有值 */
  dateHeader: string = '';
  /** 该条是否位于列表首位且带日期标签（用于区分首条与跨天卡片空隙的顶部间距） */
  dateHeaderFirst: boolean = false;
  /** 回帖卡片：被回复的父楼层 pid（楼中楼时有值） */
  parentPid: number = 0;
  /** 回帖卡片：上层“原回复/原帖”的定位 pid（主帖为 mainPostId，楼中楼为父楼层 pid） */
  originPid: number = 0;
  /** 回帖卡片：上层是否是主帖（true=主帖，false=某层原回复） */
  originIsThread: boolean = true;
  /** 回帖卡片：上层“原回复/原帖”作者昵称与头像 */
  originAuthorName: string = '';
  originAuthorAvatar: string = '';
  /** 回帖卡片：上层“原回复/原帖”正文或清理前缀后的原帖标题 */
  originContent: string = '';
  /** 回帖卡片：上层“原回复/原帖”点赞数（-1 表示尚未取到）与点赞态 */
  originAgreeCount: number = -1;
  originHasAgree: boolean = false;
  /** 回帖卡片：“我的回复”点赞数（-1 表示尚未取到）与点赞态 */
  myAgreeCount: number = -1;
  myHasAgree: boolean = false;
  /** 回帖卡片：上下文是否已补齐 */
  replyContextLoaded: boolean = false;
  /**
   * 帖子已被删除（收藏端点 `is_deleted="1"`；浏览历史在**记录时**判定：服务端没给标题）。
   * 界面据此灰显标题 + 左下角换「该帖子已被删除」。
   */
  isDeleted: boolean = false;
  /**
   * 发帖时选了「个人主页不可见」。界面在卡片右上角显示「主页不可见」，与官方「我的帖子」一致；
   * 只有主题列表有意义（回复行不带这个标志）。
   */
  hideFromProfile: boolean = false;
}

@ObservedV2
export class MyListVM {
  @Trace kind: MyListKind = 'history';
  @Trace items: MyListItem[] = [];
  @Trace loading: boolean = false;
  @Trace loadedOnce: boolean = false;
  @Trace errorText: string = '';
  @Trace loadingMore: boolean = false;
  @Trace hasMore: boolean = false;
  @Trace pagingError: string = '';
  @Trace managing: boolean = false;
  @Trace selected: number[] = [];
  @Trace removing: boolean = false;
  @Trace stoppingRemoval: boolean = false;
  @Trace threadPendingTid: number = 0;

  private favoriteOffset: number = 0;
  private selectedSnapshot: number[] = [];
  private selectedIndex: Set<number> = new Set<number>();
  private favoriteRequest: number = 0;
  private favoriteAccount: string = '';
  private disposed: boolean = false;

  private listOwner: string = '';
  private syncPrivateAccount(): boolean {
    const owner: string = authSession.sessionKey();
    if (owner === this.listOwner) { return false; }
    this.listOwner = owner; this.replyRequest++;
    this.items = []; this.replyItems = []; this.replyPage = 0;
    this.loading = false; this.loadingMore = false; this.loadedOnce = false; this.hasMore = false;
    this.errorText = ''; this.pagingError = '';
    return true;
  }
  private replyPage: number = 0;
  private replyRequest: number = 0;
  private replyItems: UserPostItem[] = [];
  private agreeActions: AgreeActionVM = new AgreeActionVM();
  private agreeStates: Map<string, AgreeState> = new Map();
  @Trace private agreeStateVersion: number = 0;

  private userApi: UserApi = new UserApi();
  private threadApi: ThreadApi = new ThreadApi();
  private forumApi: ForumApi = new ForumApi();

  private static forumMetaById: Map<number, ForumMetaCache> = new Map();
  private static replyContextCache: Map<string, ReplyContextSnapshot> = new Map();

  private static stripReplyPrefix(title: string): string {
    const trimmed: string = title.trim();
    if (trimmed.startsWith('回复：')) {
      return trimmed.substring(3).trim();
    }
    if (trimmed.startsWith('回复:')) {
      return trimmed.substring(3).trim();
    }
    return trimmed;
  }

  private static summarizePieces(pieces: ContentPiece[], maxLen: number = 140): string {
    let out: string = '';
    for (let i: number = 0; i < pieces.length && out.length < maxLen; i++) {
      const piece: ContentPiece = pieces[i];
      if (piece.kind === ContentKind.TEXT || piece.kind === ContentKind.REPLY_TARGET ||
        piece.kind === ContentKind.LINK || piece.kind === ContentKind.TOPIC) {
        out += piece.text;
      } else if (piece.kind === ContentKind.EMOJI) {
        if (piece.emojiName.length > 0) {
          out += piece.emojiName.startsWith('#(')
            ? piece.emojiName
            : (piece.emojiName.startsWith('(') ? `#${piece.emojiName}` : `#(${piece.emojiName})`);
        }
      } else if (piece.kind === ContentKind.IMAGE) {
        out += '[图片]';
      } else if (piece.kind === ContentKind.VOICE) {
        out += '[语音]';
      }
    }
    return out.replace(/\s+/g, ' ').trim().slice(0, maxLen);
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

  isOriginLiked(item: MyListItem): boolean {
    const _v: number = this.agreeStateVersion;
    if (_v < 0) { return false; }
    if (item.originIsThread && item.tid > 0) {
      return threadLikeStore.liked(item.tid);
    }
    const state: AgreeState | undefined = this.agreeStates.get(`origin:${item.key}`);
    return state !== undefined ? state.liked() : item.originHasAgree;
  }

  originAgreeCount(item: MyListItem): number {
    const _v: number = this.agreeStateVersion;
    if (_v < 0) { return 0; }
    if (item.originIsThread && item.tid > 0) {
      return threadLikeStore.displayCount(item.tid, Math.max(0, item.originAgreeCount));
    }
    const state: AgreeState | undefined = this.agreeStates.get(`origin:${item.key}`);
    if (state !== undefined) {
      return state.displayCount();
    }
    return item.originAgreeCount >= 0 ? item.originAgreeCount : 0;
  }

  async toggleOriginLike(context: common.UIAbilityContext, item: MyListItem): Promise<string> {
    if (item.tid <= 0) {
      return '帖子身份无效，无法点赞';
    }
    if (item.originIsThread) {
      return threadLikeStore.toggleCardLike(context, item.tid, Math.max(0, item.originAgreeCount));
    }
    if (item.originPid <= 0) {
      return '原回复信息加载中，请稍后再试';
    }
    const stateKey: string = `origin:${item.key}`;
    let state: AgreeState | undefined = this.agreeStates.get(stateKey);
    if (state === undefined) {
      state = new AgreeState(item.originHasAgree, Math.max(0, item.originAgreeCount));
      this.agreeStates.set(stateKey, state);
      this.agreeStateVersion++;
    }
    const gen: number = this.replyRequest;
    const owner: string = this.listOwner;
    const target: AgreeTarget = {
      tid: item.tid,
      pid: item.originPid,
      forumId: item.forumId,
      objType: AgreeObjType.POST,
      parentPid: 0,
      generation: gen
    };
    return this.agreeActions.toggle(context, target, state,
      (): boolean => !this.disposed && gen === this.replyRequest && owner === authSession.sessionKey());
  }

  isMyReplyLiked(item: MyListItem): boolean {
    const _v: number = this.agreeStateVersion;
    if (_v < 0) { return false; }
    const state: AgreeState | undefined = this.agreeStates.get(`mine:${item.key}`);
    return state !== undefined ? state.liked() : item.myHasAgree;
  }

  myReplyAgreeCount(item: MyListItem): number {
    const _v: number = this.agreeStateVersion;
    if (_v < 0) { return 0; }
    const state: AgreeState | undefined = this.agreeStates.get(`mine:${item.key}`);
    if (state !== undefined) {
      return state.displayCount();
    }
    return item.myAgreeCount >= 0 ? item.myAgreeCount : 0;
  }

  async toggleMyReplyLike(context: common.UIAbilityContext, item: MyListItem): Promise<string> {
    if (item.tid <= 0 || item.pid <= 0) {
      return '回复身份无效，无法点赞';
    }
    if (item.isComment && item.parentPid <= 0) {
      return '回复信息加载中，请稍后再试';
    }
    const stateKey: string = `mine:${item.key}`;
    let state: AgreeState | undefined = this.agreeStates.get(stateKey);
    if (state === undefined) {
      state = new AgreeState(item.myHasAgree, Math.max(0, item.myAgreeCount));
      this.agreeStates.set(stateKey, state);
      this.agreeStateVersion++;
    }
    const gen: number = this.replyRequest;
    const owner: string = this.listOwner;
    const target: AgreeTarget = {
      tid: item.tid,
      pid: item.pid,
      forumId: item.forumId,
      objType: item.isComment ? AgreeObjType.SUB_POST : AgreeObjType.POST,
      parentPid: item.isComment ? item.parentPid : 0,
      generation: gen
    };
    return this.agreeActions.toggle(context, target, state,
      (): boolean => !this.disposed && gen === this.replyRequest && owner === authSession.sessionKey());
  }

  async load(context: common.UIAbilityContext): Promise<void> {
    if (this.disposed || this.threadPendingTid > 0) { return; }
    if (this.kind === 'reply' || this.kind === 'thread') { this.syncPrivateAccount(); }
    if (this.kind === 'fav') {
      await this.loadFavorites(context, false);
      return;
    }
    if (this.kind === 'reply') {
      await this.loadReplies(context, false);
      return;
    }
    this.errorText = '';
    if (this.kind === 'like') {
      this.items = [];
      this.errorText = '';
      this.loadedOnce = true;
      return;
    }
    if (this.kind === 'history') {
      await this.loadHistory(context);
      return;
    }
    if (!authSession.isLoggedIn()) {
      this.errorText = '登录后可查看';
      this.items = [];
      this.loadedOnce = true;
      return;
    }
    const owner: string = authSession.sessionKey();
    const request: number = ++this.replyRequest;
    const current = (): boolean => !this.disposed && request === this.replyRequest && owner === authSession.sessionKey();
    this.loading = true;
    try {
      const device: TiebaDevice = await DeviceIdentity.ensure(context);
      if (!current()) { return; }
      const session = authSession.session();
      const uid: number = await this.resolveUid(context, session);
      if (!current()) { return; }
      if (uid <= 0) {
        this.errorText = '取不到账号 uid，无法拉取';
        this.items = [];
        return;
      }
      {
        const isThread: number = this.kind === 'thread' ? 1 : 0;
        const res: UserPostsResponse =
          await this.userApi.fetchUserPosts(device, session, uid, isThread, 1, 20);
        if (!current()) { return; }
        if (!res.ok) {
          this.errorText = res.describeFailure();
          this.items = [];
          return;
        }
        this.items = MyListVM.fromUserPosts(res.data, isThread === 1);
        this.resolveAvatars(context).catch(() => {
          // 头像补取失败不影响列表
        });
      }
    } catch (err) {
      if (current()) { this.errorText = (err as Error).message; }
    } finally {
      if (request === this.replyRequest) {
        if (owner !== authSession.sessionKey()) { this.items = []; this.errorText = '账号已变化，请重新加载'; }
        this.loading = false; this.loadedOnce = true;
      }
    }
  }

  async loadMore(context: common.UIAbilityContext): Promise<void> {
    if (this.kind === 'reply' && this.syncPrivateAccount()) { await this.load(context); return; }
    if (this.kind === 'fav') {
      await this.loadFavorites(context, true);
      return;
    }
    if (this.kind === 'reply') {
      await this.loadReplies(context, true);
    }
  }

  /** 菜单和删除确认都绑定打开时的账号，不能对切换后的账号执行。 */
  threadActionOwner(): string { return this.listOwner; }

  async manageThread(context: common.UIAbilityContext, item: MyListItem, confirmedOwner: string,
    action: 'hide' | 'show' | 'delete'): Promise<string> {
    if (this.disposed || this.kind !== 'thread' || this.loading || this.threadPendingTid > 0) { return ''; }
    if (!authSession.isLoggedIn() || confirmedOwner.length === 0 ||
      confirmedOwner !== this.listOwner || confirmedOwner !== authSession.sessionKey()) {
      return '账号已变化，请刷新后再操作';
    }
    // 刷新后的同 tid 也是新条目：旧菜单/旧确认框不能对新列表执行。
    if (!this.items.includes(item) || item.isDeleted || item.tid <= 0) { return '帖子已变化，请刷新后再操作'; }
    const hidden: boolean = action === 'hide';
    if (action !== 'delete' && hidden === item.hideFromProfile) { return ''; }
    this.threadPendingTid = item.tid;
    const request: number = this.replyRequest;
    const current = (): boolean => !this.disposed && this.kind === 'thread' &&
      request === this.replyRequest && confirmedOwner === authSession.sessionKey() && authSession.isLoggedIn();
    try {
      const device: TiebaDevice = await DeviceIdentity.ensure(context);
      if (!current()) { return '账号或页面已变化，未继续操作'; }
      if (authSession.session().tbs.length === 0) {
        const refreshed = await authSession.refreshTbs(context);
        if (!current()) { return '账号或页面已变化，未继续操作'; }
        if (!refreshed.ok) { return '登录凭据未就绪，请重新登录后操作'; }
      }
      const session: TiebaSession = authSession.session();
      const uid: number = action === 'delete' ? 0 : await this.resolveUid(context, session);
      if (!current()) { return '账号或页面已变化，未继续操作'; }
      const result: ApiResult = action === 'delete'
        ? await this.threadApi.deleteMyThread(device, session, item.forumId, item.tid)
        : await this.threadApi.setMyThreadVisibility(device, session, uid, item.forumId, item.tid, item.pid, hidden);
      if (!current()) { return '账号或页面已变化，请刷新核对操作结果'; }
      if (!result.ok) { return `${result.describeFailure()}；请下拉刷新核对后再操作`; }
      if (action === 'delete') {
        this.items = this.items.filter((row: MyListItem): boolean => row.tid !== item.tid);
        await MyListVM.markDeleted(context, item.tid).catch((): void => {});
        noteContentDeleted();
        return '帖子已删除';
      }
      item.hideFromProfile = hidden;
      this.refreshItems();
      return hidden ? '已设为主页不可见' : '已设为主页可见';
    } catch (err) {
      return '操作结果未确认，请下拉刷新核对后再操作';
    } finally {
      this.threadPendingTid = 0;
      if (!this.disposed && confirmedOwner !== authSession.sessionKey()) {
        this.syncPrivateAccount();
        this.errorText = '账号已变化，请重新加载';
      }
    }
  }

  private favoriteOwner(): string {
    return authSession.isLoggedIn() ? authSession.sessionKey() : '';
  }

  private favoriteCurrent(request: number): boolean {
    return !this.disposed && request === this.favoriteRequest && this.favoriteAccount === this.favoriteOwner();
  }

  private async loadFavorites(context: common.UIAbilityContext, more: boolean): Promise<void> {
    if (this.disposed || this.removing || (more && (this.loading || this.loadingMore || !this.hasMore))) { return; }
    if (!more && this.loading) { return; }
    const account: string = this.favoriteOwner();
    if (account.length === 0 || account !== this.favoriteAccount) {
      this.favoriteRequest++;
      this.items = [];
      this.managing = false;
      this.selected = [];
      this.favoriteOffset = 0;
      this.hasMore = false;
      this.loadingMore = false;
    }
    this.favoriteAccount = account;
    if (account.length === 0) {
      this.errorText = '登录后可查看我的收藏';
      this.loadedOnce = true;
      return;
    }
    if (!more) { this.favoriteRequest++; this.loadingMore = false; }
    const request: number = this.favoriteRequest;
    // 服务端的翻页游标是条目偏移（`offset`），`pn` 它根本不看，详见 `TiebaApi.fetchStoredThreads`。
    // 游标永远从 0 起算，续页接着已取条数往后走。
    const offset: number = more ? this.favoriteOffset : 0;
    this.loading = !more;
    this.loadingMore = more;
    this.errorText = '';
    this.pagingError = '';
    try {
      const device = await DeviceIdentity.ensure(context);
      if (!this.favoriteCurrent(request)) { return; }
      const session = authSession.session();
      const uid: number = await this.resolveUid(context, session);
      if (!this.favoriteCurrent(request)) { return; }
      if (uid <= 0) { throw new Error('暂时无法获取账号信息，请稍后重试'); }
      const res = await this.threadApi.fetchStoredThreads(device, session, uid, offset, 20);
      if (!this.favoriteCurrent(request)) { return; }
      if (!res.ok) { throw new Error(res.describeFailure()); }
      const incoming: MyListItem[] = MyListVM.fromStored(res.data);
      const next: MyListItem[] = more ? this.items.slice() : [];
      const seen: Set<number> = new Set<number>();
      for (const item of next) { seen.add(item.tid); }
      let added: number = 0;
      for (const item of incoming) {
        if (item.tid > 0 && !seen.has(item.tid)) { next.push(item); seen.add(item.tid); added++; }
      }
      this.items = next;
      this.selected = this.selected.filter((tid: number) => seen.has(tid));
      // 游标按服务端实际回了几条推进（不是按去重后的条数），这样重复项不会把下一页顶回原处。
      this.favoriteOffset = offset + incoming.length;
      // 收藏信封没有可靠 has_more：非空且有新条目才继续探测，空页即到底。
      this.hasMore = added > 0;
      if (next.length === 0) { this.managing = false; }
      this.resolveAvatars(context).catch(() => {});
    } catch (err) {
      if (this.favoriteCurrent(request)) {
        if (more) { this.pagingError = (err as Error).message; }
        else { this.errorText = (err as Error).message; }
      }
    } finally {
      if (request === this.favoriteRequest) {
        this.loading = false; this.loadingMore = false; this.loadedOnce = true;
        if (this.favoriteAccount !== this.favoriteOwner()) {
          this.items = []; this.selected = []; this.hasMore = false;
          this.managing = false;
          this.errorText = '账号已变化，请重新加载收藏';
        }
      }
    }
  }

  toggleManaging(): void {
    if (this.disposed ||
      (!this.managing && (this.items.length === 0 || this.favoriteAccount !== this.favoriteOwner()))) { return; }
    if (this.removing) { this.stoppingRemoval = true; return; }
    this.managing = !this.managing;
    this.selected = [];
  }

  toggleSelected(tid: number): void {
    if (!this.managing || this.removing || this.disposed ||
      this.favoriteAccount !== this.favoriteOwner() || !this.items.some((item: MyListItem) => item.tid === tid)) { return; }
    this.selected = this.isSelected(tid) ? this.selected.filter((id: number) => id !== tid)
      : this.selected.concat([tid]);
  }

  isSelected(tid: number): boolean {
    if (this.selectedSnapshot !== this.selected) {
      this.selectedSnapshot = this.selected;
      this.selectedIndex = new Set<number>(this.selected);
    }
    return this.selectedIndex.has(tid);
  }

  allLoadedSelected(): boolean {
    return this.items.length > 0 && this.items.length === this.selected.length;
  }

  selectLoaded(): void {
    if (!this.managing || this.removing || this.loading || this.loadingMore ||
      this.disposed || this.favoriteAccount !== this.favoriteOwner()) { return; }
    this.selected = this.allLoadedSelected() ? [] : this.items.map((item: MyListItem) => item.tid);
  }

  selectionOwner(): string { return this.favoriteAccount; }

  /** 仅明确成功的条目移出列表；失败/超时保留，不自动重发。 */
  async removeSelected(context: common.UIAbilityContext, confirmed: number[], confirmedOwner: string): Promise<string> {
    if (this.removing || this.loading || this.loadingMore || this.disposed || !this.managing ||
      this.selected.length === 0 || this.favoriteAccount.length === 0 ||
      confirmedOwner !== this.favoriteAccount || this.favoriteAccount !== this.favoriteOwner() ||
      confirmed.length !== this.selected.length ||
      !confirmed.every((tid: number) => this.isSelected(tid))) { return ''; }
    this.removing = true;
    const request: number = ++this.favoriteRequest;
    const targets: number[] = confirmed.slice();
    const removed: Set<number> = new Set<number>();
    let failed: number = 0;
    try {
      const device = await DeviceIdentity.ensure(context);
      for (const tid of targets) {
        if (!this.favoriteCurrent(request)) { return ''; }
        if (this.stoppingRemoval) { break; }
        // 即使超时也可能已执行；这轮偏移分页必须从刷新重新建立。
        this.hasMore = false;
        try {
          const result = await this.threadApi.removeStoreThread(device, authSession.session(), tid);
          if (!this.favoriteCurrent(request)) { return ''; }
          if (result.ok) {
            removed.add(tid);
          } else { failed++; }
        } catch (err) { failed++; }
      }
      if (!this.favoriteCurrent(request)) { return ''; }
      let message: string = `已取消${removed.size}条收藏`;
      if (failed > 0) { message += `，${failed}条结果未确认`; }
      const remaining: number = targets.length - removed.size - failed;
      if (remaining > 0) { message += `，已停止，${remaining}条未开始`; }
      return message;
    } catch (err) {
      return this.favoriteCurrent(request) ? '取消收藏未完成，请刷新核对' : '';
    } finally {
      this.stoppingRemoval = false;
      this.removing = false;
      if (this.favoriteAccount !== this.favoriteOwner()) {
        this.items = []; this.selected = []; this.hasMore = false;
        this.managing = false;
        this.errorText = '账号已变化，请重新加载收藏';
      } else if (this.favoriteCurrent(request) && removed.size > 0) {
        this.items = this.items.filter((item: MyListItem) => !removed.has(item.tid));
        this.selected = this.selected.filter((tid: number) => !removed.has(tid));
        if (this.selected.length === 0) { this.managing = false; }
      }
    }
  }

  dispose(): void {
    this.disposed = true;
    this.favoriteRequest++;
    this.replyRequest++;
  }

  private async loadReplies(context: common.UIAbilityContext, more: boolean): Promise<void> {
    if (this.disposed) { return; }
    const owner: string = authSession.sessionKey();
    const current = (): boolean => !this.disposed && request === this.replyRequest && owner === authSession.sessionKey();
    if (more && (this.loading || this.loadingMore || !this.hasMore)) {
      return;
    }
    if (!more && this.loading) {
      return;
    }
    if (!authSession.isLoggedIn()) {
      this.items = [];
      this.replyItems = [];
      this.hasMore = false;
      this.errorText = '登录后可查看我的回复';
      this.loadedOnce = true;
      return;
    }
    if (!more) {
      this.replyRequest++;
      this.loadingMore = false;
    }
    const request: number = this.replyRequest;
    const page: number = more ? this.replyPage + 1 : 1;
    this.loading = !more;
    this.loadingMore = more;
    this.errorText = '';
    this.pagingError = '';
    try {
      const device: TiebaDevice = await DeviceIdentity.ensure(context);
      if (!current()) { return; }
      const session: TiebaSession = authSession.session();
      const uid: number = await this.resolveUid(context, session);
      if (!current()) { return; }
      if (uid <= 0) {
        throw new Error('暂时无法获取账号信息，请稍后重试');
      }
      const res: UserPostsResponse = await this.userApi.fetchUserPosts(device, session, uid, 0, page, 20);
      if (!current()) {
        return;
      }
      if (!res.ok) {
        throw new Error(res.describeFailure());
      }
      const oldCount: number = this.replyItems.length;
      this.replyItems = more ? mergeUserReplies(this.replyItems, res.data) : res.data;
      const mapped: MyListItem[] = MyListVM.fromUserPosts(this.replyItems, false);
      this.hydrateRepliesFromCache(context, owner, mapped);
      this.items = mapped;
      this.replyPage = page;
      this.hasMore = res.hasMore && (!more || this.replyItems.length > oldCount);
      this.resolveForumsById(context, request, owner).catch(() => {});
      this.enrichReplyContexts(context, request, owner).catch(() => {});
      this.resolveAvatars(context).catch(() => {});
    } catch (err) {
      if (current()) {
        if (more) {
          this.pagingError = (err as Error).message;
        } else {
          this.errorText = (err as Error).message;
        }
      }
    } finally {
      if (request === this.replyRequest) {
        if (owner !== authSession.sessionKey()) { this.items = []; this.replyItems = []; this.hasMore = false; this.errorText = '账号已变化，请重新加载'; }
        this.loading = false;
        this.loadingMore = false;
        this.loadedOnce = true;
      }
    }
  }

  private async loadHistory(context: common.UIAbilityContext): Promise<void> {
    this.loading = true;
    try {
      warmLocalForumAvatarIndex(context);
      const history: BrowseItem[] = await loadBrowseHistory(context);
      const nowMs: number = Date.now();
      const dateHeaders: string[] = resolveDateDividers(history.map((it: BrowseItem): number => it.timeMs));
      const out: MyListItem[] = [];
      for (let i: number = 0; i < history.length; i++) {
        const item: BrowseItem = history[i];
        const row: MyListItem = new MyListItem();
        row.tid = item.tid;
        row.title = item.title.length > 0 ? item.title : `帖子 ${item.tid}`;
        row.forumName = item.forumName;
        const localAvatar: string = lookupLocalForumAvatar(context, item.forumName);
        if (localAvatar.length > 0) {
          row.forumAvatar = localAvatar;
        } else {
          const histAvatar: string = (item.forumAvatar ?? '').trim();
          row.forumAvatar = histAvatar.length > 0 && !isForumAvatarUrlExpired(histAvatar, nowMs) ? histAvatar : '';
          if (row.forumAvatar.startsWith('http')) {
            warmLocalForumAvatar(context, item.forumName, row.forumAvatar);
          }
        }
        row.coverUrl = item.coverUrl;
        row.coverIsGif = item.coverIsGif;
        row.content = item.summary;
        row.imageCount = item.imageCount;
        row.replyCount = item.replyCount;
        row.meta = formatFeedTime(item.timeMs, nowMs);
        row.dateHeader = dateHeaders[i];
        row.dateHeaderFirst = i === 0 && row.dateHeader.length > 0;
        /*
         * 旧记录（加 `isDeleted` 字段之前存的）没有这个标记，但当时若帖子已不在，标题也是空的
         * → 这里补判一次，让老数据也能灰显。
         */
        row.isDeleted = item.isDeleted || item.title.length === 0;
        out.push(row);
      }
      this.items = out;
      this.resolveAvatars(context).catch(() => {
        // 头像补取失败不影响列表
      });
      this.verifyDeleted(context).catch(() => {
        // 存活性校验失败不影响列表
      });
    } finally {
      this.loading = false;
      this.loadedOnce = true;
    }
  }

  async clearHistory(context: common.UIAbilityContext): Promise<void> {
    await clearBrowseHistory(context);
    await this.loadHistory(context);
  }

  /**
   * 详情页调用：记一条浏览历史（本地，失败静默）。封面与吧头像由详情页从响应里取。
   * `isDeleted` 由详情页在**记录时**判定（服务端既没给标题也没给吧名 = 帖子已不在）：历史是本地
   * 记录，事后无法再问服务端，只能记下当时的判断。
   */
  static async record(context: common.UIAbilityContext, tid: number, title: string,
    forumName: string, coverUrl: string, forumAvatar: string,
    isDeleted: boolean = false, forumId: number = 0, coverIsGif: boolean = false,
    summary: string = '', imageCount: number = 0, replyCount: number = -1): Promise<void> {
    if (tid <= 0) {
      return;
    }
    const item: BrowseItem = new BrowseItem();
    item.tid = tid;
    item.title = title;
    item.forumName = forumName;
    item.coverUrl = coverUrl;
    item.coverIsGif = coverIsGif;
    item.summary = summary;
    item.imageCount = imageCount > 0 ? imageCount : (coverUrl.length > 0 ? 1 : 0);
    item.replyCount = replyCount >= 0 ? replyCount : -1;
    item.forumAvatar = forumAvatar;
    item.isDeleted = isDeleted;
    item.timeMs = Date.now();

    // 顺手记下 fid（只在会话内存）：本页缺图时就能按 ID 走轻量端点，而不是按吧名拉整页。
    putForumAvatar(forumName, forumAvatar, forumId);
    await addBrowseHistory(context, item);
  }

  /**
   * 详情页调用：帖子已确认删除 → 把历史里对应那条标删（保留原标题等字段）。历史里没有这条 tid
   * 时不补记：删帖响应里标题/吧名都是空的，硬记一条就是“只有 tid 的空行”。
   */
  static async markDeleted(context: common.UIAbilityContext, tid: number): Promise<void> {
    if (tid <= 0) {
      return;
    }
    MyListVM.deletedCache.set(tid, true);
    await markBrowseDeleted(context, tid);
  }

  private static readonly MAX_DELETED_PROBE: number = 8;
  /** tid → 已删除（进程级，同一个 tid 整个会话只问一次） */
  private static deletedCache: Map<number, boolean> = new Map<number, boolean>();

  private async verifyDeleted(context: common.UIAbilityContext): Promise<void> {
    const todo: number[] = [];
    for (const item of this.items) {
      if (MyListVM.deletedCache.has(item.tid)) {
        item.isDeleted = MyListVM.deletedCache.get(item.tid) ?? false;
        continue;
      }
      /*
       * 已标删的也问一次：本地标记只是“当时的判断”，服务端才是真相。命中缓存后同一 tid
       * 整个会话只问一次，不构成轮询。
       */
      if (todo.length < MyListVM.MAX_DELETED_PROBE) {
        todo.push(item.tid);
      }
    }
    if (todo.length === 0) {
      this.refreshItems();
      return;
    }
    try {
      const device: TiebaDevice = await DeviceIdentity.ensure(context);
      const session = authSession.session();
      for (const tid of todo) {
        let deleted: boolean = false;
        try {
          deleted = await this.threadApi.isThreadDeleted(device, session, tid);
        } catch (err) {
          // 单次失败不缓存结果：下次进页面还会再问，避免"一次没网就永久误判"
          continue;
        }
        // 删除成功后的标记优先于此前发出的存活探测。
        if (MyListVM.deletedCache.get(tid) !== true) { MyListVM.deletedCache.set(tid, deleted); }
        hilog.info(0x0000, 'MyListVM', 'alive tid=%{public}d deleted=%{public}s',
          tid, deleted ? 'y' : 'n');
      }
      for (const item of this.items) {
        if (MyListVM.deletedCache.has(item.tid)) {
          item.isDeleted = MyListVM.deletedCache.get(item.tid) ?? false;
        }
      }
      this.refreshItems();
    } catch (err) {
      // 设备指纹/会话失败就算了：列表照常显示
    }
  }

  private static readonly MAX_AVATAR_FETCH: number = 20;

  /** 用进程缓存先同步回填已解析过的吧名/吧头像和原回复上下文，避免切回页面闪烁。 */
  private hydrateRepliesFromCache(context: common.UIAbilityContext, owner: string, rows: MyListItem[]): void {
    warmLocalForumAvatarIndex(context);
    for (const row of rows) {
      if (row.forumId > 0) {
        const cachedForum: ForumMetaCache | undefined = MyListVM.forumMetaById.get(row.forumId);
        if (cachedForum !== undefined) {
          if (row.forumName.length === 0 && cachedForum.name.length > 0) {
            row.forumName = cachedForum.name;
          }
          if (row.forumAvatar.length === 0 && cachedForum.avatar.length > 0) {
            row.forumAvatar = cachedForum.avatar;
          }
        }
      }
      if (row.forumAvatar.length === 0 && row.forumName.length > 0) {
        const local: string = lookupLocalForumAvatar(context, row.forumName);
        if (local.length > 0) {
          row.forumAvatar = local;
        }
      }
      const snap: ReplyContextSnapshot | undefined = MyListVM.replyContextCache.get(`${owner}:${row.key}`);
      if (snap !== undefined) {
        this.applyReplySnapshot(row, snap);
      }
    }
  }

  private applyReplySnapshot(row: MyListItem, snap: ReplyContextSnapshot): void {
    row.parentPid = snap.parentPid;
    row.originPid = snap.originPid;
    row.originIsThread = snap.originIsThread;
    row.originAuthorName = snap.originAuthorName;
    row.originAuthorAvatar = snap.originAuthorAvatar;
    if (snap.originContent.length > 0) {
      row.originContent = snap.originContent;
    }
    if (snap.coverUrl.length > 0 && row.coverUrl.length === 0) {
      row.coverUrl = snap.coverUrl;
      row.imageCount = snap.imageCount;
    }
    row.originAgreeCount = snap.originAgreeCount;
    row.originHasAgree = snap.originHasAgree;
    row.myAgreeCount = snap.myAgreeCount;
    row.myHasAgree = snap.myHasAgree;
    if (snap.forumName.length > 0 && row.forumName.length === 0) {
      row.forumName = snap.forumName;
    }
    if (snap.forumAvatar.length > 0 && row.forumAvatar.length === 0) {
      row.forumAvatar = snap.forumAvatar;
    }
    row.replyContextLoaded = true;
    if (row.originIsThread && row.tid > 0 && row.originAgreeCount >= 0) {
      threadLikeStore.syncFromServer(row.tid, row.originPid, row.forumId, row.originHasAgree, row.originAgreeCount);
    } else if (!row.originIsThread && row.originAgreeCount >= 0) {
      this.syncAgreeState(`origin:${row.key}`, row.originHasAgree, row.originAgreeCount);
    }
    if (row.myAgreeCount >= 0) {
      this.syncAgreeState(`mine:${row.key}`, row.myHasAgree, row.myAgreeCount);
    }
  }

  /**
   * `userpost(is_thread=0)` 实测会返回非零 `forum_id` 但将 `forum_name` 置空；
   * 这里按 `forumId` 去重走轻量 `getforumdetail` 一次补齐吧名与吧头像。
   */
  private async resolveForumsById(context: common.UIAbilityContext, request: number, owner: string): Promise<void> {
    const fids: number[] = [];
    const seen: Set<number> = new Set<number>();
    for (const item of this.items) {
      if (item.forumId <= 0 || seen.has(item.forumId)) { continue; }
      if (item.forumName.length > 0 && item.forumAvatar.length > 0) { continue; }
      seen.add(item.forumId);
      fids.push(item.forumId);
      if (fids.length >= 16) { break; }
    }
    if (fids.length === 0) { return; }
    const device: TiebaDevice = await DeviceIdentity.ensure(context);
    const session: TiebaSession = authSession.session();
    let cursor: number = 0;
    const worker = async (): Promise<void> => {
      while (cursor < fids.length) {
        if (this.disposed || request !== this.replyRequest || owner !== authSession.sessionKey()) { return; }
        const fid: number = fids[cursor++];
        try {
          const res: DirectoryResponse = await this.forumApi.fetchDirectory(device, session, 'forum', fid);
          if (this.disposed || request !== this.replyRequest || owner !== authSession.sessionKey()) { return; }
          if (!res.ok) { continue; }
          const name: string = res.data.forum.name.trim();
          const avatar: string = res.data.forum.avatar.trim();
          if (name.length === 0 && avatar.length === 0) { continue; }
          MyListVM.forumMetaById.set(fid, { name: name, avatar: avatar });
          if (name.length > 0 && avatar.length > 0) {
            putForumAvatar(name, avatar, fid);
            warmLocalForumAvatar(context, name, avatar);
          }
          let touched: boolean = false;
          for (const row of this.items) {
            if (row.forumId !== fid) { continue; }
            if (name.length > 0 && row.forumName.length === 0) {
              row.forumName = name;
              touched = true;
            }
            if (avatar.length > 0 && row.forumAvatar.length === 0) {
              row.forumAvatar = avatar;
              touched = true;
            }
          }
          if (touched) {
            this.refreshItems();
          }
        } catch {
          // 单个吧失败不阻断其余条目
        }
      }
    };
    const workers: Promise<void>[] = [];
    const poolSize: number = Math.min(3, fids.length);
    for (let i: number = 0; i < poolSize; i++) {
      workers.push(worker());
    }
    await Promise.all(workers);
  }

  /**
   * 补齐回帖列表的「原回复/原帖作者、正文、赞」及「我的回复赞」：
   * - 楼中楼回复通过 `fetchSubPostsBySpid` 反查父楼层与本条子回复；
   * - 普通回帖通过 `fetchThreadDetail` 定位原帖作者与本条回帖（同帖并发去重）。
   */
  private async enrichReplyContexts(context: common.UIAbilityContext, request: number, owner: string): Promise<void> {
    const targets: MyListItem[] = [];
    for (const item of this.items) {
      if (!item.replyContextLoaded && item.tid > 0 && item.pid > 0) {
        targets.push(item);
        if (targets.length >= 20) { break; }
      }
    }
    if (targets.length === 0) { return; }
    const device: TiebaDevice = await DeviceIdentity.ensure(context);
    const session: TiebaSession = authSession.session();
    const detailMemo: Map<string, Promise<ThreadDetail | undefined>> = new Map();
    const loadDetail = (tid: number, targetPid: number): Promise<ThreadDetail | undefined> => {
      const memoKey: string = `${tid}:${targetPid}`;
      const existing: Promise<ThreadDetail | undefined> | undefined = detailMemo.get(memoKey);
      if (existing !== undefined) { return existing; }
      const pending: Promise<ThreadDetail | undefined> = this.threadApi
        .fetchThreadDetail(device, session, tid, 1, 15, ReplySortType.ASC, targetPid)
        .then((res: ThreadDetailResponse): ThreadDetail | undefined => res.ok ? res.data : undefined)
        .catch((): ThreadDetail | undefined => undefined);
      detailMemo.set(memoKey, pending);
      return pending;
    };

    const recordForum = (fid: number, name: string, avatar: string): void => {
      if (fid <= 0 || (name.length === 0 && avatar.length === 0)) { return; }
      const prev: ForumMetaCache | undefined = MyListVM.forumMetaById.get(fid);
      const mergedName: string = name.length > 0 ? name : (prev?.name ?? '');
      const mergedAvatar: string = avatar.length > 0 ? avatar : (prev?.avatar ?? '');
      MyListVM.forumMetaById.set(fid, { name: mergedName, avatar: mergedAvatar });
      if (mergedName.length > 0 && mergedAvatar.length > 0) {
        putForumAvatar(mergedName, mergedAvatar, fid);
        warmLocalForumAvatar(context, mergedName, mergedAvatar);
      }
    };

    let cursor: number = 0;
    const worker = async (): Promise<void> => {
      while (cursor < targets.length) {
        if (this.disposed || request !== this.replyRequest || owner !== authSession.sessionKey()) { return; }
        const item: MyListItem = targets[cursor++];
        try {
          const snap: ReplyContextSnapshot = new ReplyContextSnapshot();
          if (item.isComment) {
            const subRes: SubPostResponse = await this.threadApi.fetchSubPostsBySpid(device, session, item.tid, item.pid, 0, 20);
            if (this.disposed || request !== this.replyRequest || owner !== authSession.sessionKey()) { return; }
            if (subRes.ok) {
              const page: SubPostPage = subRes.data;
              snap.parentPid = page.parentPid;
              snap.forumName = page.forumName;
              snap.forumAvatar = page.forumAvatar;
              const mine: SubPostItem | undefined = page.subPosts.find((s: SubPostItem): boolean => s.pid === item.pid);
              if (mine !== undefined) {
                snap.myAgreeCount = mine.agreeCount;
                snap.myHasAgree = mine.isAgreed;
              }
              const parent: PostItem | undefined = page.parentPost;
              if (parent !== undefined && parent.pid > 0 &&
                (parent.author.displayName.length > 0 || parent.contents.length > 0)) {
                snap.originIsThread = false;
                snap.originPid = parent.pid;
                snap.originAuthorName = parent.author.displayName;
                snap.originAuthorAvatar = parent.author.portraitUrl;
                snap.originContent = MyListVM.summarizePieces(parent.contents);
                snap.originAgreeCount = parent.agreeCount;
                snap.originHasAgree = parent.isAgreed;
              }
              if ((snap.originAuthorName.length === 0 || snap.forumName.length === 0) && page.parentPid > 0) {
                const detail: ThreadDetail | undefined = await loadDetail(item.tid, page.parentPid);
                if (this.disposed || request !== this.replyRequest || owner !== authSession.sessionKey()) { return; }
                if (detail !== undefined) {
                  if (snap.forumName.length === 0) { snap.forumName = detail.forumName; }
                  if (snap.forumAvatar.length === 0) { snap.forumAvatar = detail.forumAvatar; }
                  const matchedParent: PostItem | undefined = detail.posts.find((p: PostItem): boolean => p.pid === page.parentPid);
                  if (matchedParent !== undefined) {
                    snap.originIsThread = false;
                    snap.originPid = matchedParent.pid;
                    if (snap.originAuthorName.length === 0) { snap.originAuthorName = matchedParent.author.displayName; }
                    if (snap.originAuthorAvatar.length === 0) { snap.originAuthorAvatar = matchedParent.author.portraitUrl; }
                    if (snap.originContent.length === 0) { snap.originContent = MyListVM.summarizePieces(matchedParent.contents); }
                    if (snap.originAgreeCount < 0) {
                      snap.originAgreeCount = matchedParent.agreeCount;
                      snap.originHasAgree = matchedParent.isAgreed;
                    }
                  } else if (snap.originAuthorName.length === 0) {
                    snap.originIsThread = true;
                    snap.originPid = detail.mainPostId;
                    snap.originAuthorName = detail.author.displayName;
                    snap.originAuthorAvatar = detail.author.portraitUrl;
                    snap.originContent = MyListVM.stripReplyPrefix(detail.title);
                    snap.originAgreeCount = detail.agreeCount;
                    snap.originHasAgree = detail.isAgreed;
                  }
                }
              }
            }
          } else {
            const detail: ThreadDetail | undefined = await loadDetail(item.tid, item.pid);
            if (this.disposed || request !== this.replyRequest || owner !== authSession.sessionKey()) { return; }
            if (detail !== undefined) {
              snap.originIsThread = true;
              snap.originPid = detail.mainPostId;
              snap.originAuthorName = detail.author.displayName;
              snap.originAuthorAvatar = detail.author.portraitUrl;
              snap.originAgreeCount = detail.agreeCount;
              snap.originHasAgree = detail.isAgreed;
              snap.forumName = detail.forumName;
              snap.forumAvatar = detail.forumAvatar;
              const cleanedTitle: string = MyListVM.stripReplyPrefix(detail.title);
              snap.originContent = cleanedTitle;
              const firstFloor: PostItem | undefined = detail.posts.find((p: PostItem): boolean => p.floor === 1);
              if (firstFloor !== undefined) {
                if (snap.originContent.length === 0) {
                  snap.originContent = MyListVM.summarizePieces(firstFloor.contents);
                }
                let imgCount: number = 0;
                for (const piece of firstFloor.contents) {
                  if (piece.kind !== ContentKind.IMAGE) { continue; }
                  const url: string = piece.imageUrl.length > 0 ? piece.imageUrl : piece.originImageUrl;
                  if (url.length > 0) {
                    if (snap.coverUrl.length === 0) { snap.coverUrl = url; }
                    imgCount++;
                  }
                }
                snap.imageCount = imgCount;
              }
              const myPost: PostItem | undefined = detail.posts.find((p: PostItem): boolean => p.pid === item.pid);
              if (myPost !== undefined) {
                snap.myAgreeCount = myPost.agreeCount;
                snap.myHasAgree = myPost.isAgreed;
              }
            }
          }
          recordForum(item.forumId, snap.forumName, snap.forumAvatar);
          MyListVM.replyContextCache.set(`${owner}:${item.key}`, snap);
          this.applyReplySnapshot(item, snap);
          if (snap.forumName.length > 0 || snap.forumAvatar.length > 0) {
            for (const sibling of this.items) {
              if (sibling.forumId === item.forumId && item.forumId > 0) {
                if (snap.forumName.length > 0 && sibling.forumName.length === 0) { sibling.forumName = snap.forumName; }
                if (snap.forumAvatar.length > 0 && sibling.forumAvatar.length === 0) { sibling.forumAvatar = snap.forumAvatar; }
              }
            }
          }
          this.refreshItems();
        } catch {
          // 单条补齐失败保留基础展示，不阻断其它条目
        }
      }
    };
    const workers: Promise<void>[] = [];
    const poolSize: number = Math.min(3, targets.length);
    for (let i: number = 0; i < poolSize; i++) {
      workers.push(worker());
    }
    await Promise.all(workers);
  }

  /** 正在重取的吧（图片加载失败自愈用，避免同一吧并发重取） */
  private retrying: Set<string> = new Set<string>();

  private async resolveAvatars(context: common.UIAbilityContext): Promise<void> {
    const needs: ForumAvatarNeed[] = [];
    for (const item of this.items) {
      if (item.forumName.length === 0 || item.forumAvatar.length > 0) { continue; }
      // 收藏条目自带 fid；历史条目没有，退到会话内记住的映射。都没有就按吧名查。
      const known: number = item.forumId > 0 ? item.forumId : getForumAvatarId(item.forumName);
      needs.push(new ForumAvatarNeed(item.forumName, known));
    }
    if (needs.length === 0) {
      this.refreshItems();
      return;
    }
    try {
      const device: TiebaDevice = await DeviceIdentity.ensure(context);
      const session = authSession.session();
      const plan: ForumAvatarBackfillPlan = new ForumAvatarBackfillPlan();
      plan.label = 'MyListVM';
      // 首屏 20 条以内：与 MAX_AVATAR_FETCH 一致
      plan.maxFetch = MyListVM.MAX_AVATAR_FETCH;
      plan.stopped = (): boolean => this.disposed;
      // getforumdetail 优先、frs/page 回退，收敛在接口层（耗时由那里打点）。
      plan.fetch = async (name: string, forumId: number): Promise<string> =>
        this.forumApi.fetchForumAvatar(device, session, name, forumId, 'mylist');
      plan.apply = (name: string, _forumId: number, url: string): void => {
        warmLocalForumAvatar(context, name, url);
        this.applyAvatar(name, url);
      };
      await backfillForumAvatars(needs, plan);
      this.refreshItems();
    } catch (err) {
      // 设备指纹/会话失败就算了：列表照常显示，头像用首字占位
    }
  }

  /**
   * 图片加载失败后的自愈：丢掉落盘 URL 与进程内缓存，重新取一次。落盘 URL 在 TTL 内不请求，但
   * 服务端签名可能提前失效；没有这条“作废并重取”的路，那一行会一直停在文字兜底（文档 §1.3）。
   * 同一吧在途时不重入，避免图片反复失败把请求打爆。
   */
  async retryAvatar(context: common.UIAbilityContext, forumName: string): Promise<void> {
    const name: string = forumName.trim();
    if (name.length === 0 || this.disposed || this.retrying.has(name)) {
      return;
    }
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
      const device: TiebaDevice = await DeviceIdentity.ensure(context);
      const known: number = getForumAvatarId(name);
      const avatar: string = await this.forumApi.fetchForumAvatar(device, authSession.session(), name, known, 'mylist-retry');
      if (this.disposed || avatar.length === 0) {
        return;
      }
      putForumAvatar(name, avatar, known);
      warmLocalForumAvatar(context, name, avatar);
      this.applyAvatar(name, avatar);
    } catch (err) {
      hilog.info(0x0000, 'MyListVM', 'avatar retry %{public}s threw %{public}s', name, (err as Error).message);
    } finally {
      this.retrying.delete(name);
    }
  }

  /** 把一个吧的头像写进所有同名行并立刻整体替换 `items`（触发刷新；逐条上屏用） */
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

  /** 整体替换 `items` 触发刷新（保序）。 */
  private refreshItems(): void {
    const next: MyListItem[] = [];
    for (const item of this.items) {
      next.push(item);
    }
    this.items = next;
  }

  /**
   * 真实 uid（`User.id`）。优先用 `authSession.snapshot.uid`（“我的”页显示的就是它）；它是**异步**
   * 回填的，为 0 时退到 pb 资料通道现取一次（与 `MineProbe` 同路径）。
   */
  private async resolveUid(context: common.UIAbilityContext, session: TiebaSession): Promise<number> {
    const snapshotUid: number = authSession.snapshot.uid;
    if (snapshotUid > 0) {
      return snapshotUid;
    }
    const base: UserProfileInfo = await this.userApi.fetchUserInfo(session);
    const device: TiebaDevice = await DeviceIdentity.ensure(context);
    const self: UserProfileInfo | undefined =
      await this.userApi.fetchSelfProfile(session, device, base.portrait);
    return self === undefined ? 0 : self.uid;
  }

  private static fromStored(list: StoredThread[]): MyListItem[] {
    const out: MyListItem[] = [];
    const nowMs: number = Date.now();
    for (const it of list) {
      const row: MyListItem = new MyListItem();
      row.tid = it.tid;
      row.title = it.title.length > 0 ? it.title : `帖子 ${it.tid}`;
      row.authorName = it.authorName;
      row.forumName = it.forumName;
      row.coverUrl = it.coverUrl;
      row.coverIsGif = it.coverIsGif;
      row.imageCount = it.imageCount > 0 ? it.imageCount : (it.coverUrl.length > 0 ? 1 : 0);
      row.replyCount = it.replyNum;
      row.postedTime = formatFeedTime(it.createTimeMs, nowMs);
      row.isDeleted = it.isDeleted;
      row.meta = it.authorName.length > 0 ? `${it.authorName}  ${it.replyNum} 回复`
        : `${it.replyNum} 回复`;
      out.push(row);
    }
    return out;
  }

  private static fromUserPosts(list: UserPostItem[], isThread: boolean): MyListItem[] {
    const out: MyListItem[] = [];
    const nowMs: number = Date.now();
    for (const it of list) {
      const row: MyListItem = new MyListItem();
      row.tid = it.tid;
      row.pid = it.pid;
      row.key = isThread ? String(it.tid) : userReplyKey(it);
      row.pieces = it.pieces;
      row.isComment = !isThread && it.isComment;
      // 回复正文与来源帖标题分开，不把正文伪装成标题。
      row.title = isThread ? it.title : MyListVM.stripReplyPrefix(it.title);
      row.originIsThread = !row.isComment;
      row.originContent = row.title;
      const trimmedSummary: string = it.threadSummary.trim();
      row.threadSummary = trimmedSummary.length > 0 && trimmedSummary !== row.title.trim() ? trimmedSummary : '';
      row.content = it.content;
      row.authorName = it.authorName;
      row.forumName = it.forumName;
      row.forumId = it.forumId;
      row.postedTime = formatFeedTime(it.createTimeMs, nowMs);
      row.images = it.images;
      row.originImages = it.originImages;
      row.agreeCount = it.agreeNum;
      row.replyCount = it.replyNum;
      row.shareCount = it.shareNum;
      if (!isThread && it.images.length > 0) {
        row.coverUrl = it.images[0];
        row.imageCount = it.images.length;
      }
      const parts: string[] = [];
      if (isThread && it.authorName.length > 0) {
        parts.push(it.authorName);
      }
      if (isThread && it.replyNum > 0) {
        parts.push(`${it.replyNum} 回复`);
      }
      const timeText: string = row.postedTime;
      if (timeText.length > 0) {
        parts.push(timeText);
      }
      row.meta = parts.join('  ');
      row.hideFromProfile = isThread && it.hideFromProfile;
      out.push(row);
    }
    return out;
  }
}

interface ForumMetaCache {
  name: string;
  avatar: string;
}

class ReplyContextSnapshot {
  parentPid: number = 0;
  originPid: number = 0;
  originIsThread: boolean = true;
  originAuthorName: string = '';
  originAuthorAvatar: string = '';
  originContent: string = '';
  coverUrl: string = '';
  imageCount: number = 0;
  originAgreeCount: number = -1;
  originHasAgree: boolean = false;
  myAgreeCount: number = -1;
  myHasAgree: boolean = false;
  forumName: string = '';
  forumAvatar: string = '';
}
