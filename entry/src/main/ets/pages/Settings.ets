/**
 * 设置页：搜索、分组首页、可视化子页与选项菜单。
 * 信息结构来自 SettingsModel，尺寸来自 SettingsLayout，颜色读 AppTheme。
 */
import { common } from '@kit.AbilityKit';
import { pasteboard } from '@kit.BasicServicesKit';
import { FrameCallback, promptAction } from '@kit.ArkUI';
import { visualThemeStore } from '../common/appearance/VisualThemeStore';
import { visualThemeLabel } from '../common/appearance/VisualTheme';
import { ALL_FEED_CARD_STYLES, FeedCardStyle, feedCardStyleLabel } from '../common/appearance/FeedCardStyle';
import { feedCardStyleStore } from '../common/appearance/FeedCardStyleStore';
import {
  ALL_THREAD_DETAIL_STYLES, ThreadDetailStyle, threadDetailStyleLabel
} from '../common/appearance/ThreadDetailStyle';
import { threadDetailStyleStore } from '../common/appearance/ThreadDetailStyleStore';
import { forumLevelStore } from '../common/appearance/ForumLevelStore';
import { forumDefaultTabStore } from '../common/appearance/ForumDefaultTabStore';
import { ForumDefaultTab, forumDefaultTabLabel } from '../model/ForumDefaultTab';
import { AvatarEditVM } from '../viewmodel/AvatarEditVM';
import { CacheStatsVM } from '../viewmodel/CacheStatsVM';
import { AvatarCropPage } from '../components/AvatarCropPage';
import { AvatarCrop } from '../model/AvatarUpload';
import { authSession } from '../auth/AuthSession';
import { ForegroundRefresh, foregroundRefresh } from '../viewmodel/ForegroundRefresh';
import { StoreResult } from '../auth/AuthStore';
import { AppTheme } from '../theme/Theme';
import { GlassBackButton } from '../components/GlassBackButton';
import { GlassCircleButton } from '../components/GlassCircleButton';
import { GlassPillButton } from '../components/GlassPillButton';
import { SearchField } from '../components/SearchField';
import { ForbiddenForumsVM } from '../viewmodel/ForbiddenForumsVM';
import { BlacklistVM } from '../viewmodel/BlacklistVM';
import { MessageSettingsVM } from '../viewmodel/MessageSettingsVM';
import {
  messageMaskLabel, messageMaskOptionIndex, messageMaskOptionLabels, messageMaskOptionValue
} from '../model/MessageSettings';
import { PrivacySettingsVM } from '../viewmodel/PrivacySettingsVM';
import {
  AccountPrivacyField, accountPrivacyOptionIndex, accountPrivacyOptionLabels, accountPrivacyOptionValue
} from '../model/AccountPrivacy';
import { STATUS_BAR_FALLBACK_VP, readStatusBarVp } from '../utils/SafeArea';
import { materialAdapter } from '../common/material/MaterialAdapter';
import { materialManager } from '../common/material/MaterialManager';
import { topBarBlurStore } from '../common/appearance/TopBarBlurStore';
import { ForumLinearBlurParams, resolveLinearTopBarBlur } from '../common/appearance/TopBarBlurStyleBuilder';
import { topBarBlurSummary } from '../model/TopBarBlur';
import { TopBarBlurPane } from '../components/TopBarBlurPane';
import { ImmersiveMaterialPane } from '../components/ImmersiveMaterialPane';
import { MotionSettingsPane } from '../components/MotionSettingsPane';
import { motionConfig, motionDisclosureTransition } from '../common/appearance/MotionPolicy';
import { motionStore } from '../common/appearance/MotionStore';
import {
  ALL_SPLASH_STYLES, SplashAnimationStyle, splashAnimationStore, splashStyleLabel
} from '../common/appearance/SplashAnimationStore';
import { ALL_HDS_LEVELS, hdsLevelLabel } from '../common/material/MaterialStrength';
import { MessageSettingsPane } from '../components/MessageSettingsPane';
import { OfficialMessagesPane } from '../components/OfficialMessagesPane';
import { TailsPane } from '../components/TailsPane';
import { ForbiddenForumsPane } from '../components/ForbiddenForumsPane';
import { BlacklistPane } from '../components/BlacklistPane';
import { BlockManagePane } from '../components/BlockManagePane';
import { ImageWatermarkPane } from '../components/ImageWatermarkPane';
import { PrivacyMarksPane } from '../components/PrivacyMarksPane';
import { AccountTiebaStatusPane } from '../components/AccountTiebaStatusPane';
import { AppPermissionsPane } from '../components/AppPermissionsPane';
import { AccountSwitcherCard } from '../components/AccountSwitcherPane';
import { ALL_MODES, MaterialMode, MaterialSlot, modeLabel } from '../common/material/MaterialConfig';
import {
  ALL_ACTION_BAR_STYLES, ThreadActionBarStyle, actionBarStyleLabel
} from '../common/appearance/ThreadActionBarStyle';
import {
  ALL_HOME_TOP_NAV_OPTIONS, HomeTopNavOption, HomeTopNavStyle, homeTopNavOptionIndexOf,
  homeTopNavStyleLabel
} from '../common/appearance/HomeTopNavStyle';
import { homeTopNavStore } from '../common/appearance/HomeTopNavStore';
import { homeFollowTabStore } from '../common/appearance/HomeFollowTabStore';
import { HomeNavigationPart, homeNavigationHideStore } from '../common/appearance/HomeNavigationHideStore';
import { imageLoadStore } from '../common/appearance/ImageLoadStore';
import {
  ALL_GIF_AUTO_PLAYS, ALL_IMAGE_QUALITIES, GifAutoPlay, ImageQuality,
  gifAutoPlayLabel, imageQualityLabel
} from '../model/ImageLoadPolicy';
import { imageLayoutStore } from '../common/appearance/ImageLayoutStore';
import { ImageLayoutMode, imageLayoutLabel } from '../model/ImageLayout';
import { voicePlayerStyleStore } from '../common/appearance/VoicePlayerStyleStore';
import { ALL_VOICE_PLAYER_STYLES, VoicePlayerStyle, voicePlayerStyleLabel } from '../model/VoicePlayerStyle';
import { superResolutionStore } from '../common/appearance/SuperResolutionStore';
import { longImageMinimapStore } from '../common/appearance/LongImageMinimapStore';
import { followLayoutStore } from '../common/appearance/FollowLayoutStore';
import { smartReachStore, SmartReachStore, ForumTabsStyle } from '../common/appearance/SmartReachStore';
import { signStrategyStore } from '../common/appearance/SignStrategyStore';
import {
  CachePhase, cachePhaseAmountLabel, cachePhaseCanClear, cacheResultLines
} from '../model/CacheClean';
import { ClearResult } from '../utils/CacheCleaner';
import { clearApplicationCache } from '../utils/ApplicationCache';
import { videoPlayback } from '../viewmodel/VideoPlaybackVM';
import { voicePlayback } from '../viewmodel/VoicePlaybackVM';
import { threadActionBarStore } from '../common/appearance/ThreadActionBarStore';
import {
  ALL_THEME_MODE_PREFS, ThemeModePref, themeModeLabel
} from '../common/appearance/ThemeMode';
import { themeModeStore } from '../common/appearance/ThemeModeStore';
import {
  ALL_FONT_SIZE_PREFS, FontSizePref, fontSizeLabel
} from '../common/appearance/FontSizeScale';
import { fontScaleStore } from '../common/appearance/FontSizeScaleStore';
import { appIconLabel } from '../model/AppIcon';
import { appIconPreviewResource, appIconStore } from '../common/appearance/AppIconStore';
import { AppIconPane } from '../components/AppIconPane';
import { SettingsLayout } from '../common/appearance/SettingsLayout';
import {
  SettingsChangelogPane, SettingsDataUsePane, SettingsDisclaimerPane, SettingsFeedbackPane,
  SettingsThirdPartyLibsPane, SettingsVersionPane
} from '../components/SettingsAboutPanes';
import { GITHUB_ISSUES_URL, GITHUB_REPO_URL, SupportGroup, ThirdPartyLibrary } from '../model/AboutInfo';
import {
  SettingsAppearanceStage, SettingsBrowsingStage, SettingsFontSizeSheet, SettingsInlineFontSizeCard,
  SettingsLayoutStage, SettingsStickyStageHost, SettingsThemeSwatchCard, SettingsVoiceStylePreview
} from '../components/SettingsPreviewPanes';
import { SettingsAccountCard } from '../components/SettingsAccountCard';
import { resetNavigationLayoutDefaults } from '../components/SettingsLayoutPresetCard';
import { windowBreakpoint } from '../common/appearance/WindowBreakpointStore';
import { portraitUrl } from '../model/ThreadDetail';
import {
  SettingsActionRow, SettingsActionTone, SettingsCard, SettingsEntryRow, SettingsFooter,
  SettingsGroupTitle, SettingsInfoRow, SettingsNote, SettingsOptionRow, SettingsSegmentRow,
  SettingsStatusKind, SettingsStatusLine, SettingsSwitchRow
} from '../components/SettingsComponents';
import { AvatarComponent } from '../components/AvatarComponent';
import {
  SETTINGS_ACTION_LOGIN, SETTINGS_ACTION_LOGOUT, SETTINGS_APP_VERSION, SETTINGS_VERSION_CODE,
  SettingsEntry, SettingsEntryKind, SettingsGroup, SettingsOptionItem, SettingsPane,
  SettingsPanePresentation, SettingsSearchItem, SettingsState, buildOptions,
  buildSettingsCategoryEntries, buildSettingsGroups, searchSettingsItems, settingsEntryRenderKey,
  settingsGroupRenderKey, settingsPageTitle, settingsPanePresentation, settingsParentPane
} from '../model/SettingsModel';

const PANE_ENTRY_DISTANCE: number = 18;
const PANE_ENTRY_DURATION: number = 180;
const ALL_FORUM_TABS_STYLES: ForumTabsStyle[] = [
  ForumTabsStyle.STICKY,
  ForumTabsStyle.CAPSULE,
  ForumTabsStyle.BAR_CAPSULE,
  ForumTabsStyle.FLOATING,
  ForumTabsStyle.BOTTOM_GLASS
];
const FORUM_TABS_STYLE_LABELS: string[] = ['经典', '胶囊', '长胶囊', '悬浮', '底栏玻璃'];

function forumTabsStyleLabel(style: ForumTabsStyle): string {
  const idx: number = ALL_FORUM_TABS_STYLES.indexOf(style);
  return idx >= 0 ? FORUM_TABS_STYLE_LABELS[idx] : '悬浮';
}
const SIGN_STRATEGY_LABELS: string[] = ['逐个签到', '官方签到', '混合签到'];
const DARK_MODE_SEGMENT_LABELS: string[] = ['跟随系统', '浅色', '深色'];

class SettingsPaneFrame extends FrameCallback {
  private ready: () => void;
  constructor(ready: () => void) { super(); this.ready = ready; }
  onIdle(_timeLeft: number): void { this.ready(); }
}

@Entry
@ComponentV2
struct SettingsPage {
  @Local smartReach: SmartReachStore = smartReachStore;
  @Local pageVisible: boolean = false;
  @Local foreground: ForegroundRefresh = foregroundRefresh;
  private foregroundRevision: number = foregroundRefresh.revision;

  @Monitor('foreground.revision', 'pageVisible')
  onForegroundRefresh(): void {
    if (!this.pageVisible || this.cropOpen || this.foregroundRevision === this.foreground.revision) { return; }
    this.foregroundRevision = this.foreground.revision;
    if (this.pane === SettingsPane.NONE || this.pane === SettingsPane.ACCOUNT) {
      void this.foreground.refreshAvatar(this.getUIContext().getHostContext() as common.UIAbilityContext);
    }
  }

  @Local statusBarH: number = STATUS_BAR_FALLBACK_VP;
  @Local pane: SettingsPane = SettingsPane.NONE;
  @Local paneOffset: number = 0;
  @Local paneOpacity: number = 1;
  private paneMotionVersion: number = 0;

  @Local searchQuery: string = '';
  @Local searchOpen: boolean = false;

  @Computed
  get searchResults(): SettingsSearchItem[] {
    return searchSettingsItems(this.searchQuery);
  }
  @Local layoutPreviewScene: number = 0;
  @Local avatarVm: AvatarEditVM = new AvatarEditVM();
  @Local privacyVm: PrivacySettingsVM = new PrivacySettingsVM();
  @Local messageVm: MessageSettingsVM = new MessageSettingsVM();
  @Local cropOpen: boolean = false;
  @Local popupKey: string = '';
  @Local popupPane: SettingsPane = SettingsPane.NONE;
  @Local fontSheetOpen: boolean = false;

  @Local cacheStats: CacheStatsVM = new CacheStatsVM();
  @Local lastCleared: number = 0;
  @Local lastFailed: number = 0;
  @Local lastFreedBytes: number = 0;
  @Local cacheBusy: boolean = false;

  private directEntryPane: SettingsPane = SettingsPane.NONE;

  aboutToAppear(): void {
    const context: common.UIAbilityContext =
      this.getUIContext().getHostContext() as common.UIAbilityContext;
    readStatusBarVp(context).then((vp: number) => {
      this.statusBarH = vp;
    }).catch(() => {});
    try {
      const params = this.getUIContext().getRouter().getParams() as Record<string, Object> | undefined;
      if (params !== undefined && typeof params['pane'] === 'number') {
        const target: SettingsPane = params['pane'] as SettingsPane;
        if (target !== SettingsPane.NONE) {
          this.pane = target;
          this.directEntryPane = target;
          if (target === SettingsPane.ABOUT) {
            void appIconStore.refresh();
          }
        }
      }
    } catch (_) {}
  }

