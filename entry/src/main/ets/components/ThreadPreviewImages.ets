import { display } from '@kit.ArkUI';
import { image } from '@kit.ImageKit';
import { AppTheme } from '../theme/Theme';
import { CardSurfaceStyle } from '../common/appearance/CardSurfaceStyle';
import {
  CARD_IMAGE_GAP, FULL_BLEED_IMAGE_GAP, FeedImageBox, FeedImageInfo, feedImageInfo,
  feedPreviewInfo, rememberMeasuredImage, PREVIEW_GAP, PREVIEW_RADIUS
} from '../model/HomeFeedPresentation';
import { ImageLoadStore, imageLoadStore } from '../common/appearance/ImageLoadStore';
import {
  ImageLoadPolicy, ImageQuality, bodyImageSource, bodyTransitionKey, feedPreviewSource,
  isGifBodyImage, isGifFeedImage
} from '../model/ImageLoadPolicy';
import { ContentImage } from '../model/ThreadDetail';
import { ImageTransitionGallery, ImageTransitionSource, ImageTransitionTarget } from './ImageTransition';
import { ImageTransitionCrop, imageTransitionCrop } from '../model/ImageTransitionCrop';
import { ReadingDecodeSize, readingImageInfo } from '../model/PostImageLayout';
import {
  FeedImageTransform, modernFeedDecodeSize, modernFeedImageBox, modernFeedImageBoxForColumns,
  modernFeedImageGap, modernFeedImageTransform, modernFeedPreviewIndices, modernFeedTotalLabel
} from '../model/FeedImageLayout';
import { loadStaticGifFrame, releaseStaticGifFrame } from '../utils/StaticGifFrame';

/** 首页与吧内列表共享的帖子图片预览；按图片数量选择单图或多图布局。 */

let cachedScreenDensity: number = 0;
let cachedDefaultContentWidth: number = 0;

function ensureScreenMetrics(): void {
  if (cachedScreenDensity > 0) { return; }
  try {
    const screen: display.Display = display.getDefaultDisplaySync();
    if (screen.densityPixels > 0) {
      cachedScreenDensity = screen.densityPixels;
      cachedDefaultContentWidth = screen.width / screen.densityPixels - 44;
    }
  } catch (_) {
    /* 后续通过区域宽度校正。 */
  }
}

interface PreviewImageComplete {
  width: number;
  height: number;
  loadingStatus: number;
}

/** 首页方阵瓦片：等大方格 + 共享转场；评论多图也复用这套，见 ThreadDetail。 */
@ComponentV2
export struct ModernThreadPreviewImage {
  @Local private sharedBindingEnabled: boolean = true;
  private imageTransition: ImageTransitionSource = new ImageTransitionSource((enabled: boolean): void => {
    this.sharedBindingEnabled = enabled;
  });
  @Require @Param url: string;
  @Param origin: string = '';
  /** 正文/评论多图方阵传入完整图片源，使多档位与动图策略同样生效。 */
  @Param bodyImage: ContentImage | undefined = undefined;
  @Param index: number = 0;
  @Param transitionGallery: ImageTransitionGallery | undefined = undefined;
  @Param total: number = 1;
  /** 显式列数；0 = 按预览张数推导。正文方阵铺开全部图片时由调用方给出（4 张两列）。 */
  @Param columns: number = 0;
  @Param contentWidth: number = 300;
  @Param imageGap: number = PREVIEW_GAP;
  @Param density: number = 1;
  /** 全部图片已经铺开时不必再用「共 N 张」收口（正文方格全量模式） */
  @Param showTotalLabel: boolean = true;
  @Event onOpen: () => void = (): void => {};
  @Local imageLoad: ImageLoadStore = imageLoadStore;
  @Local private policy: ImageLoadPolicy = imageLoadStore.currentPolicy();
  @Local loaded: boolean = false;
  @Local failed: boolean = false;
  @Local actual: FeedImageInfo = new FeedImageInfo();
  @Local private staticFrame: image.PixelMap | undefined = undefined;
  @Local private staticFrameUrl: string = '';
  @Local private requestEpoch: number = 0;
  private staticFrameLoadingUrl: string = '';
  private alive: boolean = false;
  private sourceKey: string = '';
  private resolvedIdentity: string = '';
  private staticGifMode: boolean = false;
  private unregisterReturn: () => void = (): void => {};
  @Local private sharedExpanded: boolean = false;
  @Local private sharedCrop: ImageTransitionCrop | undefined = undefined;
  /** 仅在点开/收回共享转场期间挂接 geometryTransition 锚点，平时保持空串避免滚动时跨页几何扫描。 */
  @Local private transitionActive: boolean = false;
  private transitionEpoch: number = 0;

