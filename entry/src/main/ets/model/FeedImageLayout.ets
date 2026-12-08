import {
  FeedImageBox, FeedImageInfo, PREVIEW_GAP, PREVIEW_LONG_RATIO, PREVIEW_MULTI_MAX_W, PREVIEW_ROW_H,
  PREVIEW_SINGLE_MAX_H
} from './HomeFeedPresentation';
import { ReadingDecodeSize, readingDecodeSize } from './PostImageLayout';

/** 单个信息流缩略图的目标解码上限，不代表整个页面的实际内存上限。 */
export const FEED_IMAGE_DECODE_PIXELS: number = 2 * 1024 * 1024;
export const FEED_IMAGE_DECODE_EDGE: number = 8192;
/** 单张长图卡片顶部裁切框的宽高比（3:5 竖长预览窗）。 */
export const FEED_SINGLE_LONG_RATIO: number = 0.6;

/** 新版信息流最多展示前三张；这里仅产出预览下标，原图序列仍由页面持有。 */
export function modernFeedPreviewIndices(total: number): number[] {
  const result: number[] = [];
  const count: number = Number.isFinite(total) ? Math.min(3, Math.max(0, Math.floor(total))) : 0;
  for (let index: number = 0; index < count; index++) { result.push(index); }
  return result;
}

/** 总数只附在最后一张可见预览上，且取完整序列的数量。 */
export function modernFeedTotalLabel(total: number, index: number): string {
  return Number.isFinite(total) && total >= 3 && index === 2 ? `共 ${Math.floor(total)} 张` : '';
}

function usableWidth(contentWidth: number): number {
  return Number.isFinite(contentWidth) && contentWidth > 0 ? contentWidth : PREVIEW_MULTI_MAX_W;
}

function validInfo(info: FeedImageInfo): boolean {
  return Number.isFinite(info.width) && Number.isFinite(info.height) && info.width > 0 && info.height > 0 &&
    Number.isFinite(info.width / info.height) && info.width / info.height > 0;
}

function nativeScale(density: number): number {
  const safeDensity: number = Number.isFinite(density) && density > 0 ? Math.max(1, density) : 1;
  // 单图保留小图上限：换算为 vp 后最多放大 1.5 倍；多图以铺满方格为准。
  return 1.5 / safeDensity;
}

/**
 * 可见张数 → 列数。2 张、4 张排两列（4 张 `2+2` 而不是 `3+1` 的孤儿格），
 * 其余排三列：贴吧单楼封顶 9 张，`3×3` 正好铺满，不会剩下不满的行。
 */
export function modernFeedColumns(visible: number): number {
  const count: number = Number.isFinite(visible) ? Math.max(0, Math.floor(visible)) : 0;
  if (count <= 1) { return 1; }
  return count === 2 || count === 4 ? 2 : 3;
}

export function modernFeedGapForColumns(contentWidth: number, columns: number,
  preferredGap: number = PREVIEW_GAP): number {
  if (!Number.isFinite(columns) || columns < 2) { return 0; }
  const gap: number = Number.isFinite(preferredGap) && preferredGap >= 0 ? preferredGap : PREVIEW_GAP;
  return Math.min(gap, usableWidth(contentWidth) / (columns * 2));
}

export function modernFeedImageGap(contentWidth: number, total: number,
  preferredGap: number = PREVIEW_GAP): number {
  return modernFeedGapForColumns(contentWidth, modernFeedColumns(modernFeedPreviewIndices(total).length), preferredGap);
}

/** 单图常规比例完整等比适配；单张长图按 3:5 竖框顶部裁切；多图固定为等宽正方形。 */
export function modernFeedImageBox(info: FeedImageInfo, contentWidth: number,
  total: number, density: number, preferredGap: number = PREVIEW_GAP): FeedImageBox {
  return modernFeedImageBoxForColumns(info, contentWidth,
    modernFeedColumns(modernFeedPreviewIndices(total).length), density, preferredGap);
}

