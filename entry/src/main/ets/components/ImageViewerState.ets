/** 全屏看图器响应式状态切片：把会话尺寸、单页转场绑定、高频浮层与底部极简暗幕工具栏解耦，避免 Swiper 级联重绘。 */
import { motionConfig, motionDuration } from '../common/appearance/MotionPolicy';
import { superResolutionStore } from '../common/appearance/SuperResolutionStore';
import { SrStatus } from '../model/ImageSuperResolution';
import { AppTheme } from '../theme/Theme';
import { PageSuperResolutionState } from '../viewmodel/ImageSuperResolutionVM';
import { imageFadeTransition } from './ImageTransition';

const DOCK_BUTTON_SIZE: number = 34;
const DOCK_TOUCH_WIDTH: number = 38;
const DOCK_ROW_HEIGHT: number = 40;
const DOCK_ICON_SIZE: number = 22;
const TOGGLE_BADGE_SIZE: number = 32;
const TOGGLE_ICON_SIZE: number = 13;
/** 独立圆钮统一轻透暗底（0x47 > SaveButton 最低 0x1A 阈值，既通透又避免系统强制不透明）。 */
const GLASS_CIRCLE_TINT: string = '#4718181C';
const GLASS_CIRCLE_BORDER: string = '#38FFFFFF';
const GLASS_CIRCLE_SHADOW: string = '#3D000000';

/** 会话级共享几何与门控状态（V1 `@Observed` 供 `ZoomableImagePage` 的 `@ObjectLink` 精准订阅）。 */
@Observed
export class ViewerSessionUiState {
  viewportWidth: number = 0;
  viewportHeight: number = 0;
  topSafeVp: number = 0;
  bottomSafeVp: number = 0;
  holdTransitionPreview: boolean = false;
  dismissBlocked: boolean = false;
}

/**
 * 单页稳定绑定状态：配合 `LazyForEach` + `@ObjectLink`，
 * 切换原图或退出前重绑定共享返回时只精准更新目标页，不重建页面组件也不惊动其他页。
 */
@Observed
export class ViewerPageBinding {
  imageUrl: string = '';
  transitionId: string = '';
  returnId: string = '';
  returnCropUsable: boolean = false;
  returnCropScale: number = 1;
  returnCropCenterX: string = '50%';
  returnCropCenterY: string = '50%';
  returnContentAspectRatio: number = 0;
}

/** 高频视觉浮层状态（V2 `@ObservedV2` + `@Trace`）：下拉拖动时属性级精准刷新黑底与底栏，零波及 `Swiper` 主树。 */
@ObservedV2
export class ViewerOverlayState {
  @Trace backdropOpacity: number = 1;
  @Trace chromeOpacity: number = 1;
  @Trace minimapMenuOpacity: number = 1;
  @Trace longMinimapActive: boolean = false;
  @Trace viewportWidth: number = 0;
  @Trace viewportHeight: number = 0;
  @Trace topSafeVp: number = 0;
  @Trace bottomSafeVp: number = 0;
}

/**
 * 看图底栏状态切片（V2 `@ObservedV2` + `@Trace`）：
 * 翻页、预取就绪、保存/收藏忙碌、超分切换与底栏显隐只在局部浮层刷新，不惊动 `ImageViewer` 根树。
 */
@ObservedV2
export class ViewerToolbarState {
  @Trace currentIndex: number = 0;
  @Trace totalCount: number = 0;
  @Trace originLabel: string = '';
  /** 导出准备状态：0 未开始｜1 准备中｜2 图片字节就绪｜3 失败 */
  @Trace exportState: number = 0;
  @Trace exportError: string = '';
  /** 正在执行的动作名（'' | 'save' | 'emoji' | 'share'） */
  @Trace exportBusy: string = '';
  /** 左下角三角角标控制的整栏显隐（含页码、查看原图、工具钮与底部暗幕） */
  @Trace toolbarHidden: boolean = false;
  @Trace srStatus: number = SrStatus.OFF;
}

/** `Swiper` + `LazyForEach` 的不可变页条目，key 终身稳定不随切原图/翻页变化。 */
export class ViewerPageItem {
  index: number = 0;
  key: string = '';
  explicitLong: boolean = false;
  binding: ViewerPageBinding = new ViewerPageBinding();
  sessionUi: ViewerSessionUiState = new ViewerSessionUiState();
  sr: PageSuperResolutionState = new PageSuperResolutionState();
}

