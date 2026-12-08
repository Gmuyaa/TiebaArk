/** 设置 → 通知：仅保留消息提醒项，私信权限迁至「隐私」，贴吧发帖状态迁至「通用」。 */
import { common } from '@kit.AbilityKit';
import { messagePushLabel } from '../model/MessageSettings';
import { MessageSettingsVM } from '../viewmodel/MessageSettingsVM';
import {
  SettingsCard, SettingsEntryRow, SettingsFooter, SettingsInfoRow,
  SettingsStatusKind, SettingsStatusLine
} from './SettingsComponents';

@ComponentV2
export struct MessageSettingsPane {
  @Event onOpenOfficial: () => void = (): void => {};
  @Local vm: MessageSettingsVM = new MessageSettingsVM();

  private context(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  aboutToAppear(): void {
    void this.vm.load(this.context());
  }

  aboutToDisappear(): void {
    this.vm.dispose();
  }

  build() {
    Column() {
      SettingsCard({
        content: (): void => { this.NotificationRows(); }
      })
      SettingsFooter({ text: '受接口限制，消息提醒状态同步自贴吧账号设置，暂仅支持查看。' })
      if (this.vm.error.length > 0) {
        SettingsStatusLine({
          kind: SettingsStatusKind.ERROR,
          message: this.vm.error,
          retryLabel: '重试',
          onRetry: (): void => { void this.vm.load(this.context()); }
        })
      }
    }
    .width('100%')
  }

  @Builder
  NotificationRows() {
    SettingsInfoRow({
      label: '好友私信提醒',
      value: this.vm.loading && this.vm.data.pushType < 0 ? '正在读取…' : messagePushLabel(this.vm.data.pushType)
    })
    SettingsEntryRow({
      label: '官方账号消息提醒',
      showDivider: false,
      onTap: this.onOpenOfficial
    })
  }
}
