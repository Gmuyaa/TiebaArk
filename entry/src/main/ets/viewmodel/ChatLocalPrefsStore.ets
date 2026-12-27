/**
 * 会话列表的本地偏好：置顶、「删除会话」与已读水位。贴吧没有私信会话的删除/置顶接口，这几项只存在
 * 本机：置顶只影响列表排序；删除会从列表移除，且**重建会话时不再自动回来**（按 key 记住）。
 * 全部按**账号**分键（落盘后缀 `:<账号>`）：这些标记描述的是"某个账号的会话"，共用一份会让
 * 换号后旧账号删掉的会话在新账号里也消失、旧账号的已读水位把新账号的消息标成已读。
 * 用 `Preferences` 落盘（同 `common/appearance/*Store.ets` 的口径），失败只影响下次启动。
 */

import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { parseChatRemovedWatermarks, serializeChatRemovedWatermarks } from '../model/Chat';
import { CHAT_WATERMARK_MAX_ENTRIES } from '../model/CachePolicy';

const STORE: string = 'tieba_chat_local_prefs';
const PINNED_KEY: string = 'pinned_groups';
const REMOVED_KEY: string = 'removed_groups';
const REMOVED_WATERMARKS_KEY: string = 'removed_watermarks';
const MUTED_KEY: string = 'muted_groups';
const READ_WATERMARKS_KEY: string = 'read_watermarks';

@ObservedV2
export class ChatLocalPrefsStore {
  @Trace pinned: string[] = [];
  @Trace removed: string[] = [];
  @Trace muted: string[] = [];
  private removedWatermarks: Map<string, bigint> = new Map<string, bigint>();
  private readWatermarks: Map<string, bigint> = new Map<string, bigint>();
  /** 当前内存内容所属账号；换号则整体重读，旧账号的标记不进新账号。 */
  private account: string = '';
  private loaded: boolean = false;
  private writeQueue: Promise<void> = Promise.resolve();

  private enqueueWrite(task: () => Promise<void>): Promise<void> {
    const pending: Promise<void> = this.writeQueue.then(task, task);
    this.writeQueue = pending.then((): void => {}, (): void => {});
    return pending;
  }

  private static trimWatermarkMap(map: Map<string, bigint>): void {
    while (map.size > CHAT_WATERMARK_MAX_ENTRIES) {
      const oldest: IteratorResult<string> = map.keys().next();
      if (oldest.done) { break; }
      map.delete(oldest.value);
    }
  }

  /** 账号分键：同一份 Preferences 里一个账号一套键，互不可见。 */
  private scoped(base: string): string {
    return this.account.length > 0 ? `${base}:${this.account}` : base;
  }

  isLoadedFor(account: string): boolean {
    return this.loaded && account.length > 0 && this.account === account;
  }

  removedWatermarkMap(): Map<string, bigint> {
    return this.removedWatermarks;
  }

