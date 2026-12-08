import { searchFieldHeight, homeChannelHeight } from './UiLayout';

/** 首页开放官方沉浸、一体玻璃及四套新流派；历史编号保留用于读取旧偏好。 */
export enum HomeTopNavStyle {
  UNDERLINE = 0,
  BG_HIGHLIGHT = 1,
  FLOATING_ISLANDS = 2,
  UNIFIED_GLASS = 3,
  LIGHT_LABELS = 4,
  /** 双排内容由 HomeDualRowTopBar 的官方悬浮面承载，ArkUI 优先、HDS 回退。 */
  OFFICIAL_DUAL_ROW = 5,
  /** 1. 杂志大字号排版（Editorial） */
  EDITORIAL = 6,
  /** 2. 大标题下拉切换（Hero Dropdown） */
  HERO_DROPDOWN = 7,
  /** 3. 搜索下沉底栏 + 顶部居中微胶囊（iOS 26） */
  BOTTOM_SEARCH_ISLAND = 8,
  /** 4. 居中玻璃微胶囊 + 右侧搜索球（Balanced，无头像） */
  BALANCED_ISLAND = 9
}

export const DEFAULT_HOME_TOP_NAV_STYLE: HomeTopNavStyle = HomeTopNavStyle.EDITORIAL;

export interface HomeTopNavOption {
  value: HomeTopNavStyle;
  label: string;
  desc: string;
}

/** 仅开放杂志大字号、大标题下拉与居中微岛；持久化编号与显示下标分开。 */
export const ALL_HOME_TOP_NAV_OPTIONS: HomeTopNavOption[] = [
  {
    value: HomeTopNavStyle.EDITORIAL,
    label: '杂志大字号',
    desc: '当前频道放大为粗体大标题，无外框胶囊，右侧圆形搜索'
  },
  {
    value: HomeTopNavStyle.HERO_DROPDOWN,
    label: '大标题下拉',
    desc: '左上角仅留当前频道大标题与下拉切换菜单，极简聚焦'
  },
  {
    value: HomeTopNavStyle.BALANCED_ISLAND,
    label: '居中微岛',
    desc: '顶部居中三段玻璃微胶囊，右侧独立圆形搜索球'
  }
];

export const ALL_HOME_TOP_NAV_STYLES: HomeTopNavStyle[] = [
  HomeTopNavStyle.EDITORIAL,
  HomeTopNavStyle.HERO_DROPDOWN,
  HomeTopNavStyle.BALANCED_ISLAND
];

/** 保留有效样式存档，其余旧值、缺省和脏值统一迁移为官方沉浸。 */
export function normalizeHomeTopNavStyle(raw: number): HomeTopNavStyle {
  for (let i = 0; i < ALL_HOME_TOP_NAV_OPTIONS.length; i++) {
    if ((ALL_HOME_TOP_NAV_OPTIONS[i].value as number) === raw) {
      return ALL_HOME_TOP_NAV_OPTIONS[i].value;
    }
  }
  return DEFAULT_HOME_TOP_NAV_STYLE;
}

export function homeTopNavOptionIndexOf(style: HomeTopNavStyle): number {
  const normalized: HomeTopNavStyle = normalizeHomeTopNavStyle(style as number);
  for (let i = 0; i < ALL_HOME_TOP_NAV_OPTIONS.length; i++) {
    if (ALL_HOME_TOP_NAV_OPTIONS[i].value === normalized) {
      return i;
    }
  }
  return 0;
}

export function homeTopNavStyleLabel(style: HomeTopNavStyle): string {
  return ALL_HOME_TOP_NAV_OPTIONS[homeTopNavOptionIndexOf(style)].label;
}

export function homeTopNavStyleDesc(style: HomeTopNavStyle): string {
  return ALL_HOME_TOP_NAV_OPTIONS[homeTopNavOptionIndexOf(style)].desc;
}

/** 吧页页签跟随居中微岛使用胶囊，其余使用文字。 */
export function homeTopNavStyleUsesGlassSegment(style: HomeTopNavStyle): boolean {
  return normalizeHomeTopNavStyle(style as number) === HomeTopNavStyle.BALANCED_ISLAND;
}

/** 官方双排列表占位 = 搜索行40 + 间距2 + 频道行30（状态栏由宿主避让）。 */
export const OFFICIAL_DUAL_ROW_HEIGHT: number = 72;

export function homeDualRowHeight(scale: number): number {
  return Math.max(40, searchFieldHeight(scale) + 8) + 2 + homeChannelHeight(scale);
}

export function homeTopNavRowHeight(style: HomeTopNavStyle, scale: number,
  _textHeight: number = 0): number {
  return normalizeHomeTopNavStyle(style as number) === HomeTopNavStyle.OFFICIAL_DUAL_ROW
    ? homeDualRowHeight(scale) : 54;
}

/** 保持已可见项不动；超宽项居中；真实偏移参与计算，包含滚动内容的全部内距。 */
export function homeTopNavScrollTarget(start: number, width: number, content: number,
  viewport: number, current: number): number {
  if (viewport <= 0) { return current; }
  const max: number = Math.max(0, content - viewport);
  const actual: number = Math.max(0, Math.min(max, current));
  if (width > viewport) { return Math.max(0, Math.min(max, start + width / 2 - viewport / 2)); }
  if (start < actual) { return Math.max(0, Math.min(max, start)); }
  if (start + width > actual + viewport) { return Math.max(0, Math.min(max, start + width - viewport)); }
  return actual;
}
