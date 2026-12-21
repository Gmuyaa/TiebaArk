/**
 * 外部浏览器 / Deep Linking 链接解析与待跳转队列（纯逻辑，无设备环境可直接验证）。
 *
 * 只接受可安全在应用内打开的贴吧页面（帖子/楼层、吧、话题、用户主页），
 * 绝不把外部链接原样回抛系统浏览器，避免与自身 Deep Link 形成回环。
 */
import { profilePortrait } from './PageDirectory';
import { resolveRealLink } from './ThreadDetail';

export enum ExternalLinkKind {
  INVALID = 0,
  THREAD = 1,
  FORUM = 2,
  TOPIC = 3,
  USER = 4
}

export class ExternalLinkTarget {
  kind: ExternalLinkKind = ExternalLinkKind.INVALID;
  tid: number = 0;
  targetPid: number = 0;
  targetIsSubPost: boolean = false;
  forumName: string = '';
  topicId: number = 0;
  topicName: string = '';
  uid: number = 0;
  portrait: string = '';
}

export class PendingExternalLinkDelivery {
  target: ExternalLinkTarget = new ExternalLinkTarget();
  revision: number = 0;
}

const MAX_EXTERNAL_LINK_LENGTH: number = 4096;
const MAX_NESTED_LINK_DEPTH: number = 3;

const ALLOWED_TIEBA_HOSTS: string[] = [
  'tieba.baidu.com',
  'www.tieba.com',
  'tieba.com',
  'c.tieba.baidu.com',
  'tiebac.baidu.com',
  'wapp.baidu.com',
  'jump2.bdimg.com'
];

function isAllowedTiebaHost(rawHost: string): boolean {
  const host: string = rawHost.replace(/:(?:80|443)$/, '').toLowerCase();
  for (let i = 0; i < ALLOWED_TIEBA_HOSTS.length; i++) {
    if (host === ALLOWED_TIEBA_HOSTS[i]) {
      return true;
    }
  }
  return false;
}

function decodeQueryValue(raw: string): string {
  if (raw.length === 0) {
    return '';
  }
  try {
    return decodeURIComponent(raw.replace(/\+/g, ' ')).trim();
  } catch (err) {
    return '';
  }
}

function queryParam(query: string, keys: string[]): string {
  if (query.length === 0) {
    return '';
  }
  const clean: string = query.startsWith('?') ? query.substring(1) : query;
  if (clean.length === 0) {
    return '';
  }
  const pairs: string[] = clean.split('&');
  for (let k = 0; k < keys.length; k++) {
    const wanted: string = keys[k].toLowerCase();
    for (let i = 0; i < pairs.length; i++) {
      const pair: string = pairs[i];
      if (pair.length === 0) {
        continue;
      }
      const eq: number = pair.indexOf('=');
      if (eq <= 0) {
        continue;
      }
      const key: string = pair.substring(0, eq).toLowerCase();
      if (key !== wanted) {
        continue;
      }
      const value: string = decodeQueryValue(pair.substring(eq + 1));
      if (value.length > 0) {
        return value;
      }
    }
  }
  return '';
}

function positiveSafeInt(raw: string): number {
  const text: string = raw.trim();
  if (!/^\d{1,18}$/.test(text)) {
    return 0;
  }
  const num: number = Number(text);
  return Number.isSafeInteger(num) && num > 0 ? num : 0;
}

function safePortraitToken(raw: string): string {
  const cleaned: string = profilePortrait(raw);
  if (cleaned.length < 6 || cleaned.length > 128) {
    return '';
  }
  // 排除纯数字，避免把 uid 误当作 portrait 传给服务端字段 16。
  if (/^\d+$/.test(cleaned)) {
    return '';
  }
  return cleaned;
}

function buildThreadTarget(tid: number, query: string): ExternalLinkTarget {
  const target: ExternalLinkTarget = new ExternalLinkTarget();
  if (!Number.isSafeInteger(tid) || tid <= 0) {
    return target;
  }
  target.kind = ExternalLinkKind.THREAD;
  target.tid = tid;
  const spid: number = positiveSafeInt(queryParam(query, ['spid']));
  const cid: number = positiveSafeInt(queryParam(query, ['cid']));
  const pid: number = positiveSafeInt(queryParam(query, ['pid']));
  if (spid > 0) {
    target.targetPid = spid;
    target.targetIsSubPost = true;
  } else if (cid > 0 && cid !== pid) {
    target.targetPid = cid;
    target.targetIsSubPost = true;
  } else if (pid > 0) {
    target.targetPid = pid;
    target.targetIsSubPost = false;
  }
  return target;
}

function buildForumTarget(rawForumName: string): ExternalLinkTarget {
  const target: ExternalLinkTarget = new ExternalLinkTarget();
  const forumName: string = rawForumName.trim();
  if (forumName.length === 0) {
    return target;
  }
  target.kind = ExternalLinkKind.FORUM;
  target.forumName = forumName;
  return target;
}

