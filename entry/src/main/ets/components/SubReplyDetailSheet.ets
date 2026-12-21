/** 回复详情内容层，以圆角底部抽屉展示锚点回复与楼中楼列表；底部回复胶囊浮于列表上方。 */

import { PageState, ListFooter as PagingFooter } from './PageState';
import { display } from '@kit.ArkUI';
import { MaterialTabs } from './MaterialTabs';
import { PostItem, SubPostItem, UserBrief } from '../model/ThreadDetail';
import { buildViewportAnchorFromList, CommentViewportAnchor } from '../model/CommentInsertAnchor';
import { AgreeState } from '../viewmodel/AgreeActionVM';
import { MaterialSlot } from '../common/material/MaterialConfig';
import { AppTheme, DetailTheme } from '../theme/Theme';
import { AnchorReplyCard } from './AnchorReplyCard';
import { SubReplyDetailItem } from './SubReplyDetailItem';
import { BottomFadeScrim, BottomScrimSurface } from './BottomFadeScrim';
import { GlassBackButton } from './GlassBackButton';
import { GlassCircleButton } from './GlassCircleButton';
import { motionConfig } from '../common/appearance/MotionPolicy';
import { topBarBlurStore } from '../common/appearance/TopBarBlurStore';
import { ForumLinearBlurParams, resolveLinearTopBarBlur } from '../common/appearance/TopBarBlurStyleBuilder';
import { ThreadCardLayout } from '../common/appearance/ThreadCardLayout';
import { UiLayout } from '../common/appearance/UiLayout';
import { FONT_SCALE_MAX_CHROME, FONT_SCALE_MAX_ICON } from '../common/appearance/FontSizeScale';

/** 与详情页底部评论工具栏同高（46vp） */
const PILL_HEIGHT: number = 46;
/** 圆角取高度的一半 → 两端正好是半圆 */
const PILL_RADIUS: number = PILL_HEIGHT / 2;
const PILL_GUTTER: number = 16;
/**
 * 列表底部预留（vp）：留出胶囊与 8vp 间距，再加胶囊实际的底部偏移，最后一条操作可完整滚到胶囊上方。
 */
const LIST_BOTTOM_PAD: number = PILL_HEIGHT + 8;

@ComponentV2
export struct SubReplyDetailSheet {
  @Param tid: number = 0;
  @Param threadTitle: string = '';
  @Param canDeleteAnchor: boolean = false;
  @Param canDeleteSub: (sub: SubPostItem) => boolean = (_sub: SubPostItem): boolean => false;
  @Param deletePending: boolean = false;
  @Event onDeleteAnchor: () => void = (): void => {};
  @Event onDeleteSub: (sub: SubPostItem) => void = (_sub: SubPostItem): void => {};
  @Event onOpenUser: (user: UserBrief) => void = (): void => {};
  /** 被展开的一级回复（页面按 pid 从已加载楼层里找） */
  @Require @Param anchor: PostItem;
  /** 锚点回复的作者是不是楼主 */
  @Param anchorIsThreadAuthor: boolean = false;
  /** 锚点回复的可观察点赞态（透传给 AnchorReplyCard，弹层内点赞也能局部刷新） */
  @Require @Param anchorAgreeState: AgreeState;
  /** 楼中楼完整列表（已加载部分） */
  @Param subPosts: SubPostItem[] = [];
  /** 面板展开后自动定位的目标子回复 id */
  @Param targetSubPid: number = 0;
  /** 服务端回复总数；未知时传 -1 */
  @Param totalReplies: number = -1;
  @Require @Param subAgreeState: (sub: SubPostItem) => AgreeState;
  @Param loading: boolean = false;
  /** 加载失败提示；为空表示没有失败 */
  @Param errorText: string = '';
  @Param hasMore: boolean = false;
  /** 顶部状态栏高度（vp），全屏内容层自行避让标题 */
  @Param safeTopVp: number = 0;
  /** 系统底部手势区高度（vp），由页面从窗口避让区读取 */
  @Param safeBottomVp: number = 0;
  /** 锚点回复正文（富文本） */
  @BuilderParam anchorBody: () => void = this.emptyBody;
  /** 一条楼中楼回复的正文（富文本） */
  @BuilderParam subBody: (sub: SubPostItem) => void = this.emptySubBody;
  @Event onClose: () => void = (): void => {};
  @Event onToggleAnchorLike: () => void = (): void => {};
  @Event onToggleSubLike: (sub: SubPostItem) => void = (_sub: SubPostItem): void => {};
  /** 回复入口：调用方打开父楼层的回复框 */
  @Event onReply: () => void = (): void => {};
  /** 单条子评论保留自身目标，不能复用父楼层入口。 */
  @Event onReplySub: (sub: SubPostItem) => void = (_sub: SubPostItem): void => {};
  @Event onRetry: () => void = (): void => {};
  @Event onLoadMore: () => void = (): void => {};
  @Event onViewportChange: (anchor: CommentViewportAnchor) => void = (_anchor: CommentViewportAnchor): void => {};
  /** 外部递增触发关闭动画（如系统侧滑返回），确保与点 X / 下拉横条共用同一退出动效。 */
  @Param closeTrigger: number = 0;
  /** 方案 B 一楼一卡模式：全页楼中楼 + 楼中楼评论全部卡片化（同评论卡片一致）。 */
  @Param fullPageCard: boolean = false;