  aboutToAppear(): void {
    this.alive = true;
    this.policy = this.imageLoad.currentPolicy();
    this.sourceKey = this.currentSourceKey();
    this.resolvedIdentity = this.resolvedSource();
    this.staticGifMode = this.needsStaticGifFrame();
    this.invalidateRequest();
    this.registerReturnSource();
    this.ensureStaticFrame();
  }

  private currentSourceKey(): string {
    if (this.bodyImage !== undefined) {
      return `${this.url}\n${this.bodyImage.imageUrl}\n${this.bodyImage.staticUrl}\n${this.bodyImage.bigImageUrl}\n${this.bodyImage.originImageUrl}\n${this.bodyImage.isGif ? 1 : 0}`;
    }
    return this.url;
  }

  private isOff(): boolean { return this.policy.quality === ImageQuality.OFF; }

  private isGif(): boolean {
    if (this.bodyImage !== undefined) { return isGifBodyImage(this.bodyImage); }
    return isGifFeedImage(feedImageInfo(this.url), this.url);
  }

  private needsStaticGifFrame(): boolean {
    return !this.isOff() && !this.policy.gifPlays && this.isGif();
  }

  private releaseStaticFrame(): void {
    const prev: image.PixelMap | undefined = this.staticFrame;
    this.staticFrame = undefined;
    this.staticFrameUrl = '';
    this.staticFrameLoadingUrl = '';
    releaseStaticGifFrame(prev);
  }

  private ensureStaticFrame(): void {
    if (!this.alive || !this.needsStaticGifFrame()) { return; }
    const src: string = this.resolvedSource();
    if (src.length === 0) { return; }
    if (this.staticFrameUrl === src && this.staticFrame !== undefined) { return; }
    if (this.staticFrameLoadingUrl === src) { return; }
    const url: string = this.url;
    const epoch: number = this.requestEpoch;
    this.staticFrameLoadingUrl = src;
    void loadStaticGifFrame(src).then((frame: image.PixelMap | undefined): void => {
      if (!this.acceptsRequest(url, epoch) || !this.needsStaticGifFrame() || this.resolvedSource() !== src) {
        if (this.staticFrameLoadingUrl === src && epoch === this.requestEpoch) {
          this.staticFrameLoadingUrl = '';
        }
        releaseStaticGifFrame(frame);
        return;
      }
      this.getUIContext().runScopedTask((): void => {
        if (!this.acceptsRequest(url, epoch) || !this.needsStaticGifFrame() || this.resolvedSource() !== src) {
          if (this.staticFrameLoadingUrl === src && epoch === this.requestEpoch) {
            this.staticFrameLoadingUrl = '';
          }
          releaseStaticGifFrame(frame);
          return;
        }
        this.staticFrameLoadingUrl = '';
        if (frame === undefined) {
          this.resetSharedCrop();
          this.failed = true;
          this.loaded = false;
          return;
        }
        const old: image.PixelMap | undefined = this.staticFrame;
        this.staticFrame = frame;
        this.staticFrameUrl = src;
        releaseStaticGifFrame(old);
      });
    });
  }

  private resolvedSource(): string {
    return this.computedSource;
  }

  @Computed
  get computedSource(): string {
    if (this.bodyImage !== undefined) {
      return bodyImageSource(this.bodyImage, false, this.policy);
    }
    return feedPreviewSource(feedImageInfo(this.url), this.url, this.policy);
  }

  aboutToDisappear(): void {
    this.unregisterReturn();
    this.unregisterReturn = (): void => {};
    this.alive = false;
    ++this.requestEpoch;
    this.releaseStaticFrame();
    this.resetSharedCrop();
  }

  private invalidateRequest(): void {
    this.resetSharedCrop();
    this.releaseStaticFrame();
    ++this.requestEpoch;
    this.loaded = false;
    this.failed = false;
  }

