/** 顶栏模糊本机偏好：退出登录与切换账号均保留，不纳入缓存清理范围。 */
import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  DEFAULT_TOP_BAR_BLUR_SENSITIVITY,
  DEFAULT_TOP_BAR_BLUR_STYLE,
  DEFAULT_TOP_BAR_BLUR_TRIGGER,
  TOP_BAR_BLUR_FADE_DEFAULT,
  TOP_BAR_BLUR_RADIUS_DEFAULT,
  TopBarBlurConfig,
  TopBarBlurSensitivity,
  TopBarBlurStyle,
  TopBarBlurTrigger,
  defaultTopBarBlurConfig,
  isValidTopBarBlurFadeHeight,
  isValidTopBarBlurRadius,
  isValidTopBarBlurSensitivity,
  isValidTopBarBlurStyle,
  isValidTopBarBlurTrigger,
  normalizeTopBarBlurFadeHeight,
  normalizeTopBarBlurRadius,
  normalizeTopBarBlurSensitivity,
  normalizeTopBarBlurStyle,
  normalizeTopBarBlurTrigger,
  topBarBlurTriggerOffsetVp
} from '../../model/TopBarBlur';
import { PreferenceGate } from './PreferenceGate';

const STORE: string = 'tieba_top_bar_blur_prefs';
const KEY_STYLE: string = 'style';
const KEY_RADIUS: string = 'radius';
const KEY_FADE_HEIGHT: string = 'fade_height';
const KEY_TRIGGER: string = 'trigger';
const KEY_SENSITIVITY: string = 'sensitivity';

export interface TopBarBlurRawValues {
  style: number | undefined;
  radius: number | undefined;
  fadeHeight: number | undefined;
  trigger: number | undefined;
  sensitivity: number | undefined;
}

export interface TopBarBlurPersistence {
  read(context?: common.UIAbilityContext): Promise<TopBarBlurRawValues>;
  write(config: TopBarBlurConfig, context?: common.UIAbilityContext): Promise<void>;
}

class PreferencesTopBarBlurPersistence implements TopBarBlurPersistence {
  async read(context?: common.UIAbilityContext): Promise<TopBarBlurRawValues> {
    if (context === undefined) { throw new Error('Top bar blur preferences need an ability context'); }
    const store: preferences.Preferences = await preferences.getPreferences(context, STORE);
    const rawStyle = await store.get(KEY_STYLE, DEFAULT_TOP_BAR_BLUR_STYLE as number);
    const rawRadius = await store.get(KEY_RADIUS, TOP_BAR_BLUR_RADIUS_DEFAULT);
    const rawFade = await store.get(KEY_FADE_HEIGHT, TOP_BAR_BLUR_FADE_DEFAULT);
    const rawTrigger = await store.get(KEY_TRIGGER, DEFAULT_TOP_BAR_BLUR_TRIGGER as number);
    const rawSensitivity = await store.get(KEY_SENSITIVITY, DEFAULT_TOP_BAR_BLUR_SENSITIVITY as number);
    return {
      style: typeof rawStyle === 'number' ? rawStyle : undefined,
      radius: typeof rawRadius === 'number' ? rawRadius : undefined,
      fadeHeight: typeof rawFade === 'number' ? rawFade : undefined,
      trigger: typeof rawTrigger === 'number' ? rawTrigger : undefined,
      sensitivity: typeof rawSensitivity === 'number' ? rawSensitivity : undefined
    };
  }

  async write(config: TopBarBlurConfig, context?: common.UIAbilityContext): Promise<void> {
    if (context === undefined) { throw new Error('Top bar blur preferences need an ability context'); }
    const store: preferences.Preferences = await preferences.getPreferences(context, STORE);
    await store.put(KEY_STYLE, config.style as number);
    await store.put(KEY_RADIUS, config.radius);
    await store.put(KEY_FADE_HEIGHT, config.fadeHeight);
    await store.put(KEY_TRIGGER, config.trigger as number);
    await store.put(KEY_SENSITIVITY, config.sensitivity as number);
    await store.flush();
  }
}

@ObservedV2
export class TopBarBlurStore {
  @Trace style: TopBarBlurStyle = DEFAULT_TOP_BAR_BLUR_STYLE;
  @Trace radius: number = TOP_BAR_BLUR_RADIUS_DEFAULT;
  @Trace fadeHeight: number = TOP_BAR_BLUR_FADE_DEFAULT;
  @Trace trigger: TopBarBlurTrigger = DEFAULT_TOP_BAR_BLUR_TRIGGER;
  @Trace sensitivity: TopBarBlurSensitivity = DEFAULT_TOP_BAR_BLUR_SENSITIVITY;
  @Trace revision: number = 0;
  @Trace loadError: string = '';
  @Trace saveError: string = '';

  private gate: PreferenceGate = new PreferenceGate();
  private persistence: TopBarBlurPersistence;

  constructor(persistence: TopBarBlurPersistence = new PreferencesTopBarBlurPersistence()) {
    this.persistence = persistence;
  }

  snapshot(): TopBarBlurConfig {
    return {
      style: this.style,
      radius: this.radius,
      fadeHeight: this.fadeHeight,
      trigger: this.trigger,
      sensitivity: this.sensitivity
    };
  }