  @Monitor('closeTrigger')
  private onCloseTriggerChanged(): void {
    if (this.closeTrigger > 0) {
      this.requestClose();
    }
  }

  /**
   * 悬浮胶囊宽度（vp）= 屏宽 − 左右各 `PILL_GUTTER`。`barFloatingStyle` 不显式钉宽时官方悬浮面会被系统压到
   * 84vp，而本胶囊要通栏，只能运行时读屏宽算。
   */
  @Local pillWidthVp: number = 0;
  @Local private sheetVisible: boolean = false;
  @Local private dragOffsetY: number = 0;
  @Local private isDragging: boolean = false;
  @Local private scrollOffsetY: number = 0;
  @Local private viewportHeight: number = 820;
  private screenWidthVp: number = 390;
  private screenHeightVp: number = 820;
  private closing: boolean = false;
  private openTimer: number = -1;
  private closeTimer: number = -1;
  private listScroller: Scroller = new Scroller();
  private scrolledTargetPid: number = 0;

  private fullPageTopBlur(): ForumLinearBlurParams {
    return resolveLinearTopBarBlur(
      topBarBlurStore.snapshot(),
      true,
      this.scrollOffsetY,
      this.safeTopVp,
      52,
      Math.max(400, this.viewportHeight)
    );
  }

  private scrollToTargetSubPost(): void {
    if (this.targetSubPid <= 0 || this.scrolledTargetPid === this.targetSubPid) {
      return;
    }
    const idx: number = this.subPosts.findIndex((sub: SubPostItem): boolean => sub.pid === this.targetSubPid);
    if (idx < 0) {
      return;
    }
    this.scrolledTargetPid = this.targetSubPid;
    setTimeout(() => {
      // 全页卡片模式下标 0 是顶部占位、1 是锚点卡、2 是分隔标题，楼中楼从下标 3 开始；
      // 半屏抽屉模式下标 0 是锚点卡、1 是分隔标题，楼中楼从下标 2 开始。
      this.listScroller.scrollToIndex(idx + (this.fullPageCard ? 3 : 2), false, ScrollAlign.START);
    }, 120);
  }

