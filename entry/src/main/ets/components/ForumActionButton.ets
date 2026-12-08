import { AppTheme } from '../theme/Theme';
import { MaterialTabs } from './MaterialTabs';
import { MaterialSlot } from '../common/material/MaterialConfig';
import { materialManager } from '../common/material/MaterialManager';
import { visualThemeStore } from '../common/appearance/VisualThemeStore';
import { VisualTheme } from '../common/appearance/VisualTheme';
import { themeModeStore } from '../common/appearance/ThemeModeStore';
import { fontSizeScaleOf } from '../common/appearance/FontSizeScale';
import { fontScaleStore, FontSizeScaleStore } from '../common/appearance/FontSizeScaleStore';

/** 关注/签到等按钮统一宽度：这类按钮常成对出现在同一行，等宽比贴合文字整齐。72 是「已签到」+ 图标能完整放下的
 *  最小宽度，更长的文案由单行省略兜底。不要再加大 —— 关注列表行内空间有限，超过 72 会把按钮挤出屏幕。 */
const ACTION_WIDTH: number = 72;
const ACTION_HEIGHT: number = 32;
/** 胶囊按钮跟随系统/应用字体缩放的上限：保证大字体下完整包裹文案，同时避免同行双按钮挤出屏幕。 */
const MAX_ACTION_FONT_SCALE: number = 1.45;

/** 签到、关注与回关共用的小型原生玻璃按钮；视觉高度32，触控高度至少44。 */
@ComponentV2
export struct ForumActionButton {
  @Param label: string = '';
  @Param busy: boolean = false;
  @Param disabled: boolean = false;
  @Param completed: boolean = false;
  @Param retry: boolean = false;
  @Param actionSymbol: Resource = $r('sys.symbol.plus');
  /** 图标置于文字右侧（如「切换账号 ⌄」胶囊）。 */
  @Param trailingSymbol: boolean = false;
  /** 常态（非加载/重试/已完成）是否显示前置 actionSymbol 图标。 */
  @Param showActionSymbol: boolean = true;
  /** 按钮宽度，默认 72vp；较长文案可按需指定。 */
  @Param pillWidth: number = ACTION_WIDTH;
  /** 是否挂载官方 ArkUI / HDS 玻璃材质；false 时渲染纯色无玻璃胶囊。 */
  @Param useMaterial: boolean = true;
  @Param accessibilityLabel: string = '';
  /** 布局最小高度。默认 44（视觉 32 + 上下各 6 触控余量）；吧头身份行按几何约束传 32，
   *  触控则用 responseRegion 补回 44，避免牺牲可点区域。 */
  @Param minTouchHeight: number = 44;
  /** 长列表滚动期间暂撤实时沉浸材质，避免同屏十余颗按钮每帧触发 TakeSnapshot 击穿 120Hz 预算；静止态保持完全透明不叠自绘。 */
  @Param deferMaterial: boolean = false;
  @Event onTap: () => void = (): void => {};
  @Local fontSettings: FontSizeScaleStore = fontScaleStore;

  private effectiveFontScale(): number {
    const raw: number = fontSizeScaleOf(
      this.fontSettings.pref, this.fontSettings.systemScale, this.fontSettings.customSize
    );
    if (!Number.isFinite(raw) || raw <= 1) { return 1; }
    return Math.min(raw, MAX_ACTION_FONT_SCALE);
  }

  private scaledWidth(): number {
    const scale: number = this.effectiveFontScale();
    return scale <= 1 ? this.pillWidth : Math.ceil(this.pillWidth * scale);
  }

  private scaledHeight(): number {
    const scale: number = this.effectiveFontScale();
    return scale <= 1 ? ACTION_HEIGHT : Math.ceil(ACTION_HEIGHT * scale);
  }

  private layoutHeight(): number {
    return Math.max(this.minTouchHeight, this.scaledHeight());
  }

  private touchHeight(): number {
    return Math.max(44, this.scaledHeight());
  }

  private foreground(): ResourceColor {
    if (this.completed || this.retry) { return AppTheme.TEXT_SUB; }
    return visualThemeStore.theme !== VisualTheme.CLASSIC && !visualThemeStore.isPaper
      ? AppTheme.ACCENT_DARK : AppTheme.TEXT_MAIN;
  }

  private activate(): void {
    if (!this.busy && !this.disabled) { this.onTap(); }
  }

  private plainFillColor(): ResourceColor {
    if (this.completed || this.retry) { return AppTheme.SURFACE_MUTED; }
    return AppTheme.ACCENT_LIGHT;
  }

  private plainTextColor(): ResourceColor {
    if (this.completed || this.retry) { return AppTheme.TEXT_MUTED; }
    return AppTheme.ACCENT_DARK;
  }

