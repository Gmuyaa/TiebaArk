/**
 * 一条私信气泡：自己靠右、对方靠左，带头像；发送失败可点重试。
 *
 * 颜色全部走 `AppTheme`（自己 = 强调色 + ON_ACCENT，对方 = 卡片色 + 主文字），
 * 不新增自绘材质或按压效果。
 *
 * 正文走富文本：`#(酸爽)` 这类官方表情写法渲染成表情图（复用帖子正文那套解析），
 * 已读回执（type=22）与系统消息（type=10）不再画成气泡，改成居中小字。
 */

import { AvatarComponent } from './AvatarComponent';
import { ImageTransitionGallery, ImageTransitionSource, ImageTransitionTarget } from './ImageTransition';
import { ChatImageContent, ChatMessage, MSG_TYPE_IMAGE, MSG_TYPE_READED } from '../model/Chat';
import { ContentKind, ContentPiece, portraitUrl } from '../model/ThreadDetail';
import { emojiSrc } from '../common/emoji/EmojiSrc';
import { formatChatDividerTime } from '../model/TimeFormatter';
import { AppTheme } from '../theme/Theme';
import { pxSourceSize } from '../utils/ImageDecodeSize';

/** 系统消息（非聊天内容）的类型：10 = 会话状态，22 = 已读回执。 */
const MSG_TYPE_SYSTEM: number = 10;

@ComponentV2
export struct ChatBubble {
  @Param message: ChatMessage = new ChatMessage();
  /** 与上一条间隔超过阈值时在气泡上方显示时间条。 */
  @Param showTime: boolean = false;
  /** 自己发出的消息是否已被对方已读。 */
  @Param isRead: boolean = false;
  @Param selfPortrait: string = '';
  @Param gallery: ImageTransitionGallery | undefined = undefined;
  @Param galleryIndex: number = -1;
  @Event onRetry: (message: ChatMessage) => void = (): void => {};
  @Event onOpenImage: (message: ChatMessage) => void = (): void => {};
  @Local private sharedTransitionEnabled: boolean = true;
  private imageTransition: ImageTransitionSource = new ImageTransitionSource((enabled: boolean): void => {
    this.sharedTransitionEnabled = enabled;
  });
  private unregisterGallery: () => void = (): void => {};

  aboutToAppear(): void {
    this.syncGalleryRegistration();
  }

  aboutToDisappear(): void {
    this.unregisterGallery();
    this.unregisterGallery = (): void => {};
    this.imageTransition.invalidate();
  }

  @Monitor('message', 'gallery', 'galleryIndex')
  onGalleryInputChanged(): void {
    this.syncGalleryRegistration();
  }

  private imageOriginUrl(img: ChatImageContent): string {
    return img.bigSrc.length > 0 ? img.bigSrc : img.src;
  }

  private syncGalleryRegistration(): void {
    this.unregisterGallery();
    this.unregisterGallery = (): void => {};
    if (this.gallery === undefined || this.galleryIndex < 0 || this.message.msgType !== MSG_TYPE_IMAGE) {
      return;
    }
    const img: ChatImageContent | undefined = this.message.imageContent();
    if (img === undefined || img.src.length === 0) { return; }
    const origin: string = this.imageOriginUrl(img);
    if (origin.length === 0) { return; }
    const expectedKey: string = this.message.key();
    const expectedIndex: number = this.galleryIndex;
    this.unregisterGallery = this.gallery.register(expectedIndex, origin, (): ImageTransitionTarget | undefined => {
      if (this.message.key() !== expectedKey || this.galleryIndex !== expectedIndex ||
        !this.imageTransition.canOpenShared()) {
        return undefined;
      }
      const currentImg: ChatImageContent | undefined = this.message.imageContent();
      if (currentImg === undefined || currentImg.src.length === 0) { return undefined; }
      const currentOrigin: string = this.imageOriginUrl(currentImg);
      if (currentOrigin !== origin) { return undefined; }
      return new ImageTransitionTarget(this.imageTransition, currentImg.src, currentOrigin, 0);
    });
  }

  private avatarUrl(): string {
    const raw: string = this.message.fromSelf ? this.selfPortrait : this.message.peer.portrait;
    return raw.length > 0 ? portraitUrl(raw) : '';
  }

  private bubbleColor(): ResourceColor {
    return this.message.fromSelf ? AppTheme.ACCENT : AppTheme.CARD;
  }

  private textColor(): ResourceColor {
    return this.message.fromSelf ? AppTheme.ON_ACCENT : AppTheme.TEXT_MAIN;
  }

  /** 已读回执与系统消息：不占气泡，居中一行小字。 */
  private isSystemNotice(): boolean {
    return this.message.msgType === MSG_TYPE_READED || this.message.msgType === MSG_TYPE_SYSTEM;
  }

  private noticeText(): string {
    if (this.message.msgType === MSG_TYPE_READED) {
      return this.message.fromSelf ? '对方已读' : '已读';
    }
    return '系统消息';
  }

  /** 正文分片：官方表情 `#(xxx)` 会拆成 EMOJI 片段，其余保持文本。 */
  @Computed
  get parsedPieces(): ContentPiece[] {
    return ContentPiece.splitTextAndEmoji(this.message.text());
  }

  private imageWidth(img: ChatImageContent): number {
    if (img.width > 0 && img.height > 0) {
      const ratio: number = img.width / img.height;
      if (ratio >= 1) { return 204; }
      return Math.max(112, Math.min(204, Math.round(204 * ratio)));
    }
    return 168;
  }

