import { motionConfig, motionDuration, motionSwiperCurve } from '../common/appearance/MotionPolicy';
import { haptics } from '../common/appearance/Haptics';
import { materialAdapter } from '../common/material/MaterialAdapter';
import { topBarBlurStore } from '../common/appearance/TopBarBlurStore';
import { buildHdsTitleBarBlurStyle } from '../common/appearance/TopBarBlurStyleBuilder';
import {
  STATUS_BAR_FOG_FEATHER_VP,
  TOP_BAR_FOG_FEATHER_VP,
  TopBarFogScrim,
  isTopFogTriggered
} from './TopBarBlurScrim';
import { BottomScrimSurface } from './BottomFadeScrim';
import { publishForumAvatarUpdate } from './ForumAvatarImage';
import { visualThemeStore } from '../common/appearance/VisualThemeStore';
import { FeedCardStyleStore, feedCardStyleStore } from '../common/appearance/FeedCardStyleStore';
import { SmWideColumnsStore, smWideColumnsStore } from '../common/appearance/SmWideColumnsStore';
import { themeModeStore } from '../common/appearance/ThemeModeStore';
import { PaperLayout } from '../common/appearance/VisualTheme';
import { ThreadCardLayout } from '../common/appearance/ThreadCardLayout';
import { PageState, ListFooter } from './PageState';
import { FollowChanges, followChanges } from '../viewmodel/FollowActionVM';

import { openUserByIdentity } from '../navigation/UserNavigation';
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { ContainerReader, Size, UIUtils, promptAction, router } from '@kit.ArkUI';
import { ThreadPreviewCard } from './ThreadPreviewCard';
import { ThreadCardActionsVM, buildCardShareMeta } from '../viewmodel/ThreadCardActionsVM';
import { buildThreadCardMenu } from './ThreadCardMenu';
import { visibleThreads } from '../model/ThreadBlock';
import { ThreadBlockStore, threadBlockStore } from '../utils/ThreadBlockStore';
import { TwoStageScrollToTop } from '../utils/SmoothScrollToTop';
import { feedImageInfo } from '../model/HomeFeedPresentation';
import { formatFeedTime } from '../model/TimeFormatter';
import { ThreadBrief, threadBriefIdentity } from '../model/ThreadList';
import { ThreadBriefDataSource } from '../model/ThreadBriefDataSource';
import { RecommendVM } from '../viewmodel/RecommendVM';
import { FollowFeedVM } from '../viewmodel/FollowFeedVM';
import { homeFollowTabStore, HomeFollowTabStore } from '../common/appearance/HomeFollowTabStore';
import { HotTopicVM } from '../viewmodel/HotTopicVM';
import { HotTopicItem, hotDiscussLabel } from '../model/HotTopic';
import { ViewerImage, viewerImagesForFeed } from '../model/ImageLoadPolicy';
import { AppTheme } from '../theme/Theme';
import { windowBreakpoint } from '../common/appearance/WindowBreakpointStore';
import {
  CardMode, FEED_CONTAINER_BREAKPOINTS, FeedGridMetrics, containerFeedContentWidthVp, containerReadingMaxCapVp,
  containerReadingMaxWidth, maxFeedMediaHeightVp, resolveContainerWidthVp, resolveFeedGridMetrics
} from '../common/appearance/ContainerLayout';
import {
  CardHeightInput, FeedAnchorGuard, FeedHeightEstimator, threadReuseId
} from '../model/FeedHeightEstimator';
import {
  FEED_WARM_DELAY_MS, feedCachedCount, feedPrefetchLeadItems, feedWarmTargetCount,
  shouldPrefetchByIndex, shouldWarmFirstPage
} from '../model/InfiniteScrollPrefetch';
import { syncFeedWaterFlowSections } from './FeedWaterFlowHelper';
import { NavigationService } from '../navigation/AppNavigation';
import { LoginEmptyView } from './LoginEmptyView';
import { RefreshSpinner, HOME_REFRESH_OFFSET } from './RefreshSpinner';
import { AuthSession, authSession } from '../auth/AuthSession';
import {
  getCachedForumAvatarUrl, getForumAvatar, isForumAvatarFetched, isForumAvatarUrlExpired, putForumAvatar
} from '../model/ForumAvatarStore';
import { FORUM_AVATAR_URL_TTL_MS } from '../model/CachePolicy';
import { ForumAvatarQueue } from '../model/ForumAvatarQueue';
import { fetchForumAvatarForPage } from '../viewmodel/PageFetch';
import { BrowseItem, loadBrowseHistory } from '../utils/BrowseHistory';
import { readStatusBarVp } from '../utils/SafeArea';
import { HdsNavigation, HdsNavigationTitleMode, hdsEffect } from '@kit.UIDesignKit';

interface FeedChannel {
  label: string;
  forum: string;
}

const CHANNELS: FeedChannel[] = [
  { label: '关注', forum: '' },
  { label: '推荐', forum: '' },
  { label: '热榜', forum: '' }
];

const CHANNELS_NO_FOLLOW: FeedChannel[] = [
  { label: '推荐', forum: '' },
  { label: '热榜', forum: '' }
];

/** 首页顶部频道内容行高；与 Index 的 HomeTitleBarContent 保持一致。 */

const PREFETCH_ITEMS: number = 5;

const REFRESH_ECHO_MS: number = 300;
/** 首次批量补全吧头像的上限与延迟，避免首屏刚出图时并发抢占主图下载连接池。 */
const INITIAL_AVATAR_PREFETCH_LIMIT: number = 12;
const AVATAR_PREFETCH_DELAY_MS: number = 240;
const EMPTY_CARD_IMAGES: string[] = [];

/**
 * 下拉刷新触发门槛 / 刷新稳态下压带高（vp）= 96（与吧资料页一致）。`refreshOffset` 就是框架为指示器让出的
 * 那条带的高度，所以悬浮圆圈必须画在这条带正中（起点 = 玻璃头下沿，见 `FeedRefreshOverlay`）。
 */
const REFRESH_OFFSET_VP: number = HOME_REFRESH_OFFSET;

@ComponentV2
export struct ForumListView {
  @Local cardActions: ThreadCardActionsVM = new ThreadCardActionsVM();
  @Local changes: FollowChanges = followChanges;
  @Local followTabPreferences: HomeFollowTabStore = homeFollowTabStore;

  @Monitor('followTabPreferences.visible')
  private onFollowTabVisibleChanged(): void {
    if (!this.followTabPreferences.visible && this.selectedChannel === '关注') {
      this.selectedChannel = '推荐';
      this.onChannelChanged('推荐');
    }
    const index: number = this.channelIndex();
    if (index >= 0) {
      this.channelSwiper.changeIndex(index, false);
    }
  }
  private relationshipRefreshPending: boolean = false;
  @Monitor('changes.forums')
  refreshRelationships(): void {
    this.relationshipRefreshPending = true;
    this.applyRelationshipRefresh();
  }
  @Monitor('followVm.loading', 'followVm.loadingMore')
  applyRelationshipRefresh(): void {
    if (!this.relationshipRefreshPending || this.followVm.loading || this.followVm.loadingMore) { return; }
    this.relationshipRefreshPending = false;
    this.followVm.loadedOnce = false;
    if (this.selectedChannel === '关注') { this.followVm.load(this.hostContext()); }
  }
  @Param topNavigationRowHeight: number = 54;
  /**
   * 帖子卡片的点光源受光类型，默认 NONE；其他调用方不传即保持原样。
   */
  @Param cardLitType: hdsEffect.PointLightIlluminatedType = hdsEffect.PointLightIlluminatedType.NONE;
  @Param topNavigationHidden: boolean = false;
  @Param statusBarHidden: boolean = false;
  @Param lightStatusBar: boolean = false;
  @Param collapsedTopNavigationHeight: number = 0;
  @Param scrollNavigationHidden: boolean = false;
  /** 与 Root HdsNavigation 共用列表控制器，供官方顶栏绑定滚动内容。 */
  @Param recommendScroller: ListScroller = new ListScroller();
  @Param followScroller: ListScroller = new ListScroller();
  @Param hotScroller: ListScroller = new ListScroller();
  @Event onScrollNavigationHiddenChange: (hidden: boolean) => void = (_hidden: boolean): void => {};
  /** 底栏首页再次点击时，由本页执行当前频道的回顶与刷新。 */
  @Event onHomeActionsReady: (scrollTop: () => void, refresh: () => void) => void =
    (_scrollTop: () => void, _refresh: () => void): void => {};
  @Event onChannelActionsReady: (change: (label: string) => void) => void =
    (_change: (label: string) => void): void => {};
  @Event onChannelChanged: (label: string) => void = (_label: string): void => {};
  @Local auth: AuthSession = authSession;
  @Monitor('auth.sessionRevision')
  onAccountChanged(): void {
    this.followRefreshSeq++;
    this.followRefreshing = false;
    this.followGestureId = 0;
    this.followConsumedGestureId = -1;
    this.clearWarmTimer('推荐');
    this.clearWarmTimer('关注');
    this.recommendWarmed = false;
    this.followWarmed = false;
    this.vm.resetAccount(); this.followVm.resetAccount();
    void threadBlockStore.load(this.hostContext());
    if (authSession.isLoggedIn()) {
      void this.vm.refreshRecommend(this.hostContext());
      if (this.selectedChannel === '关注') { void this.followVm.load(this.hostContext()); }
    }
  }
  @Local vm: RecommendVM = new RecommendVM();