  onPageShow(): void {
    this.pageVisible = true;
    this.refreshCacheStats();
    if ((this.pane === SettingsPane.NONE || this.pane === SettingsPane.ACCOUNT) &&
      authSession.isLoggedIn()) {
      void this.foreground.refreshAvatar(
        this.getUIContext().getHostContext() as common.UIAbilityContext);
    }
    if (this.pane === SettingsPane.APP_PERMISSIONS) {
      this.paneRefreshSeq += 1;
    }
    if (this.pane === SettingsPane.PRIVACY_SETTINGS) {
      const ctx: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
      void this.privacyVm.load(ctx);
      void this.messageVm.load(ctx);
    }
  }

  aboutToDisappear(): void {
    this.leavePage();
    this.avatarVm.dispose();
    this.cacheStats.dispose();
    this.forbiddenVm.dispose();
    this.blacklistVm.dispose();
    this.privacyVm.dispose();
    this.messageVm.dispose();
  }

  onPageHide(): void {
    this.leavePage();
  }

  private leavePage(): void {
    this.pageVisible = false;
    this.finishPaneEntry();
  }

  onBackPress(): boolean {
    if (this.pane === SettingsPane.FORBIDDEN_FORUMS && this.forbiddenVm.executing) {
      this.forbiddenVm.requestStop(); return true;
    }
    if (this.pane === SettingsPane.FORBIDDEN_FORUMS && this.forbiddenVm.selecting && !this.forbiddenVm.actionBusy) {
      this.forbiddenVm.toggleSelection(); return true;
    }
    if (this.pane === SettingsPane.BLOCK_MANAGE && this.blacklistVm.executing) {
      this.blacklistVm.requestStop(); return true;
    }
    if (this.pane === SettingsPane.BLOCK_MANAGE && this.blacklistVm.selecting && !this.blacklistVm.actionBusy) {
      this.blacklistVm.toggleSelection(); return true;
    }
    if (this.cropOpen) {
      this.cropOpen = false;
      return true;
    }
    if (this.pane !== SettingsPane.NONE) {
      if (this.directEntryPane !== SettingsPane.NONE && this.pane === this.directEntryPane) {
        return false;
      }
      this.leaveToParent();
      return true;
    }
    if (this.searchOpen || this.searchQuery.length > 0) {
      try { this.getUIContext().getFocusController().clearFocus(); } catch (_) {}
      this.searchQuery = '';
      this.searchOpen = false;
      return true;
    }
    return false;
  }

  private signStrategyLabel(): string {
    if (signStrategyStore.strategy === 2) { return SIGN_STRATEGY_LABELS[2]; }
    if (signStrategyStore.strategy === 1) { return SIGN_STRATEGY_LABELS[1]; }
    return SIGN_STRATEGY_LABELS[0];
  }

  private messageMaskDisplayValue(): string {
    if (!authSession.isLoggedIn()) { return '未登录'; }
    if (this.messageVm.pending) { return '正在保存…'; }
    if (this.messageVm.loading && this.messageVm.data.maskType < 0) { return '正在读取…'; }
    return messageMaskLabel(this.messageVm.data.maskType);
  }

  private state(): SettingsState {
    return {
      loggedIn: authSession.snapshot.isLoggedIn(),
      visualThemeLabel: visualThemeLabel(visualThemeStore.theme),
      materialLabel: modeLabel(materialManager.mode),
      hdsMaterialLabel: hdsLevelLabel(materialManager.hdsLevel),
      immersiveMaterialLabel: materialAdapter.summary(),
      topBarBlurLabel: topBarBlurSummary(topBarBlurStore.snapshot()),
      actionBarLabel: actionBarStyleLabel(threadActionBarStore.style),
      feedCardStyleLabel: feedCardStyleLabel(feedCardStyleStore.style),
      threadDetailStyleLabel: threadDetailStyleLabel(threadDetailStyleStore.style),
      topNavLabel: homeTopNavStyleLabel(homeTopNavStore.style),
      darkModeLabel: themeModeLabel(themeModeStore.pref),
      fontLabel: fontSizeLabel(fontScaleStore.pref),
      appIconLabel: appIconLabel(appIconStore.currentName),
      forumDefaultTabLabel: forumDefaultTabLabel(forumDefaultTabStore.value),
      imageLayoutLabel: imageLayoutLabel(imageLayoutStore.mode),
      signStrategyLabel: this.signStrategyLabel(),
      splashStyleLabel: splashStyleLabel(splashAnimationStore.style),
      hideStatusBar: homeNavigationHideStore.hideStatusBar,
      hideTopNavigation: homeNavigationHideStore.hideTopNavigation,
      hideBottomNavigation: homeNavigationHideStore.hideBottomNavigation,
      imageQualityWifiLabel: imageQualityLabel(imageLoadStore.wifi),
      imageQualityMobileLabel: imageQualityLabel(imageLoadStore.mobile),
      gifAutoPlayLabel: gifAutoPlayLabel(imageLoadStore.gif),
      voicePlayerStyleLabel: voicePlayerStyleLabel(voicePlayerStyleStore.style),
      superResolution: superResolutionStore.enabled,
      longImageMinimap: longImageMinimapStore.enabled,
      smartReach: this.smartReach.enabled,
      homeComposeSmartReach: this.smartReach.homeComposeEnabled,
      homeComposeVisible: this.smartReach.homeComposeVisible,
      homeFollowTabVisible: homeFollowTabStore.visible,
      forumRefreshVisible: this.smartReach.forumRefreshVisible,
      followRecentVisible: followLayoutStore.showRecentForums,
      imageMenuSmartReach: this.smartReach.imageMenuEnabled,
      imageMenuLongPress: this.smartReach.imageMenuLongPress,
      forumTabsSmartReach: this.smartReach.forumTabsEnabled,
      forumSortSmartReach: this.smartReach.forumSortEnabled,
      forumTitlePillEnabled: this.smartReach.forumTitlePillEnabled,
      forumTabsStyle: this.smartReach.forumTabsStyle,
      forumTabsStyleLabel: forumTabsStyleLabel(this.smartReach.forumTabsStyle),
      forumTabsFloating: this.smartReach.forumTabsFloating,
      motionEnabled: !motionStore.isOff(),
      motionSummaryLabel: motionStore.summaryLabel(),
      privacyMessageLabel: this.messageMaskDisplayValue(),
      privacyFollowLabel: this.privacyVm.valueLabel('follow'),
      privacyLikeLabel: this.privacyVm.valueLabel('like'),
      privacyReplyLabel: this.privacyVm.valueLabel('reply'),
      cacheLabel: this.cacheStats.label(),
    };
  }

  private groups(): SettingsGroup[] {
    return buildSettingsGroups(this.state());
  }

  private entriesFor(pane: SettingsPane, keys: string[]): SettingsEntry[] {
    const all: SettingsEntry[] = buildSettingsCategoryEntries(pane, this.state());
    const result: SettingsEntry[] = [];
    for (let i: number = 0; i < keys.length; i++) {
      const targetKey: string = keys[i];
      for (let j: number = 0; j < all.length; j++) {
        if (all[j].key === targetKey) {
          result.push(all[j]);
          break;
        }
      }
    }
    return result;
  }

  private titleBarH(): number {
    return 56 + this.statusBarH;
  }

  @Local navGlass: number = 0;
  @Local scrollOffsetY: number = 0;
  @Local viewportHeight: number = 800;
  @Local paneRefreshSeq: number = 0;
  @Local forbiddenVm: ForbiddenForumsVM = new ForbiddenForumsVM();
  @Local forbiddenUnblockSeq: number = 0;
  @Local blacklistVm: BlacklistVM = new BlacklistVM();
  @Local blacklistUnblockSeq: number = 0;
  private scroller: Scroller = new Scroller();

  private resetScroll(): void {
    this.scroller.scrollTo({ xOffset: 0, yOffset: 0 });
    this.scrollOffsetY = 0;
    this.navGlass = 0;
  }

  private paneScrollY: Map<string, number> = new Map<string, number>();

  private rememberScroll(pane: SettingsPane): void {
    this.paneScrollY.set(String(pane), this.scroller.currentOffset().yOffset);
  }

  private navSeq: number = 0;

  private beginPaneEntry(direction: number): void {
    const version: number = ++this.paneMotionVersion;
    const isOff: boolean = motionConfig.isOff;
    const isFull: boolean = motionConfig.isFull;
    const context: UIContext = this.getUIContext();
    context.animateTo({ duration: 0, curve: Curve.Linear }, (): void => {
      this.paneOffset = isFull ? PANE_ENTRY_DISTANCE * direction : (isOff ? 0 : 8 * direction);
      this.paneOpacity = isOff ? 1 : 0.92;
    });
    if (isOff) { return; }
    context.postFrameCallback(new SettingsPaneFrame((): void => {
      if (!this.pageVisible || version !== this.paneMotionVersion) { return; }
      motionConfig.animate(context, motionConfig.standardParam(PANE_ENTRY_DURATION), (): void => {
        this.paneOffset = 0;
        this.paneOpacity = 1;
      });
    }));
  }

  private finishPaneEntry(): void {
    ++this.paneMotionVersion;
    this.getUIContext().animateTo({ duration: 0, curve: Curve.Linear }, (): void => {
      this.paneOffset = 0;
      this.paneOpacity = 1;
    });
  }

  private navigateTo(next: SettingsPane): void {
    if (next === SettingsPane.FORBIDDEN_FORUMS && this.pane !== next) {
      this.forbiddenVm = new ForbiddenForumsVM(); this.forbiddenUnblockSeq = 0;
    }
    if (next === SettingsPane.BLOCK_MANAGE && this.pane !== next) {
      this.blacklistVm = new BlacklistVM(); this.blacklistUnblockSeq = 0;
    }
    if (next === SettingsPane.PRIVACY_SETTINGS && this.pane !== next) {
      const ctx: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
      void this.privacyVm.load(ctx);
      void this.messageVm.load(ctx);
    }
    if ((next === SettingsPane.APPEARANCE || next === SettingsPane.APP_ICON || next === SettingsPane.ABOUT
      || next === SettingsPane.CHANGELOG) && this.pane !== next) {
      void appIconStore.refresh();
    }
    const from: SettingsPane = this.pane;
    if (from !== next) {
      this.rememberScroll(from);
    }
    this.navSeq += 1;
    this.pendingRestore = -1;
    this.paneScrollY.delete(String(next));
    this.searchOpen = false;
    this.pane = next;
    if (next === SettingsPane.ACCOUNT && from !== next && authSession.isLoggedIn()) {
      void this.foreground.refreshAvatar(
        this.getUIContext().getHostContext() as common.UIAbilityContext);
    }
    if (next === SettingsPane.CACHE) {
      this.refreshCacheStats();
    }
    this.resetScroll();
    if (from !== next) { this.beginPaneEntry(1); }
  }

  private updateNavGlass(): void {
    const offset: number = Math.max(0, this.scroller.currentOffset().yOffset);
    this.scrollOffsetY = offset;
    const span: number = SettingsLayout.NAV_GLASS_FULL - SettingsLayout.NAV_GLASS_START;
    const ratio: number = span > 0 ? (offset - SettingsLayout.NAV_GLASS_START) / span : 0;
    this.navGlass = Math.max(0, Math.min(1, ratio));
  }

  private topBarBlur(): ForumLinearBlurParams {
    return resolveLinearTopBarBlur(
      topBarBlurStore.snapshot(),
      true,
      this.scrollOffsetY,
      this.statusBarH,
      SettingsLayout.NAV_CONTENT_H,
      Math.max(400, this.viewportHeight)
    );
  }

  private hasStickyStage(): boolean {
    return this.pane === SettingsPane.APPEARANCE
      || this.pane === SettingsPane.NAVIGATION_LAYOUT
      || this.pane === SettingsPane.BROWSING;
  }

  private topBarBlurRadius(): number {
    return this.hasStickyStage() ? 0 : this.topBarBlur().radius;
  }

  private topBarBlurStops(): FractionStop[] {
    return this.topBarBlur().stops;
  }

  private goBack(): void {
    if (this.pane === SettingsPane.FORBIDDEN_FORUMS && this.forbiddenVm.executing) {
      this.forbiddenVm.requestStop(); return;
    }
    if (this.pane === SettingsPane.FORBIDDEN_FORUMS && this.forbiddenVm.selecting && !this.forbiddenVm.actionBusy) {
      this.forbiddenVm.toggleSelection(); return;
    }
    if (this.pane === SettingsPane.BLOCK_MANAGE && this.blacklistVm.executing) {
      this.blacklistVm.requestStop(); return;
    }
    if (this.pane === SettingsPane.BLOCK_MANAGE && this.blacklistVm.selecting && !this.blacklistVm.actionBusy) {
      this.blacklistVm.toggleSelection(); return;
    }
    if (this.pane !== SettingsPane.NONE) {
      if (this.directEntryPane !== SettingsPane.NONE && this.pane === this.directEntryPane) {
        this.getUIContext().getRouter().back();
        return;
      }
      this.leaveToParent();
      return;
    }
    if (this.searchOpen || this.searchQuery.length > 0) {
      try { this.getUIContext().getFocusController().clearFocus(); } catch (_) {}
      this.searchQuery = '';
      this.searchOpen = false;
      return;
    }
    this.getUIContext().getRouter().back();
  }

  @Local pendingRestore: number = -1;
  private pendingRestoreSeq: number = -1;

  private applyPendingRestore(): void {
    if (this.pendingRestore < 0 || this.pendingRestoreSeq !== this.navSeq) {
      this.pendingRestore = -1;
      return;
    }
    const y: number = this.pendingRestore;
    this.pendingRestore = -1;
    this.scroller.scrollTo({ xOffset: 0, yOffset: y });
    this.updateNavGlass();
  }

  private leaveToParent(): void {
    const from: SettingsPane = this.pane;
    this.rememberScroll(from);
    const next: SettingsPane = settingsParentPane(from);
    const seq: number = ++this.navSeq;
    this.pane = next;
    if ((next === SettingsPane.NONE || next === SettingsPane.ACCOUNT) &&
      from !== next && authSession.isLoggedIn()) {
      void this.foreground.refreshAvatar(
        this.getUIContext().getHostContext() as common.UIAbilityContext);
    }
    this.pendingRestore = this.paneScrollY.get(String(next)) ?? 0;
    this.pendingRestoreSeq = seq;
    if (this.pendingRestore === 0) {
      this.pendingRestore = -1;
      this.resetScroll();
    }
    if (from !== next) { this.beginPaneEntry(-1); }
  }

