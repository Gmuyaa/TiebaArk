/** 设置页共享行、分组、分段胶囊与状态组件，尺寸来自 SettingsLayout，颜色来自 AppTheme。 */
import { AppTheme } from '../theme/Theme';
import { SettingsLayout, summaryGoesBelow } from '../common/appearance/SettingsLayout';
import { fontScaleStore } from '../common/appearance/FontSizeScaleStore';
import { fontSizeScaleOf } from '../common/appearance/FontSizeScale';
import { SettingsOptionItem } from '../model/SettingsModel';
import { materialManager } from '../common/material/MaterialManager';
import { MaterialSlot } from '../common/material/MaterialConfig';
import { motionConfig, popupMotion, sliderMaterial } from '../common/appearance/MotionPolicy';
import { LengthMetrics } from '@kit.ArkUI';
import { ForumAvatarImage, forumAvatarRadius } from './ForumAvatarImage';

/** 当前应用字体缩放比：摘要换行判定要按实际渲染尺寸算。 */
export function settingsFontScale(): number {
  return fontSizeScaleOf(fontScaleStore.pref, fontScaleStore.systemScale, fontScaleStore.customSize);
}

/** 摘要是否应放到名称下方（转调纯逻辑，Node 侧同源）。 */
export function summaryBelow(label: string, summary: string): boolean {
  const scale: number = settingsFontScale();
  return summaryGoesBelow(label, summary, SettingsLayout.LABEL_SIZE * scale, SettingsLayout.VALUE_SIZE * scale);
}

/** 卡片：圆角 + 卡底 + 裁剪，内容由调用方以 @BuilderParam 传入。 */
@ComponentV2
export struct SettingsCard {
  @Param marginTop: number = 0;
  @BuilderParam content: () => void = this.emptyContent;

  @Builder
  emptyContent() {
  }

  build() {
    Column() {
      this.content()
    }
    .width('100%')
    .backgroundColor(AppTheme.CARD)
    .borderRadius(SettingsLayout.CARD_RADIUS)
    .margin({ top: this.marginTop })
    .clip(true)
  }
}

/** 分组标题：仅作视觉分区，不构成中转页。 */
@ComponentV2
export struct SettingsGroupTitle {
  @Param title: string = '';
  @Param first: boolean = false;

  build() {
    Text(this.title)
      .fontSize(SettingsLayout.SUB_SIZE)
      .fontWeight(FontWeight.Medium)
      .fontColor(AppTheme.NOTE_TEXT)
      .width('100%')
      .padding({ left: 12, right: 4 })
      .margin({ top: this.first ? 0 : 16, bottom: SettingsLayout.GROUP_TITLE_GAP })
  }
}

/** 行外壳：统一最小高度、内距与底部分隔线；选项行还在这里挂选项弹层。 */
@ComponentV2
struct RowShell {
  private menuVisible: boolean = false;
  @Param tall: boolean = false;
  @Param showDivider: boolean = true;
  @Param dividerInset: number = SettingsLayout.ROW_PAD_L;
  @Param onTap: () => void = (): void => {};
  @Param clickable: boolean = true;
  @Param popupOpen: boolean = false;
  @Param popupItems: SettingsOptionItem[] = [];
  @Event onPopupPick: (index: number) => void = (_index: number): void => {};
  @Event onPopupClosed: () => void = (): void => {};
  @BuilderParam content: () => void = this.emptyContent;

  @Builder
  emptyContent() {
  }

  @Builder
  shellContent() {
    Column() {
      Row() {
        this.content()
      }
      .width('100%')
      .constraintSize({ minHeight: this.tall ? SettingsLayout.ROW_MIN_H_TALL : SettingsLayout.ROW_MIN_H })
      .padding({
        left: SettingsLayout.ROW_PAD_L, right: SettingsLayout.ROW_PAD_R,
        top: SettingsLayout.ROW_PAD_V, bottom: SettingsLayout.ROW_PAD_V
      })

      if (this.showDivider) {
        Divider()
          .color(AppTheme.DIVIDER)
          .strokeWidth(0.5)
          .margin({ left: this.dividerInset })
      }
    }
    .width('100%')
  }

