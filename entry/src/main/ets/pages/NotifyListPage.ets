import { motionConfig, motionEdgeEffect, motionSwiperCurve } from '../common/appearance/MotionPolicy';
import { haptics } from '../common/appearance/Haptics';
import { UiLayout } from '../common/appearance/UiLayout';
import { FloatingSegmentCapsule } from '../components/FloatingSegmentCapsule';
import { NotifyUnreadVM, notifyUnreadVM } from '../viewmodel/NotifyUnreadVM';
import { PageState, ListFooter } from '../components/PageState';
import { PullRefreshHeader, PULL_REFRESH_OFFSET } from '../components/RefreshSpinner';

import { common } from '@kit.AbilityKit';
import { ContainerReader, curves, Size } from '@kit.ArkUI';
import { HdsNavDestination } from '@kit.UIDesignKit';
import { AvatarComponent } from '../components/AvatarComponent';
import { ForumAvatarImage } from '../components/ForumAvatarImage';
import { OfficialBannerImage } from '../components/OfficialBannerImage';
import { FeedListCardShell } from '../components/FeedListCardShell';
import { GlassCircleButton } from '../components/GlassCircleButton';
import { PageHeader } from '../components/PageHeader';
import { TOP_BAR_FOG_SCROLL_THRESHOLD_VP, TopBarFogScrim, isTopFogTriggered } from '../components/TopBarBlurScrim';
import { topBarBlurStore } from '../common/appearance/TopBarBlurStore';
import { buildHdsTitleBarBlurStyle } from '../common/appearance/TopBarBlurStyleBuilder';
import { PostContentInline } from '../components/PostContentInline';
import { PostLikeButton } from '../components/PostLikeButton';
import { NotifyAuthor, NotifyItem, NotifyKind } from '../model/Notify';
import { SettingsPane } from '../model/SettingsModel';
import { ListDataSource } from '../model/ListDataSource';
import { ContentPiece, portraitUrl } from '../model/ThreadDetail';
import { formatFeedTime } from '../model/TimeFormatter';
import { NavigationService, NotifyListParams } from '../navigation/AppNavigation';
import { openContentPiece } from '../navigation/ContentNavigation';
import { AppTheme } from '../theme/Theme';
import {
  FEED_CONTAINER_BREAKPOINTS, containerReadingMaxWidth, resolveContainerWidthVp
} from '../common/appearance/ContainerLayout';
import { feedCardStyleStore } from '../common/appearance/FeedCardStyleStore';
import { themeModeStore } from '../common/appearance/ThemeModeStore';
import { visualThemeStore } from '../common/appearance/VisualThemeStore';
import { ThreadCardLayout } from '../common/appearance/ThreadCardLayout';
import { windowBreakpoint } from '../common/appearance/WindowBreakpointStore';
import { STATUS_BAR_FALLBACK_VP, readStatusBarVp } from '../utils/SafeArea';
import { NotifyVM } from '../viewmodel/NotifyVM';
import { OfficialNoticeItem } from '../model/OfficialNotice';
import { OfficialNoticeVM, officialNoticeVM } from '../viewmodel/OfficialNoticeVM';
import { authSession, AuthSession } from '../auth/AuthSession';

/** 官方图文配图：单图按原图比例满宽展示（见 OfficialBannerImage）；多图沿用 96vp 横向缩略图。 */
const OFFICIAL_THUMB_SIZE: number = 96;
const OFFICIAL_IMAGE_RADIUS: number = 10;

const REPLY_TAB_REPLY: number = 0;
const REPLY_TAB_AT: number = 1;
const CAPSULE_WIDTH_VP: number = 196;
const CAPSULE_HEIGHT_VP: number = 46;
const CAPSULE_LABELS: string[] = ['回复我的', '@我的'];
const BOTTOM_SAFE_FALLBACK_VP: number = 20;

/** kind → 页面标题（与消息页快捷入口文案保持一致） */
export function notifyPageTitle(kind: NotifyKind): string {
  if (kind === 'at') { return '@我的'; }
  return kind === 'reply' ? '回复我的' : '收到的赞';
}

@ComponentV2
export struct NotifyListPage {
  @Local pullRefreshDragging: boolean = false;
  private refreshHapticFired: boolean = false;
  private officialRefreshHapticFired: boolean = false;
  @Param routeParams: NotifyListParams | undefined = undefined;
  /** kind 只在 aboutToAppear 解析一次（reply / at 之间可在页内通过底部胶囊与 Swiper 无缝切换） */
  @Local kind: NotifyKind = 'reply';
  @Local isOfficial: boolean = false;
  @Local showReplyTabs: boolean = false;
  @Local activeReplyTab: number = REPLY_TAB_REPLY;
  @Local private capsuleProgress: number = REPLY_TAB_REPLY;
  @Local private swiperWidthVp: number = 360;
  @Local private bottomSafeH: number = BOTTOM_SAFE_FALLBACK_VP;
  @Local official: OfficialNoticeVM = officialNoticeVM;
  @Local unread: NotifyUnreadVM = notifyUnreadVM;
  @Local vm: NotifyVM = new NotifyVM('reply');
  @Local replyVm: NotifyVM = new NotifyVM('reply');
  @Local atVm: NotifyVM = new NotifyVM('at');
  @Local notifySource: ListDataSource<NotifyItem> = new ListDataSource<NotifyItem>();
  @Local replySource: ListDataSource<NotifyItem> = new ListDataSource<NotifyItem>();
  @Local atSource: ListDataSource<NotifyItem> = new ListDataSource<NotifyItem>();
  @Local statusBarH: number = STATUS_BAR_FALLBACK_VP;
  @Local private topFogVisible: boolean = false;
  private replyTabScrollY: number[] = [0, 0];
  @Local refreshing: boolean = false;
  @Local replyRefreshing: boolean = false;
  @Local atRefreshing: boolean = false;
  @Local auth: AuthSession = authSession;
  @Local private containerSize: Size = { width: 0, height: 0 };
  @Local private containerWidthBp: WidthBreakpoint = WidthBreakpoint.WIDTH_SM;
  private swiperController: SwiperController = new SwiperController();
  private replyScroller: ListScroller = new ListScroller();
  private atScroller: ListScroller = new ListScroller();

  private updateReplyTabFog(tab: number, deltaY: number): void {
    if (!Number.isFinite(deltaY) || (tab !== REPLY_TAB_REPLY && tab !== REPLY_TAB_AT)) { return; }
    this.replyTabScrollY[tab] = Math.max(0, this.replyTabScrollY[tab] + deltaY);
    if (tab === this.activeReplyTab) {
      this.syncReplyTabFog(tab);
    }
  }

