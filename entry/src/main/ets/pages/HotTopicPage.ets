/** 热榜话题详情：原生话题介绍与帖子列表，共用应用内导航和帖子交互。 */

import { common } from '@kit.AbilityKit';
import { ContainerReader, LengthMetrics, Size, UIUtils } from '@kit.ArkUI';
import { HdsNavDestination } from '@kit.UIDesignKit';
import { themeModeStore } from '../common/appearance/ThemeModeStore';
import { authSession, AuthSession } from '../auth/AuthSession';
import { HotTopicCardInfo } from '../model/HotTopicCard';
import { HotTopicCardsVM } from '../viewmodel/HotTopicCardsVM';
import { fetchHotTopicCardForPage } from '../viewmodel/PageFetch';
import { motionEdgeEffect } from '../common/appearance/MotionPolicy';
import { haptics } from '../common/appearance/Haptics';
import { UiLayout, homeChannelHeight } from '../common/appearance/UiLayout';
import { fontScaleStore } from '../common/appearance/FontSizeScaleStore';
import { fontSizeScaleOf } from '../common/appearance/FontSizeScale';
import { imageLoadStore } from '../common/appearance/ImageLoadStore';
import { ViewerImage, viewerImagesForFeed } from '../model/ImageLoadPolicy';
import { ThreadCardLayout } from '../common/appearance/ThreadCardLayout';
import { feedCardStyleStore } from '../common/appearance/FeedCardStyleStore';
import { visualThemeStore } from '../common/appearance/VisualThemeStore';
import { windowBreakpoint } from '../common/appearance/WindowBreakpointStore';
import {
  FEED_CONTAINER_BREAKPOINTS, FeedGridMetrics, containerFeedContentWidthVp, containerReadingMaxCapVp,
  containerReadingMaxWidth, maxFeedMediaHeightVp, resolveContainerWidthVp, resolveFeedGridMetrics
} from '../common/appearance/ContainerLayout';
import { FeedAnchorGuard, threadReuseId } from '../model/FeedHeightEstimator';
import { syncFeedWaterFlowSections } from '../components/FeedWaterFlowHelper';
import { PageHeader } from '../components/PageHeader';
import { GlassCircleButton } from '../components/GlassCircleButton';
import { buildShareMoreMenu } from '../components/ShareMenuHelper';
import {
  buildHotTopicShareUrl, formatShareDescription, formatShareTitle
} from '../model/SharePayload';
import { ShareWebPageOptions, shareWebPage } from '../utils/SystemShare';
import { PageState, ListFooter } from '../components/PageState';
import { PullRefreshHeader, PULL_REFRESH_OFFSET } from '../components/RefreshSpinner';
import { TopLabelItem } from '../components/TopLabelItem';
import { ThreadPreviewCard } from '../components/ThreadPreviewCard';
import { buildThreadCardMenu } from '../components/ThreadCardMenu';
import { ImageViewer } from '../components/ImageViewer';
import { closeImageTransition, imageLayerRetentionTransition } from '../components/ImageTransition';
import { ThreadBrief } from '../model/ThreadList';
import { ThreadBriefDataSource } from '../model/ThreadBriefDataSource';
import { visibleThreads } from '../model/ThreadBlock';
import { ContentPiece } from '../model/ThreadDetail';
import { feedImageInfo } from '../model/HomeFeedPresentation';
import { formatFeedTime } from '../model/TimeFormatter';
import { formatCount } from '../model/UserProfile';
import { NavigationService, HotTopicParams } from '../navigation/AppNavigation';
import { openContentPiece } from '../navigation/ContentNavigation';
import { openUserByIdentity } from '../navigation/UserNavigation';
import { HotTopicDetailVM } from '../viewmodel/HotTopicDetailVM';
import { ThreadCardActionsVM, buildCardShareMeta } from '../viewmodel/ThreadCardActionsVM';
import { AppTheme } from '../theme/Theme';
import { topBarBlurStore } from '../common/appearance/TopBarBlurStore';
import { buildHdsTitleBarBlurStyle } from '../common/appearance/TopBarBlurStyleBuilder';
import { TopBarFogScrim, isTopFogTriggered } from '../components/TopBarBlurScrim';
import { STATUS_BAR_FALLBACK_VP, readStatusBarVp } from '../utils/SafeArea';
import { ThreadBlockStore, threadBlockStore } from '../utils/ThreadBlockStore';

