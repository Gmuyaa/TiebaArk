import { ThreadCardLayout } from './ThreadCardLayout';

export const CONTAINER_BP_MD: number = 600;
export const CONTAINER_BP_LG: number = 840;
export const CONTAINER_BREAKPOINTS: number[] = [CONTAINER_BP_MD, CONTAINER_BP_LG];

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
