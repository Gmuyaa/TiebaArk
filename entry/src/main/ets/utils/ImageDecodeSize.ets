/**
 * 换算 Image.sourceSize 的解码预算（单位 vp；ArkUI 内部会再乘屏幕 density 转为物理像素）。
 * 不能在此再乘 density，否则会导致二次放大（如 36vp 头像被放大成 553×553px 并触发 CPU resize）。
 */
const SOURCE_SIZE_CACHE_LIMIT: number = 64;
const sourceSizeCache: Map<string, ImageSourceSize> = new Map<string, ImageSourceSize>();

/** 将显示宽高（vp）换算为带清晰度余量的 sourceSize（vp），单边钳制在 [24, 600]。 */
export function pxSourceSize(vpWidth: number, vpHeight: number, scaleFactor: number = 1.25): ImageSourceSize {
  const safeScale: number = Number.isFinite(scaleFactor) && scaleFactor > 0 ? scaleFactor : 1.25;
  const w: number = Math.max(24, Math.min(600, Math.round(Math.max(1, vpWidth) * safeScale)));
  const h: number = Math.max(24, Math.min(600, Math.round(Math.max(1, vpHeight) * safeScale)));
  const key: string = `${w}x${h}`;
  let cached: ImageSourceSize | undefined = sourceSizeCache.get(key);
  if (cached === undefined) {
    if (sourceSizeCache.size >= SOURCE_SIZE_CACHE_LIMIT) {
      sourceSizeCache.clear();
    }
    cached = { width: w, height: h };
    sourceSizeCache.set(key, cached);
  }
  return cached;
}
