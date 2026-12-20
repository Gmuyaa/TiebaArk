import { CommonModifier } from '@kit.ArkUI';
import { HdsTabs, HdsTabsController } from '@kit.UIDesignKit';
import { materialManager } from '../common/material/MaterialManager';
import { MaterialSlot } from '../common/material/MaterialConfig';

/** 官方悬浮材质承载：优先 ArkUI Tabs，设备不支持时才使用 HDS；不叠加自绘玻璃。 */
@ComponentV2
export struct MaterialTabs {
  @Param slot: MaterialSlot = MaterialSlot.BOTTOM_BAR;
  @Param barHeight: number = 48;
  @Param barWidth: number = 0;
  @Param barSideMargin: number = 0;
  @Param barBottomMargin: number = 0;
  @Param maskColor: ResourceColor = Color.Transparent;
  @Param maskHeight: number = 0;
  @Param barVisible: boolean = true;
  @Param applyShadow: boolean = true;
  /** 宽屏侧边竖向导航栏模式（lg/xl 断点按需启用）。 */
  @Param verticalBar: boolean = false;
  @Param sideBarWidth: number = 80;
  /** 智感握姿水平偏移（vp）：平板/折叠屏下随左右手握持靠边。 */
  @Param barTranslateX: number = 0;
  /** ArkUI 前景组件自行设置材质；TabBar 只提供合法生效区域，不再叠加悬浮面。 */
  @Param componentMaterial: boolean = false;
  @Param controller: TabsController | undefined = undefined;
  @Param fallbackController: HdsTabsController | undefined = undefined;
  @Param animationDuration: number = 0;
  @Param animationCurve: Curve | ICurve | undefined = undefined;
  @Param animationMode: AnimationMode = AnimationMode.CONTENT_FIRST;
  @Param customContentTransition: TabsCustomContentTransitionCallback | undefined = undefined;
  private contentWidth: number = 0;
  private componentBarModifier: CommonModifier = new CommonModifier();
  @Event onChange: (index: number) => void = (_index: number): void => {};
  @Event onTabBarClick: (index: number) => void = (_index: number): void => {};
  @Event onAnimationStart: (index: number, targetIndex: number) => void =
    (_index: number, _targetIndex: number): void => {};
  @Event onAnimationEnd: (index: number) => void = (_index: number): void => {};
  @Event onContentDidScroll: (selectedIndex: number, index: number, position: number, mainAxisLength: number) => void =
    (_selectedIndex: number, _index: number, _position: number, _mainAxisLength: number): void => {};

  aboutToAppear(): void {
    // 放开真正 TabBar 的子节点裁切，阴影无需靠扩大整片承载区来容纳。
    this.componentBarModifier.clip(false);
    this.componentBarModifier.translate({ x: this.barTranslateX });
  }

  @Monitor('barTranslateX')
  private onBarTranslateXChanged(): void {
    this.componentBarModifier.translate({ x: this.barTranslateX });
  }

  @Builder
  EmptyBar() { Row().width('100%').height('100%') }
  @BuilderParam barContent: () => void = this.EmptyBar;

  @Builder
  ComponentBar() {
    if (materialManager.useArkUI && this.componentMaterial) {
      Row() {
        this.barContent()
      }
      .width('100%').height(this.barHeight)
      .justifyContent(FlexAlign.Center).alignItems(VerticalAlign.Center)
      .clip(false)
    } else {
      this.barContent()
    }
  }
  @Builder
  DefaultPage() { TabContent() {}.tabBar(this.ComponentBar) }
  @BuilderParam pages: () => void = this.DefaultPage;

