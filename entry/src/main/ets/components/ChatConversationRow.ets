/**
 * 会话列表一行：头像 + 昵称 + 最后一条摘要 + 时间。
 *
 * 通过 isFirst / isLast 拼合为鸿蒙 20vp 圆角分组大卡，同时保留每个 ListItem 独立的左滑操作能力。
 * 只画拿得到的字段：没有最后一条就显示"还没有聊天记录"，不编造预览。
 */

import { AvatarComponent } from './AvatarComponent';
import { ChatGroup, ChatMessage, MSG_TYPE_TEXT } from '../model/Chat';
import { ContentKind, ContentPiece, portraitUrl } from '../model/ThreadDetail';
import { emojiSrc } from '../common/emoji/EmojiSrc';
import { formatChatListTime } from '../model/TimeFormatter';
import { AppTheme } from '../theme/Theme';
import { SettingsLayout } from '../common/appearance/SettingsLayout';
import { motionConfig } from '../common/appearance/MotionPolicy';
import { visualThemeStore } from '../common/appearance/VisualThemeStore';

const AVATAR_SIZE: number = 46;
const ROW_HORIZONTAL_PAD: number = 16;
const AVATAR_TEXT_GAP: number = 12;
const DIVIDER_INSET_LEFT: number = ROW_HORIZONTAL_PAD + AVATAR_SIZE + AVATAR_TEXT_GAP;

@ComponentV2
export struct ChatConversationRow {
  @Param group: ChatGroup = new ChatGroup();
  @Param muted: boolean = false;
  @Param isFirst: boolean = true;
  @Param isLast: boolean = true;
  @Event onTap: () => void = (): void => {};
  @Local private pressed: boolean = false;

  private preview(): string {
    const last: ChatMessage | undefined = this.group.lastMessage;
    if (last === undefined) { return '还没有聊天记录'; }
    const text: string = last.text();
    return last.fromSelf ? `我：${text}` : text;
  }

  /** 预览分片：文本消息里的 `#(xxx)` 也要显示成表情图。 */
  private previewPieces(): ContentPiece[] {
    const last: ChatMessage | undefined = this.group.lastMessage;
    if (last === undefined) { return []; }
    if (last.msgType !== MSG_TYPE_TEXT) {
      return ContentPiece.splitTextAndEmoji(last.text());
    }
    return ContentPiece.splitTextAndEmoji(last.content);
  }

  private lastFromSelf(): boolean {
    const last: ChatMessage | undefined = this.group.lastMessage;
    return last !== undefined && last.fromSelf;
  }

  private timeText(): string {
    // 用 timeKey 而不是 sortKey：sortKey 含置顶偏移，直接格式化会显示成几万年后的日期
    const ms: number = this.group.timeKey();
    return formatChatListTime(ms, Date.now());
  }

  /** 未读数角标文案：超过 99 折成 99+。 */
  private unreadText(): string {
    return this.group.unread > 99 ? '99+' : String(this.group.unread);
  }

  private hasActiveUnread(): boolean {
    return !this.muted && this.group.unread > 0;
  }

  private cardRadius(): BorderRadiuses {
    const r: number = SettingsLayout.CARD_RADIUS;
    return {
      topLeft: this.isFirst ? r : 0,
      topRight: this.isFirst ? r : 0,
      bottomLeft: this.isLast ? r : 0,
      bottomRight: this.isLast ? r : 0
    };
  }

  private pinIconColor(): ResourceColor {
    return visualThemeStore.isPaper ? AppTheme.GOLD : AppTheme.TEXT_MUTED;
  }

  private previewColor(): ResourceColor {
    return this.hasActiveUnread() ? AppTheme.TEXT_MAIN : AppTheme.TEXT_SUB;
  }

  @Builder
  Avatar() {
    Stack({ alignContent: Alignment.TopEnd }) {
      AvatarComponent({
        url: this.group.peer.portrait.length > 0 ? portraitUrl(this.group.peer.portrait) : '',
        avatarSize: AVATAR_SIZE,
        fallbackName: this.group.title(),
        traceTag: 'chat-row'
      })

      if (this.muted && this.group.unread > 0) {
        Circle()
          .width(10)
          .height(10)
          .fill(AppTheme.NOTIFY_BADGE_BACKGROUND)
          .stroke(this.pressed ? AppTheme.SURFACE_MUTED : AppTheme.CARD)
          .strokeWidth(1.5)
          .offset({ x: 1, y: -1 })
      }
    }
    .width(AVATAR_SIZE)
    .height(AVATAR_SIZE)
    .clip(false)
    .flexShrink(0)
    .accessibilityLevel('no')
  }

