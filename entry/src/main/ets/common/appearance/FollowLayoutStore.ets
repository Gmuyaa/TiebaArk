import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { PreferenceGate } from './PreferenceGate';

const STORE: string = 'tieba_follow_layout_prefs';
const LAYOUT_KEY: string = 'layout';
const COMPACT_KEY: string = 'compact';
const SHOW_RECENT_KEY: string = 'show_recent_forums';
const SORT_FIELD_KEY: string = 'sort_field';
const SORT_ASC_KEY: string = 'sort_asc';

export const FOLLOW_LAYOUT_LIST: number = 0;
export const FOLLOW_LAYOUT_CAPSULE: number = 1;
export const FOLLOW_LAYOUT_CARD: number = 2;

export const FOLLOW_SORT_LEVEL: number = 0;
export const FOLLOW_SORT_NAME: number = 1;

function normalizeFollowLayout(raw: number): number {
  if (raw === FOLLOW_LAYOUT_CAPSULE) { return FOLLOW_LAYOUT_CAPSULE; }
  if (raw === FOLLOW_LAYOUT_CARD) { return FOLLOW_LAYOUT_CARD; }
  return FOLLOW_LAYOUT_LIST;
}

function normalizeFollowSortField(raw: number): number {
  return raw === FOLLOW_SORT_NAME ? FOLLOW_SORT_NAME : FOLLOW_SORT_LEVEL;
}

/** 进吧页布局偏好：关注区列表/胶囊/卡片（0/1/2）、排序方式与「我的足迹」显隐。 */
@ObservedV2
export class FollowLayoutStore {
  @Trace layout: number = FOLLOW_LAYOUT_LIST;
  @Trace compact: boolean = false;
  @Trace showRecentForums: boolean = true;
  @Trace sortField: number = FOLLOW_SORT_LEVEL;
  @Trace sortAscending: boolean = false;
  @Trace saveError: string = '';
  private gate: PreferenceGate = new PreferenceGate();

  get isCapsule(): boolean {
    return this.layout === FOLLOW_LAYOUT_CAPSULE;
  }

  get isCard(): boolean {
    return this.layout === FOLLOW_LAYOUT_CARD;
  }

  async load(context: common.UIAbilityContext): Promise<void> {
    await this.gate.loadOnce(async (revision: number): Promise<void> => {
      try {
        const store: preferences.Preferences = await preferences.getPreferences(context, STORE);
        const value = await store.get(LAYOUT_KEY, FOLLOW_LAYOUT_LIST);
        const compact = await store.get(COMPACT_KEY, false);
        const showRecent = await store.get(SHOW_RECENT_KEY, true);
        const sortField = await store.get(SORT_FIELD_KEY, FOLLOW_SORT_LEVEL);
        const sortAsc = await store.get(SORT_ASC_KEY, false);
        if (revision === this.gate.revision()) {
          this.layout = normalizeFollowLayout(Number(value));
          this.compact = compact === true;
          this.showRecentForums = showRecent !== false;
          this.sortField = normalizeFollowSortField(Number(sortField));
          this.sortAscending = sortAsc === true;
        }
      } catch (_) {
        // 本次会话保留当前偏好。
      } finally {
        this.gate.markLoaded();
      }
    });
  }

  async setSort(field: number, ascending: boolean, context: common.UIAbilityContext): Promise<void> {
    const normalizedField: number = normalizeFollowSortField(field);
    this.gate.bump();
    this.sortField = normalizedField;
    this.sortAscending = ascending;
    try {
      await this.gate.enqueue(async (): Promise<void> => {
        const store: preferences.Preferences = await preferences.getPreferences(context, STORE);
        await store.put(SORT_FIELD_KEY, normalizedField);
        await store.put(SORT_ASC_KEY, ascending);
        await store.flush();
      });
    } catch (_) {
      // 写盘失败时保留本次会话内存态，不阻断排序切换。
    }
  }

  async setCompact(compact: boolean, context: common.UIAbilityContext): Promise<void> {
    this.gate.bump();
    this.compact = compact;
    try {
      await this.gate.enqueue(async (): Promise<void> => {
        const store: preferences.Preferences = await preferences.getPreferences(context, STORE);
        await store.put(COMPACT_KEY, compact);
        await store.flush();
      });
    } catch (_) {
      // 写盘失败时保留本次会话内存态，不阻断密度切换。
    }
  }

  async toggleCompact(context: common.UIAbilityContext): Promise<void> {
    await this.setCompact(!this.compact, context);
  }

  async setLayout(layout: number, context: common.UIAbilityContext): Promise<void> {
    const value: number = normalizeFollowLayout(layout);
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
    const next: number = this.layout === FOLLOW_LAYOUT_LIST
      ? FOLLOW_LAYOUT_CARD
      : (this.layout === FOLLOW_LAYOUT_CARD ? FOLLOW_LAYOUT_CAPSULE : FOLLOW_LAYOUT_LIST);
    await this.setLayout(next, context);
  }
}

export const followLayoutStore: FollowLayoutStore = new FollowLayoutStore();
