/**
 * 发帖页的选项数据：关注的吧、最近逛过的吧（融合帖子历史与吧页足迹、按时间倒序去重、补齐关注信息）、
 * 吧搜索分页、热门话题与本地文件缓存 + 快慢分流高并发吧头像补图队列。只做数据，不涉及布局。
 */
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { ForumApi } from '../api/ForumApi';
import { SearchApi } from '../api/SearchApi';
import { authSession } from '../auth/AuthSession';
import { FORUM_AVATAR_URL_TTL_MS } from '../model/CachePolicy';
import { FollowForumItem } from '../model/FollowForum';
import {
  forgetCachedForumAvatar, getCachedForumAvatarUrl, getForumAvatar,
  getForumAvatarId, isForumAvatarUrlExpired, putForumAvatar, recordFetchedForumAvatar
} from '../model/ForumAvatarStore';
import { ForumSearchItem } from '../model/ForumSearch';
import { HotTopicItem } from '../model/HotTopic';
import { TiebaDevice } from '../net/TiebaParams';
import { BrowseItem, ForumVisitItem, loadBrowseHistory, loadForumVisits } from '../utils/BrowseHistory';
import { DeviceIdentity } from '../utils/DeviceIdentity';
import {
  evictLocalForumAvatar, lookupLocalForumAvatar, warmLocalForumAvatar, warmLocalForumAvatarIndex
} from '../utils/ForumAvatarDiskCache';
import { flushForumAvatarCache } from '../utils/ForumAvatarPrefs';
import { cachedForumId, readFollowForumsShared } from './ForumReadCache';

/** 总反查并发上限（对齐 HttpClient 每 host 8 连接上限，慢速无 fid 的 frs/page 限 4 并发）。 */
const AVATAR_CONCURRENCY: number = 8;
const SLOW_FRS_MAX_CONCURRENCY: number = 4;
/** 真实毫秒级时间戳下限（避免把测试里的合成小时间戳误判为过期）。 */
const REAL_EPOCH_MS_FLOOR: number = 1_000_000_000_000;

export class ComposeForumOption {
  id: number = 0;
  name: string = '';
  avatar: string = '';
  level: number = 0;
  followers: string = '';
  posts: string = '';
  source: string = '';
  /** 最近一次浏览该吧的时间戳（仅「最近在逛」携带，用于判定历史头像 URL 是否超过 6 小时 TTL）。 */
  lastVisitMs: number = 0;
  /** 该条目是否已经命中新鲜关注列表（关注的吧每次由 forumGuide 拿到新鲜头像）。 */
  fromFollow: boolean = false;

  static copy(src: ComposeForumOption): ComposeForumOption {
    const out: ComposeForumOption = new ComposeForumOption();
    out.id = src.id;
    out.name = src.name;
    out.avatar = src.avatar;
    out.level = src.level;
    out.followers = src.followers;
    out.posts = src.posts;
    out.source = src.source;
    out.lastVisitMs = src.lastVisitMs;
    out.fromFollow = src.fromFollow;
    return out;
  }
}

class AvatarTask {
  name: string = '';
  forumId: number = 0;
  gen: number = 0;
}

export function composeFollowOptions(items: FollowForumItem[]): ComposeForumOption[] {
  return items.map((item: FollowForumItem): ComposeForumOption => {
    const out = new ComposeForumOption();
    out.id = item.fid; out.name = item.fname; out.avatar = item.avatar ?? ''; out.level = item.level;
    out.followers = item.concernNum; out.posts = item.postNum; out.source = '你的关注';
    out.fromFollow = true;
    return out;
  }).filter((item: ComposeForumOption): boolean => item.name.length > 0);
}

