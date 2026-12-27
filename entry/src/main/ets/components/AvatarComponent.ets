/** 圆形头像组件，支持加载占位、失败回退与头像点击。 */
import { AppTheme } from '../theme/Theme';
import { themeModeStore } from '../common/appearance/ThemeModeStore';
import { authSession } from '../auth/AuthSession';
import { avatarTrace, avatarImageLoadFor, AvatarImageLoad } from '../utils/AvatarTrace';
import { ImageLoadStore, imageLoadStore } from '../common/appearance/ImageLoadStore';
import { ImageQuality, avatarVariant, avatarVariantForQuality } from '../model/ImageLoadPolicy';
import { pxSourceSize } from '../utils/ImageDecodeSize';

@ComponentV2
export struct AvatarComponent {
  @Param url: string = '';
  @Param avatarSize: number = 40;
  @Param fallbackName: string = '';
  @Param bgColor: ResourceColor | undefined = undefined;
  /**
   * 仅本人头像传非空（如 `self`）：把图片加载结果打进头像时间线。
   * 默认空串 —— 列表里成百上千个头像不产生任何日志。
   */
  @Param traceTag: string = '';

  @Local imageLoad: ImageLoadStore = imageLoadStore;
  @Local imageFailed: boolean = false;
  @Local private quality: ImageQuality = imageLoadStore.currentPolicy().quality;
  @Local private fallbackToNormal: boolean = false;
  /** 当前展示图在这次加载启动时的归属（捕获后不再跟随全局状态）。 */
  private displayLoad: AvatarImageLoad = new AvatarImageLoad();
  private lastUrl: string = '';
  private lastResolved: string = '';

  @Monitor('url', 'fallbackName', 'imageLoad.revision')
  onUrlChanged(): void {
    const urlChanged: boolean = this.url !== this.lastUrl;
    const nextQuality: ImageQuality = this.imageLoad.currentPolicy().quality;
    if (urlChanged || nextQuality !== this.quality) {
      this.quality = nextQuality;
      this.fallbackToNormal = false;
    }
    const nextResolved: string = this.resolvedUrlValue;
    if (urlChanged || nextResolved !== this.lastResolved || this.imageFailed) {
      this.imageFailed = false;
      this.displayLoad = avatarImageLoadFor(this.url, 0, authSession.avatarRevision);
    }
    this.lastUrl = this.url;
    this.lastResolved = nextResolved;
  }

  aboutToAppear(): void {
    this.lastUrl = '\u0000';
    this.onUrlChanged();
  }

  @Computed
  get resolvedUrlValue(): string {
    if (this.quality === ImageQuality.OFF || this.url.length === 0) {
      return '';
    }
    if (this.fallbackToNormal) {
      return avatarVariant(this.url, false);
    }
    return avatarVariantForQuality(this.url, this.quality);
  }

  /** 只记阶段与捕获到的归属；不写 URL、图片内容或账号标识。 */
  private traceLoad(stage: string, load: AvatarImageLoad): void {
    if (this.traceTag.length === 0) { return; }
    avatarTrace(stage, load.traceId, `tag=${this.traceTag} src=${load.source} rev=${load.revision}`);
  }

  private handleComplete(): void {
    this.traceLoad('image-loaded', this.displayLoad);
  }

  /** 高清/极小头像失败时自动回退普通地址一次。 */
  private handleError(): void {
    const resolved: string = this.resolvedUrlValue;
    const normal: string = avatarVariant(this.url, false);
    if (!this.fallbackToNormal && resolved !== normal) {
      this.fallbackToNormal = true;
      return;
    }
    this.imageFailed = true;
    this.traceLoad('image-error', this.displayLoad);
  }

  build() {
    Stack() {
      Circle()
        .width(this.avatarSize)
        .height(this.avatarSize)
        .fill(this.bgColor ?? AppTheme.AVATAR_BG)

      // 文字回退：URL 为空、关闭自动加载或图片加载失败时显示
      if (this.resolvedUrlValue.length === 0 || this.imageFailed) {
        Text(this.fallbackName.length > 0 ? this.fallbackName.charAt(0) : '?')
          .fontSize(this.avatarSize * 0.42).maxFontScale(1)
          .fontColor(AppTheme.TEXT_MAIN)
          .textAlign(TextAlign.Center)
          .width(this.avatarSize)
          .height(this.avatarSize)
      }

      // 常驻单 Image 就地切换地址，不做 ForEach 销毁重建，也不启用 syncLoad 避免阻塞主线程解码。
      if (this.resolvedUrlValue.length > 0 && !this.imageFailed) {
        Image(this.resolvedUrlValue)
          .width(this.avatarSize)
          .height(this.avatarSize)
          .borderRadius(this.avatarSize / 2)
          .objectFit(ImageFit.Cover)
          .sourceSize(pxSourceSize(this.avatarSize, this.avatarSize))
          .autoResize(true)
          .onComplete((): void => { this.handleComplete(); })
          .onError((): void => { this.handleError(); })
      }
    }
    .width(this.avatarSize)
    .height(this.avatarSize)
    .borderRadius(this.avatarSize / 2)
    .border({ width: 0.5, color: themeModeStore.isDark ? '#1AFFFFFF' : '#12000000' })
    .flexShrink(0)
  }
}
