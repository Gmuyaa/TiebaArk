/**
 * 本地吧头像图片文件缓存：将吧头像字节落盘到 `${cacheDir}/forum_avatars/`，
 * 彻底免疫服务端 `?tbpicau=` 6 小时签名过期，二次打开直接返回 `file://` 本地 URI（零网络请求）。
 *
 * 目录位于应用 `cacheDir` 下，天然纳入 `ApplicationCache` 统计与一键清理，并遵守 `cacheMaintenance.busy`。
 * 建索引、过期清理与写盘均采用异步 `fileIo`，避免阻塞 UI 主线程。
 */
import { common } from '@kit.AbilityKit';
import { fileIo, fileUri } from '@kit.CoreFileKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { isForumAvatarUrlExpired } from '../model/ForumAvatarCache';
import { FORUM_AVATAR_DISK_MAX_BYTES, FORUM_AVATAR_DISK_MAX_FILES } from '../model/CachePolicy';
import { HttpClient, HttpResult } from '../net/HttpClient';
import { cacheMaintenance } from './ApplicationCache';

const TAG: string = 'ForumAvatarDisk';
const DIR_NAME: string = 'forum_avatars';
/** 吧头像图片文件本地有效期：7 天（吧头像极少变更，远长于 URL 签名有效期）。 */
export const FORUM_AVATAR_DISK_TTL_MS: number = 7 * 24 * 60 * 60 * 1000;
const MIN_IMAGE_BYTES: number = 128;
const MAX_IMAGE_BYTES: number = 512 * 1024;
const DOWNLOAD_CONCURRENCY: number = 6;
/**
 * 百度图床 `?tbpicau=` 过期时返回 HTTP 200 + `error-message: img not auth` + 固定 4262 字节“贴”字占位图。
 * 绝不能把该占位图写入 7 天磁盘缓存，且启动建索引时要主动清掉存量脏文件。
 */
const AUTH_PLACEHOLDER_BYTES: number = 4262;
const AUTH_PLACEHOLDER_FNV_H1: number = 0x47db265b;
const AUTH_PLACEHOLDER_FNV_H2: number = 0x55dabdfe;
const AUTH_PLACEHOLDER_ETAG: string = '11111223334445555666667777888999';

/** 已确认存在且未过期的本地文件索引：filename -> fileUri。 */
const localFileIndex: Map<string, string> = new Map<string, string>();
let indexedDir: string = '';
let indexingTask: Promise<void> | undefined = undefined;

class AvatarDiskEntry {
  fileName: string = '';
  fullPath: string = '';
  size: number = 0;
  mtime: number = 0;
}

class WarmTask {
  context: common.Context;
  name: string;
  url: string;

  constructor(context: common.Context, name: string, url: string) {
    this.context = context;
    this.name = name;
    this.url = url;
  }
}

const warmQueue: WarmTask[] = [];
const warmPendingNames: Set<string> = new Set<string>();
let warmWorkers: number = 0;

function avatarDir(context: common.Context): string {
  return `${context.cacheDir}/${DIR_NAME}`;
}

/** 对吧名做确定性 64 位 FNV-1a 哈希（拆分为高低 32 位十六进制），满足 `isCacheEntryName`。 */
function forumFileKey(forumName: string): string {
  const name: string = forumName.trim();
  let h1: number = 0x811c9dc5;
  let h2: number = 0x01000193;
  for (let i = 0; i < name.length; i++) {
    const ch: number = name.charCodeAt(i);
    h1 ^= ch & 0xff;
    h1 = Math.imul(h1, 0x01000193) >>> 0;
    h2 ^= (ch >>> 8) ^ ((i + 1) * 31);
    h2 = Math.imul(h2, 0x85ebca6b) >>> 0;
  }
  const p1: string = (h1 >>> 0).toString(16).padStart(8, '0');
  const p2: string = (h2 >>> 0).toString(16).padStart(8, '0');
  return `fa_${p1}${p2}.img`;
}

