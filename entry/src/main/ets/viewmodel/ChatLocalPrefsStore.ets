/**
 * 会话列表的本地偏好：置顶、「删除会话」与已读水位。贴吧没有私信会话的删除/置顶接口，这几项只存在
 * 本机：置顶只影响列表排序；删除会从列表移除，且**重建会话时不再自动回来**（按 key 记住）。
 * 全部按**账号**分键（落盘后缀 `:<账号>`）：这些标记描述的是"某个账号的会话"，共用一份会让
 * 换号后旧账号删掉的会话在新账号里也消失、旧账号的已读水位把新账号的消息标成已读。
 * 用 `Preferences` 落盘（同 `common/appearance/*Store.ets` 的口径），失败只影响下次启动。
 */

import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';

const STORE: string = 'tieba_chat_local_prefs';
const PINNED_KEY: string = 'pinned_groups';
const REMOVED_KEY: string = 'removed_groups';
const MUTED_KEY: string = 'muted_groups';
const READ_WATERMARKS_KEY: string = 'read_watermarks';

@ObservedV2
export class ChatLocalPrefsStore {
  @Trace pinned: string[] = [];
  @Trace removed: string[] = [];
  @Trace muted: string[] = [];
  private readWatermarks: Map<string, bigint> = new Map<string, bigint>();
  /** 当前内存内容所属账号；换号则整体重读，旧账号的标记不进新账号。 */
  private account: string = '';
  private loaded: boolean = false;

  /** 账号分键：同一份 Preferences 里一个账号一套键，互不可见。 */
  private scoped(base: string): string {
    return this.account.length > 0 ? `${base}:${this.account}` : base;
  }

  async load(context: common.UIAbilityContext, account: string): Promise<void> {
    if (this.loaded && this.account === account) { return; }
    this.account = account;
    this.pinned = [];
    this.removed = [];
    this.muted = [];
    this.readWatermarks = new Map<string, bigint>();
    this.loaded = false;
    if (account.length === 0) { return; }
    try {
      const store: preferences.Preferences = await preferences.getPreferences(context, STORE);
      const pinned: string = String(await store.get(this.scoped(PINNED_KEY), ''));
      const removed: string = String(await store.get(this.scoped(REMOVED_KEY), ''));
      const muted: string = String(await store.get(this.scoped(MUTED_KEY), ''));
      const watermarks: string = String(await store.get(this.scoped(READ_WATERMARKS_KEY), ''));
      this.pinned = ChatLocalPrefsStore.split(pinned);
      this.removed = ChatLocalPrefsStore.split(removed);
      this.muted = ChatLocalPrefsStore.split(muted);
      this.readWatermarks = ChatLocalPrefsStore.parseWatermarks(watermarks);
      this.loaded = true;
    } catch (_) {
      // 读取失败按空处理，本次会话仍可置顶/删除（只是重启后可能恢复）
    }
  }

  private static split(raw: string): string[] {
    if (raw.length === 0) { return []; }
    return raw.split('\n').filter((one: string): boolean => one.length > 0);
  }

  private static parseWatermarks(raw: string): Map<string, bigint> {
    const out: Map<string, bigint> = new Map<string, bigint>();
    if (raw.length === 0) { return out; }
    const lines: string[] = raw.split('\n');
    for (let i = 0; i < lines.length; i++) {
      const line: string = lines[i];
      const sep: number = line.lastIndexOf('=');
      if (sep <= 0 || sep >= line.length - 1) { continue; }
      const key: string = line.slice(0, sep);
      try {
        const value: bigint = BigInt(line.slice(sep + 1));
        if (value >= BigInt(0)) { out.set(key, value); }
      } catch (_) { /* 跳过损坏条目 */ }
    }
    return out;
  }

  private serializeWatermarks(): string[] {
    const lines: string[] = [];
    this.readWatermarks.forEach((value: bigint, key: string): void => {
      lines.push(`${key}=${value.toString()}`);
    });
    return lines;
  }

  isPinned(key: string): boolean {
    return this.pinned.indexOf(key) >= 0;
  }

  isRemoved(key: string): boolean {
    return this.removed.indexOf(key) >= 0;
  }

  isMuted(key: string): boolean {
    return this.muted.indexOf(key) >= 0;
  }

  isReadAtOrAfter(key: string, msgId: bigint): boolean {
    const watermark: bigint | undefined = this.readWatermarks.get(key);
    return watermark !== undefined && watermark >= msgId;
  }

  async setReadWatermark(context: common.UIAbilityContext, key: string, msgId: bigint): Promise<void> {
    if (key.length === 0) { return; }
    const normalized: bigint = msgId > BigInt(0) ? msgId : BigInt(0);
    const existing: bigint | undefined = this.readWatermarks.get(key);
    if (existing !== undefined && existing >= normalized) { return; }
    this.readWatermarks.set(key, normalized);
    await this.save(context, READ_WATERMARKS_KEY, this.serializeWatermarks());
  }

  async setPinned(context: common.UIAbilityContext, key: string, value: boolean): Promise<void> {
    const next: string[] = this.pinned.filter((one: string): boolean => one !== key);
    if (value) { next.push(key); }
    this.pinned = next;
    await this.save(context, PINNED_KEY, next);
  }

  async setRemoved(context: common.UIAbilityContext, key: string, value: boolean): Promise<void> {
    const next: string[] = this.removed.filter((one: string): boolean => one !== key);
    if (value) { next.push(key); }
    this.removed = next;
    await this.save(context, REMOVED_KEY, next);
  }

  async setMuted(context: common.UIAbilityContext, key: string, value: boolean): Promise<void> {
    const next: string[] = this.muted.filter((one: string): boolean => one !== key);
    if (value) { next.push(key); }
    this.muted = next;
    await this.save(context, MUTED_KEY, next);
  }

  private async save(context: common.UIAbilityContext, key: string, value: string[]): Promise<void> {
    // 账号未知（未登录或 uid 未取到）时不落盘：写入共用键正是跨账号串用的来源。
    if (this.account.length === 0) { return; }
    try {
      const store: preferences.Preferences = await preferences.getPreferences(context, STORE);
      await store.put(this.scoped(key), value.join('\n'));
      await store.flush();
    } catch (_) {
      // 保存失败只影响下次启动的排序/隐藏结果
    }
  }
}

export const chatLocalPrefs: ChatLocalPrefsStore = new ChatLocalPrefsStore();