  build() {
    if (this.popupItems.length > 0) {
      Column() { this.shellContent(); }.width('100%')
        .onClick((): void => {
          if (this.clickable) { this.onTap(); }
        })
        .bindMenu(this.popupOpen, this.menu, {
          placement: Placement.BottomRight, enableArrow: false, mask: false,
          borderRadius: SettingsLayout.POPUP_RADIUS,
          targetSpace: LengthMetrics.vp(SettingsLayout.POPUP_TARGET_SPACE),
          systemMaterial: materialManager.officialOf(MaterialSlot.SHEET), transition: popupMotion(),
          onAppear: (): void => { this.menuVisible = true; },
          onDisappear: (): void => {
            const wasVisible: boolean = this.menuVisible;
            this.menuVisible = false;
            if (wasVisible && this.popupOpen) { this.onPopupClosed(); }
          }
        })
    } else {
      Column() { this.shellContent(); }.width('100%')
        .onClick((): void => { if (this.clickable) { this.onTap(); } })
    }
  }

  @Builder
  menu() {
    Menu() {
      ForEach(this.popupItems, (item: SettingsOptionItem, index: number) => {
        MenuItem(this.menuRow(item))
          .padding(0)
          .enabled(item.enabled !== false)
          .onClick((): void => {
            if (item.enabled !== false) { this.onPopupPick(index); }
          })
      }, (item: SettingsOptionItem) => `${item.key}_${item.selected ? 1 : 0}_${item.enabled === false ? 0 : 1}`)
    }
    .width(SettingsLayout.POPUP_W).radius(SettingsLayout.POPUP_RADIUS)
    .menuItemDivider({
      strokeWidth: LengthMetrics.vp(SettingsLayout.POPUP_LINE_H), color: AppTheme.POPUP_LINE,
      startMargin: LengthMetrics.vp(SettingsLayout.POPUP_LINE_INSET),
      endMargin: LengthMetrics.vp(SettingsLayout.POPUP_LINE_INSET)
    })
  }

  @Builder
  menuRow(item: SettingsOptionItem) {
    Row() {
      Text(item.label)
        .fontSize(SettingsLayout.POPUP_LABEL_SIZE)
        .fontColor(item.enabled === false ? AppTheme.NOTE_TEXT : AppTheme.TEXT_MAIN)
        .opacity(item.enabled === false ? 0.5 : 1)
        .layoutWeight(1)
      if (item.selected) {
        SymbolGlyph($r('sys.symbol.checkmark'))
          .fontSize(SettingsLayout.POPUP_LABEL_SIZE + 4).maxFontScale(1)
          .fontColor([AppTheme.ACCENT])
      }
    }
    .width('100%')
    .constraintSize({ minHeight: SettingsLayout.POPUP_ROW_H })
    .padding({
      left: SettingsLayout.POPUP_PAD_L, right: SettingsLayout.POPUP_PAD_R,
      top: 8, bottom: 8
    })
  }
}

@Component
struct RowChevron {
  build() {
    SymbolGlyph($r('sys.symbol.chevron_right'))
      .fontSize(SettingsLayout.CHEVRON_SIZE).maxFontScale(1)
      .fontColor([AppTheme.CHEVRON_TINT])
      .margin({ right: SettingsLayout.CHEVRON_INSET })
  }
}

/**
 * 入口行：支持单色图标或精致微渐变实彩圆角徽章（纯白字形）+ 名称 + 预览图（可选）+ 摘要 + 箭头。
 */
@ComponentV2
export struct SettingsEntryRow {
  @Param label: string = '';
  @Param sub: string = '';
  @Param summary: string = '';
  @Param icon: Resource | undefined = undefined;
  /** 独立单色图标染色（不传 badgeStart/badgeEnd 时生效）。 */
  @Param iconColor: ResourceColor | undefined = undefined;
  /** 微渐变实彩徽章起止色（传非空串启用精致纯白图标徽章）。 */
  @Param badgeStart: string = '';
  @Param badgeEnd: string = '';
  @Param imageIcon: Resource | undefined = undefined;
  @Param previewImage: Resource | undefined = undefined;
  @Param avatarUrl: string = '';
  @Param avatarName: string = '';
  @Param showChevron: boolean = true;
  @Param showDivider: boolean = true;
  @Event onTap: () => void = (): void => {};

  private hasAvatar(): boolean {
    return this.avatarUrl.length > 0 || this.avatarName.length > 0;
  }