/** 显式列数的版本：正文方阵铺开全部图片时，列数不能从「最多 3 张预览」里推。 */
export function modernFeedImageBoxForColumns(info: FeedImageInfo, contentWidth: number,
  columns: number, density: number, preferredGap: number = PREVIEW_GAP): FeedImageBox {
  const box: FeedImageBox = new FeedImageBox();
  const width: number = usableWidth(contentWidth);
  const columnCount: number = Number.isFinite(columns) && columns > 0 ? Math.floor(columns) : 1;
  // 列宽 = (行宽 − 间距 × (列数 − 1)) / 列数；间距与列宽同源，保证整行正好铺满。
  box.width = columnCount > 1
    ? (width - modernFeedGapForColumns(width, columnCount, preferredGap) * (columnCount - 1)) / columnCount : width;
  box.height = columnCount > 1 ? box.width : Math.min(PREVIEW_ROW_H, width / 1.5);
  if (!validInfo(info)) { return box; }
  const ratio: number = info.width / info.height;
  box.known = true;
  box.long = info.long || ratio < PREVIEW_LONG_RATIO;
  if (columnCount < 2) {
    const nativeWidth: number = info.width * nativeScale(density);
    if (box.long && ratio < FEED_SINGLE_LONG_RATIO && nativeWidth / ratio > PREVIEW_SINGLE_MAX_H) {
      box.width = Math.min(width, PREVIEW_SINGLE_MAX_H * FEED_SINGLE_LONG_RATIO);
      box.height = Math.min(PREVIEW_SINGLE_MAX_H, box.width / FEED_SINGLE_LONG_RATIO);
    } else {
      box.width = Math.min(width, nativeWidth, PREVIEW_SINGLE_MAX_H * ratio);
      box.height = box.width / ratio;
    }
  }
  return box;
}

/** 绘制区与裁切框分离，图片等比铺满外框；超出部分由外框统一裁切和圆角。 */
export class FeedImagePlacement {
  width: number = 0;
  height: number = 0;
  x: number = 0;
  y: number = 0;
}

export function modernFeedImagePlacement(info: FeedImageInfo, box: FeedImageBox,
  _density: number): FeedImagePlacement {
  const result: FeedImagePlacement = new FeedImagePlacement();
  result.width = box.width;
  result.height = box.height;
  if (!validInfo(info)) { return result; }
  // 单图宽高与放大上限已由 modernFeedImageBox 决定；多图即使源图较小也要填满等大方格。
  const scale: number = Math.max(box.width / info.width, box.height / info.height);
  result.width = info.width * scale;
  result.height = info.height * scale;
  result.x = (box.width - result.width) / 2;
  result.y = box.long ? 0 : (box.height - result.height) / 2;
  return result;
}

/** 以最终绘制宽度解码，避免先按 Contain 的细条解码、再放大裁切造成模糊。 */
export function modernFeedDecodeSize(info: FeedImageInfo, box: FeedImageBox,
  density: number): ReadingDecodeSize | undefined {
  const placement: FeedImagePlacement = modernFeedImagePlacement(info, box, density);
  const size: ReadingDecodeSize | undefined = readingDecodeSize(info, placement.width, density);
  if (size === undefined) { return undefined; }
  const factor: number = Math.min(1, FEED_IMAGE_DECODE_EDGE / Math.max(size.width, size.height),
    Math.sqrt(FEED_IMAGE_DECODE_PIXELS / size.width / size.height));
  size.width = Math.max(1, Math.floor(size.width * factor));
  size.height = Math.max(1, Math.floor(size.height * factor));
  return size;
}

/** 在正常大小的 Image 节点上做等比绘制变换；不用超高节点向父布局申请高度。 */
export class FeedImageTransform {
  scale: number = 1;
  xPercent: number = 0;
  yPercent: number = 0;
}

export function modernFeedImageTransform(info: FeedImageInfo, box: FeedImageBox,
  density: number): FeedImageTransform {
  const result: FeedImageTransform = new FeedImageTransform();
  if (!validInfo(info)) { return result; }
  const containedScale: number = Math.min(box.width / info.width, box.height / info.height);
  const containedWidth: number = info.width * containedScale;
  const containedHeight: number = info.height * containedScale;
  const drawn: FeedImagePlacement = modernFeedImagePlacement(info, box, density);
  result.scale = drawn.width / containedWidth;
  result.xPercent = (drawn.x - (box.width - containedWidth) * result.scale / 2) / box.width * 100;
  result.yPercent = (drawn.y - (box.height - containedHeight) * result.scale / 2) / box.height * 100;
  // 方格与单图裁切可能产生浮点尾差；近单位缩放与近零位移精确归一，保证共享配对稳定。
  if (Math.abs(result.scale - 1) < 0.0000000001) { result.scale = 1; }
  if (Math.abs(result.xPercent) < 0.0000000001) { result.xPercent = 0; }
  if (Math.abs(result.yPercent) < 0.0000000001) { result.yPercent = 0; }
  return result;
}
