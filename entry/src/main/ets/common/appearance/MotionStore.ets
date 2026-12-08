import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { accessibility } from '@kit.AccessibilityKit';
import {
  DEFAULT_MOTION_MODE,
  DEFAULT_SPRING_FEEL,
  LEGACY_MOTION_KEYS,
  MOTION_KEY_HAPTICS,
  MOTION_KEY_MODE,
  MOTION_KEY_SHARED_TRANSITION,
  MOTION_KEY_SPRING_FEEL,
  MOTION_KEY_TOUCH_GLOW,
  MOTION_STORE,
  MotionMode,
  MotionPreferenceSnapshot,
  SpringFeel,
  migrateLegacyMotionPrefs,
  motionSummaryLabel,
  normalizeMotionMode,
  normalizeSpringFeel
} from './MotionConfig';

/** 全站动效偏好单一存储源。串行写入快照，尊重系统「减弱动态」且不覆写用户偏好。 */
@ObservedV2
export class MotionStore {
  @Trace motionMode: MotionMode = DEFAULT_MOTION_MODE;
  @Trace springFeel: SpringFeel = DEFAULT_SPRING_FEEL;
  @Trace enableSharedTransition: boolean = true;
  @Trace enableTouchGlow: boolean = true;
  @Trace enableHaptics: boolean = true;
  @Trace saveError: string = '';
  @Trace systemReducedMotion: boolean = false;
  @Trace systemMotionError: string = '';

  private systemListening: boolean = false;
  private readonly onSystemMotionChanged: (reduced: boolean) => void = (reduced: boolean): void => {
    this.systemReducedMotion = reduced;
    this.systemMotionError = '';
  };
  private loaded: boolean = false;
  private writes: Promise<void> = Promise.resolve();

  load(context: common.UIAbilityContext): void {
    if (this.loaded) { return; }
    this.loaded = true;
    try {
      const store = preferences.getPreferencesSync(context, { name: MOTION_STORE });
      if (store.hasSync(MOTION_KEY_MODE)) {
        const rawMode = store.getSync(MOTION_KEY_MODE, DEFAULT_MOTION_MODE);
        const rawFeel = store.getSync(MOTION_KEY_SPRING_FEEL, DEFAULT_SPRING_FEEL);
        const rawShared = store.getSync(MOTION_KEY_SHARED_TRANSITION, true);
        const rawGlow = store.getSync(MOTION_KEY_TOUCH_GLOW, true);
        const rawHaptics = store.getSync(MOTION_KEY_HAPTICS, true);
        this.motionMode = typeof rawMode === 'string' ? normalizeMotionMode(rawMode) : DEFAULT_MOTION_MODE;
        this.springFeel = typeof rawFeel === 'string' ? normalizeSpringFeel(rawFeel) : DEFAULT_SPRING_FEEL;
        this.enableSharedTransition = typeof rawShared === 'boolean' ? rawShared : true;
        this.enableTouchGlow = typeof rawGlow === 'boolean' ? rawGlow : true;
        this.enableHaptics = typeof rawHaptics === 'boolean' ? rawHaptics : true;
        if (this.hasAnyLegacyKey(store)) {
          void this.save(context);
        }
        return;
      }
      if (this.hasAnyLegacyKey(store)) {
        const rawEnabled = store.hasSync('enabled') ? store.getSync('enabled', true) : undefined;
        const rawArkui = store.hasSync('arkui') ? store.getSync('arkui', true) : undefined;
        const rawHds = store.hasSync('hds') ? store.getSync('hds', true) : undefined;
        const rawSelected = store.hasSync('selected') ? store.getSync('selected', 0) : undefined;
        const rawProfile = store.hasSync('profile') ? store.getSync('profile', 'spring_smooth') : undefined;
        const migrated: MotionPreferenceSnapshot = migrateLegacyMotionPrefs(
          typeof rawEnabled === 'boolean' ? rawEnabled : undefined,
          typeof rawArkui === 'boolean' ? rawArkui : undefined,
          typeof rawHds === 'boolean' ? rawHds : undefined,
          typeof rawSelected === 'number' ? rawSelected : undefined,
          typeof rawProfile === 'string' ? rawProfile : undefined
        );
        this.motionMode = migrated.motionMode;
        this.springFeel = migrated.springFeel;
        this.enableSharedTransition = migrated.enableSharedTransition;
        this.enableTouchGlow = migrated.enableTouchGlow;
        this.enableHaptics = migrated.enableHaptics;
        void this.save(context);
      }
    } catch (_) {
      this.saveError = '动效偏好读取失败，本次使用默认设置';
    }
  }

