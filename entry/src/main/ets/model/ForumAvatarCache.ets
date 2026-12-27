/**
 * 吧头像落盘索引（纯逻辑）：吧名 → fid + 头像 URL + 写入时刻。
 *
 * 值得落盘的原因：
 * - **fid 永久稳定**且是公开标识，记住它之后反查就能走轻量端点 `getforumdetail`，
 *   而不是按吧名拉整页 `frs/page`；收藏列表的 `store_thread[]` 里**没有** fid，
 *   所以这张表是收藏页唯一能变快的手段。
 * - 头像 URL 带签名时效（`?tbpicau=<年-月-日-时>_<hex>`），不能无限复用；
 *   这里记下写入时刻，读取方按固定 TTL 判定"还能用"还是"该重新取一次"。
 *
 * 本文件不引任何 `@kit.*`：Node 与真机跑同一份逻辑（见 tools/verify 镜像）。
 */

/** 条数上限：与内存表一致；吧数量远小于帖子量，512 足够 */
export const FORUM_AVATAR_CACHE_MAX: number = 512;

/** 落盘快照版本：格式改动时递增，旧版本整体丢弃而不是硬解析 */
export const FORUM_AVATAR_SNAPSHOT_VERSION: number = 1;

/** 真实毫秒级时间戳下限（避免把单测里的合成小时间戳误判为过期）。 */
const REAL_EPOCH_MS_FLOOR: number = 1_000_000_000_000;
/** `?tbpicau=` 签名过期前预留的安全缓冲（10 分钟），避免临界点拿到 CDN 的 200 占位图。 */
const TBPICAU_EXPIRY_BUFFER_MS: number = 10 * 60 * 1000;

/**
 * 解析百度图床 `?tbpicau=YYYY-MM-DD-HH_<hex>` 中内嵌的北京时间（UTC+8）过期时刻（毫秒）。
 * 不含该参数（如旧版 `imgsrc.baidu.com` 永久链接）或格式无法识别时返回 0。
 */
export function parseForumAvatarExpiryMs(url: string): number {
  const trimmed: string = url.trim();
  if (trimmed.length === 0) {
    return 0;
  }
  const match: RegExpExecArray | null = /[?&]tbpicau=(\d{4})-(\d{2})-(\d{2})-(\d{2})_/.exec(trimmed);
  if (match === null) {
    return 0;
  }
  const year: number = Number(match[1]);
  const month: number = Number(match[2]);
  const day: number = Number(match[3]);
  const hour: number = Number(match[4]);
  if (!Number.isFinite(year) || month < 1 || month > 12 || day < 1 || day > 31 || hour < 0 || hour > 23) {
    return 0;
  }
  return Date.UTC(year, month - 1, day, hour - 8, 0, 0);
}

/**
 * 判定吧头像 URL 是否已按 `?tbpicau=` 签名过期。
 * 百度图床对过期签名不会返回 403/404，而是返回 HTTP 200 + 4262 字节“贴”字占位图，
 * 必须在入缓存与渲染前主动丢弃，否则 `<Image>` 不会触发 `onError` 自愈。
 */
export function isForumAvatarUrlExpired(url: string, nowMs: number = Date.now()): boolean {
  if (nowMs < REAL_EPOCH_MS_FLOOR) {
    return false;
  }
  const expiryMs: number = parseForumAvatarExpiryMs(url);
  if (expiryMs <= 0) {
    return false;
  }
  return nowMs >= expiryMs - TBPICAU_EXPIRY_BUFFER_MS;
}

export class ForumAvatarCacheEntry {
  name: string = '';
  fid: number = 0;
  url: string = '';
  savedAtMs: number = 0;
}

/** 快照里的一行：[吧名, fid, 头像URL, 写入时刻]（数组形态，便于 JSON 紧凑存储） */
type ForumAvatarRow = Object[];

export class ForumAvatarCache {
  private entries: Map<string, ForumAvatarCacheEntry> = new Map<string, ForumAvatarCacheEntry>();
  private dirty: boolean = false;
  private dirtyListener: (() => void) | undefined = undefined;

  /** 注册脏状态通知钩子（平台层按需防抖落盘，避免常驻轮询定时器）。 */
  setDirtyListener(listener: (() => void) | undefined): void {
    this.dirtyListener = listener;
  }

  private setDirty(): void {
    this.dirty = true;
    if (this.dirtyListener !== undefined) {
      this.dirtyListener();
    }
  }

