/** 将 TopBarBlurConfig 映射到 HDS TitleBarStyleOptions 与吧页 ArkUI linearGradientBlur 参数。 */
import { LengthMetrics } from '@kit.ArkUI';
import {
  BlurStrategy,
  HdsNavigationBackgroundStyle,
  ScrollEffectType,
  TitleBarStyleOptions
} from '@kit.UIDesignKit';
import {
  DEFAULT_TOP_BAR_BLUR_SENSITIVITY,
  STATUS_BAR_EXPERIENCE_FADE_VP,
  TOP_BAR_EXPERIENCE_FADE_VP,
  TopBarBlurConfig,
  TopBarBlurStyle,
  forumBaseBlurRadius,
  forumBlurRadiusFor,
  forumBlurStopsFor,
  linearTopBarBlurRadiusFor,
  normalizeTopBarBlurStyle,
  statusBarBlurStopsFor,
  topBarBlurEffectiveEnabled,
  topBarBlurTriggerOffsetVp,
  topBarFogStrengthScale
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

/** 模糊关闭或顶部未触发（radius<=0）时返回 undefined，避免 ArkUI 仍对整屏挂载 RSFilterDrawable 与离屏快照。 */
export function linearBlurRadiusArg(radius: number): number | undefined {
  return radius > 0 ? radius : undefined;
}

export function linearBlurOptionsArg(
  radius: number,
  stops: FractionStop[]
): LinearGradientBlurOptions | undefined {
  return radius > 0 ? { fractionStops: stops, direction: GradientDirection.Bottom } : undefined;
}

function visualLinearBlurRadius(rawRadius: number): number {
  if (rawRadius <= 0) { return 0; }
  return Math.min(LINEAR_BLUR_MAX_RADIUS, Math.round(rawRadius * LINEAR_BLUR_VISUAL_SCALE * 10) / 10);
}

function buildLinearBlurParams(
  config: TopBarBlurConfig,
  rawRadius: number,
  scrollProgress: number,
  stops: FractionStop[],
  coreHeightVp: number,
  featherVp: number
): ForumLinearBlurParams {
  const safeCore: number = Math.max(8, coreHeightVp);
  const tailVp: number = Math.max(12, featherVp);
  const scrimHeight: number = safeCore + tailVp;
  const scrimCoreRatio: number = Math.max(0.24, Math.min(0.88, safeCore / scrimHeight));
  const style: TopBarBlurStyle = normalizeTopBarBlurStyle(config.style as number);
  const strength: number = topBarFogStrengthScale(config.radius);

  if (style === TopBarBlurStyle.OFF || strength <= 0) {
    return {
      radius: 0,
      stops: stops,
      scrimOpacity: 0,
      scrimHeight: scrimHeight,
      scrimCoreRatio: scrimCoreRatio
    };
  }

  const clampedProgress: number = Math.max(0, Math.min(1, scrollProgress));
  if (style === TopBarBlurStyle.SOFT_FOG) {
    return {
      radius: 0,
      stops: stops,
      scrimOpacity: Math.min(1, Math.round(clampedProgress * strength * 1000) / 1000),
      scrimHeight: scrimHeight,
      scrimCoreRatio: scrimCoreRatio
    };
  }

  if (rawRadius <= 0) {
    return {
      radius: 0,
      stops: stops,
      scrimOpacity: 0,
      scrimHeight: scrimHeight,
      scrimCoreRatio: scrimCoreRatio
    };
  }
  const base: number = Math.max(0.1, forumBaseBlurRadius(style, config.radius));
  const progress: number = Math.max(0, Math.min(1, rawRadius / base));
  return {
    radius: visualLinearBlurRadius(rawRadius),
    stops: stops,
    scrimOpacity: Math.min(1, Math.round(progress * strength * 1000) / 1000),
    scrimHeight: scrimHeight,
    scrimCoreRatio: scrimCoreRatio
  };
}

function topBarMaskTint(): ResourceColor {
  // 配合内容层 TopBarFogScrim 柔雾罩使用时调轻 HDS 自身纯色遮罩，保留通透模糊感并避免双层叠加发闷。
  if (themeModeStore.isDark) {
    const rgb: string = visualThemeStore.isPaper ? '202522' : '000000';
    return `#5C${rgb}`;
  }
  const rgb: string = visualThemeStore.isPaper ? 'F3EEE4' : 'F4F4F6';
  return `#66${rgb}`;
}

function activeBackgroundStyle(config: TopBarBlurConfig): HdsNavigationBackgroundStyle {
  return {
    backgroundColor: topBarMaskTint(),
    maskExtraHeight: TOP_BAR_EXPERIENCE_FADE_VP,
    blurRadius: config.radius
  };
}

/** 顶栏滚动隐藏但需要保留 stackBuilder 位移动画时，关闭 HDS 原生全高模糊底罩。 */
export function buildDisabledHdsTitleBarStyle(): TitleBarStyleOptions {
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

/** 生成各页面共用的 HDS 顶栏渐变模糊样式；customTriggerOffsetVp 用于吧页等带封面区的自定义渐显跨度。 */
export function buildHdsTitleBarBlurStyle(
  config: TopBarBlurConfig,
  scrollBlurAllowed: boolean,
  customTriggerOffsetVp?: number
): TitleBarStyleOptions {
  if (!topBarBlurEffectiveEnabled(config, scrollBlurAllowed) || config.radius <= 0) {
    return buildDisabledHdsTitleBarStyle();
  }

  const activeBg: HdsNavigationBackgroundStyle = activeBackgroundStyle(config);
  const endOffsetVp: number = customTriggerOffsetVp !== undefined && customTriggerOffsetVp > 0
    ? customTriggerOffsetVp
    : topBarBlurTriggerOffsetVp(DEFAULT_TOP_BAR_BLUR_SENSITIVITY);

  return {
    blurStrategy: BlurStrategy.ENABLE,
    scrollEffectOpts: {
      enableScrollEffect: true,
      scrollEffectType: ScrollEffectType.IMMERSIVE_GRADIENT_BLUR,
      blurEffectiveStartOffset: LengthMetrics.vp(0),
      blurEffectiveEndOffset: LengthMetrics.vp(endOffsetVp)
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

/** 生成吧页内容层 .linearGradientBlur() 参数，与全站体验高度同源。 */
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
  const span: number = Math.max(8, coverSpacerH * 0.45);
  const progress: number = scrollBlurAllowed ? Math.max(0, Math.min(1, scrollOffset / span)) : 0;
  const stops: FractionStop[] = forumBlurStopsFor(
    TopBarBlurStyle.IMMERSIVE_GRADIENT, TOP_BAR_EXPERIENCE_FADE_VP, statusBarH, toolbarH, viewportH
  );
  return buildLinearBlurParams(
    config, rawRadius, progress, stops, Math.max(0, statusBarH) + Math.max(16, toolbarH), TOP_BAR_EXPERIENCE_FADE_VP
  );
}

/** 生成常规滚动页（如设置页、楼中楼）内容层 .linearGradientBlur() 与柔雾参数，遵循统一体验高度逻辑。 */
export function resolveLinearTopBarBlur(
  config: TopBarBlurConfig,
  scrollBlurAllowed: boolean,
  scrollOffset: number,
  statusBarH: number,
  toolbarH: number,
  viewportH: number
): ForumLinearBlurParams {
  const rawRadius: number = linearTopBarBlurRadiusFor(config, scrollBlurAllowed, scrollOffset);
  const span: number = Math.max(1, topBarBlurTriggerOffsetVp(DEFAULT_TOP_BAR_BLUR_SENSITIVITY));
  const progress: number = scrollBlurAllowed ? Math.max(0, Math.min(1, scrollOffset / span)) : 0;
  const stops: FractionStop[] = forumBlurStopsFor(
    TopBarBlurStyle.IMMERSIVE_GRADIENT, TOP_BAR_EXPERIENCE_FADE_VP, statusBarH, toolbarH, viewportH
  );
  return buildLinearBlurParams(
    config, rawRadius, progress, stops, Math.max(0, statusBarH) + Math.max(16, toolbarH), TOP_BAR_EXPERIENCE_FADE_VP
  );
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
  const span: number = Math.max(1, topBarBlurTriggerOffsetVp(DEFAULT_TOP_BAR_BLUR_SENSITIVITY));
  const progress: number = scrollBlurAllowed ? Math.max(0, Math.min(1, scrollOffset / span)) : 0;
  const stops: FractionStop[] = statusBarBlurStopsFor(
    TopBarBlurStyle.IMMERSIVE_GRADIENT, STATUS_BAR_EXPERIENCE_FADE_VP, statusBarH, viewportH
  );
  return buildLinearBlurParams(config, rawRadius, progress, stops, Math.max(8, statusBarH), STATUS_BAR_EXPERIENCE_FADE_VP);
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
  const span: number = Math.max(8, coverSpacerH * 0.45);
  const progress: number = scrollBlurAllowed ? Math.max(0, Math.min(1, scrollOffset / span)) : 0;
  const stops: FractionStop[] = statusBarBlurStopsFor(
    TopBarBlurStyle.IMMERSIVE_GRADIENT, STATUS_BAR_EXPERIENCE_FADE_VP, statusBarH, viewportH
  );
  return buildLinearBlurParams(config, rawRadius, progress, stops, Math.max(8, statusBarH), STATUS_BAR_EXPERIENCE_FADE_VP);
}