export function composeRecentOptions(items: BrowseItem[], followed: ComposeForumOption[],
  visits: ForumVisitItem[] = []): ComposeForumOption[] {
  class RecentSeed {
    name: string = '';
    avatar: string = '';
    timeMs: number = 0;
  }
  const seeds: RecentSeed[] = [];
  for (const item of items) {
    const name: string = item.forumName.trim();
    if (item.isDeleted || name.length === 0) { continue; }
    const seed: RecentSeed = new RecentSeed();
    seed.name = name;
    seed.avatar = item.forumAvatar ?? '';
    seed.timeMs = item.timeMs;
    seeds.push(seed);
  }
  for (const visit of visits) {
    const name: string = visit.forumName.trim();
    if (name.length === 0) { continue; }
    const seed: RecentSeed = new RecentSeed();
    seed.name = name;
    seed.avatar = visit.avatar ?? '';
    seed.timeMs = visit.timeMs;
    seeds.push(seed);
  }
  seeds.sort((a: RecentSeed, b: RecentSeed): number => b.timeMs - a.timeMs);

  const result: ComposeForumOption[] = [];
  const byName: Map<string, ComposeForumOption> = new Map<string, ComposeForumOption>();
  const nowMs: number = Date.now();
  const validAvatar = (url: string): string => {
    const trimmed: string = (url ?? '').trim();
    return trimmed.length > 0 && !isForumAvatarUrlExpired(trimmed, nowMs) ? trimmed : '';
  };
  for (const item of seeds) {
    const existing: ComposeForumOption | undefined = byName.get(item.name);
    if (existing !== undefined) {
      if (existing.avatar.length === 0) {
        const borrowed: string = validAvatar(item.avatar);
        if (borrowed.length > 0) { existing.avatar = borrowed; }
      }
      continue;
    }
    const match = followed.find((value: ComposeForumOption): boolean => value.name === item.name);
    const option = new ComposeForumOption();
    option.id = match?.id ?? 0;
    option.name = item.name;
    const matchAvatar: string = match !== undefined ? validAvatar(match.avatar) : '';
    option.avatar = matchAvatar || validAvatar(item.avatar);
    option.level = match?.level ?? 0;
    option.followers = match?.followers ?? '';
    option.posts = match?.posts ?? '';
    option.source = '最近在逛';
    option.lastVisitMs = item.timeMs;
    option.fromFollow = matchAvatar.length > 0;
    byName.set(item.name, option);
    result.push(option);
  }
  return result;
}

export function composeQuickForumOptions(recent: ComposeForumOption[], followed: ComposeForumOption[],
  limit: number = 12): ComposeForumOption[] {
  const result: ComposeForumOption[] = [];
  const seen: Set<string> = new Set<string>();
  const append = (list: ComposeForumOption[]): void => {
    for (const item of list) {
      const name: string = item.name.trim();
      if (name.length === 0 || seen.has(name)) { continue; }
      seen.add(name);
      result.push(item);
      if (result.length >= limit) { return; }
    }
  };
  append(recent);
  if (result.length < limit) { append(followed); }
  return result;
}

/**
 * 解析吧头像：
 * 0. 优先命中本地落盘图片文件（`file://`，7 天有效，彻底免疫 `?tbpicau=` 6 小时签名过期，0 网络请求）；
 * 1. 其次命中本会话内存与 6 小时 TTL 落盘新鲜 URL（并在后台顺手落盘为本地文件）；
 * 2. 对「最近在逛」中超过 6 小时的旧历史记录 URL 主动判过期丢弃，交由反查队列重取。
 */
function resolveFreshAvatar(context: common.UIAbilityContext | undefined, option: ComposeForumOption,
  nowMs: number, dropStaleHistory: boolean): string {
  const localFile: string = lookupLocalForumAvatar(context, option.name);
  if (localFile.length > 0) { return localFile; }
  const mem: string = getForumAvatar(option.name);
  if (mem.length > 0 && !isForumAvatarUrlExpired(mem, nowMs)) {
    warmLocalForumAvatar(context, option.name, mem);
    return mem;
  }
  const disk: string = getCachedForumAvatarUrl(option.name, nowMs, FORUM_AVATAR_URL_TTL_MS);
  if (disk.length > 0 && !isForumAvatarUrlExpired(disk, nowMs)) {
    warmLocalForumAvatar(context, option.name, disk);
    return disk;
  }
  const current: string = (option.avatar ?? '').trim();
  if (current.length === 0 || isForumAvatarUrlExpired(current, nowMs)) { return ''; }
  if (dropStaleHistory && !option.fromFollow && option.source === '最近在逛' &&
    option.lastVisitMs >= REAL_EPOCH_MS_FLOOR && nowMs - option.lastVisitMs > FORUM_AVATAR_URL_TTL_MS) {
    return '';
  }
  if (current.startsWith('http')) {
    warmLocalForumAvatar(context, option.name, current);
  }
  return current;
}

