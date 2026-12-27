/** 全屏图片查看器，支持一镜到底转场、缩放、惯性滑行、长图定位条、导出与当前图片超分。 */
import { motionStore } from '../common/appearance/MotionStore';
import { motionConfig, motionDuration, motionEdgeEffect, motionGeometryId, motionSwiperCurve } from '../common/appearance/MotionPolicy';
import { haptics } from '../common/appearance/Haptics';
import { SavedEmojiManagerVM } from '../viewmodel/SavedEmojiManagerVM';
import { ImageUploadInput } from '../model/ImageUpload';
import {
  ImageTransitionSeed, ImageTransitionTarget, bindImageTransitionReturn, takeImageTransition,
  closeImageTransition, imageFadeTransition, imageSharedDuration, imageLayerRetentionTransition
} from './ImageTransition';
import { ImageTransitionCrop } from '../model/ImageTransitionCrop';
import { DismissDragFrame, dismissCornerRadius, evaluateDismissDrag, shouldDismissDrag } from '../model/ImageDismissGesture';
import {
  FlingMotionState, LongMinimapLayout, VIEWER_MAX_FLING_VELOCITY, VIEWER_MIN_FLING_VELOCITY,
  VIEWER_MIN_SCALE, ViewerTransform, applyEdgeResistance, computeLongMinimap, minimapScrubPanY,
  shouldYieldHorizontalSwipe, stepFlingMotionInPlace, viewerDoubleTapScale, viewerMaxScale, viewerOffsetLimit,
  zoomAroundPoint
} from '../model/ImageViewerMotion';
import { ListDataSource } from '../model/ListDataSource';
import {
  ViewerBackdropLayer, ViewerBottomDock, ViewerOverlayState,
  ViewerPageBinding, ViewerPageItem, ViewerSessionUiState, ViewerToolbarState
} from './ImageViewerState';
import { LongImageMinimapOverlay, LongMinimapFrameState, LongMinimapIndicatorState } from './LongImageMinimap';
import { StaticViewerImage, ViewerImageCompleteInfo } from './StaticViewerImage';

import { AnimatorResult, display, UIUtils, window } from '@kit.ArkUI';
import { AppTheme } from '../theme/Theme';
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { image } from '@kit.ImageKit';
import { KeyCode } from '@ohos.multimodalInput.keyCode';
import {
  imageFileName,
  saveImageToGallery,
  shareImageFile,
  writeImageToCacheAsync
} from '../utils/ImageExport';
import { clearImageBytesCache, fetchImageBytes, peekCachedImageBytes } from '../net/ImageDownload';
import { longImageMinimapStore } from '../common/appearance/LongImageMinimapStore';
import { imageLoadStore } from '../common/appearance/ImageLoadStore';
import {
  ImageLoadPolicy, ViewerImage, formatOriginBytes, viewerCanLoadOrigin, viewerSource
} from '../model/ImageLoadPolicy';
import { SrStatus } from '../model/ImageSuperResolution';
import {
  ImageSuperResolutionSession,
  PageSuperResolutionState,
  SrToggleResult
} from '../viewmodel/ImageSuperResolutionVM';

const MIN_SCALE: number = VIEWER_MIN_SCALE;
const ANIMATION_DURATION: number = 180;
const DOUBLE_TAP_DURATION: number = 220;
const MINIMAP_HIDE_DELAY_MS: number = 1500;
/** 延迟预取导出字节，躲开入场一镜到底 300ms 动画和连续快速翻页。 */
const EXPORT_PREFETCH_DELAY_MS: number = 360;
/** 下拉拖动返回时向缩略图圆角自然过渡的目标半径（vp）。 */
const DISMISS_SOURCE_RADIUS: number = 12;
/** 解码尺寸可能有取整误差；明显不同的预览/原图比例不能错误共享返回。 */
const SHARED_ASPECT_TOLERANCE: number = 0.01;
/** 导出菜单日志域；只记状态与地址前 60 字符，不含凭据 */
const EXPORT_DOMAIN: number = 0x0;
const EXPORT_TAG: string = 'ImageViewerExport';

class ImageSize {
  width: number = 0;
  height: number = 0;
}

/** 返回前同步读取实际当前页；不依赖上一次异步上报，也不更换图片源。 */
class ImageReturnPageState {
  atRest: boolean = false;
  ready: boolean = false;
  aspectRatio: number = 0;
}

enum ImageLoadState {
  LOADING,
  SUCCESS,
  ERROR
}

/**
 * 单页缩放 / 平移 / 长图阅读页：
 * - 通过 `@ObjectLink` 精准接收 `binding` / `sessionUi` / `sr`，适配 `LazyForEach` 零重建更新；
 * - 主图 `StaticViewerImage` 与 120Hz `scale/translate` 解耦，长图定位条采用纯 `translate` 合成。
 */
@Component
struct ZoomableImagePage {
  index: number = 0;
  isInitialPage: boolean = false;
  explicitLong: boolean = false;
  transitionPreview: string = '';
  transitionCrop: ImageTransitionCrop | undefined = undefined;

  @ObjectLink @Watch('onBindingChanged') binding: ViewerPageBinding;
  @ObjectLink @Watch('onSessionUiChanged') sessionUi: ViewerSessionUiState;
  @ObjectLink @Watch('onSrChanged') sr: PageSuperResolutionState;

  canUpdateSession: () => boolean = (): boolean => true;
  onRegisterReturnState: (index: number, read: () => ImageReturnPageState) => () => void =
    (_index: number, _read: () => ImageReturnPageState): (() => void) => (): void => {};
  private stopReturnState: () => void = (): void => {};
  onReturnEligibility: (index: number, eligible: boolean) => void = (_index: number, _eligible: boolean): void => {};
  onLongPressImage: () => void = (): void => {};
  onTapImage: () => void = (): void => {};
  onMinimapActiveChange: (index: number, active: boolean) => void = (_index: number, _active: boolean): void => {};
  onMultiTouchChange: (active: boolean) => void = (_active: boolean): void => {};
  onDismissDragChange: (active: boolean, backdropOpacity: number, chromeOpacity: number) => void =
    (_active: boolean, _backdropOpacity: number, _chromeOpacity: number): void => {};
  onDismissCommit: (resetForShared: () => void) => void = (_resetForShared: () => void): void => {};
  /** 解码成功时把真实像素尺寸报给查看器：尺寸不合规的图在点击前就能灰显 */
  onImageDecoded: (index: number, width: number, height: number) => void = (): void => {};

  @State private zoomScale: number = MIN_SCALE;
  @State private panX: number = 0;
  @State private panY: number = 0;
  @State private dismissDragActive: boolean = false;
  @State private dismissDragX: number = 0;
  @State private dismissDragY: number = 0;
  @State private dismissDragScale: number = 1;
  @State private dismissRadiusVp: number = 0;
  @State private dismissChromeOpacity: number = 1;
  @State private containerWidth: number = 0;
  @State private containerHeight: number = 0;
  @State private sourceWidth: number = 0;
  @State private sourceHeight: number = 0;
  @State private loadState: ImageLoadState = ImageLoadState.LOADING;
  @State private retryCount: number = 0;
  /** 切原图期间暂留已加载的大图，原图就绪后再切换，避免闪黑。 */
  @State private upgradePreview: string = '';
  @State private zoomAnimating: boolean = false;
  @State private minimapVisible: boolean = false;
  @State private minimapOpacity: number = 0;

  private minimapFrame: LongMinimapFrameState = new LongMinimapFrameState();
  private minimapIndicator: LongMinimapIndicatorState = new LongMinimapIndicatorState();

  /** 缓存的几何派生量，避免 120Hz 拖动/滑行时每帧调用 `px2vp` 和分配对象。 */
  private cachedFitWidth: number = 0;
  private cachedFitHeight: number = 0;
  private cachedMaxScale: number = 4;
  private cachedLimitX: number = 0;
  private cachedLimitY: number = 0;

  private observedImageUrl: string = '';
  private observedHoldPreview: boolean = false;
  private observedSessionW: number = 0;
  private observedSessionH: number = 0;
  private observedTopSafe: number = 0;
  private observedBottomSafe: number = 0;
  private lastReportedEligible: boolean | undefined = undefined;

  private loadedImageUrl: string = '';
  private dismissAnimationEpoch: number = 0;
  /** 本次单指拖动的归属：0 未激活｜1 放大平移或长图滚动｜2 上下拖动返回 */
  private activePanMode: number = 0;
  private pinchBase: number = MIN_SCALE;
  private pinchBasePanX: number = 0;
  private pinchBasePanY: number = 0;
  private pinchStartCenterX: number = 0;
  private pinchStartCenterY: number = 0;
  private pinchActive: boolean = false;
  private pinchCooldownUntil: number = 0;
  private activeTouchCount: number = 0;
  private multiTouchReported: boolean = false;
  private zoomAnimationEpoch: number = 0;
  private pageActive: boolean = false;
  private imageLoadEpoch: number = 0;
  private panBaseX: number = 0;
  private panBaseY: number = 0;
  private lastPanOffsetX: number = 0;
  private lastPanOffsetY: number = 0;
  private lastPanTimeMs: number = 0;
  private trackedVelocityX: number = 0;
  private trackedVelocityY: number = 0;
  private flingAnimator: AnimatorResult | undefined = undefined;
  private flingState: FlingMotionState = new FlingMotionState();
  private flingLastMs: number = 0;
  /** 惯性滑行中落指急停；消费当次单指点按，避免误关查看器。 */
  private stoppedFlingOnDown: boolean = false;
  private minimapHideTimer: number = -1;
  private minimapFadeEpoch: number = 0;
  private minimapScrubbing: boolean = false;
  private minimapGuardUntil: number = 0;
  private minimapReportedActive: boolean = false;
  /** 用户拖过图片后，加载完成不再自动把长图拉回顶部。 */
  private panTouched: boolean = false;

  aboutToAppear(): void {
    this.pageActive = true;
    ++this.imageLoadEpoch;
    ++this.zoomAnimationEpoch;
    this.zoomAnimating = false;
    this.observedImageUrl = this.binding.imageUrl;
    this.observedHoldPreview = this.isHoldingPreview();
    this.observedSessionW = this.sessionUi.viewportWidth;
    this.observedSessionH = this.sessionUi.viewportHeight;
    this.observedTopSafe = this.sessionUi.topSafeVp;
    this.observedBottomSafe = this.sessionUi.bottomSafeVp;
    this.resetImageState();
    if (this.sessionUi.viewportWidth > 0 && this.sessionUi.viewportHeight > 0) {
      this.containerWidth = this.sessionUi.viewportWidth;
      this.containerHeight = this.sessionUi.viewportHeight;
    }
    this.refreshGeometryMetrics();
    this.stopReturnState = this.onRegisterReturnState(this.index, (): ImageReturnPageState => this.readReturnState());
  }

  aboutToDisappear(): void {
    this.pageActive = false;
    this.stopFlingMotion();
    this.hideMinimapImmediate();
    this.pinchActive = false;
    this.activeTouchCount = 0;
    this.syncMultiTouchState();
    this.stopReturnState();
    ++this.imageLoadEpoch;
    ++this.zoomAnimationEpoch;
    ++this.dismissAnimationEpoch;
  }

  private canUpdatePage(): boolean {
    return this.pageActive && this.canUpdateSession();
  }

  private isHoldingPreview(): boolean {
    return this.isInitialPage && this.sessionUi.holdTransitionPreview;
  }

  private onBindingChanged(): void {
    if (!this.canUpdatePage()) { return; }
    const nextUrl: string = this.binding.imageUrl;
    if (nextUrl !== this.observedImageUrl) {
      this.observedImageUrl = nextUrl;
      this.onImageUrlChanged();
    }
  }

  private onSessionUiChanged(): void {
    if (!this.canUpdatePage()) { return; }
    let metricsDirty: boolean = false;
    const nextHold: boolean = this.isHoldingPreview();
    const holdChanged: boolean = nextHold !== this.observedHoldPreview;
    if (holdChanged) {
      this.observedHoldPreview = nextHold;
    }
    if (this.sessionUi.viewportWidth !== this.observedSessionW ||
      this.sessionUi.viewportHeight !== this.observedSessionH) {
      this.observedSessionW = this.sessionUi.viewportWidth;
      this.observedSessionH = this.sessionUi.viewportHeight;
      if (this.containerWidth <= 0 && this.sessionUi.viewportWidth > 0) {
        this.containerWidth = this.sessionUi.viewportWidth;
        metricsDirty = true;
      }
      if (this.containerHeight <= 0 && this.sessionUi.viewportHeight > 0) {
        this.containerHeight = this.sessionUi.viewportHeight;
        metricsDirty = true;
      }
    }
    if (this.sessionUi.topSafeVp !== this.observedTopSafe ||
      this.sessionUi.bottomSafeVp !== this.observedBottomSafe) {
      this.observedTopSafe = this.sessionUi.topSafeVp;
      this.observedBottomSafe = this.sessionUi.bottomSafeVp;
      metricsDirty = true;
    }
    if (metricsDirty) {
      this.refreshGeometryMetrics();
      this.clampOffsets();
    }
    if (holdChanged) {
      this.onPreviewHoldChanged();
    }
  }

  private onSrChanged(): void {
    if (!this.canUpdatePage()) { return; }
    this.refreshGeometryMetrics();
  }

