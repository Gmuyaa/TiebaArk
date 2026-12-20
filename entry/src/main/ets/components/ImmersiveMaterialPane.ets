/** 设置 → 外观 → 沉浸材质（三级子页）：顶部实时材质预览、材质等级、材质厚度（按能力显隐）与顶栏模糊入口。 */
import { common } from '@kit.AbilityKit';
import { windowBreakpoint } from '../common/appearance/WindowBreakpointStore';
import { SettingsLayout } from '../common/appearance/SettingsLayout';
import { topBarBlurStore } from '../common/appearance/TopBarBlurStore';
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
  TopBarBlurStyle,
  forumBaseBlurRadius,
  forumBlurStopsFor,
  topBarBlurSummary
} from '../model/TopBarBlur';
import { AppTheme } from '../theme/Theme';
import {
  SettingsCard,
  SettingsEntryRow,
  SettingsFooter,
  SettingsSegmentRow,
  SettingsStatusKind,
  SettingsStatusLine
} from './SettingsComponents';
import { TopBarBlurPane } from './TopBarBlurPane';

const STAGE_HEIGHT_VP: number = 178;

@ComponentV2
export struct ImmersiveMaterialPane {
  @Local blurSheetOpen: boolean = false;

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

  private previewBlurRadius(): number {
    const config = topBarBlurStore.snapshot();
    if (config.style === TopBarBlurStyle.OFF) { return 0; }
    return Math.round(forumBaseBlurRadius(config.style, config.radius) * 1.2 * 10) / 10;
  }

  private previewBlurStops(): FractionStop[] {
    const config = topBarBlurStore.snapshot();
    return forumBlurStopsFor(config.style, config.fadeHeight, 10, 34, STAGE_HEIGHT_VP);
  }

  private previewBarFallbackAlpha(): number {
    switch (materialManager.mode) {
      case MaterialMode.ULTRA_THIN:
      case MaterialMode.THIN:
        return 0.56;
      case MaterialMode.THICK:
      case MaterialMode.ULTRA_THICK:
        return 0.86;
      case MaterialMode.REGULAR:
      case MaterialMode.SYSTEM:
      default:
        return 0.72;
    }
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
          this.TopBarBlurEntryRow();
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
    .bindSheet($$this.blurSheetOpen, this.TopBarBlurSheet(), {
      preferType: windowBreakpoint.sheetType(),
      height: windowBreakpoint.sheetHeight(SheetSize.LARGE),
      dragBar: true,
      showClose: true,
      backgroundColor: AppTheme.BG,
      onDisappear: (): void => { this.blurSheetOpen = false; }
    })
  }

  @Builder
  private TopBarBlurSheet() {
    Column() {
      Row() {
        Text('顶栏模糊')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppTheme.TEXT_MAIN)
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 14, bottom: 10 })

      Scroll() {
        Column() {
          TopBarBlurPane()
        }
        .width('100%')
        .padding({ left: SettingsLayout.PAGE_GUTTER, right: SettingsLayout.PAGE_GUTTER, bottom: 28 })
      }
      .layoutWeight(1)
      .width('100%')
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(AppTheme.BG)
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
  private PreviewStageContent() {
    Stack({ alignContent: Alignment.Center }) {
      // 高对比彩色底图：叠加色块与柔光圆斑，放大展示通透度、光感与顶栏模糊差异
      Stack({ alignContent: Alignment.TopStart }) {
        Column()
          .width('100%')
          .height('100%')
          .linearGradient({
            angle: 135,
            colors: [
              [AppTheme.ACCENT, 0.0],
              [AppTheme.JADE, 0.48],
              [AppTheme.GOLD, 1.0]
            ]
          })
          .opacity(0.82)

        Row()
          .width(124)
          .height(124)
          .borderRadius(62)
          .backgroundColor(AppTheme.EMPHASIS)
          .opacity(materialAdapter.ambientLightEnabled() ? 0.56 : 0.24)
          .position({ x: -18, y: -24 })

        Row()
          .width(140)
          .height(140)
          .borderRadius(70)
          .backgroundColor(AppTheme.CARD)
          .opacity(materialAdapter.ambientLightEnabled() ? 0.36 : 0.16)
          .position({ x: '62%', y: 58 })

        // 底纹网格色块，便于肉眼直观分辨超薄/常规/厚通透度
        Row({ space: 8 }) {
          Row().layoutWeight(1).height(52).borderRadius(12).backgroundColor(AppTheme.ACCENT).opacity(0.68)
          Row().layoutWeight(1).height(52).borderRadius(12).backgroundColor(AppTheme.GOLD).opacity(0.72)
          Row().layoutWeight(1).height(52).borderRadius(12).backgroundColor(AppTheme.JADE).opacity(0.68)
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 64 })
      }
      .width('100%')
      .height(STAGE_HEIGHT_VP)
      .linearGradientBlur(this.previewBlurRadius(), {
        fractionStops: this.previewBlurStops(),
        direction: GradientDirection.Bottom
      })

      // 悬浮玻璃预览条：优先挂载官方 systemMaterial 实时呈现当前厚度与等级
      Row({ space: 10 }) {
        SymbolGlyph($r('sys.symbol.wand_and_stars_fill'))
          .fontSize(18)
          .maxFontScale(1)
          .fontColor([materialAdapter.ambientLightEnabled() ? AppTheme.ACCENT : AppTheme.TEXT_SUB])

        Column({ space: 2 }) {
          Text('悬浮玻璃预览')
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(AppTheme.TEXT_MAIN)
            .maxLines(1)
          Text(materialAdapter.summary())
            .fontSize(12)
            .fontColor(AppTheme.TEXT_SUB)
            .maxLines(1)
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        Text(topBarBlurSummary(topBarBlurStore.snapshot()))
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor(AppTheme.ACCENT)
          .padding({ left: 8, right: 8, top: 4, bottom: 4 })
          .borderRadius(10)
          .backgroundColor(AppTheme.ACCENT_LIGHT)
      }
      .width('86%')
      .padding({ left: 14, right: 14, top: 12, bottom: 12 })
      .borderRadius(22)
      .backgroundColor(materialAdapter.supportsThickness ? Color.Transparent : AppTheme.CARD)
      .opacity(materialAdapter.supportsThickness ? 1 : this.previewBarFallbackAlpha())
      .systemMaterial(materialManager.officialOf(MaterialSlot.NAV_BAR, true))
      .alignItems(VerticalAlign.Center)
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
  private TopBarBlurEntryRow() {
    SettingsEntryRow({
      label: '顶栏模糊',
      summary: topBarBlurSummary(topBarBlurStore.snapshot()),
      showDivider: false,
      onTap: (): void => {
        this.blurSheetOpen = true;
      }
    }).id('settings-immersive-top-bar-blur')
  }
}
