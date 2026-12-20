

export const BOTTOM_BAR_WIDTH_RATIO: number = 2 / 3;
/** 大屏/平板下悬浮底栏胶囊最大宽度（vp），避免在宽屏上拉成通栏长条。 */
export const BOTTOM_BAR_MAX_WIDTH_VP: number = 420;

/**
 * 胶囊宽度（vp）：手机端保持屏宽的 2/3，平板/宽屏封顶 420vp。
 */
export function bottomBarWidthVp(screenWidthVp: number): number {
  if (!(screenWidthVp > 0)) {
    return 0;
  }
  return Math.min(screenWidthVp * BOTTOM_BAR_WIDTH_RATIO, BOTTOM_BAR_MAX_WIDTH_VP);
}

/**
 * 悬浮底栏单侧外边距（vp），使胶囊水平居中（HDS `barFloatingStyle.barSideMargin`）。
 */
export function bottomBarSideMarginVp(screenWidthVp: number): number {
  if (!(screenWidthVp > 0)) {
    return 0;
  }
  return Math.max(0, (screenWidthVp - bottomBarWidthVp(screenWidthVp)) / 2);
}
