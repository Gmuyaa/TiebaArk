/**
 * 回复详情面板顶部的锚点回复卡：完整展示被展开的那条一级回复，给下面那串回复提供上下文。
 * 正文用与主列表同一套富文本渲染（由页面以 `bodyBuilder` 传入），图片与长正文都完整展示、不截断；
 * 组件自身不碰网络，点赞与回复都只把点击意图抛给页面。
 */

import { PostItem } from '../model/ThreadDetail';
import { AgreeState } from '../viewmodel/AgreeActionVM';
import { AppTheme, DetailTheme } from '../theme/Theme';
import { COMMENT_NICKNAME_SIZE } from '../common/appearance/PostTypography';
import { themeModeStore } from '../common/appearance/ThemeModeStore';
import { visualThemeStore } from '../common/appearance/VisualThemeStore';
import {
  COLLAPSE_FADE_HEIGHT_VP, COMMENT_COLLAPSE_MAX_HEIGHT_VP, CollapseSurface, collapseFadeColors
} from '../model/LongTextCollapse';
import { CollapseToggleRow } from './CollapseToggleRow';
import { threadBadgeStore } from '../common/appearance/ThreadBadgeStore';
import { ThreadCardLayout } from '../common/appearance/ThreadCardLayout';
import { CardSurfaceStyle } from '../common/appearance/CardSurfaceStyle';
import { AvatarComponent } from './AvatarComponent';
import { ThreadAuthorBadge } from './ThreadAuthorBadge';
import { UserBawuBadge } from './RoleBadge';
import { ForumLevelBadge } from './ForumLevelBadge';
import { UserGrowthBadge } from './UserGrowthBadge';
import { ReplyMetaBar } from './ReplyMetaBar';
import { CommentMetadata } from './CommentMetadata';
import { CommentActionHost } from './CommentActionHost';
import { CommentActionSheetState } from './CommentActionSheet';
import { postCommentTarget } from '../model/CommentAction';

@ComponentV2
export struct AnchorReplyCard {
  @Param tid: number = 0;
  @Param threadTitle: string = '';
  @Param actionSheet: CommentActionSheetState | undefined = undefined;
  @Param canDelete: boolean = false;
  @Param deletePending: boolean = false;
  @Event onDelete: () => void = (): void => {};
  @Event onOpenAuthor: () => void = (): void => {};
  @Require @Param item: PostItem;
  @Param isThreadAuthor: boolean = false;
  @Param cardStyle: boolean = false;

  @Require @Param agreeState: AgreeState;
  @Param collapsible: boolean = false;
  @Param collapsed: boolean = false;
  @BuilderParam bodyBuilder: () => void = this.emptyBody;
  @Event onToggleLike: () => void = (): void => {};
  @Event onReply: () => void = (): void => {};
  @Event onToggleCollapse: () => void = (): void => {};
  @Event onBodyMeasured: (heightVp: number) => void = (_h: number): void => {};

  @Builder
  emptyBody() {
  }

  build() {
    CommentActionHost({
      target: postCommentTarget(this.item, this.tid, this.threadTitle, this.isThreadAuthor),
      actionSheet: this.actionSheet,
      canDelete: this.canDelete,
      deletePending: this.deletePending,
      canReply: true,
      onDelete: this.onDelete,
      onReply: this.onReply,
      onOpenAuthor: this.onOpenAuthor,
      content: (): void => { this.ReplyContent(); }
    })
  }

