/**
 * 首页「关注」频道：我关注的吧列表、单吧签到与一键签到、进吧与吧广场入口。
 * 关系与签到态读 `ForumStateStore`；本视图只负责下拉刷新、前后台刷新与列表渲染。
 */
import { HdsNavigation, HdsNavigationTitleMode } from '@kit.UIDesignKit';
import { PageState } from './PageState';
import { FollowChanges, followChanges } from '../viewmodel/FollowActionVM';
import { ForumStateChanges, forumStateChanges } from '../viewmodel/ForumStateStore';

import { common } from '@kit.AbilityKit';
import { LengthMetrics, promptAction, router } from '@kit.ArkUI';
import { FollowVM } from '../viewmodel/FollowVM';
import { RecentForumsVM } from '../viewmodel/RecentForumsVM';
import { ForumActionButton } from './ForumActionButton';
import { GlassCircleButton } from './GlassCircleButton';
import { ForumLevelBadge } from './ForumLevelBadge';
import { FollowForumItem } from '../model/FollowForum';
import { FollowForumDataSource, followForumRowId } from '../model/FollowForumDataSource';
import { ListDataSource } from '../model/ListDataSource';
import { displayForumName, RecentForumItem, splitRecentTwoRows } from '../model/RecentForums';
import { authSession, AuthSession } from '../auth/AuthSession';
import { LoginEmptyView } from './LoginEmptyView';
import { ForumAvatarImage, forumAvatarRadius } from './ForumAvatarImage';
import { BrowseHistoryChanges, browseHistoryChanges } from '../utils/BrowseHistory';
import { AppTheme } from '../theme/Theme';
import { CardSurfaceStyle } from '../common/appearance/CardSurfaceStyle';
import { FONT_SCALE_MAX_DISPLAY } from '../common/appearance/FontSizeScale';
import { STATUS_BAR_FALLBACK_VP, readStatusBarVp } from '../utils/SafeArea';
import { NavigationService } from '../navigation/AppNavigation';
import { SignStrategyStore, signStrategyStore } from '../common/appearance/SignStrategyStore';
import {
  FOLLOW_LAYOUT_CAPSULE, FOLLOW_LAYOUT_CARD, FOLLOW_LAYOUT_LIST, FOLLOW_SORT_LEVEL, FOLLOW_SORT_NAME,
  FollowLayoutStore, followLayoutStore
} from '../common/appearance/FollowLayoutStore';
import { MaterialSlot } from '../common/material/MaterialConfig';
import { materialManager } from '../common/material/MaterialManager';
import { motionConfig, motionGeometryId, popupMotion } from '../common/appearance/MotionPolicy';
import { haptics } from '../common/appearance/Haptics';
import { topBarBlurStore } from '../common/appearance/TopBarBlurStore';
import { buildHdsTitleBarBlurStyle } from '../common/appearance/TopBarBlurStyleBuilder';
import { TopBarFogScrim, isTopFogTriggered } from './TopBarBlurScrim';
import { themeModeStore } from '../common/appearance/ThemeModeStore';
import { ForegroundRefresh, foregroundRefresh } from '../viewmodel/ForegroundRefresh';
import { PullRefreshHeader, PULL_REFRESH_OFFSET } from './RefreshSpinner';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { UiLayout } from '../common/appearance/UiLayout';

const FOLLOW_NAV_BAR_HEIGHT: number = 56;
const RECENT_AVATAR_SIZE: number = 44;
const RECENT_AVATAR_COMPACT_SIZE: number = 38;
const RECENT_TILE_WIDTH: number = 58;
const RECENT_TILE_COMPACT_WIDTH: number = 52;
const CAPSULE_AVATAR_SIZE: number = 22;
const CAPSULE_LEVEL_SIZE: number = 18;
const LAYOUT_TAB_W: number = 42;
const LAYOUT_TAB_H: number = 26;

function followAvatarTransitionId(item: FollowForumItem): string {
  const key: string = item.fid > 0 ? `${item.fid}` : item.fname;
  return key.length > 0 ? motionGeometryId(`follow-forum-avatar-${key}`) : '';
}

function recentAvatarTransitionId(forumName: string): string {
  return forumName.length > 0 ? motionGeometryId(`recent-forum-avatar-${forumName}`) : '';
}

@ComponentV2
export struct FollowView {
  @Param active: boolean = true;
  @Local foreground: ForegroundRefresh = foregroundRefresh;
  private foregroundRevision: number = foregroundRefresh.revision;
  private foregroundRefreshPending: boolean = false;
  private foregroundExperiencePending: boolean = false;
  private foregroundAccount: string = '';
  @Local refreshing: boolean = false;
  @Local pullRefreshDragging: boolean = false;
  private overDragLatched: boolean = false;
  private navStack: NavPathStack = new NavPathStack();
  private listScroller: ListScroller = new ListScroller();
  @Local private topFogVisible: boolean = false;

  private syncTopFog(): void {
    const next: boolean = isTopFogTriggered(this.listScroller);
    if (next !== this.topFogVisible) {
      this.topFogVisible = next;
    }
  }
  private recentScroller: Scroller = new Scroller();
  private refreshGestureId: number = 0;
  private consumedRefreshGestureId: number = -1;
  private refreshSequence: number = 0;

  private headerHeight(): number {
    return this.statusBarH + FOLLOW_NAV_BAR_HEIGHT;
  }

  private resetPullRefresh(): void {
    this.refreshSequence++;
    this.refreshing = false;
    this.pullRefreshDragging = false;
    this.overDragLatched = false;
    this.consumedRefreshGestureId = -1;
  }

  private handleRefreshTouch(event: TouchEvent): void {
    if (event.type === TouchType.Down) { this.refreshGestureId++; }
  }

  private releaseRefreshAnimation(): void {
    if (this.refreshing) { return; }
    // 原生组件可能在同一手势结束后重放回调；主动复位动画而不重复请求。
    const sequence: number = this.refreshSequence;
    this.refreshing = true;
    setTimeout((): void => {
      if (sequence === this.refreshSequence) { this.refreshing = false; }
    }, 0);
  }

  private async refreshForums(fromGesture: boolean = false): Promise<void> {
    if (fromGesture && this.consumedRefreshGestureId === this.refreshGestureId) {
      this.releaseRefreshAnimation();
      return;
    }
    if (fromGesture) { this.consumedRefreshGestureId = this.refreshGestureId; }
    if (!this.active || !authSession.isLoggedIn() || this.vm.loading || this.vm.signingAll ||
      this.vm.signingFname.length > 0) {
      if (fromGesture) { this.releaseRefreshAnimation(); }
      return;
    }
    const sequence: number = ++this.refreshSequence;
    this.refreshing = true;
    // 与回前台一致：列表完成后只强制核对当前可见吧的签到、等级与连签信息。
    this.foregroundExperiencePending = true;
    try {
      void this.recentVm.load(this.hostContext());
      await this.vm.load(this.hostContext(), true);
    } finally {
      if (sequence === this.refreshSequence) { this.refreshing = false; }
    }
  }