  @Local followVm: FollowFeedVM = new FollowFeedVM();
  @Local hotVm: HotTopicVM = new HotTopicVM();
  @Local blocks: ThreadBlockStore = threadBlockStore;
  @Local feedCardPrefs: FeedCardStyleStore = feedCardStyleStore;
  @Local smWidePrefs: SmWideColumnsStore = smWideColumnsStore;
  @Local private containerSize: Size = { width: 0, height: 0 };
  @Local private containerWidthBp: WidthBreakpoint = WidthBreakpoint.WIDTH_SM;

  private fullBleedFeed(): boolean {
    return visualThemeStore.isPaper || this.feedCardPrefs.isFullBleed;
  }

  private effectiveContainerWidth(): number {
    return resolveContainerWidthVp(this.containerSize.width, windowBreakpoint.widthVp);
  }

  private feedContentWidth(): number {
    const w: number = this.effectiveContainerWidth();
    return containerFeedContentWidthVp(w, containerReadingMaxCapVp(w), this.fullBleedFeed(), visualThemeStore.isPaper);
  }
  @Computed
  get visibleRecommendThreads(): ThreadBrief[] {
    return visibleThreads(this.vm.threads, this.blocks.rules());
  }
  @Computed
  get visibleFollowThreads(): ThreadBrief[] {
    return visibleThreads(this.followVm.threads, this.blocks.rules());
  }
  @Local inputName: string = '';
  @Local refreshing: boolean = false;
  /** 关注流的下拉刷新（与推荐流各自独立，两个列表都可能被刷） */
  @Local followRefreshing: boolean = false;
  @Local hotRefreshing: boolean = false;
  // 顶部频道是 UI 状态，不与 vm.mode（指定吧浏览状态）绑定。
  @Local selectedChannel: string = '推荐';
  /** 卡片流数据源：`LazyForEach` 只认它；整批替换与尾部追加分开通知。 */
  private recommendSource: ThreadBriefDataSource = new ThreadBriefDataSource();
  private followSource: ThreadBriefDataSource = new ThreadBriefDataSource();
  /** 对象内补图保持卡片身份；刷新产生的新对象即使同 tid 也必须重新绑定内容。 */
  private cardKeys: WeakMap<ThreadBrief, string> = new WeakMap();
  private cardMenus: WeakMap<ThreadBrief, MenuElement[]> = new WeakMap();
  private cardImageLists: WeakMap<ThreadBrief, string[]> = new WeakMap();
  private cardPostedTimes: WeakMap<ThreadBrief, string> = new WeakMap();
  private queuedAvatarBriefs: WeakSet<ThreadBrief> = new WeakSet();
  private recommendAvatarTimer: number = -1;
  private followAvatarTimer: number = -1;
  private recommendWarmTimer: number = -1;
  private followWarmTimer: number = -1;
  private recommendWarmed: boolean = false;
  private followWarmed: boolean = false;
  private nextCardKey: number = 0;

  private clearWarmTimer(channel: string): void {
    if (channel === '关注') {
      if (this.followWarmTimer >= 0) {
        clearTimeout(this.followWarmTimer);
        this.followWarmTimer = -1;
      }
      return;
    }
    if (this.recommendWarmTimer >= 0) {
      clearTimeout(this.recommendWarmTimer);
      this.recommendWarmTimer = -1;
    }
  }

  @Monitor('vm.loadedOnce', 'vm.loading', 'vm.hasMore')
  private onRecommendWarmupStateChanged(): void {
    if (this.vm.loading) {
      this.clearWarmTimer('推荐');
      this.recommendWarmed = false;
      return;
    }
    this.scheduleChannelWarmup('推荐');
  }

  @Monitor('followVm.loadedOnce', 'followVm.loading', 'followVm.loadingMore', 'followVm.hasMore', 'selectedChannel')
  private onFollowWarmupStateChanged(): void {
    if (this.followVm.loading) {
      this.clearWarmTimer('关注');
      this.followWarmed = false;
      return;
    }
    if (this.selectedChannel === '关注') {
      this.scheduleChannelWarmup('关注');
    }
  }

  private scheduleChannelWarmup(channel: string): void {
    const isFollow: boolean = channel === '关注';
    if (isFollow) {
      if (this.followWarmed || this.followWarmTimer >= 0 || !this.followVm.loadedOnce) {
        return;
      }
    } else {
      if (this.recommendWarmed || this.recommendWarmTimer >= 0 || !this.vm.loadedOnce) {
        return;
      }
    }
    const cols: number = this.feedGridMetrics().columns;
    const count: number = this.threadsOf(channel).length;
    const loading: boolean = isFollow ? this.followVm.loading : this.vm.loading;
    if (!shouldWarmFirstPage(count, this.hasMoreOf(channel), loading, this.isLoadingMoreOf(channel),
      this.loadMoreErrorOf(channel).length > 0, feedWarmTargetCount(cols))) {
      return;
    }
    const timer: number = setTimeout((): void => {
      if (isFollow) { this.followWarmTimer = -1; } else { this.recommendWarmTimer = -1; }
      const stillRefreshing: boolean = isFollow ? this.followRefreshing : this.refreshing;
      const alreadyWarmed: boolean = isFollow ? this.followWarmed : this.recommendWarmed;
      if (stillRefreshing || alreadyWarmed || (isFollow && this.selectedChannel !== '关注')) {
        return;
      }
      const currentCols: number = this.feedGridMetrics().columns;
      const currentCount: number = this.threadsOf(channel).length;
      const currentLoading: boolean = isFollow ? this.followVm.loading : this.vm.loading;
      if (!shouldWarmFirstPage(currentCount, this.hasMoreOf(channel), currentLoading, this.isLoadingMoreOf(channel),
        this.loadMoreErrorOf(channel).length > 0, feedWarmTargetCount(currentCols))) {
        return;
      }
      if (isFollow) { this.followWarmed = true; } else { this.recommendWarmed = true; }
      this.loadMoreFor(channel);
    }, FEED_WARM_DELAY_MS);
    if (isFollow) { this.followWarmTimer = timer; } else { this.recommendWarmTimer = timer; }
  }

  private cardKey(item: ThreadBrief): string {
    let key: string | undefined = this.cardKeys.get(item);
    if (key === undefined) {
      key = `${threadBriefIdentity(item)}-${++this.nextCardKey}`;
      this.cardKeys.set(item, key);
    }
    return key;
  }

  private stableCardImages(item: ThreadBrief): string[] {
    if (item.images.length > 0) {
      return item.images;
    }
    if (item.coverImage.length === 0) {
      return EMPTY_CARD_IMAGES;
    }
    let cached: string[] | undefined = this.cardImageLists.get(item);
    if (cached === undefined) {
      cached = [item.coverImage];
      this.cardImageLists.set(item, cached);
    }
    return cached;
  }

  private stableCardMenu(item: ThreadBrief): MenuElement[] {
    let cached: MenuElement[] | undefined = this.cardMenus.get(item);
    if (cached === undefined) {
      cached = buildThreadCardMenu(this.getUIContext(), item);
      this.cardMenus.set(item, cached);
    }
    return cached;
  }

  private stablePostedTime(item: ThreadBrief): string {
    let cached: string | undefined = this.cardPostedTimes.get(item);
    if (cached === undefined) {
      cached = formatFeedTime(item.postedMs, Date.now());
      this.cardPostedTimes.set(item, cached);
    }
    return cached;
  }
  @Event onOpenImages: (urls: string[], index: number, images?: ViewerImage[]) => void =
    (_urls: string[], _index: number, _images?: ViewerImage[]): void => {};

  private openFeedImages(images: string[], index: number): void {
    this.onOpenImages(images.map((url: string): string => feedImageInfo(url).origin || url), index,
      viewerImagesForFeed(images));
  }

  private channelSwiper: SwiperController = new SwiperController();
  private scrollTopController: TwoStageScrollToTop = new TwoStageScrollToTop();
  private recommendFirstIndex: number = 0;
  private followFirstIndex: number = 0;
  private hotFirstIndex: number = 0;

