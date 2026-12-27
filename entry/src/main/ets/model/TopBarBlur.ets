/** 顶栏渐变模糊的纯逻辑模型，供偏好存储、HDS 顶栏与吧页线性渐变模糊共用。 */

export enum TopBarBlurStyle {
  /** 通透渐变模糊：HDS IMMERSIVE_GRADIENT_BLUR + 配套轻雾。 */
  IMMERSIVE_GRADIENT = 0,
  /** 历史编号保留用于兼容旧存档，规范化时回退默认，不再开放切换。 */
  GRADIENT = 1,
  /** 历史编号保留用于兼容旧存档，规范化时回退默认，不再开放切换。 */
  UNIFORM = 2,
  /** 关闭顶栏淡雾与渐变模糊。 */
  OFF = 3,
  /** 当前淡雾：仅柔雾渐隐罩护字，不叠加背景模糊。 */
  SOFT_FOG = 4
}

export enum TopBarBlurTrigger {
  /** 列表在顶部时透明无缝，上滑后渐显。 */
  ON_SCROLL = 0,
  /** 顶部静止态也保持模糊，不受动效开关中的滚动联动模糊约束。 */
  ALWAYS = 1
}

export enum TopBarBlurSensitivity {
  /** 灵敏：8vp 达到满模糊。 */
  FAST = 0,
  /** 适中：24vp 达到满模糊。 */
  MEDIUM = 1,
  /** 舒缓：56vp 达到满模糊（HDS 渐变模式默认区间）。 */
  GENTLE = 2
}

export interface TopBarBlurConfig {
  style: TopBarBlurStyle;
  /** HDS 渐变模糊半径（0~128）。 */
  radius: number;
  /** 渐隐过渡带额外高度（vp，0~64）。 */
  fadeHeight: number;
  trigger: TopBarBlurTrigger;
  sensitivity: TopBarBlurSensitivity;
}

export const TOP_BAR_BLUR_RADIUS_MIN: number = 0;
export const TOP_BAR_BLUR_RADIUS_MAX: number = 128;
export const TOP_BAR_BLUR_RADIUS_STEP: number = 4;
export const TOP_BAR_BLUR_RADIUS_DEFAULT: number = 80;

export const TOP_BAR_BLUR_FADE_MIN: number = 0;
export const TOP_BAR_BLUR_FADE_MAX: number = 64;
export const TOP_BAR_BLUR_FADE_STEP: number = 4;
export const TOP_BAR_BLUR_FADE_DEFAULT: number = 32;

/** 体验驱动的固定羽化延展高度（vp）：紧贴标题/状态栏下沿多出一点，取代手动滑块。 */
export const TOP_BAR_EXPERIENCE_FADE_VP: number = 18;
export const STATUS_BAR_EXPERIENCE_FADE_VP: number = 14;

export const DEFAULT_TOP_BAR_BLUR_STYLE: TopBarBlurStyle = TopBarBlurStyle.IMMERSIVE_GRADIENT;
export const DEFAULT_TOP_BAR_BLUR_TRIGGER: TopBarBlurTrigger = TopBarBlurTrigger.ON_SCROLL;
export const DEFAULT_TOP_BAR_BLUR_SENSITIVITY: TopBarBlurSensitivity = TopBarBlurSensitivity.FAST;

/** 设置页仅开放「淡雾 / 通透渐变 / 关闭」三档切换。 */
export const ALL_TOP_BAR_BLUR_STYLES: TopBarBlurStyle[] = [
  TopBarBlurStyle.SOFT_FOG,
  TopBarBlurStyle.IMMERSIVE_GRADIENT,
  TopBarBlurStyle.OFF
];

export const ALL_TOP_BAR_BLUR_TRIGGERS: TopBarBlurTrigger[] = [
  TopBarBlurTrigger.ON_SCROLL,
  TopBarBlurTrigger.ALWAYS
];

export const ALL_TOP_BAR_BLUR_SENSITIVITIES: TopBarBlurSensitivity[] = [
  TopBarBlurSensitivity.FAST,
  TopBarBlurSensitivity.MEDIUM,
  TopBarBlurSensitivity.GENTLE
];

/** 吧页 linearGradientBlur 与 HDS blurRadius 的量纲换算比（18 / 80 = 0.225）。 */
const FORUM_RADIUS_RATIO: number = 18 / 80;
const FORUM_UNIFORM_RADIUS: number = 18;

