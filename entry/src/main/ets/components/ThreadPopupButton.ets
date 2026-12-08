import { motionConfig } from '../common/appearance/MotionPolicy';
import { haptics } from '../common/appearance/Haptics';
import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { motion } from '@kit.MultimodalAwarenessKit';
import { GlassCircleButton } from './GlassCircleButton';
import { smartReachStore, SmartReachStore } from '../common/appearance/SmartReachStore';
import { MaterialSlot } from '../common/material/MaterialConfig';
import {
  clampFloating, dockFloatingX, holdingSide, HoldingSession, HoldingSource, positionRatio,
  threadActionBounds, threadFanPoints, ThreadFanPoint, THREAD_ACTION_BUTTON_SIZE, floatingButtonHitRegion
} from '../model/SmartReach';

class ThreadHoldingSource implements HoldingSource {
  on(callback: (status: number) => void): void { motion.on('holdingHandChanged', callback); }
  off(callback: (status: number) => void): void { motion.off('holdingHandChanged', callback); }
}

/** 沉浸光感帖子操作按钮；只有按钮内侧处理触摸，松手吸附最近侧边并保留高度。 */
@ComponentV2
export struct ThreadPopupButton {
  @Param viewportWidth: number = 0;
  @Param viewportHeight: number = 0;
  @Param topInset: number = 0;
  @Param active: boolean = true;
  /** 覆盖层（如回复输入框、楼中楼弹层）出现时隐藏按钮，由组件内部承接避免外部挂通用属性生成 __Common__ 挡滑。 */
  @Param hiddenByOverlay: boolean = false;
  @Param open: boolean = false;
  @Event onOpenChange: (open: boolean) => void = (): void => {};
  @Builder emptyAction(_index: number) {}
  @BuilderParam action: (index: number) => void = this.emptyAction;
  @Local prefs: SmartReachStore = smartReachStore;
  @Local x: number = 0;
  @Local y: number = 0;
  @Local ready: boolean = false;
  private alive: boolean = false;
  private pressed: boolean = false;
  private dragging: boolean = false;
  private originX: number = 0;
  private originY: number = 0;
  private lastSide: number = 0;
  private pendingSide: number = 0;
  private timer: number = -1;
  private suppressClickUntil: number = 0;
  private session: HoldingSession = new HoldingSession(new ThreadHoldingSource(), (status: number): void => {
    this.onHolding(status);
  });

  aboutToAppear(): void {
    this.alive = true;
    this.prefs.load(this.context());
    this.restorePosition();
    this.syncSubscription();
  }

  aboutToDisappear(): void {
    this.alive = false;
    this.cancelPending();
    this.stop();
    this.onOpenChange(false);
  }

  private context(): common.UIAbilityContext { return this.getUIContext().getHostContext() as common.UIAbilityContext; }

  @Monitor('viewportWidth', 'viewportHeight', 'topInset')
  restorePosition(): void {
    if (this.viewportWidth <= 0 || this.viewportHeight <= 0) { return; }
    const b = threadActionBounds(this.viewportWidth, this.viewportHeight, this.topInset);
    this.x = this.prefs.threadXRatio < 0 ? b.maxX :
      dockFloatingX(b.minX + this.prefs.threadXRatio * (b.maxX - b.minX), b);
    this.y = this.prefs.threadYRatio < 0 ? b.maxY : b.minY + this.prefs.threadYRatio * (b.maxY - b.minY);
    this.ready = true;
    this.onOpenChange(false);
    this.scheduleMove();
  }

  @Monitor('prefs.enabled', 'prefs.foreground', 'active')
  syncSubscription(): void {
    if (!this.alive) { return; }
    if (!this.active || !this.prefs.enabled || !this.prefs.foreground) {
      this.cancelPending(); this.stop();
      if (!this.active || !this.prefs.foreground) { this.onOpenChange(false); }
      return;
    }
    if (!canIUse('SystemCapability.MultimodalAwareness.Motion')) {
      this.prefs.status = '当前设备不支持智感握姿，可手动拖拽'; return;
    }
    try { this.session.start(); this.prefs.status = '等待识别握姿'; }
    catch (error) {
      const code = (error as BusinessError).code;
      this.prefs.status = code === 801 ? '当前设备不支持智感握姿，可手动拖拽' :
        code === 201 ? '握姿权限未授予，可手动拖拽' : '握姿服务暂不可用，可手动拖拽';
    }
  }

