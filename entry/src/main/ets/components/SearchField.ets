/** 全站搜索胶囊：共用内容、字号适配和沉浸光感，最小高度由宿主指定。 */
import { LengthMetrics } from '@kit.ArkUI';
import { fontScaleStore } from '../common/appearance/FontSizeScaleStore';
import { fontSizeScaleOf } from '../common/appearance/FontSizeScale';
import { searchFieldHeight } from '../common/appearance/UiLayout';
import { MaterialTabs } from './MaterialTabs';
import { AppTheme } from '../theme/Theme';
import { visualThemeStore } from '../common/appearance/VisualThemeStore';
import { MaterialSlot } from '../common/material/MaterialConfig';
import { materialManager } from '../common/material/MaterialManager';

export const SEARCH_FIELD_HEIGHT: number = 32;

@ComponentV2
export struct SearchField {
  @Param inputId: string = 'search-field-input';
  @Param text: string = '';
  @Param placeholder: string = '搜索';
  @Param editable: boolean = true;
  /** 非空时在搜索框内嵌吧范围胶囊（如「显卡吧 ×」），点击可清除范围。 */
  @Param scopeForum: string = '';
  /** 带返回按钮的独立搜索顶栏使用 40vp；首页保留紧凑高度。 */
  @Param minimumHeight: number = SEARCH_FIELD_HEIGHT;
  @Event onChange: (value: string) => void = (_value: string): void => {};
  @Event onSubmit: () => void = (): void => {};
  @Event onTap: () => void = (): void => {};
  @Event onClearScope: () => void = (): void => {};
  @Local fieldWidth: number = 0;

  private fieldHeight(): number {
    return Math.max(this.minimumHeight,
      searchFieldHeight(fontSizeScaleOf(fontScaleStore.pref, fontScaleStore.systemScale, fontScaleStore.customSize)));
  }

  private scopeChipText(): string {
    const clean: string = this.scopeForum.trim();
    return clean.endsWith('吧') ? clean : `${clean}吧`;
  }

  private hintColor(): ResourceColor {
    return visualThemeStore.isPaper ? AppTheme.SEARCH_HINT : AppTheme.TAB_UNDERLINE_TEXT;
  }

  build() {
    if (materialManager.useArkUI) {
      MaterialTabs({
        slot: MaterialSlot.SEARCH_BAR,
        barHeight: this.fieldHeight(),
        componentMaterial: true,
        barContent: (): void => { this.ArkUIField(); }
      })
        .width('100%')
        .height(this.fieldHeight())
    } else {
      this.CompatibilityField()
    }
  }

  @Builder
  private FieldRowContent() {
    Row({ space: 6 }) {
      SymbolGlyph($r('sys.symbol.magnifyingglass'))
        .fontSize(18).maxFontScale(1)
        .fontColor([this.hintColor()])
        .flexShrink(0)

      if (this.scopeForum.trim().length > 0) {
        Row({ space: 4 }) {
          Text(this.scopeChipText())
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(AppTheme.ACCENT_DARK)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .constraintSize({ maxWidth: 112 })
          SymbolGlyph($r('sys.symbol.xmark'))
            .fontSize(10).maxFontScale(1)
            .fontColor([AppTheme.ACCENT_DARK])
        }
        .padding({ left: 8, right: 6, top: 3, bottom: 3 })
        .borderRadius(12)
        .backgroundColor(AppTheme.ACCENT_LIGHT)
        .alignItems(VerticalAlign.Center)
        .flexShrink(0)
        .accessibilityGroup(true)
        .accessibilityText(`取消在${this.scopeChipText()}内搜索`)
        .id('search-scope-chip')
        .onClick((): void => { this.onClearScope(); })
      }

      if (this.editable) {
        TextInput({ text: this.text, placeholder: this.placeholder })
          .id(this.inputId)
          .fontSize(16)
          .fontColor(AppTheme.TEXT_MAIN)
          .caretColor(AppTheme.ACCENT)
          .selectedBackgroundColor(AppTheme.SELECTION_BACKGROUND)
          .placeholderColor(this.hintColor())
          .placeholderFont({ size: 16 })
          .height(this.fieldHeight())
          .layoutWeight(1)
          .backgroundColor(Color.Transparent)
          .padding(0)
          .focusBox({ strokeWidth: LengthMetrics.vp(0) })
          .enterKeyType(EnterKeyType.Search)
          .onChange((value: string): void => { this.onChange(value); })
          .onSubmit((): void => { this.onSubmit(); })
      } else {
        Text(this.placeholder)
          .fontSize(16)
          .fontColor(this.hintColor())
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
      }

      if (this.editable && this.text.length > 0) {
        Row() {
          SymbolGlyph($r('sys.symbol.xmark_circle_fill'))
            .fontSize(16).maxFontScale(1)
            .fontColor([AppTheme.TEXT_MUTED])
        }
        .width(28)
        .height(28)
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
        .flexShrink(0)
        .accessibilityGroup(true)
        .accessibilityText('清空搜索词')
        .id('search-field-clear')
        .onClick((): void => { this.onChange(''); })
      }
    }
    .width('100%')
    .height(this.fieldHeight())
    .padding({ left: 12, right: this.editable && this.text.length > 0 ? 6 : 12 })
    .alignItems(VerticalAlign.Center)
    .onClick((): void => { if (!this.editable) { this.onTap(); } })
  }

  @Builder
  CompatibilityField() {
    Stack() {
      // 只承载材质，不接受触摸；输入层不放在 tabBar 内，避免 tab 手势截获输入。
      if (this.fieldWidth > 0) {
        MaterialTabs({
          slot: MaterialSlot.SEARCH_BAR,
          barHeight: this.fieldHeight(),
          barWidth: this.fieldWidth
        })
          .width('100%')
          .height(this.fieldHeight())
          .borderRadius(this.fieldHeight() / 2)
          .clip(false)
          .hitTestBehavior(HitTestMode.None)
      }
      this.FieldRowContent()
    }
    .width('100%')
    .height(this.fieldHeight())
    .borderRadius(this.fieldHeight() / 2)
    .onSizeChange((_old: SizeOptions, area: SizeOptions): void => {
      const width: number = Number(area.width);
      if (width > 0 && Math.abs(width - this.fieldWidth) >= 0.5) { this.fieldWidth = width; }
    })
  }

  @Builder
  ArkUIField() {
    Row() {
      this.FieldRowContent()
    }
    .width('100%')
    .height(this.fieldHeight())
    .borderRadius(this.fieldHeight() / 2)
    .backgroundColor(Color.Transparent)
    .systemMaterial(materialManager.officialOf(MaterialSlot.SEARCH_BAR))
  }
}
