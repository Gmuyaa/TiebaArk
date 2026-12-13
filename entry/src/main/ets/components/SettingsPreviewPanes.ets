/** 设置页统一实时预览舞台与可视化控件：外观舞台、三场景布局舞台、真实色卡、字号滑块与真实语音条预览。 */
import { common } from '@kit.AbilityKit';
import {
  FONT_SIZE_BASE, FONT_SIZE_MAX, FONT_SIZE_MIN, FontSizePref, fontSizeScaleOf
} from '../common/appearance/FontSizeScale';
import { fontScaleStore } from '../common/appearance/FontSizeScaleStore';
import { HomeTopNavStyle, OFFICIAL_DUAL_ROW_HEIGHT, homeDualRowHeight } from '../common/appearance/HomeTopNavStyle';
import { homeTopNavStore } from '../common/appearance/HomeTopNavStore';
import { imageLayoutStore } from '../common/appearance/ImageLayoutStore';
import { motionConfig, sliderMaterial } from '../common/appearance/MotionPolicy';
import { haptics } from '../common/appearance/Haptics';
import { SettingsLayout } from '../common/appearance/SettingsLayout';
import { ForumTabsStyle, smartReachStore } from '../common/appearance/SmartReachStore';
import { ThreadActionBarStyle } from '../common/appearance/ThreadActionBarStyle';
import { threadActionBarStore } from '../common/appearance/ThreadActionBarStore';
import {
  ALL_VISUAL_THEMES, PaperLayout, VisualTheme, visualThemeLabel
} from '../common/appearance/VisualTheme';
import { visualThemeStore } from '../common/appearance/VisualThemeStore';
import { ImageLayoutMode, imageLayoutLabel } from '../model/ImageLayout';
import { VoiceClip } from '../model/VoiceClip';
import { AppTheme } from '../theme/Theme';
import { feedCardStyleStore } from '../common/appearance/FeedCardStyleStore';
import { threadDetailStyleStore } from '../common/appearance/ThreadDetailStyleStore';
import { ForumLevelBadge } from './ForumLevelBadge';
import { HomeDualRowTopBar } from './HomeDualRowTopBar';
import { HomeTopNav } from './HomeTopNav';
import { SettingsCard } from './SettingsComponents';
import { VoicePlayer } from './VoicePlayer';

const TOP_NAV_PREVIEW_H: number = 96;
const TOP_NAV_PREVIEW_DUAL_H: number = 119 + 20;
const LAYOUT_STAGE_TABS: string[] = ['首页', '吧页', '帖子页'];

function makePreviewVoiceClip(): VoiceClip {
  const clip: VoiceClip = new VoiceClip();
  clip.id = 'settings_preview_voice';
  clip.durationMs = 12000;
  return clip;
}

const PREVIEW_VOICE_CLIP: VoiceClip = makePreviewVoiceClip();

function themeSwatchAccent(theme: VisualTheme): Resource {
  switch (theme) {
    case VisualTheme.PAPER: return $r('app.color.paper_app_accent');
    case VisualTheme.PINE: return $r('app.color.theme_pine_accent');
    case VisualTheme.LILAC: return $r('app.color.theme_lilac_accent');
    case VisualTheme.CLAY: return $r('app.color.theme_clay_accent');
    case VisualTheme.SKY: return $r('app.color.theme_sky_accent');
    case VisualTheme.BERRY: return $r('app.color.theme_berry_accent');
    case VisualTheme.ORANGE: return $r('app.color.theme_orange_accent');
    default: return $r('app.color.app_accent');
  }
}

function themeSwatchAccentLight(theme: VisualTheme): Resource {
  switch (theme) {
    case VisualTheme.PAPER: return $r('app.color.paper_app_accent_light');
    case VisualTheme.PINE: return $r('app.color.theme_pine_accent_light');
    case VisualTheme.LILAC: return $r('app.color.theme_lilac_accent_light');
    case VisualTheme.CLAY: return $r('app.color.theme_clay_accent_light');
    case VisualTheme.SKY: return $r('app.color.theme_sky_accent_light');
    case VisualTheme.BERRY: return $r('app.color.theme_berry_accent_light');
    case VisualTheme.ORANGE: return $r('app.color.theme_orange_accent_light');
    default: return $r('app.color.app_accent_light');
  }
}

/** 仅敦煌纸境改变页面底色，其余 7 套均沿用经典中性底色 + 独立强调色。 */
function themeSwatchCanvas(theme: VisualTheme): Resource {
  return theme === VisualTheme.PAPER ? $r('app.color.paper_app_bg') : $r('app.color.app_bg');
}

function themeSwatchCard(theme: VisualTheme): Resource {
  return theme === VisualTheme.PAPER ? $r('app.color.paper_app_card') : $r('app.color.app_card');
}

function themeSwatchSecondary(theme: VisualTheme): Resource {
  return theme === VisualTheme.PAPER ? $r('app.color.paper_emphasis') : themeSwatchAccent(theme);
}

/** 外观顶部统一舞台：一处模拟真实帖子卡片，联动呈现主题、深浅色、文字大小与等级标签。 */
@ComponentV2
export struct SettingsAppearanceStage {
  private fontScale(): number {
    return fontScaleStore.effectivePreviewScale();
  }

