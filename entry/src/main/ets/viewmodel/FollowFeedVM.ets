/** 关注流轮换关注用户的发帖来源，首个有帖响应即可展示，慢来源随后追加；显式刷新接管旧请求。 */
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { ThreadBrief, appendTimeSortedBatch, sortThreadsByTimeDesc } from '../model/ThreadList';
import { DirectoryUser } from '../model/PageDirectory';
import { UserPostItem } from '../model/MyContent';
import { portraitUrl } from '../model/ThreadDetail';
import { DirectoryResponse, ForumApi } from '../api/ForumApi';
import { UserApi, UserPostsResponse } from '../api/UserApi';
import { DeviceIdentity } from '../utils/DeviceIdentity';
import { TiebaDevice, TiebaSession } from '../net/TiebaParams';
import { authSession } from '../auth/AuthSession';

const SOURCE_PICK: number = 6;
const TAKE_PER_USER: number = 8;
const REQUEST_PAGE_SIZE: number = 20;
const MAX_FOLLOWING_PAGES: number = 5;

class FollowSource {
  user: DirectoryUser;
  nextPage: number = 1;
  hasMore: boolean = true;
  error: string = '';

  constructor(user: DirectoryUser) { this.user = user; }
}

/** 在途结果只属于本次请求，不能提前覆盖已展示内容的分页状态。 */
class FollowBatch {
  sources: FollowSource[];
  pages: ThreadBrief[][] = [];
  seen: Set<number> = new Set<number>();
  okCount: number = 0;
  committed: boolean = false;

  constructor(sources: FollowSource[], current: ThreadBrief[]) {
    this.sources = sources;
    for (const item of current) { this.seen.add(item.tid); }
    for (let i: number = 0; i < sources.length; i++) { this.pages.push([]); }
  }

  errorText(): string {
    for (const source of this.sources) {
      if (source.error.length > 0) { return source.error; }
    }
    return '';
  }
}

/** 前台等待与网络收尾分离；首批可见、被接管或失败时均能结束等待。 */
class FollowRefresh {
  ready: Promise<void>;
  private resolveReady: () => void = (): void => {};
  private released: boolean = false;

  constructor() {
    this.ready = new Promise<void>((resolve: () => void): void => { this.resolveReady = resolve; });
  }

  release(): void {
    if (this.released) { return; }
    this.released = true;
    this.resolveReady();
  }
}

function shuffleUids(items: number[]): number[] {
  const result: number[] = items.slice();
  for (let i: number = result.length - 1; i > 0; i--) {
    const j: number = Math.floor(Math.random() * (i + 1));
    const tmp: number = result[i];
    result[i] = result[j];
    result[j] = tmp;
  }
  return result;
}

function userPostToThreadBrief(post: UserPostItem, user: DirectoryUser): ThreadBrief {
  const item: ThreadBrief = new ThreadBrief();
  item.tid = post.tid;
  item.title = post.title;
  item.summary = post.content;
  item.authorId = user.uid;
  item.authorName = post.authorName.trim().length > 0 ? post.authorName : user.name;
  item.authorAvatar = user.avatar.trim().length > 0
    ? user.avatar
    : (post.authorPortrait.trim().length > 0 ? portraitUrl(post.authorPortrait) : '');
  item.sourceForum = post.forumName;
  item.sourceForumId = post.forumId;
  item.replyCount = post.replyNum > 0 ? post.replyNum : 0;
  item.agreeCount = post.agreeNum > 0 ? post.agreeNum : 0;
  item.shareCount = post.shareNum > 0 ? post.shareNum : 0;
  item.images = post.images.slice();
  item.coverImage = post.images.length > 0 ? post.images[0] : '';
  item.lastTimeMs = post.createTimeMs;
  item.postedMs = post.createTimeMs;
  return item;
}