  private stop(): void {
    this.lastSide = 0;
    try { this.session.stop(); }
    catch (_) { this.prefs.status = '握姿监听停止失败，已暂停自动移动'; }
  }

  private cancelPending(): void {
    if (this.timer >= 0) { clearTimeout(this.timer); this.timer = -1; }
    this.pendingSide = 0;
  }

  private onHolding(status: number): void {
    if (!this.alive || !this.active || !this.prefs.enabled || !this.prefs.foreground) { return; }
    const side = holdingSide(status);
    this.prefs.status = side === -1 ? '已识别左手握持' : side === 1 ? '已识别右手握持' :
      status === 3 ? '双手握持，保持当前位置' : status === 0 ? '未握持，保持当前位置' : '未识别，保持当前位置';
    if (side === 0) { this.cancelPending(); this.lastSide = 0; return; }
    // 操作期间到达的握姿不排队，避免关闭菜单/松手后抢走位置。
    if (this.pressed || this.dragging || this.open) { return; }
    if (side === this.lastSide) { return; }
    this.lastSide = side;
    this.pendingSide = side;
    this.scheduleMove();
  }

  @Monitor('open')
  menuChanged(): void {
    if (this.open) { this.cancelPending(); }
  }

  private scheduleMove(): void {
    if (this.timer >= 0) { clearTimeout(this.timer); this.timer = -1; }
    if (this.pendingSide === 0 || !this.ready || this.pressed || this.dragging || this.open) { return; }
    this.timer = setTimeout((): void => {
      this.timer = -1;
      if (!this.alive || !this.active || !this.prefs.enabled || !this.prefs.foreground ||
        this.pressed || this.dragging || this.open) { return; }
      const b = threadActionBounds(this.viewportWidth, this.viewportHeight, this.topInset);
      const side = this.pendingSide;
      this.pendingSide = 0;
      motionConfig.animate(this.getUIContext(), motionConfig.standardParam(), (): void => {
        this.x = side === -1 ? b.minX : b.maxX;
      });
    }, 400);
  }

  private dragStart(): void {
    this.dragging = true;
    this.cancelPending();
    this.onOpenChange(false);
    this.originX = this.x;
    this.originY = this.y;
  }

  private dragUpdate(event: GestureEvent): void {
    const b = threadActionBounds(this.viewportWidth, this.viewportHeight, this.topInset);
    const nextX: number = clampFloating(this.originX + event.offsetX, b.minX, b.maxX);
    const nextY: number = clampFloating(this.originY + event.offsetY, b.minY, b.maxY);
    motionConfig.animate(this.getUIContext(), motionConfig.responsiveParam(0), (): void => {
      this.x = nextX;
      this.y = nextY;
    });
  }

  private dragEnd(cancelled: boolean, velocityX: number = 0): void {
    this.dragging = false;
    this.pressed = false;
    this.suppressClickUntil = Date.now() + 300;
    this.cancelPending();
    this.lastSide = 0;
    if (cancelled) { this.x = this.originX; this.y = this.originY; return; }
    const b = threadActionBounds(this.viewportWidth, this.viewportHeight, this.topInset);
    const dockedX: number = Math.abs(velocityX) > 450
      ? (velocityX < 0 ? b.minX : b.maxX)
      : dockFloatingX(this.x, b);
    const dx: number = dockedX - this.x;
    const denom: number = dx >= 0 ? Math.max(40, dx) : Math.min(-40, dx);
    const rawV: number = Math.abs(dx) > 1 ? velocityX / denom : 0;
    const normalizedV: number = Math.max(-14, Math.min(14, rawV));
    motionConfig.animate(this.getUIContext(), motionConfig.interpolatingParam(normalizedV), (): void => {
      this.x = dockedX;
    });
    haptics.edgeSnap();
    this.prefs.setThreadPosition(positionRatio(dockedX, b.minX, b.maxX), positionRatio(this.y, b.minY, b.maxY),
      this.context()).catch((error: Error): void => {
      if (this.alive) { this.getUIContext().getPromptAction().showToast({ message: error.message }); }
    });
  }