@ObservedV2
export class ComposeOptionsVM {
  @Trace recent: ComposeForumOption[] = [];
  @Trace followed: ComposeForumOption[] = [];
  @Trace quickForums: ComposeForumOption[] = [];
  @Trace forumsLoading: boolean = false;
  @Trace forumError: string = '';
  @Trace forumTab: number = 0;
  @Trace query: string = '';
  @Trace searchRows: ComposeForumOption[] = [];
  @Trace searchLoading: boolean = false;
  @Trace searchError: string = '';
  @Trace searched: boolean = false;
  @Trace searchMore: boolean = false;
  @Trace topics: HotTopicItem[] = [];
  @Trace topicsLoading: boolean = false;
  @Trace topicError: string = '';
  private alive: boolean = true;
  private forumEpoch: number = 0;
  private forumsLoadedOwner: string = '';
  private searchEpoch: number = 0;
  private topicEpoch: number = 0;
  private avatarGen: number = 0;
  private searchPage: number = 0;
  private forumApi: ForumApi = new ForumApi();
  private searchApi: SearchApi = new SearchApi();
  private context: common.UIAbilityContext | undefined = undefined;
  private fastQueue: AvatarTask[] = [];
  private slowQueue: AvatarTask[] = [];
  private avatarQueuedOrDone: Set<string> = new Set<string>();
  private avatarFailedOnce: Set<string> = new Set<string>();
  private avatarWorkers: number = 0;
  private slowWorkers: number = 0;
  private flushedAnyFetched: boolean = false;
  private cachedDevice: TiebaDevice | undefined = undefined;
  private retryingAvatars: Set<string> = new Set<string>();

  dispose(): void {
    this.alive = false;
    this.forumEpoch++;
    this.searchEpoch++;
    this.topicEpoch++;
    this.avatarGen++;
    this.fastQueue = [];
    this.slowQueue = [];
    this.avatarQueuedOrDone.clear();
    this.avatarFailedOnce.clear();
    this.retryingAvatars.clear();
  }

  /** 若当前账号下已加载或正在加载吧列表则直接复用，避免打开面板时重复 IO 与打断后台预热。 */
  ensureForumsLoaded(context: common.UIAbilityContext): void {
    const owner: string = authSession.sessionKey();
    if ((this.forumsLoading || this.recent.length > 0 || this.followed.length > 0) &&
      this.forumsLoadedOwner === owner && this.forumError.length === 0) {
      this.context = context;
      return;
    }
    void this.loadForums(context);
  }

  private hydrateLocalMeta(list: ComposeForumOption[], nowMs: number, dropStaleHistory: boolean): ComposeForumOption[] {
    return list.map((item: ComposeForumOption): ComposeForumOption => {
      const id: number = item.id > 0 ? item.id : (cachedForumId(item.name) || getForumAvatarId(item.name));
      const avatar: string = resolveFreshAvatar(this.context, item, nowMs, dropStaleHistory);
      if (id === item.id && avatar === item.avatar) { return item; }
      const copy: ComposeForumOption = ComposeForumOption.copy(item);
      copy.id = id;
      copy.avatar = avatar;
      return copy;
    });
  }

  private applyAvatarToList(list: ComposeForumOption[], forumName: string, url: string): ComposeForumOption[] | undefined {
    let changed: boolean = false;
    const next: ComposeForumOption[] = list.map((item: ComposeForumOption): ComposeForumOption => {
      if (item.name !== forumName || item.avatar === url) { return item; }
      const copy: ComposeForumOption = ComposeForumOption.copy(item);
      copy.avatar = url;
      changed = true;
      return copy;
    });
    return changed ? next : undefined;
  }

