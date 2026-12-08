/**
 * 回复详情面板顶部的锚点回复卡：完整展示被展开的那条一级回复，给下面那串回复提供上下文。
 * 正文用与主列表同一套富文本渲染（由页面以 `bodyBuilder` 传入），图片与长正文都完整展示、不截断；
 * 组件自身不碰网络，点赞与回复都只把点击意图抛给页面。
 */

import { PostItem } from '../model/ThreadDetail';
import { AgreeState } from '../viewmodel/AgreeActionVM';
import { AppTheme, DetailTheme } from '../theme/Theme';
import { COMMENT_NICKNAME_SIZE } from '../common/appearance/PostTypography';
import { ThreadCardLayout } from '../common/appearance/ThreadCardLayout';
import { motionConfig, motionLikeBounceEffect } from '../common/appearance/MotionPolicy';
import { haptics } from '../common/appearance/Haptics';
import { AvatarComponent } from './AvatarComponent';
import { ThreadAuthorBadge } from './ThreadAuthorBadge';
import { ForumLevelBadge } from './ForumLevelBadge';
import { UserGrowthBadge } from './UserGrowthBadge';
import { ReplyMetaBar } from './ReplyMetaBar';
import { CommentMetadata } from './CommentMetadata';
import { CommentActionHost } from './CommentActionHost';
import { postCommentTarget } from '../model/CommentAction';

@ComponentV2
export struct AnchorReplyCard {
  @Param tid: number = 0;
  @Param threadTitle: string = '';
  @Param canDelete: boolean = false;
  @Param deletePending: boolean = false;
  @Event onDelete: () => void = (): void => {};
  @Event onOpenAuthor: () => void = (): void => {};
  @Require @Param item: PostItem;
  @Param isThreadAuthor: boolean = false;
  @Param cardStyle: boolean = false;

  @Require @Param agreeState: AgreeState;
  @BuilderParam bodyBuilder: () => void = this.emptyBody;
  @Event onToggleLike: () => void = (): void => {};
  @Event onReply: () => void = (): void => {};
  @Local private likeEffectTrigger: number = 0;

  @Builder
  emptyBody() {
  }

  @Builder
  TopRightLike() {
    Row({ space: 4 }) {
      SymbolGlyph(this.agreeState.liked() ? $r('sys.symbol.hand_thumbsup_fill')
        : $r('sys.symbol.hand_thumbsup'))
        .fontSize(17)
        .fontColor([this.agreeState.liked() ? DetailTheme.ACCENT : DetailTheme.COMMENT_ACTION])
        .symbolEffect(motionLikeBounceEffect(), this.likeEffectTrigger)
      if (this.agreeState.displayCount() > 0) {
        Text(`${this.agreeState.displayCount()}`)
          .fontSize(12)
          .fontColor(this.agreeState.liked() ? DetailTheme.ACCENT : DetailTheme.COMMENT_ACTION)
          .fontFeature('"tnum" 1')
          .contentTransition(motionConfig.numericTransition(`${this.agreeState.displayCount()}`))
      }
    }
    .alignItems(VerticalAlign.Center)
    .justifyContent(FlexAlign.End)
    .constraintSize({ minWidth: 36, minHeight: 30 })
    .padding({ left: 6, right: 2 })
    .responseRegion({ x: -6, y: -6, width: '100%', height: 42 })
    .borderRadius(8)
    .clickEffect(motionConfig.clickEffect(ClickEffectLevel.MIDDLE))
    .flexShrink(0)
    .accessibilityGroup(true)
    .accessibilityText(this.agreeState.liked() ? '取消点赞' : '点赞')
    .onClick(() => {
      haptics.tapLight();
      if (!this.agreeState.liked()) {
        this.likeEffectTrigger++;
      }
      this.onToggleLike();
    })
  }

  @Builder
  Badge(text: string, filled: boolean) {
    Text(text)
      .fontSize(10.5)
      .fontWeight(FontWeight.Medium)
      .constraintSize({ minHeight: 16 })
      .flexShrink(0)
      .fontColor(filled ? AppTheme.ON_ACCENT : DetailTheme.ACCENT_DARK)
      .backgroundColor(filled ? DetailTheme.ACCENT : DetailTheme.ACCENT_LIGHT)
      .borderRadius(4)
      .padding({ left: 5, right: 5, top: 2, bottom: 2 })
  }

  build() {
    CommentActionHost({ target: postCommentTarget(this.item, this.tid, this.threadTitle),
      canDelete: this.canDelete, deletePending: this.deletePending, onDelete: this.onDelete,
      content: (): void => { this.ReplyContent(); } })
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
              UserGrowthBadge({ level: this.item.author.growthLevel })
              if (this.item.author.level > 0) {
                ForumLevelBadge({ level: this.item.author.level, levelName: this.item.author.levelName })
                  .flexShrink(0).accessibilityText(`吧内等级 ${this.item.author.level} ${this.item.author.levelName}`)
              }
              if (this.isThreadAuthor) {
                ThreadAuthorBadge();
              }
              if (this.item.author.isBawu) {
                this.Badge('吧务', false);
              }
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)

            CommentMetadata({
              floor: this.item.floor,
              timeText: this.item.timeText,
              ipLocation: this.item.author.ipLocation
            })
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)

          this.TopRightLike()
        }
        .width('100%')
        .alignItems(VerticalAlign.Top)

        Column() {
          this.bodyBuilder();
        }
        .width('100%')
        .margin({ top: 9 })
        .onClick(() => { this.onReply(); })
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
              UserGrowthBadge({ level: this.item.author.growthLevel })
              if (this.item.author.level > 0) {
                ForumLevelBadge({ level: this.item.author.level, levelName: this.item.author.levelName })
                  .flexShrink(0).accessibilityText(`吧内等级 ${this.item.author.level} ${this.item.author.levelName}`)
              }
              if (this.isThreadAuthor) {
                ThreadAuthorBadge();
              }
              if (this.item.author.isBawu) {
                this.Badge('吧务', false);
              }
            }
            .layoutWeight(1)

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
            this.bodyBuilder();
          }
          .width('100%')
          .margin({ top: 8 })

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
