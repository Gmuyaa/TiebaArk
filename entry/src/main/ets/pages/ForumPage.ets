import { topBarBlurStore } from '../common/appearance/TopBarBlurStore';
import { forumBlurTriggerOffsetVp } from '../model/TopBarBlur';
import { buildHdsTitleBarBlurStyle } from '../common/appearance/TopBarBlurStyleBuilder';
import {
  STATUS_BAR_FOG_FEATHER_VP,
  TOP_BAR_FOG_FEATHER_VP,
  TopBarFogScrim
} from '../components/TopBarBlurScrim';
import { motionConfig, motionDuration, motionSwiperCurve } from '../common/appearance/MotionPolicy';
import { haptics } from '../common/appearance/Haptics';
import { materialAdapter } from '../common/material/MaterialAdapter';
import { visualThemeStore } from '../common/appearance/VisualThemeStore';
import { FeedCardStyleStore, feedCardStyleStore } from '../common/appearance/FeedCardStyleStore';
import { SmWideColumnsStore, smWideColumnsStore } from '../common/appearance/SmWideColumnsStore';
import { ThreadCardLayout } from '../common/appearance/ThreadCardLayout';
import { FONT_SCALE_MAX_CHROME } from '../common/appearance/FontSizeScale';
import { PageState, ListFooter } from '../components/PageState';
import { RefreshSpinner, FORUM_REFRESH_OFFSET } from '../components/RefreshSpinner';
import { ForumIdentity, FORUM_AVATAR_FRAME_SIZE, FORUM_IDENTITY_INTRO_GAP, FORUM_IDENTITY_INTRO_HEIGHT, FORUM_IDENTITY_TITLE_TOP } from '../components/ForumIdentity';
import { ForumRefreshButton } from '../components/ForumRefreshButton';
import { ForumBottomGlassNav } from '../components/ForumBottomGlassNav';
import { ForumAvatarImage, forumAvatarRadius } from '../components/ForumAvatarImage';
import { ForumTitlePill } from '../components/ForumTitlePill';
import { formatForumCount } from '../model/UserProfile';
/**
 * 吧页面：某个吧的帖子列表。数据走 `/c/f/frs/page`（`TiebaApi.fetchThreadList`），列表状态复用 `ThreadListVM`，
 * 吧头关注/签到由 `ForumIdentity` 与 `ForumHeaderVM` 承接；配色沿用首页信息流那套 `AppTheme`，
 * 详情页的 `DetailTheme` 不在这里用。
 */

import { openUserByIdentity } from '../navigation/UserNavigation';
import { common } from '@kit.AbilityKit';
import { DirectoryKind } from '../model/PageDirectory';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { ContainerReader, FrameCallback, LengthMetrics, Size, promptAction } from '@kit.ArkUI';
import { HdsNavDestination, hdsEffect } from '@kit.UIDesignKit';
import { ForumTab, ThreadBrief, threadBriefIdentity } from '../model/ThreadList';
import { ThreadBriefDataSource } from '../model/ThreadBriefDataSource';
import { ListDataSource } from '../model/ListDataSource';
import { pxSourceSize } from '../utils/ImageDecodeSize';
import { TwoStageScrollToTop } from '../utils/SmoothScrollToTop';
import { feedImageInfo } from '../model/HomeFeedPresentation';
import { formatFeedTime } from '../model/TimeFormatter';
import { ThreadListVM } from '../viewmodel/ThreadListVM';
import { acquireForumPageState, ForumPageState } from '../viewmodel/ForumPageStore';
import { clearFirstPageRead, markFirstPageRead } from '../viewmodel/ForumStateStore';
import { AppTheme } from '../theme/Theme';
import { windowBreakpoint } from '../common/appearance/WindowBreakpointStore';
import { UiLayout } from '../common/appearance/UiLayout';
import {
  FEED_CONTAINER_BREAKPOINTS, FeedGridMetrics, containerEffectiveListWidthVp, containerFeedContentWidthVp,
  containerVideoColumns, containerWideMaxCapVp, containerWideMaxWidth, maxFeedMediaHeightVp,
  resolveContainerWidthVp, resolveFeedGridMetrics
} from '../common/appearance/ContainerLayout';
import { threadReuseId } from '../model/FeedHeightEstimator';
import {
  FORUM_WARM_DELAY_MS, feedCachedCount, feedPrefetchLeadItems, feedPrefetchLeadRows,
  shouldPrefetchByIndex, shouldWarmFirstPage
} from '../model/InfiniteScrollPrefetch';
import { ImageViewer } from '../components/ImageViewer';
import { closeImageTransition, imageLayerRetentionTransition } from '../components/ImageTransition';
import { ThreadPreviewCard } from '../components/ThreadPreviewCard';
import { TaggedThreadText } from '../components/TaggedThreadText';
import { HelpThreadCard } from '../components/HelpThreadCard';
import { ThreadCardActionsVM, buildCardShareMeta } from '../viewmodel/ThreadCardActionsVM';
import { AvatarComponent } from '../components/AvatarComponent';
import { imageLoadStore } from '../common/appearance/ImageLoadStore';
import { ViewerImage, viewerImagesForFeed } from '../model/ImageLoadPolicy';
import { buildThreadCardMenu } from '../components/ThreadCardMenu';
import { visibleThreads } from '../model/ThreadBlock';
import { threadBlockStore, ThreadBlockStore } from '../utils/ThreadBlockStore';
import {
  FORUM_HERO_PATTERN_COLOR_FILTER, FORUM_HERO_PATTERN_OPACITY, ForumHeroPalette, forumHeroPalette
} from '../common/appearance/ForumHeroStyle';
import { GlassBackButton } from '../components/GlassBackButton';
import { GlassCircleButton } from '../components/GlassCircleButton';
import { buildShareMoreMenu } from '../components/ShareMenuHelper';
import {
  buildForumShareUrl, formatForumShareTitle, formatShareDescription
} from '../model/SharePayload';
import { ShareWebPageOptions, shareWebPage } from '../utils/SystemShare';
import { SearchField } from '../components/SearchField';
import { cachedStatusBarVp, readStatusBarVp } from '../utils/SafeArea';
import { ForumPageParams, NavigationService, SearchResultParams } from '../navigation/AppNavigation';
import { forumDefaultTabStore } from '../common/appearance/ForumDefaultTabStore';
import { smartReachStore, SmartReachStore } from '../common/appearance/SmartReachStore';
import { homeNavigationHideStore, HomeNavigationHideStore } from '../common/appearance/HomeNavigationHideStore';
import { themeModeStore } from '../common/appearance/ThemeModeStore';

class ForumTabFrameCallback extends FrameCallback {
  private ready: () => void;
  constructor(ready: () => void) { super(); this.ready = ready; }
  onIdle(_timeLeft: number): void { this.ready(); }
}

/** 头图滚动偏移的局部响应盒：将逐帧平移隔离在独立子树内，避免触碰 HdsNavDestination 与整页重建。 */
@ObservedV2
class ForumHeroScrollOffset {
  @Trace y: number = 0;
}

@ComponentV2
struct ForumHeroTranslateBox {
  @Require @Param scrollOffset: ForumHeroScrollOffset;
  @BuilderParam content: () => void = this.emptyContent;

  @Builder
  private emptyContent() {}

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      this.content()
    }
    .width('100%')
    .translate({ y: -this.scrollOffset.y })
    .hitTestBehavior(HitTestMode.None)
  }
}

const FORUM_IDENTITY_MIN_HEIGHT: number = 116;
/** 顶部工具栏里的圆按钮尺寸（vp）：按钮底端 = TOOLBAR − (TOOLBAR − 本值) / 2。 */
const FORUM_TOOLBAR_BUTTON_SIZE: number = 40;
const FORUM_IDENTITY_BOTTOM_GAP: number = 12;
const FORUM_IDENTITY_CARD_GAP: number = 0;
/** 吧页头图高（vp）；只有纯色/平滑背景会把身份与帖子前移 */
const FORUM_COVER_FULL_HEIGHT: number = 202;

// 图与内容的重叠量（vp）：取 20 = 内容区顶部圆角半径，使圆角切点正好落在图片底边上，角内露的是图片底角而非页底楔形。
const FORUM_COVER_OVERLAP: number = 20;
const FORUM_IDENTITY_PANEL_RADIUS: number = 16;
/** 顶部工具栏内容行高；内容列表视口从其下沿开始。 */
const FORUM_TOOLBAR_HEIGHT: number = 56;
const FORUM_PANEL_RADIUS: number = 16;
const FORUM_POST_ORDER_HEIGHT: number = 28;

@ComponentV2
export struct ForumPage {
  @Local cardActions: ThreadCardActionsVM = new ThreadCardActionsVM();
  private forumSharing: boolean = false;
  @Local vm: ThreadListVM = new ThreadListVM();
  /** PageMap 注入的路由参数，唯一定义见 navigation/AppNavigation.ets 的 ForumPageParams */
  @Param routeParams: ForumPageParams | undefined = undefined;
  /** 从路由取到的吧名，同时用作顶栏标题（未加载完也能显示） */
  @Local forumName: string = '';
  @Local refreshing: boolean = false;
  @Local pullDistance: number = 0;
  private pullEligible: boolean = false;
  private pullThresholdHapticFired: boolean = false;
  @Local headerRefreshRevision: number = 0;
  /** 吧头随签到统计、简介和字号变化，列表占位使用实际内容高度。 */
  @Local forumIdentityHeight: number = FORUM_IDENTITY_MIN_HEIGHT;
  /** 吧简介是否显示（由 ForumIdentity 回调）：未关注才有，决定身份块高度与上下留白。 */
  @Local identityIntroVisible: boolean = false;
  @Local forumSearchExpanded: boolean = false;
  @Local forumSearchProgress: number = 0;
  @Local forumSearchText: string = '';
  @Local forumSearchSlotWidth: number = 40;
  @Local restorePending: boolean = false;
  @Local pinnedExpanded: boolean = false;
  /** 方案 B 底部全部分区流式面板是否展开（用于返回键拦截与底栏锁定）。 */
  @Local bottomPartitionPanelOpen: boolean = false;
  /** 方案 B 底部双件套是否因向下浏览自动隐藏。 */
  @Local bottomGlassBarHidden: boolean = false;
  /** 顶栏收起滑出动画结束后隐藏 HDS 模糊底罩，避免滑动瞬间切换 titleBar.style 导致整页重排。 */
  @Local private topBarHiddenSettled: boolean = false;
  private topBarHideTimer: number = -1;
  private navScrollDirection: number = 0;
  private navScrollDistance: number = 0;
  private navSuppressScrollUntil: number = 0;
  /**
   * 状态栏高度（vp）。窗口全屏布局下页面从 y=0 起排，Hero 的内容要自己让出这一段，否则返回键压在状态栏上
   * （既重叠又点不到，状态栏会吃掉那片触摸）。封面仍从 y=0 铺起，工具栏内容整体下移。
   */
  @Local statusBarH: number = cachedStatusBarVp();
  /** 顶栏背板进度离散档位（0 / 0.96 / 1）：仅在跨越柔雾和状态栏字色临界点时更新，避免逐帧重绘整页顶栏。 */
  @Local private toolbarProgressStage: number = 0;
  /** 顶栏背板完全盖住吧头像后为 true：英雄区头像退出、顶栏头像进场（共享元素转场）。 */
  @Local identityCovered: boolean = false;
  @Local categoryPrefs: SmartReachStore = smartReachStore;
  @Local navHidePrefs: HomeNavigationHideStore = homeNavigationHideStore;
  @Local feedCardPrefs: FeedCardStyleStore = feedCardStyleStore;
  @Local smWidePrefs: SmWideColumnsStore = smWideColumnsStore;
  @Local private containerSize: Size = { width: 0, height: 0 };
  @Local private containerWidthBp: WidthBreakpoint = WidthBreakpoint.WIDTH_SM;

  private fullBleedFeed(): boolean {
    return visualThemeStore.isPaper || this.feedCardPrefs.isFullBleed;
  }

  private effectiveContainerWidth(): number {
    return resolveContainerWidthVp(this.containerSize.width,
      this.viewportWidth > 0 ? this.viewportWidth : windowBreakpoint.widthVp);
  }

