/** 搜帖卡片按需补图与计数；只保留当前查询的内存结果，不新增落盘缓存。 */
import { InflightQueue } from '../model/InflightQueue';

export class SearchPostMetrics {
  agreeCount: number = -1;
  replyCount: number = -1;
  shareCount: number = -1;

  constructor(agreeCount: number = -1, replyCount: number = -1, shareCount: number = -1) {
    this.agreeCount = agreeCount;
    this.replyCount = replyCount;
    this.shareCount = shareCount;
  }
}

export type SearchForumAvatarDone = (forumName: string, avatarUrl: string) => void;
export type SearchPostMetricsDone = (agreeCount: number, replyCount: number, shareCount: number) => void;
export type SearchAvatarFetcher = (name: string, forum: boolean, tid: number, pid: number,
  onForumAvatar: SearchForumAvatarDone, onMetrics?: SearchPostMetricsDone) => Promise<string>;

class AvatarTask {
  name: string;
  forum: boolean;
  key: string;
  epoch: number;
  tid: number;
  pid: number;
  /** 吧图等待关联作者；同吧首个作者结束仍缺图便立即独立回退。 */
  afterAuthorKey: string;
  constructor(name: string, forum: boolean, epoch: number, tid: number, pid: number,
    afterAuthorKey: string = '') {
    this.name = name; this.forum = forum; this.epoch = epoch;
    this.tid = tid; this.pid = pid;
    this.key = forum ? `forum:${name}` : `author:${tid}:${pid}`;
    this.afterAuthorKey = afterAuthorKey;
  }
}

@ObservedV2
export class SearchPostAvatarsVM {
  @Trace urls: Map<string, string> = new Map();
  @Trace metrics: Map<number, SearchPostMetrics> = new Map();
  private fetcher: SearchAvatarFetcher | undefined = undefined;
  private epoch: number = 0;
  private queue: InflightQueue<AvatarTask> = new InflightQueue<AvatarTask>(6);
  private pending: Set<string> = new Set();
  private failedAt: Map<string, number> = new Map();

  reset(fetcher?: SearchAvatarFetcher): void {
    this.epoch++;
    this.fetcher = fetcher;
    this.queue.clear(); this.pending = new Set(); this.failedAt = new Map();
    this.urls = new Map();
    this.metrics = new Map();
  }

  /** cachedForumAvatar 仅接受调用方已校正的会话缓存，不能传入未经校正的历史地址。 */
  request(tid: number, pid: number, forumName: string, cachedForumAvatar: string = ''): void {
    const forumKey: string = `forum:${forumName.trim()}`;
    if (this.fetcher !== undefined && forumName.trim().length > 0 && cachedForumAvatar.length > 0
      && !this.urls.has(forumKey)) {
      const next: Map<string, string> = new Map(this.urls);
      next.set(forumKey, cachedForumAvatar);
      this.urls = next;
    }
    if (Number.isSafeInteger(tid) && tid > 0 && Number.isSafeInteger(pid) && pid > 0) {
      this.enqueue(forumName, false, tid, pid);
    }
    const authorKey: string = `author:${tid}:${pid}`;
    this.enqueue(forumName, true, 0, 0, this.pending.has(authorKey) ? authorKey : '');
    this.pump();
  }

  /** 卡片滚出视野时移除尚未派发的作者任务，避免离屏卡片积压队列导致当前视野迟迟拿不到计数。 */
  cancel(tid: number, pid: number): void {
    if (!Number.isSafeInteger(tid) || tid <= 0 || !Number.isSafeInteger(pid) || pid <= 0) { return; }
    const authorKey: string = `author:${tid}:${pid}`;
    const removed: AvatarTask | undefined = this.queue.takeWhere(
      (value: AvatarTask): boolean => !value.forum && value.key === authorKey);
    if (removed === undefined) { return; }
    this.pending.delete(authorKey);
    const sameForumAuthor: AvatarTask | undefined = this.queue.pending().find(
      (value: AvatarTask): boolean => !value.forum && value.name === removed.name);
    for (const queued of this.queue.pending()) {
      if (queued.forum && queued.afterAuthorKey === authorKey) {
        if (sameForumAuthor !== undefined) {
          queued.afterAuthorKey = sameForumAuthor.key;
        } else {
          this.queue.takeWhere((value: AvatarTask): boolean => value === queued);
          this.pending.delete(queued.key);
        }
        break;
      }
    }
  }

