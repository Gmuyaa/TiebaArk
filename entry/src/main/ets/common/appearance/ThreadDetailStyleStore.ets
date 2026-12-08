/** 帖子详情页排版样式的持久化与变更广播。 */

import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  DEFAULT_THREAD_DETAIL_STYLE, ThreadDetailStyle, normalizeThreadDetailStyle
} from './ThreadDetailStyle';
import { PreferenceGate } from './PreferenceGate';

const DOMAIN: number = 0x0000;
const TAG: string = 'TiebaThreadDetailStylePrefs';
const STORE: string = 'tieba_thread_detail_style_prefs';
const KEY_STYLE: string = 'style';

@ObservedV2
export class ThreadDetailStyleStore {
  @Trace style: ThreadDetailStyle = DEFAULT_THREAD_DETAIL_STYLE;
  @Trace saveError: string = '';
  private gate: PreferenceGate = new PreferenceGate();

  get isCard(): boolean {
    return this.style === ThreadDetailStyle.CARD;
  }

  async load(context: common.UIAbilityContext): Promise<void> {
    await this.gate.loadOnce(async (revision: number): Promise<void> => {
      try {
        const store: preferences.Preferences = await preferences.getPreferences(context, STORE);
        const raw = await store.get(KEY_STYLE, DEFAULT_THREAD_DETAIL_STYLE as number);
        if (revision === this.gate.revision()) {
          this.style = normalizeThreadDetailStyle(Number(raw));
        }
      } catch (e) {
        hilog.warn(DOMAIN, TAG, 'thread detail style load failed: %{public}s', String(e));
      } finally {
        this.gate.markLoaded();
      }
    });
  }

  async setStyle(next: ThreadDetailStyle, context: common.UIAbilityContext): Promise<void> {
    const validated: ThreadDetailStyle = normalizeThreadDetailStyle(next as number);
    const rev: number = this.gate.bump();
    this.style = validated;
    try {
      await this.gate.enqueue(async (): Promise<void> => {
        const store: preferences.Preferences = await preferences.getPreferences(context, STORE);
        await store.put(KEY_STYLE, validated as number);
        await store.flush();
      });
      if (rev === this.gate.revision()) { this.saveError = ''; }
    } catch (e) {
      if (rev === this.gate.revision()) {
        this.saveError = '帖子页样式本次已生效，保存失败，重启后可能恢复旧值';
      }
      hilog.warn(DOMAIN, TAG, 'thread detail style save failed: %{public}s', String(e));
    }
  }

  async retrySave(context: common.UIAbilityContext): Promise<void> {
    await this.setStyle(this.style, context);
  }
}

export const threadDetailStyleStore: ThreadDetailStyleStore = new ThreadDetailStyleStore();
