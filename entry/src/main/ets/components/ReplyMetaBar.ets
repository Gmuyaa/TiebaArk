/** 评论下方的楼层、楼主回复提示与点赞操作行；详情模式保留左侧文字回复入口。 */

import { AgreeState } from '../viewmodel/AgreeActionVM';
import { AppTheme, DetailTheme } from '../theme/Theme';
import { CardSurfaceStyle } from '../common/appearance/CardSurfaceStyle';
import { ThreadCardLayout } from '../common/appearance/ThreadCardLayout';
import { FONT_SCALE_MAX_META } from '../common/appearance/FontSizeScale';
import { formatCount } from '../model/UserProfile';
import { motionConfig, motionLikeBounceEffect } from '../common/appearance/MotionPolicy';
import { haptics } from '../common/appearance/Haptics';

@ComponentV2
export struct ReplyMetaBar {
  /** 完整回复详情：32vp 视觉操作行，点击区向上下各延伸 6vp。 */
  @Param detailLayout: boolean = false;
  /** 一级评论楼层号；缺失时不补占位。 */
  @Param floor: number = 0;
  @Param showFloor: boolean = true;
  @Param showReply: boolean = false;
  @Param hasAuthorReply: boolean = false;
  @Param hasAuthorLiked: boolean = false;

  @Require @Param agreeState: AgreeState;
  @Event onToggleLike: () => void = (): void => {};
  /** 详情模式的文字入口回复当前评论，由调用方区分父楼层与子评论。 */
  @Event onReply: () => void = (): void => {};
  @Local likeEffectTrigger: number = 0;

  @Builder
  AuthorReplyPill() {
    Text('楼主回复了')
      .fontSize(11)
      .maxFontScale(FONT_SCALE_MAX_META)
      .fontWeight(FontWeight.Medium)
      .letterSpacing(0.1)
      .fontColor(DetailTheme.AUTHOR_BADGE_TEXT)
      .height(20)
      .padding({ left: 7.5, right: 7.5 })
      .borderRadius(10)
      .backgroundColor(DetailTheme.AUTHOR_BADGE_BACKGROUND)
      .linearGradient(CardSurfaceStyle.authorReplyPillGradient())
      .border(CardSurfaceStyle.authorReplyPillBorder())
      .shadow(CardSurfaceStyle.authorReplyPillShadow())
      .accessibilityText('楼主回复了')
  }

  @Builder
  AuthorLikePill() {
    Text('楼主赞过')
      .fontSize(11)
      .maxFontScale(FONT_SCALE_MAX_META)
      .fontWeight(FontWeight.Medium)
      .letterSpacing(0.1)
      .fontColor(AppTheme.EMPHASIS)
      .height(20)
      .padding({ left: 7.5, right: 7.5 })
      .borderRadius(10)
      .backgroundColor(AppTheme.EMPHASIS_LIGHT)
      .linearGradient(CardSurfaceStyle.authorLikePillGradient())
      .border(CardSurfaceStyle.authorLikePillBorder())
      .shadow(CardSurfaceStyle.authorLikePillShadow())
      .accessibilityText('楼主赞过')
  }

  private likeDisplayText(): string {
    const count: number = this.agreeState.displayCount();
    if (count <= 0) {
      return '赞';
    }
    return formatCount(count);
  }

  @Builder
  LikeEntry() {
    Row({ space: ThreadCardLayout.METRIC_ITEM_GAP }) {
      SymbolGlyph(this.agreeState.liked() ? $r('sys.symbol.hand_thumbsup_fill')
        : $r('sys.symbol.hand_thumbsup'))
        .fontSize(ThreadCardLayout.METRIC_ICON_SIZE)
        .maxFontScale(1)
        .fontColor([this.agreeState.liked() ? AppTheme.EMPHASIS : DetailTheme.COMMENT_ACTION])
        .symbolEffect(motionLikeBounceEffect(), this.likeEffectTrigger)
      Text(this.likeDisplayText())
        .fontSize(ThreadCardLayout.METRIC_TEXT_SIZE)
        .fontWeight(FontWeight.Medium)
        .maxFontScale(FONT_SCALE_MAX_META)
        .maxLines(1)
        .fontFeature('"tnum" 1')
        .fontColor(this.agreeState.liked() ? AppTheme.EMPHASIS : DetailTheme.COMMENT_ACTION)
        .contentTransition(motionConfig.numericTransition(this.likeDisplayText()))
    }
    .alignItems(VerticalAlign.Center)
    .constraintSize({ minWidth: this.detailLayout ? 44 : 40, minHeight: this.detailLayout ? 32 : 24 })
    .justifyContent(FlexAlign.End)
    .responseRegion(this.detailLayout
      ? [{ x: 0, y: 0, width: '100%', height: '100%' }, { x: 0, y: -6, width: '100%', height: 44 }]
      : [{ x: -6, y: -10, width: '100%', height: 44 }, { x: 6, y: -10, width: '100%', height: 44 }])
    .borderRadius(8)
    .clickEffect(motionConfig.clickEffect(ClickEffectLevel.MIDDLE))
    .accessibilityGroup(true)
    .accessibilityText(`${this.agreeState.liked() ? '取消点赞' : '赞'} ${this.agreeState.displayCount()}`)
    .onClick(() => {
      haptics.tapLight();
      if (!this.agreeState.liked()) {
        this.likeEffectTrigger++;
      }
      this.onToggleLike();
    })
  }

  build() {
    Row({ space: 6 }) {
      if (this.detailLayout || this.showReply) {
        Row({ space: ThreadCardLayout.METRIC_ITEM_GAP }) {
          SymbolGlyph($r('sys.symbol.arrowshape_turn_up_left'))
            .fontSize(ThreadCardLayout.METRIC_ICON_SIZE)
            .maxFontScale(1)
            .fontColor([DetailTheme.COMMENT_ACTION])
          Text('回复')
            .fontSize(ThreadCardLayout.METRIC_TEXT_SIZE)
            .fontWeight(FontWeight.Medium)
            .maxFontScale(FONT_SCALE_MAX_META)
            .maxLines(1)
            .fontColor(DetailTheme.COMMENT_ACTION)
        }
        .alignItems(VerticalAlign.Center)
        .constraintSize({ minHeight: this.detailLayout ? 32 : 24 })
        .responseRegion(this.detailLayout
          ? [{ x: -4, y: -6, width: '100%', height: 44 }, { x: 4, y: -6, width: '100%', height: 44 }]
          : [{ x: -4, y: -10, width: '100%', height: 44 }, { x: 4, y: -10, width: '100%', height: 44 }])
        .borderRadius(8)
        .clickEffect(motionConfig.clickEffect(ClickEffectLevel.MIDDLE))
        .accessibilityGroup(true)
        .accessibilityText('回复')
        .onClick(() => { this.onReply(); })
      }
      if (this.showFloor && this.floor > 0) {
        Text(`${this.floor}楼`)
          .fontSize(12)
          .fontFeature('"tnum" 1')
          .fontColor(DetailTheme.COMMENT_META)
      }
      if (this.hasAuthorReply) {
        this.AuthorReplyPill();
      }
      if (this.hasAuthorLiked) {
        this.AuthorLikePill();
      }
      Blank()
        .layoutWeight(1)

      this.LikeEntry()
    }
    // 外层保持内容高度，详情点击区扩展不撑大视觉行。
    .alignItems(VerticalAlign.Center)
    .width('100%')
  }
}
