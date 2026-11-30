/** 设置 → 操作与动效 → 细分动效设置：总览预设 + 可折叠分组与场景说明。 */
import { common } from '@kit.AbilityKit';
import {
  ARKUI_MOTIONS, DEFAULT_MOTION_MASK, HDS_MOTIONS, MotionEffect, MotionGroup, MotionOption
} from '../common/appearance/MotionConfig';
import { motionStore, MotionStore } from '../common/appearance/MotionStore';
import { SettingsLayout } from '../common/appearance/SettingsLayout';
import { AppTheme } from '../theme/Theme';
import { SettingsCard, SettingsNote, SettingsSwitchRow } from './SettingsComponents';

/** 简约流畅预设：保留核心页面过渡与弹窗动效，关闭粒子、受光、流光等高频特效。 */
const LITE_MOTION_MASK: number = (1 << MotionEffect.SYSTEM_POPUP)
  | (1 << MotionEffect.FADE)
  | (1 << MotionEffect.MOVE)
  | (1 << MotionEffect.SCALE)
  | (1 << MotionEffect.SPRING)
  | (1 << MotionEffect.SHARED_ELEMENT);

const PRESET_LABELS: string[] = ['完整动效', '简约流畅', '全部关闭'];

function effectDescription(effect: MotionEffect): string {
  switch (effect) {
    case MotionEffect.DEFORMATION: return '按钮与控件按压微形变反馈';
    case MotionEffect.TOUCH_LIGHT: return '触控时的跟随柔光效果';
    case MotionEffect.SYSTEM_POPUP: return '菜单与气泡弹层进出过渡';
    case MotionEffect.SLIDER_PARTICLES: return '拖动滑块时的粒子反馈';
    case MotionEffect.FADE: return '页面与元素显隐渐入渐出';
    case MotionEffect.MOVE: return '页面切换与列表位移过渡';
    case MotionEffect.SCALE: return '卡片、按钮与看图缩放过渡';
    case MotionEffect.ROTATE: return '刷新与箭头等图标旋转动画';
    case MotionEffect.SPRING: return '下拉与边缘回弹物理手感';
    case MotionEffect.SHARED_ELEMENT: return '看图与头像一镜到底转场';
    case MotionEffect.HDS_SCROLL_BLUR: return '顶栏随列表滚动渐显模糊';
    case MotionEffect.HDS_POINT_LIGHT: return '控件表面点光源高光层次';
    case MotionEffect.HDS_EDGE_FLOW: return '容器边缘动态流光轮廓';
    case MotionEffect.HDS_BACKGROUND_FLOW: return '背景柔和动态流光渲染';
    case MotionEffect.HDS_PRESS_LIGHT: return '按压触发的材质光晕反馈';
    default: return '';
  }
}

/** 独立可折叠动效分组组件：内部持有 @Local expanded，规避 @Builder 值传参不触发重绘的问题。 */
@ComponentV2
struct MotionGroupSection {
  @Param title: string = '';
  @Param groupLabel: string = '';
  @Param group: MotionGroup = MotionGroup.ARKUI;
  @Param options: MotionOption[] = [];
  @Local prefs: MotionStore = motionStore;
  @Local expanded: boolean = true;