  @Builder
  PreviewText() {
    Text() {
      if (this.lastFromSelf()) {
        Span('我：')
          .fontWeight(FontWeight.Regular)
          .fontColor(AppTheme.TEXT_MUTED)
      }
      ForEach(this.previewPieces(), (piece: ContentPiece, index: number) => {
        if (piece.kind === ContentKind.EMOJI && piece.emojiUrl.length > 0) {
          ImageSpan(emojiSrc(piece.emojiUrl))
            .width(14)
            .height(14)
            .verticalAlign(ImageSpanAlignment.CENTER)
        } else {
          Span(piece.text)
        }
      }, (piece: ContentPiece, index: number) => `${index}:${piece.kind}:${piece.text}`)
    }
    .fontSize(13.5)
    .fontWeight(this.hasActiveUnread() ? FontWeight.Medium : FontWeight.Regular)
    .fontColor(this.previewColor())
    .maxLines(1)
    .textOverflow({ overflow: TextOverflow.Ellipsis })
    .layoutWeight(1)
  }

  build() {
    Column() {
      Row({ space: AVATAR_TEXT_GAP }) {
        this.Avatar()

        Column({ space: 5 }) {
          Row({ space: 6 }) {
            Text(this.group.title())
              .fontSize(15.5)
              .fontWeight(this.hasActiveUnread() ? FontWeight.Bold : FontWeight.Medium)
              .fontColor(AppTheme.TEXT_MAIN)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)

            if (this.group.pinned) {
              Stack({ alignContent: Alignment.Center }) {
                SymbolGlyph($r('sys.symbol.pin'))
                  .fontSize(11)
                  .maxFontScale(1)
                  .fontColor([this.pinIconColor()])
              }
              .width(18)
              .height(18)
              .borderRadius(9)
              .backgroundColor(AppTheme.SURFACE_MUTED)
              .flexShrink(0)
            }

            if (this.timeText().length > 0) {
              Text(this.timeText())
                .fontSize(12)
                .fontColor(AppTheme.TEXT_MUTED)
                .fontFeature('"tnum" 1')
                .maxLines(1)
                .flexShrink(0)
            }
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)

          Row({ space: 8 }) {
            if (this.group.lastMessage === undefined) {
              Text('还没有聊天记录')
                .fontSize(13.5)
                .fontColor(AppTheme.TEXT_MUTED)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1)
            } else {
              this.PreviewText()
            }

            if (this.muted) {
              SymbolGlyph($r('sys.symbol.bell_slash'))
                .fontSize(14)
                .maxFontScale(1)
                .fontColor([AppTheme.TEXT_MUTED])
                .flexShrink(0)
            } else if (this.group.unread > 0) {
              Text(this.unreadText())
                .fontSize(11)
                .maxFontScale(1)
                .fontWeight(FontWeight.Medium)
                .fontColor(AppTheme.NOTIFY_BADGE_TEXT)
                .fontFeature('"tnum" 1')
                .backgroundColor(AppTheme.NOTIFY_BADGE_BACKGROUND)
                .borderRadius(9)
                .padding({ left: 5, right: 5 })
                .height(18)
                .constraintSize({ minWidth: 18 })
                .textAlign(TextAlign.Center)
                .flexShrink(0)
            }
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
      }
      .width('100%')
      .padding({ left: ROW_HORIZONTAL_PAD, right: ROW_HORIZONTAL_PAD, top: 13, bottom: 13 })
      .alignItems(VerticalAlign.Center)

      if (!this.isLast) {
        Divider()
          .color(AppTheme.DIVIDER)
          .strokeWidth(0.5)
          .margin({ left: DIVIDER_INSET_LEFT, right: ROW_HORIZONTAL_PAD })
      }
    }
    .width('100%')
    .borderRadius(this.cardRadius())
    .clip(true)
    .backgroundColor(this.pressed ? AppTheme.SURFACE_MUTED : AppTheme.CARD)
    .clickEffect(motionConfig.clickEffect(ClickEffectLevel.LIGHT))
    .onTouch((event: TouchEvent): void => {
      if (event.type === TouchType.Down) {
        this.pressed = true;
      } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
        this.pressed = false;
      }
    })
    .accessibilityGroup(true)
    .accessibilityText(`${this.group.title()}，${this.preview()}` +
      (this.group.unread > 0 ? `，${this.group.unread} 条未读` : ''))
    .onClick((): void => { this.onTap(); })
  }
}