  size(): number {
    return this.entries.size;
  }

  isDirty(): boolean {
    return this.dirty;
  }

  /** 落盘完成后由平台层调用 */
  markSaved(): void {
    this.dirty = false;
  }

  markDirty(): void {
    this.setDirty();
  }

  /**
   * 记一条（同名覆盖为新值）。fid / url 为 0 或空串表示"这次没有该字段"，不覆盖已有的有效值。
   *
   * `refreshTime` 决定是否把"写入时刻"（TTL 判据）更新为 `nowMs`：
   * - **false**（默认）：只有 URL 真的换了才更新时刻。把落盘地址读出来重新写回索引时
   *   必须走这条，否则每读一次就续命一次，TTL 永远不会到期；
   * - **true**：确实刚从网络拿到当前地址（即使签名没变也算"这次确认过"），刷新时刻。
   *
   * @returns 内容真的变化了才返回 true（调用方据此决定要不要重新落盘）
   */
  remember(forumName: string, forumId: number, avatarUrl: string, nowMs: number,
    refreshTime: boolean = false): boolean {
    const name: string = forumName.trim();
    if (name.length === 0) {
      return false;
    }
    const rawUrl: string = avatarUrl.trim();
    const url: string = isForumAvatarUrlExpired(rawUrl, nowMs) ? '' : rawUrl;
    const existing: ForumAvatarCacheEntry | undefined = this.entries.get(name);
    if (existing !== undefined) {
      const nextId: number = Number.isSafeInteger(forumId) && forumId > 0 ? forumId : existing.fid;
      const keepExistingUrl: string = isForumAvatarUrlExpired(existing.url, nowMs) ? '' : existing.url;
      const nextUrl: string = url.length > 0 ? url : keepExistingUrl;
      const urlChanged: boolean = nextUrl !== existing.url;
      const changed: boolean = nextId !== existing.fid || urlChanged;
      if (!changed && !refreshTime) {
        return false;
      }
      const out: ForumAvatarCacheEntry = new ForumAvatarCacheEntry();
      out.name = name;
      out.fid = nextId;
      out.url = nextUrl;
      out.savedAtMs = urlChanged || refreshTime ? nowMs : existing.savedAtMs;
      this.entries.set(name, out);
      this.setDirty();
      return true;
    }
    if (url.length === 0 && !(Number.isSafeInteger(forumId) && forumId > 0)) {
      return false;
    }
    const out: ForumAvatarCacheEntry = new ForumAvatarCacheEntry();
    out.name = name;
    out.fid = Number.isSafeInteger(forumId) && forumId > 0 ? forumId : 0;
    out.url = url;
    out.savedAtMs = nowMs;
    this.evictIfFull(name);
    this.entries.set(name, out);
    this.setDirty();
    return true;
  }

  /** 按吧名取已知 fid；没记过返回 0 */
  fidOf(forumName: string): number {
    const name: string = forumName.trim();
    if (name.length === 0) {
      return 0;
    }
    return this.entries.get(name)?.fid ?? 0;
  }

  /**
   * 取可复用的头像 URL。
   *
   * @param ttlMs >0 时按写入时刻判新鲜：超过 TTL 返回空串（调用方重新请求一次并覆盖写入）。
   *   0 = 不判新鲜度（当前未使用）。
   */
  urlOf(forumName: string, nowMs: number = 0, ttlMs: number = 0): string {
    const name: string = forumName.trim();
    if (name.length === 0) {
      return '';
    }
    const entry: ForumAvatarCacheEntry | undefined = this.entries.get(name);
    if (entry === undefined || entry.url.length === 0) {
      return '';
    }
    if (nowMs > 0 && isForumAvatarUrlExpired(entry.url, nowMs)) {
      return '';
    }
    if (ttlMs > 0) {
      const age: number = nowMs - entry.savedAtMs;
      // 时间戳异常（未来时间）按过期处理：宁可多查一次，也不拿不可判定的地址去加载
      if (entry.savedAtMs <= 0 || age < 0 || age >= ttlMs) {
        return '';
      }
    }
    return entry.url;
  }

  /** 丢弃一条（URL 加载失败时用：下次按名/按 ID 重新取） */
  forget(forumName: string): void {
    const name: string = forumName.trim();
    if (name.length > 0 && this.entries.delete(name)) {
      this.setDirty();
    }
  }