  /** 图标 + 文字。只负责画，不带触摸处理；材质按钮内部直接作为内容使用。 */
  @Builder
  LabelRow() {
    Row({ space: 4 }) {
      if (!this.trailingSymbol) {
        if (this.busy) {
          LoadingProgress().width(12).height(12).color(this.useMaterial ? this.foreground() : this.plainTextColor())
            .accessibilityLevel('no')
        } else if (this.retry || this.completed || this.showActionSymbol) {
          SymbolGlyph(this.retry ? $r('sys.symbol.arrow_clockwise') :
            (this.completed ? $r('sys.symbol.checkmark') : this.actionSymbol))
            .fontSize(12).maxFontScale(MAX_ACTION_FONT_SCALE).fontWeight(FontWeight.Regular)
            .fontColor([this.useMaterial ? this.foreground() : this.plainTextColor()])
            .accessibilityLevel('no')
        }
      }
      Text(this.label).fontSize(13).maxFontScale(MAX_ACTION_FONT_SCALE).fontWeight(FontWeight.Medium)
        .fontColor(this.useMaterial ? this.foreground() : this.plainTextColor())
        .textAlign(TextAlign.Center).maxLines(1)
      if (this.trailingSymbol) {
        if (this.busy) {
          LoadingProgress().width(12).height(12).color(this.useMaterial ? this.foreground() : this.plainTextColor())
            .accessibilityLevel('no')
        } else {
          SymbolGlyph(this.actionSymbol)
            .fontSize(11).maxFontScale(MAX_ACTION_FONT_SCALE).fontWeight(FontWeight.Regular)
            .fontColor([this.useMaterial ? this.foreground() : this.plainTextColor()])
            .accessibilityLevel('no')
        }
      }
    }.width('100%').height('100%')
      .justifyContent(FlexAlign.Center).alignItems(VerticalAlign.Center)
      .padding({ left: 8, right: 8 })
      .borderRadius(this.scaledHeight() / 2)
      .backgroundColor(!this.useMaterial
        ? this.plainFillColor()
        : (this.deferMaterial ? (themeModeStore.isDark ? '#18181A' : '#FCFCFD') : Color.Transparent))
      .border(this.useMaterial && this.deferMaterial ? {
        width: 0.7,
        color: themeModeStore.isDark ? '#2BFFFFFF' : '#18000000'
      } : { width: 0, color: Color.Transparent })
      .accessibilityGroup(true).accessibilityText(this.accessibilityLabel || this.label)
      .accessibilityDescription(this.busy ? '正在处理' : (this.disabled ? '不可操作' : ''))
  }

  @Builder
  MaterialButton() {
    if (materialManager.useArkUI) {
      // 内容放在 Button 内部：图标/文字作为外层覆盖层会挡掉材质中心的指针位置，让按压只有边缘生效。
      Button({ type: ButtonType.Capsule }) {
        this.LabelRow()
      }
      .width(this.scaledWidth()).height(this.scaledHeight()).margin(0).padding(0)
      .backgroundColor(Color.Transparent)
      .systemMaterial(this.deferMaterial ? undefined : materialManager.officialOf(MaterialSlot.FORUM_ACTION_BUTTON))
      .accessibilityLevel('no')
      // 点击必须由按钮自己消费：统一按钮一律关掉点击穿透。
      .onClick((): void => { this.activate(); })
    } else {
      Row() {
        this.LabelRow()
      }
      .width('100%').height('100%')
      .justifyContent(FlexAlign.Center).alignItems(VerticalAlign.Center)
      .hitTestBehavior(HitTestMode.None)
    }
  }

  build() {
    Column() {
      if (this.useMaterial) {
        MaterialTabs({ slot: MaterialSlot.FORUM_ACTION_BUTTON, barWidth: this.scaledWidth(),
          barHeight: this.scaledHeight(), componentMaterial: true,
          barContent: (): void => { this.MaterialButton(); } })
          .width(this.scaledWidth()).height(this.scaledHeight())
          .clip(false)
      } else {
        Row() {
          this.LabelRow()
        }
        .width(this.scaledWidth()).height(this.scaledHeight())
      }
    }
      .constraintSize({ minHeight: this.layoutHeight() }).justifyContent(FlexAlign.Center).flexShrink(0).clip(false)
      // 触控区始终至少按 44vp 算：布局高度被压到 32 时，上下各外扩 (44 − 32) / 2。
      .responseRegion({ x: 0, y: (this.layoutHeight() - this.touchHeight()) / 2, width: '100%', height: this.touchHeight() })
      // 用 onClick 而不是 parallelGesture：并行手势不消费事件，
      // 点关注/签到会继续穿到外层的卡片/封面/行点击上（打开详情、打开大图）。这里放在外层，
      // 是为了让 44vp 触控区里超出 32vp 视觉的那圈也由按钮自己消费；官方材质分支由内部
      // Button 先接走点击，此时本回调不触发，不会重复执行。
      .onClick((): void => { if (!this.useMaterial || !materialManager.useArkUI) { this.activate(); } })
      // 起始于按钮上的拖动不再带动列表滚动：能拖按钮滑屏不合理。
      // 距离取 3vp ≈ 10px，远小于真手指点击时的抖动容忍，所以正常点击仍走 onClick；
      // 一旦拖动超过这个距离就由按钮消费，不再落到后面列表的滚动手势上。
      .gesture(PanGesture({ fingers: 1, direction: PanDirection.All, distance: 3 })
        .onActionStart((): void => {}))
  }
}
