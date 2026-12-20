/** 设置页统一实时预览舞台与可视化控件：外观舞台、三场景布局舞台、字号滑块与真实语音条预览。 */
import { common } from '@kit.AbilityKit';
import {
  FONT_SIZE_BASE, FONT_SIZE_MAX, FONT_SIZE_MIN, FontSizePref, fontSizeScaleOf
} from '../common/appearance/FontSizeScale';
import { fontScaleStore } from '../common/appearance/FontSizeScaleStore';
import { HomeTopNavStyle, OFFICIAL_DUAL_ROW_HEIGHT, homeDualRowHeight } from '../common/appearance/HomeTopNavStyle';
import { homeTopNavStore } from '../common/appearance/HomeTopNavStore';
import { motionConfig, sliderMaterial } from '../common/appearance/MotionPolicy';
import { haptics } from '../common/appearance/Haptics';
import { SettingsLayout } from '../common/appearance/SettingsLayout';
import { smartReachStore } from '../common/appearance/SmartReachStore';
import { ThreadActionBarStyle } from '../common/appearance/ThreadActionBarStyle';
import { threadActionBarStore } from '../common/appearance/ThreadActionBarStore';
import { PaperLayout } from '../common/appearance/VisualTheme';
import { visualThemeStore } from '../common/appearance/VisualThemeStore';
import { VoiceClip } from '../model/VoiceClip';
import { AppTheme, DetailTheme } from '../theme/Theme';
import { feedCardStyleStore } from '../common/appearance/FeedCardStyleStore';
import { threadDetailStyleStore } from '../common/appearance/ThreadDetailStyleStore';
import { ForumLevelBadge } from './ForumLevelBadge';
import { RoleBadge } from './RoleBadge';
import { ThreadAuthorBadge } from './ThreadAuthorBadge';
import { RoleBadgeKind } from '../common/appearance/RoleBadgeDesign';
import { UserGrowthBadge } from './UserGrowthBadge';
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
              UserGrowthBadge({ level: 12 })
              ForumLevelBadge({ level: 8, levelName: '核心会员' })
              ThreadAuthorBadge()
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

        Text('切换主题风格、深浅模式、文字大小或等级图标样式时，此处会同步还原真实帖子观感。')
          .fontSize(14 * this.fontScale())
          .fontColor(AppTheme.TEXT_SUB)
          .lineHeight(20 * this.fontScale())
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
          .animation(motionConfig.standardParam(120))

        Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center }) {
          Row() { UserGrowthBadge({ level: 0 }) }.margin({ right: 5, bottom: 4 })
          Row() { UserGrowthBadge({ level: 3 }) }.margin({ right: 5, bottom: 4 })
          Row() { UserGrowthBadge({ level: 8 }) }.margin({ right: 5, bottom: 4 })
          Row() { UserGrowthBadge({ level: 16 }) }.margin({ right: 8, bottom: 4 })
          Row() { ForumLevelBadge({ level: 2 }) }.margin({ right: 5, bottom: 4 })
          Row() { ForumLevelBadge({ level: 13 }) }.margin({ right: 5, bottom: 4 })
          Row() { ForumLevelBadge({ level: 17 }) }.margin({ right: 8, bottom: 4 })
          Row() { RoleBadge({ kind: RoleBadgeKind.THREAD_AUTHOR }) }.margin({ right: 5, bottom: 4 })
          Row() { RoleBadge({ kind: RoleBadgeKind.FORUM_OWNER }) }.margin({ right: 5, bottom: 4 })
          Row() { RoleBadge({ kind: RoleBadgeKind.FORUM_ADMIN }) }.margin({ right: 5, bottom: 4 })
          Row() { RoleBadge({ kind: RoleBadgeKind.FORUM_STAFF }) }.margin({ bottom: 4 })
        }
        .width('100%')

        Row() {
          Text('# 贴吧Ark')
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(DetailTheme.ACCENT_DARK)
            .padding({ left: 8, right: 8, top: 3, bottom: 3 })
            .borderRadius(8)
            .backgroundColor(DetailTheme.ACCENT_LIGHT)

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
                .fontColor([AppTheme.EMPHASIS])
              Text('128')
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor(AppTheme.EMPHASIS)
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
        .accessibilityText('减小文字')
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
        .accessibilityText('增大文字')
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
            .fontColor([AppTheme.ON_ACCENT])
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

      // 吧页统一采用居中液态玻璃底栏（顶部上滑小白条）+ 边缘排序胶囊
      Stack({ alignContent: Alignment.Bottom }) {
        Column({ space: 3 }) {
          Row().width(18).height(2).borderRadius(1).backgroundColor(AppTheme.TEXT_MUTED).opacity(0.45)
          Row({ space: 4 }) {
            Text('热门').fontSize(11).fontWeight(FontWeight.Bold).fontColor(AppTheme.ACCENT)
              .padding({ left: 8, right: 8, top: 4, bottom: 4 }).borderRadius(12).backgroundColor('#14000000')
            Text('最新').fontSize(11).fontColor(AppTheme.TEXT_MAIN).padding({ left: 4, right: 4 })
            Text('精华').fontSize(11).fontColor(AppTheme.TEXT_MAIN).padding({ left: 4, right: 4 })
          }
          .height(30)
          .padding({ left: 4, right: 6 })
          .borderRadius(15)
          .backgroundColor(AppTheme.CARD)
          .border({ width: 0.5, color: AppTheme.DIVIDER })
          .shadow({ radius: 8, color: '#22000000', offsetX: 0, offsetY: 2 })
        }
        .alignItems(HorizontalAlign.Center)

        Row({ space: 2 }) {
          Text('回复').fontSize(10).fontWeight(FontWeight.Medium).fontColor(AppTheme.TEXT_MAIN)
          Text('⇅').fontSize(9).fontColor(AppTheme.TEXT_SUB)
        }
        .height(30)
        .padding({ left: 8, right: 8 })
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
        .borderRadius(15)
        .backgroundColor(AppTheme.CARD)
        .border({ width: 0.5, color: AppTheme.DIVIDER })
        .shadow({ radius: 8, color: '#22000000', offsetX: 0, offsetY: 2 })
        .position({ right: 10, bottom: 0 })
      }
      .width('100%')
      .height(38)
      .position({ left: 0, bottom: 10 })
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
        Row() {
          Row({ space: 8 }) {
            Row() {
              Column({ space: 3 }) {
                Text('发帖千百度 文明第一步')
                  .fontSize(12)
                  .fontColor(AppTheme.TEXT_MAIN)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                Row()
                  .width(120)
                  .height(2)
                  .borderRadius(1)
                  .linearGradient({
                    direction: GradientDirection.Right,
                    colors: [['#000000', 0.0], ['#FFFFFF', 1.0]]
                  })
              }
              .alignItems(HorizontalAlign.Start)
            }
            .layoutWeight(1)
            .padding({ left: 14 })
            .alignItems(VerticalAlign.Center)

            Row({ space: 12 }) {
              SymbolGlyph($r('sys.symbol.message')).fontSize(16).maxFontScale(1).fontColor([AppTheme.TEXT_MAIN])
              SymbolGlyph($r('sys.symbol.hand_thumbsup')).fontSize(16).maxFontScale(1).fontColor([AppTheme.TEXT_MAIN])
              SymbolGlyph($r('sys.symbol.star')).fontSize(16).maxFontScale(1).fontColor([AppTheme.TEXT_MAIN])
            }
            .flexShrink(0)
            .alignItems(VerticalAlign.Center)
          }
          .width('100%')
          .height(42)
          .padding({ left: 14, right: 12 })
          .borderRadius(21)
          .backgroundColor(AppTheme.CARD)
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
        // 1:1 还原 ThreadDetail.SplitImmersiveActionBar：一体化单胶囊底栏（左侧评论引导 + 右侧三操作）。
        Row() {
          Row({ space: 8 }) {
            Row() {
              Column({ space: 3 }) {
                Text('发帖千百度 文明第一步')
                  .fontSize(12)
                  .fontColor(AppTheme.TEXT_MAIN)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                Row()
                  .width(120)
                  .height(2)
                  .borderRadius(1)
                  .linearGradient({
                    direction: GradientDirection.Right,
                    colors: [['#000000', 0.0], ['#FFFFFF', 1.0]]
                  })
              }
              .alignItems(HorizontalAlign.Start)
            }
            .layoutWeight(1)
            .padding({ left: 14 })
            .alignItems(VerticalAlign.Center)

            Row({ space: 12 }) {
              SymbolGlyph($r('sys.symbol.message')).fontSize(16).maxFontScale(1).fontColor([AppTheme.TEXT_MAIN])
              SymbolGlyph($r('sys.symbol.hand_thumbsup')).fontSize(16).maxFontScale(1).fontColor([AppTheme.TEXT_MAIN])
              SymbolGlyph($r('sys.symbol.star')).fontSize(16).maxFontScale(1).fontColor([AppTheme.TEXT_MAIN])
            }
            .flexShrink(0)
            .alignItems(VerticalAlign.Center)
          }
          .width('100%')
          .height(42)
          .padding({ left: 14, right: 12 })
          .borderRadius(21)
          .backgroundColor(AppTheme.CARD)
          .border({ width: 0.5, color: AppTheme.DIVIDER })
          .shadow({ radius: 10, color: '#1E000000', offsetX: 0, offsetY: 2 })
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
        Text('文字大小')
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
