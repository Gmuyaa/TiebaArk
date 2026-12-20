import { UIContext } from '@kit.ArkUI';
import { image } from '@kit.ImageKit';
import {
  ROLE_BADGE_FONT_SIZE_VP, ROLE_BADGE_HEIGHT_VP, ROLE_BADGE_HORIZONTAL_PADDING_VP,
  ROLE_BADGE_RADIUS_VP, RoleBadgeColorToken, RoleBadgeKind, getRoleBadgeToken
} from '../common/appearance/RoleBadgeDesign';
import { themeModeStore } from '../common/appearance/ThemeModeStore';
import { visualThemeStore } from '../common/appearance/VisualThemeStore';

function authorBadgeToken(): RoleBadgeColorToken {
  return getRoleBadgeToken(RoleBadgeKind.THREAD_AUTHOR, themeModeStore.isDark, visualThemeStore.isPaper);
}

/** 评论区共用的楼主标签，也是楼中楼预览行内快照的唯一渲染来源（与 RoleBadge 14vp 实底白字规格一致）。 */
@Builder
export function ThreadAuthorBadge() {
  Row() {
    Text('楼主')
      .fontSize(ROLE_BADGE_FONT_SIZE_VP)
      .maxFontScale(1)
      .fontWeight(FontWeight.Bold)
      .fontColor(authorBadgeToken().textColor)
      .letterSpacing(0.15)
      .maxLines(1)
  }
  .height(ROLE_BADGE_HEIGHT_VP)
  .padding({ left: ROLE_BADGE_HORIZONTAL_PADDING_VP, right: ROLE_BADGE_HORIZONTAL_PADDING_VP })
  .borderRadius(ROLE_BADGE_RADIUS_VP)
  .linearGradient({
    angle: 90,
    colors: [
      [authorBadgeToken().bgStart, 0.0],
      [authorBadgeToken().bgEnd, 1.0]
    ]
  })
  .alignItems(VerticalAlign.Center)
  .flexShrink(0)
  .accessibilityGroup(true)
  .accessibilityText('楼主')
}

/** 按原始像素尺寸嵌入 Text，避免 Span 背景丢失标签上下内边距与圆角实底。 */
export class ThreadAuthorBadgeImage {
  bitmap: image.PixelMap;
  widthVp: number;
  heightVp: number;

  constructor(bitmap: image.PixelMap, widthVp: number, heightVp: number) {
    this.bitmap = bitmap;
    this.widthVp = widthVp;
    this.heightVp = heightVp;
  }
}

let cachedKey: string = '';
let cachedImage: Promise<ThreadAuthorBadgeImage> | undefined = undefined;

/** 相同字体与主题只渲染一次；快照直接使用上面的公共标签。 */
export function loadThreadAuthorBadgeImage(ui: UIContext, key: string,
  builder: CustomBuilder): Promise<ThreadAuthorBadgeImage> {
  if (cachedImage !== undefined && cachedKey === key) {
    return cachedImage;
  }
  cachedKey = key;
  cachedImage = ui.getComponentSnapshot().createFromBuilder(builder, 0, true,
    { waitUntilRenderFinished: true }).then((bitmap: image.PixelMap) => {
    const size = bitmap.getImageInfoSync().size;
    return new ThreadAuthorBadgeImage(bitmap, ui.px2vp(size.width), ui.px2vp(size.height));
  }).catch((err: Error) => {
    if (cachedKey === key) {
      cachedImage = undefined;
    }
    throw err;
  });
  return cachedImage;
}

interface InlineBadgeParams {
  badge: ThreadAuthorBadgeImage | undefined;
}

@Builder
export function ThreadAuthorBadgeInline($$: InlineBadgeParams) {
  Span(' ')
  if ($$.badge !== undefined) {
    ImageSpan($$.badge.bitmap)
      .width($$.badge.widthVp)
      .height($$.badge.heightVp)
      .verticalAlign(ImageSpanAlignment.CENTER)
      .objectFit(ImageFit.Contain)
      .accessibilityText('楼主')
  } else {
    // 快照加载期间或失败时保留身份文字；无底色回退时使用主题主色（避免浅色背景下白字不可见）。
    Span('楼主')
      .fontSize(ROLE_BADGE_FONT_SIZE_VP)
      .fontWeight(FontWeight.Bold)
      .fontColor(authorBadgeToken().bgStart)
  }
}