  @Monitor('url', 'bodyImage')
  onUrlChanged(): void {
    // 富文本重排会构造同 URL 的新 ContentImage；同源不得清成加载中，否则 ForEach 复用旧 Image 不再触发 onComplete。
    const nextKey: string = this.currentSourceKey();
    if (nextKey === this.sourceKey) { return; }
    this.sourceKey = nextKey;
    this.policy = this.imageLoad.currentPolicy();
    const nextResolved: string = this.resolvedSource();
    const nextStatic: boolean = this.needsStaticGifFrame();
    if (nextResolved !== this.resolvedIdentity || nextStatic !== this.staticGifMode) {
      this.resolvedIdentity = nextResolved;
      this.staticGifMode = nextStatic;
      this.invalidateRequest();
      this.actual = new FeedImageInfo();
      this.registerReturnSource();
      this.ensureStaticFrame();
    } else {
      this.resetSharedCrop();
      this.registerReturnSource();
    }
  }

  @Monitor('origin', 'index')
  onTransitionIdentityChanged(): void {
    this.resetSharedCrop();
    this.registerReturnSource();
  }

  @Monitor('transitionGallery')
  onReturnGalleryChanged(): void {
    this.resetSharedCrop();
    this.registerReturnSource();
  }

  private originUrl(): string {
    return this.origin || (this.bodyImage !== undefined ? bodyTransitionKey(this.bodyImage) : '') ||
      feedImageInfo(this.url).origin || this.url;
  }

  private registerReturnSource(): void {
    this.unregisterReturn();
    this.unregisterReturn = (): void => {};
    if (!this.alive || this.transitionGallery === undefined) { return; }
    const url: string = this.url;
    const origin: string = this.originUrl();
    const index: number = this.index;
    this.unregisterReturn = this.transitionGallery.register(index, origin,
      (): ImageTransitionTarget | undefined => { return this.prepareReturnTarget(url, origin, index); });
  }

  private prepareReturnTarget(url: string, origin: string, index: number): ImageTransitionTarget | undefined {
    if (!this.alive || this.isOff() || !this.loaded || url !== this.url ||
      origin !== this.originUrl() || index !== this.index || !this.imageTransition.canOpenShared()) { return undefined; }
    const crop: ImageTransitionCrop | undefined = this.usesCropTransition()
      ? imageTransitionCrop(this.drawing()) : undefined;
    if (crop !== undefined && !crop.usable) { return undefined; }
    const request: number = this.requestEpoch;
    // 换代后，起始图的旧 release 回调不能清掉此返回目标的裁切快照。
    const token: number = ++this.transitionEpoch;
    this.transitionActive = true;
    this.sharedExpanded = false;
    this.sharedCrop = crop;
    return new ImageTransitionTarget(this.imageTransition, this.resolvedSource(), origin, index, crop,
      (expanded: boolean): void => {
        if (token !== this.transitionEpoch || index !== this.index || !this.acceptsRequest(url, request)) { return; }
        this.sharedExpanded = expanded;
      }, (): void => {
        if (token !== this.transitionEpoch || !this.alive) { return; }
        this.transitionActive = false;
        this.sharedExpanded = false;
        this.sharedCrop = undefined;
      }, this.sourceAspectRatio());
  }

  @Monitor('imageLoad.revision')
  onPolicyChanged(): void {
    const prevOff: boolean = this.isOff();
    const prevSource: string = this.resolvedSource();
    const prevStatic: boolean = this.needsStaticGifFrame();
    this.policy = this.imageLoad.currentPolicy();
    const nextOff: boolean = this.isOff();
    const nextSource: string = this.resolvedSource();
    const nextStatic: boolean = this.needsStaticGifFrame();
    if (prevOff !== nextOff || prevSource !== nextSource || prevStatic !== nextStatic) {
      this.resolvedIdentity = nextSource;
      this.staticGifMode = nextStatic;
      this.invalidateRequest();
      this.registerReturnSource();
      this.ensureStaticFrame();
    }
  }

  private acceptsRequest(url: string, epoch: number): boolean {
    return this.alive && !this.isOff() && url.length > 0 && url === this.url && epoch === this.requestEpoch;
  }

