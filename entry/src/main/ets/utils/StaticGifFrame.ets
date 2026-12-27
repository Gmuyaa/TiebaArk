/**
 * 关闭动图自动播放时将 GIF 源解码为静态首帧 PixelMap（百度 CDN 部分 `g=0` 通道仍返回完整 GIF89a）。
 * 复用共享 `HttpClient`（`rcp.Session` 长连接池）并带小容量有界字节缓存与首帧降采样，控制显存与流量。
 */
import { image } from '@kit.ImageKit';
import { HttpClient, HttpResult } from '../net/HttpClient';

const MAX_CACHED_ENTRIES: number = 16;
const MAX_CACHED_BYTES: number = 8 * 1024 * 1024;
const MAX_SINGLE_CACHE_BYTES: number = 2 * 1024 * 1024;
const DEFAULT_MAX_EDGE_PX: number = 720;

const inFlight: Map<string, Promise<ArrayBuffer | undefined>> = new Map();
const byteCache: Map<string, ArrayBuffer> = new Map();
let byteCacheTotal: number = 0;

function rememberBytes(url: string, buffer: ArrayBuffer): void {
  if (buffer.byteLength === 0 || buffer.byteLength > MAX_SINGLE_CACHE_BYTES) {
    return;
  }
  const existing: ArrayBuffer | undefined = byteCache.get(url);
  if (existing !== undefined) {
    byteCacheTotal -= existing.byteLength;
    byteCache.delete(url);
  }
  while (byteCache.size >= MAX_CACHED_ENTRIES || byteCacheTotal + buffer.byteLength > MAX_CACHED_BYTES) {
    const oldest: IteratorResult<string> = byteCache.keys().next();
    if (oldest.done) { break; }
    const evicted: ArrayBuffer | undefined = byteCache.get(oldest.value);
    byteCache.delete(oldest.value);
    if (evicted !== undefined) {
      byteCacheTotal -= evicted.byteLength;
    }
  }
  byteCache.set(url, buffer);
  byteCacheTotal += buffer.byteLength;
}

function fetchBytes(url: string): Promise<ArrayBuffer | undefined> {
  const cached: ArrayBuffer | undefined = byteCache.get(url);
  if (cached !== undefined) {
    return Promise.resolve(cached);
  }
  const existing: Promise<ArrayBuffer | undefined> | undefined = inFlight.get(url);
  if (existing !== undefined) {
    return existing;
  }
  const task: Promise<ArrayBuffer | undefined> = (async (): Promise<ArrayBuffer | undefined> => {
    try {
      const res: HttpResult = await new HttpClient().get(url);
      if (!res.ok || res.bytes.length === 0) {
        return undefined;
      }
      const buf: ArrayBuffer = res.bytes.byteOffset === 0 && res.bytes.byteLength === res.bytes.buffer.byteLength
        ? (res.bytes.buffer as ArrayBuffer)
        : res.bytes.buffer.slice(res.bytes.byteOffset, res.bytes.byteOffset + res.bytes.byteLength);
      rememberBytes(url, buf);
      return buf;
    } catch (_) {
      return undefined;
    } finally {
      inFlight.delete(url);
    }
  })();
  inFlight.set(url, task);
  return task;
}

export interface StaticGifFrameResult {
  frame: image.PixelMap | undefined;
  isGif: boolean;
}

function hasGifHeader(buffer: ArrayBuffer): boolean {
  if (buffer.byteLength < 6) {
    return false;
  }
  const bytes: Uint8Array = new Uint8Array(buffer, 0, 6);
  // 'G'(71) 'I'(73) 'F'(70) '8'(56) ('7'(55)|'9'(57)) 'a'(97)
  return bytes[0] === 71 && bytes[1] === 73 && bytes[2] === 70 &&
    bytes[3] === 56 && (bytes[4] === 55 || bytes[4] === 57) && bytes[5] === 97;
}

/** 每次返回独立 PixelMap 及实际文件头是否为 GIF，由调用方在离树或换源时释放。 */
export async function loadStaticGifFrameWithMeta(url: string,
  maxEdgePx: number = DEFAULT_MAX_EDGE_PX): Promise<StaticGifFrameResult> {
  if (url.length === 0) {
    return { frame: undefined, isGif: false };
  }
  const buffer: ArrayBuffer | undefined = await fetchBytes(url);
  if (buffer === undefined || buffer.byteLength === 0) {
    return { frame: undefined, isGif: false };
  }
  const isGif: boolean = hasGifHeader(buffer);
  let source: image.ImageSource | undefined = undefined;
  try {
    source = image.createImageSource(buffer);
    let options: image.DecodingOptions = { index: 0 };
    if (maxEdgePx > 0) {
      try {
        const info: image.ImageInfo = await source.getImageInfo();
        const w: number = info.size.width;
        const h: number = info.size.height;
        const longest: number = Math.max(w, h);
        if (w > 0 && h > 0 && longest > maxEdgePx) {
          const scale: number = maxEdgePx / longest;
          options = {
            index: 0,
            desiredSize: {
              width: Math.max(1, Math.round(w * scale)),
              height: Math.max(1, Math.round(h * scale))
            }
          };
        }
      } catch (_) {
        // 头部尺寸读取失败时回落默认首帧解码
      }
    }
    const frame: image.PixelMap = await source.createPixelMap(options);
    return { frame, isGif };
  } catch (_) {
    return { frame: undefined, isGif };
  } finally {
    if (source !== undefined) {
      try { await source.release(); } catch (_) {}
    }
  }
}

/** 每次返回独立 PixelMap，由调用方在离树或换源时调用 `releaseStaticGifFrame` 释放。 */
export async function loadStaticGifFrame(url: string,
  maxEdgePx: number = DEFAULT_MAX_EDGE_PX): Promise<image.PixelMap | undefined> {
  const result: StaticGifFrameResult = await loadStaticGifFrameWithMeta(url, maxEdgePx);
  return result.frame;
}

export function releaseStaticGifFrame(frame: image.PixelMap | undefined): void {
  if (frame === undefined) {
    return;
  }
  void frame.release().catch((): void => {});
}
