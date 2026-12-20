/**
 * 二维窗口响应式断点：
 * - 横向（WidthBreakpoint）：sm < 600vp（含 440~599vp 阔形子断点 sm-wide）/ md 600~839vp / lg 840~1439vp / xl >= 1440vp
 * - 纵向（HeightBreakpoint，高宽比 H/W）：sm < 0.8 / md [0.8, 1.2] / lg > 1.2
 * 临界切换带 ±16vp 滞回防抖，防止自由窗口/分屏拖动边界时列数高频抖动。
 */

import { window } from '@kit.ArkUI';

export enum WindowBreakpoint {
  SM = 'sm',
  MD = 'md',
  LG = 'lg',
  XL = 'xl'
}

export enum HeightBreakpoint {
  SM = 'sm',
  MD = 'md',
  LG = 'lg'
}

export const SM_WIDE_THRESHOLD_VP: number = 440;
export const MD_THRESHOLD_VP: number = 600;
export const LG_THRESHOLD_VP: number = 840;
export const XL_THRESHOLD_VP: number = 1440;
export const BREAKPOINT_HYSTERESIS_VP: number = 16;

export function breakpointForWidthVp(widthVp: number): WindowBreakpoint {
  if (widthVp >= XL_THRESHOLD_VP) { return WindowBreakpoint.XL; }
  if (widthVp >= LG_THRESHOLD_VP) { return WindowBreakpoint.LG; }
  if (widthVp >= MD_THRESHOLD_VP) { return WindowBreakpoint.MD; }
  return WindowBreakpoint.SM;
}

/** 带 ±16vp 滞回带宽的横向断点解析：跨越阈值需超出滞回带才切换，避免分屏边界抖动。 */
export function breakpointWithHysteresis(widthVp: number, current: WindowBreakpoint,
  hysteresisVp: number = BREAKPOINT_HYSTERESIS_VP): WindowBreakpoint {
  if (!Number.isFinite(widthVp) || widthVp <= 0) {
    return current;
  }
  const h: number = Math.max(0, hysteresisVp);
  if (current === WindowBreakpoint.SM) {
    if (widthVp >= XL_THRESHOLD_VP) { return WindowBreakpoint.XL; }
    if (widthVp >= LG_THRESHOLD_VP + h) { return WindowBreakpoint.LG; }
    if (widthVp >= MD_THRESHOLD_VP + h) { return WindowBreakpoint.MD; }
    return WindowBreakpoint.SM;
  }
  if (current === WindowBreakpoint.MD) {
    if (widthVp >= XL_THRESHOLD_VP) { return WindowBreakpoint.XL; }
    if (widthVp >= LG_THRESHOLD_VP + h) { return WindowBreakpoint.LG; }
    if (widthVp < MD_THRESHOLD_VP - h) { return WindowBreakpoint.SM; }
    return WindowBreakpoint.MD;
  }
  if (current === WindowBreakpoint.LG) {
    if (widthVp >= XL_THRESHOLD_VP) { return WindowBreakpoint.XL; }
    if (widthVp < MD_THRESHOLD_VP - h) { return WindowBreakpoint.SM; }
    if (widthVp < LG_THRESHOLD_VP - h) { return WindowBreakpoint.MD; }
    return WindowBreakpoint.LG;
  }
  // XL
  if (widthVp < MD_THRESHOLD_VP - h) { return WindowBreakpoint.SM; }
  if (widthVp < LG_THRESHOLD_VP - h) { return WindowBreakpoint.MD; }
  if (widthVp < XL_THRESHOLD_VP - h) { return WindowBreakpoint.LG; }
  return WindowBreakpoint.XL;
}

/** 带滞回带宽的 sm-wide（[440, 600) vp）阔形屏子断点判定。 */
export function smWideWithHysteresis(widthVp: number, current: boolean,
  hysteresisVp: number = BREAKPOINT_HYSTERESIS_VP): boolean {
  if (!Number.isFinite(widthVp) || widthVp <= 0) {
    return false;
  }
  const h: number = Math.max(0, hysteresisVp);
  if (widthVp >= MD_THRESHOLD_VP + h) {
    return false;
  }
  if (current) {
    return widthVp >= SM_WIDE_THRESHOLD_VP - h && widthVp < MD_THRESHOLD_VP + h;
  }
  return widthVp >= SM_WIDE_THRESHOLD_VP + h && widthVp < MD_THRESHOLD_VP;
}

/** 纵向断点（高宽比 H/W）：< 0.8 为 sm（扁平横屏），[0.8, 1.2] 为 md（近方屏），> 1.2 为 lg（竖长屏）。 */
export function heightBreakpointForAspect(widthVp: number, heightVp: number): HeightBreakpoint {
  if (!Number.isFinite(widthVp) || !Number.isFinite(heightVp) || widthVp <= 0 || heightVp <= 0) {
    return HeightBreakpoint.LG;
  }
  const ratio: number = heightVp / widthVp;
  if (ratio < 0.8) { return HeightBreakpoint.SM; }
  if (ratio <= 1.2) { return HeightBreakpoint.MD; }
  return HeightBreakpoint.LG;
}

export function readingMaxWidthFor(bp: WindowBreakpoint): number {
  if (bp === WindowBreakpoint.LG || bp === WindowBreakpoint.XL) { return 720; }
  if (bp === WindowBreakpoint.MD) { return 640; }
  return 0;
}

export function wideMaxWidthFor(bp: WindowBreakpoint): number {
  if (bp === WindowBreakpoint.LG || bp === WindowBreakpoint.XL) { return 840; }
  if (bp === WindowBreakpoint.MD) { return 680; }
  return 0;
}

