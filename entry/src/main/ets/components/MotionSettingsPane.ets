/**
 * 设置 → 动效：全页收束为 3 张卡片（动效模式、弹簧手感、交互增强）。
 * 彻底移除旧 15 项调试开关、重复总开关与开屏启动方式。
 */
import { common } from '@kit.AbilityKit';
import {
  ALL_MOTION_MODES,
  ALL_SPRING_FEELS,
  MotionMode,
  SpringFeel,
  motionModeLabel,
  springFeelDescription,
  springFeelLabel
} from '../common/appearance/MotionConfig';
import {
  motionConfig,
  motionDisclosureTransition
} from '../common/appearance/MotionPolicy';
import { motionStore, MotionStore } from '../common/appearance/MotionStore';
import { haptics } from '../common/appearance/Haptics';
import { SettingsLayout } from '../common/appearance/SettingsLayout';
import { AppTheme } from '../theme/Theme';
import { CardSurfaceStyle } from '../common/appearance/CardSurfaceStyle';
import {
  SettingsCard,
  SettingsFooter,
  SettingsGroupTitle,
  SettingsNote,
  SettingsSegmentRow,
  SettingsSwitchRow
} from './SettingsComponents';

/** 卡片二：弹簧手感与交互测试区（动效模式关闭时整体置灰）。 */
@ComponentV2
struct SpringFeelCard {
  @Local prefs: MotionStore = motionStore;
  @Local capsuleScale: number = 1;
  @Local demoShifted: boolean = false;
  @Local demoExpanded: boolean = false;

