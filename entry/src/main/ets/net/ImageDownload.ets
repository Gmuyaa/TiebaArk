/** 图片字节下载：导出与超分共用的唯一取图入口，带并发去重与会话级 LRU 内存缓存。 */
import { HttpClient, HttpResult } from './HttpClient';

/** 贴吧图片 CDN 与主站同一套 UA 约定（空 UA 会被拦） */
import { TiebaClientProfile } from './TiebaClientProfile';

const IMAGE_UA: string = TiebaClientProfile.USER_AGENT;
const MAX_IMAGE_BYTES: number = 24 * 1024 * 1024;
const MAX_CACHE_ENTRIES: number = 6;
const MAX_CACHE_BYTES: number = 32 * 1024 * 1024;

const bytesCache: Map<string, Uint8Array> = new Map<string, Uint8Array>();
const cacheOrder: string[] = [];
const inFlightRequests: Map<string, Promise<Uint8Array>> = new Map<string, Promise<Uint8Array>>();
let cachedTotalBytes: number = 0;

function touchCacheKey(url: string): void {
  const index: number = cacheOrder.indexOf(url);
  if (index >= 0) {
    cacheOrder.splice(index, 1);
  }
  cacheOrder.push(url);
}

function storeCachedBytes(url: string, bytes: Uint8Array): void {
  if (bytes.length > MAX_CACHE_BYTES) {
    return;
  }
  const existing: Uint8Array | undefined = bytesCache.get(url);
  if (existing !== undefined) {
    cachedTotalBytes -= existing.length;
  }
  bytesCache.set(url, bytes);
  cachedTotalBytes += bytes.length;
  touchCacheKey(url);
  while (cacheOrder.length > MAX_CACHE_ENTRIES || cachedTotalBytes > MAX_CACHE_BYTES) {
    const oldest: string | undefined = cacheOrder.shift();
    if (oldest === undefined) {
      break;
    }
    const removed: Uint8Array | undefined = bytesCache.get(oldest);
    if (removed !== undefined) {
      cachedTotalBytes -= removed.length;
      bytesCache.delete(oldest);
    }
  }
}

/** 同步检查内存缓存：已拉取过的当前/邻页图片可零延迟就绪，不再发起重复网络请求。 */
export function peekCachedImageBytes(url: string): Uint8Array | null {
  if (url.length === 0) {
    return null;
  }
  const hit: Uint8Array | undefined = bytesCache.get(url);
  if (hit === undefined) {
    return null;
  }
  touchCacheKey(url);
  return hit;
}

/** 退出看图会话时释放临时字节缓存，避免后台常驻占用大块内存。 */
export function clearImageBytesCache(): void {
  bytesCache.clear();
  cacheOrder.length = 0;
  cachedTotalBytes = 0;
}

async function downloadImageBytes(url: string): Promise<Uint8Array> {
  const client: HttpClient = new HttpClient();
  client.userAgent = IMAGE_UA;
  const result: HttpResult = await client.get(url);
  if (!result.ok) {
    throw new Error(result.error.length > 0 ? result.error : `下载失败（HTTP ${result.code}）`);
  }
  if (result.bytes.length === 0) {
    throw new Error('下载内容为空');
  }
  if (result.bytes.length > MAX_IMAGE_BYTES) {
    throw new Error('图片过大，暂不支持导出');
  }
  storeCachedBytes(url, result.bytes);
  return result.bytes;
}

export async function fetchImageBytes(url: string): Promise<Uint8Array> {
  if (url.length === 0) {
    throw new Error('图片地址为空');
  }
  const cached: Uint8Array | null = peekCachedImageBytes(url);
  if (cached !== null) {
    return cached;
  }
  const existing: Promise<Uint8Array> | undefined = inFlightRequests.get(url);
  if (existing !== undefined) {
    return existing;
  }
  const task: Promise<Uint8Array> = downloadImageBytes(url).finally((): void => {
    if (inFlightRequests.get(url) === task) {
      inFlightRequests.delete(url);
    }
  });
  inFlightRequests.set(url, task);
  return task;
}
