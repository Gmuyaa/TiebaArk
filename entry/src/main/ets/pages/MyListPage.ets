import { motionEdgeEffect } from '../common/appearance/MotionPolicy';
import { haptics } from '../common/appearance/Haptics';
import { PageState, ListFooter } from '../components/PageState';
import { PullRefreshHeader, PULL_REFRESH_OFFSET } from '../components/RefreshSpinner';
/** 浏览历史、收藏、回复与帖子列表页面，共用列表布局与对应 VM。 */

import { common } from '@kit.AbilityKit';
import { accessibility } from '@kit.AccessibilityKit';
import { image } from '@kit.ImageKit';
import { ContainerReader, Size, UIUtils, promptAction } from '@kit.ArkUI';
import { HdsNavDestination } from '@kit.UIDesignKit';
import { authSession } from '../auth/AuthSession';
import { AppTheme } from '../theme/Theme';
import { UiLayout } from '../common/appearance/UiLayout';
import { topBarBlurStore } from '../common/appearance/TopBarBlurStore';
import { buildHdsTitleBarBlurStyle } from '../common/appearance/TopBarBlurStyleBuilder';
import { TopBarFogScrim, isTopFogTriggered } from '../components/TopBarBlurScrim';
import { themeModeStore } from '../common/appearance/ThemeModeStore';
import { windowBreakpoint } from '../common/appearance/WindowBreakpointStore';
import {
  FEED_CONTAINER_BREAKPOINTS, FeedGridMetrics, containerFeedContentWidthVp, containerReadingMaxCapVp,
  containerReadingMaxWidth, maxFeedMediaHeightVp, resolveContainerWidthVp, resolveFeedGridMetrics
} from '../common/appearance/ContainerLayout';
import { FeedAnchorGuard, threadReuseId } from '../model/FeedHeightEstimator';
import { syncFeedWaterFlowSections } from '../components/FeedWaterFlowHelper';
import { PageHeader } from '../components/PageHeader';
import { GlassCircleButton } from '../components/GlassCircleButton';
import { GlassPillButton } from '../components/GlassPillButton';
import { GlassToast } from '../components/GlassToast';
import { MaterialSlot } from '../common/material/MaterialConfig';
import { ForumAvatarImage } from '../components/ForumAvatarImage';
import { MyListItem, MyListVM, kindTitle, parseKind } from '../viewmodel/MyListVM';
import { STATUS_BAR_FALLBACK_VP, readStatusBarVp } from '../utils/SafeArea';
import { MyListParams, NavigationService } from '../navigation/AppNavigation';
import { PostContentInline } from '../components/PostContentInline';
import { PostLikeButton } from '../components/PostLikeButton';
import { ThreadCardLayout } from '../common/appearance/ThreadCardLayout';
import { feedCardStyleStore } from '../common/appearance/FeedCardStyleStore';
import { visualThemeStore } from '../common/appearance/VisualThemeStore';
import { openContentPiece } from '../navigation/ContentNavigation';
import { ContentPiece, portraitUrl } from '../model/ThreadDetail';
import { ThreadPreviewCard } from '../components/ThreadPreviewCard';
import { FeedListCardShell } from '../components/FeedListCardShell';
import {
  ImageLoadPolicy, ImageQuality, ViewerImage, feedPreviewSource, isGifFeedImage, viewerImagesForFeed
} from '../model/ImageLoadPolicy';
import { ImageLoadStore, imageLoadStore } from '../common/appearance/ImageLoadStore';
import { feedImageInfo } from '../model/HomeFeedPresentation';
import {
  StaticGifFrameResult, loadStaticGifFrameWithMeta, releaseStaticGifFrame
} from '../utils/StaticGifFrame';
import { ImageViewer } from '../components/ImageViewer';
import { closeImageTransition } from '../components/ImageTransition';
import { ThreadCardActionsVM, buildCardShareMeta } from '../viewmodel/ThreadCardActionsVM';
import { contentDeletionRevision } from '../viewmodel/ContentDeletionRevision';
import { MyListItemDataSource, MyListRow, myListRowKey } from '../model/MyListItemDataSource';
import { ListDataSource } from '../model/ListDataSource';

/** 已删除帖子的左下角提示（标题同色灰显，见 `CardItem`） */
const DELETED_LABEL: string = '该帖子已被删除';
/** 发帖时选了「个人主页不可见」的标签，与官方「我的帖子」右上角一致 */
const HIDE_FROM_PROFILE_LABEL: string = '主页不可见';
const FAVORITE_ACTION_INSET: number = 84;

@ComponentV2
export struct MyListPage {
  @Local pullRefreshDragging: boolean = false;
  @Local private topFogVisible: boolean = false;
  private historyScroller: ListScroller = new ListScroller();
  private favScroller: ListScroller = new ListScroller();
  private replyScroller: ListScroller = new ListScroller();
  private threadRefreshHapticFired: boolean = false;
  private favRefreshHapticFired: boolean = false;
  private replyRefreshHapticFired: boolean = false;
  /** PageMap 注入的路由参数，唯一定义见 navigation/AppNavigation.ets 的 MyListParams */
  @Param routeParams: MyListParams | undefined = undefined;
  @Local vm: MyListVM = new MyListVM();
  @Local statusBarH: number = STATUS_BAR_FALLBACK_VP;
  @Local refreshing: boolean = false;
  @Local viewerImages: string[] = [];
  @Local viewerItems: ViewerImage[] = [];
  @Local viewerIndex: number = 0;
  @Local favoriteResult: string = '';
  private favoriteResultTimer: number = -1;
  /** 收藏列表的 LazyForEach 数据源（吧头像逐条上屏只重建那一行，见 model/MyListItemDataSource） */
  @Local favSource: MyListItemDataSource = new MyListItemDataSource();
  @Local listSource: ListDataSource<MyListItem> = new ListDataSource<MyListItem>();
  private cardActions: ThreadCardActionsVM = new ThreadCardActionsVM();
  private deletionRevision: number = contentDeletionRevision();
  @Local pageVisible: boolean = false;
  @Local private containerSize: Size = { width: 0, height: 0 };
  @Local private containerWidthBp: WidthBreakpoint = WidthBreakpoint.WIDTH_SM;

  private myListItemKey(item: MyListItem): string {
    if (this.vm.kind === 'reply') {
      return `${item.key}-${item.forumName}-${item.forumAvatar}-${item.originAuthorName}-${item.originAuthorAvatar}-${item.originContent}-${item.originPid}-${item.originAgreeCount}-${item.myAgreeCount}-${item.coverUrl}-${item.meta}`;
    }
    if (this.vm.kind === 'thread') {
      return `${item.tid}-${item.forumAvatar}-${item.hideFromProfile}`;
    }
    return `${item.tid}-${item.title}-${item.content}-${item.coverUrl}-${item.forumAvatar}-${item.meta}-${item.isDeleted}-${item.hideFromProfile}-${item.dateHeader}-${item.dateHeaderFirst}`;
  }

  private myListItemId(item: MyListItem): string {
    return this.vm.kind === 'reply' ? item.key : String(item.tid);
  }

