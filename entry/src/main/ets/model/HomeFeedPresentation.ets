

export class FeedImageInfo {
  width: number = 0;
  height: number = 0;
  long: boolean = false;
  gif: boolean = false;
  origin: string = '';
  /** 列表小缩略图（media.big_pic / feed_pic.small_pic_url） */
  thumb: string = '';
  /** 列表高清图（media.src_pic / feed_pic.big_pic_url） */
  high: string = '';
  /** 带 `g=0` 的静态首帧通道（首页 `cdn_src` / 列表 `big_pic` 等） */
  staticUrl: string = '';
  /** 原图字节数 */
  originBytes: number = 0;
}

export interface FeedImageVariants {
  thumb?: string;
  high?: string;
  staticUrl?: string;
  gif?: boolean;
  originBytes?: number;
}

const imageInfo: Map<string, FeedImageInfo> = new Map();
const measuredInfo: Map<string, FeedImageInfo> = new Map();

export function rememberFeedImage(url: string, width: number, height: number,
  long: boolean, origin: string, variants?: FeedImageVariants): void {
  if (url.length === 0) { return; }
  const info: FeedImageInfo = new FeedImageInfo();
  info.width = width > 0 ? width : 0;
  info.height = height > 0 ? height : 0;
  info.long = long;
  info.origin = origin;
  if (variants !== undefined) {
    info.thumb = variants.thumb ?? '';
    info.high = variants.high ?? '';
    info.staticUrl = variants.staticUrl ?? '';
    info.gif = variants.gif === true;
    const bytes: number = variants.originBytes ?? 0;
    info.originBytes = Number.isFinite(bytes) && bytes > 0 ? bytes : 0;
  }
  if (imageInfo.size >= 1200 && !imageInfo.has(url)) { imageInfo.clear(); }
  imageInfo.set(url, info);
}

/** 记下一次 `Image.onComplete` 确认过的实际加载尺寸（无效值直接丢弃），并保留已登记的多档位地址。 */
export function rememberMeasuredImage(url: string, width: number, height: number,
  long: boolean, origin: string): void {
  if (url.length === 0 || !(width > 0) || !(height > 0)) { return; }
  const declared: FeedImageInfo | undefined = imageInfo.get(url);
  const info: FeedImageInfo = new FeedImageInfo();
  info.width = width;
  info.height = height;
  info.long = long;
  info.origin = origin.length > 0 ? origin : (declared !== undefined ? declared.origin : '');
  if (declared !== undefined) {
    info.thumb = declared.thumb;
    info.high = declared.high;
    info.staticUrl = declared.staticUrl;
    info.gif = declared.gif;
    info.originBytes = declared.originBytes;
  }
  if (measuredInfo.size >= 1200 && !measuredInfo.has(url)) { measuredInfo.clear(); }
  measuredInfo.set(url, info);
}

/** 已确认的实际尺寸 > 服务端声明尺寸 > 空（空 = 只能先按占位框渲染）。 */
export function feedImageInfo(url: string): FeedImageInfo {
  const measured: FeedImageInfo | undefined = measuredInfo.get(url);
  if (measured !== undefined) { return measured; }
  return imageInfo.get(url) ?? new FeedImageInfo();
}

export function feedPreviewInfo(url: string): FeedImageInfo {
  const declared: FeedImageInfo | undefined = imageInfo.get(url);
  if (declared !== undefined && declared.width > 0 && declared.height > 0) { return declared; }
  return feedImageInfo(url);
}

/** 预览尺寸口径（vp）。两个帖子列表入口共用，不各自发明一套。 */
export const PREVIEW_ROW_H: number = 200;
export const PREVIEW_SINGLE_MAX_H: number = 280;
export const PREVIEW_MULTI_MAX_W: number = 240;
export const CARD_IMAGE_GAP: number = 6;
export const FULL_BLEED_IMAGE_GAP: number = 4;
export const PREVIEW_GAP: number = CARD_IMAGE_GAP;
export const PREVIEW_RADIUS: number = 9;
/** 长图判定：显式标记，或高宽比大于 `PREVIEW_LONG_HEIGHT_RATIO`（宽高比小于 `PREVIEW_LONG_RATIO`） */
export const PREVIEW_LONG_HEIGHT_RATIO: number = 2.7;
export const PREVIEW_LONG_RATIO: number = 1 / PREVIEW_LONG_HEIGHT_RATIO;

export const BODY_RADIUS: number = 9;
/** 内容区宽度拿不到时的兜底（vp） */
export const BODY_MIN_BOX_W: number = 240;
/**
 * 正文单图在服务端与实测**都没给尺寸**时的兜底比例（宽/高）。
 */
export const BODY_FALLBACK_ASPECT: number = 1.5;

export class FeedImageBox {
  width: number = 0;
  height: number = PREVIEW_ROW_H;
  long: boolean = false;
  /** false = 还没有尺寸，当前是占位框，加载成功后要按真实尺寸校正一次 */
  known: boolean = false;
}
