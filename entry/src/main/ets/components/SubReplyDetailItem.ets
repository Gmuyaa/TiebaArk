/**
 * 回复详情面板里的一条楼中楼回复（完整样式），与 `SubReplyPreviewItem`（灰块预览）刻意做成两种密度：
 * 预览只有"谁回复谁 + 内容"，面板带头像、昵称/身份、时间、正文与操作，接近正式评论区。
 * 头像右侧内容整体缩进，保证多行正文与昵称左边缘对齐。
 */

import { SubPostItem } from '../model/ThreadDetail';
import { AgreeState } from '../viewmodel/AgreeActionVM';
import { AppTheme as BrandTheme, DetailTheme } from '../theme/Theme';
import { COMMENT_NICKNAME_SIZE } from '../common/appearance/PostTypography';
import { ThreadCardLayout } from '../common/appearance/ThreadCardLayout';
import { motionConfig, motionLikeBounceEffect } from '../common/appearance/MotionPolicy';
import { haptics } from '../common/appearance/Haptics';
import { AvatarComponent } from './AvatarComponent';
import { ThreadAuthorBadge } from './ThreadAuthorBadge';
import { ForumLevelBadge } from './ForumLevelBadge';
import { CommentActionHost } from './CommentActionHost';
import { CommentMetadata } from './CommentMetadata';
import { ReplyMetaBar } from './ReplyMetaBar';
import { subCommentTarget } from '../model/CommentAction';

@ComponentV2
export struct SubReplyDetailItem {
  @Param tid: number = 0;
  @Param parentPid: number = 0;
  @Param threadTitle: string = '';
  @Param canDelete: boolean = false;
  @Param deletePending: boolean = false;
  @Event onDelete: () => void = (): void => {};
  @Event onOpenAuthor: () => void = (): void => {};
  @Require @Param sub: SubPostItem;
  @Require @Param agreeState: AgreeState;
  /** 本条作者是否是当前父评论作者 */
  @Param isFloorAuthor: boolean = false;
  /** 卡片化模式：与一级评论卡片样式一致（无左缩进、右上角点赞、无底栏操作行）。 */
  @Param cardStyle: boolean = false;
  /** 正文（富文本），由页面提供，保证与主列表同一套渲染 */
  @BuilderParam bodyBuilder: () => void = this.emptyBody;
  /** 回复当前子评论，调用方保留本条及所属父楼层。 */
  @Event onReply: () => void = (): void => {};
  @Event onToggleLike: () => void = (): void => {};
  /** 正文里的图片点击 */
  @Event onViewImage: (url: string) => void = (): void => {};
  @Local private likeEffectTrigger: number = 0;

  @Builder
  emptyBody() {
  }

  @Builder
  RoleBadge(label: string) {
    Text(label)
      .fontSize(10.5)
      .fontWeight(FontWeight.Medium)
      .constraintSize({ minHeight: 16 })
      .flexShrink(0)
      .fontColor(DetailTheme.ACCENT_DARK)
      .backgroundColor(DetailTheme.ACCENT_LIGHT)
      .borderRadius(4)
      .padding({ left: 5, right: 5, top: 2, bottom: 2 })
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

  build() {
    CommentActionHost({ target: subCommentTarget(this.sub, this.tid, this.parentPid, this.threadTitle),
      canDelete: this.canDelete, deletePending: this.deletePending, onDelete: this.onDelete,
      content: (): void => { this.ReplyContent(); } })
  }

  @Builder
  ReplyContent() {
    if (this.cardStyle) {
      Column() {
        Row({ space: 10 }) {
          AvatarComponent({ url: this.sub.author.portraitUrl, avatarSize: 34, fallbackName: this.sub.author.displayName })
            .onClick(() => { this.onOpenAuthor(); })

          Column({ space: 2 }) {
            Row({ space: 6 }) {
              Text(this.sub.author.displayName)
                .fontSize(COMMENT_NICKNAME_SIZE)
                .fontWeight(FontWeight.Medium)
                .flexShrink(1)
                .fontColor(DetailTheme.TEXT_MAIN)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .onClick(() => { this.onOpenAuthor(); })

              if (this.sub.author.level > 0) {
                ForumLevelBadge({ level: this.sub.author.level, levelName: this.sub.author.levelName })
                  .flexShrink(0).accessibilityText(`吧内等级 ${this.sub.author.level} ${this.sub.author.levelName}`)
              }

              if (this.isFloorAuthor) {
                this.RoleBadge('层主');
              }

              if (this.sub.isThreadAuthor) {
                ThreadAuthorBadge();
              }
              if (this.sub.author.isBawu) {
                this.RoleBadge('吧务');
              }
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)

            CommentMetadata({ timeText: this.sub.timeText, ipLocation: this.sub.author.ipLocation })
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
      .backgroundColor(BrandTheme.CARD)
    } else {
      Row({ space: 10 }) {
        AvatarComponent({ url: this.sub.author.portraitUrl, avatarSize: 34, fallbackName: this.sub.author.displayName })
          .onClick(() => { this.onOpenAuthor(); })

        Column() {
          Row({ space: 6 }) {
            Text(this.sub.author.displayName)
              .fontSize(COMMENT_NICKNAME_SIZE)
              .fontWeight(FontWeight.Medium)
              .flexShrink(1)
              .fontColor(DetailTheme.TEXT_MAIN)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .onClick(() => { this.onOpenAuthor(); })

            if (this.sub.author.level > 0) {
              ForumLevelBadge({ level: this.sub.author.level, levelName: this.sub.author.levelName })
                .flexShrink(0).accessibilityText(`吧内等级 ${this.sub.author.level} ${this.sub.author.levelName}`)
            }

            if (this.isFloorAuthor) {
              this.RoleBadge('层主');
            }

            if (this.sub.isThreadAuthor) {
              ThreadAuthorBadge();
            }
            if (this.sub.author.isBawu) {
              this.RoleBadge('吧务');
            }

          }
          .width('100%')
          .alignItems(VerticalAlign.Center)

          CommentMetadata({ timeText: this.sub.timeText, ipLocation: this.sub.author.ipLocation })
            .margin({ top: 2 })

          Column() {
            this.bodyBuilder();
          }
          .width('100%')
          .margin({ top: 8 })

          ReplyMetaBar({
            detailLayout: true,
            agreeState: this.agreeState,
            onReply: this.onReply,
            onToggleLike: this.onToggleLike
          })
            .margin({ top: 6 })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)
      .padding({ top: 14, bottom: 8 })
    }
  }
}
