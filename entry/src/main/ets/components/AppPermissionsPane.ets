/** 设置 → 隐私 → 系统权限：按常见应用权限管理样式，写明权限名称、使用场景与真实状态，点击可直达系统设置。 */
import { common } from '@kit.AbilityKit';
import { SettingsLayout } from '../common/appearance/SettingsLayout';
import { AppPermission } from '../model/AppPermissions';
import { AppTheme } from '../theme/Theme';
import { AppPermissionsVM } from '../viewmodel/AppPermissionsVM';
import {
  SettingsCard, SettingsGroupTitle, SettingsStatusKind, SettingsStatusLine
} from './SettingsComponents';

@ComponentV2
export struct AppPermissionsPane {
  /** 页面顶栏刷新序号：自增即触发重读（初值 0 不触发） */
  @Param refreshSeq: number = 0;
  @Local vm: AppPermissionsVM = new AppPermissionsVM();

  private context(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  aboutToAppear(): void {
    void this.vm.load();
  }

  aboutToDisappear(): void {
    this.vm.dispose();
  }

  @Monitor('refreshSeq')
  onRefreshRequested(): void {
    if (this.refreshSeq > 0) {
      void this.vm.load();
    }
  }

  private declaredItems(): AppPermission[] {
    return this.vm.items.filter((item: AppPermission): boolean => item.declared);
  }

  private undeclaredItems(): AppPermission[] {
    return this.vm.items.filter((item: AppPermission): boolean => !item.declared);
  }

  private displayTitle(item: AppPermission): string {
    switch (item.name) {
      case 'ohos.permission.INTERNET': return '网络访问权限';
      case 'ohos.permission.GET_NETWORK_INFO': return '网络状态权限';
      case 'ohos.permission.VIBRATE': return '触感反馈权限';
      case 'ohos.permission.DETECT_GESTURE': return '智感握姿权限';
      case 'ohos.permission.CAMERA': return '相机权限';
      case 'ohos.permission.MICROPHONE': return '麦克风权限';
      case 'ohos.permission.LOCATION': return '位置信息权限';
      case 'ohos.permission.READ_IMAGEVIDEO': return '相册与图片权限';
      default: return item.label;
    }
  }

  private usageDescription(name: string): string {
    switch (name) {
      case 'ohos.permission.INTERNET':
        return '用于连接贴吧服务，加载帖子图文、音视频内容及同步登录状态。';
      case 'ohos.permission.GET_NETWORK_INFO':
        return '用于识别当前 Wi-Fi 或移动数据环境，按你的设置切换图片画质与动图自动播放。';
      case 'ohos.permission.VIBRATE':
        return '用于点赞、收藏、下拉刷新过线、悬浮按钮贴边与字号默认刻度时的轻量线性马达微震反馈。';
      case 'ohos.permission.DETECT_GESTURE':
        return '用于感知单手握持方向，自动将悬浮刷新按钮、吧页悬浮分区与看图悬浮工具栏调整至顺手一侧。';
      case 'ohos.permission.READ_IMAGEVIDEO':
        return '更换头像、发帖选图与保存图片均通过系统安全选择器按需完成，无需授予全盘相册读写权限。';
      case 'ohos.permission.CAMERA':
        return '当前版本不提供应用内拍照功能，不会向系统申请相机权限。';
      case 'ohos.permission.MICROPHONE':
        return '应用仅支持播放帖子语音，不提供录音功能，不会向系统申请麦克风权限。';
      case 'ohos.permission.LOCATION':
        return '浏览、发帖与互动均不采集你的地理位置，不会向系统申请定位权限。';
      default:
        return '';
    }
  }

  private iconFor(name: string): Resource {
    if (name === 'ohos.permission.INTERNET' || name === 'ohos.permission.GET_NETWORK_INFO') {
      return $r('sys.symbol.link');
    }
    if (name === 'ohos.permission.DETECT_GESTURE') {
      return $r('sys.symbol.hand_tap');
    }
    if (name === 'ohos.permission.CAMERA') {
      return $r('sys.symbol.camera');
    }
    if (name === 'ohos.permission.MICROPHONE') {
      return $r('sys.symbol.mic');
    }
    if (name === 'ohos.permission.LOCATION') {
      return $r('sys.symbol.compass');
    }
    if (name === 'ohos.permission.READ_IMAGEVIDEO') {
      return $r('sys.symbol.picture');
    }
    return $r('sys.symbol.lock_shield');
  }

  private statusText(item: AppPermission): string {
    if (!item.declared) {
      return item.name === 'ohos.permission.READ_IMAGEVIDEO' ? '按需系统选择' : '未申请';
    }
    if (item.state === 0) { return '已开启'; }
    if (item.state === -1) { return '去开启'; }
    return '未确认';
  }

  private statusColor(item: AppPermission): Resource {
    if (!item.declared) { return AppTheme.NOTE_TEXT; }
    if (item.state === 0) { return AppTheme.VALUE_TEXT; }
    if (item.state === -1) { return AppTheme.ACCENT; }
    return AppTheme.MSG_BADGE_ORANGE_FG;
  }

  build() {
    Column() {
      Text('为向你提供正常的浏览与交互体验，应用仅在对应场景下使用以下必要系统权限。点击权限项可前往系统设置查看或调整授权。')
        .fontSize(SettingsLayout.SUB_SIZE)
        .fontColor(AppTheme.NOTE_TEXT)
        .lineHeight(20)
        .width('100%')
        .padding({ left: 4, right: 4, top: 2, bottom: 12 })

      if (this.vm.loading && this.vm.items.length === 0) {
        SettingsCard({
          content: (): void => { this.LoadingRow(); }
        })
      } else {
        if (this.declaredItems().length > 0) {
          SettingsGroupTitle({ title: '应用使用的权限', first: true })
          SettingsCard({
            content: (): void => { this.PermissionRows(this.declaredItems(), true); }
          })
        }

        if (this.undeclaredItems().length > 0) {
          SettingsGroupTitle({ title: '以下隐私权限应用不会主动申请' })
          SettingsCard({
            content: (): void => { this.PermissionRows(this.undeclaredItems(), false); }
          })
        }
      }

      if (this.vm.error.length > 0) {
        SettingsStatusLine({
          kind: SettingsStatusKind.ERROR,
          message: this.vm.error,
          retryLabel: '重试',
          onRetry: (): void => { void this.vm.load(); }
        })
      }

      if (this.vm.settingsError.length > 0) {
        SettingsStatusLine({
          kind: SettingsStatusKind.ERROR,
          message: this.vm.settingsError,
          retryLabel: '重试',
          onRetry: (): void => { void this.vm.openSystemSettings(this.context()); }
        })
      }

      SettingsCard({
        marginTop: SettingsLayout.GROUP_GAP,
        content: (): void => { this.OpenSettingsButton(); }
      })
    }
    .width('100%')
  }

  @Builder
  private LoadingRow() {
    SettingsStatusLine({ kind: SettingsStatusKind.LOADING, message: '正在读取系统权限…' })
  }

  @Builder
  private PermissionRows(list: AppPermission[], interactive: boolean) {
    ForEach(list, (item: AppPermission, index: number) => {
      Column() {
        Column({ space: 6 }) {
          Row({ space: 10 }) {
            Row() {
              SymbolGlyph(this.iconFor(item.name))
                .fontSize(15).maxFontScale(1)
                .fontColor([interactive ? AppTheme.ACCENT : AppTheme.TEXT_MUTED])
            }
            .width(28)
            .height(28)
            .borderRadius(8)
            .backgroundColor(interactive ? AppTheme.ACCENT_LIGHT : AppTheme.SURFACE_MUTED)
            .justifyContent(FlexAlign.Center)
            .alignItems(VerticalAlign.Center)

            Text(this.displayTitle(item))
              .fontSize(SettingsLayout.LABEL_SIZE)
              .fontWeight(FontWeight.Medium)
              .fontColor(AppTheme.TEXT_MAIN)
              .layoutWeight(1)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })

            Row({ space: 2 }) {
              Text(this.statusText(item))
                .fontSize(13)
                .fontColor(this.statusColor(item))
              if (interactive) {
                SymbolGlyph($r('sys.symbol.chevron_right'))
                  .fontSize(SettingsLayout.CHEVRON_SIZE).maxFontScale(1)
                  .fontColor([AppTheme.CHEVRON_TINT])
              }
            }
            .alignItems(VerticalAlign.Center)
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)

          if (this.usageDescription(item.name).length > 0) {
            Text(this.usageDescription(item.name))
              .fontSize(13)
              .fontColor(AppTheme.NOTE_TEXT)
              .lineHeight(19)
              .width('100%')
              .padding({ left: 38 })
          }
        }
        .width('100%')
        .padding({ left: SettingsLayout.ROW_PAD_L, right: SettingsLayout.ROW_PAD_R, top: 13, bottom: 13 })
        .onClick((): void => {
          if (interactive && !this.vm.openingSettings) {
            void this.vm.openSystemSettings(this.context());
          }
        })

        if (index < list.length - 1) {
          Divider()
            .color(AppTheme.DIVIDER)
            .strokeWidth(0.5)
            .margin({ left: SettingsLayout.ROW_PAD_L + 38 })
        }
      }
      .width('100%')
    }, (item: AppPermission) => `${item.name}_${item.declared ? 1 : 0}_${item.state}`)
  }

  @Builder
  private OpenSettingsButton() {
    Row({ space: 8 }) {
      Text(this.vm.openingSettings ? '正在打开系统设置…' : '前往系统权限管理')
        .fontSize(SettingsLayout.LABEL_SIZE)
        .fontWeight(FontWeight.Medium)
        .fontColor(AppTheme.ACCENT)
        .layoutWeight(1)
      SymbolGlyph($r('sys.symbol.arrow_up_right'))
        .fontSize(15).maxFontScale(1)
        .fontColor([AppTheme.ACCENT])
    }
    .width('100%')
    .constraintSize({ minHeight: SettingsLayout.ROW_MIN_H })
    .padding({ left: SettingsLayout.ROW_PAD_L, right: SettingsLayout.ROW_PAD_R })
    .alignItems(VerticalAlign.Center)
    .opacity(this.vm.openingSettings ? 0.55 : 1)
    .enabled(!this.vm.openingSettings)
    .onClick((): void => {
      void this.vm.openSystemSettings(this.context());
    })
  }
}