/** 独立纯黑遮罩层：只订阅 `backdropOpacity`，下拉拖动每帧不触发 `ImageViewer` 根重绘。 */
@ComponentV2
export struct ViewerBackdropLayer {
  @Param overlayState: ViewerOverlayState = new ViewerOverlayState();

  build() {
    Stack() {}
      .width('100%')
      .height('100%')
      .backgroundColor(Color.Black)
      .opacity(this.overlayState.backdropOpacity)
      .hitTestBehavior(HitTestMode.None)
      .transition(imageFadeTransition())
  }
}

/**
 * 底部极简暗幕底栏（方案 C · 单模式）：
 * - 左下角常驻原地三角角标（`arrowtriangle_down_fill` / `arrowtriangle_up_fill`），一键控制整条底栏（含页码、查看原图、右侧按钮与渐隐暗幕）显隐；
 * - 展开态左侧展示等宽页码与按需查看原图胶囊，右侧排布紧凑的 40×40 独立高透圆钮（画质增强、收藏表情、保存相册）；
 * - 显隐采用纯底部滑入滑出，避开 `SaveButton` 在父容器做 `OPACITY` 过渡时的系统闪烁。
 */
@ComponentV2
export struct ViewerBottomDock {
  @Param overlayState: ViewerOverlayState = new ViewerOverlayState();
  @Param toolbarState: ViewerToolbarState = new ViewerToolbarState();
  @Event onTouchBar: () => void = (): void => {};
  @Event onRequestOrigin: () => void = (): void => {};
  @Event onRetryExport: () => void = (): void => {};
  @Event onSaveClick: (result: SaveButtonOnClickResult) => void = (_result: SaveButtonOnClickResult): void => {};
  @Event onCollectClick: () => void = (): void => {};
  @Event onShareClick: () => void = (): void => {};
  @Event onToggleSr: () => void = (): void => {};
  @Event onToggleToolbar: () => void = (): void => {};

  private bottomMarginVp(): number {
    return Math.max(this.overlayState.bottomSafeVp, 14) + 10;
  }

  private srIconColor(): ResourceColor {
    if (this.toolbarState.srStatus === SrStatus.UNAVAILABLE) {
      return '#80FFFFFF';
    }
    if (this.toolbarState.srStatus === SrStatus.ON) {
      return AppTheme.ON_ACCENT;
    }
    return Color.White;
  }

  private srBaseColor(): ResourceColor {
    if (this.toolbarState.srStatus === SrStatus.UNAVAILABLE) {
      return '#33000000';
    }
    if (this.toolbarState.srStatus === SrStatus.ON) {
      return AppTheme.SR_ACTIVE_BACKGROUND;
    }
    return GLASS_CIRCLE_TINT;
  }

  private srAccessibilityText(): string {
    if (this.toolbarState.srStatus === SrStatus.PROCESSING) {
      return '正在处理图像超分';
    }
    if (this.toolbarState.srStatus === SrStatus.ON) {
      return '关闭图像超分';
    }
    if (this.toolbarState.srStatus === SrStatus.UNAVAILABLE) {
      return '图像超分不可用';
    }
    if (this.toolbarState.srStatus === SrStatus.ERROR) {
      return '图像超分失败，点击重试';
    }
    return '开启图像超分';
  }

  private actionDimmed(actionName: string): boolean {
    return this.toolbarState.exportBusy.length > 0 && this.toolbarState.exportBusy !== actionName;
  }

  @Builder
  private ShareCircleButton() {
    Stack({ alignContent: Alignment.Center }) {
      Stack({ alignContent: Alignment.Center }) {
        if (this.toolbarState.exportBusy === 'share') {
          LoadingProgress()
            .width(DOCK_ICON_SIZE)
            .height(DOCK_ICON_SIZE)
            .color(Color.White)
        } else {
          SymbolGlyph($r('sys.symbol.share'))
            .fontSize(DOCK_ICON_SIZE - 1)
            .fontColor([Color.White])
        }
      }
      .width(DOCK_BUTTON_SIZE)
      .height(DOCK_BUTTON_SIZE)
      .borderRadius(DOCK_BUTTON_SIZE / 2)
      .backgroundColor(GLASS_CIRCLE_TINT)
      .backgroundBlurStyle(BlurStyle.COMPONENT_ULTRA_THIN, { colorMode: ThemeColorMode.DARK })
      .shadow({ radius: 8, color: GLASS_CIRCLE_SHADOW, offsetX: 0, offsetY: 2 })
    }
    .width(DOCK_TOUCH_WIDTH)
    .height(DOCK_ROW_HEIGHT)
    .opacity(this.actionDimmed('share') ? 0.45 : 1)
    .accessibilityText('分享图片')
    .accessibilityLevel('yes')
    .id('image-dock-share')
    .clickEffect(motionConfig.clickEffect(ClickEffectLevel.MIDDLE))
    .onClick((): void => {
      this.onShareClick();
    })
  }

