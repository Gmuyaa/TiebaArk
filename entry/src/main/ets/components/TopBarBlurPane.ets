/** 设置 → 外观 → 沉浸材质 → 顶栏模糊：仅保留「淡雾 / 通透渐变 / 关闭」切换与强度调节，高度沿用全站体验逻辑。 */
import { common } from '@kit.AbilityKit';
import {
  ALL_TOP_BAR_BLUR_STYLES,
  TOP_BAR_BLUR_RADIUS_MAX,
  TOP_BAR_BLUR_RADIUS_MIN,
  TOP_BAR_BLUR_RADIUS_STEP,
  TOP_BAR_EXPERIENCE_FADE_VP,
  TopBarBlurConfig,
  TopBarBlurStyle,
  forumBaseBlurRadius,
  forumBlurStopsFor,
  isDefaultTopBarBlur,
  normalizeTopBarBlurStyle,
  topBarBlurStyleLabel,
  topBarBlurUsesBackdropBlur
} from '../model/TopBarBlur';
import { SettingsLayout } from '../common/appearance/SettingsLayout';
import { topBarBlurStore } from '../common/appearance/TopBarBlurStore';
import { sliderMaterial } from '../common/appearance/MotionPolicy';
import { AppTheme } from '../theme/Theme';
import { BottomScrimSurface } from './BottomFadeScrim';
import { TopBarFogScrim } from './TopBarBlurScrim';
import {
  SettingsActionRow,
  SettingsCard,
  SettingsSegmentRow,
  SettingsStatusKind,
  SettingsStatusLine
} from './SettingsComponents';

const PREVIEW_HEIGHT_VP: number = 156;
const PREVIEW_BAR_HEIGHT_VP: number = 46;

@ComponentV2
export struct TopBarBlurPane {
  private hostContext(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  private styleOptions(): string[] {
    return ALL_TOP_BAR_BLUR_STYLES.map((style: TopBarBlurStyle): string => topBarBlurStyleLabel(style));
  }

  private styleSelectedIndex(): number {
    const current: TopBarBlurStyle = normalizeTopBarBlurStyle(topBarBlurStore.style as number);
    const idx: number = ALL_TOP_BAR_BLUR_STYLES.indexOf(current);
    return idx >= 0 ? idx : 1;
  }

  private previewRadius(config: TopBarBlurConfig): number {
    if (!topBarBlurUsesBackdropBlur(config.style)) { return 0; }
    // 预览区高度远小于整屏，略微放大半径让 0~128 滑块变化在卡片内更直观可辨。
    return Math.round(forumBaseBlurRadius(config.style, config.radius) * 1.45 * 10) / 10;
  }

  private previewStops(): FractionStop[] {
    return forumBlurStopsFor(
      TopBarBlurStyle.IMMERSIVE_GRADIENT, TOP_BAR_EXPERIENCE_FADE_VP, 12, PREVIEW_BAR_HEIGHT_VP - 12, PREVIEW_HEIGHT_VP
    );
  }

  build() {
    Column() {
      this.PreviewCard()

      SettingsCard({
        marginTop: SettingsLayout.GROUP_GAP,
        content: (): void => {
          this.ControlRows();
        }
      })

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
        void topBarBlurStore.resetDefaults(this.hostContext());
      }
    }).id('settings-top-bar-blur-reset')
  }

  @Builder
  private PreviewContent() {
    Stack({ alignContent: Alignment.TopStart }) {
      Column({ space: 8 }) {
        // 高对比度彩色网格 + 骨架条：避免与模拟顶栏叠字，同时让淡雾与通透渐变差异一眼可辨。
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
        fractionStops: this.previewStops(),
        direction: GradientDirection.Bottom
      })

      TopBarFogScrim({
        visible: normalizeTopBarBlurStyle(topBarBlurStore.style as number) !== TopBarBlurStyle.OFF,
        coreHeight: PREVIEW_BAR_HEIGHT_VP,
        featherHeight: TOP_BAR_EXPERIENCE_FADE_VP,
        surfaceMode: BottomScrimSurface.DETAIL,
        hdsPaired: true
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
  private ControlRows() {
    SettingsSegmentRow({
      label: '样式',
      options: this.styleOptions(),
      selectedIndex: this.styleSelectedIndex(),
      showDivider: normalizeTopBarBlurStyle(topBarBlurStore.style as number) !== TopBarBlurStyle.OFF,
      onSelect: (index: number): void => {
        if (index >= 0 && index < ALL_TOP_BAR_BLUR_STYLES.length) {
          void topBarBlurStore.setStyle(ALL_TOP_BAR_BLUR_STYLES[index], this.hostContext());
        }
      }
    }).id('settings-top-bar-blur-style')

    if (normalizeTopBarBlurStyle(topBarBlurStore.style as number) !== TopBarBlurStyle.OFF) {
      Column({ space: 6 }) {
        Row() {
          Text('强度')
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
    }
  }
}
