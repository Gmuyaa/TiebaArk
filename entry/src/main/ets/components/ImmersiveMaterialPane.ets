/** 设置 → 外观 → 沉浸材质：顶部实时材质与顶栏预览、材质等级/五档厚度及顶栏模糊（淡雾 / 通透渐变 / 关闭 + 强度）。 */
import { common } from '@kit.AbilityKit';
import { HdsTabs } from '@kit.UIDesignKit';
import { SettingsLayout } from '../common/appearance/SettingsLayout';
import { topBarBlurStore } from '../common/appearance/TopBarBlurStore';
import { sliderMaterial } from '../common/appearance/MotionPolicy';
import {
  MaterialMode,
  MaterialSlot,
  THICKNESS_MODES,
  modeLabel,
  thicknessOptionIndex
} from '../common/material/MaterialConfig';
import { materialAdapter } from '../common/material/MaterialAdapter';
import { materialManager } from '../common/material/MaterialManager';
import {
  ALL_HDS_LEVELS,
  HdsMaterialLevelPref,
  hdsLevelLabel
} from '../common/material/MaterialStrength';
import {
  ALL_TOP_BAR_BLUR_STYLES,
  TOP_BAR_BLUR_RADIUS_MAX,
  TOP_BAR_BLUR_RADIUS_MIN,
  TOP_BAR_BLUR_RADIUS_STEP,
  TOP_BAR_EXPERIENCE_FADE_VP,
  TopBarBlurStyle,
  forumBaseBlurRadius,
  normalizeTopBarBlurStyle,
  topBarBlurStyleLabel,
  topBarBlurUsesBackdropBlur
} from '../model/TopBarBlur';
import { linearBlurOptionsArg, linearBlurRadiusArg } from '../common/appearance/TopBarBlurStyleBuilder';
import { AppTheme } from '../theme/Theme';
import { BottomScrimSurface } from './BottomFadeScrim';
import { MaterialTabs } from './MaterialTabs';
import { TopBarFogScrim } from './TopBarBlurScrim';
import {
  SettingsCard,
  SettingsFooter,
  SettingsSegmentRow,
  SettingsStatusKind,
  SettingsStatusLine
} from './SettingsComponents';

const STAGE_HEIGHT_VP: number = 220;
const MOCK_STATUS_H: number = 22;
const MOCK_TITLE_H: number = 34;
const MOCK_TOP_CORE_H: number = MOCK_STATUS_H + MOCK_TITLE_H;
const PREVIEW_BAR_H: number = 46;
const DUAL_PILL_W: number = 144;
const SINGLE_PILL_W: number = 220;