  @Builder
  private CollectCircleButton() {
    Stack({ alignContent: Alignment.Center }) {
      Stack({ alignContent: Alignment.Center }) {
        if (this.toolbarState.exportBusy === 'emoji') {
          LoadingProgress()
            .width(DOCK_ICON_SIZE)
            .height(DOCK_ICON_SIZE)
            .color(Color.White)
        } else {
          SymbolGlyph($r('sys.symbol.face_smiling'))
            .fontSize(DOCK_ICON_SIZE)
            .fontColor([Color.White])
        }
      }
      .width(DOCK_BUTTON_SIZE)
      .height(DOCK_BUTTON_SIZE)
      .borderRadius(DOCK_BUTTON_SIZE / 2)
      .backgroundColor(GLASS_CIRCLE_TINT)
      .backgroundBlurStyle(BlurStyle.COMPONENT_ULTRA_THIN, { colorMode: ThemeColorMode.DARK })
      .shadow({ radius: 8, color: GLASS_CIRCLE_SHADOW, offsetX: 0, offsetY: 2 })
    }
    .width(DOCK_TOUCH_WIDTH)
    .height(DOCK_ROW_HEIGHT)
    .opacity(this.actionDimmed('emoji') ? 0.45 : 1)
    .accessibilityText('收藏到表情')
    .accessibilityLevel('yes')
    .clickEffect(motionConfig.clickEffect(ClickEffectLevel.MIDDLE))
    .onClick((): void => {
      this.onCollectClick();
    })
  }

  @Builder
  private SaveCircleButton() {
    Stack({ alignContent: Alignment.Center }) {
      // 底层高斯模糊圆面不遮挡安全控件：让 SaveButton 与同排圆钮拥有完全一致的毛玻璃质感与投影。
      Row()
        .width(DOCK_BUTTON_SIZE)
        .height(DOCK_BUTTON_SIZE)
        .borderRadius(DOCK_BUTTON_SIZE / 2)
        .backgroundColor(Color.Transparent)
        .backgroundBlurStyle(BlurStyle.COMPONENT_ULTRA_THIN, { colorMode: ThemeColorMode.DARK })
        .shadow({ radius: 8, color: GLASS_CIRCLE_SHADOW, offsetX: 0, offsetY: 2 })
        .hitTestBehavior(HitTestMode.None)

      if (this.toolbarState.exportBusy === 'save') {
        Stack({ alignContent: Alignment.Center }) {
          LoadingProgress()
            .width(DOCK_ICON_SIZE)
            .height(DOCK_ICON_SIZE)
            .color(Color.White)
        }
        .width(DOCK_BUTTON_SIZE)
        .height(DOCK_BUTTON_SIZE)
        .borderRadius(DOCK_BUTTON_SIZE / 2)
        .backgroundColor(GLASS_CIRCLE_TINT)
      } else {
        SaveButton({ icon: SaveIconStyle.LINES, buttonType: ButtonType.Circle })
          .iconSize(DOCK_ICON_SIZE)
          .iconColor(this.actionDimmed('save') ? '#66FFFFFF' : Color.White)
          .backgroundColor(GLASS_CIRCLE_TINT)
          .width(DOCK_BUTTON_SIZE)
          .height(DOCK_BUTTON_SIZE)
          .padding((DOCK_BUTTON_SIZE - DOCK_ICON_SIZE) / 2)
          .enabled(this.toolbarState.exportBusy.length === 0)
          .onClick((_event: ClickEvent, result: SaveButtonOnClickResult): void => {
            this.onSaveClick(result);
          })
      }
    }
    .width(DOCK_TOUCH_WIDTH)
    .height(DOCK_ROW_HEIGHT)
  }

