import { ThreadCardLayout } from './ThreadCardLayout';
import { HeightBreakpoint } from './WindowBreakpointStore';
import { SM_WIDE_COLUMNS_DUAL, smWideColumnsStore } from './SmWideColumnsStore';

export const CONTAINER_BP_SM_WIDE: number = 440;
export const CONTAINER_BP_MD: number = 600;
export const CONTAINER_BP_LG: number = 840;
export const CONTAINER_BP_XL: number = 1440;
export const CONTAINER_BREAKPOINTS: number[] = [CONTAINER_BP_MD, CONTAINER_BP_LG];
export const FEED_CONTAINER_BREAKPOINTS: number[] = [
  CONTAINER_BP_SM_WIDE, CONTAINER_BP_MD, CONTAINER_BP_LG, CONTAINER_BP_XL
];

/** 社区贴子卡片三态形态分级：MICRO（极矮外屏）、RICH（完整重内容）、COMPACT（紧凑封面流）。 */
export enum CardMode {
  MICRO = 'micro',
  RICH = 'rich',
  COMPACT = 'compact'
}

export interface FeedGridMetrics {
  columns: number;
  cardMode: CardMode;
  horizontalMargin: number;
  columnGap: number;
  rowGap: number;
  cardWidthVp: number;
}

/**
 * 按信息流容器实测宽度（vp）与纵向断点推算自适应列数、卡片形态与单卡宽度：
 * - sm × md（< 440vp 且近方屏）：1 列 MICRO 超紧凑态
 * - sm × lg（< 440vp）：默认 1 列 RICH（重内容社区流）
 * - sm-wide（440~599vp 阔直板）：默认 2 列 RICH（compactPreferred 时切至 2 列 COMPACT）
 * - md（600~839vp）：2 列 RICH（卡宽约 333~386vp）
 * - lg（840~1359vp）：3 列 RICH（≥1000vp）或 2 列 RICH（840~999vp）
 * - xl（≥1360vp）：4 列 RICH（卡宽约 316vp+）
 * 当 compactPreferred 为 true（如用户捏合或高密度模式）时，在 md/lg/xl 上切至更高列数 COMPACT。
 */
export function resolveFeedGridMetrics(containerWidthVp: number,
  heightBp: HeightBreakpoint = HeightBreakpoint.LG,
  compactPreferred: boolean = false,
  smWideColumns: number = smWideColumnsStore.columns): FeedGridMetrics {
  const w: number = Number.isFinite(containerWidthVp) && containerWidthVp > 0 ? containerWidthVp : 374;
  if (w < CONTAINER_BP_SM_WIDE && heightBp === HeightBreakpoint.MD) {
    const margin: number = 10;
    return {
      columns: 1,
      cardMode: CardMode.MICRO,
      horizontalMargin: margin,
      columnGap: 8,
      rowGap: 8,
      cardWidthVp: Math.max(180, w - margin * 2)
    };
  }
  if (w < CONTAINER_BP_MD) {
    if (w >= CONTAINER_BP_SM_WIDE && (smWideColumns === SM_WIDE_COLUMNS_DUAL || compactPreferred)) {
      const margin: number = 12;
      const gap: number = 10;
      return {
        columns: 2,
        cardMode: compactPreferred ? CardMode.COMPACT : CardMode.RICH,
        horizontalMargin: margin,
        columnGap: gap,
        rowGap: gap,
        cardWidthVp: Math.max(180, (w - margin * 2 - gap) / 2)
      };
    }
    const margin: number = ThreadCardLayout.CARD_OUTER_MARGIN;
    return {
      columns: 1,
      cardMode: CardMode.RICH,
      horizontalMargin: margin,
      columnGap: 0,
      rowGap: ThreadCardLayout.LIST_GAP,
      cardWidthVp: Math.max(240, w - margin * 2)
    };
  }
  if (w < CONTAINER_BP_LG) {
    const margin: number = 16;
    const gap: number = 12;
    const cols: number = compactPreferred ? 3 : 2;
    const mode: CardMode = compactPreferred ? CardMode.COMPACT : CardMode.RICH;
    return {
      columns: cols,
      cardMode: mode,
      horizontalMargin: margin,
      columnGap: gap,
      rowGap: gap,
      cardWidthVp: Math.max(195, (w - margin * 2 - (cols - 1) * gap) / cols)
    };
  }
  if (w < 1360) {
    const margin: number = 24;
    const gap: number = 16;
    const cols: number = compactPreferred ? (w >= 1120 ? 4 : 3) : (w >= 1000 ? 3 : 2);
    const mode: CardMode = compactPreferred ? CardMode.COMPACT : CardMode.RICH;
    return {
      columns: cols,
      cardMode: mode,
      horizontalMargin: margin,
      columnGap: gap,
      rowGap: gap,
      cardWidthVp: Math.max(220, (w - margin * 2 - (cols - 1) * gap) / cols)
    };
  }
  const margin: number = 24;
  const gap: number = 16;
  const cols: number = compactPreferred ? 5 : 4;
  const mode: CardMode = compactPreferred ? CardMode.COMPACT : CardMode.RICH;
  return {
    columns: cols,
    cardMode: mode,
    horizontalMargin: margin,
    columnGap: gap,
    rowGap: gap,
    cardWidthVp: Math.max(230, (w - margin * 2 - (cols - 1) * gap) / cols)
  };
}