  private resetReplyTabFog(tab: number): void {
    if (tab !== REPLY_TAB_REPLY && tab !== REPLY_TAB_AT) { return; }
    this.replyTabScrollY[tab] = 0;
    if (tab === this.activeReplyTab && this.topFogVisible) {
      this.topFogVisible = false;
    }
  }

  private syncReplyTabFog(tab: number): void {
    const next: boolean = tab >= 0 && tab < this.replyTabScrollY.length &&
      this.replyTabScrollY[tab] > TOP_BAR_FOG_SCROLL_THRESHOLD_VP;
    if (next !== this.topFogVisible) {
      this.topFogVisible = next;
    }
  }

  private notifyRenderKey(item: NotifyItem): string {
    return `${item.key()}-${item.forumAvatar}-${item.targetAuthor.avatar}-${item.targetAuthor.displayName()}-${item.targetAgreeCount}-${item.targetHasAgree}-${item.contextLoaded}`;
  }

  private vmForItem(item: NotifyItem): NotifyVM {
    if (this.showReplyTabs) {
      return item.kind === 'at' ? this.atVm : this.replyVm;
    }
    return this.vm;
  }

  @Monitor('auth.snapshot')
  onAccountChanged(): void {
    if (this.isOfficial) {
      this.official.reset();
      void this.reload();
    } else if (this.showReplyTabs) {
      this.replyVm.dispose();
      this.atVm.dispose();
      this.replyVm = new NotifyVM('reply');
      this.atVm = new NotifyVM('at');
      this.vm = this.activeReplyTab === REPLY_TAB_AT ? this.atVm : this.replyVm;
      this.syncReplySource();
      this.syncAtSource();
      void this.reloadTab(this.activeReplyTab);
    } else {
      void this.reload();
    }
  }

  @Monitor('vm', 'vm.items')
  syncNotifySource(): void {
    this.notifySource.sync(
      this.vm.items,
      (item: NotifyItem): string => this.notifyRenderKey(item),
      (item: NotifyItem): string => item.key()
    );
  }

  @Monitor('replyVm', 'replyVm.items')
  syncReplySource(): void {
    this.replySource.sync(
      this.replyVm.items,
      (item: NotifyItem): string => this.notifyRenderKey(item),
      (item: NotifyItem): string => item.key()
    );
  }

  @Monitor('atVm', 'atVm.items')
  syncAtSource(): void {
    this.atSource.sync(
      this.atVm.items,
      (item: NotifyItem): string => this.notifyRenderKey(item),
      (item: NotifyItem): string => item.key()
    );
  }

  private scroller: ListScroller = new ListScroller();

