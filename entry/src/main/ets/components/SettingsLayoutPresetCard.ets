/** 布局页一键风格预设条与默认恢复逻辑。 */
import { common } from '@kit.AbilityKit';
import { DEFAULT_FEED_CARD_STYLE, FeedCardStyle } from '../common/appearance/FeedCardStyle';
import { feedCardStyleStore } from '../common/appearance/FeedCardStyleStore';
import { DEFAULT_THREAD_DETAIL_STYLE } from '../common/appearance/ThreadDetailStyle';
import { threadDetailStyleStore } from '../common/appearance/ThreadDetailStyleStore';
import { followLayoutStore } from '../common/appearance/FollowLayoutStore';
import { HomeNavigationPart, homeNavigationHideStore } from '../common/appearance/HomeNavigationHideStore';
import { DEFAULT_HOME_TOP_NAV_STYLE, HomeTopNavStyle } from '../common/appearance/HomeTopNavStyle';
import { homeTopNavStore } from '../common/appearance/HomeTopNavStore';
import { SettingsLayout } from '../common/appearance/SettingsLayout';
import { ForumTabsStyle, smartReachStore } from '../common/appearance/SmartReachStore';
import { DEFAULT_ACTION_BAR_STYLE, ThreadActionBarStyle } from '../common/appearance/ThreadActionBarStyle';
import { threadActionBarStore } from '../common/appearance/ThreadActionBarStore';
import { visualThemeStore } from '../common/appearance/VisualThemeStore';
import { AppTheme } from '../theme/Theme';
import { SettingsCard } from './SettingsComponents';

export interface LayoutPresetSpec {
  key: string;
  title: string;
  subtitle: string;
  feedCard: FeedCardStyle;
  topNav: HomeTopNavStyle;
  actionBar: ThreadActionBarStyle;
  forumTabs: ForumTabsStyle;
}

export const LAYOUT_PRESETS: LayoutPresetSpec[] = [
  {
    key: 'classic_harmony',
    title: '默认均衡',
    subtitle: '分组 · 杂志大字号',
    feedCard: FeedCardStyle.GROUPED_CARD,
    topNav: HomeTopNavStyle.EDITORIAL,
    actionBar: ThreadActionBarStyle.SPLIT_IMMERSIVE,
    forumTabs: ForumTabsStyle.FLOATING
  },
  {
    key: 'apple_minimal',
    title: '极简舒展',
    subtitle: '居中微岛 · 长胶囊',
    feedCard: FeedCardStyle.GROUPED_CARD,
    topNav: HomeTopNavStyle.BALANCED_ISLAND,
    actionBar: ThreadActionBarStyle.SPLIT_IMMERSIVE,
    forumTabs: ForumTabsStyle.BAR_CAPSULE
  },
  {
    key: 'dense_compact',
    title: '高密紧凑',
    subtitle: '通栏 · 大标题下拉',
    feedCard: FeedCardStyle.FULL_BLEED_LIST,
    topNav: HomeTopNavStyle.HERO_DROPDOWN,
    actionBar: ThreadActionBarStyle.POPUP,
    forumTabs: ForumTabsStyle.STICKY
  }
];

/** 一键还原「布局」全部分组为推荐默认值。 */
export async function resetNavigationLayoutDefaults(context: common.UIAbilityContext): Promise<void> {
  await Promise.all([
    homeTopNavStore.setStyle(DEFAULT_HOME_TOP_NAV_STYLE, context),
    feedCardStyleStore.setStyle(DEFAULT_FEED_CARD_STYLE, context),
    threadDetailStyleStore.setStyle(DEFAULT_THREAD_DETAIL_STYLE, context),
    threadActionBarStore.setStyle(DEFAULT_ACTION_BAR_STYLE, context),
    smartReachStore.setForumTitlePillEnabled(true, context),
    smartReachStore.setForumTabsStyle(ForumTabsStyle.FLOATING, context),
    smartReachStore.setHomeComposeVisible(true, context),
    smartReachStore.setForumRefreshVisible(true, context),
    followLayoutStore.setShowRecentForums(true, context),
    homeNavigationHideStore.set(HomeNavigationPart.TOP, true, context),
    homeNavigationHideStore.set(HomeNavigationPart.BOTTOM, true, context),
    homeNavigationHideStore.set(HomeNavigationPart.STATUS, false, context)
  ]);
}