  private afterRender(url: string, epoch: number, apply: () => void): void {
    // 缓存命中时 Image 回调可能同步发生在构建中；状态更新必须离开当前渲染栈。
    void Promise.resolve().then((): void => {
      if (!this.acceptsRequest(url, epoch)) { return; }
      this.getUIContext().runScopedTask((): void => {
        if (this.acceptsRequest(url, epoch)) { apply(); }
      });
    });
  }

  private declaredInfo(): FeedImageInfo {
    if (this.bodyImage !== undefined && this.bodyImage.width > 0 && this.bodyImage.height > 0) {
      const declared: FeedImageInfo = new FeedImageInfo();
      declared.width = this.bodyImage.width;
      declared.height = this.bodyImage.height;
      declared.origin = this.bodyImage.originImageUrl;
      return declared;
    }
    return feedPreviewInfo(this.url);
  }

  @Computed
  get computedInfo(): FeedImageInfo {
    const actual: FeedImageInfo = this.actual.width > 0 && this.actual.height > 0 ? this.actual : feedImageInfo(this.url);
    return readingImageInfo(this.declaredInfo(), actual);
  }

  private info(): FeedImageInfo {
    return this.computedInfo;
  }

  private sourceAspectRatio(): number {
    const info: FeedImageInfo = this.computedInfo;
    return info.width > 0 && info.height > 0 ? info.width / info.height : 0;
  }

  @Computed
  get computedFrame(): FeedImageBox {
    if (this.columns > 0) {
      return modernFeedImageBoxForColumns(this.computedInfo, this.contentWidth, this.columns, this.density, this.imageGap);
    }
    return modernFeedImageBox(this.computedInfo, this.contentWidth, this.total, this.density, this.imageGap);
  }

  private frame(): FeedImageBox {
    return this.computedFrame;
  }

  @Computed
  get computedDrawing(): FeedImageTransform {
    const box: FeedImageBox = this.computedFrame;
    // 普通单图外框已是完整图片比例；多图方格与顶部裁切单张长图走裁切变换。
    if (this.total < 2 && !box.long) { return new FeedImageTransform(); }
    return modernFeedImageTransform(this.computedInfo, box, this.density);
  }

  private drawing(): FeedImageTransform {
    return this.computedDrawing;
  }

  private resetSharedCrop(): void {
    ++this.transitionEpoch;
    this.imageTransition.invalidate();
    this.transitionActive = false;
    this.sharedExpanded = false;
    this.sharedCrop = undefined;
  }

  /** 多图同步裁切；单张长图以单位变换保留同源预览交接，实际只有共享缩放。 */
  private usesCropTransition(): boolean {
    return this.total > 1 || this.frame().long;
  }

  private cropForDrawing(): ImageTransitionCrop | undefined {
    if (!this.usesCropTransition()) { return undefined; }
    return this.sharedCrop !== undefined ? this.sharedCrop : imageTransitionCrop(this.drawing());
  }

  /** 裁切改写成单锚点等比缩放；静态预览像素位置与原 scale + translate 等价。 */
  private imageScale(): ScaleOptions {
    const crop: ImageTransitionCrop | undefined = this.cropForDrawing();
    if (crop !== undefined && crop.usable) {
      const scale: number = this.sharedExpanded ? 1 : crop.scale;
      return { x: scale, y: scale, centerX: crop.centerX, centerY: crop.centerY };
    }
    const drawing: FeedImageTransform = this.drawing();
    return { x: drawing.scale, y: drawing.scale, centerX: 0, centerY: 0 };
  }

  private imageTranslation(): TranslateOptions {
    const crop: ImageTransitionCrop | undefined = this.cropForDrawing();
    if (crop !== undefined && crop.usable) { return { x: 0, y: 0 }; }
    return { x: this.imageX(), y: this.imageY() };
  }

  private openImage(): void {
    const ready: boolean = !this.isOff() && this.loaded;
    const crop: ImageTransitionCrop | undefined = ready && this.usesCropTransition()
      ? imageTransitionCrop(this.drawing()) : undefined;
    const url: string = this.url;
    const preview: string = this.resolvedSource();
    const index: number = this.index;
    const request: number = this.requestEpoch;
    const token: number = ++this.transitionEpoch;
    this.transitionActive = ready && this.imageTransition.canOpenShared();
    this.sharedExpanded = false;
    this.sharedCrop = crop !== undefined && crop.usable ? crop : undefined;
    this.imageTransition.open(this.getUIContext(), preview,
      this.originUrl(), (): void => { this.onOpen(); }, index, ready, crop,
      (expanded: boolean): void => {
        if (token !== this.transitionEpoch || index !== this.index || !this.acceptsRequest(url, request)) { return; }
        this.sharedExpanded = expanded;
      }, (): void => {
        if (token !== this.transitionEpoch || !this.alive) { return; }
        this.transitionActive = false;
        this.sharedExpanded = false;
        this.sharedCrop = undefined;
      }, this.transitionGallery, index, this.sourceAspectRatio());
  }

