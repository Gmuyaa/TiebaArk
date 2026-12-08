/**
 * 全站唯一动效策略与物理曲线出口（MotionConfig）。
 * 收敛为 3 条 ArkUI 官方物理曲线：
 * 1. responsiveSpringMotion() — 高响应跟手、胶囊切换、轻快按压
 * 2. springMotion() — 常规界面显隐、栏位滑动隐藏、面板展开
 * 3. interpolatingSpring() — 带初速度回弹（悬浮按钮甩手贴边、看图器下拉松手归位）
 *
 * 严格约束：所有弹簧曲线动画均不传硬编码 duration，仅在简约模式使用短时 EaseOut，关闭模式使用 0ms。
 */
import { uiMaterial, curves } from '@kit.ArkUI';
import { hdsEffect } from '@kit.UIDesignKit';
import {
  MotionMode,
  SpringFeel,
  isPurePositiveIntegerText
} from './MotionConfig';
import { motionStore } from './MotionStore';
import { AppTheme } from '../../theme/Theme';

/** 三曲线物理弹簧工厂：按用户选择的「弹簧手感」档位吐出一致的 ArkUI 弹簧曲线。 */
export class SpringCurveFactory {
  /** 高响应跟手曲线（拖拽跟随、轻快点击、胶囊切换）。 */
  responsive(feel: SpringFeel = motionStore.springFeel): ICurve {
    if (feel === SpringFeel.SNAPPY) {
      return curves.responsiveSpringMotion(0.20, 0.90);
    }
    return curves.responsiveSpringMotion(0.28, 0.86);
  }

  /** 常规界面过渡曲线（元素显隐、栏位滑动隐藏、面板展开）。 */
  standard(feel: SpringFeel = motionStore.springFeel): ICurve {
    if (feel === SpringFeel.SNAPPY) {
      return curves.springMotion(0.26, 0.92);
    }
    return curves.springMotion(0.36, 0.88);
  }

  /** 带初速度回弹曲线（悬浮刷新按钮甩手贴边、看图器下拉松手归位）。 */
  interpolating(velocity: number = 0, feel: SpringFeel = motionStore.springFeel): ICurve {
    if (feel === SpringFeel.SNAPPY) {
      return curves.interpolatingSpring(velocity, 1, 320, 28);
    }
    return curves.interpolatingSpring(velocity, 1, 260, 24);
  }
}

/** 全站唯一动效配置读取出口。 */
export class MotionConfig {
  readonly springCurve: SpringCurveFactory = new SpringCurveFactory();

  get motionMode(): MotionMode {
    return motionStore.effectiveMode();
  }

  get springFeel(): SpringFeel {
    return motionStore.springFeel;
  }

  get enableSharedTransition(): boolean {
    return motionStore.sharedTransitionEnabled();
  }

  get enableTouchGlow(): boolean {
    return motionStore.touchGlowEnabled();
  }

  get enableHaptics(): boolean {
    return motionStore.hapticsEnabled();
  }

  get isFull(): boolean {
    return this.motionMode === 'full';
  }

  get isSimple(): boolean {
    return this.motionMode === 'simple';
  }

  get isOff(): boolean {
    return this.motionMode === 'off';
  }

  /** 高响应跟手动画参数：完整模式使用物理弹簧（不写死 duration），简约模式使用短时缓出，关闭为 0。 */
  responsiveParam(simpleDuration: number = 130): AnimateParam {
    const mode: MotionMode = this.motionMode;
    if (mode === 'off') {
      return { duration: 0 };
    }
    if (mode === 'simple') {
      return { duration: simpleDuration, curve: Curve.EaseOut };
    }
    return { curve: this.springCurve.responsive() };
  }

  /** 常规界面过渡动画参数：完整模式使用 springMotion（不写死 duration）。 */
  standardParam(simpleDuration: number = 160): AnimateParam {
    const mode: MotionMode = this.motionMode;
    if (mode === 'off') {
      return { duration: 0 };
    }
    if (mode === 'simple') {
      return { duration: simpleDuration, curve: Curve.EaseOut };
    }
    return { curve: this.springCurve.standard() };
  }

