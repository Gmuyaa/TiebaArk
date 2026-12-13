/**
 * 贴吧吧页底部液态玻璃导航（方案 B）：
 * - 底部双件套：单侧常驻排序胶囊（回复 / 发布） + 固定 3 槽动态替换分区胶囊（+ 右侧 `⌃` 展开按钮，无横向滚动）。
 * - 纯向上展开的全量流式玻璃面板：按 `tabs` 原序完整列出全部分区（严禁差集），`FlexWrap.Wrap` 自然换行。
 * - 智感握姿：左右单手平滑互换「排序胶囊」与「分区胶囊」并微向握持侧贴靠；带 400ms 防抖、按压/弹层交互锁及降级保护。
 * - 滚动自动收放：向下浏览平滑下沉移出，轻拉回滑/到顶/弹层展开时立即恢复并锁定。
 */

import { common } from '@kit.AbilityKit';
import { curves } from '@kit.ArkUI';
import { ForumTab } from '../model/ThreadList';
import { computeVisibleTabs, shouldShowSortButton, VisibleTabsResult } from '../model/ForumBottomNavModel';
import { AppTheme } from '../theme/Theme';
import { MaterialTabs } from './MaterialTabs';
import { MaterialSlot } from '../common/material/MaterialConfig';
import { materialManager } from '../common/material/MaterialManager';
import { motionConfig, motionDuration } from '../common/appearance/MotionPolicy';
import { haptics } from '../common/appearance/Haptics';
import { smartReachStore, SmartReachStore } from '../common/appearance/SmartReachStore';
import { holdingSide, HoldingSession } from '../model/SmartReach';
import { MotionHoldingSource } from '../common/appearance/MotionHoldingSource';

const BAR_HEIGHT: number = AppTheme.BAR_CONTENT_H;
const SLIDER_HEIGHT: number = AppTheme.BAR_CONTENT_H - 8;
const SLIDER_INSET: number = 4;
const BAR_GAP: number = 8;
const SIDE_MARGIN: number = 14;
const BOTTOM_INSET: number = AppTheme.BAR_SAFE_H;
const SORT_PILL_WIDTH: number = BAR_HEIGHT;
const EXPAND_BUTTON_WIDTH: number = 36;
const DYNAMIC_SLOT_MAX_WIDTH: number = 96;
const SLOT_MIN_WIDTH: number = 44;
const SLOT_H_PADDING: number = 10;
const SLOT_GAP: number = 0;
const HOLDING_DEBOUNCE_MS: number = 400;
const SORT_SLIDE_OUT_DISTANCE: number = 96;

@ComponentV2
export struct ForumBottomGlassNav {
  @Param tabs: ForumTab[] = [];
  @Param selectedId: number = 0;
  @Param currentSort: number = 0;
  @Param sortEnabled: boolean = true;
  @Param selectionEnabled: boolean = true;
  @Param viewportWidth: number = 0;
  @Param barHidden: boolean = false;
  @Param active: boolean = true;
  @Param visible: boolean = true;
  @Param panelOpen: boolean = false;
  @Event onPanelOpenChange: (open: boolean) => void = (): void => {};
  @Event onSelectTab: (tab: ForumTab, index: number) => void = (): void => {};
  @Event onToggleSort: () => void = (): void => {};

  @Local prefs: SmartReachStore = smartReachStore;
  /** 动态槽（槽位 3）当前记住的分区 id；切回最新/热门时保持不变，离页重建恢复默认。 */
  @Local dynamicSlotId: number = 0;
  /** true = 右手默认态（排序按钮贴右边缘）；false = 左手态（排序按钮贴左边缘）。 */
  @Local rightHanded: boolean = true;
  /** 智感握姿换边三段式滑出/滑入偏移（对齐 FloatingCircleButton）。 */
  @Local sortSlideOffset: number = 0;
  /** 各槽位实测宽度，用于驱动选中滑块平滑位移与原地伸缩。 */
  @Local slotWidths: Map<number, number> = new Map<number, number>();
  @Local slotMeasureRevision: number = 0;
  @Local dynamicTextOpacity: number = 1;
  /** 受控弹层挂载与进度（0=关闭，1=展开），确保关闭动画完整播放后再卸载。 */
  @Local panelMounted: boolean = false;
  @Local panelProgress: number = 0;
  @Local panelMeasuredHeight: number = 120;
  private panelAnimRevision: number = 0;