  private applyAvatar(forumName: string, url: string): void {
    if (!this.alive || url.length === 0) { return; }
    const nextRecent: ComposeForumOption[] | undefined = this.applyAvatarToList(this.recent, forumName, url);
    if (nextRecent !== undefined) { this.recent = nextRecent; }
    const nextFollowed: ComposeForumOption[] | undefined = this.applyAvatarToList(this.followed, forumName, url);
    if (nextFollowed !== undefined) { this.followed = nextFollowed; }
    if (nextRecent !== undefined || nextFollowed !== undefined) {
      this.quickForums = composeQuickForumOptions(this.recent, this.followed);
    }
    const nextSearch: ComposeForumOption[] | undefined = this.applyAvatarToList(this.searchRows, forumName, url);
    if (nextSearch !== undefined) { this.searchRows = nextSearch; }
  }

  private clearAvatar(forumName: string): void {
    if (!this.alive) { return; }
    const clearIn = (list: ComposeForumOption[]): ComposeForumOption[] | undefined => {
      let changed: boolean = false;
      const next: ComposeForumOption[] = list.map((item: ComposeForumOption): ComposeForumOption => {
        if (item.name !== forumName || item.avatar.length === 0) { return item; }
        const copy: ComposeForumOption = ComposeForumOption.copy(item);
        copy.avatar = '';
        changed = true;
        return copy;
      });
      return changed ? next : undefined;
    };
    const nextRecent: ComposeForumOption[] | undefined = clearIn(this.recent);
    if (nextRecent !== undefined) { this.recent = nextRecent; }
    const nextFollowed: ComposeForumOption[] | undefined = clearIn(this.followed);
    if (nextFollowed !== undefined) { this.followed = nextFollowed; }
    if (nextRecent !== undefined || nextFollowed !== undefined) {
      this.quickForums = composeQuickForumOptions(this.recent, this.followed);
    }
    const nextSearch: ComposeForumOption[] | undefined = clearIn(this.searchRows);
    if (nextSearch !== undefined) { this.searchRows = nextSearch; }
  }

  /**
   * 为缺头像的吧入队反查：
   * - 有 `fid` 走快车道（~300ms `getforumdetail`），无 `fid` 走慢车道（~1s `frs/page`，最多占 4 并发）；
   * - `prioritize = true`（列表行滑入视口触发）时插队到对应队列头部，保证当前可见条目最先出图。
   */
  ensureAvatar(item: ComposeForumOption, prioritize: boolean = true): void {
    if (!this.alive || this.context === undefined) { return; }
    const name: string = item.name.trim();
    if (name.length === 0 || (item.avatar ?? '').trim().length > 0) { return; }
    const localFile: string = lookupLocalForumAvatar(this.context, name);
    if (localFile.length > 0) {
      this.applyAvatar(name, localFile);
      return;
    }
    const nowMs: number = Date.now();
    const known: string = getForumAvatar(name) || getCachedForumAvatarUrl(name, nowMs, FORUM_AVATAR_URL_TTL_MS);
    if (known.length > 0 && !isForumAvatarUrlExpired(known, nowMs)) {
      warmLocalForumAvatar(this.context, name, known);
      this.applyAvatar(name, known);
      return;
    }
    if (this.avatarQueuedOrDone.has(name)) {
      if (prioritize) {
        this.promoteInQueue(this.fastQueue, name);
        this.promoteInQueue(this.slowQueue, name);
      }
      return;
    }
    this.avatarQueuedOrDone.add(name);
    const task: AvatarTask = new AvatarTask();
    task.name = name;
    task.forumId = item.id > 0 ? item.id : getForumAvatarId(name);
    task.gen = this.avatarGen;
    const queue: AvatarTask[] = task.forumId > 0 ? this.fastQueue : this.slowQueue;
    if (prioritize) {
      queue.unshift(task);
    } else {
      queue.push(task);
    }
    this.pumpAvatarQueue();
  }