  private context(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  private activeCount(): number {
    if (!this.prefs.groupEnabled(this.group)) { return 0; }
    let count: number = 0;
    for (let i = 0; i < this.options.length; i++) {
      if (this.prefs.selectedOf(this.options[i].effect)) { count++; }
    }
    return count;
  }

  private groupChecked(): boolean {
    return this.group === MotionGroup.ARKUI ? this.prefs.arkuiEnabled : this.prefs.hdsEnabled;
  }

  build() {
    Column() {
      Row({ space: 6 }) {
        Text(this.title)
          .fontSize(SettingsLayout.SUB_SIZE)
          .fontWeight(FontWeight.Medium)
          .fontColor(AppTheme.NOTE_TEXT)
          .layoutWeight(1)
        Text(`${this.activeCount()}/${this.options.length}`)
          .fontSize(12)
          .fontColor(AppTheme.VALUE_TEXT)
        Text(this.expanded ? '收起' : '展开')
          .fontSize(12)
          .fontColor(AppTheme.ACCENT)
        SymbolGlyph(this.expanded ? $r('sys.symbol.chevron_up') : $r('sys.symbol.chevron_down'))
          .fontSize(13).maxFontScale(1)
          .fontColor([AppTheme.ACCENT])
      }
      .width('100%')
      .constraintSize({ minHeight: 36 })
      .padding({ left: 12, right: 10, top: 6, bottom: 6 })
      .margin({ top: 10, bottom: 4 })
      .backgroundColor(Color.Transparent)
      .alignItems(VerticalAlign.Center)
      .onClick((): void => {
        this.expanded = !this.expanded;
      })

      Column() {
        SettingsSwitchRow({
          label: this.groupLabel,
          checked: this.groupChecked(),
          interactionEnabled: this.prefs.enabled,
          showDivider: this.expanded,
          onToggle: (next: boolean): void => { void this.prefs.setGroup(this.group, next, this.context()); }
        })
          .id(this.group === MotionGroup.ARKUI ? 'motion-arkui' : 'motion-hds')

        if (this.expanded) {
          ForEach(this.options, (option: MotionOption, index: number) => {
            SettingsSwitchRow({
              label: option.label,
              sub: effectDescription(option.effect),
              checked: this.prefs.selectedOf(option.effect),
              interactionEnabled: this.prefs.groupEnabled(this.group),
              showDivider: index < this.options.length - 1,
              onToggle: (next: boolean): void => { void this.prefs.setEffect(option.effect, next, this.context()); }
            })
              .id(`motion-effect-${option.effect}`)
          }, (option: MotionOption): string => `${option.effect}`)
        }
      }
      .width('100%')
      .backgroundColor(AppTheme.CARD)
      .borderRadius(SettingsLayout.CARD_RADIUS)
      .clip(true)
    }
    .width('100%')
  }
}

@ComponentV2
export struct MotionSettingsPane {
  @Local prefs: MotionStore = motionStore;

