import {
  ContentKind, ContentPiece, PostItem, SubPostItem, UserBrief, emojiImageUrl, emojiTokenFromUrl, stripBidiControls
} from './ThreadDetail';
import { buildCommentShareUrl, buildThreadShareUrl } from './SharePayload';

/** 长按与页面级动作面板的真实目标；主楼标记 isMainPost，楼中楼保留所属一级评论 ID。 */
export class CommentTarget {
  tid: number = 0;
  pid: number = 0;
  parentPid: number = 0;
  floor: number = 0;
  isMainPost: boolean = false;
  isThreadAuthor: boolean = false;
  title: string = '';
  author: UserBrief = new UserBrief();
  contents: ContentPiece[] = [];
  replyToName: string = '';
}

export function mainPostCommentTarget(post: PostItem, tid: number, title: string): CommentTarget {
  const target: CommentTarget = new CommentTarget();
  target.tid = tid;
  target.pid = post.pid;
  target.floor = post.floor > 0 ? post.floor : 1;
  target.isMainPost = true;
  target.isThreadAuthor = true;
  target.title = title.length > 0 ? title : post.title;
  target.author = post.author;
  target.contents = post.contents;
  return target;
}

export function postCommentTarget(post: PostItem, tid: number, title: string,
  isThreadAuthor: boolean = false): CommentTarget {
  const target: CommentTarget = new CommentTarget();
  target.tid = tid;
  target.pid = post.pid;
  target.floor = post.floor;
  target.isThreadAuthor = isThreadAuthor;
  target.title = title;
  target.author = post.author;
  target.contents = post.contents;
  return target;
}

export function subCommentTarget(sub: SubPostItem, tid: number, parentPid: number,
  title: string): CommentTarget {
  const target: CommentTarget = new CommentTarget();
  target.tid = tid;
  target.pid = sub.pid;
  target.parentPid = parentPid;
  target.isThreadAuthor = sub.isThreadAuthor;
  target.title = title;
  target.author = sub.author;
  target.contents = sub.contents;
  target.replyToName = sub.replyToName;
  return target;
}

function isRawEmojiCode(value: string): boolean {
  return /^(?:image_emoticon\d*|shoubai_emoji_face_\d*)$/i.test(value);
}

/** 表情还原为贴吧原生 `#(名称)`；缺名时反查内置映射，绝不泄漏原始编码。 */
export function emojiCopyToken(piece: ContentPiece): string {
  const name: string = stripBidiControls(piece.emojiName).trim();
  if (name.length > 0 && !isRawEmojiCode(name)) {
    if (/^#\([^()\r\n]+\)$/.test(name)) { return name; }
    if (/^\([^()\r\n]+\)$/.test(name)) { return `#${name}`; }
    return `#(${name})`;
  }
  const fromUrl: string = piece.emojiUrl.length > 0 ? emojiTokenFromUrl(piece.emojiUrl) : '';
  if (fromUrl.length > 0) { return fromUrl; }
  const raw: string = stripBidiControls(piece.text).trim();
  if (raw.length > 0) {
    const fromCode: string = emojiTokenFromUrl(emojiImageUrl(raw));
    if (fromCode.length > 0) { return fromCode; }
    if (!isRawEmojiCode(raw)) {
      if (/^#\([^()\r\n]+\)$/.test(raw)) { return raw; }
      return `#(${raw})`;
    }
  }
  return '[表情]';
}

export function commentText(target: CommentTarget, includeTitle: boolean = false): string {
  let body: string = '';
  let pendingBreak: boolean = false;
  let hasInlineReplyTarget: boolean = false;
  for (const piece of target.contents) {
    if (piece.kind === ContentKind.IMAGE) {
      if (body.trim().length > 0) { pendingBreak = true; }
      continue;
    }
    let chunk: string = '';
    if (piece.kind === ContentKind.EMOJI) {
      chunk = emojiCopyToken(piece);
    } else if (piece.kind === ContentKind.LINK) {
      const label: string = stripBidiControls(piece.text);
      const url: string = stripBidiControls(piece.link);
      chunk = url.length > 0 && label !== url ? (label.length > 0 ? `${label} (${url})` : url) : label;
    } else if (piece.kind === ContentKind.VOICE) {
      const voiceLabel: string = stripBidiControls(piece.text).trim();
      chunk = voiceLabel.length > 0 ? voiceLabel : '[语音]';
    } else if (piece.kind === ContentKind.REPLY_TARGET) {
      hasInlineReplyTarget = true;
      chunk = stripBidiControls(piece.text);
    } else {
      chunk = stripBidiControls(piece.text);
    }
    if (chunk.length === 0) { continue; }
    if (pendingBreak) {
      if (body.length > 0 && !body.endsWith('\n') && !chunk.startsWith('\n')) { body += '\n'; }
      pendingBreak = false;
    }
    body += chunk;
  }
  body = body.trim();
  const replyName: string = stripBidiControls(target.replyToName).trim();
  if (replyName.length > 0 && body.length > 0 && !hasInlineReplyTarget &&
    !body.startsWith(`回复 ${replyName}`)) {
    body = `回复 ${replyName}：${body}`;
  }
  if (includeTitle && target.isMainPost) {
    const title: string = stripBidiControls(target.title).trim();
    if (title.length > 0 && body.length > 0) { return `${title}\n\n${body}`; }
    if (title.length > 0) { return title; }
  }
  return body;
}

export function commentPreviewSummary(target: CommentTarget): string {
  return commentText(target, target.isMainPost).replace(/\s+/g, ' ').trim();
}

export function commentLink(target: CommentTarget): string {
  if (!Number.isSafeInteger(target.tid) || target.tid <= 0) { return ''; }
  if (target.isMainPost) {
    return `https://tieba.baidu.com/p/${target.tid}`;
  }
  if (!Number.isSafeInteger(target.pid) || target.pid <= 0) { return ''; }
  if (target.parentPid > 0) {
    if (!Number.isSafeInteger(target.parentPid)) { return ''; }
    return `https://tieba.baidu.com/p/${target.tid}?pid=${target.parentPid}&cid=${target.pid}#${target.pid}`;
  }
  return `https://tieba.baidu.com/p/${target.tid}?pid=${target.pid}#${target.pid}`;
}

/** 面向外部分享、复制与二维码的评论/主帖链接，避免老 PC `#pid` 锚点在移动端失效。 */
export function commentShareLink(target: CommentTarget): string {
  if (!Number.isSafeInteger(target.tid) || target.tid <= 0) { return ''; }
  if (target.isMainPost) {
    return buildThreadShareUrl(target.tid);
  }
  if (!Number.isSafeInteger(target.pid) || target.pid <= 0) { return ''; }
  return buildCommentShareUrl(target.tid, target.pid, target.parentPid);
}
