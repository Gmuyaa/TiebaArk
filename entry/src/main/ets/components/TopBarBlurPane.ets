/** 设置 → 外观与显示 → 沉浸光感与模糊 → 顶栏模糊：实时预览与四项参数调节。 */
import { common } from '@kit.AbilityKit';
import {
  ALL_TOP_BAR_BLUR_SENSITIVITIES,
  ALL_TOP_BAR_BLUR_STYLES,
  ALL_TOP_BAR_BLUR_TRIGGERS,
  TOP_BAR_BLUR_FADE_MAX,
  TOP_BAR_BLUR_FADE_MIN,
  TOP_BAR_BLUR_FADE_STEP,
  TOP_BAR_BLUR_RADIUS_MAX,
  TOP_BAR_BLUR_RADIUS_MIN,
  TOP_BAR_BLUR_RADIUS_STEP,
  TopBarBlurConfig,
  TopBarBlurSensitivity,
  TopBarBlurStyle,
  TopBarBlurTrigger,
  forumBaseBlurRadius,
  forumBlurStopsFor,
  isDefaultTopBarBlur,
  topBarBlurBlockedByMotion,
  topBarBlurSensitivityLabel,
  topBarBlurStyleLabel,
  topBarBlurSupportsGradientParams,
  topBarBlurTriggerLabel
} from '../model/TopBarBlur';
import { buildOptions } from '../model/SettingsModel';
import { SettingsLayout } from '../common/appearance/SettingsLayout';
import { topBarBlurStore } from '../common/appearance/TopBarBlurStore';
import { MotionEffect } from '../common/appearance/MotionConfig';
import { sliderMaterial } from '../common/appearance/MotionPolicy';
import { motionStore } from '../common/appearance/MotionStore';
import { AppTheme } from '../theme/Theme';
import {
  SettingsActionRow,
  SettingsCard,
  SettingsOptionRow,
  SettingsStatusKind,
  SettingsStatusLine
} from './SettingsComponents';

const PREVIEW_HEIGHT_VP: number = 156;
const PREVIEW_BAR_HEIGHT_VP: number = 46;

@ComponentV2
export struct TopBarBlurPane {
  @Local popupKey: string = '';