  private alive: boolean = true;
  private pressed: boolean = false;
  private holdingTimer: number = -1;
  private sortSlideTimer: number = -1;
  private lastHoldingSide: number = 0;
  /** 交互锁暂存目标握姿：-1 左手，1 右手，0 无待执行切换。 */
  private pendingGrip: number = 0;
  private holdingSession: HoldingSession = new HoldingSession(new MotionHoldingSource(), (status: number): void => {
    this.onHoldingChanged(status);
  });

  aboutToAppear(): void {
    this.alive = true;
    this.prefs.load(this.getUIContext().getHostContext() as common.UIAbilityContext);
    this.syncHoldingSubscription();
  }

  aboutToDisappear(): void {
    this.alive = false;
    this.clearHoldingTimer();
    this.clearSortSlideTimer();
    this.stopHoldingSubscription();
  }

  private clearHoldingTimer(): void {
    if (this.holdingTimer >= 0) {
      clearTimeout(this.holdingTimer);
      this.holdingTimer = -1;
    }
  }

  private clearSortSlideTimer(): void {
    if (this.sortSlideTimer >= 0) {
      clearTimeout(this.sortSlideTimer);
      this.sortSlideTimer = -1;
    }
    this.sortSlideOffset = 0;
  }

  private stopHoldingSubscription(): void {
    this.lastHoldingSide = 0;
    this.pendingGrip = 0;
    try {
      this.holdingSession.stop();
    } catch (_err) {
      // 静默兜底，避免退出页面时抛错。
    }
  }

  @Monitor('prefs.enabled', 'prefs.forumSortEnabled', 'prefs.foreground', 'active')
  syncHoldingSubscription(): void {
    if (!this.alive) { return; }
    if (!this.prefs.enabled || !this.prefs.forumSortEnabled || !this.prefs.foreground || !this.active) {
      this.clearHoldingTimer();
      this.stopHoldingSubscription();
      return;
    }
    if (!canIUse('SystemCapability.MultimodalAwareness.Motion')) {
      return;
    }
    try {
      this.holdingSession.start();
    } catch (_err) {
      // 设备不支持（如 801）时静默降级为默认右手布局。
    }
  }

  private onHoldingChanged(status: number): void {
    if (!this.alive || !this.active || !this.prefs.foreground || !this.prefs.enabled || !this.prefs.forumSortEnabled) {
      return;
    }
    const side: number = holdingSide(status);
    // 双手 / 未握持 / 未知：维持上一次有效方向，禁止无意义复位抖动。
    if (side === 0) { return; }
    if (side === this.lastHoldingSide) { return; }
    this.lastHoldingSide = side;
    this.pendingGrip = side;
    this.scheduleGripApply();
  }

  private scheduleGripApply(): void {
    this.clearHoldingTimer();
    if (this.pendingGrip === 0) { return; }
    // 交互锁：按压底栏或全部分区弹层展开期间暂存，不打断操作。
    if (this.pressed || this.panelOpen) { return; }
    this.holdingTimer = setTimeout((): void => {
      this.holdingTimer = -1;
      this.flushPendingGrip();
    }, HOLDING_DEBOUNCE_MS);
  }

  private flushPendingGrip(): void {
    if (!this.alive || !this.active || this.pressed || this.panelOpen) { return; }
    const target: number = this.pendingGrip;
    if (target === 0) { return; }
    this.pendingGrip = 0;
    const nextRight: boolean = target === 1;
    if (nextRight === this.rightHanded) { return; }
    this.swapSortSide(nextRight);
  }

