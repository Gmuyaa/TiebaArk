import { UiLayout } from '../common/appearance/UiLayout';
import { haptics } from '../common/appearance/Haptics';
import { motionConfig, motionSwiperCurve } from '../common/appearance/MotionPolicy';
import { themeModeStore } from '../common/appearance/ThemeModeStore';
import { topBarBlurStore } from '../common/appearance/TopBarBlurStore';
import { ForumLinearBlurParams, resolveLinearTopBarBlur } from '../common/appearance/TopBarBlurStyleBuilder';
import { ThreadCardLayout } from '../common/appearance/ThreadCardLayout';
import { feedCardStyleStore } from '../common/appearance/FeedCardStyleStore';
import { visualThemeStore } from '../common/appearance/VisualThemeStore';
import { MaterialSlot } from '../common/material/MaterialConfig';
import { materialManager } from '../common/material/MaterialManager';
import { MaterialMotionLayer } from '../components/MaterialMotionLayer';
import { MaterialTabs } from '../components/MaterialTabs';
import { PageState, ListFooter } from '../components/PageState';
import { common } from '@kit.AbilityKit';
import { ContainerReader, curves, Size, UIUtils } from '@kit.ArkUI';
import { HdsNavDestination } from '@kit.UIDesignKit';
import {
  SearchPostItem, searchEmptyHint, searchNoResultText, searchPlaceholder, searchScopeForum
} from '../model/SearchPost';
import { ForumSearchItem } from '../model/ForumSearch';
import { UserSearchItem } from '../model/UserSearch';
import { ListDataSource } from '../model/ListDataSource';
import { SearchPostMetrics } from '../viewmodel/SearchPostAvatarsVM';
import { SearchResultVM } from '../viewmodel/SearchResultVM';
import { AvatarComponent } from '../components/AvatarComponent';
import { UserGrowthBadge } from '../components/UserGrowthBadge';
import { openUserByIdentity } from '../navigation/UserNavigation';
import { formatFeedTime } from '../model/TimeFormatter';
import { AppTheme } from '../theme/Theme';
import { windowBreakpoint } from '../common/appearance/WindowBreakpointStore';
import {
  FEED_CONTAINER_BREAKPOINTS, FeedGridMetrics, containerFeedContentWidthVp, containerReadingMaxCapVp,
  containerReadingMaxWidth, maxFeedMediaHeightVp, resolveContainerWidthVp, resolveFeedGridMetrics
} from '../common/appearance/ContainerLayout';
import { FeedAnchorGuard, threadReuseId } from '../model/FeedHeightEstimator';
import { syncFeedWaterFlowSections } from '../components/FeedWaterFlowHelper';
import { SearchPageHeader } from '../components/SearchPageHeader';
import { ForumAvatarImage, forumAvatarRadius } from '../components/ForumAvatarImage';
import { ThreadPreviewCard } from '../components/ThreadPreviewCard';
import { ThreadCardActionsVM } from '../viewmodel/ThreadCardActionsVM';
import { STATUS_BAR_FALLBACK_VP, readStatusBarVp } from '../utils/SafeArea';
import { formatSearchCount, HighlightSegment, splitHighlightSegments } from '../utils/SearchFormat';
import { SearchDraftState } from '../utils/SearchHistory';
import { NavigationService, SearchResultParams } from '../navigation/AppNavigation';

/** 全站结果分类；吧内搜索固定为帖子。 */
const TAB_FORUM: number = 0;
const TAB_POST: number = 1;
const TAB_USER: number = 2;
const RESULT_TAB_LABELS: string[] = ['搜吧', '搜贴', '搜人'];
const POST_FILTER_LABELS: string[] = ['全部', '主题帖', '评论'];
const SORT_LABELS: string[] = ['相关', '最新'];
const CAPSULE_WIDTH_VP: number = 228;
const CAPSULE_HEIGHT_VP: number = 46;
const CAPSULE_INSET_VP: number = 4;
const CAPSULE_ITEM_WIDTH_VP: number = (CAPSULE_WIDTH_VP - CAPSULE_INSET_VP * 2) / 3;
const BOTTOM_SAFE_FALLBACK_VP: number = 20;

@ComponentV2
export struct SearchResultPage {
  @Local cardActions: ThreadCardActionsVM = new ThreadCardActionsVM();
  /** PageMap 注入的路由参数，唯一定义见 navigation/AppNavigation.ets 的 SearchResultParams */
  @Param routeParams: SearchResultParams | undefined = undefined;
  @Local vm: SearchResultVM = new SearchResultVM();
  @Local postSource: ListDataSource<SearchPostItem> = new ListDataSource<SearchPostItem>();
  @Local private onlyComment: boolean = false;

  @Monitor('vm.items', 'onlyComment')
  syncPostSource(): void {
    const list: SearchPostItem[] = this.onlyComment
      ? this.vm.items.filter((item: SearchPostItem): boolean => this.isReplyPost(item))
      : this.vm.items;
    this.postSource.sync(list, (item: SearchPostItem): string => `${item.tid}-${item.pid}`);
    this.syncPostSections();
  }

  /** 状态栏高度（vp），见 SafeArea.ets */
  @Local statusBarH: number = STATUS_BAR_FALLBACK_VP;
  @Local private bottomSafeH: number = BOTTOM_SAFE_FALLBACK_VP;
  @Local headerHeight: number = STATUS_BAR_FALLBACK_VP + 58;
  @Local private scrollOffsetY: number = 0;
  @Local private viewportHeight: number = 800;
  @Local private filterTrackWidth: number = 0;
  @Local private sortTrackWidth: number = 0;
  @Local private capsuleProgress: number = TAB_FORUM;
  @Local private capsulePressed: boolean = false;
  @Local private swiperWidthVp: number = 360;
  @Local private containerSize: Size = { width: 0, height: 0 };
  @Local private containerWidthBp: WidthBreakpoint = WidthBreakpoint.WIDTH_SM;
  private swiperController: SwiperController = new SwiperController();