  private promoteInQueue(queue: AvatarTask[], name: string): void {
    const idx: number = queue.findIndex((t: AvatarTask): boolean => t.name === name);
    if (idx > 0) {
      const moved: AvatarTask = queue.splice(idx, 1)[0];
      queue.unshift(moved);
    }
  }

  private enqueueMissingAvatars(candidates: ComposeForumOption[]): void {
    for (const item of candidates) {
      if ((item.avatar ?? '').trim().length === 0) {
        this.ensureAvatar(item, false);
      }
    }
  }

  private hasPendingTasks(): boolean {
    return this.fastQueue.length > 0 || (this.slowQueue.length > 0 && this.slowWorkers < SLOW_FRS_MAX_CONCURRENCY);
  }

  private pumpAvatarQueue(): void {
    if (!this.alive || this.context === undefined) { return; }
    while (this.avatarWorkers < AVATAR_CONCURRENCY && this.hasPendingTasks()) {
      this.avatarWorkers++;
      void this.runAvatarWorker();
    }
  }

  private takeNextTask(): AvatarTask | undefined {
    if (this.fastQueue.length > 0) {
      return this.fastQueue.shift();
    }
    if (this.slowQueue.length > 0 && this.slowWorkers < SLOW_FRS_MAX_CONCURRENCY) {
      this.slowWorkers++;
      return this.slowQueue.shift();
    }
    return undefined;
  }

  private async runAvatarWorker(): Promise<void> {
    try {
      const context: common.UIAbilityContext | undefined = this.context;
      if (context === undefined) { return; }
      if (this.cachedDevice === undefined) {
        this.cachedDevice = await DeviceIdentity.ensure(context);
      }
      const device: TiebaDevice = this.cachedDevice;
      while (this.alive) {
        const task: AvatarTask | undefined = this.takeNextTask();
        if (task === undefined) { break; }
        const isSlow: boolean = task.forumId <= 0;
        try {
          if (task.gen !== this.avatarGen) { continue; }
          let url: string = '';
          try {
            url = await this.forumApi.fetchForumAvatar(device, authSession.session(), task.name, task.forumId, 'compose-forum');
          } catch (err) {
            hilog.warn(0x0000, 'ComposeOptionsVM', 'avatar %{public}s failed: %{public}s',
              task.name, (err as Error).message);
          }
          if (!this.alive || task.gen !== this.avatarGen) { return; }
          if (url.length > 0 && !isForumAvatarUrlExpired(url)) {
            this.flushedAnyFetched = true;
            this.avatarFailedOnce.delete(task.name);
            recordFetchedForumAvatar(task.name, url, task.forumId);
            warmLocalForumAvatar(context, task.name, url);
            this.applyAvatar(task.name, url);
          } else if (!this.avatarFailedOnce.has(task.name)) {
            // 首次反查瞬态失败时释放占位，允许用户滑回该行时自动重试一次。
            this.avatarFailedOnce.add(task.name);
            this.avatarQueuedOrDone.delete(task.name);
          }
        } finally {
          if (isSlow) {
            this.slowWorkers = Math.max(0, this.slowWorkers - 1);
          }
        }
      }
    } catch {
      // 设备指纹或网络异常不影响列表与文字兜底展示
    } finally {
      this.avatarWorkers = Math.max(0, this.avatarWorkers - 1);
      if (this.alive && this.hasPendingTasks() && this.avatarWorkers < AVATAR_CONCURRENCY) {
        this.pumpAvatarQueue();
      } else if (this.avatarWorkers === 0 && this.flushedAnyFetched) {
        this.flushedAnyFetched = false;
        void flushForumAvatarCache();
      }
    }
  }

