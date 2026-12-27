import { common } from '@kit.AbilityKit';
import { curves, router } from '@kit.ArkUI';
import { HdsNavDestination } from '@kit.UIDesignKit';
import { CardSurfaceStyle } from '../common/appearance/CardSurfaceStyle';
import { feedCardStyleStore } from '../common/appearance/FeedCardStyleStore';
import { haptics } from '../common/appearance/Haptics';
import { motionConfig, motionEdgeEffect, motionSwiperCurve } from '../common/appearance/MotionPolicy';
import { themeModeStore } from '../common/appearance/ThemeModeStore';
import { topBarBlurStore } from '../common/appearance/TopBarBlurStore';
import { buildHdsTitleBarBlurStyle } from '../common/appearance/TopBarBlurStyleBuilder';
import { UiLayout } from '../common/appearance/UiLayout';
import { visualThemeStore } from '../common/appearance/VisualThemeStore';
import { FeedListCardShell } from '../components/FeedListCardShell';
import { FloatingSegmentCapsule } from '../components/FloatingSegmentCapsule';
import { PageHeader } from '../components/PageHeader';
import { TOP_BAR_FOG_SCROLL_THRESHOLD_VP, TopBarFogScrim } from '../components/TopBarBlurScrim';
import { ListFooter, PageState } from '../components/PageState';
import { PostContentInline } from '../components/PostContentInline';
import { PostLikeButton } from '../components/PostLikeButton';
import { PULL_REFRESH_OFFSET, PullRefreshHeader } from '../components/RefreshSpinner';
import {
  LIKED_TAB_ALL, LIKED_TAB_REPLY, LIKED_TAB_THREAD, MyLikedReply, MyLikedThread
} from '../model/MyLikedThreads';
import { ContentPiece } from '../model/ThreadDetail';
import { NavigationService } from '../navigation/AppNavigation';
import { AppTheme } from '../theme/Theme';
import { STATUS_BAR_FALLBACK_VP, readStatusBarVp } from '../utils/SafeArea';
import { pxSourceSize } from '../utils/ImageDecodeSize';
import { MyLikedTabState, MyLikedViewModel } from '../viewmodel/MyLikedViewModel';
import { ThreadCardActionsVM, buildCardShareMeta } from '../viewmodel/ThreadCardActionsVM';

const CAPSULE_WIDTH_VP: number = 228;
const CAPSULE_HEIGHT_VP: number = 46;
const CAPSULE_LABELS: string[] = ['全部', '主贴', '回贴'];
const BOTTOM_SAFE_FALLBACK_VP: number = 20;

function parsePositiveId(text: string): number {
  const parsed: number = Number(text);
  return Number.isSafeInteger(parsed) && parsed > 0 ? parsed : 0;
}

@ComponentV2
export struct MyLikedPage {
  @Local private vm: MyLikedViewModel = new MyLikedViewModel();
  @Local private statusBarH: number = STATUS_BAR_FALLBACK_VP;
  @Local private bottomSafeH: number = BOTTOM_SAFE_FALLBACK_VP;
  @Local private pullDragging: boolean = false;
  @Local private capsuleProgress: number = LIKED_TAB_ALL;
  @Local private swiperWidthVp: number = 360;
  @Local private topFogVisible: boolean = false;
  private tabScrollY: number[] = [0, 0, 0];
  private cardActions: ThreadCardActionsVM = new ThreadCardActionsVM();
  private pageStack: NavPathStack = new NavPathStack();
  private swiperController: SwiperController = new SwiperController();