  private effectiveContainerWidth(): number {
    return resolveContainerWidthVp(this.containerSize.width, windowBreakpoint.widthVp);
  }

  private feedContentWidth(): number {
    const w: number = this.effectiveContainerWidth();
    return containerFeedContentWidthVp(w, containerReadingMaxCapVp(w), this.fullBleedFeed(), visualThemeStore.isPaper);
  }

  private topBarBlur(): ForumLinearBlurParams {
    const contentH: number = Math.max(40, this.headerHeight - this.statusBarH);
    return resolveLinearTopBarBlur(
      topBarBlurStore.snapshot(),
      true,
      this.scrollOffsetY,
      this.statusBarH,
      contentH,
      Math.max(400, this.viewportHeight)
    );
  }

  private filterSlotWidth(): number {
    return this.filterTrackWidth > 0 ? this.filterTrackWidth / POST_FILTER_LABELS.length : 0;
  }

  private activePostFilterIndex(): number {
    if (this.vm.onlyThread) { return 1; }
    if (this.onlyComment) { return 2; }
    return 0;
  }

  private selectPostFilter(index: number): void {
    if (index === 0) {
      this.onlyComment = false;
      if (this.vm.onlyThread) {
        void this.vm.applyPostFilter(this.hostContext(), this.vm.sortMode, false);
      }
    } else if (index === 1) {
      this.onlyComment = false;
      if (!this.vm.onlyThread) {
        void this.vm.applyPostFilter(this.hostContext(), this.vm.sortMode, true);
      }
    } else if (index === 2) {
      this.onlyComment = true;
      if (this.vm.onlyThread) {
        void this.vm.applyPostFilter(this.hostContext(), this.vm.sortMode, false);
      }
    }
  }

  private forumScroller: ListScroller = new ListScroller();
  private postScroller: ListScroller = new ListScroller();
  private userScroller: ListScroller = new ListScroller();

  private syncScrollOffset(scroller: ListScroller): void {
    try {
      const y: number = scroller.currentOffset().yOffset;
      if (Number.isFinite(y)) {
        this.scrollOffsetY = Math.max(0, y);
      }
    } catch (_) {}
  }

  private listTopSpacerHeight(listSpace: number): number {
    return Math.max(0, this.headerHeight - listSpace + 2);
  }
  /** 搜索框内容与 word 分开存，避免打字过程触发刷新 */
  @Local input: string = '';
  /** 当前结果分类；默认搜吧。 */
  @Local resultTab: number = TAB_FORUM;
  /**
   * 吧内搜索范围：非空时本页只显示「搜帖子」结果、请求多带 `kw` = 本值；缺省空串 = 全站搜索。
   */
  @Local scopeForum: string = '';

  aboutToDisappear(): void { this.vm.dispose(); }

  aboutToAppear(): void {
    let keyword: string = '';
    if (this.routeParams !== undefined && this.routeParams.word !== undefined) {
      keyword = this.routeParams.word.trim();
    }
    this.scopeForum = searchScopeForum(this.routeParams === undefined
      ? undefined : this.routeParams.forumName);
    // 吧内搜索只有一个结果面（帖子），直接落在「搜帖子」上。
    if (this.scopeForum.length > 0) {
      this.resultTab = TAB_POST;
    }
    this.vm.word = keyword;
    this.input = this.vm.word;
    SearchDraftState.text = this.input;
    SearchDraftState.dirty = true;
    const context: common.UIAbilityContext =
      this.getUIContext().getHostContext() as common.UIAbilityContext;
    readStatusBarVp(context).then((vp: number) => {
      this.statusBarH = vp;
    }).catch(() => {
      // 拿不到就保持兜底值
    });
    if (this.vm.word.length > 0) {
      void this.reload();
    }
  }

