/** 评论前风险提示居中弹窗；优先承载 ArkUI 官方沉浸材质，不支持时回退主题卡片底色。 */

import { promptAction } from '@kit.ArkUI';
import { popupMotion } from '../common/appearance/MotionPolicy';
import { themeModeStore } from '../common/appearance/ThemeModeStore';
import { MaterialSlot } from '../common/material/MaterialConfig';
import { materialManager } from '../common/material/MaterialManager';
import {
  COMMENT_RISK_CANCEL_LABEL, COMMENT_RISK_CONFIRM_LABEL, COMMENT_RISK_DONT_SHOW_LABEL,
  COMMENT_RISK_FOOTER_HINT, COMMENT_RISK_PARAGRAPHS, COMMENT_RISK_TITLE,
  commentRiskDialogWidth
} from '../model/CommentRiskWarning';
import { AppTheme } from '../theme/Theme';

const DIALOG_RADIUS: number = 24;
/** 沉浸材质表面叠加的同比例（65%）柔雾底色与微高光描边：浅色淡白、深色浅灰，层次一致。 */
const DIALOG_LIGHT_TINT: string = '#A6FFFFFF';
const DIALOG_DARK_TINT: string = '#A6343438';
const DIALOG_LIGHT_BORDER: string = '#99FFFFFF';
const DIALOG_DARK_BORDER: string = '#29FFFFFF';
/** 顶部警示圆徽章半透明暖琥珀底，与玻璃质感保持一致。 */
const BADGE_LIGHT_BG: string = '#24F59E0B';
const BADGE_DARK_BG: string = '#2EFFB020';
/** 取消按钮轻透中性底色，与右按钮 MATERIAL_TINT 同属半透明玻璃体系。 */
const CANCEL_BTN_LIGHT_BG: string = '#14000000';
const CANCEL_BTN_DARK_BG: string = '#1AFFFFFF';

/** 居中风险提示弹窗配置：支持点击遮罩或返回键取消（不落盘「不再提示」）。 */
export function commentRiskWarningDialogOptions(
  builder: CustomBuilder,
  viewportWidthVp: number,
  onWillDismiss: (action: DismissDialogAction) => void,
  onDisappear: () => void
): promptAction.CustomDialogOptions {
  return {
    builder: builder,
    alignment: DialogAlignment.Center,
    width: commentRiskDialogWidth(viewportWidthVp),
    cornerRadius: DIALOG_RADIUS,
    isModal: true,
    autoCancel: true,
    dialogTransition: popupMotion(),
    maskTransition: popupMotion(),
    systemMaterial: materialManager.officialOf(MaterialSlot.SHEET, true, true),
    backgroundColor: materialManager.useArkUI ? undefined : AppTheme.CARD,
    onWillDismiss: onWillDismiss,
    onDidDisappear: onDisappear
  };
}

@ComponentV2
export struct CommentRiskWarningContent {
  @Event onCancel: () => void = (): void => {};
  @Event onConfirm: (dontShowAgain: boolean) => void = (_dontShowAgain: boolean): void => {};
  @Local private dontShowAgain: boolean = false;

  build() {
    Column() {
      Column({ space: 8 }) {
        Stack({ alignContent: Alignment.Center }) {
          SymbolGlyph($r('sys.symbol.exclamationmark_triangle_fill'))
            .fontSize(24)
            .maxFontScale(1.2)
            .fontColor([AppTheme.MSG_BADGE_ORANGE_FG])
            .accessibilityLevel('no')
        }
        .width(48)
        .height(48)
        .borderRadius(24)
        .backgroundColor(themeModeStore.isDark ? BADGE_DARK_BG : BADGE_LIGHT_BG)

        Text(COMMENT_RISK_TITLE)
          .fontSize(19)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppTheme.TEXT_MAIN)
          .textAlign(TextAlign.Center)
          .margin({ top: 2 })
      }
      .width('100%')
      .alignItems(HorizontalAlign.Center)
      .margin({ bottom: 14 })

      Column({ space: 10 }) {
        ForEach(COMMENT_RISK_PARAGRAPHS, (paragraph: string, index: number) => {
          Text(paragraph)
            .fontSize(13.5)
            .fontColor(AppTheme.NOTE_TEXT)
            .lineHeight(21)
            .width('100%')
        }, (_p: string, index: number): string => `comment_risk_p_${index}`)

        Text(COMMENT_RISK_FOOTER_HINT)
          .fontSize(12)
          .fontColor(AppTheme.TEXT_MUTED)
          .lineHeight(18)
          .width('100%')
          .margin({ top: 2 })
      }
      .width('100%')

      Row({ space: 8 }) {
        Checkbox()
          .select(this.dontShowAgain)
          .width(18)
          .height(18)
          .selectedColor(AppTheme.ACCENT)
          .unselectedColor(AppTheme.TEXT_MUTED)
          .mark({ strokeColor: AppTheme.ON_ACCENT })
          .hitTestBehavior(HitTestMode.None)
          .accessibilityLevel('no')

        Text(COMMENT_RISK_DONT_SHOW_LABEL)
          .fontSize(13.5)
          .fontColor(AppTheme.TEXT_SUB)
          .maxLines(1)
      }
      .width('100%')
      .constraintSize({ minHeight: 44 })
      .margin({ top: 10 })
      .alignItems(VerticalAlign.Center)
      .accessibilityGroup(true)
      .accessibilityText(COMMENT_RISK_DONT_SHOW_LABEL)
      .accessibilityChecked(this.dontShowAgain)
      .id('comment-risk-warning-dont-show')
      .onClick((): void => {
        this.dontShowAgain = !this.dontShowAgain;
      })

      Row({ space: 12 }) {
        Button(COMMENT_RISK_CANCEL_LABEL, { type: ButtonType.Capsule })
          .layoutWeight(1)
          .height(44)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .maxFontScale(1.3)
          .fontColor(AppTheme.TEXT_MAIN)
          .backgroundColor(themeModeStore.isDark ? CANCEL_BTN_DARK_BG : CANCEL_BTN_LIGHT_BG)
          .id('comment-risk-warning-cancel')
          .onClick((): void => {
            this.onCancel();
          })

        Button(COMMENT_RISK_CONFIRM_LABEL, { type: ButtonType.Capsule })
          .layoutWeight(1)
          .height(44)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .maxFontScale(1.3)
          .fontColor(AppTheme.ACCENT_DARK)
          .backgroundColor(AppTheme.MATERIAL_TINT)
          .id('comment-risk-warning-confirm')
          .onClick((): void => {
            this.onConfirm(this.dontShowAgain);
          })
      }
      .width('100%')
      .margin({ top: 10 })
    }
    .width('100%')
    .padding({ top: 24, bottom: 20, left: 22, right: 22 })
    .borderRadius(DIALOG_RADIUS)
    .backgroundColor(materialManager.useArkUI
      ? (themeModeStore.isDark ? DIALOG_DARK_TINT : DIALOG_LIGHT_TINT)
      : Color.Transparent)
    .border(materialManager.useArkUI
      ? { width: 0.5, color: themeModeStore.isDark ? DIALOG_DARK_BORDER : DIALOG_LIGHT_BORDER }
      : { width: 0 })
    .id('comment-risk-warning-dialog')
  }
}
