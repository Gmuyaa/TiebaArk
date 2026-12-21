/** 设置页可视化控件：字号滑块卡、字号弹层与真实语音条预览。 */
import { common } from '@kit.AbilityKit';
import {
  FONT_SIZE_BASE, FONT_SIZE_MAX, FONT_SIZE_MIN, FONT_SIZE_STEP, FONT_SIZE_STEP_PERCENT,
  snapFontSizeToStep
} from '../common/appearance/FontSizeScale';
import { fontScaleStore } from '../common/appearance/FontSizeScaleStore';
import { sliderMaterial } from '../common/appearance/MotionPolicy';
import { haptics } from '../common/appearance/Haptics';
import { SettingsLayout } from '../common/appearance/SettingsLayout';
import { VoiceClip } from '../model/VoiceClip';
import { AppTheme } from '../theme/Theme';
import { SettingsCard } from './SettingsComponents';
import { VoicePlayer } from './VoicePlayer';

function makePreviewVoiceClip(): VoiceClip {
  const clip: VoiceClip = new VoiceClip();
  clip.id = 'settings_preview_voice';
  clip.durationMs = 12000;
  return clip;
}

const PREVIEW_VOICE_CLIP: VoiceClip = makePreviewVoiceClip();

/** 精简字号控制卡：5% 离散刻度滑块（75% ~ 125% 共 11 档），每切一档即时生效并触发清脆微震。 */
@ComponentV2
export struct SettingsInlineFontSizeCard {
  /** 仅在初始化、点按步进按钮或松手对齐时更新，拖动期间不反向回写 Slider。 */
  @Local sliderBindValue: number = FONT_SIZE_BASE;
  private lastSnappedSize: number = FONT_SIZE_BASE;
  private hostContext: common.UIAbilityContext | undefined = undefined;

  private currentSize(): number {
    return snapFontSizeToStep(fontScaleStore.currentSliderSize());
  }

  private percentTag(): string {
    return `${Math.round((this.currentSize() / FONT_SIZE_BASE) * 100)}%`;
  }

  private notifyStepDetent(nextValue: number): void {
    if (Math.abs(nextValue - this.lastSnappedSize) >= 0.01) {
      this.lastSnappedSize = nextValue;
      haptics.tickDetent();
    }
  }

  private abilityContext(): common.UIAbilityContext {
    if (this.hostContext === undefined) {
      this.hostContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
    }
    return this.hostContext;
  }

  aboutToAppear(): void {
    this.hostContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
    const init: number = this.currentSize();
    this.sliderBindValue = init;
    this.lastSnappedSize = init;
  }

  build() {
    SettingsCard({
      marginTop: SettingsLayout.GROUP_GAP,
      content: (): void => { this.Body(); }
    })
  }

  @Builder
  private Body() {
    Column({ space: 10 }) {
      Row() {
        Text('文字大小')
          .fontSize('15.5vp')
          .fontWeight(FontWeight.Medium)
          .fontColor(AppTheme.TEXT_MAIN)
          .layoutWeight(1)
        Text(this.percentTag())
          .fontSize('16vp')
          .fontWeight(FontWeight.Bold)
          .fontColor(AppTheme.ACCENT)
          .fontFeature('"tnum" 1')
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Row({ space: 6 }) {
        Row() {
          Text('A')
            .fontSize('14vp')
            .fontColor(AppTheme.NOTE_TEXT)
        }
        .width(34)
        .height(34)
        .borderRadius(17)
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
        .accessibilityGroup(true)
        .accessibilityText('减小文字')
        .id('settings-font-decrease')
        .onClick((): void => {
          const next: number = fontScaleStore.stepSliderSize(-FONT_SIZE_STEP_PERCENT, this.abilityContext());
          this.sliderBindValue = next;
          this.notifyStepDetent(next);
        })

        Slider({
          value: this.sliderBindValue,
          min: FONT_SIZE_MIN,
          max: FONT_SIZE_MAX,
          step: FONT_SIZE_STEP,
          style: SliderStyle.InSet
        })
          .showSteps(true)
          .systemMaterial(sliderMaterial())
          .layoutWeight(1)
          .selectedColor(AppTheme.ACCENT)
          .onChange((value: number, mode: SliderChangeMode): void => {
            const commit: boolean = mode !== SliderChangeMode.Begin && mode !== SliderChangeMode.Moving;
            const resolved: number = fontScaleStore.setSliderSize(value, this.abilityContext(), commit);
            if (commit) {
              this.sliderBindValue = resolved;
            }
            this.notifyStepDetent(resolved);
          })

        Row() {
          Text('A')
            .fontSize('20vp')
            .fontWeight(FontWeight.Medium)
            .fontColor(AppTheme.TEXT_MAIN)
        }
        .width(34)
        .height(34)
        .borderRadius(17)
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
        .accessibilityGroup(true)
        .accessibilityText('增大文字')
        .id('settings-font-increase')
        .onClick((): void => {
          const next: number = fontScaleStore.stepSliderSize(FONT_SIZE_STEP_PERCENT, this.abilityContext());
          this.sliderBindValue = next;
          this.notifyStepDetent(next);
        })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .padding({
      left: SettingsLayout.ROW_PAD_L, right: SettingsLayout.ROW_PAD_R,
      top: 14, bottom: 14
    })
  }
}

/** 语音条实时预览：直接渲染真实 VoicePlayer 组件（本地模拟播放预览），保证 1:1 零误差。 */
@ComponentV2
export struct SettingsVoiceStylePreview {
  build() {
    Row() {
      VoicePlayer({ voice: PREVIEW_VOICE_CLIP, previewOnly: true })
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 10, bottom: 10 })
    .borderRadius(12)
    .backgroundColor(AppTheme.BG)
    .border({ width: 0.5, color: AppTheme.DIVIDER })
    .alignItems(VerticalAlign.Center)
  }
}

@ComponentV2
export struct SettingsFontSizeSheet {
  build() {
    Column() {
      Row() {
        Text('文字大小')
          .fontSize(18)
          .fontColor(AppTheme.TEXT_MAIN)
          .layoutWeight(1)
        Text(`${fontScaleStore.customSize} fp`)
          .fontSize(18)
          .fontColor(AppTheme.TEXT_MAIN)
      }
      .width('100%')
      .margin({ bottom: 28 })

      Row() {
        Text('A').fontSize(18).fontColor(AppTheme.TEXT_MAIN)
        Slider({
          value: fontScaleStore.customSize,
          min: FONT_SIZE_MIN,
          max: FONT_SIZE_MAX,
          step: 1,
          style: SliderStyle.InSet
        })
          .systemMaterial(sliderMaterial())
          .layoutWeight(1)
          .selectedColor(AppTheme.ACCENT)
          .onChange((value: number, mode: SliderChangeMode): void => {
            const context: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
            fontScaleStore.setCustomSize(value, context,
              mode !== SliderChangeMode.Begin && mode !== SliderChangeMode.Moving);
          })
          .margin({ left: 12, right: 12 })
        Text('A').fontSize(30).fontColor(AppTheme.TEXT_MAIN)
      }
      .width('100%')
    }
    .width('100%')
    .padding({ left: 24, right: 24, top: 26 })
  }
}
