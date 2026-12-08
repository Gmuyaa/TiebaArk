/** 一级回复组件。点赞使用可观察状态对象，正文与楼中楼入口共用回复目标。 */

import { openUserByIdentity } from '../navigation/UserNavigation';
import { PostItem, SubPostItem } from '../model/ThreadDetail';
import { AgreeState } from '../viewmodel/AgreeActionVM';
import { AppTheme as BrandTheme, DetailTheme } from '../theme/Theme';
import { motionConfig, motionLikeBounceEffect } from '../common/appearance/MotionPolicy';
import { haptics } from '../common/appearance/Haptics';
import { COMMENT_NICKNAME_SIZE } from '../common/appearance/PostTypography';
import { ThreadCardLayout } from '../common/appearance/ThreadCardLayout';
import { AvatarComponent } from './AvatarComponent';
import { ThreadAuthorBadge } from './ThreadAuthorBadge';
import { ThreadBawuBadge } from './ThreadBawuBadge';
import { ForumLevelBadge } from './ForumLevelBadge';
import { UserGrowthBadge } from './UserGrowthBadge';
import { ReplyMetaBar } from './ReplyMetaBar';
import { CommentMetadata } from './CommentMetadata';
import { SubReplyPreviewBox } from './SubReplyPreviewBox';
import { CommentActionHost } from './CommentActionHost';
import { postCommentTarget } from '../model/CommentAction';

const AVATAR_SIZE: number = 36;
/** 头像与右栏的横向间距；右栏缩进全靠它，不要再给右栏加 padding-left */
const AVATAR_GAP: number = 12;

const NAME_BODY_GAP: number = 8;
const BODY_META_GAP: number = 10;
const SUB_BOX_GAP: number = 10;

// 禁止加 @ReusableV2：正文通过 @BuilderParam bodyBuilder 传入外部闭包，组件复用时 @BuilderParam 不更新，会导致评论正文与用户错位。
@ComponentV2
export struct ReplyItem {
  @Param tid: number = 0;
  @Param threadTitle: string = '';
  @Param canDelete: boolean = false;
  @Param deletePending: boolean = false;
  @Param canDeleteSub: (sub: SubPostItem) => boolean = (_sub: SubPostItem): boolean => false;
  @Event onDelete: () => void = (): void => {};
  @Event onDeleteSub: (sub: SubPostItem) => void = (_sub: SubPostItem): void => {};
  @Require @Param item: PostItem;
  @Param isThreadAuthor: boolean = false;

  @Require @Param agreeState: AgreeState;
  @Param subPosts: SubPostItem[] = [];
  @Param subTotalCount: number = 0;
  @Param subLoading: boolean = false;
  @Param subErrorText: string = '';
  /** 楼中楼里是否出现过楼主回复 */
  @Param hasAuthorReply: boolean = false;
  /** 方案 B 一楼一卡模式：独立圆角卡、无正文左缩进、楼层在时间前、点赞在右上角、去底栏操作行、楼中楼脱壳竖导轨。 */
  @Param cardStyle: boolean = false;
  @BuilderParam bodyBuilder: () => void = this.emptyBody;

  @Event onToggleLike: () => void = (): void => {};
  @Event onReply: () => void = (): void => {};
  @Event onOpenSubDetail: () => void = (): void => {};
  @Event onRetrySubPosts: () => void = (): void => {};
  @Event onViewImage: (url: string) => void = (): void => {};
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