  private context(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  private isDisabled(): boolean {
    return this.prefs.motionMode === 'off';
  }

  private feelLabels(): string[] {
    return ALL_SPRING_FEELS.map((feel: SpringFeel): string => springFeelLabel(feel));
  }

  private feelSelectedIndex(): number {
    const idx: number = ALL_SPRING_FEELS.indexOf(this.prefs.springFeel);
    return idx >= 0 ? idx : 0;
  }

  private toggleDemoSlide(): void {
    motionConfig.animate(this.getUIContext(), motionConfig.standardParam(), (): void => {
      this.demoShifted = !this.demoShifted;
    });
  }

  private toggleDemoExpand(): void {
    motionConfig.animate(this.getUIContext(), motionConfig.standardParam(), (): void => {
      this.demoExpanded = !this.demoExpanded;
    });
  }

  @Builder
  private CardBody() {
    Column({ space: 12 }) {
      Row({ space: 8 }) {
        Text('弹簧手感')
          .fontSize(SettingsLayout.LABEL_SIZE)
          .fontWeight(FontWeight.Medium)
          .fontColor(AppTheme.TEXT_MAIN)
          .layoutWeight(1)
        Text(this.isDisabled() ? '已停用' : springFeelLabel(this.prefs.springFeel))
          .fontSize(11)
          .fontColor(this.isDisabled() ? AppTheme.NOTE_TEXT : AppTheme.ACCENT_DARK)
          .padding({ left: 8, right: 8, top: 3, bottom: 3 })
          .borderRadius(8)
          .backgroundColor(this.isDisabled() ? AppTheme.SURFACE_MUTED : AppTheme.ACCENT_LIGHT)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      // 交互式弹簧手感测试区：按住松手测回弹 + 容器开关 + 容器展开动效演示
      Column({ space: 10 }) {
        Row({ space: 10 }) {
          Row({ space: 6 }) {
            SymbolGlyph($r('sys.symbol.wand_and_stars_fill'))
              .fontSize(15).maxFontScale(1)
              .fontColor([AppTheme.ACCENT])
            Text('按住试手感')
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor(AppTheme.TEXT_MAIN)
              .maxLines(1)
          }
          .layoutWeight(1)
          .height(40)
          .padding({ left: 14, right: 14 })
          .borderRadius(20)
          .backgroundColor(AppTheme.CARD)
          .border({ width: 0.5, color: AppTheme.DIVIDER })
          .shadow(CardSurfaceStyle.subtleShadow())
          .justifyContent(FlexAlign.Center)
          .alignItems(VerticalAlign.Center)
          .scale({ x: this.capsuleScale, y: this.capsuleScale })
          .id('motion-spring-test-capsule')
          .onTouch((event: TouchEvent): void => {
            if (this.isDisabled()) {
              this.capsuleScale = 1;
              return;
            }
            if (event.type === TouchType.Down) {
              motionConfig.animate(this.getUIContext(), motionConfig.responsiveParam(90), (): void => {
                this.capsuleScale = 0.92;
              });
            } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
              motionConfig.animate(this.getUIContext(), motionConfig.responsiveParam(140), (): void => {
                this.capsuleScale = 1;
              });
            }
          })
          .onClick((): void => {
            if (!this.isDisabled()) {
              this.toggleDemoSlide();
            }
          })

          // 演示开关滑块：点击观察弹簧阻尼
          Stack({ alignContent: Alignment.Start }) {
            Row()
              .width(40)
              .height(32)
              .borderRadius(16)
              .backgroundColor(AppTheme.ACCENT)
              .translate({ x: this.demoShifted ? 40 : 0, y: 0 })
          }
          .width(88)
          .height(40)
          .padding(4)
          .borderRadius(20)
          .backgroundColor(AppTheme.CARD)
          .border({ width: 0.5, color: AppTheme.DIVIDER })
          .accessibilityText('切换容器弹簧演示滑块')
          .onClick((): void => {
            if (!this.isDisabled()) {
              this.toggleDemoSlide();
            }
          })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        Row({ space: 4 }) {
          Text('展开效果预览')
            .fontSize(12)
            .fontColor(AppTheme.NOTE_TEXT)
            .layoutWeight(1)
          Text(this.demoExpanded ? '收起' : '体验')
            .fontSize(12)
            .fontColor(AppTheme.ACCENT)
          SymbolGlyph(this.demoExpanded ? $r('sys.symbol.chevron_up') : $r('sys.symbol.chevron_down'))
            .fontSize(12).maxFontScale(1)
            .fontColor([AppTheme.ACCENT])
        }
        .width('100%')
        .padding({ left: 4, right: 2, top: 2, bottom: 2 })
        .alignItems(VerticalAlign.Center)
        .onClick((): void => {
          if (!this.isDisabled()) {
            this.toggleDemoExpand();
          }
        })

        if (this.demoExpanded) {
          Column({ space: 4 }) {
            Text(`当前手感：${springFeelLabel(this.prefs.springFeel)}`)
              .fontSize(12.5)
              .fontWeight(FontWeight.Medium)
              .fontColor(AppTheme.TEXT_MAIN)
            Text(springFeelDescription(this.prefs.springFeel))
              .fontSize(12)
              .fontColor(AppTheme.NOTE_TEXT)
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .padding({ left: 12, right: 12, top: 10, bottom: 10 })
          .borderRadius(10)
          .backgroundColor(AppTheme.CARD)
          .transition(motionDisclosureTransition())
        }
      }
      .width('100%')
      .padding(12)
      .borderRadius(12)
      .backgroundColor(AppTheme.SURFACE_MUTED)
      .clip(true)

      SettingsSegmentRow({
        label: '手感风格',
        options: this.feelLabels(),
        selectedIndex: this.feelSelectedIndex(),
        compact: true,
        interactionEnabled: !this.isDisabled(),
        showDivider: false,
        onSelect: (index: number): void => {
          if (index >= 0 && index < ALL_SPRING_FEELS.length) {
            void this.prefs.setSpringFeel(ALL_SPRING_FEELS[index], this.context());
            this.toggleDemoSlide();
          }
        }
      }).id('motion-spring-feel-segment')
    }
    .width('100%')
    .padding({ left: SettingsLayout.ROW_PAD_L, right: SettingsLayout.ROW_PAD_R, top: 14, bottom: 8 })
    .opacity(this.isDisabled() ? 0.45 : 1)
    .enabled(!this.isDisabled())
  }

  build() {
    SettingsCard({ marginTop: SettingsLayout.GROUP_GAP, content: (): void => { this.CardBody(); } })
  }
}

@ComponentV2
export struct MotionSettingsPane {
  @Local prefs: MotionStore = motionStore;

  private context(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  private modeLabels(): string[] {
    return ALL_MOTION_MODES.map((mode: MotionMode): string => motionModeLabel(mode));
  }

  private modeSelectedIndex(): number {
    const idx: number = ALL_MOTION_MODES.indexOf(this.prefs.motionMode);
    return idx >= 0 ? idx : 0;
  }

  @Builder
  private MotionModeCardBody() {
    Column() {
      SettingsSegmentRow({
        label: '动效模式',
        options: this.modeLabels(),
        selectedIndex: this.modeSelectedIndex(),
        showDivider: false,
        onSelect: (index: number): void => {
          if (index >= 0 && index < ALL_MOTION_MODES.length) {
            void this.prefs.setMotionMode(ALL_MOTION_MODES[index], this.context());
          }
        }
      }).id('motion-mode-segment')

      if (this.prefs.systemReducedMotion) {
        Row({ space: 6 }) {
          SymbolGlyph($r('sys.symbol.info_circle'))
            .fontSize(13).maxFontScale(1)
            .fontColor([AppTheme.NOTE_TEXT])
          Text('系统已开启「减弱动态」，当前已自动降级过渡幅度。')
            .fontSize(12)
            .fontColor(AppTheme.NOTE_TEXT)
            .layoutWeight(1)
        }
        .width('100%')
        .padding({ left: SettingsLayout.ROW_PAD_L, right: SettingsLayout.ROW_PAD_R, bottom: 12 })
        .alignItems(VerticalAlign.Center)
      }
    }
    .width('100%')
  }

  @Builder
  private EnhancementRows() {
    SettingsSwitchRow({
      label: '一镜到底转场',
      sub: '查看图片与头像时的平滑展开过渡',
      checked: this.prefs.enableSharedTransition,
      interactionEnabled: this.prefs.motionMode !== 'off',
      showDivider: true,
      onToggle: (next: boolean): void => {
        void this.prefs.setSharedTransition(next, this.context());
      }
    }).id('motion-shared-transition')

    SettingsSwitchRow({
      label: '触控光效',
      sub: '点击与拖动滑块时的柔光反馈',
      checked: this.prefs.enableTouchGlow,
      interactionEnabled: this.prefs.motionMode !== 'off',
      showDivider: true,
      onToggle: (next: boolean): void => {
        void this.prefs.setTouchGlow(next, this.context());
      }
    }).id('motion-touch-glow')

    SettingsSwitchRow({
      label: '触感反馈',
      sub: '点赞、下拉刷新与调节滑块时的轻震反馈',
      checked: this.prefs.enableHaptics,
      showDivider: false,
      onToggle: (next: boolean): void => {
        void this.prefs.setHaptics(next, this.context());
        if (next) {
          haptics.tapLight();
        }
      }
    }).id('motion-haptics')
  }

  build() {
    Column() {
      // 卡片一：动效模式
      SettingsCard({
        content: (): void => { this.MotionModeCardBody(); }
      })
      SettingsFooter({
        text: '「完整」保留完整过渡动画；「简约」减弱位移与缩放；「关闭」停用过渡，即点即现。'
      })

      // 卡片二：弹簧手感
      SpringFeelCard()

      // 卡片三：交互增强
      SettingsGroupTitle({ title: '交互增强' })
      SettingsCard({
        content: (): void => { this.EnhancementRows(); }
      })

      if (this.prefs.systemMotionError.length > 0) {
        SettingsNote({ text: this.prefs.systemMotionError })
      }
      if (this.prefs.saveError.length > 0) {
        SettingsNote({ text: this.prefs.saveError })
      }
    }
    .width('100%')
  }
}
