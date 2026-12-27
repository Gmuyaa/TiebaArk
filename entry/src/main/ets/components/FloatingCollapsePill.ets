/**
 * X 风格沉浸玻璃悬浮「收起」胶囊。
 * 严格沿用全站 ArkUI 优先官方材质通道（`MaterialTabs` + `systemMaterial`），
 * 保留官方阴影不被裁切；隐藏时关闭触摸拦截，避免挡住底层列表滑动。
 */

import { MaterialTabs } from './MaterialTabs';
import { MaterialMotionLayer } from './MaterialMotionLayer';
import { MaterialSlot } from '../common/material/MaterialConfig';
import { materialManager } from '../common/material/MaterialManager';
import { AppTheme } from '../theme/Theme';
import { motionConfig, pressLight } from '../common/appearance/MotionPolicy';
import { haptics } from '../common/appearance/Haptics';

const PILL_WIDTH: number = 112;
const PILL_HEIGHT: number = 38;
const PILL_RADIUS: number = PILL_HEIGHT / 2;

@ComponentV2
export struct FloatingCollapsePill {
  @Param visible: boolean = false;
  @Param label: string = '收起内容';
  @Param accessibilityLabel: string = '收起当前长内容';
  @Param slot: MaterialSlot = MaterialSlot.BACK_BUTTON;
  @Event onCollapse: () => void = (): void => {};

  @Local private pressed: boolean = false;

  private triggerCollapse(): void {
    if (!this.visible) {
      return;
    }
    haptics.tapLight();
    this.onCollapse();
  }

  @Builder
  PillLabel() {
    Row({ space: 5 }) {
      SymbolGlyph($r('sys.symbol.chevron_up'))
        .fontSize(14)
        .maxFontScale(1)
        .fontWeight(FontWeight.Bold)
        .fontColor([AppTheme.TEXT_MAIN])

      Text(this.label)
        .fontSize(13.5)
        .maxFontScale(1)
        .fontWeight(FontWeight.Medium)
        .fontColor(AppTheme.TEXT_MAIN)
        .maxLines(1)
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .accessibilityGroup(true)
    .accessibilityText(this.accessibilityLabel)
  }

  @Builder
  MaterialContent() {
    if (materialManager.useArkUI) {
      Button({ type: ButtonType.Capsule }) {
        this.PillLabel()
      }
      .width(PILL_WIDTH)
      .height(PILL_HEIGHT)
      .margin(0)
      .padding(0)
      .backgroundColor(Color.Transparent)
      .systemMaterial(materialManager.officialOf(this.slot, true))
      .accessibilityLevel('no')
      .onClick((): void => {})
    } else {
      Button({ type: ButtonType.Normal, stateEffect: false }) {
        this.PillLabel()
      }
      .width('100%')
      .height('100%')
      .padding(0)
      .borderRadius(PILL_RADIUS)
      .backgroundColor(Color.Transparent)
      .visualEffect(pressLight(this.pressed))
      .hitTestBehavior(HitTestMode.None)
      .accessibilityText(this.accessibilityLabel)
      .onClick((): void => { this.triggerCollapse(); })
    }
  }

  build() {
    Stack() {
      MaterialTabs({
        slot: this.slot,
        barHeight: PILL_HEIGHT,
        barWidth: PILL_WIDTH,
        componentMaterial: true,
        applyShadow: true,
        barContent: (): void => { this.MaterialContent(); }
      })
        .borderRadius(PILL_RADIUS)
        .width(PILL_WIDTH)
        .height(PILL_HEIGHT)
        .clip(false)

      if (!materialManager.useArkUI) {
        MaterialMotionLayer({ radius: PILL_RADIUS, pressed: this.pressed })
          .width(PILL_WIDTH)
          .height(PILL_HEIGHT)
      }
    }
    .width(PILL_WIDTH)
    .height(PILL_HEIGHT)
    .borderRadius(PILL_RADIUS)
    .clip(false)
    .opacity(this.visible ? 1 : 0)
    .translate({ y: this.visible ? 0 : 12 })
    .scale({ x: this.visible ? 1 : 0.92, y: this.visible ? 1 : 0.92 })
    .animation(motionConfig.standardParam(220))
    .hitTestBehavior(this.visible ? HitTestMode.Default : HitTestMode.None)
    .accessibilityLevel(this.visible ? 'auto' : 'no-hide-descendants')
    .clickEffect(this.visible ? motionConfig.clickEffect(ClickEffectLevel.MIDDLE) : null)
    .onTouch((event: TouchEvent): void => {
      if (event.type === TouchType.Down && this.visible) {
        this.pressed = true;
      } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
        this.pressed = false;
      }
    })
    .parallelGesture(TapGesture().onAction((): void => { this.triggerCollapse(); }))
    .id('floating-collapse-pill')
  }
}