  private scrollDirection: number = 0;
  private scrollDistance: number = 0;
  private suppressScrollUntil: number = 0;
  /**
   * 列表触到末缘后锁存：松手后的弹簧回程（Fling 负增量）不算上滑信号，否则每次滑到底回弹都会把收起的导航栏弹回来。
   */
  private endEdgeLatch: boolean = false;
  /**
   * 状态栏高度（vp，运行时读出，39 仅为首帧估计值）。玻璃头 expandSafeArea 铺进状态栏区后顶边到 y=0，
   * 内部必须用这个高度做 padding 补偿，搜索框才不会被压进状态栏。
   */
  @Local statusBarH: number = 39;
  @Local private topFogVisible: boolean = false;
  /** 玻璃头实测总高（含状态栏区），用作列表首位透明占位项的高度。0 = 尚未实测。 */
  @Local headerH: number = 0;
  @Local private viewportHeight: number = 800;
  private blurNavStack: NavPathStack = new NavPathStack();

  private avatarQueue: ForumAvatarQueue | undefined = undefined;

  aboutToAppear(): void {
    this.onHomeActionsReady(
      (): void => { this.scrollCurrentToTop(); },
      (): void => { this.retryCurrent(); }
    );
    this.onChannelActionsReady((label: string): void => { this.changeChannelByLabel(label); });
    const context: common.UIAbilityContext =
      this.getUIContext().getHostContext() as common.UIAbilityContext;

    // 优先第一时间发出首刷网络请求，不等本地浏览历史/屏蔽库读取排队。
    void this.vm.refreshRecommend(context);
    void threadBlockStore.load(context);
    this.avatarQueue = new ForumAvatarQueue(
      (name: string, forumId: number): Promise<string> =>
        // 双路取图（getforumdetail 优先、frs/page 回退）与设备身份/会话组装见 viewmodel/PageFetch。
        fetchForumAvatarForPage(context, name, forumId, 'home'));
    /* 数据源可能在组件创建前就已有缓存数据（例如从子页返回），先对齐一次再交给 LazyForEach。 */
    this.syncAllFeedSources();

    loadBrowseHistory(context).then((items: BrowseItem[]): void => {
      // 浏览历史按时间倒序（最新在前），每个吧只取最新一条未过期的头像，且绝不覆盖已有新鲜缓存。
      const seen: Set<string> = new Set<string>();
      const nowMs: number = Date.now();
      for (const it of items) {
        const name: string = it.forumName.trim();
        if (name.length === 0 || seen.has(name)) { continue; }
        const avatar: string = (it.forumAvatar ?? '').trim();
        if (avatar.length === 0 || isForumAvatarUrlExpired(avatar, nowMs)) { continue; }
        seen.add(name);
        if (getForumAvatar(name).length === 0) {
          putForumAvatar(name, avatar);
        }
      }
    });
    /*
     * 读状态栏高度：玻璃头 expandSafeArea 铺进状态栏区后，顶部 padding 需要它来补偿；拿不到就保持首帧估计值。
     */
    readStatusBarVp(context).then((vp: number) => {
      this.statusBarH = vp;
      hilog.info(0x0, 'TiebaTop', 'statusBarH_vp=%{public}s', String(vp));
    }).catch(() => {
      // 保持估计值即可，不值得为此打断启动
    });
  }

  aboutToDisappear(): void {
    this.scrollTopController.cancel();
    if (this.recommendAvatarTimer >= 0) {
      clearTimeout(this.recommendAvatarTimer);
      this.recommendAvatarTimer = -1;
    }
    if (this.followAvatarTimer >= 0) {
      clearTimeout(this.followAvatarTimer);
      this.followAvatarTimer = -1;
    }
    this.clearWarmTimer('推荐');
    this.clearWarmTimer('关注');
  }

  private listSpacerH(): number {
    if (this.headerH > 0) {
      return this.headerH;
    }
    const extra: number =
      this.topNavigationRowHeight + 8;
    return this.statusBarH + extra;
  }

  private scrollerForChannel(channel: string): ListScroller {
    if (channel === '关注') { return this.followScroller; }
    if (channel === '热榜') { return this.hotScroller; }
    return this.recommendScroller;
  }

  private syncTopFog(channel: string = this.selectedChannel): void {
    const active: string = channel.length > 0 ? channel : '推荐';
    if (this.selectedChannel.length > 0 && active !== this.selectedChannel) { return; }
    const next: boolean = isTopFogTriggered(this.scrollerForChannel(active));
    if (next !== this.topFogVisible) {
      this.topFogVisible = next;
    }
  }

  private fogVisible(): boolean {
    if (!this.topFogVisible || this.lightStatusBar || this.collapsedTopNavigationHeight > 0) {
      return false;
    }
    return !(this.topNavigationHidden && this.statusBarHidden);
  }

  private fogCoreHeight(): number {
    return this.topNavigationHidden ? this.statusBarH : this.statusBarH + this.topNavigationRowHeight;
  }

  /** 按真实滚动方向累积一小段距离，统一控制首页状态栏与上下导航。 */
  private trackStatusBarScroll(channel: string, offset: number, state: ScrollState): void {
    // 顶部柔雾已显现且继续向下滑离顶部时，无需每帧跨桥同步查询 currentOffset。
    if (!this.topFogVisible || offset <= 0) {
      this.syncTopFog(channel);
    }
    if (channel !== this.selectedChannel || state === ScrollState.Idle ||
      Date.now() < this.suppressScrollUntil || !Number.isFinite(offset) || offset === 0) {
      return;
    }
    const direction: number = offset > 0 ? 1 : -1;
    // 撞底后的 Fling 回程不是手指意图：锁存期间忽略全部增量，直到新手势按下。
    if (this.endEdgeLatch && direction < 0) {
      return;
    }
    if (direction !== this.scrollDirection) {
      this.scrollDirection = direction;
      this.scrollDistance = 0;
    }
    this.scrollDistance += Math.abs(offset);
    if (this.scrollDistance < (direction > 0 ? 24 : 16)) {
      return;
    }
    this.scrollDistance = 0;
    if (this.scrollNavigationHidden !== (direction > 0)) {
      this.suppressScrollUntil = Date.now() + 240;
      this.onScrollNavigationHiddenChange(direction > 0);
    }
  }

  /** 触底锁存导航栏收起态；新手势按下或回顶时解锁。 */
  private latchEndEdge(): void {
    this.endEdgeLatch = true;
    this.scrollDirection = 0;
    this.scrollDistance = 0;
  }

  private resetScrollGesture(): void {
    this.scrollTopController.cancel();
    this.endEdgeLatch = false;
    this.scrollDirection = 0;
    this.scrollDistance = 0;
  }

  private restoreStatusBar(): void {
    this.scrollDirection = 0;
    this.scrollDistance = 0;
    if (this.scrollNavigationHidden) {
      this.suppressScrollUntil = Date.now() + 240;
      this.onScrollNavigationHiddenChange(false);
    }
  }

