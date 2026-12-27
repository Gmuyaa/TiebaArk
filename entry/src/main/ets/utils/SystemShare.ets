/** 网页分享与快捷分享操作公共入口，封装 Share Kit 富内容卡片、剪贴板与浏览器打开。 */
import { common } from '@kit.AbilityKit';
import { uniformTypeDescriptor } from '@kit.ArkData';
import { pasteboard } from '@kit.BasicServicesKit';
import { image } from '@kit.ImageKit';
import { systemShare } from '@kit.ShareKit';
import { formatCopyShareText } from '../model/SharePayload';
import { fetchImageBytes, peekCachedImageBytes } from '../net/ImageDownload';

/** Share Kit IPC 单条 thumbnail 上限为 32 KB，留 4 KB 余量避免 want 超限。 */
const MAX_SHARE_THUMBNAIL_BYTES: number = 28 * 1024;
const THUMBNAIL_MAX_SIDE: number = 200;
const THUMBNAIL_FETCH_TIMEOUT_MS: number = 550;

export class ShareWebPageOptions {
  description: string = '';
  thumbnailUrl: string = '';
  label: string = 'HYPERLINK';
}

function isHttpImageUrl(url: string): boolean {
  const lower: string = url.trim().toLowerCase();
  return lower.startsWith('https://') || lower.startsWith('http://');
}

function exactArrayBuffer(bytes: Uint8Array): ArrayBuffer {
  if (bytes.byteOffset === 0 && bytes.byteLength === bytes.buffer.byteLength) {
    return bytes.buffer as ArrayBuffer;
  }
  return bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength) as ArrayBuffer;
}

async function fetchThumbnailBytesWithinBudget(url: string): Promise<Uint8Array | null> {
  if (!isHttpImageUrl(url)) { return null; }
  const cached: Uint8Array | null = peekCachedImageBytes(url);
  if (cached !== null && cached.byteLength > 0) {
    return cached;
  }
  let timerId: number = -1;
  try {
    const timeout = new Promise<Uint8Array | null>((resolve) => {
      timerId = setTimeout((): void => { resolve(null); }, THUMBNAIL_FETCH_TIMEOUT_MS);
    });
    const fetched: Promise<Uint8Array | null> = fetchImageBytes(url)
      .then((bytes: Uint8Array): Uint8Array | null => (bytes.byteLength > 0 ? bytes : null))
      .catch((): Uint8Array | null => null);
    return await Promise.race([fetched, timeout]);
  } finally {
    if (timerId >= 0) {
      clearTimeout(timerId);
    }
  }
}

async function encodeShareThumbnail(rawBytes: Uint8Array): Promise<Uint8Array | undefined> {
  let source: image.ImageSource | null = null;
  let pixelMap: image.PixelMap | null = null;
  let packer: image.ImagePacker | null = null;
  try {
    source = image.createImageSource(exactArrayBuffer(rawBytes));
    const info: image.ImageInfo = await source.getImageInfo();
    const srcW: number = info.size.width;
    const srcH: number = info.size.height;
    if (srcW <= 0 || srcH <= 0) { return undefined; }
    const scale: number = Math.min(1, THUMBNAIL_MAX_SIDE / Math.max(srcW, srcH));
    const targetW: number = Math.max(1, Math.round(srcW * scale));
    const targetH: number = Math.max(1, Math.round(srcH * scale));
    pixelMap = await source.createPixelMap({
      desiredSize: { width: targetW, height: targetH }
    });
    packer = image.createImagePacker();
    const qualities: number[] = [75, 50, 30];
    for (let i = 0; i < qualities.length; i++) {
      const packed: ArrayBuffer = await packer.packToData(pixelMap, {
        format: 'image/jpeg',
        quality: qualities[i]
      });
      if (packed.byteLength > 0 && packed.byteLength <= MAX_SHARE_THUMBNAIL_BYTES) {
        return new Uint8Array(packed);
      }
    }
    return undefined;
  } catch (_) {
    return undefined;
  } finally {
    if (packer !== null) {
      try { await packer.release(); } catch (_) {}
    }
    if (pixelMap !== null) {
      try { await pixelMap.release(); } catch (_) {}
    }
    if (source !== null) {
      try { await source.release(); } catch (_) {}
    }
  }
}

async function resolveShareThumbnail(url: string): Promise<Uint8Array | undefined> {
  if (url.trim().length === 0) { return undefined; }
  const raw: Uint8Array | null = await fetchThumbnailBytesWithinBudget(url.trim());
  if (raw === null) { return undefined; }
  return await encodeShareThumbnail(raw);
}

export async function shareWebPage(
  context: common.UIAbilityContext,
  title: string,
  url: string,
  options?: ShareWebPageOptions
): Promise<void> {
  const description: string = options !== undefined ? options.description.trim() : '';
  const thumbnailUrl: string = options !== undefined ? options.thumbnailUrl.trim() : '';
  const label: string = options !== undefined && options.label.trim().length > 0
    ? options.label.trim() : 'HYPERLINK';
  const thumbnail: Uint8Array | undefined = thumbnailUrl.length > 0
    ? await resolveShareThumbnail(thumbnailUrl)
    : undefined;

  const record: systemShare.SharedRecord = {
    utd: uniformTypeDescriptor.UniformDataType.HYPERLINK,
    content: url,
    title: title,
    label: label
  };
  if (description.length > 0) {
    record.description = description;
  }
  if (thumbnail !== undefined) {
    record.thumbnail = thumbnail;
  }
  const data: systemShare.SharedData = new systemShare.SharedData(record);
  const controller: systemShare.ShareController = new systemShare.ShareController(data);
  await controller.show(context, {
    previewMode: systemShare.SharePreviewMode.DEFAULT,
    selectionMode: systemShare.SelectionMode.SINGLE
  });
}

export async function copyShareLink(url: string): Promise<boolean> {
  const clean: string = url.trim();
  if (clean.length === 0) { return false; }
  try {
    await pasteboard.getSystemPasteboard().setData(
      pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, clean)
    );
    return true;
  } catch (_) {
    return false;
  }
}

export async function copyShareText(title: string, url: string, description: string = ''): Promise<boolean> {
  const payload: string = formatCopyShareText(title, url, description);
  if (payload.length === 0) { return false; }
  try {
    await pasteboard.getSystemPasteboard().setData(
      pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, payload)
    );
    return true;
  } catch (_) {
    return false;
  }
}

export async function openShareLinkInBrowser(context: common.UIAbilityContext, url: string): Promise<boolean> {
  const clean: string = url.trim();
  if (clean.length === 0) { return false; }
  try {
    await context.openLink(clean, { appLinkingOnly: false });
    return true;
  } catch (_) {
    return false;
  }
}
