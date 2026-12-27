/** 通用双模式（卡片精修 / 通栏高密度列表）条目容器，统一外框、分割线与按住保持的按压反馈。 */

import { feedCardStyleStore } from '../common/appearance/FeedCardStyleStore';
import { motionConfig } from '../common/appearance/MotionPolicy';
import { themeModeStore } from '../common/appearance/ThemeModeStore';
import { ThreadCardLayout } from '../common/appearance/ThreadCardLayout';
import { CardSurfaceStyle } from '../common/appearance/CardSurfaceStyle';
import { visualThemeStore } from '../common/appearance/VisualThemeStore';
import { AppTheme } from '../theme/Theme';

@ComponentV2
export struct FeedListCardShell {
  @BuilderParam content: () => void = this.emptyContent;
  @Param showDividerInFullBleed: boolean = true;
  @Param clickable: boolean = true;
  @Event onTap: () => void = (): void => {};

  @Builder
  emptyContent() {}

  private isFullBleed(): boolean {
    return visualThemeStore.isPaper || feedCardStyleStore.isFullBleed;
  }

  private surfaceBg(): ResourceColor {
    return this.isFullBleed() ? AppTheme.BG : AppTheme.CARD;
  }

  build() {
    Column() {
      Column() {
        this.content()
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding({
        left: this.isFullBleed() ? ThreadCardLayout.FULL_BLEED_SIDE_PADDING : ThreadCardLayout.SIDE_PADDING,
        right: this.isFullBleed() ? ThreadCardLayout.FULL_BLEED_SIDE_PADDING : ThreadCardLayout.SIDE_PADDING,
        top: this.isFullBleed() ? ThreadCardLayout.FULL_BLEED_TOP_PADDING : ThreadCardLayout.TOP_PADDING,
        bottom: this.isFullBleed() ? ThreadCardLayout.FULL_BLEED_BOTTOM_PADDING : ThreadCardLayout.BOTTOM_PADDING
      })

      if (this.showDividerInFullBleed && this.isFullBleed() && !visualThemeStore.isPaper) {
        Divider()
          .strokeWidth(0.5)
          .color(themeModeStore.isDark ? '#18FFFFFF' : '#14000000')
          .margin({
            left: ThreadCardLayout.FULL_BLEED_SIDE_PADDING,
            right: ThreadCardLayout.FULL_BLEED_SIDE_PADDING
          })
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .borderRadius(this.isFullBleed() ? 0 : ThreadCardLayout.RADIUS)
    .backgroundColor(this.surfaceBg())
    .shadow(CardSurfaceStyle.cardShadow(!this.isFullBleed()))
    .clickEffect(this.clickable && !this.isFullBleed() ? motionConfig.clickEffect(ClickEffectLevel.LIGHT) : null)
    .onClick((): void => {
      if (this.clickable) { this.onTap(); }
    })
  }
}