  /** 与 FloatingCircleButton 一致的三段式握姿换边：先沿当前侧滑出屏外，再在对侧屏外就位并滑入。 */
  private swapSortSide(nextRight: boolean): void {
    if (this.sortSlideTimer >= 0) {
      clearTimeout(this.sortSlideTimer);
      this.sortSlideTimer = -1;
    }
    if (motionConfig.isOff) {
      this.rightHanded = nextRight;
      this.sortSlideOffset = 0;
      return;
    }
    const out: number = this.rightHanded ? SORT_SLIDE_OUT_DISTANCE : -SORT_SLIDE_OUT_DISTANCE;
    let jumped: boolean = false;
    const jump = (): void => {
      if (jumped || !this.alive || !this.active) { return; }
      jumped = true;
      if (this.sortSlideTimer >= 0) {
        clearTimeout(this.sortSlideTimer);
        this.sortSlideTimer = -1;
      }
      this.sortSlideOffset = -out;
      this.rightHanded = nextRight;
      this.sortSlideTimer = setTimeout((): void => {
        this.sortSlideTimer = -1;
        if (!this.alive || !this.active) {
          this.sortSlideOffset = 0;
          return;
        }
        motionConfig.animate(this.getUIContext(), motionConfig.standardParam(), (): void => {
          this.sortSlideOffset = 0;
        });
      }, 16);
    };
    this.getUIContext().animateTo({
      duration: motionDuration(150),
      curve: Curve.EaseIn,
      onFinish: jump
    }, (): void => {
      this.sortSlideOffset = out;
    });
    this.sortSlideTimer = setTimeout(jump, motionDuration(150) + 80);
  }

  @Monitor('panelOpen')
  onPanelStateChanged(): void {
    this.animatePanelTo(this.panelOpen);
    if (!this.panelOpen && this.pendingGrip !== 0) {
      this.scheduleGripApply();
    }
  }

  private animatePanelTo(open: boolean): void {
    const rev: number = ++this.panelAnimRevision;
    if (open) {
      this.panelMounted = true;
      if (motionConfig.isOff) {
        this.panelProgress = 1;
        return;
      }
      this.panelProgress = 0;
      this.getUIContext().animateTo({ curve: curves.interpolatingSpring(0, 1, 260, 28) }, (): void => {
        if (this.alive && rev === this.panelAnimRevision) {
          this.panelProgress = 1;
        }
      });
    } else {
      if (!this.panelMounted) {
        this.panelProgress = 0;
        return;
      }
      if (motionConfig.isOff) {
        this.panelProgress = 0;
        this.panelMounted = false;
        return;
      }
      this.getUIContext().animateTo({
        duration: 180,
        curve: Curve.FastOutSlowIn,
        onFinish: (): void => {
          if (this.alive && rev === this.panelAnimRevision && !this.panelOpen) {
            this.panelMounted = false;
          }
        }
      }, (): void => {
        this.panelProgress = 0;
      });
    }
  }

  private visibleState(): VisibleTabsResult {
    return computeVisibleTabs(this.tabs, this.selectedId, this.dynamicSlotId);
  }

  private estimatedSlotWidth(tab: ForumTab, isDynamicSlot: boolean): number {
    const measured: number | undefined = this.slotWidths.get(tab.id);
    if (measured !== undefined && measured > 0) {
      return isDynamicSlot ? Math.min(DYNAMIC_SLOT_MAX_WIDTH, measured) : measured;
    }
    const approx: number = Math.max(SLOT_MIN_WIDTH, tab.name.length * 14 + SLOT_H_PADDING * 2);
    return isDynamicSlot ? Math.min(DYNAMIC_SLOT_MAX_WIDTH, approx) : approx;
  }