  private fanPoint(index: number): ThreadFanPoint {
    return threadFanPoints(this.x, this.y, this.viewportWidth, this.viewportHeight, this.topInset)[index];
  }

  /** 展开层仅命中六个按钮的内侧，空隙直接交给下方帖子列表。 */
  private hitRegions(): Rectangle[] {
    const regions: Rectangle[] = [floatingButtonHitRegion(THREAD_ACTION_BUTTON_SIZE, this.x, this.y)];
    if (this.open && this.ready && this.active) {
      for (const point of threadFanPoints(this.x, this.y, this.viewportWidth, this.viewportHeight, this.topInset)) {
        regions.push(floatingButtonHitRegion(THREAD_ACTION_BUTTON_SIZE, point.x, point.y));
      }
    }
    return regions;
  }

  @Builder
  MainButton() {
    Stack() {
      GlassCircleButton({ symbol: $r('sys.symbol.more'), diameter: THREAD_ACTION_BUTTON_SIZE,
        iconSize: 24, slot: MaterialSlot.BOTTOM_BAR })
        .hitTestBehavior(HitTestMode.BLOCK_DESCENDANTS)
    }
    .width(THREAD_ACTION_BUTTON_SIZE).height(THREAD_ACTION_BUTTON_SIZE)
    .opacity(this.ready ? 1 : 0)
    .position({ x: this.x, y: this.y })
    .responseRegion(floatingButtonHitRegion(THREAD_ACTION_BUTTON_SIZE))
    .id('thread-popup-action-button')
    .accessibilityText('帖子操作，可拖拽移动')
    .onClick((): void => {
      if (this.active && !this.dragging && Date.now() >= this.suppressClickUntil) {
        this.onOpenChange(!this.open);
      }
    })
    .onTouch((event: TouchEvent): void => {
      event.stopPropagation();
      if (event.type === TouchType.Down) { this.pressed = true; this.cancelPending(); }
      else if (event.type === TouchType.Up || event.type === TouchType.Cancel) { this.pressed = false; }
    })
    .priorityGesture(PanGesture({ direction: PanDirection.All, distance: 8 })
      .onActionStart((): void => { this.dragStart(); })
      .onActionUpdate((event: GestureEvent): void => { this.dragUpdate(event); })
      .onActionEnd((event: GestureEvent): void => { this.dragEnd(false, event.velocityX); })
      .onActionCancel((): void => { this.dragEnd(true); }))
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      if (this.open && this.ready && this.active) {
        ForEach([0, 1, 2, 3, 4], (index: number) => {
          Stack() { this.action(index); }
          .width(THREAD_ACTION_BUTTON_SIZE).height(THREAD_ACTION_BUTTON_SIZE)
          .hitTestBehavior(HitTestMode.Transparent)
          .position(this.fanPoint(index))
          .transition(motionConfig.transition(
            TransitionEffect.OPACITY.combine(TransitionEffect.translate({
              x: this.x - this.fanPoint(index).x, y: this.y - this.fanPoint(index).y
            })).animation(motionConfig.responsiveParam())
          ))
        }, (index: number): string => `${index}`)
      }
      this.MainButton()
    }
    .width(this.viewportWidth).height(this.viewportHeight)
    .position({ x: 0, y: 0 })
    .visibility(this.hiddenByOverlay ? Visibility.Hidden : Visibility.Visible)
    .responseRegion(this.hitRegions())
    .hitTestBehavior(this.hiddenByOverlay || !this.ready
      ? HitTestMode.None
      : (this.active ? HitTestMode.Default : HitTestMode.BLOCK_DESCENDANTS))
    .accessibilityLevel(this.active && !this.hiddenByOverlay ? 'auto' : 'no-hide-descendants')
  }
}
