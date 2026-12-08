/** 启动方式偏好：直接进入（无开屏图标与等待）或无缝衔接（单次品牌开屏穿透揭幕）。 */

import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const DOMAIN: number = 0x0000;
const TAG: string = 'TiebaSplash';
const STORE_NAME: string = 'tieba_splash_prefs';
const KEY_STYLE: string = 'splash_style';

export enum SplashAnimationStyle {
  /** 直接进入：系统启动窗仅保留无图标主题底色，首帧直达首页。 */
  INSTANT = 0,
  /** 无缝衔接：系统启动窗无图标，首帧播放唯一一次品牌图标穿透揭幕（不拦截提前滑动）。 */
  SEAMLESS_HANDOFF = 1
}

export const ALL_SPLASH_STYLES: SplashAnimationStyle[] = [
  SplashAnimationStyle.INSTANT,
  SplashAnimationStyle.SEAMLESS_HANDOFF
];

export function normalizeSplashStyle(raw: number): SplashAnimationStyle {
  return raw === SplashAnimationStyle.SEAMLESS_HANDOFF
    ? SplashAnimationStyle.SEAMLESS_HANDOFF
    : SplashAnimationStyle.INSTANT;
}

export function splashStyleLabel(style: SplashAnimationStyle): string {
  return style === SplashAnimationStyle.SEAMLESS_HANDOFF ? '无缝衔接' : '直接进入';
}

export function splashStyleDesc(style: SplashAnimationStyle): string {
  return style === SplashAnimationStyle.SEAMLESS_HANDOFF
    ? '冷启动首帧播放单次品牌图标穿透揭幕动画，不拦截提前滑动，减弱动态时自动跳过'
    : '无开屏图标与等待，系统启动窗仅以主题同色底板过渡后首帧直达首页';
}

@ObservedV2
export class SplashAnimationStore {
  @Trace style: SplashAnimationStyle = SplashAnimationStyle.SEAMLESS_HANDOFF;
  @Trace saveError: string = '';
  private loaded: boolean = false;

  /** 冷启动必须同步读取，确保 Index 首帧挂载前拿到真实偏好，避免误播或漏播。 */
  load(context: common.UIAbilityContext): void {
    if (this.loaded) { return; }
    this.loaded = true;
    try {
      const store: preferences.Preferences = preferences.getPreferencesSync(context, { name: STORE_NAME });
      const raw: preferences.ValueType = store.getSync(KEY_STYLE, SplashAnimationStyle.SEAMLESS_HANDOFF as number);
      if (typeof raw === 'number') {
        this.style = normalizeSplashStyle(raw);
      }
    } catch (e) {
      hilog.warn(DOMAIN, TAG, 'splash pref load failed, fallback to default: %{public}s', String(e));
    }
  }

  /** 同步落盘，确保切换后立即上滑结束进程也不会丢失偏好。 */
  setStyle(next: SplashAnimationStyle, context: common.UIAbilityContext): void {
    const normalized: SplashAnimationStyle = normalizeSplashStyle(next as number);
    if (normalized === this.style) {
      if (this.saveError.length > 0) { this.retrySave(context); }
      return;
    }
    this.style = normalized;
    this.retrySave(context);
  }

  retrySave(context: common.UIAbilityContext): void {
    try {
      const store: preferences.Preferences = preferences.getPreferencesSync(context, { name: STORE_NAME });
      store.putSync(KEY_STYLE, this.style as number);
      store.flushSync();
      this.saveError = '';
    } catch (e) {
      this.saveError = '开屏方式本次已生效，保存失败，重启后可能恢复旧值';
      hilog.warn(DOMAIN, TAG, 'splash pref save failed: %{public}s', String(e));
    }
  }
}

export const splashAnimationStore: SplashAnimationStore = new SplashAnimationStore();
