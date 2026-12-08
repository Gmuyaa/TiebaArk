/** 设置首页紧凑账号卡：仅管理账号资料、登录态与账号切换入口，不放相册角标。 */
import { AppTheme } from '../theme/Theme';
import { AvatarComponent } from './AvatarComponent';
import { SettingsCard } from './SettingsComponents';

@ComponentV2
export struct SettingsAccountCard {
  @Param avatarUrl: string = '';
  @Param fallbackName: string = '';
  @Param title: string = '';
  @Param subtitle: string = '';
  @Param loggedIn: boolean = false;
  @Event onTap: () => void = (): void => {};

  build() {
    SettingsCard({
      content: (): void => {
        this.CardBody();
      }
    })
  }

  @Builder
  private CardBody() {
    Row() {
      Stack({ alignContent: Alignment.Center }) {
        if (this.loggedIn) {
          AvatarComponent({
            url: this.avatarUrl,
            avatarSize: 48,
            fallbackName: this.fallbackName.length > 0 ? this.fallbackName : this.title,
            traceTag: 'self'
          })
        } else {
          Stack({ alignContent: Alignment.Center }) {
            SymbolGlyph($r('sys.symbol.person_crop_circle_fill'))
              .fontSize(28).maxFontScale(1)
              .fontColor([AppTheme.ACCENT])
          }
          .width(48)
          .height(48)
          .borderRadius(24)
          .backgroundColor(AppTheme.ACCENT_LIGHT)
        }
      }
      .width(48)
      .height(48)
      .flexShrink(0)

      Column({ space: 3 }) {
        Text(this.title)
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppTheme.TEXT_MAIN)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
        if (this.subtitle.length > 0) {
          Text(this.subtitle)
            .fontSize(13)
            .fontColor(AppTheme.NOTE_TEXT)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      .margin({ left: 14, right: 8 })

      SymbolGlyph($r('sys.symbol.chevron_right'))
        .fontSize(16).maxFontScale(1)
        .fontColor([AppTheme.CHEVRON_TINT])
        .flexShrink(0)
    }
    .width('100%')
    .padding({ left: 16, right: 14, top: 14, bottom: 14 })
    .alignItems(VerticalAlign.Center)
    .onClick((): void => {
      this.onTap();
    })
  }
}
