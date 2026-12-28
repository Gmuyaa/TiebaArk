/** 字体大小偏好的持久化与应用。逻辑换算由 FontSizeScale 提供；应用后广播设置变化。 */

import { preferences } from '@kit.ArkData';
import { common, systemConfiguration } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  DEFAULT_FONT_SIZE_PREF, FONT_SIZE_BASE, FontSizePref,
  fontSizeLabel, fontSizeScaleOf, legacyFontSize, normalizeCustomFontSize, normalizeFontSizePref,
  snapFontSizeToStep
} from './FontSizeScale';
import { PreferenceGate } from './PreferenceGate';

const DOMAIN: number = 0x0000;
const TAG: string = 'TiebaFontSize';

const STORE: string = 'tieba_font_size_prefs';
const KEY_PREF: string = 'pref';
const KEY_CUSTOM_SIZE: string = 'customSize';

/** 全局单例。读取失败保留默认；写入失败保持本次效果，并向设置页提供错误与重试。 */
@ObservedV2
export class FontSizeScaleStore {
  /** 用户偏好：跟随系统或自定义。 */
  @Trace pref: FontSizePref = DEFAULT_FONT_SIZE_PREF;
  @Trace customSize: number = FONT_SIZE_BASE;
  /** 拖动滑块过程中的临时预览字号（> 0 生效，0 表示使用已提交的 pref/customSize）。 */
  @Trace previewSize: number = 0;
  @Trace saveError: string = '';

  /**
   * 系统当前字体缩放比（`onFontSizeScaleUpdated` 持续刷新），跟随系统档用它。
   * `@Trace` 暂无 UI 读，保留可观测性。
   */
  @Trace systemScale: number = 1.0;

  private gate: PreferenceGate = new PreferenceGate();
  private loaded: boolean = false;
  private lastAppliedScale: number = 0;

  /**
   * 启动时同步读偏好并立即应用（首帧前）。
   * ⚠️ ohosTest 进程里 `preferences.getPreferences(getAppContext())` 会抛 "context is invalid"，
   * 调用方要传真实 UIAbilityContext（`EntryAbility.onCreate`）。
   * ⚠️ 任何一步失败都保持默认（跟随系统）。
   */
  load(context: common.UIAbilityContext): void {
    if (this.loaded) {
      return;
    }
    this.loaded = true;
    try {
      const options: preferences.Options = { name: STORE };
      const store: preferences.Preferences = preferences.getPreferencesSync(context, options);
      const raw: number = store.getSync(KEY_PREF, DEFAULT_FONT_SIZE_PREF as number) as number;
      this.pref = normalizeFontSizePref(raw);
      this.customSize = raw === FontSizePref.SYSTEM || raw === FontSizePref.CUSTOM
        ? normalizeCustomFontSize(store.getSync(KEY_CUSTOM_SIZE, FONT_SIZE_BASE) as number)
        : normalizeCustomFontSize(legacyFontSize(raw));
    } catch (e) {
      this.pref = DEFAULT_FONT_SIZE_PREF;
      hilog.warn(DOMAIN, TAG, 'font size pref load failed, fallback to follow-system: %{public}s',
        String(e));
    }
    this.readSystemScale(context);
    this.watchSystem(context);
    this.apply(context);
    hilog.info(DOMAIN, TAG, 'font size loaded: %{public}s', this.describe());
  }

  /**
   * 设置页唯一入口：改状态 → 应用 → 落盘。先改状态再落盘（同 `ThemeModeStore.setMode`），
   * 界面立刻响应，落盘失败不回滚。
   */
  setPref(pref: FontSizePref, context: common.UIAbilityContext): void {
    const next: FontSizePref = normalizeFontSizePref(pref as number);
    if (next === this.pref) {
      if (this.saveError.length > 0) { this.retrySave(context); }
      return;
    }
    this.pref = next;
    this.apply(context);
    hilog.info(DOMAIN, TAG, 'font size -> %{public}s', this.describe());
    void this.save(context);
  }

  /** 拖动时实时预览，松手后才写存储；旧档位迁移也统一落在新键上。 */
  setCustomSize(size: number, context: common.UIAbilityContext, persist: boolean = true): void {
    const next: number = normalizeCustomFontSize(size);
    if (next !== this.customSize || this.pref !== FontSizePref.CUSTOM) {
      this.customSize = next;
      this.pref = FontSizePref.CUSTOM;
      this.apply(context);
    }
    if (persist) {
      void this.save(context);
    }
  }

  /** 外观页滑块当前的逻辑字号（16 表示跟随系统 100% 档）。 */
  currentSliderSize(): number {
    if (this.previewSize > 0) {
      return normalizeCustomFontSize(this.previewSize);
    }
    return this.pref === FontSizePref.SYSTEM ? FONT_SIZE_BASE : normalizeCustomFontSize(this.customSize);
  }

  /** 外观预览卡读取的有效缩放比：拖动期平滑跟随 previewSize（16=系统字号），松手后回落已提交配置。 */
  effectivePreviewScale(): number {
    if (this.previewSize > 0) {
      const normalized: number = normalizeCustomFontSize(this.previewSize);
      return normalized === FONT_SIZE_BASE ? this.systemScale : normalized / FONT_SIZE_BASE;
    }
    return fontSizeScaleOf(this.pref, this.systemScale, this.customSize);
  }

