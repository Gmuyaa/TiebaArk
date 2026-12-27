/**
 * 顶部柔雾渐变罩：
 * - TopBarBlurScrim：与非 HDS 页面内容层 `.linearGradientBlur()` 配对使用（如设置页、楼中楼）；
 * - TopBarFogScrim：全站沉浸/悬浮顶栏统一的淡雾保护层，列表上滑时平滑淡入，护住状态栏与顶栏标题可读性。
 */
import {
  STATUS_BAR_EXPERIENCE_FADE_VP,
  TOP_BAR_EXPERIENCE_FADE_VP,
  TopBarBlurStyle,
  normalizeTopBarBlurStyle,
  topBarFogStrengthScale
} from '../model/TopBarBlur';
import { topBarBlurStore } from '../common/appearance/TopBarBlurStore';
import { ForumLinearBlurParams, emptyLinearBlurParams } from '../common/appearance/TopBarBlurStyleBuilder';
import { motionConfig } from '../common/appearance/MotionPolicy';
import { themeModeStore } from '../common/appearance/ThemeModeStore';
import { visualThemeStore } from '../common/appearance/VisualThemeStore';
import { BottomScrimSurface } from './BottomFadeScrim';

/** 全站顶部柔雾默认羽化拖尾高度（vp）：紧贴顶栏底缘稍微多出一点柔和过渡，不向下大面积外溢。 */
export const TOP_BAR_FOG_FEATHER_VP: number = TOP_BAR_EXPERIENCE_FADE_VP;
/** 顶栏收起仅护状态栏时的羽化拖尾高度（vp）：只比状态栏下沿多出一点。 */
export const STATUS_BAR_FOG_FEATHER_VP: number = STATUS_BAR_EXPERIENCE_FADE_VP;
/** 触发顶部柔雾淡入的滚动阈值（vp）：静止在顶部保持完全透明，轻轻上滑即柔和浮现。 */
export const TOP_BAR_FOG_SCROLL_THRESHOLD_VP: number = 4;

/** 统一读取滚动容器当前纵向位移并判定顶部淡雾是否应显示。 */
export function isTopFogTriggered(scroller: Scroller, thresholdVp: number = TOP_BAR_FOG_SCROLL_THRESHOLD_VP): boolean {
  let y: number = 0;
  try {
    y = scroller.currentOffset()?.yOffset ?? 0;
  } catch (_) {
    y = 0;
  }
  return Number.isFinite(y) && y > thresholdVp;
}

/** 对齐各主题实际页面背景色（color.json），确保雾气与背景无缝融合。 */
export function topBarSurfaceRgb(surfaceMode: BottomScrimSurface): string {
  const isDark: boolean = themeModeStore.isDark;
  if (visualThemeStore.isPaper) {
    if (surfaceMode === BottomScrimSurface.PAGE) {
      return isDark ? '202522' : 'F3EEE4';
    }
    return isDark ? '2B302C' : 'FBF9F4';
  }
  if (isDark) {
    return surfaceMode === BottomScrimSurface.SHEET ? '141416' : '000000';
  }
  return surfaceMode === BottomScrimSurface.PAGE ? 'F4F4F6' : 'FFFFFF';
}

function scaleHexAlpha(hexAlpha: string, strength: number): string {
  const base: number = parseInt(hexAlpha, 16);
  const scaled: number = Math.max(0, Math.min(248, Math.round(base * strength)));
  return scaled.toString(16).padStart(2, '0').toUpperCase();
}

function buildSmoothFogStops(
  rgb: string,
  coreRatio: number,
  a0: string,
  a1: string,
  a2: string,
  a3: string,
  a4: string,
  strength: number = 1
): Array<[ResourceColor, number]> {
  const core: number = Math.max(0.24, Math.min(0.88, coreRatio));
  const statusStop: number = Math.max(0.10, Math.min(core - 0.10, core * 0.48));
  const tail: number = 1.0 - core;
  const f1: number = core + tail * 0.36;
  const f2: number = core + tail * 0.72;
  const s: number = Math.max(0, strength);
  return [
    [`#${scaleHexAlpha(a0, s)}${rgb}`, 0.0],
    [`#${scaleHexAlpha(a1, s)}${rgb}`, statusStop],
    [`#${scaleHexAlpha(a2, s)}${rgb}`, core],
    [`#${scaleHexAlpha(a3, s)}${rgb}`, f1],
    [`#${scaleHexAlpha(a4, s)}${rgb}`, f2],
    [`#00${rgb}`, 1.0]
  ];
}

@ComponentV2
export struct TopBarBlurScrim {
  @Param blurParams: ForumLinearBlurParams = emptyLinearBlurParams();
  @Param surfaceMode: BottomScrimSurface = BottomScrimSurface.PAGE;
  @Param alphaScale: number = 1;

