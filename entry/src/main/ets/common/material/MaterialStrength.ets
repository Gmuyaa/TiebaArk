/** 沉浸材质等级独立于材质厚度，编号为本机偏好值（纯 TS，无 @kit.* 依赖）。 */
export enum HdsMaterialLevelPref {
  AUTO = 0,
  EXQUISITE = 1,
  GENTLE = 2,
  SMOOTH = 3
}

export const DEFAULT_HDS_LEVEL: HdsMaterialLevelPref = HdsMaterialLevelPref.AUTO;

export const ALL_HDS_LEVELS: HdsMaterialLevelPref[] = [
  HdsMaterialLevelPref.AUTO,
  HdsMaterialLevelPref.EXQUISITE,
  HdsMaterialLevelPref.GENTLE,
  HdsMaterialLevelPref.SMOOTH
];

export function normalizeHdsLevel(raw: number): HdsMaterialLevelPref {
  switch (raw) {
    case HdsMaterialLevelPref.AUTO:
      return HdsMaterialLevelPref.AUTO;
    case HdsMaterialLevelPref.EXQUISITE:
      return HdsMaterialLevelPref.EXQUISITE;
    case HdsMaterialLevelPref.GENTLE:
      return HdsMaterialLevelPref.GENTLE;
    case HdsMaterialLevelPref.SMOOTH:
      return HdsMaterialLevelPref.SMOOTH;
    default:
      return DEFAULT_HDS_LEVEL;
  }
}

/** 对应 SDK MaterialLevel：AUTO->ADAPTIVE(10)、EXQUISITE=0、GENTLE=1、SMOOTH=2。 */
export function hdsStrengthLevel(level: HdsMaterialLevelPref): number {
  switch (normalizeHdsLevel(level as number)) {
    case HdsMaterialLevelPref.AUTO:
      return 10;
    case HdsMaterialLevelPref.EXQUISITE:
      return 0;
    case HdsMaterialLevelPref.GENTLE:
      return 1;
    case HdsMaterialLevelPref.SMOOTH:
      return 2;
    default:
      return 10;
  }
}

export function hdsLevelLabel(level: HdsMaterialLevelPref): string {
  switch (normalizeHdsLevel(level as number)) {
    case HdsMaterialLevelPref.AUTO:
      return '自动';
    case HdsMaterialLevelPref.EXQUISITE:
      return '精美';
    case HdsMaterialLevelPref.GENTLE:
      return '轻柔';
    case HdsMaterialLevelPref.SMOOTH:
      return '流畅';
    default:
      return '自动';
  }
}

/** 环境光感强度系数：流畅档降级关闭（0），轻柔档柔和（0.55），自动/精美档完整开启（1.0）。 */
export function ambientLightFactorOf(level: HdsMaterialLevelPref): number {
  switch (normalizeHdsLevel(level as number)) {
    case HdsMaterialLevelPref.SMOOTH:
      return 0;
    case HdsMaterialLevelPref.GENTLE:
      return 0.55;
    case HdsMaterialLevelPref.EXQUISITE:
    case HdsMaterialLevelPref.AUTO:
    default:
      return 1;
  }
}

export function isAmbientLightEnabledForLevel(level: HdsMaterialLevelPref): boolean {
  return ambientLightFactorOf(level) > 0;
}

export function isFlowLightEnabledForLevel(level: HdsMaterialLevelPref): boolean {
  const normalized: HdsMaterialLevelPref = normalizeHdsLevel(level as number);
  return normalized === HdsMaterialLevelPref.AUTO || normalized === HdsMaterialLevelPref.EXQUISITE;
}
