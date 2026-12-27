/**
 * 浏览历史与吧页足迹的账号隔离持久化：帖子按 tid 合并后限 200 条，吧页足迹按吧名去重后限 40 条。
 * 两份数据分键存放、共用写入队列，清空浏览记录时一起清掉，并在进吧页「我的足迹」里合并展示。
 */

import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { authSession } from '../auth/AuthSession';
import { BROWSE_HISTORY_MAX_ACCOUNTS } from '../model/CachePolicy';

const STORE_NAME: string = 'tieba_browse_history';
const KEY_LEGACY_HISTORY: string = 'items';
const KEY_BUCKET_INDEX: string = 'buckets_v1';
const KEY_ACCOUNT_PREFIX: string = 'items_acct_';
const KEY_FORUMS_PREFIX: string = 'forums_acct_';

const PROGRESS_FLUSH_DEBOUNCE_MS: number = 3000;

// 所有读改写共用队列，清空也必须排在已开始的写入之后。
let historyWrite: Promise<void> = Promise.resolve();
function enqueueHistory<T>(write: () => Promise<T>): Promise<T> {
  const pending: Promise<T> = historyWrite.then(write, write);
  historyWrite = pending.then((): void => {}, (): void => {});
  return pending;
}

/** 当前账号浏览历史内存镜像，避免阅读长帖滚动时频繁全量 JSON.parse / JSON.stringify。 */
let cachedAccount: string = '';
let cachedItems: BrowseItem[] | undefined = undefined;
const cachedByTid: Map<number, BrowseItem> = new Map<number, BrowseItem>();
let dirtyProgressAccount: string = '';
let dirtyProgressContext: common.UIAbilityContext | undefined = undefined;
let progressFlushTimer: number = -1;

function setMemoryCache(account: string, items: BrowseItem[]): void {
  cachedAccount = account;
  cachedItems = items.slice();
  cachedByTid.clear();
  for (let i: number = 0; i < cachedItems.length; i++) {
    cachedByTid.set(cachedItems[i].tid, cachedItems[i]);
  }
}

function clearProgressTimer(): void {
  if (progressFlushTimer >= 0) {
    clearTimeout(progressFlushTimer);
    progressFlushTimer = -1;
  }
}

async function flushPendingProgressNow(): Promise<void> {
  clearProgressTimer();
  const account: string = dirtyProgressAccount;
  const ctx: common.UIAbilityContext | undefined = dirtyProgressContext;
  dirtyProgressAccount = '';
  dirtyProgressContext = undefined;
  if (account.length === 0 || ctx === undefined || cachedAccount !== account || cachedItems === undefined) {
    return;
  }
  const snapshot: BrowseItem[] = cachedItems.slice();
  try {
    const store: preferences.Preferences = await preferences.getPreferences(ctx, STORE_NAME);
    await store.put(storageKeyOf(account), JSON.stringify(snapshot));
    await store.flush();
  } catch {
    // 写失败不影响阅读
  }
}

/** 切后台或离页前主动把防抖中的阅读进度立刻落盘。 */
export function flushBrowseHistoryProgress(): Promise<void> {
  if (dirtyProgressAccount.length === 0) {
    return Promise.resolve();
  }
  return enqueueHistory((): Promise<void> => flushPendingProgressNow());
}

/** 历史上限。超出后从最旧的（尾部）开始淘汰 */
export const BROWSE_HISTORY_MAX: number = 200;

/** 吧页足迹上限：只用来撑住「我的足迹」，取比展示上限（20）更宽的窗口 */
export const RECENT_FORUM_VISITS_MAX: number = 40;

function currentAccountKey(explicit?: string): string {
  if (explicit !== undefined) {
    const trimmed: string = explicit.trim();
    return trimmed.length > 0 ? trimmed : 'guest';
  }
  if (!authSession.isLoggedIn()) { return 'guest'; }
  const uid: number = authSession.snapshot.uid;
  if (Number.isSafeInteger(uid) && uid > 0) { return `u_${uid}`; }
  const forumUid: number = authSession.forumCacheUid();
  if (Number.isSafeInteger(forumUid) && forumUid > 0) { return `u_${forumUid}`; }
  const portrait: string = authSession.snapshot.portrait.trim();
  if (portrait.length > 0) { return `p_${portrait}`; }
  const userName: string = authSession.snapshot.userName.trim();
  if (userName.length > 0) { return `n_${userName}`; }
  return 'logged_in';
}