function buildTopicTarget(topicId: number, rawTopicName: string): ExternalLinkTarget {
  const target: ExternalLinkTarget = new ExternalLinkTarget();
  if (!Number.isSafeInteger(topicId) || topicId <= 0) {
    return target;
  }
  target.kind = ExternalLinkKind.TOPIC;
  target.topicId = topicId;
  target.topicName = rawTopicName.trim();
  return target;
}

function buildUserTarget(uid: number, rawPortrait: string): ExternalLinkTarget {
  const target: ExternalLinkTarget = new ExternalLinkTarget();
  const portrait: string = safePortraitToken(rawPortrait);
  if (portrait.length > 0) {
    target.kind = ExternalLinkKind.USER;
    target.portrait = portrait;
    if (Number.isSafeInteger(uid) && uid > 0) {
      target.uid = uid;
    }
    return target;
  }
  if (Number.isSafeInteger(uid) && uid > 0) {
    target.kind = ExternalLinkKind.USER;
    target.uid = uid;
  }
  return target;
}

function parseHttpTiebaUrl(url: string): ExternalLinkTarget {
  const invalid: ExternalLinkTarget = new ExternalLinkTarget();
  const resolved: string = resolveRealLink(url);
  const match: RegExpMatchArray | null = resolved.match(
    /^https?:\/\/([^/?#@]+)(\/[^?#]*)?(?:\?([^#]*))?(?:#.*)?$/i
  );
  if (match === null) {
    return invalid;
  }
  const rawHost: string = match[1];
  if (!isAllowedTiebaHost(rawHost)) {
    return invalid;
  }
  const path: string = match[2] === undefined ? '/' : match[2];
  const lowerPath: string = path.toLowerCase();
  const query: string = match[3] === undefined ? '' : match[3];

  // 1. 帖子标准路径：/p/<tid>
  const postMatch: RegExpMatchArray | null = lowerPath.match(/^\/p\/(\d{1,18})(?:\/.*)?$/);
  if (postMatch !== null) {
    return buildThreadTarget(positiveSafeInt(postMatch[1]), query);
  }

  // 2. 老式帖子或移动端跳转：/f?kz=<tid>、/mo/q/m?kz=<tid>、/share/item?tid=<tid>
  if (lowerPath === '/f' || lowerPath === '/f/' ||
    lowerPath === '/mo/q/m' || lowerPath === '/mo/q/m/' ||
    lowerPath.startsWith('/mo/q/posts') || lowerPath.startsWith('/share/')) {
    const kzOrTid: number = positiveSafeInt(queryParam(query, ['kz', 'tid']));
    if (kzOrTid > 0) {
      return buildThreadTarget(kzOrTid, query);
    }
  }

  // 3. 进吧路径：/f?kw=...、/mo/q/m?kw=...、/index/tbwise/forum?kw=...
  if (lowerPath === '/f' || lowerPath === '/f/' ||
    lowerPath === '/mo/q/m' || lowerPath === '/mo/q/m/' ||
    lowerPath === '/index/tbwise/forum' || lowerPath === '/index/tbwise/forum/') {
    const kw: string = queryParam(query, ['kw', 'word']);
    if (kw.length > 0) {
      return buildForumTarget(kw);
    }
  }

  // 4. 热榜话题：/hottopic/...?topic_id=...
  if (lowerPath.startsWith('/hottopic/')) {
    const topicId: number = positiveSafeInt(queryParam(query, ['topic_id']));
    if (topicId > 0) {
      return buildTopicTarget(topicId, queryParam(query, ['topic_name']));
    }
  }

  // 5. 用户主页：/home/main?id=tb.1.xxx 或 portrait=... 或 uid=...
  if (lowerPath === '/home/main' || lowerPath === '/home/main/') {
    const uid: number = positiveSafeInt(queryParam(query, ['uid']));
    const portrait: string = queryParam(query, ['portrait', 'id']);
    return buildUserTarget(uid, portrait);
  }

  return invalid;
}

function parseCustomSchemeUrl(url: string, depth: number): ExternalLinkTarget {
  const invalid: ExternalLinkTarget = new ExternalLinkTarget();
  const match: RegExpMatchArray | null = url.match(
    /^(com\.baidu\.tieba|tbopen):\/\/([^?#]*)(?:\?([^#]*))?(?:#.*)?$/i
  );
  if (match === null) {
    return invalid;
  }
  const scheme: string = match[1].toLowerCase();
  const route: string = match[2].replace(/^\/+|\/+$/g, '').toLowerCase();
  const query: string = match[3] === undefined ? '' : match[3];

  // 包装了真实贴吧链接的唤端参数，递归走严格校验（最多 3 层）
  if (depth < MAX_NESTED_LINK_DEPTH) {
    const nested: string = queryParam(query, ['url', 'target_url', 'jump_url']);
    if (nested.length > 0 && nested !== url) {
      const inner: ExternalLinkTarget = parseExternalLinkDepth(nested, depth + 1);
      if (inner.kind !== ExternalLinkKind.INVALID) {
        return inner;
      }
    }
  }

  if (scheme === 'com.baidu.tieba') {
    if (route === 'unidispatch/pb' || route === 'pb') {
      const tid: number = positiveSafeInt(queryParam(query, ['tid', 'kz']));
      return buildThreadTarget(tid, query);
    }
    if (route === 'unidispatch/frs' || route === 'frs') {
      return buildForumTarget(queryParam(query, ['kw', 'word']));
    }
    if (route === 'unidispatch/hottopic' || route === 'hottopic') {
      const topicId: number = positiveSafeInt(queryParam(query, ['topic_id']));
      return buildTopicTarget(topicId, queryParam(query, ['topic_name']));
    }
    if (route === 'unidispatch/user' || route === 'user' ||
      route === 'unidispatch/profile' || route === 'profile') {
      const uid: number = positiveSafeInt(queryParam(query, ['uid']));
      const portrait: string = queryParam(query, ['portrait', 'id']);
      return buildUserTarget(uid, portrait);
    }
  }

  // tbopen 或未列举子路径的兜底：仅认明确业务参数
  const fallbackTid: number = positiveSafeInt(queryParam(query, ['tid', 'kz']));
  if (fallbackTid > 0) {
    return buildThreadTarget(fallbackTid, query);
  }
  const fallbackTopicId: number = positiveSafeInt(queryParam(query, ['topic_id']));
  if (fallbackTopicId > 0) {
    return buildTopicTarget(fallbackTopicId, queryParam(query, ['topic_name']));
  }
  const fallbackKw: string = queryParam(query, ['kw']);
  if (fallbackKw.length > 0) {
    return buildForumTarget(fallbackKw);
  }
  return invalid;
}

function parseExternalLinkDepth(raw: string, depth: number): ExternalLinkTarget {
  const invalid: ExternalLinkTarget = new ExternalLinkTarget();
  const text: string = raw.trim();
  if (text.length === 0 || text.length > MAX_EXTERNAL_LINK_LENGTH || /[\u0000-\u001f\u007f]/.test(text)) {
    return invalid;
  }
  if (/^https?:\/\//i.test(text)) {
    return parseHttpTiebaUrl(text);
  }
  if (/^(?:com\.baidu\.tieba|tbopen):\/\//i.test(text)) {
    return parseCustomSchemeUrl(text, depth);
  }
  return invalid;
}

/** 解析外部浏览器 / Deep Linking 传入的贴吧 URI。 */
export function parseExternalLink(raw: string): ExternalLinkTarget {
  return parseExternalLinkDepth(raw, 0);
}

/**
 * 判断一次 Want 启动是否携带外部链接请求；普通桌面启动返回空串。
 * 忽略 `ohos.want.action.home` 等非视图拉起动作，避免桌面拉起产生误提示。
 */
export function extractExternalLinkUri(action: string | undefined, uri: string | undefined): string {
  const trimmedUri: string = uri === undefined ? '' : uri.trim();
  if (trimmedUri.length === 0) {
    return '';
  }
  const normalizedAction: string = action === undefined ? '' : action.trim();
  if (normalizedAction.length === 0 ||
    normalizedAction === 'ohos.want.action.viewData' ||
    normalizedAction === 'action.system.view') {
    return trimmedUri;
  }
  return '';
}

/**
 * 冷/热启动共享的待跳转单槽队列：
 * - 仅保存解析后的目标结构，不落盘、不保留敏感原文；
 * - 未同意免责声明或导航宿主未就绪前绝不消费；
 * - 新链接到来直接覆盖尚未消费的旧链接，每次消费后立即清空。
 */
export class PendingExternalLinkQueue {
  private pending: ExternalLinkTarget | null = null;
  private currentRevision: number = 0;

  get revision(): number {
    return this.currentRevision;
  }

  get hasPending(): boolean {
    return this.pending !== null;
  }

  enqueue(action: string | undefined, uri: string | undefined): boolean {
    const incoming: string = extractExternalLinkUri(action, uri);
    if (incoming.length === 0) {
      return false;
    }
    this.pending = parseExternalLink(incoming);
    this.currentRevision += 1;
    return true;
  }

  takeIfReady(consentAccepted: boolean, hostReady: boolean): PendingExternalLinkDelivery | null {
    if (!consentAccepted || !hostReady || this.pending === null) {
      return null;
    }
    const delivery: PendingExternalLinkDelivery = new PendingExternalLinkDelivery();
    delivery.target = this.pending;
    delivery.revision = this.currentRevision;
    this.pending = null;
    return delivery;
  }

  clear(): void {
    this.pending = null;
  }
}
