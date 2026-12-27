import { motionConfig } from '../common/appearance/MotionPolicy';
import { haptics } from '../common/appearance/Haptics';
import { topBarBlurStore } from '../common/appearance/TopBarBlurStore';
import { buildHdsTitleBarBlurStyle } from '../common/appearance/TopBarBlurStyleBuilder';
import { TOP_BAR_FOG_SCROLL_THRESHOLD_VP, TopBarFogScrim } from '../components/TopBarBlurScrim';
import { UiLayout } from '../common/appearance/UiLayout';
import { FONT_SCALE_MAX_CHROME } from '../common/appearance/FontSizeScale';
import { PageState, ListFooter } from '../components/PageState';
import { PullRefreshHeader, PULL_REFRESH_OFFSET } from '../components/RefreshSpinner';
import { FollowButton } from '../components/FollowButton';
import { ForumActionButton } from '../components/ForumActionButton';
import { GlassBackButton } from '../components/GlassBackButton';
import { GlassCircleButton } from '../components/GlassCircleButton';
import { buildShareMoreMenu } from '../components/ShareMenuHelper';
import {
  buildUserShareUrl, formatShareDescription, formatShareTitle
} from '../model/SharePayload';
import { ShareWebPageOptions, shareWebPage } from '../utils/SystemShare';
import { MaterialTabs } from '../components/MaterialTabs';
import { MaterialSlot } from '../common/material/MaterialConfig';
import { materialManager } from '../common/material/MaterialManager';
import { UserGrowthBadge } from '../components/UserGrowthBadge';
import { FollowChanges, followChanges } from '../viewmodel/FollowActionVM';
/** 官方公开个人主页：资料、社交列表、帖子/回复/关注的吧，沿用鸿蒙共享导航。 */
import { common } from '@kit.AbilityKit';
import { ContainerReader, Size, UIUtils } from '@kit.ArkUI';
import { authSession } from '../auth/AuthSession';
import { HdsNavDestination } from '@kit.UIDesignKit';
import { AvatarComponent } from '../components/AvatarComponent';
import { ThreadPreviewCard } from '../components/ThreadPreviewCard';
import {
  ImageQuality, ViewerImage, avatarSource, avatarVariantForQuality, viewerImagesForFeed
} from '../model/ImageLoadPolicy';
import { ImageLoadStore, imageLoadStore } from '../common/appearance/ImageLoadStore';
import { ImageViewer } from '../components/ImageViewer';
import { ImageTransitionSource, closeImageTransition, imageLayerRetentionTransition } from '../components/ImageTransition';
import { ThreadCardActionsVM, buildCardShareMeta } from '../viewmodel/ThreadCardActionsVM';
import { formatFeedTime } from '../model/TimeFormatter';
import { UserPostItem, userReplyKey } from '../model/MyContent';
import { ListDataSource } from '../model/ListDataSource';
import { profilePortrait } from '../model/PageDirectory';
import { ContentPiece, portraitUrl } from '../model/ThreadDetail';
import { displayName, formatCount, ProfileForum, UserProfileInfo } from '../model/UserProfile';
import { NavigationService, UserPageParams } from '../navigation/AppNavigation';
import { openContentPiece } from '../navigation/ContentNavigation';
import { UserPageVM } from '../viewmodel/UserPageVM';
import { contentDeletionRevision } from '../viewmodel/ContentDeletionRevision';
import { AppTheme } from '../theme/Theme';
import { CardSurfaceStyle } from '../common/appearance/CardSurfaceStyle';
import { feedCardStyleStore } from '../common/appearance/FeedCardStyleStore';
import { visualThemeStore } from '../common/appearance/VisualThemeStore';
import { themeModeStore } from '../common/appearance/ThemeModeStore';
import { ThreadCardLayout } from '../common/appearance/ThreadCardLayout';
import { windowBreakpoint } from '../common/appearance/WindowBreakpointStore';
import {
  FEED_CONTAINER_BREAKPOINTS, FeedGridMetrics, maxFeedMediaHeightVp, resolveFeedGridMetrics
} from '../common/appearance/ContainerLayout';
import { FeedAnchorGuard, threadReuseId } from '../model/FeedHeightEstimator';
import { syncFeedWaterFlowSections } from '../components/FeedWaterFlowHelper';
import {
  containerFeedContentWidthVp, containerReadingMaxCapVp, containerReadingMaxWidth, resolveContainerWidthVp
} from '../common/appearance/ContainerLayout';
import { avatarTrace } from '../utils/AvatarTrace';
import { ForegroundRefresh, foregroundRefresh } from '../viewmodel/ForegroundRefresh';
import { STATUS_BAR_FALLBACK_VP, readStatusBarVp } from '../utils/SafeArea';

/** 卡片右上按钮在布局里只占视觉高度 32（触控由 `ForumActionButton` 的 responseRegion 补到 44）。
 *  用 44 占位会让视觉底边离行底 6vp，右排按钮与头像底边就对不齐。 */
const PROFILE_ACTION_LAYOUT_H: number = 32;
const USER_NAV_BAR_HEIGHT: number = 52;
const USER_TAB_BAR_HEIGHT: number = 40;
const USER_TAB_TOP_PADDING: number = 4;

@ComponentV2
export struct UserPage {
  @Local pageVisible: boolean = false;
  @Local foreground: ForegroundRefresh = foregroundRefresh;
  private foregroundRevision: number = foregroundRefresh.revision;
  private outerScroller: Scroller = new Scroller();
  private tabSwiperController: SwiperController = new SwiperController();
  @Local tabBarInnerWidth: number = 0;
  @Local private tabBarOuterWidth: number = 0;
  @Local private outerScrollOffset: number = 0;
  @Local private profileHeaderHeight: number = 0;
  @Local private tabsDocked: boolean = false;
  @Local private pageViewportH: number = 700;
  @Local private pageViewportW: number = 360;
  private initialSwiperIndex: number = 0;
  @Local tabSwipeProgress: number = 0;
  @Local isSwipingTab: boolean = false;
  @Local private containerSize: Size = { width: 0, height: 0 };
  @Local private containerWidthBp: WidthBreakpoint = WidthBreakpoint.WIDTH_SM;