function storageKeyOf(account: string): string {
  return `${KEY_ACCOUNT_PREFIX}${account}`;
}

function forumsKeyOf(account: string): string {
  return `${KEY_FORUMS_PREFIX}${account}`;
}

async function readBucketIndex(store: preferences.Preferences): Promise<string[]> {
  try {
    const raw: string = (await store.get(KEY_BUCKET_INDEX, '')) as string;
    if (raw.length === 0) { return []; }
    const parsed: string[] = JSON.parse(raw) as string[];
    if (!Array.isArray(parsed)) { return []; }
    return parsed.filter((item: string): boolean => typeof item === 'string' && item.length > 0);
  } catch {
    return [];
  }
}

async function touchAccountBucket(store: preferences.Preferences, account: string): Promise<void> {
  const index: string[] = await readBucketIndex(store);
  const updated: string[] = index.filter((item: string): boolean => item !== account);
  updated.unshift(account);
  while (updated.length > BROWSE_HISTORY_MAX_ACCOUNTS) {
    const evicted: string | undefined = updated.pop();
    if (evicted !== undefined && evicted.length > 0) {
      try {
        await store.put(storageKeyOf(evicted), '');
        // 帖子历史与吧页足迹是同一账号桶里的两份数据，淘汰账号时一起清
        await store.put(forumsKeyOf(evicted), '');
      } catch {
        // 清理旧桶失败不阻塞当前写入
      }
    }
  }
  await store.put(KEY_BUCKET_INDEX, JSON.stringify(updated));
}

async function readRawForAccount(store: preferences.Preferences, account: string): Promise<string> {
  const key: string = storageKeyOf(account);
  const raw: string = (await store.get(key, '')) as string;
  if (raw.length > 0) {
    return raw;
  }
  // 升级兼容：首次按账号读取时把旧全局键迁入当前账号桶，避免丢失已有历史与足迹。
  const legacy: string = (await store.get(KEY_LEGACY_HISTORY, '')) as string;
  if (legacy.length > 0) {
    try {
      await store.put(key, legacy);
      await store.put(KEY_LEGACY_HISTORY, '');
      await touchAccountBucket(store, account);
      await store.flush();
    } catch {
      // 迁移写失败仍先返回旧数据供本次展示
    }
    return legacy;
  }
  return '';
}

@ObservedV2
export class BrowseHistoryChanges {
  @Trace revision: number = 0;
}

export const browseHistoryChanges: BrowseHistoryChanges = new BrowseHistoryChanges();

export class BrowseItem {
  tid: number = 0;
  title: string = '';
  forumName: string = '';
  timeMs: number = 0;

  coverUrl: string = '';
  coverIsGif: boolean = false;
  /** 帖子首楼摘要（新记录保存，旧记录为空串） */
  summary: string = '';
  /** 帖子首楼图片总数（用于缩略图 +N 角标，0 表示未知或无图） */
  imageCount: number = 0;
  /** 浏览时的回复数快照（-1 表示旧记录未采集） */
  replyCount: number = -1;
  /** 吧头像完整地址（详情响应 `forum.avatar` 就是完整 URL，见 `model/ThreadDetail.ets`） */
  forumAvatar: string = '';
  /** 记录时服务端就没给标题与吧名 → 帖子已删除/屏蔽。本地记录事后无法再问服务端 */
  isDeleted: boolean = false;
  lastFloor: number = 0;
  lastPid: number = 0;
}

export class BrowseProgress {
  floor: number = 0;
  pid: number = 0;
}

/** 一次「进入吧页」的直接足迹：不依赖是否点开过帖子 */
export class ForumVisitItem {
  forumName: string = '';
  avatar: string = '';
  timeMs: number = 0;
}

interface RawForumVisit {
  forumName?: string;
  avatar?: string;
  timeMs?: number;
}

interface RawBrowseItem {
  tid?: number;
  title?: string;
  forumName?: string;
  timeMs?: number;
  coverUrl?: string;
  coverIsGif?: boolean;
  summary?: string;
  imageCount?: number;
  replyCount?: number;
  forumAvatar?: string;
  isDeleted?: boolean;
  lastFloor?: number;
  lastPid?: number;
}