  /** 单个吧头像 URL 过期或本地缓存失效时作废缓存并反查重取一次。 */
  async retryAvatar(forumName: string, forumId: number = 0): Promise<void> {
    const name: string = forumName.trim();
    if (name.length === 0 || !this.alive || this.context === undefined || this.retryingAvatars.has(name)) {
      return;
    }
    const context: common.UIAbilityContext = this.context;
    this.retryingAvatars.add(name);
    try {
      evictLocalForumAvatar(context, name);
      forgetCachedForumAvatar(name);
      this.clearAvatar(name);
      const device: TiebaDevice = this.cachedDevice ?? await DeviceIdentity.ensure(context);
      this.cachedDevice = device;
      if (!this.alive) { return; }
      const knownId: number = forumId > 0 ? forumId : getForumAvatarId(name);
      const url: string = await this.forumApi.fetchForumAvatar(
        device, authSession.session(), name, knownId, 'compose-retry'
      );
      if (!this.alive || url.length === 0) { return; }
      putForumAvatar(name, url, knownId);
      warmLocalForumAvatar(context, name, url);
      this.applyAvatar(name, url);
    } catch (err) {
      hilog.warn(0x0000, 'ComposeOptionsVM', 'avatar retry %{public}s threw %{public}s',
        name, (err as Error).message);
    } finally {
      this.retryingAvatars.delete(name);
    }
  }

  async loadForums(context: common.UIAbilityContext): Promise<void> {
    this.context = context;
    if (!this.alive) { return; }
    warmLocalForumAvatarIndex(context);
    const epoch: number = ++this.forumEpoch;
    this.avatarGen++;
    this.fastQueue = [];
    this.slowQueue = [];
    this.avatarQueuedOrDone.clear();
    this.avatarFailedOnce.clear();
    const owner: string = authSession.sessionKey();
    this.forumsLoadedOwner = owner;
    this.forumsLoading = true; this.forumError = ''; this.recent = []; this.followed = []; this.quickForums = [];
    let history: BrowseItem[] = [];
    let visits: ForumVisitItem[] = [];
    const current = (): boolean => this.alive && epoch === this.forumEpoch;
    const publish = (): void => {
      if (!current()) { return; }
      if (owner !== authSession.sessionKey()) {
        this.recent = []; this.followed = []; this.quickForums = []; this.forumError = '登录状态已变化，请重新打开'; return;
      }
      const nowMs: number = Date.now();
      const hydratedFollowed: ComposeForumOption[] = this.hydrateLocalMeta(this.followed, nowMs, false);
      this.followed = hydratedFollowed;
      const mergedRecent: ComposeForumOption[] = this.hydrateLocalMeta(
        composeRecentOptions(history, hydratedFollowed, visits), nowMs, true
      );
      this.recent = mergedRecent;
      this.quickForums = composeQuickForumOptions(this.recent, this.followed);
    };
    const recentRead: Promise<void> = Promise.all([
      loadBrowseHistory(context),
      loadForumVisits(context).catch((): ForumVisitItem[] => [])
    ]).then((pair: [BrowseItem[], ForumVisitItem[]]): void => {
      history = pair[0];
      visits = pair[1];
      publish();
    }).catch((): void => { if (current()) { this.forumError = '最近浏览读取失败，请重试'; } });
    const followRead: Promise<void> = (async (): Promise<void> => {
      if (!authSession.isLoggedIn()) { if (current()) { this.forumError = '登录后可查看我的关注'; } return; }
      try {
        const result = await readFollowForumsShared(context);
        if (!current()) { return; }
        if (owner !== authSession.sessionKey()) { publish(); return; }
        this.followed = composeFollowOptions(result.items); publish();
      } catch (err) {
        if (current()) { this.forumError = '我的关注读取失败，请重试'; }
      }
    })();
    await Promise.all([recentRead, followRead]);
    if (current()) {
      publish();
      this.forumsLoading = false;
      const localHits: number = this.recent.filter((x: ComposeForumOption): boolean => x.avatar.startsWith('file://')).length;
      const missingRecent: number = this.recent.filter((x: ComposeForumOption): boolean => x.avatar.length === 0).length;
      const missingFollowed: number = this.followed.filter((x: ComposeForumOption): boolean => x.avatar.length === 0).length;
      hilog.info(0x0000, 'ComposeOptionsVM',
        'forums loaded: recent=%{public}d(local=%{public}d,missing=%{public}d) followed=%{public}d(missing=%{public}d)',
        this.recent.length, localHits, missingRecent, this.followed.length, missingFollowed);
      // 进发帖页即全量后台预热缺失头像（10 并发快慢分流 + 自动落盘本地文件），视口内条目可随时插队。
      this.enqueueMissingAvatars(this.recent.concat(this.followed));
    }
  }

