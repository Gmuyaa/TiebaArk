/**
 * 线性马达微震动统一封装。
 * 严格克制：仅用于状态确认与物理碰撞（点赞/收藏、下拉刷新过线、悬浮刷新按钮贴边、字号滑块过 100% 刻度），
 * 列表滑动与常规进帖绝不触发震动。
 */
import { vibrator } from '@kit.SensorServiceKit';
import { motionStore } from './MotionStore';

export class Haptics {
  private trigger(effectId: string, usage: vibrator.Usage): void {
    if (!motionStore.hapticsEnabled()) {
      return;
    }
    try {
      void vibrator.startVibration(
        { type: 'preset', effectId: effectId, count: 1 },
        { usage: usage }
      ).catch(() => {});
    } catch (_) {
      // 无线性马达或系统限制时静默降级
    }
  }

  /** 点赞 / 收藏按下瞬间极轻单次微震。 */
  tapLight(): void {
    this.trigger(vibrator.HapticFeedback.EFFECT_SOFT, 'touch');
  }

  /** 下拉刷新越过触发阈值瞬间轻震，提示松手刷新。 */
  refreshThreshold(): void {
    this.trigger(vibrator.HapticFeedback.EFFECT_SHARP, 'physicalFeedback');
  }

  /** 悬浮刷新按钮贴边回弹瞬间轻微阻尼触感。 */
  edgeSnap(): void {
    this.trigger(vibrator.HapticFeedback.EFFECT_SOFT, 'physicalFeedback');
  }

  /** 字号滑块经过 100% 默认刻度时清脆刻度感。 */
  tickDetent(): void {
    this.trigger(vibrator.HapticFeedback.EFFECT_SHARP, 'physicalFeedback');
  }

  /** 长按触发动作面板瞬间的确认微震。 */
  longPress(): void {
    this.trigger(vibrator.HapticFeedback.EFFECT_SHARP, 'touch');
  }
}

export const haptics: Haptics = new Haptics();
