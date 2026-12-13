/** 首页「关注」频道页签显隐偏好，默认显示。 */
import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { PreferenceGate } from './PreferenceGate';

const STORE: string = 'tieba_home_follow_tab_prefs';
const KEY_VISIBLE: string = 'visible';

@ObservedV2
export class HomeFollowTabStore {
  @Trace visible: boolean = true;
  @Trace saveError: string = '';

  private gate: PreferenceGate = new PreferenceGate();

  async load(context: common.UIAbilityContext): Promise<void> {
    await this.gate.loadOnce(async (revision: number): Promise<void> => {
      try {
        await this.gate.enqueue(async (): Promise<void> => {
          const store: preferences.Preferences = await preferences.getPreferences(context, STORE);
          if (await store.has(KEY_VISIBLE)) {
            const raw: boolean = (await store.get(KEY_VISIBLE, true)) === true;
            if (revision !== this.gate.revision()) { return; }
            this.visible = raw;
            return;
          }
          if (revision !== this.gate.revision()) { return; }
          this.visible = true;
        });
      } catch (e) {
        hilog.warn(0x0, 'TiebaFollowTab', 'home follow tab pref load failed: %{public}s', String(e));
      } finally {
        this.gate.markLoaded();
      }
    });
  }

  async setVisible(visible: boolean, context: common.UIAbilityContext): Promise<void> {
    if (visible === this.visible) {
      if (this.saveError.length > 0) { await this.retrySave(context); }
      return;
    }
    this.visible = visible;
    await this.retrySave(context);
  }

  async retrySave(context: common.UIAbilityContext): Promise<void> {
    const visible: boolean = this.visible;
    const revision: number = this.gate.bump();
    try {
      await this.gate.enqueue(async (): Promise<void> => {
        const store: preferences.Preferences = await preferences.getPreferences(context, STORE);
        await store.put(KEY_VISIBLE, visible);
        await store.flush();
      });
      if (revision === this.gate.revision()) { this.saveError = ''; }
    } catch (e) {
      if (revision === this.gate.revision()) {
        this.saveError = '首页关注页签设置本次已生效，保存失败，重启后可能恢复旧值';
      }
      hilog.warn(0x0, 'TiebaFollowTab', 'home follow tab pref save failed: %{public}s', String(e));
    }
  }
}

export const homeFollowTabStore: HomeFollowTabStore = new HomeFollowTabStore();