  /**
   * 滑块分档入口：所有输入自动对齐 5%（0.8fp）离散刻度；
   * 拖动跨档时立即应用该档全局缩放，松手时若已在目标档位仅执行落盘，零二次跳变。
   */
  setSliderSize(size: number, context: common.UIAbilityContext, commit: boolean): number {
    const next: number = snapFontSizeToStep(size);
    if (!commit) {
      this.previewSize = next;
      const previewScale: number = next === FONT_SIZE_BASE ? this.systemScale : next / FONT_SIZE_BASE;
      this.applyScale(previewScale, context);
      return next;
    }
    this.previewSize = 0;
    if (next === FONT_SIZE_BASE) {
      this.customSize = FONT_SIZE_BASE;
      this.setPref(FontSizePref.SYSTEM, context);
      this.apply(context);
      return FONT_SIZE_BASE;
    }
    this.setCustomSize(next, context, true);
    this.apply(context);
    return next;
  }

  /** 按百分比步进调整字号（如 ±5%），自动贴齐 5% 网格与 100% 基准并立即提交。 */
  stepSliderSize(deltaPercent: number, context: common.UIAbilityContext): number {
    if (!Number.isFinite(deltaPercent) || deltaPercent === 0) {
      return this.currentSliderSize();
    }
    const currentSize: number = this.currentSliderSize();
    const currentPercent: number = (currentSize / FONT_SIZE_BASE) * 100;
    const step: number = Math.abs(deltaPercent);
    const nextPercent: number = deltaPercent > 0
      ? Math.floor(currentPercent / step + 1e-6) * step + step
      : Math.ceil(currentPercent / step - 1e-6) * step - step;
    const nextSize: number = normalizeCustomFontSize((nextPercent / 100) * FONT_SIZE_BASE);
    return this.setSliderSize(nextSize, context, true);
  }

  private async save(context: common.UIAbilityContext): Promise<void> {
    const revision: number = this.gate.bump();
    const pref: FontSizePref = this.pref;
    const customSize: number = this.customSize;
    try {
      await this.gate.enqueue(async (): Promise<void> => {
        const store: preferences.Preferences = await preferences.getPreferences(context, STORE);
        await store.put(KEY_PREF, pref as number);
        await store.put(KEY_CUSTOM_SIZE, customSize);
        await store.flush();
      });
      if (revision === this.gate.revision()) { this.saveError = ''; }
    } catch (e) {
      if (revision === this.gate.revision()) {
        this.saveError = '字体大小本次已生效，保存失败，重启后可能恢复旧值';
      }
      hilog.warn(DOMAIN, TAG, 'font size save failed: %{public}s', String(e));
    }
  }

  /** 保留实时预览，只重试当前字号与模式的保存。 */
  retrySave(context: common.UIAbilityContext): void {
    void this.save(context);
  }

  /**
   * 读系统此刻的字体缩放比，作为"跟随系统"的初始锚点。
   *
   * 应用声明 `fontSizeScale: followSystem` 后，首帧前、尚未调用
   * `setFontSizeScale` 时，`context.config.fontSizeScale` 才能作为系统值的
   * 初始锚点。进程内应用过固定档后，它可能是应用覆盖值，因此只在
   * `load` 里读取一次，之后靠系统监听刷新。
   */
  private readSystemScale(context: common.UIAbilityContext): void {
    try {
      const scale: number | undefined = context.config.fontSizeScale;
      if (scale !== undefined && Number.isFinite(scale) && scale > 0) {
        this.systemScale = scale;
      }
    } catch (e) {
      hilog.warn(DOMAIN, TAG, 'read system font scale failed, keep 1.0: %{public}s', String(e));
    }
  }

  /**
   * 订阅系统字体变化（API 24+）：回调给的是**系统**的缩放比。
   *
   * - 自定义模式：只刷新 `systemScale` 缓存（应用观感不变）；
   * - 跟随系统档位：缓存刷新后立即重新应用，实现"实时跟随"。
   *
   * SDK 将回调参数定义为系统字号，去重应比较上一次系统值。若与应用上次
   * 设置值比较，系统刚好切到该值时会漏更新缓存，之后切回跟随系统会用旧值。
   */
  private watchSystem(context: common.UIAbilityContext): void {
    try {
      const callback: systemConfiguration.UpdatedCallback = {
        onFontSizeScaleUpdated: (scale: number): void => {
          if (!Number.isFinite(scale) || scale <= 0 || scale === this.systemScale) {
            return;
          }
          this.systemScale = scale;
          hilog.info(DOMAIN, TAG, 'system font scale -> %{public}s', String(scale));
          if (this.pref === FontSizePref.SYSTEM) {
            this.apply(context);
          }
        }
      };
      context.getApplicationContext().onSystemConfigurationUpdated(callback);
    } catch (e) {
      hilog.warn(DOMAIN, TAG, 'watch system font scale failed: %{public}s', String(e));
    }
  }

  /**
   * 跟随系统档 = 钉在 `systemScale`（实时值）；自定义 = 基准字号 / 16。
   */
  private apply(context: common.UIAbilityContext): void {
    const scale: number = fontSizeScaleOf(this.pref, this.systemScale, this.customSize);
    this.applyScale(scale, context);
  }

  private applyScale(scale: number, context: common.UIAbilityContext): void {
    if (Math.abs(scale - this.lastAppliedScale) < 1e-4) {
      return;
    }
    try {
      context.getApplicationContext().setFontSizeScale(scale);
      this.lastAppliedScale = scale;
    } catch (e) {
      hilog.warn(DOMAIN, TAG, 'setFontSizeScale failed: %{public}s', String(e));
    }
  }

  describe(): string {
    return `${this.pref}(${fontSizeLabel(this.pref)}), customSize=${this.customSize}, systemScale=${String(this.systemScale)}`;
  }
}

export const fontScaleStore: FontSizeScaleStore = new FontSizeScaleStore();