  @Monitor('foreground.revision', 'pageVisible')
  onForegroundRefresh(): void {
    if (!this.pageVisible || this.foregroundRevision === this.foreground.revision) { return; }
    this.foregroundRevision = this.foreground.revision;
    const uid: number = this.vm.profile.uid || this.routeParams?.uid || 0;
    if (authSession.isLoggedIn() && uid === authSession.snapshot.uid) {
      void this.foreground.refreshAvatar(this.context());
    }
  }
  @Local pullRefreshDragging: boolean = false;
  private refreshHapticFired: boolean = false;
  @Param routeParams: UserPageParams | undefined = undefined;
  @Local vm: UserPageVM = new UserPageVM();
  @Local statusBarH: number = STATUS_BAR_FALLBACK_VP;
  @Local refreshing: boolean = false;
  @Local changes: FollowChanges = followChanges;
  private relationshipRefreshPending: boolean = false;
  private deletionRevision: number = contentDeletionRevision();

  @Monitor('vm.loading', 'vm.loadingMore', 'pageVisible')
  refreshAfterDeletion(): void {
    if (!this.pageVisible || this.vm.loading || this.vm.loadingMore ||
      this.deletionRevision === contentDeletionRevision()) { return; }
    this.deletionRevision = contentDeletionRevision();
    this.relationshipRefreshPending = true;
    this.applyRelationshipRefresh();
  }
  @Monitor('changes.users', 'changes.forums')
  refreshRelationships(): void {
    this.relationshipRefreshPending = true;
    this.applyRelationshipRefresh();
  }
  @Monitor('vm.loading', 'vm.loadingMore')
  applyRelationshipRefresh(): void {
    if (!this.relationshipRefreshPending || this.vm.loading || this.vm.loadingMore) { return; }
    this.relationshipRefreshPending = false;
    this.vm.refresh(this.context());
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

  private isForumTab(): boolean {
    return this.vm.tab === 2;
  }

  @Local itemSource: ListDataSource<UserPostItem> = new ListDataSource<UserPostItem>();
  @Local forumSource: ListDataSource<ProfileForum> = new ListDataSource<ProfileForum>();

  private userItemKey(item: UserPostItem): string {
    return this.vm.tab === 1 ? userReplyKey(item) : String(item.tid);
  }

  @Monitor('vm.items', 'vm.tab')
  syncUserItems(): void {
    this.itemSource.sync(this.vm.items,
      (item: UserPostItem): string => this.userItemKey(item),
      (item: UserPostItem): string => this.vm.tab === 1 ? userReplyKey(item) : String(item.tid));
  }

  @Monitor('vm.forums')
  syncUserForums(): void {
    this.forumSource.sync(this.vm.forums,
      (forum: ProfileForum): string => `${forum.name}-${forum.avatar}`,
      (forum: ProfileForum): string => forum.name);
  }
  private cardActions: ThreadCardActionsVM = new ThreadCardActionsVM();
  private userSharing: boolean = false;
  @Local viewerImages: string[] = [];
  @Local viewerItems: ViewerImage[] = [];
  @Local viewerIndex: number = 0;
  @Local imageLoad: ImageLoadStore = imageLoadStore;
  private avatarTransition: ImageTransitionSource = new ImageTransitionSource();

  private context(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }
  private headerHeight(): number {
    return this.statusBarH + USER_NAV_BAR_HEIGHT;
  }

  private tabBarRowHeight(): number {
    return USER_TAB_BAR_HEIGHT + USER_TAB_TOP_PADDING + (this.isFullBleed() ? 6 : 12);
  }

  private tabsOverlayY(): number {
    const base: number = this.headerHeight();
    return Math.max(base, base + this.profileHeaderHeight - this.outerScrollOffset);
  }

  private syncTabsSticky(): void {
    let offset: number = 0;
    try {
      offset = Math.max(0, this.outerScroller.currentOffset().yOffset);
    } catch (_err) {
      return;
    }
    if (Math.abs(offset - this.outerScrollOffset) > 0.5) {
      this.outerScrollOffset = offset;
    }
    const docked: boolean = this.profileHeaderHeight > 0 && offset >= this.profileHeaderHeight - 0.5;
    if (docked !== this.tabsDocked) {
      this.tabsDocked = docked;
    }
  }

  private selectProfileTab(targetTab: number): void {
    const targetIndex: number = targetTab === 2 ? 1 : 0;
    this.isSwipingTab = false;
    this.tabSwiperController.changeIndex(targetIndex, !motionConfig.isOff);
    motionConfig.animate(this.getUIContext(), motionConfig.responsiveParam(), (): void => {
      this.tabSwipeProgress = targetIndex;
    });
    if (this.vm.tab !== targetTab) {
      void this.vm.selectTab(this.context(), targetTab);
    }
  }

  @Monitor('vm.tab')
  syncTabSwipeProgress(): void {
    if (this.isSwipingTab) { return; }
    const targetIndex: number = this.vm.tab === 2 ? 1 : 0;
    if (this.tabSwipeProgress !== targetIndex) {
      this.tabSwipeProgress = targetIndex;
    }
  }

  aboutToAppear(): void {
    readStatusBarVp(this.context()).then((vp: number) => { this.statusBarH = vp; }).catch(() => {});
    const initialTab: number = this.routeParams?.tab === 2 ? 2 : 0;
    this.initialSwiperIndex = initialTab === 2 ? 1 : 0;
    this.tabSwipeProgress = this.initialSwiperIndex;
    this.vm.initialize(this.context(), this.routeParams?.uid ?? 0,
      profilePortrait(this.routeParams?.portrait ?? ''), initialTab);
    if (this.isSelf() && !authSession.snapshot.socialLoaded) {
      void authSession.refreshProfile(this.context(), false);
    }
  }

  @Monitor('vm.profileLoaded')
  onProfileLoaded(): void {
    if (this.vm.profileLoaded && this.isSelf() && !authSession.snapshot.socialLoaded) {
      void authSession.refreshProfile(this.context(), false);
    }
  }
  private name(): string { return displayName(this.vm.profile, this.routeParams?.name || '贴吧用户'); }

  /**
   * 名字下面一行元信息：性别、贴吧 ID、吧龄、IP 归属地。
   *
   * 「贴吧 ID」按官方 App 口径只认贴吧号（`tieba_uid`）；没设置时**不能**把协议用的 `uid` 顶上并继续叫
   * 「贴吧 ID」——那是两套编号，混着显示就是"软件里的 ID 和官方对不上"。回退时如实标成 `uid`。
   */
  private metaText(): string {
    if (!this.vm.profileLoaded) { return ''; }
    const profile: UserProfileInfo = this.vm.profile;
    const parts: string[] = [];
    if (profile.sex === 1) { parts.push('男'); }
    else if (profile.sex === 2) { parts.push('女'); }
    if (profile.tiebaUid.length > 0) { parts.push(`贴吧 ID ${profile.tiebaUid}`); }
    else if (profile.uid > 0) { parts.push(`uid ${profile.uid}`); }
    if (profile.tbAge.length > 0) { parts.push(`吧龄 ${profile.tbAge}年`); }
    if (profile.ipAddress.length > 0) { parts.push(profile.ipAddress); }
    return parts.join('  ');
  }

  /** 成长等级只认服务端明确给的正值：pb 里 0 与「没读到」不可区分，不编「Lv.0」。 */
  private showLevel(): boolean {
    return this.vm.profileLoaded && this.vm.profile.levelId > 0;
  }

  /** 本人主页不给「私信」入口：那会开一个自己跟自己的会话。 */
  private isSelf(): boolean {
    const uid: number = this.vm.profile.uid || this.routeParams?.uid || 0;
    return authSession.isLoggedIn() && uid === authSession.snapshot.uid;
  }

  private expLoaded(): boolean {
    return authSession.snapshot.socialLoaded || this.vm.profile.levelTargetScore > 0 || this.vm.profile.levelScore > 0;
  }

  private expLevelId(): number {
    if (authSession.snapshot.socialLoaded && authSession.snapshot.levelId >= 0) {
      return authSession.snapshot.levelId;
    }
    if (this.vm.profileLoaded && this.vm.profile.levelId > 0) {
      return this.vm.profile.levelId;
    }
    return -1;
  }

  private displayLevelId(): number {
    if (this.isSelf()) {
      return this.expLevelId();
    }
    return this.showLevel() ? this.vm.profile.levelId : -1;
  }

  private expScore(): number {
    if (this.vm.profile.levelTargetScore > 0 || this.vm.profile.levelScore > 0) {
      return this.vm.profile.levelScore;
    }
    return authSession.snapshot.levelScore;
  }

  private expTargetScore(): number {
    if (this.vm.profile.levelTargetScore > 0) {
      return this.vm.profile.levelTargetScore;
    }
    return authSession.snapshot.levelTargetScore;
  }

  private expValueText(): string {
    if (!this.expLoaded()) { return '—'; }
    const score: number = this.expScore();
    const target: number = this.expTargetScore();
    if (target > 0) {
      return `${score}/${target}`;
    }
    if (score > 0) {
      return `经验 ${score}`;
    }
    return '—';
  }

  private expProgressPercent(): number {
    const target: number = this.expTargetScore();
    if (!this.expLoaded() || target <= 0) { return 0; }
    const ratio: number = Math.min(1, Math.max(0, this.expScore() / target));
    return Math.round(ratio * 100);
  }

  /**
   * 经验条底轨色：用**中性叠加色**，不用 `SURFACE_MUTED`。
   *
   * 这一格直接落在页面背景上（`AppTheme.BG`），而 `SURFACE_MUTED`（浅色 #F0F0F4、纸色 #EFEAE0）
   * 与背景（#F2F2F7 / #F3EEE4）几乎是同一个灰，整条底轨看不出来、右端边界也糊。
   * 0.09 黑 / 0.14 白在深浅两套背景下都能压出可见边界，且不随主题色偏移。
   */
  private expTrackColor(): ResourceColor {
    return themeModeStore.isDark ? '#24FFFFFF' : '#17000000';
  }

  /**
   * 头像来源：本人主页用当前共享资料里的服务端头像，不用路由 portrait、也不用编辑页的本机候选预览；
   * 他人主页用本页 VM 自己读到的资料与展示版本。
   */
  private avatarUrl(): string {
    const uid: number = this.vm.profile.uid || this.routeParams?.uid || 0;
    const own: boolean = authSession.isLoggedIn() && uid === authSession.snapshot.uid;
    const shared: string = own ? authSession.snapshot.portrait : '';
    const source: string = shared.length > 0
      ? shared : (this.vm.profile.portrait || profilePortrait(this.routeParams?.portrait ?? ''));
    return portraitUrl(source, own ? authSession.avatarRevision : this.vm.avatarRevision);
  }
  private avatarPreviewUrl(): string {
    const _rev: number = this.imageLoad.revision;
    if (_rev < 0) { return ''; }
    return avatarSource(this.avatarUrl(), this.imageLoad.currentPolicy());
  }

  /** 本人主页的图片加载/失败打点：只证明加载结果，不证明内容已更新。 */
  private ownAvatarTraceTag(): string {
    const uid: number = this.vm.profile.uid || this.routeParams?.uid || 0;
    return authSession.isLoggedIn() && uid === authSession.snapshot.uid ? 'self' : '';
  }
  private statCount(index: number): string {
    if (!this.vm.profileLoaded) { return '—'; }
    const values: number[] = [this.vm.profile.totalAgreeNum, this.vm.profile.concernNum,
      this.vm.profile.fansNum, this.vm.profile.likeForumNum];
    return formatCount(values[index]);
  }
  private openSocial(kind: 'fans' | 'following'): void {
    if (!this.vm.profileLoaded || this.vm.profile.uid <= 0) { return; }
    NavigationService.openDirectory({ kind, id: this.vm.profile.uid });
  }

  /** 个人主页发私信：已有会话直接进；没有就先开一个本地直聊会话（groupId 待首条回执补齐）。 */
  private openChat(): void {
    if (!authSession.isLoggedIn()) {
      this.getUIContext().getPromptAction().showToast({ message: '登录后才能发私信' });
      return;
    }
    const uid: number = this.vm.profile.uid || this.routeParams?.uid || 0;
    if (!Number.isSafeInteger(uid) || uid <= 0) {
      this.getUIContext().getPromptAction().showToast({ message: '没有取得可用的用户身份' });
      return;
    }
    NavigationService.openChat({
      peerUidText: String(uid),
      peerName: this.name(),
      peerPortrait: this.vm.profile.portrait || this.routeParams?.portrait || ''
    });
  }
  private openPost(item: UserPostItem): void {
    NavigationService.openThreadDetail({ tid: item.tid, forumName: item.forumName,
      targetPid: this.vm.tab === 1 && item.pid > 0 ? item.pid : undefined,
      targetIsSubPost: this.vm.tab === 1 && item.pid > 0 && item.isComment ? true : undefined });
  }

  private userShareTitle(): string {
    const nick: string = this.name().trim();
    return formatShareTitle(nick.length > 0 ? `${nick}的贴吧主页` : '', '贴吧用户主页');
  }

  private userShareUrl(): string {
    const uid: number = this.vm.profile.uid || this.routeParams?.uid || 0;
    const portrait: string = this.vm.profile.portrait || this.routeParams?.portrait || '';
    return buildUserShareUrl(uid, portrait);
  }

  private userShareDescription(): string {
    const parts: string[] = [];
    if (this.vm.profile.intro.trim().length > 0) {
      parts.push(this.vm.profile.intro.trim());
    }
    if (this.vm.profileLoaded) {
      if (this.vm.profile.fansNum > 0) {
        parts.push(`${formatCount(this.vm.profile.fansNum)} 粉丝`);
      }
      if (this.vm.profile.likeForumNum > 0) {
        parts.push(`关注 ${formatCount(this.vm.profile.likeForumNum)} 个吧`);
      }
    }
    return formatShareDescription(parts);
  }

  private async shareUserProfile(): Promise<void> {
    if (this.userSharing) { return; }
    const url: string = this.userShareUrl();
    if (url.length === 0) {
      this.getUIContext().getPromptAction().showToast({ message: '用户主页链接暂不可用' });
      return;
    }
    this.userSharing = true;
    try {
      const opts: ShareWebPageOptions = new ShareWebPageOptions();
      opts.description = this.userShareDescription();
      opts.thumbnailUrl = this.avatarUrl();
      await shareWebPage(this.context(), this.userShareTitle(), url, opts);
    } catch (_) {
      this.getUIContext().getPromptAction().showToast({ message: '暂时无法打开系统分享，请稍后重试' });
    } finally {
      this.userSharing = false;
    }
  }

  @Builder
  UserNavBar() {
    Column() {
      Row({ space: 10 }) {
        GlassBackButton({ onTap: (): void => { NavigationService.back(); } })
        Text('个人主页')
          .fontSize(UiLayout.HEADER_TITLE)
          .maxFontScale(FONT_SCALE_MAX_CHROME)
          .fontWeight(600)
          .fontColor(AppTheme.TEXT_MAIN)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
        Row({ space: 8 }) {
          GlassCircleButton({ symbol: $r('sys.symbol.share'), iconSize: 21,
            accessibilityLabel: '分享个人主页', onTap: (): void => { void this.shareUserProfile(); } })
            .id('user-share-button')
          GlassCircleButton({ symbol: $r('sys.symbol.more'), iconSize: 21,
            accessibilityLabel: '更多操作', onTap: (): void => {} })
            .id('user-more-button')
            .bindMenu(buildShareMoreMenu(this.getUIContext(), this.userShareTitle(),
              this.userShareUrl(), this.userShareDescription()))
        }
        .alignItems(VerticalAlign.Center)
        .clip(false)
      }
      .width('100%')
      .height(USER_NAV_BAR_HEIGHT)
      .margin({ top: this.statusBarH })
      .padding({ left: 12, right: 12 })
      .alignItems(VerticalAlign.Center)
      .clip(false)
    }
    .width('100%')
    .height('100%')
    .alignItems(HorizontalAlign.Start)
    .clip(false)
    .transition(TransitionEffect.IDENTITY)
  }

  @Builder
  CapsuleTabContent() {
    Row() {
      Stack({ alignContent: Alignment.Start }) {
        if (this.tabBarInnerWidth > 0) {
          Row()
            .width(this.tabBarInnerWidth / 2)
            .height(32)
            .borderRadius(16)
            .backgroundColor(themeModeStore.isDark ? '#33FFFFFF' : '#14000000')
            .translate({ x: this.tabSwipeProgress * (this.tabBarInnerWidth / 2) })
            .animation(this.isSwipingTab ? { duration: 0 } : motionConfig.responsiveParam())
        }
        Row() {
          this.CapsuleTabItem('帖子', 0)
          this.CapsuleTabItem('关注的吧', 2)
        }
        .width('100%')
        .height(32)
        .alignItems(VerticalAlign.Center)
      }
      .width('100%')
      .height(32)
      .onSizeChange((_old: SizeOptions, area: SizeOptions): void => {
        const w: number = Number(area.width);
        if (w > 0 && Math.abs(w - this.tabBarInnerWidth) > 0.5) {
          this.tabBarInnerWidth = w;
        }
      })
    }
    .width('100%')
    .height(USER_TAB_BAR_HEIGHT)
    .padding(4)
    .borderRadius(USER_TAB_BAR_HEIGHT / 2)
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  CapsuleTabMaterialBody() {
    if (materialManager.useArkUI) {
      Row() {
        this.CapsuleTabContent()
      }
      .width(this.tabBarOuterWidth)
      .height(USER_TAB_BAR_HEIGHT)
      .borderRadius(USER_TAB_BAR_HEIGHT / 2)
      .backgroundColor(Color.Transparent)
      .systemMaterial(materialManager.officialOf(MaterialSlot.BOTTOM_FLOATING_BAR, true, true))
    } else {
      this.CapsuleTabContent()
    }
  }

  @Builder
  CapsuleTabBar() {
    Row() {
      if (this.tabsDocked && this.tabBarOuterWidth > 0) {
        MaterialTabs({
          slot: MaterialSlot.BOTTOM_FLOATING_BAR,
          barHeight: USER_TAB_BAR_HEIGHT,
          barWidth: this.tabBarOuterWidth,
          applyShadow: true,
          componentMaterial: true,
          barContent: (): void => { this.CapsuleTabMaterialBody(); }
        })
          .width(this.tabBarOuterWidth)
          .height(USER_TAB_BAR_HEIGHT)
          .borderRadius(USER_TAB_BAR_HEIGHT / 2)
          .clip(false)
      } else {
        Row() {
          this.CapsuleTabContent()
        }
        .width('100%')
        .height(USER_TAB_BAR_HEIGHT)
        .borderRadius(USER_TAB_BAR_HEIGHT / 2)
        .backgroundColor(AppTheme.CARD)
        .border(CardSurfaceStyle.subReplyBorder())
      }
    }
    .width('100%')
    .height(this.tabBarRowHeight())
    .padding({
      left: ThreadCardLayout.CARD_OUTER_MARGIN,
      right: ThreadCardLayout.CARD_OUTER_MARGIN,
      top: USER_TAB_TOP_PADDING,
      bottom: this.isFullBleed() ? 6 : 12
    })
    .alignItems(VerticalAlign.Center)
    .clip(false)
    .onSizeChange((_old: SizeOptions, area: SizeOptions): void => {
      const inner: number = Math.max(0, Number(area.width) - ThreadCardLayout.CARD_OUTER_MARGIN * 2);
      if (inner > 0 && Math.abs(inner - this.tabBarOuterWidth) > 0.5) {
        this.tabBarOuterWidth = inner;
      }
    })
  }

  private isTabLabelActive(targetTab: number): boolean {
    return targetTab === 2 ? this.tabSwipeProgress >= 0.5 : this.tabSwipeProgress < 0.5;
  }

  @Builder
  CapsuleTabItem(label: string, targetTab: number) {
    Row() {
      Text(label)
        .fontSize(15)
        .fontWeight(this.isTabLabelActive(targetTab) ? FontWeight.Bold : FontWeight.Medium)
        .fontColor(this.isTabLabelActive(targetTab)
          ? AppTheme.ACCENT
          : AppTheme.TEXT_SUB)
        .maxLines(1)
    }
    .layoutWeight(1)
    .height(32)
    .borderRadius(16)
    .backgroundColor(Color.Transparent)
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .onClick((): void => { this.selectProfileTab(targetTab); })
  }

  @Builder
  PullHeader() {
    PullRefreshHeader({ inset: this.headerHeight(), active: this.refreshing || this.pullRefreshDragging })
  }

  build() {
    HdsNavDestination() {
      ContainerReader({
        size: this.containerSize!!,
        widthBreakpoint: this.containerWidthBp!!
      }) {
        Stack() {
        Column() {
          Refresh({ refreshing: $$this.refreshing, builder: (): void => { this.PullHeader(); } }) {
            Scroll(this.outerScroller) {
              Column() {
                Row()
                  .width('100%')
                  .height(this.headerHeight())
                  .accessibilityLevel('no')
                  .hitTestBehavior(HitTestMode.None)
                Column() {
                  this.ProfileCard()
                  if (this.vm.profileError.length > 0) {
                    Row() {
                      PageState({ compact: true, title: '读取失败', message: this.vm.profileError, actionLabel: '重试',
                        onAction: (): void => { void this.vm.refresh(this.context()); } })
                    }
                    .width('100%')
                    .padding({ left: ThreadCardLayout.CARD_OUTER_MARGIN, right: ThreadCardLayout.CARD_OUTER_MARGIN, bottom: 10 })
                  }
                }
                .width('100%')
                .onSizeChange((_old: SizeOptions, area: SizeOptions): void => {
                  const h: number = Number(area.height);
                  if (h > 0 && Math.abs(h - this.profileHeaderHeight) > 0.5) {
                    this.profileHeaderHeight = h;
                    this.syncTabsSticky();
                  }
                })
                Row()
                  .width('100%')
                  .height(this.tabBarRowHeight())
                  .accessibilityLevel('no')
                  .hitTestBehavior(HitTestMode.None)

                Swiper(this.tabSwiperController) {
                  WaterFlow({
                    scroller: this.userPostScroller,
                    sections: this.userPostSections,
                    layoutMode: WaterFlowLayoutMode.SLIDING_WINDOW
                  }) {
                    if (!this.isForumTab() && this.vm.error.length > 0) {
                      FlowItem() {
                        PageState({ compact: true, title: '读取失败', message: this.vm.error, actionLabel: '重试',
                          onAction: (): void => { void this.vm.load(this.context()); } })
                      }
                      .width('100%')
                      .padding({ left: ThreadCardLayout.CARD_OUTER_MARGIN, right: ThreadCardLayout.CARD_OUTER_MARGIN, bottom: 10 })
                    }
                    LazyForEach(this.itemSource, (item: UserPostItem) => {
                      FlowItem() {
                        this.ThreadCard(item)
                      }
                      .width('100%')
                      .reuse({
                        reuseId: (): string => threadReuseId(this.userGridMetrics().cardMode, item.images.length, false)
                      })
                    }, (item: UserPostItem) => this.userItemKey(item))
                    if (this.vm.items.length === 0) {
                      FlowItem() {
                        if (this.isForumTab()) {
                          PageState({ loading: true, message: '正在加载…' })
                        } else if (this.vm.error.length === 0 && this.vm.profileError.length === 0) {
                          PageState({ loading: this.vm.loading,
                            message: this.vm.loading ? '正在加载…' : '暂无可见内容' })
                        }
                      }.width('100%')
                    }
                    FlowItem() {
                      if (this.vm.items.length > 0) {
                        ListFooter({ loading: !this.isForumTab() && this.vm.loadingMore,
                          error: !this.isForumTab() ? this.vm.pagingError : '',
                          hasMore: !this.isForumTab() && this.vm.hasMore,
                          endText: '已经到底了~', onRetry: (): void => { void this.vm.load(this.context(), true); } })
                      }
                    }.width('100%')
                  }
                  .width('100%')
                  .height('100%')
                  .cachedCount(Math.max(3, this.userGridMetrics().columns * 3))
                  .edgeEffect(motionConfig.edgeEffect())
                  .nestedScroll({
                    scrollForward: NestedScrollMode.PARENT_FIRST,
                    scrollBackward: NestedScrollMode.SELF_FIRST
                  })
                  .onAppear(() => { this.syncUserPostSections(); })
                  .onScrollIndex((first: number, last: number): void => {
                    this.userPostAnchor.onScrollIndex(first);
                    const prefetch: number = Math.max(12, this.userGridMetrics().columns * 6);
                    if (!this.isForumTab() && this.vm.pagingError.length === 0 &&
                      last + prefetch >= this.vm.items.length) {
                      void this.vm.load(this.context(), true);
                    }
                  })

                  List({ space: 0 }) {
                    if (this.isForumTab() && this.vm.error.length > 0) {
                      ListItem() {
                        PageState({ compact: true, title: '读取失败', message: this.vm.error, actionLabel: '重试',
                          onAction: (): void => { void this.vm.load(this.context()); } })
                      }
                      .padding({ left: ThreadCardLayout.CARD_OUTER_MARGIN, right: ThreadCardLayout.CARD_OUTER_MARGIN, bottom: 10 })
                    }
                    LazyForEach(this.forumSource, (forum: ProfileForum) => {
                      ListItem() {
                        UserForumRow({
                          forum: forum,
                          onTap: (): void => { NavigationService.openForum({ forumName: forum.name }); }
                        })
                      }
                      .padding({
                        left: this.isFullBleed() ? 0 : ThreadCardLayout.CARD_OUTER_MARGIN,
                        right: this.isFullBleed() ? 0 : ThreadCardLayout.CARD_OUTER_MARGIN,
                        bottom: this.isFullBleed() ? 0 : ThreadCardLayout.LIST_GAP
                      })
                    }, (forum: ProfileForum) => `${forum.name}-${forum.avatar}`)
                    if (this.vm.forums.length === 0) {
                      ListItem() {
                        if (!this.isForumTab()) {
                          PageState({ loading: true, message: '正在加载…' })
                        } else if (this.vm.error.length === 0 && this.vm.profileError.length === 0) {
                          PageState({ loading: this.vm.loading,
                            message: this.vm.loading ? '正在加载…' : '暂无可见内容' })
                        }
                      }
                    }
                    ListItem() {
                      if (this.vm.forums.length > 0) {
                        ListFooter({ loading: this.isForumTab() && this.vm.loadingMore,
                          error: this.isForumTab() ? this.vm.pagingError : '',
                          hasMore: this.isForumTab() && this.vm.hasMore,
                          endText: '已经到底了~', onRetry: (): void => { void this.vm.load(this.context(), true); } })
                      }
                    }
                  }
                  .width('100%')
                  .height('100%')
                  .cachedCount(3)
                  .edgeEffect(motionConfig.edgeEffect())
                  .nestedScroll({
                    scrollForward: NestedScrollMode.PARENT_FIRST,
                    scrollBackward: NestedScrollMode.SELF_FIRST
                  })
                  .onReachEnd((): void => {
                    if (this.isForumTab() && this.vm.pagingError.length === 0) {
                      void this.vm.load(this.context(), true);
                    }
                  })
                }
                .index(this.initialSwiperIndex)
                .width('100%')
                .height(Math.max(360, this.pageViewportH))
                .indicator(false)
                .loop(false)
                .duration(motionConfig.duration(280))
                .curve(motionConfig.swiperCurve())
                .onSizeChange((_old: SizeOptions, area: SizeOptions): void => {
                  const w: number = Number(area.width);
                  if (w > 0 && Math.abs(w - this.pageViewportW) > 0.5) {
                    this.pageViewportW = w;
                  }
                })
                .onGestureSwipe((index: number, extraInfo: SwiperAnimationEvent): void => {
                  const w: number = Math.max(1, this.pageViewportW);
                  const raw: number = index - (extraInfo.currentOffset / w);
                  this.isSwipingTab = true;
                  this.tabSwipeProgress = Math.max(0, Math.min(1, raw));
                })
                .onAnimationStart((_index: number, targetIndex: number): void => {
                  this.isSwipingTab = false;
                  motionConfig.animate(this.getUIContext(), motionConfig.responsiveParam(), (): void => {
                    this.tabSwipeProgress = targetIndex;
                  });
                })
                .onChange((index: number): void => {
                  this.isSwipingTab = false;
                  this.tabSwipeProgress = index;
                  const targetTab: number = index === 1 ? 2 : 0;
                  if (this.vm.tab !== targetTab) {
                    void this.vm.selectTab(this.context(), targetTab);
                  }
                })
              }
              .width('100%')
            }
            .width('100%')
            .height('100%')
            .constraintSize({ maxWidth: containerReadingMaxWidth(this.effectiveContainerWidth()) })
            .alignSelf(ItemAlign.Center)
            .scrollBar(BarState.Off)
            .edgeEffect(motionConfig.edgeEffect())
            .onDidScroll((): void => { this.syncTabsSticky(); })
          }.refreshOffset(PULL_REFRESH_OFFSET)
          .onStateChange((state: RefreshStatus) => {
            this.pullRefreshDragging = state === RefreshStatus.Drag || state === RefreshStatus.OverDrag;
            if (state === RefreshStatus.OverDrag) {
              if (!this.refreshHapticFired) {
                this.refreshHapticFired = true;
                haptics.refreshThreshold();
              }
            } else {
              this.refreshHapticFired = false;
            }
          }).layoutWeight(1).onRefreshing(async () => {
            // 用户明确下拉重试：允许强制换一次图片缓存键。
            try {
              const tasks: Promise<void>[] = [this.vm.refresh(this.context(), true)];
              if (this.isSelf()) {
                tasks.push(authSession.refreshOwnAvatarOnEntry(this.context(), true));
              }
              await Promise.all(tasks);
            } finally {
              this.refreshing = false;
            }
          })
        }.width('100%').height('100%').backgroundColor(AppTheme.BG)
        .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.TOP])
        .onSizeChange((_old: SizeOptions, area: SizeOptions): void => {
          const w: number = Number(area.width);
          const h: number = Number(area.height);
          if (w > 0 && Math.abs(w - this.pageViewportW) > 0.5) {
            this.pageViewportW = w;
          }
          if (h > 0 && Math.abs(h - this.pageViewportH) > 0.5) {
            this.pageViewportH = h;
          }
        })
        // 只记"这一页真的出现在屏幕上"，用来区分状态已发布与用户已看到。
        .onVisibleAreaChange([0.0, 1.0], (isVisible: boolean, ratio: number): void => {
          if (isVisible && ratio > 0) { avatarTrace('page-visible', 0, 'page=user'); }
        })
        TopBarFogScrim({
          visible: this.outerScrollOffset > TOP_BAR_FOG_SCROLL_THRESHOLD_VP && this.viewerImages.length === 0,
          coreHeight: this.headerHeight(),
          hdsPaired: true
        })
          .position({ x: 0, y: 0 })
        if (this.profileHeaderHeight > 0) {
          Row() {
            Column() {
              this.CapsuleTabBar()
            }
            .width('100%')
            .constraintSize({ maxWidth: containerReadingMaxWidth(this.effectiveContainerWidth()) })
          }
          .width('100%')
          .justifyContent(FlexAlign.Center)
          .position({ x: 0, y: this.tabsOverlayY() })
          .hitTestBehavior(HitTestMode.Default)
          .clip(false)
        }
        if (this.viewerImages.length > 0) {
          ImageViewer({ imageUrl: this.viewerImages[this.viewerIndex], imageUrls: this.viewerImages,
            images: this.viewerItems, initialIndex: this.viewerIndex,
            onClose: (): void => { this.viewerImages = []; this.viewerItems = []; } })
            .zIndex(100).transition(imageLayerRetentionTransition())
        }
        }.width('100%').height('100%')
      }
      .breakpointConfig({ width: [600, 840] })
      .width('100%')
      .height('100%')
    }
    .titleBar({
      style: buildHdsTitleBarBlurStyle(topBarBlurStore.snapshot(), true),
      content: { stackBuilder: (): void => { this.UserNavBar(); } }
    })
    .hideBackButton(true)
    .hideTitleBar(false)
    .systemBarStyle(
      { statusBarContentColor: AppTheme.statusBarColor(this.viewerImages.length > 0 || themeModeStore.isDark) },
      { statusBarContentColor: AppTheme.statusBarColor(this.viewerImages.length > 0 || themeModeStore.isDark) }
    )
    .bindToScrollable([this.outerScroller])
    .onBackPressed((): boolean => {
      if (this.viewerImages.length === 0) { return false; }
      closeImageTransition(this.getUIContext(), (): void => { this.viewerImages = []; });
      return true;
    })
    .onShown(() => {
      this.pageVisible = true;
      this.refreshAfterDeletion();
      if (authSession.isLoggedIn() && this.routeParams?.uid === authSession.snapshot.uid) {
        void this.foreground.refreshAvatar(this.context());
      }
    })
    .onHidden(() => { this.pageVisible = false; })
  }

