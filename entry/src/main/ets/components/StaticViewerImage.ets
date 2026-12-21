/** 静态主图渲染节点：与 120Hz 缩放/平移变换解耦，拖动和惯性滑行期间零属性重刷、零回调闭包分配。 */
import { image } from '@kit.ImageKit';
import { SrStatus } from '../model/ImageSuperResolution';
import { PageSuperResolutionState } from '../viewmodel/ImageSuperResolutionVM';

export interface ViewerImageCompleteInfo {
  width: number;
  height: number;
  loadingStatus: number;
}

@Component
export struct StaticViewerImage {
  @Prop imageUrl: string = '';
  @ObjectLink sr: PageSuperResolutionState;
  @Prop contentAspectRatio: number = 0;
  @Prop visible: boolean = true;
  @Prop loadEpoch: number = 0;
  onImageComplete: (source: image.PixelMap | string, epoch: number, event?: ViewerImageCompleteInfo) => void =
    (): void => {};
  onImageError: (source: image.PixelMap | string, epoch: number) => void = (): void => {};

  private displaySource(): image.PixelMap | string {
    const enhanced: image.PixelMap | null = this.sr.pixelMap;
    if (this.sr.status === SrStatus.ON && enhanced !== null) {
      return enhanced;
    }
    return this.imageUrl;
  }

  private handleComplete(event?: ViewerImageCompleteInfo): void {
    this.onImageComplete(this.displaySource(), this.loadEpoch, event);
  }

  private handleError(): void {
    this.onImageError(this.displaySource(), this.loadEpoch);
  }

  build() {
    if (this.contentAspectRatio > 0) {
      // 图片节点按原图比例排（宽度撑满、高度自己长）：转场中共享框宽高各自插值，
      // 若图片固定 100%×100% 再 Contain，框变宽的那些帧会露出左右空白或拉伸画面。
      Image(this.displaySource())
        .objectFit(ImageFit.Contain)
        .interpolation(ImageInterpolation.High)
        .width('100%')
        .aspectRatio(this.contentAspectRatio)
        .opacity(this.visible ? 1 : 0)
        .onComplete((event?: ViewerImageCompleteInfo): void => { this.handleComplete(event); })
        .onError((): void => { this.handleError(); })
    } else {
      Image(this.displaySource())
        .objectFit(ImageFit.Contain)
        .interpolation(ImageInterpolation.High)
        .width('100%')
        .height('100%')
        .opacity(this.visible ? 1 : 0)
        .onComplete((event?: ViewerImageCompleteInfo): void => { this.handleComplete(event); })
        .onError((): void => { this.handleError(); })
    }
  }
}