  @Builder
  private SuperResolutionCircleButton() {
    Stack({ alignContent: Alignment.Center }) {
      Stack({ alignContent: Alignment.Center }) {
        if (this.toolbarState.srStatus === SrStatus.PROCESSING) {
          LoadingProgress()
            .width(DOCK_ICON_SIZE)
            .height(DOCK_ICON_SIZE)
            .color(Color.White)
        } else {
          SymbolGlyph(this.toolbarState.srStatus === SrStatus.ON
            ? $r('sys.symbol.wand_and_stars_fill')
            : $r('sys.symbol.wand_and_stars'))
            .fontSize(DOCK_ICON_SIZE)
            .fontColor([this.srIconColor()])
        }
      }
      .width(DOCK_BUTTON_SIZE)
      .height(DOCK_BUTTON_SIZE)
      .borderRadius(DOCK_BUTTON_SIZE / 2)
      .backgroundColor(this.srBaseColor())
      .backgroundBlurStyle(BlurStyle.COMPONENT_ULTRA_THIN, { colorMode: ThemeColorMode.DARK })
      .shadow({ radius: 8, color: GLASS_CIRCLE_SHADOW, offsetX: 0, offsetY: 2 })
    }
    .width(DOCK_TOUCH_WIDTH)
    .height(DOCK_ROW_HEIGHT)
    .opacity(this.toolbarState.exportBusy.length > 0 ? 0.45 : 1)
    .accessibilityText(this.srAccessibilityText())
    .accessibilityLevel('yes')
    .clickEffect(motionConfig.clickEffect(ClickEffectLevel.MIDDLE))
    .onClick((): void => {
      this.onToggleSr();
    })
  }

  private hasAuxiliaryPills(): boolean {
    return this.toolbarState.originLabel.length > 0 || this.toolbarState.exportState === 3;
  }

  @Builder
  private ExpandedBottomBar() {
    Stack({ alignContent: Alignment.Bottom }) {
      // 极轻底部渐隐暗幕，不拦截触摸，仅在展开态托起底栏可读性。
      Row()
        .width('100%')
        .height(this.bottomMarginVp() + DOCK_ROW_HEIGHT + (this.hasAuxiliaryPills() ? 78 : 34))
        .linearGradient({
          direction: GradientDirection.Bottom,
          colors: [['#00000000', 0.0], ['#45000000', 0.52], ['#80000000', 1.0]]
        })
        .hitTestBehavior(HitTestMode.None)

      Column({ space: 10 }) {
        // 原图与失败重试胶囊独立置于主操作行上方，避免多图页码与工具圆钮横向挤压。
        if (this.hasAuxiliaryPills()) {
          Row({ space: 8 }) {
            if (this.toolbarState.originLabel.length > 0) {
              Button({ type: ButtonType.Capsule, stateEffect: true }) {
                Row({ space: 4 }) {
                  SymbolGlyph($r('sys.symbol.picture'))
                    .fontSize(13)
                    .fontColor([Color.White])
                  Text(this.toolbarState.originLabel)
                    .fontSize(12)
                    .fontWeight(FontWeight.Medium)
                    .fontFeature('"tnum" 1')
                    .fontColor(Color.White)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                }
                .padding({ left: 12, right: 12 })
              }
              .height(32)
              .backgroundColor(GLASS_CIRCLE_TINT)
              .backgroundBlurStyle(BlurStyle.COMPONENT_ULTRA_THIN, { colorMode: ThemeColorMode.DARK })
              .border({ width: 0.6, color: GLASS_CIRCLE_BORDER })
              .accessibilityText(this.toolbarState.originLabel)
              .onClick((): void => {
                this.onRequestOrigin();
              })
            }

            if (this.toolbarState.exportState === 3) {
              Button({ type: ButtonType.Capsule, stateEffect: true }) {
                Row({ space: 4 }) {
                  SymbolGlyph($r('sys.symbol.exclamationmark_circle'))
                    .fontSize(13)
                    .fontColor(['#FFB4B4'])
                  Text('重试')
                    .fontSize(12)
                    .fontWeight(FontWeight.Medium)
                    .fontColor('#FFE2E2')
                }
                .padding({ left: 11, right: 11 })
              }
              .height(32)
              .backgroundColor('#733A1C1E')
              .border({ width: 0.6, color: '#66FF9A9A' })
              .accessibilityText('图片下载失败，点击重试')
              .onClick((): void => {
                this.onRetryExport();
              })
            }
          }
          .width('100%')
          .padding({ left: 16, right: 16 })
          .justifyContent(FlexAlign.Start)
          .alignItems(VerticalAlign.Center)
        }

        Row({ space: 8 }) {
          // 给左下角常驻显隐角标预留对齐占位，收起/展开时角标稳停原地。
          Row()
            .width(TOGGLE_BADGE_SIZE + 4)
            .height(DOCK_ROW_HEIGHT)

          Row() {
            if (this.toolbarState.totalCount > 1) {
              Text(`${this.toolbarState.currentIndex + 1} / ${this.toolbarState.totalCount}`)
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontFeature('"tnum" 1')
                .fontColor(Color.White)
                .maxLines(1)
                .textShadow({ radius: 4, color: '#66000000', offsetX: 0, offsetY: 1 })
            }
          }
          .layoutWeight(1)
          .alignItems(VerticalAlign.Center)

          Row({ space: 4 }) {
            if (superResolutionStore.enabled) {
              this.SuperResolutionCircleButton()
            }
            this.CollectCircleButton()
            this.ShareCircleButton()
            this.SaveCircleButton()
          }
          .alignItems(VerticalAlign.Center)
        }
        .width('100%')
        .height(DOCK_ROW_HEIGHT)
        .padding({ left: 16, right: 13 })
        .alignItems(VerticalAlign.Center)
      }
      .width('100%')
      .margin({ bottom: this.bottomMarginVp() })
      .id('image-bottom-dock')
      .onTouch((event: TouchEvent): void => {
        event.stopPropagation();
        this.onTouchBar();
      })
    }
    .width('100%')
    .hitTestBehavior(HitTestMode.Transparent)
    .transition(motionConfig.transition(TransitionEffect.move(TransitionEdge.BOTTOM))
      .animation({ duration: motionDuration(200), curve: Curve.EaseOut }))
  }