  private hasAnyLegacyKey(store: preferences.Preferences): boolean {
    for (let i: number = 0; i < LEGACY_MOTION_KEYS.length; i++) {
      if (store.hasSync(LEGACY_MOTION_KEYS[i])) {
        return true;
      }
    }
    return false;
  }

  /** 实际生效动效模式：系统开启减弱动态时，完整模式自动降级为简约（不改写用户偏好）。 */
  effectiveMode(): MotionMode {
    if (this.motionMode === 'off') { return 'off'; }
    if (this.systemReducedMotion) { return 'simple'; }
    return this.motionMode;
  }

  isFull(): boolean {
    return this.effectiveMode() === 'full';
  }

  isSimple(): boolean {
    return this.effectiveMode() === 'simple';
  }

  isOff(): boolean {
    return this.effectiveMode() === 'off';
  }

  /** 共享元素转场：动效关闭或系统开启减弱动态时一并关闭。 */
  sharedTransitionEnabled(): boolean {
    return !this.isOff() && !this.systemReducedMotion && this.enableSharedTransition;
  }

  /** 触控光效：动效关闭或系统减弱动态时关闭。 */
  touchGlowEnabled(): boolean {
    return !this.isOff() && !this.systemReducedMotion && this.enableTouchGlow;
  }

  /** 线性马达微震反馈：由独立开关控制。 */
  hapticsEnabled(): boolean {
    return this.enableHaptics;
  }

  /** 设置首页「动效」右侧展示摘要。 */
  summaryLabel(): string {
    return motionSummaryLabel(this.motionMode, this.springFeel);
  }

  /** 系统限制只影响有效动效，不写入或覆盖用户偏好；回到前台时重新读取并补偿监听失败。 */
  startSystemTracking(): void {
    try {
      this.systemReducedMotion = accessibility.isAnimationReduceEnabledSync();
      this.systemMotionError = '';
    } catch (_) {
      this.systemMotionError = '系统动效设置读取失败，本次未能更新系统状态';
    }
    if (this.systemListening) { return; }
    try {
      accessibility.onAnimationReduceStateChange(this.onSystemMotionChanged);
      this.systemListening = true;
    } catch (_) {
      this.systemMotionError = '系统动效设置监听失败，返回应用后会重试';
    }
  }

  stopSystemTracking(): void {
    if (!this.systemListening) { return; }
    try {
      accessibility.offAnimationReduceStateChange(this.onSystemMotionChanged);
      this.systemListening = false;
    } catch (_) {
      this.systemMotionError = '系统动效设置监听停止失败';
    }
  }

  async setMotionMode(mode: MotionMode, context: common.UIAbilityContext): Promise<void> {
    this.motionMode = normalizeMotionMode(mode);
    await this.save(context);
  }

  async setSpringFeel(feel: SpringFeel, context: common.UIAbilityContext): Promise<void> {
    this.springFeel = normalizeSpringFeel(feel);
    await this.save(context);
  }

  async setSharedTransition(enabled: boolean, context: common.UIAbilityContext): Promise<void> {
    this.enableSharedTransition = enabled;
    await this.save(context);
  }

  async setTouchGlow(enabled: boolean, context: common.UIAbilityContext): Promise<void> {
    this.enableTouchGlow = enabled;
    await this.save(context);
  }

  async setHaptics(enabled: boolean, context: common.UIAbilityContext): Promise<void> {
    this.enableHaptics = enabled;
    await this.save(context);
  }

  private async save(context: common.UIAbilityContext): Promise<void> {
    const mode: MotionMode = this.motionMode;
    const feel: SpringFeel = this.springFeel;
    const shared: boolean = this.enableSharedTransition;
    const glow: boolean = this.enableTouchGlow;
    const haptics: boolean = this.enableHaptics;
    const operation: Promise<void> = this.writes.then(async (): Promise<void> => {
      const store = await preferences.getPreferences(context, MOTION_STORE);
      await store.put(MOTION_KEY_MODE, mode);
      await store.put(MOTION_KEY_SPRING_FEEL, feel);
      await store.put(MOTION_KEY_SHARED_TRANSITION, shared);
      await store.put(MOTION_KEY_TOUCH_GLOW, glow);
      await store.put(MOTION_KEY_HAPTICS, haptics);
      for (let i: number = 0; i < LEGACY_MOTION_KEYS.length; i++) {
        try {
          await store.delete(LEGACY_MOTION_KEYS[i]);
        } catch (_) {
          // 忽略不存在的旧键
        }
      }
      await store.flush();
    });
    this.writes = operation.catch(() => {});
    try {
      await operation;
      this.saveError = '';
    } catch (_) {
      this.saveError = '动效设置本次已生效，保存失败，重启后可能恢复旧值';
    }
  }
}

export const motionStore: MotionStore = new MotionStore();