@ObservedV2
export class FollowFeedVM {
  @Trace loading: boolean = false;
  @Trace loadedOnce: boolean = false;
  @Trace errorText: string = '';
  @Trace needLogin: boolean = false;
  @Trace followedCount: number = 0;
  @Trace sourceCount: number = 0;
  @Trace threads: ThreadBrief[] = [];
  @Trace loadingMore: boolean = false;
  @Trace hasMore: boolean = false;
  @Trace loadMoreError: string = '';

  private forumApi: ForumApi = new ForumApi();
  private userApi: UserApi = new UserApi();
  private sources: FollowSource[] = [];
  /** 仅保存当前关注用户池的轮换次序（按 uid）；成功一轮才移尾，换号即清空，不落盘。 */
  private sourceOrder: number[] = [];
  private loadToken: number = 0;
  private activeRefresh: FollowRefresh | undefined = undefined;
  private account: string = authSession.sessionKey();

  private current(token: number): boolean {
    return token === this.loadToken && this.account === authSession.sessionKey();
  }

  resetAccount(): void {
    this.loadToken++; this.account = authSession.sessionKey();
    this.activeRefresh?.release(); this.activeRefresh = undefined;
    this.loading = false; this.loadingMore = false; this.loadedOnce = false;
    this.threads = []; this.hasMore = false; this.errorText = ''; this.loadMoreError = '';
    this.sources = []; this.sourceOrder = []; this.followedCount = 0; this.sourceCount = 0;
    this.needLogin = !authSession.isLoggedIn();
  }

  private syncAccount(): void {
    if (this.account !== authSession.sessionKey()) { this.resetAccount(); }
  }

  private nextSourceOrder(uids: number[]): number[] {
    const available: Set<number> = new Set<number>(uids);
    const previous: Set<number> = new Set<number>(this.sourceOrder);
    const added: number[] = uids.filter((uid: number): boolean => !previous.has(uid));
    return shuffleUids(added).concat(
      this.sourceOrder.filter((uid: number): boolean => available.has(uid)));
  }

  load(context: common.UIAbilityContext, refresh: boolean = false): Promise<void> {
    this.syncAccount();
    if (!refresh && (this.loading || this.loadingMore)) { return Promise.resolve(); }
    if (!authSession.isLoggedIn()) { this.resetAccount(); return Promise.resolve(); }
    const token: number = ++this.loadToken;
    this.activeRefresh?.release();
    const work: FollowRefresh = new FollowRefresh();
    this.activeRefresh = work;
    this.needLogin = false;
    this.loading = true;
    this.loadingMore = false;
    this.errorText = '';
    void this.runLoad(context, token, work);
    return work.ready;
  }

  private async fetchFollowingUsers(device: TiebaDevice, session: TiebaSession,
    selfUid: number, token: number): Promise<DirectoryUser[]> {
    const users: DirectoryUser[] = [];
    const seen: Set<number> = new Set<number>();
    let page: number = 1;
    let hasMore: boolean = true;
    while (hasMore && page <= MAX_FOLLOWING_PAGES) {
      const response: DirectoryResponse = await this.forumApi.fetchDirectory(
        device, session, 'following', selfUid, page);
      if (!this.current(token)) { return []; }
      if (!response.ok) {
        if (page === 1) {
          throw new Error(response.describeFailure() || '关注列表读取失败');
        }
        break;
      }
      for (const user of response.data.users) {
        if (user.uid > 0 && !seen.has(user.uid)) {
          seen.add(user.uid);
          users.push(user);
        }
      }
      hasMore = response.data.hasMore && response.data.users.length > 0;
      page++;
    }
    return users;
  }

