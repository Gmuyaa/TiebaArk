import { AppTheme } from '../theme/Theme';
import { UiLayout } from '../common/appearance/UiLayout';
import { FONT_SCALE_MAX_CHROME, FONT_SCALE_MAX_DISPLAY } from '../common/appearance/FontSizeScale';
import { GlassBackButton } from './GlassBackButton';
import { GlassCircleButton } from './GlassCircleButton';
import { common } from '@kit.AbilityKit';
import { readStatusBarVp, STATUS_BAR_FALLBACK_VP } from '../utils/SafeArea';

/** 主标签页标题；兼容 HDS 为不同宿主预留或忽略状态栏的两种布局。 */
@ComponentV2
export struct RootPageHeader {
  @Param title: string = '';
  @Param gutter: number = UiLayout.PAGE_GUTTER;
  @BuilderParam actions: () => void = this.emptyActions;
  @BuilderParam titleContent: () => void = this.defaultTitle;
  @Local statusBarH: number = STATUS_BAR_FALLBACK_VP;
  @Local originY: number = 0;
  private measuredOrigin: boolean = false;

  aboutToAppear(): void {
    readStatusBarVp(this.getUIContext().getHostContext() as common.UIAbilityContext)
      .then((height: number): void => { this.statusBarH = height; }).catch(() => {});
  }

  @Builder emptyActions() {}

  @Builder defaultTitle() {
    Text(this.title).fontSize(UiLayout.ROOT_TITLE).maxFontScale(FONT_SCALE_MAX_DISPLAY).fontWeight(FontWeight.Bold)
      .lineHeight('34fp').fontColor(AppTheme.TEXT_MAIN).layoutWeight(1)
  }

  build() {
    Column() {
      Row({ space: 12 }) {
        Row() { this.titleContent() }.layoutWeight(1)
        this.actions()
      }.width('100%').constraintSize({ minHeight: 44 }).alignItems(VerticalAlign.Center)
    }
    .width('100%').padding({ left: this.gutter, right: this.gutter,
      top: Math.max(0, this.statusBarH - this.originY) + 8, bottom: 8 })
    .onAreaChange((_old: Area, area: Area): void => {
      // 只捕获初始宿主起点；我的页滚动不能反过来增加安全区内距。
      if (!this.measuredOrigin) {
        this.measuredOrigin = true;
        this.originY = Number(area.globalPosition.y);
      }
    })
  }
}

/** 页面流内或 HDS titleBar stackBuilder 共用的二级页顶栏。 */
@ComponentV2
export struct PageHeader {
  @Param title: string = '';
  @Param closeLabel: string = '';
  @Param topInset: number = 0;
  @Event onBack: () => void = (): void => {};
  @BuilderParam actions: () => void = this.emptyActions;

  @Builder emptyActions() {}

  build() {
    Row({ space: 10 }) {
      if (this.closeLabel.length > 0) {
        GlassCircleButton({ symbol: $r('sys.symbol.xmark'), iconWeight: FontWeight.Regular,
          accessibilityLabel: this.closeLabel, onTap: (): void => { this.onBack(); } })
      } else {
        GlassBackButton({ onTap: (): void => { this.onBack(); } })
      }
      Text(this.title).fontSize(UiLayout.HEADER_TITLE).maxFontScale(FONT_SCALE_MAX_CHROME).fontWeight(600)
        .lineHeight('22fp').fontColor(AppTheme.TEXT_MAIN).maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
      this.actions()
    }
    .width('100%')
    .height(UiLayout.HEADER_HEIGHT)
    .margin({ top: this.topInset })
    .padding({ left: UiLayout.PAGE_GUTTER, right: UiLayout.PAGE_GUTTER })
    .alignItems(VerticalAlign.Center)
    .clip(false)
  }
}