  /** 带初速度回弹动画参数：完整模式使用 interpolatingSpring 接管初速度（不写死 duration）。 */
  interpolatingParam(velocity: number = 0, simpleDuration: number = 160): AnimateParam {
    const mode: MotionMode = this.motionMode;
    if (mode === 'off') {
      return { duration: 0 };
    }
    if (mode === 'simple') {
      return { duration: simpleDuration, curve: Curve.EaseOut };
    }
    return { curve: this.springCurve.interpolating(velocity) };
  }

  /** 非弹簧类淡入淡出 / 主题色柔和过渡参数。 */
  fadeParam(fullDuration: number = 180, simpleDuration: number = 110): AnimateParam {
    const mode: MotionMode = this.motionMode;
    if (mode === 'off') {
      return { duration: 0 };
    }
    return {
      duration: mode === 'simple' ? simpleDuration : fullDuration,
      curve: Curve.EaseOut
    };
  }

  /** 统一动画触发方法：关闭模式直接同步落终态，免除无意义的动画事务开销。 */
  animate(uiContext: UIContext, param: AnimateParam, action: () => void): void {
    if (this.isOff || param.duration === 0) {
      action();
      return;
    }
    uiContext.animateTo(param, action);
  }

  /** 非弹簧动画时长换算（如 createAnimator / 淡入淡出）。 */
  duration(fullMs: number, simpleMs?: number): number {
    const mode: MotionMode = this.motionMode;
    if (mode === 'off') { return 0; }
    if (mode === 'simple') { return simpleMs !== undefined ? simpleMs : Math.round(fullMs * 0.65); }
    return fullMs;
  }

  /** 原生 clickEffect 物理按压回弹：卡片用 LIGHT，胶囊/操作按钮用 MIDDLE。 */
  clickEffect(level: ClickEffectLevel): ClickEffect | null {
    const mode: MotionMode = this.motionMode;
    if (mode === 'off') {
      return null;
    }
    if (mode === 'simple') {
      return {
        level: ClickEffectLevel.LIGHT,
        scale: level === ClickEffectLevel.LIGHT ? 0.992 : 0.975
      };
    }
    return {
      level: level,
      scale: level === ClickEffectLevel.LIGHT ? 0.985 : 0.94
    };
  }

  /** 点赞/收藏数字机械翻牌过渡（API 20+ NumericTextTransition），仅对纯正整数文本生效。 */
  numericTransition(text?: string): ContentTransition | undefined {
    if (this.isOff) {
      return undefined;
    }
    if (text !== undefined && !isPurePositiveIntegerText(text)) {
      return undefined;
    }
    return new NumericTextTransition({
      flipDirection: FlipDirection.DOWN,
      enableBlur: false
    });
  }

  /** 点赞 / 收藏图标弹跳 SymbolEffect：完整模式下轻弹，简约/关闭保持静默。 */
  likeBounceEffect(): SymbolEffect {
    if (this.isFull) {
      return new BounceSymbolEffect(EffectScope.WHOLE, EffectDirection.UP);
    }
    return new SymbolEffect();
  }

  /** 设置项渐进披露转场：原地柔和展开/收拢，不写死弹簧 duration。 */
  disclosureTransition(): TransitionEffect {
    const mode: MotionMode = this.motionMode;
    if (mode === 'off') {
      return TransitionEffect.IDENTITY;
    }
    if (mode === 'simple') {
      return TransitionEffect.OPACITY.animation({ duration: 120, curve: Curve.EaseOut });
    }
    return TransitionEffect.OPACITY
      .combine(TransitionEffect.translate({ y: -6 }))
      .combine(TransitionEffect.scale({ x: 0.99, y: 0.99, centerX: '50%', centerY: '0%' }))
      .animation({ curve: this.springCurve.standard() });
  }

  /** 楼中楼展开/收起过渡效果。 */
  subReplyTransition(): TransitionEffect {
    const mode: MotionMode = this.motionMode;
    if (mode === 'off') {
      return TransitionEffect.IDENTITY;
    }
    if (mode === 'simple') {
      return TransitionEffect.OPACITY.animation({ duration: 120, curve: Curve.EaseOut });
    }
    return TransitionEffect.OPACITY
      .combine(TransitionEffect.translate({ y: -4 }))
      .combine(TransitionEffect.scale({ x: 0.99, y: 0.97, centerX: '50%', centerY: '0%' }))
      .animation({ curve: this.springCurve.standard() });
  }

