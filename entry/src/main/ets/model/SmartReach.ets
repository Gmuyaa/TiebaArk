/** 握姿与悬浮按钮几何：无平台依赖，真实握姿由 motion 服务提供。 */
export interface FloatingBounds {
  minX: number;
  maxX: number;
  minY: number;
  maxY: number;
}

/** 吧页刷新按钮直径（vp）；底部需让出 `ForumBottomGlassNav` 与系统底角手势区。 */
export const FORUM_REFRESH_BUTTON_SIZE: number = 48;
const FORUM_REFRESH_SIDE_MARGIN: number = 20;
const FORUM_REFRESH_BOTTOM_MARGIN: number = 96;

export function floatingBounds(width: number, height: number, top: number): FloatingBounds {
  const maxX: number = Math.max(0, width - FORUM_REFRESH_BUTTON_SIZE - FORUM_REFRESH_SIDE_MARGIN);
  const maxY: number = Math.max(0, height - FORUM_REFRESH_BUTTON_SIZE - FORUM_REFRESH_BOTTOM_MARGIN);
  return { minX: Math.min(FORUM_REFRESH_SIDE_MARGIN, maxX), maxX,
    minY: Math.min(Math.max(8, top + 8), maxY), maxY };
}

/** 首页发帖按钮直径（vp）。边界与测试共用，避免各处写死后再漂。 */
export const HOME_COMPOSE_BUTTON_SIZE: number = 48;

/** 首页发帖按钮（直径见 `HOME_COMPOSE_BUTTON_SIZE`），松手吸附最近侧边，保留底栏操作空间。 */
export function homeComposeBounds(width: number, height: number, top: number): FloatingBounds {
  const maxX: number = Math.max(0, width - HOME_COMPOSE_BUTTON_SIZE - 20);
  const maxY: number = Math.max(0, height - HOME_COMPOSE_BUTTON_SIZE - 96);
  return { minX: Math.min(20, maxX), maxX,
    minY: Math.min(Math.max(8, top + 8), maxY), maxY };
}

export const THREAD_ACTION_BUTTON_SIZE: number = 52;

export interface FloatingButtonHitRegion {
  x: number;
  y: number;
  width: number;
  height: number;
}

/** 悬浮圆按钮的种类：决定停靠范围与记忆字段，供公共组件 `FloatingCircleButton` 查表分发。 */
export enum FloatingButtonKind {
  /** 首页发帖：吸附最近侧边，底部留出底栏操作空间。 */
  HOME_COMPOSE = 0,
  /** 吧页刷新：吸附最近侧边，底部留出玻璃底栏与系统手势区空间。 */
  FORUM_REFRESH = 1
}

/**
 * 按按钮种类取停靠范围。差异只在这两个函数上，公共组件不再各写一份 if。
 * 新增按钮种类时在这里补一条，不要在组件里散开判断。
 */
export function buttonDockBounds(kind: FloatingButtonKind, width: number, height: number, top: number): FloatingBounds {
  return kind === FloatingButtonKind.HOME_COMPOSE ? homeComposeBounds(width, height, top) :
    floatingBounds(width, height, top);
}

/** 触控区居中，边长取 `min(直径, 40)`：四角可略伸出视觉圆面，换取按压与拖拽的容错。 */
export function floatingButtonHitRegion(diameter: number, x: number = 0, y: number = 0): FloatingButtonHitRegion {
  const size: number = Math.min(diameter, 40);
  const inset: number = (diameter - size) / 2;
  return { x: x + inset, y: y + inset, width: size, height: size };
}

/** 帖子按钮的拖拽范围；松手吸边由组件处理。 */
export function threadActionBounds(width: number, height: number, top: number): FloatingBounds {
  const maxX: number = Math.max(0, width - THREAD_ACTION_BUTTON_SIZE - 14);
  const maxY: number = Math.max(0, height - THREAD_ACTION_BUTTON_SIZE - 24);
  return { minX: Math.min(14, maxX), maxX,
    minY: Math.min(Math.max(8, top + 8), maxY), maxY };
}

/** 以上下半屏分界，优先朝空余较多的一侧展开。 */
export function threadActionOpensUp(y: number, height: number): boolean {
  return y + THREAD_ACTION_BUTTON_SIZE / 2 >= height / 2;
}

export interface ThreadFanPoint { x: number; y: number; }

