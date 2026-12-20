/** 将 TopBarBlurConfig 映射到 HDS TitleBarStyleOptions 与吧页 ArkUI linearGradientBlur 参数。 */
import { LengthMetrics } from '@kit.ArkUI';
import {
  BlurStrategy,
  HdsNavigationBackgroundStyle,
  ScrollEffectType,
  TitleBarStyleOptions
} from '@kit.UIDesignKit';
import {
  TopBarBlurConfig,
  TopBarBlurStyle,
  TopBarBlurTrigger,
  forumBaseBlurRadius,
  forumBlurRadiusFor,
  forumBlurStopsFor,
  linearTopBarBlurRadiusFor,
  normalizeTopBarBlurFadeHeight,
  statusBarBlurStopsFor,
  topBarBlurEffectiveEnabled,
  topBarBlurSupportsGradientParams,
  topBarBlurTriggerOffsetVp
} from '../../model/TopBarBlur';
import { themeModeStore } from './ThemeModeStore';
import { visualThemeStore } from './VisualThemeStore';

/** ArkUI linearGradientBlur 相对 HDS blurRadius 的视觉等效倍率与上限，对齐进吧页 HDS 雾化感。 */
const LINEAR_BLUR_VISUAL_SCALE: number = 1.5;
const LINEAR_BLUR_MAX_RADIUS: number = 56;

export interface ForumLinearBlurParams {
  radius: number;
  stops: FractionStop[];
  /** 配套顶部雾面渐变罩透明度（0~1），与模糊开关、强度和滚动触发进度同步。 */
  scrimOpacity: number;
  /** 配套顶部雾面渐变罩总高度（覆盖区 + 渐隐过渡带，vp）。 */
  scrimHeight: number;
  /** 渐变罩内核心稳定覆盖区占总高的比例（0~1），之后向透明平滑渐隐。 */
  scrimCoreRatio: number;
}

export function emptyLinearBlurParams(): ForumLinearBlurParams {
  return {
    radius: 0,
    stops: [[0, 0], [0, 1]],
    scrimOpacity: 0,
    scrimHeight: 0,
    scrimCoreRatio: 0.5
  };
}

function visualLinearBlurRadius(rawRadius: number): number {
  if (rawRadius <= 0) { return 0; }
  return Math.min(LINEAR_BLUR_MAX_RADIUS, Math.round(rawRadius * LINEAR_BLUR_VISUAL_SCALE * 10) / 10);
}

function buildLinearBlurParams(
  config: TopBarBlurConfig,
  rawRadius: number,
  stops: FractionStop[],
  coreHeightVp: number
): ForumLinearBlurParams {
  const safeCore: number = Math.max(8, coreHeightVp);
  const tailVp: number = config.style === TopBarBlurStyle.UNIFORM
    ? 4
    : Math.max(8, normalizeTopBarBlurFadeHeight(config.fadeHeight));
  const scrimHeight: number = safeCore + tailVp;
  const scrimCoreRatio: number = Math.max(0.2, Math.min(0.95, safeCore / scrimHeight));
  if (rawRadius <= 0 || config.style === TopBarBlurStyle.OFF) {
    return {
      radius: 0,
      stops: stops,
      scrimOpacity: 0,
      scrimHeight: scrimHeight,
      scrimCoreRatio: scrimCoreRatio
    };
  }
  const base: number = Math.max(0.1, forumBaseBlurRadius(config.style, config.radius));
  const progress: number = Math.max(0, Math.min(1, rawRadius / base));
  const strength: number = config.style === TopBarBlurStyle.UNIFORM
    ? 1
    : Math.min(1.15, Math.max(0.35, config.radius / 80));
  return {
    radius: visualLinearBlurRadius(rawRadius),
    stops: stops,
    scrimOpacity: Math.min(1, Math.round(progress * strength * 1000) / 1000),
    scrimHeight: scrimHeight,
    scrimCoreRatio: scrimCoreRatio
  };
}

function hdsScrollEffectTypeOf(style: TopBarBlurStyle): ScrollEffectType {
  switch (style) {
    case TopBarBlurStyle.GRADIENT:
      return ScrollEffectType.GRADIENT_BLUR;
    case TopBarBlurStyle.UNIFORM:
      return ScrollEffectType.GRADUAL_BLUR;
    case TopBarBlurStyle.IMMERSIVE_GRADIENT:
    default:
      return ScrollEffectType.IMMERSIVE_GRADIENT_BLUR;
  }
}

function topBarMaskTint(): ResourceColor {
  if (themeModeStore.isDark) {
    return '#33000000';
  }
  return visualThemeStore.isPaper ? '#40FBF9F4' : '#40FFFFFF';
}

function activeBackgroundStyle(config: TopBarBlurConfig): HdsNavigationBackgroundStyle {
  if (topBarBlurSupportsGradientParams(config.style)) {
    return {
      backgroundColor: topBarMaskTint(),
      maskExtraHeight: config.fadeHeight,
      blurRadius: config.radius
    };
  }
  // GRADUAL_BLUR 使用系统固定模糊半径且无渐隐带，不再传 blurRadius / maskExtraHeight。
  return {
    backgroundColor: topBarMaskTint(),
    maskExtraHeight: 0
  };
}