  private hostContext(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  /** 首屏加载（改词重搜与进入页面共用） */
  private async reload(): Promise<void> {
    await this.vm.reload(this.hostContext(), this.input, this.scopeForum, this.resultTab === TAB_USER);
  }

  /** 是否处于吧内搜索形态（只看帖子、请求带 kw） */
  private scoped(): boolean {
    return this.scopeForum.length > 0;
  }

  private clearScope(): void {
    this.scopeForum = '';
    this.resultTab = TAB_POST;
    this.capsuleProgress = TAB_POST;
    void this.reload();
  }

  private resultTimeText(item: SearchPostItem): string {
    // 全站统一格式（今年 `MM-DD HH:mm` / 往年 `YYYY-MM-DD`），与首页同一函数
    return formatFeedTime(item.timeMs, Date.now());
  }

  private goBack(): void {
    SearchDraftState.text = this.input;
    SearchDraftState.dirty = true;
    NavigationService.back();
  }

  /** 进吧：复用现有 ForumPage（frs/page 链路）。吧名来自搜索结果的 forum_name */
  private openForumPage(name: string): void {
    const target: string = name.trim();
    if (target.length === 0) {
      return;
    }
    NavigationService.openForum({ forumName: target });
  }

  private postMetric(item: SearchPostItem, field: number): number {
    const info: SearchPostMetrics | undefined = this.vm.postAvatars.metrics.get(item.tid);
    if (info === undefined) { return -1; }
    if (field === 0) { return info.agreeCount; }
    return field === 1 ? info.replyCount : info.shareCount;
  }

  private openThread(item: SearchPostItem): void {
    if (item.tid <= 0) {
      return;
    }
    NavigationService.openThreadDetail({ tid: item.tid, forumName: item.forumName });
  }

  private selectResultTab(tab: number): void {
    this.resultTab = tab;
    this.capsuleProgress = tab;
    this.scrollOffsetY = 0;
    if (tab === TAB_USER) { void this.vm.users.load(); }
  }

  private handleCapsuleTap(index: number): void {
    if (index === this.resultTab) { return; }
    haptics.tapLight();
    this.selectResultTab(index);
    this.swiperController.changeIndex(index, !motionConfig.isOff);
  }

  private capsuleBgColor(): ResourceColor {
    return themeModeStore.isDark ? '#CC1C1E24' : '#D9FFFFFF';
  }

  private capsuleBorderColor(): ResourceColor {
    return themeModeStore.isDark ? '#28FFFFFF' : '#1A000000';
  }

  private capsuleThumbColor(): ResourceColor {
    return themeModeStore.isDark ? '#33FFFFFF' : '#14000000';
  }

  private fullBleedFeed(): boolean {
    return visualThemeStore.isPaper || feedCardStyleStore.isFullBleed;
  }

  private showingPostList(): boolean {
    return this.showingList() && (this.scoped() || this.resultTab === TAB_POST);
  }

  /** 列表自己含顶部透明占位；状态页则在顶栏以下占满剩余空间。 */
  private showingList(): boolean {
    if (this.vm.word.length === 0) { return false; }
    if (!this.scoped() && this.resultTab === TAB_USER) {
      return !this.vm.users.loading && this.vm.users.error.length === 0 && this.vm.users.items.length > 0;
    }
    if (!this.scoped() && this.resultTab === TAB_FORUM) {
      return !this.vm.forumLoading && this.vm.forumErrorText.length === 0 && this.vm.forumItems.length > 0;
    }
    return !this.vm.loading && this.vm.errorText.length === 0 && this.vm.items.length > 0;
  }

  private sortSlotWidth(): number {
    return this.sortTrackWidth > 0 ? this.sortTrackWidth / SORT_LABELS.length : 0;
  }

  private isReplyPost(item: SearchPostItem): boolean {
    const raw: string = item.displayTitle();
    return raw.startsWith('回复：') || raw.startsWith('回复:');
  }

  private cleanPostTitle(item: SearchPostItem): string {
    const raw: string = item.displayTitle();
    if (raw.startsWith('回复：') || raw.startsWith('回复:')) {
      return raw.substring(3).trim();
    }
    return raw;
  }

  private forumDisplayTitle(item: ForumSearchItem): string {
    const name: string = item.displayName();
    return name.endsWith('吧') ? name : `${name}吧`;
  }

  private hasFeaturedForum(): boolean {
    if (this.vm.forumItems.length === 0) {
      return false;
    }
    const q: string = this.vm.word.trim().toLowerCase();
    if (q.length === 0) {
      return false;
    }
    const first: ForumSearchItem = this.vm.forumItems[0];
    const name: string = first.forumName.toLowerCase();
    const show: string = first.displayName().toLowerCase();
    return name === q || show === q || name.includes(q) || show.includes(q);
  }

  private groupedForumItems(): ForumSearchItem[] {
    return this.hasFeaturedForum() ? this.vm.forumItems.slice(1) : this.vm.forumItems;
  }

  @Builder
  private ForumTabPane() {
    Column() {
      if (this.vm.forumLoading) {
        this.StatusView('正在搜索…')
      } else if (this.vm.forumErrorText.length > 0) {
        this.ForumErrorView()
      } else if (this.vm.forumItems.length === 0) {
        this.StatusView(`没有找到与「${this.vm.word}」相关的吧`)
      } else {
        this.ForumListTab()
      }
    }
    .width('100%')
    .height('100%')
    .padding({ left: UiLayout.PAGE_GUTTER, right: UiLayout.PAGE_GUTTER })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  private PostTabPane() {
    Column() {
      if (this.vm.loading) {
        this.StatusView('正在搜索…')
      } else if (this.vm.errorText.length > 0) {
        this.ErrorView()
      } else if (this.vm.items.length === 0) {
        this.StatusView(searchNoResultText(this.scopeForum, this.vm.word))
      } else {
        this.ResultList()
      }
    }
    .width('100%')
    .height('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  private UserTabPane() {
    Column() {
      if (this.vm.users.loading) {
        PageState({ fillRemaining: true, message: '正在搜索…', loading: true })
          .padding({ top: this.headerHeight })
          .layoutWeight(1)
      } else if (this.vm.users.error.length > 0) {
        PageState({
          fillRemaining: true, title: '搜索失败', message: this.vm.users.error, actionLabel: '重试',
          onAction: (): void => { void this.vm.users.load(true); }
        })
          .padding({ top: this.headerHeight })
          .layoutWeight(1)
      } else if (this.vm.users.items.length === 0) {
        PageState({ fillRemaining: true, message: `没有找到与「${this.vm.word}」相关的用户` })
          .padding({ top: this.headerHeight })
          .layoutWeight(1)
      } else {
        this.UserListTab()
      }
    }
    .width('100%')
    .height('100%')
    .padding({ left: UiLayout.PAGE_GUTTER, right: UiLayout.PAGE_GUTTER })
    .alignItems(HorizontalAlign.Start)
  }

  build() {
    HdsNavDestination() {
      ContainerReader({
        size: this.containerSize!!,
        widthBreakpoint: this.containerWidthBp!!
      }) {
        Stack({ alignContent: Alignment.Top }) {
          Column() {
            if (this.vm.word.length === 0 && this.scoped()) {
              // 从吧页搜索入口进来时还没输入关键词：给一句明确的提示，不发必然为空的请求
              this.StatusView(searchEmptyHint(this.scopeForum))
            } else if (this.scoped()) {
              this.PostTabPane()
            } else {
              Swiper(this.swiperController) {
                this.ForumTabPane()
                this.PostTabPane()
                this.UserTabPane()
              }
              .width('100%')
              .height('100%')
              .index(this.resultTab)
              .indicator(false)
              .loop(false)
              .cachedCount(2)
              .curve(motionSwiperCurve())
              .onAreaChange((_old: Area, area: Area): void => {
                const width: number = Number(area.width);
                if (width > 0) {
                  this.swiperWidthVp = width;
                }
              })
              .onGestureSwipe((index: number, extraInfo: SwiperAnimationEvent): void => {
                if (this.swiperWidthVp <= 0) { return; }
                const delta: number = -extraInfo.currentOffset / this.swiperWidthVp;
                const next: number = Math.max(TAB_FORUM, Math.min(TAB_USER, index + delta));
                this.capsuleProgress = next;
              })
              .onAnimationStart((_index: number, targetIndex: number): void => {
                if (targetIndex === TAB_USER) { void this.vm.users.load(); }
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
                this.selectResultTab(index);
              })
            }
          }
          .width('100%').height('100%')
          .backgroundColor(AppTheme.BG)
          .alignItems(HorizontalAlign.Start)
          .id('search-results-body')
          .onAreaChange((_old: Area, area: Area): void => {
            const h: number = Number(area.height);
            if (h > 100 && Math.abs(h - this.viewportHeight) > 0.5) {
              this.viewportHeight = h;
            }
          })
          .linearGradientBlur(this.topBarBlur().radius, {
            fractionStops: this.topBarBlur().stops,
            direction: GradientDirection.Bottom
          })
          this.TopBar()
          if (!this.scoped()) {
            Column() {
              this.FloatingResultCapsule()
            }
            .width('100%')
            .height('100%')
            .justifyContent(FlexAlign.End)
            .alignItems(HorizontalAlign.Center)
            .hitTestBehavior(HitTestMode.Transparent)
          }
        }
        .width('100%')
        .height('100%')
        .backgroundColor(AppTheme.BG)
        .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.TOP, LayoutSafeAreaEdge.BOTTOM])
      }
      .breakpointConfig({ width: [600, 840] })
      .width('100%')
      .height('100%')
    }
    // 顶栏固定，列表从整片 HDS 材质后方经过。
    .hideTitleBar(true)
    .systemTransition(NavigationSystemTransitionType.NONE)
    .onBackPressed((): boolean => { this.goBack(); return true; })
  }

  /** 底部悬浮三段材质胶囊：搜吧 / 搜贴 / 搜人，参考「我的点赞」底部胶囊。 */
  @Builder
  CapsuleInnerContent() {
    Stack({ alignContent: Alignment.Start }) {
      Row()
        .width(CAPSULE_ITEM_WIDTH_VP)
        .height(CAPSULE_HEIGHT_VP - CAPSULE_INSET_VP * 2)
        .borderRadius((CAPSULE_HEIGHT_VP - CAPSULE_INSET_VP * 2) / 2)
        .backgroundColor(this.capsuleThumbColor())
        .translate({ x: this.capsuleProgress * CAPSULE_ITEM_WIDTH_VP })

      Row() {
        ForEach(RESULT_TAB_LABELS, (label: string, index: number) => {
          Row() {
            Text(label)
              .fontSize(14)
              .fontWeight(this.resultTab === index ? FontWeight.Bold : FontWeight.Medium)
              .fontColor(this.resultTab === index ? AppTheme.ACCENT : AppTheme.TEXT_MAIN)
              .maxLines(1)
          }
          .width(CAPSULE_ITEM_WIDTH_VP)
          .height(CAPSULE_HEIGHT_VP - CAPSULE_INSET_VP * 2)
          .justifyContent(FlexAlign.Center)
          .alignItems(VerticalAlign.Center)
          .borderRadius((CAPSULE_HEIGHT_VP - CAPSULE_INSET_VP * 2) / 2)
          .accessibilityGroup(true)
          .accessibilityText(label)
          .accessibilitySelected(this.resultTab === index)
          .onClick((): void => {
            this.handleCapsuleTap(index);
          })
        }, (label: string, index: number): string => `search-tab-${index}-${label}`)
      }
      .width(CAPSULE_WIDTH_VP - CAPSULE_INSET_VP * 2)
      .height(CAPSULE_HEIGHT_VP - CAPSULE_INSET_VP * 2)
    }
    .width(CAPSULE_WIDTH_VP)
    .height(CAPSULE_HEIGHT_VP)
    .padding(CAPSULE_INSET_VP)
    .borderRadius(CAPSULE_HEIGHT_VP / 2)
    .id('search-result-tabs')
  }

  @Builder
  CapsuleMaterialBar() {
    if (materialManager.useArkUI) {
      Row() {
        this.CapsuleInnerContent()
      }
      .width(CAPSULE_WIDTH_VP)
      .height(CAPSULE_HEIGHT_VP)
      .borderRadius(CAPSULE_HEIGHT_VP / 2)
      .backgroundColor(Color.Transparent)
      .systemMaterial(materialManager.officialOf(MaterialSlot.BOTTOM_BAR, true, false))
    } else {
      Row() {
        this.CapsuleInnerContent()
      }
      .width(CAPSULE_WIDTH_VP)
      .height(CAPSULE_HEIGHT_VP)
      .borderRadius(CAPSULE_HEIGHT_VP / 2)
      .backgroundColor(this.capsuleBgColor())
      .backgroundBlurStyle(BlurStyle.COMPONENT_REGULAR)
      .border({ width: 0.75, color: this.capsuleBorderColor() })
    }
  }

  @Builder
  FloatingResultCapsule() {
    Stack() {
      MaterialTabs({
        slot: MaterialSlot.BOTTOM_BAR,
        barHeight: CAPSULE_HEIGHT_VP,
        barWidth: CAPSULE_WIDTH_VP,
        componentMaterial: true,
        applyShadow: true,
        barContent: (): void => {
          this.CapsuleMaterialBar();
        }
      })
        .width(CAPSULE_WIDTH_VP)
        .height(CAPSULE_HEIGHT_VP)
        .borderRadius(CAPSULE_HEIGHT_VP / 2)

      if (!materialManager.useArkUI) {
        MaterialMotionLayer({
          radius: CAPSULE_HEIGHT_VP / 2,
          pressed: this.capsulePressed
        })
          .width(CAPSULE_WIDTH_VP)
          .height(CAPSULE_HEIGHT_VP)
      }
    }
    .width(CAPSULE_WIDTH_VP)
    .height(CAPSULE_HEIGHT_VP)
    .borderRadius(CAPSULE_HEIGHT_VP / 2)
    .margin({ bottom: this.bottomSafeH + 14 })
    .onTouch((event: TouchEvent): void => {
      if (event.type === TouchType.Down) {
        this.capsulePressed = true;
      } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
        this.capsulePressed = false;
      }
    })
  }