  @Monitor('foreground.revision', 'active')
  onForegroundRefresh(): void {
    if (!this.active) {
      this.wasActive = false;
      this.cancelLayoutTransition();
      this.navTransitioning = true;
      this.clearNavTransitionTimer();
      this.sortMenuOpen = false;
      this.clearTransitionDefer();
      this.foregroundRefreshPending = false; this.foregroundExperiencePending = false;
      this.resetPullRefresh();
      return;
    }
    this.cancelLayoutTransition();
    if (!this.wasActive) {
      this.wasActive = true;
      this.scheduleNavTransitionEnd(450);
      this.deferForTransition(550);
    }
    if (this.foregroundRevision === this.foreground.revision) { return; }
    this.foregroundRevision = this.foreground.revision;
    this.foregroundAccount = authSession.forumCacheSessionKey();
    this.foregroundRefreshPending = true;
    this.applyForegroundRefresh();
  }

  @Monitor('vm.loading', 'vm.signingAll', 'vm.signingFname')
  applyForegroundRefresh(): void {
    if (!this.foregroundRefreshPending || !this.active || this.vm.loading || this.vm.signingAll ||
      this.vm.signingFname.length > 0) { return; }
    this.foregroundRefreshPending = false;
    if (this.foregroundAccount.length === 0 || this.foregroundAccount !== authSession.forumCacheSessionKey()) { return; }
    this.foregroundExperiencePending = true;
    hilog.info(0x0000, 'ForegroundRefresh', 'follow requested revision=%{public}d', this.foregroundRevision);
    void this.vm.load(this.hostContext(), true);
  }

  @Local private changes: FollowChanges = followChanges;
  @Local private states: ForumStateChanges = forumStateChanges;
  @Local private historyChanges: BrowseHistoryChanges = browseHistoryChanges;
  private historyRevision: number = browseHistoryChanges.revision;
  /** 吧页/吧资料签到成功后无需重读列表：按身份状态就地校正今天的签到标记。 */
  @Monitor('states.signRevision')
  syncSignFromStore(): void { this.vm.syncFromStore(); }
  @Monitor('historyChanges.revision', 'active')
  syncRecentForums(): void {
    if (this.historyRevision === this.historyChanges.revision) { return; }
    if (!this.active) {
      // 后台先静默重排（不消费 revision），回前台仍是完整加载，顺序不会滞后到"回来才补上"。
      void this.recentVm.load(this.hostContext(), true);
      return;
    }
    if (this.transitionDeferring) { return; }
    this.historyRevision = this.historyChanges.revision;
    void this.recentVm.load(this.hostContext());
  }
  private relationshipRefreshPending: boolean = false;
  private visibleForums: Map<number, FollowForumItem> = new Map();
  private visibleStartIndex: number = -1;
  private visibleEndIndex: number = -1;
  private forumSource: FollowForumDataSource = new FollowForumDataSource();
  private cardRowSource: ListDataSource<FollowForumItem[]> = new ListDataSource<FollowForumItem[]>();
  @Local private capsuleForums: FollowForumItem[] = [];
  @Local private listScrolling: boolean = false;
  /** 推入/返回子页或切 Tab 转场期间暂撤行内按钮实时材质，避免双页叠加 20+ 次 TakeSnapshot 拖垮转场帧率。 */
  @Local private transitionDeferring: boolean = false;
  private wasActive: boolean = true;
  private transitionDeferTimer: number = -1;
  private deferForTransition(durationMs: number): void {
    this.transitionDeferring = true;
    if (this.transitionDeferTimer >= 0) { clearTimeout(this.transitionDeferTimer); }
    this.transitionDeferTimer = setTimeout((): void => {
      this.transitionDeferTimer = -1;
      this.transitionDeferring = false;
      if (this.active && this.historyRevision !== this.historyChanges.revision) {
        this.historyRevision = this.historyChanges.revision;
        void this.recentVm.load(this.hostContext());
      }
    }, durationMs);
  }
  private clearTransitionDefer(): void {
    if (this.transitionDeferTimer >= 0) {
      clearTimeout(this.transitionDeferTimer);
      this.transitionDeferTimer = -1;
    }
    this.transitionDeferring = false;
  }
  /** 进出子页转场期间给进吧页内容层开启离屏缓存，避免双页视差滑动时每帧重复光栅化底层列表。 */
  @Local private navTransitioning: boolean = false;
  private navTransitionTimer: number = -1;
  private clearNavTransitionTimer(): void {
    if (this.navTransitionTimer >= 0) {
      clearTimeout(this.navTransitionTimer);
      this.navTransitionTimer = -1;
    }
  }
  private scheduleNavTransitionEnd(durationMs: number): void {
    this.navTransitioning = true;
    this.clearNavTransitionTimer();
    this.navTransitionTimer = setTimeout((): void => {
      this.navTransitionTimer = -1;
      this.navTransitioning = false;
    }, durationMs);
  }
  /** 仅在切换布局动画期间临时挂载首屏共享元素锚点，平时与进出吧页转场期间保持关闭，避免跨页几何扫描与同帧重绘卡顿。 */
  @Local private layoutTransitionActive: boolean = false;
  /** 布局切换动画期间临时将 List cachedCount 置 0，避免 LazyForEach 预创建离屏行参与 geometryTransition 导致头像卡在左上角。 */
  @Local private layoutTransitioning: boolean = false;
  private layoutTransitionEpoch: number = 0;
  private layoutTransitionStartTimer: number = -1;
  private cancelLayoutTransition(): void {
    this.layoutTransitionEpoch++;
    if (this.layoutTransitionStartTimer >= 0) {
      clearTimeout(this.layoutTransitionStartTimer);
      this.layoutTransitionStartTimer = -1;
    }
    this.layoutTransitioning = false;
    this.layoutTransitionActive = false;
  }
  @Local private selectedLayoutIndex: number = 0;
  @Local private sortMenuOpen: boolean = false;
  private sortMenuVisible: boolean = false;
  private layoutToIndex(layout: number): number {
    if (layout === FOLLOW_LAYOUT_CARD) { return 1; }
    if (layout === FOLLOW_LAYOUT_CAPSULE) { return 2; }
    return 0;
  }
  @Monitor('layoutStore.layout')
  syncSelectedLayoutIndex(): void {
    this.selectedLayoutIndex = this.layoutToIndex(this.layoutStore.layout);
  }
  private readonly handleOpenForum: (fname: string) => void = (fname: string): void => {
    if (fname.length === 0) { return; }
    this.cancelLayoutTransition();
    this.navTransitioning = true;
    this.clearNavTransitionTimer();
    NavigationService.openForum({ forumName: fname });
  };
  private readonly handleSignTapBound: (target: FollowForumItem) => void = (target: FollowForumItem): void => {
    this.handleSignTap(target);
  };
  private compareForumName(a: string, b: string): number {
    try {
      return a.localeCompare(b, 'zh-Hans-CN');
    } catch (_) {
      return a.localeCompare(b);
    }
  }
  private sortedForums(): FollowForumItem[] {
    const copy: FollowForumItem[] = this.vm.forums.slice();
    const field: number = this.layoutStore.sortField;
    const asc: boolean = this.layoutStore.sortAscending;
    copy.sort((a: FollowForumItem, b: FollowForumItem): number => {
      if (field === FOLLOW_SORT_NAME) {
        const nameDiff: number = this.compareForumName(a.fname, b.fname);
        if (nameDiff !== 0) {
          return asc ? nameDiff : -nameDiff;
        }
        return b.level - a.level;
      }
      const levelDiff: number = a.level - b.level;
      if (levelDiff !== 0) {
        return asc ? levelDiff : -levelDiff;
      }
      return this.compareForumName(a.fname, b.fname);
    });
    return copy;
  }
  @Monitor('vm.forums', 'layoutStore.sortField', 'layoutStore.sortAscending')
  private syncForumSource(): void {
    const ordered: FollowForumItem[] = this.sortedForums();
    const changed: boolean = this.forumSource.sync(ordered);
    if (changed || this.capsuleForums.length !== ordered.length) {
      this.capsuleForums = this.forumSource.snapshot();
    }
    // 复用 forumSource 的稳定 @ObservedV2 实例；不能改传 ordered，否则签到原地 applyFrom 后卡片仍持旧副本不刷新。
    this.cardRowSource.sync(
      this.buildCardRowPairs(this.capsuleForums),
      (pair: FollowForumItem[]): string => pair.map((it: FollowForumItem): string => followForumRowId(it)).join('|')
    );
  }
  @Monitor('changes.forums')
  refreshRelationships(): void {
    this.relationshipRefreshPending = true;
    this.applyRelationshipRefresh();
  }
  @Monitor('vm.loading')
  applyRelationshipRefresh(): void {
    if (this.vm.loading) { return; }
    this.recentVm.syncKnownAvatars(this.vm.forums);
    const force: boolean = this.active && this.foregroundExperiencePending;
    this.foregroundExperiencePending = false;
    if (!this.layoutStore.isCapsule) {
      if (this.visibleStartIndex >= 0) {
        this.syncVisibleForums();
      }
      for (const item of this.vm.forums) {
        if (this.active && this.visibleForums.has(item.fid)) { this.vm.ensureExperience(this.hostContext(), item, force); }
      }
    }
    if (!this.relationshipRefreshPending) { return; }
    this.relationshipRefreshPending = false;
    this.vm.load(this.hostContext(), true);
  }
  /** 悬浮底栏实际遮挡高度；尾部占位让最后一行能滚到导航上方。 */
  @Param bottomBarOcclusion: number = 0;
  @Local vm: FollowVM = new FollowVM();
  @Local recentVm: RecentForumsVM = new RecentForumsVM();
  @Local auth: AuthSession = authSession;
  @Local signStrategy: SignStrategyStore = signStrategyStore;
  @Local layoutStore: FollowLayoutStore = followLayoutStore;
  private account: string = authSession.forumCacheSessionKey();
  @Monitor('auth.snapshot')
  onAccountChanged(): void {
    const account: string = authSession.forumCacheSessionKey();
    if (account === this.account) { return; }
    this.account = account;
    this.resetPullRefresh();
    this.foregroundExperiencePending = false;
    this.listScrolling = false;
    this.visibleStartIndex = -1;
    this.visibleEndIndex = -1;
    this.visibleForums.clear();
    void this.recentVm.load(this.hostContext());
    void this.vm.load(this.hostContext());
  }
  /** 状态栏高度（vp），见 SafeArea.ets */
  @Local statusBarH: number = STATUS_BAR_FALLBACK_VP;