  private hasGradientBadge(): boolean {
    return this.icon !== undefined && this.badgeStart.length > 0 && this.badgeEnd.length > 0;
  }

  private computedDividerInset(): number {
    if (this.hasGradientBadge()) {
      return SettingsLayout.ROW_PAD_L + SettingsLayout.ICON_BADGE_SIZE + 12;
    }
    if (this.icon !== undefined || this.imageIcon !== undefined || this.hasAvatar()) {
      return 52;
    }
    return SettingsLayout.ROW_PAD_L;
  }

  build() {
    RowShell({
      tall: this.sub.length > 0,
      showDivider: this.showDivider,
      dividerInset: this.computedDividerInset(),
      onTap: this.onTap,
      content: (): void => {
        this.entryContent();
      }
    })
  }

  @Builder
  entryContent() {
    if (this.hasAvatar()) {
      ForumAvatarImage({
        url: this.avatarUrl, forumName: this.avatarName,
        avatarSize: SettingsLayout.ICON_BOX, radius: forumAvatarRadius(SettingsLayout.ICON_BOX)
      })
        .margin({ right: 12 })
    } else if (this.hasGradientBadge() && this.icon !== undefined) {
      Row() {
        SymbolGlyph(this.icon)
          .fontSize(SettingsLayout.ICON_BADGE_GLYPH).maxFontScale(1)
          .fontWeight(FontWeight.Medium)
          .fontColor([Color.White])
      }
      .width(SettingsLayout.ICON_BADGE_SIZE)
      .height(SettingsLayout.ICON_BADGE_SIZE)
      .borderRadius(SettingsLayout.ICON_BADGE_RADIUS)
      .linearGradient({
        direction: GradientDirection.Bottom,
        colors: [[this.badgeStart, 0.0], [this.badgeEnd, 1.0]]
      })
      .shadow({ radius: 4, color: '#18000000', offsetX: 0, offsetY: 1 })
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)
      .margin({ right: 12 })
    } else if (this.icon !== undefined) {
      Row() {
        SymbolGlyph(this.icon)
          .fontSize(22).maxFontScale(1)
          .fontColor([this.iconColor ?? AppTheme.ICON])
      }
      .width(SettingsLayout.ICON_BOX)
      .height(SettingsLayout.ICON_BOX)
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)
      .margin({ right: 12 })
    } else if (this.imageIcon !== undefined) {
      Image(this.imageIcon).width(SettingsLayout.ICON_BOX).height(SettingsLayout.ICON_BOX)
        .fillColor(AppTheme.ICON).margin({ right: 12 })
    }
    Column({ space: 3 }) {
      Text(this.label)
        .fontSize(SettingsLayout.LABEL_SIZE)
        .fontColor(AppTheme.TEXT_MAIN)
        .width('100%')
      if (this.sub.length > 0) {
        Text(this.sub)
          .fontSize(SettingsLayout.SUB_SIZE)
          .fontColor(AppTheme.NOTE_TEXT)
          .width('100%')
      } else if (summaryBelow(this.label, this.summary)) {
        Text(this.summary)
          .fontSize(SettingsLayout.SUB_SIZE)
          .fontColor(AppTheme.NOTE_TEXT)
          .width('100%')
      }
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Start)

    if (this.previewImage !== undefined) {
      Image(this.previewImage)
        .width(26)
        .height(26)
        .borderRadius(7)
        .objectFit(ImageFit.Cover)
        .margin({ left: 8 })
    }
    if (this.summary.length > 0 && (this.sub.length > 0 || !summaryBelow(this.label, this.summary))) {
      Text(this.summary)
        .fontSize(SettingsLayout.VALUE_SIZE)
        .fontColor(AppTheme.VALUE_TEXT)
        .margin({ left: 8, right: SettingsLayout.CHEVRON_INSET })
    }
    if (this.showChevron) {
      RowChevron()
    }
  }
}

@ComponentV2
export struct SettingsOptionRow {
  @Param label: string = '';
  @Param value: string = '';
  @Param interactionEnabled: boolean = true;
  @Param showDivider: boolean = true;
  @Param popupOpen: boolean = false;
  @Param items: SettingsOptionItem[] = [];
  @Event onTap: () => void = (): void => {};
  @Event onPick: (index: number) => void = (_index: number): void => {};
  @Event onPopupClosed: () => void = (): void => {};