  private async runLoad(context: common.UIAbilityContext, token: number, work: FollowRefresh): Promise<void> {
    const started: number = Date.now();
    try {
      const device: TiebaDevice = await DeviceIdentity.ensure(context);
      if (!this.current(token)) { return; }
      let selfUid: number = authSession.snapshot.uid;
      if (selfUid <= 0) {
        await authSession.refreshProfile(context, false);
        if (!this.current(token)) { return; }
        selfUid = authSession.snapshot.uid;
      }
      if (selfUid <= 0) {
        this.errorText = '账号信息尚未就绪，请稍后重试';
        return;
      }
      const session: TiebaSession = authSession.session();
      const users: DirectoryUser[] = await this.fetchFollowingUsers(device, session, selfUid, token);
      if (!this.current(token)) { return; }
      const directoryMs: number = Date.now() - started;
      if (users.length === 0) {
        this.threads = []; this.sources = []; this.sourceOrder = [];
        this.followedCount = 0; this.sourceCount = 0; this.hasMore = false;
        this.loadMoreError = ''; this.loadedOnce = true;
        return;
      }
      const userMap: Map<number, DirectoryUser> = new Map<number, DirectoryUser>();
      const uids: number[] = [];
      for (const user of users) {
        userMap.set(user.uid, user);
        uids.push(user.uid);
      }
      const order: number[] = this.nextSourceOrder(uids);
      const pickedUids: number[] = order.slice(0, SOURCE_PICK);
      const sources: FollowSource[] = [];
      for (const uid of pickedUids) {
        const user: DirectoryUser | undefined = userMap.get(uid);
        if (user !== undefined) { sources.push(new FollowSource(user)); }
      }
      const batch: FollowBatch = new FollowBatch(sources, []);
      await this.fetchBatch(device, session, batch, token, (index: number): void => {
        const page: ThreadBrief[] = batch.pages[index];
        if (page.length > 0) {
          if (!batch.committed) {
            this.commitRefresh(batch, order, users.length);
            this.threads = sortThreadsByTimeDesc(page);
            // 先设置后台忙状态，避免首批结束时触底重复读取尚未返回的来源。
            this.loadingMore = true;
            this.loading = false;
            hilog.info(0x0000, 'FollowFeedVM',
              'refresh first rows=%{public}d directoryMs=%{public}d ms=%{public}d',
              page.length, directoryMs, Date.now() - started);
            work.release();
          } else {
            this.threads = appendTimeSortedBatch(this.threads, page);
          }
        }
        if (batch.committed) {
          this.loadMoreError = batch.errorText();
          this.updateHasMore();
        }
      });
      if (!this.current(token)) { return; }
      if (!batch.committed && batch.okCount !== sources.length) {
        // 没有可展示帖子且读取不完整，不能把部分空结果当作已确认空列表。
        this.errorText = batch.errorText() || '关注的人发帖读取失败，请重试';
        return;
      }
      if (!batch.committed) {
        this.commitRefresh(batch, order, users.length);
        this.threads = [];
      }
      this.loadMoreError = batch.errorText();
      this.updateHasMore();
      hilog.info(0x0000, 'FollowFeedVM',
        'refresh followedUsers=%{public}d sources=%{public}d threads=%{public}d ms=%{public}d',
        users.length, sources.length, this.threads.length, Date.now() - started);
    } catch (err) {
      if (this.current(token)) {
        const message: string = `加载失败：${(err as Error).message}`;
        if (this.loading) { this.errorText = message; } else { this.loadMoreError = message; }
      }
    } finally {
      if (token === this.loadToken) {
        this.loading = false; this.loadingMore = false; this.syncAccount();
      }
      if (this.activeRefresh === work) { this.activeRefresh = undefined; }
      work.release();
    }
  }

  private commitRefresh(batch: FollowBatch, order: number[], followedCount: number): void {
    batch.committed = true;
    this.sources = batch.sources;
    this.sourceOrder = order.slice(batch.sources.length).concat(order.slice(0, batch.sources.length));
    this.followedCount = followedCount; this.sourceCount = batch.sources.length;
    this.loadedOnce = true; this.errorText = ''; this.loadMoreError = '';
  }