/** 读取当前账号全部历史（最近在前）。读不到/格式不对一律返回空数组，不让界面崩 */
export async function loadBrowseHistory(context: common.UIAbilityContext,
  account?: string): Promise<BrowseItem[]> {
  const resolvedAccount: string = currentAccountKey(account);
  if (cachedAccount === resolvedAccount && cachedItems !== undefined) {
    return cachedItems.slice();
  }
  try {
    const store: preferences.Preferences = await preferences.getPreferences(context, STORE_NAME);
    const raw: string = await readRawForAccount(store, resolvedAccount);
    if (raw.length === 0) {
      setMemoryCache(resolvedAccount, []);
      return [];
    }
    const parsed: RawBrowseItem[] = JSON.parse(raw) as RawBrowseItem[];
    const items: BrowseItem[] = [];
    for (const item of parsed) {
      if (item === null || item === undefined) {
        continue;
      }
      const tid: number = item.tid ?? 0;
      if (tid <= 0) {
        continue;
      }
      const out: BrowseItem = new BrowseItem();
      out.tid = tid;
      out.title = item.title ?? '';
      out.forumName = item.forumName ?? '';
      out.timeMs = item.timeMs ?? 0;
      out.coverUrl = item.coverUrl ?? '';
      out.coverIsGif = item.coverIsGif === true;
      out.summary = typeof item.summary === 'string' ? item.summary : '';
      out.imageCount = typeof item.imageCount === 'number' && item.imageCount > 0 ? Math.floor(item.imageCount) : 0;
      out.replyCount = typeof item.replyCount === 'number' && item.replyCount >= 0 ? Math.floor(item.replyCount) : -1;
      out.forumAvatar = item.forumAvatar ?? '';
      out.isDeleted = item.isDeleted ?? false;
      out.lastFloor = typeof item.lastFloor === 'number' && item.lastFloor > 0 ? Math.floor(item.lastFloor) : 0;
      out.lastPid = typeof item.lastPid === 'number' && item.lastPid > 0 ? Math.floor(item.lastPid) : 0;
      items.push(out);
    }
    setMemoryCache(resolvedAccount, items);
    return items.slice();
  } catch {
    return [];
  }
}

/** 重复记录同一帖子时，空字段不覆盖已有值，保留已知的标题、吧名与头像。 */
export function mergeBrowseEntry(existing: BrowseItem, incoming: BrowseItem): BrowseItem {
  const out: BrowseItem = new BrowseItem();
  out.tid = incoming.tid;
  out.timeMs = incoming.timeMs;
  out.title = incoming.title.length > 0 ? incoming.title : existing.title;
  out.forumName = incoming.forumName.length > 0 ? incoming.forumName : existing.forumName;
  out.coverUrl = incoming.coverUrl.length > 0 ? incoming.coverUrl : existing.coverUrl;
  out.coverIsGif = incoming.coverUrl.length > 0 ? incoming.coverIsGif : existing.coverIsGif;
  out.summary = incoming.summary.length > 0 ? incoming.summary : existing.summary;
  out.imageCount = incoming.imageCount > 0 ? incoming.imageCount : existing.imageCount;
  out.replyCount = incoming.replyCount >= 0 ? incoming.replyCount : existing.replyCount;
  out.forumAvatar = incoming.forumAvatar.length > 0 ? incoming.forumAvatar : existing.forumAvatar;
  out.isDeleted = incoming.title.length > 0 ? false : (incoming.isDeleted || existing.isDeleted);
  out.lastFloor = incoming.lastFloor > 0 ? incoming.lastFloor : existing.lastFloor;
  out.lastPid = incoming.lastFloor > 0 ? incoming.lastPid : existing.lastPid;
  return out;
}

/**
 * 读取当前账号的吧页足迹（最近在前）。读不到/格式不对一律返回空数组，不让界面崩。
 */
export async function loadForumVisits(context: common.UIAbilityContext,
  account?: string): Promise<ForumVisitItem[]> {
  try {
    const store: preferences.Preferences = await preferences.getPreferences(context, STORE_NAME);
    return await readForumVisitsNow(store, currentAccountKey(account));
  } catch {
    return [];
  }
}

