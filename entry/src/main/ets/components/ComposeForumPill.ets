/** 发帖页顶栏中央选吧胶囊：沿用 ArkUI 优先的官方沉浸材质通道，未选吧时引导点击选吧，已选吧时展示头像与吧名。 */

import { MaterialTabs } from './MaterialTabs';
import { MaterialMotionLayer } from './MaterialMotionLayer';
import { MaterialSlot } from '../common/material/MaterialConfig';
import { materialManager } from '../common/material/MaterialManager';
import { motionConfig } from '../common/appearance/MotionPolicy';
import { AppTheme } from '../theme/Theme';
import { ForumAvatarImage } from './ForumAvatarImage';

const AVATAR_SIZE: number = 24;
const PILL_MIN_WIDTH: number = 112;
const CONTENT_GAP: number = 6;
const CHEVRON_SIZE: number = 12;

@ComponentV2
export struct ComposeForumPill {
  @Param forumName: string = '';
  @Param avatarUrl: string = '';
  @Param maxWidth: number = 220;
  @Param pillHeight: number = 40;
  @Param disabled: boolean = false;
  @Param slot: MaterialSlot = MaterialSlot.BACK_BUTTON;
  @Event onTap: () => void = (): void => {};
  @Local pressed: boolean = false;

  private hasForum(): boolean {
    return this.forumName.trim().length > 0;
  }

  private displayLabel(): string {
    const trimmed: string = this.forumName.trim();
    if (trimmed.length === 0) { return '选择要发布的吧'; }
    return trimmed.endsWith('吧') ? trimmed : `${trimmed}吧`;
  }

  private measureTextWidth(text: string, fontSize: number, fontWeight: FontWeight): number {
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
    const cap: number = Math.max(PILL_MIN_WIDTH, this.maxWidth);
    const has: boolean = this.hasForum();
    const labelW: number = this.measureTextWidth(this.displayLabel(), 14, has ? FontWeight.Bold : FontWeight.Medium);
    const leftPad: number = has ? 8 : 14;
    const rightPad: number = 12;
    const avatarPart: number = has ? (AVATAR_SIZE + CONTENT_GAP) : 0;
    const natural: number = leftPad + avatarPart + labelW + CONTENT_GAP + CHEVRON_SIZE + rightPad + 4;
    return Math.min(cap, Math.max(Math.min(cap, PILL_MIN_WIDTH), Math.ceil(natural)));
  }

  @Builder
  PillContent() {
    Row({ space: CONTENT_GAP }) {
      if (this.hasForum()) {
        ForumAvatarImage({
          url: this.avatarUrl,
          forumName: this.forumName,
          avatarSize: AVATAR_SIZE,
          radius: AVATAR_SIZE / 2
        })
          .flexShrink(0)
      }
      Text(this.displayLabel())
        .fontSize(14)
        .maxFontScale(1.15)
        .fontWeight(this.hasForum() ? FontWeight.Bold : FontWeight.Medium)
        .fontColor(this.hasForum() ? AppTheme.TEXT_MAIN : AppTheme.ACCENT_DARK)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
        .textAlign(this.hasForum() ? TextAlign.Start : TextAlign.Center)
      SymbolGlyph($r('sys.symbol.chevron_down'))
        .fontSize(CHEVRON_SIZE)
        .maxFontScale(1)
        .fontColor([this.hasForum() ? AppTheme.TEXT_SUB : AppTheme.ACCENT_DARK])
        .flexShrink(0)
        .accessibilityLevel('no')
    }
    .width('100%')
    .height('100%')
    .padding({ left: this.hasForum() ? 8 : 14, right: 12 })
    .alignItems(VerticalAlign.Center)
    .opacity(this.disabled ? 0.55 : 1)
    .accessibilityGroup(true)
    .accessibilityText(this.hasForum() ? `发布到${this.displayLabel()}，点击切换` : '选择要发布的吧')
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
      if (!materialManager.useArkUI) {
        MaterialMotionLayer({ radius: this.pillHeight / 2, pressed: this.pressed })
          .width(this.resolvedWidth())
          .height(this.pillHeight)
      }
    }
    .id('compose-forum-pill')
    .width(this.resolvedWidth())
    .height(this.pillHeight)
    .borderRadius(this.pillHeight / 2)
    .clip(false)
    .clickEffect(!this.disabled ? motionConfig.clickEffect(ClickEffectLevel.MIDDLE) : null)
    .onTouch((event: TouchEvent): void => {
      if (event.type === TouchType.Down && !this.disabled) { this.pressed = true; }
      if (event.type === TouchType.Up || event.type === TouchType.Cancel) { this.pressed = false; }
    })
    .parallelGesture(TapGesture().onAction((): void => {
      if (!this.disabled) { this.onTap(); }
    }))
  }
}
