/**
 * 长文/长评论正文底部的内联「展开 / 收起」轻量入口。
 * 遵循项目克制点击偏好：无额外底色按压块或弹跳，保持社区阅读流简洁。
 */

import { DetailTheme } from '../theme/Theme';
import { FONT_SCALE_MAX_CHROME } from '../common/appearance/FontSizeScale';
import { haptics } from '../common/appearance/Haptics';

@ComponentV2
export struct CollapseToggleRow {
  @Param expanded: boolean = false;
  @Param expandLabel: string = '展开';
  @Param collapseLabel: string = '收起';
  @Param textSize: number = 13.5;
  @Event onToggle: () => void = (): void => {};

  build() {
    Row({ space: 3 }) {
      Text(this.expanded ? this.collapseLabel : this.expandLabel)
        .fontSize(this.textSize)
        .maxFontScale(FONT_SCALE_MAX_CHROME)
        .fontWeight(FontWeight.Medium)
        .fontColor(DetailTheme.ACCENT_DARK)

      SymbolGlyph(this.expanded ? $r('sys.symbol.chevron_up') : $r('sys.symbol.chevron_down'))
        .fontSize(Math.max(11, this.textSize - 1.5))
        .maxFontScale(1)
        .fontWeight(FontWeight.Medium)
        .fontColor([DetailTheme.ACCENT_DARK])
    }
    .padding({ top: 4, bottom: 4, right: 12 })
    .alignItems(VerticalAlign.Center)
    .accessibilityGroup(true)
    .accessibilityText(this.expanded ? this.collapseLabel : this.expandLabel)
    .onClick((): void => {
      haptics.tapLight();
      this.onToggle();
    })
  }
}
