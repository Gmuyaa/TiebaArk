/**
 * 官方系统消息的展示条目：把 202003 的 ChatMessage 与聚合通知整理成 UI 可直接渲染的三种态。
 *
 * 边界：只做可读化，不拼跳转协议；无法解析的结构降级为纯文本，绝不把原始 JSON 交给 UI。
 * 协议依据：docs/协议/协议证据-官方系统消息.md §10.4。
 */

import { ChatMessage } from './Chat';
import { portraitUrl } from './ThreadDetail';
import {
  ChatSysNotifyMsgData, displayTextOf, hasSystemNoticeContent, parseChatSysNotify, systemNoticeBody
} from './ChatSysNotifyMsgData';

export type OfficialNoticeKind = 'card' | 'text' | 'system';

/** system 为居中小字，card 为图文/结构化卡片，text 为纯文本公告。 */
export class OfficialNoticeItem {
  key: string = '';
  kind: OfficialNoticeKind = 'text';
  title: string = '';
  body: string = '';
  images: string[] = [];
  timeMs: number = 0;
  msgType: number = 0;
  /** 来源组：30 官方会话，8 系统通知组。 */
  groupType: number = 0;
  forumName: string = '';
  forumIdText: string = '';
  threadIdText: string = '';
  postIdText: string = '';
  uidText: string = '';
  portrait: string = '';
  /** 发送方展示身份：优先 `MsgInfo.userInfo`，缺失时由 ChatStore 用 `GroupInfo.name/portrait` 回退。 */
  senderName: string = '';
  senderAvatar: string = '';
  /** 有 schema/外链但无法安全承接时为 true，UI 不做点击。 */
  linkDisabled: boolean = false;
}

class OfficialContent {
  title: string = '';
  body: string = '';
  images: string[] = [];
  threadIdText: string = '';
  postIdText: string = '';
  forumIdText: string = '';
}

/** `MsgInfo.userInfo.portrait` 是头像 hash（49 字符），须经公共 `portraitUrl()` 拼成完整地址；已是完整 URL 的原样返回。 */
function avatarUrlOf(portrait: string): string {
  const raw: string = portrait.trim();
  if (raw.length === 0) { return ''; }
  if (raw.startsWith('http://') || raw.startsWith('https://')) { return raw; }
  return portraitUrl(raw);
}

function idTextOf(value: Object | undefined): string {
  if (typeof value === 'string') {
    const text: string = value as string;
    return /^[0-9]+$/.test(text) ? text : '';
  }
  if (typeof value === 'number') {
    const n: number = value as number;
    return Number.isSafeInteger(n) && n > 0 ? String(n) : '';
  }
  return '';
}

function collectImages(value: Object | undefined, out: string[]): void {
  if (out.length >= 3 || value === undefined || value === null) { return; }
  if (typeof value === 'string') {
    const text: string = value as string;
    if (text.startsWith('http://') || text.startsWith('https://')) {
      if (out.indexOf(text) < 0) { out.push(text); }
    }
    return;
  }
  if (Array.isArray(value)) {
    const list: Object[] = value as Object[];
    for (let i = 0; i < list.length && out.length < 3; i++) { collectImages(list[i], out); }
    return;
  }
  if (typeof value !== 'object') { return; }
  const obj: Record<string, Object> = value as Record<string, Object>;
  const keys: string[] = ['src', 'url', 'pic', 'image', 'img', 'big_src', 'origin_src'];
  for (let i = 0; i < keys.length && out.length < 3; i++) { collectImages(obj[keys[i]], out); }
}

const IMAGE_LIST_KEYS: string[] = ['images', 'pics', 'image_list', 'img_list', 'medias'];

/** 从 `url` 里取可承接的帖子 id；端内协议与 H5 一律不解析。 */
function tidFromUrl(url: string): string {
  if (url.length === 0) { return ''; }
  const query: RegExp = /[?&]tid=([0-9]+)/;
  const hit: RegExpExecArray | null = query.exec(url);
  if (hit !== null && hit.length > 1) { return hit[1]; }
  const path: RegExp = /tieba\.baidu\.com\/p\/([0-9]+)/;
  const hit2: RegExpExecArray | null = path.exec(url);
  return hit2 !== null && hit2.length > 1 ? hit2[1] : '';
}
const TITLE_KEYS: string[] = ['title', 'headline', 'subject', 'card_title'];
const BODY_KEYS: string[] = ['text', 'content', 'desc', 'summary', 'body', 'card_content', 'msg'];

function firstString(obj: Record<string, Object>, keys: string[]): string {
  for (let i = 0; i < keys.length; i++) {
    const one: string = displayTextOf(obj[keys[i]]);
    if (one.length > 0) { return one; }
  }
  return '';
}

