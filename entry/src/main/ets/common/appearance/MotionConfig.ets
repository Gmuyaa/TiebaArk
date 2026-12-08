/** 全站统一动效配置模型（纯 TS，不含 @kit.* 依赖，便于 Node 验证脚本直接加载）。 */

export type MotionMode = 'full' | 'simple' | 'off';

export const ALL_MOTION_MODES: MotionMode[] = ['full', 'simple', 'off'];
export const DEFAULT_MOTION_MODE: MotionMode = 'full';

/** 物理弹簧手感档位。 */
export enum SpringFeel {
  /** 默认：柔顺物理弹簧，阻尼柔和跟手 */
  SMOOTH = 'smooth',
  /** 轻快跟手：响应更快、阻尼更紧 */
  SNAPPY = 'snappy'
}

export const ALL_SPRING_FEELS: SpringFeel[] = [
  SpringFeel.SMOOTH,
  SpringFeel.SNAPPY
];
export const DEFAULT_SPRING_FEEL: SpringFeel = SpringFeel.SMOOTH;

export const MOTION_STORE: string = 'tieba_motion_prefs';
export const MOTION_KEY_MODE: string = 'motionMode';
export const MOTION_KEY_SPRING_FEEL: string = 'springFeel';
export const MOTION_KEY_SHARED_TRANSITION: string = 'enableSharedTransition';
export const MOTION_KEY_TOUCH_GLOW: string = 'enableTouchGlow';
export const MOTION_KEY_HAPTICS: string = 'enableHaptics';

/** 原 15 项零散动效开关遗留存储键（完成迁移后统一清理，不留死字段）。 */
export const LEGACY_MOTION_KEYS: string[] = ['enabled', 'arkui', 'hds', 'selected', 'profile'];

const LEGACY_BIT_TOUCH_LIGHT: number = 1 << 1;
const LEGACY_BIT_SLIDER_PARTICLES: number = 1 << 3;
const LEGACY_BIT_SHARED_ELEMENT: number = 1 << 9;
const LEGACY_BIT_HDS_PRESS_LIGHT: number = 1 << 14;

export interface MotionPreferenceSnapshot {
  motionMode: MotionMode;
  springFeel: SpringFeel;
  enableSharedTransition: boolean;
  enableTouchGlow: boolean;
  enableHaptics: boolean;
}

export function defaultMotionPreferences(): MotionPreferenceSnapshot {
  return {
    motionMode: DEFAULT_MOTION_MODE,
    springFeel: DEFAULT_SPRING_FEEL,
    enableSharedTransition: true,
    enableTouchGlow: true,
    enableHaptics: true
  };
}

export function normalizeMotionMode(raw: string): MotionMode {
  if (raw === 'simple') { return 'simple'; }
  if (raw === 'off') { return 'off'; }
  return 'full';
}

export function motionModeLabel(mode: MotionMode): string {
  switch (normalizeMotionMode(mode)) {
    case 'simple': return '简约';
    case 'off': return '关闭';
    case 'full':
    default: return '完整';
  }
}

export function normalizeSpringFeel(raw: string): SpringFeel {
  if (raw === SpringFeel.SNAPPY || raw === 'snappy') {
    return SpringFeel.SNAPPY;
  }
  return SpringFeel.SMOOTH;
}

export function springFeelLabel(feel: SpringFeel): string {
  return normalizeSpringFeel(feel) === SpringFeel.SNAPPY ? '轻快' : '柔顺';
}

export function springFeelDescription(feel: SpringFeel): string {
  return normalizeSpringFeel(feel) === SpringFeel.SNAPPY
    ? '响应更迅速、回弹更干脆紧凑'
    : '阻尼柔和跟手，接近原生弹簧物理质感';
}

/** 设置首页「动效」右侧摘要：完整模式展示当前弹簧手感名，简约/关闭展示对应模式名。 */
export function motionSummaryLabel(mode: MotionMode, feel: SpringFeel): string {
  const normalized: MotionMode = normalizeMotionMode(mode);
  if (normalized === 'off') { return '关闭'; }
  if (normalized === 'simple') { return '简约'; }
  return springFeelLabel(feel);
}

/** 从旧 15 项 bitmask 与旧 profile 字段一次性迁移到统一配置模型。 */
export function migrateLegacyMotionPrefs(
  rawEnabled: boolean | undefined,
  rawArkui: boolean | undefined,
  rawHds: boolean | undefined,
  rawSelected: number | undefined,
  rawProfile: string | undefined
): MotionPreferenceSnapshot {
  const result: MotionPreferenceSnapshot = defaultMotionPreferences();
  if (rawEnabled === false) {
    result.motionMode = 'off';
  } else if (rawProfile === 'reduced') {
    result.motionMode = 'simple';
  } else {
    result.motionMode = 'full';
  }
  result.springFeel = rawProfile === 'snappy' ? SpringFeel.SNAPPY : SpringFeel.SMOOTH;
  if (typeof rawSelected === 'number' && Number.isInteger(rawSelected) && rawSelected >= 0) {
    const arkuiOn: boolean = rawArkui !== false;
    const hdsOn: boolean = rawHds !== false;
    result.enableSharedTransition = arkuiOn && (rawSelected & LEGACY_BIT_SHARED_ELEMENT) !== 0;
    const touchGlowMask: number = LEGACY_BIT_TOUCH_LIGHT | LEGACY_BIT_SLIDER_PARTICLES;
    const arkuiGlowOn: boolean = arkuiOn && (rawSelected & touchGlowMask) !== 0;
    const hdsGlowOn: boolean = hdsOn && (rawSelected & LEGACY_BIT_HDS_PRESS_LIGHT) !== 0;
    result.enableTouchGlow = arkuiGlowOn || hdsGlowOn;
  }
  return result;
}

/** NumericTextTransition 仅支持纯正整数文本（不含小数、负号或中文单位）。 */
export function isPurePositiveIntegerText(text: string): boolean {
  if (text.length === 0) { return false; }
  const first: number = text.charCodeAt(0);
  if (first < 49 || first > 57) { return false; }
  for (let i: number = 1; i < text.length; i++) {
    const code: number = text.charCodeAt(i);
    if (code < 48 || code > 57) { return false; }
  }
  return true;
}
