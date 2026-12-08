import { DetailTheme } from '../theme/Theme';
import { UIContext } from '@kit.ArkUI';
import { image } from '@kit.ImageKit';

const BADGE_FONT_SIZE: number = 10.5;
const BADGE_RADIUS: number = 4;
const BADGE_HORIZONTAL_PADDING: number = 5;
const BADGE_VERTICAL_PADDING: number = 2;

/** 评论区共用的楼主标签，也是行内标签的唯一渲染来源。 */
@Builder
export function ThreadAuthorBadge() {
  Text('楼主')
    .fontSize(BADGE_FONT_SIZE)
    .fontWeight(FontWeight.Medium)
    .lineHeight('12fp')
    .constraintSize({ minHeight: 16 })
    .fontColor(DetailTheme.AUTHOR_BADGE_TEXT)
    .backgroundColor(DetailTheme.AUTHOR_BADGE_BACKGROUND)
    .borderRadius(BADGE_RADIUS)
    .padding({
      left: BADGE_HORIZONTAL_PADDING, right: BADGE_HORIZONTAL_PADDING,
      top: BADGE_VERTICAL_PADDING, bottom: BADGE_VERTICAL_PADDING
    })
}

/** 按原始像素尺寸嵌入 Text，避免 Span 背景丢失标签上下内边距。 */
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
    // 快照加载期间或失败时保留身份文字，避免楼主身份消失。
    Span('楼主')
      .fontSize(BADGE_FONT_SIZE)
      .fontWeight(FontWeight.Medium)
      .fontColor(DetailTheme.AUTHOR_BADGE_TEXT)
  }
}
