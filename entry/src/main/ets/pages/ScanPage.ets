/** H-05：系统扫码界面提供相机与相册入口，不申请应用相机权限。 */
import { common } from '@kit.AbilityKit';
import { HdsNavDestination } from '@kit.UIDesignKit';
import { themeModeStore } from '../common/appearance/ThemeModeStore';
import { PageHeader } from '../components/PageHeader';
import { ContentDestinationKind } from '../model/ThreadDetail';
import { NavigationService } from '../navigation/AppNavigation';
import { AppTheme } from '../theme/Theme';
import { STATUS_BAR_FALLBACK_VP, readStatusBarVp } from '../utils/SafeArea';
import { ScanVM } from '../viewmodel/ScanVM';

@ComponentV2
export struct ScanPage {
  @Local vm: ScanVM = new ScanVM();
  @Local statusBarH: number = STATUS_BAR_FALLBACK_VP;

  private context(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  aboutToAppear(): void {
    readStatusBarVp(this.context()).then((vp: number) => { this.statusBarH = vp; }).catch(() => {});
  }

  aboutToDisappear(): void { this.vm.dispose(); }

  private async startScan(): Promise<void> {
    await this.vm.scan(this.context());
    if (this.vm.target.kind === ContentDestinationKind.THREAD) {
      NavigationService.openThreadDetail({ tid: this.vm.target.tid });
    } else if (this.vm.target.kind === ContentDestinationKind.FORUM) {
      NavigationService.openForum({ forumName: this.vm.target.word });
    }
  }

  build() {
    HdsNavDestination() {
      Column() {
        PageHeader({ title: '扫一扫', onBack: (): void => { NavigationService.back(); } })
        Column({ space: 20 }) {
          SymbolGlyph($r('sys.symbol.qrcode')).fontSize(64).fontColor([AppTheme.ACCENT])
          Text('扫描贴吧帖子或吧链接').fontSize(18).fontColor(AppTheme.TEXT_MAIN)
            .textAlign(TextAlign.Center)
          Text('支持相机扫码，也可从系统扫码界面选择相册图片。其他二维码不会打开。')
            .fontSize(14).fontColor(AppTheme.TEXT_SUB).lineHeight(22).textAlign(TextAlign.Center)
          Button(this.vm.scanning ? '正在扫码…' : '开始扫码')
            .fontSize(16).fontColor(AppTheme.ON_ACCENT).backgroundColor(AppTheme.ACCENT)
            .enabled(!this.vm.scanning).onClick(() => { void this.startScan(); })
          if (this.vm.message.length > 0) {
            Text(this.vm.message).fontSize(14).fontColor(AppTheme.TEXT_SUB).textAlign(TextAlign.Center)
          }
        }.width('100%').padding({ left: 24, right: 24, top: 64 })
      }.width('100%').height('100%').padding({ top: this.statusBarH }).backgroundColor(AppTheme.BG)
    }.hideTitleBar(true)
    .systemBarStyle(
      { statusBarContentColor: AppTheme.statusBarColor(themeModeStore.isDark) },
      { statusBarContentColor: AppTheme.statusBarColor(themeModeStore.isDark) }
    )
  }
}