  async load(context?: common.UIAbilityContext): Promise<void> {
    await this.gate.loadOnce(async (rev: number): Promise<void> => {
      try {
        const raw: TopBarBlurRawValues = await this.persistence.read(context);
        if (rev !== this.gate.revision()) { return; }
        const valid: boolean =
          raw.style !== undefined && isValidTopBarBlurStyle(raw.style) &&
          raw.radius !== undefined && isValidTopBarBlurRadius(raw.radius) &&
          raw.fadeHeight !== undefined && isValidTopBarBlurFadeHeight(raw.fadeHeight) &&
          raw.trigger !== undefined && isValidTopBarBlurTrigger(raw.trigger) &&
          raw.sensitivity !== undefined && isValidTopBarBlurSensitivity(raw.sensitivity);
        this.style = normalizeTopBarBlurStyle(raw.style === undefined ? -1 : raw.style);
        this.radius = normalizeTopBarBlurRadius(raw.radius === undefined ? Number.NaN : raw.radius);
        this.fadeHeight = normalizeTopBarBlurFadeHeight(raw.fadeHeight === undefined ? Number.NaN : raw.fadeHeight);
        this.trigger = normalizeTopBarBlurTrigger(raw.trigger === undefined ? -1 : raw.trigger);
        this.sensitivity = normalizeTopBarBlurSensitivity(raw.sensitivity === undefined ? -1 : raw.sensitivity);
        this.revision++;
        this.loadError = valid ? '' : '顶栏模糊设置存在未识别值，已按默认值回退';
        if (valid) { this.gate.markLoaded(); }
      } catch (_) {
        if (rev === this.gate.revision()) {
          this.loadError = '顶栏模糊设置读取失败，暂时保留当前效果';
        }
        hilog.warn(0x0, 'TiebaTopBarBlur', 'top bar blur preference load failed');
      }
    });
  }

  async setStyle(style: TopBarBlurStyle, context?: common.UIAbilityContext): Promise<void> {
    this.style = normalizeTopBarBlurStyle(style as number);
    this.revision++;
    await this.retrySave(context);
  }

  async setRadius(radius: number, context?: common.UIAbilityContext, commit: boolean = true): Promise<void> {
    this.radius = normalizeTopBarBlurRadius(radius);
    this.revision++;
    if (!commit) {
      // 拖动滑块时仅实时更新内存预览，不触发磁盘写入；仍需递进 revision 避免迟到的 load 覆盖。
      this.gate.bump();
      this.gate.markLoaded();
      this.loadError = '';
      return;
    }
    await this.retrySave(context);
  }

  async setFadeHeight(fadeHeight: number, context?: common.UIAbilityContext, commit: boolean = true): Promise<void> {
    this.fadeHeight = normalizeTopBarBlurFadeHeight(fadeHeight);
    this.revision++;
    if (!commit) {
      this.gate.bump();
      this.gate.markLoaded();
      this.loadError = '';
      return;
    }
    await this.retrySave(context);
  }

  async setTrigger(trigger: TopBarBlurTrigger, context?: common.UIAbilityContext): Promise<void> {
    this.trigger = normalizeTopBarBlurTrigger(trigger as number);
    this.revision++;
    await this.retrySave(context);
  }

  async setSensitivity(sensitivity: TopBarBlurSensitivity, context?: common.UIAbilityContext): Promise<void> {
    this.sensitivity = normalizeTopBarBlurSensitivity(sensitivity as number);
    this.revision++;
    await this.retrySave(context);
  }

  async resetDefaults(context?: common.UIAbilityContext): Promise<void> {
    const defaults: TopBarBlurConfig = defaultTopBarBlurConfig();
    this.style = defaults.style;
    this.radius = defaults.radius;
    this.fadeHeight = defaults.fadeHeight;
    this.trigger = defaults.trigger;
    this.sensitivity = defaults.sensitivity;
    this.revision++;
    await this.retrySave(context);
  }

  /** 体验灵敏度档位下顶栏淡雾/模糊达到饱和的滚距阈值（vp）。 */
  blurSaturateOffsetVp(): number {
    return topBarBlurTriggerOffsetVp(DEFAULT_TOP_BAR_BLUR_SENSITIVITY) + 2;
  }

  /** 按体验饱和阈值夹紧并分档量化；减少起手前几帧频繁失效整屏滤镜缓存，长滚期间零写回。 */
  quantizeScrollY(rawY: number): number | undefined {
    if (normalizeTopBarBlurStyle(this.style as number) === TopBarBlurStyle.OFF) {
      return undefined;
    }
    if (!Number.isFinite(rawY)) { return undefined; }
    const saturate: number = this.blurSaturateOffsetVp();
    if (rawY <= 0) { return 0; }
    if (rawY >= saturate) { return saturate; }
    const step: number = Math.max(4, Math.ceil(saturate / 3));
    return Math.min(saturate, Math.ceil(rawY / step) * step);
  }

  async retrySave(context?: common.UIAbilityContext): Promise<void> {
    const snap: TopBarBlurConfig = this.snapshot();
    const rev: number = this.gate.bump();
    this.gate.markLoaded();
    this.loadError = '';
    try {
      await this.gate.enqueue(async (): Promise<void> => {
        await this.persistence.write(snap, context);
      });
      if (rev === this.gate.revision()) { this.saveError = ''; }
    } catch (_) {
      if (rev === this.gate.revision()) {
        this.saveError = '顶栏模糊设置本次已生效，保存失败，重启后可能恢复旧值';
      }
      hilog.warn(0x0, 'TiebaTopBarBlur', 'top bar blur preference save failed');
    }
  }
}

export const topBarBlurStore: TopBarBlurStore = new TopBarBlurStore();
