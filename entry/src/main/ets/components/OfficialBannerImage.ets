/** 官方图文卡的单图封面：按原图宽高比自适应，固定比例会裁掉超宽活动横幅的左右文字。 */

import {
  FeedImageInfo, PREVIEW_LONG_RATIO, feedImageInfo, rememberMeasuredImage
} from '../model/HomeFeedPresentation';

/** 加载前占位比例（宽/高）：官方活动 Banner 多为 2.2 左右的横版。 */
const BANNER_DEFAULT_ASPECT: number = 2.2;
/** 两端限幅：极端竖图会把卡片撑成长条，超宽横幅会把正文挤没。 */
const BANNER_MIN_ASPECT: number = 1.2;
const BANNER_MAX_ASPECT: number = 3.0;

/** `Image.onComplete` 中本组件用到的部分（与信息流图片组件同一口径）。 */
interface BannerImageComplete {
  width: number;
  height: number;
  loadingStatus: number;
}

function clampAspect(ratio: number): number {
  if (!(ratio > 0)) { return BANNER_DEFAULT_ASPECT; }
  return Math.min(BANNER_MAX_ASPECT, Math.max(BANNER_MIN_ASPECT, ratio));
}

/** 实测尺寸已在缓存里时直接换算：列表项复用重建不必等下一次 `onComplete` 才回正。 */
function aspectOfKnownSize(url: string): number {
  const info: FeedImageInfo = feedImageInfo(url);
  return info.width > 0 && info.height > 0 ? clampAspect(info.width / info.height) : 0;
}

@ComponentV2
export struct OfficialBannerImage {
  @Param url: string = '';
  @Param radius: number = 10;
  @Local aspect: number = BANNER_DEFAULT_ASPECT;

  aboutToAppear(): void {
    this.refreshAspect();
  }

  @Monitor('url')
  onUrlChanged(): void {
    this.refreshAspect();
  }

  private refreshAspect(): void {
    const known: number = aspectOfKnownSize(this.url);
    this.aspect = known > 0 ? known : BANNER_DEFAULT_ASPECT;
  }

  /** 迟到回调按 URL 对账：换了图就作废，旧尺寸不能改新图的框。 */
  private completeHandler(src: string): (event?: BannerImageComplete) => void {
    return (event?: BannerImageComplete): void => {
      if (event === undefined || src !== this.url ||
        (event.loadingStatus !== 0 && event.loadingStatus !== 1) ||
        !Number.isFinite(event.width) || !Number.isFinite(event.height) ||
        event.width <= 0 || event.height <= 0) { return; }
      const ratio: number = event.width / event.height;
      rememberMeasuredImage(src, event.width, event.height, ratio < PREVIEW_LONG_RATIO, '');
      const next: number = clampAspect(ratio);
      if (next !== this.aspect) { this.aspect = next; }
    };
  }

  build() {
    Image(this.url)
      .width('100%')
      .aspectRatio(this.aspect)
      .borderRadius(this.radius)
      .objectFit(ImageFit.Cover)
      .accessibilityLevel('no')
      .onComplete(this.completeHandler(this.url))
  }
}
