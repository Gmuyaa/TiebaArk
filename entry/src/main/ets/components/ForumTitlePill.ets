/** 吧页顶栏中央的吧名胶囊：沿用 ArkUI 优先的官方沉浸材质通道，内部承载头像与两行吧信息。 */

import { MaterialTabs } from './MaterialTabs';
import { MaterialSlot } from '../common/material/MaterialConfig';
import { materialManager } from '../common/material/MaterialManager';
import { AppTheme } from '../theme/Theme';
import { ForumAvatarImage } from './ForumAvatarImage';

const PILL_AVATAR_SIZE: number = 32;
const PILL_MIN_WIDTH: number = 108;
const PILL_CONTENT_GAP: number = 8;

@ComponentV2
export struct ForumTitlePill {
  @Param forumName: string = '';
  @Param avatarUrl: string = '';
  @Param subtitle: string = '';
  @Param maxWidth: number = 220;
  @Param pillHeight: number = 40;
  @Param showAvatar: boolean = true;
  /** 仅在同页英雄区共享元素转场时传入，避免跨页导航（吧页→帖子页）误连同一 ID。 */
  @Param avatarTransitionId: string = '';
  /** 无头像地址时的文字兜底（如详情页占位传「吧」）；空串沿用吧名首字。 */
  @Param fallbackGlyph: string = '';
  /** 是否在名称末尾自动补「吧」字（私信页复用胶囊显示用户名时传 false）。 */
  @Param appendBarSuffix: boolean = true;
  @Param slot: MaterialSlot = MaterialSlot.BACK_BUTTON;
  @Event onTap: () => void = (): void => {};

  private displayName(): string {
    if (!this.appendBarSuffix) { return this.forumName; }
    return this.forumName.endsWith('吧') ? this.forumName : `${this.forumName}吧`;
  }

  private measureLineWidth(text: string, fontSize: number, fontWeight: FontWeight): number {
    if (text.length === 0) { return 0; }
    try {
      const ui = this.getUIContext();
      const px: number = ui.getMeasureUtils().measureText({
        textContent: text,
        fontSize: fontSize,
        fontWeight: fontWeight
      });
      return Math.ceil(ui.px2vp(px));
    } catch (_err) {
      return Math.ceil(text.length * fontSize);
    }
  }

  private resolvedWidth(): number {
    const cap: number = Math.max(0, this.maxWidth);
    if (cap <= 0) { return 0; }
    const titleW: number = this.measureLineWidth(this.displayName(), 14, FontWeight.Bold);
    const subW: number = this.measureLineWidth(this.subtitle, 11, FontWeight.Regular);
    const leftPad: number = this.showAvatar ? (this.pillHeight - PILL_AVATAR_SIZE) / 2 : this.pillHeight / 2;
    const rightPad: number = this.pillHeight / 2;
    const contentW: number = (this.showAvatar ? PILL_AVATAR_SIZE + PILL_CONTENT_GAP : 0) + Math.max(titleW, subW);
    const natural: number = leftPad + contentW + rightPad + 2;
    return Math.min(cap, Math.max(Math.min(cap, PILL_MIN_WIDTH), Math.ceil(natural)));
  }

  /** 头像与文字必须在材质 Button 内部，不能做外层覆盖，否则中心区域无法触发官方材质反馈。 */
  @Builder
  PillContent() {
    Row({ space: PILL_CONTENT_GAP }) {
      if (this.showAvatar) {
        Stack() {
          if (this.avatarTransitionId.length > 0) {
            ForumAvatarImage({
              url: this.avatarUrl,
              forumName: this.forumName,
              glyphText: this.fallbackGlyph,
              avatarSize: PILL_AVATAR_SIZE,
              radius: PILL_AVATAR_SIZE / 2
            })
              .geometryTransition(this.avatarTransitionId)
          } else {
            ForumAvatarImage({
              url: this.avatarUrl,
              forumName: this.forumName,
              glyphText: this.fallbackGlyph,
              avatarSize: PILL_AVATAR_SIZE,
              radius: PILL_AVATAR_SIZE / 2
            })
          }
        }
        .width(PILL_AVATAR_SIZE)
        .height(PILL_AVATAR_SIZE)
        .flexShrink(0)
      }

      Column({ space: 1 }) {
        Text(this.displayName())
          .fontSize(14)
          .maxFontScale(1.15)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppTheme.TEXT_MAIN)
          .textAlign(TextAlign.Start)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (this.subtitle.length > 0) {
          Text(this.subtitle)
            .fontSize(11)
            .maxFontScale(1.1)
            .fontWeight(FontWeight.Regular)
            .fontColor(AppTheme.TEXT_SUB)
            .textAlign(TextAlign.Start)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      .justifyContent(FlexAlign.Center)
    }
    .width('100%')
    .height('100%')
    .padding({
      left: this.showAvatar ? (this.pillHeight - PILL_AVATAR_SIZE) / 2 : this.pillHeight / 2,
      right: this.pillHeight / 2
    })
    .justifyContent(FlexAlign.Start)
    .alignItems(VerticalAlign.Center)
    .accessibilityGroup(true)
    .accessibilityText(this.subtitle.length > 0 ? `${this.displayName()}，${this.subtitle}` : this.displayName())
  }

  @Builder
  MaterialBody() {
    if (materialManager.useArkUI) {
      Button({ type: ButtonType.Capsule }) {
        this.PillContent()
      }
      .width(this.resolvedWidth())
      .height(this.pillHeight)
      .margin(0)
      .padding(0)
      .backgroundColor(Color.Transparent)
      .systemMaterial(materialManager.officialOf(this.slot, true))
      .accessibilityLevel('no')
      .onClick((): void => {})
    } else {
      Row() {
        this.PillContent()
      }
      .width('100%')
      .height('100%')
      .hitTestBehavior(HitTestMode.None)
    }
  }

  build() {
    Stack() {
      MaterialTabs({
        slot: this.slot,
        barHeight: this.pillHeight,
        barWidth: this.resolvedWidth(),
        applyShadow: true,
        componentMaterial: true,
        barContent: (): void => { this.MaterialBody(); }
      })
        .borderRadius(this.pillHeight / 2)
        .clip(false)
        .width(this.resolvedWidth())
        .height(this.pillHeight)
    }
    .width(this.resolvedWidth())
    .height(this.pillHeight)
    .borderRadius(this.pillHeight / 2)
    .clip(false)
    .parallelGesture(TapGesture().onAction((): void => { this.onTap(); }))
  }
}