  /** 有楼中楼数据、正在加载或失败时都显示灰块，避免"有没有楼中楼"在视觉上闪烁 */
  private shouldShowSubPreview(): boolean {
    return this.subPosts.length > 0 || this.subLoading || this.subErrorText.length > 0;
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
        // 卡片顶行：左侧头像 + 昵称/徽章 &「楼层 时间 IP」；右上角点赞按钮。
        Row({ space: 10 }) {
          AvatarComponent({ url: this.item.author.portraitUrl, avatarSize: 34, fallbackName: this.item.author.displayName })
            .onClick(() => { openUserByIdentity(this.item.author.id, this.item.author.portraitUrl, this.item.author.displayName, this.getUIContext()); })

          Column({ space: 2 }) {
            Row({ space: 6 }) {
              Text(this.item.author.displayName)
                .fontSize(COMMENT_NICKNAME_SIZE)
                .fontWeight(FontWeight.Medium)
                .flexShrink(1)
                .fontColor(DetailTheme.TEXT_MAIN)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .onClick(() => { openUserByIdentity(this.item.author.id, this.item.author.portraitUrl, this.item.author.displayName, this.getUIContext()); })
              UserGrowthBadge({ level: this.item.author.growthLevel })
              if (this.item.author.level > 0) {
                ForumLevelBadge({ level: this.item.author.level, levelName: this.item.author.levelName })
                  .flexShrink(0).accessibilityText(`吧内等级 ${this.item.author.level} ${this.item.author.levelName}`)
              }
              if (this.isThreadAuthor) {
                ThreadAuthorBadge();
              }
              if (this.item.author.isBawu) {
                ThreadBawuBadge({ text: '吧务', textColor: DetailTheme.ACCENT_DARK,
                  backgroundColor: DetailTheme.ACCENT_LIGHT, borderColor: DetailTheme.ACCENT });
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

        // 取消正文左缩进，最大化卡片内阅读宽度；点击正文即可回复。
        Column() {
          this.bodyBuilder();
        }
        .width('100%')
        .margin({ top: 9 })
        .onClick(() => { this.onReply(); })

        if (this.shouldShowSubPreview()) {
          SubReplyPreviewBox({
            tid: this.tid,
            parentPid: this.item.pid,
            threadTitle: this.threadTitle,
            subPosts: this.subPosts,
            canDeleteSub: this.canDeleteSub,
            deletePending: this.deletePending,
            onDeleteSub: this.onDeleteSub,
            totalCount: this.subTotalCount,
            loading: this.subLoading,
            errorText: this.subErrorText,
            attachedRail: true,
            onOpenDetail: this.onOpenSubDetail,
            onRetry: this.onRetrySubPosts,
            onViewImage: this.onViewImage
          })
            .margin({ top: 10 })
        }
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
      Column() {
        // 左右双栏：左栏只有头像；右栏是「用户名行 → 正文 → 底部行 → 灰块」整列。
        // 正文起点由右列决定，头像不会把昵称行撑高。
        Row({ space: AVATAR_GAP }) {
          AvatarComponent({ url: this.item.author.portraitUrl, avatarSize: AVATAR_SIZE, fallbackName: this.item.author.displayName })
            .onClick(() => { openUserByIdentity(this.item.author.id, this.item.author.portraitUrl, this.item.author.displayName, this.getUIContext()); })

          // 不用 Column 的 space：三段纵向间距不相等，逐段用 margin 显式给（见常量区）
          Column() {
            // 顶部：作者（用户名 + 身份徽章）与楼层号。
            Row({ space: 10 }) {
              Row({ space: 6 }) {
                Text(this.item.author.displayName)
                  .fontSize(COMMENT_NICKNAME_SIZE)
                  .fontWeight(FontWeight.Medium)
                  .flexShrink(1)
                  .fontColor(DetailTheme.COMMENT_NICKNAME)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .onClick(() => { openUserByIdentity(this.item.author.id, this.item.author.portraitUrl, this.item.author.displayName, this.getUIContext()); })
                UserGrowthBadge({ level: this.item.author.growthLevel })
                if (this.item.author.level > 0) {
                  ForumLevelBadge({ level: this.item.author.level, levelName: this.item.author.levelName })
                    .flexShrink(0).accessibilityText(`吧内等级 ${this.item.author.level} ${this.item.author.levelName}`)
                }
                if (this.isThreadAuthor) {
                  ThreadAuthorBadge();
                }
                if (this.item.author.isBawu) {
                  ThreadBawuBadge({ text: '吧务', textColor: DetailTheme.ACCENT_DARK,
                    backgroundColor: DetailTheme.ACCENT_LIGHT, borderColor: DetailTheme.ACCENT });
                }
              }
              .layoutWeight(1)
              .alignItems(VerticalAlign.Center)

              if (this.item.floor > 0) {
                Text(`${this.item.floor}楼`)
                  .fontSize(12)
                  .fontFeature('"tnum" 1')
                  .fontColor(DetailTheme.COMMENT_META)
                  .flexShrink(0)
              }
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)

            CommentMetadata({ timeText: this.item.timeText, ipLocation: this.item.author.ipLocation })
              .margin({ top: 2 })

            // 时间与 IP 下方接正文，保留紧凑间距（NAME_BODY_GAP）。
            Column() {
              this.bodyBuilder();
            }
            .width('100%')
            .margin({ top: NAME_BODY_GAP })
            .onClick(() => { this.onReply(); })

            // 底部：回复入口、楼主回复标签与点赞。
            ReplyMetaBar({
              floor: this.item.floor,
              showFloor: false,
              showReply: true,
              hasAuthorReply: this.hasAuthorReply,
              agreeState: this.agreeState,
              onToggleLike: this.onToggleLike,
              onReply: this.onReply
            })
              .margin({ top: BODY_META_GAP })

            if (this.shouldShowSubPreview()) {
              SubReplyPreviewBox({
                tid: this.tid,
                parentPid: this.item.pid,
                threadTitle: this.threadTitle,
                subPosts: this.subPosts,
                canDeleteSub: this.canDeleteSub,
                deletePending: this.deletePending,
                onDeleteSub: this.onDeleteSub,
                totalCount: this.subTotalCount,
                loading: this.subLoading,
                errorText: this.subErrorText,
                onOpenDetail: this.onOpenSubDetail,
                onRetry: this.onRetrySubPosts,
                onViewImage: this.onViewImage
              })
                .margin({ top: SUB_BOX_GAP })
            }
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        .alignItems(VerticalAlign.Top)
        .padding({ left: 16, right: 16, top: 14, bottom: 14 })

        Divider()
          .strokeWidth(0.5)
          .color(DetailTheme.DIVIDER)
          .margin({ left: 16 + AVATAR_SIZE + AVATAR_GAP, right: 16 })
      }
      .width('100%')
    }
  }
}