  private feedContentWidth(): number {
    const w: number = this.effectiveContainerWidth();
    return containerFeedContentWidthVp(w, containerWideMaxCapVp(w), this.fullBleedFeed(), visualThemeStore.isPaper);
  }
  private contentScrollOffset: number = 0;
  private heroScrollOffset: ForumHeroScrollOffset = new ForumHeroScrollOffset();
  @Local contentHeight: number = 500;
  @Local pageVisible: boolean = true;
  /** 进出吧页转场期间暂撤悬浮实时玻璃材质与全屏渐变模糊，避免双页叠加采样拖垮动画帧率。 */
  @Local pageTransitioning: boolean = true;
  @Local viewportWidth: number = 0;
  @Local viewportHeight: number = 0;
  @Local previewTabId: number = 0;
  /** 推入转场期间仅挂载当前激活分类，避免 Swiper 内 ForEach 首帧同步构建并测量全部分类 List。 */
  @Local private adjacentTabsReady: boolean = false;
  private adjacentTabsTimer: number = -1;
  private warmNextPageTimer: number = -1;
  private warmedForumPageKey: string = '';
  private active: boolean = true;
  private tabSwitchRevision: number = 0;
  private swiperReady: boolean = false;
  private lastSyncedHeaderOffset: number = -1;
  private tabSwiper: SwiperController = new SwiperController();
  private scrollTopController: TwoStageScrollToTop = new TwoStageScrollToTop();
  private activeTabFirstIndexInGroup: number = 0;
  private tabScrollers: Map<number, ListScroller> = new Map<number, ListScroller>();
  private tabSources: Map<number, ThreadBriefDataSource> = new Map<number, ThreadBriefDataSource>();
  private multiColumnRowSources: Map<number, ListDataSource<ThreadBrief[]>> = new Map<number, ListDataSource<ThreadBrief[]>>();
  private videoRowSources: Map<number, ListDataSource<ThreadBrief[]>> = new Map<number, ListDataSource<ThreadBrief[]>>();
  private pinnedByTab: Map<number, ThreadBrief[]> = new Map<number, ThreadBrief[]>();
  private cardTimeCache: WeakMap<ThreadBrief, string> = new WeakMap<ThreadBrief, string>();
  private cardImagesCache: WeakMap<ThreadBrief, string[]> = new WeakMap<ThreadBrief, string[]>();
  private cardMenuCache: WeakMap<ThreadBrief, MenuElement[]> = new WeakMap<ThreadBrief, MenuElement[]>();

  aboutToDisappear(): void {
    this.active = false;
    this.scrollTopController.cancel();
    if (this.adjacentTabsTimer >= 0) {
      clearTimeout(this.adjacentTabsTimer);
      this.adjacentTabsTimer = -1;
    }
    if (this.topBarHideTimer >= 0) {
      clearTimeout(this.topBarHideTimer);
      this.topBarHideTimer = -1;
    }
    this.clearWarmNextPageTimer();
    this.vm.cancelPrefetch();
    this.resetTabTransition();
  }

  @Monitor('bottomGlassBarHidden', 'forumSearchExpanded', 'bottomPartitionPanelOpen')
  private syncTopBarHiddenSettled(): void {
    if (this.topBarHideTimer >= 0) {
      clearTimeout(this.topBarHideTimer);
      this.topBarHideTimer = -1;
    }
    if (!this.topBarScrollHidden()) {
      this.topBarHiddenSettled = false;
      return;
    }
    const settleMs: number = motionDuration(220);
    if (settleMs === 0) {
      this.topBarHiddenSettled = true;
      return;
    }
    this.topBarHideTimer = setTimeout((): void => {
      this.topBarHideTimer = -1;
      if (this.active && this.topBarScrollHidden()) {
        this.topBarHiddenSettled = true;
      }
    }, settleMs);
  }

  private clearWarmNextPageTimer(): void {
    if (this.warmNextPageTimer >= 0) {
      clearTimeout(this.warmNextPageTimer);
      this.warmNextPageTimer = -1;
    }
  }

  @Monitor('vm.loadedOnce', 'vm.loading', 'vm.switchingTab', 'vm.selectedTabId', 'vm.page', 'vm.helpPartition')
  private onForumWarmupStateChanged(): void {
    if (this.vm.loading || this.vm.switchingTab) {
      this.clearWarmNextPageTimer();
      this.warmedForumPageKey = '';
      return;
    }
    this.scheduleForumFirstPageWarmup();
  }

  private scheduleForumFirstPageWarmup(): void {
    if (!this.active || !this.vm.loadedOnce || this.vm.page.currentPage !== 1) {
      return;
    }
    const tabId: number = this.activeTabId();
    const key: string = `${this.vm.forumName}:${tabId}:${this.vm.currentSort()}:${this.vm.helpPartition}`;
    if (this.warmedForumPageKey === key || this.warmNextPageTimer >= 0) {
      return;
    }
    if (!shouldWarmFirstPage(this.vm.threads.length, this.vm.page.hasMore,
      this.vm.loading || this.vm.switchingTab, this.vm.isLoadingMore, this.vm.loadMoreError.length > 0)) {
      return;
    }
    this.warmNextPageTimer = setTimeout((): void => {
      this.warmNextPageTimer = -1;
      if (!this.active || this.refreshing || this.pullEligible || this.pullDistance > 0 ||
        !this.vm.loadedOnce || this.vm.page.currentPage !== 1 || this.activeTabId() !== tabId ||
        this.warmedForumPageKey === key) {
        return;
      }
      if (!shouldWarmFirstPage(this.vm.threads.length, this.vm.page.hasMore,
        this.vm.loading || this.vm.switchingTab, this.vm.isLoadingMore, this.vm.loadMoreError.length > 0)) {
        return;
      }
      this.warmedForumPageKey = key;
      void this.vm.loadMore(this.hostContext());
    }, FORUM_WARM_DELAY_MS);
  }

  private maybePrefetchForumTab(tab: ForumTab, startInGroup: number, endInGroup: number): void {
    if (!this.active || tab.id !== this.activeTabId() || !this.vm.loadedOnce ||
      this.vm.loading || this.vm.switchingTab || this.vm.isLoadingMore ||
      !this.vm.page.hasMore || this.vm.loadMoreError.length > 0) {
      return;
    }
    if (startInGroup <= 1 && this.vm.page.currentPage === 1 && this.warmNextPageTimer >= 0) {
      return;
    }
    let headerCount: number = (tab.isHelp ? 1 : 0) + 1;
    let bodyCount: number = 0;
    let leadCount: number = 0;
    if (tab.isVideo) {
      const videoCols: number = Math.max(2, containerVideoColumns(this.effectiveContainerWidth()));
      bodyCount = this.videoRowSourceForTab(tab.id).totalCount();
      leadCount = feedPrefetchLeadRows(videoCols);
    } else {
      if (this.pinnedThreadsForTab(tab.id).length > 0) {
        headerCount += 1;
      }
      const cols: number = this.forumGridMetrics().columns;
      if (!tab.isHelp && cols > 1) {
        bodyCount = this.multiColumnRowSourceForTab(tab.id).totalCount();
        leadCount = feedPrefetchLeadRows(cols);
      } else {
        bodyCount = this.sourceForTab(tab.id).totalCount();
        leadCount = feedPrefetchLeadItems(1);
      }
    }
    if (shouldPrefetchByIndex(endInGroup, headerCount, bodyCount, leadCount)) {
      this.clearWarmNextPageTimer();
      this.warmedForumPageKey = `${this.vm.forumName}:${tab.id}:${this.vm.currentSort()}:${this.vm.helpPartition}`;
      void this.vm.loadMore(this.hostContext());
    }
  }

  private enableAdjacentTabs(): void {
    if (this.adjacentTabsTimer >= 0) {
      clearTimeout(this.adjacentTabsTimer);
      this.adjacentTabsTimer = -1;
    }
    if (!this.adjacentTabsReady) {
      this.adjacentTabsReady = true;
    }
  }

  private shouldMountTab(index: number): boolean {
    const current: number = this.selectedTabIndex();
    if (!this.adjacentTabsReady) {
      return index === current;
    }
    return Math.abs(index - current) <= 1;
  }

  private resetTabTransition(): void {
    ++this.tabSwitchRevision;
    this.previewTabId = 0;
  }

  private activeTabId(): number {
    return this.vm.selectedTabId > 0 ? this.vm.selectedTabId : 0;
  }

  private displaySelectedTabId(): number {
    return this.previewTabId > 0 ? this.previewTabId : this.vm.targetTabId();
  }

  private displayTabs(): ForumTab[] {
    if (this.vm.tabs.length > 0) { return this.vm.tabs; }
    return [new ForumTab()];
  }

  private selectedTabIndex(): number {
    const targetId: number = this.displaySelectedTabId();
    const index: number = this.vm.tabs.findIndex((tab: ForumTab): boolean => tab.id === targetId);
    return index >= 0 ? index : 0;
  }

  private scrollerForTab(tabId: number): ListScroller {
    let scroller: ListScroller | undefined = this.tabScrollers.get(tabId);
    if (scroller === undefined) {
      scroller = new ListScroller();
      this.tabScrollers.set(tabId, scroller);
    }
    return scroller;
  }

  private activeScroller(): ListScroller {
    return this.scrollerForTab(this.activeTabId());
  }

  private boundTabScrollers(): ListScroller[] {
    const tabs: ForumTab[] = this.displayTabs();
    const list: ListScroller[] = [];
    for (let i: number = 0; i < tabs.length; i++) {
      list.push(this.scrollerForTab(tabs[i].id));
    }
    return list;
  }

  private sourceForTab(tabId: number): ThreadBriefDataSource {
    let source: ThreadBriefDataSource | undefined = this.tabSources.get(tabId);
    if (source === undefined) {
      source = new ThreadBriefDataSource();
      source.sync(this.regularThreadsForTab(tabId));
      this.tabSources.set(tabId, source);
    }
    return source;
  }
  /** 全屏看图（与本页帖子导航分离，点图片只开查看器、不进帖） */
  @Local viewerUrls: string[] = [];
  @Local viewerItems: ViewerImage[] = [];
  @Local viewerIndex: number = 0;

  private pageState: ForumPageState | undefined = undefined;

  aboutToAppear(): void {
    this.active = true;
    this.pageTransitioning = true;
    this.adjacentTabsReady = false;
    if (this.adjacentTabsTimer >= 0) { clearTimeout(this.adjacentTabsTimer); }
    this.adjacentTabsTimer = setTimeout((): void => {
      this.adjacentTabsTimer = -1;
      if (this.active) { this.adjacentTabsReady = true; }
    }, 450);
    this.categoryPrefs.load(this.hostContext());
    void this.navHidePrefs.load(this.hostContext());

    let name: string = '';
    if (this.routeParams !== undefined && this.routeParams.forumName !== undefined) {
      name = this.routeParams.forumName.trim();
    }
    hilog.info(0x0, 'ForumPageNav', 'aboutToAppear forumName=%{public}s', name);
    this.forumName = name;
    readStatusBarVp(this.hostContext()).then((vp: number) => {
      this.statusBarH = vp;
    }).catch(() => {
      // 拿不到就保持兜底值，Hero 只偏差几像素
    });
    // 吧名为空就不发请求：空论坛名在服务端只会换来一次 110001，走"没拿到吧名"的空态更诚实
    if (name.length === 0) {
      return;
    }

    void threadBlockStore.load(this.hostContext());
    const pageState: ForumPageState = acquireForumPageState(name);
    this.pageState = pageState;
    this.vm = pageState.vm;
    /* 复用缓存进入时数据已在 VM 里：先把数据源对齐，避免 LazyForEach 首帧是空的。 */
    this.syncThreadSource();
    this.restorePending = pageState.scrollOffset > 0;
    // 返回本页复用缓存；偏好变更后再次进入同一吧时重新按新默认分区加载。
    const context: common.UIAbilityContext = this.hostContext();
    // 首包马上要拉（或点击时已预发起）：先登记，吧头状态直接等这份回包，不再另发 rn=1 请求。
    if (!this.vm.loadedOnce) { markFirstPageRead(name); }
    void forumDefaultTabStore.load(context).then(() => {
      if (!this.active || this.pageState !== pageState) { return; }
      if (pageState.defaultTab !== forumDefaultTabStore.value) {
        pageState.defaultTab = forumDefaultTabStore.value;
        pageState.scrollOffset = 0;
        this.restorePending = false;
        this.vm.selectedTabId = 0;
        this.vm.loadedOnce = false;
      }
      if (!this.vm.loadedOnce && !this.vm.loading) {
        void this.vm.refresh(context, name);
      } else if (this.vm.loadedOnce) {
        // 有缓存直接复用、不再刷新：撤销登记，避免吧头空等首包。
        clearFirstPageRead(name);
      }
    }).catch(() => {});
  }

