/**
 * 社区瀑布流卡片主轴高度 vp 预计算引擎、复用池分类键与开合锚点锁定状态机。
 * 纯逻辑模块（不依赖 @kit），可直接被 Node 单元测试覆盖。
 */

import { CardMode } from '../common/appearance/ContainerLayout';
import type { FeedGridMetrics } from '../common/appearance/ContainerLayout';

export interface CardHeightInput {
  tid: number;
  titleLength: number;
  summaryLength: number;
  imageCount: number;
  hasVideo: boolean;
  /** 主图或视频封面原始像素宽（未知传 0） */
  mediaWidthPx: number;
  /** 主图或视频封面原始像素高（未知传 0） */
  mediaHeightPx: number;
}

/** 按卡片形态 × 媒体类型生成隔离复用池 ID，防止纯文/单图/多图/视频或不同形态串池。 */
export function threadReuseId(cardMode: CardMode, imageCount: number, hasVideo: boolean): string {
  const mediaType: string = hasVideo
    ? 'video'
    : (imageCount >= 2 ? 'multi_img' : (imageCount === 1 ? 'single_img' : 'text'));
  return `${cardMode}_${mediaType}`;
}

/** 根据容器可用宽估算中文为主的文本折行高度（vp）。 */
function estimateTextHeightVp(charCount: number, contentWidthVp: number, fontSizeVp: number,
  lineHeightVp: number, maxLines: number): number {
  if (charCount <= 0 || contentWidthVp <= 0) {
    return 0;
  }
  const charsPerLine: number = Math.max(6, Math.floor(contentWidthVp / Math.max(10, fontSizeVp)));
  const lines: number = Math.min(maxLines, Math.max(1, Math.ceil(charCount / charsPerLine)));
  return lines * lineHeightVp;
}

/** 估算媒体区高度（vp），严格受 maxMediaHeightVp（0.45 × 窗口高）封顶。 */
function estimateMediaHeightVp(input: CardHeightInput, contentWidthVp: number,
  cardMode: CardMode, maxMediaHeightVp: number): number {
  if (!input.hasVideo && input.imageCount <= 0) {
    return 0;
  }
  const cap: number = Math.max(120, maxMediaHeightVp);
  if (cardMode === CardMode.MICRO) {
    return 0; // MICRO 为左缩略图右文横向结构，不额外叠加纵向媒体区
  }
  if (cardMode === CardMode.COMPACT) {
    if (input.mediaWidthPx > 0 && input.mediaHeightPx > 0) {
      const ratio: number = Math.min(4 / 3, Math.max(9 / 16, input.mediaHeightPx / input.mediaWidthPx));
      return Math.min(cap, Math.round(contentWidthVp * ratio));
    }
    return Math.min(cap, Math.round(contentWidthVp * 0.85));
  }
  // RICH 态
  if (input.hasVideo || input.imageCount === 1) {
    if (input.mediaWidthPx > 0 && input.mediaHeightPx > 0) {
      const ratio: number = Math.min(4 / 3, Math.max(9 / 16, input.mediaHeightPx / input.mediaWidthPx));
      return Math.min(cap, Math.round(contentWidthVp * ratio));
    }
    return Math.min(cap, Math.round(contentWidthVp * 0.62));
  }
  // 多图：2~3 图单行方格，4~9 图双/三行方格
  const cols: number = input.imageCount === 2 || input.imageCount === 4 ? 2 : 3;
  const rows: number = Math.min(3, Math.ceil(Math.min(9, input.imageCount) / cols));
  const cell: number = Math.max(60, (contentWidthVp - (cols - 1) * 6) / cols);
  return Math.min(cap, Math.round(rows * cell + (rows - 1) * 6));
}

/**
 * 瀑布流主轴高度预计算与增量回填缓存：
 * 以 (cardWidthVp, cardMode, fontScale) 作为复合缓存键，切列或改字号时整表失效重算。
 */
export class FeedHeightEstimator {
  private cacheKey: string = '';
  private measuredHeights: Map<number, number> = new Map<number, number>();
  private estimatedHeights: Map<number, number> = new Map<number, number>();

  private buildKey(metrics: FeedGridMetrics, fontScale: number): string {
    return `${Math.round(metrics.cardWidthVp)}_${metrics.cardMode}_${Math.round(fontScale * 100)}`;
  }