  // 完整单图与无法安全转为单锚点的极端参数，沿比例一致的绘制方式。
  private imageX(): string { return `${this.drawing().xPercent}%`; }
  private imageY(): string { return `${this.drawing().yPercent}%`; }

  @Computed
  get computedDecodeSize(): ImageSourceSize | undefined {
    const pixels: ReadingDecodeSize | undefined = modernFeedDecodeSize(this.computedInfo, this.computedFrame, this.density);
    if (pixels === undefined) { return undefined; }
    const scale: number = this.policy.quality === ImageQuality.THUMB ? 0.5 : 1;
    const safeDensity: number = this.density > 0 ? this.density : 1;
    // ImageSourceSize 的数值单位为 vp；模型的源尺寸和解码预算统一使用 px。
    return {
      width: Math.max(1, Math.round(pixels.width * scale)) / safeDensity,
      height: Math.max(1, Math.round(pixels.height * scale)) / safeDensity
    };
  }

  private decodeSize(): ImageSourceSize | undefined {
    return this.computedDecodeSize;
  }

  private completeHandler(url: string, epoch: number): (event?: PreviewImageComplete) => void {
    return (event?: PreviewImageComplete): void => {
      if (!this.acceptsRequest(url, epoch) || event === undefined ||
        (event.loadingStatus !== 0 && event.loadingStatus !== 1) ||
        !Number.isFinite(event.width) || !Number.isFinite(event.height) || event.width <= 0 || event.height <= 0) { return; }
      const width: number = event.width;
      const height: number = event.height;
      const status: number = event.loadingStatus;
      this.afterRender(url, epoch, (): void => {
        // 数据加载时先校正源比例和解码目标；后续解码回调不覆盖已确认的源尺寸。
        if (status === 0 || this.actual.width <= 0 || this.actual.height <= 0) {
          const known: FeedImageInfo = feedImageInfo(url);
          const measured: FeedImageInfo = new FeedImageInfo();
          measured.width = width;
          measured.height = height;
          measured.long = known.long;
          measured.origin = known.origin;
          this.actual = measured;
          rememberMeasuredImage(url, measured.width, measured.height, measured.long, measured.origin);
        }
        if (status === 1) {
          this.loaded = true;
          this.failed = false;
          this.registerReturnSource();
        }
      });
    };
  }

  private errorHandler(url: string, epoch: number): () => void {
    return (): void => {
      if (!this.acceptsRequest(url, epoch)) { return; }
      this.afterRender(url, epoch, (): void => {
        this.resetSharedCrop();
        this.failed = true;
        this.loaded = false;
      });
    };
  }