  @Builder
  private HighlightedSingleLine(text: string, fontSize: number, weight: FontWeight) {
    Text() {
      ForEach(splitHighlightSegments(text, this.vm.word),
        (seg: HighlightSegment, idx: number) => {
          Span(seg.text).fontColor(seg.matched ? AppTheme.ACCENT : AppTheme.TEXT_MAIN)
        }, (seg: HighlightSegment, idx: number) => `hl-${idx}-${seg.matched ? 1 : 0}-${seg.text}`)
    }
    .fontSize(fontSize)
    .fontWeight(weight)
    .fontColor(AppTheme.TEXT_MAIN)
    .maxLines(1)
    .textOverflow({ overflow: TextOverflow.Ellipsis })
    .flexShrink(1)
  }

  /** App Store 风格首条精准/高匹配推荐卡片。 */
  @Builder
  private FeaturedForumCard(item: ForumSearchItem) {
    Row({ space: 12 }) {
      ForumAvatarImage({
        url: item.avatar,
        forumName: item.displayName(),
        avatarSize: 52,
        radius: forumAvatarRadius(52)
      })

      Column({ space: 4 }) {
        Row({ space: 6 }) {
          this.HighlightedSingleLine(this.forumDisplayTitle(item), 16, FontWeight.Bold)
          if (item.isOfficial) {
            Text('官方')
              .fontSize(10)
              .fontColor(AppTheme.ACCENT_DARK)
              .backgroundColor(AppTheme.ACCENT_LIGHT)
              .borderRadius(4)
              .padding({ left: 5, right: 5, top: 1, bottom: 1 })
              .flexShrink(0)
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        if (item.slogan.length > 0) {
          Text(item.slogan)
            .fontSize(12)
            .fontColor(AppTheme.TEXT_SUB)
            .lineHeight(17)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
        }

        Text(`关注 ${formatSearchCount(item.concernNum)}  帖子 ${formatSearchCount(item.postNum)}`)
          .fontSize(11.5)
          .fontColor(AppTheme.TEXT_MUTED)
          .fontFeature('"tnum" 1')
          .maxLines(1)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      Text('进吧')
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor(AppTheme.ACCENT_DARK)
        .padding({ left: 14, right: 14, top: 6, bottom: 6 })
        .borderRadius(15)
        .backgroundColor(AppTheme.ACCENT_LIGHT)
        .flexShrink(0)
        .onClick((): void => { this.openForumPage(item.forumName); })
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 14, bottom: 14 })
    .borderRadius(16)
    .backgroundColor(AppTheme.CARD)
    .alignItems(VerticalAlign.Center)
    .id('search-featured-forum-card')
    .onClick((): void => { this.openForumPage(item.forumName); })
  }

  /** 合并列表内的单行吧条目。 */
  @Builder
  private GroupedForumRow(item: ForumSearchItem) {
    Row({ space: 12 }) {
      ForumAvatarImage({
        url: item.avatar,
        forumName: item.displayName(),
        avatarSize: 44,
        radius: forumAvatarRadius(44)
      })

      Column({ space: 3 }) {
        Row({ space: 6 }) {
          this.HighlightedSingleLine(this.forumDisplayTitle(item), 15, FontWeight.Medium)
          if (item.isOfficial) {
            Text('官方')
              .fontSize(10)
              .fontColor(AppTheme.ACCENT_DARK)
              .backgroundColor(AppTheme.ACCENT_LIGHT)
              .borderRadius(4)
              .padding({ left: 4, right: 4, top: 1, bottom: 1 })
              .flexShrink(0)
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        if (item.slogan.length > 0) {
          Text(item.slogan)
            .fontSize(12)
            .fontColor(AppTheme.TEXT_SUB)
            .lineHeight(17)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
        }

        Text(`关注 ${formatSearchCount(item.concernNum)}  帖子 ${formatSearchCount(item.postNum)}`)
          .fontSize(11)
          .fontColor(AppTheme.TEXT_MUTED)
          .fontFeature('"tnum" 1')
          .maxLines(1)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      SymbolGlyph($r('sys.symbol.chevron_right'))
        .fontSize(14)
        .fontColor([AppTheme.ICON])
        .flexShrink(0)
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 11, bottom: 11 })
    .alignItems(VerticalAlign.Center)
    .onClick((): void => { this.openForumPage(item.forumName); })
  }

  @Builder
  ForumListTab() {
    List({ space: 10, scroller: this.forumScroller }) {
      ListItem() {
        Row().width('100%').height(this.listTopSpacerHeight(10))
      }
      if (this.hasFeaturedForum()) {
        ListItem() {
          Text('最佳匹配')
            .fontSize(12.5)
            .fontWeight(FontWeight.Medium)
            .fontColor(AppTheme.TEXT_SUB)
            .padding({ left: 2, top: 2 })
        }
        ListItem() {
          this.FeaturedForumCard(this.vm.forumItems[0])
        }
      }

      if (this.groupedForumItems().length > 0) {
        ListItem() {
          Text('相关的吧')
            .fontSize(12.5)
            .fontWeight(FontWeight.Medium)
            .fontColor(AppTheme.TEXT_SUB)
            .padding({ left: 2, top: this.hasFeaturedForum() ? 4 : 2 })
        }
        ListItem() {
          Column() {
            ForEach(this.groupedForumItems(), (item: ForumSearchItem, index: number) => {
              if (index > 0) {
                Divider()
                  .strokeWidth(0.5)
                  .color(AppTheme.DIVIDER)
                  .margin({ left: 70 })
              }
              this.GroupedForumRow(item)
            }, (item: ForumSearchItem) => `${item.forumId}-${item.forumName}`)
          }
          .width('100%')
          .borderRadius(16)
          .clip(true)
          .backgroundColor(AppTheme.CARD)
        }
      }

      ListItem() { Row().width('100%').height(92 + this.bottomSafeH) }
    }
    .width('100%')
    .constraintSize({ maxWidth: containerReadingMaxWidth(this.effectiveContainerWidth()) })
    .alignSelf(ItemAlign.Center)
    .layoutWeight(1)
    .cachedCount(3)
    .scrollBar(BarState.Off)
    .onDidScroll((): void => {
      this.syncScrollOffset(this.forumScroller);
    })
    .onReachStart((): void => { this.scrollOffsetY = 0; })
  }

  /** 搜吧 tab 的失败视图：与帖子 tab 的 ErrorView 同构，重试只重发吧搜索 */
  @Builder
  ForumErrorView() {
    PageState({
      fillRemaining: true, title: '搜索失败', message: this.vm.forumErrorText, actionLabel: '重试',
      onAction: (): void => { void this.vm.retryForums(); }
    })
      .padding({ top: this.headerHeight })
      .layoutWeight(1)
  }

  /** 顶部：返回 + 搜索框 + 分类胶囊（支持吧内范围胶囊与改词重搜），浮在模糊内容层之上。 */
  @Builder
  TopBar() {
    SearchPageHeader({
      text: this.input,
      placeholder: this.scoped() ? '搜吧内帖子' : searchPlaceholder(''),
      scopeForum: this.scopeForum,
      flatBackground: true,
      statusBarHeight: this.statusBarH,
      secondaryHeight: 0,
      onClearScope: (): void => { this.clearScope(); },
      onHeightChange: (height: number): void => { this.headerHeight = height; },
      onChange: (value: string): void => {
        this.input = value;
        SearchDraftState.text = value;
        SearchDraftState.dirty = true;
      },
      onSubmit: (): void => { void this.reload(); },
      onBack: (): void => { this.goBack(); }
    })
  }

  @Builder
  UserListTab() {
    List({ space: 12, scroller: this.userScroller }) {
      ListItem() {
        Row().width('100%').height(this.listTopSpacerHeight(12))
      }
      ListItem() {
        Column() {
          ForEach(this.vm.users.items, (item: UserSearchItem, index: number) => {
            if (index > 0) {
              Divider()
                .strokeWidth(0.5)
                .color(AppTheme.DIVIDER)
                .margin({ left: 70 })
            }
            Row({ space: 12 }) {
              AvatarComponent({ url: item.avatar, avatarSize: 44, fallbackName: item.name })
              Column({ space: 3 }) {
                Row({ space: 6 }) {
                  this.HighlightedSingleLine(item.name, 15, FontWeight.Medium)
                  UserGrowthBadge({ level: item.level })
                }
                .width('100%')
                .alignItems(VerticalAlign.Center)
                if (item.id.length > 0 || item.fansNum >= 0) {
                  Row({ space: 10 }) {
                    if (item.id.length > 0) {
                      Text(`贴吧ID：${item.id}`)
                        .fontSize(12)
                        .fontColor(AppTheme.TEXT_SUB)
                        .fontFeature('"tnum" 1')
                        .maxLines(1)
                        .flexShrink(0)
                    }
                    if (item.fansNum >= 0) {
                      Text(`粉丝 ${item.fansNum}`)
                        .fontSize(12)
                        .fontColor(AppTheme.TEXT_SUB)
                        .fontFeature('"tnum" 1')
                        .maxLines(1)
                        .flexShrink(0)
                    }
                  }
                  .width('100%')
                  .alignItems(VerticalAlign.Center)
                }
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)

              SymbolGlyph($r('sys.symbol.chevron_right'))
                .fontSize(14)
                .fontColor([AppTheme.ICON])
                .flexShrink(0)
            }
            .width('100%')
            .constraintSize({ minHeight: 60 })
            .padding({ left: 14, right: 14, top: 8, bottom: 8 })
            .alignItems(VerticalAlign.Center)
            .id('search-user-row')
            .onClick((): void => { openUserByIdentity(item.uid, item.portrait, item.name, this.getUIContext()); })
          }, (item: UserSearchItem) => item.key())
        }
        .width('100%')
        .borderRadius(16)
        .clip(true)
        .backgroundColor(AppTheme.CARD)
      }
      ListItem() {
        ListFooter({
          loading: this.vm.users.loadingMore,
          error: this.vm.users.pagingError.length > 0 ? '加载失败' : '',
          hasMore: this.vm.users.hasMore,
          onRetry: (): void => { void this.vm.users.loadMore(true); }
        })
      }
      .padding({ bottom: 92 + this.bottomSafeH })
    }
    .width('100%')
    .constraintSize({ maxWidth: containerReadingMaxWidth(this.effectiveContainerWidth()) })
    .alignSelf(ItemAlign.Center)
    .layoutWeight(1)
    .cachedCount(3)
    .scrollBar(BarState.Off)
    .id('search-user-list')
    .onDidScroll((): void => {
      this.syncScrollOffset(this.userScroller);
    })
    .onReachStart((): void => { this.scrollOffsetY = 0; })
    .onReachEnd(() => { void this.vm.users.loadMore(); })
  }

  @Builder
  PostFilterBar() {
    Row({ space: 8 }) {
      Row() {
        Stack({ alignContent: Alignment.Start }) {
          if (this.filterSlotWidth() > 0) {
            Row()
              .width(this.filterSlotWidth())
              .height(26)
              .borderRadius(12)
              .backgroundColor(AppTheme.CARD)
              .shadow({
                radius: 4,
                color: themeModeStore.isDark ? '#30000000' : '#1C000000',
                offsetX: 0,
                offsetY: 1
              })
              .translate({ x: this.activePostFilterIndex() * this.filterSlotWidth(), y: 0 })
              .animation(motionConfig.responsiveParam())
              .hitTestBehavior(HitTestMode.None)
          }

          Row({ space: 0 }) {
            ForEach(POST_FILTER_LABELS, (label: string, index: number) => {
              Row() {
                Text(label)
                  .fontSize(12)
                  .fontWeight(this.activePostFilterIndex() === index ? FontWeight.Medium : FontWeight.Normal)
                  .fontColor(this.activePostFilterIndex() === index ? AppTheme.ACCENT_DARK : AppTheme.TEXT_SUB)
              }
              .width(50)
              .height(26)
              .justifyContent(FlexAlign.Center)
              .alignItems(VerticalAlign.Center)
              .accessibilityGroup(true)
              .accessibilityText(label)
              .accessibilitySelected(this.activePostFilterIndex() === index)
              .onClick((): void => { this.selectPostFilter(index); })
            }, (label: string, index: number) => `filter-${index}-${label}`)
          }
        }
        .onAreaChange((_old: Area, area: Area): void => {
          const w: number = Number(area.width);
          if (w > 0 && Math.abs(w - this.filterTrackWidth) > 0.5) {
            this.filterTrackWidth = w;
          }
        })
      }
      .padding(2)
      .borderRadius(14)
      .backgroundColor(themeModeStore.isDark ? '#1FFFFFFF' : '#14000000')

      Blank()

      Row() {
        Stack({ alignContent: Alignment.Start }) {
          if (this.sortSlotWidth() > 0) {
            Row()
              .width(this.sortSlotWidth())
              .height(26)
              .borderRadius(12)
              .backgroundColor(AppTheme.CARD)
              .shadow({
                radius: 4,
                color: themeModeStore.isDark ? '#30000000' : '#1C000000',
                offsetX: 0,
                offsetY: 1
              })
              .translate({ x: this.vm.sortMode * this.sortSlotWidth(), y: 0 })
              .animation(motionConfig.responsiveParam())
              .hitTestBehavior(HitTestMode.None)
          }

          Row({ space: 0 }) {
            ForEach(SORT_LABELS, (label: string, index: number) => {
              Row() {
                Text(label)
                  .fontSize(12)
                  .fontWeight(this.vm.sortMode === index ? FontWeight.Medium : FontWeight.Normal)
                  .fontColor(this.vm.sortMode === index ? AppTheme.ACCENT_DARK : AppTheme.TEXT_SUB)
              }
              .width(48)
              .height(26)
              .justifyContent(FlexAlign.Center)
              .alignItems(VerticalAlign.Center)
              .onClick((): void => { void this.vm.applyPostFilter(this.hostContext(), index, this.vm.onlyThread); })
            }, (label: string, index: number) => `sort-${index}-${label}`)
          }
        }
        .onAreaChange((_old: Area, area: Area): void => {
          const w: number = Number(area.width);
          if (w > 0 && Math.abs(w - this.sortTrackWidth) > 0.5) {
            this.sortTrackWidth = w;
          }
        })
      }
      .padding(2)
      .borderRadius(14)
      .backgroundColor(themeModeStore.isDark ? '#1FFFFFFF' : '#14000000')
    }
    .width('100%')
    .padding({ top: 2, bottom: 4 })
    .alignItems(VerticalAlign.Center)
    .id('search-post-filter-bar')
  }

  private postSections: WaterFlowSections = UIUtils.makeObserved(new WaterFlowSections());
  private postAnchor: FeedAnchorGuard = new FeedAnchorGuard();
  private lastPostColumns: number = 1;

  private postGridMetrics(): FeedGridMetrics {
    return resolveFeedGridMetrics(this.effectiveContainerWidth(), windowBreakpoint.heightBreakpoint, false);
  }

  private postMaxMediaHeightVp(): number {
    return maxFeedMediaHeightVp(this.containerSize.height > 0 ? this.containerSize.height : windowBreakpoint.heightVp);
  }

  private syncPostSections(): void {
    syncFeedWaterFlowSections(this.postSections, {
      headerCount: 2,
      feedCount: this.postSource.totalCount(),
      footerCount: 1,
      metrics: this.postGridMetrics(),
      fullBleedSingleColumn: this.fullBleedFeed()
    });
  }

  @Monitor('containerSize')
  onSearchPostLayoutChanged(): void {
    const nextCols: number = this.postGridMetrics().columns;
    const colsChanged: boolean = nextCols !== this.lastPostColumns;
    this.lastPostColumns = nextCols;
    if (colsChanged) {
      const anchor: number = this.postAnchor.beginTransition();
      this.syncPostSections();
      setTimeout(() => {
        try {
          if (anchor > 0) {
            this.postScroller.scrollToIndex(anchor, false, ScrollAlign.START);
          }
        } catch {
          // 静默忽略
        } finally {
          this.postAnchor.endTransition();
        }
      }, 16);
    } else {
      this.syncPostSections();
    }
  }

  @Builder
  ResultList() {
    WaterFlow({
      scroller: this.postScroller,
      sections: this.postSections,
      layoutMode: WaterFlowLayoutMode.SLIDING_WINDOW
    }) {
      FlowItem() {
        Row().width('100%').height(this.listTopSpacerHeight(this.fullBleedFeed() ? 0 : ThreadCardLayout.LIST_GAP))
      }.width('100%')
      FlowItem() {
        this.PostFilterBar()
      }
      .width('100%')
      .padding({ left: UiLayout.PAGE_GUTTER, right: UiLayout.PAGE_GUTTER, bottom: this.fullBleedFeed() ? 4 : 0 })
      LazyForEach(this.postSource, (item: SearchPostItem) => {
        FlowItem() {
          ThreadPreviewCard({
            tid: item.tid,
            cardMode: this.postGridMetrics().cardMode,
            multiColumn: this.postGridMetrics().columns > 1,
            maxMediaHeightVp: this.postMaxMediaHeightVp(),
            contentWidthHint: this.postGridMetrics().columns > 1
              ? Math.max(160, this.postGridMetrics().cardWidthVp - ThreadCardLayout.SIDE_PADDING * 2)
              : this.feedContentWidth(),
            authorName: item.authorName,
            authorAvatar: this.vm.postAvatars.urls.get(`author:${item.tid}:${item.pid}`) ?? '',
            forumName: this.scoped() ? '' : item.forumName,
            forumAvatar: this.scoped() ? '' : (this.vm.postAvatars.urls.get(`forum:${item.forumName}`) ?? ''),
            postedTime: this.resultTimeText(item),
            title: this.cleanPostTitle(item),
            replyBadge: this.isReplyPost(item),
            highlightQuery: this.vm.word,
            summary: item.snippet === item.displayTitle() ? '' : item.snippet,
            images: [],
            agreeCount: this.postMetric(item, 0),
            replyCount: this.postMetric(item, 1),
            shareCount: this.postMetric(item, 2),
            menu: [],
            canOpenForum: !this.scoped() && item.forumName.length > 0,
            onOpenForum: (): void => { this.openForumPage(item.forumName); },
            onToggleLike: (): void => {
              void this.cardActions.toggleLike(this.getUIContext().getHostContext() as common.UIAbilityContext,
                item.tid, this.postMetric(item, 0)).then((reason: string): void => {
                  if (reason.length > 0) { this.getUIContext().getPromptAction().showToast({ message: reason }); }
                });
            },
            onOpenComments: (): void => {
              const replies: number = this.postMetric(item, 1);
              NavigationService.openThreadDetail({
                tid: item.tid, forumName: item.forumName,
                replyCount: replies >= 0 ? replies : undefined, openComments: true
              });
            },
            onShare: (): void => {
              void this.cardActions.share(this.getUIContext().getHostContext() as common.UIAbilityContext,
                item.tid, item.title).then((reason: string): void => {
                  if (reason.length > 0) { this.getUIContext().getPromptAction().showToast({ message: reason }); }
                });
            },
            onOpenThread: (): void => { this.openThread(item); }
          })
        }
        .width('100%')
        .reuse({
          reuseId: (): string => threadReuseId(this.postGridMetrics().cardMode, 0, false)
        })
        .onAppear(() => {
          this.vm.requestAvatar(item);
        })
      }, (item: SearchPostItem) => `${item.tid}-${item.pid}`)

      FlowItem() {
        this.PageFooter()
      }
      .width('100%')
      .padding({
        left: UiLayout.PAGE_GUTTER,
        right: UiLayout.PAGE_GUTTER,
        bottom: this.scoped() ? 0 : 92 + this.bottomSafeH
      })
    }
    .width('100%')
    .layoutWeight(1)
    .cachedCount(Math.max(3, this.postGridMetrics().columns * 3))
    .scrollBar(BarState.Off)
    .onAppear(() => { this.syncPostSections(); })
    .onDidScroll((): void => {
      this.syncScrollOffset(this.postScroller);
    })
    .onReachStart((): void => { this.scrollOffsetY = 0; })
    .onScrollIndex((first: number, last: number) => {
      this.postAnchor.onScrollIndex(first);
      const prefetch: number = Math.max(12, this.postGridMetrics().columns * 6);
      if (last + prefetch >= this.postSource.totalCount() + 2) {
        void this.vm.loadMore(this.hostContext());
      }
    })
  }

  @Builder
  PageFooter() {
    ListFooter({
      loading: this.vm.loadingMore,
      error: this.vm.pagingError.length > 0 ? '加载失败' : '',
      hasMore: this.vm.hasMore,
      onRetry: (): void => { void this.vm.loadMore(this.hostContext(), true); }
    })
  }

  @Builder
  StatusView(text: string) {
    PageState({ fillRemaining: true, message: text, loading: this.vm.loading || this.vm.forumLoading })
      .padding({ top: this.headerHeight })
      .layoutWeight(1)
  }

  @Builder
  ErrorView() {
    PageState({
      fillRemaining: true, title: '搜索失败', message: this.vm.errorText, actionLabel: '重试',
      onAction: (): void => { void this.reload(); }
    })
      .padding({ top: this.headerHeight })
      .layoutWeight(1)
  }
}