@ComponentV2
export struct HotTopicPage {
  @Param routeParams: HotTopicParams | undefined = undefined;
  @Local vm: HotTopicDetailVM = new HotTopicDetailVM();
  @Local cards: HotTopicCardsVM = new HotTopicCardsVM();
  @Local auth: AuthSession = authSession;
  @Local blocks: ThreadBlockStore = threadBlockStore;
  @Local statusBarH: number = STATUS_BAR_FALLBACK_VP;
  @Local refreshing: boolean = false;
  @Local pullRefreshDragging: boolean = false;
  private refreshHapticFired: boolean = false;
  @Local viewerImages: string[] = [];
  @Local viewerItems: ViewerImage[] = [];
  @Local viewerIndex: number = 0;
  private cardActions: ThreadCardActionsVM = new ThreadCardActionsVM();
  private topicSharing: boolean = false;
  /** 续页复用旧对象；刷新产生的新对象即使同 tid 也重新绑定卡片内容。 */
  private cardKeys: WeakMap<ThreadBrief, string> = new WeakMap<ThreadBrief, string>();
  private nextCardKey: number = 0;
  private listScroller: ListScroller = new ListScroller();
  @Local private topFogVisible: boolean = false;
  private alive: boolean = false;
  private refreshPending: boolean = false;
  @Local private containerSize: Size = { width: 0, height: 0 };
  @Local private containerWidthBp: WidthBreakpoint = WidthBreakpoint.WIDTH_SM;

  private fullBleedFeed(): boolean {
    return visualThemeStore.isPaper || feedCardStyleStore.isFullBleed;
  }

  private effectiveContainerWidth(): number {
    return resolveContainerWidthVp(this.containerSize.width, windowBreakpoint.widthVp);
  }

  private feedContentWidth(): number {
    const w: number = this.effectiveContainerWidth();
    return containerFeedContentWidthVp(w, containerReadingMaxCapVp(w), this.fullBleedFeed(), visualThemeStore.isPaper);
  }