  private onEntry(entry: SettingsEntry): void {
    if (!entry.enabled) {
      try { this.getUIContext().getPromptAction().showToast({ message: '该设置项开发中', duration: 2000 }); } catch (_) {}
      return;
    }
    switch (entry.kind) {
      case SettingsEntryKind.PANE:
        if (settingsPanePresentation(entry.pane) === SettingsPanePresentation.POPUP) {
          this.openPopup(entry);
        } else {
          this.navigateTo(entry.pane);
        }
        return;
      case SettingsEntryKind.ACTION:
        if (entry.action === SETTINGS_ACTION_LOGIN) {
          try { void this.getUIContext().getRouter().pushUrl({ url: 'pages/Login' }); } catch (_) {}
        } else if (entry.action === SETTINGS_ACTION_LOGOUT) {
          this.confirmLogout();
        }
        return;
      default:
        return;
    }
  }

  private openPopup(entry: SettingsEntry): void {
    this.popupPane = entry.pane;
    this.popupKey = entry.key;
  }

  private closePopup(): void {
    this.popupKey = '';
  }

  /** 是否在页面内直接渲染为分段胶囊（2~3 项互斥选项一步直选）。 */
  private isSegmentedPane(pane: SettingsPane): boolean {
    switch (pane) {
      case SettingsPane.TOP_NAV:
      case SettingsPane.ACTION_BAR:
      case SettingsPane.FEED_CARD_STYLE:
      case SettingsPane.THREAD_DETAIL_STYLE:
      case SettingsPane.FORUM_TABS_STYLE:
      case SettingsPane.HDS_MATERIAL:
      case SettingsPane.FORUM_DEFAULT_TAB:
      case SettingsPane.IMAGE_LAYOUT:
      case SettingsPane.VOICE_PLAYER_STYLE:
      case SettingsPane.SIGN_SETTINGS:
      case SettingsPane.SPLASH_STYLE:
      case SettingsPane.GIF_AUTOPLAY:
      case SettingsPane.IMAGE_MENU:
        return true;
      default:
        return false;
    }
  }

  private isCompactSegmentPane(pane: SettingsPane): boolean {
    return pane === SettingsPane.FORUM_DEFAULT_TAB
      || pane === SettingsPane.SPLASH_STYLE
      || pane === SettingsPane.TOP_NAV
      || pane === SettingsPane.ACTION_BAR
      || pane === SettingsPane.FEED_CARD_STYLE
      || pane === SettingsPane.THREAD_DETAIL_STYLE;
  }

  private segmentLabelsFor(pane: SettingsPane): string[] {
    return this.optionsFor(pane).map((item: SettingsOptionItem): string => item.label);
  }

  private segmentSelectedIndexFor(pane: SettingsPane): number {
    const items: SettingsOptionItem[] = this.optionsFor(pane);
    for (let i = 0; i < items.length; i++) {
      if (items[i].selected) { return i; }
    }
    return 0;
  }

  private segmentDisabledIndicesFor(pane: SettingsPane): number[] {
    const items: SettingsOptionItem[] = this.optionsFor(pane);
    const disabled: number[] = [];
    for (let i = 0; i < items.length; i++) {
      if (items[i].enabled === false) { disabled.push(i); }
    }
    return disabled;
  }

  private optionsFor(pane: SettingsPane): SettingsOptionItem[] {
    if (pane === SettingsPane.SIGN_SETTINGS) {
      return buildOptions(SIGN_STRATEGY_LABELS, signStrategyStore.strategy, 'sign_strategy');
    }
    if (pane === SettingsPane.SPLASH_STYLE) {
      return buildOptions(
        ALL_SPLASH_STYLES.map((style: SplashAnimationStyle): string => splashStyleLabel(style)),
        ALL_SPLASH_STYLES.indexOf(splashAnimationStore.style), 'splash_style');
    }
    if (pane === SettingsPane.FORUM_LEVEL) {
      return buildOptions(['简约', '经典'], forumLevelStore.style, 'forum_level');
    }
    if (pane === SettingsPane.FORUM_TABS_STYLE) {
      const currentIndex: number = ALL_FORUM_TABS_STYLES.indexOf(this.smartReach.forumTabsStyle);
      const disabled: number[] = this.smartReach.forumTitlePillEnabled ? [0] : [];
      return buildOptions(FORUM_TABS_STYLE_LABELS, currentIndex, 'forum_tabs_style', disabled);
    }
    if (pane === SettingsPane.IMAGE_MENU) {
      return buildOptions(['常驻胶囊', '长按呼出'], this.smartReach.imageMenuLongPress ? 1 : 0, 'image_menu');
    }
    if (pane === SettingsPane.FORUM_DEFAULT_TAB) {
      return buildOptions(['热门', '最新'], forumDefaultTabStore.value, 'forum_default_tab');
    }
    if (pane === SettingsPane.IMAGE_LAYOUT) {
      return buildOptions([imageLayoutLabel(ImageLayoutMode.MODERN), imageLayoutLabel(ImageLayoutMode.CLASSIC)],
        imageLayoutStore.mode, 'image_layout');
    }
    if (pane === SettingsPane.IMAGE_QUALITY_WIFI) {
      return buildOptions(ALL_IMAGE_QUALITIES.map((q: ImageQuality): string => imageQualityLabel(q)),
        ALL_IMAGE_QUALITIES.indexOf(imageLoadStore.wifi), 'image_quality_wifi');
    }
    if (pane === SettingsPane.IMAGE_QUALITY_MOBILE) {
      return buildOptions(ALL_IMAGE_QUALITIES.map((q: ImageQuality): string => imageQualityLabel(q)),
        ALL_IMAGE_QUALITIES.indexOf(imageLoadStore.mobile), 'image_quality_mobile');
    }
    if (pane === SettingsPane.GIF_AUTOPLAY) {
      return buildOptions(ALL_GIF_AUTO_PLAYS.map((g: GifAutoPlay): string => gifAutoPlayLabel(g)),
        ALL_GIF_AUTO_PLAYS.indexOf(imageLoadStore.gif), 'gif_autoplay');
    }
    if (pane === SettingsPane.VOICE_PLAYER_STYLE) {
      return buildOptions(
        ALL_VOICE_PLAYER_STYLES.map((style: VoicePlayerStyle): string => voicePlayerStyleLabel(style)),
        ALL_VOICE_PLAYER_STYLES.indexOf(voicePlayerStyleStore.style), 'voice_player_style');
    }
    if (pane === SettingsPane.PRIVACY_MESSAGE_WHO) {
      return buildOptions(messageMaskOptionLabels(),
        messageMaskOptionIndex(this.messageVm.data.maskType), 'privacy_message');
    }
    if (pane === SettingsPane.PRIVACY_FOLLOW_LIST) {
      return buildOptions(accountPrivacyOptionLabels('follow'),
        accountPrivacyOptionIndex('follow', this.privacyVm.fieldValue('follow')), 'privacy_follow');
    }
    if (pane === SettingsPane.PRIVACY_LIKED_FORUMS) {
      return buildOptions(accountPrivacyOptionLabels('like'),
        accountPrivacyOptionIndex('like', this.privacyVm.fieldValue('like')), 'privacy_like');
    }
    if (pane === SettingsPane.PRIVACY_REPLY_WHO) {
      return buildOptions(accountPrivacyOptionLabels('reply'),
        accountPrivacyOptionIndex('reply', this.privacyVm.fieldValue('reply')), 'privacy_reply');
    }
    if (pane === SettingsPane.MATERIAL) {
      return buildOptions(
        ALL_MODES.map((mode: MaterialMode): string => modeLabel(mode)),
        ALL_MODES.indexOf(materialManager.mode), 'material');
    }
    if (pane === SettingsPane.HDS_MATERIAL) {
      return buildOptions(ALL_HDS_LEVELS.map((level): string => hdsLevelLabel(level)),
        ALL_HDS_LEVELS.indexOf(materialManager.hdsLevel), 'hds_material');
    }
    if (pane === SettingsPane.ACTION_BAR) {
      return buildOptions(
        ALL_ACTION_BAR_STYLES.map((style: ThreadActionBarStyle): string => actionBarStyleLabel(style)),
        ALL_ACTION_BAR_STYLES.indexOf(threadActionBarStore.style), 'actionbar');
    }
    if (pane === SettingsPane.FEED_CARD_STYLE) {
      return buildOptions(['卡片', '通栏'],
        ALL_FEED_CARD_STYLES.indexOf(feedCardStyleStore.style) >= 0 ? ALL_FEED_CARD_STYLES.indexOf(feedCardStyleStore.style) : 0,
        'feedcardstyle');
    }
    if (pane === SettingsPane.THREAD_DETAIL_STYLE) {
      return buildOptions(
        ALL_THREAD_DETAIL_STYLES.map((style: ThreadDetailStyle): string => threadDetailStyleLabel(style)),
        ALL_THREAD_DETAIL_STYLES.indexOf(threadDetailStyleStore.style) >= 0
          ? ALL_THREAD_DETAIL_STYLES.indexOf(threadDetailStyleStore.style) : 0,
        'threaddetailstyle');
    }
    if (pane === SettingsPane.TOP_NAV) {
      return buildOptions(
        ALL_HOME_TOP_NAV_OPTIONS.map((option: HomeTopNavOption): string => option.label),
        homeTopNavOptionIndexOf(homeTopNavStore.style), 'topnav');
    }
    if (pane === SettingsPane.DARK_MODE) {
      return buildOptions(
        ALL_THEME_MODE_PREFS.map((pref: ThemeModePref): string => themeModeLabel(pref)),
        ALL_THEME_MODE_PREFS.indexOf(themeModeStore.pref), 'darkmode');
    }
    if (pane === SettingsPane.FONT_SIZE) {
      return buildOptions(
        ALL_FONT_SIZE_PREFS.map((pref: FontSizePref): string => fontSizeLabel(pref)),
        ALL_FONT_SIZE_PREFS.indexOf(fontScaleStore.pref), 'fontsize');
    }
    return [];
  }