  build() {
    RowShell({
      showDivider: this.showDivider,
      clickable: this.interactionEnabled,
      onTap: (): void => {
        if (this.interactionEnabled) { this.onTap(); }
      },
      popupOpen: this.interactionEnabled && this.popupOpen,
      popupItems: this.items,
      onPopupPick: this.onPick,
      onPopupClosed: this.onPopupClosed,
      content: (): void => {
        this.optionContent();
      }
    }).enabled(this.interactionEnabled).opacity(this.interactionEnabled ? 1 : 0.4)
  }

  @Builder
  optionContent() {
    Column({ space: 3 }) {
      Text(this.label)
        .fontSize(SettingsLayout.LABEL_SIZE)
        .fontColor(AppTheme.TEXT_MAIN)
        .width('100%')
      if (summaryBelow(this.label, this.value)) {
        Text(this.value)
          .fontSize(SettingsLayout.SUB_SIZE)
          .fontColor(AppTheme.NOTE_TEXT)
          .width('100%')
      }
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Start)
    if (this.value.length > 0 && !summaryBelow(this.label, this.value)) {
      Text(this.value)
        .fontSize(SettingsLayout.VALUE_SIZE)
        .fontColor(AppTheme.VALUE_TEXT)
        .margin({ left: 12, right: SettingsLayout.CHEVRON_INSET })
    }
    RowChevron()
  }
}

/** 分段胶囊选择行：支持双排全宽或单行右侧紧凑模式（大字号自动回落双排防截断），滑块高亮平滑跟随。 */
@ComponentV2
export struct SettingsSegmentRow {
  @Param label: string = '';
  @Param options: string[] = [];
  @Param selectedIndex: number = 0;
  @Param disabledIndices: number[] = [];
  @Param compact: boolean = false;
  @Param interactionEnabled: boolean = true;
  @Param showDivider: boolean = true;
  @Event onSelect: (index: number) => void = (_index: number): void => {};
  @Local private trackWidth: number = 0;

  private isOptionDisabled(index: number): boolean {
    return !this.interactionEnabled || this.disabledIndices.indexOf(index) >= 0;
  }

  private useInlineLayout(): boolean {
    return this.compact && this.options.length === 2 && settingsFontScale() <= 1.15;
  }

  private compactSlotWidth(): number {
    let maxChars: number = 0;
    for (let i = 0; i < this.options.length; i++) {
      if (this.options[i].length > maxChars) {
        maxChars = this.options[i].length;
      }
    }
    return maxChars >= 4 ? 72 : 58;
  }

  private slotWidth(fullWidth: boolean): number {
    if (this.options.length === 0) {
      return 0;
    }
    if (!fullWidth) {
      return this.compactSlotWidth();
    }
    return this.trackWidth > 0 ? this.trackWidth / this.options.length : 0;
  }

