/** 帖子与神评分享长图卡片预览半模态：自适应高度干净展台、书摘风排版、3 套配色与 2× 高清导出。 */
import { common } from '@kit.AbilityKit';
import { image } from '@kit.ImageKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { haptics } from '../common/appearance/Haptics';
import { themeModeStore } from '../common/appearance/ThemeModeStore';
import { visualThemeStore } from '../common/appearance/VisualThemeStore';
import { windowBreakpoint } from '../common/appearance/WindowBreakpointStore';
import { MaterialSlot } from '../common/material/MaterialConfig';
import {
  ShareCardContent, ShareCardKind, formatForumShareTitle, formatShareDescription
} from '../model/SharePayload';
import { AppTheme } from '../theme/Theme';
import {
  saveImageToGallery, shareImageFile, writeImageToCacheAsync
} from '../utils/ImageExport';
import { GlassCircleButton } from './GlassCircleButton';

const CARD_CAPTURE_ID: string = 'share-card-capture-root';
const SHARE_CARD_DOMAIN: number = 0x0;
const SHARE_CARD_TAG: string = 'ShareCard';

class CardStylePalette {
  name: string = '';
  swatchColor: string = '#FFFFFF';
  canvasTop: string = '#EEF1F6';
  canvasBottom: string = '#E5EAF2';
  cardBg: string = '#FFFFFF';
  cardShadow: string = '#12000000';
  titleColor: string = '#171A21';
  bodyColor: string = '#2E3440';
  subColor: string = '#7A8291';
  quoteBg: string = '#F5F7FA';
  accentColor: string = '#3268FF';
  quoteMarkColor: string = '#263268FF';
  dividerColor: string = '#0F000000';
  qrPlateBg: string = '#FFFFFF';
}

const CARD_STYLE_LIGHT: CardStylePalette = (() => {
  const p: CardStylePalette = new CardStylePalette();
  p.name = '素白';
  p.swatchColor = '#FFFFFF';
  p.canvasTop = '#F1F3F7';
  p.canvasBottom = '#E7ECF4';
  p.cardBg = '#FFFFFF';
  p.cardShadow = '#141B253A';
  p.titleColor = '#171A21';
  p.bodyColor = '#303642';
  p.subColor = '#7C8494';
  p.quoteBg = '#F5F7FA';
  p.accentColor = '#3268FF';
  p.quoteMarkColor = '#293268FF';
  p.dividerColor = '#0F000000';
  p.qrPlateBg = '#FFFFFF';
  return p;
})();

const CARD_STYLE_PAPER: CardStylePalette = (() => {
  const p: CardStylePalette = new CardStylePalette();
  p.name = '宣纸';
  p.swatchColor = '#F3EBD9';
  p.canvasTop = '#EFE8DA';
  p.canvasBottom = '#E5DBCA';
  p.cardBg = '#FCF9F2';
  p.cardShadow = '#16352919';
  p.titleColor = '#212622';
  p.bodyColor = '#39413B';
  p.subColor = '#7A7F75';
  p.quoteBg = '#F3EDE1';
  p.accentColor = '#2E6A4E';
  p.quoteMarkColor = '#2B2E6A4E';
  p.dividerColor = '#123B2E1E';
  p.qrPlateBg = '#FFFFFF';
  return p;
})();

const CARD_STYLE_DARK: CardStylePalette = (() => {
  const p: CardStylePalette = new CardStylePalette();
  p.name = '墨夜';
  p.swatchColor = '#242935';
  p.canvasTop = '#1E222C';
  p.canvasBottom = '#14171F';
  p.cardBg = '#252A36';
  p.cardShadow = '#38000000';
  p.titleColor = '#F2F4F8';
  p.bodyColor = '#CFD5E0';
  p.subColor = '#8992A3';
  p.quoteBg = '#2E3443';
  p.accentColor = '#78A6FF';
  p.quoteMarkColor = '#3378A6FF';
  p.dividerColor = '#14FFFFFF';
  p.qrPlateBg = '#F4F6FA';
  return p;
})();