  private imageHeight(img: ChatImageContent): number {
    const w: number = this.imageWidth(img);
    if (img.width > 0 && img.height > 0) {
      return Math.max(84, Math.min(240, Math.round(w * (img.height / img.width))));
    }
    return 168;
  }

  @Builder
  BubbleImage(img: ChatImageContent) {
    Image(img.src)
      .width(this.imageWidth(img))
      .height(this.imageHeight(img))
      .objectFit(ImageFit.Cover)
      .sourceSize(pxSourceSize(this.imageWidth(img), this.imageHeight(img)))
      .autoResize(true)
      .borderRadius(12)
      .backgroundColor(AppTheme.SURFACE_MUTED)
      .geometryTransition(this.sharedTransitionEnabled && img.src.length > 0
        ? this.imageTransition.id(img.src, 0) : '')
      .renderFit(RenderFit.RESIZE_FILL)
      .onClick((): void => {
        const origin: string = this.imageOriginUrl(img);
        this.imageTransition.open(
          this.getUIContext(),
          img.src,
          origin,
          (): void => { this.onOpenImage(this.message); },
          0,
          img.src.length > 0,
          undefined,
          undefined,
          undefined,
          this.gallery,
          this.galleryIndex
        );
      })
  }

  @Builder
  Avatar() {
    Stack() {
      AvatarComponent({
        url: this.avatarUrl(),
        avatarSize: 36,
        fallbackName: this.message.fromSelf ? '我' : this.message.peer.displayName()
      });
    }.width(36).height(36).borderRadius(18).clip(true).flexShrink(0).accessibilityLevel('no')
  }

  /** 气泡正文：文本 + 行内表情图。 */
  @Builder
  BubbleText() {
    Text() {
      ForEach(this.parsedPieces, (piece: ContentPiece, index: number) => {
        if (piece.kind === ContentKind.EMOJI && piece.emojiUrl.length > 0) {
          ImageSpan(emojiSrc(piece.emojiUrl))
            .width(18)
            .height(18)
            .verticalAlign(ImageSpanAlignment.CENTER)
        } else {
          Span(piece.text)
        }
      }, (piece: ContentPiece, index: number) => `${index}:${piece.kind}:${piece.text}`)
    }
    .fontSize(15)
    .lineHeight(21)
    .fontColor(this.textColor())
    .constraintSize({ maxWidth: '100%' })
    .padding({ left: 12, right: 12, top: 9, bottom: 9 })
    .borderRadius(16)
    .backgroundColor(this.bubbleColor())
    .copyOption(CopyOptions.LocalDevice)
    .textAlign(TextAlign.Start)
  }

  build() {
    Column({ space: 6 }) {
      if (this.showTime) {
        Row() {
          Text(formatChatDividerTime(this.message.createTimeMs, Date.now()))
            .fontSize(11)
            .fontColor(AppTheme.TEXT_SUB)
            .padding({ left: 10, right: 10, top: 3, bottom: 3 })
            .borderRadius(999)
            .backgroundColor(AppTheme.SURFACE_MUTED)
        }
        .width('100%')
        .justifyContent(FlexAlign.Center)
        .padding({ top: 4, bottom: 4 })
      }
      if (this.isSystemNotice()) {
        Text(this.noticeText())
          .fontSize(11)
          .fontColor(AppTheme.TEXT_SUB)
          .width('100%')
          .textAlign(TextAlign.Center)
      } else {
        Row({ space: 8 }) {
          if (!this.message.fromSelf) { this.Avatar() } else { Blank() }
          Column({ space: 4 }) {
            if (this.message.msgType === MSG_TYPE_IMAGE && this.message.imageContent() !== undefined) {
              this.BubbleImage(this.message.imageContent() as ChatImageContent)
            } else {
              this.BubbleText()
            }
            if (this.message.fromSelf) {
              if (this.message.sendState === 'sending' || this.message.sendState === 'failed') {
                Row({ space: 6 }) {
                  if (this.message.sendState === 'sending') {
                    LoadingProgress().width(12).height(12).color(AppTheme.TEXT_SUB)
                    Text('发送中').fontSize(11).fontColor(AppTheme.TEXT_SUB)
                  } else {
                    Text('发送失败，点击重试')
                      .fontSize(11)
                      .fontColor(AppTheme.DANGER_TEXT)
                      .onClick((): void => { this.onRetry(this.message); })
                  }
                }
              } else {
                Text(this.isRead ? '✓✓已读' : '✓送达')
                  .fontSize(10.5)
                  .fontColor(AppTheme.TEXT_SUB)
                  .padding({ left: 7, right: 7, top: 2, bottom: 2 })
                  .borderRadius(999)
                  .backgroundColor(AppTheme.SURFACE_MUTED)
              }
            }
          }
          .alignItems(this.message.fromSelf ? HorizontalAlign.End : HorizontalAlign.Start)
          .layoutWeight(1)
          if (this.message.fromSelf) { this.Avatar() } else { Blank() }
        }
        .width('100%')
        .alignItems(VerticalAlign.Top)
      }
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 4, bottom: 4 })
    .accessibilityGroup(true)
    .accessibilityText(`${this.message.fromSelf ? '我' : this.message.peer.displayName()}：${this.message.text()}`)
  }
}