  @Builder
  private SegmentPill(fullWidth: boolean) {
    Row() {
      Stack({ alignContent: Alignment.Start }) {
        if (this.options.length > 0 && this.selectedIndex >= 0
          && this.selectedIndex < this.options.length && this.slotWidth(fullWidth) > 0) {
          Row()
            .width(this.slotWidth(fullWidth))
            .height(fullWidth ? SettingsLayout.SEGMENT_H : 30)
            .borderRadius(SettingsLayout.SEGMENT_RADIUS - 2)
            .backgroundColor(AppTheme.CARD)
            .shadow({ radius: 4, color: '#14000000', offsetX: 0, offsetY: 1 })
            .translate({ x: this.selectedIndex * this.slotWidth(fullWidth), y: 0 })
            .animation(motionConfig.responsiveParam())
            .hitTestBehavior(HitTestMode.None)
        }

        Row({ space: 0 }) {
          ForEach(this.options, (optionLabel: string, index: number) => {
            Row() {
              Text(optionLabel)
                .fontSize(fullWidth ? SettingsLayout.VALUE_SIZE : 13)
                .fontWeight(index === this.selectedIndex ? FontWeight.Medium : FontWeight.Regular)
                .fontColor(this.isOptionDisabled(index)
                  ? AppTheme.NOTE_TEXT
                  : (index === this.selectedIndex ? AppTheme.ACCENT : AppTheme.TEXT_SUB))
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
            .width(fullWidth ? undefined : this.compactSlotWidth())
            .layoutWeight(fullWidth ? 1 : 0)
            .height(fullWidth ? SettingsLayout.SEGMENT_H : 30)
            .padding({ left: fullWidth ? 6 : 4, right: fullWidth ? 6 : 4 })
            .backgroundColor(Color.Transparent)
            .opacity(this.isOptionDisabled(index) ? 0.42 : 1)
            .justifyContent(FlexAlign.Center)
            .alignItems(VerticalAlign.Center)
            .enabled(!this.isOptionDisabled(index))
            .onClick((): void => {
              if (!this.isOptionDisabled(index) && index !== this.selectedIndex) {
                this.onSelect(index);
              }
            })
          }, (optionLabel: string, index: number) => `seg_${index}_${optionLabel}`)
        }
        .width(fullWidth ? '100%' : this.options.length * this.compactSlotWidth())
      }
      .width(fullWidth ? '100%' : this.options.length * this.compactSlotWidth())
      .onAreaChange((_old: Area, area: Area): void => {
        const w: number = Number(area.width);
        if (w > 0 && Math.abs(w - this.trackWidth) > 0.5) {
          this.trackWidth = w;
        }
      })
    }
    .width(fullWidth ? '100%' : undefined)
    .padding(SettingsLayout.SEGMENT_PAD)
    .borderRadius(SettingsLayout.SEGMENT_RADIUS)
    .backgroundColor(AppTheme.SURFACE_MUTED)
  }

  build() {
    Column() {
      if (this.useInlineLayout()) {
        Row({ space: 12 }) {
          Text(this.label)
            .fontSize(SettingsLayout.LABEL_SIZE)
            .fontColor(AppTheme.TEXT_MAIN)
            .layoutWeight(1)
          this.SegmentPill(false)
        }
        .width('100%')
        .constraintSize({ minHeight: SettingsLayout.ROW_MIN_H })
        .padding({
          left: SettingsLayout.ROW_PAD_L, right: SettingsLayout.ROW_PAD_R,
          top: 10, bottom: 10
        })
        .alignItems(VerticalAlign.Center)
      } else {
        Column({ space: 10 }) {
          Text(this.label)
            .fontSize(SettingsLayout.LABEL_SIZE)
            .fontColor(AppTheme.TEXT_MAIN)
            .width('100%')
          this.SegmentPill(true)
        }
        .width('100%')
        .padding({
          left: SettingsLayout.ROW_PAD_L, right: SettingsLayout.ROW_PAD_R,
          top: 12, bottom: 12
        })
      }

      if (this.showDivider) {
        Divider()
          .color(AppTheme.DIVIDER)
          .strokeWidth(0.5)
          .margin({ left: SettingsLayout.ROW_PAD_L })
      }
    }
    .width('100%')
    .enabled(this.interactionEnabled)
    .opacity(this.interactionEnabled ? 1 : 0.4)
  }
}

/** 开关行：名称 + 可选说明 + 开关（整行可点，避免双触发）。 */
@ComponentV2
export struct SettingsSwitchRow {
  @Param label: string = '';
  @Param sub: string = '';
  @Param checked: boolean = false;
  @Param interactionEnabled: boolean = true;
  @Param showDivider: boolean = true;
  @Event onToggle: (next: boolean) => void = (_next: boolean): void => {};

  build() {
    RowShell({
      tall: this.sub.length > 0,
      showDivider: this.showDivider,
      clickable: this.interactionEnabled,
      onTap: (): void => {
        if (this.interactionEnabled) { this.onToggle(!this.checked); }
      },
      content: (): void => {
        this.switchContent();
      }
    }).enabled(this.interactionEnabled).opacity(this.interactionEnabled ? 1 : 0.4)
  }

  @Builder
  switchContent() {
    Column({ space: 3 }) {
      Text(this.label)
        .fontSize(SettingsLayout.LABEL_SIZE)
        .fontColor(AppTheme.TEXT_MAIN)
        .width('100%')
      if (this.sub.length > 0) {
        Text(this.sub)
          .fontSize(SettingsLayout.SUB_SIZE)
          .fontColor(AppTheme.NOTE_TEXT)
          .width('100%')
      }
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Start)

    Toggle({ type: ToggleType.Switch, isOn: this.checked })
      .enabled(this.interactionEnabled)
      .selectedColor(AppTheme.ACCENT)
      .switchPointColor(AppTheme.ON_ACCENT)
      .hitTestBehavior(HitTestMode.None)
  }
}

/** 信息行：名称 + 值；支持可选「仅查看」徽标或点按复制。 */
@ComponentV2
export struct SettingsInfoRow {
  @Param label: string = '';
  @Param value: string = '';
  @Param sub: string = '';
  @Param badgeTag: string = '';
  @Param copyable: boolean = false;
  @Param showDivider: boolean = true;
  @Param labelColor: string = '';
  @Event onCopy: () => void = (): void => {};