  private context(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  private activeCountIn(group: MotionGroup, options: MotionOption[]): number {
    if (!this.prefs.groupEnabled(group)) { return 0; }
    let count: number = 0;
    for (let i = 0; i < options.length; i++) {
      if (this.prefs.selectedOf(options[i].effect)) { count++; }
    }
    return count;
  }

  private totalActiveCount(): number {
    return this.activeCountIn(MotionGroup.ARKUI, ARKUI_MOTIONS)
      + this.activeCountIn(MotionGroup.HDS, HDS_MOTIONS);
  }

  private activePresetIndex(): number {
    if (!this.prefs.enabled) { return 2; }
    if (this.prefs.arkuiEnabled && this.prefs.hdsEnabled && this.prefs.selected === DEFAULT_MOTION_MASK) {
      return 0;
    }
    if (this.prefs.arkuiEnabled && !this.prefs.hdsEnabled && this.prefs.selected === LITE_MOTION_MASK) {
      return 1;
    }
    return -1;
  }

  private selectPreset(index: number): void {
    const ctx: common.UIAbilityContext = this.context();
    if (index === 0) {
      void this.prefs.applyPreset(true, true, true, DEFAULT_MOTION_MASK, ctx);
    } else if (index === 1) {
      void this.prefs.applyPreset(true, true, false, LITE_MOTION_MASK, ctx);
    } else if (index === 2) {
      void this.prefs.setEnabled(false, ctx);
    }
  }

  private summarySubtitle(): string {
    if (this.prefs.systemReducedMotion) {
      return '系统已开启减少动态效果，自定义过渡已简化';
    }
    if (!this.prefs.enabled) {
      return '已关闭全部应用动效';
    }
    const total: number = ARKUI_MOTIONS.length + HDS_MOTIONS.length;
    return `当前已启用 ${this.totalActiveCount()} / ${total} 项`;
  }

  @Builder
  HeroCard() {
    Column() {
      Row({ space: 12 }) {
        Row() {
          SymbolGlyph($r('sys.symbol.wand_and_stars_fill'))
            .fontSize(20).maxFontScale(1)
            .fontColor([Color.White])
        }
        .width(40)
        .height(40)
        .borderRadius(11)
        .linearGradient({
          direction: GradientDirection.Bottom,
          colors: [['#9270F8', 0.0], ['#663FD6', 1.0]]
        })
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)

        Column({ space: 3 }) {
          Text('界面动效')
            .fontSize(SettingsLayout.LABEL_SIZE)
            .fontWeight(FontWeight.Medium)
            .fontColor(AppTheme.TEXT_MAIN)
          Text(this.summarySubtitle())
            .fontSize(12)
            .fontColor(AppTheme.NOTE_TEXT)
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        Toggle({ type: ToggleType.Switch, isOn: this.prefs.enabled })
          .selectedColor(AppTheme.ACCENT)
          .onChange((isOn: boolean): void => {
            if (isOn !== this.prefs.enabled) {
              void this.prefs.setEnabled(isOn, this.context());
            }
          })
          .id('motion-master')
      }
      .width('100%')
      .padding({ left: SettingsLayout.ROW_PAD_L, right: SettingsLayout.ROW_PAD_R, top: 14, bottom: 12 })
      .alignItems(VerticalAlign.Center)

      Divider()
        .color(AppTheme.DIVIDER)
        .strokeWidth(0.5)
        .margin({ left: SettingsLayout.ROW_PAD_L })

      Column({ space: 8 }) {
        Row() {
          Text('快捷方案')
            .fontSize(SettingsLayout.SUB_SIZE)
            .fontColor(AppTheme.NOTE_TEXT)
            .layoutWeight(1)
          if (this.activePresetIndex() < 0) {
            Text('自定义组合')
              .fontSize(11)
              .fontColor(AppTheme.ACCENT_DARK)
              .padding({ left: 7, right: 7, top: 2, bottom: 2 })
              .borderRadius(8)
              .backgroundColor(AppTheme.ACCENT_LIGHT)
          }
        }
        .width('100%')

        Row({ space: 3 }) {
          ForEach(PRESET_LABELS, (label: string, index: number) => {
            Row() {
              Text(label)
                .fontSize(13)
                .fontWeight(this.activePresetIndex() === index ? FontWeight.Medium : FontWeight.Regular)
                .fontColor(this.activePresetIndex() === index ? AppTheme.ACCENT : AppTheme.TEXT_SUB)
            }
            .layoutWeight(1)
            .height(34)
            .borderRadius(8)
            .backgroundColor(this.activePresetIndex() === index ? AppTheme.CARD : Color.Transparent)
            .border({ width: this.activePresetIndex() === index ? 0.5 : 0, color: AppTheme.DIVIDER })
            .shadow(this.activePresetIndex() === index
              ? { radius: 4, color: '#12000000', offsetX: 0, offsetY: 1 }
              : { radius: 0, color: Color.Transparent })
            .justifyContent(FlexAlign.Center)
            .alignItems(VerticalAlign.Center)
            .onClick((): void => { this.selectPreset(index); })
          }, (label: string, index: number) => `motion_preset_${index}_${label}_${this.activePresetIndex() === index ? 1 : 0}`)
        }
        .width('100%')
        .padding(3)
        .borderRadius(10)
        .backgroundColor(AppTheme.SURFACE_MUTED)
      }
      .width('100%')
      .padding({ left: SettingsLayout.ROW_PAD_L, right: SettingsLayout.ROW_PAD_R, top: 10, bottom: 14 })
    }
    .width('100%')
  }

  build() {
    Column() {
      SettingsCard({ content: (): void => { this.HeroCard(); } })

      MotionGroupSection({
        title: '基础过渡与交互',
        groupLabel: '基础交互动效',
        group: MotionGroup.ARKUI,
        options: ARKUI_MOTIONS
      })

      MotionGroupSection({
        title: '光影与模糊特效',
        groupLabel: '光影与模糊特效',
        group: MotionGroup.HDS,
        options: HDS_MOTIONS
      })

      if (this.prefs.systemMotionError.length > 0) {
        SettingsNote({ text: this.prefs.systemMotionError })
      }
      if (this.prefs.saveError.length > 0) {
        SettingsNote({ text: this.prefs.saveError })
      }
    }.width('100%')
  }
}