export function defaultTopBarBlurConfig(): TopBarBlurConfig {
  return {
    style: DEFAULT_TOP_BAR_BLUR_STYLE,
    radius: TOP_BAR_BLUR_RADIUS_DEFAULT,
    fadeHeight: TOP_BAR_BLUR_FADE_DEFAULT,
    trigger: DEFAULT_TOP_BAR_BLUR_TRIGGER,
    sensitivity: DEFAULT_TOP_BAR_BLUR_SENSITIVITY
  };
}

export function isValidTopBarBlurStyle(raw: number): boolean {
  return raw === TopBarBlurStyle.IMMERSIVE_GRADIENT ||
    raw === TopBarBlurStyle.SOFT_FOG ||
    raw === TopBarBlurStyle.OFF;
}

export function normalizeTopBarBlurStyle(raw: number): TopBarBlurStyle {
  return isValidTopBarBlurStyle(raw) ? raw as TopBarBlurStyle : DEFAULT_TOP_BAR_BLUR_STYLE;
}

export function isValidTopBarBlurTrigger(raw: number): boolean {
  return raw === TopBarBlurTrigger.ON_SCROLL || raw === TopBarBlurTrigger.ALWAYS;
}

export function normalizeTopBarBlurTrigger(raw: number): TopBarBlurTrigger {
  return isValidTopBarBlurTrigger(raw) ? raw as TopBarBlurTrigger : DEFAULT_TOP_BAR_BLUR_TRIGGER;
}

export function isValidTopBarBlurSensitivity(raw: number): boolean {
  return raw === TopBarBlurSensitivity.FAST ||
    raw === TopBarBlurSensitivity.MEDIUM ||
    raw === TopBarBlurSensitivity.GENTLE;
}

export function normalizeTopBarBlurSensitivity(raw: number): TopBarBlurSensitivity {
  return isValidTopBarBlurSensitivity(raw) ? raw as TopBarBlurSensitivity : DEFAULT_TOP_BAR_BLUR_SENSITIVITY;
}

export function isValidTopBarBlurRadius(raw: number): boolean {
  return Number.isFinite(raw) && raw >= TOP_BAR_BLUR_RADIUS_MIN && raw <= TOP_BAR_BLUR_RADIUS_MAX;
}

export function normalizeTopBarBlurRadius(raw: number): number {
  if (!Number.isFinite(raw)) { return TOP_BAR_BLUR_RADIUS_DEFAULT; }
  const clamped: number = Math.max(TOP_BAR_BLUR_RADIUS_MIN, Math.min(TOP_BAR_BLUR_RADIUS_MAX, raw));
  return Math.round(clamped / TOP_BAR_BLUR_RADIUS_STEP) * TOP_BAR_BLUR_RADIUS_STEP;
}

export function isValidTopBarBlurFadeHeight(raw: number): boolean {
  return Number.isFinite(raw) && raw >= TOP_BAR_BLUR_FADE_MIN && raw <= TOP_BAR_BLUR_FADE_MAX;
}

export function normalizeTopBarBlurFadeHeight(raw: number): number {
  if (!Number.isFinite(raw)) { return TOP_BAR_BLUR_FADE_DEFAULT; }
  const clamped: number = Math.max(TOP_BAR_BLUR_FADE_MIN, Math.min(TOP_BAR_BLUR_FADE_MAX, raw));
  return Math.round(clamped / TOP_BAR_BLUR_FADE_STEP) * TOP_BAR_BLUR_FADE_STEP;
}

export function topBarBlurSupportsGradientParams(style: TopBarBlurStyle): boolean {
  return style === TopBarBlurStyle.IMMERSIVE_GRADIENT || style === TopBarBlurStyle.SOFT_FOG;
}

export function topBarBlurUsesBackdropBlur(style: TopBarBlurStyle): boolean {
  return normalizeTopBarBlurStyle(style as number) === TopBarBlurStyle.IMMERSIVE_GRADIENT;
}

/** 将 0~128 强度滑块值换算为淡雾透明度系数（默认 80 对应 1.0，0 完全透明，128 对应 1.25）。 */
export function topBarFogStrengthScale(radius: number): number {
  const normalized: number = normalizeTopBarBlurRadius(radius);
  if (normalized <= 0) { return 0; }
  return Math.min(1.25, Math.max(0.25, Math.round((normalized / TOP_BAR_BLUR_RADIUS_DEFAULT) * 1000) / 1000));
}