  private hostContext(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  aboutToAppear(): void {
    readStatusBarVp(this.hostContext())
      .then((h: number): void => { this.statusBarH = h; })
      .catch((): void => {});
    void this.vm.ensureTabLoaded(LIKED_TAB_ALL);
  }

  private emptyTextForTab(tab: number): string {
    if (tab === LIKED_TAB_THREAD) {
      return '还没有赞过的主贴';
    }
    if (tab === LIKED_TAB_REPLY) {
      return '还没有赞过的回贴';
    }
    return '还没有赞过的内容';
  }

  private isCardMode(): boolean {
    return !visualThemeStore.isPaper && !feedCardStyleStore.isFullBleed;
  }

  private showToast(message: string): void {
    if (message.length > 0) {
      this.getUIContext().getPromptAction().showToast({ message });
    }
  }

  private openThread(item: MyLikedThread, targetPid?: number): void {
    const tid: number = parsePositiveId(item.tid);
    if (tid <= 0) {
      this.showToast('帖子链接无效');
      return;
    }
    NavigationService.openThreadDetail({
      tid: tid,
      targetPid: targetPid !== undefined && targetPid > 0 ? targetPid : undefined,
      replyCount: item.replyNum,
      forumName: item.forumName
    });
  }

  private openForum(forumName: string): void {
    const trimmed: string = forumName.trim();
    if (trimmed.length === 0) {
      return;
    }
    NavigationService.openForum({ forumName: trimmed });
  }

  private openLogin(): void {
    router.pushUrl({ url: 'pages/Login' }).catch((): void => {
      this.showToast('打开登录页失败');
    });
  }

  private headerTotalHeight(): number {
    return this.statusBarH + UiLayout.HEADER_HEIGHT;
  }

  private updateTabFog(tab: number, deltaY: number): void {
    if (!Number.isFinite(deltaY) || tab < 0 || tab >= this.tabScrollY.length) { return; }
    this.tabScrollY[tab] = Math.max(0, this.tabScrollY[tab] + deltaY);
    if (tab === this.vm.activeTab) {
      this.syncTabFog(tab);
    }
  }

  private resetTabFog(tab: number): void {
    if (tab < 0 || tab >= this.tabScrollY.length) { return; }
    this.tabScrollY[tab] = 0;
    if (tab === this.vm.activeTab && this.topFogVisible) {
      this.topFogVisible = false;
    }
  }

  private syncTabFog(tab: number): void {
    const next: boolean = tab >= 0 && tab < this.tabScrollY.length &&
      this.tabScrollY[tab] > TOP_BAR_FOG_SCROLL_THRESHOLD_VP;
    if (next !== this.topFogVisible) {
      this.topFogVisible = next;
    }
  }

  private handleCapsuleTap(tab: number): void {
    haptics.tapLight();
    if (tab === this.vm.activeTab) {
      this.vm.tabState(tab).scroller.scrollEdge(Edge.Top);
      this.resetTabFog(tab);
      return;
    }
    void this.vm.ensureTabLoaded(tab);
    this.swiperController.changeIndex(tab, !motionConfig.isOff);
    if (motionConfig.isOff) {
      this.vm.selectTab(tab);
      this.capsuleProgress = tab;
      this.syncTabFog(tab);
    }
  }

  @Builder
  ReplyQuoteBox(item: MyLikedThread, reply: MyLikedReply) {
    Column({ space: 6 }) {
      Row({ space: 6 }) {
        if (reply.authorAvatar.length > 0) {
          Image(reply.authorAvatar)
            .width(20)
            .height(20)
            .borderRadius(10)
            .objectFit(ImageFit.Cover)
            .sourceSize(pxSourceSize(20, 20))
            .autoResize(true)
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

        Text(reply.authorName.length > 0 ? reply.authorName : '贴吧用户')
          .fontSize(12.5)
          .fontWeight(FontWeight.Medium)
          .fontColor(AppTheme.TEXT_SUB)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)

        Row() {
          PostLikeButton({
            liked: this.vm.isReplyLiked(item),
            count: this.vm.replyAgreeCount(item),
            resetKey: `reply:${item.key}`,
            iconSize: 14,
            textSize: 12,
            minTapHeight: 24,
            buttonPadding: { left: 6, right: 2, top: 2, bottom: 2 },
            onToggle: (): void => {
              void this.vm.toggleReplyLike(this.hostContext(), item)
                .then((msg: string): void => { this.showToast(msg); });
            }
          })
        }
        .onClick((): void => {
          // 阻止事件穿透到回贴灰框与卡片点击
        })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      if (reply.summary.length > 0) {
        Text() {
          PostContentInline({
            pieces: ContentPiece.splitTextAndEmoji(reply.summary),
            emojiSize: 17,
            textColor: AppTheme.TEXT_MAIN,
            accentColor: AppTheme.ACCENT,
            onActivate: (): void => {}
          })
        }
        .fontSize(13.5)
        .lineHeight(19)
        .fontColor(AppTheme.TEXT_MAIN)
        .maxLines(3)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
      }
    }
    .width('100%')
    .padding(10)
    .margin({ top: 10, bottom: 10 })
    .borderRadius(10)
    .backgroundColor(CardSurfaceStyle.quoteSurfaceBg())
    .border(CardSurfaceStyle.subReplyBorder())
    .alignItems(HorizontalAlign.Start)
    .onClick((): void => {
      const pid: number = parsePositiveId(reply.id);
      this.openThread(item, pid > 0 ? pid : undefined);
    })
  }

  @Builder
  LikedCardContent(item: MyLikedThread) {
    Column() {
      // 1. 上半区：左文右图
      Row({ space: 12 }) {
        Column({ space: 6 }) {
          if (item.title.length > 0) {
            Text(item.title)
              .fontSize(15.5)
              .lineHeight(22)
              .fontWeight(FontWeight.Bold)
              .fontColor(AppTheme.TEXT_MAIN)
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .width('100%')
          }
          if (item.summary.length > 0) {
            Text() {
              PostContentInline({
                pieces: ContentPiece.splitTextAndEmoji(item.summary),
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
          }
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        if (item.coverImage.length > 0) {
          Stack({ alignContent: Alignment.BottomEnd }) {
            Image(item.coverImage)
              .width(88)
              .height(72)
              .borderRadius(8)
              .objectFit(ImageFit.Cover)
              .sourceSize(pxSourceSize(88, 72))
              .autoResize(true)
              .backgroundColor(AppTheme.SURFACE_MUTED)

            if (item.images.length > 1) {
              Text(`+${item.images.length - 1}`)
                .fontSize(10.5)
                .fontWeight(FontWeight.Medium)
                .fontColor('#FFFFFF')
                .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                .margin({ right: 4, bottom: 4 })
                .borderRadius(9)
                .backgroundColor('#99000000')
            }
          }
          .width(88)
          .height(72)
          .flexShrink(0)
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)

      // 2. 中段回贴引用框（仅 topAgree != null 时渲染）
      if (item.topAgree !== null) {
        this.ReplyQuoteBox(item, item.topAgree)
      }

      // 3. 底部吧信息与互动栏
      Row({ space: 12 }) {
        Row({ space: 6 }) {
          if (item.forumAvatar.length > 0) {
            Image(item.forumAvatar)
              .width(18)
              .height(18)
              .borderRadius(5)
              .objectFit(ImageFit.Cover)
              .sourceSize(pxSourceSize(18, 18))
              .autoResize(true)
              .backgroundColor(AppTheme.SURFACE_MUTED)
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

          Text(item.forumName.length > 0 ? `${item.forumName}吧` : '贴吧')
            .fontSize(12.5)
            .fontColor(AppTheme.TEXT_SUB)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .constraintSize({ maxWidth: 140 })
        }
        .alignItems(VerticalAlign.Center)
        .padding({ top: 4, bottom: 4, right: 4 })
        .onClick((): void => {
          this.openForum(item.forumName);
        })

        Blank().layoutWeight(1)

        Row({ space: 14 }) {
          Row({ space: 4 }) {
            SymbolGlyph($r('sys.symbol.share'))
              .fontSize(14)
              .maxFontScale(1)
              .fontColor([AppTheme.TEXT_MUTED])
            Text(item.shareNum > 0 ? `${item.shareNum}` : '分享')
              .fontSize(12)
              .fontFeature('"tnum" 1')
              .fontColor(AppTheme.TEXT_MUTED)
          }
          .alignItems(VerticalAlign.Center)
          .padding({ left: 4, right: 4, top: 4, bottom: 4 })
          .accessibilityGroup(true)
          .accessibilityText(item.shareNum > 0 ? `分享 ${item.shareNum}` : '分享')
          .onClick((): void => {
            const tid: number = parsePositiveId(item.tid);
            const thumb: string = item.coverImage.length > 0 ? item.coverImage
              : (item.images.length > 0 ? item.images[0] : '');
            void this.cardActions.share(this.hostContext(), tid, item.title,
              buildCardShareMeta(item.forumName, item.summary, '', thumb))
              .then((msg: string): void => { this.showToast(msg); });
          })

          Row({ space: 4 }) {
            SymbolGlyph($r('sys.symbol.message'))
              .fontSize(14)
              .maxFontScale(1)
              .fontColor([AppTheme.TEXT_MUTED])
            Text(`${item.replyNum}`)
              .fontSize(12)
              .fontFeature('"tnum" 1')
              .fontColor(AppTheme.TEXT_MUTED)
          }
          .alignItems(VerticalAlign.Center)

          Row() {
            PostLikeButton({
              liked: this.vm.isThreadLiked(item),
              count: this.vm.threadAgreeCount(item),
              resetKey: `thread:${item.key}`,
              iconSize: 15,
              textSize: 12,
              minTapHeight: 24,
              buttonPadding: { left: 4, right: 2, top: 2, bottom: 2 },
              onToggle: (): void => {
                void this.vm.toggleThreadLike(this.hostContext(), item)
                  .then((msg: string): void => { this.showToast(msg); });
              }
            })
          }
          .onClick((): void => {
            // 阻止事件穿透到卡片点击
          })
        }
        .alignItems(VerticalAlign.Center)
      }
      .width('100%')
      .margin({ top: item.topAgree !== null ? 0 : 10 })
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  AuthErrorState(state: MyLikedTabState) {
    Column({ space: 12 }) {
      SymbolGlyph($r('sys.symbol.person_crop_circle_fill'))
        .fontSize(40)
        .fontColor([AppTheme.TEXT_MUTED])
      Text('登录状态已失效')
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor(AppTheme.TEXT_MAIN)
      Text(state.errorMessage.length > 0 ? state.errorMessage : '请重新登录后查看我的点赞')
        .fontSize(13)
        .fontColor(AppTheme.TEXT_SUB)
        .textAlign(TextAlign.Center)
      Row({ space: 12 }) {
        Button('去登录')
          .fontSize(14)
          .fontColor(AppTheme.ON_ACCENT)
          .backgroundColor(AppTheme.ACCENT)
          .height(36)
          .padding({ left: 20, right: 20 })
          .borderRadius(18)
          .onClick((): void => {
            this.openLogin();
          })
        Button('重试')
          .fontSize(14)
          .fontColor(AppTheme.TEXT_MAIN)
          .backgroundColor(AppTheme.SURFACE_MUTED)
          .height(36)
          .padding({ left: 20, right: 20 })
          .borderRadius(18)
          .onClick((): void => {
            void this.vm.retryTab(state.tab);
          })
      }
      .margin({ top: 4 })
    }
    .width('100%')
    .layoutWeight(1)
    .padding({ left: 32, right: 32, bottom: 96 })
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  TabListPane(state: MyLikedTabState) {
    if (state.isLoading && state.items.length === 0) {
      Column() {
        PageState({ loading: true, title: '正在加载点赞记录…' })
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)
    } else if (state.errorType === 'auth' && state.items.length === 0) {
      this.AuthErrorState(state)
    } else if (state.errorType === 'network' && state.items.length === 0) {
      Column() {
        PageState({
          title: '加载失败',
          message: state.errorMessage,
          actionLabel: '重试',
          onAction: (): void => { void this.vm.retryTab(state.tab); }
        })
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)
    } else {
      Refresh({
        refreshing: state.isRefreshing,
        builder: this.RefreshHeaderBuilder(state)
      }) {
        if (state.items.length === 0 && state.loaded) {
          Scroll(state.scroller) {
            Column() {
              PageState({
                title: this.emptyTextForTab(state.tab),
                actionLabel: '刷新',
                onAction: (): void => { void this.vm.refreshTab(state.tab); }
              })
            }
            .width('100%')
            .constraintSize({ minHeight: '100%' })
            .padding({ bottom: 92 + this.bottomSafeH })
          }
          .width('100%')
          .height('100%')
          .scrollBar(BarState.Off)
        } else {
          List({ space: this.isCardMode() ? 12 : 0, scroller: state.scroller }) {
            LazyForEach(state.dataSource, (item: MyLikedThread) => {
              ListItem() {
                FeedListCardShell({
                  onTap: (): void => {
                    this.openThread(item);
                  },
                  content: (): void => {
                    this.LikedCardContent(item);
                  }
                })
              }
            }, (item: MyLikedThread): string => item.key)

            ListItem() {
              ListFooter({
                loading: state.isLoadingMore,
                hasMore: state.hasMore,
                endText: '已经到底啦'
              })
            }
            .padding({ bottom: 92 + this.bottomSafeH })
          }
          .width('100%')
          .height('100%')
          .contentStartOffset(this.headerTotalHeight())
          .padding({
            left: this.isCardMode() ? 12 : 0,
            right: this.isCardMode() ? 12 : 0
          })
          .scrollBar(BarState.Auto)
          .cachedCount(6)
          .maintainVisibleContentPosition(true)
          .edgeEffect(motionEdgeEffect())
          .onScrollIndex((_start: number, end: number): void => {
            if (state.hasMore && !state.isLoadingMore && state.items.length > 0 && end >= state.items.length - 4) {
              void this.vm.loadMoreTab(state.tab);
            }
          })
          .onDidScroll((scrollOffset: number): void => {
            this.updateTabFog(state.tab, scrollOffset);
          })
          .onReachStart((): void => {
            this.resetTabFog(state.tab);
          })
          .onReachEnd((): void => {
            void this.vm.loadMoreTab(state.tab);
          })
        }
      }
      .width('100%')
      .layoutWeight(1)
      .pullToRefresh(true)
      .refreshOffset(PULL_REFRESH_OFFSET)
      .onStateChange((refreshStatus: RefreshStatus): void => {
        this.pullDragging = refreshStatus === RefreshStatus.Drag || refreshStatus === RefreshStatus.OverDrag;
      })
      .onRefreshing((): void => {
        void this.vm.refreshTab(state.tab);
      })
    }
  }

  @Builder
  private HdsTopBar() {
    Column() {
      PageHeader({
        title: '我的点赞',
        topInset: this.statusBarH,
        onBack: (): void => {
          this.pageStack.pop();
        }
      })
    }
    .width('100%')
    .height('100%')
    .alignItems(HorizontalAlign.Start)
    .clip(false)
    .transition(TransitionEffect.IDENTITY)
  }

  @Builder
  RefreshHeaderBuilder(state: MyLikedTabState) {
    PullRefreshHeader({
      inset: this.headerTotalHeight(),
      active: state.isRefreshing || this.pullDragging
    })
  }

  build() {
    HdsNavDestination() {
      Stack({ alignContent: Alignment.Top }) {
        // 底层：支持左右滑动切换的三 Tab Swiper，全屏铺底
        Swiper(this.swiperController) {
          Column() {
            this.TabListPane(this.vm.tabs[LIKED_TAB_ALL])
          }
          .width('100%')
          .height('100%')

          Column() {
            this.TabListPane(this.vm.tabs[LIKED_TAB_THREAD])
          }
          .width('100%')
          .height('100%')

          Column() {
            this.TabListPane(this.vm.tabs[LIKED_TAB_REPLY])
          }
          .width('100%')
          .height('100%')
        }
        .width('100%')
        .height('100%')
        .index(LIKED_TAB_ALL)
        .indicator(false)
        .loop(false)
        .cachedCount(2)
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
          const next: number = Math.max(LIKED_TAB_ALL, Math.min(LIKED_TAB_REPLY, index + delta));
          this.capsuleProgress = next;
        })
        .onAnimationStart((_index: number, targetIndex: number): void => {
          void this.vm.ensureTabLoaded(targetIndex);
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
          this.vm.selectTab(index);
          this.capsuleProgress = index;
          this.syncTabFog(index);
        })

        TopBarFogScrim({
          visible: this.topFogVisible,
          coreHeight: this.headerTotalHeight(),
          hdsPaired: true
        })
          .position({ x: 0, y: 0 })

        // 底部悬浮三段筛选胶囊
        Column() {
          FloatingSegmentCapsule({
            labels: CAPSULE_LABELS,
            activeIndex: this.vm.activeTab,
            progress: this.capsuleProgress,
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
    }
    .titleBar({
      style: buildHdsTitleBarBlurStyle(topBarBlurStore.snapshot(), true),
      content: { stackBuilder: (): void => { this.HdsTopBar(); } }
    })
    .hideBackButton(true)
    .hideTitleBar(false)
    .bindToScrollable([
      this.vm.tabs[LIKED_TAB_ALL].scroller,
      this.vm.tabs[LIKED_TAB_THREAD].scroller,
      this.vm.tabs[LIKED_TAB_REPLY].scroller
    ])
    .systemBarStyle(
      { statusBarContentColor: AppTheme.statusBarColor(themeModeStore.isDark) },
      { statusBarContentColor: AppTheme.statusBarColor(themeModeStore.isDark) }
    )
    .backgroundColor(AppTheme.BG)
    .onReady((ctx: NavDestinationContext): void => {
      this.pageStack = ctx.pathStack;
    })
  }
}