const ALL_CARD_STYLES: CardStylePalette[] = [CARD_STYLE_LIGHT, CARD_STYLE_PAPER, CARD_STYLE_DARK];

function defaultCardStyleIndex(): number {
  if (visualThemeStore.isPaper) { return 1; }
  if (themeModeStore.isDark) { return 2; }
  return 0;
}

@ObservedV2
export class ShareCardSheetState {
  @Trace open: boolean = false;
  @Trace content: ShareCardContent = new ShareCardContent();

  present(content: ShareCardContent): void {
    this.content = content;
    this.open = true;
  }

  dismiss(): void {
    this.open = false;
  }
}

@ComponentV2
export struct ShareCardPreviewContent {
  @Param @Require state: ShareCardSheetState;
  @Param safeBottomVp: number = 16;
  @Local private styleIndex: number = 0;
  @Local private busyAction: string = '';

  aboutToAppear(): void {
    this.styleIndex = defaultCardStyleIndex();
  }

  private palette(): CardStylePalette {
    const idx: number = Math.max(0, Math.min(ALL_CARD_STYLES.length - 1, this.styleIndex));
    return ALL_CARD_STYLES[idx];
  }

  private previewMaxHeight(): number {
    const winH: number = windowBreakpoint.heightVp > 0 ? windowBreakpoint.heightVp : 820;
    return Math.round(Math.max(260, Math.min(540, winH * 0.58)));
  }