@ComponentV2
export struct SettingsLayoutPresetCard {
  @Event onApplied: (presetKey: string) => void = (_presetKey: string): void => {};

  private isActive(preset: LayoutPresetSpec): boolean {
    if (visualThemeStore.isPaper) {
      return false;
    }
    return feedCardStyleStore.style === preset.feedCard
      && homeTopNavStore.style === preset.topNav
      && threadActionBarStore.style === preset.actionBar
      && smartReachStore.forumTabsStyle === preset.forumTabs;
  }

  private applyPreset(preset: LayoutPresetSpec): void {
    if (visualThemeStore.isPaper) {
      return;
    }
    const context: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
    void this.commitPreset(preset, context);
  }

  private async commitPreset(preset: LayoutPresetSpec, context: common.UIAbilityContext): Promise<void> {
    try {
      await feedCardStyleStore.setStyle(preset.feedCard, context);
      await homeTopNavStore.setStyle(preset.topNav, context);
      await threadActionBarStore.setStyle(preset.actionBar, context);
      // 经典贴顶分类栏在顶栏吧名胶囊开启时受互斥约束，套用「高密紧凑」需先自动关闭顶栏吧名胶囊。
      if (preset.forumTabs === ForumTabsStyle.STICKY && smartReachStore.forumTitlePillEnabled) {
        await smartReachStore.setForumTitlePillEnabled(false, context);
      }
      await smartReachStore.setForumTabsStyle(preset.forumTabs, context);
      this.onApplied(preset.key);
      try {
        this.getUIContext().getPromptAction().showToast({ message: `已切换至「${preset.title}」预设`, duration: 1500 });
      } catch (_) {}
    } catch (error) {
      const msg: string = error instanceof Error ? error.message : '预设应用失败，请重试';
      try {
        this.getUIContext().getPromptAction().showToast({ message: msg, duration: 1800 });
      } catch (_) {}
    }
  }

  @Builder
  private PresetWireframe(preset: LayoutPresetSpec, active: boolean) {
    Column({ space: 3 }) {
      if (preset.topNav === HomeTopNavStyle.OFFICIAL_DUAL_ROW) {
        Row()
          .width('100%')
          .height(5)
          .borderRadius(2.5)
          .backgroundColor(active ? AppTheme.ACCENT : AppTheme.TEXT_MUTED)
          .opacity(active ? 0.55 : 0.32)
        Row({ space: 3 }) {
          Row().width(14).height(3).borderRadius(1.5)
            .backgroundColor(active ? AppTheme.ACCENT : AppTheme.TEXT_MUTED).opacity(active ? 0.7 : 0.4)
          Row().width(10).height(3).borderRadius(1.5)
            .backgroundColor(AppTheme.TEXT_MUTED).opacity(0.25)
        }
        .width('100%')
      } else {
        Row({ space: 3 }) {
          Row().layoutWeight(1).height(6).borderRadius(3)
            .backgroundColor(active ? AppTheme.ACCENT : AppTheme.TEXT_MUTED).opacity(active ? 0.55 : 0.34)
        }
        .width('100%')
      }

      if (preset.feedCard === FeedCardStyle.GROUPED_CARD) {
        Column({ space: 3 }) {
          Row().width('100%').height(8).borderRadius(3)
            .backgroundColor(AppTheme.CARD)
            .border({ width: 0.5, color: active ? AppTheme.ACCENT : AppTheme.DIVIDER })
          Row().width('100%').height(8).borderRadius(3)
            .backgroundColor(AppTheme.CARD)
            .border({ width: 0.5, color: active ? AppTheme.ACCENT : AppTheme.DIVIDER })
        }
        .width('100%')
        .margin({ top: 1 })
      } else {
        Column({ space: 0 }) {
          Row().width('100%').height(6).backgroundColor(AppTheme.CARD)
          Divider().color(active ? AppTheme.ACCENT : AppTheme.DIVIDER).strokeWidth(0.5).opacity(0.5)
          Row().width('100%').height(6).backgroundColor(AppTheme.CARD)
          Divider().color(active ? AppTheme.ACCENT : AppTheme.DIVIDER).strokeWidth(0.5).opacity(0.5)
          Row().width('100%').height(6).backgroundColor(AppTheme.CARD)
        }
        .width('100%')
        .borderRadius(3)
        .clip(true)
        .margin({ top: 1 })
      }
    }
    .width('100%')
    .height(34)
    .justifyContent(FlexAlign.Start)
  }