  private readReturnState(): ImageReturnPageState {
    const state: ImageReturnPageState = new ImageReturnPageState();
    state.atRest = this.pageActive && this.isAtRest();
    state.ready = this.loadState === ImageLoadState.SUCCESS && this.primaryImageVisible();
    const width: number = this.displayedSourceWidth();
    const height: number = this.displayedSourceHeight();
    const ratio: number = width / height;
    state.aspectRatio = Number.isFinite(width) && Number.isFinite(height) && width > 0 && height > 0 &&
      Number.isFinite(ratio) && ratio > 0 ? ratio : 0;
    return state;
  }

  private onImageUrlChanged(): void {
    if (!this.canUpdatePage()) { return; }
    if (this.loadState === ImageLoadState.SUCCESS && this.loadedImageUrl.length > 0 &&
      this.loadedImageUrl !== this.binding.imageUrl) {
      this.upgradePreview = this.loadedImageUrl;
    }
    ++this.imageLoadEpoch;
    this.retryCount = 0;
    this.loadState = ImageLoadState.LOADING;
  }

  private resetImageState(): void {
    this.stopFlingMotion();
    this.hideMinimapImmediate();
    this.pinchActive = false;
    this.pinchCooldownUntil = 0;
    this.activeTouchCount = 0;
    this.syncMultiTouchState();
    this.stoppedFlingOnDown = false;
    this.zoomScale = MIN_SCALE;
    this.panX = 0;
    this.panY = 0;
    this.resetDismissDragImmediate();
    this.panTouched = false;
    this.loadState = ImageLoadState.LOADING;
    this.retryCount = 0;
    this.upgradePreview = '';
    this.loadedImageUrl = '';
    this.sourceWidth = 0;
    this.sourceHeight = 0;
    this.lastReportedEligible = undefined;
  }

  private sourceForLoad(): string {
    const baseUrl: string = this.binding.imageUrl;
    if (this.retryCount <= 0) {
      return baseUrl;
    }
    const separator: string = baseUrl.indexOf('?') >= 0 ? '&' : '?';
    return `${baseUrl}${separator}preview_retry=${this.retryCount}`;
  }

  // ───────────────────────── 图像超分显示 ─────────────────────────

  /** 当前显示的是不是增强图。增强图与原图各自独立引用，原图 URL 始终留着 */
  private showingEnhanced(): boolean {
    return this.sr.status === SrStatus.ON && this.sr.pixelMap !== null;
  }

  /** 交给 `Image` 的源：开着超分用增强 PixelMap，否则用原图 URL */
  private displaySource(): image.PixelMap | string {
    const enhanced: image.PixelMap | null = this.sr.pixelMap;
    if (this.sr.status === SrStatus.ON && enhanced !== null) {
      return enhanced;
    }
    return this.sourceForLoad();
  }

  /** 当前画面的原始像素宽：增强图用结果尺寸，原图用 `onComplete` 报的尺寸 */
  private displayedSourceWidth(): number {
    if (this.showingEnhanced() && this.sr.resultWidth > 0) {
      return this.sr.resultWidth;
    }
    return this.sourceWidth;
  }

  private displayedSourceHeight(): number {
    if (this.showingEnhanced() && this.sr.resultHeight > 0) {
      return this.sr.resultHeight;
    }
    return this.sourceHeight;
  }

  private previewBackdrop(): string {
    return this.upgradePreview.length > 0 ? this.upgradePreview : this.transitionPreview;
  }

  /** 同一 URI 只使用主 Image；异源预览节点保留到本页销毁，用透明度交接。 */
  private hasSeparateTransitionPreview(): boolean {
    const backdrop: string = this.previewBackdrop();
    return backdrop.length > 0 &&
      (backdrop !== this.sourceForLoad() || this.showingEnhanced());
  }

  private primaryImageVisible(): boolean {
    return !this.hasSeparateTransitionPreview() ||
      (!this.isHoldingPreview() && this.loadState === ImageLoadState.SUCCESS);
  }

  private transitionPreviewVisible(): boolean {
    return this.hasSeparateTransitionPreview() && !this.primaryImageVisible();
  }

  /** 大于零的比例只由正文完整图片提供；首页和旧图集仍使用原来的全屏共享框。 */
  private sourceContentAspectRatio(): number {
    const ratio: number = this.binding.returnId.length > 0 ? this.binding.returnContentAspectRatio :
      (this.transitionCrop?.contentAspectRatio ?? 0);
    return Number.isFinite(ratio) && ratio > 0 ? ratio : 0;
  }

  private contentAspectRatio(): number {
    const sourceRatio: number = this.sourceContentAspectRatio();
    if (sourceRatio === 0 || this.isHoldingPreview() || this.loadState !== ImageLoadState.SUCCESS) {
      return sourceRatio;
    }
    const width: number = this.displayedSourceWidth();
    const height: number = this.displayedSourceHeight();
    const ratio: number = width / height;
    return Number.isFinite(width) && Number.isFinite(height) && width > 0 && height > 0 &&
      Number.isFinite(ratio) && ratio > 0 ? ratio : sourceRatio;
  }

  private contentAspectMatchesSource(): boolean {
    const sourceRatio: number = this.sourceContentAspectRatio();
    if (sourceRatio === 0) { return true; }
    const ratio: number = this.contentAspectRatio();
    return Math.abs(ratio - sourceRatio) / Math.max(ratio, sourceRatio) <= SHARED_ASPECT_TOLERANCE;
  }

  private imageFrameSize(): ImageSize {
    const result: ImageSize = new ImageSize();
    const width: number = this.containerWidth;
    const height: number = this.containerHeight;
    if (!Number.isFinite(width) || !Number.isFinite(height) || width <= 0 || height <= 0) { return result; }
    result.width = width;
    result.height = height;
    const ratio: number = this.contentAspectRatio();
    if (ratio > 0) {
      // 整张图缩进屏幕：长图打开时先给全貌（上下留白），共享元素从正文裁切窗口"收"成整图；
      // 要读文字再双击放大，放大后才有纵向拖动。
      if (width / height > ratio) {
        result.width = height * ratio;
      } else {
        result.height = width / ratio;
      }
    }
    return result;
  }

  private imageFrameWidth(): number | string {
    const size: ImageSize = this.imageFrameSize();
    return this.sourceContentAspectRatio() > 0 && size.width > 0 ? size.width : '100%';
  }

  private imageFrameHeight(): number | string {
    const size: ImageSize = this.imageFrameSize();
    return this.sourceContentAspectRatio() > 0 && size.height > 0 ? size.height : '100%';
  }

  private sharedGeometryId(): string {
    if (this.zoomScale !== MIN_SCALE || this.zoomAnimating || !this.contentAspectMatchesSource()) { return ''; }
    return motionGeometryId(this.binding.returnId.length > 0 ? this.binding.returnId : this.binding.transitionId);
  }

  private imageContentTransition(): TransitionEffect {
    // 共享图片需要真实退场动画才能继续绘制；回退图片仍尊重淡化设置。
    return this.sharedGeometryId().length > 0 ? imageLayerRetentionTransition() : imageFadeTransition();
  }

  private imageFrameClipped(): boolean {
    // 放大图可以越过正文的窄拟合框，但始终受外层全屏区域裁切；下拉拖动时也开启裁切以呈现平滑圆角。
    return this.sourceContentAspectRatio() === 0 ||
      this.dismissDragActive ||
      (this.zoomScale === MIN_SCALE && !this.zoomAnimating);
  }

  private onPreviewHoldChanged(): void {
    if (!this.canUpdatePage()) { return; }
    this.refreshGeometryMetrics();
    // 共享转场结束后才把长图挪到顶部，避免动画中途被平移打断。
    if (!this.isHoldingPreview()) { this.applyInitialPan(); }
    this.clampOffsets();
    this.reportReturnEligibility();
  }

  /** 手势护栏：刚碰过右侧定位条的一小段时间内，不认"单击关闭 / 双击放大 / 长按唤回" */
  private minimapBlocked(): boolean {
    return this.minimapScrubbing || Date.now() < this.minimapGuardUntil;
  }

  private pinchBlocked(): boolean {
    return this.pinchActive || this.activeTouchCount >= 2 || Date.now() < this.pinchCooldownUntil;
  }

  private syncMultiTouchState(): void {
    const active: boolean = this.pinchActive || this.activeTouchCount >= 2;
    if (this.multiTouchReported === active) { return; }
    this.multiTouchReported = active;
    this.onMultiTouchChange(active);
  }

  private updateActiveTouchCount(event: TouchEvent): void {
    let count: number = 0;
    if (event.touches !== undefined) {
      for (let i: number = 0; i < event.touches.length; i++) {
        const touch: TouchObject = event.touches[i];
        if (touch.type !== TouchType.Up && touch.type !== TouchType.Cancel) {
          count++;
        }
      }
    }
    this.activeTouchCount = count;
    if (count >= 2) {
      this.stopFlingMotion();
      this.stoppedFlingOnDown = false;
      // 第二根手指落屏瞬间立即取消由第一指误触发的下拉返回，把控制权干净交给双指缩放。
      if (this.activePanMode === 2 || this.dismissDragActive) {
        this.resetDismissDragImmediate();
        this.onDismissDragChange(false, 1, 1);
      } else if (this.activePanMode === 1) {
        this.activePanMode = 0;
      }
    }
    this.syncMultiTouchState();
  }

  /** 容器、图片像素尺寸、安全区或缩放倍率变化时统一重算几何派生值。 */
  private refreshGeometryMetrics(): void {
    const frame: ImageSize = this.imageFrameSize();
    const widthPx: number = this.displayedSourceWidth();
    const heightPx: number = this.displayedSourceHeight();
    let fitW: number = frame.width;
    let fitH: number = frame.height;
    if (widthPx > 0 && heightPx > 0) {
      const ui = this.getUIContext();
      const imageWidth: number = ui.px2vp(widthPx);
      const imageHeight: number = ui.px2vp(heightPx);
      if (frame.width <= 0 || frame.height <= 0) {
        fitW = imageWidth;
        fitH = imageHeight;
      } else {
        const fitScale: number = Math.min(frame.width / imageWidth, frame.height / imageHeight);
        fitW = imageWidth * fitScale;
        fitH = imageHeight * fitScale;
      }
    }
    this.cachedFitWidth = fitW;
    this.cachedFitHeight = fitH;
    this.cachedMaxScale = viewerMaxScale(this.containerWidth, fitW);
    this.cachedLimitX = viewerOffsetLimit(this.containerWidth, fitW, this.zoomScale);
    this.cachedLimitY = viewerOffsetLimit(this.containerHeight, fitH, this.zoomScale);
    this.syncMinimapFrame();
  }

  private effectiveMaxScale(): number {
    return this.cachedMaxScale;
  }

  private offsetLimitXFor(scale: number): number {
    return viewerOffsetLimit(this.containerWidth, this.cachedFitWidth, scale);
  }

  private offsetLimitYFor(scale: number): number {
    return viewerOffsetLimit(this.containerHeight, this.cachedFitHeight, scale);
  }

  private offsetLimitX(): number {
    return this.cachedLimitX;
  }

  private offsetLimitY(): number {
    return this.cachedLimitY;
  }

  private updatePanState(nextX: number, nextY: number): void {
    this.panX = nextX;
    this.panY = nextY;
    this.syncMinimapIndicator();
  }

  private clampOffsets(): void {
    const limitX: number = this.cachedLimitX;
    const limitY: number = this.cachedLimitY;
    const clampedX: number = Math.max(-limitX, Math.min(limitX, this.panX));
    const clampedY: number = Math.max(-limitY, Math.min(limitY, this.panY));
    if (clampedX !== this.panX || clampedY !== this.panY) {
      this.updatePanState(clampedX, clampedY);
    } else {
      this.syncMinimapIndicator();
    }
  }

  /** 仅在容器、原图尺寸、安全区或缩放倍率变化时更新定位条外框。 */
  private syncMinimapFrame(): void {
    if (!longImageMinimapStore.enabled) {
      if (this.minimapFrame.visible) {
        this.minimapFrame.visible = false;
      }
      return;
    }
    const layout: LongMinimapLayout = computeLongMinimap(
      this.containerWidth, this.containerHeight,
      this.cachedFitWidth, this.cachedFitHeight,
      this.displayedSourceWidth(), this.displayedSourceHeight(),
      this.explicitLong, this.zoomScale, this.panY,
      this.sessionUi.topSafeVp, this.sessionUi.bottomSafeVp
    );
    this.minimapFrame.applyFrame(layout);
    if (layout.visible && Math.abs(this.minimapIndicator.windowTop - layout.windowTop) > 0.25) {
      this.minimapIndicator.windowTop = layout.windowTop;
    }
  }

  /** 120Hz 拖动与惯性滑行专用：零对象分配，仅更新单个 translateY。 */
  private syncMinimapIndicator(): void {
    if (!this.minimapFrame.visible) {
      return;
    }
    const limitY: number = this.cachedLimitY;
    const maxTop: number = Math.max(0, this.minimapFrame.stripHeight - this.minimapFrame.windowHeight);
    const clampedPanY: number = Math.max(-limitY, Math.min(limitY, this.panY));
    const progress: number = limitY > 0 ? Math.max(0, Math.min(1, (limitY - clampedPanY) / (2 * limitY))) : 0;
    const nextTop: number = progress * maxTop;
    if (Math.abs(this.minimapIndicator.windowTop - nextTop) > 0.25) {
      this.minimapIndicator.windowTop = nextTop;
    }
  }