  private pickOption(pane: SettingsPane, index: number): void {
    if (pane === SettingsPane.SIGN_SETTINGS) {
      if (index !== 0 && index !== 1 && index !== 2) { return; }
      void signStrategyStore.setStrategy(index, this.getUIContext().getHostContext() as common.UIAbilityContext)
        .catch((error: Error) => { this.getUIContext().getPromptAction().showToast({ message: error.message }); });
      this.closePopup(); return;
    }
    if (pane === SettingsPane.SPLASH_STYLE) {
      if (index < 0 || index >= ALL_SPLASH_STYLES.length) { return; }
      splashAnimationStore.setStyle(ALL_SPLASH_STYLES[index],
        this.getUIContext().getHostContext() as common.UIAbilityContext);
      this.closePopup(); return;
    }
    if (pane === SettingsPane.FORUM_LEVEL) {
      void forumLevelStore.setStyle(index, this.getUIContext().getHostContext() as common.UIAbilityContext)
        .catch((error: Error) => { this.getUIContext().getPromptAction().showToast({ message: error.message }); });
      this.closePopup(); return;
    }
    if (pane === SettingsPane.IMAGE_LAYOUT) {
      if (index !== ImageLayoutMode.MODERN && index !== ImageLayoutMode.CLASSIC) { return; }
      void imageLayoutStore.setMode(index as ImageLayoutMode,
        this.getUIContext().getHostContext() as common.UIAbilityContext);
      this.closePopup(); return;
    }
    if (pane === SettingsPane.IMAGE_QUALITY_WIFI) {
      if (index < 0 || index >= ALL_IMAGE_QUALITIES.length) { return; }
      void imageLoadStore.setWifi(ALL_IMAGE_QUALITIES[index],
        this.getUIContext().getHostContext() as common.UIAbilityContext);
      this.closePopup(); return;
    }
    if (pane === SettingsPane.IMAGE_QUALITY_MOBILE) {
      if (index < 0 || index >= ALL_IMAGE_QUALITIES.length) { return; }
      void imageLoadStore.setMobile(ALL_IMAGE_QUALITIES[index],
        this.getUIContext().getHostContext() as common.UIAbilityContext);
      this.closePopup(); return;
    }
    if (pane === SettingsPane.GIF_AUTOPLAY) {
      if (index < 0 || index >= ALL_GIF_AUTO_PLAYS.length) { return; }
      void imageLoadStore.setGif(ALL_GIF_AUTO_PLAYS[index],
        this.getUIContext().getHostContext() as common.UIAbilityContext);
      this.closePopup(); return;
    }
    if (pane === SettingsPane.VOICE_PLAYER_STYLE) {
      if (index < 0 || index >= ALL_VOICE_PLAYER_STYLES.length) { return; }
      void voicePlayerStyleStore.setStyle(ALL_VOICE_PLAYER_STYLES[index],
        this.getUIContext().getHostContext() as common.UIAbilityContext);
      this.closePopup(); return;
    }
    if (pane === SettingsPane.PRIVACY_MESSAGE_WHO) {
      const nextValue: number = messageMaskOptionValue(index);
      this.closePopup();
      if (nextValue < 0 || nextValue === this.messageVm.data.maskType) { return; }
      void this.applyMessagePrivacy(nextValue);
      return;
    }
    if (pane === SettingsPane.PRIVACY_FOLLOW_LIST || pane === SettingsPane.PRIVACY_LIKED_FORUMS
      || pane === SettingsPane.PRIVACY_REPLY_WHO) {
      const field: AccountPrivacyField = pane === SettingsPane.PRIVACY_FOLLOW_LIST ? 'follow'
        : pane === SettingsPane.PRIVACY_LIKED_FORUMS ? 'like' : 'reply';
      const nextValue: number = accountPrivacyOptionValue(field, index);
      this.closePopup();
      if (nextValue < 0) { return; }
      void this.applyAccountPrivacy(field, nextValue);
      return;
    }
    if (pane === SettingsPane.FORUM_TABS_STYLE) {
      if (index < 0 || index >= ALL_FORUM_TABS_STYLES.length) { return; }
      const targetStyle: ForumTabsStyle = ALL_FORUM_TABS_STYLES[index];
      if (this.smartReach.forumTitlePillEnabled && targetStyle === ForumTabsStyle.STICKY) { return; }
      this.layoutPreviewScene = 1;
      void this.smartReach.setForumTabsStyle(targetStyle,
        this.getUIContext().getHostContext() as common.UIAbilityContext)
        .catch((error: Error): void => { this.getUIContext().getPromptAction().showToast({ message: error.message }); });
      this.closePopup(); return;
    }
    if (pane === SettingsPane.IMAGE_MENU) {
      if (index !== 0 && index !== 1) { return; }
      this.smartReach.setImageMenuLongPress(index === 1, this.getUIContext().getHostContext() as common.UIAbilityContext)
        .catch((error: Error): void => { this.getUIContext().getPromptAction().showToast({ message: error.message }); });
      this.closePopup(); return;
    }
    if (pane === SettingsPane.FORUM_DEFAULT_TAB) {
      if (index !== 0 && index !== 1) { return; }
      void forumDefaultTabStore.setValue(index as ForumDefaultTab,
        this.getUIContext().getHostContext() as common.UIAbilityContext)
        .catch((error: Error) => { this.getUIContext().getPromptAction().showToast({ message: error.message }); });
      this.closePopup(); return;
    }
    let openFontSheet: boolean = false;
    if (pane === SettingsPane.FEED_CARD_STYLE) {
      if (index < 0 || index >= ALL_FEED_CARD_STYLES.length) { return; }
      this.layoutPreviewScene = 0;
      void feedCardStyleStore.setStyle(ALL_FEED_CARD_STYLES[index] ?? FeedCardStyle.GROUPED_CARD,
        this.getUIContext().getHostContext() as common.UIAbilityContext);
      this.closePopup(); return;
    }
    if (pane === SettingsPane.THREAD_DETAIL_STYLE) {
      if (index < 0 || index >= ALL_THREAD_DETAIL_STYLES.length) { return; }
      this.layoutPreviewScene = 2;
      void threadDetailStyleStore.setStyle(ALL_THREAD_DETAIL_STYLES[index] ?? ThreadDetailStyle.CARD,
        this.getUIContext().getHostContext() as common.UIAbilityContext);
      this.closePopup(); return;
    }
    if (pane === SettingsPane.MATERIAL && index >= 0 && index < ALL_MODES.length) {
      this.pickMaterialMode(ALL_MODES[index]);
    } else if (pane === SettingsPane.ACTION_BAR
      && index >= 0 && index < ALL_ACTION_BAR_STYLES.length) {
      this.layoutPreviewScene = 2;
      this.pickActionBarStyle(ALL_ACTION_BAR_STYLES[index]);
    } else if (pane === SettingsPane.TOP_NAV
      && index >= 0 && index < ALL_HOME_TOP_NAV_OPTIONS.length) {
      this.layoutPreviewScene = 0;
      this.pickTopNavStyle(ALL_HOME_TOP_NAV_OPTIONS[index].value);
    } else if (pane === SettingsPane.DARK_MODE
      && index >= 0 && index < ALL_THEME_MODE_PREFS.length) {
      this.pickThemeMode(ALL_THEME_MODE_PREFS[index]);
    } else if (pane === SettingsPane.FONT_SIZE
      && index >= 0 && index < ALL_FONT_SIZE_PREFS.length) {
      this.pickFontSize(ALL_FONT_SIZE_PREFS[index]);
      openFontSheet = ALL_FONT_SIZE_PREFS[index] === FontSizePref.CUSTOM;
    }
    if (pane === SettingsPane.HDS_MATERIAL && index >= 0 && index < ALL_HDS_LEVELS.length) {
      const context: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
      void materialManager.setHdsLevel(ALL_HDS_LEVELS[index], context);
    }
    this.closePopup();
    if (openFontSheet) {
      this.fontSheetOpen = true;
    }
  }

  private pickMaterialMode(mode: MaterialMode): void {
    const context: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
    void materialManager.setMode(mode, context);
  }

  private pickActionBarStyle(style: ThreadActionBarStyle): void {
    const context: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
    void threadActionBarStore.setStyle(style, context);
  }

  private pickTopNavStyle(style: HomeTopNavStyle): void {
    const context: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
    void homeTopNavStore.setStyle(style, context);
  }

  private setHidePart(part: HomeNavigationPart, checked: boolean): void {
    const context: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
    void homeNavigationHideStore.set(part, checked, context);
  }

  private setSuperResolution(checked: boolean): void {
    const context: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
    void superResolutionStore.setEnabled(checked, context);
  }

  private setLongImageMinimap(checked: boolean): void {
    const context: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
    void longImageMinimapStore.setEnabled(checked, context);
  }

  private applySwitchEntry(entry: SettingsEntry, checked: boolean): void {
    if (!entry.enabled) { return; }
    const context: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
    if (entry.action === 'motion_enabled') {
      void motionStore.setMotionMode(checked ? 'full' : 'off', context);
      return;
    }
    if (entry.action === 'home_compose_smart_reach') {
      this.smartReach.setHomeComposeEnabled(checked, context)
        .catch((error: Error): void => { this.getUIContext().getPromptAction().showToast({ message: error.message }); });
      return;
    }
    if (entry.action === 'forum_title_pill') {
      this.layoutPreviewScene = 1;
      this.smartReach.setForumTitlePillEnabled(checked, context)
        .catch((error: Error): void => { this.getUIContext().getPromptAction().showToast({ message: error.message }); });
      return;
    }
    if (entry.action === 'home_compose_visible') {
      this.layoutPreviewScene = 0;
      this.smartReach.setHomeComposeVisible(checked, context)
        .catch((error: Error): void => { this.getUIContext().getPromptAction().showToast({ message: error.message }); });
      return;
    }
    if (entry.action === 'home_follow_tab_visible') {
      this.layoutPreviewScene = 0;
      void homeFollowTabStore.setVisible(checked, context);
      return;
    }
    if (entry.action === 'forum_refresh_visible') {
      this.layoutPreviewScene = 1;
      this.smartReach.setForumRefreshVisible(checked, context)
        .catch((error: Error): void => { this.getUIContext().getPromptAction().showToast({ message: error.message }); });
      return;
    }
    if (entry.action === 'follow_recent_visible') {
      void followLayoutStore.setShowRecentForums(checked, context);
      return;
    }
    if (entry.action === 'forum_tabs_smart_reach') {
      this.smartReach.setForumTabsEnabled(checked, context)
        .catch((error: Error): void => { this.getUIContext().getPromptAction().showToast({ message: error.message }); });
      return;
    }
    if (entry.action === 'forum_sort_smart_reach') {
      this.smartReach.setForumSortEnabled(checked, context)
        .catch((error: Error): void => { this.getUIContext().getPromptAction().showToast({ message: error.message }); });
      return;
    }
    if (entry.action === 'image_menu_smart_reach') {
      this.smartReach.setImageMenuEnabled(checked, context)
        .catch((error: Error): void => { this.getUIContext().getPromptAction().showToast({ message: error.message }); });
      return;
    }
    if (entry.action === 'smart_reach') {
      this.smartReach.setEnabled(checked, context)
        .catch((error: Error): void => { this.getUIContext().getPromptAction().showToast({ message: error.message }); });
      return;
    }
    if (entry.action === 'super_resolution') {
      this.setSuperResolution(checked);
      return;
    }
    if (entry.action === 'long_image_minimap') {
      this.setLongImageMinimap(checked);
      return;
    }
    if (entry.action === 'hide_status_bar') {
      this.setHidePart(HomeNavigationPart.STATUS, checked);
      return;
    }
    if (entry.action === 'hide_top_navigation') {
      this.setHidePart(HomeNavigationPart.TOP, checked);
      return;
    }
    if (entry.action === 'hide_bottom_navigation') {
      this.setHidePart(HomeNavigationPart.BOTTOM, checked);
    }
  }

  private pickThemeMode(pref: ThemeModePref): void {
    const context: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
    motionConfig.animate(this.getUIContext(), motionConfig.fadeParam(200, 100), (): void => {
      themeModeStore.setMode(pref, context);
    });
  }

  private pickFontSize(pref: FontSizePref): void {
    const context: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
    fontScaleStore.setPref(pref, context);
  }

