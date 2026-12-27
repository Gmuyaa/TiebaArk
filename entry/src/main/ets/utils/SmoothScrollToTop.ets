/**
 * 长列表两段式回顶（远距无动画瞬移预定位 + 下一帧近距平滑刹停）。
 * 避免直接带动画从深处滚回顶部时途经大量虚拟化卡片引发集中建卡、量尺与解码掉帧。
 */
export const SCROLL_TO_TOP_GLIDE_ANIMATION: ScrollAnimationOptions = {
  duration: 280,
  curve: Curve.FastOutSlowIn,
  canOverScroll: false
};

const STAGE2_DELAY_MS: number = 16;

export class TwoStageScrollToTop {
  private timer: number = -1;
  private seq: number = 0;

  cancel(): void {
    this.seq++;
    if (this.timer >= 0) {
      clearTimeout(this.timer);
      this.timer = -1;
    }
  }

  /**
   * 索引型列表（WaterFlow / List）：近距直接平滑回顶；远距先无动画跳至 `jumpIndex`，
   * 留出一帧让布局落定，再平滑滚完最后一段到 `targetIndex`。
   */
  runByIndex(
    scroller: Scroller,
    currentIndex: number,
    animate: boolean,
    threshold: number = 6,
    jumpIndex: number = 4,
    targetIndex: number = 0,
    onStage2Start?: () => void
  ): void {
    this.cancel();
    if (!animate || currentIndex <= threshold) {
      try {
        scroller.scrollToIndex(targetIndex, animate, ScrollAlign.START);
      } catch (_) {}
      if (onStage2Start !== undefined) {
        onStage2Start();
      }
      return;
    }
    const token: number = this.seq;
    const safeJump: number = Math.max(targetIndex + 1, Math.min(jumpIndex, currentIndex - 1));
    try {
      scroller.scrollToIndex(safeJump, false, ScrollAlign.START);
    } catch (_) {
      return;
    }
    this.timer = setTimeout((): void => {
      this.timer = -1;
      if (token !== this.seq) {
        return;
      }
      try {
        scroller.scrollToIndex(targetIndex, true, ScrollAlign.START);
      } catch (_) {}
      if (onStage2Start !== undefined) {
        onStage2Start();
      }
    }, STAGE2_DELAY_MS);
  }

  /**
   * 偏移量型列表（支持自定义瞬移定位回调，用于含 ListItemGroup 的吧页）：
   * 近距使用 280ms 减速曲线直接回顶（替代系统默认 1000ms），远距先瞬移至顶部附近再平滑刹停。
   */
  runByOffset(
    scroller: Scroller,
    isFar: boolean,
    targetOffset: number,
    animate: boolean,
    teleportNear: () => void,
    onStage2Start?: () => void
  ): void {
    this.cancel();
    if (!animate || !isFar) {
      try {
        scroller.scrollTo({
          xOffset: 0,
          yOffset: targetOffset,
          animation: animate ? SCROLL_TO_TOP_GLIDE_ANIMATION : false
        });
      } catch (_) {}
      if (onStage2Start !== undefined) {
        onStage2Start();
      }
      return;
    }
    const token: number = this.seq;
    try {
      teleportNear();
    } catch (_) {
      return;
    }
    this.timer = setTimeout((): void => {
      this.timer = -1;
      if (token !== this.seq) {
        return;
      }
      try {
        scroller.scrollTo({
          xOffset: 0,
          yOffset: targetOffset,
          animation: SCROLL_TO_TOP_GLIDE_ANIMATION
        });
      } catch (_) {}
      if (onStage2Start !== undefined) {
        onStage2Start();
      }
    }, STAGE2_DELAY_MS);
  }
}