  private hostContext(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  private openForum(name: string): void {
    const target: string = name.trim();
    if (target.length === 0) {
      this.getUIContext().getPromptAction().showToast({ message: '请输入吧名', duration: 1600 });
      return;
    }
    this.selectedChannel = '';
    this.onChannelChanged('');
    /*
     * 指定吧浏览态落在推荐页（与 `channelIndex()` 的兜底口径一致）：必须显式把 Swiper 拨回推荐，
     * 否则从「热榜」进吧时页面会停在热榜页、而 VM 已经装的是该吧的帖子。走控制器而非 `.index()`（见 `channelSwiper`）。
     */
    this.channelSwiper.changeIndex(this.recommendChannelIndex(), false);
    this.vm.openForum(this.hostContext(), target);
  }

  private selectChannel(channel: FeedChannel): void {
    this.scrollTopController.cancel();
    this.restoreStatusBar();
    this.inputName = '';
    this.selectedChannel = channel.label;
    this.onChannelChanged(channel.label);
    this.syncTopFog(channel.label);
    if (channel.label === '关注') {
      // Swiper 会预建邻页，首次真正进入关注时才加载；登录返回仍由待加载态触发。
      if (authSession.snapshot.isLoggedIn() && !this.followVm.loadedOnce &&
        this.followVm.errorText.length === 0) {
        this.followVm.load(this.hostContext());
      }
      return;
    }
    if (channel.label === '热榜') {
      this.hotVm.load();
      return;
    }
    if (channel.label === '推荐') {

      if (this.vm.mode.length > 0) {
        this.vm.backToRecommend(this.hostContext());
      }
    }
  }

  private visibleChannels(): FeedChannel[] {
    return this.followTabPreferences.visible ? CHANNELS : CHANNELS_NO_FOLLOW;
  }

  private recommendChannelIndex(): number {
    const channels: FeedChannel[] = this.visibleChannels();
    const index: number = channels.findIndex((item: FeedChannel): boolean => item.label === '推荐');
    return index >= 0 ? index : 0;
  }

  /**
   * 只同步标签（顶栏选中态），不碰数据 —— 给 `Swiper.onAnimationStart` 用：翻页动画一开始标签就切过去，
   * `onChange`（动画结束后）再走完整的 `selectChannel`；两者重复写同值是幂等的。
   */
  private syncChannelLabel(index: number): void {
    const channel: FeedChannel | undefined = this.visibleChannels()[index];
    if (channel === undefined || channel.label === this.selectedChannel) {
      return;
    }
    this.restoreStatusBar();
    this.inputName = '';
    this.selectedChannel = channel.label;
    this.onChannelChanged(channel.label);
    this.syncTopFog(channel.label);
  }

  private changeChannel(channel: FeedChannel): void {
    const index: number = this.visibleChannels().indexOf(channel);
    if (index >= 0) {
      this.channelSwiper.changeIndex(index, !motionConfig.isOff);
    }
  }

  private changeChannelByLabel(label: string): void {
    const channel: FeedChannel | undefined = this.visibleChannels().find((item: FeedChannel) => item.label === label);
    if (channel) {
      this.changeChannel(channel);
    }
  }

  private channelIndex(): number {
    const index: number = this.visibleChannels().findIndex((channel: FeedChannel) =>
      channel.label === this.selectedChannel);
    return index < 0 ? this.recommendChannelIndex() : index;
  }

  @Builder
  private RecommendChannelView() {
    if (this.vm.mode.length === 0 && !authSession.snapshot.isLoggedIn()) {
      this.RecommendLoginView()
    } else if (this.vm.mode.length === 0 && !this.vm.loadedOnce
      && this.vm.errorText.length === 0) {
      this.RecommendPendingView()
    } else if (this.vm.loading && !this.vm.loadedOnce) {
      this.StatusView('正在加载内容…')
    } else if (this.vm.errorText.length > 0 && this.vm.threads.length === 0) {
      this.ErrorView(this.vm.errorText)
    } else if (this.visibleRecommendThreads.length === 0) {
      PageState({ fillRemaining: true, message: '暂无可显示的帖子', loading: this.vm.loadingMore,
        actionLabel: this.vm.hasMore ? '继续加载图文帖' : '',
        onAction: (): void => { void this.vm.loadMore(this.hostContext(), true); } })
        .padding({ top: this.listSpacerH() - this.statusBarH }).layoutWeight(1)
    } else {
      this.RecommendFeed()
    }
  }

  /** 推荐与热榜沿用 Refresh 自身状态判断手势来源。 */
  private sawDragSinceIdle: boolean = false;
  private refreshOverDragLatched: boolean = false;
  private followOverDragLatched: boolean = false;
  private touchDownAtMs: number = 0;
  private lastRecommendDoneMs: number = 0;
  private lastHotDoneMs: number = 0;
  /** 关注只按自身手势去重，不把加载期间开始的新下拉当作旧手势。 */
  private followGestureId: number = 0;
  private followConsumedGestureId: number = -1;
  private followRefreshSeq: number = 0;

  private isFreshGesture(doneMs: number): boolean {
    const sawDrag: boolean = this.sawDragSinceIdle;
    const downAfterDone: boolean = this.touchDownAtMs > doneMs;
    const pass: boolean = sawDrag && downAfterDone;
    hilog.info(0x0000, 'ForumListView',
      'gesture check sawDrag=%{public}s down>done=%{public}s',
      String(sawDrag), String(downAfterDone));
    return pass;
  }

  private handleRefreshState(state: RefreshStatus): void {
    if (state === RefreshStatus.OverDrag) {
      if (!this.refreshOverDragLatched) {
        this.refreshOverDragLatched = true;
        haptics.refreshThreshold();
      }
    } else {
      this.refreshOverDragLatched = false;
    }
    if (state === RefreshStatus.Drag || state === RefreshStatus.OverDrag) {
      this.sawDragSinceIdle = true;
      hilog.info(0x0000, 'ForumListView', 'refresh state Drag/OverDrag -> sawDrag=true');
    } else if (state === RefreshStatus.Inactive) {
      this.sawDragSinceIdle = false;
    }
  }

  private handleFollowRefreshState(state: RefreshStatus): void {
    if (state === RefreshStatus.OverDrag) {
      if (!this.followOverDragLatched) {
        this.followOverDragLatched = true;
        haptics.refreshThreshold();
      }
    } else {
      this.followOverDragLatched = false;
    }
  }

  /**
   * 推荐流下拉刷新。`fromGesture` = 这次调用是否来自 `onRefreshing`（下拉手势）
   * —— 错误页按钮等非手势入口不做手势判定，无条件刷新。
   */
  private async handleRefresh(fromGesture: boolean): Promise<void> {
    hilog.info(0x0000, 'ForumListView', 'pull fired refreshing=%{public}s fromGesture=%{public}s',
      String(this.refreshing), String(fromGesture));
    if (this.refreshing) {
      return;
    }
    if (fromGesture && !this.isFreshGesture(this.lastRecommendDoneMs)) {

      hilog.info(0x0000, 'ForumListView', 'refresh swallow (replayed trigger, not fresh gesture)');
      this.refreshing = true;
      setTimeout((): void => {
        this.refreshing = false;
      }, REFRESH_ECHO_MS);
      return;
    }
    this.refreshing = true;
    try {
      /*
       * 官方流短时刷新常返回同一批 tid，而列表 key=tid —— 同内容刷新时界面零变化，用户会以为"下拉没生效"。
       * 刷新后 tid 集合没变就给一句提示，让"刷新发生过"可见；变了自然有新卡片上屏，不多嘴。
       */
      const before: number[] = this.vm.threads.map((t: ThreadBrief) => t.tid);
      await this.vm.refresh(this.hostContext());
      if (this.vm.errorText.length === 0 && this.vm.mode.length === 0 && this.vm.threads.length > 0) {
        const after: number[] = this.vm.threads.map((t: ThreadBrief) => t.tid);
        let same: boolean = before.length === after.length;
        for (let i = 0; same && i < after.length; i++) {
          if (!before.includes(after[i])) {
            same = false;
          }
        }
        if (same) {
          hilog.info(0x0000, 'ForumListView', 'refresh done, content unchanged -> toast');
          this.getUIContext().getPromptAction().showToast({ message: '推荐内容暂无更新', duration: 1600 });
        }
      }
    } finally {

      this.lastRecommendDoneMs = Date.now();
      this.refreshing = false;
    }
  }

  private handleFollowTouch(event: TouchEvent): void {
    if (event.type === TouchType.Down) { this.followGestureId++; }
  }

  private async handleFollowRefresh(fromGesture: boolean): Promise<void> {
    if (fromGesture && this.followConsumedGestureId === this.followGestureId) {
      // 框架可能在结束后回放同一手势；只复位其动画，不启动另一轮请求。
      if (!this.followRefreshing) {
        const seq: number = this.followRefreshSeq;
        this.followRefreshing = true;
        setTimeout((): void => {
          if (seq === this.followRefreshSeq) { this.followRefreshing = false; }
        }, 0);
      }
      return;
    }
    this.followConsumedGestureId = this.followGestureId;
    const seq: number = ++this.followRefreshSeq;
    this.followRefreshing = true;
    try {
      await this.followVm.load(this.hostContext(), true);
      if (seq === this.followRefreshSeq && this.followVm.errorText.length > 0 &&
        this.followVm.threads.length > 0) {
        this.getUIContext().getPromptAction().showToast({ message: this.followVm.errorText, duration: 2000 });
      }
    } finally {
      // 旧请求完成时不能结束新手势的动画。
      if (seq === this.followRefreshSeq) { this.followRefreshing = false; }
    }
  }

  /** 热榜下拉刷新沿用现有手势来源判定，旧榜单在请求期间继续显示。 */
  private async handleHotRefresh(fromGesture: boolean): Promise<void> {
    if (this.hotRefreshing || this.hotVm.loading) {
      return;
    }
    if (fromGesture && !this.isFreshGesture(this.lastHotDoneMs)) {
      this.hotRefreshing = true;
      setTimeout((): void => { this.hotRefreshing = false; }, REFRESH_ECHO_MS);
      return;
    }
    this.hotRefreshing = true;
    try {
      await this.hotVm.load(true);
      if (this.hotVm.errorText.length > 0 && this.hotVm.items.length > 0) {
        this.getUIContext().getPromptAction().showToast({ message: this.hotVm.errorText, duration: 2000 });
      }
    } finally {
      this.lastHotDoneMs = Date.now();
      this.hotRefreshing = false;
    }
  }

  /**
   * 错误页的"重新加载"按当前频道重试。写成按频道分发而不是给 `ErrorView` 传回调：@Builder 参数是值语义，
   * 传闭包既无先例也没必要 —— 重试目标只有"当前这一屏"一个答案。
   */
  private retryCurrent(): void {
    this.scrollTopController.cancel();
    if (this.selectedChannel === '关注') {
      this.handleFollowRefresh(false);
      return;
    }
    if (this.selectedChannel === '热榜') {
      this.handleHotRefresh(false);
      return;
    }
    this.handleRefresh(false);
  }

  /** 底栏「首页」单击只移动当前频道，保留关注／推荐／热榜各自的滚动位置。 */
  private scrollCurrentToTop(): void {
    if (this.topFogVisible) { this.topFogVisible = false; }
    this.endEdgeLatch = false;
    const animate: boolean = !motionConfig.isOff;
    const onStage2: () => void = (): void => {
      this.restoreStatusBar();
    };
    this.suppressScrollUntil = Date.now() + 360;
    if (this.selectedChannel === '关注') {
      const cols: number = this.feedGridMetrics().columns;
      const jump: number = Math.min(4 * cols, Math.max(1, this.threadsOf('关注').length));
      this.scrollTopController.runByIndex(this.followScroller, this.followFirstIndex, animate,
        6 * cols, jump, 0, onStage2);
    } else if (this.selectedChannel === '热榜') {
      this.scrollTopController.runByIndex(this.hotScroller, this.hotFirstIndex, animate,
        12, 8, 0, onStage2);
    } else {
      const cols: number = this.feedGridMetrics().columns;
      const jump: number = Math.min(4 * cols, Math.max(1, this.threadsOf('推荐').length));
      this.scrollTopController.runByIndex(this.recommendScroller, this.recommendFirstIndex, animate,
        6 * cols, jump, 0, onStage2);
    }
  }

  private forumOf(item: ThreadBrief): string {
    return item.sourceForum.length > 0 ? item.sourceForum : this.vm.mode;
  }

  private maybeQueueAvatar(item: ThreadBrief): void {
    if (this.avatarQueue === undefined) {
      return;
    }
    const name: string = this.forumOf(item).trim();
    if (name.length === 0) {
      return;
    }
    const fetched: boolean = isForumAvatarFetched(name);
    if (item.sourceForumAvatar.length > 0 && fetched) {
      return;
    }
    /*
     * 落盘地址在 TTL 内就直接用，不发请求。只有"这一次没有任何可用地址"才走网络；地址失效由
     * ForumAvatarImage 的 onError → forgetCachedForumAvatar 兜底（见 model/ForumAvatarCache）。
     */
    if (item.sourceForumAvatar.length === 0) {
      const cached: string = getCachedForumAvatarUrl(name, Date.now(), FORUM_AVATAR_URL_TTL_MS);
      if (cached.length > 0) {
        item.sourceForumAvatar = cached;
        item.avatarStamp++;
        putForumAvatar(name, cached, item.sourceForumId);
        publishForumAvatarUpdate(name, cached);
        return;
      }
    }
    this.avatarQueue.enqueue(name, (url: string): void => {
      if (url.length > 0) {
        item.sourceForumAvatar = url;
        // 仅局部通知同名吧头像刷新，不再全局自增 avatarEpoch 触发全屏所有卡片重绘。
        item.avatarStamp++;
        publishForumAvatarUpdate(name, url);
        hilog.info(0x0, 'TiebaTop', 'AVQ backfilled forum=%{public}s', name);
      }
    }, !fetched, item.sourceForumId);
  }

  /**
   * 延后并限量预入队首屏附近缺失吧头像，避免刚刷出列表时几十个吧头像请求与帖子主图争抢带宽；
   * 更靠后的卡片在滑近视口进入 `onAppear` 时再按需入队，已处理过的条目经 `WeakSet` 短路跳过。
   */
  private scheduleMissingAvatars(channel: string, list: ThreadBrief[]): void {
    if (list.length === 0) { return; }
    const isFollow: boolean = channel === '关注';
    const prevTimer: number = isFollow ? this.followAvatarTimer : this.recommendAvatarTimer;
    if (prevTimer >= 0) {
      clearTimeout(prevTimer);
    }
    const timer: number = setTimeout((): void => {
      if (isFollow) { this.followAvatarTimer = -1; } else { this.recommendAvatarTimer = -1; }
      let queued: number = 0;
      for (let i: number = 0; i < list.length && queued < INITIAL_AVATAR_PREFETCH_LIMIT; i++) {
        const item: ThreadBrief = list[i];
        if (this.queuedAvatarBriefs.has(item)) { continue; }
        this.queuedAvatarBriefs.add(item);
        this.maybeQueueAvatar(item);
        queued += 1;
      }
    }, AVATAR_PREFETCH_DELAY_MS);
    if (isFollow) { this.followAvatarTimer = timer; } else { this.recommendAvatarTimer = timer; }
  }

  private openForumPage(name: string): void {
    const target: string = name.trim();
    if (target.length === 0) {
      return;
    }

    NavigationService.openForum({ forumName: target });
  }

  @Builder
  EmptyTitleBarSlot() {
    Column()
      .width('100%')
      .height('100%')
      .hitTestBehavior(HitTestMode.None)
  }

  build() {
    HdsNavigation(this.blurNavStack) {
    ContainerReader({
      size: this.containerSize!!,
      widthBreakpoint: this.containerWidthBp!!
    }) {
      Stack({ alignContent: Alignment.TopStart }) {
        // 内容层：占满全高，非 feed 视图各自用 listSpacerH() 补回头部占位（见各视图注释）
        Swiper(this.channelSwiper) {
          if (this.followTabPreferences.visible) {
            Column() {
              this.FollowChannelView()
            }
            .width('100%')
            .height('100%')
          }

          Column() {
            this.RecommendChannelView()
          }
          .width('100%')
          .height('100%')

          Column() {
            this.HotChannelView()
          }
          .width('100%')
          .height('100%')
        }
        .indicator(false)
        .loop(false)
        .duration(motionDuration(400)).curve(motionSwiperCurve())
        // 初始页落位（无动画）：`.index()` 不绑，见 channelSwiper 处的说明
        .onAppear(() => {
          const index: number = this.channelIndex();
          if (index >= 0) {
            this.channelSwiper.changeIndex(index, false);
          }
        })

        .disableSwipe(this.selectedChannel.length === 0)

        .onAnimationStart((_index: number, targetIndex: number) => {
          this.syncChannelLabel(targetIndex);
        })
        .onChange((index: number) => {
          const channel: FeedChannel | undefined = this.visibleChannels()[index];
          if (channel !== undefined) {
            this.selectChannel(channel);
          }
        })
        .width('100%')
        .height('100%')
        .backgroundColor(visualThemeStore.isPaper ? AppTheme.CARD : AppTheme.BG)
        TopBarFogScrim({
          visible: this.fogVisible(),
          coreHeight: this.fogCoreHeight(),
          featherHeight: this.topNavigationHidden ? STATUS_BAR_FOG_FEATHER_VP : TOP_BAR_FOG_FEATHER_VP,
          surfaceMode: visualThemeStore.isPaper ? BottomScrimSurface.DETAIL : BottomScrimSurface.PAGE,
          hdsPaired: !this.topNavigationHidden
        })
          .position({ x: 0, y: 0 })
        // 玻璃头：悬浮层，最后声明 → 在内容层之上
        this.Header()
      }
      .width('100%')
      .height(LayoutPolicy.matchParent)
      /** 抵消 HdsTabs 的顶部内容预留，使页面内容与自定义顶栏对齐。 */
      .onSizeChange((_old: SizeOptions, area: SizeOptions): void => {
        const h: number = Number(area.height);
        if (h > 100 && Math.abs(h - this.viewportHeight) > 0.5) {
          this.viewportHeight = h;
        }
      })
      .clip(false)
      .backgroundColor(visualThemeStore.isPaper ? AppTheme.CARD : AppTheme.BG)
    }
    .breakpointConfig({ width: FEED_CONTAINER_BREAKPOINTS })
    .width('100%')
    .height('100%')
    .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM],
      [LayoutSafeAreaEdge.TOP, LayoutSafeAreaEdge.BOTTOM])
    }
    .titleBar({
      style: buildHdsTitleBarBlurStyle(topBarBlurStore.snapshot(), true),
      content: { stackBuilder: (): void => { this.EmptyTitleBarSlot(); } }
    })
    .titleMode(HdsNavigationTitleMode.MINI)
    .hideBackButton(true)
    // 顶栏收起后关闭 HDS 全高模糊底罩，仅由 TopBarFogScrim 收缩至状态栏高度护字。
    .hideTitleBar(this.collapsedTopNavigationHeight > 0 || this.topNavigationHidden)
    .systemBarStyle(
      { statusBarContentColor: AppTheme.statusBarColor(this.lightStatusBar || themeModeStore.isDark) },
      { statusBarContentColor: AppTheme.statusBarColor(this.lightStatusBar || themeModeStore.isDark) }
    )
    .mode(NavigationMode.Stack)
    .bindToScrollable([this.recommendScroller, this.followScroller, this.hotScroller])
    .width('100%')
    .height('100%')
  }

  /**
   * 首页顶部由 Root HdsNavigation 绘制频道与搜索，这里仅占同高空间，onAreaChange 读出 headerH 驱动列表首位占位项。
   * 页面根忽略顶部安全区，本层仍用 statusBarH+8 避开状态栏。
   */
  @Builder
  Header() {
    // 顶部内容行由 HDS 顶栏绘制；此处仅占位，列表首卡位置与其同步。
    Column({ space: 8 }) {
      // 频道和搜索由 HDS 顶栏内容层绘制；此处保留等高占位。
      Blank().height(this.topNavigationRowHeight)

      if (this.vm.mode.length > 0 && this.selectedChannel.length === 0) {
        Row({ space: 6 }) {
          Text(`正在浏览 ${this.vm.mode} 吧`)
            .fontSize(12)
            .fontColor(AppTheme.ACCENT_DARK)
          Text('返回推荐')
            .fontSize(12)
            .fontColor(AppTheme.LINK_HINT)
            .onClick(() => {
              this.vm.backToRecommend(this.hostContext());
            })
          Blank()
        }
        .width('100%')
        .padding({ left: 16, right: 16, bottom: 6 })
      }
    }
    .width('100%')
    .padding({ top: this.statusBarH + 8, left: 14, right: 14 })
    .scale({ x: this.topNavigationHidden ? 0.04 : 1, y: this.topNavigationHidden ? 0.04 : 1,
      centerX: '50%', centerY: 0 })
    .translate({ y: this.topNavigationHidden ? -this.statusBarH - 8 : 0 })
    .opacity(this.topNavigationHidden ? 0 : 1)
    .animation(motionConfig.standardParam())
    .onSizeChange((_oldArea: SizeOptions, newArea: SizeOptions) => {
      const h: number = Number(newArea.height);
      if (h > 0 && Math.abs(h - this.headerH) > 0.5) {
        this.headerH = h;
      }
    })
  }

  private threadsOf(channel: string): ThreadBrief[] {
    return channel === '关注' ? this.visibleFollowThreads : this.visibleRecommendThreads;
  }

  private recommendSections: WaterFlowSections = UIUtils.makeObserved(new WaterFlowSections());
  private followSections: WaterFlowSections = UIUtils.makeObserved(new WaterFlowSections());
  private recommendEstimator: FeedHeightEstimator = new FeedHeightEstimator();
  private followEstimator: FeedHeightEstimator = new FeedHeightEstimator();
  private recommendAnchor: FeedAnchorGuard = new FeedAnchorGuard();
  private followAnchor: FeedAnchorGuard = new FeedAnchorGuard();
  private lastFeedColumns: number = 1;
  /** 大屏双指捏合密度切换：false = 少列 RICH 沉浸态，true = 多列 COMPACT 高密度态。 */
  @Local private compactDensity: boolean = false;

  private feedGridMetrics(): FeedGridMetrics {
    return resolveFeedGridMetrics(this.effectiveContainerWidth(), windowBreakpoint.heightBreakpoint,
      this.compactDensity, this.smWidePrefs.columns);
  }

  private feedMaxMediaHeightVp(): number {
    const h: number = this.viewportHeight > 0 ? this.viewportHeight : windowBreakpoint.heightVp;
    return maxFeedMediaHeightVp(h);
  }

  private estimatorOf(channel: string): FeedHeightEstimator {
    return channel === '关注' ? this.followEstimator : this.recommendEstimator;
  }

  private anchorOf(channel: string): FeedAnchorGuard {
    return channel === '关注' ? this.followAnchor : this.recommendAnchor;
  }

  private sectionsOf(channel: string): WaterFlowSections {
    return channel === '关注' ? this.followSections : this.recommendSections;
  }

  private heightInputOf(item: ThreadBrief): CardHeightInput {
    const firstUrl: string = item.images.length > 0 ? item.images[0] : item.coverImage;
    const info = firstUrl.length > 0 ? feedImageInfo(firstUrl) : undefined;
    return {
      tid: item.tid,
      titleLength: item.title.length,
      summaryLength: item.summary.length,
      imageCount: item.images.length > 0 ? item.images.length : (item.coverImage.length > 0 ? 1 : 0),
      hasVideo: item.video !== undefined,
      mediaWidthPx: info !== undefined ? info.width : 0,
      mediaHeightPx: info !== undefined ? info.height : 0
    };
  }

  private syncChannelSections(channel: string): void {
    const threads: ThreadBrief[] = this.threadsOf(channel);
    const metrics: FeedGridMetrics = this.feedGridMetrics();
    syncFeedWaterFlowSections(this.sectionsOf(channel), {
      headerCount: 1,
      feedCount: threads.length,
      footerCount: 1,
      metrics: metrics,
      fullBleedSingleColumn: this.fullBleedFeed()
    });
  }

  @Monitor('containerSize', 'headerH', 'compactDensity', 'smWidePrefs.columns')
  onFeedLayoutChanged(): void {
    const nextCols: number = this.feedGridMetrics().columns;
    const colsChanged: boolean = nextCols !== this.lastFeedColumns;
    this.lastFeedColumns = nextCols;
    if (colsChanged) {
      const recAnchor: number = this.recommendAnchor.beginTransition();
      const folAnchor: number = this.followAnchor.beginTransition();
      this.syncChannelSections('推荐');
      this.syncChannelSections('关注');
      setTimeout(() => {
        try {
          if (recAnchor > 0) {
            this.recommendScroller.scrollToIndex(recAnchor, false, ScrollAlign.START);
          }
          if (folAnchor > 0) {
            this.followScroller.scrollToIndex(folAnchor, false, ScrollAlign.START);
          }
        } catch {
          // 列表未挂载或已卸载时静默忽略
        } finally {
          this.recommendAnchor.endTransition();
          this.followAnchor.endTransition();
        }
      }, 16);
    } else {
      this.syncChannelSections('推荐');
      this.syncChannelSections('关注');
    }
  }

  /** 推荐与关注频道分开同步，分页追加只增量更新当前频道，不再互相牵连重建。 */
  @Monitor('vm.threads')
  syncRecommendSource(): void {
    const visible: ThreadBrief[] = this.visibleRecommendThreads;
    this.recommendSource.sync(visible);
    this.syncChannelSections('推荐');
    this.scheduleMissingAvatars('推荐', visible);
  }

  @Monitor('followVm.threads')
  syncFollowSource(): void {
    const visible: ThreadBrief[] = this.visibleFollowThreads;
    this.followSource.sync(visible);
    this.syncChannelSections('关注');
    this.scheduleMissingAvatars('关注', visible);
  }

  @Monitor('blocks.hidden', 'blocks.blockedForums', 'blocks.blockedUsers')
  syncAllFeedSources(): void {
    this.syncRecommendSource();
    this.syncFollowSource();
  }

  private sourceOf(channel: string): ThreadBriefDataSource {
    return channel === '关注' ? this.followSource : this.recommendSource;
  }

  @Builder
  FeedList(channel: string) {
    WaterFlow({
      scroller: channel === '关注' ? this.followScroller : this.recommendScroller,
      sections: this.sectionsOf(channel),
      layoutMode: WaterFlowLayoutMode.SLIDING_WINDOW
    }) {
      FlowItem() {
        Row()
          .width('100%')
          .height(this.listSpacerH())
      }

      /*
       * 卡片流走 `LazyForEach` + `ThreadBriefDataSource`（按可视区 + 预加载区创建、滑出回收）。
       * **不能换回 `Repeat`**：刷新整批替换数据后它不会重建已实例化的项。
       * 配合 WaterFlow (SLIDING_WINDOW) + WaterFlowSections + reuseId 隔离，兼顾刷新稳定性与多列性能。
       */
      LazyForEach(this.sourceOf(channel), (item: ThreadBrief) => {
        FlowItem() {
          this.ThreadCard(item)
        }
        .width('100%')
        .onAppear(() => {
          if (!this.queuedAvatarBriefs.has(item)) {
            this.queuedAvatarBriefs.add(item);
            this.maybeQueueAvatar(item);
          }
        })
      }, (item: ThreadBrief): string => this.cardKey(item))

      FlowItem() {
        this.FeedFooter(channel)
      }
    }
    .width('100%')
    .backgroundColor(!visualThemeStore.isPaper && this.feedCardPrefs.isFullBleed && !themeModeStore.isDark &&
      this.feedGridMetrics().columns === 1 ? AppTheme.CARD : Color.Transparent)
    .cachedCount(feedCachedCount(this.feedGridMetrics().columns, false))
    .scrollBar(BarState.Off)
    .parallelGesture(PinchGesture({ fingers: 2 })
      .onActionEnd((event: GestureEvent): void => {
        if (this.effectiveContainerWidth() < 600) { return; }
        if (event.scale < 0.85 && !this.compactDensity) {
          this.compactDensity = true;
        } else if (event.scale > 1.15 && this.compactDensity) {
          this.compactDensity = false;
        }
      }))
    .onScrollIndex((first: number, last: number) => {
      if (channel === '关注') { this.followFirstIndex = first; }
      else { this.recommendFirstIndex = first; }
      this.anchorOf(channel).onScrollIndex(first);
      const cols: number = this.feedGridMetrics().columns;
      const warmPending: boolean = channel === '关注' ? this.followWarmTimer >= 0 : this.recommendWarmTimer >= 0;
      if (first === 0 && warmPending) {
        return;
      }
      if (shouldPrefetchByIndex(last, 1, this.threadsOf(channel).length, feedPrefetchLeadItems(cols))) {
        this.clearWarmTimer(channel);
        if (channel === '关注') { this.followWarmed = true; } else { this.recommendWarmed = true; }
        this.loadMoreFor(channel);
      }
    })
    .onDidScroll((offset: number, state: ScrollState) => {
      this.trackStatusBarScroll(channel, offset, state);
    })
    .onReachStart(() => {
      if (channel === this.selectedChannel) {
        if (this.topFogVisible) { this.topFogVisible = false; }
        this.restoreStatusBar();
      }
    })
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Down) {
        this.resetScrollGesture();
      }
    })

  }

  @Builder
  FeedFooter(channel: string) {
    ListFooter({ loading: this.isLoadingMoreOf(channel), error: this.loadMoreErrorOf(channel),
      hasMore: this.hasMoreOf(channel), endText: '没有更多了',
      onRetry: (): void => { this.retryLoadMore(channel); } })
      .constraintSize({ minHeight: AppTheme.BAR_TOTAL_H })
  }

  private isLoadingMoreOf(channel: string): boolean {
    return channel === '关注' ? this.followVm.loadingMore : this.vm.loadingMore;
  }

  private hasMoreOf(channel: string): boolean {
    return channel === '关注' ? this.followVm.hasMore : this.vm.hasMore;
  }

  private loadMoreErrorOf(channel: string): string {
    return channel === '关注' ? this.followVm.loadMoreError : this.vm.loadMoreError;
  }

  /**
   * 触底（或点页脚重试）分发。与 `retryCurrent` 同一模式：@Builder 参数是值语义，传闭包既无先例也没必要。
   */
  private loadMoreFor(channel: string, retry: boolean = false): void {
    if (channel === '关注') {
      this.followVm.loadMore(this.hostContext(), retry);
      return;
    }
    this.vm.loadMore(this.hostContext(), retry);
  }

  private retryLoadMore(channel: string): void {
    this.loadMoreFor(channel, true);
  }

  @Builder
  FeedRefreshHeader() {
    Column()
      .width('100%')
      .height(1)
  }

  /** 刷新指示器放在 Refresh 上方的独立浮层；按当前频道显示状态，避免内容位移影响指示器位置。 */
  @Builder
  FeedRefreshOverlay(channel: string) {
    if (this.refreshingOf(channel)) {
      Row() {
        RefreshSpinner()
      }
      .width('100%')
      // 高度 = 下压带本身，转圈在这条带里居中 → 中心落在玻璃头下沿与首卡正中间
      .height(REFRESH_OFFSET_VP)
      .justifyContent(FlexAlign.Center)
      .hitTestBehavior(HitTestMode.None)
      .margin({ top: this.listSpacerH() })
    }
  }

  /** 三个频道各有独立的刷新标志位。 */
  private refreshingOf(channel: string): boolean {
    if (channel === '关注') {
      return this.followRefreshing;
    }
    return channel === '热榜' ? this.hotRefreshing : this.refreshing;
  }

  /** 推荐频道；含"搜索进吧"后的指定吧浏览态 */
  @Builder
  RecommendFeed() {
    Stack({ alignContent: Alignment.TopStart }) {
      Refresh({
        refreshing: this.refreshing,
        builder: (): void => {
          this.FeedRefreshHeader();
        }
      }) {
        this.FeedList('推荐')
      }
      .onRefreshing(() => {
        this.handleRefresh(true);
      })

      .onTouch((event: TouchEvent) => {
        if (event.type === TouchType.Down) {
          this.touchDownAtMs = Date.now();
        }
      })

      .onStateChange((state: RefreshStatus) => {
        this.handleRefreshState(state);
      })
      /*
       * 刷新区域／触发门槛统一96vp，悬浮圆圈按同一带高居中。
       * 不设置最大下拉距离／固定比例，沿用与吧资料页一致的系统动态阻尼。
       */
      .refreshOffset(REFRESH_OFFSET_VP)
      this.FeedRefreshOverlay('推荐')
    }
    .layoutWeight(1)
  }

  @Builder
  RecommendPendingView() {
    PageState({ fillRemaining: true, loading: true, message: '正在加载推荐内容…' })
    // 补玻璃头占位（同 FollowPendingView）
    .padding({ top: this.listSpacerH() - this.statusBarH })
    .layoutWeight(1)
    .onAppear(() => {
      this.vm.refreshRecommend(this.hostContext());
    })
  }

  /** 推荐模式未登录引导：复用全站同一个 `LoginEmptyView`（与 FollowLoginView 同款） */
  @Builder
  RecommendLoginView() {
    Column() {
      LoginEmptyView({
        icon: $r('app.media.icon_home'),
        title: '登录后查看推荐内容',
        subtitle: '推荐流来自贴吧的个性化推荐，需要登录后使用',
        onLogin: (): void => {
          void this.getUIContext().getRouter().pushUrl({ url: 'pages/Login' });
        }
      })
    }
    .width('100%')
    .padding({ top: this.listSpacerH() - this.statusBarH })
    .layoutWeight(1)
  }

  @Builder
  FollowFeed() {
    Stack({ alignContent: Alignment.TopStart }) {
      Refresh({
        refreshing: this.followRefreshing,
        builder: (): void => {
          this.FeedRefreshHeader();
        }
      }) {
        this.FeedList('关注')
      }
      .onRefreshing(() => {
        this.handleFollowRefresh(true);
      })
      .onTouch((event: TouchEvent) => {
        this.handleFollowTouch(event);
      })
      .onStateChange((state: RefreshStatus) => {
        this.handleFollowRefreshState(state);
      })
      .refreshOffset(REFRESH_OFFSET_VP)
      this.FeedRefreshOverlay('关注')
    }
    .layoutWeight(1)
  }

  /** 关注频道只聚合已关注贴吧的帖子，数据与分页状态独立于推荐频道。 */
  @Builder
  FollowChannelView() {
    if (!authSession.snapshot.isLoggedIn()) {
      this.FollowLoginView()
    } else if (!this.followVm.loadedOnce && this.followVm.errorText.length === 0) {
      this.FollowPendingView()
    } else if (this.followVm.errorText.length > 0 && this.followVm.threads.length === 0) {
      this.ErrorView(this.followVm.errorText)
    } else if (this.visibleFollowThreads.length === 0) {
      this.FollowEmptyView()
    } else {
      this.FollowFeed()
    }
  }

  /**
   * Swiper 可能预建邻页，首次进入关注由 selectChannel 发起加载；登录页返回时本视图重新出现，再由 onAppear 发起。
   * VM 的 loading 守卫负责避免两条路径重复请求。
   */
  @Builder
  FollowPendingView() {
    PageState({ fillRemaining: true, loading: true, message: '正在加载关注内容…' })
    // 补玻璃头占位（同 StatusView）
    .padding({ top: this.listSpacerH() - this.statusBarH })
    .layoutWeight(1)
    .onAppear(() => {
      if (this.selectedChannel === '关注') {
        this.followVm.load(this.hostContext());
      }
    })
  }

  /** 未登录引导：复用全站同一个 `LoginEmptyView`，只为它让出玻璃头的高度 */
  @Builder
  FollowLoginView() {
    Column() {
      LoginEmptyView({
        icon: $r('app.media.icon_follow'),
        title: '登录后查看关注内容',
        subtitle: '这里只显示你关注的吧的帖子',
        onLogin: (): void => {
          void this.getUIContext().getRouter().pushUrl({ url: 'pages/Login' });
        }
      })
    }
    .width('100%')
    .padding({ top: this.listSpacerH() - this.statusBarH })
    .layoutWeight(1)
  }

  @Builder
  FollowEmptyView() {
    PageState({ fillRemaining: true,
      title: this.followVm.followedCount === 0 ? '还没有关注的人' : '关注的人暂时没有新发帖',
      message: this.followVm.followedCount === 0 ? '关注感兴趣的用户后，这里会显示他们的发帖' : '' })
    // 补玻璃头占位（同 StatusView）
    .padding({ top: this.listSpacerH() - this.statusBarH })
    .layoutWeight(1)
  }

  @Builder
  HotChannelView() {
    if (this.hotVm.items.length > 0) {
      this.HotFeed()
    } else if (this.hotVm.errorText.length > 0) {
      PageState({ fillRemaining: true, title: '加载失败', message: this.hotVm.errorText, actionLabel: '重试',
        onAction: (): void => { this.hotVm.load(true); } })
        .padding({ top: this.listSpacerH() - this.statusBarH }).layoutWeight(1)
    } else if (this.hotVm.loadedOnce) {
      PageState({ fillRemaining: true, message: '暂时没有热议话题' })
        .padding({ top: this.listSpacerH() - this.statusBarH }).layoutWeight(1)
    } else {
      PageState({ fillRemaining: true, loading: true, message: '正在加载热榜…' })
      .padding({ top: this.listSpacerH() - this.statusBarH })
      .layoutWeight(1)
      .onAppear(() => {
        if (this.selectedChannel === '热榜') {
          this.hotVm.load();
        }
      })
    }
  }

  @Builder
  HotFeed() {
    Stack({ alignContent: Alignment.TopStart }) {
      Refresh({
        refreshing: this.hotRefreshing,
        builder: (): void => { this.FeedRefreshHeader(); }
      }) {
        this.HotTopicList()
      }
      .onRefreshing(() => { this.handleHotRefresh(true); })
      .onTouch((event: TouchEvent) => {
        if (event.type === TouchType.Down) {
          this.touchDownAtMs = Date.now();
        }
      })
      .onStateChange((state: RefreshStatus) => { this.handleRefreshState(state); })
      .refreshOffset(REFRESH_OFFSET_VP)
      this.FeedRefreshOverlay('热榜')
    }
    .layoutWeight(1)
  }

  /** 热榜不分页：网页首页一次返回 30 条，按响应数组原顺序展示。 */
  @Builder
  HotTopicList() {
    List({ space: 10, scroller: this.hotScroller }) {
      ListItem() {
        Column().height(this.listSpacerH())
      }
      ListItem() {
        Row() {
          Text('热议话题')
            .fontSize(19)
            .fontWeight(FontWeight.Bold)
            .fontColor(AppTheme.TEXT_MAIN)
            .layoutWeight(1)
          Text(`共 ${this.hotVm.items.length} 条`)
            .fontSize(12)
            .fontColor(AppTheme.TEXT_MUTED)
        }
        .width('100%')
        .padding({ left: 4, right: 4, top: 2, bottom: 4 })
      }
      ForEach(this.hotVm.items, (item: HotTopicItem, index: number) => {
        ListItem() {
          this.HotTopicCard(item, index)
        }
      }, (item: HotTopicItem) => `${item.id}`)
      ListItem() {
        Text('已显示全部话题')
          .fontSize(12)
          .fontColor(AppTheme.TEXT_MUTED)
          .width('100%')
          .height(AppTheme.BAR_TOTAL_H)
          .textAlign(TextAlign.Center)
      }
    }
    .width('100%')
    .height('100%')
    .padding({ left: 14, right: 14 })
    .scrollBar(BarState.Off)
    .onScrollIndex((first: number) => {
      this.hotFirstIndex = first;
    })
    .onReachEnd((): void => {
      // 热榜不分页，但撞底回弹同样不该把收起的导航栏弹回来。
      this.latchEndEdge();
    })
    .onDidScroll((offset: number, state: ScrollState) => {
      this.trackStatusBarScroll('热榜', offset, state);
    })
    .onReachStart(() => {
      if (this.selectedChannel === '热榜') {
        if (this.topFogVisible) { this.topFogVisible = false; }
        this.restoreStatusBar();
      }
    })
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Down) {
        this.resetScrollGesture();
      }
    })
  }

  @Builder
  HotTopicCard(item: HotTopicItem, index: number) {
    Row({ space: 12 }) {
      Text(`${index + 1}`)
        .fontSize(21)
        .fontWeight(FontWeight.Bold)
        .fontFeature('"tnum" 1')
        .fontColor(index < 3 ? AppTheme.ACCENT : AppTheme.TEXT_MUTED)
        .width(28)
        .textAlign(TextAlign.Center)
      Column({ space: 8 }) {
        Text(item.name)
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor(AppTheme.TEXT_MAIN)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(hotDiscussLabel(item.discussCount))
          .fontSize(12)
          .fontFeature('"tnum" 1')
          .fontColor(AppTheme.TEXT_SUB)
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      if (item.imageUrl.length > 0) {
        Image(item.imageUrl)
          .width(72)
          .height(62)
          .borderRadius(9)
          .objectFit(ImageFit.Cover)
      }
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 13, bottom: 13 })
    .borderRadius(AppTheme.CARD_RADIUS)
    .backgroundColor(AppTheme.CARD)
    .onClick(() => {
      NavigationService.openHotTopic({ topicId: item.id, topicName: item.name });
    })
  }

  @Builder
  ThreadCard(item: ThreadBrief) {
    ThreadPreviewCard({
      tid: item.tid,
      cardMode: this.feedGridMetrics().cardMode,
      multiColumn: this.feedGridMetrics().columns > 1,
      maxMediaHeightVp: this.feedMaxMediaHeightVp(),
      contentWidthHint: this.feedGridMetrics().columns > 1
        ? Math.max(160, this.feedGridMetrics().cardWidthVp - ThreadCardLayout.SIDE_PADDING * 2)
        : this.feedContentWidth(),
      authorName: item.authorName, authorAvatar: item.authorAvatar,
      forumName: this.forumOf(item), forumAvatar: item.sourceForumAvatar,
      forumAvatarRevision: item.avatarStamp,
      postedTime: this.stablePostedTime(item),
      title: item.title, summary: item.summary,
      isHelp: item.isHelp,
      litType: materialAdapter.ambientLightEnabled()
        ? this.cardLitType
        : hdsEffect.PointLightIlluminatedType.NONE,
      images: this.stableCardImages(item),
      isTop: this.vm.mode.length > 0 && item.isTop,
      isGood: this.vm.mode.length > 0 && item.isGood,
      agreeCount: item.agreeCount, replyCount: item.replyCount,
      shareCount: item.shareCount,
      onToggleLike: (): void => {
        void this.cardActions.toggleLike(this.getUIContext().getHostContext() as common.UIAbilityContext,
          item.tid, item.agreeCount).then((reason: string): void => {
            if (reason.length > 0) { this.getUIContext().getPromptAction().showToast({ message: reason }); }
          });
      },
      onOpenComments: (): void => { NavigationService.openThreadDetail({ tid: item.tid, targetPid: item.targetPid, forumName: this.forumOf(item), replyCount: item.replyCount, openComments: item.targetPid <= 0 }); },
      onShare: (): void => {
        const thumb: string = item.coverImage.length > 0 ? item.coverImage : (item.images.length > 0 ? item.images[0] : '');
        void this.cardActions.share(this.getUIContext().getHostContext() as common.UIAbilityContext,
          item.tid, item.title, buildCardShareMeta(this.forumOf(item), item.summary, item.authorName, thumb))
          .then((reason: string): void => {
            if (reason.length > 0) { this.getUIContext().getPromptAction().showToast({ message: reason }); }
          });
      },
      menu: this.stableCardMenu(item),
      canOpenAuthor: item.authorId > 0 || item.authorAvatar.length > 0,
      canOpenForum: this.forumOf(item).length > 0,
      onOpenAuthor: (): void => {
        openUserByIdentity(item.authorId, item.authorAvatar, item.authorName, this.getUIContext());
      },
      onOpenForum: (): void => { this.openForumPage(this.forumOf(item)); },
      onOpenThread: (): void => {
        // 保留来源吧名兜底：详情响应的 forum 可能为空。
        NavigationService.openThreadDetail({ tid: item.tid, targetPid: item.targetPid, replyCount: item.replyCount,
          forumName: this.forumOf(item) });
      },
      onOpenImage: (index: number): void => {
        this.openFeedImages(item.images.length > 0 ? item.images : [item.coverImage], index);
      }
    })
    .reuse({
      reuseId: (): string => threadReuseId(
        this.feedGridMetrics().cardMode,
        item.images.length > 0 ? item.images.length : (item.coverImage.length > 0 ? 1 : 0),
        item.video !== undefined
      )
    })
  }

  @Builder
  StatusView(text: string) {
    PageState({ fillRemaining: true, message: text, loading: this.vm.loading && !this.vm.loadedOnce })
      .padding({ top: this.listSpacerH() - this.statusBarH }).layoutWeight(1)
  }

  @Builder
  ErrorView(text: string) {
    PageState({ fillRemaining: true, title: '加载失败', message: text, actionLabel: '重试',
      onAction: (): void => { this.retryCurrent(); } })
      .padding({ top: this.listSpacerH() - this.statusBarH }).layoutWeight(1)
  }
}
