/**
 * 评论正文渲染组件：取代外部 `@BuilderParam` 闭包，使 `ReplyItem` 可安全启用 `@ReusableV2`。
 * 纯文本评论直接走单节点原生 `Text`，绕过图库作用域、分块与内联 `ForEach`。
 */

import { openContentPiece } from '../navigation/ContentNavigation';
import {
  ContentBlock, ContentImage, ContentKind, ContentPiece,
  collectPreviewImageUrls, groupContentBlocks
} from '../model/ThreadDetail';
import { bodyTransitionKey } from '../model/ImageLoadPolicy';
import { readingViewerIndex } from '../model/PostImageLayout';
import {
  modernFeedColumns, modernFeedGapForColumns, modernFeedPreviewIndices
} from '../model/FeedImageLayout';
import { CARD_IMAGE_GAP, FULL_BLEED_IMAGE_GAP } from '../model/HomeFeedPresentation';
import { COMMENT_BODY_SIZE, COMMENT_BODY_LINE_HEIGHT } from '../common/appearance/PostTypography';
import { themeModeStore } from '../common/appearance/ThemeModeStore';
import { visualThemeStore } from '../common/appearance/VisualThemeStore';
import { DetailTheme } from '../theme/Theme';
import {
  COLLAPSE_FADE_HEIGHT_VP, COMMENT_COLLAPSE_MAX_HEIGHT_VP, COMMENT_COLLAPSE_MAX_LINES,
  CollapseSurface, collapseFadeColors, isInlineTextOnlyPieces
} from '../model/LongTextCollapse';
import { ImageTransitionGallery } from './ImageTransition';
import { ImageTransitionGalleryScope } from './ImageTransitionGalleryScope';
import { PostContentInline } from './PostContentInline';
import { PostImageFlow } from './PostImageFlow';
import { ModernThreadPreviewImage } from './ThreadPreviewImages';
import { VoicePlayer } from './VoicePlayer';

const BODY_EMOJI_SIZE: number = 21;

@ComponentV2
export struct ReplyRichBody {
  @Require @Param pieces: ContentPiece[];
  @Param imageWidth: number = 0;
  @Param screenDensity: number = 3;
  @Param cardStyle: boolean = false;
  @Param collapsed: boolean = false;
  @Param collapseSurface: CollapseSurface = CollapseSurface.DETAIL;
  @Event onOpenGalleryImage: (imageUrls: string[], index: number, pieces: ContentPiece[]) => void =
    (_urls: string[], _index: number, _pieces: ContentPiece[]): void => {};

  @Computed
  get plainText(): string | undefined {
    const list: ContentPiece[] = this.pieces;
    if (list.length === 0) {
      return '';
    }
    if (list.length === 1 && list[0].kind === ContentKind.TEXT) {
      return list[0].text;
    }
    let out: string = '';
    for (let i: number = 0; i < list.length; i++) {
      if (list[i].kind !== ContentKind.TEXT) {
        return undefined;
      }
      out += list[i].text;
    }
    return out;
  }

  private preferredGridGap(): number {
    return this.cardStyle ? CARD_IMAGE_GAP : FULL_BLEED_IMAGE_GAP;
  }

  private gridColumns(total: number): number {
    return modernFeedColumns(modernFeedPreviewIndices(total).length);
  }

  private gridGap(total: number): number {
    return modernFeedGapForColumns(this.imageWidth, this.gridColumns(total), this.preferredGridGap());
  }

  private gridImageSource(block: ContentBlock, index: number): string {
    if (index < 0 || index >= block.images.length) {
      return '';
    }
    const image: ContentImage = block.images[index];
    return image.imageUrl.length > 0 ? image.imageUrl : image.originImageUrl;
  }

  private gridImageOrigin(block: ContentBlock, index: number): string {
    if (index < 0 || index >= block.images.length) {
      return '';
    }
    return bodyTransitionKey(block.images[index]);
  }

  private gridViewerIndex(block: ContentBlock, index: number): number {
    return readingViewerIndex(this.pieces, block.imageStartIndex + index);
  }

  private blockViewerIndices(block: ContentBlock): number[] {
    const indices: number[] = [];
    for (let i: number = 0; i < block.images.length; i++) {
      indices.push(readingViewerIndex(this.pieces, block.imageStartIndex + i));
    }
    return indices;
  }

  private contentBlockKey(block: ContentBlock, index: number): string {
    if (block.isVoice && block.voice !== undefined) {
      return `v:${index}:${block.voice.id}:${block.voice.durationMs}`;
    }
    if (block.isImage) {
      const urls: string[] = [];
      for (let i: number = 0; i < block.images.length; i++) {
        urls.push(block.images[i].imageUrl);
      }
      return `i:${index}:${block.imageStartIndex}:${urls.join('|')}`;
    }
    const parts: string[] = [];
    for (let i: number = 0; i < block.pieces.length; i++) {
      const p: ContentPiece = block.pieces[i];
      parts.push(`${p.kind}:${p.text}:${p.emojiUrl}:${p.link}`);
    }
    return `t:${index}:${parts.join('|')}`;
  }