  clear(): void {
    if (this.entries.size > 0) {
      this.setDirty();
    }
    this.entries.clear();
  }

  /** 序列化为落盘 JSON；条目按写入时刻升序，读回时顺序即淘汰顺序 */
  serialize(): string {
    const rows: ForumAvatarRow[] = [];
    this.entries.forEach((entry: ForumAvatarCacheEntry): void => {
      const row: ForumAvatarRow = [entry.name, entry.fid, entry.url, entry.savedAtMs];
      rows.push(row);
    });
    rows.sort((a: ForumAvatarRow, b: ForumAvatarRow): number => Number(a[3]) - Number(b[3]));
    const head: string = `{"version":${FORUM_AVATAR_SNAPSHOT_VERSION},"entries":[`;
    const body: string[] = [];
    for (let i: number = 0; i < rows.length; i++) {
      body.push(JSON.stringify(rows[i]));
    }
    return `${head}${body.join(',')}]}`;
  }

  /**
   * 从落盘 JSON 还原。坏数据（非法 JSON / 未知版本 / 单行格式不对）整条忽略，
   * 绝不让一份损坏的缓存把页面卡住。
   * @returns 还原成功的条数
   */
  hydrate(text: string, enforceMax: boolean = true): number {
    this.entries.clear();
    if (text.length === 0) {
      return 0;
    }
    let raw: Object | undefined = undefined;
    try {
      raw = JSON.parse(text) as Object;
    } catch (err) {
      return 0;
    }
    if (raw === null || raw === undefined) {
      return 0;
    }
    const wrapper: Record<string, Object> = raw as Record<string, Object>;
    if (Number(wrapper.version) !== FORUM_AVATAR_SNAPSHOT_VERSION) {
      return 0;
    }
    const list: Object = wrapper.entries as Object;
    if (!Array.isArray(list)) {
      return 0;
    }
    const rows: Object[] = list as Object[];
    let loaded: number = 0;
    for (let i: number = 0; i < rows.length; i++) {
      const row: Object = rows[i];
      if (!Array.isArray(row)) {
        continue;
      }
      const fields: Object[] = row as Object[];
      if (fields.length < 4) {
        continue;
      }
      const name: string = typeof fields[0] === 'string' ? (fields[0] as string).trim() : '';
      if (name.length === 0) {
        continue;
      }
      const fid: number = Number(fields[1]);
      const url: string = typeof fields[2] === 'string' ? fields[2] as string : '';
      const savedAt: number = Number(fields[3]);
      const entry: ForumAvatarCacheEntry = new ForumAvatarCacheEntry();
      entry.name = name;
      entry.fid = Number.isSafeInteger(fid) && fid > 0 ? fid : 0;
      entry.url = url;
      entry.savedAtMs = Number.isFinite(savedAt) && savedAt > 0 ? savedAt : 0;
      this.evictIfFull(name);
      this.entries.set(name, entry);
      loaded++;
    }
    if (enforceMax && this.entries.size > FORUM_AVATAR_CACHE_MAX) {
      this.trimToMax();
    }
    this.dirty = false;
    return loaded;
  }

  /** 插入新键前按插入序淘汰最早的一条（同名覆盖不更新插入序，可接受） */
  private evictIfFull(key: string): void {
    if (!this.entries.has(key) && this.entries.size >= FORUM_AVATAR_CACHE_MAX) {
      const oldest: IteratorResult<string> = this.entries.keys().next();
      if (!oldest.done) {
        this.entries.delete(oldest.value);
      }
    }
  }

  /** 超出上限时按写入时刻淘汰最旧的一批（hydrate 后兜底） */
  private trimToMax(): void {
    const rows: ForumAvatarCacheEntry[] = [];
    this.entries.forEach((entry: ForumAvatarCacheEntry): void => {
      rows.push(entry);
    });
    rows.sort((a: ForumAvatarCacheEntry, b: ForumAvatarCacheEntry): number => a.savedAtMs - b.savedAtMs);
    const overflow: number = rows.length - FORUM_AVATAR_CACHE_MAX;
    for (let i: number = 0; i < overflow; i++) {
      this.entries.delete(rows[i].name);
    }
  }
}

/** 进程级单例：会话内所有页面共用一份（落盘由 utils/ForumAvatarPrefs 负责） */
export const forumAvatarCache: ForumAvatarCache = new ForumAvatarCache();