  @Builder
  ProfileCard() {
    Column({ space: 16 }) {
      // 上排只有头像与右侧按钮：右排按底对齐，按钮视觉底边与头像底边严格齐平。
      Row() {
        Stack() {
          AvatarComponent({ url: this.avatarUrl(),
            avatarSize: 72, fallbackName: this.name(), traceTag: this.ownAvatarTraceTag() })
        }.width(72).height(72).borderRadius(36).clip(true)
          .geometryTransition(this.avatarPreviewUrl().length > 0
            ? this.avatarTransition.id(this.avatarPreviewUrl()) : '', { follow: true })
          .renderFit(RenderFit.RESIZE_FILL)
          .accessibilityText('查看头像')
          .onClick((): void => {
            const url: string = this.avatarUrl();
            if (url.length === 0) { return; }
            const item: ViewerImage = new ViewerImage();
            item.thumb = avatarVariantForQuality(url, ImageQuality.THUMB);
            item.high = avatarVariantForQuality(url, ImageQuality.HIGH);
            item.origin = avatarVariantForQuality(url, ImageQuality.ORIGINAL);
            item.fallback = url;
            const preview: string = this.avatarPreviewUrl();
            this.avatarTransition.open(this.getUIContext(), preview, item.transitionKey(), (): void => {
              this.viewerIndex = 0;
              this.viewerImages = [item.transitionKey()];
              this.viewerItems = [item];
            }, 0, preview.length > 0);
          })
        Blank()
        if (this.vm.profileLoaded || this.vm.profileError.length > 0) {
          Row({ space: 8 }) {
            if (this.isSelf()) {
              ForumActionButton({
                label: '编辑资料',
                actionSymbol: $r('sys.symbol.square_and_pencil'),
                pillWidth: 98,
                minTouchHeight: PROFILE_ACTION_LAYOUT_H,
                useMaterial: true,
                accessibilityLabel: '编辑资料',
                onTap: (): void => {
                  NavigationService.openProfileEdit({ profile: this.vm.profile });
                }
              })
            } else {
              ForumActionButton({ label: '私信', actionSymbol: $r('sys.symbol.message'),
                minTouchHeight: PROFILE_ACTION_LAYOUT_H,
                accessibilityLabel: `给 ${this.name()} 发私信`,
                onTap: (): void => { this.openChat(); } })
              FollowButton({ kind: 'user', targetId: this.vm.profile.uid || this.routeParams?.uid || 0,
                portrait: this.vm.profile.portrait || this.routeParams?.portrait || '', targetName: this.name(),
                minTouchHeight: PROFILE_ACTION_LAYOUT_H })
            }
          }.flexShrink(0)
        }
      }.width('100%').alignItems(VerticalAlign.Bottom)

      Column({ space: 6 }) {
        Row({ space: 6 }) {
          Text(this.name()).fontSize(23).fontWeight(FontWeight.Bold).fontColor(AppTheme.TEXT_MAIN)
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).flexShrink(1)
          if (this.displayLevelId() >= 0) { UserGrowthBadge({ level: this.displayLevelId(), regular: true }) }
        }.width('100%').alignItems(VerticalAlign.Center)

        if (this.metaText().length > 0) {
          Text(this.metaText()).fontSize(12).fontColor(AppTheme.TEXT_SUB).fontFeature('"tnum" 1')
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        }

        if (this.isSelf()) {
          this.ProfileExperienceBar()
        }
      }.width('100%').alignItems(HorizontalAlign.Start)

      if (this.vm.profile.intro.length > 0) {
        Text(this.vm.profile.intro).fontSize(14).fontColor(AppTheme.TEXT_SUB).lineHeight(22)
      }
      Row() {
        this.Stat('获赞', 0, (): void => {})
        this.Stat('关注', 1, (): void => { this.openSocial('following'); })
        this.Stat('粉丝', 2, (): void => { this.openSocial('fans'); })
        this.Stat('关注吧', 3, (): void => {
          this.selectProfileTab(2);
        })
      }.width('100%')
    }.width('100%').alignItems(HorizontalAlign.Start)
    .padding({ left: 16, right: 16, top: 10, bottom: 10 })
    .backgroundColor(Color.Transparent)
  }

  /**
   * 个人成长等级与经验条**不接收参数**：@Builder 的按值参数在被替换的对象上不会触发内部刷新，
   * 所以在本 Builder 体内直接读 @Trace 源（`authSession.snapshot` / `this.vm.profile`）。
   */
  @Builder
  ProfileExperienceBar() {
    Column({ space: 5 }) {
      Row({ space: 6 }) {
        Text('成长经验')
          .fontSize(11)
          .fontWeight(FontWeight.Medium)
          .fontColor(AppTheme.TEXT_SUB)
          .flexShrink(0)
        Blank().layoutWeight(1)
        Text(this.expValueText())
          .fontSize(11)
          .fontColor(AppTheme.TEXT_SUB)
          .fontFeature('"tnum" 1')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Stack({ alignContent: Alignment.Start }) {
        Row()
          .width('100%')
          .height(5)
          .borderRadius(2.5)
          .backgroundColor(this.expTrackColor())
        if (this.expProgressPercent() > 0) {
          Row()
            .width(`${this.expProgressPercent()}%`)
            .height(5)
            .borderRadius(2.5)
            .backgroundColor(AppTheme.ACCENT)
        }
      }
      .width('100%')
      .height(5)
    }
    .width('100%')
    .margin({ top: 4 })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  Stat(label: string, index: number, onTap: () => void) {
    Column({ space: 6 }) {
      Text(this.statCount(index)).fontSize(20).fontWeight(FontWeight.Medium).fontColor(AppTheme.TEXT_MAIN)
        .fontFeature('"tnum" 1')
      Text(label).fontSize(12).fontColor(AppTheme.TEXT_SUB)
    }.layoutWeight(1).padding({ top: 6, bottom: 6 }).onClick(onTap)
  }

  private userPostScroller: Scroller = new Scroller();
  private userPostSections: WaterFlowSections = UIUtils.makeObserved(new WaterFlowSections());
  private userPostAnchor: FeedAnchorGuard = new FeedAnchorGuard();
  private lastUserColumns: number = 1;

  private userGridMetrics(): FeedGridMetrics {
    return resolveFeedGridMetrics(this.effectiveContainerWidth(), windowBreakpoint.heightBreakpoint, false);
  }

  private userMaxMediaHeightVp(): number {
    return maxFeedMediaHeightVp(this.containerSize.height > 0 ? this.containerSize.height : windowBreakpoint.heightVp);
  }

  private syncUserPostSections(): void {
    const headerCount: number = !this.isForumTab() && this.vm.error.length > 0 ? 1 : 0;
    const footerCount: number = (this.vm.items.length === 0 ? 1 : 0) + 1;
    syncFeedWaterFlowSections(this.userPostSections, {
      headerCount: headerCount,
      feedCount: this.vm.items.length,
      footerCount: footerCount,
      metrics: this.userGridMetrics(),
      fullBleedSingleColumn: this.isFullBleed()
    });
  }

  @Monitor('containerSize', 'vm.items', 'vm.error', 'vm.tab')
  onUserPostLayoutChanged(): void {
    const nextCols: number = this.userGridMetrics().columns;
    const colsChanged: boolean = nextCols !== this.lastUserColumns;
    this.lastUserColumns = nextCols;
    if (colsChanged) {
      const anchor: number = this.userPostAnchor.beginTransition();
      this.syncUserPostSections();
      setTimeout(() => {
        try {
          if (anchor > 0) {
            this.userPostScroller.scrollToIndex(anchor, false, ScrollAlign.START);
          }
        } catch {
          // 静默忽略
        } finally {
          this.userPostAnchor.endTransition();
        }
      }, 16);
    } else {
      this.syncUserPostSections();
    }
  }

  @Builder
  ThreadCard(item: UserPostItem) {
    ThreadPreviewCard({
      tid: item.tid,
      cardMode: this.userGridMetrics().cardMode,
      multiColumn: this.userGridMetrics().columns > 1,
      maxMediaHeightVp: this.userMaxMediaHeightVp(),
      contentWidthHint: this.userGridMetrics().columns > 1
        ? Math.max(160, this.userGridMetrics().cardWidthVp - ThreadCardLayout.SIDE_PADDING * 2)
        : this.feedContentWidth(),
      authorName: item.authorName || this.name(),
      authorAvatar: item.authorPortrait.length > 0 ? portraitUrl(item.authorPortrait) : this.avatarUrl(),
      forumName: item.forumName, forumAvatar: this.vm.postForumAvatars.get(item.forumId) || '',
      postedTime: formatFeedTime(item.createTimeMs, Date.now()),
      title: item.title, summary: item.content, contentPieces: item.pieces,
      onActivateContent: (piece: ContentPiece): void => { openContentPiece(piece, this.getUIContext()); },
      agreeCount: item.agreeNum, replyCount: item.replyNum, shareCount: item.shareNum,
      images: item.images, originImages: item.originImages,
      onOpenImage: (index: number): void => {
        this.viewerIndex = Math.max(0, Math.min(index, item.originImages.length - 1));
        this.viewerImages = item.originImages;
        this.viewerItems = viewerImagesForFeed(item.images, item.originImages);
      },
      canOpenForum: item.forumName.length > 0,
      onOpenForum: (): void => { NavigationService.openForum({ forumName: item.forumName }); },
      onOpenThread: (): void => { this.openPost(item); },
      onOpenComments: (): void => {
        NavigationService.openThreadDetail({ tid: item.tid, forumName: item.forumName,
          replyCount: item.replyNum, openComments: true });
      },
      onToggleLike: (): void => {
        void this.cardActions.toggleLike(this.context(), item.tid, item.agreeNum)
          .then((reason: string): void => { this.showCardActionResult(reason); });
      },
      onShare: (): void => {
        const thumb: string = item.images.length > 0 ? item.images[0] : '';
        void this.cardActions.share(this.context(), item.tid, item.title,
          buildCardShareMeta(item.forumName, item.content, item.authorName || this.name(), thumb))
          .then((reason: string): void => { this.showCardActionResult(reason); });
      }
    })
  }

  private showCardActionResult(reason: string): void {
    if (reason.length > 0) { this.getUIContext().getPromptAction().showToast({ message: reason }); }
  }
}

@ComponentV2
struct UserForumRow {
  @Param @Require forum: ProfileForum;
  @Event onTap: () => void = (): void => {};

  private isFullBleed(): boolean {
    return visualThemeStore.isPaper || feedCardStyleStore.isFullBleed;
  }

  private surfaceBg(): ResourceColor {
    return this.isFullBleed() ? AppTheme.BG : AppTheme.CARD;
  }

  build() {
    Column() {
      Row({ space: 14 }) {
        AvatarComponent({ url: this.forum.avatar, avatarSize: 42, fallbackName: this.forum.name })
        Text(this.forum.name.endsWith('吧') ? this.forum.name : `${this.forum.name}吧`)
          .fontSize(16).fontColor(AppTheme.TEXT_MAIN).layoutWeight(1)
        SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(14).fontColor([AppTheme.ARROW_ROW])
      }
      .width('100%')
      .padding({
        left: this.isFullBleed() ? ThreadCardLayout.FULL_BLEED_SIDE_PADDING : ThreadCardLayout.SIDE_PADDING,
        right: this.isFullBleed() ? ThreadCardLayout.FULL_BLEED_SIDE_PADDING : ThreadCardLayout.SIDE_PADDING,
        top: this.isFullBleed() ? ThreadCardLayout.FULL_BLEED_TOP_PADDING : ThreadCardLayout.TOP_PADDING,
        bottom: this.isFullBleed() ? ThreadCardLayout.FULL_BLEED_BOTTOM_PADDING : ThreadCardLayout.BOTTOM_PADDING
      })
      .alignItems(VerticalAlign.Center)

      if (this.isFullBleed() && !visualThemeStore.isPaper) {
        Divider()
          .strokeWidth(0.5)
          .color(themeModeStore.isDark ? '#18FFFFFF' : '#14000000')
          .margin({ left: ThreadCardLayout.FULL_BLEED_SIDE_PADDING, right: ThreadCardLayout.FULL_BLEED_SIDE_PADDING })
      }
    }
    .width('100%')
    .borderRadius(this.isFullBleed() ? 0 : ThreadCardLayout.RADIUS)
    .backgroundColor(this.surfaceBg())
    .clickEffect(this.isFullBleed() ? null : motionConfig.clickEffect(ClickEffectLevel.LIGHT))
    .onClick((): void => { this.onTap(); })
  }
}