  /** 看图器长图定位条显隐过渡效果。 */
  minimapTransition(): TransitionEffect {
    const mode: MotionMode = this.motionMode;
    if (mode === 'off') {
      return TransitionEffect.IDENTITY;
    }
    if (mode === 'simple') {
      return TransitionEffect.OPACITY.animation({ duration: 120, curve: Curve.EaseOut });
    }
    return TransitionEffect.OPACITY
      .combine(TransitionEffect.translate({ x: 10 }))
      .animation({ curve: this.springCurve.standard() });
  }

  /** Swiper 曲线：完整模式用物理弹簧，简约/关闭用平缓曲线。 */
  swiperCurve(): ICurve {
    return this.isFull ? this.springCurve.standard() : curves.initCurve(Curve.EaseOut);
  }

  /** 列表边缘回弹效果。 */
  edgeEffect(): EdgeEffect {
    return this.isFull ? EdgeEffect.Spring : EdgeEffect.None;
  }

  /** 弹出菜单/气泡过渡：关闭动效时显式 IDENTITY。 */
  popupTransition(): TransitionEffect | undefined {
    return this.isOff ? TransitionEffect.IDENTITY : undefined;
  }

  /** 全屏模态转场：完整走默认，简约走淡化，关闭无动画。 */
  contentCoverTransition(): ModalTransition {
    const mode: MotionMode = this.motionMode;
    if (mode === 'off') { return ModalTransition.NONE; }
    if (mode === 'simple') { return ModalTransition.ALPHA; }
    return ModalTransition.DEFAULT;
  }

  /** 条件化转场包装。 */
  transition(effect: TransitionEffect): TransitionEffect {
    return this.isOff ? TransitionEffect.IDENTITY : effect;
  }

  /** 共享元素转场配对 ID。 */
  geometryId(id: string): string {
    return this.enableSharedTransition ? id : '';
  }

  /** 滑块触控光效材质：由 enableTouchGlow 统一控制。 */
  sliderMaterial(media: boolean = false): uiMaterial.Material | undefined {
    if (!this.enableTouchGlow) {
      return uiMaterial.Material.empty;
    }
    return new uiMaterial.ImmersiveMaterial({
      materialColor: media ? undefined : AppTheme.MATERIAL_TINT,
      lightEffect: { color: media ? Color.White : AppTheme.TOUCH_LIGHT }
    });
  }

  /** 兼容态按压光晕：由 enableTouchGlow 统一控制。 */
  pressLight(pressed: boolean): VisualEffect {
    return new hdsEffect.HdsEffectBuilder().pressShadow(
      pressed && this.enableTouchGlow
        ? hdsEffect.PressShadowType.BLEND_WHITE
        : hdsEffect.PressShadowType.NONE
    ).buildEffect();
  }
}

export const motionConfig: MotionConfig = new MotionConfig();

// ── 精简兼容函数导出（均收敛到 motionConfig 唯一出口） ──

export function motionDuration(fullMs: number, simpleMs?: number): number {
  return motionConfig.duration(fullMs, simpleMs);
}

export function motionDisclosureTransition(): TransitionEffect {
  return motionConfig.disclosureTransition();
}

export function motionLikeBounceEffect(): SymbolEffect {
  return motionConfig.likeBounceEffect();
}

export function motionSwiperCurve(): ICurve {
  return motionConfig.swiperCurve();
}

export function motionEdgeEffect(): EdgeEffect {
  return motionConfig.edgeEffect();
}

export function popupMotion(): TransitionEffect | undefined {
  return motionConfig.popupTransition();
}

export function motionContentCover(): ModalTransition {
  return motionConfig.contentCoverTransition();
}

export function motionGeometryId(id: string): string {
  return motionConfig.geometryId(id);
}

export function sliderMaterial(media: boolean = false): uiMaterial.Material | undefined {
  return motionConfig.sliderMaterial(media);
}

export function pressLight(pressed: boolean): VisualEffect {
  return motionConfig.pressLight(pressed);
}