  private enqueue(name: string, forum: boolean, tid: number, pid: number, afterAuthorKey: string = ''): void {
    const clean: string = name.trim();
    if ((forum && clean.length === 0) || this.fetcher === undefined) { return; }
    const task: AvatarTask = new AvatarTask(clean, forum, this.epoch, tid, pid, afterAuthorKey);
    const failed: number | undefined = this.failedAt.get(task.key);
    if (this.urls.has(task.key) || (failed !== undefined && Date.now() - failed < 60000)) { return; }
    if (this.pending.has(task.key)) {
      // 已在等待队列中的作者任务再次被视野请求时，提到队尾以优先派发。
      if (!forum) {
        const queued: AvatarTask | undefined = this.queue.takeWhere(
          (value: AvatarTask): boolean => !value.forum && value.key === task.key);
        if (queued !== undefined) { this.queue.enqueue(queued); }
      }
      return;
    }
    this.pending.add(task.key); this.queue.enqueue(task);
  }

  /** 先用两槽读作者；首次详情仍缺吧图，回退优先使用下一个空槽，不再等整吧作者队列。 */
  private pump(): void {
    this.queue.pump(
      (): boolean => this.fetcher !== undefined,
      (): AvatarTask | undefined => {
        // 优先派发「已能独立回退」的吧图任务，其次按 LIFO 派发最新滚入视野的作者/计数任务；只等作者的留在队列里。
        while (true) {
          let task: AvatarTask | undefined = this.queue.takeWhere(
            (value: AvatarTask): boolean => value.forum && value.afterAuthorKey.length === 0);
          if (task === undefined) {
            task = this.queue.takeLastWhere((value: AvatarTask): boolean => !value.forum);
          }
          if (task === undefined) { return undefined; }
          if (!this.urls.has(task.key)) { return task; }
          this.pending.delete(task.key);
        }
      },
      async (task: AvatarTask): Promise<void> => {
        const fetcher: SearchAvatarFetcher | undefined = this.fetcher;
        if (fetcher === undefined) { return; }
        await this.run(task, fetcher);
      });
  }

  private acceptForumAvatar(task: AvatarTask, name: string, url: string): void {
    if (task.epoch !== this.epoch || task.forum || task.name.length === 0
      || task.name !== name.trim() || url.length === 0) { return; }
    const next: Map<string, string> = new Map(this.urls);
    next.set(`forum:${task.name}`, url);
    this.urls = next;
  }

  private acceptMetrics(task: AvatarTask, agreeCount: number, replyCount: number, shareCount: number): void {
    if (task.epoch !== this.epoch || task.forum || !Number.isSafeInteger(task.tid) || task.tid <= 0) { return; }
    const next: Map<number, SearchPostMetrics> = new Map(this.metrics);
    next.set(task.tid, new SearchPostMetrics(
      Number.isSafeInteger(agreeCount) && agreeCount >= 0 ? agreeCount : -1,
      Number.isSafeInteger(replyCount) && replyCount >= 0 ? replyCount : -1,
      Number.isSafeInteger(shareCount) && shareCount >= 0 ? shareCount : -1
    ));
    this.metrics = next;
  }

  private async run(task: AvatarTask, fetcher: SearchAvatarFetcher): Promise<void> {
    let url: string = '';
    try {
      url = await fetcher(task.name, task.forum, task.tid, task.pid,
        (name: string, avatar: string): void => { this.acceptForumAvatar(task, name, avatar); },
        (agreeCount: number, replyCount: number, shareCount: number): void => {
          this.acceptMetrics(task, agreeCount, replyCount, shareCount);
        });
    } catch (_) { /* 保留文字兜底并进入冷却。 */ }
    if (task.epoch === this.epoch) {
      this.pending.delete(task.key);
      if (!task.forum) {
        for (const queued of this.queue.pending()) {
          if (queued.forum && (queued.afterAuthorKey === task.key || queued.name === task.name)) {
            queued.afterAuthorKey = '';
          }
        }
      }
      if (url.length > 0) {
        const next: Map<string, string> = new Map(this.urls);
        next.set(task.key, url); this.urls = next;
      } else { this.failedAt.set(task.key, Date.now()); }
    }
  }
}
