/** 底部悬浮分段材质胶囊：统一官方沉浸材质承载、HDS 降级半透明底与平滑滑动选中块。 */

import { CardSurfaceStyle } from '../common/appearance/CardSurfaceStyle';
import { themeModeStore } from '../common/appearance/ThemeModeStore';
import { visualThemeStore } from '../common/appearance/VisualThemeStore';
import { MaterialSlot } from '../common/material/MaterialConfig';
import { materialManager } from '../common/material/MaterialManager';
import { AppTheme } from '../theme/Theme';
import { MaterialMotionLayer } from './MaterialMotionLayer';
import { MaterialTabs } from './MaterialTabs';

@ComponentV2
export struct FloatingSegmentCapsule {
  @Param labels: string[] = [];
  @Param activeIndex: number = 0;
  @Param progress: number = 0;
  @Param badges: number[] = [];
  @Param capsuleWidth: number = 228;
  @Param capsuleHeight: number = 46;
  @Param capsuleInset: number = 4;
  @Param bottomMargin: number = 34;
  @Param controlId: string = '';
  @Event onSelect: (index: number) => void = (_index: number): void => {};

  @Local private pressed: boolean = false;

  private innerWidth(): number {
    return Math.max(0, this.capsuleWidth - this.capsuleInset * 2);
  }

  private innerHeight(): number {
    return Math.max(0, this.capsuleHeight - this.capsuleInset * 2);
  }

  private itemWidth(): number {
    return this.labels.length > 0 ? this.innerWidth() / this.labels.length : 0;
  }

  private badgeAt(index: number): number {
    return index >= 0 && index < this.badges.length ? this.badges[index] : 0;
  }

  private badgeText(count: number): string {
    return count > 99 ? '99+' : `${count}`;
  }

  @Builder
  private CapsuleInnerContent() {
    Stack({ alignContent: Alignment.Start }) {
      Row()
        .width(this.itemWidth())
        .height(this.innerHeight())
        .borderRadius(this.innerHeight() / 2)
        .backgroundColor(CardSurfaceStyle.floatingCapsuleThumb())
        .translate({ x: this.progress * this.itemWidth() })

      Row() {
        ForEach(this.labels, (label: string, index: number) => {
          Row({ space: 4 }) {
            Text(label)
              .fontSize(14)
              .fontWeight(this.activeIndex === index ? FontWeight.Bold : FontWeight.Medium)
              .fontColor(this.activeIndex === index ? AppTheme.ACCENT : AppTheme.TEXT_MAIN)
              .maxLines(1)

            if (this.badgeAt(index) > 0) {
              Text(this.badgeText(this.badgeAt(index)))
                .fontSize(10)
                .maxFontScale(1)
                .fontWeight(FontWeight.Medium)
                .fontColor(AppTheme.NOTIFY_BADGE_TEXT)
                .fontFeature('"tnum" 1')
                .backgroundColor(AppTheme.NOTIFY_BADGE_BACKGROUND)
                .borderRadius(7.5)
                .padding({ left: 4, right: 4 })
                .height(15)
                .constraintSize({ minWidth: 15 })
                .textAlign(TextAlign.Center)
            }
          }
          .width(this.itemWidth())
          .height(this.innerHeight())
          .justifyContent(FlexAlign.Center)
          .alignItems(VerticalAlign.Center)
          .borderRadius(this.innerHeight() / 2)
          .accessibilityGroup(true)
          .accessibilityText(this.badgeAt(index) > 0 ? `${label}，${this.badgeAt(index)} 条未读` : label)
          .accessibilitySelected(this.activeIndex === index)
          .onClick((): void => {
            this.onSelect(index);
          })
        }, (label: string, index: number): string =>
          `${index}:${label}:${this.badgeAt(index)}:${visualThemeStore.theme}:${themeModeStore.isDark ? 1 : 0}`)
      }
      .width(this.innerWidth())
      .height(this.innerHeight())
    }
    .width(this.capsuleWidth)
    .height(this.capsuleHeight)
    .padding(this.capsuleInset)
    .borderRadius(this.capsuleHeight / 2)
    .id(this.controlId)
  }

  @Builder
  private CapsuleMaterialBar() {
    if (materialManager.useArkUI) {
      Row() {
        this.CapsuleInnerContent()
      }
      .width(this.capsuleWidth)
      .height(this.capsuleHeight)
      .borderRadius(this.capsuleHeight / 2)
      .backgroundColor(Color.Transparent)
      .systemMaterial(materialManager.officialOf(MaterialSlot.BOTTOM_BAR, true, false))
    } else {
      Row() {
        this.CapsuleInnerContent()
      }
      .width(this.capsuleWidth)
      .height(this.capsuleHeight)
      .borderRadius(this.capsuleHeight / 2)
      .backgroundColor(CardSurfaceStyle.floatingCapsuleBg())
      .backgroundBlurStyle(BlurStyle.COMPONENT_REGULAR)
      .border({ width: 0.75, color: CardSurfaceStyle.floatingCapsuleBorder() })
    }
  }

  build() {
    Stack() {
      MaterialTabs({
        slot: MaterialSlot.BOTTOM_BAR,
        barHeight: this.capsuleHeight,
        barWidth: this.capsuleWidth,
        componentMaterial: true,
        applyShadow: true,
        barContent: (): void => {
          this.CapsuleMaterialBar();
        }
      })
        .width(this.capsuleWidth)
        .height(this.capsuleHeight)
        .borderRadius(this.capsuleHeight / 2)

      if (!materialManager.useArkUI) {
        MaterialMotionLayer({
          radius: this.capsuleHeight / 2,
          pressed: this.pressed
        })
          .width(this.capsuleWidth)
          .height(this.capsuleHeight)
      }
    }
    .width(this.capsuleWidth)
    .height(this.capsuleHeight)
    .borderRadius(this.capsuleHeight / 2)
    .margin({ bottom: this.bottomMargin })
    .onTouch((event: TouchEvent): void => {
      if (event.type === TouchType.Down) {
        this.pressed = true;
      } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
        this.pressed = false;
      }
    })
  }
}
