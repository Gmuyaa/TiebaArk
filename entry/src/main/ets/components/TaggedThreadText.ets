import { ContentKind, ContentPiece } from '../model/ThreadDetail';
import { AppTheme } from '../theme/Theme';
import { emojiSrc } from '../common/emoji/EmojiSrc';
import { fontScaleStore } from '../common/appearance/FontSizeScaleStore';
import {
  clampedFontScale, FONT_SCALE_MAX_TITLE, fontSizeScaleOf
} from '../common/appearance/FontSizeScale';
import { ThreadCardLayout } from '../common/appearance/ThreadCardLayout';
import { HelpTag } from './HelpTag';

function mayContainInlineEmoji(text: string): boolean {
  return text.includes('image_emoticon') || text.includes('shoubai_emoji_face_') || text.includes('#(');
}

/** 标签只占首行开头，不增加行高；后续行回到段落左边缘。 */
@ComponentV2
export struct TaggedThreadText {
  @Param text: string = '';
  @Param labels: string[] = [];
  /** 吧内帖子所属的独立分区前缀（如「闲聊&求助」）；仅吧内卡片传入，展示为「分区 | 标题」。 */
  @Param prefix: string = '';
  @Param textSize: number = ThreadCardLayout.TITLE_SIZE;
  @Param lineSize: number = ThreadCardLayout.TITLE_LINE;
  @Param weight: number | FontWeight = 600;
  @Param textColor: ResourceColor | undefined = undefined;
  @Param lines: number = 2;
  @Param fillPinned: boolean = true;
  /** 0 表示不封顶（供正文/回答使用）；默认按内容标题上限封顶。 */
  @Param maxScale: number = FONT_SCALE_MAX_TITLE;

  private fontRatio(): number {
    const raw: number = fontSizeScaleOf(fontScaleStore.pref, fontScaleStore.systemScale, fontScaleStore.customSize);
    return clampedFontScale(raw, this.maxScale);
  }

  private tagHeight(): number { return Math.min(12, this.textSize * 0.8); }

  private firstIndent(): number {
    if (this.labels.length === 0) { return 0; }
    let width: number = 0;
    // 含文字、左右内距、边框与像素取整余量，避免标签自身折行。
    for (const label of this.labels) { width += label.length * 9 + 8 + 4; }
    return width * this.fontRatio();
  }

  @Computed
  get hasRichTitle(): boolean {
    return this.prefix.length > 0 || mayContainInlineEmoji(this.text);
  }

  @Computed
  get parsedPieces(): ContentPiece[] {
    if (!this.hasRichTitle) {
      return [];
    }
    return ContentPiece.listFromRaw([{ type: 0, text: this.text.length > 0 ? this.text : '\u200b' }]);
  }

  build() {
    if (this.labels.length === 0 && !this.hasRichTitle) {
      Text(this.text.length > 0 ? this.text : '\u200b')
        .fontSize(this.textSize)
        .maxFontScale(this.maxScale > 0 ? this.maxScale : 3.2)
        .fontWeight(this.weight)
        .fontColor(this.textColor ?? AppTheme.TEXT_MAIN)
        .lineHeight(`${this.lineSize}fp`)
        .maxLines(this.lines)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
        .accessibilityText(this.text.trim())
    } else {
      Stack({ alignContent: Alignment.TopStart }) {
        if (!this.hasRichTitle) {
          Text(this.text.length > 0 ? this.text : '\u200b')
            .fontSize(this.textSize)
            .maxFontScale(this.maxScale > 0 ? this.maxScale : 3.2)
            .fontWeight(this.weight)
            .fontColor(this.textColor ?? AppTheme.TEXT_MAIN)
            .lineHeight(`${this.lineSize}fp`)
            .textIndent(`${this.firstIndent()}vp`)
            .maxLines(this.lines)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
            .accessibilityText(`${this.labels.join(' ')} ${this.text}`.trim())
        } else {
          Text() {
            if (this.prefix.length > 0) {
              Span(this.prefix).fontColor(this.textColor ?? AppTheme.TEXT_MAIN)
              Span('  |  ').fontColor(AppTheme.TEXT_MUTED).fontWeight(FontWeight.Normal)
            }
            ForEach(this.parsedPieces,
              (piece: ContentPiece, index: number) => {
                if (piece.kind === ContentKind.EMOJI && piece.emojiUrl.length > 0) {
                  ImageSpan(emojiSrc(piece.emojiUrl)).width(this.textSize).height(this.textSize)
                    .verticalAlign(ImageSpanAlignment.CENTER).objectFit(ImageFit.Contain)
                } else { Span(piece.text) }
              }, (piece: ContentPiece, index: number) => `${index}:${piece.text}:${piece.emojiUrl}`)
          }.fontSize(this.textSize)
            .maxFontScale(this.maxScale > 0 ? this.maxScale : 3.2)
            .fontWeight(this.weight)
            .fontColor(this.textColor ?? AppTheme.TEXT_MAIN).lineHeight(`${this.lineSize}fp`)
            .textIndent(`${this.firstIndent()}vp`)
            .maxLines(this.lines).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
            .accessibilityText(`${this.labels.join(' ')} ${this.prefix} ${this.text}`.trim())
        }
        if (this.labels.length > 0) {
          Row({ space: 4 * this.fontRatio() }) {
            ForEach(this.labels, (label: string) => {
              HelpTag({ label, filled: label === '置顶' && this.fillPinned, answerStyle: label === '精华',
                emphasized: label === '高赞回答', fontRatio: this.fontRatio(), tagHeight: this.tagHeight() })
            }, (label: string) => label)
          }.height(this.lineSize * this.fontRatio()).alignItems(VerticalAlign.Center)
            // 汉字墨迹中心略低于行盒中心，按字号同比修正，不按整段高度居中。
            .translate({ y: this.textSize * 0.1 * this.fontRatio() })
            .hitTestBehavior(HitTestMode.None).accessibilityLevel('no')
        }
      }.width('100%')
    }
  }
}