  async loadMore(context: common.UIAbilityContext, retry: boolean = false): Promise<void> {
    this.syncAccount();
    if (this.loading || this.loadingMore || !this.hasMore || !authSession.isLoggedIn()) { return; }
    if (this.loadMoreError.length > 0 && !retry) { return; }
    const failed: FollowSource[] = this.sources.filter((source: FollowSource): boolean =>
      source.hasMore && (source.error ?? '').length > 0);
    const pending: FollowSource[] = retry && failed.length > 0 ? failed :
      this.sources.filter((source: FollowSource): boolean => source.hasMore);
    if (pending.length === 0) { this.updateHasMore(); return; }
    this.loadingMore = true;
    this.loadMoreError = '';
    const token: number = ++this.loadToken;
    try {
      const device: TiebaDevice = await DeviceIdentity.ensure(context);
      if (!this.current(token)) { return; }
      const batch: FollowBatch = new FollowBatch(pending, this.threads);
      await this.fetchBatch(device, authSession.session(), batch, token, (index: number): void => {
        if (batch.pages[index].length > 0) {
          this.threads = appendTimeSortedBatch(this.threads, batch.pages[index]);
        }
        this.loadMoreError = batch.errorText();
        this.updateHasMore();
      });
      if (!this.current(token)) { return; }
      this.loadMoreError = batch.errorText();
      this.updateHasMore();
    } catch (err) {
      if (this.current(token)) { this.loadMoreError = `加载失败：${(err as Error).message}`; }
    } finally {
      if (token === this.loadToken) { this.loadingMore = false; this.syncAccount(); }
    }
  }

  private async fetchBatch(device: TiebaDevice, session: TiebaSession, batch: FollowBatch,
    token: number, onSettled: (index: number) => void): Promise<void> {
    const tasks: Promise<void>[] = [];
    for (let i: number = 0; i < batch.sources.length; i++) {
      tasks.push(this.fetchSourcePage(device, session, batch, i, token, onSettled));
    }
    await Promise.all(tasks);
  }

  /** 先对整页过滤和去重，再限额；页首重复不能遮掉其后的新帖子。 */
  private takeThreads(posts: UserPostItem[], user: DirectoryUser, displayed: Set<number>): ThreadBrief[] {
    const seen: Set<number> = new Set<number>();
    const result: ThreadBrief[] = [];
    for (const post of posts) {
      if (post.tid <= 0 || displayed.has(post.tid) || seen.has(post.tid)) { continue; }
      seen.add(post.tid);
      result.push(userPostToThreadBrief(post, user));
      if (result.length === TAKE_PER_USER) { break; }
    }
    return result;
  }

  private async fetchSourcePage(device: TiebaDevice, session: TiebaSession, batch: FollowBatch,
    index: number, token: number, onSettled: (index: number) => void): Promise<void> {
    const source: FollowSource = batch.sources[index];
    const requested: number = source.nextPage;
    const started: number = Date.now();
    try {
      const response: UserPostsResponse = await this.userApi.fetchPublicUserPosts(
        device, session, source.user.uid, 1, requested, REQUEST_PAGE_SIZE);
      if (!this.current(token)) { return; }
      if (!response.ok) { source.error = response.describeFailure(); return; }
      const taken: ThreadBrief[] = this.takeThreads(response.data, source.user, batch.seen);
      batch.okCount++;
      source.error = '';
      source.hasMore = response.hasMore && taken.length > 0;
      source.nextPage = requested + 1;
      for (const item of taken) {
        batch.seen.add(item.tid);
      }
      batch.pages[index] = taken;
    } catch (err) {
      if (this.current(token)) { source.error = `加载失败：${(err as Error).message}`; }
    } finally {
      if (this.current(token)) {
        onSettled(index);
        hilog.info(0x0000, 'FollowFeedVM',
          'source slot=%{public}d uid=%{public}d page=%{public}d rows=%{public}d failed=%{public}s ms=%{public}d',
          index, source.user.uid, requested, batch.pages[index].length, String(source.error.length > 0),
          Date.now() - started);
      }
    }
  }

  private updateHasMore(): void {
    this.hasMore = this.sources.some((source: FollowSource): boolean => source.hasMore);
  }
}