  private syncMinimapOpacity(): void {
    const nextOpacity: number = this.minimapOpacity * this.dismissChromeOpacity;
    if (Math.abs(this.minimapFrame.opacity - nextOpacity) > 0.005) {
      this.minimapFrame.opacity = nextOpacity;
    }
    const nextInteractive: boolean = this.minimapVisible && this.dismissChromeOpacity > 0.5;
    if (this.minimapFrame.interactive !== nextInteractive) {
      this.minimapFrame.interactive = nextInteractive;
    }
  }

  private setMinimapReportedActive(active: boolean): void {
    if (this.minimapReportedActive === active) { return; }
    this.minimapReportedActive = active;
    this.onMinimapActiveChange(this.index, active);
  }

  private clearMinimapHideTimer(): void {
    if (this.minimapHideTimer >= 0) {
      clearTimeout(this.minimapHideTimer);
      this.minimapHideTimer = -1;
    }
  }

  private hideMinimapImmediate(): void {
    this.clearMinimapHideTimer();
    ++this.minimapFadeEpoch;
    this.minimapScrubbing = false;
    this.minimapOpacity = 0;
    this.minimapVisible = false;
    this.syncMinimapOpacity();
    this.setMinimapReportedActive(false);
  }

  private showMinimap(scheduleHide: boolean): void {
    if (!this.canUpdatePage()) { return; }
    if (!longImageMinimapStore.enabled) { return; }
    if (!scheduleHide && this.minimapVisible && this.minimapOpacity >= 0.99 && this.minimapHideTimer < 0) {
      return;
    }
    if (!this.minimapFrame.visible) {
      this.syncMinimapFrame();
    }
    if (!this.minimapFrame.visible) {
      this.hideMinimapImmediate();
      return;
    }
    this.clearMinimapHideTimer();
    ++this.minimapFadeEpoch;
    this.setMinimapReportedActive(true);
    if (!this.minimapVisible || this.minimapOpacity < 0.99) {
      this.minimapVisible = true;
      const duration: number = motionDuration(150);
      if (duration === 0) {
        this.minimapOpacity = 1;
        this.syncMinimapOpacity();
      } else {
        this.getUIContext().animateTo({ duration: duration, curve: Curve.EaseOut }, (): void => {
          this.minimapOpacity = 1;
          this.syncMinimapOpacity();
        });
      }
    }
    if (scheduleHide) {
      this.scheduleMinimapHide();
    }
  }

  private scheduleMinimapHide(): void {
    this.clearMinimapHideTimer();
    if (!this.minimapVisible || this.minimapScrubbing) { return; }
    const epoch: number = ++this.minimapFadeEpoch;
    this.minimapHideTimer = setTimeout((): void => {
      this.minimapHideTimer = -1;
      if (!this.canUpdatePage() || epoch !== this.minimapFadeEpoch || this.minimapScrubbing) { return; }
      this.getUIContext().runScopedTask((): void => {
        if (!this.canUpdatePage() || epoch !== this.minimapFadeEpoch || this.minimapScrubbing) { return; }
        this.setMinimapReportedActive(false);
        const duration: number = motionDuration(240);
        if (duration === 0) {
          this.minimapOpacity = 0;
          this.minimapVisible = false;
          this.syncMinimapOpacity();
          return;
        }
        this.getUIContext().animateTo({
          duration: duration,
          curve: Curve.EaseOut,
          onFinish: (): void => {
            if (!this.canUpdatePage() || epoch !== this.minimapFadeEpoch) { return; }
            this.minimapVisible = false;
            this.syncMinimapOpacity();
          }
        }, (): void => {
          this.minimapOpacity = 0;
          this.syncMinimapOpacity();
        });
      });
    }, MINIMAP_HIDE_DELAY_MS);
  }

  private handleMinimapScrubStart(localY: number): void {
    if (!this.minimapVisible || !this.canUpdatePage()) { return; }
    this.minimapGuardUntil = Date.now() + 450;
    this.stopFlingMotion();
    this.stoppedFlingOnDown = false;
    this.minimapScrubbing = true;
    this.panTouched = true;
    this.showMinimap(false);
    if (this.minimapFrame.visible) {
      const targetPanY: number = minimapScrubPanY(
        localY, this.minimapFrame.stripHeight, this.minimapFrame.windowHeight, this.cachedLimitY);
      this.updatePanState(this.panX, targetPanY);
    }
  }

  private handleMinimapScrubMove(localY: number): void {
    if (!this.minimapVisible || !this.canUpdatePage() || !this.minimapScrubbing) { return; }
    this.minimapGuardUntil = Date.now() + 450;
    if (this.minimapFrame.visible) {
      const targetPanY: number = minimapScrubPanY(
        localY, this.minimapFrame.stripHeight, this.minimapFrame.windowHeight, this.cachedLimitY);
      this.updatePanState(this.panX, targetPanY);
    }
  }

  private handleMinimapScrubEnd(): void {
    this.minimapGuardUntil = Date.now() + 450;
    this.minimapScrubbing = false;
    this.scheduleMinimapHide();
  }

  private stopFlingMotion(): void {
    if (this.flingAnimator !== undefined) {
      this.flingAnimator.cancel();
      this.flingAnimator = undefined;
    }
  }

  private startFlingMotion(vx: number, vy: number): void {
    this.stopFlingMotion();
    if (!this.canUpdatePage() || !this.panAllowed()) { return; }
    const limitX: number = this.cachedLimitX;
    const limitY: number = this.cachedLimitY;
    const overscrolled: boolean = Math.abs(this.panX) > limitX + 0.5 || Math.abs(this.panY) > limitY + 0.5;
    const moveOn: boolean = motionStore.effectiveMode() !== 'off';
    const springOn: boolean = motionStore.effectiveMode() === 'full';
    const axisVx: number = moveOn && limitX > 0.5
      ? Math.max(-VIEWER_MAX_FLING_VELOCITY, Math.min(VIEWER_MAX_FLING_VELOCITY, vx)) : 0;
    const axisVy: number = moveOn && limitY > 0.5
      ? Math.max(-VIEWER_MAX_FLING_VELOCITY, Math.min(VIEWER_MAX_FLING_VELOCITY, vy)) : 0;
    const speed: number = Math.hypot(axisVx, axisVy);
    if (!overscrolled && speed < VIEWER_MIN_FLING_VELOCITY) {
      this.clampOffsets();
      this.scheduleMinimapHide();
      return;
    }
    if (!moveOn && !springOn) {
      this.clampOffsets();
      this.scheduleMinimapHide();
      return;
    }
    this.flingState.panX = this.panX;
    this.flingState.panY = this.panY;
    this.flingState.velocityX = axisVx;
    this.flingState.velocityY = axisVy;
    this.flingState.settled = false;
    this.flingLastMs = Date.now();
    this.showMinimap(false);
    const animator: AnimatorResult = this.getUIContext().createAnimator({
      duration: 10000,
      easing: 'linear',
      delay: 0,
      fill: 'none',
      direction: 'normal',
      iterations: -1,
      begin: 0,
      end: 1
    });
    this.flingAnimator = animator;
    animator.onFrame = (_progress: number): void => {
      if (!this.canUpdatePage() || this.flingAnimator !== animator) { return; }
      const now: number = Date.now();
      const dtSec: number = Math.max(0.001, Math.min(0.05, (now - this.flingLastMs) / 1000));
      this.flingLastMs = now;
      stepFlingMotionInPlace(this.flingState, dtSec, this.cachedLimitX, this.cachedLimitY, springOn);
      this.updatePanState(this.flingState.panX, this.flingState.panY);
      if (this.flingState.settled) {
        this.stopFlingMotion();
        this.clampOffsets();
        this.scheduleMinimapHide();
      }
    };
    animator.play();
  }

  private applyPanOffset(offsetX: number, offsetY: number): void {
    const limitX: number = this.cachedLimitX;
    const limitY: number = this.cachedLimitY;
    const rawX: number = limitX > 0.5 ? this.panBaseX + offsetX : 0;
    const rawY: number = limitY > 0.5 ? this.panBaseY + offsetY : 0;
    let nextX: number = 0;
    let nextY: number = 0;
    if (motionStore.effectiveMode() === 'full') {
      nextX = limitX > 0.5 ? applyEdgeResistance(rawX, limitX, this.containerWidth) : 0;
      nextY = limitY > 0.5 ? applyEdgeResistance(rawY, limitY, this.containerHeight) : 0;
    } else {
      nextX = Math.max(-limitX, Math.min(limitX, rawX));
      nextY = Math.max(-limitY, Math.min(limitY, rawY));
    }
    this.updatePanState(nextX, nextY);
  }

  private resolveReleaseVelocity(eventVelocity: number, trackedVelocity: number, nowMs: number): number {
    // 抬手前手指短暂停顿超过 80ms 时，忽略滞后的采样速度避免误触发滑行。
    if (this.lastPanTimeMs > 0 && nowMs - this.lastPanTimeMs > 80) { return 0; }
    if (Number.isFinite(eventVelocity) && Math.abs(eventVelocity) >= VIEWER_MIN_FLING_VELOCITY) {
      return eventVelocity;
    }
    return Number.isFinite(trackedVelocity) ? trackedVelocity : 0;
  }

  /** 图片比容器高：宽度拟合后纵向溢出，需要靠拖动阅读。 */
  private verticalOverflow(): boolean {
    return this.cachedLimitY > 0.5;
  }

  /** 允许单指拖动：已放大，或者长图在 1× 下本来就比屏幕高。 */
  private panAllowed(): boolean {
    return this.zoomScale > MIN_SCALE || this.verticalOverflow();
  }

  /** 允许上下拖动返回：1× 非溢出且无其他阻塞手势或菜单。 */
  private dismissDragAllowed(): boolean {
    return this.canUpdatePage() && !this.isHoldingPreview() && !this.zoomAnimating &&
      !this.sessionUi.dismissBlocked && !this.minimapBlocked() && !this.pinchBlocked() &&
      this.zoomScale === MIN_SCALE && !this.verticalOverflow();
  }

  private resetDismissDragImmediate(): void {
    ++this.dismissAnimationEpoch;
    this.activePanMode = 0;
    this.dismissDragActive = false;
    this.dismissDragX = 0;
    this.dismissDragY = 0;
    this.dismissDragScale = 1;
    this.dismissRadiusVp = 0;
    this.dismissChromeOpacity = 1;
    this.syncMinimapOpacity();
  }

  private reboundDismissDrag(releaseVelocityY: number = 0): void {
    if (!this.canUpdatePage()) { return; }
    const epoch: number = ++this.dismissAnimationEpoch;
    this.onDismissDragChange(false, 1, 1);
    if (motionConfig.isOff) {
      this.dismissDragActive = false;
      this.dismissDragX = 0;
      this.dismissDragY = 0;
      this.dismissDragScale = 1;
      this.dismissRadiusVp = 0;
      this.dismissChromeOpacity = 1;
      this.syncMinimapOpacity();
      return;
    }
    const onFinish: () => void = (): void => {
      if (!this.canUpdatePage() || epoch !== this.dismissAnimationEpoch) { return; }
      this.dismissDragActive = false;
    };
    if (motionConfig.isSimple) {
      this.getUIContext().animateTo({ duration: 180, curve: Curve.EaseOut, onFinish: onFinish }, (): void => {
        this.dismissDragX = 0;
        this.dismissDragY = 0;
        this.dismissDragScale = 1;
        this.dismissRadiusVp = 0;
        this.dismissChromeOpacity = 1;
        this.syncMinimapOpacity();
      });
      return;
    }
    const dy: number = -this.dismissDragY;
    const denom: number = dy >= 0 ? Math.max(40, dy) : Math.min(-40, dy);
    const safeVy: number = Number.isFinite(releaseVelocityY) ? releaseVelocityY : 0;
    const rawVelocity: number = Math.abs(dy) > 1 ? safeVy / denom : 0;
    const normalizedVelocity: number = Math.max(-14, Math.min(14, rawVelocity));
    this.getUIContext().animateTo({
      curve: motionConfig.springCurve.interpolating(normalizedVelocity),
      onFinish: onFinish
    }, (): void => {
      this.dismissDragX = 0;
      this.dismissDragY = 0;
      this.dismissDragScale = 1;
      this.dismissRadiusVp = 0;
      this.dismissChromeOpacity = 1;
      this.syncMinimapOpacity();
    });
  }

  /** 1× 下的静息位置：长图停在顶部（图片顶对齐屏幕顶），普通图居中。 */
  private restPanY(): number {
    return this.zoomScale === MIN_SCALE && this.verticalOverflow() ? -this.cachedLimitY : 0;
  }

  private isAtRest(): boolean {
    return !this.zoomAnimating && this.zoomScale === MIN_SCALE && this.contentAspectMatchesSource() &&
      Math.abs(this.panX) <= 1 && Math.abs(this.panY - this.restPanY()) <= 1;
  }

  /** 图片加载完、容器尺寸确定后把长图从中间拉到顶部；用户拖过就不再自动回位。 */
  private applyInitialPan(): void {
    if (this.isHoldingPreview() || this.panTouched || this.zoomScale > MIN_SCALE) { return; }
    this.updatePanState(0, this.restPanY());
  }

  private setScale(value: number): void {
    if (!this.canUpdatePage()) { return; }
    const next: number = Math.max(MIN_SCALE, Math.min(this.effectiveMaxScale(), value));
    this.zoomScale = next;
    this.refreshGeometryMetrics();
    if (next === MIN_SCALE) {
      this.updatePanState(0, this.restPanY());
      this.hideMinimapImmediate();
    } else {
      this.clampOffsets();
    }
    this.reportReturnEligibility();
  }