export function topBarBlurStyleLabel(style: TopBarBlurStyle): string {
  switch (normalizeTopBarBlurStyle(style as number)) {
    case TopBarBlurStyle.SOFT_FOG: return '淡雾';
    case TopBarBlurStyle.OFF: return '关闭';
    case TopBarBlurStyle.IMMERSIVE_GRADIENT:
    default: return '通透渐变';
  }
}

export function topBarBlurTriggerLabel(trigger: TopBarBlurTrigger): string {
  return normalizeTopBarBlurTrigger(trigger as number) === TopBarBlurTrigger.ALWAYS
    ? '始终模糊' : '滑动渐显';
}

export function topBarBlurSensitivityLabel(sensitivity: TopBarBlurSensitivity): string {
  switch (normalizeTopBarBlurSensitivity(sensitivity as number)) {
    case TopBarBlurSensitivity.MEDIUM: return '适中';
    case TopBarBlurSensitivity.GENTLE: return '舒缓';
    case TopBarBlurSensitivity.FAST:
    default: return '灵敏';
  }
}

export function topBarBlurTriggerOffsetVp(sensitivity: TopBarBlurSensitivity): number {
  switch (normalizeTopBarBlurSensitivity(sensitivity as number)) {
    case TopBarBlurSensitivity.MEDIUM: return 24;
    case TopBarBlurSensitivity.GENTLE: return 56;
    case TopBarBlurSensitivity.FAST:
    default: return 8;
  }
}

/** 顶栏模糊开关：仅「通透渐变」启用背景模糊，且统一按滑动渐显体验逻辑工作。 */
export function topBarBlurEffectiveEnabled(config: TopBarBlurConfig, scrollBlurAllowed: boolean = true): boolean {
  if (!topBarBlurUsesBackdropBlur(config.style)) { return false; }
  return scrollBlurAllowed;
}

export function topBarBlurBlockedByMotion(_config: TopBarBlurConfig, _scrollBlurAllowed: boolean = true): boolean {
  return false;
}

export function isDefaultTopBarBlur(config: TopBarBlurConfig): boolean {
  return normalizeTopBarBlurStyle(config.style as number) === DEFAULT_TOP_BAR_BLUR_STYLE &&
    normalizeTopBarBlurRadius(config.radius) === TOP_BAR_BLUR_RADIUS_DEFAULT;
}

/** 顶栏模糊行右侧仅显示当前模式词（淡雾 / 通透渐变 / 关闭）。 */
export function topBarBlurSummary(config: TopBarBlurConfig): string {
  const style: TopBarBlurStyle = normalizeTopBarBlurStyle(config.style as number);
  return topBarBlurStyleLabel(style);
}

export function forumBaseBlurRadius(style: TopBarBlurStyle, radius: number): number {
  if (!topBarBlurUsesBackdropBlur(style)) { return 0; }
  const normalized: number = normalizeTopBarBlurRadius(radius);
  return Math.round(normalized * FORUM_RADIUS_RATIO * 10) / 10;
}

function forumSensitivityScale(sensitivity: TopBarBlurSensitivity): number {
  switch (normalizeTopBarBlurSensitivity(sensitivity as number)) {
    case TopBarBlurSensitivity.MEDIUM: return 0.72;
    case TopBarBlurSensitivity.GENTLE: return 1.0;
    case TopBarBlurSensitivity.FAST:
    default: return 0.45;
  }
}

export function forumBlurTriggerOffsetVp(
  sensitivity: TopBarBlurSensitivity,
  coverSpacerH: number
): number {
  return Math.max(8, Math.round(coverSpacerH * forumSensitivityScale(sensitivity)));
}

export function forumBlurRadiusFor(
  config: TopBarBlurConfig,
  scrollBlurAllowed: boolean,
  scrollOffset: number,
  coverSpacerH: number
): number {
  if (!topBarBlurEffectiveEnabled(config, scrollBlurAllowed)) { return 0; }
  const baseRadius: number = forumBaseBlurRadius(config.style, config.radius);
  if (baseRadius <= 0) { return 0; }
  const span: number = Math.max(8, coverSpacerH * forumSensitivityScale(DEFAULT_TOP_BAR_BLUR_SENSITIVITY));
  const progress: number = Math.max(0, Math.min(1, scrollOffset / span));
  return Math.round(baseRadius * progress * 100) / 100;
}