  private context(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  aboutToAppear(): void {
    const kind: string = this.routeParams?.kind ?? 'reply';
    this.isOfficial = kind === 'official';
    this.kind = kind === 'at' ? 'at' : kind === 'agree' ? 'agree' : 'reply';
    this.showReplyTabs = !this.isOfficial && (this.kind === 'reply' || this.kind === 'at');
    this.activeReplyTab = this.kind === 'at' ? REPLY_TAB_AT : REPLY_TAB_REPLY;
    this.capsuleProgress = this.activeReplyTab;
    readStatusBarVp(this.context()).then((vp: number) => { this.statusBarH = vp; }).catch(() => {});
    if (this.isOfficial) {
      void this.official.refresh(this.context());
    } else if (this.showReplyTabs) {
      this.replyVm = new NotifyVM('reply');
      this.atVm = new NotifyVM('at');
      this.vm = this.activeReplyTab === REPLY_TAB_AT ? this.atVm : this.replyVm;
      void this.ensureReplyTabLoaded(this.activeReplyTab);
    } else {
      this.vm = new NotifyVM(this.kind);
      void this.vm.refresh(this.context());
    }
  }

  aboutToDisappear(): void {
    if (this.showReplyTabs) {
      this.replyVm.dispose();
      this.atVm.dispose();
    } else {
      this.vm.dispose();
    }
  }

  private headerTotalHeight(): number {
    return this.statusBarH + UiLayout.HEADER_HEIGHT;
  }

  private syncSingleTopFog(): void {
    const next: boolean = isTopFogTriggered(this.scroller);
    if (next !== this.topFogVisible) {
      this.topFogVisible = next;
    }
  }

  @Builder
  private HdsTopBar() {
    Column() {
      PageHeader({
        title: this.headerTitle(),
        topInset: this.statusBarH,
        onBack: (): void => { NavigationService.back(); },
        actions: (): void => { this.HeaderActions(); }
      })
    }
    .width('100%')
    .height('100%')
    .alignItems(HorizontalAlign.Start)
    .clip(false)
    .transition(TransitionEffect.IDENTITY)
  }

  private ensureReplyTabLoaded(tab: number): void {
    const target: NotifyVM = tab === REPLY_TAB_AT ? this.atVm : this.replyVm;
    if (!target.loadedOnce && !target.loading) {
      void target.refresh(this.context());
    }
  }

  private async reloadTab(tab: number): Promise<void> {
    if (tab === REPLY_TAB_AT) {
      this.atRefreshing = true;
      try {
        await this.atVm.refresh(this.context());
      } finally {
        this.atRefreshing = false;
      }
      return;
    }
    this.replyRefreshing = true;
    try {
      await this.replyVm.refresh(this.context());
    } finally {
      this.replyRefreshing = false;
    }
  }

  private selectReplyTab(tab: number): void {
    this.activeReplyTab = tab;
    this.kind = tab === REPLY_TAB_AT ? 'at' : 'reply';
    this.vm = tab === REPLY_TAB_AT ? this.atVm : this.replyVm;
  }

  private handleCapsuleTap(tab: number): void {
    haptics.tapLight();
    if (tab === this.activeReplyTab) {
      const targetScroller: ListScroller = tab === REPLY_TAB_AT ? this.atScroller : this.replyScroller;
      try { targetScroller.scrollEdge(Edge.Top); } catch (_) {}
      return;
    }
    this.ensureReplyTabLoaded(tab);
    this.swiperController.changeIndex(tab, !motionConfig.isOff);
    if (motionConfig.isOff) {
      this.selectReplyTab(tab);
      this.capsuleProgress = tab;
    }
  }

  private headerTitle(): string {
    if (this.isOfficial) { return '系统通知'; }
    if (this.showReplyTabs) { return '回复和 @'; }
    return notifyPageTitle(this.kind);
  }

  private emptyMessageForKind(targetKind: NotifyKind): string {
    if (targetKind === 'reply') { return '还没有收到新的回复'; }
    if (targetKind === 'agree') { return '还没有收到新的赞'; }
    return '还没有收到 @ 提醒';
  }

  private async reload(): Promise<void> {
    if (this.isOfficial) {
      await this.official.refresh(this.context());
      this.refreshing = false;
      return;
    }
    await this.vm.refresh(this.context());
    this.refreshing = false;
  }

  private openOfficialSettings(): void {
    try {
      void this.getUIContext().getRouter().pushUrl({
        url: 'pages/Settings',
        params: { pane: SettingsPane.OFFICIAL_MESSAGES }
      });
    } catch (_) {}
  }

  private effectiveContainerWidth(): number {
    return resolveContainerWidthVp(this.containerSize.width, windowBreakpoint.widthVp);
  }

  private readingMaxWidth(): Length {
    return containerReadingMaxWidth(this.effectiveContainerWidth());
  }

  private isFullBleed(): boolean {
    return visualThemeStore.isPaper || feedCardStyleStore.isFullBleed;
  }

  private quoteBgColor(): ResourceColor {
    if (visualThemeStore.isPaper) {
      return AppTheme.SURFACE_MUTED;
    }
    return themeModeStore.isDark ? '#1E2128' : '#F4F5F7';
  }

  private forumLabel(name: string): string {
    return name.endsWith('吧') ? name : `${name}吧`;
  }

  private emptyMessage(): string {
    if (this.kind === 'reply') { return '还没有收到新的回复'; }
    if (this.kind === 'agree') { return '还没有收到新的赞'; }
    return '还没有收到 @ 提醒';
  }

  @Builder
  HeaderActions() {
    if (this.isOfficial) {
      GlassCircleButton({
        symbol: $r('sys.symbol.gearshape'),
        diameter: 40,
        iconSize: 20,
        iconWeight: FontWeight.Regular,
        accessibilityLabel: '官方账号消息提醒设置',
        onTap: (): void => { this.openOfficialSettings(); }
      })
        .id('notify-official-settings')
    }
  }

  /** 点一条通知进帖子：带 targetPid（回复我=被回的那楼；赞我=被赞的楼，主题帖被赞则不带） */
  private openTarget(item: NotifyItem, original: boolean = false): void {
    if (item.deleted && (item.kind === 'reply' || !original)) {
      this.getUIContext().getPromptAction().showToast({ message: item.kind === 'reply' ? '原帖已删除' : '原内容已删除' });
      return;
    }
    if ((item.threadIdText.length > 0 && item.threadId === 0) ||
      (!original && item.postIdText.length > 0 && item.postIdText !== '0' && item.postId === 0)) {
      this.getUIContext().getPromptAction().showToast({ message: '帖子标识超出当前导航支持范围' }); return;
    }
    if (item.threadId <= 0) {
      this.getUIContext().getPromptAction().showToast({ message: '这条通知没有可跳转的帖子' });
      return;
    }
    NavigationService.openThreadDetail({
      tid: item.threadId,
      targetPid: !original && item.postId > 0 ? item.postId : undefined,
      targetIsSubPost: !original && item.postId > 0 && item.isFloor === 1 ? true : undefined,
      forumName: item.forumName
    });
  }

  private openUser(item: NotifyItem): void {
    if (item.userId <= 0 && item.portrait.length === 0) {
      this.getUIContext().getPromptAction().showToast({ message: '没有取得可用的用户身份' }); return;
    }
    NavigationService.openUser({ uid: item.userId, portrait: item.portrait, name: item.displayName() });
  }

  private openForum(forumName: string): void {
    const trimmed: string = forumName.trim();
    if (trimmed.length === 0) { return; }
    NavigationService.openForum({ forumName: trimmed });
  }

  /** 通知行主文案：谁、做了什么、在哪（不编造：字段缺失就少显示一段） */
  private lineOf(item: NotifyItem): string {
    const parts: string[] = [];
    if (item.excerpt.length > 0) { parts.push(item.excerpt); }
    else if (item.quoteContent.length > 0) { parts.push(item.quoteContent); }
    if (item.forumName.length > 0) { parts.push(`来自 ${this.forumLabel(item.forumName)}`); }
    return parts.join('  ');
  }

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

  @Builder
  PullHeader() { PullRefreshHeader({ inset: this.headerTotalHeight(), active: this.refreshing || this.pullRefreshDragging }) }

  @Builder
  ReplyTabPullHeader(tab: number) {
    PullRefreshHeader({
      inset: this.headerTotalHeight(),
      active: (tab === REPLY_TAB_AT ? this.atRefreshing : this.replyRefreshing) || this.pullRefreshDragging
    })
  }

  @Builder
  ReplyTabPane(tab: number, targetKind: NotifyKind, targetVm: NotifyVM,
    source: ListDataSource<NotifyItem>, scroller: ListScroller) {
    Refresh({
      refreshing: tab === REPLY_TAB_AT ? this.atRefreshing : this.replyRefreshing,
      builder: (): void => { this.ReplyTabPullHeader(tab); }
    }) {
      Column() {
        if (!targetVm.loadedOnce && targetVm.loading && !targetVm.hasItems()) {
          PageState({ fillRemaining: true, loading: true, message: '正在加载…' })
            .padding({ top: this.headerTotalHeight(), bottom: 92 + this.bottomSafeH })
            .layoutWeight(1)
        } else if (!targetVm.hasItems() && targetVm.error.length > 0) {
          PageState({
            fillRemaining: true,
            title: '加载失败',
            message: targetVm.error,
            actionLabel: '重试',
            onAction: (): void => { void this.reloadTab(tab); }
          })
            .padding({ top: this.headerTotalHeight(), bottom: 92 + this.bottomSafeH })
            .layoutWeight(1)
        } else if (!targetVm.hasItems()) {
          PageState({
            fillRemaining: true,
            message: this.emptyMessageForKind(targetKind),
            actionLabel: '刷新',
            onAction: (): void => { void this.reloadTab(tab); }
          })
            .padding({ top: this.headerTotalHeight(), bottom: 92 + this.bottomSafeH })
            .layoutWeight(1)
        } else {
          List({ space: this.isFullBleed() ? 0 : 12, scroller: scroller }) {
            if (targetVm.error.length > 0) {
              ListItem() {
                PageState({
                  compact: true,
                  title: '刷新失败',
                  message: targetVm.error,
                  actionLabel: '重试',
                  onAction: (): void => { void this.reloadTab(tab); }
                })
              }
            }
            LazyForEach(source, (item: NotifyItem) => {
              ListItem() { this.NotifyRow(item) }
            }, (item: NotifyItem) => this.notifyRenderKey(item))
            ListItem() {
              if (targetVm.hasItems()) {
                ListFooter({
                  loading: targetVm.loadingMore,
                  error: targetVm.loadMoreError,
                  hasMore: targetVm.hasMore,
                  onRetry: (): void => { void targetVm.loadMore(this.context()); }
                })
              }
            }
            .padding({ bottom: 92 + this.bottomSafeH })
          }
          .width('100%')
          .layoutWeight(1)
          .constraintSize({ maxWidth: this.readingMaxWidth() })
          .alignSelf(ItemAlign.Center)
          .contentStartOffset(this.headerTotalHeight())
          .padding({
            left: this.isFullBleed() ? 0 : 12,
            right: this.isFullBleed() ? 0 : 12,
            top: this.isFullBleed() ? 0 : 8
          })
          .cachedCount(4)
          .edgeEffect(motionEdgeEffect())
          .scrollBar(BarState.Off)
          .onDidScroll((scrollOffset: number): void => {
            this.updateReplyTabFog(tab, scrollOffset);
          })
          .onReachStart((): void => {
            this.resetReplyTabFog(tab);
          })
          .onReachEnd(() => {
            if (targetVm.loadMoreError.length === 0) { void targetVm.loadMore(this.context()); }
          })
        }
      }
      .width('100%')
      .height('100%')
    }
    .width('100%')
    .height('100%')
    .refreshOffset(PULL_REFRESH_OFFSET)
    .onStateChange((state: RefreshStatus) => {
      this.refreshHapticFired = this.handleRefreshState(state, this.refreshHapticFired);
    })
    .onRefreshing(() => {
      void this.reloadTab(tab);
    })
  }

  build() {
    HdsNavDestination() {
      ContainerReader({
        size: this.containerSize!!,
        widthBreakpoint: this.containerWidthBp!!
      }) {
        if (this.showReplyTabs) {
          Stack({ alignContent: Alignment.Top }) {
            // 底层：支持左右滑动切换的双 Tab Swiper，全屏铺底
            Swiper(this.swiperController) {
              Column() {
                this.ReplyTabPane(REPLY_TAB_REPLY, 'reply', this.replyVm, this.replySource, this.replyScroller)
              }
              .width('100%')
              .height('100%')

              Column() {
                this.ReplyTabPane(REPLY_TAB_AT, 'at', this.atVm, this.atSource, this.atScroller)
              }
              .width('100%')
              .height('100%')
            }
            .width('100%')
            .height('100%')
            .index(this.activeReplyTab)
            .indicator(false)
            .loop(false)
            .cachedCount(1)
            .curve(motionSwiperCurve())
            .onSizeChange((_old: SizeOptions, area: SizeOptions): void => {
              const width: number = Number(area.width);
              if (width > 0) {
                this.swiperWidthVp = width;
              }
            })
            .onGestureSwipe((index: number, extraInfo: SwiperAnimationEvent): void => {
              if (this.swiperWidthVp <= 0) {
                return;
              }
              const delta: number = -extraInfo.currentOffset / this.swiperWidthVp;
              const next: number = Math.max(REPLY_TAB_REPLY, Math.min(REPLY_TAB_AT, index + delta));
              this.capsuleProgress = next;
            })
            .onAnimationStart((_index: number, targetIndex: number): void => {
              this.ensureReplyTabLoaded(targetIndex);
              if (motionConfig.isOff) {
                this.capsuleProgress = targetIndex;
                return;
              }
              this.getUIContext().animateTo({
                curve: curves.springMotion(0.32, 0.85)
              }, (): void => {
                this.capsuleProgress = targetIndex;
              });
            })
            .onChange((index: number): void => {
              this.selectReplyTab(index);
              this.capsuleProgress = index;
              this.syncReplyTabFog(index);
            })

            TopBarFogScrim({
              visible: this.topFogVisible,
              coreHeight: this.headerTotalHeight(),
              hdsPaired: true
            })
              .position({ x: 0, y: 0 })

            // 底部悬浮双段液态玻璃胶囊
            Column() {
              FloatingSegmentCapsule({
              labels: CAPSULE_LABELS,
              activeIndex: this.activeReplyTab,
              progress: this.capsuleProgress,
              badges: [this.unread.counts.count('reply'), this.unread.counts.count('at')],
              capsuleWidth: CAPSULE_WIDTH_VP,
              capsuleHeight: CAPSULE_HEIGHT_VP,
              bottomMargin: this.bottomSafeH + 14,
              onSelect: (index: number): void => { this.handleCapsuleTap(index); }
            })
            }
            .width('100%')
            .height('100%')
            .justifyContent(FlexAlign.End)
            .alignItems(HorizontalAlign.Center)
            .hitTestBehavior(HitTestMode.Transparent)
          }
          .width('100%')
          .height('100%')
          .backgroundColor(AppTheme.BG)
          .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.TOP, LayoutSafeAreaEdge.BOTTOM])
        } else {
          Stack({ alignContent: Alignment.Top }) {
            Column() {
              if (this.isOfficial) {
                this.OfficialBody()
              } else {
                this.NotifyBody()
              }
            }
            .width('100%')
            .height('100%')
            .backgroundColor(AppTheme.BG)

            TopBarFogScrim({
              visible: this.topFogVisible,
              coreHeight: this.headerTotalHeight(),
              hdsPaired: true
            })
              .position({ x: 0, y: 0 })
          }
          .width('100%')
          .height('100%')
          .backgroundColor(AppTheme.BG)
          .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.TOP, LayoutSafeAreaEdge.BOTTOM])
        }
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
    .hideTitleBar(false)
    .bindToScrollable([this.replyScroller, this.atScroller, this.scroller])
    .systemBarStyle(
      { statusBarContentColor: AppTheme.statusBarColor(themeModeStore.isDark) },
      { statusBarContentColor: AppTheme.statusBarColor(themeModeStore.isDark) }
    )
  }

  @Builder
  NotifyBody() {
    Refresh({ refreshing: $$this.refreshing, builder: (): void => { this.PullHeader(); } }) {
      Column() {
        if (!this.vm.loadedOnce && this.vm.loading && !this.vm.hasItems()) {
          PageState({ fillRemaining: true, loading: true, message: '正在加载…' })
            .layoutWeight(1)
        } else if (!this.vm.hasItems() && this.vm.error.length > 0) {
          PageState({
            fillRemaining: true,
            title: '加载失败',
            message: this.vm.error,
            actionLabel: '重试',
            onAction: (): void => { void this.reload(); }
          }).layoutWeight(1)
        } else if (!this.vm.hasItems()) {
          PageState({
            fillRemaining: true,
            message: this.emptyMessage(),
            actionLabel: '刷新',
            onAction: (): void => { void this.reload(); }
          }).layoutWeight(1)
        } else {
          if (this.vm.error.length > 0) {
            PageState({
              compact: true,
              title: '刷新失败',
              message: this.vm.error,
              actionLabel: '重试',
              onAction: (): void => { void this.reload(); }
            })
          }
          List({ space: this.isFullBleed() ? 0 : 12, scroller: this.scroller }) {
            LazyForEach(this.notifySource, (item: NotifyItem) => {
              ListItem() { this.NotifyRow(item) }
            }, (item: NotifyItem) => this.notifyRenderKey(item))
            ListItem() { this.PageFooter() }
          /*
           * 底部**不留**安全区留白（全站列表同口径，见 AGENTS.md）。
           */
          }
          .width('100%')
          .layoutWeight(1)
          .constraintSize({ maxWidth: this.readingMaxWidth() })
          .alignSelf(ItemAlign.Center)
          .contentStartOffset(this.headerTotalHeight() + (this.isFullBleed() ? 0 : 8))
          .padding({
            left: this.isFullBleed() ? 0 : 12,
            right: this.isFullBleed() ? 0 : 12
          })
          .cachedCount(4)
          .edgeEffect(motionEdgeEffect())
          .scrollBar(BarState.Off)
          .onDidScroll((): void => { this.syncSingleTopFog(); })
          .onReachStart((): void => { if (this.topFogVisible) { this.topFogVisible = false; } })
          .onReachEnd(() => {
            if (this.vm.loadMoreError.length === 0) { void this.vm.loadMore(this.context()); }
          })
        }
      }
      .width('100%')
      .height('100%')
    }
    .refreshOffset(PULL_REFRESH_OFFSET)
    .onStateChange((state: RefreshStatus) => {
      this.refreshHapticFired = this.handleRefreshState(state, this.refreshHapticFired);
    })
    .layoutWeight(1)
    .onRefreshing(() => {
      void this.reload();
    })
  }

  @Builder
  PageFooter() {
    if (this.vm.hasItems()) {
      ListFooter({
        loading: this.vm.loadingMore,
        error: this.vm.loadMoreError,
        hasMore: this.vm.hasMore,
        onRetry: (): void => { void this.vm.loadMore(this.context()); }
      })
    }
  }

  /** 官方系统消息主体：加载/失败/空态/列表四态；列表底部保留一行克制提示。 */
  @Builder
  OfficialBody() {
    if (this.official.loading && !this.official.loaded) {
      PageState({ fillRemaining: true, loading: true, message: '正在读取官方消息…' })
        .layoutWeight(1)
    } else if (this.official.error.length > 0 && this.official.items.length === 0) {
      PageState({ fillRemaining: true, title: '官方消息读取失败', message: this.official.error,
        actionLabel: '重试', onAction: (): void => { void this.reload(); } })
        .layoutWeight(1)
    } else if (this.official.items.length === 0) {
      PageState({ fillRemaining: true, title: '暂无官方系统消息',
        message: '当前账号没有可展示的官方公告或系统通知' })
        .layoutWeight(1)
    } else {
      Refresh({ refreshing: $$this.refreshing, builder: (): void => { this.PullHeader(); } }) {
        List({ space: this.isFullBleed() ? 0 : ThreadCardLayout.LIST_GAP, scroller: this.scroller }) {
          ForEach(this.official.items, (item: OfficialNoticeItem) => {
            ListItem() { this.OfficialRow(item) }
          }, (item: OfficialNoticeItem) => item.key)
          ListItem() { this.OfficialFooter() }
        }
        .width('100%').height('100%').constraintSize({ maxWidth: this.readingMaxWidth() })
        .alignSelf(ItemAlign.Center)
        .contentStartOffset(this.headerTotalHeight() + (this.isFullBleed() ? 0 : 8))
        .padding({
          left: this.isFullBleed() ? 0 : 12,
          right: this.isFullBleed() ? 0 : 12
        })
        .cachedCount(4)
        .edgeEffect(motionEdgeEffect())
        .scrollBar(BarState.Off)
        .onDidScroll((): void => { this.syncSingleTopFog(); })
        .onReachStart((): void => { if (this.topFogVisible) { this.topFogVisible = false; } })
      }.refreshOffset(PULL_REFRESH_OFFSET)
      .onStateChange((state: RefreshStatus): void => {
        this.officialRefreshHapticFired = this.handleRefreshState(state, this.officialRefreshHapticFired);
      })
      .layoutWeight(1)
      .onRefreshing((): void => { void this.reload(); })
    }
  }

  @Builder
  OfficialRow(item: OfficialNoticeItem) {
    if (item.kind === 'system') { this.OfficialSystemRow(item) }
    else { this.OfficialCard(item) }
  }

  /** 居中小字：7001-7022 / 22 / -7013 这类系统提示不画卡片。 */
  @Builder
  OfficialSystemRow(item: OfficialNoticeItem) {
    Row() {
      Text(item.body.length > 0 ? item.body : '系统提示')
        .fontSize(12).fontColor(AppTheme.TEXT_MUTED).maxLines(4)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .textAlign(TextAlign.Center).width('100%')
    }
    .width('100%').padding({ top: 10, bottom: 10, left: 24, right: 24 })
    .justifyContent(FlexAlign.Center)
  }

  @Builder
  OfficialCard(item: OfficialNoticeItem) {
    FeedListCardShell({
      onTap: (): void => { this.openOfficial(item); },
      content: (): void => { this.OfficialCardBody(item); }
    })
  }

  @Builder
  OfficialCardBody(item: OfficialNoticeItem) {
    Column({ space: 10 }) {
      Row({ space: 8 }) {
        AvatarComponent({
          url: item.senderAvatar,
          avatarSize: 28,
          fallbackName: item.senderName.length > 0 ? item.senderName : '官方账号'
        })
        Text(item.senderName.length > 0 ? item.senderName : '官方账号')
          .fontSize(13).fontWeight(FontWeight.Medium).fontColor(AppTheme.TEXT_SUB)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
        if (item.timeMs > 0) {
          Text(this.timeText(item.timeMs)).fontSize(11).fontFeature('"tnum" 1').fontColor(AppTheme.TEXT_MUTED)
        }
      }.width('100%').alignItems(VerticalAlign.Center)
      if (item.title.length > 0) {
        Text(item.title).fontSize(16).fontWeight(FontWeight.Medium).fontColor(AppTheme.TEXT_MAIN)
          .maxLines(3).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
      }
      if (item.body.length > 0) {
        Text(item.body).fontSize(14).fontColor(AppTheme.TEXT_SUB).lineHeight(22)
          .maxLines(6).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
      }
      if (item.images.length > 0) { this.OfficialImages(item) }
      if (item.forumName.length > 0) {
        Text(this.forumLabel(item.forumName))
          .fontSize(11).fontColor(AppTheme.TEXT_MUTED).maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
      }
    }.width('100%').alignItems(HorizontalAlign.Start)
  }

  @Builder
  OfficialImages(item: OfficialNoticeItem) {
    if (item.images.length === 1) {
      // 单图是横版活动 Banner：比例未知先按 2.2 占位，加载后按原图比例（限幅）回正，不裁左右文字
      OfficialBannerImage({ url: item.images[0], radius: OFFICIAL_IMAGE_RADIUS })
    } else {
      Row({ space: 6 }) {
        ForEach(item.images, (url: string) => {
          Image(url).width(OFFICIAL_THUMB_SIZE).height(OFFICIAL_THUMB_SIZE)
            .borderRadius(OFFICIAL_IMAGE_RADIUS).objectFit(ImageFit.Cover).accessibilityLevel('no')
        }, (url: string) => url)
      }.width('100%')
    }
  }

  @Builder
  OfficialFooter() {
    Text('当前仅展示最近官方消息')
      .fontSize(11).fontColor(AppTheme.TEXT_MUTED).width('100%')
      .textAlign(TextAlign.Center).padding({ top: 14, bottom: 14 })
  }

  /** 只接受安全整数的 tid/uid；schema 与外链一律不跳（第一版不做端内协议承接）。 */
  private safeId(text: string): number {
    if (!/^[0-9]+$/.test(text)) { return 0; }
    const value: number = Number(text);
    return Number.isSafeInteger(value) && value > 0 ? value : 0;
  }

  private openOfficial(item: OfficialNoticeItem): void {
    const tid: number = this.safeId(item.threadIdText);
    if (tid > 0) {
      if (item.forumName.length > 0) {
        NavigationService.openThreadDetail({ tid: tid, forumName: item.forumName });
      } else {
        NavigationService.openThreadDetail({ tid: tid });
      }
      return;
    }
    if (item.linkDisabled) { return; }
    const uid: number = this.safeId(item.uidText);
    if (uid > 0) {
      NavigationService.openUser({ uid: uid, portrait: item.portrait, name: '官方账号' });
    }
  }

  private ownName(): string { return authSession.snapshot.nickname || authSession.snapshot.userName || '我'; }

  private selfAvatarUrl(): string {
    return portraitUrl(authSession.snapshot.portrait, authSession.avatarRevision);
  }

  private showToast(message: string): void {
    if (message.length > 0) {
      this.getUIContext().getPromptAction().showToast({ message });
    }
  }

  private openAuthor(author: NotifyAuthor): void {
    if (author.userId <= 0 && author.portrait.length === 0) { return; }
    NavigationService.openUser({ uid: author.userId, portrait: author.portrait, name: author.displayName() });
  }

  private replyActionLabel(item: NotifyItem): string {
    return item.isFloor === 1 ? '回复了你的评论' : '评论了你的帖子';
  }

  private agreeActionLabel(item: NotifyItem): string {
    if (item.hasPost) { return '赞了你的回复'; }
    return item.threadId > 0 ? '赞了你的帖子' : '赞了你的内容';
  }

  private hasDistinctQuote(item: NotifyItem): boolean {
    return item.quoteContent.trim().length > 0;
  }

  /** 解析灰色区域「当前层级」的作者身份（后台补齐优先，其次协议自带，缺失时按自属内容兜底） */
  private currentLayerAuthor(item: NotifyItem): NotifyAuthor {
    if (item.targetAuthor.displayName().length > 0 || item.targetAuthor.avatar.length > 0) {
      return item.targetAuthor;
    }
    if (item.kind === 'agree') {
      return item.hasPost ? item.postAuthor : item.threadAuthor;
    }
    return this.hasDistinctQuote(item) ? item.quoteAuthor : item.threadAuthor;
  }

  private currentLayerAuthorName(item: NotifyItem): string {
    const author: NotifyAuthor = this.currentLayerAuthor(item);
    if (author.displayName().length > 0) { return author.displayName(); }
    if (item.kind === 'agree' || this.hasDistinctQuote(item)) {
      return this.ownName();
    }
    return '贴吧用户';
  }

  private currentLayerAuthorAvatar(item: NotifyItem): string {
    const author: NotifyAuthor = this.currentLayerAuthor(item);
    if (author.avatar.length > 0) { return author.avatar; }
    const name: string = author.displayName().trim();
    const selfName: string = this.ownName().trim();
    if (name.length === 0 || (selfName.length > 0 && name === selfName)) {
      if (item.kind === 'agree' || this.hasDistinctQuote(item)) {
        return this.selfAvatarUrl();
      }
    }
    return '';
  }

  private currentLayerContent(item: NotifyItem): string {
    if (item.kind === 'agree') {
      if (item.hasPost) {
        if (item.excerpt.trim().length > 0) { return item.excerpt.trim(); }
        return item.title.trim().length > 0 ? item.title.trim() : '查看被赞回复';
      }
      if (item.title.trim().length > 0) { return item.title.trim(); }
      return item.excerpt.trim().length > 0 ? item.excerpt.trim() : '查看原帖';
    }
    if (this.hasDistinctQuote(item)) {
      return item.quoteContent.trim();
    }
    return item.title.trim().length > 0 ? item.title.trim() : '查看原帖';
  }

  private isCurrentLayerThread(item: NotifyItem): boolean {
    if (item.kind === 'agree') { return !item.hasPost; }
    return !this.hasDistinctQuote(item);
  }

  @Builder
  NotifyRow(item: NotifyItem) {
    if (item.kind === 'at') {
      this.MentionRow(item)
    } else if (item.kind === 'agree') {
      this.AgreeCard(item)
    } else {
      this.ReplyCard(item)
    }
  }

  @Builder
  ReplyCard(item: NotifyItem) {
    FeedListCardShell({
      onTap: (): void => { this.openTarget(item); },
      content: (): void => { this.ReplyCardBody(item); }
    })
  }

  @Builder
  AgreeCard(item: NotifyItem) {
    FeedListCardShell({
      onTap: (): void => { this.openTarget(item); },
      content: (): void => { this.AgreeCardBody(item); }
    })
  }

  /** 「回复我的」卡片：动作人头 + 富文本回复正文 + 单层引用/原帖灰框 + 吧与时间底栏 */
  @Builder
  ReplyCardBody(item: NotifyItem) {
    Column() {
      // 1. 顶部：回复人头像 + 昵称与精准动作副标 + 右侧快捷回复入口
      Row({ space: 10 }) {
        AvatarComponent({ url: item.avatar, avatarSize: 34, fallbackName: item.displayName() })
          .onClick(() => { this.openUser(item); })

        Column({ space: 2 }) {
          Text(item.displayName())
            .fontSize(14.5)
            .fontWeight(FontWeight.Medium)
            .fontColor(AppTheme.TEXT_MAIN)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .onClick(() => { this.openUser(item); })
          Text(this.replyActionLabel(item))
            .fontSize(12)
            .fontColor(AppTheme.TEXT_MUTED)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        if (!item.deleted && item.threadId > 0) {
          Row({ space: 4 }) {
            SymbolGlyph($r('sys.symbol.message'))
              .fontSize(12.5)
              .maxFontScale(1)
              .fontColor([AppTheme.TEXT_SUB])
            Text('回复')
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(AppTheme.TEXT_SUB)
          }
          .padding({ left: 10, right: 10, top: 5, bottom: 5 })
          .borderRadius(14)
          .backgroundColor(this.quoteBgColor())
          .alignItems(VerticalAlign.Center)
          .flexShrink(0)
          .accessibilityGroup(true)
          .accessibilityText(`查看并回复 ${item.displayName()}`)
          .onClick(() => { this.openTarget(item); })
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      // 2. 对方的回复正文（支持贴吧表情、话题与链接行内渲染）
      if (item.replyBodyText(this.ownName()).length > 0) {
        Text() {
          PostContentInline({
            pieces: ContentPiece.splitTextAndEmoji(item.replyBodyText(this.ownName())),
            emojiSize: 18,
            textColor: AppTheme.TEXT_MAIN,
            accentColor: AppTheme.ACCENT,
            onActivate: (piece: ContentPiece): void => { openContentPiece(piece, this.getUIContext()); }
          })
        }
        .fontSize(15)
        .lineHeight(22)
        .fontColor(AppTheme.TEXT_MAIN)
        .maxLines(5)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
        .margin({ top: 10 })
        .onClick(() => { this.openTarget(item); })
      } else {
        Text('查看回复详情')
          .fontSize(14)
          .fontColor(AppTheme.TEXT_MUTED)
          .width('100%')
          .margin({ top: 10 })
          .onClick(() => { this.openTarget(item); })
      }

      // 3. 当前层级灰框（只显示被回复的那条评论或那篇帖子：头像 + 昵称 + 点赞数 + 内容）
      this.CurrentLayerQuoteBox(item)

      // 4. 底部通栏：左下角吧头像与吧名（点进吧），右下角时间
      this.NotifyCardFooter(item)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  /** 「收到的赞」卡片：点赞人头（含赞角标） + 当前被赞层级灰框 + 吧与时间底栏 */
  @Builder
  AgreeCardBody(item: NotifyItem) {
    Column() {
      // 1. 顶部：点赞人头像（右下角精致赞徽标）+ 昵称与动作副标
      Row({ space: 10 }) {
        Stack({ alignContent: Alignment.BottomEnd }) {
          AvatarComponent({ url: item.avatar, avatarSize: 34, fallbackName: item.displayName() })
          Stack({ alignContent: Alignment.Center }) {
            SymbolGlyph($r('sys.symbol.hand_thumbsup_fill'))
              .fontSize(8.5)
              .maxFontScale(1)
              .fontColor([AppTheme.ON_EMPHASIS])
          }
          .width(15)
          .height(15)
          .borderRadius(7.5)
          .backgroundColor(AppTheme.EMPHASIS)
          .border({ width: 1.5, color: this.isFullBleed() ? AppTheme.BG : AppTheme.CARD })
          .offset({ x: 2, y: 2 })
          .accessibilityLevel('no')
        }
        .width(34)
        .height(34)
        .clip(false)
        .onClick(() => { this.openUser(item); })

        Column({ space: 2 }) {
          Text(item.displayName())
            .fontSize(14.5)
            .fontWeight(FontWeight.Medium)
            .fontColor(AppTheme.TEXT_MAIN)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .onClick(() => { this.openUser(item); })
          Text(this.agreeActionLabel(item))
            .fontSize(12)
            .fontColor(AppTheme.TEXT_MUTED)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      // 2. 当前被赞层级灰框（只显示被点赞的回复或被点赞的帖子：头像 + 昵称 + 点赞数 + 内容）
      this.CurrentLayerQuoteBox(item)

      // 3. 底部通栏：左下角吧头像与吧名（点进吧），右下角时间
      this.NotifyCardFooter(item)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  /** 当前层级引用灰框：统一展示头像 + 昵称 + 点赞按钮 + 内容（对齐 MyListPage.MyReplyBox 风格） */
  @Builder
  CurrentLayerQuoteBox(item: NotifyItem) {
    Column({ space: 6 }) {
      Row({ space: 6 }) {
        Row({ space: 6 }) {
          AvatarComponent({
            url: this.currentLayerAuthorAvatar(item),
            avatarSize: 20,
            fallbackName: this.currentLayerAuthorName(item)
          })
          Text(this.currentLayerAuthorName(item))
            .fontSize(12.5)
            .fontWeight(FontWeight.Medium)
            .fontColor(AppTheme.TEXT_SUB)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
        }
        .layoutWeight(1)
        .alignItems(VerticalAlign.Center)
        .onClick(() => {
          const author: NotifyAuthor = this.currentLayerAuthor(item);
          if (author.userId > 0 || author.portrait.length > 0) {
            this.openAuthor(author);
          } else {
            this.openTarget(item, this.isCurrentLayerThread(item));
          }
        })

        if (!item.deleted) {
          Row() {
            PostLikeButton({
              liked: this.vmForItem(item).isTargetLiked(item),
              count: this.vmForItem(item).targetAgreeCount(item),
              resetKey: `notify-target:${item.key()}`,
              iconSize: 14,
              textSize: 12,
              minTapHeight: 24,
              buttonPadding: { left: 6, right: 2, top: 2, bottom: 2 },
              onToggle: (): void => {
                void this.vmForItem(item).toggleTargetLike(this.context(), item)
                  .then((msg: string): void => { this.showToast(msg); });
              }
            })
          }
          .onClick((): void => {
            // 阻止事件穿透到引用灰框与卡片点击
          })
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Text() {
        PostContentInline({
          pieces: ContentPiece.splitTextAndEmoji(this.currentLayerContent(item)),
          emojiSize: 17,
          textColor: item.deleted ? AppTheme.TEXT_MUTED : AppTheme.TEXT_MAIN,
          accentColor: AppTheme.ACCENT,
          onActivate: (piece: ContentPiece): void => { openContentPiece(piece, this.getUIContext()); }
        })
      }
      .fontSize(13.5)
      .lineHeight(19.5)
      .fontWeight(this.isCurrentLayerThread(item) ? FontWeight.Medium : FontWeight.Normal)
      .fontColor(item.deleted ? AppTheme.TEXT_MUTED : AppTheme.TEXT_MAIN)
      .maxLines(3)
      .textOverflow({ overflow: TextOverflow.Ellipsis })
      .width('100%')
    }
    .width('100%')
    .padding(10)
    .margin({ top: 10, bottom: 10 })
    .borderRadius(10)
    .backgroundColor(this.quoteBgColor())
    .alignItems(HorizontalAlign.Start)
    .onClick(() => { this.openTarget(item, this.isCurrentLayerThread(item)); })
  }

  /** 底部通栏：与 MyListPage / MyLikedPage 保持一致，左下角吧头像+吧名（可点进吧），右下角时间 */
  @Builder
  NotifyCardFooter(item: NotifyItem) {
    Row({ space: 12 }) {
      if (item.deleted) {
        Row({ space: 6 }) {
          SymbolGlyph($r('sys.symbol.exclamationmark_circle'))
            .fontSize(14)
            .maxFontScale(1)
            .fontColor([AppTheme.TEXT_MUTED])
          Text(item.kind === 'reply' ? '原帖已删除' : '原内容已删除')
            .fontSize(12.5)
            .fontColor(AppTheme.TEXT_MUTED)
            .maxLines(1)
        }
        .alignItems(VerticalAlign.Center)
        .padding({ top: 2, bottom: 2, right: 4 })
      } else if (item.forumName.length > 0) {
        Row({ space: 6 }) {
          ForumAvatarImage({
            url: item.forumAvatar,
            forumName: item.forumName,
            avatarSize: 18,
            radius: 5,
            fontSize: 10,
            onLoadError: (): void => { void this.vmForItem(item).retryAvatar(this.context(), item.forumName); }
          })
          Text(this.forumLabel(item.forumName))
            .fontSize(12.5)
            .fontColor(AppTheme.TEXT_SUB)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .constraintSize({ maxWidth: 160 })
        }
        .alignItems(VerticalAlign.Center)
        .padding({ top: 2, bottom: 2, right: 4 })
        .onClick(() => { this.openForum(item.forumName); })
      }

      Blank().layoutWeight(1)

      if (item.timeMs > 0) {
        Text(this.timeText(item.timeMs))
          .fontSize(12)
          .fontFeature('"tnum" 1')
          .fontColor(AppTheme.TEXT_MUTED)
      }
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  MentionRow(item: NotifyItem) {
    FeedListCardShell({
      onTap: (): void => { this.openTarget(item); },
      content: (): void => { this.MentionRowBody(item); }
    })
  }

  @Builder
  MentionRowBody(item: NotifyItem) {
    Row({ space: 12 }) {
      AvatarComponent({ url: item.avatar, avatarSize: 38, fallbackName: item.displayName() })
        .onClick(() => { this.openUser(item); })
      Column({ space: 5 }) {
        Row({ space: 6 }) {
          Text(item.displayName())
            .fontSize(14.5).fontWeight(FontWeight.Medium).fontColor(AppTheme.TEXT_MAIN)
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            .onClick(() => { this.openUser(item); })
          Text(item.kind === 'agree' ? '赞了你的内容' : item.kind === 'at' ? '提到了你' : '回复了你')
            .fontSize(12.5).fontColor(AppTheme.TEXT_SUB)
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
        }
        .width('100%')
        if (item.deleted) {
          Text('原内容已删除').fontSize(13).fontColor(AppTheme.TEXT_SUB)
        }
        if (item.title.length > 0) {
          Text() {
            PostContentInline({
              pieces: ContentPiece.splitTextAndEmoji(item.title),
              emojiSize: 16,
              textColor: AppTheme.TEXT_MAIN,
              accentColor: AppTheme.ACCENT,
              onActivate: (): void => {}
            })
          }
          .fontSize(14).fontWeight(FontWeight.Medium).fontColor(AppTheme.TEXT_MAIN)
          .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
        }
        if (this.lineOf(item).length > 0) {
          Text() {
            PostContentInline({
              pieces: ContentPiece.splitTextAndEmoji(this.lineOf(item)),
              emojiSize: 16,
              textColor: AppTheme.TEXT_MAIN,
              accentColor: AppTheme.ACCENT,
              onActivate: (): void => {}
            })
          }
          .fontSize(13.5).fontColor(AppTheme.TEXT_MAIN).maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
        }
        if (item.timeMs > 0) {
          Text(this.timeText(item.timeMs))
            .fontSize(11.5).fontFeature('"tnum" 1').fontColor(AppTheme.TEXT_MUTED)
        }
        if (item.quoteContent.length > 0 && item.excerpt.length > 0 && item.quoteContent !== item.excerpt) {
          Text(`我的内容：${item.quoteContent}`).fontSize(12).fontColor(AppTheme.TEXT_SUB)
            .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(14).fontColor([AppTheme.ARROW_ROW])
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
  }

  /** 时间文案：与全站统一（`model/TimeText`），不再自带一份「当天只给时分」的实现。 */
  private timeText(timeMs: number): string {
    return formatFeedTime(timeMs, Date.now());
  }
}