  private reportReturnEligibility(): void {
    if (!this.canUpdatePage()) { return; }
    const eligible: boolean = this.isAtRest();
    if (this.lastReportedEligible === eligible) { return; }
    this.lastReportedEligible = eligible;
    this.onReturnEligibility(this.index, eligible);
  }

  private animateZoom(action: () => void, durationMs: number = ANIMATION_DURATION): void {
    if (!this.canUpdatePage()) { return; }
    const epoch: number = ++this.zoomAnimationEpoch;
    this.zoomAnimating = true;
    this.reportReturnEligibility();
    const duration: number = motionDuration(durationMs);
    if (duration === 0) {
      action();
      this.zoomAnimating = false;
      this.reportReturnEligibility();
      return;
    }
    this.getUIContext().animateTo({
      duration: duration,
      curve: Curve.EaseOut,
      onFinish: (): void => {
        if (!this.canUpdatePage() || epoch !== this.zoomAnimationEpoch) { return; }
        this.zoomAnimating = false;
        this.reportReturnEligibility();
      }
    }, action);
  }

  private settleScale(): void {
    const target: number = Math.max(MIN_SCALE, Math.min(this.effectiveMaxScale(), this.zoomScale));
    const limitX: number = this.offsetLimitXFor(target);
    const limitY: number = this.offsetLimitYFor(target);
    const needPanClamp: boolean = target === MIN_SCALE
      ? (Math.abs(this.panX) > 0.5 || Math.abs(this.panY - this.restPanY()) > 0.5)
      : (Math.abs(this.panX) > limitX + 0.5 || Math.abs(this.panY) > limitY + 0.5);
    if (Math.abs(target - this.zoomScale) < 0.001 && !needPanClamp) {
      this.zoomScale = target;
      this.zoomAnimating = false;
      this.refreshGeometryMetrics();
      this.clampOffsets();
      this.reportReturnEligibility();
      return;
    }
    this.animateZoom(() => {
      this.setScale(target);
      if (target === MIN_SCALE) {
        this.updatePanState(0, this.restPanY());
      }
    });
  }

  /**
   * 1× 状态下退出前把长图拉回顶部以衔接共享退场；已放大时走淡出关闭，无需把画面强行拉回。
   */
  private closeWithTopReset(): void {
    if (!this.canUpdatePage()) { return; }
    this.stopFlingMotion();
    this.hideMinimapImmediate();
    if (this.zoomScale > MIN_SCALE || Math.abs(this.panY - this.restPanY()) <= 1) {
      this.onTapImage();
      return;
    }
    const epoch: number = ++this.zoomAnimationEpoch;
    this.zoomAnimating = true;
    this.reportReturnEligibility();
    this.getUIContext().animateTo({
      duration: ANIMATION_DURATION,
      onFinish: (): void => {
        if (!this.canUpdatePage() || epoch !== this.zoomAnimationEpoch) { return; }
        this.zoomAnimating = false;
        this.reportReturnEligibility();
        this.onTapImage();
      }
    }, (): void => {
      this.updatePanState(0, this.restPanY());
    });
  }

  private toggleDoubleTapZoom(event?: GestureEvent): void {
    if (!this.canUpdatePage()) { return; }
    this.stopFlingMotion();
    this.stoppedFlingOnDown = false;
    const targetScale: number = viewerDoubleTapScale(this.zoomScale, this.containerWidth, this.cachedFitWidth);
    let focalX: number = this.containerWidth / 2;
    let focalY: number = this.containerHeight / 2;
    if (event !== undefined && event.fingerList !== undefined && event.fingerList.length > 0) {
      const finger: FingerInfo = event.fingerList[0];
      if (Number.isFinite(finger.localX) && Number.isFinite(finger.localY)) {
        focalX = finger.localX;
        focalY = finger.localY;
      }
    }
    const target: ViewerTransform = zoomAroundPoint(
      this.containerWidth, this.containerHeight, this.cachedFitWidth, this.cachedFitHeight,
      this.zoomScale, targetScale, this.panX, this.panY, focalX, focalY);
    if (target.scale > MIN_SCALE) {
      this.panTouched = true;
    }
    this.animateZoom(() => {
      this.zoomScale = target.scale;
      this.refreshGeometryMetrics();
      this.updatePanState(target.panX, target.scale === MIN_SCALE ? this.restPanY() : target.panY);
      this.reportReturnEligibility();
    }, DOUBLE_TAP_DURATION);
    if (target.scale > MIN_SCALE) {
      this.showMinimap(true);
    } else {
      this.hideMinimapImmediate();
    }
  }

  private retry(): void {
    if (!this.canUpdatePage()) { return; }
    ++this.imageLoadEpoch;
    this.retryCount += 1;
    this.loadState = ImageLoadState.LOADING;
    this.sourceWidth = 0;
    this.sourceHeight = 0;
    this.refreshGeometryMetrics();
    this.clampOffsets();
    this.reportReturnEligibility();
  }

  private acceptsImageCallback(source: image.PixelMap | string, epoch: number): boolean {
    return this.canUpdatePage() && epoch === this.imageLoadEpoch && source === this.displaySource();
  }

  private handleImageComplete(source: image.PixelMap | string, epoch: number, event?: ViewerImageCompleteInfo): void {
    if (!this.acceptsImageCallback(source, epoch) || event === undefined || event.loadingStatus !== 1 ||
      !Number.isFinite(event.width) || !Number.isFinite(event.height) || event.width <= 0 || event.height <= 0) {
      return;
    }
    const width: number = event.width;
    const height: number = event.height;
    // 缓存命中也可能同步回调；离开构建栈，再以 URI/PixelMap 身份和代次确认交接。
    void Promise.resolve().then((): void => {
      if (!this.acceptsImageCallback(source, epoch)) { return; }
      this.getUIContext().runScopedTask((): void => {
        if (!this.acceptsImageCallback(source, epoch)) { return; }
        // 增强图的尺寸不能写进原图口径。
        if (typeof source === 'string') {
          this.sourceWidth = width;
          this.sourceHeight = height;
          this.loadedImageUrl = source;
          this.onImageDecoded(this.index, width, height);
        }
        this.loadState = ImageLoadState.SUCCESS;
        this.refreshGeometryMetrics();
        this.applyInitialPan();
        this.clampOffsets();
        this.reportReturnEligibility();
      });
    });
  }

  private handleImageError(source: image.PixelMap | string, epoch: number): void {
    void Promise.resolve().then((): void => {
      if (!this.acceptsImageCallback(source, epoch)) { return; }
      this.getUIContext().runScopedTask((): void => {
        if (!this.acceptsImageCallback(source, epoch)) { return; }
        this.loadState = ImageLoadState.ERROR;
        this.refreshGeometryMetrics();
        this.clampOffsets();
        this.reportReturnEligibility();
      });
    });
  }

  @Builder
  /** 缩放和平移由外层容器承接，内部 StaticViewerImage 不订阅高频变换，零闭包重建、零属性重刷。 */
  private InteractiveImage() {
    // 顶部对齐：转场中图片比共享框高时，露出的必须是图片顶部。
    Stack({ alignContent: Alignment.Top }) {
      if (this.contentAspectRatio() > 0) {
        Stack() {
          StaticViewerImage({
            imageUrl: this.sourceForLoad(),
            sr: this.sr,
            contentAspectRatio: this.contentAspectRatio(),
            visible: this.primaryImageVisible(),
            loadEpoch: this.imageLoadEpoch,
            onImageComplete: (source: image.PixelMap | string, epoch: number, event?: ViewerImageCompleteInfo): void => {
              this.handleImageComplete(source, epoch, event);
            },
            onImageError: (source: image.PixelMap | string, epoch: number): void => {
              this.handleImageError(source, epoch);
            }
          })
        }
        .width('100%')
        .aspectRatio(this.contentAspectRatio())
        .scale({ x: this.zoomScale, y: this.zoomScale })
        .translate({ x: this.panX, y: this.panY })
      } else {
        Stack() {
          StaticViewerImage({
            imageUrl: this.sourceForLoad(),
            sr: this.sr,
            contentAspectRatio: 0,
            visible: this.primaryImageVisible(),
            loadEpoch: this.imageLoadEpoch,
            onImageComplete: (source: image.PixelMap | string, epoch: number, event?: ViewerImageCompleteInfo): void => {
              this.handleImageComplete(source, epoch, event);
            },
            onImageError: (source: image.PixelMap | string, epoch: number): void => {
              this.handleImageError(source, epoch);
            }
          })
        }
        .width('100%')
        .height('100%')
        .scale({ x: this.zoomScale, y: this.zoomScale })
        .translate({ x: this.panX, y: this.panY })
      }
    }
    .width('100%')
    .height('100%')
  }

  private sharedCropEffect(): TransitionEffect {
    if (this.sharedGeometryId().length === 0) { return TransitionEffect.IDENTITY; }
    if (this.binding.returnId.length > 0) {
      if (!this.binding.returnCropUsable) { return TransitionEffect.IDENTITY; }
      return TransitionEffect.scale({
        x: this.binding.returnCropScale,
        y: this.binding.returnCropScale,
        centerX: this.binding.returnCropCenterX,
        centerY: this.binding.returnCropCenterY
      }).animation({ duration: imageSharedDuration(), curve: Curve.Friction });
    }
    const crop: ImageTransitionCrop | undefined = this.transitionCrop;
    if (crop === undefined || !crop.usable) { return TransitionEffect.IDENTITY; }
    // 与源图片的属性动画共用倍率、锚点、时长和曲线；不缩放加载提示或操作按钮。
    return TransitionEffect.scale({ x: crop.scale, y: crop.scale, centerX: crop.centerX, centerY: crop.centerY })
      .animation({ duration: imageSharedDuration(), curve: Curve.Friction });
  }

  @Builder
  private PictureContent() {
    if (this.hasSeparateTransitionPreview()) {
      Image(this.previewBackdrop())
        .width('100%')
        .height('100%')
        .objectFit(ImageFit.Contain)
        .opacity(this.transitionPreviewVisible() ? 1 : 0)
    }
    this.InteractiveImage()
  }

  @Builder
  private LoadOverlay() {
    if (this.loadState === ImageLoadState.LOADING) {
      LoadingProgress()
        .width(36)
        .height(36)
        .color('#E6FFFFFF')
        .transition(imageFadeTransition())
    } else if (this.loadState === ImageLoadState.ERROR) {
      Column({ space: 12 }) {
        Text('图片加载失败')
          .fontSize(15)
          .fontColor('#E6FFFFFF')
        Button('点击重试', { type: ButtonType.Capsule, stateEffect: true })
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor(Color.White)
          .backgroundColor(AppTheme.MEDIA_ACCENT)
          .height(34)
          .padding({ left: 18, right: 18 })
          .onClick(() => {
            this.retry();
          })
      }
      .padding({ left: 22, right: 22, top: 16, bottom: 16 })
      .borderRadius(14)
      .backgroundColor('#B31C1C1E')
      .border({ width: 0.6, color: '#2EFFFFFF' })
      .transition(imageFadeTransition())
    }
  }

