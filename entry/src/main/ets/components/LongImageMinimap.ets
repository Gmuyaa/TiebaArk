/** 右侧长图缩略图定位条：静态外框与 120Hz 视口滑块分层隔离，滑行期间仅走纯 GPU translateY。 */
import { LongMinimapLayout } from '../model/ImageViewerMotion';

const MINIMAP_HIT_PAD: number = 8;

/** 仅在容器尺寸、图片解码尺寸或缩放倍率变化时更新的静态几何与可见性（V2 属性级追踪）。 */
@ObservedV2
export class LongMinimapFrameState {
  @Trace visible: boolean = false;
  @Trace stripX: number = 0;
  @Trace stripY: number = 0;
  @Trace stripWidth: number = 0;
  @Trace stripHeight: number = 0;
  @Trace windowHeight: number = 0;
  @Trace decodeWidth: number = 0;
  @Trace decodeHeight: number = 0;
  @Trace opacity: number = 0;
  @Trace interactive: boolean = false;

  applyFrame(layout: LongMinimapLayout): void {
    const nextDecodeW: number = layout.visible && layout.stripWidth > 0
      ? Math.max(16, Math.round(layout.stripWidth * 1.5)) : 0;
    const nextDecodeH: number = layout.visible && layout.stripHeight > 0
      ? Math.max(32, Math.round(layout.stripHeight * 1.5)) : 0;
    if (this.visible !== layout.visible) { this.visible = layout.visible; }
    if (Math.abs(this.stripX - layout.stripX) > 0.25) { this.stripX = layout.stripX; }
    if (Math.abs(this.stripY - layout.stripY) > 0.25) { this.stripY = layout.stripY; }
    if (Math.abs(this.stripWidth - layout.stripWidth) > 0.25) { this.stripWidth = layout.stripWidth; }
    if (Math.abs(this.stripHeight - layout.stripHeight) > 0.25) { this.stripHeight = layout.stripHeight; }
    if (Math.abs(this.windowHeight - layout.windowHeight) > 0.25) { this.windowHeight = layout.windowHeight; }
    if (this.decodeWidth !== nextDecodeW) { this.decodeWidth = nextDecodeW; }
    if (this.decodeHeight !== nextDecodeH) { this.decodeHeight = nextDecodeH; }
  }
}

/** 120Hz 高频滑行时唯一变化的偏移状态。 */
@ObservedV2
export class LongMinimapIndicatorState {
  @Trace windowTop: number = 0;
}

/** 高频视口滑块层：整组上下暗色遮罩与白框共享一个 `translateY`，0 Layout 重排。 */
@ComponentV2
struct LongMinimapIndicator {
  @Param stripHeight: number = 0;
  @Param windowHeight: number = 0;
  @Param indicator: LongMinimapIndicatorState = new LongMinimapIndicatorState();

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      // 上方暗色遮罩：固定全高并紧贴视口框上沿，靠外层 clip 裁切
      Row()
        .width('100%')
        .height(this.stripHeight)
        .position({ x: 0, y: -this.stripHeight })
        .backgroundColor('#A6000000')
        .hitTestBehavior(HitTestMode.None)
      // 下方暗色遮罩：固定全高并紧贴视口框下沿
      Row()
        .width('100%')
        .height(this.stripHeight)
        .position({ x: 0, y: this.windowHeight })
        .backgroundColor('#A6000000')
        .hitTestBehavior(HitTestMode.None)
      // 当前视口高亮框
      Row()
        .width('100%')
        .height(this.windowHeight)
        .position({ x: 0, y: 0 })
        .border({ width: 1.5, color: Color.White })
        .borderRadius(3)
        .shadow({ radius: 4, color: '#66000000', offsetX: 0, offsetY: 0 })
        .hitTestBehavior(HitTestMode.None)
    }
    .width('100%')
    .height(this.stripHeight)
    .translate({ y: this.indicator.windowTop })
    .hitTestBehavior(HitTestMode.None)
  }
}

@ComponentV2
export struct LongImageMinimapOverlay {
  @Param imageUrl: string = '';
  @Param frame: LongMinimapFrameState = new LongMinimapFrameState();
  @Param indicator: LongMinimapIndicatorState = new LongMinimapIndicatorState();
  @Param onScrubStart: (localY: number) => void = (_localY: number): void => {};
  @Param onScrubMove: (localY: number) => void = (_localY: number): void => {};
  @Param onScrubEnd: () => void = (): void => {};

  private decodeSize(): ImageSourceSize | undefined {
    if (this.frame.decodeWidth <= 0 || this.frame.decodeHeight <= 0) {
      return undefined;
    }
    return { width: this.frame.decodeWidth, height: this.frame.decodeHeight };
  }

  build() {
    if (this.frame.visible && this.frame.stripWidth > 0 && this.frame.stripHeight > 0) {
      Stack({ alignContent: Alignment.TopStart }) {
        Stack({ alignContent: Alignment.TopStart }) {
          Image(this.imageUrl)
            .width('100%')
            .height('100%')
            .objectFit(ImageFit.Fill)
            .autoResize(true)
            .sourceSize(this.decodeSize())
            .hitTestBehavior(HitTestMode.None)
          LongMinimapIndicator({
            stripHeight: this.frame.stripHeight,
            windowHeight: this.frame.windowHeight,
            indicator: this.indicator
          })
        }
        .width(this.frame.stripWidth)
        .height(this.frame.stripHeight)
        .position({ x: MINIMAP_HIT_PAD, y: MINIMAP_HIT_PAD })
        .backgroundColor('#CC000000')
        .border({ width: 0.6, color: '#40FFFFFF' })
        .borderRadius(6)
        .shadow({ radius: 10, color: '#55000000', offsetX: 0, offsetY: 2 })
        .clip(true)
      }
      .width(this.frame.stripWidth + MINIMAP_HIT_PAD * 2)
      .height(this.frame.stripHeight + MINIMAP_HIT_PAD * 2)
      .position({
        x: this.frame.stripX - MINIMAP_HIT_PAD,
        y: this.frame.stripY - MINIMAP_HIT_PAD
      })
      .opacity(this.frame.opacity)
      .hitTestBehavior(this.frame.interactive ? HitTestMode.Block : HitTestMode.None)
      .onTouch((event: TouchEvent): void => {
        if (!this.frame.interactive) { return; }
        event.stopPropagation();
        const hasTouch: boolean = event.touches !== undefined && event.touches.length > 0;
        const touchY: number = hasTouch ? event.touches[0].y - MINIMAP_HIT_PAD : 0;
        if (event.type === TouchType.Down) {
          this.onScrubStart(touchY);
        } else if (event.type === TouchType.Move) {
          if (hasTouch) { this.onScrubMove(touchY); }
        } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
          this.onScrubEnd();
        }
      })
    }
  }
}