async function readForumVisitsNow(store: preferences.Preferences, account: string): Promise<ForumVisitItem[]> {
  const raw: string = (await store.get(forumsKeyOf(account), '')) as string;
  if (raw.length === 0) {
    return [];
  }
  let parsed: RawForumVisit[] = [];
  try {
    parsed = JSON.parse(raw) as RawForumVisit[];
  } catch {
    return [];
  }
  if (!Array.isArray(parsed)) {
    return [];
  }
  const visits: ForumVisitItem[] = [];
  for (const item of parsed) {
    if (item === null || item === undefined) {
      continue;
    }
    const name: string = (item.forumName ?? '').trim();
    if (name.length === 0) {
      continue;
    }
    const out: ForumVisitItem = new ForumVisitItem();
    out.forumName = name;
    out.avatar = item.avatar ?? '';
    out.timeMs = typeof item.timeMs === 'number' && item.timeMs > 0 ? Math.floor(item.timeMs) : 0;
    visits.push(out);
  }
  return visits;
}

/**
 * 记录一次「进入吧页」：同吧去重置顶 + 上限淘汰，返回更新后的完整足迹。
 * 头像只在有值时覆盖，避免进吧时缓存还没热就把已有的图擦成空。
 */
export async function addForumVisit(context: common.UIAbilityContext, forumName: string,
  avatar: string = '', account?: string): Promise<ForumVisitItem[]> {
  const name: string = forumName.trim();
  if (name.length === 0) {
    return [];
  }
  const resolvedAccount: string = currentAccountKey(account);
  return enqueueHistory((): Promise<ForumVisitItem[]> =>
    addForumVisitNow(context, name, avatar.trim(), resolvedAccount));
}

async function addForumVisitNow(context: common.UIAbilityContext, forumName: string, avatar: string,
  account: string): Promise<ForumVisitItem[]> {
  const updated: ForumVisitItem[] = [];
  try {
    const store: preferences.Preferences = await preferences.getPreferences(context, STORE_NAME);
    const visits: ForumVisitItem[] = await readForumVisitsNow(store, account);
    let knownAvatar: string = '';
    for (const it of visits) {
      if (it.forumName === forumName) {
        knownAvatar = it.avatar;
      } else {
        updated.push(it);
      }
    }
    const next: ForumVisitItem = new ForumVisitItem();
    next.forumName = forumName;
    next.avatar = avatar.length > 0 ? avatar : knownAvatar;
    next.timeMs = Date.now();
    // 刚进过的吧排到最前
    updated.unshift(next);
    while (updated.length > RECENT_FORUM_VISITS_MAX) {
      updated.pop();
    }
    await store.put(forumsKeyOf(account), JSON.stringify(updated));
    await touchAccountBucket(store, account);
    await store.flush();
    browseHistoryChanges.revision++;
  } catch {
    // 存储失败不影响进吧本身：返回本次已拼好的列表，下次启动可能少一条
  }
  return updated;
}

/**
 * 记录一次浏览：去重置顶 + 上限淘汰，返回更新后的完整历史（详情页通常忽略返回值）。
 * 同一 tid 走 `mergeBrowseEntry` 逐字段合并，旧的非空值不会被新的空值擦掉。
 */
export async function addBrowseHistory(context: common.UIAbilityContext,
  item: BrowseItem, account?: string): Promise<BrowseItem[]> {
  const resolvedAccount: string = currentAccountKey(account);
  return enqueueHistory((): Promise<BrowseItem[]> => addBrowseHistoryNow(context, item, resolvedAccount));
}

async function addBrowseHistoryNow(context: common.UIAbilityContext,
  item: BrowseItem, account: string): Promise<BrowseItem[]> {
  if (item.tid <= 0) {
    return loadBrowseHistory(context, account);
  }
  const history: BrowseItem[] = await loadBrowseHistory(context, account);
  let merged: BrowseItem | undefined = undefined;
  const updated: BrowseItem[] = [];
  for (const it of history) {
    if (it.tid === item.tid) {
      merged = mergeBrowseEntry(it, item);
    } else {
      updated.push(it);
    }
  }
  // 重看过的这条排到最前
  if (merged !== undefined) {
    updated.unshift(merged);
  } else {
    updated.unshift(item);
  }
  while (updated.length > BROWSE_HISTORY_MAX) {
    updated.pop();
  }
  setMemoryCache(account, updated);
  if (dirtyProgressAccount === account) {
    clearProgressTimer();
    dirtyProgressAccount = '';
    dirtyProgressContext = undefined;
  }
  try {
    const store: preferences.Preferences = await preferences.getPreferences(context, STORE_NAME);
    await store.put(storageKeyOf(account), JSON.stringify(updated));
    await touchAccountBucket(store, account);
    await store.flush();
    browseHistoryChanges.revision++;
  } catch {
    // 写失败不影响浏览本身：本次会话内界面仍有 updated，下次启动可能少一条
  }
  return updated;
}