  build() {
    Column() {
      Column({ space: 10 }) {
        Row({ space: 10 }) {
          Stack({ alignContent: Alignment.Center }) {
            SymbolGlyph($r('sys.symbol.person_crop_circle_fill'))
              .fontSize(24).maxFontScale(1)
              .fontColor([AppTheme.ACCENT])
          }
          .width(34)
          .height(34)
          .borderRadius(17)
          .backgroundColor(AppTheme.ACCENT_LIGHT)

          Column({ space: 3 }) {
            Row({ space: 6 }) {
              Text('贴吧用户')
                .fontSize(14 * Math.min(1.15, this.fontScale()))
                .fontWeight(FontWeight.Medium)
                .fontColor(AppTheme.TEXT_MAIN)
                .maxLines(1)
                .animation(motionConfig.standardParam(120))
              ForumLevelBadge({ level: 8, levelName: '核心会员' })
            }
            .alignItems(VerticalAlign.Center)

            Text('刚刚  贴吧Ark吧')
              .fontSize(11)
              .fontColor(AppTheme.NOTE_TEXT)
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        Text('外观与排版实时预览')
          .fontSize(16.5 * this.fontScale())
          .fontWeight(FontWeight.Bold)
          .fontColor(AppTheme.TEXT_MAIN)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
          .animation(motionConfig.standardParam(120))

        Text('调整下方主题配色、深浅模式、文字大小或等级标签样式时，此处会同步还原真实帖子观感。')
          .fontSize(14 * this.fontScale())
          .fontColor(AppTheme.TEXT_SUB)
          .lineHeight(20 * this.fontScale())
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
          .animation(motionConfig.standardParam(120))

        Row() {
          Text('# 贴吧Ark')
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(AppTheme.ACCENT_DARK)
            .padding({ left: 8, right: 8, top: 3, bottom: 3 })
            .borderRadius(8)
            .backgroundColor(AppTheme.ACCENT_LIGHT)

          Blank()

          Row({ space: 14 }) {
            Row({ space: 4 }) {
              SymbolGlyph($r('sys.symbol.message'))
                .fontSize(14).maxFontScale(1)
                .fontColor([AppTheme.TEXT_MUTED])
              Text('32')
                .fontSize(12)
                .fontColor(AppTheme.TEXT_MUTED)
            }
            .alignItems(VerticalAlign.Center)

            Row({ space: 4 }) {
              SymbolGlyph($r('sys.symbol.hand_thumbsup_fill'))
                .fontSize(14).maxFontScale(1)
                .fontColor([AppTheme.ACCENT])
              Text('128')
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor(AppTheme.ACCENT)
            }
            .alignItems(VerticalAlign.Center)
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
      }
      .width('100%')
      .padding(14)
      .borderRadius(16)
      .backgroundColor(AppTheme.CARD)
      .animation(motionConfig.fadeParam(200, 100))
    }
    .width('100%')
    .padding(10)
    .borderRadius(SettingsLayout.CARD_RADIUS)
    .backgroundColor(AppTheme.SURFACE_MUTED)
    .animation(motionConfig.fadeParam(200, 100))
  }
}

/** 主题风格与主题色分界卡：明确区分接管纸感与版式的「风格主题」与纯配色方案「主题色」。 */
@ComponentV2
export struct SettingsThemeSwatchCard {
  private readonly styleThemes: VisualTheme[] = [VisualTheme.PAPER];
  private readonly colorThemes: VisualTheme[] = ALL_VISUAL_THEMES.filter(
    (theme: VisualTheme): boolean => theme !== VisualTheme.PAPER
  );

  private selectTheme(theme: VisualTheme): void {
    const context: common.UIAbilityContext =
      this.getUIContext().getHostContext() as common.UIAbilityContext;
    let saved: boolean = true;
    motionConfig.animate(this.getUIContext(), motionConfig.fadeParam(200, 100), (): void => {
      saved = visualThemeStore.setTheme(theme, context);
    });
    if (!saved) {
      try {
        this.getUIContext().getPromptAction().showToast({ message: '主题未能保存，请重试' });
      } catch (_) {}
    }
  }

  build() {
    Column({ space: 12 }) {
      Row() {
        Text('主题色')
          .fontSize(SettingsLayout.LABEL_SIZE)
          .fontColor(AppTheme.TEXT_MAIN)
          .layoutWeight(1)
        Text(visualThemeStore.isPaper ? `风格 · ${visualThemeLabel(visualThemeStore.theme)}` : visualThemeLabel(visualThemeStore.theme))
          .fontSize(SettingsLayout.VALUE_SIZE)
          .fontColor(AppTheme.ACCENT)
          .fontWeight(FontWeight.Medium)
      }
      .width('100%')
      .padding({ left: SettingsLayout.ROW_PAD_L, right: SettingsLayout.ROW_PAD_R })

      Scroll() {
        Row({ space: 10 }) {
          ForEach(this.colorThemes, (theme: VisualTheme) => {
            this.SwatchTile(theme, false);
          }, (theme: VisualTheme) => `theme_swatch_${theme}_${visualThemeStore.theme === theme ? 1 : 0}`)

          Column()
            .width(1)
            .height(52)
            .backgroundColor(AppTheme.DIVIDER)
            .margin({ left: 2, right: 2, top: 6 })

          ForEach(this.styleThemes, (theme: VisualTheme) => {
            this.SwatchTile(theme, true);
          }, (theme: VisualTheme) => `style_swatch_${theme}_${visualThemeStore.theme === theme ? 1 : 0}`)
        }
        .padding({ left: SettingsLayout.ROW_PAD_L, right: SettingsLayout.ROW_PAD_R })
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .width('100%')
    }
    .width('100%')
    .padding({ top: 14, bottom: 12 })
  }

  @Builder
  private SwatchTile(theme: VisualTheme, isStyleTheme: boolean) {
    Column({ space: 6 }) {
      Stack({ alignContent: Alignment.TopEnd }) {
        Column({ space: 5 }) {
          Row() {
            Row().width(16).height(16).borderRadius(8).backgroundColor(themeSwatchAccent(theme))
            Blank()
            Row().width(18).height(7).borderRadius(3.5).backgroundColor(themeSwatchAccentLight(theme))
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)

          Column({ space: 4 }) {
            Row().width('88%').height(4).borderRadius(2).backgroundColor(themeSwatchSecondary(theme)).opacity(0.65)
            Row().width('60%').height(4).borderRadius(2).backgroundColor(themeSwatchAccent(theme)).opacity(0.28)
          }
          .width('100%')
          .padding({ left: 6, right: 6, top: 6, bottom: 6 })
          .borderRadius(7)
          .backgroundColor(themeSwatchCard(theme))
          .alignItems(HorizontalAlign.Start)
        }
        .width(70)
        .height(56)
        .padding(6)
        .borderRadius(13)
        .backgroundColor(themeSwatchCanvas(theme))
        .border({
          width: visualThemeStore.theme === theme ? 2 : 0,
          color: visualThemeStore.theme === theme ? AppTheme.ACCENT : Color.Transparent
        })

        if (visualThemeStore.theme === theme) {
          Row() {
            SymbolGlyph($r('sys.symbol.checkmark'))
              .fontSize(10).maxFontScale(1)
              .fontColor([AppTheme.ON_ACCENT])
          }
          .width(18)
          .height(18)
          .borderRadius(9)
          .backgroundColor(AppTheme.ACCENT)
          .justifyContent(FlexAlign.Center)
          .alignItems(VerticalAlign.Center)
          .margin({ top: -4, right: -4 })
        }
      }
      .padding({ top: 4, right: 4 })

      Text(isStyleTheme ? `${visualThemeLabel(theme)} · 风格` : visualThemeLabel(theme))
        .fontSize(12)
        .fontWeight(visualThemeStore.theme === theme ? FontWeight.Medium : FontWeight.Regular)
        .fontColor(visualThemeStore.theme === theme ? AppTheme.ACCENT : AppTheme.TEXT_MAIN)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width(isStyleTheme ? 86 : 76)
    .alignItems(HorizontalAlign.Center)
    .onClick((): void => { this.selectTheme(theme); })
    .id(`settings-theme-${theme}`)
  }
}

/** 精简字号控制卡：配合顶部统一外观舞台，单滑块调节文字大小（经过 100% 刻度触发清脆微震）。 */
@ComponentV2
export struct SettingsInlineFontSizeCard {
  private wasAtDefaultTick: boolean = true;

  private sliderValue(): number {
    if (fontScaleStore.previewSize > 0) {
      return fontScaleStore.previewSize;
    }
    return fontScaleStore.pref === FontSizePref.SYSTEM ? FONT_SIZE_BASE : fontScaleStore.customSize;
  }

  private percentTag(): string {
    return `${Math.round((this.sliderValue() / FONT_SIZE_BASE) * 100)}%`;
  }

  private checkDefaultDetent(): void {
    const atDefault: boolean = Math.abs(this.sliderValue() - FONT_SIZE_BASE) < 0.01;
    if (atDefault && !this.wasAtDefaultTick) {
      haptics.tickDetent();
    }
    this.wasAtDefaultTick = atDefault;
  }

  aboutToAppear(): void {
    this.wasAtDefaultTick = Math.abs(this.sliderValue() - FONT_SIZE_BASE) < 0.01;
  }

  build() {
    SettingsCard({
      marginTop: SettingsLayout.GROUP_GAP,
      content: (): void => { this.Body(); }
    })
  }

  @Builder
  private Body() {
    Column({ space: 10 }) {
      Row() {
        Text('文字大小')
          .fontSize(15.5)
          .fontWeight(FontWeight.Medium)
          .fontColor(AppTheme.TEXT_MAIN)
          .layoutWeight(1)
        Text(this.percentTag())
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppTheme.ACCENT)
          .fontFeature('"tnum" 1')
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Row({ space: 6 }) {
        Row() {
          Text('A')
            .fontSize(14)
            .fontColor(AppTheme.NOTE_TEXT)
        }
        .width(34)
        .height(34)
        .borderRadius(17)
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
        .accessibilityGroup(true)
        .accessibilityText('减小字体')
        .id('settings-font-decrease')
        .onClick((): void => {
          const context: common.UIAbilityContext =
            this.getUIContext().getHostContext() as common.UIAbilityContext;
          fontScaleStore.stepSliderSize(-5, context);
          this.checkDefaultDetent();
        })

        Slider({
          value: this.sliderValue(),
          min: FONT_SIZE_MIN,
          max: FONT_SIZE_MAX,
          step: 0.01,
          style: SliderStyle.InSet
        })
          .systemMaterial(sliderMaterial())
          .layoutWeight(1)
          .selectedColor(AppTheme.ACCENT)
          .onChange((value: number, mode: SliderChangeMode): void => {
            const context: common.UIAbilityContext =
              this.getUIContext().getHostContext() as common.UIAbilityContext;
            fontScaleStore.setSliderSize(value, context,
              mode !== SliderChangeMode.Begin && mode !== SliderChangeMode.Moving);
            this.checkDefaultDetent();
          })

        Row() {
          Text('A')
            .fontSize(20)
            .fontWeight(FontWeight.Medium)
            .fontColor(AppTheme.TEXT_MAIN)
        }
        .width(34)
        .height(34)
        .borderRadius(17)
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
        .accessibilityGroup(true)
        .accessibilityText('增大字体')
        .id('settings-font-increase')
        .onClick((): void => {
          const context: common.UIAbilityContext =
            this.getUIContext().getHostContext() as common.UIAbilityContext;
          fontScaleStore.stepSliderSize(5, context);
          this.checkDefaultDetent();
        })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .padding({
      left: SettingsLayout.ROW_PAD_L, right: SettingsLayout.ROW_PAD_R,
      top: 14, bottom: 14
    })
  }
}

/** 布局页顶部统一三场景舞台：1:1 呈现首页顶栏/发帖按钮、吧页分区栏、帖子底栏。 */
@ComponentV2
export struct SettingsLayoutStage {
  @Param activeScene: number = 0;
  @Event onSceneChange: (scene: number) => void = (_scene: number): void => {};
  @Local previewChannel: string = '推荐';
  @Local previewNavRowH: number = 54;
  @Local private tabTrackWidth: number = 0;

  private tabSlotWidth(): number {
    return this.tabTrackWidth > 0 && LAYOUT_STAGE_TABS.length > 0
      ? this.tabTrackWidth / LAYOUT_STAGE_TABS.length : 0;
  }

  private homeStageHeight(): number {
    if (visualThemeStore.isPaper) {
      return TOP_NAV_PREVIEW_DUAL_H + PaperLayout.BRAND_HEIGHT + 28;
    }
    if (homeTopNavStore.style === HomeTopNavStyle.OFFICIAL_DUAL_ROW) {
      return TOP_NAV_PREVIEW_DUAL_H + homeDualRowHeight(fontSizeScaleOf(fontScaleStore.pref,
        fontScaleStore.systemScale, fontScaleStore.customSize)) - OFFICIAL_DUAL_ROW_HEIGHT + 24;
    }
    return Math.max(TOP_NAV_PREVIEW_H, this.previewNavRowH + 24) + 36;
  }

  build() {
    Column({ space: 10 }) {
      Row() {
        Stack({ alignContent: Alignment.Start }) {
          if (this.activeScene >= 0 && this.activeScene < LAYOUT_STAGE_TABS.length && this.tabSlotWidth() > 0) {
            Row()
              .width(this.tabSlotWidth())
              .height(28)
              .borderRadius(8)
              .backgroundColor(AppTheme.CARD)
              .shadow({ radius: 3, color: '#12000000', offsetX: 0, offsetY: 1 })
              .translate({ x: this.activeScene * this.tabSlotWidth(), y: 0 })
              .animation(motionConfig.responsiveParam())
              .hitTestBehavior(HitTestMode.None)
          }

          Row({ space: 0 }) {
            ForEach(LAYOUT_STAGE_TABS, (label: string, index: number) => {
              Row() {
                Text(label)
                  .fontSize(12)
                  .fontWeight(this.activeScene === index ? FontWeight.Medium : FontWeight.Regular)
                  .fontColor(this.activeScene === index ? AppTheme.ACCENT : AppTheme.TEXT_SUB)
              }
              .layoutWeight(1)
              .height(28)
              .backgroundColor(Color.Transparent)
              .justifyContent(FlexAlign.Center)
              .alignItems(VerticalAlign.Center)
              .onClick((): void => { this.onSceneChange(index); })
            }, (label: string, index: number) => `layout_tab_${index}_${label}`)
          }
          .width('100%')
        }
        .width('100%')
        .onAreaChange((_old: Area, area: Area): void => {
          const w: number = Number(area.width);
          if (w > 0 && Math.abs(w - this.tabTrackWidth) > 0.5) {
            this.tabTrackWidth = w;
          }
        })
      }
      .width('100%')
      .padding(3)
      .borderRadius(10)
      .backgroundColor(AppTheme.SURFACE_MUTED)

      if (this.activeScene === 0) {
        this.HomeScene()
      } else if (this.activeScene === 1) {
        this.ForumScene()
      } else {
        this.ThreadScene()
      }
    }
    .width('100%')
    .padding(12)
    .borderRadius(SettingsLayout.CARD_RADIUS)
    .backgroundColor(AppTheme.CARD)
  }

  private isFullBleedPreview(): boolean {
    return visualThemeStore.isPaper || feedCardStyleStore.isFullBleed;
  }

  @Builder
  private HomeScene() {
    Stack({ alignContent: Alignment.TopStart }) {
      // 模拟首页卡片流底层，让真实顶栏玻璃与发帖按钮有自然背景层次。
      Column({ space: this.isFullBleedPreview() ? 0 : 8 }) {
        Column({ space: 6 }) {
          Row().width('72%').height(10).borderRadius(5).backgroundColor(AppTheme.TEXT_MAIN).opacity(0.22)
          Row().width('92%').height(8).borderRadius(4).backgroundColor(AppTheme.TEXT_SUB).opacity(0.16)
          Row({ space: 6 }) {
            Row().layoutWeight(1).height(38).borderRadius(8).backgroundColor(AppTheme.ACCENT_LIGHT)
            Row().layoutWeight(1).height(38).borderRadius(8).backgroundColor(AppTheme.SURFACE_MUTED)
          }.width('100%')
        }
        .width('100%')
        .padding(10)
        .borderRadius(this.isFullBleedPreview() ? 0 : 12)
        .backgroundColor(AppTheme.CARD)
        .border(this.isFullBleedPreview() ? { width: { bottom: 0.5 }, color: AppTheme.DIVIDER } : { width: 0 })
        .alignItems(HorizontalAlign.Start)

        Column({ space: 5 }) {
          Row().width('64%').height(9).borderRadius(4).backgroundColor(AppTheme.TEXT_MAIN).opacity(0.18)
          Row().width('84%').height(7).borderRadius(3.5).backgroundColor(AppTheme.TEXT_SUB).opacity(0.14)
        }
        .width('100%')
        .padding(10)
        .borderRadius(this.isFullBleedPreview() ? 0 : 12)
        .backgroundColor(AppTheme.CARD)
        .border(this.isFullBleedPreview() ? { width: { bottom: 0.5 }, color: AppTheme.DIVIDER } : { width: 0 })
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .padding({ left: this.isFullBleedPreview() ? 0 : 10, right: this.isFullBleedPreview() ? 0 : 10, top: 44 })

      if (visualThemeStore.isPaper || homeTopNavStore.style === HomeTopNavStyle.OFFICIAL_DUAL_ROW) {
        HomeDualRowTopBar({
          statusBarHeight: 0,
          selectedChannel: this.previewChannel,
          onSelectChannel: (label: string): void => { this.previewChannel = label; },
          onSearch: (): void => {}
        })
          .width('100%')
          .padding({ top: 4 })
      } else {
        HomeTopNav({
          style: homeTopNavStore.style,
          selectedChannel: this.previewChannel,
          onRowHeightChanged: (height: number): void => { this.previewNavRowH = height; },
          hidden: false,
          onSelectChannel: (label: string): void => { this.previewChannel = label; },
          onSearch: (): void => {}
        })
          .width('100%')
      }

      if (smartReachStore.homeComposeVisible) {
        Row() {
          SymbolGlyph($r('sys.symbol.pencil_line'))
            .fontSize(15).maxFontScale(1)
            .fontColor([Color.White])
        }
        .width(34)
        .height(34)
        .borderRadius(17)
        .backgroundColor(AppTheme.COMPOSE_TINT)
        .shadow({ radius: 8, color: '#28000000', offsetX: 0, offsetY: 2 })
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
        .position({ right: 12, bottom: 10 })
      }
    }
    .width('100%')
    .height(this.homeStageHeight())
    .clip(true)
    .borderRadius(14)
    .backgroundColor(AppTheme.BG)
  }

  @Builder
  private ForumScene() {
    Stack({ alignContent: Alignment.TopStart }) {
      Column({ space: 0 }) {
        // 微缩吧头区
        Row({ space: 8 }) {
          Row()
            .width(26).height(26).borderRadius(7)
            .backgroundColor(AppTheme.ACCENT)
          Column({ space: 2 }) {
            Text('贴吧Ark吧').fontSize(13).fontWeight(FontWeight.Medium).fontColor(AppTheme.TEXT_MAIN)
            Text('关注 12.8万  帖子 45.2万').fontSize(10).fontColor(AppTheme.NOTE_TEXT)
          }
          .alignItems(HorizontalAlign.Start)
          Blank()
          Text('已关注')
            .fontSize(11).fontColor(AppTheme.ACCENT_DARK)
            .padding({ left: 8, right: 8, top: 3, bottom: 3 })
            .borderRadius(10).backgroundColor(AppTheme.ACCENT_LIGHT)
        }
        .width('100%')
        .padding({ left: 12, right: 12, top: 10, bottom: 8 })

        // 四种吧页分类栏形态：经典 / 胶囊 / 长胶囊 / 悬浮
        if (smartReachStore.forumTabsStyle === ForumTabsStyle.STICKY) {
          Row({ space: 18 }) {
            Column({ space: 3 }) {
              Text('热门').fontSize(13).fontWeight(FontWeight.Bold).fontColor(AppTheme.TEXT_MAIN)
              Row().width(16).height(2.5).borderRadius(1.5).backgroundColor(AppTheme.ACCENT)
            }
            Text('最新').fontSize(13).fontColor(AppTheme.TEXT_SUB)
            Text('精华').fontSize(13).fontColor(AppTheme.TEXT_SUB)
            Text('语音').fontSize(13).fontColor(AppTheme.TEXT_SUB)
          }
          .width('100%')
          .padding({ left: 14, right: 14, top: 4, bottom: 6 })
          .backgroundColor(AppTheme.CARD)
          .border({ width: { bottom: 0.5 }, color: AppTheme.DIVIDER })
        } else if (smartReachStore.forumTabsStyle === ForumTabsStyle.CAPSULE) {
          Row({ space: 6 }) {
            Text('热门').fontSize(12).fontWeight(FontWeight.Medium).fontColor(Color.White)
              .padding({ left: 10, right: 10, top: 5, bottom: 5 })
              .borderRadius(13).backgroundColor(AppTheme.ACCENT)
            Text('最新').fontSize(12).fontColor(AppTheme.TEXT_MAIN)
              .padding({ left: 10, right: 10, top: 5, bottom: 5 })
              .borderRadius(13).backgroundColor(AppTheme.CARD)
            Text('精华').fontSize(12).fontColor(AppTheme.TEXT_MAIN)
              .padding({ left: 10, right: 10, top: 5, bottom: 5 })
              .borderRadius(13).backgroundColor(AppTheme.CARD)
            Text('语音').fontSize(12).fontColor(AppTheme.TEXT_MAIN)
              .padding({ left: 10, right: 10, top: 5, bottom: 5 })
              .borderRadius(13).backgroundColor(AppTheme.CARD)
          }
          .width('100%')
          .padding({ left: 10, right: 10, top: 2, bottom: 6 })
        } else if (smartReachStore.forumTabsStyle === ForumTabsStyle.BAR_CAPSULE) {
          Row({ space: 4 }) {
            Stack({ alignContent: Alignment.Center }) {
              Row()
                .width('100%').height(26).borderRadius(13)
                .backgroundColor(AppTheme.ACCENT).opacity(0.14)
              Text('热门').fontSize(12).fontWeight(FontWeight.Bold).fontColor(AppTheme.ACCENT_DARK)
            }
            .layoutWeight(1).height(26)
            Text('最新').fontSize(12).fontColor(AppTheme.TEXT_SUB).layoutWeight(1).textAlign(TextAlign.Center)
            Text('精华').fontSize(12).fontColor(AppTheme.TEXT_SUB).layoutWeight(1).textAlign(TextAlign.Center)
            Text('语音').fontSize(12).fontColor(AppTheme.TEXT_SUB).layoutWeight(1).textAlign(TextAlign.Center)
          }
          .width('100%')
          .padding(3)
          .margin({ left: 10, right: 10, top: 2, bottom: 6 })
          .borderRadius(16)
          .backgroundColor(AppTheme.CARD)
          .border({ width: 0.5, color: AppTheme.DIVIDER })
        }

        Column({ space: 6 }) {
          Row().width('78%').height(9).borderRadius(4.5).backgroundColor(AppTheme.TEXT_MAIN).opacity(0.22)
          Row().width('56%').height(7).borderRadius(3.5).backgroundColor(AppTheme.TEXT_SUB).opacity(0.16)
        }
        .width('100%')
        .padding(10)
        .margin({ left: 10, right: 10, top: 6 })
        .borderRadius(10)
        .backgroundColor(AppTheme.CARD)
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')

      if (smartReachStore.forumTabsStyle === ForumTabsStyle.FLOATING) {
        Row({ space: 5 }) {
          SymbolGlyph($r('sys.symbol.list_bullet')).fontSize(13).maxFontScale(1).fontColor([AppTheme.TEXT_MAIN])
          Text('热门').fontSize(12).fontWeight(FontWeight.Medium).fontColor(AppTheme.TEXT_MAIN)
        }
        .height(32)
        .padding({ left: 12, right: 12 })
        .borderRadius(16)
        .backgroundColor(AppTheme.CARD)
        .border({ width: 0.5, color: AppTheme.DIVIDER })
        .shadow({ radius: 10, color: '#22000000', offsetX: 0, offsetY: 2 })
        .position({ right: 12, bottom: 12 })
      } else if (smartReachStore.forumTabsStyle === ForumTabsStyle.BOTTOM_GLASS) {
        Row({ space: 6 }) {
          Row() {
            Text('回复').fontSize(10).fontWeight(FontWeight.Medium).fontColor(AppTheme.TEXT_MAIN)
          }
          .width(30)
          .height(30)
          .justifyContent(FlexAlign.Center)
          .alignItems(VerticalAlign.Center)
          .borderRadius(15)
          .backgroundColor(AppTheme.CARD)
          .border({ width: 0.5, color: AppTheme.DIVIDER })
          .shadow({ radius: 8, color: '#22000000', offsetX: 0, offsetY: 2 })

          Row({ space: 4 }) {
            Text('最新').fontSize(11).fontWeight(FontWeight.Bold).fontColor(AppTheme.ACCENT_DARK)
              .padding({ left: 8, right: 8, top: 4, bottom: 4 }).borderRadius(12).backgroundColor(AppTheme.ACCENT_LIGHT)
            Text('热门').fontSize(11).fontColor(AppTheme.TEXT_MAIN).padding({ left: 4, right: 4 })
            Text('精华').fontSize(11).fontColor(AppTheme.TEXT_MAIN).padding({ left: 4, right: 4 })
            SymbolGlyph($r('sys.symbol.chevron_up')).fontSize(11).maxFontScale(1).fontColor([AppTheme.TEXT_SUB])
          }
          .height(30)
          .padding({ left: 4, right: 8 })
          .borderRadius(15)
          .backgroundColor(AppTheme.CARD)
          .border({ width: 0.5, color: AppTheme.DIVIDER })
          .shadow({ radius: 8, color: '#22000000', offsetX: 0, offsetY: 2 })
        }
        .position({ right: 10, bottom: 10 })
      }
    }
    .width('100%')
    .height(142)
    .clip(true)
    .borderRadius(14)
    .backgroundColor(AppTheme.BG)
  }

  private isThreadCardPreview(): boolean {
    return !visualThemeStore.isPaper && threadDetailStyleStore.isCard;
  }

  @Builder
  private ThreadScene() {
    Stack({ alignContent: Alignment.Bottom }) {
      if (this.isThreadCardPreview()) {
        Column({ space: 6 }) {
          // 主楼卡片预览
          Column({ space: 5 }) {
            Row().width('68%').height(10).borderRadius(5).backgroundColor(AppTheme.TEXT_MAIN).opacity(0.26)
            Row().width('90%').height(7).borderRadius(3.5).backgroundColor(AppTheme.TEXT_SUB).opacity(0.16)
          }
          .width('100%')
          .padding(9)
          .borderRadius(12)
          .backgroundColor(AppTheme.CARD)
          .alignItems(HorizontalAlign.Start)

          // 一楼一卡评论预览（楼层+时间在前，点赞在右上角）
          Column({ space: 5 }) {
            Row({ space: 6 }) {
              Row().width(16).height(16).borderRadius(8).backgroundColor(AppTheme.ACCENT_LIGHT)
              Column({ space: 2 }) {
                Row().width(44).height(6).borderRadius(3).backgroundColor(AppTheme.TEXT_MAIN).opacity(0.24)
                Row().width(64).height(5).borderRadius(2.5).backgroundColor(AppTheme.TEXT_SUB).opacity(0.16)
              }.alignItems(HorizontalAlign.Start)
              Blank()
              SymbolGlyph($r('sys.symbol.hand_thumbsup')).fontSize(11).maxFontScale(1).fontColor([AppTheme.TEXT_MUTED])
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)
            Row().width('84%').height(7).borderRadius(3.5).backgroundColor(AppTheme.TEXT_SUB).opacity(0.16)
          }
          .width('100%')
          .padding(9)
          .borderRadius(11)
          .backgroundColor(AppTheme.CARD)
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        .height('100%')
        .padding({ left: 10, right: 10, top: 10 })
        .alignItems(HorizontalAlign.Start)
      } else {
        Column({ space: 7 }) {
          Row().width('68%').height(11).borderRadius(5).backgroundColor(AppTheme.TEXT_MAIN).opacity(0.26)
          Row().width('94%').height(8).borderRadius(4).backgroundColor(AppTheme.TEXT_SUB).opacity(0.18)
          Row().width('84%').height(8).borderRadius(4).backgroundColor(AppTheme.TEXT_SUB).opacity(0.14)
          Row().width('52%').height(8).borderRadius(4).backgroundColor(AppTheme.TEXT_SUB).opacity(0.12)
        }
        .width('100%')
        .height('100%')
        .padding({ left: 14, right: 14, top: 14 })
        .alignItems(HorizontalAlign.Start)
      }

      if (visualThemeStore.isPaper) {
        Row({ space: 8 }) {
          Row({ space: 6 }) {
            SymbolGlyph($r('sys.symbol.pencil_line')).fontSize(15).maxFontScale(1).fontColor([AppTheme.TEXT_MAIN])
            Text('写评论').fontSize(13).fontColor(AppTheme.TEXT_SUB)
          }
          .layoutWeight(1).height(36).padding({ left: 12, right: 12 })
          .borderRadius(18).backgroundColor(AppTheme.CARD)
          .border({ width: 0.5, color: AppTheme.DIVIDER })
          .alignItems(VerticalAlign.Center)

          Row({ space: 12 }) {
            SymbolGlyph($r('sys.symbol.message')).fontSize(16).maxFontScale(1).fontColor([AppTheme.TEXT_MAIN])
            SymbolGlyph($r('sys.symbol.hand_thumbsup')).fontSize(16).maxFontScale(1).fontColor([AppTheme.TEXT_MAIN])
            SymbolGlyph($r('sys.symbol.star')).fontSize(16).maxFontScale(1).fontColor([AppTheme.TEXT_MAIN])
            SymbolGlyph($r('sys.symbol.share')).fontSize(16).maxFontScale(1).fontColor([AppTheme.TEXT_MAIN])
          }
          .height(36).padding({ left: 12, right: 12 })
          .borderRadius(18).backgroundColor(AppTheme.CARD)
          .border({ width: 0.5, color: AppTheme.DIVIDER })
          .alignItems(VerticalAlign.Center)
        }
        .width('100%')
        .padding({ left: 12, right: 12, bottom: 12 })
      } else if (threadActionBarStore.style === ThreadActionBarStyle.POPUP) {
        // 1:1 还原 ThreadPopupButton：右下角玻璃圆形「更多」浮钮 + 扇形展开卫星操作钮。
        Stack({ alignContent: Alignment.BottomEnd }) {
          Row() {
            SymbolGlyph($r('sys.symbol.pencil_line')).fontSize(13).maxFontScale(1).fontColor([AppTheme.TEXT_MAIN])
          }
          .width(30).height(30).borderRadius(15)
          .backgroundColor(AppTheme.CARD).opacity(0.85)
          .border({ width: 0.5, color: AppTheme.DIVIDER })
          .justifyContent(FlexAlign.Center)
          .position({ right: 16, bottom: 58 })

          Row() {
            SymbolGlyph($r('sys.symbol.message')).fontSize(13).maxFontScale(1).fontColor([AppTheme.TEXT_MAIN])
          }
          .width(30).height(30).borderRadius(15)
          .backgroundColor(AppTheme.CARD).opacity(0.85)
          .border({ width: 0.5, color: AppTheme.DIVIDER })
          .justifyContent(FlexAlign.Center)
          .position({ right: 54, bottom: 44 })

          Row() {
            SymbolGlyph($r('sys.symbol.hand_thumbsup')).fontSize(13).maxFontScale(1).fontColor([AppTheme.TEXT_MAIN])
          }
          .width(30).height(30).borderRadius(15)
          .backgroundColor(AppTheme.CARD).opacity(0.85)
          .border({ width: 0.5, color: AppTheme.DIVIDER })
          .justifyContent(FlexAlign.Center)
          .position({ right: 64, bottom: 10 })

          Row() {
            SymbolGlyph($r('sys.symbol.more')).fontSize(18).maxFontScale(1).fontColor([AppTheme.TEXT_MAIN])
          }
          .width(40).height(40).borderRadius(20)
          .backgroundColor(AppTheme.CARD)
          .border({ width: 0.5, color: AppTheme.DIVIDER })
          .shadow({ radius: 10, color: '#22000000', offsetX: 0, offsetY: 2 })
          .justifyContent(FlexAlign.Center)
          .position({ right: 12, bottom: 10 })
        }
        .width('100%')
        .height(100)
      } else {
        // 1:1 还原 ThreadDetail.SplitImmersiveActionBar：左「写评论」胶囊 + 右四操作胶囊。
        Row({ space: 8 }) {
          Row({ space: 6 }) {
            SymbolGlyph($r('sys.symbol.pencil_line')).fontSize(15).maxFontScale(1).fontColor([AppTheme.TEXT_MAIN])
            Text('写评论').fontSize(13).fontColor(AppTheme.TEXT_MAIN)
          }
          .layoutWeight(42)
          .height(38)
          .padding({ left: 12, right: 10 })
          .borderRadius(19)
          .backgroundColor(AppTheme.CARD)
          .border({ width: 0.5, color: AppTheme.DIVIDER })
          .shadow({ radius: 10, color: '#1E000000', offsetX: 0, offsetY: 2 })
          .alignItems(VerticalAlign.Center)

          Row() {
            SymbolGlyph($r('sys.symbol.message')).fontSize(16).maxFontScale(1).fontColor([AppTheme.TEXT_MAIN])
            SymbolGlyph($r('sys.symbol.hand_thumbsup')).fontSize(16).maxFontScale(1).fontColor([AppTheme.TEXT_MAIN])
            SymbolGlyph($r('sys.symbol.star')).fontSize(16).maxFontScale(1).fontColor([AppTheme.TEXT_MAIN])
            SymbolGlyph($r('sys.symbol.share')).fontSize(16).maxFontScale(1).fontColor([AppTheme.TEXT_MAIN])
          }
          .layoutWeight(58)
          .height(38)
          .padding({ left: 12, right: 12 })
          .borderRadius(19)
          .backgroundColor(AppTheme.CARD)
          .border({ width: 0.5, color: AppTheme.DIVIDER })
          .shadow({ radius: 10, color: '#1E000000', offsetX: 0, offsetY: 2 })
          .justifyContent(FlexAlign.SpaceAround)
          .alignItems(VerticalAlign.Center)
        }
        .width('100%')
        .padding({ left: 12, right: 12, bottom: 12 })
      }
    }
    .width('100%')
    .height(142)
    .clip(true)
    .borderRadius(14)
    .backgroundColor(AppTheme.BG)
  }
}

/** 语音条实时预览：直接渲染真实 VoicePlayer 组件（本地模拟播放预览），保证 1:1 零误差。 */
@ComponentV2
export struct SettingsVoiceStylePreview {
  build() {
    Row() {
      VoicePlayer({ voice: PREVIEW_VOICE_CLIP, previewOnly: true })
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 10, bottom: 10 })
    .borderRadius(12)
    .backgroundColor(AppTheme.BG)
    .border({ width: 0.5, color: AppTheme.DIVIDER })
    .alignItems(VerticalAlign.Center)
  }
}

@ComponentV2
export struct SettingsFontSizeSheet {
  build() {
    Column() {
      Row() {
        Text('字体大小')
          .fontSize(18)
          .fontColor(AppTheme.TEXT_MAIN)
          .layoutWeight(1)
        Text(`${fontScaleStore.customSize} fp`)
          .fontSize(18)
          .fontColor(AppTheme.TEXT_MAIN)
      }
      .width('100%')
      .margin({ bottom: 28 })

      Row() {
        Text('A').fontSize(18).fontColor(AppTheme.TEXT_MAIN)
        Slider({
          value: fontScaleStore.customSize,
          min: FONT_SIZE_MIN,
          max: FONT_SIZE_MAX,
          step: 1,
          style: SliderStyle.InSet
        })
          .systemMaterial(sliderMaterial())
          .layoutWeight(1)
          .selectedColor(AppTheme.ACCENT)
          .onChange((value: number, mode: SliderChangeMode): void => {
            const context: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
            fontScaleStore.setCustomSize(value, context,
              mode !== SliderChangeMode.Begin && mode !== SliderChangeMode.Moving);
          })
          .margin({ left: 12, right: 12 })
        Text('A').fontSize(30).fontColor(AppTheme.TEXT_MAIN)
      }
      .width('100%')
    }
    .width('100%')
    .padding({ left: 24, right: 24, top: 26 })
  }
}

@ComponentV2
export struct SettingsTopNavPreview {
  build() {
    SettingsLayoutStage({ activeScene: 0 })
  }
}

/** 固定顶部预览舞台宿主：将实时预览舞台钉在页面顶部，底部细分隔线自然衔接下方滚动列表。 */
@ComponentV2
export struct SettingsStickyStageHost {
  @Param horizontalPadding: number = 0;
  @BuilderParam stage: () => void = this.emptyStage;

  @Builder
  emptyStage() {
  }

  build() {
    Column() {
      Column() {
        this.stage()
      }
      .width('100%')
      .padding({ left: this.horizontalPadding, right: this.horizontalPadding, top: 4, bottom: 8 })

      Divider()
        .color(AppTheme.DIVIDER)
        .strokeWidth(0.5)
        .opacity(0.6)
    }
    .width('100%')
    .backgroundColor(AppTheme.BG)
  }
}

/** 浏览与阅读实时预览舞台：同步展示图片排布形态与当前吧内等级徽章样式。 */
@ComponentV2
export struct SettingsBrowsingStage {
  build() {
    Column() {
      Column({ space: 8 }) {
        Row({ space: 6 }) {
          Text('贴吧用户')
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(AppTheme.TEXT_MAIN)
            .maxLines(1)
          ForumLevelBadge({ level: 12, levelName: '知名人士' })
          Blank()
          Text(imageLayoutLabel(imageLayoutStore.mode))
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor(AppTheme.ACCENT_DARK)
            .padding({ left: 7, right: 7, top: 2, bottom: 2 })
            .borderRadius(7)
            .backgroundColor(AppTheme.ACCENT_LIGHT)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        if (imageLayoutStore.mode === ImageLayoutMode.CLASSIC) {
          Row({ space: 6 }) {
            Stack({ alignContent: Alignment.BottomEnd }) {
              Row() {
                SymbolGlyph($r('sys.symbol.picture'))
                  .fontSize(18).maxFontScale(1)
                  .fontColor([AppTheme.ACCENT])
              }
              .width('100%')
              .height('100%')
              .justifyContent(FlexAlign.Center)
              .alignItems(VerticalAlign.Center)

              Text('1/3')
                .fontSize(9.5)
                .fontWeight(FontWeight.Medium)
                .fontColor(Color.White)
                .fontFeature('"tnum" 1')
                .padding({ left: 5, right: 5, top: 1.5, bottom: 1.5 })
                .borderRadius(6)
                .backgroundColor('#73000000')
                .margin({ right: 6, bottom: 5 })
            }
            .layoutWeight(7)
            .height(50)
            .borderRadius(10)
            .backgroundColor(AppTheme.ACCENT_LIGHT)

            Row() {
              SymbolGlyph($r('sys.symbol.picture'))
                .fontSize(16).maxFontScale(1)
                .fontColor([AppTheme.TEXT_MUTED])
            }
            .layoutWeight(3)
            .height(50)
            .borderRadius(10)
            .backgroundColor(AppTheme.SURFACE_MUTED)
            .justifyContent(FlexAlign.Center)
            .alignItems(VerticalAlign.Center)
          }
          .width('100%')
        } else {
          Row({ space: 6 }) {
            Row() {
              SymbolGlyph($r('sys.symbol.picture'))
                .fontSize(16).maxFontScale(1)
                .fontColor([AppTheme.ACCENT])
            }
            .layoutWeight(1)
            .height(50)
            .borderRadius(9)
            .backgroundColor(AppTheme.ACCENT_LIGHT)
            .justifyContent(FlexAlign.Center)
            .alignItems(VerticalAlign.Center)

            Row() {
              SymbolGlyph($r('sys.symbol.picture'))
                .fontSize(16).maxFontScale(1)
                .fontColor([AppTheme.TEXT_SUB])
            }
            .layoutWeight(1)
            .height(50)
            .borderRadius(9)
            .backgroundColor(AppTheme.SURFACE_MUTED)
            .justifyContent(FlexAlign.Center)
            .alignItems(VerticalAlign.Center)

            Row() {
              SymbolGlyph($r('sys.symbol.picture'))
                .fontSize(16).maxFontScale(1)
                .fontColor([AppTheme.TEXT_MUTED])
            }
            .layoutWeight(1)
            .height(50)
            .borderRadius(9)
            .backgroundColor(AppTheme.SURFACE_MUTED)
            .justifyContent(FlexAlign.Center)
            .alignItems(VerticalAlign.Center)
          }
          .width('100%')
        }
      }
      .width('100%')
      .padding(12)
      .borderRadius(14)
      .backgroundColor(AppTheme.CARD)
    }
    .width('100%')
    .padding(10)
    .borderRadius(SettingsLayout.CARD_RADIUS)
    .backgroundColor(AppTheme.SURFACE_MUTED)
  }
}