  private context(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  private toast(message: string): void {
    try {
      this.getUIContext().getPromptAction().showToast({ message, duration: 2000 });
    } catch (_) {}
  }

  private async renderCardPngBytes(): Promise<Uint8Array> {
    let pixelMap: image.PixelMap | null = null;
    let packer: image.ImagePacker | null = null;
    try {
      pixelMap = await this.getUIContext().getComponentSnapshot().get(CARD_CAPTURE_ID, {
        scale: 2,
        waitUntilRenderFinished: true
      });
      packer = image.createImagePacker();
      const buffer: ArrayBuffer = await packer.packToData(pixelMap, {
        format: 'image/png',
        quality: 100
      });
      return new Uint8Array(buffer);
    } finally {
      if (packer !== null) {
        try { await packer.release(); } catch (_) {}
      }
      if (pixelMap !== null) {
        try { await pixelMap.release(); } catch (_) {}
      }
    }
  }

  private cardFileName(): string {
    const prefix: string = this.state.content.kind === ShareCardKind.COMMENT ? 'comment' : 'thread';
    return `tieba_card_${prefix}_${Date.now()}.png`;
  }

  private async handleShareImage(): Promise<void> {
    if (this.busyAction.length > 0) { return; }
    this.busyAction = 'share';
    try {
      const bytes: Uint8Array = await this.renderCardPngBytes();
      const uri: string = await writeImageToCacheAsync(this.context(), bytes, this.cardFileName());
      const shareTitle: string = this.state.content.title.length > 0
        ? this.state.content.title : '贴吧分享卡片';
      const desc: string = formatShareDescription([
        this.state.content.forumName.length > 0 ? formatForumShareTitle(this.state.content.forumName) : '',
        this.state.content.authorName
      ]);
      await shareImageFile(this.context(), uri, shareTitle, desc);
    } catch (err) {
      hilog.error(SHARE_CARD_DOMAIN, SHARE_CARD_TAG, 'share card failed: %{public}s',
        err instanceof Error ? err.message : String(err));
      this.toast('生成分享卡片失败，请稍后重试');
    } finally {
      this.busyAction = '';
    }
  }

  private async handleSaveImage(): Promise<void> {
    if (this.busyAction.length > 0) { return; }
    this.busyAction = 'save';
    try {
      const bytes: Uint8Array = await this.renderCardPngBytes();
      const uri: string = await writeImageToCacheAsync(this.context(), bytes, this.cardFileName());
      await saveImageToGallery(this.context(), uri);
      haptics.tapLight();
      this.toast('分享卡片已保存到相册');
    } catch (err) {
      hilog.error(SHARE_CARD_DOMAIN, SHARE_CARD_TAG, 'save card failed: %{public}s',
        err instanceof Error ? err.message : String(err));
      this.toast('保存分享卡片失败，请重试');
    } finally {
      this.busyAction = '';
    }
  }

  private cardBadgeText(): string {
    return this.state.content.forumName.trim().length > 0
      ? formatForumShareTitle(this.state.content.forumName)
      : '百度贴吧';
  }

  private commentMetaLabel(): string {
    return this.state.content.metaText.length > 0 ? `${this.state.content.metaText} 评论` : '评论';
  }

  private commentBodyFontSize(): number {
    return this.state.content.body.length <= 45 ? 18 : 15.5;
  }

  private commentBodyLineHeight(): number {
    return this.state.content.body.length <= 45 ? 28 : 25;
  }

  private segmentTrackBg(): ResourceColor {
    return themeModeStore.isDark ? '#1AFFFFFF' : '#0D000000';
  }

  private segmentSelectedBg(): ResourceColor {
    return themeModeStore.isDark ? '#333845' : '#FFFFFF';
  }

  @Builder
  private CardHeaderBar(rightLabel: string) {
    Row() {
      Row({ space: 6 }) {
        Circle({ width: 6, height: 6 })
          .fill(this.palette().accentColor)
        Text(this.cardBadgeText())
          .fontSize(12.5)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette().subColor)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .constraintSize({ maxWidth: 185 })
      .alignItems(VerticalAlign.Center)

      Blank().layoutWeight(1)

      Text(rightLabel)
        .fontSize(12)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.palette().accentColor)
        .maxLines(1)
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  private CommentCardBody() {
    Column({ space: 16 }) {
      this.CardHeaderBar(this.commentMetaLabel())

      // 书摘金句式评论正文区：留足呼吸感，大字号呈现评论本体 + 署名
      Column({ space: 10 }) {
        Text('“')
          .fontSize(38)
          .lineHeight(26)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.palette().quoteMarkColor)

        Text(this.state.content.body.length > 0 ? this.state.content.body : '（图片或多媒体评论，扫码查看详情）')
          .fontSize(this.commentBodyFontSize())
          .lineHeight(this.commentBodyLineHeight())
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette().titleColor)
          .width('100%')

        if (this.state.content.truncated) {
          Text('完整评论请扫码查看')
            .fontSize(12)
            .fontColor(this.palette().subColor)
        }

        if (this.state.content.authorName.length > 0) {
          Row() {
            Blank().layoutWeight(1)
            Text(`—— ${this.state.content.authorName}`)
              .fontSize(13)
              .fontColor(this.palette().subColor)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .width('100%')
          .padding({ top: 2 })
        }
      }
      .width('100%')
      .padding({ top: 2, bottom: 2 })
      .alignItems(HorizontalAlign.Start)

      // 柔和无描边原帖出处块：自然区分「上方评论」与「下方原帖」
      if (this.state.content.title.length > 0) {
        Column({ space: 4 }) {
          Text('原帖')
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette().subColor)
            .opacity(0.85)
          Text(this.state.content.title)
            .fontSize(13.5)
            .lineHeight(20)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette().bodyColor)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
        }
        .width('100%')
        .padding({ left: 14, right: 14, top: 11, bottom: 11 })
        .borderRadius(12)
        .backgroundColor(this.palette().quoteBg)
        .alignItems(HorizontalAlign.Start)
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  private ThreadCardBody() {
    Column({ space: 12 }) {
      this.CardHeaderBar('原帖')

      if (this.state.content.title.length > 0) {
        Text(this.state.content.title)
          .fontSize(19.5)
          .lineHeight(28)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.palette().titleColor)
          .maxLines(4)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
      }

      if (this.state.content.authorName.length > 0 || this.state.content.metaText.length > 0) {
        Text(formatShareDescription([this.state.content.authorName, this.state.content.metaText], 80))
          .fontSize(12.5)
          .fontColor(this.palette().subColor)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
      }

      if (this.state.content.body.length > 0) {
        Text(this.state.content.body)
          .fontSize(14.5)
          .lineHeight(24)
          .fontColor(this.palette().bodyColor)
          .width('100%')
      }

      if (this.state.content.truncated) {
        Text('全文较长，扫码查看完整内容')
          .fontSize(12)
          .fontColor(this.palette().subColor)
          .width('100%')
      }

      if (this.state.content.imageUrl.length > 0) {
        Image(this.state.content.imageUrl)
          .width('100%')
          .constraintSize({ maxHeight: 184 })
          .borderRadius(12)
          .objectFit(ImageFit.Cover)
          .backgroundColor(this.palette().quoteBg)
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  private CardSnapshotBody() {
    // 外层带柔和微渐变底布（预览圆角裁切，告别生硬直角黑框），内卡零描边靠投影和色阶建立层次。
    Column() {
      Column({ space: 18 }) {
        if (this.state.content.kind === ShareCardKind.COMMENT) {
          this.CommentCardBody()
        } else {
          this.ThreadCardBody()
        }

        Divider()
          .color(this.palette().dividerColor)
          .strokeWidth(0.6)

        // 极简落款 + 精巧二维码
        Row({ space: 12 }) {
          Column({ space: 3 }) {
            Text('贴吧Ark')
              .fontSize(14)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.palette().titleColor)
            Text(this.state.content.kind === ShareCardKind.COMMENT ? '扫码查看原评论' : '扫码查看原帖')
              .fontSize(11.5)
              .fontColor(this.palette().subColor)
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)

          if (this.state.content.url.length > 0) {
            Stack({ alignContent: Alignment.Center }) {
              QRCode(this.state.content.url)
                .width(54)
                .height(54)
                .color('#15181F')
                .backgroundColor(this.palette().qrPlateBg)
            }
            .width(62)
            .height(62)
            .borderRadius(9)
            .backgroundColor(this.palette().qrPlateBg)
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
      }
      .width('100%')
      .padding({ left: 22, right: 22, top: 20, bottom: 18 })
      .borderRadius(18)
      .backgroundColor(this.palette().cardBg)
      .shadow({ radius: 22, color: this.palette().cardShadow, offsetX: 0, offsetY: 8 })
    }
    .width(332)
    .padding(16)
    .linearGradient({
      direction: GradientDirection.Bottom,
      colors: [[this.palette().canvasTop, 0.0], [this.palette().canvasBottom, 1.0]]
    })
    .id(CARD_CAPTURE_ID)
  }

  build() {
    Column({ space: 0 }) {
      // 紧凑顶栏：标题 + 关闭圆钮
      Row() {
        Text('分享卡片')
          .fontSize(17.5)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppTheme.TEXT_MAIN)
          .layoutWeight(1)

        GlassCircleButton({
          symbol: $r('sys.symbol.xmark'),
          diameter: 32,
          iconSize: 14,
          iconWeight: FontWeight.Medium,
          shadowEnabled: false,
          slot: MaterialSlot.BACK_BUTTON,
          accessibilityLabel: '关闭',
          onTap: (): void => { this.state.dismiss(); }
        })
      }
      .width('100%')
      .padding({ left: 20, right: 16, top: 14, bottom: 10 })
      .alignItems(VerticalAlign.Center)

      // 卡片展台预览区：按内容自然撑开，仅长文时启用滚动
      Scroll() {
        Column() {
          Column() {
            this.CardSnapshotBody()
          }
          .borderRadius(20)
          .clip(true)
          .shadow({ radius: 18, color: themeModeStore.isDark ? '#33000000' : '#14000000', offsetX: 0, offsetY: 6 })
        }
        .width('100%')
        .padding({ top: 4, bottom: 14 })
        .alignItems(HorizontalAlign.Center)
      }
      .constraintSize({ maxHeight: this.previewMaxHeight() })
      .width('100%')
      .scrollBar(BarState.Auto)

      // 底部控件区：统一分段风格切换条 + 等宽双主钮
      Column({ space: 14 }) {
        Row({ space: 4 }) {
          ForEach(ALL_CARD_STYLES, (style: CardStylePalette, idx: number) => {
            Row({ space: 6 }) {
              Circle({ width: 11, height: 11 })
                .fill(style.swatchColor)
                .stroke('#24000000')
                .strokeWidth(0.8)
              Text(style.name)
                .fontSize(13)
                .fontWeight(this.styleIndex === idx ? FontWeight.Medium : FontWeight.Regular)
                .fontColor(this.styleIndex === idx ? AppTheme.TEXT_MAIN : AppTheme.TEXT_SUB)
            }
            .height(34)
            .layoutWeight(1)
            .borderRadius(17)
            .justifyContent(FlexAlign.Center)
            .alignItems(VerticalAlign.Center)
            .backgroundColor(this.styleIndex === idx ? this.segmentSelectedBg() : Color.Transparent)
            .shadow(this.styleIndex === idx
              ? { radius: 6, color: '#14000000', offsetX: 0, offsetY: 1 }
              : { radius: 0, color: Color.Transparent, offsetX: 0, offsetY: 0 })
            .onClick((): void => {
              this.styleIndex = idx;
            })
          }, (style: CardStylePalette): string => style.name)
        }
        .width(264)
        .height(40)
        .padding(3)
        .borderRadius(20)
        .backgroundColor(this.segmentTrackBg())
        .alignItems(VerticalAlign.Center)

        Row({ space: 12 }) {
          if (this.busyAction === 'save') {
            Button({ type: ButtonType.Capsule, stateEffect: false }) {
              Row({ space: 6 }) {
                LoadingProgress().width(16).height(16).color(AppTheme.TEXT_MAIN)
                Text('保存中…').fontSize(14.5).fontColor(AppTheme.TEXT_MAIN)
              }
            }
            .height(44)
            .layoutWeight(1)
            .backgroundColor(AppTheme.CARD)
          } else {
            Stack() {
              SaveButton({ icon: SaveIconStyle.LINES, text: SaveDescription.SAVE, buttonType: ButtonType.Capsule })
                .iconSize(16)
                .fontSize(14.5)
                .iconColor(AppTheme.TEXT_MAIN)
                .fontColor(AppTheme.TEXT_MAIN)
                .backgroundColor(AppTheme.CARD)
                .width('100%')
                .height(44)
                .enabled(this.busyAction.length === 0)
                .id('share-card-save-btn')
                .onClick((_event: ClickEvent, result: SaveButtonOnClickResult): void => {
                  if (result !== SaveButtonOnClickResult.SUCCESS) {
                    this.toast('未获得保存授权');
                    return;
                  }
                  void this.handleSaveImage();
                })
            }
            .layoutWeight(1)
            .height(44)
          }

          Button({ type: ButtonType.Capsule, stateEffect: true }) {
            Row({ space: 6 }) {
              if (this.busyAction === 'share') {
                LoadingProgress().width(16).height(16).color(AppTheme.ON_ACCENT)
              } else {
                SymbolGlyph($r('sys.symbol.share')).fontSize(16).fontColor([AppTheme.ON_ACCENT])
              }
              Text(this.busyAction === 'share' ? '生成中…' : '分享卡片图')
                .fontSize(14.5)
                .fontWeight(FontWeight.Medium)
                .fontColor(AppTheme.ON_ACCENT)
            }
          }
          .height(44)
          .layoutWeight(1)
          .backgroundColor(AppTheme.ACCENT)
          .enabled(this.busyAction.length === 0)
          .id('share-card-share-btn')
          .onClick((): void => { void this.handleShareImage(); })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
      }
      .width('100%')
      .alignItems(HorizontalAlign.Center)
      .padding({ left: 16, right: 16, top: 6, bottom: Math.max(16, this.safeBottomVp) })
    }
    .width('100%')
    .backgroundColor(AppTheme.BG)
  }
}
