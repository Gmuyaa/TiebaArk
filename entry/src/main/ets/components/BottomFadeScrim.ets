/** 底部柔和渐隐保护层：覆盖滚动列表底部，避免悬浮底栏/操作胶囊下方内容出现硬裁切。 */

import { themeModeStore } from '../common/appearance/ThemeModeStore';
import { visualThemeStore } from '../common/appearance/VisualThemeStore';

export enum BottomScrimSurface {
  PAGE = 0,
  DETAIL = 1,
  SHEET = 2
}

@ComponentV2
export struct BottomFadeScrim {
  @Param scrimHeight: number = 80;
  @Param scrimOpacity: number = 1;
  @Param surfaceMode: BottomScrimSurface = BottomScrimSurface.PAGE;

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
    return [
      [`#00${rgb}`, 0.0],
      [`#66${rgb}`, 0.38],
      [`#D9${rgb}`, 0.76],
      [`#FF${rgb}`, 1.0]
    ];
  }

  build() {
    Column()
      .width('100%')
      .height(this.scrimHeight)
      .linearGradient({
        direction: GradientDirection.Bottom,
        colors: this.gradientColors()
      })
      .opacity(this.scrimOpacity)
      .hitTestBehavior(HitTestMode.None)
      .accessibilityLevel('no')
  }
}
