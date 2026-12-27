import { common } from '@kit.AbilityKit';
import { fileIo } from '@kit.CoreFileKit';
import { encodeUtf8 } from '../utils/TextCodec';

// 只序列化展示字段：本文件不落会话、响应体与帖子数据。
export interface StoredForumItem {
  fid: number; fname: string; avatar: string; level: number; levelName: string;
  currentScore: number; nextScore: number; isSigned: boolean; signKnown: boolean;
}
export interface StoredForumHeader {
  fid: number; fname: string; avatar: string; followed: boolean | undefined;
  level: number; levelName: string; currentScore: number; nextScore: number;
  signed: boolean | undefined; missedDays: number;
  continuousCount?: number; totalCount?: number;
  heroColor?: string;
  day: string; accessedAt: number; fetchedAt: number;
}
export interface StoredForumSnapshot {
  version: number; uid: number; fetchedAt: number; day: string;
  guideFetchedAt: number; guideDay: string; hasGuide: boolean; hasMore: boolean;
  items: StoredForumItem[]; headers: StoredForumHeader[];
}

const VERSION: number = 1;
const MAX_AGE_MS: number = 7 * 24 * 60 * 60 * 1000;
const MAX_BYTES: number = 512 * 1024;
const MAX_ACCOUNT_FILES: number = 4;
let writeQueue: Promise<void> = Promise.resolve();
let pending: StoredForumSnapshot | undefined = undefined;
let pendingContext: common.UIAbilityContext | undefined = undefined;
let timer: number = -1;

function path(context: common.UIAbilityContext, uid: number): string {
  return `${context.filesDir}/forum-read-v${VERSION}-${uid}.json`;
}

function validItem(item: StoredForumItem): boolean {
  return Number.isSafeInteger(item.fid) && item.fid > 0 && typeof item.fname === 'string' &&
    typeof item.avatar === 'string' && typeof item.level === 'number' &&
    typeof item.levelName === 'string' && typeof item.currentScore === 'number' &&
    typeof item.nextScore === 'number' && typeof item.isSigned === 'boolean' &&
    typeof item.signKnown === 'boolean';
}

class SnapshotFile {
  path: string = '';
  modified: number = 0;
}

/** 离线吧信息属于 filesDir 的显示快照：不扫用户数据，只治理本模块确定的文件名。 */
export function trimForumSnapshotFiles(context: common.UIAbilityContext, keepUid: number): void {
  try {
    const files: SnapshotFile[] = [];
    const now: number = Date.now();
    for (const name of fileIo.listFileSync(context.filesDir)) {
      if (!/^forum-read-v1-[1-9][0-9]*\.json(?:\.tmp)?$/.test(name)) { continue; }
      const filename: string = `${context.filesDir}/${name}`;
      const stat: fileIo.Stat = fileIo.lstatSync(filename);
      if (stat.isSymbolicLink() || !stat.isFile()) { continue; }
      const age: number = now - stat.mtime * 1000;
      const temporary: boolean = name.endsWith('.tmp');
      if ((temporary && age > 10 * 60 * 1000) || age > MAX_AGE_MS || stat.size > MAX_BYTES) {
        fileIo.unlinkSync(filename);
      } else if (!temporary) {
        const item: SnapshotFile = new SnapshotFile();
        item.path = filename; item.modified = stat.mtime;
        files.push(item);
      }
    }
    files.sort((a: SnapshotFile, b: SnapshotFile): number => a.modified - b.modified);
    let count: number = files.length;
    const keep: string = path(context, keepUid);
    for (const item of files) {
      if (count <= MAX_ACCOUNT_FILES) { break; }
      if (item.path !== keep) { fileIo.unlinkSync(item.path); count -= 1; }
    }
  } catch (_) { /* 维护失败不影响读取；既有加载仍校验大小、内容和7天有效期。 */ }
}

/** 读取本账号的落盘快照；没有可用快照返回 `undefined`，读取时会顺带裁掉过期文件。 */
export function loadForumSnapshot(context: common.UIAbilityContext, uid: number): StoredForumSnapshot | undefined {
  if (!Number.isSafeInteger(uid) || uid <= 0) { return undefined; }
  trimForumSnapshotFiles(context, uid);
  try {
    const filename: string = path(context, uid);
    if (!fileIo.accessSync(filename) || fileIo.statSync(filename).size > MAX_BYTES) { return undefined; }
    const value: StoredForumSnapshot = JSON.parse(fileIo.readTextSync(filename)) as StoredForumSnapshot;
    const age: number = Date.now() - value.fetchedAt;
    if (value.version !== VERSION || value.uid !== uid || !Number.isFinite(age) || age < 0 ||
      age > MAX_AGE_MS || !Array.isArray(value.items) || !Array.isArray(value.headers) ||
      typeof value.hasGuide !== 'boolean' || typeof value.hasMore !== 'boolean' ||
      typeof value.day !== 'string' || typeof value.guideDay !== 'string' ||
      typeof value.guideFetchedAt !== 'number' || value.headers.length > 256 ||
      !value.items.every(validItem)) { return undefined; }
    for (const header of value.headers) {
      if (!Number.isSafeInteger(header.fid) || header.fid <= 0 || typeof header.fname !== 'string' ||
        typeof header.avatar !== 'string' || typeof header.level !== 'number' ||
        typeof header.levelName !== 'string' || typeof header.currentScore !== 'number' ||
        typeof header.nextScore !== 'number' || typeof header.day !== 'string' ||
        typeof header.accessedAt !== 'number' || typeof header.fetchedAt !== 'number' ||
        typeof header.missedDays !== 'number' ||
        (header.continuousCount !== undefined && !Number.isSafeInteger(header.continuousCount)) ||
        (header.totalCount !== undefined && !Number.isSafeInteger(header.totalCount)) ||
        (header.heroColor !== undefined && typeof header.heroColor !== 'string')) { return undefined; }
    }
    return value;
  } catch (_) { return undefined; }
}

