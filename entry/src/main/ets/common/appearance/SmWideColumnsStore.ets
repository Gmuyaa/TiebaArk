/** 阔直板（sm-wide，440~599vp）信息流列数偏好的持久化与变更广播。 */

import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { PreferenceGate } from './PreferenceGate';

const DOMAIN: number = 0x0000;
const TAG: string = 'TiebaSmWideColumnsPrefs';
const STORE: string = 'tieba_sm_wide_columns_prefs';
const KEY_COLUMNS: string = 'columns';

export const SM_WIDE_COLUMNS_DUAL: number = 2;
export const SM_WIDE_COLUMNS_SINGLE: number = 1;
export const ALL_SM_WIDE_COLUMNS: number[] = [SM_WIDE_COLUMNS_DUAL, SM_WIDE_COLUMNS_SINGLE];

export function normalizeSmWideColumns(raw: number): number {
  return raw === SM_WIDE_COLUMNS_SINGLE ? SM_WIDE_COLUMNS_SINGLE : SM_WIDE_COLUMNS_DUAL;
}

export function smWideColumnsLabel(columns: number): string {
  return columns === SM_WIDE_COLUMNS_SINGLE ? '单列' : '双列';
}

@ObservedV2
export class SmWideColumnsStore {
  @Trace columns: number = SM_WIDE_COLUMNS_DUAL;
  private gate: PreferenceGate = new PreferenceGate();

  get isDual(): boolean {
    return this.columns === SM_WIDE_COLUMNS_DUAL;
  }

  async load(context: common.UIAbilityContext): Promise<void> {
    await this.gate.loadOnce(async (revision: number): Promise<void> => {
      try {
        const store: preferences.Preferences = await preferences.getPreferences(context, STORE);
        const raw = await store.get(KEY_COLUMNS, SM_WIDE_COLUMNS_DUAL);
        if (revision === this.gate.revision()) {
          this.columns = normalizeSmWideColumns(Number(raw));
        }
      } catch (e) {
        hilog.warn(DOMAIN, TAG, 'sm-wide columns load failed: %{public}s', String(e));
      } finally {
        this.gate.markLoaded();
      }
    });
  }

  async setColumns(next: number, context: common.UIAbilityContext): Promise<void> {
    const validated: number = normalizeSmWideColumns(next);
    this.gate.bump();
    this.columns = validated;
    try {
      await this.gate.enqueue(async (): Promise<void> => {
        const store: preferences.Preferences = await preferences.getPreferences(context, STORE);
        await store.put(KEY_COLUMNS, validated);
        await store.flush();
      });
    } catch (e) {
      hilog.warn(DOMAIN, TAG, 'sm-wide columns save failed: %{public}s', String(e));
    }
  }
}

export const smWideColumnsStore: SmWideColumnsStore = new SmWideColumnsStore();