  build() {
    RowShell({
      tall: this.sub.length > 0,
      showDivider: this.showDivider,
      clickable: this.copyable,
      onTap: (): void => {
        if (this.copyable) { this.onCopy(); }
      },
      content: (): void => {
        this.infoContent();
      }
    })
  }

  @Builder
  infoContent() {
    Column({ space: 3 }) {
      Row({ space: 6 }) {
        Text(this.label)
          .fontSize(SettingsLayout.LABEL_SIZE)
          .fontColor(this.labelColor.length > 0 ? this.labelColor : AppTheme.TEXT_MAIN)
        if (this.badgeTag.length > 0) {
          Text(this.badgeTag)
            .fontSize(11)
            .fontColor(AppTheme.NOTE_TEXT)
            .padding({ left: 6, right: 6, top: 2, bottom: 2 })
            .borderRadius(6)
            .backgroundColor(AppTheme.SURFACE_MUTED)
        }
      }
      .alignItems(VerticalAlign.Center)

      if (this.sub.length > 0) {
        Text(this.sub)
          .fontSize(SettingsLayout.SUB_SIZE)
          .fontColor(AppTheme.NOTE_TEXT)
          .width('100%')
      }
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Start)

    if (this.value.length > 0) {
      Text(this.value)
        .fontSize(SettingsLayout.VALUE_SIZE)
        .fontColor(AppTheme.VALUE_TEXT)
        .margin({ left: 12 })
    }
    if (this.copyable) {
      SymbolGlyph($r('sys.symbol.doc_text_on_doc_text'))
        .fontSize(14).maxFontScale(1)
        .fontColor([AppTheme.CHEVRON_TINT])
        .margin({ left: 6 })
    }
  }
}

export enum SettingsActionTone {
  ACCENT = 0,
  DANGER = 1
}

@ComponentV2
export struct SettingsActionRow {
  @Param label: string = '';
  @Param busyLabel: string = '';
  @Param busy: boolean = false;
  @Param tone: SettingsActionTone = SettingsActionTone.ACCENT;
  @Param showDivider: boolean = false;
  @Event onTap: () => void = (): void => {};

  build() {
    RowShell({
      showDivider: this.showDivider,
      clickable: !this.busy,
      onTap: this.onTap,
      content: (): void => {
        this.actionContent();
      }
    })
  }

  @Builder
  actionContent() {
    Text(this.busy && this.busyLabel.length > 0 ? this.busyLabel : this.label)
      .fontSize(SettingsLayout.LABEL_SIZE)
      .fontWeight(FontWeight.Medium)
      .fontColor(this.tone === SettingsActionTone.DANGER ? AppTheme.DANGER_TEXT : AppTheme.ACCENT)
      .textAlign(TextAlign.Center)
      .width('100%')
      .opacity(this.busy ? 0.55 : 1)
  }
}

export enum SettingsStatusKind {
  LOADING = 0,
  EMPTY = 1,
  ERROR = 2,
  LOGIN = 3
}

@ComponentV2
export struct SettingsStatusLine {
  @Param kind: SettingsStatusKind = SettingsStatusKind.LOADING;
  @Param message: string = '';
  @Param retryLabel: string = '';
  @Event onRetry: () => void = (): void => {};

  build() {
    Row() {
      Text(this.text())
        .fontSize(SettingsLayout.VALUE_SIZE)
        .fontColor(this.kind === SettingsStatusKind.ERROR ? AppTheme.DANGER_TEXT : AppTheme.NOTE_TEXT)
        .layoutWeight(1)
      if (this.retryLabel.length > 0) {
        Button(this.retryLabel)
          .fontSize(SettingsLayout.VALUE_SIZE)
          .fontColor(AppTheme.ACCENT)
          .backgroundColor(AppTheme.CARD)
          .borderRadius(12)
          .onClick(() => {
            this.onRetry();
          })
      }
    }
    .width('100%')
    .padding({
      left: SettingsLayout.ROW_PAD_L, right: SettingsLayout.ROW_PAD_R,
      top: 12, bottom: 12
    })
  }

