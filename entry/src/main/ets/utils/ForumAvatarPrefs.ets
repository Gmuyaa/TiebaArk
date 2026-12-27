/**
 * 吧头像落盘索引的读写（平台层）。纯逻辑在 `model/ForumAvatarCache.ets`。
 *
 * 落盘时机：内容写脏后按需启动一次性防抖定时器（10s），不在每次补图时写盘，
 * 也无常驻空转轮询；切后台由 EntryAbility 主动触发即时落盘。
 */

import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { forumAvatarCache } from '../model/ForumAvatarCache';

const STORE_NAME: string = 'tieba_forum_avatar_cache';
const KEY_SNAPSHOT: string = 'snapshot';
const FLUSH_DEBOUNCE_MS: number = 10000;

let hostContext: common.UIAbilityContext | undefined = undefined;
let loaded: boolean = false;
let flushTimer: number = -1;
let writeQueue: Promise<void> = Promise.resolve();

function scheduleFlush(): void {
  if (hostContext === undefined || flushTimer >= 0) {
    return;
  }
  flushTimer = setTimeout((): void => {
    flushTimer = -1;
    if (forumAvatarCache.isDirty()) {
      void flushForumAvatarCache();
    }
  }, FLUSH_DEBOUNCE_MS);
}

/** 启动时读一次；重复调用直接返回（读失败就是空表，补图退化成"按吧名查"，不影响功能） */
export async function initForumAvatarCache(context: common.UIAbilityContext): Promise<void> {
  hostContext = context;
  forumAvatarCache.setDirtyListener(scheduleFlush);
  if (forumAvatarCache.isDirty()) {
    scheduleFlush();
  }
  if (loaded) {
    return;
  }
  loaded = true;
  try {
    const store: preferences.Preferences = await preferences.getPreferences(context, STORE_NAME);
    const text: string = (await store.get(KEY_SNAPSHOT, '')) as string;
    if (text.length > 0) {
      const count: number = forumAvatarCache.hydrate(text);
      hilog.info(0x0000, 'ForumAvatarPrefs', 'loaded entries=%{public}d', count);
    }
  } catch (err) {
    hilog.warn(0x0000, 'ForumAvatarPrefs', 'load failed: %{public}s', (err as Error).message);
  }
}

/** 立刻落盘（页面隐藏 / 退后台主动调；防抖定时器也会兜底） */
export async function flushForumAvatarCache(): Promise<void> {
  if (flushTimer >= 0) {
    clearTimeout(flushTimer);
    flushTimer = -1;
  }
  const context: common.UIAbilityContext | undefined = hostContext;
  if (context === undefined || !forumAvatarCache.isDirty()) {
    return;
  }
  const text: string = forumAvatarCache.serialize();
  forumAvatarCache.markSaved();
  writeQueue = writeQueue.then(async (): Promise<void> => {
    try {
      const store: preferences.Preferences = await preferences.getPreferences(context, STORE_NAME);
      await store.put(KEY_SNAPSHOT, text);
      await store.flush();
    } catch (err) {
      // 写失败就把脏标记放回来，由防抖定时器重试；缓存丢一次不影响功能
      forumAvatarCache.markDirty();
      hilog.warn(0x0000, 'ForumAvatarPrefs', 'save failed: %{public}s', (err as Error).message);
    }
  });
  return writeQueue;
}

/** 停止防抖定时器并解绑监听（进程/生命周期收尾用；可通过 init 重新装） */
export function disposeForumAvatarCache(): void {
  forumAvatarCache.setDirtyListener(undefined);
  if (flushTimer >= 0) {
    clearTimeout(flushTimer);
    flushTimer = -1;
  }
}