@ComponentV2
export struct ImmersiveMaterialPane {
  private hostContext(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  private levelOptions(): string[] {
    return ALL_HDS_LEVELS.map((level: HdsMaterialLevelPref): string => hdsLevelLabel(level));
  }

  private levelSelectedIndex(): number {
    const idx: number = ALL_HDS_LEVELS.indexOf(materialManager.hdsLevel);
    return idx >= 0 ? idx : 0;
  }

  private thicknessOptions(): string[] {
    return THICKNESS_MODES.map((mode: MaterialMode): string => modeLabel(mode));
  }

  private blurStyleOptions(): string[] {
    return ALL_TOP_BAR_BLUR_STYLES.map((style: TopBarBlurStyle): string => topBarBlurStyleLabel(style));
  }

  private blurStyleSelectedIndex(): number {
    const current: TopBarBlurStyle = normalizeTopBarBlurStyle(topBarBlurStore.style as number);
    const idx: number = ALL_TOP_BAR_BLUR_STYLES.indexOf(current);
    return idx >= 0 ? idx : 1;
  }

  private previewBlurRadius(): number {
    const config = topBarBlurStore.snapshot();
    if (!topBarBlurUsesBackdropBlur(config.style)) { return 0; }
    // 迷你舞台视口较小，按 1.6x 映射让 0~128 强度变化在顶部图文上清晰可辨。
    return Math.round(forumBaseBlurRadius(config.style, config.radius) * 1.6 * 10) / 10;
  }

  private previewBlurStops(): FractionStop[] {
    const statusPos: number = MOCK_STATUS_H / STAGE_HEIGHT_VP;
    const titlePos: number = MOCK_TOP_CORE_H / STAGE_HEIGHT_VP;
    const fadeEnd: number = (MOCK_TOP_CORE_H + TOP_BAR_EXPERIENCE_FADE_VP) / STAGE_HEIGHT_VP;
    return [[1, 0], [0.88, statusPos], [0.54, titlePos], [0, fadeEnd], [0, 1]];
  }

  private topBarPreviewTag(): string {
    const style: TopBarBlurStyle = normalizeTopBarBlurStyle(topBarBlurStore.style as number);
    if (style === TopBarBlurStyle.OFF) { return topBarBlurStyleLabel(style); }
    return `${topBarBlurStyleLabel(style)} · ${topBarBlurStore.radius}`;
  }

  build() {
    Column() {
      this.PreviewStageCard()

      SettingsCard({
        marginTop: SettingsLayout.GROUP_GAP,
        content: (): void => {
          this.MaterialControlRows();
        }
      })

      SettingsFooter({
        text: '材质等级平衡光感精细度与流畅度；材质厚度控制玻璃通透程度。'
      })

      SettingsCard({
        marginTop: 4,
        content: (): void => {
          this.TopBarBlurControlRows();
        }
      })

      if (materialManager.saveError.length > 0) {
        SettingsStatusLine({
          kind: SettingsStatusKind.ERROR,
          message: materialManager.saveError,
          retryLabel: '重试保存',
          onRetry: (): void => { void materialManager.retrySave(this.hostContext()); }
        })
      }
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
  private PreviewStageCard() {
    SettingsCard({
      content: (): void => {
        this.PreviewStageContent();
      }
    })
  }

  @Builder
  private PreviewHdsBarContent() {
    Row({ space: 6 }) {
      SymbolGlyph($r('sys.symbol.wand_and_stars_fill'))
        .fontSize(15)
        .maxFontScale(1)
        .fontColor([materialAdapter.ambientLightEnabled() ? AppTheme.ACCENT : AppTheme.TEXT_SUB])
      Column({ space: 1 }) {
        Text('材质等级')
          .fontSize(11)
          .fontColor(AppTheme.TEXT_SUB)
          .maxLines(1)
        Text(hdsLevelLabel(materialManager.hdsLevel))
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor(AppTheme.TEXT_MAIN)
          .maxLines(1)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
    }
    .width('100%')
    .height('100%')
    .padding({ left: 14, right: 12 })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  private PreviewThicknessBarContent() {
    Row({ space: 6 }) {
      SymbolGlyph($r('sys.symbol.circle_grid_2x2'))
        .fontSize(15)
        .maxFontScale(1)
        .fontColor([AppTheme.ACCENT])
      Column({ space: 1 }) {
        Text('材质厚度')
          .fontSize(11)
          .fontColor(AppTheme.TEXT_SUB)
          .maxLines(1)
        Text(modeLabel(materialManager.mode))
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor(AppTheme.TEXT_MAIN)
          .maxLines(1)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
    }
    .width('100%')
    .height('100%')
    .padding({ left: 14, right: 12 })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  private PreviewHdsMaterialPill(widthVp: number) {
    // 随 hdsLevel 切换重建 HdsTabs 样本，确保真机原生 HDS 材质等级即时刷新。
    ForEach([materialManager.hdsLevel], (_level: HdsMaterialLevelPref) => {
      HdsTabs({ barPosition: BarPosition.End }) {
        TabContent() {}.tabBar(this.PreviewHdsBarContent)
      }
      .vertical(false)
      .barMode(BarMode.Fixed)
      .scrollable(false)
      .animationDuration(0)
      .barHeight(PREVIEW_BAR_H)
      .barOverlap(true)
      .barBackgroundColor(Color.Transparent)
      .barBackgroundBlurStyle(BlurStyle.NONE)
      .barFloatingStyle({
        barWidth: { smallWidth: widthVp, mediumWidth: widthVp, largeWidth: widthVp },
        barSideMargin: 0,
        barBottomMargin: 0,
        gradientMask: { maskColor: Color.Transparent, maskHeight: 0 },
        barOpacity: 1,
        thermoCtrl: false,
        systemMaterialEffect: materialManager.hdsEffectOf(MaterialSlot.BOTTOM_BAR)
      })
      .width(widthVp)
      .height(PREVIEW_BAR_H)
      .borderRadius(PREVIEW_BAR_H / 2)
      .clip(false)
    }, (level: HdsMaterialLevelPref) => `hds-level-preview-${level}`)
  }

  @Builder
  private PreviewStageContent() {
    Stack({ alignContent: Alignment.TopStart }) {
      // 底层模拟滚动中的高对比信息流：顶部卡片直接穿过状态栏与标题区，底部高饱和色带托住悬浮玻璃胶囊。
      Column({ space: 10 }) {
        Column({ space: 8 }) {
          Row({ space: 6 }) {
            Row() {
              Text('置顶')
                .fontSize(10)
                .fontWeight(FontWeight.Bold)
                .fontColor(Color.White)
            }
            .height(22)
            .padding({ left: 8, right: 8 })
            .borderRadius(6)
            .backgroundColor('#E5484D')
            .justifyContent(FlexAlign.Center)
            .alignItems(VerticalAlign.Center)

            Row().layoutWeight(1).height(22).borderRadius(6).backgroundColor('#2563EB')
            Row().layoutWeight(1).height(22).borderRadius(6).backgroundColor('#16A34A')
            Row().width(42).height(22).borderRadius(6).backgroundColor('#D97706')
          }
          .width('100%')

          Text('高对比图文划过顶栏时的清晰度对比')
            .fontSize(14)
            .fontWeight(FontWeight.Bold)
            .fontColor(AppTheme.TEXT_MAIN)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')

          Row({ space: 8 }) {
            Row().width(18).height(18).borderRadius(9).backgroundColor('#0EA5E9')
            Text('贴吧热议 · 1.2万回复 · 刚刚')
              .fontSize(11.5)
              .fontColor(AppTheme.TEXT_SUB)
              .maxLines(1)
              .layoutWeight(1)
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)
        }
        .width('100%')
        .padding({ left: 12, right: 12, top: 8, bottom: 10 })
        .borderRadius(12)
        .backgroundColor(AppTheme.CARD)

        Column({ space: 8 }) {
          Row({ space: 8 }) {
            Column()
              .layoutWeight(1)
              .height(68)
              .borderRadius(10)
              .linearGradient({
                angle: 135,
                colors: [['#2563EB', 0.0], ['#7C3AED', 0.55], ['#EC4899', 1.0]]
              })
            Column()
              .layoutWeight(1)
              .height(68)
              .borderRadius(10)
              .linearGradient({
                angle: 135,
                colors: [['#059669', 0.0], ['#10B981', 0.5], ['#F59E0B', 1.0]]
              })
            Column()
              .width(56)
              .height(68)
              .borderRadius(10)
              .linearGradient({
                angle: 160,
                colors: [['#EF4444', 0.0], ['#F97316', 1.0]]
              })
          }
          .width('100%')

          Row({ space: 8 }) {
            Row().width('48%').height(10).borderRadius(5).backgroundColor(AppTheme.TEXT_MAIN).opacity(0.42)
            Row().layoutWeight(1).height(10).borderRadius(5).backgroundColor('#2563EB').opacity(0.45)
          }
          .width('100%')
        }
        .width('100%')
        .padding({ left: 12, right: 12, top: 10, bottom: 10 })
        .borderRadius(12)
        .backgroundColor(AppTheme.CARD)
      }
      .width('100%')
      .height(STAGE_HEIGHT_VP)
      .padding({ left: 12, right: 12, top: 6, bottom: 8 })
      .backgroundColor(AppTheme.BG)
      .linearGradientBlur(
        linearBlurRadiusArg(this.previewBlurRadius()),
        linearBlurOptionsArg(this.previewBlurRadius(), this.previewBlurStops())
      )

      // 顶部柔雾层：严格复用线上 TopBarFogScrim 与体验羽化高度
      TopBarFogScrim({
        visible: normalizeTopBarBlurStyle(topBarBlurStore.style as number) !== TopBarBlurStyle.OFF,
        coreHeight: MOCK_TOP_CORE_H,
        featherHeight: TOP_BAR_EXPERIENCE_FADE_VP,
        surfaceMode: BottomScrimSurface.PAGE,
        hdsPaired: true
      })
        .position({ x: 0, y: 0 })

      // 模拟状态栏 + 顶栏标题：直观看清淡雾 / 通透渐变 / 关闭对顶栏可读性的提升
      Column() {
        Row() {
          Text('9:41')
            .fontSize(11)
            .fontWeight(FontWeight.Bold)
            .fontColor(AppTheme.TEXT_MAIN)
            .fontFeature('"tnum" 1')
          Blank()
          Row({ space: 5 }) {
            SymbolGlyph($r('sys.symbol.wifi'))
              .fontSize(11)
              .maxFontScale(1)
              .fontColor([AppTheme.TEXT_MAIN])
            SymbolGlyph($r('sys.symbol.battery_75percent'))
              .fontSize(12)
              .maxFontScale(1)
              .fontColor([AppTheme.TEXT_MAIN])
          }
          .alignItems(VerticalAlign.Center)
        }
        .width('100%')
        .height(MOCK_STATUS_H)
        .padding({ left: 16, right: 16 })
        .alignItems(VerticalAlign.Center)

        Row({ space: 8 }) {
          Text('推荐')
            .fontSize(19)
            .fontWeight(FontWeight.Bold)
            .fontColor(AppTheme.TEXT_MAIN)
          Text('热榜')
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(AppTheme.TEXT_SUB)
          Blank()
          Text(this.topBarPreviewTag())
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor(AppTheme.TEXT_SUB)
            .padding({ left: 8, right: 8, top: 3, bottom: 3 })
            .borderRadius(10)
            .backgroundColor(AppTheme.CARD)
            .opacity(0.86)
        }
        .width('100%')
        .height(MOCK_TITLE_H)
        .padding({ left: 16, right: 14 })
        .alignItems(VerticalAlign.Center)
      }
      .width('100%')
      .hitTestBehavior(HitTestMode.None)

      // 底部并排呈现真实 HDS 材质胶囊（响应材质等级）与组件级材质胶囊（响应材质厚度）
      Row({ space: 10 }) {
        this.PreviewHdsMaterialPill(materialAdapter.supportsThickness ? DUAL_PILL_W : SINGLE_PILL_W)

        if (materialAdapter.supportsThickness) {
          MaterialTabs({
            slot: MaterialSlot.BOTTOM_BAR,
            barHeight: PREVIEW_BAR_H,
            barWidth: DUAL_PILL_W,
            barContent: (): void => { this.PreviewThicknessBarContent(); }
          })
            .width(DUAL_PILL_W)
            .height(PREVIEW_BAR_H)
            .borderRadius(PREVIEW_BAR_H / 2)
            .clip(false)
        }
      }
      .width('100%')
      .height(STAGE_HEIGHT_VP)
      .padding({ bottom: 12 })
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Bottom)
      .hitTestBehavior(HitTestMode.None)
      .clip(false)
    }
    .width('100%')
    .height(STAGE_HEIGHT_VP)
    .clip(true)
  }

  @Builder
  private MaterialControlRows() {
    SettingsSegmentRow({
      label: '材质等级',
      options: this.levelOptions(),
      selectedIndex: this.levelSelectedIndex(),
      showDivider: materialAdapter.supportsThickness,
      onSelect: (index: number): void => {
        if (index >= 0 && index < ALL_HDS_LEVELS.length) {
          void materialManager.setHdsLevel(ALL_HDS_LEVELS[index], this.hostContext());
        }
      }
    }).id('settings-immersive-material-level')

    if (materialAdapter.supportsThickness) {
      SettingsSegmentRow({
        label: '材质厚度',
        options: this.thicknessOptions(),
        selectedIndex: thicknessOptionIndex(materialManager.mode),
        showDivider: false,
        onSelect: (index: number): void => {
          if (index >= 0 && index < THICKNESS_MODES.length) {
            void materialManager.setMode(THICKNESS_MODES[index], this.hostContext());
          }
        }
      }).id('settings-immersive-material-thickness')
    }
  }

  @Builder
  private TopBarBlurControlRows() {
    SettingsSegmentRow({
      label: '顶栏模糊',
      options: this.blurStyleOptions(),
      selectedIndex: this.blurStyleSelectedIndex(),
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