  private hostContext(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  private openForumDirectory(kind: DirectoryKind): void {
    if (this.vm.forum.id <= 0) {
      try { this.getUIContext().getPromptAction().showToast({ message: '吧资料尚未加载，请稍后重试' }); } catch (_) {}
      return;
    }
    this.saveScrollPosition();
    NavigationService.openDirectory({
      kind,
      id: this.vm.forum.id,
      forumName: this.titleText(),
      fromForum: true
    });
  }

  /**
   * 打开吧成员页。与 `openForumDirectory` 同一前置：`getMemberInfo` 只认 `forum_id`，拿不到 fid 就如实提示，
   * 不发必然失败的请求。
   */
  private openForumMember(): void {
    if (this.vm.forum.id <= 0) {
      try { this.getUIContext().getPromptAction().showToast({ message: '吧成员尚未加载，请稍后重试' }); } catch (_) {}
      return;
    }
    this.saveScrollPosition();
    NavigationService.openForumMember({ forumId: this.vm.forum.id, forumName: this.titleText() });
  }

  /** 顶栏与正文一律以路由里的吧名为准；接口回包里的吧名只用于兜底 */
  private titleText(): string {
    if (this.forumName.length > 0) {
      return this.forumName;
    }
    return this.vm.forum.name.length > 0 ? this.vm.forum.name : '吧';
  }

  private openForumSearch(): void {
    if (this.forumSearchExpanded) { return; }
    this.forumSearchExpanded = true;
    motionConfig.animate(this.getUIContext(), motionConfig.standardParam(), (): void => {
      this.forumSearchProgress = 1;
    });
    setTimeout((): void => {
      if (this.active && this.pageVisible && this.forumSearchExpanded) {
        this.getUIContext().getFocusController().requestFocus('forum-search-input');
      }
    }, 280);
  }

  private closeForumSearch(): void {
    this.getUIContext().getFocusController().clearFocus();
    this.forumSearchExpanded = false;
    motionConfig.animate(this.getUIContext(), motionConfig.standardParam(), (): void => {
      this.forumSearchProgress = 0;
    });
  }

  private submitForumSearch(): void {
    const word: string = this.forumSearchText.trim();
    if (word.length === 0) { return; }
    const name: string = this.forumName.trim();
    if (name.length === 0) {
      try { this.getUIContext().getPromptAction().showToast({ message: '吧名尚未加载，请稍后重试' }); } catch (_) {}
      return;
    }
    this.saveScrollPosition();
    this.closeForumSearch();
    NavigationService.openSearchResult({ forumName: name, word } as SearchResultParams);
  }

  private async handleRefresh(scrollToContentTop: boolean = false): Promise<void> {
    if (this.refreshing || this.vm.loading || this.vm.isLoadingMore || this.vm.switchingTab) {
      if (!this.refreshing) { this.settlePullDistance(0); }
      return;
    }
    this.refreshing = true;
    this.settlePullDistance(FORUM_REFRESH_OFFSET);
    // 悬浮刷新按钮：先回顶再刷新。回顶是点击后的即时反馈，等网络回来再滚会让"点了没反应"和"出来先蹦一下"同时发生。
    if (scrollToContentTop) { this.scrollToThreadsTop(); }
    try {
      await this.vm.refresh(this.hostContext(), this.forumName, this.vm.loadedOnce);
      if (this.vm.errorText.length > 0) {
        try { this.getUIContext().getPromptAction().showToast({ message: this.vm.errorText, duration: 1800 }); } catch (_) {}
      }
    } finally {
      // 内容区刷新动画随请求结束收起。
      this.refreshing = false;
      if (this.active) { this.settlePullDistance(0); }
    }
  }

  /**
   * 帖子区顶部在 List 内的偏移 = 第一项「图下露出段」的高度（`coverSpacerHeight`）。
   * 不能用 `heroHeight() - FORUM_TOOLBAR_HEIGHT`：heroHeight() 含吧信息本体高与两处间距，而本体画在 hero 浮层里、
   * 不占列表高度，回顶会多滚一段并被吸顶分类栏盖住（表现为「回顶后最顶上那张卡的头像行看不见」）。
   */
  private contentTopOffset(): number {
    return this.coverSpacerHeight();
  }

  /** 滚到帖子区顶部（头图与工具栏之下）；远距先瞬移至顶部附近再平滑刹停，避免长列表途经大量卡片掉帧。 */
  private scrollToThreadsTop(): void {
    if (!this.active) { return; }
    const top: number = this.contentTopOffset();
    this.scrollActiveTabTo(top, false);
    if (this.pageState !== undefined) { this.pageState.scrollOffset = top; }
  }

  private scrollActiveTabTo(targetOffset: number, revealNav: boolean): void {
    const scroller: ListScroller = this.activeScroller();
    let currentOffset: number = this.contentScrollOffset;
    try {
      currentOffset = scroller.currentOffset().yOffset;
    } catch (_err) {}
    const tab: ForumTab | undefined = this.displayTabs().find((t: ForumTab): boolean => t.id === this.activeTabId());
    const isMultiRow: boolean = tab !== undefined &&
      (tab.isVideo || (!tab.isHelp && this.forumGridMetrics().columns > 1));
    const thresholdInGroup: number = isMultiRow ? 3 : 6;
    const jumpInGroup: number = isMultiRow ? 2 : 4;
    const currentInGroup: number = this.activeTabFirstIndexInGroup;
    const isFar: boolean = currentInGroup > thresholdInGroup || currentOffset > targetOffset + 1400;
    if (revealNav) {
      this.navSuppressScrollUntil = Date.now() + 360;
    }
    this.scrollTopController.runByOffset(
      scroller,
      isFar,
      targetOffset,
      !motionConfig.isOff,
      (): void => {
        if (currentInGroup > 1) {
          const safeJump: number = Math.max(1, Math.min(jumpInGroup, currentInGroup - 1));
          scroller.scrollToItemInGroup(1, safeJump, false, ScrollAlign.START);
        } else {
          scroller.scrollTo({ xOffset: 0, yOffset: targetOffset + 900, animation: false });
        }
      },
      revealNav ? (): void => {
        this.bottomGlassBarHidden = false;
      } : undefined
    );
  }

  /** 超过刷新带高后连续减小跟手比例，避免固定封顶形成硬挡板。 */
  private dampedPullDistance(offset: number): number {
    const raw: number = Math.max(0, offset * 0.4);
    if (raw <= FORUM_REFRESH_OFFSET) { return raw; }
    const resistance: number = 64;
    return FORUM_REFRESH_OFFSET + resistance * Math.log(1 + (raw - FORUM_REFRESH_OFFSET) / resistance);
  }

  private settlePullDistance(distance: number): void {
    motionConfig.animate(this.getUIContext(), motionConfig.standardParam(), (): void => {
      this.pullDistance = distance;
    });
  }

  private saveScrollPosition(): void {
    if (this.pageState === undefined) {
      return;
    }
    try {
      this.pageState.scrollOffset = this.activeScroller().currentOffset().yOffset;
    } catch (err) {
      // List 尚未绑定时保持已有位置，不影响跳转。
    }
  }

  private restoreScrollPosition(): void {
    if (!this.restorePending || this.pageState === undefined) {
      return;
    }
    this.restorePending = false;
    if (this.pageState.scrollOffset > 0) {
      this.activeScroller().scrollTo({
        xOffset: 0,
        yOffset: this.pageState.scrollOffset,
        animation: false
      });
    }
  }

  /** 同步非当前分类的折叠头滚动位置，保证 Swiper 横滑时头图与吸顶栏纹丝不动。 */
  private syncInactiveTabHeaders(activeId: number, headerOffset: number): void {
    const dock: number = this.coverSpacerHeight();
    const clamped: number = Math.max(0, Math.min(headerOffset, dock));
    this.tabScrollers.forEach((scroller: ListScroller, id: number): void => {
      if (id === activeId) { return; }
      try {
        const current: number = scroller.currentOffset().yOffset;
        if (clamped < dock - 0.5) {
          if (Math.abs(current - clamped) > 0.5) {
            scroller.scrollTo({ xOffset: 0, yOffset: clamped, animation: false });
          }
        } else if (current < dock - 0.5) {
          scroller.scrollTo({ xOffset: 0, yOffset: dock, animation: false });
        }
      } catch (_err) {
        // 邻页 List 尚未挂载时忽略，挂载时由 alignTabScrollerOnAppear 对齐。
      }
    });
  }

  private alignTabScrollerOnAppear(tabId: number): void {
    const headerOffset: number = Math.min(this.contentScrollOffset, this.coverSpacerHeight());
    if (headerOffset <= 0.5) { return; }
    try {
      const scroller: ListScroller = this.scrollerForTab(tabId);
      const current: number = scroller.currentOffset().yOffset;
      if (current < headerOffset - 0.5) {
        scroller.scrollTo({ xOffset: 0, yOffset: headerOffset, animation: false });
      }
    } catch (_err) {}
  }

  /** 吧信息与帖子同列表滚动；分类吸顶位置是工具栏下沿。 */
  private syncTabsSticky(tabId: number = this.activeTabId()): void {
    if (tabId !== this.activeTabId()) { return; }
    let offset: number = 0;
    try {
      offset = this.scrollerForTab(tabId).currentOffset().yOffset;
    } catch (_err) {
      return;
    }
    const distance: number = this.heroHeight() - FORUM_TOOLBAR_HEIGHT;
    const clampedOffset: number = Math.max(0, offset);
    if (clampedOffset < 50 || this.bottomPartitionPanelOpen || this.forumSearchExpanded) {
      if (this.bottomGlassBarHidden) { this.bottomGlassBarHidden = false; }
      this.navScrollDistance = 0;
    }
    // 头图完全滚出视口且顶栏模糊饱和后夹紧上限，长距离滑帖期间不再写响应态。
    const visualCap: number = Math.max(
      this.coverHeight() + this.statusBarH + 8,
      this.coverSpacerHeight() + topBarBlurStore.blurSaturateOffsetVp()
    );
    const cappedOffset: number = Math.min(clampedOffset, visualCap);
    if (this.contentScrollOffset !== cappedOffset) {
      this.contentScrollOffset = cappedOffset;
    }
    const heroCap: number = this.coverHeight() + this.statusBarH + 8;
    const nextHeroY: number = Math.min(clampedOffset, heroCap);
    if (this.heroScrollOffset.y !== nextHeroY) {
      this.heroScrollOffset.y = nextHeroY;
    }
    const spacer: number = this.coverSpacerHeight();
    const rawProgress: number = spacer > 0 ? Math.max(0, Math.min(1, cappedOffset / spacer)) : 1;
    const nextStage: number = rawProgress >= 1 ? 1 : (rawProgress >= 0.96 ? 0.96 : 0);
    if (this.toolbarProgressStage !== nextStage) {
      this.toolbarProgressStage = nextStage;
    }
    // 顶栏完全盖住吧头像这一刻：头像+吧名用共享元素转场进顶栏。
    const covered: boolean = offset >= this.avatarCoverOffset();
    if (covered !== this.identityCovered) {
      motionConfig.animate(this.getUIContext(), motionConfig.fadeParam(180, 110), (): void => {
        this.identityCovered = covered;
      });
    }
    const headerOffset: number = Math.min(this.contentScrollOffset, spacer);
    if (Math.abs(headerOffset - this.lastSyncedHeaderOffset) > 0.5) {
      this.lastSyncedHeaderOffset = headerOffset;
      this.syncInactiveTabHeaders(tabId, headerOffset);
    }
  }

  /**
   * 「顶栏完全盖住吧头像」对应的滚动量。hero 整体被 translate(-offset)，头像底边的屏幕 y = 布局 y - offset，
   * 压到顶栏下沿（statusBarH + 工具栏高）即交接点。全部用现有几何常量直接算，不依赖运行时测量。
   */
  private avatarCoverOffset(): number {
    const avatarBottom: number = this.coverHeight() - FORUM_COVER_OVERLAP - this.identityGap();
    return Math.max(0, avatarBottom - FORUM_TOOLBAR_HEIGHT);
  }

  private goBack(): void {
    if (this.forumSearchExpanded) { this.closeForumSearch(); return; }
    this.pageTransitioning = true;
    NavigationService.back();
  }

  private openThread(item: ThreadBrief): void {

    this.saveScrollPosition();

    NavigationService.openThreadDetail({
      tid: item.tid, replyCount: item.replyCount, forumName: this.forumName
    });
  }

  /**
   * 点开某张预览图：查看器里看的是原图（服务端给了 `origin` 就用它），
   * 与首页 `openFeedImages` 同一口径。导航仍由本页负责（点帖子标题/卡片才进帖）。
   */
  private openImages(images: string[], index: number): void {
    this.viewerUrls = images.map((url: string): string => feedImageInfo(url).origin || url);
    this.viewerItems = viewerImagesForFeed(images);
    this.viewerIndex = index;
  }

  private partitionTabThreads(tabId: number): ThreadBrief[][] {
    const filtered: ThreadBrief[] = visibleThreads(this.vm.threadsForTab(tabId), threadBlockStore.rules(), false);
    const pinned: ThreadBrief[] = [];
    const regular: ThreadBrief[] = [];
    for (let i = 0; i < filtered.length; i++) {
      const item: ThreadBrief = filtered[i];
      if (item.isVideo) { continue; }
      if (item.isTop) { pinned.push(item); }
      else { regular.push(item); }
    }
    return [pinned, regular];
  }

  private pinnedThreadsForTab(tabId: number): ThreadBrief[] {
    void this.vm.tabSnapshotRevision;
    const cached: ThreadBrief[] | undefined = this.pinnedByTab.get(tabId);
    if (cached !== undefined) { return cached; }
    const partitioned: ThreadBrief[][] = this.partitionTabThreads(tabId);
    this.pinnedByTab.set(tabId, partitioned[0]);
    return partitioned[0];
  }

  private regularThreadsForTab(tabId: number): ThreadBrief[] {
    void this.vm.tabSnapshotRevision;
    return this.partitionTabThreads(tabId)[1];
  }

  private chunkThreadsByColumns(items: ThreadBrief[], cols: number): ThreadBrief[][] {
    const safeCols: number = Math.max(1, cols);
    const rows: ThreadBrief[][] = [];
    for (let i: number = 0; i < items.length; i += safeCols) {
      rows.push(items.slice(i, i + safeCols));
    }
    return rows;
  }

  private rowKeyOf(row: ThreadBrief[]): string {
    return row.map((item: ThreadBrief): string => this.cardKey(item)).join('|');
  }

  private multiColumnRowSourceForTab(tabId: number): ListDataSource<ThreadBrief[]> {
    let source: ListDataSource<ThreadBrief[]> | undefined = this.multiColumnRowSources.get(tabId);
    if (source === undefined) {
      source = new ListDataSource<ThreadBrief[]>();
      this.multiColumnRowSources.set(tabId, source);
      const regular: ThreadBrief[] = this.regularThreadsForTab(tabId);
      const cols: number = Math.max(1, this.forumGridMetrics().columns);
      source.sync(this.chunkThreadsByColumns(regular, cols), (row: ThreadBrief[]): string => this.rowKeyOf(row));
    }
    return source;
  }

  private videoRowSourceForTab(tabId: number): ListDataSource<ThreadBrief[]> {
    let source: ListDataSource<ThreadBrief[]> | undefined = this.videoRowSources.get(tabId);
    if (source === undefined) {
      source = new ListDataSource<ThreadBrief[]>();
      this.videoRowSources.set(tabId, source);
      const videos: ThreadBrief[] = this.videoItemsForTab(tabId);
      const cols: number = Math.max(2, containerVideoColumns(this.effectiveContainerWidth()));
      source.sync(this.chunkThreadsByColumns(videos, cols),
        (row: ThreadBrief[]): string => row.map((it: ThreadBrief): string => `${it.tid}`).join('|'));
    }
    return source;
  }

  private stablePostedTime(item: ThreadBrief): string {
    let cached: string | undefined = this.cardTimeCache.get(item);
    if (cached === undefined) {
      cached = formatFeedTime(item.postedMs, Date.now());
      this.cardTimeCache.set(item, cached);
    }
    return cached;
  }

  private stableCardImages(item: ThreadBrief): string[] {
    let cached: string[] | undefined = this.cardImagesCache.get(item);
    if (cached === undefined) {
      cached = item.images.length > 0 ? item.images : (item.coverImage.length > 0 ? [item.coverImage] : []);
      this.cardImagesCache.set(item, cached);
    }
    return cached;
  }

  private stableCardMenu(item: ThreadBrief): MenuElement[] {
    let cached: MenuElement[] | undefined = this.cardMenuCache.get(item);
    if (cached === undefined) {
      cached = buildThreadCardMenu(this.getUIContext(), item);
      this.cardMenuCache.set(item, cached);
    }
    return cached;
  }

  @Local blocks: ThreadBlockStore = threadBlockStore;

  @Monitor('vm.threads')
  syncActiveTabSource(): void {
    const activeId: number = this.activeTabId();
    const cols: number = Math.max(1, this.forumGridMetrics().columns);
    const activePart: ThreadBrief[][] = this.partitionTabThreads(activeId);
    this.pinnedByTab.set(activeId, activePart[0]);
    this.sourceForTab(activeId).sync(activePart[1]);
    if (cols > 1 || this.multiColumnRowSources.has(activeId)) {
      this.multiColumnRowSourceForTab(activeId).sync(
        this.chunkThreadsByColumns(activePart[1], cols),
        (row: ThreadBrief[]): string => this.rowKeyOf(row)
      );
    }
    const videoSource: ListDataSource<ThreadBrief[]> | undefined = this.videoRowSources.get(activeId);
    if (videoSource !== undefined) {
      const videoCols: number = Math.max(2, containerVideoColumns(this.effectiveContainerWidth()));
      videoSource.sync(this.chunkThreadsByColumns(this.videoItemsForTab(activeId), videoCols),
        (row: ThreadBrief[]): string => row.map((it: ThreadBrief): string => `${it.tid}`).join('|'));
    }
  }

  @Monitor('vm.tabSnapshotRevision', 'blocks.hidden', 'blocks.blockedForums', 'blocks.blockedUsers', 'containerSize', 'smWidePrefs.columns')
  syncThreadSource(): void {
    this.pinnedByTab.clear();
    const cols: number = Math.max(1, this.forumGridMetrics().columns);
    const videoCols: number = Math.max(2, containerVideoColumns(this.effectiveContainerWidth()));
    const activeId: number = this.activeTabId();
    const activePart: ThreadBrief[][] = this.partitionTabThreads(activeId);
    this.pinnedByTab.set(activeId, activePart[0]);
    this.sourceForTab(activeId).sync(activePart[1]);
    if (cols > 1 || this.multiColumnRowSources.has(activeId)) {
      this.multiColumnRowSourceForTab(activeId).sync(
        this.chunkThreadsByColumns(activePart[1], cols),
        (row: ThreadBrief[]): string => this.rowKeyOf(row)
      );
    }
    this.tabSources.forEach((source: ThreadBriefDataSource, tabId: number): void => {
      if (tabId !== activeId) {
        const part: ThreadBrief[][] = this.partitionTabThreads(tabId);
        this.pinnedByTab.set(tabId, part[0]);
        source.sync(part[1]);
        const multi: ListDataSource<ThreadBrief[]> | undefined = this.multiColumnRowSources.get(tabId);
        if (multi !== undefined) {
          multi.sync(this.chunkThreadsByColumns(part[1], cols),
            (row: ThreadBrief[]): string => this.rowKeyOf(row));
        }
      }
    });
    this.videoRowSources.forEach((source: ListDataSource<ThreadBrief[]>, tabId: number): void => {
      const videos: ThreadBrief[] = this.videoItemsForTab(tabId);
      source.sync(this.chunkThreadsByColumns(videos, videoCols),
        (row: ThreadBrief[]): string => row.map((it: ThreadBrief): string => `${it.tid}`).join('|'));
    });
  }

  @Monitor('vm.tabs', 'vm.selectedTabId')
  syncSwiperSelection(): void {
    if (!this.swiperReady || this.previewTabId > 0) { return; }
    const index: number = this.vm.tabs.findIndex((tab: ForumTab): boolean => tab.id === this.vm.selectedTabId);
    if (index >= 0) {
      this.tabSwiper.changeIndex(index, false);
      // ForEach 扩展子页在下一帧提交到原生 Swiper：帧回调内再对齐一次，避免同步调用时子页数未更新被忽略。
      this.getUIContext().postFrameCallback(new ForumTabFrameCallback((): void => {
        if (!this.active || !this.swiperReady || this.previewTabId > 0) { return; }
        const settled: number = this.vm.tabs.findIndex((tab: ForumTab): boolean => tab.id === this.vm.selectedTabId);
        if (settled >= 0) {
          this.tabSwiper.changeIndex(settled, false);
        }
      }));
    }
  }

  /**
   * 卡片键值：对象身份 + 递增号，与首页 `ForumListView.cardKey` 同口径。
   * `ThreadCard` 是 @Builder 值传递，只有键变了 `Repeat` 才会把刷新后的新对象当成新项重建，
   * 否则同 tid 的新数据会沿用旧节点内容（见官方"与 @Builder 混用时状态变量未刷新"）。
   */
  private cardKeys: WeakMap<ThreadBrief, string> = new WeakMap();
  private nextCardKey: number = 0;

  private cardKey(item: ThreadBrief): string {
    let key: string | undefined = this.cardKeys.get(item);
    if (key === undefined) {
      key = `${threadBriefIdentity(item)}-${++this.nextCardKey}`;
      this.cardKeys.set(item, key);
    }
    return key;
  }

  private visiblePinnedThreads(items: ThreadBrief[]): ThreadBrief[] {
    return this.pinnedExpanded ? items : items.slice(0, 1);
  }

  private lightStatusBar(): boolean {
    // 首帧即渲染封面，封面在顶部时保持浅色状态栏字，收拢后跟随页面主题。
    return themeModeStore.isDark || this.viewerUrls.length > 0 || this.forumSearchExpanded ||
      (this.forumName.length > 0 && this.toolbarBackgroundProgress() < 1);
  }

  build() {
    // 工具栏固定；吧信息、分类和帖子在同一列表中滚动。
    HdsNavDestination() {
      ContainerReader({
        size: this.containerSize!!,
        widthBreakpoint: this.containerWidthBp!!
      }) {
        /*
         * 图片查看器挂在本页内容之上的 Stack 层（与 ThreadDetail 同一挂法）：
         * 触点在图片上时由图片的 onClick 消费，卡片自身的"进帖"点击不会被触发。
         */
        Stack({ alignContent: Alignment.BottomEnd }) {
          Column() {
            if (this.forumName.length > 0) {
              this.ThreadList()
            } else {
              this.TopBar()
              this.StatusView('没有拿到吧名')
            }
          }
          .width('100%')
          .height(LayoutPolicy.matchParent)
          .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.TOP, LayoutSafeAreaEdge.BOTTOM])
          .clip(false)
          .backgroundColor(AppTheme.BG)
          .renderGroup(this.pageTransitioning)

          TopBarFogScrim({
            visible: this.forumName.length > 0 && this.viewerUrls.length === 0 &&
              !this.forumSearchExpanded && this.toolbarBackgroundProgress() >= 0.96,
            coreHeight: this.topBarScrollHidden() ? this.statusBarH : this.statusBarH + FORUM_TOOLBAR_HEIGHT,
            featherHeight: this.topBarScrollHidden() ? STATUS_BAR_FOG_FEATHER_VP : TOP_BAR_FOG_FEATHER_VP,
            hdsPaired: !this.topBarScrollHidden()
          })
            .position({ x: 0, y: 0 })

          // Viewer 覆盖已有控件，避免关图重建材质与重播刷新按钮入场动画。
          if (this.forumName.length > 0 && this.vm.loadedOnce) {
            ForumBottomGlassNav({
              tabs: this.vm.tabs,
              selectedId: this.displaySelectedTabId(),
              currentSort: this.vm.currentSort(),
              sortEnabled: !this.vm.loading && !this.vm.switchingTab && !this.vm.isLoadingMore && this.vm.hasPostOrder(),
              selectionEnabled: !this.vm.loading || this.vm.switchingTab,
              viewportWidth: this.viewportWidth,
              viewportHeight: this.viewportHeight,
              barHidden: this.bottomBarScrollHidden(),
              active: this.pageVisible && this.viewerUrls.length === 0 && !this.forumSearchExpanded,
              visible: !(this.forumSearchExpanded || this.pageTransitioning),
              panelOpen: this.bottomPartitionPanelOpen,
              onPanelOpenChange: (open: boolean): void => {
                this.bottomPartitionPanelOpen = open;
                if (open) { this.bottomGlassBarHidden = false; }
              },
              onSelectTab: (tab: ForumTab, index: number): void => {
                void this.selectForumTab(tab, index);
              },
              onToggleSort: (): void => {
                void this.toggleBottomPostOrder();
              },
              onSelectSort: (sort: number): void => {
                void this.setBottomPostOrder(sort);
              }
            })
            if (this.categoryPrefs.forumRefreshVisible) {
              ForumRefreshButton({ viewportWidth: this.viewportWidth, viewportHeight: this.viewportHeight,
                topInset: this.statusBarH + FORUM_TOOLBAR_HEIGHT,
                active: this.pageVisible && this.viewerUrls.length === 0 && !this.forumSearchExpanded,
                visible: !(this.forumSearchExpanded || this.pageTransitioning),
                busy: this.refreshing || this.vm.loading || this.vm.isLoadingMore || this.vm.switchingTab,
                obstacleX: 0, obstacleY: 0, obstacleWidth: 0, obstacleHeight: 0,
                onRefresh: (): void => {
                  if (!this.refreshing && !this.vm.loading && !this.vm.isLoadingMore && !this.vm.switchingTab) {
                    void this.handleRefresh(true);
                  }
                } })
            }
          }

          if (this.viewerUrls.length > 0) {
            ImageViewer({ imageUrls: this.viewerUrls, images: this.viewerItems, initialIndex: this.viewerIndex,
              onClose: (): void => { this.viewerUrls = []; this.viewerItems = []; this.viewerIndex = 0; } })
              .zIndex(100)
              .transition(imageLayerRetentionTransition())
          }
        }
        .width('100%')
        .height(LayoutPolicy.matchParent)
        .onSizeChange((_old: SizeOptions, area: SizeOptions): void => {
          this.viewportWidth = Number(area.width); this.viewportHeight = Number(area.height);
        })
      }
      .breakpointConfig({ width: [600, 840] })
      .width('100%')
      .height('100%')
    }
    .titleBar({
      style: buildHdsTitleBarBlurStyle(
        topBarBlurStore.snapshot(),
        !this.forumSearchExpanded && !this.pageTransitioning,
        forumBlurTriggerOffsetVp(topBarBlurStore.sensitivity, this.coverSpacerHeight())
      ),
      content: { stackBuilder: (): void => { this.HdsForumToolbar(); } }
    })
    .hideBackButton(true)
    .hideTitleBar(this.forumName.length === 0 || this.viewerUrls.length > 0)
    .bindToScrollable(this.boundTabScrollers())
    .systemBarStyle(
      { statusBarContentColor: AppTheme.statusBarColor(this.lightStatusBar()) },
      { statusBarContentColor: AppTheme.statusBarColor(this.lightStatusBar()) }
    )
    .onWillShow((): void => { this.pageTransitioning = true; })
    .onShown((): void => { this.pageVisible = true; this.pageTransitioning = false; })
    .onWillHide((): void => { this.pageTransitioning = true; })
    .onHidden((): void => { this.pageVisible = false; this.resetTabTransition(); })
    .onBackPressed((): boolean => {
      if (this.viewerUrls.length > 0) {
        closeImageTransition(this.getUIContext(), (): void => {
          this.viewerUrls = [];
          this.viewerIndex = 0;
        });
        return true;
      }
      if (this.bottomPartitionPanelOpen) {
        this.bottomPartitionPanelOpen = false;
        return true;
      }
      if (!this.forumSearchExpanded) { return false; }
      this.closeForumSearch();
      return true;
    })
  }

  /** 无有效吧名时使用的普通顶栏。同样要让出状态栏（页面从 y=0 起排） */
  @Builder
  TopBar() {
    Row({ space: 10 }) {
      // 返回：全站统一的玻璃圆按钮（`components/GlassBackButton.ets`）
      GlassBackButton({
        onTap: (): void => {
          this.goBack();
        }
      })

      Text(this.titleText().endsWith('吧') ? this.titleText() : `${this.titleText()}吧`)
        .fontSize(UiLayout.HEADER_TITLE)
        .maxFontScale(FONT_SCALE_MAX_CHROME)
        .fontWeight(600)
        .fontColor(AppTheme.TEXT_MAIN)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      .layoutWeight(1)
    }
    .width('100%')
    .height(60 + this.statusBarH)
    .padding({ left: 4, right: 14, top: this.statusBarH })
    .alignItems(VerticalAlign.Center)
    .backgroundColor(AppTheme.CARD)
  }

  @Builder
  ForumHeroBackdrop() {
    Stack({ alignContent: Alignment.TopStart }) {
      // 背景尺寸和裁切不随检测变化，只有前景List的留白按内容决定。
      Column()
        .width('100%')
        .height(this.coverHeight() + this.statusBarH)
        .backgroundColor(this.heroPalette().topColor)

      if (this.vm.heroHeadline.length > 0) {
        this.ForumHeadlineImage(this.vm.heroHeadline)
        Column().width('100%').height(this.coverHeight() + this.statusBarH).backgroundColor('#40000000')
          .hitTestBehavior(HitTestMode.None)
      }

      if (this.vm.heroHeadline.length === 0 && this.vm.forum.heroImage.length > 0) {
        Image(this.vm.forum.heroImage)
          .width('100%')
          .height(this.coverHeight() + this.statusBarH)
          .objectFit(ImageFit.Cover)
          .interpolation(ImageInterpolation.High)
          .colorFilter(FORUM_HERO_PATTERN_COLOR_FILTER)
          .opacity(FORUM_HERO_PATTERN_OPACITY)
      }

      // 吧信息直接落在图上：白字，头像白描边、不跨界。
      // 图保持原样式（184 高 + 24 重叠）。用 bottom 定位让浮层底边贴住图的下沿，
      // 内容向上生长——无论排多高都不会越过图边被裁（顶部方向曾被裁，见 lay_k 实测）。
      Column() {
        // 身份块整块吸收点击，关掉签到/关注按钮的点击穿透。
        // hero 层是 HitTestMode.None，身份块空白处的点击会继续落到列表里的「查看完整封面」行，
        // 于是点签到/关注按钮的边角会连带把封面大图打开。这里用一个空点击把身份块范围内的
        // 触摸留在本层：只吸收点击，不拦拖动，列表仍可从身份块上起手滚动。
        Column() {
          ForumIdentity({ forumId: this.vm.forum.id, forumName: this.titleText(), avatar: this.vm.forum.avatar,
            active: this.pageVisible && this.viewerUrls.length === 0,
            refreshRevision: this.headerRefreshRevision, memberCount: this.vm.forum.memberCount,
            // 简介是否显示决定身份块高度（多 6 + 24vp），页面据此重算上下等距留白。
            avatarVisible: !this.identityCovered,
            onIntroductionVisible: (visible: boolean): void => { this.identityIntroVisible = visible; },
            onOpenInformation: (): void => { this.openForumDirectory('forum'); } })
            .padding({ left: 14, right: 14 })
            .onSizeChange((_old: SizeOptions, area: SizeOptions): void => {
              const height: number = Math.max(FORUM_IDENTITY_MIN_HEIGHT, Math.ceil(Number(area.height)));
              if (Number.isFinite(height) && height !== this.forumIdentityHeight) {
                this.forumIdentityHeight = height;
                this.syncTabsSticky();
              }
            })
        }
        .width('100%')
        .hitTestBehavior(HitTestMode.Default)
        .onClick((): void => {})
      }
      .width('100%')
      .height(this.coverHeight() + this.statusBarH)
      // 身份块底边落在「面板顶 − identityGap()」；顶部留白与它相等（见 identityGap 注释）。
      .padding({ bottom: FORUM_COVER_OVERLAP + this.identityGap() })
      .justifyContent(FlexAlign.End)
      .clip(false).id('forum-hero-identity')
      .hitTestBehavior(HitTestMode.Default)
    }
    .width('100%')
    .height(this.coverHeight() + this.statusBarH)
    .clip(true)
    .backgroundColor(this.heroPalette().topColor)
    .id('forum-hero-cover')
    .hitTestBehavior(HitTestMode.None)
  }

  @Builder
  private ForumHeadlineImage(url: string) {
    Image(url)
      .id('forum-hero-image')
      .width('100%')
      .height(this.coverHeight() + this.statusBarH)
      .objectFit(ImageFit.Cover)
      .interpolation(ImageInterpolation.High)
  }

  private forumShareTitle(): string {
    return formatForumShareTitle(this.titleText());
  }

  private forumShareUrl(): string {
    return buildForumShareUrl(this.titleText());
  }

  private forumShareDescription(): string {
    const parts: string[] = [];
    if (this.vm.forum.slogan.trim().length > 0) {
      parts.push(this.vm.forum.slogan.trim());
    }
    if (this.vm.forum.memberCount > 0) {
      parts.push(`${formatForumCount(this.vm.forum.memberCount)} 关注`);
    }
    if (this.vm.forum.postCount > 0) {
      parts.push(`${formatForumCount(this.vm.forum.postCount)} 帖子`);
    }
    return formatShareDescription(parts);
  }

  private async shareForum(): Promise<void> {
    if (this.forumSharing) { return; }
    const url: string = this.forumShareUrl();
    if (url.length === 0) {
      this.getUIContext().getPromptAction().showToast({ message: '贴吧链接暂不可用' });
      return;
    }
    this.forumSharing = true;
    try {
      const opts: ShareWebPageOptions = new ShareWebPageOptions();
      opts.description = this.forumShareDescription();
      opts.thumbnailUrl = this.vm.forum.avatar;
      await shareWebPage(this.getUIContext().getHostContext() as common.UIAbilityContext,
        this.forumShareTitle(), url, opts);
    } catch (_) {
      this.getUIContext().getPromptAction().showToast({ message: '暂时无法打开系统分享，请稍后重试' });
    } finally {
      this.forumSharing = false;
    }
  }

  private toolbarPillWidth(): number {
    return Math.max(0, this.forumSearchSlotWidth - (FORUM_TOOLBAR_BUTTON_SIZE * 3 + 12) - 8);
  }

  private toolbarSubtitle(): string {
    return this.vm.forum.memberCount > 0 ? `${formatForumCount(this.vm.forum.memberCount)} 关注` : '';
  }

  private topBarScrollHidden(): boolean {
    return this.bottomGlassBarHidden
      && this.navHidePrefs.hideTopNavigation
      && !this.forumSearchExpanded
      && !this.bottomPartitionPanelOpen;
  }

  private bottomBarScrollHidden(): boolean {
    return this.bottomGlassBarHidden
      && this.navHidePrefs.hideBottomNavigation
      && !this.bottomPartitionPanelOpen;
  }

  /** 遵循「隐藏钝一点、呼出敏一点」：向下滚超 55vp 隐藏、回拉超 16vp 呼出、顶部 50vp 安全区与展开态锁定显示。 */
  private trackForumNavScroll(tabId: number, scrollOffset: number, scrollState: ScrollState): void {
    if (tabId !== this.activeTabId() ||
      scrollState === ScrollState.Idle || Date.now() < this.navSuppressScrollUntil ||
      !Number.isFinite(scrollOffset) || scrollOffset === 0) {
      return;
    }
    if (this.bottomPartitionPanelOpen || this.forumSearchExpanded || this.contentScrollOffset < 50) {
      this.navScrollDistance = 0;
      if (this.bottomGlassBarHidden) { this.bottomGlassBarHidden = false; }
      return;
    }
    const direction: number = scrollOffset > 0 ? 1 : -1;
    if (direction !== this.navScrollDirection) {
      this.navScrollDirection = direction;
      this.navScrollDistance = 0;
    }
    this.navScrollDistance += Math.abs(scrollOffset);
    if (this.navScrollDistance < (direction > 0 ? 55 : 16)) {
      return;
    }
    this.navScrollDistance = 0;
    const nextHidden: boolean = direction > 0;
    if (this.bottomGlassBarHidden !== nextHidden) {
      this.navSuppressScrollUntil = Date.now() + 240;
      this.bottomGlassBarHidden = nextHidden;
    }
  }

  private scrollToTopSmooth(): void {
    this.scrollActiveTabTo(0, true);
  }

  @Builder
  HdsForumToolbar() {
    Column() {
      this.ForumToolbar()
    }
    .width('100%')
    .height('100%')
    .alignItems(HorizontalAlign.Start)
    .translate({ y: this.topBarScrollHidden() ? -(this.statusBarH + FORUM_TOOLBAR_HEIGHT + 16) : 0 })
    .opacity(this.topBarScrollHidden() ? 0 : 1)
    .visibility(this.topBarHiddenSettled ? Visibility.Hidden : Visibility.Visible)
    .animation(motionConfig.fadeParam(200, 110))
    .hitTestBehavior(this.topBarScrollHidden() ? HitTestMode.None : HitTestMode.Transparent)
    .clip(false)
    .transition(TransitionEffect.IDENTITY)
  }

  @Builder
  ForumToolbar() {
    Stack({ alignContent: Alignment.TopStart }) {
      Column() {
        Row({ space: 10 }) {
          GlassBackButton({
            onTap: (): void => {
              this.goBack();
            }
          })
          Stack({ alignContent: Alignment.End }) {
            if (this.categoryPrefs.forumTitlePillEnabled) {
              if (this.identityCovered && this.toolbarPillWidth() > 0) {
                Row() {
                  ForumTitlePill({
                    forumName: this.titleText(),
                    avatarUrl: this.vm.forum.avatar,
                    subtitle: this.toolbarSubtitle(),
                    maxWidth: this.toolbarPillWidth(),
                    pillHeight: FORUM_TOOLBAR_BUTTON_SIZE,
                    showAvatar: this.identityCovered,
                    avatarTransitionId: 'forum-avatar',
                    onTap: (): void => {
                      this.scrollToTopSmooth();
                    }
                  })
                }
                .width('100%')
                .height(FORUM_TOOLBAR_BUTTON_SIZE)
                .padding({ right: FORUM_TOOLBAR_BUTTON_SIZE * 3 + 20 })
                .justifyContent(FlexAlign.Center)
                .alignItems(VerticalAlign.Center)
                .clip(false)
                .opacity(1 - this.forumSearchProgress)
                .transition(motionConfig.transition(
                  TransitionEffect.OPACITY.animation(motionConfig.fadeParam(200, 120))
                ))
                .hitTestBehavior(!this.forumSearchExpanded ? HitTestMode.Default : HitTestMode.None)
              }
            } else {
              Row({ space: 8 }) {
                Stack() {
                  if (this.identityCovered) {
                    ForumAvatarImage({
                      url: this.vm.forum.avatar,
                      forumName: this.titleText(),
                      avatarSize: 28,
                      radius: forumAvatarRadius(28)
                    })
                      .geometryTransition('forum-avatar')
                  }
                }
                .width(28).height(28)
                Text(this.titleText().endsWith('吧') ? this.titleText() : `${this.titleText()}吧`)
                  .fontSize(UiLayout.HEADER_TITLE).maxFontScale(FONT_SCALE_MAX_CHROME).fontWeight(600).fontColor(AppTheme.TEXT_MAIN)
                  .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
                  .opacity(this.identityCovered ? 1 : 0)
                  .animation(motionConfig.fadeParam(220, 120))
              }
              .width('100%')
              .height(FORUM_TOOLBAR_BUTTON_SIZE)
              .padding({ right: FORUM_TOOLBAR_BUTTON_SIZE * 3 + 20 })
              .alignItems(VerticalAlign.Center)
              .opacity(1 - this.forumSearchProgress)
              .hitTestBehavior(!this.forumSearchExpanded && this.identityCovered ? HitTestMode.Default : HitTestMode.None)
              .onClick((): void => {
                if (this.identityCovered) { this.openForumDirectory('forum'); }
              })
            }

            Stack({ alignContent: Alignment.End }) {
              SearchField({ inputId: 'forum-search-input', text: this.forumSearchText,
                placeholder: '搜索吧内帖子', minimumHeight: 40,
                onChange: (value: string): void => { this.forumSearchText = value; },
                onSubmit: (): void => { this.submitForumSearch(); } })
                .focusBox({ strokeWidth: LengthMetrics.vp(0) })
                .opacity(this.forumSearchProgress)
                .hitTestBehavior(this.forumSearchExpanded ? HitTestMode.Default : HitTestMode.None)
              Row({ space: 6 }) {
                GlassCircleButton({ symbol: $r('sys.symbol.magnifyingglass'), iconSize: 22,
                  accessibilityLabel: '搜索吧内帖子', onTap: (): void => { this.openForumSearch(); } })
                GlassCircleButton({ symbol: $r('sys.symbol.share'), iconSize: 21,
                  accessibilityLabel: '分享贴吧', onTap: (): void => { void this.shareForum(); } })
                  .id('forum-share-button')
                GlassCircleButton({ symbol: $r('sys.symbol.more'), iconSize: 21,
                  accessibilityLabel: '更多操作', onTap: (): void => {} })
                  .id('forum-more-button')
                  .bindMenu(buildShareMoreMenu(this.getUIContext(), this.forumShareTitle(),
                    this.forumShareUrl(), this.forumShareDescription()))
              }
              .alignItems(VerticalAlign.Center)
              .clip(false)
              .opacity(1 - this.forumSearchProgress)
              .hitTestBehavior(this.forumSearchExpanded ? HitTestMode.None : HitTestMode.Default)
            }
            .width((FORUM_TOOLBAR_BUTTON_SIZE * 3 + 12) +
              Math.max(0, this.forumSearchSlotWidth - (FORUM_TOOLBAR_BUTTON_SIZE * 3 + 12)) * this.forumSearchProgress)
            // 圆形按钮自行裁剪材质；外层保留阴影，避免被矩形截成方块。
            .height(40).clip(false).id('forum-search-expand')
          }
          .layoutWeight(1).height(40).clip(false)
          .onSizeChange((_old: SizeOptions, area: SizeOptions): void => {
            const width: number = Number(area.width);
            if (width > 0 && Math.abs(width - this.forumSearchSlotWidth) > 0.5) { this.forumSearchSlotWidth = width; }
          })
        }
        .width('100%')
        .height(56)
        .padding({ left: 12, right: 12 })
        .alignItems(VerticalAlign.Center)
        .clip(false)
      }
      .width('100%').padding({ top: this.statusBarH }).clip(false)
    }
    .width('100%').height(this.statusBarH + FORUM_TOOLBAR_HEIGHT)
    .backgroundColor(Color.Transparent)
    .clip(false)
    .id('forum-fixed-toolbar').zIndex(5)
  }

  /**
   * 吧信息本体在 hero 层（`forum-hero-identity`，底边贴图下沿向上生长），
   * 此 Builder 只保留图下露出段的占位；吧信息不再计入列表高度，
   * tabs 紧跟图底，中间不再出现整段空白。
   *
   * 点击穿透：占位行在 z 序上盖住 hero 身份块，
   * 若整条占位行都可点，吧名与关注/签到按钮会**整块**被它吞掉（真机命中日志只看到
   * `forum-cover-open` 接受点击）。所以只把身份块上方那条带做成可点，
   * 身份块所在高度留一条不可点的占位行，让点击落到 hero 层的身份块上。
   */
  @Builder
  ForumHeaderIdentity() {
    Column() {
      // 列表从屏幕顶起排以便内容滚入顶栏下方渐变模糊区，这里补齐状态栏 + 工具栏占位。
      Row().width('100%').height(this.statusBarH + FORUM_TOOLBAR_HEIGHT).hitTestBehavior(HitTestMode.None)
      Row().width('100%').height(this.coverClickHeight())
        .id('forum-cover-open').accessibilityText('查看完整封面')
        .hitTestBehavior(this.vm.heroHeadline.length > 0 ? HitTestMode.Default : HitTestMode.None)
        .onClick(() => {
          if (this.vm.heroHeadline.length > 0) {
            this.viewerUrls = [this.vm.heroHeadline];
            this.viewerItems = [];
            this.viewerIndex = 0;
          }
        })
      Row().width('100%').height(Math.max(0, this.coverSpacerHeight() - this.coverClickHeight()))
    }
    .width('100%')
    .clip(false)
    .id('forum-scroll-identity')
  }

  private coverHeight(): number {
    return FORUM_COVER_FULL_HEIGHT;
  }

  private coverSpacerHeight(): number {
    return this.coverHeight() - FORUM_TOOLBAR_HEIGHT - FORUM_COVER_OVERLAP;
  }

  /**
   * 「查看完整封面」的可点高度：身份块上方那条带。
   * 身份块底边在占位行底上方 `identityGap()`，块高取实测值（首帧未测量时用几何值，
   * 避免第一次布局就把按钮算进可点带）。不盖住身份块，才能让吧名/签到按钮接到点击。
   */
  private coverClickHeight(): number {
    const block: number = this.forumIdentityHeight > FORUM_IDENTITY_MIN_HEIGHT
      ? this.forumIdentityHeight : this.identityBlockHeight();
    return Math.max(0, Math.min(this.coverSpacerHeight(),
      this.coverSpacerHeight() - this.identityGap() - block));
  }

  private heroHeight(): number {
    return this.coverHeight() - FORUM_COVER_OVERLAP + this.forumIdentityHeight + FORUM_IDENTITY_BOTTOM_GAP + FORUM_IDENTITY_CARD_GAP;
  }

  /** 身份块可见高度：头像框；未关注再加「6vp 间距 + 24vp 简介胶囊」。 */
  private identityBlockHeight(): number {
    return FORUM_AVATAR_FRAME_SIZE +
      (this.identityIntroVisible ? FORUM_IDENTITY_INTRO_GAP + FORUM_IDENTITY_INTRO_HEIGHT : 0);
  }

  /**
   * 身份块上方（头像顶 → 顶部按钮底端）与下方（块底 → 内容面板顶）的留白，二者相等。
   * 可分配区间 = 面板顶 − 按钮底端 = (封面高 − 压图重叠) − [56 − (56 − 40) / 2] = 134vp；
   * 未关注多一行简介时头像随之上移，两侧各 16；不显简介时各 31。
   */
  private identityGap(): number {
    const panelTop: number = this.coverHeight() - FORUM_COVER_OVERLAP;
    const buttonBottom: number = FORUM_TOOLBAR_HEIGHT - (FORUM_TOOLBAR_HEIGHT - FORUM_TOOLBAR_BUTTON_SIZE) / 2;
    return Math.max(0, (panelTop - buttonBottom - this.identityBlockHeight()) / 2);
  }

  /** Hero 配色：由协议吧主题色派生。无主题色时返回既有深蓝兜底（见 ForumHeroStyle） */
  private heroPalette(): ForumHeroPalette {
    const palette: ForumHeroPalette = forumHeroPalette(this.vm.forum.heroColor);
    if (visualThemeStore.isPaper && !palette.hasThemeColor) {
      palette.topColor = '#2E6B73'; palette.bottomColor = '#193C40';
    }
    return palette;
  }

  private async toggleBottomPostOrder(): Promise<void> {
    const nextSort: number = this.vm.currentSort() === 1 ? 0 : 1;
    await this.setBottomPostOrder(nextSort);
  }

  private async setBottomPostOrder(nextSort: number): Promise<void> {
    if (this.vm.currentSort() === nextSort) { return; }
    const label: string = nextSort === 1 ? '按最新发布排序' : '按最新回复排序';
    const success: boolean = await this.vm.changeSort(this.hostContext(), nextSort);
    if (success) {
      this.scrollToTopSmooth();
      try {
        this.getUIContext().getPromptAction().showToast({ message: label, duration: 1500 });
      } catch (_) {}
    } else if (this.vm.errorText.length > 0) {
      try { this.getUIContext().getPromptAction().showToast({ message: this.vm.errorText, duration: 1800 }); } catch (_) {}
    }
  }

  private async changePostOrder(sort: number): Promise<void> {
    const success: boolean = await this.vm.changeSort(this.hostContext(), sort);
    if (success) {
      this.activeScroller().scrollTo({ xOffset: 0,
        yOffset: Math.min(this.activeScroller().currentOffset().yOffset, this.contentTopOffset()), animation: false });
    } else if (this.vm.errorText.length > 0) {
      try { this.getUIContext().getPromptAction().showToast({ message: this.vm.errorText, duration: 1800 }); } catch (_) {}
    }
  }

  @Builder
  PostOrderBar() {
    Row() {
      if (this.vm.isHelpTab()) {
        Row({ space: 20 }) {
          ForEach(['全部', '未回答'], (label: string, index: number) => {
            Text(label).fontSize(12).fontColor(this.vm.helpPartition === index ? AppTheme.TEXT_MAIN : AppTheme.TEXT_MUTED)
              .fontWeight(this.vm.helpPartition === index ? FontWeight.Bold : FontWeight.Normal)
              .height(FORUM_POST_ORDER_HEIGHT).accessibilityText(`互助筛选 ${label}`)
              .onClick(() => { void this.changeHelpFilter(index, this.vm.currentSort()); })
          }, (label: string) => label)
        }.layoutWeight(1)
      } else {
        Text('看帖顺序').fontSize(12).fontColor(AppTheme.TEXT_SUB).layoutWeight(1)
      }
      if (this.vm.hasPostOrder()) {
        Row() {
          ForEach(['回复', '发布'], (label: string, index: number) => {
            Text(label).fontSize(11)
              .fontColor(this.vm.currentSort() === index ? AppTheme.TEXT_MAIN : AppTheme.TEXT_MUTED)
              .padding({ left: 10, right: 10 }).height(24).borderRadius(12)
              .backgroundColor(this.vm.currentSort() === index ? AppTheme.CARD : Color.Transparent)
              .accessibilityText(`${this.vm.isHelpTab() ? '互助' : '吧内'}排序 最新${label}`)
              .onClick(() => { void this.changePostOrder(index); })
          }, (label: string) => label)
        }.borderRadius(12).backgroundColor(AppTheme.BG)
      }
    }.width('100%').height(FORUM_POST_ORDER_HEIGHT).padding({ left: 16, right: 16 })
      .backgroundColor(AppTheme.FORUM_TAB_BG)
      .borderRadius(0)
      .enabled(!this.vm.loading && !this.vm.switchingTab && !this.vm.isLoadingMore)
  }

  private async changeHelpFilter(partition: number, sort: number): Promise<void> {
    const success: boolean = await this.vm.changeHelpFilter(this.hostContext(), partition, sort);
    if (success) {
      this.activeScroller().scrollTo({ xOffset: 0,
        yOffset: Math.min(this.activeScroller().currentOffset().yOffset, this.contentTopOffset()), animation: false });
    } else if (this.vm.errorText.length > 0) {
      try { this.getUIContext().getPromptAction().showToast({ message: this.vm.errorText, duration: 1800 }); } catch (_) {}
    }
  }

  /**
   * 点击分类标签：与首页 `ForumListView.changeChannel` 同口径，由原生 `SwiperController.changeIndex`
   * 驱动整页平滑切换；`onAnimationStart` 即时同步标签高亮，`onChange` 再落定数据。
   */
  private selectForumTab(tab: ForumTab, index: number): void {
    if ((this.vm.loading && !this.vm.switchingTab) || tab.id === this.displaySelectedTabId()) {
      return;
    }
    this.scrollTopController.cancel();
    this.activeTabFirstIndexInGroup = 0;
    this.enableAdjacentTabs();
    this.previewTabId = tab.id;
    this.syncInactiveTabHeaders(this.activeTabId(), Math.min(this.contentScrollOffset, this.coverSpacerHeight()));
    this.tabSwiper.changeIndex(index, !motionConfig.isOff);
  }

  private onSwiperAnimationStart(targetIndex: number): void {
    this.scrollTopController.cancel();
    this.activeTabFirstIndexInGroup = 0;
    this.enableAdjacentTabs();
    const tab: ForumTab | undefined = this.vm.tabs[targetIndex];
    if (tab === undefined || tab.id === this.previewTabId) { return; }
    this.previewTabId = tab.id;
  }

  private async commitForumTab(index: number): Promise<void> {
    const tab: ForumTab | undefined = this.vm.tabs[index];
    if (tab === undefined) { return; }
    if (tab.id === this.vm.selectedTabId) {
      this.previewTabId = 0;
      this.syncTabsSticky(tab.id);
      return;
    }
    const revision: number = ++this.tabSwitchRevision;
    const success: boolean = await this.vm.switchTab(this.hostContext(), tab.id);
    if (!this.active || revision !== this.tabSwitchRevision) { return; }
    this.previewTabId = 0;
    if (success) {
      this.syncTabsSticky(tab.id);
    } else {
      if (this.vm.errorText.length > 0) {
        try { this.getUIContext().getPromptAction().showToast({ message: this.vm.errorText, duration: 1800 }); } catch (_) {}
      }
      const fallbackIndex: number = this.vm.tabs.findIndex((item: ForumTab): boolean => item.id === this.vm.selectedTabId);
      if (fallbackIndex >= 0 && fallbackIndex !== index) {
        this.tabSwiper.changeIndex(fallbackIndex, false);
      }
    }
  }

  private toolbarBackgroundProgress(): number {
    return this.toolbarProgressStage;
  }

  private toolbarTitleProgress(): number {
    const start: number = this.coverSpacerHeight() + FORUM_IDENTITY_TITLE_TOP;
    return Math.max(0, Math.min(1, (this.contentScrollOffset - start) / 36));
  }

  @Builder
  TabListPage(tab: ForumTab) {
    List({ space: 0, scroller: this.scrollerForTab(tab.id) }) {
      // 占位：图下露出段（吧信息本体在 hero 层）。
      ListItem() {
        this.ForumHeaderIdentity()
      }
      .clip(false)
      .id(tab.id === this.activeTabId() ? 'forum-header-item' : `forum-header-item-${tab.id}`)
      /*
       * 分类行不再挂在 ListItemGroup 的 header 上：List 的吸顶 header
       * 会在底部留一条固定的浅色接缝，且无法控制其底色。真正的分类行由 `TabsOverlay()` 悬浮绘制，
       * 位置按滚动量自己算。
       * 它那一行的高度**垫在 ListItemGroup 里面**（见下），不要放在组外：组外是透明的，
       * 面板顶上移后会露出页面底色，贴顶停住时就是一条浅灰带。
       */
      ListItemGroup() {
        if (tab.isHelp) {
          ListItem() {
            this.PostOrderBar()
          }
        }
        // 保留零高度刷新项，收起时高度可连续回弹，不因移除组件而瞬间跳回。
        ListItem() {
          Row() {
            if (tab.id === this.activeTabId() && (this.refreshing || this.pullDistance > 0)) { RefreshSpinner() }
          }
          .width('100%').height(tab.id === this.activeTabId() ? this.pullDistance : 0)
          .justifyContent(FlexAlign.Center).clip(true)
          .id(tab.id === this.activeTabId() ? 'forum-pull-refresh' : `forum-pull-refresh-${tab.id}`)
        }
        if (tab.id === this.activeTabId() && this.vm.errorText.length > 0 && this.vm.threadsForTab(tab.id).length === 0) {
          ListItem() {
            Column() { this.ErrorView() }
              .width('100%').height(Math.max(240, this.contentHeight))
          }
        } else if (tab.id === this.activeTabId() && !this.refreshing && !this.vm.switchingTab && tab.supportsPostOrder && this.vm.loading) {
          ListItem() {
            Column({ space: 12 }) {
              RefreshSpinner()
              Text('正在加载分类…').fontSize(14).fontColor(AppTheme.TEXT_SUB)
            }
            .width('100%').height(Math.max(240, this.contentHeight))
            .justifyContent(FlexAlign.Center)
            .id('forum-content-loading')
          }
        } else if (!this.vm.isTabCached(tab.id)) {
          ListItem() {
            Column({ space: 12 }) {
              RefreshSpinner()
              Text('正在加载分类…').fontSize(14).fontColor(AppTheme.TEXT_SUB)
            }
            .width('100%').height(Math.max(240, this.contentHeight))
            .justifyContent(FlexAlign.Center)
          }
        } else if (tab.isVideo) {
          if (this.videoItemsForTab(tab.id).length === 0) {
            ListItem() { this.StatusView('这个分类暂无可播放视频') }
          } else {
            LazyForEach(this.videoRowSourceForTab(tab.id), (row: ThreadBrief[], rowIndex: number) => {
              ListItem() {
                Row({ space: 8 }) {
                  ForEach(row, (item: ThreadBrief) => {
                    Column() {
                      this.VideoCard(item)
                    }
                    .layoutWeight(1)
                    .alignItems(HorizontalAlign.Start)
                  }, (item: ThreadBrief): string => `${item.tid}`)
                  if (row.length < Math.max(2, containerVideoColumns(this.effectiveContainerWidth()))) {
                    ForEach(this.padSlotIndices(Math.max(2, containerVideoColumns(this.effectiveContainerWidth())) - row.length),
                      (_slot: number) => {
                        Blank().layoutWeight(1)
                      }, (slot: number): string => `vpad-${slot}`)
                  }
                }
                .width('100%')
                .alignItems(VerticalAlign.Top)
              }
              .padding({
                left: visualThemeStore.isPaper ? 0 : 8,
                right: visualThemeStore.isPaper ? 0 : 8,
                top: rowIndex === 0 ? (visualThemeStore.isPaper ? 0 : ThreadCardLayout.LIST_GAP) : 8
              })
            }, (row: ThreadBrief[]): string => row.map((item: ThreadBrief): string => `${item.tid}`).join('|'))
          }
          ListItem() { this.PageFooter(tab.id) }.padding({ left: 8, right: 8 })
        } else if (this.vm.threadsForTab(tab.id).length === 0) {
          ListItem() {
            Column() { this.StatusView(tab.isHelp ?
              (this.vm.helpPartition === 1 ? '暂时没有未回答的求助' : '这个分类还没有求助帖') : '这个吧还没有帖子') }
              .width('100%').height(Math.max(240, this.contentHeight))
          }
        } else {
          if (this.pinnedThreadsForTab(tab.id).length > 0) {
            ListItem() {
              this.PinnedSection(tab.id)
            }
            .padding({ left: this.fullBleedFeed() ? 0 : ThreadCardLayout.CARD_OUTER_MARGIN,
              right: this.fullBleedFeed() ? 0 : ThreadCardLayout.CARD_OUTER_MARGIN,
              top: this.fullBleedFeed() ? 0 : ThreadCardLayout.LIST_GAP })
          }

          if (!tab.isHelp && this.forumGridMetrics().columns > 1) {
            LazyForEach(this.multiColumnRowSourceForTab(tab.id), (row: ThreadBrief[]) => {
              ListItem() {
                Row({ space: this.forumGridMetrics().columnGap }) {
                  ForEach(row, (item: ThreadBrief) => {
                    Column() {
                      this.ThreadCard(item)
                    }
                    .layoutWeight(1)
                    .alignItems(HorizontalAlign.Start)
                  }, (item: ThreadBrief): string => this.cardKey(item))
                  if (row.length < this.forumGridMetrics().columns) {
                    ForEach(this.padSlotIndices(this.forumGridMetrics().columns - row.length),
                      (_slot: number) => {
                        Blank().layoutWeight(1)
                      }, (slot: number): string => `cpad-${slot}`)
                  }
                }
                .width('100%')
                .alignItems(VerticalAlign.Top)
              }
              .padding({
                left: this.forumGridMetrics().horizontalMargin,
                right: this.forumGridMetrics().horizontalMargin,
                top: this.forumGridMetrics().rowGap
              })
            }, (row: ThreadBrief[]): string => this.rowKeyOf(row))
          } else {
            /*
             * 普通帖走 `LazyForEach` + `ThreadBriefDataSource`（虚拟化保留：按可视区 +
             * 预加载区创建、滑出回收）。**不能换回 `Repeat`**：2026-11-13 真机实测，
             * `Repeat`（含去掉 `virtualScroll` 的写法）在整批替换数据后不会重建已实例化的
             * `ListItem` —— 刷新回源成功、批次指纹变了，屏上卡片却不动（首页同一病）。
             */
            LazyForEach(this.sourceForTab(tab.id), (item: ThreadBrief) => {
              ListItem() {
                if (tab.isHelp) {
                  HelpThreadCard({ item: item,
                    onOpenThread: (): void => { this.openThread(item); },
                    onOpenAnswer: (): void => {
                      this.saveScrollPosition();
                      NavigationService.openThreadDetail({ tid: item.tid, forumName: this.forumName,
                        replyCount: item.replyCount, targetPid: item.answerPid, openComments: item.answerPid <= 0 });
                    },
                    onOpenImage: (): void => { this.openImages(item.images, 0); } })
                } else {
                  this.ThreadCard(item)
                }
              }
              .padding({ left: this.fullBleedFeed() ? 0 : ThreadCardLayout.CARD_OUTER_MARGIN,
                right: this.fullBleedFeed() ? 0 : ThreadCardLayout.CARD_OUTER_MARGIN,
                top: this.fullBleedFeed() ? 0 : ThreadCardLayout.LIST_GAP })
            }, (item: ThreadBrief): string => this.cardKey(item))
          }

          ListItem() {
            this.PageFooter(tab.id)
          }
          .padding({ left: 8, right: 8 })
        }
      }
      // 面板底色与 20vp 顶部圆角已抽到 Swiper 外的静止底板层，避免横滑切页时分类栏背后的圆角底板跟着分裂移动。
      .backgroundColor(Color.Transparent)
      .constraintSize(!tab.isHelp && !tab.isVideo && this.forumGridMetrics().columns > 1
        ? {} : { maxWidth: containerWideMaxWidth(this.effectiveContainerWidth()) })
      .alignSelf(ItemAlign.Center)
    }
    .width('100%')
    .height('100%')
    .cachedCount(feedCachedCount(this.forumGridMetrics().columns,
      tab.isVideo || (!tab.isHelp && this.forumGridMetrics().columns > 1)))
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.None)
    .sticky(StickyStyle.None)
    .parallelGesture(PanGesture({ direction: PanDirection.Vertical, distance: 8 })
      .onActionStart((event: GestureEvent) => {
        if (tab.id !== this.activeTabId()) { return; }
        this.pullThresholdHapticFired = false;
        const offset: number = this.scrollerForTab(tab.id).currentOffset().yOffset;
        const postOrderH: number = tab.isHelp ? FORUM_POST_ORDER_HEIGHT : 0;
        const contentTop: number = this.statusBarH + FORUM_TOOLBAR_HEIGHT
          + Math.max(0, this.heroHeight() - FORUM_TOOLBAR_HEIGHT - offset)
          + postOrderH;
        this.pullEligible = !this.refreshing && !this.vm.loading && !this.vm.switchingTab
          && !this.vm.isLoadingMore && offset <= this.heroHeight() - FORUM_TOOLBAR_HEIGHT + 1
          && event.fingerList.length > 0 && event.fingerList[0].localY - event.offsetY >= contentTop;
      })
      .onActionUpdate((event: GestureEvent) => {
        if (tab.id !== this.activeTabId()) { return; }
        if (this.pullEligible) {
          const prevDistance: number = this.pullDistance;
          const nextDistance: number = this.dampedPullDistance(event.offsetY);
          this.pullDistance = nextDistance;
          if (!this.pullThresholdHapticFired && prevDistance < FORUM_REFRESH_OFFSET && nextDistance >= FORUM_REFRESH_OFFSET) {
            this.pullThresholdHapticFired = true;
            haptics.refreshThreshold();
          } else if (nextDistance < FORUM_REFRESH_OFFSET) {
            this.pullThresholdHapticFired = false;
          }
        }
      })
      .onActionEnd(() => {
        this.pullThresholdHapticFired = false;
        if (!this.pullEligible) { return; }
        const refresh: boolean = this.pullEligible && this.pullDistance >= FORUM_REFRESH_OFFSET;
        this.pullEligible = false;
        if (refresh) { void this.handleRefresh(); }
        else { this.settlePullDistance(0); }
      })
      .onActionCancel(() => {
        this.pullThresholdHapticFired = false;
        if (!this.pullEligible) { return; }
        this.pullEligible = false; this.settlePullDistance(0);
      }))
    .hitTestBehavior(HitTestMode.Transparent)
    .onAppear(() => {
      this.alignTabScrollerOnAppear(tab.id);
    })
    .onDidScroll((scrollOffset: number, scrollState: ScrollState) => {
      this.syncTabsSticky(tab.id);
      this.trackForumNavScroll(tab.id, scrollOffset, scrollState);
    })
    .onScrollVisibleContentChange((start: VisibleListContentInfo, end: VisibleListContentInfo): void => {
      if (tab.id !== this.activeTabId()) { return; }
      const startInGroup: number = start.index === 1 && start.itemIndexInGroup !== undefined ? start.itemIndexInGroup : 0;
      this.activeTabFirstIndexInGroup = startInGroup;
      const endInGroup: number = end.index === 1 && end.itemIndexInGroup !== undefined ? end.itemIndexInGroup : -1;
      if (endInGroup >= 0) {
        this.maybePrefetchForumTab(tab, startInGroup, endInGroup);
      }
    })
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Down && tab.id === this.activeTabId()) {
        this.scrollTopController.cancel();
      }
    })
    .onReachEnd(() => {
      if (tab.id === this.activeTabId()) {
        this.vm.loadMore(this.hostContext());
      }
    })
    .onAreaChange(() => {
      if (tab.id === this.activeTabId()) {
        this.restoreScrollPosition();
      }
    })
  }

  @Builder
  ThreadList() {
    Stack({ alignContent: Alignment.TopStart }) {
      Stack({ alignContent: Alignment.TopStart }) {
        ForumHeroTranslateBox({ scrollOffset: this.heroScrollOffset }) {
          this.ForumHeroBackdrop()
        }
        Column() {
          if (!this.vm.loadedOnce) {
            Column() {
              Row().width('100%').height(this.statusBarH + FORUM_TOOLBAR_HEIGHT + this.coverSpacerHeight())
                .hitTestBehavior(HitTestMode.None)
              if (this.vm.errorText.length > 0 && !this.vm.loading) {
                Column() { this.ErrorView() }
                  .width('100%').layoutWeight(1)
              } else {
                Column() { RefreshSpinner() }
                  .width('100%').layoutWeight(1)
                  .justifyContent(FlexAlign.Center).alignItems(HorizontalAlign.Center)
                  .id('forum-initial-loading')
              }
            }
            .width('100%').height('100%').hitTestBehavior(HitTestMode.Transparent)
          } else {
            Swiper(this.tabSwiper) {
              ForEach(this.displayTabs(), (tab: ForumTab, index: number) => {
                if (this.shouldMountTab(index)) {
                  this.TabListPage(tab)
                } else {
                  Column().width('100%').height('100%')
                }
              }, (tab: ForumTab) => String(tab.id))
            }
            .width('100%')
            .layoutWeight(1)
            .indicator(false)
            .loop(false)
            .cachedCount(1)
            .duration(motionDuration(400))
            .curve(motionSwiperCurve())
            .disableSwipe(this.vm.tabs.length <= 1 || (this.vm.loading && !this.vm.switchingTab))
            .onAppear(() => {
              this.swiperReady = true;
              const index: number = this.selectedTabIndex();
              if (index >= 0) { this.tabSwiper.changeIndex(index, false); }
            })
            .onDisAppear(() => {
              this.swiperReady = false;
            })
            .onGestureSwipe(() => {
              this.enableAdjacentTabs();
              this.syncInactiveTabHeaders(this.activeTabId(), Math.min(this.contentScrollOffset, this.coverSpacerHeight()));
            })
            .onAnimationStart((_index: number, targetIndex: number) => {
              this.onSwiperAnimationStart(targetIndex);
            })
            .onChange((index: number) => {
              void this.commitForumTab(index);
            })
          }
        }
        .width('100%').height(LayoutPolicy.matchParent)
        .onSizeChange((_old: SizeOptions, area: SizeOptions) => {
          this.contentHeight = Math.max(0, Number(area.height) - this.statusBarH - FORUM_TOOLBAR_HEIGHT);
        })
        .hitTestBehavior(HitTestMode.Transparent)
      }
      .width('100%').height(LayoutPolicy.matchParent)
      if (this.forumSearchExpanded || this.forumSearchProgress > 0.01) {
        Column()
          .width('100%')
          .height(LayoutPolicy.matchParent)
          .backgroundColor(themeModeStore.isDark ? '#B3000000' : '#88000000')
          .opacity(this.forumSearchProgress)
          .zIndex(4)
          .hitTestBehavior(this.forumSearchExpanded ? HitTestMode.Block : HitTestMode.None)
          .onClick((): void => {
            this.closeForumSearch();
          })
      }
    }
    .width('100%').height(LayoutPolicy.matchParent)
  }

  /** 收起时保留首条置顶及总数；按钮独立于标题入口，避免误进帖子。 */
  @Builder
  PinnedSection(tabId: number) {
    Column() {
      ForEach(this.visiblePinnedThreads(this.pinnedThreadsForTab(tabId)), (item: ThreadBrief, index: number) => {
        Row({ space: 8 }) {
          Row({ space: 8 }) {
            TaggedThreadText({ text: item.title.length > 0 ? item.title : '（无标题）', labels: ['置顶'],
              textSize: 14, lineSize: 20, weight: FontWeight.Normal, textColor: AppTheme.TEXT_MAIN,
              lines: 1, fillPinned: false }).layoutWeight(1)
          }.layoutWeight(1).height('100%').alignItems(VerticalAlign.Center).onClick(() => { this.openThread(item); })
          if (index === 0 && this.pinnedThreadsForTab(tabId).length > 1) {
            Button({ type: ButtonType.Normal }) {
              Row({ space: 5 }) {
                Text(this.pinnedExpanded ? '收起' : `共${this.pinnedThreadsForTab(tabId).length}条`)
                  .fontSize(11).fontColor(AppTheme.TEXT_SUB).fontFeature('"tnum" 1')
                SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(10).fontColor([AppTheme.TEXT_MUTED])
                  .rotate({ angle: this.pinnedExpanded ? -90 : 90 })
              }.height(24).padding({ left: 9, right: 8 }).borderRadius(12)
                .backgroundColor(AppTheme.SURFACE_MUTED)
            }
              .backgroundColor(Color.Transparent).stateEffect(false).height(36).padding({ left: 0, right: 0 })
              .accessibilityText(this.pinnedExpanded ? '收起置顶帖' : `展开全部${this.pinnedThreadsForTab(tabId).length}条置顶帖`)
              .onClick(() => { this.pinnedExpanded = !this.pinnedExpanded; })
          }
        }
        .width('100%').height(38)
        .padding({ left: this.fullBleedFeed() ? 16 : 12, right: this.fullBleedFeed() ? 16 : 12 })
        .alignItems(VerticalAlign.Center)
        .border({ width: { bottom: index < this.visiblePinnedThreads(this.pinnedThreadsForTab(tabId)).length - 1 ? 0.5 : 0 },
          color: AppTheme.DIVIDER })
      }, (item: ThreadBrief) => `${item.tid}`)
    }
    .width('100%')
    .borderRadius(this.fullBleedFeed() ? 0 : 14)
    .backgroundColor(!visualThemeStore.isPaper && this.feedCardPrefs.isFullBleed && themeModeStore.isDark
      ? AppTheme.BG : AppTheme.CARD)
    .border({ width: { bottom: this.fullBleedFeed() ? 0.5 : 0 }, color: AppTheme.DIVIDER })
    .padding({ top: 2, bottom: 2 })
    .id(tabId === this.activeTabId() ? 'forum-pinned-section' : `forum-pinned-section-${tabId}`)
  }

  /** 与首页共用完整卡片；吧内省略来源吧名，没有可用菜单时不预留菜单按钮。 */
  private videoItemsForTab(tabId: number): ThreadBrief[] {
    void this.vm.tabSnapshotRevision;
    return visibleThreads(this.vm.threadsForTab(tabId), threadBlockStore.rules(), false)
      .filter((item: ThreadBrief): boolean => item.isVideo && item.video !== undefined);
  }
  private videoRatio(item: ThreadBrief): number {
    return item.video !== undefined && item.video.width > 0 && item.video.height > 0
      ? Math.max(0.6, Math.min(1.8, item.video.width / item.video.height)) : 1;
  }
  private padSlotIndices(count: number): number[] {
    const out: number[] = [];
    for (let i: number = 0; i < count; i++) { out.push(i); }
    return out;
  }

  private videoCardWidthVp(): number {
    const containerW: number = this.effectiveContainerWidth();
    const count: number = Math.max(2, containerVideoColumns(containerW));
    const listW: number = containerEffectiveListWidthVp(containerW, containerWideMaxCapVp(containerW));
    return Math.max(120, ((listW > 0 ? listW : this.viewportWidth) - 16 - (count - 1) * 8) / count);
  }
  @Builder
  VideoCard(item: ThreadBrief) {
    Column({ space: 8 }) {
      Stack({ alignContent: Alignment.TopEnd }) {
        if (!imageLoadStore.isAutoLoadOff() && item.video !== undefined && item.video.cover.length > 0) {
          Image(item.video.cover).width('100%').aspectRatio(this.videoRatio(item)).objectFit(ImageFit.Cover)
            .sourceSize(pxSourceSize(this.videoCardWidthVp(), this.videoCardWidthVp() / this.videoRatio(item)))
            .autoResize(true)
        } else {
          Text(imageLoadStore.isAutoLoadOff() ? '未自动加载封面' : '视频').width('100%').aspectRatio(this.videoRatio(item))
            .textAlign(TextAlign.Center).fontColor(AppTheme.TEXT_SUB).backgroundColor(AppTheme.SURFACE_MUTED)
        }
        SymbolGlyph($r('sys.symbol.play_fill')).fontSize(18).fontColor([Color.White])
          .padding(8).backgroundColor('#66000000').borderRadius(20).margin(8)
      }.width('100%').clip(true)
      Text(item.title || item.summary || '视频帖').fontSize(14).fontColor(AppTheme.TEXT_MAIN).maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%').padding({ left: 10, right: 10 })
      Row({ space: 5 }) {
        AvatarComponent({ url: item.authorAvatar, fallbackName: item.authorName, avatarSize: 20 })
        Text(item.authorName).fontSize(11).fontColor(AppTheme.TEXT_SUB).maxLines(1).layoutWeight(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        SymbolGlyph($r('sys.symbol.message')).fontSize(13).fontColor([AppTheme.TEXT_SUB])
        Text(`${item.replyCount}`).fontSize(11).fontColor(AppTheme.TEXT_SUB).fontFeature('"tnum" 1')
      }.width('100%').padding({ left: 10, right: 10, bottom: 10 })
    }.width('100%').backgroundColor(AppTheme.CARD).borderRadius(12).clip(true)
      .onClick(() => { this.saveScrollPosition(); NavigationService.openThreadDetail({ tid: item.tid, forumName: this.forumName,
        replyCount: item.replyCount, videoMode: true }); })
  }
  private forumGridMetrics(): FeedGridMetrics {
    return resolveFeedGridMetrics(this.effectiveContainerWidth(), windowBreakpoint.heightBreakpoint,
      false, this.smWidePrefs.columns);
  }

  private forumMaxMediaHeightVp(): number {
    return maxFeedMediaHeightVp(this.containerSize.height > 0 ? this.containerSize.height : windowBreakpoint.heightVp);
  }

  @Builder
  ThreadCard(item: ThreadBrief) {
    ThreadPreviewCard({
      tid: item.tid,
      cardMode: this.forumGridMetrics().cardMode,
      multiColumn: this.forumGridMetrics().columns > 1,
      maxMediaHeightVp: this.forumMaxMediaHeightVp(),
      contentWidthHint: this.forumGridMetrics().columns > 1
        ? this.forumGridMetrics().cardWidthVp : this.feedContentWidth(),
      // 与首页帖子卡片同口径受光：用 BORDER（细边）而非羽化，羽化近光侧会过曝外溢。
      // 光源仍是各页面的发帖按钮；本页判断发光由按钮自己按可见性决定。
      litType: materialAdapter.ambientLightEnabled()
        ? hdsEffect.PointLightIlluminatedType.BORDER
        : hdsEffect.PointLightIlluminatedType.NONE,
      authorName: item.authorName, authorAvatar: item.authorAvatar,
      postedTime: this.stablePostedTime(item), title: item.title,
      sectionLabel: item.isHelp ? '' : item.tabName, summary: item.summary,
      images: this.stableCardImages(item),
      isTop: item.isTop, isGood: item.isGood, isHelp: item.isHelp,
      agreeCount: item.agreeCount, replyCount: item.replyCount,
      shareCount: item.shareCount,
      onToggleLike: (): void => {
        void this.cardActions.toggleLike(this.getUIContext().getHostContext() as common.UIAbilityContext,
          item.tid, item.agreeCount).then((reason: string): void => {
            if (reason.length > 0) { this.getUIContext().getPromptAction().showToast({ message: reason }); }
          });
      },
      onOpenComments: (): void => { this.saveScrollPosition(); NavigationService.openThreadDetail({ tid: item.tid, forumName: this.forumName, replyCount: item.replyCount, openComments: true }); },
      onShare: (): void => {
        const thumb: string = item.coverImage.length > 0 ? item.coverImage : (item.images.length > 0 ? item.images[0] : '');
        void this.cardActions.share(this.getUIContext().getHostContext() as common.UIAbilityContext,
          item.tid, item.title, buildCardShareMeta(this.forumName, item.summary, item.authorName, thumb))
          .then((reason: string): void => {
            if (reason.length > 0) { this.getUIContext().getPromptAction().showToast({ message: reason }); }
          });
      },
      menu: this.stableCardMenu(item),
      canOpenAuthor: item.authorId > 0 || item.authorAvatar.length > 0,
      onOpenAuthor: (): void => {
        openUserByIdentity(item.authorId, item.authorAvatar, item.authorName, this.getUIContext());
      },
      onOpenThread: (): void => { this.openThread(item); },
      onOpenImage: (index: number): void => {
        this.openImages(item.images.length > 0 ? item.images : [item.coverImage], index);
      }
    })
    .reuse({
      reuseId: (): string => threadReuseId(
        this.forumGridMetrics().cardMode,
        item.images.length > 0 ? item.images.length : (item.coverImage.length > 0 ? 1 : 0),
        item.video !== undefined
      )
    })
  }
  /** 列表底部分别展示加载中、失败重试与到底状态。 */
  @Builder
  PageFooter(tabId: number) {
    ListFooter({
      loading: tabId === this.activeTabId() && this.vm.isLoadingMore,
      error: tabId === this.activeTabId() ? this.vm.loadMoreError : '',
      hasMore: this.vm.pageForTab(tabId).hasMore,
      onRetry: (): void => { void this.vm.loadMore(this.hostContext(), true); }
    })
  }

  @Builder
  StatusView(text: string) {
    PageState({ fillRemaining: true, message: text, loading: this.vm.loading && !this.vm.loadedOnce }).layoutWeight(1)
  }

  @Builder
  ErrorView() {
    PageState({ fillRemaining: true, title: '加载失败', message: this.vm.errorText, actionLabel: '重试',
      onAction: (): void => { void this.handleRefresh(); } }).layoutWeight(1)
  }
}