  build() {
    Column() {
      Stack({ alignContent: Alignment.TopStart }) {
        if (this.isOff()) {
          Text('点按查看图片')
            .fontSize(12).fontColor(AppTheme.TEXT_SUB)
            .width('100%').height('100%').textAlign(TextAlign.Center)
        } else {
          if (!this.loaded) {
            if (this.failed) {
              Text('图片加载失败')
                .fontSize(12).fontColor(AppTheme.TEXT_SUB)
                .width('100%').height('100%').textAlign(TextAlign.Center)
            } else {
              Stack({ alignContent: Alignment.Center }) {
                SymbolGlyph($r('sys.symbol.picture'))
                  .fontSize(22)
                  .maxFontScale(1)
                  .fontColor([AppTheme.TEXT_MUTED])
                  .opacity(0.28)
              }
              .width('100%').height('100%')
            }
          }
          if (this.resolvedSource().length > 0) {
            if (this.needsStaticGifFrame()) {
              if (this.staticFrame !== undefined && this.staticFrameUrl === this.resolvedSource()) {
                Image(this.staticFrame)
                  .width('100%').height('100%')
                  .objectFit(ImageFit.Contain).objectRepeat(ImageRepeat.NoRepeat)
                  .autoResize(true)
                  .sourceSize(this.decodeSize())
                  .scale(this.imageScale())
                  .translate(this.imageTranslation())
                  .hitTestBehavior(HitTestMode.None)
                  .opacity(this.loaded ? 1 : 0)
                  .onComplete(this.completeHandler(this.url, this.requestEpoch))
                  .onError(this.errorHandler(this.url, this.requestEpoch))
              }
            } else {
              // 常驻单 Image 就地换源，避免 ForEach 销毁重建节点与隐式透明度动画拖慢滑动帧率。
              Image(this.resolvedSource())
                .width('100%').height('100%')
                .objectFit(ImageFit.Contain).objectRepeat(ImageRepeat.NoRepeat)
                .autoResize(true)
                .sourceSize(this.decodeSize())
                .scale(this.imageScale())
                .translate(this.imageTranslation())
                .hitTestBehavior(HitTestMode.None)
                .opacity(this.loaded ? 1 : 0)
                .onComplete(this.completeHandler(this.url, this.requestEpoch))
                .onError(this.errorHandler(this.url, this.requestEpoch))
            }
          }
        }
        // 极长单图完整缩小后可能很窄，角标放不下时省略，避免被裁成半个字。
        if (this.frame().long && (this.total > 1 || this.frame().width >= 56)) {
          Text('长图').fontSize(10.5).fontWeight(FontWeight.Medium).fontColor(Color.White)
            .backgroundColor(CardSurfaceStyle.MEDIA_BADGE_BG)
            .border(CardSurfaceStyle.MEDIA_BADGE_BORDER)
            .borderRadius(CardSurfaceStyle.MEDIA_BADGE_RADIUS)
            .padding({ left: 6, right: 6, top: 2.5, bottom: 2.5 }).margin(8)
        }
        if ((!this.isOff() && this.isGif() && (this.total > 1 || this.frame().width >= 56)) ||
          (this.showTotalLabel && modernFeedTotalLabel(this.total, this.index).length > 0)) {
          Row({ space: 4 }) {
            if (!this.isOff() && this.isGif() && (this.total > 1 || this.frame().width >= 56)) {
              Text('GIF').fontSize(10.5).fontWeight(FontWeight.Medium).fontColor(Color.White)
                .backgroundColor(CardSurfaceStyle.MEDIA_BADGE_BG)
                .border(CardSurfaceStyle.MEDIA_BADGE_BORDER)
                .borderRadius(CardSurfaceStyle.MEDIA_BADGE_RADIUS)
                .padding({ left: 6, right: 6, top: 2.5, bottom: 2.5 })
            }
            if (this.showTotalLabel && modernFeedTotalLabel(this.total, this.index).length > 0) {
              Text(modernFeedTotalLabel(this.total, this.index))
                .fontSize(10.5).fontWeight(FontWeight.Medium).fontColor(Color.White)
                .fontFeature('"tnum" 1')
                .backgroundColor(CardSurfaceStyle.MEDIA_BADGE_BG)
                .border(CardSurfaceStyle.MEDIA_BADGE_BORDER)
                .borderRadius(CardSurfaceStyle.MEDIA_BADGE_RADIUS)
                .padding({ left: 6, right: 6, top: 2.5, bottom: 2.5 })
            }
          }.width('100%').height('100%').justifyContent(FlexAlign.End)
            .alignItems(VerticalAlign.Bottom).padding(8).hitTestBehavior(HitTestMode.None)
        }
      }
      .width(this.frame().width).height(this.frame().height)
      // 已加载的共享节点保持透明且不挂边框，避免占位底与细边随转场放大出现亮边。
      .backgroundColor(this.loaded ? Color.Transparent : AppTheme.SURFACE_MUTED)
      .borderRadius(PREVIEW_RADIUS).clip(true)
      .geometryTransition(this.transitionActive && this.sharedBindingEnabled && this.resolvedSource().length > 0
        ? this.imageTransition.id(this.resolvedSource(), this.index) : '', { follow: true })
      .renderFit(RenderFit.RESIZE_FILL)
      .accessibilityText(`${this.frame().long ? '长图，' : ''}第 ${this.index + 1} 张图片，共 ${this.total} 张`)
      .onClick(() => { this.openImage(); })
    }.width(this.frame().width).height(this.frame().height)
      .borderRadius(PREVIEW_RADIUS)
      .border(CardSurfaceStyle.mediaBorder())
  }
}

