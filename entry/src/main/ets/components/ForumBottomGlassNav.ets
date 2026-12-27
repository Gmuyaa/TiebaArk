/**
 * 贴吧吧页底部液态玻璃导航（方案 B · 水流跟手液态展开版）：
 * - 居中分区胶囊（高 46vp、内边距 5vp）+ 边缘独立排序胶囊（回复/发布 ⇅，右手贴右边缘、左手贴左边缘）。
 * - 大吧顶部居中上滑小白条，支持实时跟手向上拉大展开、松手速度惯性落位，亦支持轻点小白条展开。
 * - 水流四周扩散动效：玻璃外壳从底栏胶囊实际宽高出发，锚定底部中央，横向先漫开、纵向随手舒展（带橡皮筋张力），
 *   内部文字与双列网格独立分层浮现（零压扁畸变、零原生材质闪烁）；下滑同样实时跟手收回。
 * - 智感握姿：排序胶囊左右单手平滑换边，带 400ms 防抖、按压/展开/拖拽交互锁与不支持设备静默降级。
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
import { ForumBottomNavStyle } from '../common/appearance/ForumBottomNavStyle';

const BAR_HEIGHT: number = 46;
const BAR_PADDING: number = 5;
const SLIDER_HEIGHT: number = BAR_HEIGHT - BAR_PADDING * 2;
const SIDE_MARGIN: number = 14;
const BOTTOM_INSET: number = AppTheme.BAR_SAFE_H;
const SORT_PILL_WIDTH: number = 68;
const DYNAMIC_SLOT_MAX_WIDTH: number = 92;
const SLOT_MIN_WIDTH: number = 48;
const SLOT_H_PADDING: number = 11;
const SLOT_GAP: number = 0;
const HOLDING_DEBOUNCE_MS: number = 400;
const SORT_SLIDE_OUT_DISTANCE: number = 96;
/** 跟手拉满 0 -> 1 所需的垂直位移（vp）：更短行程，指尖轻提即有充沛反馈。 */
const DRAG_FULL_DISTANCE: number = 110;
/** 松手触发自动展开/收回的最小进度与甩手速度阈值。 */
const OPEN_PROGRESS_THRESHOLD: number = 0.25;
const CLOSE_PROGRESS_THRESHOLD: number = 0.75;
const FLING_VELOCITY_THRESHOLD: number = 360;

interface PartitionGridRow {
  key: string;
  items: ForumTab[];
  fullWidth: boolean;
}

@ComponentV2
export struct ForumBottomGlassNav {
  @Param tabs: ForumTab[] = [];
  @Param selectedId: number = 0;
  @Param currentSort: number = 0;
  @Param sortEnabled: boolean = true;
  @Param selectionEnabled: boolean = true;
  @Param viewportWidth: number = 0;
  @Param viewportHeight: number = 0;
  @Param barHidden: boolean = false;
  @Param active: boolean = true;
  @Param visible: boolean = true;
  @Param panelOpen: boolean = false;
  @Event onPanelOpenChange: (open: boolean) => void = (): void => {};
  @Event onSelectTab: (tab: ForumTab, index: number) => void = (): void => {};
  @Event onToggleSort: () => void = (): void => {};
  @Event onSelectSort: (sort: number) => void = (): void => {};

  @Local prefs: SmartReachStore = smartReachStore;
  /** 动态槽（槽位 3）当前记住的分区 id；切回最新/热门时保持不变，离页重建恢复默认。 */
  @Local dynamicSlotId: number = 0;
  /** true = 右手默认态（排序胶囊贴右边缘）；false = 左手态（排序胶囊贴左边缘）。 */
  @Local rightHanded: boolean = true;
  /** 智感握姿换边三段式滑出/滑入偏移。 */
  @Local sortSlideOffset: number = 0;
  /** 各槽位实测宽度，用于驱动选中黑凹槽滑块平滑位移与原地伸缩。 */
  @Local slotWidths: Map<number, number> = new Map<number, number>();
  @Local slotMeasureRevision: number = 0;
  @Local dynamicTextOpacity: number = 1;
  /** 展开面板实测总高度，用于精确匹配原生液态玻璃底面。 */
  @Local panelMeasuredHeight: number = 0;
  @Local panelMounted: boolean = false;
  /** 展开进度：0=收起胶囊，1=完全展开，拖拽过拉时可达 ~1.045 呈现液态橡皮筋张力。 */
  @Local panelProgress: number = 0;
  /** true 时表示手指正在实时拖动展开/收起，关闭隐式动画以保证零延迟跟手。 */
  @Local isDraggingPanel: boolean = false;
  /** 底栏完全收起后置 true，将隐藏态玻璃材质切为 Hidden 避免列表滚动期间每帧触发模糊重采样。 */
  @Local private barHiddenSettled: boolean = false;
  private barHideTimer: number = -1;

  private panelAnimRevision: number = 0;
  /** 记录内部主动结算的目标态，避免 @Monitor('panelOpen') 重复启动动画覆盖带初速度的弹簧。 */
  private settledTargetOpen: boolean | undefined = undefined;
  private dragStartProgress: number = 0;
  private dragThresholdHapticFired: boolean = false;
  private panelDragActive: boolean = false;
  private gridScroller: Scroller = new Scroller();