  private async copyText(label: string, value: string): Promise<void> {
    if (value.length === 0 || value === '—') { return; }
    try {
      await pasteboard.getSystemPasteboard().setData(
        pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, value));
      this.getUIContext().getPromptAction().showToast({ message: `已复制${label}`, duration: 1500 });
    } catch (_) {
      try {
        this.getUIContext().getPromptAction().showToast({ message: '复制失败', duration: 1500 });
      } catch (_e) {}
    }
  }

  private async confirmLogout(): Promise<void> {
    let confirmed: boolean = false;
    try {
      const answer: promptAction.ShowDialogSuccessResponse = await this.getUIContext().getPromptAction().showDialog({
        title: '退出登录',
        message: '退出后点赞等需要登录的操作将不可用，浏览不受影响。',
        buttons: [
          { text: '取消', color: AppTheme.TEXT_SUB },
          { text: '退出', color: AppTheme.ACCENT_DARK }
        ]
      });
      confirmed = answer.index === 1;
    } catch (_err) {
      return;
    }
    if (!confirmed) { return; }

    const context: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
    const result: StoreResult = await authSession.logout(context);
    if (result.ok) {
      try { this.getUIContext().getPromptAction().showToast({ message: '已退出登录', duration: 1800 }); } catch (_) {}
    } else {
      try {
        this.getUIContext().getPromptAction().showToast({
          message: `已退出，但本机凭据未清理干净（重启后可能仍是登录态）：${result.message}`,
          duration: 2600
        });
      } catch (_) {}
    }
  }

  private refreshCacheStats(): void {
    if (this.cacheBusy) { return; }
    const context: common.UIAbilityContext =
      this.getUIContext().getHostContext() as common.UIAbilityContext;
    void this.cacheStats.refresh(context);
  }

  private async confirmClearCache(): Promise<void> {
    if (this.cacheBusy || !cachePhaseCanClear(this.cacheStats.phase)) {
      return;
    }
    let confirmed: boolean = false;
    try {
      const answer: promptAction.ShowDialogSuccessResponse = await this.getUIContext().getPromptAction().showDialog({
        title: '清理缓存',
        message: '将清理图片、导出临时文件及其他应用文件缓存，并停止当前音视频播放。'
          + '不会退出登录，不删除设置、浏览历史和已保存到相册的图片。缓存可在使用时重新生成。',
        buttons: [
          { text: '取消', color: AppTheme.TEXT_SUB },
          { text: '清理', color: AppTheme.ACCENT_DARK }
        ]
      });
      confirmed = answer.index === 1;
    } catch (_err) {
      return;
    }
    if (!confirmed) { return; }

    this.cacheBusy = true;
    this.cacheStats.beginClear();
    try {
      const context: common.UIAbilityContext =
        this.getUIContext().getHostContext() as common.UIAbilityContext;
      const videoStopped: boolean = await videoPlayback.stop();
      const voiceStopped: boolean = await voicePlayback.stop();
      const result: ClearResult = videoStopped && voiceStopped ? await clearApplicationCache(context) : new ClearResult();
      if (!videoStopped || !voiceStopped) { result.failed += 1; }
      this.lastCleared = result.cleared;
      this.lastFailed = result.failed;
      this.lastFreedBytes = result.freedBytes;
    } finally {
      await this.cacheStats.refresh(this.getUIContext().getHostContext() as common.UIAbilityContext);
      this.cacheBusy = false;
      if (this.lastFailed > 0 && this.cacheStats.phase !== CachePhase.READ_FAIL) {
        this.cacheStats.phase = CachePhase.PARTIAL_DONE;
      }
    }
  }

  @Builder
  CacheResultNotes() {
    ForEach(cacheResultLines(this.cacheStats.phase, this.lastCleared, this.lastFailed, this.lastFreedBytes),
      (line: string, index: number) => {
        SettingsNote({ text: line })
      }, (_line: string, index: number) => `cache_line_${index}`)
  }

  @Builder
  CachePane() {
    SettingsCard({
      content: (): void => { this.CacheHeroHeader(); }
    })
    SettingsCard({
      marginTop: SettingsLayout.GROUP_GAP,
      content: (): void => { this.CacheCardRows(); }
    })
    this.CacheResultNotes()
  }

  @Builder
  CacheHeroHeader() {
    Column({ space: 6 }) {
      Text(cachePhaseAmountLabel(this.cacheStats.phase, this.cacheStats.measure))
        .fontSize(28)
        .fontWeight(FontWeight.Bold)
        .fontColor(AppTheme.TEXT_MAIN)
      Text('可清理的应用缓存')
        .fontSize(SettingsLayout.SUB_SIZE)
        .fontColor(AppTheme.NOTE_TEXT)
    }
    .width('100%')
    .padding({ top: 22, bottom: 20, left: SettingsLayout.ROW_PAD_L, right: SettingsLayout.ROW_PAD_R })
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  CacheCardRows() {
    SettingsInfoRow({
      label: '系统统计缓存总量',
      value: this.cacheStats.label(),
      showDivider: true
    })
    if (this.cacheStats.failed) {
      SettingsStatusLine({
        kind: SettingsStatusKind.ERROR,
        message: '无法读取系统缓存总量',
        retryLabel: '重试',
        onRetry: (): void => { this.refreshCacheStats(); }
      })
    }
    SettingsInfoRow({
      label: '可清理的缓存文件',
      value: cachePhaseAmountLabel(this.cacheStats.phase, this.cacheStats.measure),
      showDivider: this.cacheStats.phase !== CachePhase.READ_FAIL && this.cacheStats.phase !== CachePhase.EMPTY
        && this.cacheStats.phase !== CachePhase.STATTING
    })
    if (this.cacheStats.phase === CachePhase.READ_FAIL) {
      SettingsStatusLine({
        kind: SettingsStatusKind.ERROR,
        message: '无法读取缓存占用',
        retryLabel: '重试',
        onRetry: (): void => { this.refreshCacheStats(); }
      })
    } else if (this.cacheStats.phase === CachePhase.PARTIAL_DONE) {
      SettingsStatusLine({
        kind: SettingsStatusKind.ERROR,
        message: '部分缓存未能清理，请重新统计后重试',
        retryLabel: '重新统计',
        onRetry: (): void => { this.refreshCacheStats(); }
      })
    } else if (this.cacheStats.phase === CachePhase.CLEARING) {
      SettingsActionRow({ label: '正在清理…', busyLabel: '正在清理…', busy: true })
    } else if (cachePhaseCanClear(this.cacheStats.phase)) {
      SettingsActionRow({
        label: '清理缓存',
        onTap: (): void => { this.confirmClearCache(); }
      })
    }
  }

  pageTransition() {
    if (motionConfig.isOff) {
      PageTransitionEnter({ duration: 0, curve: Curve.Linear })
      PageTransitionExit({ duration: 0, curve: Curve.Linear })
    }
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Stack({ alignContent: Alignment.TopStart }) {
        if (this.pane === SettingsPane.FORBIDDEN_FORUMS) {
          ForbiddenForumsPane({
            vm: this.forbiddenVm, scroller: this.scroller, topInset: this.titleBarH(),
            unblockSeq: this.forbiddenUnblockSeq,
            onScrolled: (): void => { this.updateNavGlass(); }
          })
            .translate({ x: motionConfig.isOff ? 0 : this.paneOffset })
            .opacity(motionConfig.isOff ? 1 : this.paneOpacity)
        } else if (this.pane === SettingsPane.BLOCK_MANAGE) {
          BlacklistPane({
            vm: this.blacklistVm, scroller: this.scroller, topInset: this.titleBarH(),
            unblockSeq: this.blacklistUnblockSeq,
            onScrolled: (): void => { this.updateNavGlass(); }
          })
            .translate({ x: motionConfig.isOff ? 0 : this.paneOffset })
            .opacity(motionConfig.isOff ? 1 : this.paneOpacity)
        } else {
          Column() {
            if (this.hasStickyStage()) {
              Column() {
                Column() {
                  if (this.pane === SettingsPane.APPEARANCE) {
                    SettingsStickyStageHost({
                      stage: (): void => { this.StickyAppearanceStage(); }
                    })
                  } else if (this.pane === SettingsPane.NAVIGATION_LAYOUT) {
                    SettingsStickyStageHost({
                      stage: (): void => { this.HomeTopNavPreview(); }
                    })
                  } else if (this.pane === SettingsPane.BROWSING) {
                    SettingsStickyStageHost({
                      stage: (): void => { this.StickyBrowsingStage(); }
                    })
                  }
                }
                .width('100%')
                .constraintSize({ maxWidth: windowBreakpoint.readingMaxWidth() })
                .padding({ left: SettingsLayout.PAGE_GUTTER, right: SettingsLayout.PAGE_GUTTER })
              }
              .width('100%')
              .padding({ top: this.titleBarH() })
              .alignItems(HorizontalAlign.Center)
            }

            Scroll(this.scroller) {
              Column() {
                if (!this.hasStickyStage()) {
                  Row()
                    .width('100%')
                    .height(this.titleBarH())
                }

                Column() {
                  if (this.pane === SettingsPane.NONE) {
                    this.EntryList()
                  } else {
                    this.PaneBody()
                  }
                }
                .width('100%')
                .constraintSize({ maxWidth: windowBreakpoint.readingMaxWidth() })
                .padding({ left: SettingsLayout.PAGE_GUTTER, right: SettingsLayout.PAGE_GUTTER })
                .onAreaChange((_o: Area, _n: Area) => {
                  this.applyPendingRestore();
                })
              }
              .width('100%')
              .padding({ top: this.hasStickyStage() ? 10 : 0, bottom: SettingsLayout.PAGE_BOTTOM_GAP })
            }
            .width('100%')
            .layoutWeight(1)
            .scrollBar(BarState.Off)
            .align(Alignment.Top)
            .onDidScroll(() => {
              this.updateNavGlass();
            })
          }
          .width('100%')
          .height('100%')
          .translate({ x: motionConfig.isOff ? 0 : this.paneOffset })
          .opacity(motionConfig.isOff ? 1 : this.paneOpacity)
        }
      }
      .width('100%')
      .height('100%')
      .linearGradientBlur(this.topBarBlurRadius(), {
        fractionStops: this.topBarBlurStops(),
        direction: GradientDirection.Bottom
      })

      this.TitleBar()

      Row() {
        if (this.pane === SettingsPane.FORBIDDEN_FORUMS && this.forbiddenVm.selecting) {
          GlassCircleButton({
            symbol: $r('sys.symbol.xmark'), iconWeight: FontWeight.Regular,
            accessibilityLabel: this.forbiddenVm.executing ? '停止取消屏蔽' : '退出多选',
            onTap: (): void => { this.goBack(); }
          }).enabled(!this.forbiddenVm.actionBusy || this.forbiddenVm.executing)
        } else if (this.pane === SettingsPane.BLOCK_MANAGE && this.blacklistVm.selecting) {
          GlassCircleButton({
            symbol: $r('sys.symbol.xmark'), iconWeight: FontWeight.Regular,
            accessibilityLabel: this.blacklistVm.executing ? '停止解除拉黑' : '退出多选',
            onTap: (): void => { this.goBack(); }
          }).enabled(!this.blacklistVm.actionBusy || this.blacklistVm.executing)
        } else {
          GlassBackButton({ onTap: (): void => { this.goBack(); } })
        }
      }
      .margin({ left: 14, top: this.statusBarH + 8 })

      if (this.pane === SettingsPane.NONE && !this.searchOpen) {
        Row() {
          GlassCircleButton({
            symbol: $r('sys.symbol.magnifyingglass'),
            iconSize: 20,
            iconWeight: FontWeight.Medium,
            accessibilityLabel: '搜索设置',
            onTap: (): void => {
              this.searchOpen = true;
              this.resetScroll();
              setTimeout((): void => {
                if (this.pageVisible && this.searchOpen) {
                  try {
                    this.getUIContext().getFocusController().requestFocus('settings-search-input');
                  } catch (_) {}
                }
              }, 80);
            }
          }).id('settings-home-search-btn')
        }
        .width('100%')
        .justifyContent(FlexAlign.End)
        .padding({ right: 14 })
        .hitTestBehavior(HitTestMode.Transparent)
        .margin({ top: this.statusBarH + 8 })
      } else if (this.pane === SettingsPane.NONE && this.searchOpen) {
        Row() {
          this.TopSearchInputBar()
        }
        .width('100%')
        .padding({ left: 64, right: 14 })
        .hitTestBehavior(HitTestMode.Transparent)
        .margin({ top: this.statusBarH + 8 })
      } else if (this.pane === SettingsPane.FORBIDDEN_FORUMS) {
        Row({ space: 10 }) {
          if (this.forbiddenVm.selecting) {
            GlassPillButton({
              label: this.forbiddenVm.allSelected() ? '取消全选' : '全选',
              pillWidth: this.forbiddenVm.allSelected() ? 88 : 64,
              active: !this.forbiddenVm.actionBusy && !this.forbiddenVm.loading && !this.forbiddenVm.loadingMore,
              onTap: (): void => { void this.forbiddenVm.toggleAll(this.getUIContext().getHostContext() as common.UIAbilityContext); }
            })
          } else {
            GlassPillButton({
              label: '多选', pillWidth: 64,
              active: !this.forbiddenVm.actionBusy && !this.forbiddenVm.loading && !this.forbiddenVm.loadingMore && this.forbiddenVm.items.length > 0,
              onTap: (): void => { this.forbiddenVm.toggleSelection(); }
            })
          }
        }.width('100%').justifyContent(FlexAlign.End).padding({ right: 14 })
          .hitTestBehavior(HitTestMode.Transparent)
          .margin({ top: this.statusBarH + 8 })
        if (this.forbiddenVm.selecting) {
          Row() {
            GlassCircleButton({
              symbol: $r('sys.symbol.trash'), iconWeight: FontWeight.Regular,
              accessibilityLabel: '取消所选屏蔽', diameter: 56, iconSize: 24, slot: MaterialSlot.BOTTOM_BAR,
              onTap: (): void => { this.forbiddenUnblockSeq++; }
            })
              .enabled(this.forbiddenVm.selectedIds.length > 0 && !this.forbiddenVm.actionBusy && !this.forbiddenVm.loading && !this.forbiddenVm.loadingMore)
              .opacity(this.forbiddenVm.selectedIds.length > 0 && !this.forbiddenVm.actionBusy ? 1 : 0.4)
          }.width('100%').justifyContent(FlexAlign.Center).hitTestBehavior(HitTestMode.Transparent)
            .position({ x: 0, y: '100%' }).translate({ y: -84 })
        }
      } else if (this.pane === SettingsPane.BLOCK_MANAGE) {
        Row({ space: 10 }) {
          if (this.blacklistVm.selecting) {
            GlassPillButton({
              label: this.blacklistVm.allSelected() ? '取消全选' : '全选',
              pillWidth: this.blacklistVm.allSelected() ? 88 : 64,
              active: !this.blacklistVm.actionBusy && !this.blacklistVm.loading,
              onTap: (): void => { this.blacklistVm.toggleAll(); }
            })
          } else {
            GlassPillButton({
              label: '多选', pillWidth: 64,
              active: !this.blacklistVm.actionBusy && !this.blacklistVm.loading && this.blacklistVm.items.length > 0,
              onTap: (): void => { this.blacklistVm.toggleSelection(); }
            })
          }
        }.width('100%').justifyContent(FlexAlign.End).padding({ right: 14 })
          .hitTestBehavior(HitTestMode.Transparent)
          .margin({ top: this.statusBarH + 8 })
        if (this.blacklistVm.selecting) {
          Row() {
            GlassCircleButton({
              symbol: $r('sys.symbol.trash'), iconWeight: FontWeight.Regular,
              accessibilityLabel: '解除所选拉黑', diameter: 56, iconSize: 24, slot: MaterialSlot.BOTTOM_BAR,
              onTap: (): void => { this.blacklistUnblockSeq++; }
            })
              .enabled(this.blacklistVm.selectedIds.length > 0 && !this.blacklistVm.actionBusy && !this.blacklistVm.loading)
              .opacity(this.blacklistVm.selectedIds.length > 0 && !this.blacklistVm.actionBusy ? 1 : 0.4)
          }.width('100%').justifyContent(FlexAlign.Center).hitTestBehavior(HitTestMode.Transparent)
            .position({ x: 0, y: '100%' }).translate({ y: -84 })
        }
      }

      if (this.cropOpen) {
        AvatarCropPage({
          uri: this.avatarVm.sourceUri(),
          sourceWidth: this.avatarVm.sourceWidthPx(),
          sourceHeight: this.avatarVm.sourceHeightPx(),
          statusBarH: this.statusBarH,
          onCancel: (): void => { this.cropOpen = false; },
          onDone: (crop: AvatarCrop): void => {
            this.cropOpen = false;
            this.commitAvatarCrop(crop);
          }
        })
          .zIndex(100)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(AppTheme.BG)
    .animation(motionConfig.fadeParam(200, 100))
    .onAreaChange((_old: Area, area: Area): void => {
      const h: number = Number(area.height);
      if (h > 0) { this.viewportHeight = h; }
    })
    .bindSheet(this.fontSheetOpen, this.FontSizeSheet(), {
      height: 180,
      dragBar: true,
      showClose: false,
      backgroundColor: AppTheme.BG,
      onDisappear: (): void => { this.fontSheetOpen = false; }
    })
  }

  @Builder
  FontSizeSheet() {
    SettingsFontSizeSheet()
  }

  // ── 首页入口列表 ─────────────────────────────────────────────────────────

  private homeIconOf(key: string): Resource | undefined {
    switch (key) {
      case 'appearance': return $r('sys.symbol.paintpalette_fill');
      case 'navigation_layout': return $r('sys.symbol.square_grid_2x2');
      case 'browsing': return $r('sys.symbol.picture');
      case 'motion': return $r('sys.symbol.wand_and_stars_fill');
      case 'general': return $r('sys.symbol.gearshape_fill');
      case 'messages': return $r('sys.symbol.bell');
      case 'permissions': return $r('sys.symbol.checkmark_shield');
      case 'cache_clean': return $r('sys.symbol.trash_fill');
      case 'feedback': return $r('sys.symbol.paperplane_right_fill');
      case 'about': return $r('sys.symbol.info_circle');
      default: return undefined;
    }
  }

  private homeBadgeStart(key: string): string {
    switch (key) {
      case 'appearance': return '#6D7BF5';
      case 'navigation_layout': return '#4B9BF5';
      case 'browsing': return '#3AB8B4';
      case 'motion': return '#F29D4B';
      case 'general': return '#6E7F9B';
      case 'messages': return '#F07167';
      case 'permissions': return '#4CB97F';
      case 'cache_clean': return '#7E8FA6';
      case 'feedback': return '#57A8E8';
      case 'about': return '#8C929E';
      default: return '#7E8FA6';
    }
  }

  private homeBadgeEnd(key: string): string {
    switch (key) {
      case 'appearance': return '#5360E0';
      case 'navigation_layout': return '#2F7CE0';
      case 'browsing': return '#269B97';
      case 'motion': return '#DD822E';
      case 'general': return '#556682';
      case 'messages': return '#DC564D';
      case 'permissions': return '#349D66';
      case 'cache_clean': return '#63748C';
      case 'feedback': return '#3B8CD0';
      case 'about': return '#707682';
      default: return '#63748C';
    }
  }

  private accountTitle(): string {
    if (!authSession.snapshot.isLoggedIn()) {
      return '登录贴吧账号';
    }
    return authSession.snapshot.nickname.length > 0 ? authSession.snapshot.nickname : '未设置昵称';
  }

  private accountHeroSub(): string {
    if (!authSession.snapshot.isLoggedIn()) {
      return '登录后可发帖、点赞与同步关注';
    }
    const tid: string = this.accountTiebaId();
    return tid !== '—' ? `贴吧 ID  ${tid}` : '已登录贴吧账号';
  }

  @Builder
  TopSearchInputBar() {
    SearchField({
      inputId: 'settings-search-input',
      text: this.searchQuery,
      placeholder: '搜索设置项',
      minimumHeight: 40,
      onChange: (value: string): void => {
        this.searchQuery = value;
      }
    })
      .width('100%')
  }

  @Builder
  SearchResults() {
    SettingsCard({
      marginTop: 6,
      content: (): void => {
        this.SearchResultRows();
      }
    })
  }

  @Builder
  SearchResultRows() {
    if (this.searchQuery.trim().length === 0) {
      SettingsStatusLine({
        kind: SettingsStatusKind.EMPTY,
        message: '输入关键词快速查找设置，如「主题」「模糊」「签到」「动效」'
      })
    } else if (this.searchResults.length === 0) {
      SettingsStatusLine({
        kind: SettingsStatusKind.EMPTY,
        message: `未找到与「${this.searchQuery.trim()}」相关的设置`
      })
    } else {
      ForEach(this.searchResults, (item: SettingsSearchItem, index: number) => {
        SettingsEntryRow({
          label: item.title,
          sub: item.section,
          showDivider: index < this.searchResults.length - 1,
          onTap: (): void => {
            try { this.getUIContext().getFocusController().clearFocus(); } catch (_) {}
            this.searchQuery = '';
            this.searchOpen = false;
            this.navigateTo(item.targetPane);
          }
        }).id(`settings-search-${item.key}`)
      }, (item: SettingsSearchItem) => item.key)
    }
  }

  @Builder
  EntryList() {
    if (this.searchOpen || this.searchQuery.trim().length > 0) {
      this.SearchResults()
    } else {
      SettingsAccountCard({
        avatarUrl: portraitUrl(authSession.snapshot.portrait, authSession.avatarRevision),
        fallbackName: authSession.snapshot.nickname,
        title: this.accountTitle(),
        subtitle: this.accountHeroSub(),
        loggedIn: authSession.snapshot.isLoggedIn(),
        onTap: (): void => { this.navigateTo(SettingsPane.ACCOUNT); }
      }).id('settings-account')
      ForEach(this.groups(), (group: SettingsGroup) => {
        this.HomeGroup(group)
      }, (group: SettingsGroup) => settingsGroupRenderKey(group))
    }
  }

  @Builder
  HomeGroup(group: SettingsGroup) {
    SettingsCard({
      marginTop: SettingsLayout.GROUP_GAP,
      content: (): void => {
        this.HomeGroupRows(group.entries);
      }
    })
  }

  @Builder
  HomeGroupRows(entries: SettingsEntry[]) {
    ForEach(entries, (entry: SettingsEntry, index: number) => {
      SettingsEntryRow({
        label: entry.label,
        summary: entry.value,
        icon: this.homeIconOf(entry.key),
        badgeStart: this.homeBadgeStart(entry.key),
        badgeEnd: this.homeBadgeEnd(entry.key),
        showDivider: index < entries.length - 1,
        onTap: (): void => {
          this.onEntry(entry);
        }
      }).id(`settings-home-${entry.key}`)
    }, (entry: SettingsEntry) => settingsEntryRenderKey(entry))
  }

  // ── 分类与内容页 ─────────────────────────────────────────────────────────

  @Builder
  PaneBody() {
    if (this.pane === SettingsPane.ABOUT) {
      this.AboutPane()
    } else if (this.pane === SettingsPane.FEEDBACK) {
      this.FeedbackPane()
    } else if (this.pane === SettingsPane.CHANGELOG) {
      this.ChangelogPane()
    } else if (this.pane === SettingsPane.DISCLAIMER) {
      this.DisclaimerPane()
    } else if (this.pane === SettingsPane.THIRD_PARTY_LIBS) {
      this.ThirdPartyLibsPane()
    } else if (this.pane === SettingsPane.VERSION) {
      this.VersionPane()
    } else if (this.pane === SettingsPane.ACCOUNT) {
      this.AccountPane()
    } else if (this.pane === SettingsPane.ACCOUNT_TIEBA_STATUS) {
      AccountTiebaStatusPane()
    } else if (this.pane === SettingsPane.DATA_USE) {
      this.DataUsePane()
    } else {
      this.CategoryPane()
    }
    this.PrefSaveErrors()
  }

  @Builder
  SaveErrorLine(message: string, retryLabel: string, retry: (context: common.UIAbilityContext) => void) {
    if (message.length > 0) {
      SettingsStatusLine({
        kind: SettingsStatusKind.ERROR, message, retryLabel,
        onRetry: (): void => {
          retry(this.getUIContext().getHostContext() as common.UIAbilityContext);
        }
      })
    }
  }

  @Builder
  PrefSaveErrors() {
    if (this.pane === SettingsPane.APPEARANCE) {
      this.SaveErrorLine(themeModeStore.saveError, '重试保存',
        (context: common.UIAbilityContext): void => { void themeModeStore.retrySave(context); });
      this.SaveErrorLine(fontScaleStore.saveError, '重试保存',
        (context: common.UIAbilityContext): void => { void fontScaleStore.retrySave(context); });
      this.SaveErrorLine(materialManager.saveError, '重试保存',
        (context: common.UIAbilityContext): void => { void materialManager.retrySave(context); });
    } else if (this.pane === SettingsPane.NAVIGATION_LAYOUT) {
      this.SaveErrorLine(homeTopNavStore.saveError, '重试保存',
        (context: common.UIAbilityContext): void => { void homeTopNavStore.retrySave(context); });
      this.SaveErrorLine(homeFollowTabStore.saveError, '重试保存',
        (context: common.UIAbilityContext): void => { void homeFollowTabStore.retrySave(context); });
      this.SaveErrorLine(threadActionBarStore.saveError, '重试保存',
        (context: common.UIAbilityContext): void => { void threadActionBarStore.retrySave(context); });
      this.SaveErrorLine(threadDetailStyleStore.saveError, '重试保存',
        (context: common.UIAbilityContext): void => { void threadDetailStyleStore.retrySave(context); });
      this.SaveErrorLine(homeNavigationHideStore.saveError, '重试保存',
        (context: common.UIAbilityContext): void => { void homeNavigationHideStore.retrySave(context); });
      this.SaveErrorLine(followLayoutStore.saveError, '重试保存',
        (context: common.UIAbilityContext): void => { void followLayoutStore.retrySave(context); });
    } else if (this.pane === SettingsPane.BROWSING) {
      this.SaveErrorLine(imageLayoutStore.loadError, '重新读取',
        (context: common.UIAbilityContext): void => { void imageLayoutStore.load(context); });
      this.SaveErrorLine(imageLayoutStore.saveError, '重试保存',
        (context: common.UIAbilityContext): void => { void imageLayoutStore.retrySave(context); });
      this.SaveErrorLine(imageLoadStore.saveError, '重试保存',
        (context: common.UIAbilityContext): void => { void imageLoadStore.retrySave(context); });
      this.SaveErrorLine(voicePlayerStyleStore.loadError, '重新读取',
        (context: common.UIAbilityContext): void => { void voicePlayerStyleStore.load(context); });
      this.SaveErrorLine(voicePlayerStyleStore.saveError, '重试保存',
        (context: common.UIAbilityContext): void => { void voicePlayerStyleStore.retrySave(context); });
      this.SaveErrorLine(superResolutionStore.saveError, '重试保存',
        (context: common.UIAbilityContext): void => { void superResolutionStore.retrySave(context); });
      this.SaveErrorLine(longImageMinimapStore.saveError, '重试保存',
        (context: common.UIAbilityContext): void => { void longImageMinimapStore.retrySave(context); });
    } else if (this.pane === SettingsPane.GENERAL) {
      this.SaveErrorLine(splashAnimationStore.saveError, '重试保存',
        (context: common.UIAbilityContext): void => { splashAnimationStore.retrySave(context); });
    }
  }

  @Builder
  CategoryPane() {
    if (this.pane === SettingsPane.BROWSING) {
      this.BrowsingPane()
    } else if (this.pane === SettingsPane.NAVIGATION_LAYOUT) {
      this.NavigationLayoutPane()
    } else if (this.pane === SettingsPane.IMMERSIVE_MATERIAL) {
      ImmersiveMaterialPane()
    } else if (this.pane === SettingsPane.TOP_BAR_BLUR) {
      TopBarBlurPane()
    } else if (this.pane === SettingsPane.GENERAL || this.pane === SettingsPane.INTERACTION) {
      this.GeneralPane()
    } else if (this.pane === SettingsPane.PRIVACY_SETTINGS) {
      this.PrivacyPane()
    } else if (this.pane === SettingsPane.MOTION) {
      MotionSettingsPane()
    } else if (this.pane === SettingsPane.MESSAGE) {
      MessageSettingsPane({
        onOpenOfficial: (): void => { this.navigateTo(SettingsPane.OFFICIAL_MESSAGES); }
      })
    } else if (this.pane === SettingsPane.OFFICIAL_MESSAGES) {
      OfficialMessagesPane()
    } else if (this.pane === SettingsPane.TAILS) {
      TailsPane()
    } else if (this.pane === SettingsPane.HIDDEN_THREADS) {
      BlockManagePane({ hiddenThreads: true })
    } else if (this.pane === SettingsPane.PRIVACY_MARKS) {
      PrivacyMarksPane()
    } else if (this.pane === SettingsPane.IMAGE_WATERMARK) {
      ImageWatermarkPane()
    } else if (this.pane === SettingsPane.APP_PERMISSIONS) {
      AppPermissionsPane({ refreshSeq: this.paneRefreshSeq })
    } else if (this.pane === SettingsPane.APPEARANCE) {
      this.AppearancePane()
    } else if (this.pane === SettingsPane.APP_ICON) {
      AppIconPane()
    } else if (this.pane === SettingsPane.CACHE) {
      this.CachePane()
    } else {
      this.EntryList()
    }
  }

  private async applyAccountPrivacy(field: AccountPrivacyField, value: number): Promise<void> {
    const err: string = await this.privacyVm.set(
      this.getUIContext().getHostContext() as common.UIAbilityContext, field, value);
    if (err.length > 0) {
      try { this.getUIContext().getPromptAction().showToast({ message: err }); } catch (_) {}
    } else if (this.privacyVm.notice.length > 0) {
      try { this.getUIContext().getPromptAction().showToast({ message: this.privacyVm.notice }); } catch (_) {}
    }
  }

  private async applyMessagePrivacy(value: number): Promise<void> {
    await this.messageVm.set(
      this.getUIContext().getHostContext() as common.UIAbilityContext, 'maskType', value);
    if (this.messageVm.notice.length > 0) {
      try { this.getUIContext().getPromptAction().showToast({ message: this.messageVm.notice }); } catch (_) {}
    } else if (this.messageVm.error.length > 0) {
      try { this.getUIContext().getPromptAction().showToast({ message: this.messageVm.error }); } catch (_) {}
    }
  }

  private openPanePopup(key: string, pane: SettingsPane): void {
    if (pane === SettingsPane.PRIVACY_MESSAGE_WHO) {
      if (!authSession.isLoggedIn()) {
        try { this.getUIContext().getPromptAction().showToast({ message: '登录后才能修改隐私设置' }); } catch (_) {}
        return;
      }
      if (this.messageVm.loading || this.messageVm.pending) { return; }
      if (this.messageVm.data.maskType < 0) {
        void this.messageVm.load(this.getUIContext().getHostContext() as common.UIAbilityContext);
        try { this.getUIContext().getPromptAction().showToast({ message: '正在读取私信权限，请稍候' }); } catch (_) {}
        return;
      }
    }
    if (pane === SettingsPane.PRIVACY_FOLLOW_LIST || pane === SettingsPane.PRIVACY_LIKED_FORUMS
      || pane === SettingsPane.PRIVACY_REPLY_WHO) {
      const field: AccountPrivacyField = pane === SettingsPane.PRIVACY_FOLLOW_LIST ? 'follow'
        : pane === SettingsPane.PRIVACY_LIKED_FORUMS ? 'like' : 'reply';
      if (!authSession.isLoggedIn()) {
        try { this.getUIContext().getPromptAction().showToast({ message: '登录后才能修改隐私设置' }); } catch (_) {}
        return;
      }
      if (this.privacyVm.loading || this.privacyVm.pending) { return; }
      if (!this.privacyVm.loaded || this.privacyVm.fieldValue(field) < 0) {
        void this.privacyVm.load(this.getUIContext().getHostContext() as common.UIAbilityContext);
        try { this.getUIContext().getPromptAction().showToast({ message: '正在读取隐私设置，请稍候' }); } catch (_) {}
        return;
      }
    }
    this.popupPane = pane;
    this.popupKey = key;
  }

  @Builder
  AppearanceThemeCardRows() {
    SettingsThemeSwatchCard()
    Divider()
      .color(AppTheme.DIVIDER)
      .strokeWidth(0.5)
      .margin({ left: SettingsLayout.ROW_PAD_L })
    SettingsSegmentRow({
      label: '深色模式',
      options: DARK_MODE_SEGMENT_LABELS,
      selectedIndex: ALL_THEME_MODE_PREFS.indexOf(themeModeStore.pref),
      showDivider: false,
      onSelect: (index: number): void => {
        if (index >= 0 && index < ALL_THEME_MODE_PREFS.length) {
          this.pickThemeMode(ALL_THEME_MODE_PREFS[index]);
        }
      }
    })
  }

  @Builder
  AppearancePane() {
    SettingsGroupTitle({ title: '主题与色彩', first: true })
    SettingsCard({
      marginTop: 0,
      content: (): void => { this.AppearanceThemeCardRows(); }
    })
    SettingsGroupTitle({ title: '文字与装饰' })
    SettingsInlineFontSizeCard()
    SettingsCard({
      marginTop: SettingsLayout.GROUP_GAP,
      content: (): void => {
        this.AppearanceDetailRows()
      }
    })
    SettingsCard({
      marginTop: SettingsLayout.GROUP_GAP,
      content: (): void => {
        this.CategoryRows(SettingsPane.APPEARANCE, ['immersive_material'])
      }
    })
  }

  @Builder
  AppearanceDetailRows() {
    SettingsSegmentRow({
      label: '等级标签',
      options: ['简约', '经典'],
      selectedIndex: forumLevelStore.style === 1 ? 1 : 0,
      compact: true,
      showDivider: true,
      onSelect: (index: number): void => {
        this.pickOption(SettingsPane.FORUM_LEVEL, index);
      }
    })
    this.CategoryRows(SettingsPane.APPEARANCE, ['app_icon'])
  }

  @Builder
  AccountPane() {
    if (!authSession.snapshot.isLoggedIn()) {
      SettingsCard({
        content: (): void => { this.AccountGuestHero() }
      })
      if (authSession.savedAccounts.length > 0) {
        SettingsGroupTitle({ title: '已保存账号' })
        AccountSwitcherCard({
          marginTop: 0,
          onAddAccount: (): void => {
            try { void this.getUIContext().getRouter().pushUrl({ url: 'pages/Login' }); } catch (_) {}
          }
        })
      }
    } else {
      SettingsCard({
        content: (): void => { this.AccountProfileCard() }
      })
      if (this.avatarFlowNote().length > 0) {
        SettingsNote({ text: this.avatarFlowNote() })
      }
      SettingsGroupTitle({ title: '账号切换' })
      AccountSwitcherCard({
        marginTop: 0,
        onAddAccount: (): void => {
          try { void this.getUIContext().getRouter().pushUrl({ url: 'pages/Login' }); } catch (_) {}
        }
      })
      SettingsCard({
        marginTop: 18,
        content: (): void => { this.AccountDangerRow() }
      })
    }
  }

  @Builder
  AccountGuestHero() {
    Column({ space: 12 }) {
      Stack({ alignContent: Alignment.Center }) {
        SymbolGlyph($r('sys.symbol.person_crop_circle_fill'))
          .fontSize(42).maxFontScale(1)
          .fontColor([AppTheme.ACCENT])
      }
      .width(68)
      .height(68)
      .borderRadius(34)
      .backgroundColor(AppTheme.ACCENT_LIGHT)

      Column({ space: 4 }) {
        Text('尚未登录贴吧账号')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppTheme.TEXT_MAIN)
        Text('登录后可同步关注、发帖与互动')
          .fontSize(SettingsLayout.SUB_SIZE)
          .fontColor(AppTheme.NOTE_TEXT)
      }
      .alignItems(HorizontalAlign.Center)

      Row() {
        Text('登录贴吧账号')
          .fontSize(SettingsLayout.LABEL_SIZE)
          .fontWeight(FontWeight.Medium)
          .fontColor(AppTheme.ON_ACCENT)
      }
      .width('100%')
      .height(44)
      .margin({ top: 4 })
      .borderRadius(22)
      .backgroundColor(AppTheme.ACCENT)
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)
      .onClick((): void => {
        try { void this.getUIContext().getRouter().pushUrl({ url: 'pages/Login' }); } catch (_) {}
      })
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 24, bottom: 20 })
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  AccountProfileCard() {
    Column() {
      Column({ space: 10 }) {
        Stack({ alignContent: Alignment.BottomEnd }) {
          AvatarComponent({
            url: portraitUrl(authSession.snapshot.portrait, authSession.avatarRevision),
            avatarSize: 76,
            fallbackName: authSession.snapshot.nickname,
            traceTag: 'settings-account-avatar'
          })
          Row() {
            SymbolGlyph($r('sys.symbol.camera'))
              .fontSize(14).maxFontScale(1)
              .fontColor([Color.White])
          }
          .width(26)
          .height(26)
          .borderRadius(13)
          .backgroundColor(AppTheme.ACCENT)
          .border({ width: 2, color: AppTheme.CARD })
          .justifyContent(FlexAlign.Center)
          .alignItems(VerticalAlign.Center)
        }
        .onClick((): void => { this.startAvatarEdit(); })

        Text(this.accountNickname())
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppTheme.TEXT_MAIN)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })

        if (this.avatarActionLabel() !== '修改') {
          Text(this.avatarActionLabel())
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(AppTheme.ACCENT_DARK)
            .padding({ left: 10, right: 10, top: 3, bottom: 3 })
            .borderRadius(10)
            .backgroundColor(AppTheme.ACCENT_LIGHT)
        }
      }
      .width('100%')
      .padding({ left: SettingsLayout.ROW_PAD_L, right: SettingsLayout.ROW_PAD_R, top: 22, bottom: 18 })
      .alignItems(HorizontalAlign.Center)

      if (this.avatarVm.error.length > 0) {
        Divider()
          .color(AppTheme.DIVIDER)
          .strokeWidth(0.5)
          .margin({ left: SettingsLayout.ROW_PAD_L })
        SettingsStatusLine({
          kind: SettingsStatusKind.ERROR,
          message: this.avatarVm.error,
          retryLabel: '重试',
          onRetry: (): void => { this.startAvatarEdit(); }
        })
      }

      Divider()
        .color(AppTheme.DIVIDER)
        .strokeWidth(0.5)
        .margin({ left: SettingsLayout.ROW_PAD_L })
      this.AccountInfoRows()
    }
    .width('100%')
  }

  private startAvatarEdit(): void {
    if (this.avatarVm.busy || this.avatarVm.preparing || this.cropOpen) { return; }
    void this.pickAvatarForCrop();
  }

  private async pickAvatarForCrop(): Promise<void> {
    await this.avatarVm.select();
    if (!this.avatarVm.ready || this.avatarVm.sourceUri().length === 0) { return; }
    if (this.avatarVm.sourceWidthPx() <= 0 || this.avatarVm.sourceHeightPx() <= 0) { return; }
    this.cropOpen = true;
  }

  private commitAvatarCrop(crop: AvatarCrop): void {
    void this.uploadCroppedAvatar(crop);
  }

  private async uploadCroppedAvatar(crop: AvatarCrop): Promise<void> {
    const uri: string = this.avatarVm.sourceUri();
    if (uri.length === 0) { return; }
    await this.avatarVm.prepare(uri, crop);
    if (!this.avatarVm.ready || this.avatarVm.error.length > 0) { return; }
    const context: common.UIAbilityContext =
      this.getUIContext().getHostContext() as common.UIAbilityContext;
    await this.avatarVm.confirmUpload(context);
  }

  private avatarActionLabel(): string {
    if (this.avatarVm.preparing) { return '选择中…'; }
    if (this.avatarVm.submitting) { return '上传中…'; }
    if (this.avatarVm.syncing) { return '读取中…'; }
    return '修改';
  }

  private avatarFlowNote(): string {
    const lines: string[] = [];
    if (this.avatarVm.received) {
      lines.push(this.avatarVm.pendingReview ? '已上传，审核中，当前头像尚未更新。' : '服务端已接收本次上传。');
    }
    if (this.avatarVm.pendingReview) {
      lines.push('审核通过前，「我的」与本人主页仍显示服务端当前生效的头像。');
    }
    if (this.avatarVm.profileRead) {
      lines.push(this.avatarVm.portraitChanged ? '已读到当前账号头像记录变化。' : '当前账号头像记录尚未变化。');
    }
    if (this.avatarVm.note.length > 0) { lines.push(this.avatarVm.note); }
    return lines.join('\n');
  }

  @Builder
  AccountInfoRows() {
    SettingsInfoRow({
      label: '贴吧 ID',
      value: this.accountTiebaId(),
      copyable: this.accountTiebaId() !== '—',
      onCopy: (): void => { void this.copyText('贴吧 ID', this.accountTiebaId()); }
    })
    SettingsInfoRow({
      label: '用户 ID',
      value: authSession.snapshot.uid > 0 ? `${authSession.snapshot.uid}` : '—',
      copyable: authSession.snapshot.uid > 0,
      showDivider: false,
      onCopy: (): void => { void this.copyText('用户 ID', `${authSession.snapshot.uid}`); }
    })
  }

  private accountNickname(): string {
    return authSession.snapshot.nickname.length > 0 ? authSession.snapshot.nickname : '—';
  }

  private accountTiebaId(): string {
    const snapshot = authSession.snapshot;
    if (snapshot.tiebaUid.length > 0) { return snapshot.tiebaUid; }
    if (snapshot.userName.length > 0) { return snapshot.userName; }
    return '—';
  }

  @Builder
  AccountDangerRow() {
    SettingsActionRow({
      label: '退出登录',
      tone: SettingsActionTone.DANGER,
      onTap: (): void => { this.confirmLogout(); }
    })
  }

  @Builder
  AboutPane() {
    Column() {
      Column({ space: 10 }) {
        Image(appIconPreviewResource(appIconStore.currentName))
          .width(72)
          .height(72)
          .borderRadius(18)
          .objectFit(ImageFit.Cover)
          .border({ width: 0.5, color: AppTheme.DIVIDER })
        Text($r('app.string.app_name'))
          .fontSize(SettingsLayout.TITLE_SIZE)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppTheme.TEXT_MAIN)
        Text(`v${SETTINGS_APP_VERSION}`)
          .fontSize(SettingsLayout.SUB_SIZE)
          .fontColor(AppTheme.NOTE_TEXT)
      }
      .width('100%')
      .alignItems(HorizontalAlign.Center)
      .margin({ top: 8, bottom: 16 })

      SettingsCard({
        content: (): void => { this.AboutRows() }
      })
    }
    .width('100%')
  }

  @Builder
  AboutRows() {
    SettingsInfoRow({
      label: '版本',
      value: `${SETTINGS_APP_VERSION} (${SETTINGS_VERSION_CODE})`
    })
    SettingsEntryRow({
      label: '更新日志',
      onTap: (): void => { this.navigateTo(SettingsPane.CHANGELOG); }
    })
    SettingsEntryRow({
      label: '第三方库',
      onTap: (): void => { this.navigateTo(SettingsPane.THIRD_PARTY_LIBS); }
    })
    SettingsEntryRow({
      label: '免责声明',
      onTap: (): void => { this.navigateTo(SettingsPane.DISCLAIMER); }
    })
    SettingsEntryRow({
      label: 'GitHub',
      showDivider: false,
      onTap: (): void => {
        void this.confirmOpenExternalLink('前往 GitHub', '即将前往浏览器打开项目主页。',
          GITHUB_REPO_URL, '无法打开项目主页');
      }
    })
  }

  @Builder
  FeedbackPane() {
    SettingsFeedbackPane({
      onTapIssues: (): void => {
        void this.confirmOpenExternalLink('前往 GitHub Issues', '即将前往浏览器打开 GitHub Issues 页面。',
          GITHUB_ISSUES_URL, '无法打开反馈页面');
      },
      onOpenGroup: (group: SupportGroup): void => {
        void this.openSupportGroup(group);
      }
    })
  }

  @Builder
  ChangelogPane() {
    SettingsChangelogPane()
  }

  @Builder
  ThirdPartyLibsPane() {
    SettingsThirdPartyLibsPane({
      onOpenLibrary: (lib: ThirdPartyLibrary): void => {
        void this.confirmOpenExternalLink(`前往 ${lib.name}`, '即将前往浏览器打开该开源项目主页。',
          lib.url, '无法打开项目主页');
      }
    })
  }

  @Builder
  DisclaimerPane() {
    SettingsDisclaimerPane()
  }

  private async confirmOpenExternalLink(title: string, message: string, url: string,
    failMessage: string): Promise<void> {
    let confirmed: boolean = false;
    try {
      const answer: promptAction.ShowDialogSuccessResponse = await this.getUIContext().getPromptAction().showDialog({
        title: title,
        message: message,
        buttons: [
          { text: '取消', color: AppTheme.TEXT_SUB },
          { text: '确定', color: AppTheme.ACCENT_DARK }
        ]
      });
      confirmed = answer.index === 1;
    } catch (_err) {
      return;
    }
    if (!confirmed) { return; }
    const context: common.UIAbilityContext =
      this.getUIContext().getHostContext() as common.UIAbilityContext;
    context.openLink(url).catch(() => {
      this.getUIContext().getPromptAction().showToast({ message: failMessage, duration: 1800 });
    });
  }

  /** 弹窗确认后优先通过 mqqapi 直接唤起 QQ 群资料卡，未装 QQ 或失败时降级网页链接。 */
  private async openSupportGroup(group: SupportGroup): Promise<void> {
    let confirmed: boolean = false;
    try {
      const answer: promptAction.ShowDialogSuccessResponse = await this.getUIContext().getPromptAction().showDialog({
        title: `前往${group.label}`,
        message: '即将离开应用并跳转至 QQ 群页面。',
        buttons: [
          { text: '取消', color: AppTheme.TEXT_SUB },
          { text: '确定', color: AppTheme.ACCENT_DARK }
        ]
      });
      confirmed = answer.index === 1;
    } catch (_err) {
      return;
    }
    if (!confirmed) { return; }
    const context: common.UIAbilityContext =
      this.getUIContext().getHostContext() as common.UIAbilityContext;
    if (group.schemeUrl.length > 0) {
      try {
        await context.openLink(group.schemeUrl, { appLinkingOnly: false });
        return;
      } catch (_) {
      }
    }
    try {
      await context.openLink(group.url, { appLinkingOnly: false });
    } catch (_) {
      this.getUIContext().getPromptAction().showToast({ message: '无法打开 QQ 群链接', duration: 1800 });
    }
  }

  @Builder
  DataUsePane() {
    SettingsDataUsePane()
  }

  @Builder
  VersionPane() {
    SettingsVersionPane()
  }

  @Builder
  StickyAppearanceStage() {
    SettingsAppearanceStage()
  }

  @Builder
  StickyBrowsingStage() {
    SettingsBrowsingStage()
  }

  private async confirmResetNavigationLayout(): Promise<void> {
    let confirmed: boolean = false;
    try {
      const answer: promptAction.ShowDialogSuccessResponse = await this.getUIContext().getPromptAction().showDialog({
        title: '还原默认布局',
        message: '将首页顶栏、帖子列表、吧页分区栏与滑动隐藏开关还原为推荐默认值。',
        buttons: [
          { text: '取消', color: AppTheme.TEXT_SUB },
          { text: '还原默认', color: AppTheme.DANGER_TEXT }
        ]
      });
      confirmed = answer.index === 1;
    } catch (_err) {
      return;
    }
    if (!confirmed) { return; }
    try {
      const context: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
      await resetNavigationLayoutDefaults(context);
      this.layoutPreviewScene = 0;
      try {
        this.getUIContext().getPromptAction().showToast({ message: '已还原默认布局', duration: 1600 });
      } catch (_) {}
    } catch (error) {
      const msg: string = error instanceof Error ? error.message : '还原默认失败，请重试';
      try {
        this.getUIContext().getPromptAction().showToast({ message: msg, duration: 1800 });
      } catch (_) {}
    }
  }

  @Builder
  BrowsingPane() {
    SettingsGroupTitle({ title: '帖子媒体', first: true })
    SettingsCard({
      content: (): void => {
        this.CategoryRows(SettingsPane.BROWSING, ['image_layout', 'voice_player_style'])
      }
    })
    SettingsGroupTitle({ title: '画质与播放' })
    SettingsCard({
      content: (): void => {
        this.CategoryRows(SettingsPane.BROWSING, [
          'image_quality_wifi', 'image_quality_mobile', 'gif_autoplay'
        ])
      }
    })
    SettingsGroupTitle({ title: '全屏看图' })
    SettingsCard({
      content: (): void => {
        this.CategoryRows(SettingsPane.BROWSING, ['image_menu', 'super_resolution', 'long_image_minimap'])
      }
    })
    SettingsFooter({ text: '控制全屏看图时的菜单呼出方式、超分增强按钮与长图定位条。' })
  }

  @Builder
  NavigationLayoutResetRow() {
    SettingsActionRow({
      label: '还原默认布局',
      tone: SettingsActionTone.DANGER,
      onTap: (): void => { void this.confirmResetNavigationLayout(); }
    })
  }

  private layoutNavKeysForScene(): string[] {
    if (this.layoutPreviewScene === 0) {
      return ['home_top_nav_style', 'feed_card_style', 'thread_detail_style', 'action_bar_style', 'forum_tabs_style'];
    }
    if (this.layoutPreviewScene === 1) {
      return ['forum_tabs_style', 'home_top_nav_style', 'feed_card_style', 'thread_detail_style', 'action_bar_style'];
    }
    return ['thread_detail_style', 'action_bar_style', 'home_top_nav_style', 'feed_card_style', 'forum_tabs_style'];
  }

  @Builder
  NavigationLayoutPane() {
    SettingsGroupTitle({ title: '导航与结构', first: true })
    SettingsCard({
      content: (): void => {
        this.CategoryRows(SettingsPane.NAVIGATION_LAYOUT, this.layoutNavKeysForScene())
      }
    })
    SettingsGroupTitle({ title: '滑动隐藏' })
    SettingsCard({
      content: (): void => {
        this.CategoryRows(SettingsPane.NAVIGATION_LAYOUT, [
          'hide_top_navigation', 'hide_bottom_navigation', 'hide_status_bar'
        ])
      }
    })
    SettingsFooter({ text: '滑动隐藏顶栏与底栏在首页和帖子页均生效。' })
    SettingsGroupTitle({ title: '界面元素' })
    SettingsCard({
      content: (): void => {
        this.CategoryRows(SettingsPane.NAVIGATION_LAYOUT, [
          'forum_title_pill', 'home_compose_visible', 'home_follow_tab_visible', 'forum_refresh_visible', 'follow_recent_visible'
        ])
      }
    })
    SettingsCard({
      marginTop: 18,
      content: (): void => {
        this.NavigationLayoutResetRow()
      }
    })
  }

  @Builder
  GeneralSmartReachRows() {
    this.CategoryRows(SettingsPane.GENERAL, ['smart_reach'])
    if (this.state().smartReach === true) {
      Column() {
        Divider()
          .color(AppTheme.DIVIDER)
          .strokeWidth(0.5)
          .margin({ left: SettingsLayout.ROW_PAD_L })
        this.CategoryRows(SettingsPane.GENERAL,
          ['home_compose_smart_reach', 'forum_tabs_smart_reach', 'forum_sort_smart_reach', 'image_menu_smart_reach'])
      }
      .width('100%')
      .transition(motionDisclosureTransition())
    }
  }

  @Builder
  GeneralPane() {
    SettingsGroupTitle({ title: '单手握姿', first: true })
    SettingsCard({
      content: (): void => {
        this.GeneralSmartReachRows()
      }
    })
    SettingsFooter({ text: '开启后悬浮控件会随左右手握持自动换边，关闭后仍可手动拖拽。' })

    SettingsGroupTitle({ title: '浏览与启动' })
    SettingsCard({
      content: (): void => {
        this.CategoryRows(SettingsPane.GENERAL, ['forum_default_tab', 'sign_settings', 'splash_style'])
      }
    })

    SettingsGroupTitle({ title: '发帖状态' })
    SettingsCard({
      content: (): void => {
        this.CategoryRows(SettingsPane.GENERAL, ['tieba_status'])
      }
    })
    SettingsFooter({ text: '图片水印、吧务身份标记与小尾巴同步自贴吧账号配置，受接口限制暂仅支持查看。' })
  }

  @Builder
  PrivacyPane() {
    SettingsGroupTitle({ title: '内容屏蔽', first: true })
    SettingsCard({
      content: (): void => {
        this.CategoryRows(SettingsPane.PRIVACY_SETTINGS, ['forbidden_forums', 'block_manage'])
      }
    })
    SettingsGroupTitle({ title: '互动权限' })
    SettingsCard({
      content: (): void => {
        this.CategoryRows(SettingsPane.PRIVACY_SETTINGS, ['privacy_message', 'privacy_reply'])
      }
    })
    if (this.messageVm.error.length > 0) {
      SettingsStatusLine({
        kind: SettingsStatusKind.ERROR,
        message: this.messageVm.error,
        retryLabel: '重试',
        onRetry: (): void => {
          void this.messageVm.load(this.getUIContext().getHostContext() as common.UIAbilityContext);
        }
      })
    }
    SettingsGroupTitle({ title: '主页可见性' })
    SettingsCard({
      content: (): void => {
        this.CategoryRows(SettingsPane.PRIVACY_SETTINGS, ['privacy_follow', 'privacy_like'])
      }
    })
    if (this.privacyVm.error.length > 0) {
      SettingsStatusLine({
        kind: SettingsStatusKind.ERROR,
        message: this.privacyVm.error,
        retryLabel: '重试',
        onRetry: (): void => {
          void this.privacyVm.load(this.getUIContext().getHostContext() as common.UIAbilityContext);
        }
      })
    }
    SettingsGroupTitle({ title: '权限与数据' })
    SettingsCard({
      content: (): void => {
        this.CategoryRows(SettingsPane.PRIVACY_SETTINGS, ['app_permissions', 'data_use'])
      }
    })
  }

  @Builder
  HomeTopNavPreview() {
    SettingsLayoutStage({
      activeScene: this.layoutPreviewScene,
      onSceneChange: (scene: number): void => { this.layoutPreviewScene = scene; }
    })
  }

  @Builder
  VoiceStylePreviewWrap() {
    Column() {
      SettingsVoiceStylePreview()
    }
    .width('100%')
    .padding({ left: SettingsLayout.ROW_PAD_L, right: SettingsLayout.ROW_PAD_R, bottom: 12 })
  }

  /** 以稳定 key 渲染分组内各行；2~3 项互斥选项直接渲染为分段胶囊，4 项及以上保留锚定弹层。 */
  @Builder
  CategoryRows(pane: SettingsPane, keys: string[]) {
    ForEach(this.entriesFor(pane, keys), (entry: SettingsEntry, index: number) => {
      if (entry.kind === SettingsEntryKind.SWITCH) {
        SettingsSwitchRow({
          label: entry.label, sub: entry.subtitle ?? '', checked: entry.checked === true,
          interactionEnabled: entry.enabled, showDivider: index < this.entriesFor(pane, keys).length - 1,
          onToggle: (next: boolean): void => { this.applySwitchEntry(entry, next); }
        }).id(`settings-entry-${entry.key}`)
      } else if (visualThemeStore.isPaper &&
        (entry.pane === SettingsPane.TOP_NAV || entry.pane === SettingsPane.ACTION_BAR
          || entry.pane === SettingsPane.FEED_CARD_STYLE || entry.pane === SettingsPane.THREAD_DETAIL_STYLE)) {
        SettingsInfoRow({
          label: entry.label,
          value: entry.pane === SettingsPane.TOP_NAV ? '纸境品牌顶栏'
            : entry.pane === SettingsPane.ACTION_BAR ? '纸境悬浮互动栏'
            : entry.pane === SettingsPane.THREAD_DETAIL_STYLE ? '纸境连排详情' : '纸境连排列表',
          showDivider: index < this.entriesFor(pane, keys).length - 1
        }).id(`settings-entry-${entry.key}`)
      } else if (this.isSegmentedPane(entry.pane)) {
        Column() {
          SettingsSegmentRow({
            label: entry.label,
            options: this.segmentLabelsFor(entry.pane),
            selectedIndex: this.segmentSelectedIndexFor(entry.pane),
            disabledIndices: this.segmentDisabledIndicesFor(entry.pane),
            compact: this.isCompactSegmentPane(entry.pane),
            showDivider: entry.pane !== SettingsPane.VOICE_PLAYER_STYLE
              && index < this.entriesFor(pane, keys).length - 1,
            onSelect: (optionIndex: number): void => { this.pickOption(entry.pane, optionIndex); }
          }).id(`settings-entry-${entry.key}`)
          if (entry.pane === SettingsPane.VOICE_PLAYER_STYLE) {
            this.VoiceStylePreviewWrap()
            if (index < this.entriesFor(pane, keys).length - 1) {
              Divider().color(AppTheme.DIVIDER).strokeWidth(0.5).margin({ left: SettingsLayout.ROW_PAD_L })
            }
          }
        }.width('100%')
      } else if (settingsPanePresentation(entry.pane) === SettingsPanePresentation.POPUP) {
        SettingsOptionRow({
          label: entry.label, value: entry.value,
          showDivider: index < this.entriesFor(pane, keys).length - 1,
          popupOpen: this.popupKey === entry.key, items: this.optionsFor(entry.pane),
          onTap: (): void => { this.openPanePopup(entry.key, entry.pane); },
          onPick: (optionIndex: number): void => { this.pickOption(entry.pane, optionIndex); },
          onPopupClosed: (): void => { this.closePopup(); }
        }).id(`settings-entry-${entry.key}`)
      } else {
        SettingsEntryRow({
          label: entry.label,
          summary: entry.value,
          previewImage: entry.pane === SettingsPane.APP_ICON
            ? appIconPreviewResource(appIconStore.currentName) : undefined,
          showDivider: index < this.entriesFor(pane, keys).length - 1,
          onTap: (): void => { this.onEntry(entry); }
        }).id(`settings-entry-${entry.key}`)
      }
    }, (entry: SettingsEntry) => this.isSegmentedPane(entry.pane)
      ? `${entry.key}_${visualThemeStore.isPaper ? 1 : 0}`
      : settingsEntryRenderKey(entry))
  }

  // ── 顶栏 ─────────────────────────────────────────────────────────────────

  @Builder
  TitleBar() {
    Stack() {
      Row() {
        Text(this.pane === SettingsPane.FORBIDDEN_FORUMS && this.forbiddenVm.selecting ?
          (this.forbiddenVm.executing ? (this.forbiddenVm.actionMessage === '正在停止…' ? '正在停止…' :
          `正在取消 ${this.forbiddenVm.processed}/${this.forbiddenVm.preparedCount}`) :
          (this.forbiddenVm.selectedIds.length > 0 ? `已选择 ${this.forbiddenVm.selectedIds.length} 项` : '未选择')) :
          this.pane === SettingsPane.BLOCK_MANAGE && this.blacklistVm.selecting ?
          (this.blacklistVm.executing ? (this.blacklistVm.actionMessage === '正在停止…' ? '正在停止…' :
          `正在解除 ${this.blacklistVm.processed}/${this.blacklistVm.preparedCount}`) :
          (this.blacklistVm.selectedIds.length > 0 ? `已选择 ${this.blacklistVm.selectedIds.length} 项` : '未选择')) :
          settingsPageTitle(this.pane))
          .fontSize(SettingsLayout.TITLE_SIZE)
          .id('settings-title')
          .fontWeight(FontWeight.Medium)
          .fontColor(AppTheme.TEXT_MAIN)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
          .translate({ x: motionConfig.isOff ? 0 : this.paneOffset })
          .opacity(this.pane === SettingsPane.NONE
            ? (this.searchOpen ? 0 : (motionConfig.isOff ? 1 : this.paneOpacity))
            : (motionConfig.isOff ? 1 : this.paneOpacity))
      }
      .width('100%')
      .height('100%')
      .padding({
        left: 64,
        right: this.pane === SettingsPane.FORBIDDEN_FORUMS ?
          (this.forbiddenVm.selecting && this.forbiddenVm.allSelected() ? 102 : 78) :
          this.pane === SettingsPane.BLOCK_MANAGE ?
          (this.blacklistVm.selecting && this.blacklistVm.allSelected() ? 102 : 78) :
          this.pane === SettingsPane.NONE ? 64 : 16,
        top: this.statusBarH
      })
    }
    .width('100%')
    .height(this.titleBarH())
    .hitTestBehavior(HitTestMode.None)
  }
}
