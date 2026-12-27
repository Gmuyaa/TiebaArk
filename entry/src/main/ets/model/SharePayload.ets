/** 分享链接、摘要文案与分享卡片数据模型（纯逻辑，不依赖平台 Kit）。 */
import { profilePortrait } from './PageDirectory';
import { stripBidiControls } from './ThreadDetail';

const MAX_SHARE_TITLE_LENGTH: number = 120;
const MAX_SHARE_DESCRIPTION_LENGTH: number = 160;
const MAX_CARD_BODY_LENGTH: number = 420;

export enum ShareCardKind {
  THREAD = 0,
  COMMENT = 1
}

/** 分享长图卡片渲染载荷（帖子主楼或单条评论/楼中楼）。 */
export class ShareCardContent {
  kind: ShareCardKind = ShareCardKind.THREAD;
  title: string = '';
  body: string = '';
  forumName: string = '';
  authorName: string = '';
  metaText: string = '';
  url: string = '';
  imageUrl: string = '';
  truncated: boolean = false;
}

function collapseSpaces(raw: string): string {
  return stripBidiControls(raw).replace(/\s+/g, ' ').trim();
}

function truncateText(text: string, maxLength: number): string {
  if (text.length <= maxLength) { return text; }
  return `${text.substring(0, Math.max(1, maxLength - 1)).trimEnd()}…`;
}

/** 帖子标准分享链接，与 ExternalLinkRouter `/p/<tid>` 回流规则一致。 */
export function buildThreadShareUrl(tid: number): string {
  if (!Number.isSafeInteger(tid) || tid <= 0) { return ''; }
  return `https://tieba.baidu.com/p/${tid}`;
}

/**
 * 评论与楼中楼移动端分享链接（对齐官方安卓 APK `s58.java:106`）：
 * 不使用老 PC 网页的 `#pid` 锚点，避免手机浏览器、扫码与官方贴吧移动网关打不开具体帖子。
 */
export function buildCommentShareUrl(tid: number, pid: number, parentPid: number = 0): string {
  if (!Number.isSafeInteger(tid) || tid <= 0) { return ''; }
  if (!Number.isSafeInteger(pid) || pid <= 0) {
    return buildThreadShareUrl(tid);
  }
  if (parentPid > 0) {
    if (!Number.isSafeInteger(parentPid)) { return ''; }
    return `https://tieba.baidu.com/p/${tid}?share=9105&fr=sharewise&post_id=${parentPid}&spid=${pid}&share_from=comment`;
  }
  return `https://tieba.baidu.com/p/${tid}?share=9105&fr=sharewise&post_id=${pid}&share_from=comment`;
}

/** 贴吧标准分享链接，与 ExternalLinkRouter `/f?kw=...` 回流规则一致。 */
export function buildForumShareUrl(forumName: string): string {
  const clean: string = collapseSpaces(forumName);
  if (clean.length === 0) { return ''; }
  return `https://tieba.baidu.com/f?kw=${encodeURIComponent(clean)}`;
}

/** 用户主页标准分享链接，优先携带 portrait，否则回落 uid。 */
export function buildUserShareUrl(uid: number, portrait: string): string {
  const token: string = profilePortrait(portrait);
  if (token.length >= 6 && token.length <= 128 && !/^\d+$/.test(token)) {
    return `https://tieba.baidu.com/home/main?id=${encodeURIComponent(token)}`;
  }
  if (Number.isSafeInteger(uid) && uid > 0) {
    return `https://tieba.baidu.com/home/main?uid=${uid}`;
  }
  return '';
}

/** 热议话题标准分享链接，与 ExternalLinkRouter `/hottopic/...?topic_id=...` 回流规则一致。 */
export function buildHotTopicShareUrl(topicId: number, topicName: string): string {
  if (!Number.isSafeInteger(topicId) || topicId <= 0) { return ''; }
  const name: string = collapseSpaces(topicName);
  const query: string = name.length > 0
    ? `topic_id=${topicId}&topic_name=${encodeURIComponent(name)}`
    : `topic_id=${topicId}`;
  return `https://tieba.baidu.com/hottopic/browse/hottopic?${query}`;
}

export function formatForumShareTitle(forumName: string): string {
  const clean: string = collapseSpaces(forumName);
  if (clean.length === 0) { return '百度贴吧'; }
  return clean.endsWith('吧') ? clean : `${clean}吧`;
}

export function formatShareTitle(rawTitle: string, fallback: string): string {
  const clean: string = collapseSpaces(rawTitle);
  if (clean.length === 0) { return fallback; }
  return truncateText(clean, MAX_SHARE_TITLE_LENGTH);
}

/** 将来源吧名、作者、正文摘要等拼合为单行卡片说明，自动去重与收敛长度。 */
export function formatShareDescription(parts: string[], maxLength: number = MAX_SHARE_DESCRIPTION_LENGTH): string {
  const kept: string[] = [];
  for (let i = 0; i < parts.length; i++) {
    const clean: string = collapseSpaces(parts[i]);
    if (clean.length === 0) { continue; }
    let duplicate: boolean = false;
    for (let j = 0; j < kept.length; j++) {
      if (kept[j] === clean) {
        duplicate = true;
        break;
      }
    }
    if (!duplicate) {
      kept.push(clean);
    }
  }
  if (kept.length === 0) { return ''; }
  return truncateText(kept.join(' · '), maxLength);
}

/** 构造可直接粘贴发送的纯文本分享文案（标题 + 可选摘要 + 链接）。 */
export function formatCopyShareText(title: string, url: string, description: string = ''): string {
  const cleanUrl: string = url.trim();
  if (cleanUrl.length === 0) { return ''; }
  const cleanTitle: string = collapseSpaces(title);
  const cleanDesc: string = collapseSpaces(description);
  const lines: string[] = [];
  if (cleanTitle.length > 0) {
    lines.push(cleanTitle);
  }
  if (cleanDesc.length > 0 && cleanDesc !== cleanTitle) {
    lines.push(cleanDesc);
  }
  lines.push(cleanUrl);
  return lines.join('\n');
}

/** 规范化分享卡片正文：保留段落换行、收敛连续空行，并在超长时截断。 */
export function formatCardBody(rawBody: string, maxLength: number = MAX_CARD_BODY_LENGTH): [string, boolean] {
  const normalized: string = stripBidiControls(rawBody)
    .replace(/\r\n/g, '\n')
    .replace(/\n{3,}/g, '\n\n')
    .trim();
  if (normalized.length <= maxLength) {
    return [normalized, false];
  }
  return [`${normalized.substring(0, Math.max(1, maxLength - 1)).trimEnd()}…`, true];
}