  @Builder
  private PresetTile(preset: LayoutPresetSpec) {
    Column({ space: 6 }) {
      Row() {
        this.PresetWireframe(preset, this.isActive(preset))
      }
      .width('100%')

      Row({ space: 3 }) {
        Text(preset.title)
          .fontSize(13)
          .fontWeight(this.isActive(preset) ? FontWeight.Medium : FontWeight.Regular)
          .fontColor(this.isActive(preset) ? AppTheme.ACCENT : AppTheme.TEXT_MAIN)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
        if (this.isActive(preset)) {
          SymbolGlyph($r('sys.symbol.checkmark_circle_fill'))
            .fontSize(14).maxFontScale(1)
            .fontColor([AppTheme.ACCENT])
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Text(preset.subtitle)
        .fontSize(11)
        .fontColor(AppTheme.NOTE_TEXT)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
    }
    .layoutWeight(1)
    .padding({ left: 9, right: 9, top: 9, bottom: 9 })
    .borderRadius(12)
    .backgroundColor(this.isActive(preset) ? AppTheme.ACCENT_LIGHT : AppTheme.SURFACE_MUTED)
    .border({
      width: this.isActive(preset) ? 1.5 : 1,
      color: this.isActive(preset) ? AppTheme.ACCENT : Color.Transparent
    })
    .enabled(!visualThemeStore.isPaper)
    .opacity(visualThemeStore.isPaper ? 0.45 : 1)
    .onClick((): void => {
      this.applyPreset(preset);
    })
    .id(`settings-layout-preset-${preset.key}`)
  }

  @Builder
  private CardBody() {
    Column({ space: 10 }) {
      Row() {
        Text('一键布局预设')
          .fontSize(SettingsLayout.SUB_SIZE)
          .fontWeight(FontWeight.Medium)
          .fontColor(AppTheme.NOTE_TEXT)
          .layoutWeight(1)
        if (visualThemeStore.isPaper) {
          Text('纸境专属版式')
            .fontSize(11)
            .fontColor(AppTheme.NOTE_TEXT)
            .padding({ left: 7, right: 7, top: 2, bottom: 2 })
            .borderRadius(6)
            .backgroundColor(AppTheme.SURFACE_MUTED)
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Row({ space: 8 }) {
        ForEach(LAYOUT_PRESETS, (preset: LayoutPresetSpec) => {
          this.PresetTile(preset)
        }, (preset: LayoutPresetSpec) =>
          `${preset.key}_${this.isActive(preset) ? 1 : 0}_${visualThemeStore.isPaper ? 1 : 0}`)
      }
      .width('100%')

      if (visualThemeStore.isPaper) {
        Text('敦煌纸境使用专属版式，切换其他视觉主题后可一键套用布局预设。')
          .fontSize(12)
          .fontColor(AppTheme.NOTE_TEXT)
          .lineHeight(17)
          .width('100%')
      }
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 12, bottom: 12 })
  }

  build() {
    SettingsCard({
      content: (): void => {
        this.CardBody();
      }
    })
  }
}