  build() {
    Stack() {
      // 全屏负责手势、提示和视口裁切；共享节点只包图片本身。
      Stack() {
        Stack() {
          Stack() {
            // 开场和重绑定返回共用稳定子树，切换 crop 只更新参数，不重新解码图片。
            Stack() { this.PictureContent() }
              .width('100%').height('100%')
              .transition(this.sharedCropEffect())
          }
          .width(this.imageFrameWidth())
          .height(this.imageFrameHeight())
          .borderRadius(this.dismissRadiusVp)
          .translate({ x: this.dismissDragX, y: this.dismissDragY })
          .scale({ x: this.dismissDragScale, y: this.dismissDragScale })
          .geometryTransition(this.sharedGeometryId())
          // 保持比例、贴左上：共享框在转场里宽高各自插值，RESIZE_FILL 会把画面拉伸，
          // 侧边空白处就会出现"被裁过的图"，动画结束后才消失。
          .renderFit(RenderFit.TOP_LEFT)
          .clip(this.imageFrameClipped())
          .transition(this.imageContentTransition())
        }
        .width('100%').height('100%')
        // 子层只处理严格单指拖动；双指缩放走父层 parallelGesture，避免单指 Pan 抢占双指捏合。
        .onTouch((event: TouchEvent): void => {
          this.updateActiveTouchCount(event);
          if (event.type === TouchType.Down && this.activeTouchCount === 1) {
            if (this.flingAnimator !== undefined) {
              this.stopFlingMotion();
              this.stoppedFlingOnDown = true;
              this.showMinimap(true);
            } else {
              this.stoppedFlingOnDown = false;
            }
          }
        })
        .gesture(
          PanGesture({
            fingers: 1,
            distance: 3,
            // 1× 下只吃纵向拖动（长图滚动或上下拖动返回），横向留给 Swiper 翻页；放大后两个方向都归图片。
            direction: this.zoomScale > MIN_SCALE ? PanDirection.All : PanDirection.Vertical
          })
            .tag('image-zoom-pan')
            .onActionStart((event: GestureEvent) => {
              const fingers: number = event.fingerList !== undefined ? event.fingerList.length : 1;
              if (!this.canUpdatePage() || this.minimapBlocked() || this.pinchBlocked() || fingers >= 2) {
                this.activePanMode = 0;
                return;
              }
              this.stopFlingMotion();
              this.stoppedFlingOnDown = false;
              if (this.panAllowed()) {
                this.activePanMode = 1;
                this.panTouched = true;
                this.panBaseX = this.panX;
                this.panBaseY = this.panY;
                this.lastPanOffsetX = event.offsetX;
                this.lastPanOffsetY = event.offsetY;
                this.lastPanTimeMs = Date.now();
                this.trackedVelocityX = 0;
                this.trackedVelocityY = 0;
                // 首帧即应用位移，消除放大平移与长图滚动起手“慢半拍”。
                this.applyPanOffset(event.offsetX, event.offsetY);
                this.showMinimap(false);
              } else if (this.dismissDragAllowed()) {
                this.activePanMode = 2;
                ++this.dismissAnimationEpoch;
                this.dismissDragActive = true;
                // 首帧即应用位移、缩放与跟手圆角，消除上下拖动关闭“慢半拍”。
                const frame: DismissDragFrame = evaluateDismissDrag(event.offsetX, event.offsetY, this.containerHeight);
                this.dismissDragX = frame.translateX;
                this.dismissDragY = frame.translateY;
                this.dismissDragScale = frame.scale;
                this.dismissRadiusVp = dismissCornerRadius(frame.progress, DISMISS_SOURCE_RADIUS);
                this.dismissChromeOpacity = frame.chromeOpacity;
                this.syncMinimapOpacity();
                this.onDismissDragChange(true, frame.backdropOpacity, frame.chromeOpacity);
              } else {
                this.activePanMode = 0;
              }
            })
            .onActionUpdate((event: GestureEvent) => {
              if (!this.canUpdatePage()) {
                this.activePanMode = 0;
                return;
              }
              const fingers: number = event.fingerList !== undefined ? event.fingerList.length : 1;
              if (this.pinchBlocked() || fingers >= 2) {
                if (this.activePanMode === 2 && this.dismissDragActive) {
                  this.resetDismissDragImmediate();
                  this.onDismissDragChange(false, 1, 1);
                }
                this.activePanMode = 0;
                return;
              }
              if (this.activePanMode === 1 && this.panAllowed()) {
                const nowMs: number = Date.now();
                const dtMs: number = nowMs - this.lastPanTimeMs;
                if (dtMs >= 2) {
                  const instVx: number = Math.max(-VIEWER_MAX_FLING_VELOCITY,
                    Math.min(VIEWER_MAX_FLING_VELOCITY, (event.offsetX - this.lastPanOffsetX) * 1000 / dtMs));
                  const instVy: number = Math.max(-VIEWER_MAX_FLING_VELOCITY,
                    Math.min(VIEWER_MAX_FLING_VELOCITY, (event.offsetY - this.lastPanOffsetY) * 1000 / dtMs));
                  this.trackedVelocityX = this.trackedVelocityX * 0.35 + instVx * 0.65;
                  this.trackedVelocityY = this.trackedVelocityY * 0.35 + instVy * 0.65;
                  this.lastPanOffsetX = event.offsetX;
                  this.lastPanOffsetY = event.offsetY;
                  this.lastPanTimeMs = nowMs;
                }
                this.applyPanOffset(event.offsetX, event.offsetY);
                this.showMinimap(false);
              } else if (this.activePanMode === 2 && this.dismissDragActive) {
                const frame: DismissDragFrame = evaluateDismissDrag(event.offsetX, event.offsetY, this.containerHeight);
                this.dismissDragX = frame.translateX;
                this.dismissDragY = frame.translateY;
                this.dismissDragScale = frame.scale;
                this.dismissRadiusVp = dismissCornerRadius(frame.progress, DISMISS_SOURCE_RADIUS);
                this.dismissChromeOpacity = frame.chromeOpacity;
                this.syncMinimapOpacity();
                this.onDismissDragChange(true, frame.backdropOpacity, frame.chromeOpacity);
              }
            })
            .onActionEnd((event: GestureEvent) => {
              const mode: number = this.activePanMode;
              this.activePanMode = 0;
              if (mode === 1) {
                if (this.canUpdatePage() && !this.pinchBlocked()) {
                  const nowMs: number = Date.now();
                  const vx: number = this.resolveReleaseVelocity(event.velocityX, this.trackedVelocityX, nowMs);
                  const vy: number = this.resolveReleaseVelocity(event.velocityY, this.trackedVelocityY, nowMs);
                  this.startFlingMotion(vx, vy);
                }
              } else if (mode === 2 && this.dismissDragActive) {
                if (this.canUpdatePage() && !this.pinchBlocked() &&
                  shouldDismissDrag(event.offsetY, event.velocityY, this.containerHeight)) {
                  this.onDismissCommit((): void => { this.resetDismissDragImmediate(); });
                } else {
                  this.reboundDismissDrag(event.velocityY);
                }
              }
            })
            .onActionCancel(() => {
              const mode: number = this.activePanMode;
              this.activePanMode = 0;
              if (mode === 1) {
                if (this.canUpdatePage() && !this.pinchBlocked()) { this.startFlingMotion(0, 0); }
              } else if (mode === 2 && this.dismissDragActive) {
                this.reboundDismissDrag();
              }
            })
        )
        .onGestureJudgeBegin((info: GestureInfo, event: BaseGestureEvent): GestureJudgeResult => {
          if (info.tag !== 'image-zoom-pan') { return GestureJudgeResult.CONTINUE; }
          const multiFinger: boolean = this.pinchBlocked() ||
            (event.fingerList !== undefined && event.fingerList.length >= 2);
          if (multiFinger || this.minimapBlocked() || (!this.panAllowed() && !this.dismissDragAllowed())) {
            return GestureJudgeResult.REJECT;
          }
          const pan: PanGestureEvent = event as PanGestureEvent;
          if (shouldYieldHorizontalSwipe(
            this.zoomScale, this.panX, this.cachedLimitX,
            pan.offsetX, pan.offsetY, pan.velocityX, pan.velocityY)) {
            return GestureJudgeResult.REJECT;
          }
          return GestureJudgeResult.CONTINUE;
        })
        this.LoadOverlay()
      }
      .width('100%').height('100%')
      .clip(true)
      .onAreaChange((_old: Area, area: Area): void => {
        if (!this.canUpdatePage()) { return; }
        const nextW: number = Number(area.width);
        const nextH: number = Number(area.height);
        if (Math.abs(nextW - this.containerWidth) <= 0.25 && Math.abs(nextH - this.containerHeight) <= 0.25) {
          return;
        }
        this.containerWidth = nextW;
        this.containerHeight = nextH;
        this.refreshGeometryMetrics();
        this.applyInitialPan();
        this.clampOffsets();
      })
      .parallelGesture(
        PinchGesture({ fingers: 2, distance: 2 })
          .onActionStart((event: GestureEvent) => {
            if (!this.canUpdatePage() || this.isHoldingPreview()) { return; }
            this.stopFlingMotion();
            this.stoppedFlingOnDown = false;
            this.pinchActive = true;
            this.syncMultiTouchState();
            if (this.activePanMode === 2 || this.dismissDragActive) {
              this.resetDismissDragImmediate();
              this.onDismissDragChange(false, 1, 1);
            }
            this.activePanMode = 0;
            ++this.zoomAnimationEpoch;
            this.zoomAnimating = true;
            this.reportReturnEligibility();
            this.pinchBase = this.zoomScale;
            this.pinchBasePanX = this.panX;
            this.pinchBasePanY = this.panY;
            this.pinchStartCenterX = Number.isFinite(event.pinchCenterX) && event.pinchCenterX > 0
              ? event.pinchCenterX : this.containerWidth / 2;
            this.pinchStartCenterY = Number.isFinite(event.pinchCenterY) && event.pinchCenterY > 0
              ? event.pinchCenterY : this.containerHeight / 2;
          })
          .onActionUpdate((event: GestureEvent) => {
            if (!this.canUpdatePage() || this.isHoldingPreview() || !this.pinchActive) { return; }
            const maxScale: number = this.effectiveMaxScale();
            const rawScale: number = this.pinchBase * event.scale;
            let nextScale: number = rawScale;
            if (motionStore.effectiveMode() === 'full') {
              if (rawScale < MIN_SCALE) {
                nextScale = Math.max(0.75, MIN_SCALE - (MIN_SCALE - rawScale) * 0.45);
              } else if (rawScale > maxScale) {
                nextScale = Math.min(maxScale * 1.18, maxScale + (rawScale - maxScale) * 0.3);
              }
            } else {
              nextScale = Math.max(MIN_SCALE, Math.min(maxScale, rawScale));
            }
            const curX: number = Number.isFinite(event.pinchCenterX) && event.pinchCenterX > 0
              ? event.pinchCenterX : this.pinchStartCenterX;
            const curY: number = Number.isFinite(event.pinchCenterY) && event.pinchCenterY > 0
              ? event.pinchCenterY : this.pinchStartCenterY;
            const ratio: number = nextScale / Math.max(0.001, this.pinchBase);
            const dx: number = this.pinchStartCenterX - this.containerWidth / 2;
            const dy: number = this.pinchStartCenterY - this.containerHeight / 2;
            const rawPanX: number = (curX - this.containerWidth / 2) - (dx - this.pinchBasePanX) * ratio;
            const rawPanY: number = (curY - this.containerHeight / 2) - (dy - this.pinchBasePanY) * ratio;
            const limitX: number = this.offsetLimitXFor(nextScale);
            const limitY: number = this.offsetLimitYFor(nextScale);
            this.zoomScale = nextScale;
            this.cachedLimitX = limitX;
            this.cachedLimitY = limitY;
            if (nextScale <= MIN_SCALE) {
              this.updatePanState(0, 0);
              this.syncMinimapFrame();
              this.hideMinimapImmediate();
            } else {
              this.updatePanState(
                Math.max(-limitX, Math.min(limitX, rawPanX)),
                Math.max(-limitY, Math.min(limitY, rawPanY)));
              this.panTouched = true;
              this.syncMinimapFrame();
              this.showMinimap(false);
            }
            this.reportReturnEligibility();
          })
          .onActionEnd(() => {
            this.pinchActive = false;
            this.pinchCooldownUntil = Date.now() + 120;
            this.syncMultiTouchState();
            if (!this.isHoldingPreview()) {
              this.settleScale();
              if (this.zoomScale > MIN_SCALE) {
                this.scheduleMinimapHide();
              } else {
                this.hideMinimapImmediate();
              }
            }
          })
          .onActionCancel(() => {
            this.pinchActive = false;
            this.pinchCooldownUntil = Date.now() + 120;
            this.syncMultiTouchState();
            if (!this.isHoldingPreview()) {
              this.settleScale();
              if (this.zoomScale > MIN_SCALE) {
                this.scheduleMinimapHide();
              } else {
                this.hideMinimapImmediate();
              }
            }
          })
      )
      .gesture(
        GestureGroup(GestureMode.Exclusive,
          LongPressGesture({ duration: 450 })
            .onAction((): void => {
              if (!this.minimapBlocked() && !this.pinchBlocked() && !this.dismissDragActive) { this.onLongPressImage(); }
            }),
          TapGesture({ count: 2 })
            .onAction((event: GestureEvent) => {
              if (!this.isHoldingPreview() && !this.minimapBlocked() && !this.pinchBlocked() && !this.dismissDragActive) {
                this.toggleDoubleTapZoom(event);
              }
            }),
          TapGesture({ count: 1 })
            .onAction(() => {
              if (this.stoppedFlingOnDown) {
                this.stoppedFlingOnDown = false;
                return;
              }
              if (this.canUpdatePage() && !this.sessionUi.dismissBlocked && !this.minimapBlocked() &&
                !this.pinchBlocked() && !this.dismissDragActive) {
                this.closeWithTopReset();
              }
            })
        )
      )
      LongImageMinimapOverlay({
        imageUrl: this.sourceForLoad(),
        frame: this.minimapFrame,
        indicator: this.minimapIndicator,
        onScrubStart: (localY: number): void => { this.handleMinimapScrubStart(localY); },
        onScrubMove: (localY: number): void => { this.handleMinimapScrubMove(localY); },
        onScrubEnd: (): void => { this.handleMinimapScrubEnd(); }
      })
    }
    .width('100%').height('100%')
    .transition(TransitionEffect.IDENTITY)
  }
}

@Component
export struct ImageViewer {
  imageUrl: string = '';
  imageUrls: string[] = [];
  /** 可选多档位图片序列；未传时退回 `imageUrls` / `imageUrl`。 */
  images: ViewerImage[] = [];
  initialIndex: number = 0;
  onBeforeClose: () => void = (): void => {};
  onClose: () => void = (): void => {};

  private viewerPolicy: ImageLoadPolicy = imageLoadStore.currentPolicy();
  /** 打开时一次性规范化的不可变图集，避免 `build()` 中反复构造临时数组与对象。 */
  private resolvedImages: ViewerImage[] = [];
  private pageBindings: ViewerPageBinding[] = [];
  private pageItems: ViewerPageItem[] = [];
  private pageDataSource: ListDataSource<ViewerPageItem> = new ListDataSource<ViewerPageItem>();
  private originRequestedPages: Set<number> = new Set<number>();

  /** 会话级、浮层与底部工具栏状态：非 `@State`，精准下发避免根组件与 Swiper 级联重绘。 */
  private sessionUi: ViewerSessionUiState = new ViewerSessionUiState();
  private overlayState: ViewerOverlayState = new ViewerOverlayState();
  private toolbarState: ViewerToolbarState = new ViewerToolbarState();

