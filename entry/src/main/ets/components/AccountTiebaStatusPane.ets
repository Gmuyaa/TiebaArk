/** 通用 → 贴吧发帖状态：一屏合并展示图片水印、吧务身份标记与小尾巴三项只读账号状态。 */
import { common } from '@kit.AbilityKit';
import { imageWatermarkLabel } from '../model/ImageWatermark';
import { privacyMarkLabel } from '../model/PrivacyMarks';
import { TailItem, tailColor, tailSelectionLabel } from '../model/Tails';
import { ImageWatermarkVM } from '../viewmodel/ImageWatermarkVM';
import { PrivacyMarksVM } from '../viewmodel/PrivacyMarksVM';
import { TailsVM } from '../viewmodel/TailsVM';
import {
  SettingsCard, SettingsFooter, SettingsGroupTitle, SettingsInfoRow, SettingsStatusKind, SettingsStatusLine
} from './SettingsComponents';

@ComponentV2
export struct AccountTiebaStatusPane {
  @Local watermarkVm: ImageWatermarkVM = new ImageWatermarkVM();
  @Local marksVm: PrivacyMarksVM = new PrivacyMarksVM();
  @Local tailsVm: TailsVM = new TailsVM();

  private context(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  aboutToAppear(): void {
    const ctx: common.UIAbilityContext = this.context();
    void this.watermarkVm.load(ctx);
    void this.marksVm.load(ctx);
    void this.tailsVm.load(ctx);
  }

  aboutToDisappear(): void {
    this.watermarkVm.dispose();
    this.marksVm.dispose();
    this.tailsVm.dispose();
  }

  build() {
    Column() {
      SettingsGroupTitle({ title: '图片水印', first: true })
      SettingsCard({
        content: (): void => { this.WatermarkRows(); }
      })
      if (this.watermarkVm.error.length > 0) {
        SettingsStatusLine({
          kind: SettingsStatusKind.ERROR,
          message: this.watermarkVm.error,
          retryLabel: '重试',
          onRetry: (): void => { void this.watermarkVm.load(this.context()); }
        })
      }

      SettingsGroupTitle({ title: '吧务身份标记' })
      SettingsCard({
        content: (): void => { this.MarksRows(); }
      })
      if (this.marksVm.error.length > 0) {
        SettingsStatusLine({
          kind: SettingsStatusKind.ERROR,
          message: this.marksVm.error,
          retryLabel: '重试',
          onRetry: (): void => { void this.marksVm.load(this.context()); }
        })
      }

      SettingsGroupTitle({ title: '小尾巴' })
      SettingsCard({
        content: (): void => { this.TailsRows(); }
      })
      if (this.tailsVm.error.length > 0) {
        SettingsStatusLine({
          kind: SettingsStatusKind.ERROR,
          message: this.tailsVm.error,
          retryLabel: '重试',
          onRetry: (): void => { void this.tailsVm.load(this.context()); }
        })
      }

      SettingsFooter({ text: '以上发帖状态同步自贴吧账号设置，受接口限制暂仅支持查看。' })
    }
    .width('100%')
  }

  @Builder
  private WatermarkRows() {
    SettingsInfoRow({
      label: '账号图片水印',
      value: this.watermarkVm.loading && !this.watermarkVm.loaded
        ? '正在读取…' : imageWatermarkLabel(this.watermarkVm.type),
      showDivider: false
    })
  }

  @Builder
  private MarksRows() {
    SettingsInfoRow({
      label: '吧内身份标记',
      value: this.marksVm.loading && !this.marksVm.loaded
        ? '正在读取…' : privacyMarkLabel(this.marksVm.data.inside)
    })
    SettingsInfoRow({
      label: '吧外身份标记',
      value: this.marksVm.loading && !this.marksVm.loaded
        ? '正在读取…' : privacyMarkLabel(this.marksVm.data.outside),
      showDivider: false
    })
  }

  @Builder
  private TailsRows() {
    if (this.tailsVm.loading && this.tailsVm.data.items.length === 0) {
      SettingsInfoRow({ label: '正在读取…', showDivider: false })
    } else if (this.tailsVm.loaded && this.tailsVm.data.items.length === 0) {
      SettingsInfoRow({ label: '账号暂无普通小尾巴', value: '未设置', showDivider: false })
    } else {
      ForEach(this.tailsVm.data.items, (item: TailItem, index: number) => {
        SettingsInfoRow({
          label: item.content.length > 0 ? item.content : '内容未返回',
          sub: tailSelectionLabel(item.selected),
          labelColor: tailColor(item.fontColor),
          showDivider: index < this.tailsVm.data.items.length - 1
        })
      }, (item: TailItem) => String(item.id))
    }
  }
}
