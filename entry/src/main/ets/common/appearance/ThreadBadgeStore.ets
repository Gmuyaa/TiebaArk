/** 帖子页作者行徽章（个人等级、吧等级、吧务图标）的独立显隐偏好，默认全部显示。 */
import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { PreferenceGate } from './PreferenceGate';

const STORE: string = 'tieba_thread_badge_prefs';
const PERSONAL_LEVEL_KEY: string = 'show_personal_level';
const FORUM_LEVEL_KEY: string = 'show_forum_level';
const BAWU_BADGE_KEY: string = 'show_bawu_badge';

export enum ThreadBadgePart {
  PERSONAL_LEVEL = 0,
  FORUM_LEVEL = 1,
  BAWU = 2
}

@ObservedV2
export class ThreadBadgeStore {
  @Trace showPersonalLevel: boolean = true;
  @Trace showForumLevel: boolean = true;
  @Trace showBawuBadge: boolean = true;
  @Trace saveError: string = '';
  private gate: PreferenceGate = new PreferenceGate();
  /** 逐键代次：三项独立记错，保存另一项不能掩盖尚未保存的选择。 */
  private revisions: Map<string, number> = new Map<string, number>();
  private failedKeys: Set<string> = new Set<string>();

  async load(context: common.UIAbilityContext): Promise<void> {
    await this.gate.loadOnce(async (): Promise<void> => {
      const personalRevision: number = this.revisions.get(PERSONAL_LEVEL_KEY) ?? 0;
      const forumRevision: number = this.revisions.get(FORUM_LEVEL_KEY) ?? 0;
      const bawuRevision: number = this.revisions.get(BAWU_BADGE_KEY) ?? 0;
      try {
        const store: preferences.Preferences = await preferences.getPreferences(context, STORE);
        const personal: boolean = (await store.get(PERSONAL_LEVEL_KEY, true)) !== false;
        const forum: boolean = (await store.get(FORUM_LEVEL_KEY, true)) !== false;
        const bawu: boolean = (await store.get(BAWU_BADGE_KEY, true)) !== false;
        if (personalRevision === (this.revisions.get(PERSONAL_LEVEL_KEY) ?? 0)) { this.showPersonalLevel = personal; }
        if (forumRevision === (this.revisions.get(FORUM_LEVEL_KEY) ?? 0)) { this.showForumLevel = forum; }
        if (bawuRevision === (this.revisions.get(BAWU_BADGE_KEY) ?? 0)) { this.showBawuBadge = bawu; }
      } catch (e) {
        hilog.warn(0x0, 'TiebaThreadBadge', 'thread badge preferences load failed: %{public}s', String(e));
      } finally {
        this.gate.markLoaded();
      }
    });
  }

  async set(part: ThreadBadgePart, visible: boolean, context: common.UIAbilityContext): Promise<void> {
    let key: string;
    switch (part) {
      case ThreadBadgePart.PERSONAL_LEVEL:
        this.showPersonalLevel = visible;
        key = PERSONAL_LEVEL_KEY;
        break;
      case ThreadBadgePart.FORUM_LEVEL:
        this.showForumLevel = visible;
        key = FORUM_LEVEL_KEY;
        break;
      case ThreadBadgePart.BAWU:
        this.showBawuBadge = visible;
        key = BAWU_BADGE_KEY;
        break;
      default:
        return;
    }
    await this.saveValue(key, visible, context);
  }

  async setShowPersonalLevel(visible: boolean, context: common.UIAbilityContext): Promise<void> {
    await this.set(ThreadBadgePart.PERSONAL_LEVEL, visible, context);
  }

  async setShowForumLevel(visible: boolean, context: common.UIAbilityContext): Promise<void> {
    await this.set(ThreadBadgePart.FORUM_LEVEL, visible, context);
  }

  async setShowBawuBadge(visible: boolean, context: common.UIAbilityContext): Promise<void> {
    await this.set(ThreadBadgePart.BAWU, visible, context);
  }

  async resetDefaults(context: common.UIAbilityContext): Promise<void> {
    await Promise.all([
      this.set(ThreadBadgePart.PERSONAL_LEVEL, true, context),
      this.set(ThreadBadgePart.FORUM_LEVEL, true, context),
      this.set(ThreadBadgePart.BAWU, true, context)
    ]);
  }

  private async saveValue(key: string, visible: boolean, context: common.UIAbilityContext): Promise<void> {
    const revision: number = (this.revisions.get(key) ?? 0) + 1;
    this.revisions.set(key, revision);
    try {
      await this.gate.enqueue(async (): Promise<void> => {
        const store: preferences.Preferences = await preferences.getPreferences(context, STORE);
        await store.put(key, visible);
        await store.flush();
      });
      if (revision === this.revisions.get(key)) { this.failedKeys.delete(key); }
    } catch (e) {
      if (revision === this.revisions.get(key)) { this.failedKeys.add(key); }
      hilog.warn(0x0, 'TiebaThreadBadge', 'thread badge preference save failed: %{public}s', String(e));
    }
    this.saveError = this.failedKeys.size > 0
      ? '帖子页徽章设置本次已生效，保存失败，重启后可能恢复旧值' : '';
  }

  async retrySave(context: common.UIAbilityContext): Promise<void> {
    const retryPersonal: boolean = this.failedKeys.has(PERSONAL_LEVEL_KEY);
    const retryForum: boolean = this.failedKeys.has(FORUM_LEVEL_KEY);
    const retryBawu: boolean = this.failedKeys.has(BAWU_BADGE_KEY);
    const operations: Promise<void>[] = [];
    if (retryPersonal) { operations.push(this.saveValue(PERSONAL_LEVEL_KEY, this.showPersonalLevel, context)); }
    if (retryForum) { operations.push(this.saveValue(FORUM_LEVEL_KEY, this.showForumLevel, context)); }
    if (retryBawu) { operations.push(this.saveValue(BAWU_BADGE_KEY, this.showBawuBadge, context)); }
    await Promise.all(operations);
  }
}

export const threadBadgeStore: ThreadBadgeStore = new ThreadBadgeStore();