  private tabsCapsuleWidth(state: VisibleTabsResult): number {
    void this.slotMeasureRevision;
    let total: number = SLIDER_INSET * 2;
    for (let i: number = 0; i < state.slots.length; i++) {
      const isDynamic: boolean = state.showExpandButton && i === 2;
      total += this.estimatedSlotWidth(state.slots[i], isDynamic);
      if (i > 0) { total += SLOT_GAP; }
    }
    if (state.showExpandButton) {
      total += SLOT_GAP + EXPAND_BUTTON_WIDTH;
    }
    const maxAllowed: number = this.viewportWidth > 0
      ? Math.max(140, this.viewportWidth - SIDE_MARGIN * 2 - SORT_PILL_WIDTH - BAR_GAP)
      : 280;
    return Math.min(maxAllowed, Math.ceil(total));
  }

  private selectedSliderX(state: VisibleTabsResult): number {
    void this.slotMeasureRevision;
    let x: number = SLIDER_INSET;
    for (let i: number = 0; i < state.slots.length; i++) {
      const tab: ForumTab = state.slots[i];
      if (tab.id === this.selectedId) { return x; }
      const isDynamic: boolean = state.showExpandButton && i === 2;
      x += this.estimatedSlotWidth(tab, isDynamic) + SLOT_GAP;
    }
    return SLIDER_INSET;
  }

  private selectedSliderWidth(state: VisibleTabsResult): number {
    void this.slotMeasureRevision;
    for (let i: number = 0; i < state.slots.length; i++) {
      const tab: ForumTab = state.slots[i];
      if (tab.id === this.selectedId) {
        const isDynamic: boolean = state.showExpandButton && i === 2;
        return this.estimatedSlotWidth(tab, isDynamic);
      }
    }
    return 0;
  }

  private handleSelectFromSlot(tab: ForumTab): void {
    if (!this.selectionEnabled) { return; }
    const index: number = this.tabs.findIndex((item: ForumTab): boolean => item.id === tab.id);
    if (index < 0) { return; }
    // 点击槽位 1/2 时保留 dynamicSlotId 不复位；仅当点的是非槽位 1/2 项时更新。
    const state: VisibleTabsResult = this.visibleState();
    if (state.showExpandButton && tab.id !== state.lockedSlot1Id && tab.id !== state.lockedSlot2Id) {
      this.dynamicSlotId = tab.id;
    }
    haptics.tapLight();
    this.onSelectTab(tab, index);
  }

  private handleSelectFromPanel(tab: ForumTab): void {
    if (!this.selectionEnabled) { return; }
    const index: number = this.tabs.findIndex((item: ForumTab): boolean => item.id === tab.id);
    if (index < 0) { return; }
    const state: VisibleTabsResult = this.visibleState();
    if (state.showExpandButton && tab.id !== state.lockedSlot1Id && tab.id !== state.lockedSlot2Id) {
      if (this.dynamicSlotId !== tab.id) {
        this.dynamicTextOpacity = 0.2;
        this.dynamicSlotId = tab.id;
        motionConfig.animate(this.getUIContext(), motionConfig.fadeParam(140, 100), (): void => {
          this.dynamicTextOpacity = 1;
        });
      }
    }
    haptics.tapLight();
    this.onPanelOpenChange(false);
    this.onSelectTab(tab, index);
  }

  private togglePanel(): void {
    haptics.tapLight();
    this.onPanelOpenChange(!this.panelOpen);
  }

  private sortLabel(): string {
    return this.currentSort === 1 ? '发布' : '回复';
  }

  @Builder
  GlassBackdrop() {
    Row().width('100%').height('100%')
  }

  @Builder
  PanelMaterialSurface() {
    Column()
      .width(this.panelWidth())
      .height(this.panelMeasuredHeight)
      .borderRadius(22)
      .backgroundColor(Color.Transparent)
      .systemMaterial(materialManager.officialOf(MaterialSlot.BOTTOM_BAR, true))
      .hitTestBehavior(HitTestMode.None)
  }