export function videoColumnsFor(bp: WindowBreakpoint): number {
  if (bp === WindowBreakpoint.XL) { return 5; }
  if (bp === WindowBreakpoint.LG) { return 4; }
  if (bp === WindowBreakpoint.MD) { return 3; }
  return 2;
}

@ObservedV2
export class WindowBreakpointStore {
  @Trace widthVp: number = 0;
  @Trace heightVp: number = 0;
  @Trace breakpoint: WindowBreakpoint = WindowBreakpoint.SM;
  @Trace heightBreakpoint: HeightBreakpoint = HeightBreakpoint.LG;
  @Trace isSmWide: boolean = false;
  /** 平板/折叠屏打开贴子时是否展开独立评论栏（true = 三栏 30%+正文+评论；false = 两栏 1:1）。 */
  @Trace detailCommentsExpanded: boolean = true;

  private initialized: boolean = false;
  private boundWin: window.Window | undefined = undefined;
  private resizeCb: ((size: window.Size) => void) | undefined = undefined;

  get isWide(): boolean {
    return this.breakpoint !== WindowBreakpoint.SM;
  }

  get isLarge(): boolean {
    return this.breakpoint === WindowBreakpoint.LG || this.breakpoint === WindowBreakpoint.XL;
  }

  /** 是否处于 sm × md 极矮方形小屏（如 Pura X 1:1 外屏或手机 1:1 分屏）。 */
  get isCompactSquare(): boolean {
    return this.breakpoint === WindowBreakpoint.SM && this.heightBreakpoint === HeightBreakpoint.MD;
  }

  /** 半模态弹窗分档：平板/宽屏使用原生居中弹窗，手机与折叠小屏使用底部抽屉。 */
  sheetType(): SheetType {
    return this.isLarge ? SheetType.CENTER : SheetType.BOTTOM;
  }

  /** 半模态弹窗高度约束：sm × md 极矮屏封顶 90% 窗口高防截断；居中弹窗规避 MEDIUM 失效回退。 */
  sheetHeight(preferred: SheetSize | Length): SheetSize | Length {
    if (this.isCompactSquare) {
      const capVp: number = this.heightVp > 0 ? Math.max(160, Math.floor(this.heightVp * 0.9)) : 0;
      if (typeof preferred === 'number' && capVp > 0) {
        return Math.min(preferred, capVp);
      }
      if (preferred === SheetSize.LARGE || preferred === SheetSize.MEDIUM) {
        return capVp > 0 ? capVp : '90%';
      }
      return preferred;
    }
    if (this.isLarge && preferred === SheetSize.MEDIUM) {
      return 560;
    }
    return preferred;
  }

  /** 正文/列表/设置页在大屏下的居中最大宽度；手机竖屏（SM）返回 '100%'。 */
  readingMaxWidth(): Length {
    const limit: number = readingMaxWidthFor(this.breakpoint);
    return limit > 0 ? limit : '100%';
  }

  /** 发帖/宽容器在大屏下的居中最大宽度；手机竖屏（SM）返回 '100%'。 */
  wideMaxWidth(): Length {
    const limit: number = wideMaxWidthFor(this.breakpoint);
    return limit > 0 ? limit : '100%';
  }

  /** 弹窗/回复卡片宽度：手机按屏宽减两侧边距，大屏封顶。 */
  dialogWidth(sideMargin: number, maxCap: number = 560, fallback: number = 336): number {
    if (this.widthVp <= 0) { return fallback; }
    const avail: number = Math.max(240, this.widthVp - sideMargin * 2);
    return this.isWide ? Math.min(avail, maxCap) : avail;
  }

  videoColumns(): number {
    return videoColumnsFor(this.breakpoint);
  }

  updateFromPx(widthPx: number, heightPx: number, converter?: (px: number) => number): void {
    if (widthPx <= 0 || heightPx <= 0) { return; }
    const wVp: number = converter !== undefined ? converter(widthPx) : widthPx;
    const hVp: number = converter !== undefined ? converter(heightPx) : heightPx;
    this.widthVp = wVp;
    this.heightVp = hVp;
    if (!this.initialized) {
      this.initialized = true;
      this.breakpoint = breakpointForWidthVp(wVp);
      this.isSmWide = wVp >= SM_WIDE_THRESHOLD_VP && wVp < MD_THRESHOLD_VP;
    } else {
      this.breakpoint = breakpointWithHysteresis(wVp, this.breakpoint);
      this.isSmWide = smWideWithHysteresis(wVp, this.isSmWide);
    }
    this.heightBreakpoint = heightBreakpointForAspect(wVp, hVp);
  }

  attachWindow(win: window.Window): void {
    this.detachWindow();
    this.boundWin = win;
    const toVp = (px: number): number => {
      try { return win.getUIContext().px2vp(px); } catch (_) { return px; }
    };
    try {
      const rect: window.Rect = win.getWindowProperties().windowRect;
      this.updateFromPx(rect.width, rect.height, toVp);
    } catch {
      // 取不到窗口尺寸时维持 SM 兜底
    }
    this.resizeCb = (size: window.Size): void => {
      this.updateFromPx(size.width, size.height, toVp);
    };
    try {
      win.on('windowSizeChange', this.resizeCb);
    } catch {
      this.resizeCb = undefined;
    }
  }

  detachWindow(): void {
    if (this.boundWin !== undefined && this.resizeCb !== undefined) {
      try {
        this.boundWin.off('windowSizeChange', this.resizeCb);
      } catch {
        // 窗口已销毁时静默忽略
      }
    }
    this.boundWin = undefined;
    this.resizeCb = undefined;
  }
}

export const windowBreakpoint: WindowBreakpointStore = new WindowBreakpointStore();