  /**
   * `vm.items` 一变就推给 LazyForEach 数据源。收藏页的三种变化都走这里：首屏/刷新（整表重建）、
   * 触底翻页（尾部追加）、吧头像逐条补到（只重建那一行）—— `Repeat` 在前两种上就不重建，
   * 这正是收藏页"头像不刷新"的根因，详见 model/MyListItemDataSource.ets 文件头。
   */
  @Monitor('vm.items')
  syncFavoriteSource(): void {
    this.favSource.sync(this.vm.items);
    this.listSource.sync(this.vm.items,
      (item: MyListItem): string => this.myListItemKey(item),
      (item: MyListItem): string => this.myListItemId(item));
  }

  @Monitor('vm.loading', 'vm.loadingMore', 'vm.threadPendingTid', 'vm.removing', 'pageVisible')
  refreshAfterDeletion(): void {
    if (!this.pageVisible || this.vm.loading || this.vm.loadingMore || this.vm.threadPendingTid > 0 ||
      this.vm.removing || this.deletionRevision === contentDeletionRevision()) { return; }
    this.deletionRevision = contentDeletionRevision();
    void this.vm.load(this.hostContext());
  }
  private showActionResult(message: string): void {
    if (message.length > 0) { this.getUIContext().getPromptAction().showToast({ message }); }
  }

  private threadMenu(item: MyListItem): MenuElement[] {
    const owner: string = this.vm.threadActionOwner();
    const action: 'hide' | 'show' = item.hideFromProfile ? 'show' : 'hide';
    return [
      { value: item.hideFromProfile ? '设为主页可见' : '设为主页不可见', action: (): void => {
        void this.vm.manageThread(this.hostContext(), item, owner, action)
          .then((message: string): void => { this.showActionResult(message); });
      } },
      { value: '删除', action: (): void => { this.confirmDeleteThread(item, owner); } }
    ];
  }

  private confirmDeleteThread(item: MyListItem, owner: string): void {
    if (this.vm.threadPendingTid > 0) { return; }
    this.getUIContext().getPromptAction().showDialog({
      title: '删除帖子',
      message: item.title.length > 0 ? `确定删除“${item.title}”？删除后无法恢复。` : '确定删除这条帖子？删除后无法恢复。',
      buttons: [{ text: '取消', color: AppTheme.TEXT_SUB }, { text: '删除', color: AppTheme.DANGER_TEXT }]
    }).then((result) => {
      if (result.index === 1) {
        void this.vm.manageThread(this.hostContext(), item, owner, 'delete')
          .then((message: string): void => { this.showActionResult(message); });
      }
    }).catch(() => {});
  }

  aboutToAppear(): void {

    const kind: string | undefined = this.routeParams?.kind;
    if (kind !== undefined) {
      this.vm.kind = parseKind(kind);
    }
    const context: common.UIAbilityContext =
      this.getUIContext().getHostContext() as common.UIAbilityContext;
    readStatusBarVp(context).then((vp: number) => {
      this.statusBarH = vp;
    }).catch(() => {
      // 保持兜底值
    });
    this.vm.load(context);
  }

