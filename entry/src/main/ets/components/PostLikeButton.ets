import { AppTheme } from '../theme/Theme';
import { motionConfig, motionLikeBounceEffect } from '../common/appearance/MotionPolicy';
import { haptics } from '../common/appearance/Haptics';

/**
 * 列表卡片与帖子详情页共用的点赞按钮组件。
 * 统一图标切换、弹簧微动效、数字滚动过渡与触感反馈；
 * 通过 resetKey（如 tid + 复用代数）在列表复用时直接重置动效状态，防止快速滑动动画串台。
 */
@ComponentV2
export struct PostLikeButton {
  @Param liked: boolean = false;
  @Param count: number = 0;
  /** 列表复用或目标切换时变化，用于重置符号动效触发计数。 */
  @Param resetKey: string = '';
  /** false = 水平排布（列表卡片）；true = 垂直排布（帖子页底栏）。 */
  @Param vertical: boolean = false;
  @Param itemGap: number = 4;
  @Param iconSize: number = 15;
  @Param textSize: number = 12;
  @Param textLineHeight: string = '';
  /** 计数 <= 0 时的占位文案（例如底栏显示“点赞”）；为空时按数字显示（<0 显示 —）。 */
  @Param zeroText: string = '';
  @Param activeIconColor: ResourceColor = AppTheme.EMPHASIS;
  @Param inactiveIconColor: ResourceColor = AppTheme.TEXT_MUTED;
  @Param activeTextColor: ResourceColor = AppTheme.EMPHASIS;
  @Param inactiveTextColor: ResourceColor = AppTheme.TEXT_MUTED;
  @Param controlId: string = '';
  @Param minTapWidth: number = 0;
  @Param minTapHeight: number = 0;
  @Param buttonPadding: Padding = {};
  @Event onToggle: () => void = (): void => {};

  @Local private likeEffectTrigger: number = 0;

  @Monitor('resetKey')
  onResetKeyChange(): void {
    this.likeEffectTrigger = 0;
  }

  private displayText(): string {
    if (this.zeroText.length > 0 && this.count <= 0) {
      return this.zeroText;
    }
    return this.count < 0 ? '—' : `${this.count}`;
  }

  private accessibilityLabel(): string {
    const action: string = this.liked ? '取消点赞' : '赞';
    const countLabel: string = this.count < 0 ? '数量未知' : `${this.count}`;
    return `${action} ${countLabel}`;
  }

  private handleTap(): void {
    haptics.tapLight();
    if (!this.liked) {
      this.likeEffectTrigger += 1;
    }
    this.onToggle();
  }

  @Builder
  LikeIcon() {
    SymbolGlyph(this.liked ? $r('sys.symbol.hand_thumbsup_fill') : $r('sys.symbol.hand_thumbsup'))
      .fontSize(this.iconSize)
      .maxFontScale(1)
      .fontColor([this.liked ? this.activeIconColor : this.inactiveIconColor])
      .symbolEffect(motionLikeBounceEffect(), this.likeEffectTrigger)
  }

  @Builder
  LikeLabel() {
    if (this.textLineHeight.length > 0) {
      Text(this.displayText())
        .fontSize(this.textSize)
        .lineHeight(this.textLineHeight)
        .fontFeature('"tnum" 1')
        .fontColor(this.liked ? this.activeTextColor : this.inactiveTextColor)
        .contentTransition(motionConfig.numericTransition(this.displayText()))
    } else {
      Text(this.displayText())
        .fontSize(this.textSize)
        .fontFeature('"tnum" 1')
        .fontColor(this.liked ? this.activeTextColor : this.inactiveTextColor)
        .contentTransition(motionConfig.numericTransition(this.displayText()))
    }
  }

  build() {
    if (this.vertical) {
      Column({ space: this.itemGap }) {
        this.LikeIcon()
        this.LikeLabel()
      }
      .width('100%')
      .constraintSize({ minWidth: this.minTapWidth, minHeight: this.minTapHeight })
      .padding(this.buttonPadding)
      .justifyContent(FlexAlign.Center)
      .clickEffect(motionConfig.clickEffect(ClickEffectLevel.MIDDLE))
      .accessibilityGroup(true)
      .accessibilityText(this.accessibilityLabel())
      .id(this.controlId)
      .onClick((): void => {
        this.handleTap();
      })
    } else {
      Row({ space: this.itemGap }) {
        this.LikeIcon()
        this.LikeLabel()
      }
      .constraintSize({ minWidth: this.minTapWidth, minHeight: this.minTapHeight })
      .padding(this.buttonPadding)
      .justifyContent(FlexAlign.Start)
      .clickEffect(motionConfig.clickEffect(ClickEffectLevel.MIDDLE))
      .accessibilityGroup(true)
      .accessibilityText(this.accessibilityLabel())
      .id(this.controlId)
      .onClick((): void => {
        this.handleTap();
      })
    }
  }
}
