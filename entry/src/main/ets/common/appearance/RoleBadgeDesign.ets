/**
 * 角色标签（「楼主、吧主、小吧、吧务」）纯逻辑设计令牌与角色解析：
 * - 严格对齐吧内等级徽章（14vp 高、4vp 圆角、9vp 字号），纯文字无图标，保证行内扫读干净利落
 * - 四大核心角色统一无边框实底渐变白字：楼主（钴蓝/石青）、吧主（绯红/朱砂）、小吧（靛紫/青金）、吧务（青碧/松绿）
 * - 默认主题 / 敦煌纸境 × 浅色 / 深色四态色板
 */

export enum RoleBadgeKind {
  NONE = 0,
  /** 楼主（主题作者） */
  THREAD_AUTHOR = 1,
  /** 吧主（manager） */
  FORUM_OWNER = 2,
  /** 小吧（assist） */
  FORUM_ADMIN = 3,
  /** 吧务（语音小编/图片小编/贴吧助手或未细分吧务） */
  FORUM_STAFF = 4
}

export interface RoleBadgeColorToken {
  kind: RoleBadgeKind;
  label: string;
  bgStart: string;
  bgEnd: string;
  textColor: string;
}

/** 统一角色标签几何常量（vp），与 ForumLevelBadge 的 14vp 行高严格齐平。 */
export const ROLE_BADGE_HEIGHT_VP: number = 14;
export const ROLE_BADGE_RADIUS_VP: number = 4;
export const ROLE_BADGE_FONT_SIZE_VP: number = 9;
export const ROLE_BADGE_HORIZONTAL_PADDING_VP: number = 4.8;

/**
 * 根据帖子/评论作者字段解析吧务细分角色：
 * 1. `isBawu === false` 时返回 `NONE`
 * 2. 优先按协议字段 `bawu_type`（`manager` → 吧主、`assist` → 小吧、其余 → 吧务）判定
 * 3. `bawu_type` 缺失时，再从 `bawuTitle`（如 `贴吧吧主吧吧主` / `某吧小吧主`）保守识别，否则兜底 `吧务`
 */
export function resolveBawuRoleKind(isBawu: boolean, bawuType: string, bawuTitle: string = ''): RoleBadgeKind {
  if (!isBawu) {
    return RoleBadgeKind.NONE;
  }
  const typeClean: string = bawuType.trim().toLowerCase();
  if (typeClean.length > 0) {
    if (typeClean === 'manager' || typeClean === 'master' || typeClean === '吧主') {
      return RoleBadgeKind.FORUM_OWNER;
    }
    if (typeClean === 'assist' || typeClean === 'assistant' || typeClean === '小吧' || typeClean === '小吧主') {
      return RoleBadgeKind.FORUM_ADMIN;
    }
    return RoleBadgeKind.FORUM_STAFF;
  }

  const titleClean: string = bawuTitle.trim();
  if (titleClean.length > 0) {
    if (titleClean.indexOf('小吧') >= 0) {
      return RoleBadgeKind.FORUM_ADMIN;
    }
    if (titleClean === '吧主' || titleClean.endsWith('吧主')) {
      return RoleBadgeKind.FORUM_OWNER;
    }
  }
  return RoleBadgeKind.FORUM_STAFF;
}

/**
 * 吧成员页角色名（`manager` / `assist` / `吧主` / `小吧主` / `语音小编` 等）映射为角色标签类型；
 * 空串返回 `NONE`。
 */
export function resolveMemberRoleKind(roleName: string): RoleBadgeKind {
  const clean: string = roleName.trim();
  if (clean.length === 0) {
    return RoleBadgeKind.NONE;
  }
  const lower: string = clean.toLowerCase();
  if (lower === 'manager' || lower === 'master' || clean === '吧主') {
    return RoleBadgeKind.FORUM_OWNER;
  }
  if (lower === 'assist' || lower === 'assistant' || clean === '小吧' || clean === '小吧主') {
    return RoleBadgeKind.FORUM_ADMIN;
  }
  return RoleBadgeKind.FORUM_STAFF;
}

/**
 * 吧成员页标签展示文案：吧主统一「吧主」，小吧主统一「小吧」，其余细分吧务（如「语音小编」「贴吧助手」）
 * 保留可读中文名，未识别的纯 ASCII 标识兜底「吧务」。
 */