  private imageTransition: ImageTransitionSeed = new ImageTransitionSeed();
  private cropReturnEligible: boolean = true;
  private transitionAvailable: boolean = false;
  private transitionAlive: boolean = false;
  private stopTransitionListener: () => void = (): void => {};
  private stopTransitionFinishedListener: () => void = (): void => {};
  private stopReturnPreparation: () => void = (): void => {};
  private returnStates: Map<number, () => ImageReturnPageState> = new Map<number, () => ImageReturnPageState>();
  private returnTargetIndex: number = -1;

  /** 当前选中图片：目标页确定后即同步页码、超分和导出，不等待弹簧尾段。 */
  private currentIndex: number = 0;
  /** 仅回写原生已落定的页，避免目标页状态在动画开始时再次驱动 Swiper。 */
  @State private settledIndex: number = 0;
  @State private totalCount: number = 0;
  private swiperController: SwiperController = new SwiperController();
  private swipeDragging: boolean = false;
  @State private holdTransitionPreview: boolean = false;
  @State private dismissDragging: boolean = false;
  @State private multiTouchActive: boolean = false;
  /** 仅在保存/分享/收藏执行瞬间锁住 Swiper，避免把预取和超分状态带到根组件。 */
  @State private exportBusyActive: boolean = false;
  private pendingDismissReset: (() => void) | null = null;
  private lastPreparedShared: boolean = false;

  /** 已下载的当前图片字节（非状态）；只有保存、分享时才创建导出临时文件。 */
  private exportBytes: Uint8Array | null = null;
  private exportBytesUrl: string = '';
  /** 操作完成后一小段时间内忽略单击关闭 */
  private suppressCloseUntil: number = 0;
  private exportEpoch: number = 0;
  private exportPrefetchTimer: number = -1;
  private emojiManager: SavedEmojiManagerVM = new SavedEmojiManagerVM();

  /** 本次看图会话的超分状态机（打开时建、关闭时 `close()` 释放） */
  private srSession: ImageSuperResolutionSession = new ImageSuperResolutionSession();
  /** 与图片一一对应的状态对象：按 URL 复用，翻页回来仍是同一个对象 */
  private srStates: PageSuperResolutionState[] = [];

  /** 打开看图时抓住的窗口对象：关闭时用它还原状态栏，不再重新取一次（组件已在销毁中） */
  private viewerWindow: window.Window | null = null;
  /** 打开前状态栏是否可见 —— 还原时按这个值走，不无脑点亮 */
  private statusWasVisible: boolean = true;
  /** 本次是否真的成功隐藏过（没隐藏过就不去"还原"） */
  private statusHiddenByViewer: boolean = false;

  aboutToAppear(): void {
    this.viewerPolicy = imageLoadStore.currentPolicy();
    this.originRequestedPages.clear();
    this.resolvedImages = this.resolveInitialViewerImages();
    this.totalCount = this.resolvedImages.length;
    this.currentIndex = this.clampedIndex(this.initialIndex, this.resolvedImages.length);
    this.settledIndex = this.currentIndex;
    this.toolbarState.totalCount = this.totalCount;
    this.toolbarState.currentIndex = this.currentIndex;

    this.imageTransition = takeImageTransition(this.transitionKeyAt(this.currentIndex));
    this.transitionAlive = true;
    this.cropReturnEligible = true;
    this.transitionAvailable = this.imageTransition.id.length > 0 && !this.imageTransition.hasFinished();
    this.holdTransitionPreview = this.imageTransition.isOpening();
    this.sessionUi.holdTransitionPreview = this.holdTransitionPreview;

    this.buildPagesAndSrStates();
    this.syncInitialTransitionId();
    this.refreshOriginButtonLabel();

    const seed: ImageTransitionSeed = this.imageTransition;
    this.stopReturnPreparation = bindImageTransitionReturn(seed, (): ImageTransitionSeed | undefined =>
      this.prepareSharedReturn(), (ready: () => void): void => this.settleBeforeReturn(ready));
    this.stopTransitionListener = seed.bindOpeningFinished((): void => {
      if (!this.canUpdateViewer() || seed !== this.imageTransition) { return; }
      this.getUIContext().runScopedTask((): void => {
        if (this.canUpdateViewer() && seed === this.imageTransition) {
          this.holdTransitionPreview = false;
          this.sessionUi.holdTransitionPreview = false;
        }
      });
    });
    this.stopTransitionFinishedListener = seed.bindFinished((): void => {
      if (!this.canUpdateViewer() || seed !== this.imageTransition) { return; }
      this.getUIContext().runScopedTask((): void => {
        if (this.canUpdateViewer() && seed === this.imageTransition) {
          // 源更换/失效后立即撤销旧配对，退场恢复普通淡化；正常关闭先撤监听。
          this.transitionAvailable = false;
          this.holdTransitionPreview = false;
          this.sessionUi.holdTransitionPreview = false;
          this.syncInitialTransitionId();
        }
      });
    });

    this.initViewportMetricsAndStatusBar();
    void longImageMinimapStore.load(this.hostContext());
    this.scheduleExportForCurrent(false);
  }

  aboutToDisappear(): void {
    this.transitionAlive = false;
    this.clearExportPrefetchTimer();
    this.stopTransitionListener();
    this.stopTransitionFinishedListener();
    this.stopReturnPreparation();
    this.returnStates.clear();
    this.imageTransition.release();
    // 会话结束：使在飞任务失效、清空增强图缓存与临时字节缓存、在安全时机释放分析器
    this.srSession.close();
    ++this.exportEpoch;
    this.exportBytes = null;
    this.exportBytesUrl = '';
    clearImageBytesCache();
    this.emojiManager.dispose();
    this.restoreSystemStatusBar();
  }

  private resolveInitialViewerImages(): ViewerImage[] {
    if (this.images.length > 0) {
      return this.images.slice();
    }
    const urls: string[] = this.imageUrls.length > 0 ? this.imageUrls : (this.imageUrl.length > 0 ? [this.imageUrl] : []);
    const out: ViewerImage[] = [];
    for (let i: number = 0; i < urls.length; i++) {
      const img: ViewerImage = new ViewerImage();
      img.origin = urls[i];
      img.high = urls[i];
      img.thumb = urls[i];
      img.fallback = urls[i];
      out.push(img);
    }
    return out;
  }

  private buildPagesAndSrStates(): void {
    const bindings: ViewerPageBinding[] = [];
    const states: PageSuperResolutionState[] = [];
    const entries: ViewerPageItem[] = [];
    for (let i: number = 0; i < this.resolvedImages.length; i++) {
      const item: ViewerImage = this.resolvedImages[i];
      const url: string = this.displayUrlAt(i);
      const binding: ViewerPageBinding = new ViewerPageBinding();
      binding.imageUrl = url;
      const srState: PageSuperResolutionState = this.srSession.stateFor(url);
      const entry: ViewerPageItem = new ViewerPageItem();
      entry.index = i;
      // key 不能带 currentIndex 或切原图后的显示地址，否则翻页或切原图会重建页面。
      entry.key = `${i}:${item.transitionKey()}`;
      entry.explicitLong = item.isLong;
      entry.binding = binding;
      entry.sessionUi = this.sessionUi;
      entry.sr = srState;
      bindings.push(binding);
      states.push(srState);
      entries.push(entry);
    }
    this.pageBindings = bindings;
    this.srStates = states;
    this.pageItems = entries;
    this.pageDataSource.sync(entries, (entry: ViewerPageItem): string => entry.key);
    if (this.resolvedImages.length > 0) {
      this.srSession.setCurrentKey(this.displayUrlAt(this.currentIndex));
    }
    this.syncToolbarSrStatus();
  }

  private syncInitialTransitionId(): void {
    if (this.initialIndex < 0 || this.initialIndex >= this.pageBindings.length) { return; }
    const nextId: string = this.transitionAvailable && this.currentIndex === this.initialIndex &&
      this.cropReturnEligible ? this.imageTransition.id : '';
    const binding: ViewerPageBinding = this.pageBindings[this.initialIndex];
    if (binding.transitionId !== nextId) {
      binding.transitionId = nextId;
    }
  }

  private syncDismissBlocked(): void {
    const blocked: boolean = this.toolbarState.exportBusy.length > 0;
    if (this.sessionUi.dismissBlocked !== blocked) {
      this.sessionUi.dismissBlocked = blocked;
    }
  }

  private setExportBusy(action: string): void {
    this.toolbarState.exportBusy = action;
    const busy: boolean = action.length > 0;
    if (this.exportBusyActive !== busy) {
      this.exportBusyActive = busy;
    }
    this.syncDismissBlocked();
  }