  @Builder
  ReplyContent() {
    if (this.cardStyle) {
      Column() {
        Row({ space: 10 }) {
          AvatarComponent({ url: this.item.author.portraitUrl, avatarSize: 34, fallbackName: this.item.author.displayName })
            .onClick(() => { this.onOpenAuthor(); })

          Column({ space: 2 }) {
            Row({ space: 6 }) {
              Text(this.item.author.displayName)
                .onClick(() => { this.onOpenAuthor(); })
                .fontSize(COMMENT_NICKNAME_SIZE)
                .fontWeight(FontWeight.Medium)
                .flexShrink(1)
                .fontColor(DetailTheme.TEXT_MAIN)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
              if (threadBadgeStore.showPersonalLevel) {
                UserGrowthBadge({ level: this.item.author.growthLevel })
              }
              if (threadBadgeStore.showForumLevel && this.item.author.level > 0) {
                ForumLevelBadge({ level: this.item.author.level, levelName: this.item.author.levelName })
                  .flexShrink(0).accessibilityText(`吧内等级 ${this.item.author.level} ${this.item.author.levelName}`)
              }
              if (this.isThreadAuthor) {
                ThreadAuthorBadge();
              }
              if (threadBadgeStore.showBawuBadge && this.item.author.isBawu) {
                UserBawuBadge({
                  isBawu: this.item.author.isBawu,
                  bawuType: this.item.author.bawuType,
                  bawuTitle: this.item.author.bawuTitle
                });
              }
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)

            CommentMetadata({
              timeText: this.item.timeText,
              ipLocation: this.item.author.ipLocation
            })
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)

          if (this.item.floor > 0) {
            Text(`${this.item.floor}楼`)
              .fontSize(12)
              .fontFeature('"tnum" 1')
              .fontColor(DetailTheme.COMMENT_META)
              .flexShrink(0)
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Top)

        Column() {
          if (this.collapsed && this.collapsible) {
            Stack({ alignContent: Alignment.Bottom }) {
              Column() {
                this.bodyBuilder();
              }
              .width('100%')
              .alignItems(HorizontalAlign.Start)
              .constraintSize({ maxHeight: COMMENT_COLLAPSE_MAX_HEIGHT_VP })
              .clip(true)

              Column()
                .width('100%')
                .height(COLLAPSE_FADE_HEIGHT_VP)
                .linearGradient({
                  direction: GradientDirection.Bottom,
                  colors: collapseFadeColors(themeModeStore.isDark, visualThemeStore.isPaper, CollapseSurface.CARD)
                })
                .hitTestBehavior(HitTestMode.Transparent)
                .accessibilityLevel('no')
            }
            .width('100%')
          } else {
            Column() {
              this.bodyBuilder();
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
            .onSizeChange((_old: SizeOptions, area: SizeOptions): void => {
              const h: number = Number(area.height);
              if (!this.collapsed && h > 0) {
                this.onBodyMeasured(h);
              }
            })
          }
        }
        .width('100%')
        .margin({ top: 9 })
        .onClick(() => {
          if (this.actionSheet !== undefined && this.actionSheet.consumeRecentLongPress()) { return; }
          this.onReply();
        })

        if (this.collapsible) {
          CollapseToggleRow({
            expanded: !this.collapsed,
            expandLabel: '展开',
            collapseLabel: '收起',
            onToggle: (): void => { this.onToggleCollapse(); }
          })
            .margin({ top: 4 })
        }

        ReplyMetaBar({
          floor: this.item.floor,
          showFloor: false,
          showReply: true,
          agreeState: this.agreeState,
          onToggleLike: this.onToggleLike,
          onReply: this.onReply
        })
          .margin({ top: 10 })
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding({
        left: ThreadCardLayout.SIDE_PADDING,
        right: ThreadCardLayout.SIDE_PADDING,
        top: ThreadCardLayout.TOP_PADDING,
        bottom: ThreadCardLayout.BOTTOM_PADDING
      })
      .borderRadius(ThreadCardLayout.RADIUS)
      .backgroundColor(AppTheme.CARD)
      .shadow(CardSurfaceStyle.cardShadow(true))
    } else {
      Row({ space: 12 }) {
        AvatarComponent({ url: this.item.author.portraitUrl, avatarSize: 36, fallbackName: this.item.author.displayName })
          .onClick(() => { this.onOpenAuthor(); })

        Column() {
          Row({ space: 10 }) {
            Row({ space: 6 }) {
              Text(this.item.author.displayName)
                .onClick(() => { this.onOpenAuthor(); })
                .fontSize(COMMENT_NICKNAME_SIZE)
                .fontWeight(FontWeight.Medium)
                .flexShrink(1)
                .fontColor(DetailTheme.COMMENT_NICKNAME)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
              if (threadBadgeStore.showPersonalLevel) {
                UserGrowthBadge({ level: this.item.author.growthLevel })
              }
              if (threadBadgeStore.showForumLevel && this.item.author.level > 0) {
                ForumLevelBadge({ level: this.item.author.level, levelName: this.item.author.levelName })
                  .flexShrink(0).accessibilityText(`吧内等级 ${this.item.author.level} ${this.item.author.levelName}`)
              }
              if (this.isThreadAuthor) {
                ThreadAuthorBadge();
              }
              if (threadBadgeStore.showBawuBadge && this.item.author.isBawu) {
                UserBawuBadge({
                  isBawu: this.item.author.isBawu,
                  bawuType: this.item.author.bawuType,
                  bawuTitle: this.item.author.bawuTitle
                });
              }
            }
            .layoutWeight(1)
            .alignItems(VerticalAlign.Center)

            if (this.item.floor > 0) {
              Text(`${this.item.floor}楼`)
                .fontSize(12)
                .fontFeature('"tnum" 1')
                .fontColor(DetailTheme.COMMENT_META)
            }
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)

          CommentMetadata({ timeText: this.item.timeText, ipLocation: this.item.author.ipLocation })
            .margin({ top: 2 })

          Column() {
            if (this.collapsed && this.collapsible) {
              Stack({ alignContent: Alignment.Bottom }) {
                Column() {
                  this.bodyBuilder();
                }
                .width('100%')
                .alignItems(HorizontalAlign.Start)
                .constraintSize({ maxHeight: COMMENT_COLLAPSE_MAX_HEIGHT_VP })
                .clip(true)

                Column()
                  .width('100%')
                  .height(COLLAPSE_FADE_HEIGHT_VP)
                  .linearGradient({
                    direction: GradientDirection.Bottom,
                    colors: collapseFadeColors(themeModeStore.isDark, visualThemeStore.isPaper, CollapseSurface.SHEET)
                  })
                  .hitTestBehavior(HitTestMode.Transparent)
                  .accessibilityLevel('no')
              }
              .width('100%')
            } else {
              Column() {
                this.bodyBuilder();
              }
              .width('100%')
              .alignItems(HorizontalAlign.Start)
              .onSizeChange((_old: SizeOptions, area: SizeOptions): void => {
                const h: number = Number(area.height);
                if (!this.collapsed && h > 0) {
                  this.onBodyMeasured(h);
                }
              })
            }
          }
          .width('100%')
          .margin({ top: 8 })

          if (this.collapsible) {
            CollapseToggleRow({
              expanded: !this.collapsed,
              expandLabel: '展开',
              collapseLabel: '收起',
              onToggle: (): void => { this.onToggleCollapse(); }
            })
              .margin({ top: 4 })
          }

          ReplyMetaBar({
            detailLayout: true,
            agreeState: this.agreeState,
            onToggleLike: this.onToggleLike,
            onReply: this.onReply
          })
            .margin({ top: 6 })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)
      .padding({ left: 16, right: 16, top: 14, bottom: 8 })
    }
  }
}
