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
  forumBlurRadiusFor,
  forumBlurStopsFor,
  linearTopBarBlurRadiusFor,
  topBarBlurEffectiveEnabled,
  topBarBlurSupportsGradientParams,
  topBarBlurTriggerOffsetVp
} from '../../model/TopBarBlur';

export interface ForumLinearBlurParams {
  radius: number;
  stops: FractionStop[];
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

function activeBackgroundStyle(config: TopBarBlurConfig): HdsNavigationBackgroundStyle {
  if (topBarBlurSupportsGradientParams(config.style)) {
    return {
      maskExtraHeight: config.fadeHeight,
      blurRadius: config.radius
    };
  }
  // GRADUAL_BLUR 使用系统固定模糊半径且无渐隐带，不再传 blurRadius / maskExtraHeight。
  return {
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
  const radius: number = forumBlurRadiusFor(config, scrollBlurAllowed, scrollOffset, coverSpacerH);
  const stops: FractionStop[] = forumBlurStopsFor(config.style, config.fadeHeight, statusBarH, toolbarH, viewportH);
  return { radius: radius, stops: stops };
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
  const radius: number = linearTopBarBlurRadiusFor(config, scrollBlurAllowed, scrollOffset);
  const stops: FractionStop[] = forumBlurStopsFor(config.style, config.fadeHeight, statusBarH, toolbarH, viewportH);
  return { radius: radius, stops: stops };
}
