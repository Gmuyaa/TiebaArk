/** 全站使用官方沉浸材质：ArkUI 优先，HDS 仅用于兼容回退。偏好编号保持兼容。 */
import { uiMaterial } from '@kit.ArkUI';
import { hdsMaterial, SystemMaterialParams } from '@kit.UIDesignKit';
import { HdsMaterialLevelPref, hdsLevelLabel, hdsStrengthLevel } from './MaterialStrength';

export enum MaterialMode {
  /** 自动：各组件按官方推荐默认档 */
  SYSTEM = 0,
  /** 超薄：透明感很强 */
  ULTRA_THIN = 1,
  /** 薄：兼容历史偏好值 */
  THIN = 2,
  /** 常规：厚度适中 */
  REGULAR = 3,
  /** 厚：模糊较强 */
  THICK = 4,
  /** 超厚：兼容历史偏好值 */
  ULTRA_THICK = 5
}

export enum MaterialSlot {
  /** 返回按钮等小型圆形悬浮控件（`components/GlassBackButton`） */
  BACK_BUTTON = 0,
  /** 页面顶栏 / 玻璃头（含首页搜索胶囊，`components/ForumListView` 的 Header） */
  NAV_BAR = 1,
  /** 公共搜索胶囊（`components/SearchField`），ArkUI 优先官方材质通道 */
  SEARCH_BAR = 2,
  /** 悬浮胶囊底栏（`pages/Index` 首页底栏与 `pages/ThreadDetail` 分离式操作栏） */
  BOTTOM_BAR = 3,
  SHEET = 4,
  BOTTOM_FLOATING_BAR = 5,
  /** 回复输入弹窗材质槽位。 */
  REPLY_SHEET = 6,
  HOME_TOP_ISLAND = 7,
  /** 首页整片沉浸顶栏使用的材质槽位。 */
  HOME_TOP_CONTINUOUS = 8,
  /** 吧页关注/签到按钮：官方材质圆角按钮。 */
  FORUM_ACTION_BUTTON = 9,
  /** 搜索历史、全站结果及吧内结果共用的整片官方沉浸顶栏。 */
  SEARCH_TOP_CONTINUOUS = 10,
  /** 吧页分区选中面，使用官方材质赋色。 */
  FORUM_TAB_SELECTION = 11,
  /** 首页悬浮发帖按钮：官方沉浸光感赋强调色。 */
  COMPOSE_BUTTON = 12
}

export type HdsMaterialEffect = SystemMaterialParams;
export const DEFAULT_MODE: MaterialMode = MaterialMode.SYSTEM;
export const MATERIAL_STORE: string = 'tieba_material_prefs';
export const MATERIAL_KEY_MODE: string = 'mode';
export const MATERIAL_KEY_HDS_LEVEL: string = 'hdsLevel';

/** 自动档保留各用途默认厚度；仅统一用户明确选择的厚度。 */
export function defaultModeOf(slot: MaterialSlot): MaterialMode {
  switch (slot) {
    case MaterialSlot.BACK_BUTTON: return MaterialMode.ULTRA_THIN;
    case MaterialSlot.COMPOSE_BUTTON: return MaterialMode.THIN;
    case MaterialSlot.SHEET:
    case MaterialSlot.REPLY_SHEET: return MaterialMode.THICK;
    case MaterialSlot.BOTTOM_FLOATING_BAR: return MaterialMode.REGULAR;
    default: return MaterialMode.THIN;
  }
}

export function resolveMode(slot: MaterialSlot, userMode: MaterialMode): MaterialMode {
  return userMode === MaterialMode.SYSTEM ? defaultModeOf(slot) : userMode;
}

/** 厚度枚举 → 官方 ArkUI 材质样式枚举 */
export function immersiveStyleOf(mode: MaterialMode): uiMaterial.ImmersiveStyle {
  switch (mode) {
    case MaterialMode.ULTRA_THIN:
      return uiMaterial.ImmersiveStyle.ULTRA_THIN;
    case MaterialMode.THIN:
      return uiMaterial.ImmersiveStyle.THIN;
    case MaterialMode.THICK:
      return uiMaterial.ImmersiveStyle.THICK;
    case MaterialMode.ULTRA_THICK:
      return uiMaterial.ImmersiveStyle.ULTRA_THICK;
    case MaterialMode.REGULAR:
    case MaterialMode.SYSTEM:
    default:
      return uiMaterial.ImmersiveStyle.REGULAR;
  }
}

export function hdsTypeOf(_mode: MaterialMode): hdsMaterial.MaterialType {
  return hdsMaterial.MaterialType.IMMERSIVE;
}

export function hdsLevelOf(level: HdsMaterialLevelPref): hdsMaterial.MaterialLevel {
  return hdsStrengthLevel(level) as hdsMaterial.MaterialLevel;
}

export function modeLabel(mode: MaterialMode): string {
  switch (mode) {
    case MaterialMode.SYSTEM:
      return '自动';
    case MaterialMode.ULTRA_THIN:
      return '超薄';
    case MaterialMode.THIN:
      return '薄';
    case MaterialMode.REGULAR:
      return '常规';
    case MaterialMode.THICK:
      return '厚';
    case MaterialMode.ULTRA_THICK:
      return '超厚';
    default:
      return '自动';
  }
}

/** 沉浸材质设置页展示的厚度选项：自动 + 官方五档厚度（超薄 / 薄 / 常规 / 厚 / 超厚）。 */
export const THICKNESS_MODES: MaterialMode[] = [
  MaterialMode.SYSTEM,
  MaterialMode.ULTRA_THIN,
  MaterialMode.THIN,
  MaterialMode.REGULAR,
  MaterialMode.THICK,
  MaterialMode.ULTRA_THICK
];

export const ALL_MODES: MaterialMode[] = [
  MaterialMode.SYSTEM,
  MaterialMode.ULTRA_THIN,
  MaterialMode.THIN,
  MaterialMode.REGULAR,
  MaterialMode.THICK,
  MaterialMode.ULTRA_THICK
];

/** 将厚度枚举映射到分段索引（0=自动，1..5 对应超薄/薄/常规/厚/超厚）。 */
export function thicknessOptionIndex(mode: MaterialMode): number {
  switch (mode) {
    case MaterialMode.ULTRA_THIN:
      return 1;
    case MaterialMode.THIN:
      return 2;
    case MaterialMode.REGULAR:
      return 3;
    case MaterialMode.THICK:
      return 4;
    case MaterialMode.ULTRA_THICK:
      return 5;
    case MaterialMode.SYSTEM:
    default:
      return 0;
  }
}

/** 外观页「沉浸材质」单行摘要：支持厚度时展示「超薄 · 精美」，旧系统不支持厚度时仅展示等级。 */
export function immersiveMaterialSummary(
  mode: MaterialMode,
  level: HdsMaterialLevelPref,
  supportsThickness: boolean
): string {
  const levelText: string = hdsLevelLabel(level);
  if (!supportsThickness) {
    return levelText;
  }
  return `${modeLabel(mode)} · ${levelText}`;
}

export function normalizeMode(raw: number): MaterialMode {
  switch (raw) {
    case MaterialMode.SYSTEM:
    case MaterialMode.ULTRA_THIN:
    case MaterialMode.THIN:
    case MaterialMode.REGULAR:
    case MaterialMode.THICK:
    case MaterialMode.ULTRA_THICK:
      return raw as MaterialMode;
    default:
      return DEFAULT_MODE;
  }
}