  private hostContext(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  aboutToDisappear(): void {
    this.clearFavoriteResult();
    this.vm.dispose();
  }

  private clearFavoriteResult(): void {
    clearTimeout(this.favoriteResultTimer);
    this.favoriteResultTimer = -1;
    this.favoriteResult = '';
  }

  private showFavoriteResult(message: string): void {
    if (message.length === 0) { return; }
    this.clearFavoriteResult();
    this.favoriteResult = message;
    this.favoriteResultTimer = setTimeout((): void => {
      this.favoriteResultTimer = -1;
      this.favoriteResult = '';
    }, message.length <= 12 ? 2000 : 3500);
    if (accessibility.isOpenAccessibilitySync()) {
      const event = new accessibility.EventInfo('announceForAccessibilityNotInterrupt',
        this.hostContext().abilityInfo.bundleName, 'common');
      event.textAnnouncedForAccessibility = message;
      void accessibility.sendAccessibilityEvent(event).catch(() => {});
    }
  }

  private confirmRemoveFavorites(): void {
    if (!this.canRemoveFavorites()) { return; }
    const confirmed: number[] = this.vm.selected.slice();
    const confirmedOwner: string = this.vm.selectionOwner();
    this.getUIContext().getPromptAction().showDialog({
      title: '取消收藏',
      message: `将取消选中的 ${confirmed.length} 条收藏。`,
      buttons: [{ text: '取消', color: AppTheme.TEXT_SUB }, { text: '取消收藏', color: AppTheme.DANGER_TEXT }]
    }).then(async (result): Promise<void> => {
      if (result.index === 1) {
        this.showFavoriteResult(await this.vm.removeSelected(this.hostContext(), confirmed, confirmedOwner));
      }
    }).catch(() => {});
  }

  private canRemoveFavorites(): boolean {
    return this.vm.selected.length > 0 && !this.vm.removing &&
      !this.vm.loading && !this.vm.loadingMore;
  }

  private openThread(item: MyListItem): void {
    if (item.tid <= 0) {
      return;
    }
    // 已删除的帖子点进去只会是空详情页 / 加载失败，直接不跳（不给"点了没反应"的入口）
    if (item.isDeleted) {
      this.getUIContext().getPromptAction().showToast({ message: DELETED_LABEL, duration: 1500 });
      return;
    }
    // Shared 单栈：同栈进 ThreadDetail。历史/收藏项没有实时 replyCount，不传（同 SearchResultPage）。

    NavigationService.openThreadDetail({
      tid: item.tid, forumName: item.forumName,
      targetPid: this.vm.kind === 'reply' && item.pid > 0 ? item.pid : undefined,
      targetIsSubPost: this.vm.kind === 'reply' && item.pid > 0 && item.isComment ? true : undefined
    });
  }

  private openOriginalThread(item: MyListItem): void {
    if (item.tid <= 0) {
      return;
    }
    if (item.isDeleted) {
      this.getUIContext().getPromptAction().showToast({ message: DELETED_LABEL, duration: 1500 });
      return;
    }
    NavigationService.openThreadDetail({
      tid: item.tid,
      forumName: item.forumName,
      replyCount: item.replyCount > 0 ? item.replyCount : undefined
    });
  }

  private goBack(): void {
    if (this.vm.managing) { this.vm.toggleManaging(); return; }
    NavigationService.back();
  }

  private headerTitle(): string {
    if (!this.vm.managing) { return kindTitle(this.vm.kind); }
    if (this.vm.stoppingRemoval) { return '正在停止…'; }
    if (this.vm.removing) { return '正在取消收藏…'; }
    return this.vm.selected.length === 0 ? '未选择' : `已选择 ${this.vm.selected.length} 项`;
  }

  /** 吧名展示文本：服务端给的多半不带"吧"字，缺就补上（与参考图一致） */
  private forumLabel(name: string): string {
    return name.endsWith('吧') ? name : `${name}吧`;
  }

  private quoteBgColor(): ResourceColor {
    if (visualThemeStore.isPaper) {
      return AppTheme.SURFACE_MUTED;
    }
    return themeModeStore.isDark ? '#1E2128' : '#F4F5F7';
  }

  private selfAvatarUrl(): string {
    return portraitUrl(authSession.snapshot.portrait, authSession.avatarRevision);
  }

  private favSubtitle(item: MyListItem): string {
    if (item.authorName.length > 0 && item.postedTime.length > 0) {
      return `${item.authorName} · ${item.postedTime}`;
    }
    if (item.authorName.length > 0) {
      return item.authorName;
    }
    return item.postedTime;
  }

  private openForum(item: MyListItem): void {
    if (this.vm.managing) {
      this.vm.toggleSelected(item.tid);
      return;
    }
    const trimmed: string = item.forumName.trim();
    if (trimmed.length === 0) {
      return;
    }
    NavigationService.openForum({ forumName: trimmed });
  }

  private isFullBleed(): boolean {
    return visualThemeStore.isPaper || feedCardStyleStore.isFullBleed;
  }

  private effectiveContainerWidth(): number {
    return resolveContainerWidthVp(this.containerSize.width, windowBreakpoint.widthVp);
  }

  private feedContentWidth(): number {
    const w: number = this.effectiveContainerWidth();
    return containerFeedContentWidthVp(w, containerReadingMaxCapVp(w), this.isFullBleed(), visualThemeStore.isPaper);
  }

  /** 空态文案：五种各不相同，说清"为什么空"而不是笼统的一句"暂无" */
  private emptyText(): string {
    if (this.vm.kind === 'history') {
      return '还没有浏览记录，去看几个帖子就会出现在这里';
    }
    if (this.vm.kind === 'fav') {
      return '还没有收藏的帖子';
    }
    if (this.vm.kind === 'like') {
      return '我的点赞列表暂未接入';
    }
    if (this.vm.kind === 'reply') {
      return '还没有发布过回复';
    }
    return '还没有发布过主题帖';
  }

  @Builder
  HeaderActions() {
    if (this.vm.kind === 'fav' && (this.vm.managing || this.vm.items.length > 0)) {
      if (this.vm.managing) {
        GlassPillButton({ label: this.vm.allLoadedSelected() ? '取消全选' : '全选',
          pillWidth: this.vm.allLoadedSelected() ? 88 : 64,
          active: !this.vm.removing && !this.vm.loading && !this.vm.loadingMore,
          onTap: (): void => { this.vm.selectLoaded(); } })
      } else {
        GlassPillButton({ label: '多选', active: !this.vm.loading && !this.vm.loadingMore,
          onTap: (): void => { this.vm.toggleManaging(); } })
      }
    }

    if (this.vm.kind === 'history' && this.vm.items.length > 0) {
      GlassCircleButton({
        symbol: $r('sys.symbol.trash'),
        iconSize: 20,
        iconWeight: FontWeight.Regular,
        accessibilityLabel: '清空浏览历史',
        onTap: (): void => {
          this.getUIContext().getPromptAction().showDialog({
            title: '清空浏览历史',
            message: '将删除本机的全部浏览记录与进吧足迹，且无法恢复。',
            buttons: [
              { text: '取消', color: AppTheme.TEXT_SUB },
              { text: '清空', color: AppTheme.ACCENT_DARK }
            ]
          }).then((result) => {
            if (result.index === 1) {
              this.vm.clearHistory(this.hostContext());
            }
          }).catch(() => {
            // 用户取消
          });
        }
      })
    }

  }

  private headerTotalHeight(): number {
    return this.statusBarH + UiLayout.HEADER_HEIGHT;
  }

  private syncTopFog(scroller: Scroller): void {
    const next: boolean = isTopFogTriggered(scroller);
    if (next !== this.topFogVisible) {
      this.topFogVisible = next;
    }
  }

  @Builder
  private HdsTopBar() {
    Column() {
      PageHeader({ title: this.headerTitle(),
        closeLabel: this.vm.managing ? (this.vm.removing ? '停止取消收藏' : '退出多选') : '',
        topInset: this.statusBarH,
        onBack: (): void => { this.goBack(); },
        actions: (): void => { this.HeaderActions(); } })
    }
    .width('100%')
    .height('100%')
    .alignItems(HorizontalAlign.Start)
    .clip(false)
    .transition(TransitionEffect.IDENTITY)
  }

  @Builder
  PullHeader() { PullRefreshHeader({ inset: this.headerTotalHeight(), active: this.refreshing || this.pullRefreshDragging }) }

  private handleRefreshState(state: RefreshStatus, fired: boolean): boolean {
    this.pullRefreshDragging = state === RefreshStatus.Drag || state === RefreshStatus.OverDrag;
    if (state === RefreshStatus.OverDrag) {
      if (!fired) {
        haptics.refreshThreshold();
      }
      return true;
    }
    return false;
  }

  build() {

    HdsNavDestination() {
      ContainerReader({
        size: this.containerSize!!,
        widthBreakpoint: this.containerWidthBp!!
      }) {
        Stack({ alignContent: Alignment.Top }) {
        Column() {
        if (this.vm.kind === 'fav') {
          this.FavoritesBody()
        } else if (this.vm.kind === 'reply') {
          this.ReplyBody()
        } else if (this.vm.kind === 'thread') {
          this.ThreadBody()
        } else if (this.vm.loading && !this.vm.loadedOnce) {
          PageState({ fillRemaining: true, loading: true, message: '正在加载…' })
            .padding({ top: this.headerTotalHeight() }).layoutWeight(1)
        } else if (this.vm.errorText.length > 0) {
          PageState({ fillRemaining: true, title: '加载失败', message: this.vm.errorText, actionLabel: '重试',
            onAction: (): void => { void this.vm.load(this.hostContext()); } })
            .padding({ top: this.headerTotalHeight() }).layoutWeight(1)
        } else if (this.vm.items.length === 0) {
          PageState({ fillRemaining: true, message: this.emptyText() })
            .padding({ top: this.headerTotalHeight() }).layoutWeight(1)
        } else {
          List({ space: this.isFullBleed() ? 0 : 12, scroller: this.historyScroller }) {
            LazyForEach(this.listSource, (item: MyListItem) => {
              ListItem() {
                Column() {
                  if (this.vm.kind === 'history' && item.dateHeader.length > 0) {
                    this.HistoryDateHeader(item.dateHeader, item.dateHeaderFirst)
                  }
                  this.CardItem(item)
                }
                .width('100%')
              }
            }, (item: MyListItem) => this.myListItemKey(item))
          }
          .contentStartOffset(this.headerTotalHeight() + (this.isFullBleed() ? 0 : 8))
          .padding({
            left: this.isFullBleed() ? 0 : 12,
            right: this.isFullBleed() ? 0 : 12
          })
          .width('100%')
          .constraintSize({ maxWidth: containerReadingMaxWidth(this.effectiveContainerWidth()) })
          .alignSelf(ItemAlign.Center)
          .layoutWeight(1)
          .cachedCount(3)
          .backgroundColor(AppTheme.BG)
          .edgeEffect(motionEdgeEffect())
          .onDidScroll((): void => { this.syncTopFog(this.historyScroller); })
          .onReachStart((): void => { if (this.topFogVisible) { this.topFogVisible = false; } })
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(AppTheme.BG)

        TopBarFogScrim({
          visible: this.topFogVisible && this.viewerImages.length === 0,
          coreHeight: this.headerTotalHeight(),
          hdsPaired: true
        })
          .position({ x: 0, y: 0 })

        if (this.vm.managing) {
          Row() {
            GlassCircleButton({ symbol: $r('sys.symbol.trash'), iconWeight: FontWeight.Regular,
              accessibilityLabel: '取消所选收藏', diameter: 56, iconSize: 24, slot: MaterialSlot.BOTTOM_BAR,
              onTap: (): void => { this.confirmRemoveFavorites(); } })
              .enabled(this.canRemoveFavorites()).opacity(this.canRemoveFavorites() ? 1 : 0.4)
          }.width('100%').justifyContent(FlexAlign.Center).hitTestBehavior(HitTestMode.Transparent)
            .position({ x: 0, y: '100%' }).translate({ y: -FAVORITE_ACTION_INSET })
        }
        if (this.favoriteResult.length > 0) {
          Column() {
            Blank()
            GlassToast({ message: this.favoriteResult })
          }.width('100%').height('100%').clip(false).hitTestBehavior(HitTestMode.None)
            .padding({ left: 16, right: 16, bottom: this.vm.managing ? FAVORITE_ACTION_INSET + 12 : AppTheme.BAR_SAFE_H + 16 })
        }
        if (this.viewerImages.length > 0) {
          ImageViewer({ imageUrls: this.viewerImages, images: this.viewerItems, initialIndex: this.viewerIndex,
            onClose: (): void => { this.viewerImages = []; this.viewerItems = []; } })
        }
        }.width('100%').height('100%')
        .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.TOP, LayoutSafeAreaEdge.BOTTOM])
      }
      .breakpointConfig({ width: FEED_CONTAINER_BREAKPOINTS })
      .width('100%')
      .height('100%')
    }
    .titleBar({
      style: buildHdsTitleBarBlurStyle(topBarBlurStore.snapshot(), true),
      content: { stackBuilder: (): void => { this.HdsTopBar(); } }
    })
    .hideBackButton(true)
    .hideTitleBar(this.viewerImages.length > 0)
    .bindToScrollable([this.historyScroller, this.favScroller, this.replyScroller, this.threadFlowScroller])
    .systemBarStyle(
      { statusBarContentColor: AppTheme.statusBarColor(this.viewerImages.length > 0 || themeModeStore.isDark) },
      { statusBarContentColor: AppTheme.statusBarColor(this.viewerImages.length > 0 || themeModeStore.isDark) }
    )
    .onShown((): void => { this.pageVisible = true; this.refreshAfterDeletion(); })
    .onHidden((): void => { this.pageVisible = false; this.clearFavoriteResult(); })
    .onBackPressed((): boolean => {
      if (this.viewerImages.length > 0) {
        closeImageTransition(this.getUIContext(), (): void => { this.viewerImages = []; });
        return true;
      }
      if (!this.vm.managing) { return false; }
      this.goBack();
      return true;
    })
  }

  private threadFlowScroller: Scroller = new Scroller();
  private threadSections: WaterFlowSections = UIUtils.makeObserved(new WaterFlowSections());
  private threadAnchor: FeedAnchorGuard = new FeedAnchorGuard();
  private lastThreadColumns: number = 1;

  private threadGridMetrics(): FeedGridMetrics {
    return resolveFeedGridMetrics(this.effectiveContainerWidth(), windowBreakpoint.heightBreakpoint, false);
  }

  private threadMaxMediaHeightVp(): number {
    return maxFeedMediaHeightVp(this.containerSize.height > 0 ? this.containerSize.height : windowBreakpoint.heightVp);
  }

  private syncThreadSections(): void {
    syncFeedWaterFlowSections(this.threadSections, {
      headerCount: 1,
      feedCount: this.vm.items.length,
      footerCount: 0,
      metrics: this.threadGridMetrics(),
      fullBleedSingleColumn: feedCardStyleStore.isFullBleed || visualThemeStore.isPaper
    });
  }

  @Monitor('containerSize', 'vm.items')
  onMyThreadLayoutChanged(): void {
    if (this.vm.kind !== 'thread') {
      return;
    }
    const nextCols: number = this.threadGridMetrics().columns;
    const colsChanged: boolean = nextCols !== this.lastThreadColumns;
    this.lastThreadColumns = nextCols;
    if (colsChanged) {
      const anchor: number = this.threadAnchor.beginTransition();
      this.syncThreadSections();
      setTimeout(() => {
        try {
          if (anchor > 0) {
            this.threadFlowScroller.scrollToIndex(anchor, false, ScrollAlign.START);
          }
        } catch {
          // 静默忽略
        } finally {
          this.threadAnchor.endTransition();
        }
      }, 16);
    } else {
      this.syncThreadSections();
    }
  }

  @Builder
  ThreadBody() {
    Refresh({ refreshing: $$this.refreshing, builder: (): void => { this.PullHeader(); } }) {
      Column() {
        if (this.vm.items.length === 0) {
          PageState({ fillRemaining: true, loading: this.vm.loading,
            title: this.vm.errorText.length > 0 ? '加载失败' : '',
            message: this.vm.loading ? '正在加载…' : (this.vm.errorText || this.emptyText()),
            actionLabel: this.vm.errorText.length > 0 ? '重试' : '',
            onAction: (): void => { void this.vm.load(this.hostContext()); } })
            .padding({ top: this.headerTotalHeight() }).layoutWeight(1)
        } else {
          if (this.vm.errorText.length > 0) {
            PageState({ compact: true, message: this.vm.errorText, actionLabel: '重试',
              onAction: (): void => { void this.vm.load(this.hostContext()); } })
              .margin({ top: this.headerTotalHeight() })
          }
          WaterFlow({
            scroller: this.threadFlowScroller,
            sections: this.threadSections,
            layoutMode: WaterFlowLayoutMode.SLIDING_WINDOW
          }) {
            FlowItem() {
              Row()
                .width('100%')
                .height(this.headerTotalHeight() + (this.threadGridMetrics().columns === 1 && (feedCardStyleStore.isFullBleed || visualThemeStore.isPaper) ? 0 : 8))
                .accessibilityLevel('no')
                .hitTestBehavior(HitTestMode.None)
            }.width('100%')
            LazyForEach(this.listSource, (item: MyListItem) => {
              FlowItem() { this.ThreadCard(item) }
                .width('100%')
                .reuse({
                  reuseId: (): string => threadReuseId(this.threadGridMetrics().cardMode, item.images.length, false)
                })
            }, (item: MyListItem) => this.myListItemKey(item))
          }
          .width('100%')
          .layoutWeight(1)
          .cachedCount(Math.max(3, this.threadGridMetrics().columns * 3))
          .edgeEffect(motionEdgeEffect())
          .onAppear(() => { this.syncThreadSections(); })
          .onDidScroll((): void => { this.syncTopFog(this.threadFlowScroller); })
          .onReachStart((): void => { if (this.topFogVisible) { this.topFogVisible = false; } })
          .onScrollIndex((first: number) => { this.threadAnchor.onScrollIndex(first); })
        }
      }.width('100%').height('100%')
    }.refreshOffset(PULL_REFRESH_OFFSET)
      .onStateChange((state: RefreshStatus) => {
        this.threadRefreshHapticFired = this.handleRefreshState(state, this.threadRefreshHapticFired);
      }).width('100%').layoutWeight(1).onRefreshing(() => {
        this.vm.load(this.hostContext()).finally(() => { this.refreshing = false; });
      })
  }

  @Builder
  ThreadCard(item: MyListItem) {
    ThreadPreviewCard({
      tid: item.tid,
      cardMode: this.threadGridMetrics().cardMode,
      multiColumn: this.threadGridMetrics().columns > 1,
      maxMediaHeightVp: this.threadMaxMediaHeightVp(),
      contentWidthHint: this.threadGridMetrics().columns > 1
        ? Math.max(160, this.threadGridMetrics().cardWidthVp - ThreadCardLayout.SIDE_PADDING * 2)
        : this.feedContentWidth(),
      forumIdentity: true, forumName: item.forumName, forumAvatar: item.forumAvatar,
      postedTime: item.postedTime, title: item.title, summary: item.content, contentPieces: item.pieces,
      headerStatus: item.hideFromProfile ? HIDE_FROM_PROFILE_LABEL : '公开',
      menuBusy: this.vm.threadPendingTid === item.tid, menu: this.threadMenu(item),
      images: item.images, originImages: item.originImages,
      agreeCount: item.agreeCount, replyCount: item.replyCount, shareCount: item.shareCount,
      onActivateContent: (piece: ContentPiece): void => { openContentPiece(piece, this.getUIContext()); },
      canOpenForum: item.forumName.length > 0,
      onOpenForum: (): void => { NavigationService.openForum({ forumName: item.forumName }); },
      onOpenThread: (): void => { this.openThread(item); },
      onOpenComments: (): void => {
        NavigationService.openThreadDetail({ tid: item.tid, forumName: item.forumName,
          replyCount: item.replyCount, openComments: true });
      },
      onToggleLike: (): void => {
        void this.cardActions.toggleLike(this.hostContext(), item.tid, item.agreeCount)
          .then((message: string): void => { this.showActionResult(message); });
      },
      onShare: (): void => {
        const thumb: string = item.images.length > 0 ? item.images[0] : '';
        void this.cardActions.share(this.hostContext(), item.tid, item.title,
          buildCardShareMeta(item.forumName, item.content, '', thumb))
          .then((message: string): void => { this.showActionResult(message); });
      },
      onOpenImage: (index: number): void => {
        this.viewerIndex = index;
        this.viewerImages = item.originImages.length > 0 ? item.originImages : item.images;
        this.viewerItems = viewerImagesForFeed(item.images, item.originImages);
      }
    })
  }

  @Builder
  FavoritesBody() {
    Column() {
      Refresh({ refreshing: $$this.refreshing, builder: (): void => { this.PullHeader(); } }) {
        Column() {
          if (this.vm.items.length === 0) {
            PageState({ fillRemaining: true, loading: this.vm.loading,
              title: this.vm.errorText.length > 0 ? '加载失败' : '',
              message: this.vm.loading ? '正在加载…' : (this.vm.errorText || this.emptyText()),
              actionLabel: this.vm.errorText.length > 0 ? '重试' : '',
              onAction: (): void => { void this.vm.load(this.hostContext()); } })
              .padding({ top: this.headerTotalHeight() }).layoutWeight(1)
          } else {
            if (this.vm.errorText.length > 0) {
              PageState({ compact: true, message: '刷新失败，正在显示上次数据', actionLabel: '重试',
                onAction: (): void => { void this.vm.load(this.hostContext()); } })
                .margin({ top: this.headerTotalHeight() })
            }
            List({ space: this.isFullBleed() ? 0 : 12, scroller: this.favScroller }) {
              LazyForEach(this.favSource, (item: MyListRow) => {
                ListItem() { this.FavoriteRow(item as MyListItem) }
              }, (item: MyListRow): string => myListRowKey(item))
              ListItem() {
                ListFooter({ loading: this.vm.loadingMore, error: this.vm.pagingError, hasMore: this.vm.hasMore,
                onRetry: (): void => { void this.vm.loadMore(this.hostContext()); } })
              }
              if (this.vm.managing) {
                ListItem() { Row().height(FAVORITE_ACTION_INSET).width('100%') }
              }
            }
            .contentStartOffset(this.headerTotalHeight() + (this.isFullBleed() ? 0 : 8))
            .padding({
              left: this.isFullBleed() ? 0 : 12,
              right: this.isFullBleed() ? 0 : 12
            }).width('100%').constraintSize({ maxWidth: containerReadingMaxWidth(this.effectiveContainerWidth()) })
              .alignSelf(ItemAlign.Center).layoutWeight(1)
              .cachedCount(2).edgeEffect(motionEdgeEffect())
              .onDidScroll((): void => { this.syncTopFog(this.favScroller); })
              .onReachStart((): void => { if (this.topFogVisible) { this.topFogVisible = false; } })
              .onReachEnd(() => {
                if (this.vm.pagingError.length === 0) { this.vm.loadMore(this.hostContext()); }
              })
          }
        }.width('100%').height('100%')
      }.refreshOffset(PULL_REFRESH_OFFSET)
        .onStateChange((state: RefreshStatus) => {
          this.favRefreshHapticFired = this.handleRefreshState(state, this.favRefreshHapticFired);
        }).width('100%').layoutWeight(1).onRefreshing(() => {
        this.vm.load(this.hostContext()).finally(() => { this.refreshing = false; });
      })
    }.width('100%').layoutWeight(1)
  }

  @Builder
  FavoriteRow(item: MyListItem) {
    FeedListCardShell({
      onTap: (): void => {
        if (this.vm.managing) { this.vm.toggleSelected(item.tid); }
        else { this.openThread(item); }
      },
      content: (): void => { this.FavoriteRowBody(item); }
    })
  }

  @Builder
  FavoriteRowBody(item: MyListItem) {
    Row({ space: 10 }) {
      Column() { this.CardItemBody(item) }.layoutWeight(1)
      if (this.vm.managing) {
        Checkbox().select(this.vm.isSelected(item.tid)).width(20).height(20)
          .selectedColor(AppTheme.ACCENT).unselectedColor(AppTheme.TEXT_MUTED)
          .mark({ strokeColor: AppTheme.ON_ACCENT })
          .margin({ left: 2, right: 2 }).enabled(!this.vm.removing)
          .accessibilityText(`选择${item.title}`)
          .onChange((selected: boolean) => {
            if (selected !== this.vm.isSelected(item.tid)) { this.vm.toggleSelected(item.tid); }
          })
      }
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  ReplyBody() {
    Refresh({ refreshing: $$this.refreshing, builder: (): void => { this.PullHeader(); } }) {
      Column() {
        if (this.vm.items.length === 0) {
          PageState({ fillRemaining: true, loading: this.vm.loading,
            title: this.vm.errorText.length > 0 ? '加载失败' : '',
            message: this.vm.loading ? '正在加载…' : (this.vm.errorText || this.emptyText()),
            actionLabel: this.vm.errorText.length > 0 ? '重试' : '',
            onAction: (): void => { void this.vm.load(this.hostContext()); } })
            .padding({ top: this.headerTotalHeight() }).layoutWeight(1)
        } else {
          if (this.vm.errorText.length > 0) {
            PageState({ compact: true, message: '刷新失败，正在显示上次数据', actionLabel: '重试',
              onAction: (): void => { void this.vm.load(this.hostContext()); } })
              .margin({ top: this.headerTotalHeight() })
          }
          List({ space: this.isFullBleed() ? 0 : 12, scroller: this.replyScroller }) {
            LazyForEach(this.listSource, (item: MyListItem) => {
              ListItem() { this.ReplyCard(item) }
            }, (item: MyListItem) => this.myListItemKey(item))
            ListItem() {
              ListFooter({ loading: this.vm.loadingMore, error: this.vm.pagingError, hasMore: this.vm.hasMore,
              onRetry: (): void => { void this.vm.loadMore(this.hostContext()); } })
            }
          }
          .contentStartOffset(this.headerTotalHeight() + (this.isFullBleed() ? 0 : 8))
          .padding({
            left: this.isFullBleed() ? 0 : 12,
            right: this.isFullBleed() ? 0 : 12
          }).width('100%').constraintSize({ maxWidth: containerReadingMaxWidth(this.effectiveContainerWidth()) })
          .alignSelf(ItemAlign.Center).layoutWeight(1)
          .cachedCount(3)
          .edgeEffect(motionEdgeEffect())
          .onDidScroll((): void => { this.syncTopFog(this.replyScroller); })
          .onReachStart((): void => { if (this.topFogVisible) { this.topFogVisible = false; } })
          .onReachEnd(() => {
            if (this.vm.pagingError.length === 0) {
              this.vm.loadMore(this.hostContext());
            }
          })
        }
      }
      .width('100%').height('100%')
    }.refreshOffset(PULL_REFRESH_OFFSET)
        .onStateChange((state: RefreshStatus) => {
          this.replyRefreshHapticFired = this.handleRefreshState(state, this.replyRefreshHapticFired);
        })
    .width('100%').layoutWeight(1)
    .onRefreshing(() => {
      this.vm.load(this.hostContext()).finally(() => { this.refreshing = false; });
    })
  }

  @Builder
  ReplyCard(item: MyListItem) {
    FeedListCardShell({
      onTap: (): void => { this.openOriginalThread(item); },
      content: (): void => { this.ReplyCardBody(item); }
    })
  }

  @Builder
  MyReplyBox(item: MyListItem) {
    Column({ space: 6 }) {
      Row({ space: 6 }) {
        if (this.selfAvatarUrl().length > 0) {
          Image(this.selfAvatarUrl())
            .width(20)
            .height(20)
            .borderRadius(10)
            .objectFit(ImageFit.Cover)
            .backgroundColor(AppTheme.SURFACE_MUTED)
        } else {
          Stack({ alignContent: Alignment.Center }) {
            SymbolGlyph($r('sys.symbol.person_fill'))
              .fontSize(12)
              .fontColor([AppTheme.TEXT_MUTED])
          }
          .width(20)
          .height(20)
          .borderRadius(10)
          .backgroundColor(AppTheme.SURFACE_MUTED)
        }

        Text('我的回复')
          .fontSize(12.5)
          .fontWeight(FontWeight.Medium)
          .fontColor(AppTheme.TEXT_SUB)
          .maxLines(1)
          .layoutWeight(1)

        Row() {
          PostLikeButton({
            liked: this.vm.isMyReplyLiked(item),
            count: this.vm.myReplyAgreeCount(item),
            resetKey: `mine:${item.key}`,
            iconSize: 14,
            textSize: 12,
            minTapHeight: 24,
            buttonPadding: { left: 6, right: 2, top: 2, bottom: 2 },
            onToggle: (): void => {
              void this.vm.toggleMyReplyLike(this.hostContext(), item)
                .then((msg: string): void => { this.showActionResult(msg); });
            }
          })
        }
        .onClick((): void => {
          // 阻止事件穿透到回帖灰框与卡片点击
        })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Text() {
        if (item.pieces.length > 0) {
          PostContentInline({
            pieces: item.pieces,
            emojiSize: 17,
            textColor: AppTheme.TEXT_MAIN,
            accentColor: AppTheme.ACCENT,
            onActivate: (piece: ContentPiece): void => { openContentPiece(piece, this.getUIContext()); }
          })
        } else {
          Span(item.content.length > 0 ? item.content : '回复内容未返回，点击查看原帖')
        }
      }
      .fontSize(13.5)
      .lineHeight(19)
      .fontColor(AppTheme.TEXT_MAIN)
      .maxLines(4)
      .textOverflow({ overflow: TextOverflow.Ellipsis })
      .width('100%')
    }
    .width('100%')
    .padding(10)
    .margin({ top: 10, bottom: 10 })
    .borderRadius(10)
    .backgroundColor(this.quoteBgColor())
    .alignItems(HorizontalAlign.Start)
    .onClick((): void => {
      this.openThread(item);
    })
  }

  private replyOriginText(item: MyListItem): string {
    if (item.originContent.length > 0) {
      return item.originContent;
    }
    if (item.title.length > 0) {
      return item.title;
    }
    return '查看原帖';
  }

  @Builder
  ReplyCardBody(item: MyListItem) {
    Column() {
      // 1. 上半区（原回复/原帖）：第一行 头像 + 用户名 + 右侧点赞，下一行 原回复/原帖内容
      Row({ space: 6 }) {
        if (item.originAuthorAvatar.length > 0) {
          Image(item.originAuthorAvatar)
            .width(20)
            .height(20)
            .borderRadius(10)
            .objectFit(ImageFit.Cover)
            .backgroundColor(AppTheme.SURFACE_MUTED)
        } else {
          Stack({ alignContent: Alignment.Center }) {
            SymbolGlyph($r('sys.symbol.person_fill'))
              .fontSize(12)
              .fontColor([AppTheme.TEXT_MUTED])
          }
          .width(20)
          .height(20)
          .borderRadius(10)
          .backgroundColor(AppTheme.SURFACE_MUTED)
        }

        Text(item.originAuthorName.length > 0 ? item.originAuthorName : '贴吧用户')
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor(AppTheme.TEXT_SUB)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)

        Row() {
          PostLikeButton({
            liked: this.vm.isOriginLiked(item),
            count: this.vm.originAgreeCount(item),
            resetKey: `origin:${item.key}`,
            iconSize: 14,
            textSize: 12,
            minTapHeight: 24,
            buttonPadding: { left: 6, right: 2, top: 2, bottom: 2 },
            onToggle: (): void => {
              void this.vm.toggleOriginLike(this.hostContext(), item)
                .then((msg: string): void => { this.showActionResult(msg); });
            }
          })
        }
        .onClick((): void => {
          // 阻止事件穿透到卡片点击
        })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Row({ space: 12 }) {
        Text() {
          PostContentInline({
            pieces: ContentPiece.splitTextAndEmoji(this.replyOriginText(item)),
            emojiSize: 18,
            textColor: AppTheme.TEXT_MAIN,
            accentColor: AppTheme.ACCENT,
            onActivate: (): void => {}
          })
        }
        .fontSize(15)
        .lineHeight(21.5)
        .fontWeight(FontWeight.Medium)
        .fontColor(AppTheme.TEXT_MAIN)
        .maxLines(3)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)

        if (item.coverUrl.length > 0) {
          MyListCoverImage({ url: item.coverUrl, coverIsGif: item.coverIsGif, imageCount: item.imageCount })
        }
      }
      .width('100%')
      .margin({ top: 6 })
      .alignItems(VerticalAlign.Top)

      // 2. 中段（我的回复）：干净圆角灰底框 + 右上角点赞
      this.MyReplyBox(item)

      // 3. 底部通栏：左下角吧头像与吧名，右下角回复时间
      this.CardFooterBar(item, 0)
    }
    .alignItems(HorizontalAlign.Start)
    .width('100%')
  }

  @Builder
  CardFooterBar(item: MyListItem, topMargin: number) {
    Row({ space: 12 }) {
      if (item.isDeleted) {
        Row({ space: 6 }) {
          SymbolGlyph($r('sys.symbol.exclamationmark_circle'))
            .fontSize(14)
            .maxFontScale(1)
            .fontColor([AppTheme.TEXT_MUTED])
          Text(DELETED_LABEL)
            .fontSize(12.5)
            .fontColor(AppTheme.TEXT_MUTED)
            .maxLines(1)
        }
        .alignItems(VerticalAlign.Center)
        .padding({ top: 4, bottom: 4, right: 4 })
      } else {
        Row({ space: 6 }) {
          if (item.forumAvatar.length > 0 || item.forumName.length > 0) {
            ForumAvatarImage({
              url: item.forumAvatar,
              forumName: item.forumName,
              avatarSize: 18,
              radius: 5,
              fontSize: 10,
              // 落盘地址可能提前失效：失败就作废重取一次（见 MyListVM.retryAvatar）
              onLoadError: (): void => { void this.vm.retryAvatar(this.hostContext(), item.forumName); }
            })
          } else {
            Stack({ alignContent: Alignment.Center }) {
              SymbolGlyph($r('sys.symbol.circle_grid_2x2'))
                .fontSize(11)
                .fontColor([AppTheme.TEXT_MUTED])
            }
            .width(18)
            .height(18)
            .borderRadius(5)
            .backgroundColor(AppTheme.SURFACE_MUTED)
          }

          Text(item.forumName.length > 0 ? this.forumLabel(item.forumName) : '贴吧')
            .fontSize(12.5)
            .fontColor(AppTheme.TEXT_SUB)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .constraintSize({ maxWidth: 140 })
        }
        .alignItems(VerticalAlign.Center)
        .padding({ top: 4, bottom: 4, right: 4 })
        .onClick((): void => {
          this.openForum(item);
        })
      }

      Blank().layoutWeight(1)

      if (!item.isDeleted) {
        Row({ space: 14 }) {
          if (this.vm.kind === 'reply') {
            if (item.meta.length > 0) {
              Text(item.meta)
                .fontSize(12)
                .fontFeature('"tnum" 1')
                .fontColor(AppTheme.TEXT_MUTED)
            }
          } else if (this.vm.kind === 'fav') {
            Row({ space: 4 }) {
              SymbolGlyph($r('sys.symbol.message'))
                .fontSize(14)
                .maxFontScale(1)
                .fontColor([AppTheme.TEXT_MUTED])
              Text(`${item.replyCount}`)
                .fontSize(12)
                .fontFeature('"tnum" 1')
                .fontColor(AppTheme.TEXT_MUTED)
            }
            .alignItems(VerticalAlign.Center)
          } else if (this.vm.kind === 'history') {
            if (item.replyCount >= 0) {
              Row({ space: 4 }) {
                SymbolGlyph($r('sys.symbol.message'))
                  .fontSize(14)
                  .maxFontScale(1)
                  .fontColor([AppTheme.TEXT_MUTED])
                Text(`${item.replyCount}`)
                  .fontSize(12)
                  .fontFeature('"tnum" 1')
                  .fontColor(AppTheme.TEXT_MUTED)
              }
              .alignItems(VerticalAlign.Center)
            }
            if (item.meta.length > 0) {
              Text(item.meta)
                .fontSize(12)
                .fontFeature('"tnum" 1')
                .fontColor(AppTheme.TEXT_MUTED)
            }
          }
        }
        .alignItems(VerticalAlign.Center)
      }
    }
    .width('100%')
    .margin({ top: topMargin })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  HistoryDateHeader(dateText: string, isFirst: boolean) {
    Text(dateText)
      .fontSize(12)
      .lineHeight(16)
      .fontWeight(FontWeight.Medium)
      .fontColor(AppTheme.TEXT_SUB)
      .fontFeature('"tnum" 1')
      .width('100%')
      .padding(this.isFullBleed()
        ? {
            left: ThreadCardLayout.FULL_BLEED_SIDE_PADDING,
            right: ThreadCardLayout.FULL_BLEED_SIDE_PADDING,
            top: isFirst ? 10 : 14,
            bottom: 0
          }
        : {
            left: 4,
            right: 4,
            top: isFirst ? 0 : 4,
            bottom: 6
          })
  }

  @Builder
  CardItem(item: MyListItem) {
    FeedListCardShell({
      onTap: (): void => {
        if (this.vm.managing) { this.vm.toggleSelected(item.tid); }
        else { this.openThread(item); }
      },
      content: (): void => { this.CardItemBody(item); }
    })
  }

  @Builder
  CardItemBody(item: MyListItem) {
    Column() {
      // 1. 上半区：左文右图（参考我的点赞卡片布局）
      Row({ space: 12 }) {
        Column({ space: 6 }) {
          Text(item.title)
            .fontSize(15.5)
            .lineHeight(22)
            .fontWeight(FontWeight.Bold)
            // 已删除：整行灰显（与正文主色区分开，一眼看出点不开）
            .fontColor(item.isDeleted ? AppTheme.TEXT_SUB : AppTheme.TEXT_MAIN)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')

          if (!item.isDeleted && this.vm.kind === 'history' && item.content.length > 0) {
            Text() {
              PostContentInline({
                pieces: ContentPiece.splitTextAndEmoji(item.content),
                emojiSize: 17,
                textColor: AppTheme.TEXT_SUB,
                accentColor: AppTheme.ACCENT,
                onActivate: (): void => {}
              })
            }
            .fontSize(13.5)
            .lineHeight(19)
            .fontColor(AppTheme.TEXT_SUB)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
          } else if (!item.isDeleted && this.vm.kind === 'fav' && this.favSubtitle(item).length > 0) {
            Text(this.favSubtitle(item))
              .fontSize(13)
              .lineHeight(18)
              .fontFeature('"tnum" 1')
              .fontColor(AppTheme.TEXT_MUTED)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .width('100%')
          }
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        if (item.coverUrl.length > 0) {
          MyListCoverImage({ url: item.coverUrl, coverIsGif: item.coverIsGif, imageCount: item.imageCount })
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)

      // 2. 底部通栏：吧信息与互动/时间元信息
      this.CardFooterBar(item, 10)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }
}

@ComponentV2
struct MyListCoverImage {
  @Require @Param url: string;
  @Param coverIsGif: boolean = false;
  @Param imageCount: number = 0;
  @Param thumbWidth: number = 88;
  @Param thumbHeight: number = 72;
  @Param thumbRadius: number = 8;
  @Local imageLoad: ImageLoadStore = imageLoadStore;
  @Local private policy: ImageLoadPolicy = imageLoadStore.currentPolicy();
  @Local private staticFrame: image.PixelMap | undefined = undefined;
  @Local private staticFrameUrl: string = '';
  @Local private detectedGif: boolean = false;
  private staticFrameLoadingUrl: string = '';
  private alive: boolean = false;
  private requestEpoch: number = 0;

  aboutToAppear(): void {
    this.alive = true;
    this.policy = this.imageLoad.currentPolicy();
    this.resetFrame();
    this.ensureStaticFrame();
  }

  aboutToDisappear(): void {
    this.alive = false;
    this.resetFrame();
  }

  private isOff(): boolean { return this.policy.quality === ImageQuality.OFF; }

  private resolvedSource(): string {
    return feedPreviewSource(feedImageInfo(this.url), this.url, this.policy);
  }

  private isGif(): boolean {
    return this.coverIsGif || this.detectedGif || isGifFeedImage(feedImageInfo(this.url), this.url);
  }

  private needsStaticGifFrame(): boolean {
    if (this.isOff() || this.policy.gifPlays) { return false; }
    if (this.isGif()) { return true; }
    const src: string = this.resolvedSource();
    // 兼容旧浏览历史/收藏中未带 isGif 标记的无 g=0 动图地址
    return /\/forum\//i.test(src) && !/(?:g%3D0|g=0)/i.test(src);
  }

  private resetFrame(): void {
    ++this.requestEpoch;
    const prev: image.PixelMap | undefined = this.staticFrame;
    this.staticFrame = undefined;
    this.staticFrameUrl = '';
    this.staticFrameLoadingUrl = '';
    releaseStaticGifFrame(prev);
  }

  private ensureStaticFrame(): void {
    if (!this.alive || !this.needsStaticGifFrame()) { return; }
    const src: string = this.resolvedSource();
    if (src.length === 0) { return; }
    if (this.staticFrameUrl === src && this.staticFrame !== undefined) { return; }
    if (this.staticFrameLoadingUrl === src) { return; }
    const url: string = this.url;
    const epoch: number = this.requestEpoch;
    this.staticFrameLoadingUrl = src;
    void loadStaticGifFrameWithMeta(src).then((result: StaticGifFrameResult): void => {
      if (!this.alive || this.isOff() || !this.needsStaticGifFrame() ||
        epoch !== this.requestEpoch || url !== this.url || this.resolvedSource() !== src) {
        releaseStaticGifFrame(result.frame);
        return;
      }
      this.getUIContext().runScopedTask((): void => {
        if (!this.alive || this.isOff() || !this.needsStaticGifFrame() ||
          epoch !== this.requestEpoch || url !== this.url || this.resolvedSource() !== src) {
          releaseStaticGifFrame(result.frame);
          return;
        }
        this.staticFrameLoadingUrl = '';
        if (result.isGif) { this.detectedGif = true; }
        if (result.frame === undefined) { return; }
        const old: image.PixelMap | undefined = this.staticFrame;
        this.staticFrame = result.frame;
        this.staticFrameUrl = src;
        releaseStaticGifFrame(old);
      });
    });
  }

  @Monitor('url', 'coverIsGif')
  onUrlChanged(): void {
    this.policy = this.imageLoad.currentPolicy();
    this.detectedGif = false;
    this.resetFrame();
    this.ensureStaticFrame();
  }

  @Monitor('imageLoad.revision')
  onPolicyChanged(): void {
    const prevOff: boolean = this.isOff();
    const prevSource: string = this.resolvedSource();
    const prevStatic: boolean = this.needsStaticGifFrame();
    this.policy = this.imageLoad.currentPolicy();
    const nextOff: boolean = this.isOff();
    const nextSource: string = this.resolvedSource();
    const nextStatic: boolean = this.needsStaticGifFrame();
    if (prevOff !== nextOff || prevSource !== nextSource || prevStatic !== nextStatic) {
      this.resetFrame();
      this.ensureStaticFrame();
    }
  }

  build() {
    Stack({ alignContent: Alignment.BottomEnd }) {
      if (this.isOff()) {
        Text('查看图片')
          .fontSize(12)
          .fontColor(AppTheme.TEXT_SUB)
          .width('100%')
          .height('100%')
          .textAlign(TextAlign.Center)
      } else if (this.resolvedSource().length > 0) {
        if (this.needsStaticGifFrame()) {
          if (this.staticFrame !== undefined && this.staticFrameUrl === this.resolvedSource()) {
            Image(this.staticFrame)
              .width('100%')
              .height('100%')
              .objectFit(ImageFit.Cover)
          }
        } else {
          ForEach([this.resolvedSource()], (src: string) => {
            Image(src)
              .width('100%')
              .height('100%')
              .objectFit(ImageFit.Cover)
          }, (src: string) => src)
        }
      }
      if (!this.isOff() && this.imageCount > 1) {
        Text(`+${this.imageCount - 1}`)
          .fontSize(10.5)
          .fontWeight(FontWeight.Medium)
          .fontColor('#FFFFFF')
          .padding({ left: 6, right: 6, top: 2, bottom: 2 })
          .margin({ right: 4, bottom: 4 })
          .borderRadius(9)
          .backgroundColor('#99000000')
          .hitTestBehavior(HitTestMode.None)
      } else if (!this.isOff() && this.isGif()) {
        Text('GIF')
          .fontSize(10)
          .fontWeight(FontWeight.Medium)
          .fontColor('#FFFFFF')
          .backgroundColor('#99000000')
          .borderRadius(6)
          .padding({ left: 5, right: 5, top: 2, bottom: 2 })
          .margin({ right: 4, bottom: 4 })
          .hitTestBehavior(HitTestMode.None)
      }
    }
    .width(this.thumbWidth)
    .height(this.thumbHeight)
    .borderRadius(this.thumbRadius)
    .clip(true)
    .flexShrink(0)
    .backgroundColor(AppTheme.SURFACE_MUTED)
  }
}
