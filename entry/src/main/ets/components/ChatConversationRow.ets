/**
 * 会话列表一行：头像 + 昵称 + 最后一条摘要 + 时间。
 *
 * 只画拿得到的字段：没有最后一条就显示"还没有聊天记录"，不编造预览。
 */

import { AvatarComponent } from './AvatarComponent';
import { ChatGroup, ChatMessage, MSG_TYPE_TEXT } from '../model/Chat';
import { ContentKind, ContentPiece, portraitUrl } from '../model/ThreadDetail';
import { emojiSrc } from '../common/emoji/EmojiSrc';
import { formatChatListTime } from '../model/TimeFormatter';
import { AppTheme } from '../theme/Theme';

@ComponentV2
export struct ChatConversationRow {
  @Param group: ChatGroup = new ChatGroup();
  @Param muted: boolean = false;
  @Param isFirst: boolean = true;
  @Param isLast: boolean = true;
  @Event onTap: () => void = (): void => {};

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

  @Builder
  Avatar() {
    Stack() {
      AvatarComponent({
        url: this.group.peer.portrait.length > 0 ? portraitUrl(this.group.peer.portrait) : '',
        avatarSize: 44,
        fallbackName: this.group.title(),
        traceTag: 'chat-row'
      });
    }.width(44).height(44).borderRadius(22).clip(true).flexShrink(0).accessibilityLevel('no')
  }

  @Builder
  PreviewText() {
    Text() {
      if (this.lastFromSelf()) { Span('我：') }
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
    .fontSize(13)
    .fontColor(AppTheme.TEXT_SUB)
    .maxLines(1)
    .textOverflow({ overflow: TextOverflow.Ellipsis })
    .layoutWeight(1)
  }

  build() {
    Row({ space: 12 }) {
      this.Avatar()

      Column({ space: 4 }) {
        Row({ space: 8 }) {
          Text(this.group.title())
            .fontSize(15.5)
            .fontWeight(FontWeight.Bold)
            .fontColor(AppTheme.TEXT_MAIN)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
          if (this.group.pinned) {
            SymbolGlyph($r('sys.symbol.pin'))
              .fontSize(12)
              .fontColor([AppTheme.TEXT_MUTED])
          }
          if (this.timeText().length > 0) {
            Text(this.timeText())
              .fontSize(12)
              .fontColor(AppTheme.TEXT_MUTED)
              .maxLines(1)
              .flexShrink(0)
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        Row({ space: 8 }) {
          if (this.group.lastMessage === undefined) {
            Text('还没有聊天记录')
              .fontSize(13)
              .fontColor(AppTheme.TEXT_SUB)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
          } else {
            this.PreviewText()
          }
          if (this.muted) {
            SymbolGlyph($r('sys.symbol.bell_slash'))
              .fontSize(15)
              .fontColor([AppTheme.TEXT_MUTED])
              .flexShrink(0)
          } else if (this.group.unread > 0) {
            Text(this.unreadText())
              .fontSize(11)
              .fontWeight(FontWeight.Medium)
              .fontColor(AppTheme.NOTIFY_BADGE_TEXT)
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
    .padding({ left: 14, right: 14, top: 12, bottom: 12 })
    .backgroundColor(AppTheme.CARD)
    .borderRadius(16)
    .clip(true)
    .alignItems(VerticalAlign.Center)
    .accessibilityGroup(true)
    .accessibilityText(`${this.group.title()}，${this.preview()}`)
    .onClick((): void => { this.onTap(); })
  }
}