/** 单张卡片媒体区最大高度（vp）：严格满足官方文档 50% 屏高红线（取窗口高 × 0.45 封顶）。 */
export function maxFeedMediaHeightVp(windowHeightVp: number, fallback: number = 360): number {
  if (!Number.isFinite(windowHeightVp) || windowHeightVp <= 0) {
    return fallback;
  }
  return Math.max(120, Math.floor(windowHeightVp * 0.45));
}

/** 解析有效容器宽度（vp）：实测宽度未就绪时回退到窗口估计宽度。 */
export function resolveContainerWidthVp(measuredWidthVp: number, fallbackWidthVp: number): number {
  if (Number.isFinite(measuredWidthVp) && measuredWidthVp > 0) {
    return measuredWidthVp;
  }
  if (Number.isFinite(fallbackWidthVp) && fallbackWidthVp > 0) {
    return fallbackWidthVp;
  }
  return 0;
}

/** 阅读向单栏列表上限（vp）；0 表示撑满容器。 */
export function containerReadingMaxCapVp(widthVp: number): number {
  if (!Number.isFinite(widthVp) || widthVp < CONTAINER_BP_MD) {
    return 0;
  }
  return widthVp >= CONTAINER_BP_LG ? 720 : 640;
}

/** 宽内容列表上限（vp）；0 表示撑满容器。 */
export function containerWideMaxCapVp(widthVp: number): number {
  if (!Number.isFinite(widthVp) || widthVp < CONTAINER_BP_MD) {
    return 0;
  }
  return widthVp >= CONTAINER_BP_LG ? 840 : 680;
}

export function containerReadingMaxWidth(widthVp: number): number | string {
  const cap: number = containerReadingMaxCapVp(widthVp);
  return cap > 0 ? cap : '100%';
}

export function containerWideMaxWidth(widthVp: number): number | string {
  const cap: number = containerWideMaxCapVp(widthVp);
  return cap > 0 ? cap : '100%';
}

/** 受限宽约束后的列表实际可用宽度（vp）。 */
export function containerEffectiveListWidthVp(widthVp: number, maxCapVp: number): number {
  if (!Number.isFinite(widthVp) || widthVp <= 0) {
    return 0;
  }
  return Number.isFinite(maxCapVp) && maxCapVp > 0 ? Math.min(widthVp, maxCapVp) : widthVp;
}

/** 按容器宽度、限宽与卡片/通栏/纸境模式计算信息流卡片内容区宽度（vp）。 */
export function containerFeedContentWidthVp(widthVp: number, maxCapVp: number,
  fullBleed: boolean, isPaper: boolean): number {
  const listW: number = containerEffectiveListWidthVp(widthVp, maxCapVp);
  if (listW <= 0) {
    return 0;
  }
  const inset: number = fullBleed
    ? (isPaper ? ThreadCardLayout.SIDE_PADDING * 2 : ThreadCardLayout.FULL_BLEED_SIDE_PADDING * 2)
    : (ThreadCardLayout.CARD_OUTER_MARGIN + ThreadCardLayout.SIDE_PADDING) * 2;
  return Math.max(0, listW - inset);
}

/** 吧内视频双/多栏瀑布流列数。 */
export function containerVideoColumns(widthVp: number): number {
  if (!Number.isFinite(widthVp) || widthVp < CONTAINER_BP_MD) {
    return 2;
  }
  return widthVp >= CONTAINER_BP_LG ? 4 : 3;
}