  aboutToAppear(): void {
    try {
      const d = display.getDefaultDisplaySync();
      const screenVp: number = this.getUIContext().px2vp(d.width);
      const heightVp: number = this.getUIContext().px2vp(d.height);
      if (screenVp > PILL_GUTTER * 2) {
        this.screenWidthVp = screenVp;
        this.pillWidthVp = screenVp - PILL_GUTTER * 2;
      }
      if (heightVp > 400) {
        this.screenHeightVp = heightVp;
        this.viewportHeight = heightVp;
      }
    } catch (_) {}
    this.closing = false;
    this.dragOffsetY = 0;
    this.isDragging = false;
    this.sheetVisible = false;
    if (this.openTimer >= 0) {
      clearTimeout(this.openTimer);
    }
    this.openTimer = setTimeout((): void => {
      this.openTimer = -1;
      if (!this.closing) {
        this.sheetVisible = true;
      }
    }, 16);
  }

  aboutToDisappear(): void {
    if (this.openTimer >= 0) {
      clearTimeout(this.openTimer);
      this.openTimer = -1;
    }
    if (this.closeTimer >= 0) {
      clearTimeout(this.closeTimer);
      this.closeTimer = -1;
    }
  }

  private requestClose(): void {
    if (this.closing) {
      return;
    }
    this.closing = true;
    this.isDragging = false;
    if (this.openTimer >= 0) {
      clearTimeout(this.openTimer);
      this.openTimer = -1;
    }
    this.sheetVisible = false;
    const delay: number = motionConfig.duration(280, 160);
    if (delay <= 0) {
      this.onClose();
      return;
    }
    if (this.closeTimer >= 0) {
      clearTimeout(this.closeTimer);
    }
    this.closeTimer = setTimeout((): void => {
      this.closeTimer = -1;
      this.onClose();
    }, delay);
  }

  @Builder
  emptyBody() {
  }

  @Builder
  emptySubBody(sub: SubPostItem) {
  }

  /** 标题用真实楼层号；楼层缺失时退化成"本层"而不是硬写一个假数字 */
  private sheetTitle(): string {
    return this.anchor.floor > 0 ? `${this.anchor.floor}楼的回复` : '本层的回复';
  }

  private replyLabel(): string {
    return this.anchor.floor > 0 ? `回复${this.anchor.floor}楼` : '回复本层';
  }