  private gradientColors(): Array<[ResourceColor, number]> {
    const rgb: string = topBarSurfaceRgb(this.surfaceMode);
    const isDark: boolean = themeModeStore.isDark;
    const style: TopBarBlurStyle = normalizeTopBarBlurStyle(topBarBlurStore.style as number);
    const core: number = Math.max(0.24, Math.min(0.88, this.blurParams.scrimCoreRatio));
    const strength: number = topBarFogStrengthScale(topBarBlurStore.radius);

    if (style === TopBarBlurStyle.SOFT_FOG) {
      return isDark
        ? buildSmoothFogStops(rgb, core, 'C7', 'A3', '5C', '24', '0A', strength)
        : buildSmoothFogStops(rgb, core, 'D1', 'AD', '61', '26', '0A', strength);
    }

    // IMMERSIVE_GRADIENT（通透渐变）：与线性渐变模糊配对的 6 段平滑缓出轻雾。
    return isDark
      ? buildSmoothFogStops(rgb, core, '8A', '70', '3D', '1A', '08', strength)
      : buildSmoothFogStops(rgb, core, '94', '7A', '42', '1C', '08', strength);
  }

  private effectiveOpacity(): number {
    return Math.max(0, Math.min(1, this.blurParams.scrimOpacity * this.alphaScale));
  }

  build() {
    Column()
      .width('100%')
      .height(this.blurParams.scrimHeight > 0 ? this.blurParams.scrimHeight : 0)
      .linearGradient({
        direction: GradientDirection.Bottom,
        colors: this.gradientColors()
      })
      .opacity(this.effectiveOpacity())
      .visibility(this.blurParams.scrimHeight > 0 && this.effectiveOpacity() > 0.001
        ? Visibility.Visible : Visibility.None)
      .hitTestBehavior(HitTestMode.None)
      .accessibilityLevel('no')
  }
}

/**
 * 全站沉浸/悬浮顶栏通用的顶部淡雾层：
 * 置于滚动内容之上、顶栏标题之下；静止在顶部时透明无遮挡，列表上滑后以 6 段缓出柔雾平滑淡入。
 */
@ComponentV2
export struct TopBarFogScrim {
  /** 是否处于上滑显现态；为 false 时淡出至完全透明。 */
  @Param visible: boolean = false;
  /** 可选连续透明度系数（0~1），用于吧页封面收拢等按进度过渡场景；默认随 visible 切换。 */
  @Param alphaScale: number = 1;
  /** 核心覆盖高度（状态栏高 + 顶栏高，或仅状态栏高，vp）。 */
  @Param coreHeight: number = 94;
  /** 核心区下方向透明消散的羽化拖尾高度（vp）。 */
  @Param featherHeight: number = TOP_BAR_FOG_FEATHER_VP;
  /** 页面表面色模式：普通列表页用 PAGE，纯白/纯黑详情底用 DETAIL。 */
  @Param surfaceMode: BottomScrimSurface = BottomScrimSurface.PAGE;
  /** 是否与 HDS 原生渐变模糊配对；配对时浓度更轻盈，若用户关闭顶栏模糊则自动切回独立护字浓度。 */
  @Param hdsPaired: boolean = true;

  private totalHeight(): number {
    const core: number = Math.max(0, this.coreHeight);
    if (core <= 0) { return 0; }
    return core + Math.max(12, this.featherHeight);
  }

  private gradientColors(): Array<[ResourceColor, number]> {
    const rgb: string = topBarSurfaceRgb(this.surfaceMode);
    const isDark: boolean = themeModeStore.isDark;
    const total: number = Math.max(1, this.totalHeight());
    const coreRatio: number = Math.max(0.24, Math.min(0.88, this.coreHeight / total));
    const style: TopBarBlurStyle = normalizeTopBarBlurStyle(topBarBlurStore.style as number);
    const pairedWithBlur: boolean = this.hdsPaired && style === TopBarBlurStyle.IMMERSIVE_GRADIENT;
    const strength: number = topBarFogStrengthScale(topBarBlurStore.radius);

    if (pairedWithBlur) {
      // 配对 HDS 渐变模糊：克制轻雾，突出空气感的同时压住高对比背景干扰。
      return isDark
        ? buildSmoothFogStops(rgb, coreRatio, '8A', '70', '3D', '1A', '08', strength)
        : buildSmoothFogStops(rgb, coreRatio, '94', '7A', '42', '1C', '08', strength);
    }

    // 淡雾模式或无模糊配对（裸悬浮顶栏/顶栏收起仅剩状态栏）：稍实但仍保持 6 段细腻缓出。
    return isDark
      ? buildSmoothFogStops(rgb, coreRatio, 'C7', 'A3', '5C', '24', '0A', strength)
      : buildSmoothFogStops(rgb, coreRatio, 'D1', 'AD', '61', '26', '0A', strength);
  }

  private effectiveOpacity(): number {
    const style: TopBarBlurStyle = normalizeTopBarBlurStyle(topBarBlurStore.style as number);
    if (!this.visible || this.totalHeight() <= 0 || style === TopBarBlurStyle.OFF ||
      topBarFogStrengthScale(topBarBlurStore.radius) <= 0) {
      return 0;
    }
    return Math.max(0, Math.min(1, this.alphaScale));
  }

  build() {
    Column()
      .width('100%')
      .height(this.totalHeight())
      .linearGradient({
        direction: GradientDirection.Bottom,
        colors: this.gradientColors()
      })
      .opacity(this.effectiveOpacity())
      .animation(motionConfig.standardParam())
      .hitTestBehavior(HitTestMode.None)
      .accessibilityLevel('no')
  }
}
