/** 信息流卡片样式的持久化与变更广播。 */

import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  DEFAULT_FEED_CARD_STYLE, FeedCardStyle, normalizeFeedCardStyle
} from './FeedCardStyle';
import { PreferenceGate } from './PreferenceGate';

const DOMAIN: number = 0x0000;
const TAG: string = 'TiebaFeedCardPrefs';
const STORE: string = 'tieba_feed_card_style_prefs';
const KEY_STYLE: string = 'style';

@ObservedV2
export class FeedCardStyleStore {
  @Trace style: FeedCardStyle = DEFAULT_FEED_CARD_STYLE;
  @Trace saveError: string = '';
  private gate: PreferenceGate = new PreferenceGate();

  get isFullBleed(): boolean {
    return this.style === FeedCardStyle.FULL_BLEED_LIST;
  }

  async load(context: common.UIAbilityContext): Promise<void> {
    await this.gate.loadOnce(async (revision: number): Promise<void> => {
      try {
        const store: preferences.Preferences = await preferences.getPreferences(context, STORE);
        const raw = await store.get(KEY_STYLE, DEFAULT_FEED_CARD_STYLE as number);
        if (revision === this.gate.revision()) {
          this.style = normalizeFeedCardStyle(Number(raw));
        }
      } catch (e) {
        hilog.warn(DOMAIN, TAG, 'feed card style load failed: %{public}s', String(e));
      } finally {
        this.gate.markLoaded();
      }
    });
  }

  async setStyle(next: FeedCardStyle, context: common.UIAbilityContext): Promise<void> {
    const validated: FeedCardStyle = normalizeFeedCardStyle(next as number);
    this.gate.bump();
    this.style = validated;
    try {
      await this.gate.enqueue(async (): Promise<void> => {
        const store: preferences.Preferences = await preferences.getPreferences(context, STORE);
        await store.put(KEY_STYLE, validated as number);
        await store.flush();
      });
    } catch (e) {
      hilog.warn(DOMAIN, TAG, 'feed card style save failed: %{public}s', String(e));
    }
  }
}

export const feedCardStyleStore: FeedCardStyleStore = new FeedCardStyleStore();