  changeQuery(value: string): void {
    this.query = value; this.searchEpoch++; this.searchRows = []; this.searchError = '';
    this.searchLoading = false; this.searched = false; this.searchMore = false; this.searchPage = 0;
  }

  async search(next: boolean = false): Promise<void> {
    if (!this.alive || this.searchLoading || this.query.trim().length === 0 || (next && !this.searchMore)) { return; }
    const epoch: number = ++this.searchEpoch;
    const query: string = this.query.trim();
    const page: number = next ? this.searchPage + 1 : 1;
    this.searchLoading = true; this.searchError = ''; this.searched = true;
    try {
      const device: TiebaDevice = this.context !== undefined
        ? (this.cachedDevice ?? await DeviceIdentity.ensure(this.context)) : new TiebaDevice();
      if (this.context !== undefined) { this.cachedDevice = device; }
      if (!this.alive || epoch !== this.searchEpoch) { return; }
      const response = await this.searchApi.searchForums(device, authSession.session(), query, page);
      if (!this.alive || epoch !== this.searchEpoch) { return; }
      if (!response.ok) { this.searchError = response.describeFailure(); return; }
      if (response.data.page !== page) { this.searchError = '搜索页码不匹配，请重试'; return; }
      const nowMs: number = Date.now();
      const base: ComposeForumOption[] = next ? this.searchRows.slice() : [];
      const seen: Set<string> = new Set<string>(base.map((item: ComposeForumOption): string => item.name));
      const before: number = base.length;
      const added: ComposeForumOption[] = [];
      for (const item of response.data.items) {
        if (item.forumName.trim().length === 0 || seen.has(item.forumName)) { continue; }
        const row: ComposeForumOption = this.searchOption(item, nowMs);
        seen.add(row.name);
        base.push(row);
        added.push(row);
      }
      this.searchRows = base; this.searchPage = page;
      this.searchMore = response.data.hasMore && base.length > before && page < 100;
      if (added.length > 0) {
        this.enqueueMissingAvatars(added);
      }
    } catch (err) {
      if (this.alive && epoch === this.searchEpoch) { this.searchError = '搜索失败，请重试'; }
    } finally {
      if (this.alive && epoch === this.searchEpoch) { this.searchLoading = false; }
    }
  }

  private searchOption(item: ForumSearchItem, nowMs: number): ComposeForumOption {
    const row = new ComposeForumOption();
    row.id = item.forumId; row.name = item.forumName;
    row.followers = item.concernNum; row.posts = item.postNum;
    const followed = this.followed.find((entry: ComposeForumOption): boolean => entry.name === row.name);
    row.avatar = item.avatar || followed?.avatar || '';
    row.fromFollow = followed !== undefined && (followed.avatar ?? '').trim().length > 0;
    row.avatar = resolveFreshAvatar(this.context, row, nowMs, false);
    row.level = followed?.level ?? 0; row.source = followed === undefined ? '' : '你的关注';
    return row;
  }

  async loadTopics(): Promise<void> {
    if (!this.alive || this.topicsLoading) { return; }
    const epoch: number = ++this.topicEpoch;
    this.topicsLoading = true; this.topicError = '';
    try {
      const response = await this.searchApi.fetchHotTopics();
      if (!this.alive || epoch !== this.topicEpoch) { return; }
      if (!response.ok) { this.topicError = response.describeFailure(); return; }
      const seen: Set<number> = new Set<number>();
      this.topics = response.data.filter((item: HotTopicItem): boolean => {
        if (item.id <= 0 || item.name.trim().length === 0 || seen.has(item.id)) { return false; }
        seen.add(item.id); return true;
      });
    } catch (err) {
      if (this.alive && epoch === this.topicEpoch) { this.topicError = '热榜读取失败，请重试'; }
    } finally {
      if (this.alive && epoch === this.topicEpoch) { this.topicsLoading = false; }
    }
  }
}
