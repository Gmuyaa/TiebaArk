import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { PreferenceGate } from './PreferenceGate';

const STORE: string = 'tieba_follow_layout_prefs';
const LAYOUT_KEY: string = 'layout';
const SHOW_RECENT_KEY: string = 'show_recent_forums';

export const FOLLOW_LAYOUT_LIST: number = 0;
export const FOLLOW_LAYOUT_CAPSULE: number = 1;

/** 进吧页布局偏好：关注区列表/胶囊（0/1）与「我的足迹」显隐（默认显示）。 */
@ObservedV2
export class FollowLayoutStore {
  @Trace layout: number = FOLLOW_LAYOUT_LIST;
  @Trace showRecentForums: boolean = true;
  @Trace saveError: string = '';
  private gate: PreferenceGate = new PreferenceGate();

  get isCapsule(): boolean {
    return this.layout === FOLLOW_LAYOUT_CAPSULE;
  }

  async load(context: common.UIAbilityContext): Promise<void> {
    await this.gate.loadOnce(async (revision: number): Promise<void> => {
      try {
        const store: preferences.Preferences = await preferences.getPreferences(context, STORE);
        const value = await store.get(LAYOUT_KEY, FOLLOW_LAYOUT_LIST);
        const showRecent = await store.get(SHOW_RECENT_KEY, true);
        if (revision === this.gate.revision()) {
          this.layout = value === FOLLOW_LAYOUT_CAPSULE ? FOLLOW_LAYOUT_CAPSULE : FOLLOW_LAYOUT_LIST;
          this.showRecentForums = showRecent !== false;
        }
      } catch (_) {
        // 本次会话保留当前偏好。
      } finally {
        this.gate.markLoaded();
      }
    });
  }

  async setLayout(layout: number, context: common.UIAbilityContext): Promise<void> {
    const value: number = layout === FOLLOW_LAYOUT_CAPSULE ? FOLLOW_LAYOUT_CAPSULE : FOLLOW_LAYOUT_LIST;
    this.gate.bump();
    this.layout = value;
    try {
      await this.gate.enqueue(async (): Promise<void> => {
        const store: preferences.Preferences = await preferences.getPreferences(context, STORE);
        await store.put(LAYOUT_KEY, value);
        await store.flush();
      });
    } catch (_) {
      // 写盘失败时保留本次会话内存态，不阻断页面切换。
    }
  }

  async setShowRecentForums(visible: boolean, context: common.UIAbilityContext): Promise<void> {
    this.showRecentForums = visible;
    await this.retrySave(context);
  }

  async retrySave(context: common.UIAbilityContext): Promise<void> {
    const visible: boolean = this.showRecentForums;
    const revision: number = this.gate.bump();
    try {
      await this.gate.enqueue(async (): Promise<void> => {
        const store: preferences.Preferences = await preferences.getPreferences(context, STORE);
        await store.put(SHOW_RECENT_KEY, visible);
        await store.flush();
      });
      if (revision === this.gate.revision()) { this.saveError = ''; }
    } catch (e) {
      if (revision === this.gate.revision()) {
        this.saveError = '我的足迹显示偏好本次已生效，保存失败，重启后可能恢复旧值';
      }
      hilog.warn(0x0, 'TiebaFollowPrefs', 'recent forums visibility save failed: %{public}s', String(e));
    }
  }

  async toggle(context: common.UIAbilityContext): Promise<void> {
    const next: number = this.isCapsule ? FOLLOW_LAYOUT_LIST : FOLLOW_LAYOUT_CAPSULE;
    await this.setLayout(next, context);
  }
}

export const followLayoutStore: FollowLayoutStore = new FollowLayoutStore();