  /** 合并全会话窗口尺寸、避让区与状态栏隐藏为单次窗口查询，避免多图页重复调用 getLastWindow。 */
  private initViewportMetricsAndStatusBar(): void {
    try {
      const screen: display.Display = display.getDefaultDisplaySync();
      if (screen.width > 0 && screen.height > 0) {
        const ui = this.getUIContext();
        const widthVp: number = ui.px2vp(screen.width);
        const heightVp: number = ui.px2vp(screen.height);
        this.sessionUi.viewportWidth = widthVp;
        this.sessionUi.viewportHeight = heightVp;
        this.overlayState.viewportWidth = widthVp;
        this.overlayState.viewportHeight = heightVp;
      }
    } catch (_) { /* 无同步显示信息时由窗口/布局回调兜底。 */ }
    try {
      const ui = this.getUIContext();
      const context = ui.getHostContext();
      window.getLastWindow(context).then((win: window.Window) => {
        if (!this.transitionAlive) { return; }
        this.viewerWindow = win;
        const rect = win.getWindowProperties().windowRect;
        if (rect.width > 0) {
          const widthVp: number = ui.px2vp(rect.width);
          this.sessionUi.viewportWidth = widthVp;
          this.overlayState.viewportWidth = widthVp;
        }
        if (rect.height > 0) {
          const heightVp: number = ui.px2vp(rect.height);
          this.sessionUi.viewportHeight = heightVp;
          this.overlayState.viewportHeight = heightVp;
        }
        const systemArea: window.AvoidArea = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
        const cutoutArea: window.AvoidArea = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_CUTOUT);
        const topVp: number = ui.px2vp(systemArea.topRect.height);
        const cutoutTopVp: number = ui.px2vp(cutoutArea.topRect.height);
        const effectiveTopVp: number = Math.max(topVp, cutoutTopVp);
        const systemBottom: number = ui.px2vp(systemArea.bottomRect.height);
        const navBottom: number = ui.px2vp(
          win.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR).bottomRect.height);
        const bottomVp: number = Math.max(systemBottom, navBottom);
        this.sessionUi.topSafeVp = effectiveTopVp;
        this.sessionUi.bottomSafeVp = bottomVp;
        this.overlayState.topSafeVp = effectiveTopVp;
        this.overlayState.bottomSafeVp = bottomVp;
        this.statusWasVisible = topVp > 0;
        win.setSpecificSystemBarEnabled('status', false, true).then(() => {
          this.statusHiddenByViewer = true;
        }).catch(() => {
          // 隐藏失败就照旧显示：看图不受影响。
        });
      }).catch(() => {
        // 拿不到窗口对象：保持原样。
      });
    } catch (_) {
      // 不影响预览主体。
    }
  }

  /** 关闭查看器：按打开时的可见性还原状态栏 */
  private restoreSystemStatusBar(): void {
    if (!this.statusHiddenByViewer || this.viewerWindow === null) {
      return;
    }
    this.statusHiddenByViewer = false;
    this.viewerWindow.setSpecificSystemBarEnabled('status', this.statusWasVisible, true)
      .catch(() => {
        // 还原失败不阻断关闭。
      });
  }

  /** 源图失效后仍可翻页；只有查看器离树或开始退场才冻结当前图片状态。 */
  private canUpdateViewer(): boolean {
    return this.transitionAlive && !this.imageTransition.isClosing();
  }

  private setLongMinimapActive(active: boolean): void {
    if (!this.canUpdateViewer() || this.overlayState.longMinimapActive === active) { return; }
    this.overlayState.longMinimapActive = active;
    const duration: number = motionDuration(180);
    if (duration === 0) {
      this.overlayState.minimapMenuOpacity = active ? 0 : 1;
      return;
    }
    this.getUIContext().animateTo({ duration: duration, curve: Curve.EaseOut }, (): void => {
      this.overlayState.minimapMenuOpacity = active ? 0 : 1;
    });
  }

  private setCurrentPage(index: number): void {
    if (!this.canUpdateViewer() || !Number.isInteger(index) || index < 0 ||
      index >= this.resolvedImages.length || index === this.currentIndex) { return; }
    this.currentIndex = index;
    this.toolbarState.currentIndex = index;
    this.multiTouchActive = false;
    this.setLongMinimapActive(false);
    this.imageTransition.setReturnEnabled(index === this.initialIndex && this.cropReturnEligible);
    this.syncInitialTransitionId();
    this.refreshOriginButtonLabel();
    this.syncSrCurrent(index);
    this.scheduleExportForCurrent(false);
  }

  /** 动画结束或被打断时按实际页校准；重复通知不重复预取图片。 */
  private settleCurrentPage(index: number): void {
    if (!this.canUpdateViewer() || !Number.isInteger(index) || index < 0 ||
      index >= this.resolvedImages.length) { return; }
    if (index !== this.currentIndex) { this.detachSharedReturn(); }
    this.swipeDragging = false;
    this.settledIndex = index;
    this.setCurrentPage(index);
  }

  private registerReturnState(index: number, read: () => ImageReturnPageState): () => void {
    this.returnStates.set(index, read);
    return (): void => {
      if (this.returnStates.get(index) === read) { this.returnStates.delete(index); }
    };
  }

  private settleBeforeReturn(ready: () => void): void {
    if (this.swipeDragging) { ready(); return; }
    // 已选定目标页时收完真实翻页动画，再开始回缩；回调可能同步，协调器已先冻结/去重。
    this.swiperController.finishAnimation(ready);
  }

  /** 关闭协调器已冻结页码；在退出动画之前重新配对，不能在动画闭包内临时换 ID。 */
  private prepareSharedReturn(): ImageTransitionSeed | undefined {
    if (!this.transitionAlive) { return undefined; }
    const read: (() => ImageReturnPageState) | undefined = this.returnStates.get(this.currentIndex);
    const state: ImageReturnPageState | undefined = read === undefined ? undefined : read();
    const opening: ImageTransitionSeed = this.imageTransition;
    if (!this.swipeDragging && this.transitionAvailable && this.currentIndex === this.initialIndex &&
      this.cropReturnEligible && !opening.isReturnDetached() && !opening.hasFinished() &&
      state !== undefined && state.atRest) {
      // 未切图沿用原始配对；原图仍在加载时，已显示的开场预览也能正常缩回。
      this.lastPreparedShared = opening.id.length > 0;
      return opening;
    }
    const prepared: ImageTransitionSeed[] = [];
    try {
      this.getUIContext().runScopedTask((): void => {
        // 先注册源。原生按树深度构建，不保证一次 applySync 内源比 Viewer 先登记。
        UIUtils.applySync((): void => {
          this.transitionAvailable = false;
          this.syncInitialTransitionId();
          if (this.returnTargetIndex >= 0 && this.returnTargetIndex < this.pageBindings.length) {
            this.pageBindings[this.returnTargetIndex].returnId = '';
          }
          this.returnTargetIndex = -1;
          if (this.swipeDragging || state === undefined || !state.atRest || !state.ready ||
            opening.gallery === undefined) { return; }
          const target: ImageTransitionTarget | undefined = opening.gallery.prepare(
            this.currentIndex, this.transitionKeyAt(this.currentIndex));
          if (target === undefined) { return; }
          const ratio: number = target.crop?.contentAspectRatio ?? 0;
          if (ratio > 0 && (state.aspectRatio <= 0 ||
            Math.abs(state.aspectRatio - ratio) / Math.max(state.aspectRatio, ratio) > SHARED_ASPECT_TOLERANCE)) {
            target.onReleased?.();
            return;
          }
          const seed: ImageTransitionSeed = target.source.prepareReturn(target);
          if (seed.id.length === 0 || seed.hasFinished()) { seed.cancel(); return; }
          prepared.push(seed);
          seed.expandSource();
        });
        if (prepared.length === 0) { return; }
        const seed: ImageTransitionSeed = prepared[0];
        // 空的零时长事务只提供同步 build/layout 边界，不等待帧、不做可见动画。
        // 先让源成为已登记端，确保后续 follow holder 留在缩略图父节点。
        this.getUIContext().animateTo({ duration: 0 }, (): void => {});
        if (seed.hasFinished()) { prepared.pop(); return; }
        UIUtils.applySync((): void => {
          this.returnTargetIndex = this.currentIndex;
          if (this.currentIndex >= 0 && this.currentIndex < this.pageBindings.length) {
            const targetBinding: ViewerPageBinding = this.pageBindings[this.currentIndex];
            targetBinding.returnCropUsable = seed.crop?.usable ?? false;
            targetBinding.returnCropScale = seed.crop?.scale ?? 1;
            targetBinding.returnCropCenterX = seed.crop?.centerX ?? '50%';
            targetBinding.returnCropCenterY = seed.crop?.centerY ?? '50%';
            targetBinding.returnContentAspectRatio = seed.crop?.contentAspectRatio ?? 0;
            targetBinding.returnId = seed.id;
          }
        });
      });
    } catch (error) {
      for (const seed of prepared) { seed.cancel(); }
      throw new Error(String(error));
    }
    const preparedSeed: ImageTransitionSeed | undefined = prepared.length > 0 ? prepared[0] : undefined;
    this.lastPreparedShared = preparedSeed !== undefined && !preparedSeed.hasFinished() &&
      preparedSeed.id.length > 0 && !preparedSeed.isReturnDetached();
    return preparedSeed;
  }

  private handleDismissDragChange(active: boolean, backdropOpacity: number, chromeOpacity: number): void {
    if (!this.canUpdateViewer()) { return; }
    if (active) {
      if (!this.dismissDragging) {
        this.dismissDragging = true;
      }
      this.overlayState.backdropOpacity = backdropOpacity;
      this.overlayState.chromeOpacity = chromeOpacity;
      return;
    }
    if (this.dismissDragging) {
      this.dismissDragging = false;
    }
    const duration: number = motionDuration(ANIMATION_DURATION);
    if (duration === 0) {
      this.overlayState.backdropOpacity = 1;
      this.overlayState.chromeOpacity = 1;
      return;
    }
    this.getUIContext().animateTo({ duration: duration, curve: Curve.EaseOut }, (): void => {
      this.overlayState.backdropOpacity = 1;
      this.overlayState.chromeOpacity = 1;
    });
  }

  private handleDismissCommit(resetForShared: () => void): void {
    if (!this.canUpdateViewer() || this.toolbarState.exportBusy.length > 0) { return; }
    if (this.dismissDragging) {
      this.dismissDragging = false;
    }
    this.pendingDismissReset = resetForShared;
    this.lastPreparedShared = false;
    closeImageTransition(this.getUIContext(), (): void => {
      // 共享返回时在同帧动画事务内归零拖动偏移，让 geometryTransition 从当前位置直接飞回缩略图；
      // 非共享返回保持当前偏移与缩放原地淡出，不弹回中央。
      if (this.lastPreparedShared && this.pendingDismissReset !== null) {
        this.pendingDismissReset();
      }
      this.pendingDismissReset = null;
      this.onClose();
    }, (): void => {
      this.onBeforeClose();
    });
  }

  /** 浏览期间解除初始配对；关闭时再按当前页注册信息建立自己的返回配对。 */
  private detachSharedReturn(): void {
    if (!this.canUpdateViewer() || !this.transitionAvailable || this.resolvedImages.length < 2) { return; }
    this.getUIContext().runScopedTask((): void => {
      // 源端是 V2 @Local；同步提交解绑，避免快速返回把旧配对带入关闭动画。
      UIUtils.applySync((): void => {
        this.transitionAvailable = false;
        this.syncInitialTransitionId();
        this.imageTransition.detachSharedReturn();
      });
    });
  }

  private syncToolbarSrStatus(): void {
    const index: number = this.currentIndex;
    const nextStatus: number = (index >= 0 && index < this.srStates.length)
      ? this.srStates[index].status : SrStatus.OFF;
    if (this.toolbarState.srStatus !== nextStatus) {
      this.toolbarState.srStatus = nextStatus;
    }
  }

  /** 翻页时同步"当前图"：切走会让在飞任务的**结果作废**（底层仍会跑完） */
  private syncSrCurrent(index: number): void {
    if (index < 0 || index >= this.resolvedImages.length) {
      return;
    }
    this.srSession.setCurrentKey(this.displayUrlAt(index));
    this.syncToolbarSrStatus();
  }

  /** 页组件上报解码尺寸：尺寸不合规的图在点击前就灰显并给出原因 */
  private noteDecoded(index: number, width: number, height: number): void {
    if (index < 0 || index >= this.resolvedImages.length) {
      return;
    }
    this.srSession.noteDecodedSize(this.displayUrlAt(index), width, height);
    if (index === this.currentIndex) {
      this.syncToolbarSrStatus();
    }
  }

  /** 点击底栏内超分图标；提示文案由会话决定，这里只负责原话展示 */
  private async toggleSuperResolution(index: number): Promise<void> {
    if (index < 0 || index >= this.resolvedImages.length) {
      return;
    }
    const url: string = this.displayUrlAt(index);
    hilog.info(EXPORT_DOMAIN, EXPORT_TAG, 'sr toggle index=%{public}d url=%{public}s',
      index, url.slice(0, 60));
    const pending: Promise<SrToggleResult> = this.srSession.toggle(url);
    this.syncToolbarSrStatus();
    const outcome: SrToggleResult = await pending;
    if (!this.transitionAlive) { return; }
    this.syncToolbarSrStatus();
    if (outcome.message.length > 0) {
      this.toast(outcome.message);
    }
  }

  private transitionKeyAt(index: number): string {
    if (index < 0 || index >= this.resolvedImages.length) { return ''; }
    return this.resolvedImages[index].transitionKey();
  }

  private displayUrlAt(index: number): string {
    if (index < 0 || index >= this.resolvedImages.length) { return ''; }
    return viewerSource(this.resolvedImages[index], this.viewerPolicy, this.originRequestedPages.has(index));
  }

  private refreshOriginButtonLabel(): void {
    if (this.currentIndex < 0 || this.currentIndex >= this.resolvedImages.length) {
      this.toolbarState.originLabel = '';
      return;
    }
    const item: ViewerImage = this.resolvedImages[this.currentIndex];
    if (!viewerCanLoadOrigin(item, this.viewerPolicy, this.originRequestedPages.has(this.currentIndex))) {
      this.toolbarState.originLabel = '';
      return;
    }
    this.toolbarState.originLabel = formatOriginBytes(item.originBytes);
  }

  private requestOriginForCurrent(): void {
    const idx: number = this.currentIndex;
    if (idx < 0 || idx >= this.resolvedImages.length || this.originRequestedPages.has(idx)) { return; }
    const oldUrl: string = this.displayUrlAt(idx);
    this.suppressCloseUntil = Date.now() + 700;
    this.originRequestedPages.add(idx);
    const newUrl: string = this.displayUrlAt(idx);
    if (idx < this.pageBindings.length) {
      this.pageBindings[idx].imageUrl = newUrl;
    }
    this.srStates[idx] = this.srSession.rebindKey(oldUrl, newUrl);
    this.refreshOriginButtonLabel();
    this.syncSrCurrent(idx);
    this.scheduleExportForCurrent(false);
  }

  private clampedIndex(index: number, count: number): number {
    if (count <= 0 || index < 0) {
      return 0;
    }
    return index >= count ? count - 1 : index;
  }

  // ───────────────────────── 当前图片准备与导出 ─────────────────────────

  private currentUrl(): string {
    if (this.resolvedImages.length === 0) {
      return this.imageUrl;
    }
    const index: number = this.clampedIndex(this.currentIndex, this.resolvedImages.length);
    return this.displayUrlAt(index);
  }

  private hostContext(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  private clearExportPrefetchTimer(): void {
    if (this.exportPrefetchTimer >= 0) {
      clearTimeout(this.exportPrefetchTimer);
      this.exportPrefetchTimer = -1;
    }
  }

  /**
   * 复用 `ImageDownload.ets` 的会话级 LRU 内存缓存与并发去重调度导出字节准备：
   * - 命中内存缓存则同步就绪，零网络重复请求；
   * - 未命中时延迟 360ms 预取，躲开一镜到底 300ms 入场与连续快速翻页；
   * - 用户提前点击保存/分享/收藏时，由 `ensureExportBytes` 立即合流同一在飞请求。
   */
  private scheduleExportForCurrent(immediate: boolean): void {
    this.clearExportPrefetchTimer();
    const url: string = this.currentUrl();
    const epoch: number = ++this.exportEpoch;
    this.toolbarState.exportError = '';
    const cached: Uint8Array | null = peekCachedImageBytes(url);
    if (cached !== null) {
      this.exportBytes = cached;
      this.exportBytesUrl = url;
      this.toolbarState.exportState = 2;
      return;
    }
    this.exportBytes = null;
    this.exportBytesUrl = '';
    this.toolbarState.exportState = 1;
    if (immediate) {
      void this.prepareExport(url, epoch, false);
      return;
    }
    this.exportPrefetchTimer = setTimeout((): void => {
      this.exportPrefetchTimer = -1;
      if (!this.transitionAlive || epoch !== this.exportEpoch) { return; }
      void this.prepareExport(url, epoch, false);
    }, EXPORT_PREFETCH_DELAY_MS);
  }

  private async prepareExport(url: string, mine: number, notifyFailure: boolean = false): Promise<void> {
    hilog.info(EXPORT_DOMAIN, EXPORT_TAG, 'prepareExport index=%{public}d url=%{public}s',
      this.currentIndex, url.slice(0, 60));
    try {
      const bytes: Uint8Array = await fetchImageBytes(url);
      if (!this.transitionAlive || mine !== this.exportEpoch) { return; }
      this.exportBytes = bytes;
      this.exportBytesUrl = url;
      this.toolbarState.exportState = 2;
      this.toolbarState.exportError = '';
      hilog.info(EXPORT_DOMAIN, EXPORT_TAG, 'prepare ok bytes=%{public}d', bytes.length);
    } catch (err) {
      if (!this.transitionAlive || mine !== this.exportEpoch) { return; }
      this.toolbarState.exportState = 3;
      this.toolbarState.exportError = err instanceof Error ? err.message : String(err);
      // 自动预取失败留在底栏重试胶囊中，只有主动重试失败才弹出原因。
      if (notifyFailure) { this.toast(`图片准备失败：${this.toolbarState.exportError}`); }
      hilog.error(EXPORT_DOMAIN, EXPORT_TAG, 'prepare failed: %{public}s', this.toolbarState.exportError);
    }
  }

  /** 保存/分享/收藏统一取图入口：优先内存缓存，否则直接合流 `fetchImageBytes` 并发去重任务。 */
  private async ensureExportBytes(): Promise<Uint8Array> {
    const url: string = this.currentUrl();
    if (this.exportBytes !== null && this.exportBytesUrl === url) {
      return this.exportBytes;
    }
    const cached: Uint8Array | null = peekCachedImageBytes(url);
    if (cached !== null) {
      this.exportBytes = cached;
      this.exportBytesUrl = url;
      this.toolbarState.exportState = 2;
      this.toolbarState.exportError = '';
      return cached;
    }
    this.clearExportPrefetchTimer();
    const mine: number = ++this.exportEpoch;
    this.toolbarState.exportState = 1;
    this.toolbarState.exportError = '';
    try {
      const bytes: Uint8Array = await fetchImageBytes(url);
      if (this.transitionAlive && mine === this.exportEpoch) {
        this.exportBytes = bytes;
        this.exportBytesUrl = url;
        this.toolbarState.exportState = 2;
        this.toolbarState.exportError = '';
      }
      return bytes;
    } catch (err) {
      if (this.transitionAlive && mine === this.exportEpoch) {
        this.toolbarState.exportState = 3;
        this.toolbarState.exportError = err instanceof Error ? err.message : String(err);
      }
      throw (err instanceof Error ? err : new Error(String(err)));
    }
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message, duration: 2000 });
  }

  /** 保存到相册：安全控件授权成功后复用去重缓存异步落盘并提交到媒体库，不卡主线程。 */
  private async saveToGallery(): Promise<void> {
    if (this.toolbarState.exportBusy.length > 0) { return; }
    const targetUrl: string = this.currentUrl();
    const targetIndex: number = this.currentIndex;
    this.setExportBusy('save');
    try {
      const bytes: Uint8Array = await this.ensureExportBytes();
      if (!this.transitionAlive) { return; }
      const context: common.UIAbilityContext = this.hostContext();
      const uri: string = await writeImageToCacheAsync(context, bytes, imageFileName(targetUrl, targetIndex));
      await saveImageToGallery(context, uri);
      hilog.info(EXPORT_DOMAIN, EXPORT_TAG, 'save ok');
      this.toast('已保存到相册');
      this.suppressCloseUntil = Date.now() + 400;
    } catch (err) {
      hilog.error(EXPORT_DOMAIN, EXPORT_TAG, 'save failed: %{public}s',
        err instanceof Error ? err.message : String(err));
      this.toast(`保存失败：${err instanceof Error ? err.message : String(err)}`);
    } finally {
      this.setExportBusy('');
    }
  }

  private async shareCurrentImage(): Promise<void> {
    if (this.toolbarState.exportBusy.length > 0) { return; }
    const targetUrl: string = this.currentUrl();
    const targetIndex: number = this.currentIndex;
    this.setExportBusy('share');
    try {
      const bytes: Uint8Array = await this.ensureExportBytes();
      if (!this.transitionAlive) { return; }
      const context: common.UIAbilityContext = this.hostContext();
      const fileName: string = imageFileName(targetUrl, targetIndex);
      const uri: string = await writeImageToCacheAsync(context, bytes, fileName);
      await shareImageFile(context, uri, '贴吧图片');
      this.suppressCloseUntil = Date.now() + 400;
    } catch (err) {
      hilog.error(EXPORT_DOMAIN, EXPORT_TAG, 'share image failed: %{public}s',
        err instanceof Error ? err.message : String(err));
      this.toast('暂时无法分享图片，请稍后重试');
    } finally {
      this.setExportBusy('');
    }
  }

  private async collectImage(): Promise<void> {
    if (this.toolbarState.exportBusy.length > 0) { return; }
    this.setExportBusy('emoji');
    let source: image.ImageSource | null = null;
    try {
      const bytes: Uint8Array = await this.ensureExportBytes();
      if (!this.transitionAlive) { return; }
      const exact: ArrayBuffer = bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength) as ArrayBuffer;
      source = image.createImageSource(exact);
      const info: image.ImageInfo = await source.getImageInfo();
      const input: ImageUploadInput = new ImageUploadInput();
      input.bytes = bytes; input.width = info.size.width; input.height = info.size.height;
      input.forCollection = true;
      const added: boolean = await this.emojiManager.addImage(this.hostContext(), input);
      this.toast(added ? '已收藏到表情' : this.emojiManager.error || '未完成收藏，请重试');
      if (added) { this.suppressCloseUntil = Date.now() + 400; }
    } catch (err) {
      this.toast(`收藏失败：${err instanceof Error ? err.message : String(err)}`);
    } finally {
      if (source !== null) { source.release(); }
      this.setExportBusy('');
    }
  }

  private retryExport(): void {
    if ((this.toolbarState.exportState === 3 || this.toolbarState.exportState === 0) &&
      this.toolbarState.exportBusy.length === 0) {
      this.clearExportPrefetchTimer();
      const url: string = this.currentUrl();
      const epoch: number = ++this.exportEpoch;
      this.toolbarState.exportState = 1;
      this.toolbarState.exportError = '';
      this.toast('正在重新准备图片');
      void this.prepareExport(url, epoch, true);
    }
  }

  private toggleToolbarVisibility(): void {
    const nextHidden: boolean = !this.toolbarState.toolbarHidden;
    this.toolbarState.toolbarHidden = nextHidden;
    haptics.tapLight();
    this.suppressCloseUntil = Date.now() + 450;
    if (!nextHidden && (this.toolbarState.exportState === 0 || this.toolbarState.exportState === 3)) {
      this.scheduleExportForCurrent(true);
    }
  }

  // 当前图片的超分仅用于查看；保存、分享始终使用已下载原图。

  build() {
    // `Bottom` 对齐：底部一体化底栏贴底。`Swiper` 自身 100%×100%，不受对齐方式影响。
    Stack({ alignContent: Alignment.Bottom }) {
      // 独立纯黑遮罩层：只订阅 overlayState.backdropOpacity，下拉期间零波及 Swiper。
      ViewerBackdropLayer({ overlayState: this.overlayState })
      if (this.totalCount > 0) {
        Swiper(this.swiperController) {
          LazyForEach(this.pageDataSource, (entry: ViewerPageItem) => {
            ZoomableImagePage({
              index: entry.index,
              isInitialPage: entry.index === this.initialIndex,
              explicitLong: entry.explicitLong,
              transitionPreview: entry.index === this.initialIndex ? this.imageTransition.preview : '',
              transitionCrop: entry.index === this.initialIndex ? this.imageTransition.crop : undefined,
              binding: entry.binding,
              sessionUi: entry.sessionUi,
              sr: entry.sr,
              canUpdateSession: (): boolean => this.canUpdateViewer(),
              onRegisterReturnState: (pageIndex: number, read: () => ImageReturnPageState): (() => void) =>
                this.registerReturnState(pageIndex, read),
              onReturnEligibility: (pageIndex: number, eligible: boolean): void => {
                if (!this.canUpdateViewer() || pageIndex !== this.initialIndex || this.imageTransition.crop === undefined) {
                  return;
                }
                this.cropReturnEligible = eligible;
                this.imageTransition.setReturnEnabled(eligible && this.currentIndex === this.initialIndex);
                this.syncInitialTransitionId();
              },
              onImageDecoded: (decoded: number, width: number, height: number): void => {
                if (this.canUpdateViewer()) { this.noteDecoded(decoded, width, height); }
              },
              onLongPressImage: (): void => {
                if (this.canUpdateViewer() && this.toolbarState.toolbarHidden) {
                  this.toggleToolbarVisibility();
                }
              },
              onTapImage: (): void => {
                // 操作完成后的短时间内忽略冒泡单击，避免误关查看器
                if (this.toolbarState.exportBusy.length > 0 || Date.now() < this.suppressCloseUntil) {
                  return;
                }
                closeImageTransition(this.getUIContext(), (): void => { this.onClose(); },
                  (): void => { this.onBeforeClose(); });
              },
              onMinimapActiveChange: (pageIndex: number, active: boolean): void => {
                if (this.canUpdateViewer() && pageIndex === this.currentIndex) {
                  this.setLongMinimapActive(active);
                }
              },
              onMultiTouchChange: (active: boolean): void => {
                if (this.canUpdateViewer() && this.multiTouchActive !== active) {
                  this.multiTouchActive = active;
                }
              },
              onDismissDragChange: (active: boolean, backdropOpacity: number, chromeOpacity: number): void => {
                this.handleDismissDragChange(active, backdropOpacity, chromeOpacity);
              },
              onDismissCommit: (resetForShared: () => void): void => {
                this.handleDismissCommit(resetForShared);
              }
            })
          }, (entry: ViewerPageItem): string => entry.key)
        }
        .index(this.settledIndex)
        .cachedCount(this.totalCount > 1 ? 1 : 0)
        .itemSpace(12)
        .indicator(false)
        .disableSwipe(this.exportBusyActive || this.holdTransitionPreview || this.dismissDragging || this.multiTouchActive)
        .loop(false)
        .effectMode(motionEdgeEffect())
        .duration(motionDuration(280, 180))
        .curve(motionConfig.isFull ? motionConfig.springCurve.responsive() : motionSwiperCurve())
        .onGestureSwipe((_index: number, _event: SwiperAnimationEvent): void => {
          if (!this.canUpdateViewer()) { return; }
          if (!this.swipeDragging) {
            this.swipeDragging = true;
            this.detachSharedReturn();
          }
        })
        .onAnimationStart((index: number, targetIndex: number, _event: SwiperAnimationEvent): void => {
          if (!this.canUpdateViewer() || !Number.isInteger(targetIndex) || targetIndex < 0 ||
            targetIndex >= this.resolvedImages.length) { return; }
          this.swipeDragging = false;
          if (index !== targetIndex) { this.detachSharedReturn(); }
          this.setCurrentPage(targetIndex);
        })
        .onAnimationEnd((index: number, _event: SwiperAnimationEvent): void => {
          this.settleCurrentPage(index);
        })
        .onChange((index: number) => {
          // 无动画切页也走同一入口；关闭时的迟到回调不再改退场画面。
          this.settleCurrentPage(index);
        })
        .width('100%')
        .height('100%')
        .transition(TransitionEffect.IDENTITY)
      }
      // 底部极简暗幕底栏：左下角三角角标控制整栏（含页码）显隐，右侧放置核心圆钮；长图定位条活跃期间自动淡出避让。
      ViewerBottomDock({
        overlayState: this.overlayState,
        toolbarState: this.toolbarState,
        onTouchBar: (): void => {
          this.suppressCloseUntil = Date.now() + 500;
        },
        onRequestOrigin: (): void => {
          this.requestOriginForCurrent();
        },
        onRetryExport: (): void => {
          this.retryExport();
        },
        onSaveClick: (result: SaveButtonOnClickResult): void => {
          if (this.toolbarState.exportBusy.length > 0) {
            this.toast('正在处理，请稍候');
            return;
          }
          if (result !== SaveButtonOnClickResult.SUCCESS) {
            hilog.warn(EXPORT_DOMAIN, EXPORT_TAG, 'save not authorized result=%{public}d', result);
            this.toast('未获得保存授权');
            return;
          }
          void this.saveToGallery();
        },
        onCollectClick: (): void => {
          if (this.toolbarState.exportBusy.length > 0) {
            this.toast('正在处理，请稍候');
            return;
          }
          void this.collectImage();
        },
        onShareClick: (): void => {
          if (this.toolbarState.exportBusy.length > 0) {
            this.toast('正在处理，请稍候');
            return;
          }
          void this.shareCurrentImage();
        },
        onToggleSr: (): void => {
          if (this.toolbarState.exportBusy.length > 0) {
            this.toast('正在处理，请稍候');
            return;
          }
          void this.toggleSuperResolution(this.currentIndex);
        },
        onToggleToolbar: (): void => {
          this.toggleToolbarVisibility();
        }
      })
    }
    .width('100%')
    .height('100%')
    .onAreaChange((_old: Area, area: Area): void => {
      if (!this.canUpdateViewer()) { return; }
      const nextW: number = Number(area.width);
      const nextH: number = Number(area.height);
      if (nextW > 0 && Math.abs(this.sessionUi.viewportWidth - nextW) > 0.25) {
        this.sessionUi.viewportWidth = nextW;
        this.overlayState.viewportWidth = nextW;
      }
      if (nextH > 0 && Math.abs(this.sessionUi.viewportHeight - nextH) > 0.25) {
        this.sessionUi.viewportHeight = nextH;
        this.overlayState.viewportHeight = nextH;
      }
    })
    // 留住整棵退场子树直到共享几何与黑底淡化结束，避免只剩下列表内的源图在缩回。
    .transition(imageLayerRetentionTransition())
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    .onKeyEvent((event: KeyEvent): boolean => {
      // 保留但不生效：这个 `Stack` 不持有焦点、收不到按键；真正拦返回键的是宿主（查看器是页面上的浮层）。
      if (event.keyCode === KeyCode.KEYCODE_BACK) {
        closeImageTransition(this.getUIContext(), (): void => { this.onClose(); },
          (): void => { this.onBeforeClose(); });
        return true;
      }
      return false;
    })
  }
}
