import { common } from '@kit.AbilityKit';
import { HdsNavDestination } from '@kit.UIDesignKit';
import { themeModeStore } from '../common/appearance/ThemeModeStore';
import { ForumSquareView } from '../components/ForumSquareView';
import { PageHeader } from '../components/PageHeader';
import { NavigationService } from '../navigation/AppNavigation';
import { UiLayout } from '../common/appearance/UiLayout';
import { topBarBlurStore } from '../common/appearance/TopBarBlurStore';
import { buildHdsTitleBarBlurStyle } from '../common/appearance/TopBarBlurStyleBuilder';
import { TopBarFogScrim } from '../components/TopBarBlurScrim';
import { AppTheme } from '../theme/Theme';
import { STATUS_BAR_FALLBACK_VP, readStatusBarVp } from '../utils/SafeArea';

/** 吧广场：从进吧页进入共享导航栈的分类发现页。 */
@ComponentV2
export struct ForumSquarePage {
  @Local statusBarH: number = STATUS_BAR_FALLBACK_VP;
  @Local pageVisible: boolean = false;
  @Local private topFogVisible: boolean = false;
  private forumsScroller: Scroller = new Scroller();

  private headerTotalHeight(): number {
    return this.statusBarH + UiLayout.HEADER_HEIGHT;
  }

  @Builder
  private HdsTopBar() {
    Column() {
      PageHeader({ title: '吧广场', topInset: this.statusBarH, onBack: (): void => { NavigationService.back(); } })
    }
    .width('100%')
    .height('100%')
    .alignItems(HorizontalAlign.Start)
    .clip(false)
    .transition(TransitionEffect.IDENTITY)
  }

  aboutToAppear(): void {
    const context: common.UIAbilityContext =
      this.getUIContext().getHostContext() as common.UIAbilityContext;
    readStatusBarVp(context).then((height: number): void => {
      this.statusBarH = height;
    }).catch(() => {});
  }

  build() {
    HdsNavDestination() {
      Stack({ alignContent: Alignment.Top }) {
        ForumSquareView({
          active: this.pageVisible,
          topInset: this.headerTotalHeight(),
          externalForumsScroller: this.forumsScroller,
          onTopFogChange: (visible: boolean): void => {
            if (visible !== this.topFogVisible) { this.topFogVisible = visible; }
          }
        })
          .width('100%').height('100%')

        TopBarFogScrim({
          visible: this.topFogVisible,
          coreHeight: this.headerTotalHeight(),
          hdsPaired: true
        })
          .position({ x: 0, y: 0 })
      }
      .width('100%').height('100%')
      .backgroundColor(AppTheme.BG)
      .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.TOP, LayoutSafeAreaEdge.BOTTOM])
    }
    .titleBar({
      style: buildHdsTitleBarBlurStyle(topBarBlurStore.snapshot(), true),
      content: { stackBuilder: (): void => { this.HdsTopBar(); } }
    })
    .hideBackButton(true)
    .hideTitleBar(false)
    .bindToScrollable([this.forumsScroller])
    .systemBarStyle(
      { statusBarContentColor: AppTheme.statusBarColor(themeModeStore.isDark) },
      { statusBarContentColor: AppTheme.statusBarColor(themeModeStore.isDark) }
    )
    .onShown((): void => { this.pageVisible = true; })
    .onHidden((): void => { this.pageVisible = false; })
  }
}