  private text(): string {
    if (this.message.length > 0) {
      return this.message;
    }
    switch (this.kind) {
      case SettingsStatusKind.EMPTY:
        return '暂无内容';
      case SettingsStatusKind.ERROR:
        return '读取失败';
      case SettingsStatusKind.LOGIN:
        return '登录后查看';
      case SettingsStatusKind.LOADING:
      default:
        return '正在读取…';
    }
  }
}

@ComponentV2
export struct SettingsNote {
  @Param text: string = '';

  build() {
    Text(this.text)
      .fontSize(SettingsLayout.SUB_SIZE)
      .fontColor(AppTheme.NOTE_TEXT)
      .lineHeight(20)
      .width('100%')
      .padding({ left: 12, right: 4 })
      .margin({ top: 10 })
  }
}

/** 分组底部说明：位于分组卡片下方，解释上方选项的作用或边界。 */
@ComponentV2
export struct SettingsFooter {
  @Param text: string = '';

  build() {
    if (this.text.length > 0) {
      Text(this.text)
        .fontSize(12)
        .lineHeight(17)
        .fontColor(AppTheme.NOTE_TEXT)
        .width('100%')
        .padding({ left: 16, right: 16, top: 6, bottom: 2 })
    }
  }
}

/** 设置分组容器：可选顶部标题 + SettingsCard + 可选底部说明。 */
@ComponentV2
export struct PrefSection {
  @Param title: string = '';
  @Param footer: string = '';
  @Param first: boolean = false;
  @Param marginTop: number = 0;
  @BuilderParam content: () => void = this.emptyContent;

  @Builder
  emptyContent() {
  }

  build() {
    Column() {
      if (this.title.length > 0) {
        SettingsGroupTitle({ title: this.title, first: this.first })
      }
      SettingsCard({
        marginTop: this.title.length > 0 ? 0 : this.marginTop,
        content: (): void => { this.content(); }
      })
      if (this.footer.length > 0) {
        SettingsFooter({ text: this.footer })
      }
    }
    .width('100%')
  }
}

/** 滑块设置行：左侧标题 + 右上角等宽数字值徽章 + 下方系统材质滑块。 */
@ComponentV2
export struct PrefSliderRow {
  @Param label: string = '';
  @Param valueText: string = '';
  @Param value: number = 0;
  @Param min: number = 0;
  @Param max: number = 100;
  @Param step: number = 1;
  @Param showDivider: boolean = false;
  @Event onChange: (value: number, mode: SliderChangeMode) => void = (_v: number, _m: SliderChangeMode): void => {};

  build() {
    Column() {
      Column({ space: 6 }) {
        Row({ space: 8 }) {
          Text(this.label)
            .fontSize(SettingsLayout.LABEL_SIZE)
            .fontColor(AppTheme.TEXT_MAIN)
            .layoutWeight(1)
          if (this.valueText.length > 0) {
            Text(this.valueText)
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(AppTheme.ACCENT_DARK)
              .fontFeature('"tnum" 1')
              .padding({ left: 8, right: 8, top: 2, bottom: 2 })
              .borderRadius(8)
              .backgroundColor(AppTheme.ACCENT_LIGHT)
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        Slider({
          value: this.value,
          min: this.min,
          max: this.max,
          step: this.step,
          style: SliderStyle.InSet
        })
          .systemMaterial(sliderMaterial())
          .width('100%')
          .selectedColor(AppTheme.ACCENT)
          .onChange((value: number, mode: SliderChangeMode): void => {
            this.onChange(value, mode);
          })
      }
      .width('100%')
      .padding({
        left: SettingsLayout.ROW_PAD_L, right: SettingsLayout.ROW_PAD_R,
        top: 12, bottom: 10
      })

      if (this.showDivider) {
        Divider()
          .color(AppTheme.DIVIDER)
          .strokeWidth(0.5)
          .margin({ left: SettingsLayout.ROW_PAD_L })
      }
    }
    .width('100%')
  }
}