export function formatMemberRoleBadgeLabel(roleName: string): string {
  const clean: string = roleName.trim();
  if (clean.length === 0) {
    return '';
  }
  const kind: RoleBadgeKind = resolveMemberRoleKind(clean);
  if (kind === RoleBadgeKind.FORUM_OWNER) {
    return '吧主';
  }
  if (kind === RoleBadgeKind.FORUM_ADMIN) {
    return '小吧';
  }
  const lower: string = clean.toLowerCase();
  if (lower === 'forum_helper') {
    return '贴吧助手';
  }
  return /^[A-Za-z_]+$/.test(clean) ? '吧务' : clean;
}

export function roleBadgeDefaultLabel(kind: RoleBadgeKind): string {
  if (kind === RoleBadgeKind.THREAD_AUTHOR) {
    return '楼主';
  }
  if (kind === RoleBadgeKind.FORUM_OWNER) {
    return '吧主';
  }
  if (kind === RoleBadgeKind.FORUM_ADMIN) {
    return '小吧';
  }
  if (kind === RoleBadgeKind.FORUM_STAFF) {
    return '吧务';
  }
  return '';
}

export function getRoleBadgeToken(kind: RoleBadgeKind, isDark: boolean, isPaper: boolean): RoleBadgeColorToken {
  const label: string = roleBadgeDefaultLabel(kind);

  if (kind === RoleBadgeKind.FORUM_OWNER) {
    if (isPaper) {
      return isDark
        ? { kind, label, bgStart: '#AE4B3A', bgEnd: '#91382A', textColor: '#FFFDF9' }
        : { kind, label, bgStart: '#B64837', bgEnd: '#9B3627', textColor: '#FFFDF9' };
    }
    return isDark
      ? { kind, label, bgStart: '#D94148', bgEnd: '#BF2638', textColor: '#FFFFFF' }
      : { kind, label, bgStart: '#E5484D', bgEnd: '#CC2B3A', textColor: '#FFFFFF' };
  }

  if (kind === RoleBadgeKind.FORUM_ADMIN) {
    if (isPaper) {
      return isDark
        ? { kind, label, bgStart: '#5470A6', bgEnd: '#425C8F', textColor: '#FFFDF9' }
        : { kind, label, bgStart: '#4A6599', bgEnd: '#3A5382', textColor: '#FFFDF9' };
    }
    return isDark
      ? { kind, label, bgStart: '#635AE3', bgEnd: '#4E45CC', textColor: '#FFFFFF' }
      : { kind, label, bgStart: '#6157F5', bgEnd: '#4C42DB', textColor: '#FFFFFF' };
  }

  if (kind === RoleBadgeKind.FORUM_STAFF) {
    if (isPaper) {
      return isDark
        ? { kind, label, bgStart: '#528560', bgEnd: '#416E4D', textColor: '#FFFDF9' }
        : { kind, label, bgStart: '#497856', bgEnd: '#3A6346', textColor: '#FFFDF9' };
    }
    return isDark
      ? { kind, label, bgStart: '#148A83', bgEnd: '#0E736D', textColor: '#FFFFFF' }
      : { kind, label, bgStart: '#108780', bgEnd: '#0B706A', textColor: '#FFFFFF' };
  }

  // 默认按 THREAD_AUTHOR（楼主）返回色板
  if (isPaper) {
    return isDark
      ? { kind: RoleBadgeKind.THREAD_AUTHOR, label: '楼主', bgStart: '#3E7A7D', bgEnd: '#2F6467', textColor: '#FFFDF9' }
      : { kind: RoleBadgeKind.THREAD_AUTHOR, label: '楼主', bgStart: '#356D70', bgEnd: '#28585B', textColor: '#FFFDF9' };
  }
  return isDark
    ? { kind: RoleBadgeKind.THREAD_AUTHOR, label: '楼主', bgStart: '#3A76E8', bgEnd: '#2860CC', textColor: '#FFFFFF' }
    : { kind: RoleBadgeKind.THREAD_AUTHOR, label: '楼主', bgStart: '#3B7BF2', bgEnd: '#2965DB', textColor: '#FFFFFF' };
}
