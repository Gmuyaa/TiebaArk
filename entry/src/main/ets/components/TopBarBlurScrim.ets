/**
 * 顶部模糊雾面渐变罩：与内容层 .linearGradientBlur() 配对使用，补齐与进吧页 HDS 顶栏一致的柔雾底罩，
 * 确保状态栏时间/信号/电量文字在任意浅深色图文滚动经过时都清晰可读。
 */
import { TopBarBlurStyle } from '../model/TopBarBlur';
import { topBarBlurStore } from '../common/appearance/TopBarBlurStore';
import { ForumLinearBlurParams, emptyLinearBlurParams } from '../common/appearance/TopBarBlurStyleBuilder';
import { themeModeStore } from '../common/appearance/ThemeModeStore';
import { visualThemeStore } from '../common/appearance/VisualThemeStore';
import { BottomScrimSurface } from './BottomFadeScrim';

@ComponentV2
export struct TopBarBlurScrim {
  @Param blurParams: ForumLinearBlurParams = emptyLinearBlurParams();
  @Param surfaceMode: BottomScrimSurface = BottomScrimSurface.PAGE;
  @Param alphaScale: number = 1;

  private surfaceRgb(): string {
    const isDark: boolean = themeModeStore.isDark;
    if (visualThemeStore.isPaper) {
      if (this.surfaceMode === BottomScrimSurface.PAGE) {
        return isDark ? '202522' : 'F3EEE4';
      }
      return isDark ? '2B302C' : 'FBF9F4';
    }
    if (isDark) {
      return this.surfaceMode === BottomScrimSurface.SHEET ? '1C1C1E' : '000000';
    }
    return this.surfaceMode === BottomScrimSurface.PAGE ? 'F2F2F7' : 'FFFFFF';
  }

  private gradientColors(): Array<[ResourceColor, number]> {
    const rgb: string = this.surfaceRgb();
    const isDark: boolean = themeModeStore.isDark;
    const style: TopBarBlurStyle = topBarBlurStore.style;
    const core: number = Math.max(0.2, Math.min(0.94, this.blurParams.scrimCoreRatio));
    const mid: number = Math.max(0.08, Math.min(core - 0.05, core * 0.65));

    if (style === TopBarBlurStyle.UNIFORM) {
      const solidAlpha: string = isDark ? '99' : 'A6';
      return [
        [`#${solidAlpha}${rgb}`, 0.0],
        [`#${solidAlpha}${rgb}`, core],
        [`#00${rgb}`, 1.0]
      ];
    }

    if (style === TopBarBlurStyle.GRADIENT) {
      return [
        [`#${isDark ? 'B3' : 'BD'}${rgb}`, 0.0],
        [`#${isDark ? '94' : '9E'}${rgb}`, mid],
        [`#${isDark ? '6E' : '7A'}${rgb}`, core],
        [`#00${rgb}`, 1.0]
      ];
    }

    // IMMERSIVE_GRADIENT（通透渐变，默认）
    return [
      [`#${isDark ? 'A6' : 'B3'}${rgb}`, 0.0],
      [`#${isDark ? '80' : '8C'}${rgb}`, mid],
      [`#${isDark ? '4D' : '59'}${rgb}`, core],
      [`#00${rgb}`, 1.0]
    ];
  }

  private effectiveOpacity(): number {
    return Math.max(0, Math.min(1, this.blurParams.scrimOpacity * this.alphaScale));
  }

  build() {
    if (this.blurParams.scrimHeight > 0 && this.effectiveOpacity() > 0.001) {
      Column()
        .width('100%')
        .height(this.blurParams.scrimHeight)
        .linearGradient({
          direction: GradientDirection.Bottom,
          colors: this.gradientColors()
        })
        .opacity(this.effectiveOpacity())
        .hitTestBehavior(HitTestMode.None)
        .accessibilityLevel('no')
    }
  }
}