  @Builder
  private CornerToggleBadge() {
    Stack({ alignContent: Alignment.Center }) {
      Stack({ alignContent: Alignment.Center }) {
        SymbolGlyph(this.toolbarState.toolbarHidden
          ? $r('sys.symbol.arrowtriangle_up_fill')
          : $r('sys.symbol.arrowtriangle_down_fill'))
          .fontSize(TOGGLE_ICON_SIZE)
          .fontColor([this.toolbarState.toolbarHidden ? '#EBFFFFFF' : '#D9FFFFFF'])
      }
      .width(TOGGLE_BADGE_SIZE)
      .height(TOGGLE_BADGE_SIZE)
      .borderRadius(TOGGLE_BADGE_SIZE / 2)
      .backgroundColor(GLASS_CIRCLE_TINT)
      .backgroundBlurStyle(BlurStyle.COMPONENT_ULTRA_THIN, { colorMode: ThemeColorMode.DARK })
      .border({ width: 0.6, color: GLASS_CIRCLE_BORDER })
      .shadow({ radius: 8, color: GLASS_CIRCLE_SHADOW, offsetX: 0, offsetY: 2 })
    }
    .width(TOGGLE_BADGE_SIZE + 8)
    .height(DOCK_ROW_HEIGHT)
    .margin({ left: 12, bottom: this.bottomMarginVp() })
    .opacity(this.toolbarState.toolbarHidden ? 0.72 : 1)
    .accessibilityText(this.toolbarState.toolbarHidden ? '显示看图菜单' : '隐藏看图菜单')
    .accessibilityLevel('yes')
    .clickEffect(motionConfig.clickEffect(ClickEffectLevel.LIGHT))
    .id('image-dock-toggle-badge')
    .onTouch((event: TouchEvent): void => {
      event.stopPropagation();
      this.onTouchBar();
    })
    .onClick((): void => {
      this.onToggleToolbar();
    })
  }

  build() {
    Stack({ alignContent: Alignment.BottomStart }) {
      if (!this.toolbarState.toolbarHidden) {
        this.ExpandedBottomBar()
      }
      this.CornerToggleBadge()
    }
    .width('100%')
    .opacity(this.overlayState.chromeOpacity * this.overlayState.minimapMenuOpacity)
    .hitTestBehavior(this.overlayState.longMinimapActive ? HitTestMode.None : HitTestMode.Transparent)
  }
}