/** 五个圆面朝屏幕内侧展开；优先贴近主按钮，边缘空间不足时再增大半径。 */
export function threadFanPoints(x: number, y: number, width: number, height: number, top: number): ThreadFanPoint[] {
  const size: number = THREAD_ACTION_BUTTON_SIZE;
  const half: number = size / 2;
  const cx: number = x + half;
  const cy: number = y + half;
  const left: boolean = cx <= width / 2;
  const maxY: number = Math.max(half, height - 8 - half);
  const minY: number = Math.min(maxY, Math.max(half, top + 8 + half));
  const up: number = Math.max(0, cy - minY);
  const down: number = Math.max(0, maxY - cy);
  const inward: number = Math.max(0, left ? width - 8 - half - cx : cx - 8 - half);
  for (let radius: number = 96; radius <= 160; radius += 8) {
    if (radius > inward) { continue; }
    const minAngle: number = -Math.asin(Math.min(1, up / radius));
    const maxAngle: number = Math.asin(Math.min(1, down / radius));
    // 相邻圆之间至少留8vp，防止触摸范围重叠。
    const minimumSweep: number = 8 * Math.asin((size + 8) / (2 * radius));
    if (maxAngle - minAngle < minimumSweep) { continue; }
    const sweep: number = Math.min(maxAngle - minAngle, Math.max(Math.PI / 2, minimumSweep));
    const start: number = clampFloating(threadActionOpensUp(y, height) ? -sweep : 0, minAngle, maxAngle - sweep);
    const points: ThreadFanPoint[] = [];
    for (let index: number = 0; index < 5; index++) {
      const angle: number = start + sweep * index / 4;
      points.push({ x: cx + (left ? 1 : -1) * radius * Math.cos(angle) - half,
        y: cy + radius * Math.sin(angle) - half });
    }
    return points;
  }
  // 正文高度不足以容纳圆弧时仍保留五个独立入口，改用紧凑的两行布局。
  const gridWidth: number = size * 3 + 16;
  const gridHeight: number = size * 2 + 8;
  const gridX: number = clampFloating(left ? x + size + 8 : x - gridWidth - 8, 8, Math.max(8, width - 8 - gridWidth));
  const gridY: number = clampFloating(y, Math.max(8, top + 8), Math.max(Math.max(8, top + 8), height - 8 - gridHeight));
  const fallback: ThreadFanPoint[] = [];
  for (let index: number = 0; index < 5; index++) {
    fallback.push({ x: gridX + (index % 3) * (size + 8), y: gridY + Math.floor(index / 3) * (size + 8) });
  }
  return fallback;
}

export function clampFloating(value: number, min: number, max: number): number {
  return Number.isFinite(value) ? Math.max(min, Math.min(max, value)) : min;
}

export function positionRatio(value: number, min: number, max: number): number {
  return max > min ? (clampFloating(value, min, max) - min) / (max - min) : 0;
}

export function dockFloatingX(value: number, bounds: FloatingBounds): number {
  return clampFloating(value, bounds.minX, bounds.maxX) < (bounds.minX + bounds.maxX) / 2 ?
    bounds.minX : bounds.maxX;
}

/** 只有明确左右单手才换边；双手、未握持和未知保持原位置。 */
export function holdingSide(status: number): number {
  return status === 1 ? -1 : status === 2 ? 1 : 0;
}

export interface HoldingSource {
  on(callback: (status: number) => void): void;
  off(callback: (status: number) => void): void;
}

/** 只取消自己的订阅；离页/关闭后即使旧回调到达，也不能再发布握姿。 */
export class HoldingSession {
  private callback: ((status: number) => void) | undefined = undefined;
  private generation: number = 0;
  private running: boolean = false;
  private source: HoldingSource;
  private publish: (status: number) => void;
  constructor(source: HoldingSource, publish: (status: number) => void) {
    this.source = source; this.publish = publish;
  }

  start(): void {
    if (this.running) { return; }
    if (this.callback !== undefined) { this.stop(); }
    const generation: number = ++this.generation;
    const callback = (status: number): void => {
      if (this.running && generation === this.generation) { this.publish(status); }
    };
    this.running = true;
    try { this.source.on(callback); this.callback = callback; }
    catch (error) { this.running = false; ++this.generation; throw error as Error; }
  }

  stop(): void {
    this.running = false;
    ++this.generation;
    if (this.callback === undefined) { return; }
    // 取消失败时保留引用，下一次start先重试清理，避免叠加监听。
    this.source.off(this.callback);
    this.callback = undefined;
  }
}