  @Builder
  Header() {
    Column() {
      Row()
        .width(36)
        .height(4)
        .borderRadius(2)
        .backgroundColor(DetailTheme.DIVIDER)
        .margin({ top: 10, bottom: 2 })

      Row({ space: 12 }) {
        Text(this.sheetTitle())
          .fontSize(UiLayout.HEADER_TITLE)
          .maxFontScale(FONT_SCALE_MAX_CHROME)
          .fontWeight(600)
          .lineHeight('21fp')
          .fontFeature('"tnum" 1')
          .fontColor(DetailTheme.TEXT_MAIN)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)

        GlassCircleButton({
          symbol: $r('sys.symbol.xmark'),
          diameter: 34,
          iconSize: 16,
          iconWeight: FontWeight.Medium,
          accessibilityLabel: '关闭',
          onTap: (): void => { this.requestClose(); }
        })
          .id('subreply-close')
      }
      .width('100%')
      .height(48)
      .padding({ left: 16, right: 14 })
      .alignItems(VerticalAlign.Center)
      .clip(false)

      Divider()
        .color(DetailTheme.DIVIDER)
        .strokeWidth(0.5)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Center)
    .backgroundColor(DetailTheme.SHEET_BG)
    .gesture(
      PanGesture({ direction: PanDirection.Vertical, distance: 4 })
        .onActionStart((): void => {
          if (!this.closing) {
            this.isDragging = true;
          }
        })
        .onActionUpdate((event: GestureEvent): void => {
          if (this.closing) {
            return;
          }
          this.dragOffsetY = Math.max(0, event.offsetY);
        })
        .onActionEnd((event: GestureEvent): void => {
          if (this.closing) {
            return;
          }
          this.isDragging = false;
          if (this.dragOffsetY > 110 || event.velocityY > 650) {
            this.requestClose();
          } else {
            this.dragOffsetY = 0;
          }
        })
        .onActionCancel((): void => {
          this.isDragging = false;
          this.dragOffsetY = 0;
        })
    )
  }

  /** 锚点卡与列表之间的分隔：细线 + 轻量标题，靠留白分层而不是加卡片 */
  @Builder
  SectionDivider() {
    Column({ space: 10 }) {
      Divider()
        .color(DetailTheme.DIVIDER)
        .strokeWidth(0.5)
      Text(this.totalReplies >= 0 ? `全部回复 ${this.totalReplies}` : '全部回复')
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontFeature('"tnum" 1')
        .fontColor(DetailTheme.TEXT_SUB)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ left: 16, right: 16, top: 4, bottom: 4 })
  }

  @Builder
  ListFooter() {
    Column() {
      if (this.hasMore && !this.loading && this.errorText.length === 0) {
        PageState({ compact: true, actionLabel: '加载更多',
          onAction: (): void => { this.onLoadMore(); } })
      } else {
        PagingFooter({ loading: this.loading, error: this.errorText, hasMore: this.hasMore,
          endText: this.subPosts.length > 0 ? '没有更多回复' : '',
          onRetry: (): void => { this.onRetry(); } })
      }
    }.width('100%').padding({ bottom: LIST_BOTTOM_PAD + this.safeBottomVp })
  }

  /** 楼中楼弹层的回复入口，使用系统材质胶囊；内容层避免叠加自绘玻璃。 */
  @Builder
  FloatingReplyPill() {

    Stack() {
      MaterialTabs({ slot: MaterialSlot.BOTTOM_BAR, barHeight: PILL_HEIGHT, barWidth: this.pillWidthVp,
        barContent: (): void => { this.ReplyPillTab(); } })

      .borderRadius(PILL_RADIUS)
      .clip(false)
      .width(this.pillWidthVp)
      .height(PILL_HEIGHT)
    }
    .width(this.pillWidthVp)
    .height(PILL_HEIGHT)

    .borderRadius(PILL_RADIUS)

    // 全屏内容层铺到物理底边，胶囊避让手势区后仍停在原来的屏幕位置。
    .margin({ left: PILL_GUTTER, right: PILL_GUTTER, bottom: this.safeBottomVp })
  }

  @Builder
  ReplyPillTab() {
    Row({ space: 8 }) {
      SymbolGlyph($r('sys.symbol.pencil_line'))
        .fontSize(23)
        .maxFontScale(FONT_SCALE_MAX_ICON)
        .fontColor([DetailTheme.TEXT_MAIN])

      Text(this.replyLabel())
        .fontSize(15)
        .fontColor(DetailTheme.TEXT_MAIN)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
    }

    .height('100%')

    .width('100%')

    .padding({ left: PILL_RADIUS - 12, right: 14 })
    .accessibilityGroup(true)
    .accessibilityText(this.replyLabel())
    .id('subreply-reply-entry')
    .onClick(() => {
      this.onReply();
    })
  }

  @Builder
  FullPageTopBar() {
    Row({ space: 10 }) {
      GlassBackButton({
        onTap: (): void => { this.requestClose(); }
      })
        .id('subreply-close')

      Text(this.sheetTitle())
        .fontSize(UiLayout.HEADER_TITLE)
        .maxFontScale(FONT_SCALE_MAX_CHROME)
        .fontWeight(600)
        .lineHeight('21fp')
        .fontFeature('"tnum" 1')
        .fontColor(DetailTheme.TEXT_MAIN)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .textAlign(TextAlign.Center)
        .layoutWeight(1)

      Blank().width(40)
    }
    .width('100%')
    .height(52)
    .margin({ top: this.safeTopVp })
    .padding({ left: UiLayout.PAGE_GUTTER, right: UiLayout.PAGE_GUTTER })
    .alignItems(VerticalAlign.Center)
    .clip(false)
  }

  build() {
    if (this.fullPageCard) {
      Stack({ alignContent: Alignment.Top }) {
        Stack({ alignContent: Alignment.Bottom }) {
          List({ space: ThreadCardLayout.LIST_GAP, scroller: this.listScroller }) {
            ListItem() {
              Row().width('100%').height(this.safeTopVp + 50)
            }

            ListItem() {
              AnchorReplyCard({
                tid: this.tid,
                threadTitle: this.threadTitle,
                onOpenAuthor: (): void => { this.onOpenUser(this.anchor.author); },
                item: this.anchor,
                canDelete: this.canDeleteAnchor,
                deletePending: this.deletePending,
                onDelete: this.onDeleteAnchor,
                isThreadAuthor: this.anchorIsThreadAuthor,
                cardStyle: true,
                agreeState: this.anchorAgreeState,
                bodyBuilder: this.anchorBody,
                onToggleLike: this.onToggleAnchorLike,
                onReply: this.onReply
              })
            }
            .padding({ left: ThreadCardLayout.CARD_OUTER_MARGIN, right: ThreadCardLayout.CARD_OUTER_MARGIN })

            ListItem() {
              Text(this.totalReplies >= 0 ? `全部回复 ${this.totalReplies}` : '全部回复')
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontFeature('"tnum" 1')
                .fontColor(DetailTheme.TEXT_SUB)
                .width('100%')
                .padding({ left: 16, right: 16, top: 6, bottom: 2 })
            }

            ForEach(this.subPosts, (sub: SubPostItem) => {
              ListItem() {
                SubReplyDetailItem({
                  tid: this.tid,
                  parentPid: this.anchor.pid,
                  threadTitle: this.threadTitle,
                  onOpenAuthor: (): void => { this.onOpenUser(sub.author); },
                  sub: sub,
                  canDelete: this.canDeleteSub(sub),
                  deletePending: this.deletePending,
                  onDelete: (): void => { this.onDeleteSub(sub); },
                  agreeState: this.subAgreeState(sub),
                  cardStyle: true,
                  bodyBuilder: (): void => {
                    this.subBody(sub);
                  },
                  onReply: (): void => { this.onReplySub(sub); },
                  onToggleLike: (): void => {
                    this.onToggleSubLike(sub);
                  }
                })
              }
              .padding({ left: ThreadCardLayout.CARD_OUTER_MARGIN, right: ThreadCardLayout.CARD_OUTER_MARGIN })
            }, (sub: SubPostItem) => `${sub.pid}`)

            ListItem() {
              this.ListFooter();
            }
          }
          .width('100%')
          .height('100%')
          .backgroundColor(AppTheme.BG)
          .scrollBar(BarState.Off)
          .id('subreply-list')
          .onAppear(() => {
            this.scrollToTargetSubPost();
          })
          .onDidScroll((): void => {
            try {
              const y: number = this.listScroller.currentOffset().yOffset;
              if (Number.isFinite(y)) {
                this.scrollOffsetY = Math.max(0, y);
              }
            } catch (_) {}
          })
          .onReachStart((): void => { this.scrollOffsetY = 0; })
          .onScrollIndex((start: number, end: number, center: number): void => {
            this.onViewportChange(buildViewportAnchorFromList(start, end, center, this.subPosts.length, 3));
          })
          .onReachEnd(() => {
            this.onLoadMore();
          })
          .linearGradientBlur(this.fullPageTopBlur().radius, {
            fractionStops: this.fullPageTopBlur().stops,
            direction: GradientDirection.Bottom
          })

          BottomFadeScrim({ scrimHeight: 68, surfaceMode: BottomScrimSurface.PAGE })

          this.FloatingReplyPill();
        }
        .width('100%')
        .height('100%')

        this.FullPageTopBar();
      }
      .width('100%')
      .height('100%')
      .backgroundColor(AppTheme.BG)
      .onAreaChange((_old: Area, area: Area): void => {
        const h: number = Number(area.height);
        if (h > 100 && Math.abs(h - this.viewportHeight) > 0.5) {
          this.viewportHeight = h;
        }
      })
      .translate({ x: this.sheetVisible ? 0 : this.screenWidthVp })
      .animation(motionConfig.standardParam())
    } else {
      Stack({ alignContent: Alignment.Bottom }) {
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor('#66000000')
          .opacity(this.sheetVisible ? Math.max(0, 1 - this.dragOffsetY / 420) : 0)
          .animation(this.isDragging ? { duration: 0 } : motionConfig.fadeParam(240))
          .onClick((): void => { this.requestClose(); })

        Column() {
          this.Header();

          Stack({ alignContent: Alignment.Bottom }) {
            List({ space: 0, scroller: this.listScroller }) {
              ListItem() {
                AnchorReplyCard({
                  tid: this.tid,
                  threadTitle: this.threadTitle,
                  onOpenAuthor: (): void => { this.onOpenUser(this.anchor.author); },
                  item: this.anchor,
                  canDelete: this.canDeleteAnchor,
                  deletePending: this.deletePending,
                  onDelete: this.onDeleteAnchor,
                  isThreadAuthor: this.anchorIsThreadAuthor,
                  agreeState: this.anchorAgreeState,
                  bodyBuilder: this.anchorBody,
                  onToggleLike: this.onToggleAnchorLike,
                  onReply: this.onReply
                })
              }

              ListItem() {
                this.SectionDivider();
              }

              ForEach(this.subPosts, (sub: SubPostItem, index: number) => {
                ListItem() {
                  Column() {
                    SubReplyDetailItem({
                      tid: this.tid,
                      parentPid: this.anchor.pid,
                      threadTitle: this.threadTitle,
                      onOpenAuthor: (): void => { this.onOpenUser(sub.author); },
                      sub: sub,
                      canDelete: this.canDeleteSub(sub),
                      deletePending: this.deletePending,
                      onDelete: (): void => { this.onDeleteSub(sub); },
                      agreeState: this.subAgreeState(sub),
                      bodyBuilder: (): void => {
                        this.subBody(sub);
                      },
                      onReply: (): void => { this.onReplySub(sub); },
                      onToggleLike: (): void => {
                        this.onToggleSubLike(sub);
                      }
                    })
                    if (index < this.subPosts.length - 1) {
                      Divider()
                        .color(DetailTheme.DIVIDER)
                        .strokeWidth(0.5)
                        .margin({ left: 44 })
                    }
                  }
                }
                .padding({ left: 16, right: 16 })
              }, (sub: SubPostItem) => `${sub.pid}`)

              ListItem() {
                this.ListFooter();
              }
            }
            .width('100%')
            .height('100%')
            .scrollBar(BarState.Off)
            // 避让空间放在可滚动的 ListFooter，保持内容可经过玻璃后方。
            .id('subreply-list')
            .onAppear(() => {
              this.scrollToTargetSubPost();
            })
            .onScrollIndex((start: number, end: number, center: number): void => {
              this.onViewportChange(buildViewportAnchorFromList(start, end, center, this.subPosts.length, 2));
            })
            .onReachEnd(() => {
              this.onLoadMore();
            })

            // 列表底部柔和渐隐保护层，位于列表之上、回复胶囊之下
            BottomFadeScrim({ scrimHeight: 68, surfaceMode: BottomScrimSurface.SHEET })

            // 后写的在 Stack 上层，胶囊浮在列表之上
            this.FloatingReplyPill();
          }
          .width('100%')
          .layoutWeight(1)
        }
        .width('100%')
        .height('84%')
        .borderRadius({ topLeft: 24, topRight: 24 })
        .border({ width: { top: 0.5 }, color: DetailTheme.SHEET_TOP_RIM })
        .backgroundColor(DetailTheme.SHEET_BG)
        .clip(true)
        .translate({ y: this.sheetVisible ? this.dragOffsetY : this.screenHeightVp })
        .animation(this.isDragging ? { duration: 0 } : motionConfig.standardParam())
      }
      .width('100%')
      .height('100%')
    }
  }
}
