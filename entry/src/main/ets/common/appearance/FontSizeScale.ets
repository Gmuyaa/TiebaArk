/** 字体大小的纯逻辑；16 fp 是应用的基准字号，其他字号保留原有层级。 */
export enum FontSizePref {
  SYSTEM = 0,
  /** 以下四个编号只用于读取旧版偏好，不再作为选项展示。 */
  SMALL = 1,
  STANDARD = 2,
  LARGE = 3,
  XLARGE = 4,
  CUSTOM = 5
}

export const DEFAULT_FONT_SIZE_PREF: FontSizePref = FontSizePref.SYSTEM;
export const ALL_FONT_SIZE_PREFS: FontSizePref[] = [FontSizePref.SYSTEM, FontSizePref.CUSTOM];
export const FONT_SIZE_BASE: number = 16;
export const FONT_SIZE_MIN: number = 12;
export const FONT_SIZE_MAX: number = 20;
/** 滑块离散步长：0.8fp = 5%，75% ~ 125% 共 11 档。 */
export const FONT_SIZE_STEP_PERCENT: number = 5;
export const FONT_SIZE_STEP: number = (FONT_SIZE_BASE * FONT_SIZE_STEP_PERCENT) / 100;

export function snapFontSizeToStep(raw: number): number {
  const clamped: number = normalizeCustomFontSize(raw);
  const steps: number = Math.round((clamped - FONT_SIZE_MIN) / FONT_SIZE_STEP);
  return normalizeCustomFontSize(FONT_SIZE_MIN + steps * FONT_SIZE_STEP);
}

/**
 * 分级缩放上限（非线性分层衰减）：
 * 放大字号时优先释放给正文/评论（不封顶），大标题与界面骨架按层级温和封顶，
 * 既避免大字号倍增压迫布局，也保证 125% 时详情/列表标题仍压正文一级不倒挂。
 */
export const FONT_SCALE_MAX_ICON: number = 1.0;
export const FONT_SCALE_MAX_DISPLAY: number = 1.05;
export const FONT_SCALE_MAX_CHROME: number = 1.1;
export const FONT_SCALE_MAX_META: number = 1.15;
export const FONT_SCALE_MAX_TITLE: number = 1.18;

export function clampedFontScale(scale: number, maxScale: number): number {
  const safeScale: number = Number.isFinite(scale) && scale > 0 ? scale : 1;
  return maxScale > 0 ? Math.min(safeScale, maxScale) : safeScale;
}

export function fontSizeLabel(pref: FontSizePref): string {
  return pref === FontSizePref.SYSTEM ? '跟随系统' : '自定义';
}

/** 旧档位映射到最接近的整数基准字号，升级后保持近似观感。 */
export function legacyFontSize(raw: number): number {
  switch (raw) {
    case FontSizePref.SMALL:
      return 14;
    case FontSizePref.LARGE:
      return 18;
    case FontSizePref.XLARGE:
      return 20;
    default:
      return FONT_SIZE_BASE;
  }
}

export function normalizeFontSizePref(raw: number): FontSizePref {
  return raw === FontSizePref.CUSTOM || (raw >= FontSizePref.SMALL && raw <= FontSizePref.XLARGE && Number.isInteger(raw))
    ? FontSizePref.CUSTOM : FontSizePref.SYSTEM;
}

export function normalizeCustomFontSize(raw: number): number {
  if (!Number.isFinite(raw)) {
    return FONT_SIZE_BASE;
  }
  const clamped: number = Math.max(FONT_SIZE_MIN, Math.min(FONT_SIZE_MAX, raw));
  return Math.round(clamped * 100) / 100;
}

export function fontSizeScaleOf(pref: FontSizePref, systemScale: number, customSize: number): number {
  return pref === FontSizePref.SYSTEM ? systemScale : normalizeCustomFontSize(customSize) / FONT_SIZE_BASE;
}