async function trimForumSnapshotFilesAsync(context: common.UIAbilityContext, keepUid: number): Promise<void> {
  try {
    const files: SnapshotFile[] = [];
    const now: number = Date.now();
    const names: string[] = await fileIo.listFile(context.filesDir);
    for (const name of names) {
      if (!/^forum-read-v1-[1-9][0-9]*\.json(?:\.tmp)?$/.test(name)) { continue; }
      const filename: string = `${context.filesDir}/${name}`;
      const stat: fileIo.Stat = await fileIo.lstat(filename);
      if (stat.isSymbolicLink() || !stat.isFile()) { continue; }
      const age: number = now - stat.mtime * 1000;
      const temporary: boolean = name.endsWith('.tmp');
      if ((temporary && age > 10 * 60 * 1000) || age > MAX_AGE_MS || stat.size > MAX_BYTES) {
        await fileIo.unlink(filename);
      } else if (!temporary) {
        const item: SnapshotFile = new SnapshotFile();
        item.path = filename; item.modified = stat.mtime;
        files.push(item);
      }
    }
    files.sort((a: SnapshotFile, b: SnapshotFile): number => a.modified - b.modified);
    let count: number = files.length;
    const keep: string = path(context, keepUid);
    for (const item of files) {
      if (count <= MAX_ACCOUNT_FILES) { break; }
      if (item.path !== keep) { await fileIo.unlink(item.path); count -= 1; }
    }
  } catch (_) { /* 维护失败不影响读取；既有加载仍校验大小、内容和7天有效期。 */ }
}

function fit(snapshot: StoredForumSnapshot): string {
  // 只有 Header LRU 是有界集合；guide 保留真实已抓取的范围。
  snapshot.headers.sort((a: StoredForumHeader, b: StoredForumHeader): number => a.accessedAt - b.accessedAt);
  if (snapshot.headers.length > 256) {
    snapshot.headers.splice(0, snapshot.headers.length - 256);
  }
  while (snapshot.headers.length > 0) {
    const body: string = JSON.stringify(snapshot);
    if (encodeUtf8(body).byteLength <= MAX_BYTES) { return body; }
    // 超限时成批淘汰最旧 header，避免逐条重复全量序列化。
    snapshot.headers.splice(0, Math.max(1, Math.ceil(snapshot.headers.length / 4)));
  }
  return JSON.stringify(snapshot);
}

async function write(context: common.UIAbilityContext, snapshot: StoredForumSnapshot): Promise<void> {
  const body: string = fit(snapshot);
  if (encodeUtf8(body).byteLength > MAX_BYTES) { return; }
  const filename: string = path(context, snapshot.uid);
  const temp: string = `${filename}.tmp`;
  const file: fileIo.File = await fileIo.open(temp,
    fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
  try {
    await fileIo.write(file.fd, body);
  } finally { await fileIo.close(file); }
  await fileIo.rename(temp, filename);
  await trimForumSnapshotFilesAsync(context, snapshot.uid);
}

function flush(): void {
  if (timer >= 0) { clearTimeout(timer); timer = -1; }
  const snapshot: StoredForumSnapshot | undefined = pending;
  const context: common.UIAbilityContext | undefined = pendingContext;
  pending = undefined; pendingContext = undefined;
  if (snapshot === undefined || context === undefined) { return; }
  writeQueue = writeQueue.then(async (): Promise<void> => { await write(context, snapshot); }).catch((): void => {});
}

export function saveForumSnapshot(context: common.UIAbilityContext, snapshot: StoredForumSnapshot,
  urgent: boolean = false): void {
  pending = snapshot; pendingContext = context;
  if (urgent) { flush(); return; }
  if (timer < 0) { timer = setTimeout(flush, 500) as number; }
}

export function deleteForumSnapshot(context: common.UIAbilityContext, uid: number): Promise<void> {
  if (uid <= 0) { return Promise.resolve(); }
  if (pending?.uid === uid) {
    if (timer >= 0) { clearTimeout(timer); timer = -1; }
    pending = undefined; pendingContext = undefined;
  }
  writeQueue = writeQueue.then(async (): Promise<void> => {
    const filename: string = path(context, uid);
    if (await fileIo.access(filename)) { await fileIo.unlink(filename); }
  }).catch((): void => {});
  return writeQueue;
}