/** 常规滚动页按体验滑动灵敏度（8vp 达满）换算线性渐变模糊半径。 */
export function linearTopBarBlurRadiusFor(
  config: TopBarBlurConfig,
  scrollBlurAllowed: boolean,
  scrollOffset: number
): number {
  if (!topBarBlurEffectiveEnabled(config, scrollBlurAllowed)) { return 0; }
  const baseRadius: number = forumBaseBlurRadius(config.style, config.radius);
  if (baseRadius <= 0) { return 0; }
  const span: number = Math.max(1, topBarBlurTriggerOffsetVp(DEFAULT_TOP_BAR_BLUR_SENSITIVITY));
  const progress: number = Math.max(0, Math.min(1, scrollOffset / span));
  return Math.round(baseRadius * progress * 100) / 100;
}

/**
 * 生成 ArkUI linearGradientBlur 停点数组（[模糊比例, 位置比例]）。
 * SDK 要求位置比例严格递增且落在 [0, 1] 内。
 */
export function forumBlurStopsFor(
  style: TopBarBlurStyle,
  fadeHeight: number,
  statusBarH: number,
  toolbarH: number,
  viewportH: number
): [number, number][] {
  const height: number = Math.max(120, viewportH);
  const safeStatus: number = Math.max(0, statusBarH);
  const safeToolbar: number = Math.max(16, toolbarH);
  const toolbarBottom: number = safeStatus + safeToolbar;
  const toolbarPos: number = Math.min(0.75, Math.max(0.06, toolbarBottom / height));

  if (style === TopBarBlurStyle.UNIFORM) {
    const edgeEnd: number = Math.min(0.95, Math.max(toolbarPos + 0.005, (toolbarBottom + 2) / height));
    return [[1, 0], [1, toolbarPos], [0, edgeEnd], [0, 1]];
  }

  const normalizedFade: number = normalizeTopBarBlurFadeHeight(fadeHeight);
  const extraVp: number = Math.max(2, normalizedFade);
  const fadeEnd: number = Math.min(0.92, Math.max(toolbarPos + 0.01, (toolbarBottom + extraVp) / height));
  const rawStatusPos: number = safeStatus > 0 ? safeStatus / height : toolbarPos * 0.4;
  const statusPos: number = Math.min(toolbarPos - 0.01, Math.max(0.01, rawStatusPos));

  if (style === TopBarBlurStyle.GRADIENT) {
    return [[1, 0], [0.85, statusPos], [0.45, toolbarPos], [0, fadeEnd], [0, 1]];
  }
  return [[1, 0], [0.72, statusPos], [0.24, toolbarPos], [0, fadeEnd], [0, 1]];
}

/**
 * 生成仅覆盖状态栏区域的 ArkUI linearGradientBlur 停点数组（顶栏隐藏、状态栏仍可见时使用）。
 * 保证位置比例严格递增且落在 [0, 1] 内。
 */
export function statusBarBlurStopsFor(
  style: TopBarBlurStyle,
  fadeHeight: number,
  statusBarH: number,
  viewportH: number
): [number, number][] {
  const height: number = Math.max(120, viewportH);
  const safeStatus: number = Math.max(8, statusBarH);
  const statusPos: number = Math.min(0.5, Math.max(0.015, safeStatus / height));

  if (style === TopBarBlurStyle.UNIFORM) {
    const edgeEnd: number = Math.min(0.95, Math.max(statusPos + 0.005, (safeStatus + 2) / height));
    return [[1, 0], [1, statusPos], [0, edgeEnd], [0, 1]];
  }

  const normalizedFade: number = normalizeTopBarBlurFadeHeight(fadeHeight);
  const extraVp: number = Math.max(2, normalizedFade);
  const fadeEnd: number = Math.min(0.92, Math.max(statusPos + 0.01, (safeStatus + extraVp) / height));
  const midPos: number = Math.min(statusPos - 0.005, Math.max(0.005, statusPos * 0.55));

  if (style === TopBarBlurStyle.GRADIENT) {
    return [[1, 0], [0.95, midPos], [0.80, statusPos], [0, fadeEnd], [0, 1]];
  }
  return [[1, 0], [0.88, midPos], [0.62, statusPos], [0, fadeEnd], [0, 1]];
}