  private hostContext(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  private togglePopup(key: string): void {
    this.popupKey = this.popupKey === key ? '' : key;
  }

  private previewRadius(config: TopBarBlurConfig): number {
    if (config.style === TopBarBlurStyle.OFF) { return 0; }
    // 预览区高度远小于整屏，略微放大半径让 0~128 滑块变化在卡片内更直观可辨。
    return Math.round(forumBaseBlurRadius(config.style, config.radius) * 1.45 * 10) / 10;
  }

  private previewStops(config: TopBarBlurConfig): FractionStop[] {
    return forumBlurStopsFor(config.style, config.fadeHeight, 12, PREVIEW_BAR_HEIGHT_VP - 12, PREVIEW_HEIGHT_VP);
  }

  build() {
    Column() {
      if (topBarBlurBlockedByMotion(topBarBlurStore.snapshot(), motionStore.isOn(MotionEffect.HDS_SCROLL_BLUR))) {
        SettingsStatusLine({
          kind: SettingsStatusKind.EMPTY,
          message: '滚动联动模糊已在「操作与动效」中关闭'
        })
      }

      this.PreviewCard()

      SettingsCard({
        marginTop: SettingsLayout.GROUP_GAP,
        content: (): void => {
          this.ModeRows();
        }
      })

      if (topBarBlurSupportsGradientParams(topBarBlurStore.style)) {
        SettingsCard({
          marginTop: SettingsLayout.GROUP_GAP,
          content: (): void => {
            this.SliderRows();
          }
        })
      }

      SettingsCard({
        marginTop: SettingsLayout.GROUP_GAP,
        content: (): void => {
          this.ResetRow();
        }
      })

      if (topBarBlurStore.loadError.length > 0) {
        SettingsStatusLine({
          kind: SettingsStatusKind.ERROR,
          message: topBarBlurStore.loadError,
          retryLabel: '重新读取',
          onRetry: (): void => { void topBarBlurStore.load(this.hostContext()); }
        })
      }
      if (topBarBlurStore.saveError.length > 0) {
        SettingsStatusLine({
          kind: SettingsStatusKind.ERROR,
          message: topBarBlurStore.saveError,
          retryLabel: '重试保存',
          onRetry: (): void => { void topBarBlurStore.retrySave(this.hostContext()); }
        })
      }
    }
    .width('100%')
  }

  @Builder
  private PreviewCard() {
    SettingsCard({
      content: (): void => {
        this.PreviewContent();
      }
    })
  }

  @Builder
  private ResetRow() {
    SettingsActionRow({
      label: '恢复默认',
      busy: isDefaultTopBarBlur(topBarBlurStore.snapshot()),
      onTap: (): void => {
        this.popupKey = '';
        void topBarBlurStore.resetDefaults(this.hostContext());
      }
    }).id('settings-top-bar-blur-reset')
  }

  @Builder
  private PreviewContent() {
    Stack({ alignContent: Alignment.TopStart }) {
      Column({ space: 8 }) {
        // 高对比度彩色网格 + 骨架条：避免与模拟顶栏叠字，同时让强度与渐隐拖尾一眼可辨。
        Row({ space: 8 }) {
          Row().layoutWeight(1).height(44).borderRadius(10).backgroundColor(AppTheme.ACCENT).opacity(0.62)
          Row().layoutWeight(1).height(44).borderRadius(10).backgroundColor(AppTheme.GOLD).opacity(0.68)
          Row().layoutWeight(1).height(44).borderRadius(10).backgroundColor(AppTheme.JADE).opacity(0.62)
        }.width('100%')

        Row({ space: 8 }) {
          Row().width(36).height(36).borderRadius(10).backgroundColor(AppTheme.EMPHASIS).opacity(0.55)
          Column({ space: 6 }) {
            Row().width('84%').height(11).borderRadius(5).backgroundColor(AppTheme.TEXT_MAIN).opacity(0.45)
            Row().width('58%').height(9).borderRadius(4).backgroundColor(AppTheme.ACCENT).opacity(0.42)
          }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        .padding({ left: 10, right: 10, top: 6, bottom: 6 })
        .borderRadius(10)
        .backgroundColor(AppTheme.SURFACE_MUTED)

        Row({ space: 10 }) {
          Row().width(28).height(28).borderRadius(14).backgroundColor(AppTheme.ACCENT).opacity(0.5)
          Column({ space: 5 }) {
            Row().width('74%').height(10).borderRadius(5).backgroundColor(AppTheme.TEXT_MAIN).opacity(0.32)
            Row().width('48%').height(8).borderRadius(4).backgroundColor(AppTheme.TEXT_SUB).opacity(0.28)
          }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        }.width('100%')
      }
      .width('100%')
      .height(PREVIEW_HEIGHT_VP)
      .padding({ left: 12, right: 12, top: 8, bottom: 10 })
      .backgroundColor(AppTheme.CARD)
      .linearGradientBlur(this.previewRadius(topBarBlurStore.snapshot()), {
        fractionStops: this.previewStops(topBarBlurStore.snapshot()),
        direction: GradientDirection.Bottom
      })

      Row({ space: 10 }) {
        Row() {
          SymbolGlyph($r('sys.symbol.chevron_left'))
            .fontSize(18).maxFontScale(1).fontColor([AppTheme.TEXT_MAIN])
        }
        .width(30).height(30).borderRadius(15)
        .backgroundColor(AppTheme.CARD).opacity(0.88)
        .justifyContent(FlexAlign.Center).alignItems(VerticalAlign.Center)

        Text('顶栏预览')
          .fontSize(16).fontWeight(FontWeight.Medium).fontColor(AppTheme.TEXT_MAIN)
          .layoutWeight(1).maxLines(1)
      }
      .width('100%')
      .height(PREVIEW_BAR_HEIGHT_VP)
      .padding({ left: 14, right: 14 })
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .height(PREVIEW_HEIGHT_VP)
    .clip(true)
  }

  @Builder
  private ModeRows() {
    SettingsOptionRow({
      label: '模糊样式',
      value: topBarBlurStyleLabel(topBarBlurStore.style),
      showDivider: topBarBlurStore.style !== TopBarBlurStyle.OFF,
      popupOpen: this.popupKey === 'blur_style',
      items: buildOptions(
        ALL_TOP_BAR_BLUR_STYLES.map((style: TopBarBlurStyle): string => topBarBlurStyleLabel(style)),
        ALL_TOP_BAR_BLUR_STYLES.indexOf(topBarBlurStore.style),
        'blur_style'
      ),
      onTap: (): void => { this.togglePopup('blur_style'); },
      onPick: (index: number): void => {
        this.popupKey = '';
        if (index >= 0 && index < ALL_TOP_BAR_BLUR_STYLES.length) {
          void topBarBlurStore.setStyle(ALL_TOP_BAR_BLUR_STYLES[index], this.hostContext());
        }
      },
      onPopupClosed: (): void => { if (this.popupKey === 'blur_style') { this.popupKey = ''; } }
    }).id('settings-top-bar-blur-style')

    if (topBarBlurStore.style !== TopBarBlurStyle.OFF) {
      SettingsOptionRow({
        label: '触发方式',
        value: topBarBlurTriggerLabel(topBarBlurStore.trigger),
        showDivider: true,
        popupOpen: this.popupKey === 'blur_trigger',
        items: buildOptions(
          ALL_TOP_BAR_BLUR_TRIGGERS.map((trigger: TopBarBlurTrigger): string => topBarBlurTriggerLabel(trigger)),
          ALL_TOP_BAR_BLUR_TRIGGERS.indexOf(topBarBlurStore.trigger),
          'blur_trigger'
        ),
        onTap: (): void => { this.togglePopup('blur_trigger'); },
        onPick: (index: number): void => {
          this.popupKey = '';
          if (index >= 0 && index < ALL_TOP_BAR_BLUR_TRIGGERS.length) {
            void topBarBlurStore.setTrigger(ALL_TOP_BAR_BLUR_TRIGGERS[index], this.hostContext());
          }
        },
        onPopupClosed: (): void => { if (this.popupKey === 'blur_trigger') { this.popupKey = ''; } }
      }).id('settings-top-bar-blur-trigger')

      SettingsOptionRow({
        label: '触发灵敏度',
        value: topBarBlurSensitivityLabel(topBarBlurStore.sensitivity),
        interactionEnabled: topBarBlurStore.trigger === TopBarBlurTrigger.ON_SCROLL,
        showDivider: false,
        popupOpen: this.popupKey === 'blur_sensitivity',
        items: buildOptions(
          ALL_TOP_BAR_BLUR_SENSITIVITIES.map((s: TopBarBlurSensitivity): string => topBarBlurSensitivityLabel(s)),
          ALL_TOP_BAR_BLUR_SENSITIVITIES.indexOf(topBarBlurStore.sensitivity),
          'blur_sensitivity'
        ),
        onTap: (): void => { this.togglePopup('blur_sensitivity'); },
        onPick: (index: number): void => {
          this.popupKey = '';
          if (index >= 0 && index < ALL_TOP_BAR_BLUR_SENSITIVITIES.length) {
            void topBarBlurStore.setSensitivity(ALL_TOP_BAR_BLUR_SENSITIVITIES[index], this.hostContext());
          }
        },
        onPopupClosed: (): void => { if (this.popupKey === 'blur_sensitivity') { this.popupKey = ''; } }
      }).id('settings-top-bar-blur-sensitivity')
    }
  }

  @Builder
  private SliderRows() {
    Column() {
      Column({ space: 6 }) {
        Row() {
          Text('模糊强度')
            .fontSize(SettingsLayout.LABEL_SIZE)
            .fontColor(AppTheme.TEXT_MAIN)
            .layoutWeight(1)
          Text(`${topBarBlurStore.radius}`)
            .fontSize(SettingsLayout.VALUE_SIZE)
            .fontColor(AppTheme.VALUE_TEXT)
        }.width('100%')

        Slider({
          value: topBarBlurStore.radius,
          min: TOP_BAR_BLUR_RADIUS_MIN,
          max: TOP_BAR_BLUR_RADIUS_MAX,
          step: TOP_BAR_BLUR_RADIUS_STEP,
          style: SliderStyle.InSet
        })
          .systemMaterial(sliderMaterial())
          .width('100%')
          .selectedColor(AppTheme.ACCENT)
          .id('settings-top-bar-blur-radius')
          .onChange((value: number, mode: SliderChangeMode): void => {
            const commit: boolean = mode === SliderChangeMode.End || mode === SliderChangeMode.Click;
            void topBarBlurStore.setRadius(value, this.hostContext(), commit);
          })
      }
      .width('100%')
      .padding({
        left: SettingsLayout.ROW_PAD_L,
        right: SettingsLayout.ROW_PAD_R,
        top: SettingsLayout.ROW_PAD_V,
        bottom: 6
      })

      Divider()
        .color(AppTheme.DIVIDER)
        .strokeWidth(0.5)
        .margin({ left: SettingsLayout.ROW_PAD_L })

      Column({ space: 6 }) {
        Row() {
          Text('渐隐过渡长度')
            .fontSize(SettingsLayout.LABEL_SIZE)
            .fontColor(AppTheme.TEXT_MAIN)
            .layoutWeight(1)
          Text(`${topBarBlurStore.fadeHeight} vp`)
            .fontSize(SettingsLayout.VALUE_SIZE)
            .fontColor(AppTheme.VALUE_TEXT)
        }.width('100%')

        Slider({
          value: topBarBlurStore.fadeHeight,
          min: TOP_BAR_BLUR_FADE_MIN,
          max: TOP_BAR_BLUR_FADE_MAX,
          step: TOP_BAR_BLUR_FADE_STEP,
          style: SliderStyle.InSet
        })
          .systemMaterial(sliderMaterial())
          .width('100%')
          .selectedColor(AppTheme.ACCENT)
          .id('settings-top-bar-blur-fade')
          .onChange((value: number, mode: SliderChangeMode): void => {
            const commit: boolean = mode === SliderChangeMode.End || mode === SliderChangeMode.Click;
            void topBarBlurStore.setFadeHeight(value, this.hostContext(), commit);
          })
      }
      .width('100%')
      .padding({
        left: SettingsLayout.ROW_PAD_L,
        right: SettingsLayout.ROW_PAD_R,
        top: SettingsLayout.ROW_PAD_V,
        bottom: 6
      })
    }.width('100%')
  }
}