  @Builder
  SortCapsule() {
    Stack() {
      MaterialTabs({
        slot: MaterialSlot.BOTTOM_BAR,
        barHeight: BAR_HEIGHT,
        barWidth: SORT_PILL_WIDTH,
        applyShadow: true,
        barContent: (): void => { this.GlassBackdrop(); }
      })
        .width(SORT_PILL_WIDTH)
        .height(BAR_HEIGHT)
        .borderRadius(BAR_HEIGHT / 2)
        .clip(false)
        .hitTestBehavior(HitTestMode.None)

      Text(this.sortLabel())
        .fontSize(14)
        .maxFontScale(1.1)
        .fontWeight(FontWeight.Medium)
        .fontColor(AppTheme.TEXT_MAIN)
        .maxLines(1)
    }
    .width(SORT_PILL_WIDTH)
    .height(BAR_HEIGHT)
    .borderRadius(BAR_HEIGHT / 2)
    .clip(false)
    .accessibilityText(`看帖顺序：${this.sortLabel()}，点击切换`)
    .onClick((): void => {
      if (!this.sortEnabled) { return; }
      haptics.tapLight();
      this.onToggleSort();
    })
  }

  private sortButtonX(): number {
    if (!this.rightHanded) {
      return SIDE_MARGIN;
    }
    const width: number = this.viewportWidth > 0 ? this.viewportWidth : 360;
    return Math.max(SIDE_MARGIN, width - SIDE_MARGIN - SORT_PILL_WIDTH);
  }

  private showSortButton(): boolean {
    return shouldShowSortButton(this.tabs, this.selectedId);
  }

  @Builder
  TabsCapsule() {
    Stack({ alignContent: Alignment.Start }) {
      MaterialTabs({
        slot: MaterialSlot.BOTTOM_BAR,
        barHeight: BAR_HEIGHT,
        barWidth: this.tabsCapsuleWidth(this.visibleState()),
        applyShadow: true,
        barContent: (): void => { this.GlassBackdrop(); }
      })
        .width(this.tabsCapsuleWidth(this.visibleState()))
        .height(BAR_HEIGHT)
        .borderRadius(BAR_HEIGHT / 2)
        .clip(false)
        .hitTestBehavior(HitTestMode.None)

      // 选中态液态玻璃滑块：弹簧位移与原地弹性伸缩。
      if (this.selectedSliderWidth(this.visibleState()) > 0) {
        MaterialTabs({
          slot: MaterialSlot.FORUM_TAB_SELECTION,
          barHeight: SLIDER_HEIGHT,
          barWidth: this.selectedSliderWidth(this.visibleState()),
          barContent: (): void => { this.GlassBackdrop(); }
        })
          .width(this.selectedSliderWidth(this.visibleState()))
          .height(SLIDER_HEIGHT)
          .borderRadius(SLIDER_HEIGHT / 2)
          .clip(false)
          .hitTestBehavior(HitTestMode.None)
          .position({ x: this.selectedSliderX(this.visibleState()), y: SLIDER_INSET })
          .animation(motionConfig.isOff ? undefined : { curve: curves.interpolatingSpring(0, 1, 240, 26) })
      }

      Row({ space: SLOT_GAP }) {
        ForEach(this.visibleState().slots, (tab: ForumTab, index: number) => {
          Row() {
            Text(tab.name)
              .fontSize(15)
              .maxFontScale(1.15)
              .fontWeight(tab.id === this.selectedId ? FontWeight.Bold : FontWeight.Medium)
              .fontColor(tab.id === this.selectedId ? AppTheme.ACCENT_DARK : AppTheme.TEXT_MAIN)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .opacity(this.visibleState().showExpandButton && index === 2 ? this.dynamicTextOpacity : 1)
          }
          .height(SLIDER_HEIGHT)
          .constraintSize({
            minWidth: SLOT_MIN_WIDTH,
            maxWidth: this.visibleState().showExpandButton && index === 2 ? DYNAMIC_SLOT_MAX_WIDTH : 120
          })
          .padding({ left: SLOT_H_PADDING, right: SLOT_H_PADDING })
          .borderRadius(SLIDER_HEIGHT / 2)
          .justifyContent(FlexAlign.Center)
          .alignItems(VerticalAlign.Center)
          .accessibilityText(`分区 ${tab.name}${tab.id === this.selectedId ? '，已选中' : ''}`)
          .onAreaChange((_old: Area, area: Area): void => {
            const w: number = Math.ceil(Number(area.width));
            if (w > 0 && this.slotWidths.get(tab.id) !== w) {
              this.slotWidths.set(tab.id, w);
              ++this.slotMeasureRevision;
            }
          })
          .onClick((): void => {
            this.handleSelectFromSlot(tab);
          })
        }, (tab: ForumTab, index: number) => `${index}-${tab.id}`)

        if (this.visibleState().showExpandButton) {
          Row() {
            SymbolGlyph($r('sys.symbol.chevron_up'))
              .fontSize(17)
              .maxFontScale(1)
              .fontWeight(FontWeight.Medium)
              .fontColor([this.panelOpen ? AppTheme.ACCENT_DARK : AppTheme.TEXT_SUB])
              .rotate({ angle: this.panelOpen ? 180 : 0 })
              .animation(motionConfig.standardParam())
          }
          .width(EXPAND_BUTTON_WIDTH)
          .height(SLIDER_HEIGHT)
          .borderRadius(SLIDER_HEIGHT / 2)
          .justifyContent(FlexAlign.Center)
          .alignItems(VerticalAlign.Center)
          .accessibilityText(this.panelOpen ? '收起全部分区' : '展开全部分区')
          .onClick((): void => {
            this.togglePanel();
          })
        }
      }
      .height(BAR_HEIGHT)
      .padding({ left: SLIDER_INSET, right: SLIDER_INSET })
      .alignItems(VerticalAlign.Center)
    }
    .width(this.tabsCapsuleWidth(this.visibleState()))
    .height(BAR_HEIGHT)
    .borderRadius(BAR_HEIGHT / 2)
    .clip(false)
  }