/** msgType=7(PIC_TEXT) 与其它 JSON 内容：提取标题/正文/配图；解析不出就回退纯文本。 */
export function parseOfficialContent(msgType: number, content: string): OfficialContent {
  const out: OfficialContent = new OfficialContent();
  const text: string = content.trim();
  if (text.length === 0) { return out; }
  if (text.startsWith('{')) {
    try {
      const root: Record<string, Object> = JSON.parse(text) as Record<string, Object>;
      out.title = firstString(root, TITLE_KEYS);
      out.body = firstString(root, BODY_KEYS);
      for (let i = 0; i < IMAGE_LIST_KEYS.length; i++) { collectImages(root[IMAGE_LIST_KEYS[i]], out.images); }
      if (out.images.length === 0) { collectImages(root['pic'], out.images); }
      out.threadIdText = idTextOf(root['tid']) || idTextOf(root['thread_id']);
      out.postIdText = idTextOf(root['pid']) || idTextOf(root['post_id']);
      out.forumIdText = idTextOf(root['fid']) || idTextOf(root['forum_id']);
      if (out.title.length > 0 && out.title === out.body) { out.body = ''; }
      return out;
    } catch (err) {
      out.body = text;
      return out;
    }
  }
  if (text.startsWith('[')) {
    try {
      const arr: Object = JSON.parse(text) as Object;
      if (Array.isArray(arr) && arr.length > 0) {
        const first: Object = (arr as Object[])[0];
        if (typeof first === 'string') {
          const head: string = displayTextOf(first);
          if (head.length > 0) { out.body = head; return out; }
        } else if (typeof first === 'object' && first !== null) {
          // 实测结构：array[1] of {isShow, service_id, src, task_id, text, title, url}
          const item: Record<string, Object> = first as Record<string, Object>;
          out.title = displayTextOf(item['title']);
          out.body = displayTextOf(item['text']);
          collectImages(item['src'], out.images);
          if (out.images.length === 0) { collectImages(item['pic'], out.images); }
          out.threadIdText = tidFromUrl(displayTextOf(item['url']));
          if (out.title.length > 0 && out.title === out.body) { out.body = ''; }
          if (out.title.length > 0 || out.body.length > 0 || out.images.length > 0) { return out; }
        }
      }
    } catch (err) { /* 落到纯文本 */ }
  }
  out.body = text;
  return out;
}

function systemTextOf(msg: ChatMessage): string {
  if (msg.msgType === 22) { return '已读'; }
  const content: string = msg.content.trim();
  if (content.length === 0) { return ''; }
  if (content.startsWith('{') || content.startsWith('[')) {
    try {
      // 结构里有可读文案就取文案；没有就返回空，绝不把原始 JSON 交给 UI
      return displayTextOf(JSON.parse(content) as Object);
    } catch (err) {
      return '';
    }
  }
  return content;
}

function isSystemSmallType(msgType: number): boolean {
  return msgType === 22 || msgType === -7013 || (msgType >= 7001 && msgType <= 7022);
}

function itemFromMessage(msg: ChatMessage): OfficialNoticeItem {
  const item: OfficialNoticeItem = new OfficialNoticeItem();
  item.key = msg.groupIdText.length > 0 ? msg.groupIdText + ':' + msg.msgIdText : msg.key();
  item.timeMs = msg.createTimeMs;
  item.msgType = msg.msgType;
  item.groupType = msg.groupType;
  item.uidText = msg.peer.uidText;
  item.portrait = msg.peer.portrait;
  item.senderName = msg.peer.userNameShow.length > 0 ? msg.peer.userNameShow : msg.peer.userName;
  item.senderAvatar = avatarUrlOf(msg.peer.portrait);
  item.linkDisabled = msg.link.length > 0 || msg.shareSchema.length > 0;
  if (isSystemSmallType(msg.msgType)) {
    item.kind = 'system';
    item.body = systemTextOf(msg);
    return item;
  }
  const content: OfficialContent = parseOfficialContent(msg.msgType, msg.content);
  item.title = content.title;
  item.body = content.body;
  item.images = content.images;
  item.threadIdText = content.threadIdText.length > 0 ? content.threadIdText : msg.threadIdText;
  item.postIdText = content.postIdText;
  item.forumIdText = content.forumIdText.length > 0 ? content.forumIdText : msg.forumIdText;
  item.forumName = msg.forumName;
  const looksStructured: boolean = content.title.length > 0 || content.images.length > 0;
  item.kind = looksStructured ? 'card' : 'text';
  if (item.body.length === 0 && item.title.length === 0 && item.images.length === 0) {
    item.kind = 'text';
    item.body = msg.msgType === 7 ? '官方公告（内容结构暂不支持展示）' : '官方消息（内容暂不支持展示）';
  }
  return item;
}

function summaryItem(data: ChatSysNotifyMsgData): OfficialNoticeItem | undefined {
  if (!data.parsed || !hasSystemNoticeContent(data)) { return undefined; }
  const item: OfficialNoticeItem = new OfficialNoticeItem();
  item.key = 'system-summary';
  item.kind = 'card';
  item.groupType = 8;
  item.title = '系统通知';
  item.body = systemNoticeBody(data);
  item.msgType = 10;
  return item;
}

/** 组装官方消息页条目：摘要（若有）在前，其余按时间倒序；msgType=10 不重复成行。 */
export function buildOfficialNotices(messages: ChatMessage[], summaryText: string): OfficialNoticeItem[] {
  const items: OfficialNoticeItem[] = [];
  const data: ChatSysNotifyMsgData = parseChatSysNotify(summaryText);
  const summary: OfficialNoticeItem | undefined = summaryItem(data);
  if (summary !== undefined) { items.push(summary); }
  for (let i = 0; i < messages.length; i++) {
    const msg: ChatMessage = messages[i];
    if (msg.msgType === 10) { continue; }
    items.push(itemFromMessage(msg));
  }
  if (items.length > 1) {
    const head: OfficialNoticeItem[] = summary !== undefined ? items.slice(0, 1) : [];
    const rest: OfficialNoticeItem[] = summary !== undefined ? items.slice(1) : items.slice(0);
    rest.sort((a: OfficialNoticeItem, b: OfficialNoticeItem): number => b.timeMs - a.timeMs);
    return head.concat(rest);
  }
  return items;
}