/** 生成进吧、帖子详情与私信聊天共用的 HDS 顶栏模糊样式。 */
export function buildHdsTitleBarBlurStyle(
  config: TopBarBlurConfig,
  scrollBlurAllowed: boolean
): TitleBarStyleOptions {
  if (!topBarBlurEffectiveEnabled(config, scrollBlurAllowed)) {
    return {
      blurStrategy: BlurStrategy.DISABLE,
      scrollEffectOpts: {
        enableScrollEffect: false,
        scrollEffectType: ScrollEffectType.IMMERSIVE_GRADIENT_BLUR
      },
      originalStyle: {
        backgroundStyle: {
          backgroundColor: Color.Transparent,
          maskExtraHeight: 0,
          blurRadius: 0
        }
      },
      scrollEffectStyle: {
        backgroundStyle: {
          backgroundColor: Color.Transparent,
          maskExtraHeight: 0,
          blurRadius: 0
        }
      }
    };
  }

  const effectType: ScrollEffectType = hdsScrollEffectTypeOf(config.style);
  const activeBg: HdsNavigationBackgroundStyle = activeBackgroundStyle(config);

  if (config.trigger === TopBarBlurTrigger.ALWAYS) {
    // originalStyle 与 scrollEffectStyle 写入同一目标模糊参数，确保顶部静止与滚动过程连续一致。
    return {
      blurStrategy: BlurStrategy.ENABLE,
      scrollEffectOpts: {
        enableScrollEffect: true,
        scrollEffectType: effectType,
        blurEffectiveStartOffset: LengthMetrics.vp(0),
        blurEffectiveEndOffset: LengthMetrics.vp(1)
      },
      originalStyle: {
        backgroundStyle: activeBg
      },
      scrollEffectStyle: {
        backgroundStyle: activeBg
      }
    };
  }

  return {
    blurStrategy: BlurStrategy.ENABLE,
    scrollEffectOpts: {
      enableScrollEffect: true,
      scrollEffectType: effectType,
      blurEffectiveStartOffset: LengthMetrics.vp(0),
      blurEffectiveEndOffset: LengthMetrics.vp(topBarBlurTriggerOffsetVp(config.sensitivity))
    },
    originalStyle: {
      backgroundStyle: {
        backgroundColor: Color.Transparent,
        maskExtraHeight: 0,
        blurRadius: 0
      }
    },
    scrollEffectStyle: {
      backgroundStyle: activeBg
    }
  };
}

/** 生成吧页内容层 .linearGradientBlur() 参数，与 HDS 顶栏同源换算。 */
export function resolveForumLinearBlur(
  config: TopBarBlurConfig,
  scrollBlurAllowed: boolean,
  scrollOffset: number,
  coverSpacerH: number,
  statusBarH: number,
  toolbarH: number,
  viewportH: number
): ForumLinearBlurParams {
  const rawRadius: number = forumBlurRadiusFor(config, scrollBlurAllowed, scrollOffset, coverSpacerH);
  const stops: FractionStop[] = forumBlurStopsFor(config.style, config.fadeHeight, statusBarH, toolbarH, viewportH);
  return buildLinearBlurParams(config, rawRadius, stops, Math.max(0, statusBarH) + Math.max(16, toolbarH));
}

/** 生成常规滚动页（如设置页）内容层 .linearGradientBlur() 参数，按顶栏模糊偏好实时联动。 */
export function resolveLinearTopBarBlur(
  config: TopBarBlurConfig,
  scrollBlurAllowed: boolean,
  scrollOffset: number,
  statusBarH: number,
  toolbarH: number,
  viewportH: number
): ForumLinearBlurParams {
  const rawRadius: number = linearTopBarBlurRadiusFor(config, scrollBlurAllowed, scrollOffset);
  const stops: FractionStop[] = forumBlurStopsFor(config.style, config.fadeHeight, statusBarH, toolbarH, viewportH);
  return buildLinearBlurParams(config, rawRadius, stops, Math.max(0, statusBarH) + Math.max(16, toolbarH));
}

/** 生成仅覆盖状态栏区域的 .linearGradientBlur() 参数（顶栏隐藏但状态栏仍可见时使用）。 */
export function resolveStatusBarLinearBlur(
  config: TopBarBlurConfig,
  scrollBlurAllowed: boolean,
  scrollOffset: number,
  statusBarH: number,
  viewportH: number
): ForumLinearBlurParams {
  const rawRadius: number = linearTopBarBlurRadiusFor(config, scrollBlurAllowed, scrollOffset);
  const stops: FractionStop[] = statusBarBlurStopsFor(config.style, config.fadeHeight, statusBarH, viewportH);
  return buildLinearBlurParams(config, rawRadius, stops, Math.max(8, statusBarH));
}

/** 生成吧页顶栏收起后仅覆盖状态栏区域的 .linearGradientBlur() 参数，保持与封面滚距同源连续。 */
export function resolveForumStatusBarLinearBlur(
  config: TopBarBlurConfig,
  scrollBlurAllowed: boolean,
  scrollOffset: number,
  coverSpacerH: number,
  statusBarH: number,
  viewportH: number
): ForumLinearBlurParams {
  const rawRadius: number = forumBlurRadiusFor(config, scrollBlurAllowed, scrollOffset, coverSpacerH);
  const stops: FractionStop[] = statusBarBlurStopsFor(config.style, config.fadeHeight, statusBarH, viewportH);
  return buildLinearBlurParams(config, rawRadius, stops, Math.max(8, statusBarH));
}