  private panelWidth(): number {
    return Math.min(340, Math.max(220, this.viewportWidth > 0 ? this.viewportWidth - SIDE_MARGIN * 2 : 300));
  }

  @Builder
  AllPartitionsPanel() {
    Stack({ alignContent: Alignment.TopStart }) {
      // 与底部分区导航胶囊完全一致的官方沉浸液态玻璃材质，使用 componentMaterial 精确匹配 22vp 圆角矩形。
      MaterialTabs({
        slot: MaterialSlot.BOTTOM_BAR,
        barHeight: this.panelMeasuredHeight,
        barWidth: this.panelWidth(),
        applyShadow: true,
        componentMaterial: true,
        barContent: (): void => { this.PanelMaterialSurface(); }
      })
        .width(this.panelWidth())
        .height(this.panelMeasuredHeight)
        .borderRadius(22)
        .clip(false)
        .hitTestBehavior(HitTestMode.None)

      Column({ space: 10 }) {
        Row() {
          Text('全部分区')
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(AppTheme.TEXT_SUB)
          Blank()
          Text(`${this.tabs.length} 个`)
            .fontSize(12)
            .fontColor(AppTheme.TEXT_MUTED)
        }
        .width('100%')
        .padding({ left: 4, right: 4 })

        // 全量展示铁律：按 tabs 原始顺序展示全部项，绝不做差集隐藏，流式自然换行。
        Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start, alignItems: ItemAlign.Center }) {
          ForEach(this.tabs, (tab: ForumTab) => {
            Text(tab.name)
              .fontSize(15)
              .maxFontScale(1.15)
              .fontWeight(tab.id === this.selectedId ? FontWeight.Bold : FontWeight.Normal)
              .fontColor(tab.id === this.selectedId ? AppTheme.ACCENT_DARK : AppTheme.TEXT_MAIN)
              .padding({ left: 13, right: 13, top: 7, bottom: 7 })
              .margin({ right: 8, bottom: 8 })
              .borderRadius(18)
              .backgroundColor(tab.id === this.selectedId ? AppTheme.ACCENT_LIGHT : AppTheme.SURFACE_MUTED)
              .accessibilityText(`分区 ${tab.name}${tab.id === this.selectedId ? '，已选中' : ''}`)
              .onClick((): void => {
                this.handleSelectFromPanel(tab);
              })
          }, (tab: ForumTab) => String(tab.id))
        }
        .width('100%')
      }
      .width(this.panelWidth())
      .padding({ left: 14, right: 14, top: 14, bottom: 8 })
      .onAreaChange((_old: Area, area: Area): void => {
        const h: number = Math.ceil(Number(area.height));
        if (h > 0 && Math.abs(h - this.panelMeasuredHeight) > 0.5) {
          this.panelMeasuredHeight = h;
        }
      })
    }
    .width(this.panelWidth())
    .borderRadius(22)
    .clip(false)
    .opacity(this.panelProgress)
    .scale({
      x: 0.94 + 0.06 * this.panelProgress,
      y: 0.94 + 0.06 * this.panelProgress,
      centerX: '50%',
      centerY: '100%'
    })
    .translate({ y: (1 - this.panelProgress) * 14 })
    .hitTestBehavior(this.panelOpen ? HitTestMode.Default : HitTestMode.None)
  }

  private effectiveBarHidden(): boolean {
    // 全部分区弹层展开期间锁定不可隐藏。
    return this.barHidden && !this.panelOpen && !this.panelMounted;
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      // 点击面板外空白区域收起全部分区弹层。
      if (this.panelMounted) {
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor('#22000000')
          .opacity(this.panelProgress)
          .hitTestBehavior(this.panelOpen ? HitTestMode.Default : HitTestMode.None)
          .onClick((): void => {
            this.onPanelOpenChange(false);
          })
      }

      Column({ space: 10 }) {
        if (this.panelMounted && this.tabs.length > 0) {
          this.AllPartitionsPanel()
        }

        // 底部双件套：分区导航始终水平居中；排序按钮贴在握持侧屏幕边缘（右手贴右，左手贴左），换手时平滑滑移。
        Stack({ alignContent: Alignment.Center }) {
          if (this.showSortButton()) {
            Stack() {
              this.SortCapsule()
            }
            .width(SORT_PILL_WIDTH)
            .height(BAR_HEIGHT)
            .position({ x: this.sortButtonX(), y: 0 })
            .translate({ x: this.sortSlideOffset, y: 0 })
            .transition(motionConfig.transition(TransitionEffect.OPACITY.animation(motionConfig.fadeParam(160, 100))))
          }

          this.TabsCapsule()
        }
        .width('100%')
        .height(BAR_HEIGHT)
        .onTouch((event: TouchEvent): void => {
          if (event.type === TouchType.Down) {
            this.pressed = true;
            this.clearHoldingTimer();
          } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
            this.pressed = false;
            if (this.pendingGrip !== 0) {
              this.scheduleGripApply();
            }
          }
        })
      }
      .width('100%')
      .padding({ bottom: BOTTOM_INSET })
      .alignItems(HorizontalAlign.Center)
      .translate({ y: this.effectiveBarHidden() ? BAR_HEIGHT + BOTTOM_INSET + 24 : 0 })
      .opacity(this.effectiveBarHidden() ? 0 : 1)
      .animation(motionConfig.standardParam())
      .hitTestBehavior(HitTestMode.Transparent)
    }
    .width('100%')
    .height('100%')
    .zIndex(25)
    .visibility(this.visible ? Visibility.Visible : Visibility.Hidden)
    .hitTestBehavior(this.panelOpen ? HitTestMode.Default : HitTestMode.Transparent)
  }
}