  aboutToAppear(): void {
    const context: common.UIAbilityContext =
      this.getUIContext().getHostContext() as common.UIAbilityContext;
    readStatusBarVp(context).then((vp: number) => {
      this.statusBarH = vp;
    }).catch(() => {
      // 拿不到就保持兜底值
    });
    this.wasActive = this.active;
    this.layoutTransitionActive = false;
    this.historyRevision = this.historyChanges.revision;
    this.selectedLayoutIndex = this.layoutToIndex(this.layoutStore.layout);
    void this.layoutStore.load(context);
    void this.recentVm.load(context);
    // 切回先显示缓存，过期后台刷新；跨日不复用昨天的签到标记。
    this.vm.load(context);
    this.syncForumSource();
  }

  private hostContext(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }
  aboutToDisappear(): void {
    this.listScrolling = false;
    this.cancelLayoutTransition();
    this.clearNavTransitionTimer();
    this.navTransitioning = false;
    this.sortMenuOpen = false;
    this.clearTransitionDefer();
    this.resetPullRefresh();
    this.vm.dispose();
    this.recentVm.dispose();
  }

  build() {
    HdsNavigation(this.navStack) {
      Stack({ alignContent: Alignment.Top }) {
        Column() {
          this.FollowContent()
        }
        .width('100%')
        .height('100%')
        .backgroundColor(AppTheme.BG)
        .renderGroup(this.navTransitioning)

        TopBarFogScrim({
          visible: this.topFogVisible,
          coreHeight: this.headerHeight(),
          hdsPaired: true
        })
      }
      .width('100%')
      .height('100%')
      .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM],
        [LayoutSafeAreaEdge.TOP, LayoutSafeAreaEdge.BOTTOM])
    }
    .titleBar({
      style: buildHdsTitleBarBlurStyle(topBarBlurStore.snapshot(), true),
      content: {
        stackBuilder: (): void => { this.FollowNavBar(); }
      }
    })
    .titleMode(HdsNavigationTitleMode.MINI)
    .hideBackButton(true)
    .hideTitleBar(false)
    .systemBarStyle(
      { statusBarContentColor: AppTheme.statusBarColor(themeModeStore.isDark) },
      { statusBarContentColor: AppTheme.statusBarColor(themeModeStore.isDark) }
    )
    .mode(NavigationMode.Stack)
    .bindToScrollable([this.listScroller])
    .width('100%')
    .height('100%')
  }

  @Builder
  FollowNavBar() {
    Column() {
      Row({ space: 12 }) {
        Text('进吧')
          .fontSize(UiLayout.ROOT_TITLE)
          .maxFontScale(FONT_SCALE_MAX_DISPLAY)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppTheme.TEXT_MAIN)
          .layoutWeight(1)
        this.HeaderActions()
      }
      .width('100%')
      .height(FOLLOW_NAV_BAR_HEIGHT)
      .margin({ top: this.statusBarH })
      .padding({ left: UiLayout.PAGE_GUTTER, right: UiLayout.PAGE_GUTTER })
      .alignItems(VerticalAlign.Center)
      .clip(false)
      .onClick((): void => {})
    }
    .width('100%')
    .height('100%')
    .alignItems(HorizontalAlign.Start)
    .clip(false)
    .onClick((): void => {})
  }

  @Builder
  PullHeader() {
    PullRefreshHeader({ inset: this.headerHeight(), active: this.refreshing || this.pullRefreshDragging })
  }

  @Builder
  ForumSquareEntry() {
    Stack() {
      GlassCircleButton({ symbol: $r('sys.symbol.compass'), diameter: 40, iconSize: 22,
        iconWeight: FontWeight.Regular, accessibilityLabel: '吧广场',
        onTap: (): void => { this.deferForTransition(800); NavigationService.openForumSquare(); } })
        .id('follow-square-entry')
    }
    .margin(4)
    .onClick((): void => {})
  }

  @Builder
  FollowContent() {
    if (!authSession.snapshot.isLoggedIn()) {
      if (this.recentVm.forums.length > 0) {
        this.GuestFollowList()
      } else {
        // 未登录且无本地足迹：沿用 Index 原空态的引导组件（登录返回后切 Tab 重建自然刷新）
        LoginEmptyView({
          icon: $r('app.media.icon_follow'),
          title: '关注列表是空的',
          subtitle: '登录后可查看关注的吧；关注吧的帖子在首页关注频道查看',
          onLogin: (): void => {
            void this.getUIContext().getRouter().pushUrl({ url: 'pages/Login' });
          }
        })
        .padding({ top: this.headerHeight() })
        .layoutWeight(1)
      }
    } else {
      Refresh({ refreshing: this.refreshing, builder: (): void => { this.PullHeader(); } }) {
        this.FollowPage()
      }
      .width('100%').layoutWeight(1)
      .refreshOffset(PULL_REFRESH_OFFSET)
      .pullToRefresh(!this.vm.loading && !this.vm.signingAll && this.vm.signingFname.length === 0)
      .onStateChange((state: RefreshStatus): void => {
        this.pullRefreshDragging = state === RefreshStatus.Drag || state === RefreshStatus.OverDrag;
        if (state === RefreshStatus.OverDrag) {
          if (!this.overDragLatched) {
            this.overDragLatched = true;
            haptics.refreshThreshold();
          }
        } else {
          this.overDragLatched = false;
        }
      })
      .onTouch((event: TouchEvent): void => { this.handleRefreshTouch(event); })
      .onRefreshing((): void => { void this.refreshForums(true); })
      .id('follow-refresh')
    }
  }

  private allSigned(): boolean {
    return this.vm.forums.length > 0 && this.vm.forums.every((item: FollowForumItem): boolean =>
      item.signKnown && item.isSigned);
  }

  private signAllDisabled(): boolean {
    return this.vm.signingAll || this.vm.loading || this.vm.signingFname.length > 0 ||
      this.vm.forums.length === 0 || this.allSigned();
  }

  private signAll(): void {
    if (this.signAllDisabled()) { return; }
    this.vm.signInAll(this.hostContext()).then((message: string) => {
      if (message.length > 0) { this.getUIContext().getPromptAction().showToast({ message, duration: 2400 }); }
    });
  }

  @Builder
  SignAllProgress() {
    LoadingProgress().width(20).height(20).color(AppTheme.TEXT_SUB)
  }

  private selectLayout(layout: number): void {
    const targetIndex: number = this.layoutToIndex(layout);
    if (this.layoutStore.layout === layout && this.selectedLayoutIndex === targetIndex) { return; }
    this.selectedLayoutIndex = targetIndex;
    this.visibleStartIndex = -1;
    this.visibleEndIndex = -1;
    this.visibleForums.clear();
    if (motionConfig.isOff) {
      this.cancelLayoutTransition();
      void this.layoutStore.setLayout(layout, this.hostContext());
      return;
    }
    const epoch: number = ++this.layoutTransitionEpoch;
    if (this.layoutTransitionStartTimer >= 0) {
      clearTimeout(this.layoutTransitionStartTimer);
      this.layoutTransitionStartTimer = -1;
    }
    this.layoutTransitionActive = true;
    this.layoutTransitioning = true;
    // 先让旧布局首屏头像挂载 geometryTransition 锚点，下一帧再触发布局切换动画，保证共享元素配对成功；动画结束后自动卸载锚点。
    this.layoutTransitionStartTimer = setTimeout((): void => {
      this.layoutTransitionStartTimer = -1;
      if (epoch !== this.layoutTransitionEpoch || !this.active) { return; }
      const param: AnimateParam = motionConfig.standardParam();
      param.onFinish = (): void => {
        if (epoch === this.layoutTransitionEpoch) {
          this.layoutTransitioning = false;
          this.layoutTransitionActive = false;
        }
      };
      motionConfig.animate(this.getUIContext(), param, (): void => {
        void this.layoutStore.setLayout(layout, this.hostContext());
      });
    }, 16);
  }

  private selectSort(field: number): void {
    this.sortMenuOpen = false;
    let nextAsc: boolean;
    if (this.layoutStore.sortField === field) {
      nextAsc = !this.layoutStore.sortAscending;
    } else {
      nextAsc = field === FOLLOW_SORT_NAME;
    }
    void this.layoutStore.setSort(field, nextAsc, this.hostContext());
  }

  private sortLevelIcon(): Resource {
    if (this.layoutStore.sortField === FOLLOW_SORT_LEVEL && this.layoutStore.sortAscending) {
      return $r('sys.symbol.text_and_arrow_up');
    }
    return $r('sys.symbol.text_and_arrow_down');
  }

  private sortNameIcon(): Resource {
    if (this.layoutStore.sortField === FOLLOW_SORT_NAME && !this.layoutStore.sortAscending) {
      return $r('sys.symbol.text_and_arrow_up');
    }
    return $r('sys.symbol.text_and_arrow_down');
  }

  private buildCardRowPairs(items: FollowForumItem[]): FollowForumItem[][] {
    const pairs: FollowForumItem[][] = [];
    for (let i: number = 0; i < items.length; i += 2) {
      if (i + 1 < items.length) {
        pairs.push([items[i], items[i + 1]]);
      } else {
        pairs.push([items[i]]);
      }
    }
    return pairs;
  }

  @Builder
  SortMenuRow(icon: Resource, label: string, selected: boolean) {
    Row({ space: 8 }) {
      SymbolGlyph(icon)
        .fontSize(16)
        .maxFontScale(1)
        .fontColor([selected ? AppTheme.ACCENT_DARK : AppTheme.TEXT_SUB])
      Text(label)
        .fontSize(14.5)
        .fontWeight(selected ? FontWeight.Medium : FontWeight.Regular)
        .fontColor(selected ? AppTheme.ACCENT_DARK : AppTheme.TEXT_MAIN)
        .layoutWeight(1)
      if (selected) {
        SymbolGlyph($r('sys.symbol.checkmark'))
          .fontSize(16)
          .maxFontScale(1)
          .fontColor([AppTheme.ACCENT])
      }
    }
    .width('100%')
    .constraintSize({ minHeight: 44 })
    .padding({ left: 14, right: 14, top: 8, bottom: 8 })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  SortMenu() {
    Menu() {
      MenuItem(this.SortMenuRow(this.sortLevelIcon(), '按等级', this.layoutStore.sortField === FOLLOW_SORT_LEVEL))
        .padding(0)
        .onClick((): void => { this.selectSort(FOLLOW_SORT_LEVEL); })
      MenuItem(this.SortMenuRow(this.sortNameIcon(), '按名称', this.layoutStore.sortField === FOLLOW_SORT_NAME))
        .padding(0)
        .onClick((): void => { this.selectSort(FOLLOW_SORT_NAME); })
    }
    .width(164)
    .radius(16)
    .menuItemDivider({
      strokeWidth: LengthMetrics.vp(0.5),
      color: AppTheme.DIVIDER,
      startMargin: LengthMetrics.vp(14),
      endMargin: LengthMetrics.vp(14)
    })
  }

  @Builder
  SortToggleEntry() {
    Stack() {
      GlassCircleButton({
        symbol: $r('sys.symbol.swap'),
        diameter: 40, iconSize: 21, iconWeight: FontWeight.Regular,
        accessibilityLabel: '排序方式',
        onTap: (): void => { this.sortMenuOpen = !this.sortMenuOpen; }
      })
        .id('follow-sort-toggle')
    }
    .margin(4)
    .onClick((): void => {})
    .bindMenu(this.sortMenuOpen, this.SortMenu, {
      placement: Placement.BottomRight,
      enableArrow: false,
      mask: false,
      borderRadius: 16,
      targetSpace: LengthMetrics.vp(8),
      systemMaterial: materialManager.officialOf(MaterialSlot.SHEET),
      transition: popupMotion(),
      onAppear: (): void => { this.sortMenuVisible = true; },
      onDisappear: (): void => {
        const wasVisible: boolean = this.sortMenuVisible;
        this.sortMenuVisible = false;
        if (wasVisible && this.sortMenuOpen) {
          this.sortMenuOpen = false;
        }
      }
    })
  }

  /** 顶栏圆形动作保持同尺寸；列表单吧签到仍沿用小型胶囊。 */
  @Builder
  HeaderActions() {
    Row({ space: 4 }) {
      this.ForumSquareEntry()
      if (authSession.snapshot.isLoggedIn()) {
        this.SortToggleEntry()
        Stack() {
          GlassCircleButton({
            symbol: this.allSigned() ? $r('sys.symbol.checkmark') : $r('sys.symbol.calendar'),
            diameter: 40, iconSize: 22, iconWeight: FontWeight.Regular,
            useCustomIcon: this.vm.signingAll, customIcon: (): void => { this.SignAllProgress(); },
            accessibilityLabel: this.vm.signingAll ? '正在签到' :
              (this.allSigned() ? '所有关注的吧已签到' :
                (this.signStrategy.strategy === 2 ? '混合签到' : (this.signStrategy.strategy === 1 ? '官方批量签到' : '一键签到'))),
            onTap: (): void => { this.signAll(); }
          }).id('follow-sign-all').enabled(!this.signAllDisabled())
            .opacity(this.signAllDisabled() && !this.vm.signingAll ? 0.5 : 1)
        }
        .margin(4)
        .onClick((): void => {})
      }
    }
    .id('follow-header-actions')
    .onClick((): void => {})
  }

  @Builder
  SectionHeader(title: string, showLayoutSwitch: boolean = false) {
    Row({ space: 8 }) {
      Text(title)
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor(AppTheme.TEXT_SUB)
        .layoutWeight(1)

      if (showLayoutSwitch) {
        Stack({ alignContent: Alignment.Start }) {
          Row()
            .width(LAYOUT_TAB_W)
            .height(LAYOUT_TAB_H)
            .borderRadius(12)
            .backgroundColor(AppTheme.CARD)
            .shadow(CardSurfaceStyle.subtleShadow())
            .translate({ x: this.selectedLayoutIndex * LAYOUT_TAB_W })
            .animation(motionConfig.responsiveParam())
          Row() {
            this.LayoutSwitchTab('列表', FOLLOW_LAYOUT_LIST, 0)
            this.LayoutSwitchTab('卡片', FOLLOW_LAYOUT_CARD, 1)
            this.LayoutSwitchTab('胶囊', FOLLOW_LAYOUT_CAPSULE, 2)
          }
          .alignItems(VerticalAlign.Center)
        }
        .padding(2)
        .borderRadius(14)
        .backgroundColor(AppTheme.SURFACE_MUTED)
      }
    }
    .width('100%')
    .padding({
      left: 20,
      right: UiLayout.PAGE_GUTTER,
      top: showLayoutSwitch ? (this.layoutStore.compact ? 4 : 6) : (this.layoutStore.compact ? 6 : 10),
      bottom: this.layoutStore.compact ? 5 : 7
    })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  LayoutSwitchTab(label: string, target: number, tabIndex: number) {
    Text(label)
      .width(LAYOUT_TAB_W)
      .height(LAYOUT_TAB_H)
      .textAlign(TextAlign.Center)
      .fontSize(11.5)
      .fontWeight(this.selectedLayoutIndex === tabIndex ? FontWeight.Medium : FontWeight.Regular)
      .fontColor(this.selectedLayoutIndex === tabIndex ? AppTheme.TEXT_MAIN : AppTheme.TEXT_MUTED)
      .onClick((): void => { this.selectLayout(target); })
  }

  @Builder
  RecentForumTile(item: RecentForumItem) {
    Column({ space: this.layoutStore.compact ? 4 : 5 }) {
      ForumAvatarImage({
        url: item.avatar,
        forumName: item.forumName,
        avatarSize: this.layoutStore.compact ? RECENT_AVATAR_COMPACT_SIZE : RECENT_AVATAR_SIZE,
        radius: forumAvatarRadius(this.layoutStore.compact ? RECENT_AVATAR_COMPACT_SIZE : RECENT_AVATAR_SIZE),
        onLoadError: (): void => {
          void this.recentVm.retryAvatar(this.hostContext(), item.forumName);
        }
      })
        .geometryTransition(this.layoutTransitionActive ? recentAvatarTransitionId(item.forumName) : '',
          { follow: true })
      Text(displayForumName(item.forumName))
        .fontSize(this.layoutStore.compact ? 11 : 12)
        .fontColor(AppTheme.TEXT_MAIN)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .textAlign(TextAlign.Center)
        .width('100%')
    }
    .width(this.layoutStore.compact ? RECENT_TILE_COMPACT_WIDTH : RECENT_TILE_WIDTH)
    .alignItems(HorizontalAlign.Center)
    .accessibilityGroup(true)
    .accessibilityText(`进入${displayForumName(item.forumName)}`)
    .onClick((): void => {
      this.handleOpenForum(item.forumName);
    })
  }

  private findFollowedForum(forumName: string): FollowForumItem | undefined {
    for (let i: number = 0; i < this.capsuleForums.length; i++) {
      if (this.capsuleForums[i].fname === forumName) {
        return this.capsuleForums[i];
      }
    }
    return undefined;
  }

  private recentCapsuleItem(recent: RecentForumItem): FollowForumItem {
    const followed: FollowForumItem | undefined = this.findFollowedForum(recent.forumName);
    if (followed !== undefined) {
      return followed;
    }
    const item: FollowForumItem = new FollowForumItem();
    item.fname = recent.forumName;
    item.avatar = recent.avatar;
    return item;
  }

  private recentCapsuleKey(recent: RecentForumItem): string {
    const followed: FollowForumItem | undefined = this.findFollowedForum(recent.forumName);
    const fid: number = followed !== undefined ? followed.fid : 0;
    return `${recent.forumName}-${recent.avatar}-${fid}`;
  }

  @Builder
  RecentCapsuleRow(items: RecentForumItem[]) {
    Row({ space: 8 }) {
      ForEach(items, (item: RecentForumItem) => {
        FollowForumCapsule({
          item: this.recentCapsuleItem(item),
          fallbackAvatar: item.avatar,
          flowMargin: false,
          maxCapsuleWidth: 220,
          avatarTransitionId: this.layoutTransitionActive ? recentAvatarTransitionId(item.forumName) : '',
          onAvatarError: (): void => {
            void this.recentVm.retryAvatar(this.hostContext(), item.forumName);
          },
          onOpenForum: this.handleOpenForum
        })
      }, (item: RecentForumItem): string => this.recentCapsuleKey(item))
    }
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  RecentForumsSection() {
    Column() {
      this.SectionHeader('我的足迹')
      Scroll(this.recentScroller) {
        if (this.layoutStore.isCapsule) {
          Column({ space: this.layoutStore.compact ? 6 : 8 }) {
            this.RecentCapsuleRow(splitRecentTwoRows(this.recentVm.forums)[0])
            if (splitRecentTwoRows(this.recentVm.forums)[1].length > 0) {
              this.RecentCapsuleRow(splitRecentTwoRows(this.recentVm.forums)[1])
            }
          }
          .padding({ left: UiLayout.PAGE_GUTTER, right: UiLayout.PAGE_GUTTER, top: 0, bottom: 2 })
          .alignItems(HorizontalAlign.Start)
        } else {
          Row({ space: this.layoutStore.compact ? 6 : 8 }) {
            ForEach(this.recentVm.forums, (item: RecentForumItem) => {
              this.RecentForumTile(item)
            }, (item: RecentForumItem): string => `${item.forumName}-${item.avatar}`)
          }
          .padding({ left: UiLayout.PAGE_GUTTER, right: UiLayout.PAGE_GUTTER, top: 2, bottom: 4 })
          .alignItems(VerticalAlign.Top)
        }
      }
      .width('100%')
      .align(Alignment.TopStart)
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .id('follow-recent-list')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  GuestFollowList() {
    List({ space: 0, scroller: this.listScroller }) {
      ListItem() {
        Row().width('100%').height(this.headerHeight())
      }
      .accessibilityLevel('no')
      .hitTestBehavior(HitTestMode.None)
      if (this.layoutStore.showRecentForums && this.recentVm.forums.length > 0) {
        ListItem() {
          this.RecentForumsSection()
        }.id('follow-guest-recent-section')
      }
      ListItem() {
        this.SectionHeader('我的关注')
      }.id('follow-guest-section-title')
      ListItem() {
        LoginEmptyView({
          icon: $r('app.media.icon_follow'),
          title: '关注列表是空的',
          subtitle: '登录后可查看关注的吧；关注吧的帖子在首页关注频道查看',
          onLogin: (): void => {
            void this.getUIContext().getRouter().pushUrl({ url: 'pages/Login' });
          }
        })
      }
      ListItem() {
        Column().width('100%').height(this.bottomBarOcclusion)
          .accessibilityLevel('no').hitTestBehavior(HitTestMode.None)
      }.id('follow-guest-bottom-occlusion')
    }
    .width('100%')
    .layoutWeight(1)
    .clip(true)
    .scrollBar(BarState.Off)
    .onDidScroll((): void => { this.syncTopFog(); })
    .onReachStart((): void => { if (this.topFogVisible) { this.topFogVisible = false; } })
  }

  @Builder
  FollowPage() {
    Column() {
      this.FollowList()
    }
    .width('100%')
    .height('100%')
  }

  private forumStartIndex(): number {
    let idx: number = 1;
    if (this.layoutStore.showRecentForums && this.recentVm.forums.length > 0) { idx++; }
    idx++;
    if (this.vm.errorText.length > 0) { idx++; }
    return idx;
  }

  private syncVisibleForums(): void {
    if (this.layoutStore.isCapsule || this.visibleStartIndex < 0 || this.visibleEndIndex < 0) {
      this.visibleForums.clear();
      return;
    }
    const ordered: FollowForumItem[] = this.capsuleForums;
    const total: number = ordered.length;
    const startIdx: number = this.forumStartIndex();
    if (total === 0 || this.visibleEndIndex < startIdx) {
      this.visibleForums.clear();
      return;
    }
    this.visibleForums.clear();
    if (this.layoutStore.isCard) {
      const rowCount: number = Math.ceil(total / 2);
      if (this.visibleStartIndex >= startIdx + rowCount) { return; }
      const firstRow: number = Math.max(0, this.visibleStartIndex - startIdx);
      const lastRow: number = Math.min(rowCount - 1, this.visibleEndIndex - startIdx);
      for (let r: number = firstRow; r <= lastRow; r++) {
        const leftIdx: number = r * 2;
        if (leftIdx < total) {
          this.visibleForums.set(ordered[leftIdx].fid, ordered[leftIdx]);
        }
        const rightIdx: number = leftIdx + 1;
        if (rightIdx < total) {
          this.visibleForums.set(ordered[rightIdx].fid, ordered[rightIdx]);
        }
      }
      return;
    }
    if (this.visibleStartIndex >= startIdx + total) { return; }
    const first: number = Math.max(0, this.visibleStartIndex - startIdx);
    const last: number = Math.min(total - 1, this.visibleEndIndex - startIdx);
    for (let i: number = first; i <= last && i < total; i++) {
      const row: FollowForumItem = ordered[i];
      this.visibleForums.set(row.fid, row);
    }
  }

  private updateVisibleForums(start: VisibleListContentInfo, end: VisibleListContentInfo): void {
    if (this.layoutStore.isCapsule) {
      this.visibleStartIndex = -1;
      this.visibleEndIndex = -1;
      this.visibleForums.clear();
      return;
    }
    this.visibleStartIndex = start.index;
    this.visibleEndIndex = end.index;
    if (this.listScrolling) { return; }
    this.syncVisibleForums();
    this.ensureVisibleExperiences(false);
  }

  private ensureVisibleExperiences(force: boolean): void {
    if (!this.active || this.vm.loading) { return; }
    this.visibleForums.forEach((row: FollowForumItem): void => {
      this.vm.ensureExperience(this.hostContext(), row, force);
    });
  }

  private handleSignTap(item: FollowForumItem): void {
    if (!item.signKnown) { void this.refreshForums(); return; }
    // 写操作防连点在 VM 内部（signingFname 占位）；结果用 toast 反馈
    this.vm.signIn(this.hostContext(), item).then((message: string) => {
      if (message.length > 0) {
        this.getUIContext().getPromptAction().showToast({ message: message, duration: 2000 });
      }
    });
  }

  @Builder
  FollowCapsuleFlow() {
    Flex({ wrap: FlexWrap.Wrap }) {
      ForEach(this.capsuleForums, (item: FollowForumItem, index: number) => {
        FollowForumCapsule({
          item: item,
          signingAll: this.vm.signingAll,
          cascadeIndex: index,
          avatarTransitionId: this.layoutTransitionActive && index < 12 ? followAvatarTransitionId(item) : '',
          onOpenForum: this.handleOpenForum
        })
      }, (item: FollowForumItem): string => followForumRowId(item))
    }
    .width('100%')
    .padding({ left: UiLayout.PAGE_GUTTER, right: UiLayout.PAGE_GUTTER, top: 2 })
    .transition(motionConfig.transition(
      TransitionEffect.OPACITY.animation(motionConfig.fadeParam(220, 120))))
  }

  @Builder
  FollowList() {
    List({ space: 0, scroller: this.listScroller }) {
      ListItem() {
        Row().width('100%').height(this.headerHeight())
      }
      .accessibilityLevel('no')
      .hitTestBehavior(HitTestMode.None)
      if (this.layoutStore.showRecentForums && this.recentVm.forums.length > 0) {
        ListItem() {
          this.RecentForumsSection()
        }.id('follow-recent-section')
      }
      ListItem() {
        this.SectionHeader('我的关注', true)
      }.id('follow-section-title')
      if (this.vm.loading && !this.vm.loadedOnce) {
        ListItem() {
          PageState({ loading: true, message: '正在加载关注的吧…' })
        }
      } else if (this.vm.forums.length === 0 && this.vm.errorText.length > 0) {
        ListItem() {
          PageState({ title: '加载失败', message: this.vm.errorText, actionLabel: '重试',
            onAction: (): void => { void this.refreshForums(); } })
        }
      } else if (this.vm.forums.length === 0) {
        ListItem() {
          PageState({ message: '还没有关注任何吧' })
        }
      } else {
        if (this.vm.errorText.length > 0) {
          ListItem() {
            PageState({ compact: true, message: '更新失败，正在显示上次数据', actionLabel: '重试',
              onAction: (): void => { void this.refreshForums(); } })
          }
        }
        if (this.layoutStore.isCapsule) {
          ListItem() {
            this.FollowCapsuleFlow()
          }.id('follow-capsule-flow')
        } else if (this.layoutStore.isCard) {
          LazyForEach(this.cardRowSource, (pair: FollowForumItem[], rowIndex: number) => {
            ListItem() {
              Row({ space: this.layoutStore.compact ? 8 : 10 }) {
                FollowForumCard({
                  item: pair[0],
                  transitionActive: this.layoutTransitionActive && (rowIndex * 2) < 12,
                  onOpenForum: this.handleOpenForum
                })
                  .layoutWeight(1)
                if (pair.length > 1) {
                  FollowForumCard({
                    item: pair[1],
                    transitionActive: this.layoutTransitionActive && (rowIndex * 2 + 1) < 12,
                    onOpenForum: this.handleOpenForum
                  })
                    .layoutWeight(1)
                } else {
                  Blank().layoutWeight(1)
                }
              }
              .width('100%')
              .padding({ left: UiLayout.PAGE_GUTTER, right: UiLayout.PAGE_GUTTER,
                top: rowIndex === 0 ? 0 : (this.layoutStore.compact ? 8 : 10) })
            }
          }, (pair: FollowForumItem[]): string => pair.map((it: FollowForumItem): string => followForumRowId(it)).join('|'))
        } else {
          LazyForEach(this.forumSource, (item: FollowForumItem, index: number) => {
            ListItem() {
              FollowForumRow({
                item: item,
                compact: this.layoutStore.compact,
                transitionActive: this.layoutTransitionActive && index < 12,
                isFirst: index === 0,
                signingFname: this.vm.signingFname,
                vmLoading: this.vm.loading,
                signingAll: this.vm.signingAll,
                cascadeIndex: index,
                onOpenForum: this.handleOpenForum,
                onSignTap: this.handleSignTapBound
              })
            }
          }, (item: FollowForumItem): string => followForumRowId(item))
        }
      }
      ListItem() {
        Column().width('100%').height(this.bottomBarOcclusion)
          .accessibilityLevel('no').hitTestBehavior(HitTestMode.None)
      }.id('follow-bottom-occlusion')
    }
    .width('100%')
    .layoutWeight(1)
    .clip(true)
    .scrollBar(BarState.Off)
    .cachedCount(this.layoutTransitioning ? 0 : 6)
    .onScrollStart((): void => { this.listScrolling = true; })
    .onScrollStop((): void => {
      this.listScrolling = false;
      this.syncVisibleForums();
      this.ensureVisibleExperiences(false);
    })
    .onScrollVisibleContentChange((start: VisibleListContentInfo, end: VisibleListContentInfo): void => {
      this.updateVisibleForums(start, end);
    })
    .onDidScroll((): void => { this.syncTopFog(); })
    .onReachStart((): void => { if (this.topFogVisible) { this.topFogVisible = false; } })
  }

}

@ComponentV2
export struct FollowForumRow {
  @Param @Require item: FollowForumItem;
  @Param compact: boolean = false;
  @Param transitionActive: boolean = false;
  @Param isFirst: boolean = false;
  @Param signingFname: string = '';
  @Param vmLoading: boolean = false;
  @Param signingAll: boolean = false;
  @Param cascadeIndex: number = 0;
  @Event onOpenForum: (fname: string) => void = (_fname: string): void => {};
  @Event onSignTap: (item: FollowForumItem) => void = (_item: FollowForumItem): void => {};
  private readonly handleSignButtonTap: () => void = (): void => { this.onSignTap(this.item); };
  private readonly handleRowClick: () => void = (): void => { this.onOpenForum(this.item.fname); };

  /** 进行中只用按钮内的转圈表示，文案保持稳定状态，不加「…中…」字样。 */
  private signLabel(): string {
    if (this.signingFname === this.item.fname) { return '签到'; }
    if (!this.item.signKnown) { return '重试'; }
    return this.item.isSigned ? '已签到' : '签到';
  }

  private signCascadeDelay(): number {
    return this.signingAll ? Math.min(this.cascadeIndex, 12) * 38 : 0;
  }

  private signCascadeAnimParam(): AnimateParam {
    const param: AnimateParam = motionConfig.responsiveParam();
    if (!motionConfig.isOff) {
      param.delay = this.signCascadeDelay();
    }
    return param;
  }

  build() {
    Column() {
      Row({ space: this.compact ? 9 : 10 }) {
        ForumAvatarImage({ url: this.item.avatar, forumName: this.item.fname,
          avatarSize: this.compact ? 34 : 40, radius: (this.compact ? 34 : 40) * 14 / 64 })
          .geometryTransition(this.transitionActive ? followAvatarTransitionId(this.item) : '', { follow: true })

        Column({ space: this.compact ? 2 : 3 }) {
          Text(displayForumName(this.item.fname))
            .fontSize(this.compact ? 14.5 : 15.5)
            .fontWeight(FontWeight.Medium)
            .fontColor(AppTheme.TEXT_MAIN)
            .maxLines(this.compact ? 1 : 2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })

          ForumLevelBadge({ level: this.item.level, levelName: this.item.levelName })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        Row() {
          ForumActionButton({
            label: this.signLabel(),
            actionSymbol: $r('sys.symbol.calendar'),
            showActionSymbol: false,
            minTouchHeight: this.compact ? 34 : 44,
            useMaterial: false,
            busy: this.signingFname === this.item.fname || (!this.item.signKnown && this.vmLoading),
            completed: this.item.signKnown && this.item.isSigned,
            retry: !this.item.signKnown && !this.vmLoading,
            disabled: (this.item.signKnown && this.item.isSigned) || this.vmLoading || this.signingAll ||
              this.signingFname.length > 0,
            accessibilityLabel: `${this.item.fname}，${this.signLabel()}`,
            onTap: this.handleSignButtonTap
          })
        }
        .scale(this.signingAll && !(this.item.signKnown && this.item.isSigned)
          ? { x: 0.96, y: 0.96 } : { x: 1, y: 1 })
        .opacity(this.signingAll && !(this.item.signKnown && this.item.isSigned) ? 0.78 : 1)
        .animation(this.signCascadeAnimParam())
      }
      .width('100%')
      .padding({ left: 14, right: 14, top: this.compact ? 7 : 10, bottom: this.compact ? 7 : 10 })
      .alignItems(VerticalAlign.Center)
      .backgroundColor(AppTheme.CARD)
      .borderRadius(16)
      .clip(true)
      .onClick(this.handleRowClick)
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: this.isFirst ? 0 : (this.compact ? 8 : 10) })
  }
}

@ComponentV2
export struct FollowForumCard {
  @Param @Require item: FollowForumItem;
  @Param transitionActive: boolean = false;
  @Event onOpenForum: (fname: string) => void = (_fname: string): void => {};
  private readonly handleCardClick: () => void = (): void => { this.onOpenForum(this.item.fname); };

  build() {
    Row({ space: 10 }) {
      ForumAvatarImage({ url: this.item.avatar, forumName: this.item.fname,
        avatarSize: 38, radius: 38 * 14 / 64 })
        .geometryTransition(this.transitionActive ? followAvatarTransitionId(this.item) : '', { follow: true })
      Column({ space: 4 }) {
        Text(displayForumName(this.item.fname))
          .fontSize(14.5)
          .fontWeight(FontWeight.Medium)
          .fontColor(AppTheme.TEXT_MAIN)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Row({ space: 5 }) {
          ForumLevelBadge({ level: this.item.level, levelName: this.item.levelName }).flexShrink(1)
          if (this.item.signKnown && this.item.isSigned) {
            SymbolGlyph($r('sys.symbol.checkmark_circle_fill'))
              .fontSize(15).maxFontScale(1)
              .fontColor([AppTheme.FOLLOW_LEVEL_SIGNED_BG])
              .flexShrink(0)
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
    }
    .width('100%')
    .padding(12)
    .alignItems(VerticalAlign.Center)
    .borderRadius(16)
    .backgroundColor(AppTheme.CARD)
    .onClick(this.handleCardClick)
  }
}

@ComponentV2
export struct FollowForumCapsule {
  @Param @Require item: FollowForumItem;
  @Param fallbackAvatar: string = '';
  @Param flowMargin: boolean = true;
  @Param maxCapsuleWidth: Length = '100%';
  @Param avatarTransitionId: string = '';
  @Param signingAll: boolean = false;
  @Param cascadeIndex: number = 0;
  @Event onAvatarError: () => void = (): void => {};
  @Event onOpenForum: (fname: string) => void = (_fname: string): void => {};

  private signed(): boolean {
    return this.item.signKnown && this.item.isSigned;
  }

  private avatarUrl(): string {
    return this.item.avatar.length > 0 ? this.item.avatar : this.fallbackAvatar;
  }

  private capsuleA11yLabel(): string {
    const name: string = displayForumName(this.item.fname);
    if (this.item.level <= 0) {
      return `进入${name}`;
    }
    const signPart: string = this.signed() ? '，已签到' : '，未签到';
    return `${name}，${this.item.level}级${signPart}`;
  }

  private signCascadeAnimParam(): AnimateParam {
    const param: AnimateParam = motionConfig.responsiveParam();
    if (!motionConfig.isOff) {
      param.delay = this.signingAll ? Math.min(this.cascadeIndex, 12) * 38 : 0;
    }
    return param;
  }

  build() {
    Row({ space: 6 }) {
      ForumAvatarImage({
        url: this.avatarUrl(),
        forumName: this.item.fname,
        avatarSize: CAPSULE_AVATAR_SIZE,
        radius: CAPSULE_AVATAR_SIZE / 2,
        onLoadError: (): void => { this.onAvatarError(); }
      })
        .geometryTransition(this.avatarTransitionId, { follow: true })
      Text(displayForumName(this.item.fname))
        .fontSize(14)
        .fontColor(AppTheme.TEXT_MAIN)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .flexShrink(1)
      if (this.item.level > 0) {
        Text(`${this.item.level}`)
          .fontSize(10)
          .maxFontScale(1)
          .fontWeight(FontWeight.Bold)
          .fontColor(Color.White)
          .fontFeature('"tnum" 1')
          .textAlign(TextAlign.Center)
          .width(CAPSULE_LEVEL_SIZE)
          .height(CAPSULE_LEVEL_SIZE)
          .borderRadius(CAPSULE_LEVEL_SIZE / 2)
          .backgroundColor(this.signed() ? AppTheme.FOLLOW_LEVEL_SIGNED_BG : AppTheme.FOLLOW_LEVEL_UNSIGNED_BG)
          .scale(this.signingAll && !this.signed() ? { x: 0.92, y: 0.92 } : { x: 1, y: 1 })
          .animation(this.signCascadeAnimParam())
          .flexShrink(0)
      }
    }
    .constraintSize({ maxWidth: this.maxCapsuleWidth, minHeight: 32 })
    .padding({ left: 6, right: 8, top: 5, bottom: 5 })
    .borderRadius(999)
    .backgroundColor(AppTheme.CARD)
    .alignItems(VerticalAlign.Center)
    .margin(this.flowMargin ? { right: 8, bottom: 10 } : 0)
    .accessibilityGroup(true)
    .accessibilityText(this.capsuleA11yLabel())
    .onClick((): void => { this.onOpenForum(this.item.fname); })
  }
}