  private hostContext(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  aboutToAppear(): void {
    this.alive = true;
    this.configureCards();
    void this.blocks.load(this.hostContext());
    readStatusBarVp(this.hostContext()).then((vp: number): void => {
      if (this.alive) { this.statusBarH = vp; }
    }).catch(() => {});
    void this.vm.load(this.routeParams?.topicId ?? 0, this.routeParams?.topicName ?? '');
  }

  aboutToDisappear(): void {
    this.alive = false;
    this.cards.reset();
    this.vm.dispose();
  }

  private configureCards(): void {
    const account: string = authSession.sessionKey();
    const context: common.UIAbilityContext = this.hostContext();
    // 设备身份、会话与换号比对在 viewmodel/PageFetch；页面只留「这一屏还在不在」。
    this.cards.reset(async (tid: number): Promise<HotTopicCardInfo | undefined> => {
      const info: HotTopicCardInfo | undefined = await fetchHotTopicCardForPage(context, tid, account);
      return this.alive ? info : undefined;
    });
  }

  @Monitor('vm.items')
  onItemsChanged(): void {
    if (!this.alive) { return; }
    this.cards.sync(this.vm.items);
  }

  @Monitor('auth.snapshot')
  onAccountChanged(): void {
    if (!this.alive) { return; }
    this.configureCards();
    this.cards.sync(this.vm.items);
    void this.blocks.load(this.hostContext());
  }

  /** 修订值建立标量依赖；补充字段更新同一对象，不重建正文图片和点赞状态。 */
  private cardInfo(item: ThreadBrief, _revision: number): ThreadBrief { return item; }

  /** 作者身份在后台补齐后也重算过滤，原始分页列表与 hasMore 不受屏蔽规则影响。 */
  @Computed
  get visibleTopicThreads(): ThreadBrief[] {
    return visibleThreads(this.itemsAtRevision(this.cards.revision), this.blocks.rules());
  }

  private itemsAtRevision(_revision: number): ThreadBrief[] { return this.vm.items; }

  private topicTitle(): string {
    return this.vm.data.title || this.routeParams?.topicName?.trim() || '热议话题';
  }

  private cardKey(item: ThreadBrief): string {
    let key: string | undefined = this.cardKeys.get(item);
    if (key === undefined) {
      key = `${item.tid}-${++this.nextCardKey}`;
      this.cardKeys.set(item, key);
    }
    return key;
  }

  private async refresh(retry: boolean = false): Promise<void> {
    if (this.refreshPending) { return; }
    this.refreshPending = true;
    try {
      if (retry) { await this.vm.retry(); }
      else { await this.vm.refresh(); }
    }
    finally {
      this.refreshPending = false;
      if (this.alive) {
        this.refreshing = false;
      }
    }
  }

  private async selectSort(sort: number): Promise<void> {
    if (this.vm.sort === sort || this.vm.loading) { return; }
    await this.vm.selectSort(sort);
    if (!this.alive) { return; }
    if (this.vm.error.length === 0) { this.listScroller.scrollEdge(Edge.Top); }
  }

  private showActionResult(message: string): void {
    if (this.alive && message.length > 0) { this.getUIContext().getPromptAction().showToast({ message }); }
  }

  private threadImages(item: ThreadBrief): string[] {
    return item.images.length > 0 ? item.images : (item.coverImage.length > 0 ? [item.coverImage] : []);
  }

  private openThread(item: ThreadBrief, comments: boolean = false): void {
    NavigationService.openThreadDetail({ tid: item.tid, forumName: item.sourceForum,
      replyCount: item.replyCount >= 0 ? item.replyCount : undefined, openComments: comments });
  }

  private sortHeight(): number {
    return Math.max(44, homeChannelHeight(fontSizeScaleOf(
      fontScaleStore.pref, fontScaleStore.systemScale, fontScaleStore.customSize)));
  }

  private sortWidth(): number {
    return Math.max(60, Math.ceil(48 * fontSizeScaleOf(
      fontScaleStore.pref, fontScaleStore.systemScale, fontScaleStore.customSize)));
  }

  private topicShareTitle(): string {
    return formatShareTitle(this.topicTitle(), '贴吧热议话题');
  }

  private topicShareUrl(): string {
    const id: number = this.routeParams?.topicId ?? 0;
    return buildHotTopicShareUrl(id, this.topicTitle());
  }

  private topicShareDescription(): string {
    const parts: string[] = [];
    if (this.vm.data.description.trim().length > 0) {
      parts.push(this.vm.data.description.trim());
    }
    if (this.vm.data.heat >= 0) {
      parts.push(`热度 ${formatCount(this.vm.data.heat)}`);
    }
    if (this.vm.data.discussCount >= 0) {
      parts.push(`${formatCount(this.vm.data.discussCount)} 讨论`);
    }
    return formatShareDescription(parts);
  }

  private async shareTopic(): Promise<void> {
    if (this.topicSharing) { return; }
    const url: string = this.topicShareUrl();
    if (url.length === 0) {
      this.showActionResult('话题链接暂不可用');
      return;
    }
    this.topicSharing = true;
    try {
      const opts: ShareWebPageOptions = new ShareWebPageOptions();
      opts.description = this.topicShareDescription();
      opts.thumbnailUrl = this.vm.data.imageUrl;
      await shareWebPage(this.hostContext(), this.topicShareTitle(), url, opts);
    } catch (_) {
      this.showActionResult('暂时无法打开系统分享，请稍后重试');
    } finally {
      this.topicSharing = false;
    }
  }

  @Builder
  HeaderActions() {
    Row({ space: 8 }) {
      GlassCircleButton({ symbol: $r('sys.symbol.arrow_clockwise'), iconWeight: FontWeight.Regular,
        accessibilityLabel: '刷新话题', onTap: (): void => { void this.refresh(); } })
        .enabled(!this.vm.loading && !this.vm.loadingMore)
        .opacity(this.vm.loading || this.vm.loadingMore ? 0.45 : 1)
      GlassCircleButton({ symbol: $r('sys.symbol.share'), iconSize: 21,
        accessibilityLabel: '分享话题', onTap: (): void => { void this.shareTopic(); } })
        .id('hot-topic-share-button')
      GlassCircleButton({ symbol: $r('sys.symbol.more'), iconSize: 21,
        accessibilityLabel: '更多操作', onTap: (): void => {} })
        .id('hot-topic-more-button')
        .bindMenu(buildShareMoreMenu(this.getUIContext(), this.topicShareTitle(),
          this.topicShareUrl(), this.topicShareDescription()))
    }
    .alignItems(VerticalAlign.Center)
    .clip(false)
  }

  private headerTotalHeight(): number {
    return this.statusBarH + UiLayout.HEADER_HEIGHT;
  }

  private syncTopFog(): void {
    const next: boolean = isTopFogTriggered(this.listScroller);
    if (next !== this.topFogVisible) {
      this.topFogVisible = next;
    }
  }

  @Builder
  private HdsTopBar() {
    Column() {
      PageHeader({ title: '热议话题', topInset: this.statusBarH, onBack: (): void => { NavigationService.back(); },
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

  @Builder
  TopicIntro() {
    Column({ space: 12 }) {
      Text(this.topicTitle()).fontSize(24).fontWeight(FontWeight.Bold)
        .fontColor(AppTheme.TEXT_MAIN).width('100%').id('hot-topic-title')
      if (this.vm.data.heat >= 0 || this.vm.data.discussCount >= 0) {
        Flex({ wrap: FlexWrap.Wrap }) {
          if (this.vm.data.heat >= 0) {
            Text(`热度 ${formatCount(this.vm.data.heat)}`).fontSize(13).fontColor(AppTheme.ACCENT_DARK)
              .fontFeature('"tnum" 1').margin({ right: 16 }).constraintSize({ minHeight: 24 })
          }
          if (this.vm.data.discussCount >= 0) {
            Text(`${formatCount(this.vm.data.discussCount)} 讨论`).fontSize(13).fontColor(AppTheme.TEXT_SUB)
              .fontFeature('"tnum" 1').constraintSize({ minHeight: 24 })
          }
        }.width('100%')
      }
      if (this.vm.data.description.length > 0) {
        Row({ space: 16 }) {
          Text(this.vm.data.description).fontSize(15).fontColor(AppTheme.TEXT_SUB)
            .lineSpacing(LengthMetrics.vp(5)).layoutWeight(1).id('hot-topic-description')
          if (this.vm.data.imageUrl.length > 0 && !imageLoadStore.isAutoLoadOff()) {
            Image(this.vm.data.imageUrl).width(72).height(72).borderRadius(12)
              .objectFit(ImageFit.Cover).flexShrink(0).accessibilityLevel('no')
          }
        }.width('100%').alignItems(VerticalAlign.Top)
      }
    }.width('100%').alignItems(HorizontalAlign.Start)
      .padding({ left: ThreadCardLayout.CARD_OUTER_MARGIN, right: ThreadCardLayout.CARD_OUTER_MARGIN,
        top: this.headerTotalHeight() + 12, bottom: 8 })
  }

  @Builder
  SortBar() {
    Row({ space: 8 }) {
      Text('话题讨论').fontSize(17).fontWeight(FontWeight.Medium)
        .fontColor(AppTheme.TEXT_MAIN).layoutWeight(1)
      Row() {
        TopLabelItem({ label: '热门', selected: this.vm.sort === 1,
          onTap: (): void => { void this.selectSort(1); } })
          .width(this.sortWidth()).height(this.sortHeight())
          .enabled(!this.vm.loading).id('hot-topic-sort-hot')
        TopLabelItem({ label: '最新', selected: this.vm.sort === 2,
          onTap: (): void => { void this.selectSort(2); } })
          .width(this.sortWidth()).height(this.sortHeight())
          .enabled(!this.vm.loading).id('hot-topic-sort-new')
      }.flexShrink(0)
    }.width('100%').padding({ left: ThreadCardLayout.CARD_OUTER_MARGIN, right: ThreadCardLayout.CARD_OUTER_MARGIN })
  }

  private topicSections: WaterFlowSections = UIUtils.makeObserved(new WaterFlowSections());
  private topicSource: ThreadBriefDataSource = new ThreadBriefDataSource();
  private topicAnchor: FeedAnchorGuard = new FeedAnchorGuard();
  private lastTopicColumns: number = 1;

  private feedGridMetrics(): FeedGridMetrics {
    return resolveFeedGridMetrics(this.effectiveContainerWidth(), windowBreakpoint.heightBreakpoint, false);
  }

  private feedMaxMediaHeightVp(): number {
    return maxFeedMediaHeightVp(this.containerSize.height > 0 ? this.containerSize.height : windowBreakpoint.heightVp);
  }

  private syncTopicSections(): void {
    const headerCount: number = 2
      + (this.vm.error.length > 0 ? 1 : 0)
      + (this.vm.loading && !this.refreshing ? 1 : 0);
    const footerCount: number =
      (this.vm.items.length === 0 && !this.vm.loading && this.vm.error.length === 0 ? 1 : 0)
      + (this.vm.items.length > 0 && this.visibleTopicThreads.length === 0 &&
        !this.vm.loading && this.vm.error.length === 0 ? 1 : 0)
      + (this.vm.items.length > 0 ? 1 : 0);
    syncFeedWaterFlowSections(this.topicSections, {
      headerCount: headerCount,
      feedCount: this.visibleTopicThreads.length,
      footerCount: footerCount,
      metrics: this.feedGridMetrics(),
      fullBleedSingleColumn: this.fullBleedFeed()
    });
  }

  @Monitor('containerSize', 'vm.items', 'cards.revision', 'vm.error', 'vm.loading', 'refreshing', 'blocks.hidden', 'blocks.blockedForums', 'blocks.blockedUsers')
  onTopicLayoutOrDataChanged(): void {
    this.topicSource.sync(this.visibleTopicThreads);
    const nextCols: number = this.feedGridMetrics().columns;
    const colsChanged: boolean = nextCols !== this.lastTopicColumns;
    this.lastTopicColumns = nextCols;
    if (colsChanged) {
      const anchor: number = this.topicAnchor.beginTransition();
      this.syncTopicSections();
      setTimeout(() => {
        try {
          if (anchor > 0) {
            this.listScroller.scrollToIndex(anchor, false, ScrollAlign.START);
          }
        } catch {
          // 静默忽略
        } finally {
          this.topicAnchor.endTransition();
        }
      }, 16);
    } else {
      this.syncTopicSections();
    }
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
      authorName: this.cardInfo(item, this.cards.revision).authorName,
      authorAvatar: this.cardInfo(item, this.cards.revision).authorAvatar,
      forumName: item.sourceForum, forumAvatar: this.cardInfo(item, this.cards.revision).sourceForumAvatar,
      forumAvatarRevision: this.cardInfo(item, this.cards.revision).avatarStamp,
      postedTime: formatFeedTime(this.cardInfo(item, this.cards.revision).postedMs, Date.now()),
      title: item.title, summary: item.summary, images: this.threadImages(item),
      isTop: item.isTop, isGood: item.isGood, isHelp: item.isHelp,
      agreeCount: this.cardInfo(item, this.cards.revision).agreeCount, replyCount: item.replyCount,
      shareCount: this.cardInfo(item, this.cards.revision).shareCount,
      menu: buildThreadCardMenu(this.getUIContext(), this.cardInfo(item, this.cards.revision)),
      canOpenAuthor: this.cardInfo(item, this.cards.revision).authorId > 0 ||
        this.cardInfo(item, this.cards.revision).authorAvatar.length > 0,
      canOpenForum: item.sourceForum.length > 0,
      onActivateContent: (piece: ContentPiece): void => { openContentPiece(piece, this.getUIContext()); },
      onOpenAuthor: (): void => {
        openUserByIdentity(item.authorId, item.authorAvatar, item.authorName, this.getUIContext());
      },
      onOpenForum: (): void => { NavigationService.openForum({ forumName: item.sourceForum }); },
      onOpenThread: (): void => { this.openThread(item); },
      onOpenComments: (): void => { this.openThread(item, true); },
      onToggleLike: (): void => {
        void this.cardActions.toggleLike(this.hostContext(), item.tid,
          this.cardInfo(item, this.cards.revision).agreeCount)
          .then((message: string): void => { this.showActionResult(message); });
      },
      onShare: (): void => {
        const thumb: string = item.coverImage.length > 0 ? item.coverImage : (item.images.length > 0 ? item.images[0] : '');
        void this.cardActions.share(this.hostContext(), item.tid, item.title,
          buildCardShareMeta(item.sourceForum, item.summary, item.authorName, thumb))
          .then((message: string): void => { this.showActionResult(message); });
      },
      onOpenImage: (index: number): void => {
        const keys: string[] = this.threadImages(item);
        this.viewerIndex = index;
        this.viewerImages = keys.map((url: string): string => feedImageInfo(url).origin || url);
        this.viewerItems = viewerImagesForFeed(keys);
      }
    })
  }

  @Builder
  TopicList() {
    Refresh({ refreshing: $$this.refreshing, builder: (): void => { this.PullHeader(); } }) {
      WaterFlow({
        scroller: this.listScroller,
        sections: this.topicSections,
        layoutMode: WaterFlowLayoutMode.SLIDING_WINDOW
      }) {
        FlowItem() { this.TopicIntro() }.width('100%')
        FlowItem() { this.SortBar() }.width('100%')
        if (this.vm.error.length > 0) {
          FlowItem() {
            PageState({ compact: true, message: this.vm.error, actionLabel: '重试',
              onAction: (): void => { void this.refresh(true); } })
          }
          .width('100%')
          .padding({ left: ThreadCardLayout.CARD_OUTER_MARGIN, right: ThreadCardLayout.CARD_OUTER_MARGIN })
        }
        if (this.vm.loading && !this.refreshing) {
          FlowItem() { PageState({ compact: true, loading: true, message: '正在更新讨论…' }) }
            .width('100%')
            .padding({ left: ThreadCardLayout.CARD_OUTER_MARGIN, right: ThreadCardLayout.CARD_OUTER_MARGIN })
        }
        LazyForEach(this.topicSource, (item: ThreadBrief) => {
          FlowItem() { this.ThreadCard(item) }
            .width('100%')
            .reuse({
              reuseId: (): string => threadReuseId(
                this.feedGridMetrics().cardMode,
                this.threadImages(item).length,
                item.video !== undefined
              )
            })
        }, (item: ThreadBrief): string => this.cardKey(item))
        if (this.vm.items.length === 0 && !this.vm.loading && this.vm.error.length === 0) {
          FlowItem() { PageState({ message: '这个话题暂时没有可展示的帖子' }) }
            .width('100%')
            .padding({ left: ThreadCardLayout.CARD_OUTER_MARGIN, right: ThreadCardLayout.CARD_OUTER_MARGIN })
        }
        if (this.vm.items.length > 0 && this.visibleTopicThreads.length === 0 &&
          !this.vm.loading && this.vm.error.length === 0) {
          FlowItem() {
            PageState({ message: '当前已加载的帖子均被屏蔽或隐藏',
              actionLabel: this.vm.hasMore && !this.vm.loadingMore && this.vm.moreError.length === 0 ? '继续加载' : '',
              onAction: (): void => { void this.vm.loadMore(); } })
          }
          .width('100%')
          .padding({ left: ThreadCardLayout.CARD_OUTER_MARGIN, right: ThreadCardLayout.CARD_OUTER_MARGIN })
        }
        if (this.vm.items.length > 0) {
          FlowItem() {
            ListFooter({ loading: this.vm.loadingMore, error: this.vm.moreError, hasMore: this.vm.hasMore,
              endText: '暂时没有更多讨论', onRetry: (): void => { void this.vm.loadMore(); } })
          }
          .width('100%')
          .padding({ left: ThreadCardLayout.CARD_OUTER_MARGIN, right: ThreadCardLayout.CARD_OUTER_MARGIN })
        }
      }.width('100%').height('100%')
        .cachedCount(Math.max(3, this.feedGridMetrics().columns * 3))
        .edgeEffect(motionEdgeEffect()).scrollBar(BarState.Off)
        .onDidScroll((): void => { this.syncTopFog(); })
        .onReachStart((): void => { if (this.topFogVisible) { this.topFogVisible = false; } })
        .onAppear(() => {
          this.topicSource.sync(this.visibleTopicThreads);
          this.syncTopicSections();
        })
        .onScrollIndex((first: number, last: number): void => {
          this.topicAnchor.onScrollIndex(first);
          const prefetch: number = Math.max(12, this.feedGridMetrics().columns * 6);
          if (this.visibleTopicThreads.length > 0 && this.vm.moreError.length === 0 &&
            last + prefetch >= this.visibleTopicThreads.length) {
            void this.vm.loadMore();
          }
        })
    }.width('100%').layoutWeight(1).refreshOffset(PULL_REFRESH_OFFSET)
      .onStateChange((state: RefreshStatus): void => {
        this.pullRefreshDragging = state === RefreshStatus.Drag || state === RefreshStatus.OverDrag;
        if (state === RefreshStatus.OverDrag) {
          if (!this.refreshHapticFired) {
            this.refreshHapticFired = true;
            haptics.refreshThreshold();
          }
        } else {
          this.refreshHapticFired = false;
        }
      })
      .onRefreshing((): void => { void this.refresh(); })
  }

  build() {
    HdsNavDestination() {
      ContainerReader({
        size: this.containerSize!!,
        widthBreakpoint: this.containerWidthBp!!
      }) {
        Stack({ alignContent: Alignment.Top }) {
          Column() {
            if (!this.vm.loaded) {
              PageState({ fillRemaining: true, loading: this.vm.loading,
                title: this.vm.error.length > 0 ? '话题加载失败' : '',
                message: this.vm.error || '正在加载话题…', actionLabel: this.vm.error.length > 0 ? '重试' : '',
                onAction: (): void => { void this.refresh(true); } })
                .padding({ top: this.headerTotalHeight() }).layoutWeight(1)
            } else {
              this.TopicList()
            }
          }.width('100%').height('100%').backgroundColor(AppTheme.BG)

          TopBarFogScrim({
            visible: this.topFogVisible && this.viewerImages.length === 0,
            coreHeight: this.headerTotalHeight(),
            hdsPaired: true
          })
            .position({ x: 0, y: 0 })

          if (this.viewerImages.length > 0) {
            ImageViewer({ imageUrls: this.viewerImages, images: this.viewerItems, initialIndex: this.viewerIndex,
              onClose: (): void => { this.viewerImages = []; this.viewerItems = []; } })
              .zIndex(100).transition(imageLayerRetentionTransition())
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
    .bindToScrollable([this.listScroller])
      .systemBarStyle(
        { statusBarContentColor: AppTheme.statusBarColor(this.viewerImages.length > 0 || themeModeStore.isDark) },
        { statusBarContentColor: AppTheme.statusBarColor(this.viewerImages.length > 0 || themeModeStore.isDark) }
      )
      .onBackPressed((): boolean => {
        if (this.viewerImages.length === 0) { return false; }
        closeImageTransition(this.getUIContext(), (): void => { this.viewerImages = []; });
        return true;
      })
  }
}