export async function markBrowseDeleted(context: common.UIAbilityContext,
  tid: number, account?: string): Promise<boolean> {
  const resolvedAccount: string = currentAccountKey(account);
  return enqueueHistory((): Promise<boolean> => markBrowseDeletedNow(context, tid, resolvedAccount));
}

async function markBrowseDeletedNow(context: common.UIAbilityContext,
  tid: number, account: string): Promise<boolean> {
  if (tid <= 0) {
    return false;
  }
  const history: BrowseItem[] = await loadBrowseHistory(context, account);
  let hit: boolean = false;
  for (const item of history) {
    if (item.tid === tid) {
      item.isDeleted = true;
      hit = true;
      break;
    }
  }
  if (!hit) {
    return false;
  }
  setMemoryCache(account, history);
  try {
    const store: preferences.Preferences = await preferences.getPreferences(context, STORE_NAME);
    await store.put(storageKeyOf(account), JSON.stringify(history));
    await store.flush();
  } catch {
    // 写失败不影响展示：本次会话内界面已按新值渲染
  }
  return true;
}

export async function clearBrowseHistory(context: common.UIAbilityContext,
  account?: string): Promise<void> {
  const resolvedAccount: string = currentAccountKey(account);
  return enqueueHistory((): Promise<void> => clearBrowseHistoryNow(context, resolvedAccount));
}

export async function readBrowseProgress(context: common.UIAbilityContext,
  tid: number, account?: string): Promise<BrowseProgress> {
  const out: BrowseProgress = new BrowseProgress();
  if (tid <= 0) { return out; }
  const resolvedAccount: string = currentAccountKey(account);
  if (cachedAccount !== resolvedAccount || cachedItems === undefined) {
    await loadBrowseHistory(context, resolvedAccount);
  }
  const item: BrowseItem | undefined = cachedAccount === resolvedAccount ? cachedByTid.get(tid) : undefined;
  if (item !== undefined) {
    out.floor = item.lastFloor;
    out.pid = item.lastPid;
  }
  return out;
}

export async function saveBrowseProgress(context: common.UIAbilityContext,
  tid: number, floor: number, pid: number, account?: string): Promise<void> {
  if (tid <= 0 || floor < 2) { return; }
  const resolvedAccount: string = currentAccountKey(account);
  return enqueueHistory((): Promise<void> => saveBrowseProgressNow(context, tid, floor, pid, resolvedAccount));
}

async function saveBrowseProgressNow(context: common.UIAbilityContext,
  tid: number, floor: number, pid: number, account: string): Promise<void> {
  if (cachedAccount !== account || cachedItems === undefined) {
    await loadBrowseHistory(context, account);
  }
  const item: BrowseItem | undefined = cachedAccount === account ? cachedByTid.get(tid) : undefined;
  if (item === undefined) { return; }
  const nextFloor: number = Math.floor(floor);
  const nextPid: number = pid > 0 ? Math.floor(pid) : 0;
  if (item.lastFloor === nextFloor && item.lastPid === nextPid) { return; }
  item.lastFloor = nextFloor;
  item.lastPid = nextPid;
  dirtyProgressAccount = account;
  dirtyProgressContext = context;
  if (progressFlushTimer < 0) {
    progressFlushTimer = setTimeout((): void => {
      progressFlushTimer = -1;
      void enqueueHistory((): Promise<void> => flushPendingProgressNow());
    }, PROGRESS_FLUSH_DEBOUNCE_MS);
  }
}

async function clearBrowseHistoryNow(context: common.UIAbilityContext, account: string): Promise<void> {
  if (dirtyProgressAccount === account) {
    clearProgressTimer();
    dirtyProgressAccount = '';
    dirtyProgressContext = undefined;
  }
  if (cachedAccount === account) {
    setMemoryCache(account, []);
  }
  try {
    const store: preferences.Preferences = await preferences.getPreferences(context, STORE_NAME);
    await store.put(storageKeyOf(account), '');
    await store.put(forumsKeyOf(account), '');
    await store.flush();
    browseHistoryChanges.revision++;
  } catch {
    // 同上：存储失败不抛给界面
  }
}