  private alive: boolean = true;
  private pressed: boolean = false;
  private holdingTimer: number = -1;
  private sortSlideTimer: number = -1;
  private lastHoldingSide: number = 0;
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
    if (this.barHideTimer >= 0) {
      clearTimeout(this.barHideTimer);
      this.barHideTimer = -1;
    }
    this.clearHoldingTimer();
    this.clearSortSlideTimer();
    this.stopHoldingSubscription();
  }

  @Monitor('barHidden', 'panelOpen', 'panelMounted', 'isDraggingPanel')
  private syncBarHiddenSettled(): void {
    if (this.barHideTimer >= 0) {
      clearTimeout(this.barHideTimer);
      this.barHideTimer = -1;
    }
    if (!this.effectiveBarHidden()) {
      this.barHiddenSettled = false;
      return;
    }
    const settleMs: number = motionDuration(240);
    if (settleMs === 0) {
      this.barHiddenSettled = true;
      return;
    }
    this.barHideTimer = setTimeout((): void => {
      this.barHideTimer = -1;
      if (this.alive && this.effectiveBarHidden()) {
        this.barHiddenSettled = true;
      }
    }, settleMs);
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
    } catch (_err) {}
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
    if (side === 0 || side === this.lastHoldingSide) { return; }
    this.lastHoldingSide = side;
    this.pendingGrip = side;
    this.scheduleGripApply();
  }

  private scheduleGripApply(): void {
    this.clearHoldingTimer();
    if (this.pendingGrip === 0) { return; }
    if (this.pressed || this.panelOpen || this.isDraggingPanel) { return; }
    this.holdingTimer = setTimeout((): void => {
      this.holdingTimer = -1;
      this.flushPendingGrip();
    }, HOLDING_DEBOUNCE_MS);
  }

  private flushPendingGrip(): void {
    if (!this.alive || !this.active || this.pressed || this.panelOpen || this.isDraggingPanel) { return; }
    const target: number = this.pendingGrip;
    if (target === 0) { return; }
    this.pendingGrip = 0;
    const nextRight: boolean = target === 1;
    if (nextRight === this.rightHanded) { return; }
    this.swapSortSide(nextRight);
  }

  /** 三段式边缘换边：先沿当前侧滑出屏外，再在对侧屏外就位并滑入。 */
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

  @Monitor('selectedId', 'tabs')
  onSelectionOrTabsChanged(): void {
    if (!this.alive || this.tabs.length <= 3 || this.selectedId <= 0) { return; }
    const state: VisibleTabsResult = computeVisibleTabs(this.tabs, this.selectedId, this.dynamicSlotId);
    if (state.showExpandButton && this.selectedId !== state.lockedSlot1Id && this.selectedId !== state.lockedSlot2Id) {
      if (this.dynamicSlotId !== this.selectedId) {
        this.dynamicSlotId = this.selectedId;
      }
    }
  }

  @Monitor('panelOpen')
  onPanelStateChanged(): void {
    if (this.settledTargetOpen === this.panelOpen) {
      this.settledTargetOpen = undefined;
    } else if (!this.isDraggingPanel) {
      this.animatePanelTo(this.panelOpen, 0);
    }
    if (!this.panelOpen && this.pendingGrip !== 0) {
      this.scheduleGripApply();
    }
  }

  private animatePanelTo(open: boolean, initialVelocity: number): void {
    const rev: number = ++this.panelAnimRevision;
    this.isDraggingPanel = false;
    const clampedVel: number = Math.max(-7, Math.min(7, initialVelocity));
    if (open) {
      this.panelMounted = true;
      if (motionConfig.isOff) {
        this.panelProgress = 1;
        return;
      }
      // 水流向四周舒展的温润弹性曲线（低阻尼带来轻柔液态余韵）
      this.getUIContext().animateTo({
        curve: curves.interpolatingSpring(clampedVel, 1, 195, 21)
      }, (): void => {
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
      // 收拢回底栏胶囊：利落弹性聚合，完成后卸载遮罩与面板
      this.getUIContext().animateTo({
        curve: curves.interpolatingSpring(clampedVel, 1, 260, 26),
        onFinish: (): void => {
          if (this.alive && rev === this.panelAnimRevision && !this.panelOpen && !this.isDraggingPanel) {
            this.panelMounted = false;
          }
        }
      }, (): void => {
        if (this.alive && rev === this.panelAnimRevision) {
          this.panelProgress = 0;
        }
      });
    }
  }

  /** 跟手拖拽映射：起手灵敏、0~1 紧跟手指，超出区间进入柔和橡皮筋阻尼。 */
  private mapRubberProgress(raw: number): number {
    if (raw > 1) {
      const extra: number = raw - 1;
      return 1 + 0.055 * (1 - Math.exp(-extra / 0.50));
    }
    if (raw < 0) {
      const under: number = -raw;
      return -0.025 * (1 - Math.exp(-under / 0.45));
    }
    return Math.pow(raw, 0.88);
  }

  private beginInteractiveDrag(fromOpen: boolean): void {
    ++this.panelAnimRevision;
    this.isDraggingPanel = true;
    this.panelMounted = true;
    this.dragStartProgress = fromOpen ? Math.max(0.5, this.panelProgress) : Math.max(0, this.panelProgress);
    this.dragThresholdHapticFired = false;
    this.clearHoldingTimer();
  }

  private updateInteractiveDrag(offsetY: number, fromOpen: boolean): void {
    if (!this.isDraggingPanel) { return; }
    // 向上拉 offsetY 为负 -> 进度增加；向下拉 offsetY 为正 -> 进度减小。
    const raw: number = this.dragStartProgress + (-offsetY) / DRAG_FULL_DISTANCE;
    const mapped: number = this.mapRubberProgress(raw);
    this.panelProgress = mapped;
    if (!this.dragThresholdHapticFired) {
      if (!fromOpen && mapped >= OPEN_PROGRESS_THRESHOLD) {
        this.dragThresholdHapticFired = true;
        haptics.tapLight();
      } else if (fromOpen && mapped <= CLOSE_PROGRESS_THRESHOLD) {
        this.dragThresholdHapticFired = true;
        haptics.tapLight();
      }
    }
  }

  private endInteractiveDrag(velocityY: number, fromOpen: boolean): void {
    if (!this.isDraggingPanel) { return; }
    const p: number = this.panelProgress;
    const shouldOpen: boolean = fromOpen
      ? !(p <= CLOSE_PROGRESS_THRESHOLD || velocityY > FLING_VELOCITY_THRESHOLD)
      : (p >= OPEN_PROGRESS_THRESHOLD || velocityY < -FLING_VELOCITY_THRESHOLD);
    // 将 vp/s 映射为归一化进度速度，向上滑为正速度、向下滑为负速度
    const normVel: number = (-velocityY) / DRAG_FULL_DISTANCE;
    this.settledTargetOpen = shouldOpen;
    this.animatePanelTo(shouldOpen, normVel);
    if (shouldOpen !== this.panelOpen) {
      this.onPanelOpenChange(shouldOpen);
    } else {
      this.settledTargetOpen = undefined;
    }
    if (!shouldOpen && this.pendingGrip !== 0) {
      this.scheduleGripApply();
    }
  }

  private visibleState(): VisibleTabsResult {
    return computeVisibleTabs(this.tabs, this.selectedId, this.dynamicSlotId);
  }

  private showSortButton(): boolean {
    return shouldShowSortButton(this.tabs, this.selectedId);
  }

  private estimatedSlotWidth(tab: ForumTab, isDynamicSlot: boolean): number {
    const measured: number | undefined = this.slotWidths.get(tab.id);
    if (measured !== undefined && measured > 0) {
      return isDynamicSlot ? Math.min(DYNAMIC_SLOT_MAX_WIDTH, measured) : measured;
    }
    const approx: number = Math.max(SLOT_MIN_WIDTH, Math.ceil(tab.name.length * 15.2) + SLOT_H_PADDING * 2);
    return isDynamicSlot ? Math.min(DYNAMIC_SLOT_MAX_WIDTH, approx) : approx;
  }

  private tabMorphAnim(): AnimateParam | undefined {
    return motionConfig.isOff ? undefined : { curve: curves.interpolatingSpring(0, 1, 260, 28) };
  }

  private tabsCapsuleWidth(state: VisibleTabsResult): number {
    void this.slotMeasureRevision;
    let total: number = BAR_PADDING * 2;
    for (let i: number = 0; i < state.slots.length; i++) {
      const isDynamic: boolean = state.showExpandButton && i === 2;
      total += this.estimatedSlotWidth(state.slots[i], isDynamic);
      if (i > 0) { total += SLOT_GAP; }
    }
    const vw: number = this.viewportWidth > 0 ? this.viewportWidth : 360;
    const maxAllowed: number = this.showSortButton()
      ? Math.max(150, vw - (SIDE_MARGIN + SORT_PILL_WIDTH + 8) * 2)
      : Math.max(160, vw - SIDE_MARGIN * 2);
    return Math.min(maxAllowed, Math.ceil(total));
  }

  private sortButtonX(): number {
    if (!this.rightHanded) {
      return SIDE_MARGIN;
    }
    const vw: number = this.viewportWidth > 0 ? this.viewportWidth : 360;
    return Math.max(SIDE_MARGIN, vw - SIDE_MARGIN - SORT_PILL_WIDTH);
  }

  private panelWidth(): number {
    const vw: number = this.viewportWidth > 0 ? this.viewportWidth : 360;
    return Math.max(260, vw - SIDE_MARGIN * 2);
  }

  private maxPanelHeight(): number {
    const vh: number = this.viewportHeight > 0 ? this.viewportHeight : 780;
    return Math.max(200, Math.floor(vh * 0.48));
  }

  /** 首次测量前的高度预估，确保第一次上拉起手就与底栏严丝合缝。 */
  private effectivePanelHeight(state: VisibleTabsResult): number {
    if (this.panelMeasuredHeight > 0) {
      return this.panelMeasuredHeight;
    }
    const rowCount: number = this.buildPartitionRows(this.featurePartitions(state)).length;
    // 顶部手柄+标题(50) + 网格行(rowCount * 37) + 分隔线与留白(12) + 底部固定锚点行(46)
    const est: number = 108 + Math.max(1, rowCount) * 37;
    return Math.min(this.maxPanelHeight(), est);
  }

  // ==================== 外框与内容 100% 同步的液态扩散曲线 ====================

  private clampedProgress(): number {
    return Math.max(0, Math.min(1, this.panelProgress));
  }

  private overpullAmount(): number {
    return Math.max(0, this.panelProgress - 1);
  }

  /**
   * 同步横向缩放系数：从底栏胶囊宽度出发扩散到面板全宽（纯 GPU 变换，零重排）。
   */
  private fluidShellScaleX(state: VisibleTabsResult): number {
    const c: number = this.clampedProgress();
    const fromX: number = Math.max(0.45, Math.min(0.86, this.tabsCapsuleWidth(state) / this.panelWidth()));
    return fromX + (1 - fromX) * c + this.overpullAmount() * 0.28;
  }

  /**
   * 同步纵向缩放系数：外框顶边严格等于 B + (H - B) * p，与上方内容区顶边数学锁死同步。
   */
  private fluidShellScaleY(state: VisibleTabsResult): number {
    const c: number = this.clampedProgress();
    const h: number = Math.max(BAR_HEIGHT + 1, this.effectivePanelHeight(state));
    const fromY: number = BAR_HEIGHT / h;
    return fromY + (1 - fromY) * c + this.overpullAmount() * 0.55;
  }

  /**
   * 上方内容区纵向缩放系数：锚定在底部锚点行顶边（B），高度 U = H - B，
   * 使其顶边同样严格等于 B + U * p + 过拉增量，与玻璃外壳 100% 同步且零 Layout 开销。
   */
  private upperContentScaleY(state: VisibleTabsResult): number {
    const c: number = this.clampedProgress();
    const h: number = Math.max(BAR_HEIGHT + 1, this.effectivePanelHeight(state));
    const upperRatio: number = Math.max(0.2, (h - BAR_HEIGHT) / h);
    return Math.max(0.01, c + (this.overpullAmount() * 0.55) / upperRatio);
  }

  /** 液态外壳透明度：起手瞬间（0 -> 0.12）无缝接管底栏胶囊。 */
  private fluidShellOpacity(): number {
    const c: number = this.clampedProgress();
    return Math.min(1, c / 0.12);
  }

  /** 上方分区文字柔滑渐显：起手前段隐藏避免低比例压扁感，随后紧随外框舒展自然浮现。 */
  private fluidContentOpacity(): number {
    const c: number = this.clampedProgress();
    return Math.max(0, Math.min(1, (c - 0.16) / 0.44));
  }

  /** 底部锚点行与收起态底栏原地无缝接力：0.03 -> 0.14 同步交接，位置纹丝不动。 */
  private anchorRowOpacity(): number {
    const c: number = this.clampedProgress();
    return Math.max(0, Math.min(1, (c - 0.03) / 0.11));
  }

  /** 收起态底栏胶囊原地交接淡出。 */
  private collapsedBarMorphOpacity(): number {
    if (this.effectiveBarHidden()) { return 0; }
    const c: number = this.clampedProgress();
    return 1 - Math.max(0, Math.min(1, (c - 0.03) / 0.13));
  }

  private collapsedBarMorphScaleX(): number {
    const under: number = Math.min(0, this.panelProgress);
    return 1 + under * 0.35;
  }

  private collapsedBarMorphScaleY(): number {
    const under: number = Math.min(0, this.panelProgress);
    return 1 + under * 0.5;
  }

  /** 边缘排序胶囊在水波漫开时向外侧轻轻避让淡出。 */
  private sortAvoidanceOffset(): number {
    const c: number = this.clampedProgress();
    const dir: number = this.rightHanded ? 1 : -1;
    return dir * Math.min(1, c / 0.35) * 18;
  }

  private sortAvoidanceOpacity(): number {
    const c: number = this.clampedProgress();
    return 1 - Math.min(1, c / 0.30);
  }

  private selectedSliderX(state: VisibleTabsResult): number {
    void this.slotMeasureRevision;
    let x: number = BAR_PADDING;
    for (let i: number = 0; i < state.slots.length; i++) {
      const tab: ForumTab = state.slots[i];
      if (tab.id === this.selectedId) { return x; }
      const isDynamic: boolean = state.showExpandButton && i === 2;
      x += this.estimatedSlotWidth(tab, isDynamic) + SLOT_GAP;
    }
    return BAR_PADDING;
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

  /** 特色分区（除最新/热门外的全部分区，含精华），绝不差集隐藏。 */
  private featurePartitions(state: VisibleTabsResult): ForumTab[] {
    return this.tabs.filter((tab: ForumTab): boolean =>
      tab.id !== state.lockedSlot1Id && tab.id !== state.lockedSlot2Id
    );
  }

  /** 双列网格构建：字数 ≥ 6 的长名分区自动独占一整行。 */
  private buildPartitionRows(items: ForumTab[]): PartitionGridRow[] {
    const rows: PartitionGridRow[] = [];
    let pending: ForumTab | undefined = undefined;
    for (let i: number = 0; i < items.length; i++) {
      const tab: ForumTab = items[i];
      const isLong: boolean = tab.name.trim().length >= 6;
      if (isLong) {
        if (pending !== undefined) {
          rows.push({ key: `r-${pending.id}`, items: [pending], fullWidth: false });
          pending = undefined;
        }
        rows.push({ key: `full-${tab.id}`, items: [tab], fullWidth: true });
      } else if (pending === undefined) {
        pending = tab;
      } else {
        rows.push({ key: `pair-${pending.id}-${tab.id}`, items: [pending, tab], fullWidth: false });
        pending = undefined;
      }
    }
    if (pending !== undefined) {
      rows.push({ key: `r-${pending.id}`, items: [pending], fullWidth: false });
    }
    return rows;
  }

  private handleSelectFromSlot(tab: ForumTab): void {
    if (!this.selectionEnabled || this.isDraggingPanel) { return; }
    const index: number = this.tabs.findIndex((item: ForumTab): boolean => item.id === tab.id);
    if (index < 0) { return; }
    const state: VisibleTabsResult = this.visibleState();
    if (state.showExpandButton && tab.id !== state.lockedSlot1Id && tab.id !== state.lockedSlot2Id) {
      this.dynamicSlotId = tab.id;
    }
    haptics.tapLight();
    this.onSelectTab(tab, index);
  }

  private handleSelectFromPanel(tab: ForumTab): void {
    if (!this.selectionEnabled || this.isDraggingPanel) { return; }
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

  private sortLabel(): string {
    return this.currentSort === 1 ? '发布' : '回复';
  }

  private indicatorFillColor(): ResourceColor {
    return ForumBottomNavStyle.indicatorFill();
  }

  private activeTabTextColor(): ResourceColor {
    return ForumBottomNavStyle.activeTabText();
  }

  private inactiveTabTextColor(): ResourceColor {
    return ForumBottomNavStyle.inactiveTabText();
  }

  private effectiveBarHidden(): boolean {
    return this.barHidden && !this.panelOpen && !this.panelMounted && !this.isDraggingPanel;
  }

  private isGridAtTop(): boolean {
    try {
      return this.gridScroller.currentOffset().yOffset <= 1;
    } catch (_err) {
      return true;
    }
  }

  @Builder
  GlassBackdrop() {
    Row().width('100%').height('100%')
  }

  @Builder
  TabsCapsuleMaterialSurface() {
    Column()
      .width(this.tabsCapsuleWidth(this.visibleState()))
      .height(BAR_HEIGHT)
      .borderRadius(BAR_HEIGHT / 2)
      .backgroundColor(Color.Transparent)
      .systemMaterial(materialManager.officialOf(MaterialSlot.BOTTOM_BAR, true))
      .animation(this.tabMorphAnim())
      .hitTestBehavior(HitTestMode.None)
  }

  @Builder
  PanelMaterialSurface() {
    Column()
      .width(this.panelWidth())
      .height(this.effectivePanelHeight(this.visibleState()))
      .borderRadius(26)
      .backgroundColor(ForumBottomNavStyle.panelBackdrop())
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

      Row({ space: 3 }) {
        Text(this.sortLabel())
          .fontSize(14)
          .maxFontScale(1.1)
          .fontWeight(FontWeight.Medium)
          .fontColor(ForumBottomNavStyle.sortText())
          .maxLines(1)
        Text('⇅')
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor(ForumBottomNavStyle.sortArrow())
      }
      .alignItems(VerticalAlign.Center)
    }
    .width(SORT_PILL_WIDTH)
    .height(BAR_HEIGHT)
    .borderRadius(BAR_HEIGHT / 2)
    .clip(false)
    .accessibilityText(`看帖顺序：${this.sortLabel()}，点击切换`)
    .onClick((): void => {
      if (!this.sortEnabled || this.isDraggingPanel) { return; }
      haptics.tapLight();
      this.onToggleSort();
    })
  }

  @Builder
  TabsCapsule() {
    Column({ space: 5 }) {
      // 大吧顶部居中上滑小白条（拉起时随手指微微拉宽增亮，亦支持轻点展开）
      if (this.visibleState().showExpandButton) {
        Row() {
          Column()
            .width(26 + this.clampedProgress() * 14)
            .height(3)
            .borderRadius(1.5)
            .backgroundColor(ForumBottomNavStyle.grabHandle())
        }
        .width(64)
        .height(10)
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Bottom)
        .accessibilityText('上滑或点击展开全部分区')
        .onClick((): void => {
          haptics.tapLight();
          this.onPanelOpenChange(true);
        })
      }

      Stack({ alignContent: Alignment.Start }) {
        MaterialTabs({
          slot: MaterialSlot.BOTTOM_BAR,
          barHeight: BAR_HEIGHT,
          barWidth: this.tabsCapsuleWidth(this.visibleState()),
          applyShadow: true,
          componentMaterial: true,
          barContent: (): void => { this.TabsCapsuleMaterialSurface(); }
        })
          .width(this.tabsCapsuleWidth(this.visibleState()))
          .height(BAR_HEIGHT)
          .borderRadius(BAR_HEIGHT / 2)
          .clip(false)
          .animation(this.tabMorphAnim())
          .hitTestBehavior(HitTestMode.None)

        // 选中态指示器：与外层导航胶囊共用完全相同的弹簧曲线，收缩扩大速度 100% 同步
        if (this.selectedSliderWidth(this.visibleState()) > 0) {
          Row()
            .width(this.selectedSliderWidth(this.visibleState()))
            .height(SLIDER_HEIGHT)
            .borderRadius(SLIDER_HEIGHT / 2)
            .backgroundColor(this.indicatorFillColor())
            .hitTestBehavior(HitTestMode.None)
            .position({ x: this.selectedSliderX(this.visibleState()), y: BAR_PADDING })
            .animation(this.tabMorphAnim())
        }

        Row({ space: SLOT_GAP }) {
          ForEach(this.visibleState().slots, (tab: ForumTab, index: number) => {
            Row() {
              Text(tab.name)
                .fontSize(15)
                .maxFontScale(1.15)
                .fontWeight(tab.id === this.selectedId ? FontWeight.Bold : FontWeight.Medium)
                .fontColor(tab.id === this.selectedId ? this.activeTabTextColor() : this.inactiveTabTextColor())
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
            .onSizeChange((_old: SizeOptions, area: SizeOptions): void => {
              const w: number = Math.ceil(Number(area.width));
              if (w > 0 && this.slotWidths.get(tab.id) !== w) {
                this.slotWidths.set(tab.id, w);
                ++this.slotMeasureRevision;
              }
            })
            .onClick((): void => {
              this.handleSelectFromSlot(tab);
            })
          }, (tab: ForumTab, index: number) => `${index}-${tab.id}-${tab.name}`)
        }
        .height(BAR_HEIGHT)
        .padding({ left: BAR_PADDING, right: BAR_PADDING })
        .alignItems(VerticalAlign.Center)
      }
      .width(this.tabsCapsuleWidth(this.visibleState()))
      .height(BAR_HEIGHT)
      .borderRadius(BAR_HEIGHT / 2)
      .clip(false)
      .animation(this.tabMorphAnim())
    }
    .alignItems(HorizontalAlign.Center)
    .scale({
      x: this.collapsedBarMorphScaleX(),
      y: this.collapsedBarMorphScaleY(),
      centerX: '50%',
      centerY: '100%'
    })
    .opacity(this.collapsedBarMorphOpacity())
    .gesture(
      PanGesture({ direction: PanDirection.Vertical, distance: 4 })
        .onActionStart((): void => {
          if (!this.visibleState().showExpandButton || this.panelOpen) { return; }
          this.beginInteractiveDrag(false);
        })
        .onActionUpdate((event: GestureEvent): void => {
          if (!this.visibleState().showExpandButton || !this.isDraggingPanel) { return; }
          this.updateInteractiveDrag(event.offsetY, false);
        })
        .onActionEnd((event: GestureEvent): void => {
          if (!this.isDraggingPanel) { return; }
          this.endInteractiveDrag(event.velocityY, false);
        })
        .onActionCancel((): void => {
          if (!this.isDraggingPanel) { return; }
          this.endInteractiveDrag(0, false);
        })
    )
  }

  @Builder
  PartitionGridItem(tab: ForumTab, isFullWidth: boolean) {
    Row({ space: 8 }) {
      Column()
        .width(tab.id === this.selectedId ? 6 : 4.5)
        .height(tab.id === this.selectedId ? 6 : 4.5)
        .borderRadius(3)
        .backgroundColor(ForumBottomNavStyle.partitionDot(tab.id === this.selectedId))
        .shadow(ForumBottomNavStyle.partitionDotShadow(tab.id === this.selectedId))

      Text(tab.name)
        .fontSize(14)
        .maxFontScale(1.15)
        .fontWeight(tab.id === this.selectedId ? FontWeight.Bold : FontWeight.Normal)
        .fontColor(ForumBottomNavStyle.partitionLabel(tab.id === this.selectedId))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
    }
    .layoutWeight(isFullWidth ? 0 : 1)
    .width(isFullWidth ? '100%' : undefined)
    .height(34)
    .padding({ left: 12, right: 12 })
    .borderRadius(10)
    .backgroundColor(tab.id === this.selectedId ? ForumBottomNavStyle.indicatorFill() : Color.Transparent)
    .alignItems(VerticalAlign.Center)
    .accessibilityText(`分区 ${tab.name}${tab.id === this.selectedId ? '，已选中' : ''}`)
    .onClick((): void => {
      this.handleSelectFromPanel(tab);
    })
  }

  /** 展开面板最底部固定锚点行：最新、热门、末尾动态槽严格保持在底部原地位置不变。 */
  @Builder
  PanelBottomAnchorRow() {
    Row() {
      Stack({ alignContent: Alignment.Start }) {
        if (this.selectedSliderWidth(this.visibleState()) > 0) {
          Row()
            .width(this.selectedSliderWidth(this.visibleState()))
            .height(SLIDER_HEIGHT)
            .borderRadius(SLIDER_HEIGHT / 2)
            .backgroundColor(this.indicatorFillColor())
            .hitTestBehavior(HitTestMode.None)
            .position({ x: this.selectedSliderX(this.visibleState()), y: BAR_PADDING })
            .animation(this.tabMorphAnim())
        }

        Row({ space: SLOT_GAP }) {
          ForEach(this.visibleState().slots, (tab: ForumTab, index: number) => {
            Row() {
              Text(tab.name)
                .fontSize(15)
                .maxFontScale(1.15)
                .fontWeight(tab.id === this.selectedId ? FontWeight.Bold : FontWeight.Medium)
                .fontColor(tab.id === this.selectedId ? this.activeTabTextColor() : this.inactiveTabTextColor())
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
            .onClick((): void => {
              this.handleSelectFromPanel(tab);
            })
          }, (tab: ForumTab, index: number) => `anchor-${index}-${tab.id}-${tab.name}`)
        }
        .height(BAR_HEIGHT)
        .padding({ left: BAR_PADDING, right: BAR_PADDING })
        .alignItems(VerticalAlign.Center)
      }
      .width(this.tabsCapsuleWidth(this.visibleState()))
      .height(BAR_HEIGHT)
      .animation(this.tabMorphAnim())
    }
    .width('100%')
    .height(BAR_HEIGHT)
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .opacity(this.anchorRowOpacity())
    .gesture(
      PanGesture({ direction: PanDirection.Vertical, distance: 4 })
        .onActionStart((): void => {
          if (!this.panelOpen) { return; }
          this.beginInteractiveDrag(true);
        })
        .onActionUpdate((event: GestureEvent): void => {
          if (!this.isDraggingPanel) { return; }
          this.updateInteractiveDrag(event.offsetY, true);
        })
        .onActionEnd((event: GestureEvent): void => {
          if (!this.isDraggingPanel) { return; }
          this.endInteractiveDrag(event.velocityY, true);
        })
        .onActionCancel((): void => {
          if (!this.isDraggingPanel) { return; }
          this.endInteractiveDrag(0, true);
        })
    )
  }

  @Builder
  ExpandedPartitionsPanel() {
    Stack({ alignContent: Alignment.Bottom }) {
      // 图层 1：原生液态玻璃外壳，做“从底栏胶囊向四周水流漫开”的非等比液态扩散（纯 GPU 变换，零材质闪烁）
      Stack() {
        MaterialTabs({
          slot: MaterialSlot.BOTTOM_BAR,
          barHeight: this.effectivePanelHeight(this.visibleState()),
          barWidth: this.panelWidth(),
          applyShadow: true,
          componentMaterial: true,
          barContent: (): void => { this.PanelMaterialSurface(); }
        })
          .width(this.panelWidth())
          .height(this.effectivePanelHeight(this.visibleState()))
          .borderRadius(26)
          .clip(false)
          .hitTestBehavior(HitTestMode.None)
      }
      .width(this.panelWidth())
      .height(this.effectivePanelHeight(this.visibleState()))
      .borderRadius(26)
      .clip(false)
      .opacity(this.fluidShellOpacity())
      .scale({
        x: this.fluidShellScaleX(this.visibleState()),
        y: this.fluidShellScaleY(this.visibleState()),
        centerX: '50%',
        centerY: '100%'
      })
      .translate({ y: -this.overpullAmount() * 12 })
      .hitTestBehavior(HitTestMode.None)

      // 图层 2：纯 GPU 同步内容层（固定宽高零每帧布局，上方内容与玻璃外壳四边 100% 同步缩放，底部锚点行 1:1 稳在原地）
      Column() {
        // 上半区：固定面板宽度与内容高度，纯 GPU scale(sx, upperSy) 紧贴底部锚点行向上和四周同步舒展
        Column() {
          Column({ space: 6 }) {
            // 顶部拖拽柄 + 标题栏：下拉可跟手收回
            Column({ space: 6 }) {
              Row() {
                Column()
                  .width(30)
                  .height(3.5)
                  .borderRadius(2)
                  .backgroundColor(ForumBottomNavStyle.panelHandle())
              }
              .width('100%')
              .height(14)
              .justifyContent(FlexAlign.Center)
              .alignItems(VerticalAlign.Center)
              .onClick((): void => {
                haptics.tapLight();
                this.onPanelOpenChange(false);
              })

              Row() {
                Row({ space: 6 }) {
                  Text('全部分区')
                    .fontSize(14)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(ForumBottomNavStyle.panelTitle())
                  Text(`${this.featurePartitions(this.visibleState()).length}`)
                    .fontSize(11)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(ForumBottomNavStyle.panelCountText())
                    .padding({ left: 6, right: 6, top: 1.5, bottom: 1.5 })
                    .borderRadius(8)
                    .backgroundColor(ForumBottomNavStyle.panelCountBg())
                }
                .alignItems(VerticalAlign.Center)

                Blank()

                if (this.showSortButton()) {
                  Row({ space: 2 }) {
                    ForEach(['按回复', '按发布'], (label: string, sortVal: number) => {
                      Text(label)
                        .fontSize(11)
                        .fontWeight(this.currentSort === sortVal ? FontWeight.Bold : FontWeight.Normal)
                        .fontColor(ForumBottomNavStyle.panelSortText(this.currentSort === sortVal))
                        .padding({ left: 9, right: 9, top: 4, bottom: 4 })
                        .borderRadius(10)
                        .backgroundColor(
                          this.currentSort === sortVal
                            ? ForumBottomNavStyle.panelSortSelectedBg()
                            : Color.Transparent
                        )
                        .onClick((): void => {
                          if (!this.sortEnabled || this.currentSort === sortVal) { return; }
                          haptics.tapLight();
                          this.onSelectSort(sortVal);
                        })
                    }, (label: string) => label)
                  }
                  .padding(2.5)
                  .borderRadius(12)
                  .backgroundColor(ForumBottomNavStyle.panelSortTrackBg())
                }
              }
              .width('100%')
              .padding({ left: 4, right: 4 })
              .alignItems(VerticalAlign.Center)
            }
            .width('100%')
            .gesture(
              PanGesture({ direction: PanDirection.Vertical, distance: 4 })
                .onActionStart((): void => {
                  if (!this.panelOpen) { return; }
                  this.beginInteractiveDrag(true);
                })
                .onActionUpdate((event: GestureEvent): void => {
                  if (!this.isDraggingPanel) { return; }
                  this.updateInteractiveDrag(event.offsetY, true);
                })
                .onActionEnd((event: GestureEvent): void => {
                  if (!this.isDraggingPanel) { return; }
                  this.endInteractiveDrag(event.velocityY, true);
                })
                .onActionCancel((): void => {
                  if (!this.isDraggingPanel) { return; }
                  this.endInteractiveDrag(0, true);
                })
            )

            // 去套娃双列左对齐网格（展示除最新/热门外的全部特色分区，含精华，字数 ≥ 6 自动跨 2 列）
            Scroll(this.gridScroller) {
              Column({ space: 3 }) {
                ForEach(this.buildPartitionRows(this.featurePartitions(this.visibleState())), (row: PartitionGridRow) => {
                  Row({ space: 8 }) {
                    if (row.fullWidth) {
                      this.PartitionGridItem(row.items[0], true)
                    } else {
                      this.PartitionGridItem(row.items[0], false)
                      if (row.items.length > 1) {
                        this.PartitionGridItem(row.items[1], false)
                      } else {
                        Blank().layoutWeight(1)
                      }
                    }
                  }
                  .width('100%')
                }, (row: PartitionGridRow) => row.key)
              }
              .width('100%')
              .padding({ top: 0, bottom: 4 })
            }
            .width('100%')
            .constraintSize({ maxHeight: Math.max(100, this.maxPanelHeight() - BAR_HEIGHT - 74) })
            .scrollBar(BarState.Off)
            .parallelGesture(
              PanGesture({ direction: PanDirection.Vertical, distance: 6 })
                .onActionStart((): void => {
                  this.panelDragActive = false;
                })
                .onActionUpdate((event: GestureEvent): void => {
                  if (!this.panelDragActive) {
                    if (this.panelOpen && event.offsetY > 8 && this.isGridAtTop()) {
                      this.panelDragActive = true;
                      this.beginInteractiveDrag(true);
                    } else {
                      return;
                    }
                  }
                  this.updateInteractiveDrag(event.offsetY, true);
                })
                .onActionEnd((event: GestureEvent): void => {
                  if (!this.panelDragActive) { return; }
                  this.panelDragActive = false;
                  this.endInteractiveDrag(event.velocityY, true);
                })
                .onActionCancel((): void => {
                  if (!this.panelDragActive) { return; }
                  this.panelDragActive = false;
                  this.endInteractiveDrag(0, true);
                })
            )
          }
          .width('100%')
          .padding({ left: 14, right: 14, top: 6, bottom: 2 })

          // 极轻分隔线，随上半区底边一同贴合在底部锚点行上方
          Column()
            .width('100%')
            .height(0.8)
            .backgroundColor(ForumBottomNavStyle.panelDivider())
        }
        .width('100%')
        .opacity(this.fluidContentOpacity())
        .scale({
          x: this.fluidShellScaleX(this.visibleState()),
          y: this.upperContentScaleY(this.visibleState()),
          centerX: '50%',
          centerY: '100%'
        })

        // 最底部固定锚点行：最新 / 热门 / 末尾槽位，1:1 原地不动
        this.PanelBottomAnchorRow()
      }
      .width(this.panelWidth())
      .translate({ y: -this.overpullAmount() * 12 })
      .onSizeChange((_old: SizeOptions, area: SizeOptions): void => {
        const h: number = Math.ceil(Number(area.height));
        if (h > 0 && Math.abs(h - this.panelMeasuredHeight) > 0.5) {
          this.panelMeasuredHeight = h;
        }
      })
    }
    .width(this.panelWidth())
    .borderRadius(26)
    .clip(false)
    .hitTestBehavior(this.panelOpen ? HitTestMode.Default : HitTestMode.None)
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      // 全屏透明点击拦截层（无背景遮罩，仅负责点击面板外空白处丝滑收起）
      if (this.panelMounted) {
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor(Color.Transparent)
          .hitTestBehavior(this.panelOpen ? HitTestMode.Default : HitTestMode.None)
          .onClick((): void => {
            this.onPanelOpenChange(false);
          })
      }

      // 展开态全部分区液态玻璃面板（水流四周扩散）
      if (this.panelMounted && this.tabs.length > 0) {
        Column() {
          this.ExpandedPartitionsPanel()
        }
        .width('100%')
        .padding({ bottom: BOTTOM_INSET })
        .alignItems(HorizontalAlign.Center)
        .hitTestBehavior(HitTestMode.Transparent)
      }

      // 收起态底部双件套：分区胶囊严格水平居中；排序胶囊独立贴握持侧边缘
      Stack({ alignContent: Alignment.Bottom }) {
        if (this.showSortButton()) {
          Stack() {
            this.SortCapsule()
          }
          .width(SORT_PILL_WIDTH)
          .height(BAR_HEIGHT)
          .position({ x: this.sortButtonX(), y: this.visibleState().showExpandButton ? 15 : 0 })
          .translate({ x: this.sortSlideOffset + this.sortAvoidanceOffset(), y: 0 })
          .scale({
            x: 1 - this.clampedProgress() * 0.14,
            y: 1 - this.clampedProgress() * 0.14
          })
          .opacity(this.sortAvoidanceOpacity())
          .transition(motionConfig.transition(TransitionEffect.OPACITY.animation(motionConfig.fadeParam(160, 100))))
        }

        this.TabsCapsule()
      }
      .width('100%')
      .height(this.visibleState().showExpandButton ? BAR_HEIGHT + 15 : BAR_HEIGHT)
      .margin({ bottom: BOTTOM_INSET })
      .translate({ y: this.effectiveBarHidden() ? BAR_HEIGHT + BOTTOM_INSET + 28 : 0 })
      .opacity(this.effectiveBarHidden() ? 0 : 1)
      .visibility(this.barHiddenSettled ? Visibility.Hidden : Visibility.Visible)
      .animation(this.isDraggingPanel ? undefined : motionConfig.fadeParam(220, 120))
      .hitTestBehavior(this.panelOpen || this.effectiveBarHidden() ? HitTestMode.None : HitTestMode.Transparent)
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
    .height('100%')
    .zIndex(25)
    .visibility(this.visible ? Visibility.Visible : Visibility.Hidden)
    .hitTestBehavior(this.panelOpen ? HitTestMode.Default : HitTestMode.Transparent)
  }
}