  /** 当列宽、形态或字号发生变化时清空旧缓存。返回是否发生了失效。 */
  syncLayout(metrics: FeedGridMetrics, fontScale: number = 1): boolean {
    const nextKey: string = this.buildKey(metrics, fontScale);
    if (nextKey === this.cacheKey) {
      return false;
    }
    this.cacheKey = nextKey;
    this.measuredHeights.clear();
    this.estimatedHeights.clear();
    return true;
  }

  /** 非首帧异步回填实测高度（vp），供后续复滑命中。 */
  recordMeasured(tid: number, heightVp: number): void {
    if (tid <= 0 || !Number.isFinite(heightVp) || heightVp < 40) {
      return;
    }
    this.measuredHeights.set(tid, Math.round(heightVp));
  }

  /** 计算或读取指定贴子的主轴高度（非负 vp）。 */
  heightOf(input: CardHeightInput, metrics: FeedGridMetrics, maxMediaHeightVp: number,
    fontScale: number = 1): number {
    this.syncLayout(metrics, fontScale);
    const measured: number | undefined = this.measuredHeights.get(input.tid);
    if (measured !== undefined) {
      return measured;
    }
    const cached: number | undefined = this.estimatedHeights.get(input.tid);
    if (cached !== undefined) {
      return cached;
    }
    const scale: number = Number.isFinite(fontScale) && fontScale > 0 ? fontScale : 1;
    const h: number = this.compute(input, metrics, maxMediaHeightVp, scale);
    this.estimatedHeights.set(input.tid, h);
    return h;
  }

  private compute(input: CardHeightInput, metrics: FeedGridMetrics,
    maxMediaHeightVp: number, fontScale: number): number {
    const contentW: number = Math.max(120, metrics.cardWidthVp - 28);
    if (metrics.cardMode === CardMode.MICRO) {
      const hasThumb: boolean = input.imageCount > 0 || input.hasVideo;
      const textW: number = hasThumb ? Math.max(100, contentW - 84) : contentW;
      const titleH: number = estimateTextHeightVp(
        Math.max(input.titleLength, input.summaryLength), textW, 14 * fontScale, 20 * fontScale, 2
      );
      return Math.max(88, Math.round(28 + titleH + 22));
    }
    if (metrics.cardMode === CardMode.COMPACT) {
      const mediaH: number = estimateMediaHeightVp(input, metrics.cardWidthVp, CardMode.COMPACT, maxMediaHeightVp);
      const titleH: number = estimateTextHeightVp(
        Math.max(input.titleLength, input.summaryLength), contentW, 15 * fontScale, 21 * fontScale, 2
      );
      const chromeH: number = 24 + 28 + (mediaH > 0 ? 8 : 0);
      return Math.max(96, Math.round(chromeH + mediaH + titleH));
    }
    // RICH 态：作者栏(42) + 上下内边距(25) + 底部互动栏(44) + 区块间距
    const titleH: number = estimateTextHeightVp(input.titleLength, contentW, 17 * fontScale, 23 * fontScale, 2);
    const summaryH: number = estimateTextHeightVp(input.summaryLength, contentW, 15 * fontScale, 22 * fontScale, 3);
    const mediaH: number = estimateMediaHeightVp(input, contentW, CardMode.RICH, maxMediaHeightVp);
    const gaps: number = (titleH > 0 ? 8 : 0) + (summaryH > 0 ? 4 : 0) + (mediaH > 0 ? 10 : 0);
    return Math.max(120, Math.round(112 + titleH + summaryH + mediaH + gaps));
  }
}

/**
 * 折叠屏开合/切列锚点索引锁定状态机：
 * 平时持续记录首项索引；切列前加锁屏蔽中间态回调；新列数就绪后恢复至原锚点索引再解锁。
 */
export class FeedAnchorGuard {
  private anchorIndex: number = 0;
  private transitioning: boolean = false;

  get isTransitioning(): boolean {
    return this.transitioning;
  }

  get currentAnchor(): number {
    return this.anchorIndex;
  }

  onScrollIndex(firstIndex: number): void {
    if (this.transitioning) {
      return;
    }
    if (Number.isFinite(firstIndex) && firstIndex >= 0) {
      this.anchorIndex = Math.floor(firstIndex);
    }
  }

  beginTransition(): number {
    this.transitioning = true;
    return this.anchorIndex;
  }

  endTransition(): void {
    this.transitioning = false;
  }
}