  async load(context: common.UIAbilityContext, account: string): Promise<void> {
    if (this.loaded && this.account === account) { return; }
    const sameAccount: boolean = this.account === account;
    this.account = account;
    if (!sameAccount) {
      this.pinned = [];
      this.removed = [];
      this.muted = [];
      this.removedWatermarks = new Map<string, bigint>();
      this.readWatermarks = new Map<string, bigint>();
    }
    this.loaded = false;
    if (account.length === 0) { return; }
    try {
      const store: preferences.Preferences = await preferences.getPreferences(context, STORE);
      const pinnedRaw: string = String(await store.get(this.scoped(PINNED_KEY), ''));
      const removedRaw: string = String(await store.get(this.scoped(REMOVED_KEY), ''));
      const removedWatermarksRaw: string = String(await store.get(this.scoped(REMOVED_WATERMARKS_KEY), ''));
      const mutedRaw: string = String(await store.get(this.scoped(MUTED_KEY), ''));
      const watermarksRaw: string = String(await store.get(this.scoped(READ_WATERMARKS_KEY), ''));
      if (this.account !== account) { return; }
      const mergedRemoved: Map<string, bigint> = parseChatRemovedWatermarks(removedRaw, removedWatermarksRaw);
      // 保留同账号在加载前已写入内存的删除水位，避免并发删除在 load() 期间被旧盘覆盖
      if (sameAccount) {
        this.removedWatermarks.forEach((value: bigint, key: string): void => {
          const prev: bigint | undefined = mergedRemoved.get(key);
          if (prev === undefined || value > prev) {
            mergedRemoved.set(key, value);
          }
        });
      }
      this.pinned = ChatLocalPrefsStore.split(pinnedRaw);
      this.removedWatermarks = mergedRemoved;
      this.removed = Array.from(mergedRemoved.keys());
      this.muted = ChatLocalPrefsStore.split(mutedRaw);
      this.readWatermarks = ChatLocalPrefsStore.parseWatermarks(watermarksRaw);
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
    return this.removedWatermarks.has(key);
  }

  removedWatermark(key: string): bigint | undefined {
    return this.removedWatermarks.get(key);
  }

  hasZeroRemovedWatermark(keys: string[]): boolean {
    for (let i = 0; i < keys.length; i++) {
      const wm: bigint | undefined = this.removedWatermarks.get(keys[i]);
      if (wm !== undefined && wm <= BigInt(0)) { return true; }
    }
    return false;
  }

  /** 同步写入内存删除水位（在任何 await 之前拦截并发同步/联系人回包）。 */
  markRemovedInMemory(keys: string[], msgId: bigint): void {
    const normalized: bigint = msgId > BigInt(0) ? msgId : BigInt(0);
    let changed: boolean = false;
    for (let i = 0; i < keys.length; i++) {
      const key: string = keys[i];
      if (key.length === 0) { continue; }
      const existing: bigint | undefined = this.removedWatermarks.get(key);
      if (existing === undefined || normalized > existing) {
        this.removedWatermarks.delete(key);
        this.removedWatermarks.set(key, normalized);
        changed = true;
      }
    }
    if (changed) {
      ChatLocalPrefsStore.trimWatermarkMap(this.removedWatermarks);
      this.removed = Array.from(this.removedWatermarks.keys());
    }
  }

  async setRemovedWatermarks(context: common.UIAbilityContext, keys: string[], msgId: bigint): Promise<void> {
    this.markRemovedInMemory(keys, msgId);
    await this.saveRemovedState(context);
  }

  /**
   * 仅针对“旧版/零水位”删除记录：当实时推送或主动发信带来确定新消息 `newMsgId` 时，
   * 把零水位推进到 `newMsgId - 1`（或移除），让新消息能在重启后保留、而更早的旧消息继续隐藏。
   */
  async advanceZeroRemovedWatermark(context: common.UIAbilityContext, keys: string[],
    newMsgId: bigint): Promise<void> {
    let changed: boolean = false;
    for (let i = 0; i < keys.length; i++) {
      const key: string = keys[i];
      const existing: bigint | undefined = this.removedWatermarks.get(key);
      if (existing === undefined || existing > BigInt(0)) { continue; }
      if (newMsgId > BigInt(1)) {
        this.removedWatermarks.set(key, newMsgId - BigInt(1));
      } else {
        this.removedWatermarks.delete(key);
      }
      changed = true;
    }
    if (!changed) { return; }
    this.removed = Array.from(this.removedWatermarks.keys());
    await this.saveRemovedState(context);
  }

  async setRemoved(context: common.UIAbilityContext, key: string, value: boolean): Promise<void> {
    if (key.length === 0) { return; }
    if (value) {
      await this.setRemovedWatermarks(context, [key], BigInt(0));
      return;
    }
    if (!this.removedWatermarks.delete(key)) { return; }
    this.removed = Array.from(this.removedWatermarks.keys());
    await this.saveRemovedState(context);
  }

  private async saveRemovedState(context: common.UIAbilityContext): Promise<void> {
    const account: string = this.account;
    if (account.length === 0) { return; }
    const keys: string[] = Array.from(this.removedWatermarks.keys());
    const watermarks: string[] = serializeChatRemovedWatermarks(this.removedWatermarks);
    const removedKey: string = `${REMOVED_KEY}:${account}`;
    const watermarksKey: string = `${REMOVED_WATERMARKS_KEY}:${account}`;
    return this.enqueueWrite(async (): Promise<void> => {
      try {
        const store: preferences.Preferences = await preferences.getPreferences(context, STORE);
        await store.put(removedKey, keys.join('\n'));
        await store.put(watermarksKey, watermarks.join('\n'));
        await store.flush();
      } catch (_) {
        // 保存失败只影响下次启动的隐藏结果
      }
    });
  }

  isMuted(key: string): boolean {
    return this.muted.indexOf(key) >= 0;
  }

  isReadAtOrAfter(key: string, msgId: bigint): boolean {
    const watermark: bigint | undefined = this.readWatermarks.get(key);
    return watermark !== undefined && watermark >= msgId;
  }

  async setReadWatermark(context: common.UIAbilityContext, key: string, msgId: bigint): Promise<void> {
    await this.setReadWatermarks(context, [[key, msgId]]);
  }

  /** 批量推进多条已读水位并合并为单次 flush，避免一键已读触发 2N 次并发落盘。 */
  async setReadWatermarks(context: common.UIAbilityContext, entries: Array<[string, bigint]>): Promise<void> {
    let changed: boolean = false;
    for (let i = 0; i < entries.length; i++) {
      const key: string = entries[i][0];
      if (key.length === 0) { continue; }
      const rawId: bigint = entries[i][1];
      const normalized: bigint = rawId > BigInt(0) ? rawId : BigInt(0);
      const existing: bigint | undefined = this.readWatermarks.get(key);
      if (existing !== undefined && existing >= normalized) { continue; }
      this.readWatermarks.delete(key);
      this.readWatermarks.set(key, normalized);
      changed = true;
    }
    if (!changed) { return; }
    ChatLocalPrefsStore.trimWatermarkMap(this.readWatermarks);
    await this.save(context, READ_WATERMARKS_KEY, this.serializeWatermarks());
  }

  async setPinned(context: common.UIAbilityContext, key: string, value: boolean): Promise<void> {
    const next: string[] = this.pinned.filter((one: string): boolean => one !== key);
    if (value) { next.push(key); }
    this.pinned = next;
    await this.save(context, PINNED_KEY, next);
  }

  async setMuted(context: common.UIAbilityContext, key: string, value: boolean): Promise<void> {
    const next: string[] = this.muted.filter((one: string): boolean => one !== key);
    if (value) { next.push(key); }
    this.muted = next;
    await this.save(context, MUTED_KEY, next);
  }

  private async save(context: common.UIAbilityContext, key: string, value: string[]): Promise<void> {
    // 账号未知（未登录或 uid 未取到）时不落盘：写入共用键正是跨账号串用的来源。
    const account: string = this.account;
    if (account.length === 0) { return; }
    const scopedKey: string = `${key}:${account}`;
    const payload: string = value.join('\n');
    return this.enqueueWrite(async (): Promise<void> => {
      try {
        const store: preferences.Preferences = await preferences.getPreferences(context, STORE);
        await store.put(scopedKey, payload);
        await store.flush();
      } catch (_) {
        // 保存失败只影响下次启动的排序/隐藏结果
      }
    });
  }
}

export const chatLocalPrefs: ChatLocalPrefsStore = new ChatLocalPrefsStore();