@ComponentV2
export struct ThreadPreviewImages {
  @Require @Param images: string[];
  /** 个人主页等入口直接提供的原图序列；其余入口沿用现有图片元数据。 */
  @Param originImages: string[] = [];
  @Param fullBleed: boolean = false;
  @Param contentWidthHint: number = 0;
  /** 双列/多列信息流下只展示首图，多图时在右下角叠加 "+n"。 */
  @Param singlePreview: boolean = false;
  @Event onOpenImage: (index: number) => void = (_index: number): void => {};
  @Local contentWidth: number = 300;
  @Local private measuredByArea: boolean = false;
  private density: number = 1;
  private transitionGallery: ImageTransitionGallery = new ImageTransitionGallery();

  private resolvedGap(): number {
    return this.fullBleed ? FULL_BLEED_IMAGE_GAP : CARD_IMAGE_GAP;
  }

  aboutToAppear(): void {
    if (this.contentWidthHint > 0) {
      this.contentWidth = this.contentWidthHint;
    }
    // 屏幕密度与默认宽度全局只读取一次，避免滑动时每张有图卡片重复调用同步 display IPC。
    ensureScreenMetrics();
    if (cachedScreenDensity > 0) {
      this.density = cachedScreenDensity;
      if (!(this.contentWidthHint > 0) && cachedDefaultContentWidth > 0) {
        this.contentWidth = cachedDefaultContentWidth;
      }
    }
  }

  @Monitor('contentWidthHint')
  onContentWidthHintChanged(): void {
    if (this.contentWidthHint > 0 && !this.measuredByArea &&
      Math.abs(this.contentWidthHint - this.contentWidth) > 0.5) {
      this.contentWidth = this.contentWidthHint;
    }
  }

  aboutToDisappear(): void { this.transitionGallery.dispose(); }

  build() {
    Column() {
      if (this.singlePreview && this.images.length > 0) {
        Stack({ alignContent: Alignment.BottomEnd }) {
          ModernThreadPreviewImage({ url: this.images[0], origin: this.originImages[0] || '',
            index: 0, total: 1, showTotalLabel: false, contentWidth: this.contentWidth, density: this.density,
            imageGap: this.resolvedGap(), transitionGallery: this.transitionGallery,
            onOpen: (): void => { this.onOpenImage(0); } })
          if (this.images.length > 1) {
            Text(`+${this.images.length - 1}`)
              .fontSize(10.5)
              .fontWeight(FontWeight.Medium)
              .fontColor(Color.White)
              .fontFeature('"tnum" 1')
              .backgroundColor(CardSurfaceStyle.MEDIA_BADGE_BG)
              .border(CardSurfaceStyle.MEDIA_BADGE_BORDER)
              .borderRadius(CardSurfaceStyle.MEDIA_BADGE_RADIUS)
              .padding({ left: 6, right: 6, top: 2.5, bottom: 2.5 })
              .margin(8)
              .hitTestBehavior(HitTestMode.None)
          }
        }
      } else if (this.images.length > 0) {
        Row({ space: modernFeedImageGap(this.contentWidth, this.images.length, this.resolvedGap()) }) {
          ForEach(modernFeedPreviewIndices(this.images.length), (index: number) => {
            ModernThreadPreviewImage({ url: this.images[index], origin: this.originImages[index] || '',
              index: index, total: this.images.length, contentWidth: this.contentWidth, density: this.density,
              imageGap: this.resolvedGap(), transitionGallery: this.transitionGallery,
              onOpen: (): void => { this.onOpenImage(index); } })
          }, (index: number) => `slot-${index}`)
        }.width('100%').alignItems(VerticalAlign.Top)
      }
    }
    .width('100%').alignItems(HorizontalAlign.Start)
    .onSizeChange((_old: SizeOptions, area: SizeOptions) => {
      const width: number = Number(area.width);
      if (width > 0) {
        this.measuredByArea = true;
        if (Math.abs(width - this.contentWidth) > 0.5) { this.contentWidth = width; }
      }
    })
  }
}