  @Builder
  RichBlocks(gallery: ImageTransitionGallery) {
    ForEach(groupContentBlocks(this.pieces), (block: ContentBlock, index: number) => {
      if (block.isVoice && block.voice !== undefined) {
        VoicePlayer({ voice: block.voice })
      } else if (block.isImage) {
        if (block.images.length >= 2) {
          Row({ space: this.gridGap(block.images.length) }) {
            ForEach(modernFeedPreviewIndices(block.images.length), (i: number) => {
              ModernThreadPreviewImage({
                url: this.gridImageSource(block, i),
                origin: this.gridImageOrigin(block, i),
                bodyImage: block.images[i],
                index: this.gridViewerIndex(block, i),
                total: block.images.length,
                contentWidth: this.imageWidth,
                density: this.screenDensity,
                imageGap: this.preferredGridGap(),
                transitionGallery: gallery,
                onOpen: (): void => {
                  const viewer: number = this.gridViewerIndex(block, i);
                  if (viewer >= 0) {
                    this.onOpenGalleryImage(collectPreviewImageUrls(this.pieces), viewer, this.pieces);
                  }
                }
              })
            }, (i: number) => `${i}:${this.gridImageSource(block, i)}`)
          }
          .width('100%')
          .alignItems(VerticalAlign.Top)
        } else {
          PostImageFlow({
            images: block.images,
            startIndex: block.imageStartIndex,
            viewerIndices: this.blockViewerIndices(block),
            transitionGallery: gallery,
            commentPreview: true,
            contentWidthHint: this.imageWidth,
            onOpenImage: (globalIndex: number): void => {
              const viewer: number = readingViewerIndex(this.pieces, globalIndex);
              if (viewer >= 0) {
                this.onOpenGalleryImage(collectPreviewImageUrls(this.pieces), viewer, this.pieces);
              }
            }
          })
        }
      } else {
        Text() {
          PostContentInline({
            pieces: block.pieces,
            emojiSize: BODY_EMOJI_SIZE,
            textColor: DetailTheme.COMMENT_BODY,
            accentColor: DetailTheme.ACCENT_DARK,
            onActivate: (piece: ContentPiece): void => { openContentPiece(piece, this.getUIContext()); }
          })
        }
        .fontSize(COMMENT_BODY_SIZE)
        .fontColor(DetailTheme.COMMENT_BODY)
        .lineHeight(`${COMMENT_BODY_LINE_HEIGHT}fp`)
        .width('100%')
      }
    }, (block: ContentBlock, index: number) => this.contentBlockKey(block, index))
  }

  build() {
    if (this.plainText !== undefined) {
      if (this.plainText.length > 0) {
        Text(this.plainText)
          .fontSize(COMMENT_BODY_SIZE)
          .fontColor(DetailTheme.COMMENT_BODY)
          .lineHeight(`${COMMENT_BODY_LINE_HEIGHT}fp`)
          .maxLines(this.collapsed ? COMMENT_COLLAPSE_MAX_LINES : undefined)
          .textOverflow({ overflow: this.collapsed ? TextOverflow.Ellipsis : TextOverflow.None })
          .width('100%')
      }
    } else if (this.collapsed && isInlineTextOnlyPieces(this.pieces)) {
      Text() {
        PostContentInline({
          pieces: this.pieces,
          emojiSize: BODY_EMOJI_SIZE,
          textColor: DetailTheme.COMMENT_BODY,
          accentColor: DetailTheme.ACCENT_DARK,
          onActivate: (piece: ContentPiece): void => { openContentPiece(piece, this.getUIContext()); }
        })
      }
      .fontSize(COMMENT_BODY_SIZE)
      .fontColor(DetailTheme.COMMENT_BODY)
      .lineHeight(`${COMMENT_BODY_LINE_HEIGHT}fp`)
      .maxLines(COMMENT_COLLAPSE_MAX_LINES)
      .textOverflow({ overflow: TextOverflow.Ellipsis })
      .width('100%')
    } else if (this.collapsed) {
      Stack({ alignContent: Alignment.Bottom }) {
        Column() {
          ImageTransitionGalleryScope({
            blockGap: 9,
            content: (gallery: ImageTransitionGallery): void => {
              this.RichBlocks(gallery);
            }
          })
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .constraintSize({ maxHeight: COMMENT_COLLAPSE_MAX_HEIGHT_VP })
        .clip(true)

        Column()
          .width('100%')
          .height(COLLAPSE_FADE_HEIGHT_VP)
          .linearGradient({
            direction: GradientDirection.Bottom,
            colors: collapseFadeColors(themeModeStore.isDark, visualThemeStore.isPaper, this.collapseSurface)
          })
          .hitTestBehavior(HitTestMode.Transparent)
          .accessibilityLevel('no')
      }
      .width('100%')
    } else {
      ImageTransitionGalleryScope({
        blockGap: 9,
        content: (gallery: ImageTransitionGallery): void => {
          this.RichBlocks(gallery);
        }
      })
    }
  }
}