  build() {
    if (materialManager.useArkUI) {
      Stack() {
        Tabs({ controller: this.controller,
          barPosition: this.verticalBar ? BarPosition.Start : BarPosition.End,
          barModifier: (this.componentMaterial || this.barTranslateX !== 0) ? this.componentBarModifier : undefined }) {
          this.pages()
        }
        .vertical(this.verticalBar).barMode(BarMode.Fixed).scrollable(false)
        .animationDuration(this.animationDuration)
        .animationCurve(this.animationCurve ?? Curve.EaseOut)
        .animationMode(this.animationMode)
        .customContentTransition(this.customContentTransition)
        // 不带隐式动画标志：宿主逐帧驱动 barHeight（scale 每帧变），收尾的 collapsed 切换时栏体 alpha 已为 0，
        // 隐式动画会把浮面→贴底的锚点切换也播出来，收起尾巴看起来像"换了个位置接着收"。
        .barHeight(this.verticalBar ? '100%' : (this.barVisible ? this.barHeight : 0))
        .barWidth(this.verticalBar ? (this.barVisible ? this.sideBarWidth : 0) : undefined)
        // 子组件已有官方材质；纯承载 TabBar 不再额外开启整片重叠模糊。
        .barOverlap(!this.componentMaterial && !this.verticalBar)
        .barBackgroundColor(Color.Transparent).barBackgroundBlurStyle(BlurStyle.NONE)
        .backgroundColor(Color.Transparent)
        // 首页过渡结束后才切换 barVisible，撤销浮面以保证后续布局不会重新露出缩小的底栏。
        .barFloatingStyle(this.componentMaterial || !this.barVisible || this.verticalBar ? undefined : {
          barWidth: { smallBarWidth: this.barWidth,
            mediumBarWidth: this.barWidth, largeBarWidth: this.barWidth },
          barSideMargin: this.barSideMargin,
          barBottomMargin: this.barBottomMargin,
          maskColor: this.barVisible ? this.maskColor : Color.Transparent,
          maskHeight: this.barVisible ? this.maskHeight : 0,
          systemMaterial: materialManager.officialOf(this.slot, this.applyShadow)
        })
        .onChange((index: number): void => { this.onChange(index); })
        .onTabBarClick((index: number): void => { this.onTabBarClick(index); })
        .onAnimationStart((index: number, targetIndex: number): void => {
          this.onAnimationStart(index, targetIndex);
        })
        .onAnimationEnd((index: number): void => { this.onAnimationEnd(index); })
        .onContentDidScroll((selectedIndex: number, index: number, position: number, mainAxisLength: number): void => {
          this.onContentDidScroll(selectedIndex, index, position, mainAxisLength);
        })
        // 官方材质按压时会越过布局边界，不能由承载 Tabs 再次裁切。
        .clip(false)
        .width('100%')
        .height('100%')
      }
      .width('100%').height('100%')
      .backgroundColor(Color.Transparent)
      .clip(false)
      .onSizeChange((_old: SizeOptions, area: SizeOptions): void => {
        const width: number = Number(area.width);
        if (width > 0 && Math.abs(width - this.contentWidth) > 0.5) { this.contentWidth = width; }
      })
      // 阴影可以越界，透明承载区不能截走相邻按钮、频道或列表的触摸。
      .onTouchIntercept((event: TouchEvent): HitTestMode => {
        if (!this.componentMaterial || !event.touches || event.touches.length === 0) {
          return HitTestMode.Default;
        }
        // 首次布局回报前使用已知宽度；宽度未知时不让原生材质承载层接走触摸。
        const width: number = this.contentWidth > 0 ? this.contentWidth : this.barWidth;
        if (width <= 0) { return HitTestMode.BLOCK_DESCENDANTS; }
        const touch: TouchObject = event.touches[0];
        // 事件拦截阶段 target.area.width 在真机上为 0，使用布局实测宽度。
        return touch.x < 0 || touch.x > width ||
          touch.y < 0 || touch.y > this.barHeight
          ? HitTestMode.BLOCK_DESCENDANTS : HitTestMode.Default;
      })
    } else {
      HdsTabs({ controller: this.fallbackController, barPosition: BarPosition.End }) {
        this.pages()
      }
      .vertical(false).barMode(BarMode.Fixed).scrollable(false).animationDuration(this.animationDuration)
      .barHeight(this.barVisible ? this.barHeight : 0).barOverlap(true)
      .barBackgroundColor(Color.Transparent).barBackgroundBlurStyle(BlurStyle.NONE)
      .barFloatingStyle({
        barWidth: { smallWidth: this.barVisible ? this.barWidth : 4,
          mediumWidth: this.barVisible ? this.barWidth : 4,
          largeWidth: this.barVisible ? this.barWidth : 4 },
        barSideMargin: this.barSideMargin,
        barBottomMargin: this.barVisible ? this.barBottomMargin : 0,
        gradientMask: { maskColor: this.barVisible ? this.maskColor : Color.Transparent,
          maskHeight: this.barVisible ? this.maskHeight : 0 },
        barOpacity: this.barVisible ? 1 : 0,
        thermoCtrl: true,
        systemMaterialEffect: materialManager.hdsEffectOf(this.slot)
      })
      .onChange((index: number): void => { this.onChange(index); })
      .onAnimationStart((index: number, targetIndex: number): void => {
        this.onAnimationStart(index, targetIndex);
      })
      .clip(false)
      .width('100%').height('100%')
    }
  }
}