function isBaiduAuthPlaceholderBytes(bytes: Uint8Array): boolean {
  if (bytes.length !== AUTH_PLACEHOLDER_BYTES) { return false; }
  let h1: number = 0x811c9dc5;
  let h2: number = 0x01000193;
  for (let i = 0; i < bytes.length; i++) {
    const b: number = bytes[i];
    h1 ^= b;
    h1 = Math.imul(h1, 0x01000193) >>> 0;
    h2 ^= b ^ ((i + 1) & 0xff);
    h2 = Math.imul(h2, 0x85ebca6b) >>> 0;
  }
  return (h1 >>> 0) === AUTH_PLACEHOLDER_FNV_H1 && (h2 >>> 0) === AUTH_PLACEHOLDER_FNV_H2;
}

function isAuthErrorPlaceholderResponse(res: HttpResult): boolean {
  const errMsg: string = (res.headers['error-message'] ?? '').trim();
  if (errMsg.length > 0) { return true; }
  const etag: string = (res.headers['etag'] ?? '').replace(/"/g, '').trim();
  if (etag === AUTH_PLACEHOLDER_ETAG) { return true; }
  return isBaiduAuthPlaceholderBytes(res.bytes);
}

async function isPoisonedDiskFile(fullPath: string, size: number): Promise<boolean> {
  if (size !== AUTH_PLACEHOLDER_BYTES) { return false; }
  let file: fileIo.File | undefined = undefined;
  try {
    file = await fileIo.open(fullPath, fileIo.OpenMode.READ_ONLY);
    const buf: ArrayBuffer = new ArrayBuffer(AUTH_PLACEHOLDER_BYTES);
    const readLen: number = await fileIo.read(file.fd, buf);
    if (readLen !== AUTH_PLACEHOLDER_BYTES) { return false; }
    return isBaiduAuthPlaceholderBytes(new Uint8Array(buf));
  } catch {
    return false;
  } finally {
    if (file !== undefined) {
      try { await fileIo.close(file); } catch {}
    }
  }
}

function isValidImageBytes(bytes: Uint8Array): boolean {
  if (bytes.length < MIN_IMAGE_BYTES || bytes.length > MAX_IMAGE_BYTES) { return false; }
  // JPEG
  if (bytes[0] === 0xff && bytes[1] === 0xd8 && bytes[2] === 0xff) { return true; }
  // PNG
  if (bytes[0] === 0x89 && bytes[1] === 0x50 && bytes[2] === 0x4e && bytes[3] === 0x47) { return true; }
  // GIF
  if (bytes[0] === 0x47 && bytes[1] === 0x49 && bytes[2] === 0x46 && bytes[3] === 0x38) { return true; }
  // WEBP (RIFF....WEBP)
  if (bytes.length >= 12 &&
    bytes[0] === 0x52 && bytes[1] === 0x49 && bytes[2] === 0x46 && bytes[3] === 0x46 &&
    bytes[8] === 0x57 && bytes[9] === 0x45 && bytes[10] === 0x42 && bytes[11] === 0x50) {
    return true;
  }
  return false;
}

async function ensureDirAsync(dir: string): Promise<boolean> {
  try {
    if (!(await fileIo.access(dir))) {
      await fileIo.mkdir(dir, true);
    }
    return true;
  } catch {
    return false;
  }
}

async function buildLocalIndexAsync(dir: string): Promise<void> {
  try {
    if (!(await fileIo.access(dir))) { return; }
    const names: string[] = await fileIo.listFile(dir);
    const nowSec: number = Math.floor(Date.now() / 1000);
    const ttlSec: number = Math.floor(FORUM_AVATAR_DISK_TTL_MS / 1000);
    const validEntries: AvatarDiskEntry[] = [];
    let totalBytes: number = 0;
    let purged: number = 0;

    for (let i = 0; i < names.length; i++) {
      const fileName: string = names[i];
      if (!fileName.startsWith('fa_') || !fileName.endsWith('.img')) {
        if (fileName.endsWith('.tmp')) {
          try { await fileIo.unlink(`${dir}/${fileName}`); purged++; } catch {}
        }
        continue;
      }
      const fullPath: string = `${dir}/${fileName}`;
      try {
        const stat: fileIo.Stat = await fileIo.stat(fullPath);
        const expired: boolean = stat.size < MIN_IMAGE_BYTES || (nowSec - stat.mtime) > ttlSec;
        if (expired || await isPoisonedDiskFile(fullPath, stat.size)) {
          try { await fileIo.unlink(fullPath); } catch {}
          purged++;
          continue;
        }
        const entry: AvatarDiskEntry = new AvatarDiskEntry();
        entry.fileName = fileName;
        entry.fullPath = fullPath;
        entry.size = stat.size;
        entry.mtime = stat.mtime;
        validEntries.push(entry);
        totalBytes += stat.size;
      } catch {
        // 单文件 stat 失败直接忽略
      }
    }

    // 超出文件数或总容量上限时，按最旧 mtime 异步淘汰，防止磁盘缓存长期膨胀。
    if (validEntries.length > FORUM_AVATAR_DISK_MAX_FILES || totalBytes > FORUM_AVATAR_DISK_MAX_BYTES) {
      validEntries.sort((a: AvatarDiskEntry, b: AvatarDiskEntry): number => a.mtime - b.mtime);
      let keepStart: number = 0;
      while (keepStart < validEntries.length &&
        (validEntries.length - keepStart > FORUM_AVATAR_DISK_MAX_FILES ||
          totalBytes > FORUM_AVATAR_DISK_MAX_BYTES)) {
        const evicted: AvatarDiskEntry = validEntries[keepStart];
        try { await fileIo.unlink(evicted.fullPath); } catch {}
        totalBytes -= evicted.size;
        purged++;
        keepStart++;
      }
      validEntries.splice(0, keepStart);
    }

    for (let i = 0; i < validEntries.length; i++) {
      const entry: AvatarDiskEntry = validEntries[i];
      localFileIndex.set(entry.fileName, fileUri.getUriFromPath(entry.fullPath));
    }
    hilog.info(0x0000, TAG, 'local forum avatar index ready: %{public}d files (purged=%{public}d)',
      localFileIndex.size, purged);
  } catch {
    // 目录不可读时安全退化为无本地缓存
  }
}

/** 异步扫描 `forum_avatars` 目录建内存索引并清理过期/超预算文件，不阻塞 UI 主线程。 */
export function warmLocalForumAvatarIndex(context: common.Context | undefined): void {
  if (context === undefined) { return; }
  const dir: string = avatarDir(context);
  if (indexedDir === dir) { return; }
  indexedDir = dir;
  localFileIndex.clear();
  const task: Promise<void> = buildLocalIndexAsync(dir).finally((): void => {
    if (indexingTask === task) { indexingTask = undefined; }
  });
  indexingTask = task;
}

/** 极速同步查询某吧是否已有未过期的本地头像文件，有则返回 `file://...`，否则返回空串。 */
export function lookupLocalForumAvatar(context: common.Context | undefined, forumName: string): string {
  if (context === undefined) { return ''; }
  const name: string = forumName.trim();
  if (name.length === 0) { return ''; }
  warmLocalForumAvatarIndex(context);
  const key: string = forumFileKey(name);
  const cachedUri: string | undefined = localFileIndex.get(key);
  if (cachedUri !== undefined) {
    return cachedUri;
  }
  return '';
}

/** 本地文件损坏或被清理时移出索引并异步删除，供加载失败自愈调用。 */
export function evictLocalForumAvatar(context: common.Context | undefined, forumName: string): void {
  if (context === undefined) { return; }
  const name: string = forumName.trim();
  if (name.length === 0) { return; }
  const key: string = forumFileKey(name);
  localFileIndex.delete(key);
  const fullPath: string = `${avatarDir(context)}/${key}`;
  void (async (): Promise<void> => {
    try {
      if (await fileIo.access(fullPath)) {
        await fileIo.unlink(fullPath);
      }
    } catch {
      // 删除失败不影响远端重试
    }
  })();
}

/** 后台静默把有效远端头像 URL 下载落盘，供后续打开秒出图。 */
export function warmLocalForumAvatar(context: common.Context | undefined, forumName: string, remoteUrl: string): void {
  if (context === undefined || cacheMaintenance.busy) { return; }
  const name: string = forumName.trim();
  const url: string = remoteUrl.trim();
  if (name.length === 0 || url.length === 0 || !url.startsWith('http') || isForumAvatarUrlExpired(url)) { return; }
  warmLocalForumAvatarIndex(context);
  const key: string = forumFileKey(name);
  if (localFileIndex.has(key) || warmPendingNames.has(name)) { return; }
  warmPendingNames.add(name);
  warmQueue.push(new WarmTask(context, name, url));
  pumpWarmQueue();
}

function pumpWarmQueue(): void {
  while (warmWorkers < DOWNLOAD_CONCURRENCY && warmQueue.length > 0) {
    warmWorkers++;
    void runWarmWorker();
  }
}

async function runWarmWorker(): Promise<void> {
  const client: HttpClient = new HttpClient();
  try {
    if (indexingTask !== undefined) {
      await indexingTask;
    }
    while (warmQueue.length > 0) {
      const task: WarmTask | undefined = warmQueue.shift();
      if (task === undefined) { continue; }
      try {
        if (cacheMaintenance.busy) { continue; }
        const dir: string = avatarDir(task.context);
        const key: string = forumFileKey(task.name);
        if (localFileIndex.has(key)) { continue; }
        const res: HttpResult = await client.get(task.url);
        if (!res.ok || isAuthErrorPlaceholderResponse(res) || !isValidImageBytes(res.bytes) || cacheMaintenance.busy) {
          continue;
        }
        if (!(await ensureDirAsync(dir))) { continue; }
        const targetPath: string = `${dir}/${key}`;
        const tmpPath: string = `${dir}/${key}.tmp`;
        const file: fileIo.File = await fileIo.open(
          tmpPath, fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC | fileIo.OpenMode.WRITE_ONLY
        );
        try {
          const payload: ArrayBuffer = res.bytes.byteOffset === 0 && res.bytes.byteLength === res.bytes.buffer.byteLength
            ? (res.bytes.buffer as ArrayBuffer)
            : res.bytes.buffer.slice(res.bytes.byteOffset, res.bytes.byteOffset + res.bytes.byteLength);
          await fileIo.write(file.fd, payload);
        } finally {
          await fileIo.close(file);
        }
        try {
          if (await fileIo.access(targetPath)) { await fileIo.unlink(targetPath); }
        } catch {
          // 忽略覆盖前删除失败
        }
        await fileIo.rename(tmpPath, targetPath);
        if (localFileIndex.size >= FORUM_AVATAR_DISK_MAX_FILES) {
          const oldest: IteratorResult<string> = localFileIndex.keys().next();
          if (!oldest.done) {
            localFileIndex.delete(oldest.value);
            try { await fileIo.unlink(`${dir}/${oldest.value}`); } catch {}
          }
        }
        localFileIndex.set(key, fileUri.getUriFromPath(targetPath));
      } catch {
        // 单个头像缓存失败静默忽略，不影响展示
      } finally {
        warmPendingNames.delete(task.name);
      }
    }
  } finally {
    warmWorkers = Math.max(0, warmWorkers - 1);
    if (warmQueue.length > 0 && warmWorkers < DOWNLOAD_CONCURRENCY) {
      pumpWarmQueue();
    }
  }
}
