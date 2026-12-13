/**
 * 「我的点赞」领域模型：服务端 JSON（`c/u/feed/userAgree_pc`）→ 只保留界面真正要用的字段。
 *
 * 与 `model/ThreadList.ets` 的分工相同：那边照抄服务端字段的结构留在 Raw* 接口里，
 * 这里给出确定值，UI 层不必写 `?? 0`。
 *
 * 协议事实（2026-12-09 真机探针 + HAR，见 evidence/2026-12-09-likes-probe/）：
 *   - 只在 HTTP 200 且 `error_code === 0` 且带 `data` 时才是成功；未登录回 `error_code=1` 且无 data；
 *   - 列表项是帖子卡（thread_list），**不是** 用户卡；
 *   - 条目 `tab_id` 是吧内分区 ID，与楼层/回复无关，这里不解析；
 *   - 是否「赞过的回复」只看 `top_agree_post` 是否存在，被赞回复的 pid 取 `top_agree_post.id`。
 */

import { wireString } from './Wire';

/** 点赞筛选：0 全部、1 主贴、2 回贴 */
export const LIKED_TAB_ALL: number = 0;
export const LIKED_TAB_THREAD: number = 1;
export const LIKED_TAB_REPLY: number = 2;
/** 服务端单页条数（HAR 与探针都是 20） */
export const LIKED_PAGE_SIZE: number = 20;
/** 未登录/登录态失效：HTTP 200 + error_code=1 + 无 data */
export const LIKED_ERROR_AUTH: number = 1;
/** 本地解析失败伪码，与服务端错误码区间分开 */
export const LIKED_ERROR_PARSE: number = -1;

/** 一条被赞回复（top_agree_post） */
export class MyLikedReply {
  /** 回复的 pid（12 位量级），不是楼层号 */
  id: string = '';
  timeMs: number = 0;
  authorId: string = '';
  authorName: string = '';
  authorPortrait: string = '';
  /** 拼好的回复作者头像地址（统一 HTTPS） */
  authorAvatar: string = '';
  agreeCount: number = 0;
  /** 回贴独立点赞态，来自 top_agree_post.agree.has_agree */
  hasAgree: boolean = false;
  /** 回复正文摘要（content 数组拼成纯文本） */
  summary: string = '';
}

/** 一条「赞过的帖子」；`topAgree` 非空表示赞的是该帖下的回复 */
export class MyLikedThread {
  tid: string = '';
  fid: string = '';
  firstPostId: string = '';
  title: string = '';
  forumName: string = '';
  /** 吧头像地址（来自 forum_info.avatar，缺失为空串，统一 HTTPS） */
  forumAvatar: string = '';
  authorId: string = '';
  authorName: string = '';
  /** portrait 原始 hash（服务端原值，完整保留） */
  authorPortrait: string = '';
  /** 拼好的头像地址，与帖子列表的 authorAvatar 同口径 */
  authorAvatar: string = '';
  replyCount: number = 0;
  replyNum: number = 0;
  viewCount: number = 0;
  shareCount: number = 0;
  shareNum: number = 0;
  /** 帖子的总赞数（agree.agree_num，缺失退回 agree_num） */
  agreeCount: number = 0;
  /** 主贴独立点赞态，来自 agree.has_agree */
  hasAgree: boolean = false;
  postedMs: number = 0;
  lastTimeMs: number = 0;
  summary: string = '';
  /** 正文图（media 里 type=3 的项，src/big/origin 依次兜底） */
  images: string[] = [];
  coverImage: string = '';
  /** 服务端把推广帖塞进同一列表（is_tiebaplus_ad 为 "1"/1） */
  isAd: boolean = false;
  isDeleted: boolean = false;
  topAgree: MyLikedReply | null = null;
  /** 稳定去重键：同一帖既赞主贴又赞回贴时不会互相吞掉 */
  key: string = '';
}

/** 一页结果（解析层，不含传输信息） */
export class MyLikedPage {
  ok: boolean = false;
  errorCode: number = 0;
  errorMessage: string = '';
  items: MyLikedThread[] = [];
  hasMore: boolean = false;
}

/** 纯数据：签名前的参数对（顺序即签名顺序，按 key 字典序） */
export class MyLikedQueryParam {
  key: string = '';
  value: string = '';

  constructor(key: string, value: string) {
    this.key = key;
    this.value = value;
  }
}

/**
 * 签名参数：只放业务参数，不要塞 sign 本身。
 * 官方 HAR 的排序是 key 字典序（`_client_type, pn, rn, subapp_type, tab_id`），与 `WebPcSign.sign` 内部排序一致。
 */
export function myLikedQueryParams(tab: number, pn: number): MyLikedQueryParam[] {
  return [
    new MyLikedQueryParam('_client_type', '20'),
    new MyLikedQueryParam('pn', String(pn)),
    new MyLikedQueryParam('rn', String(LIKED_PAGE_SIZE)),
    new MyLikedQueryParam('subapp_type', 'pc'),
    new MyLikedQueryParam('tab_id', String(tab))
  ];
}

/** 去重键：主贴为 `tid:0`，回贴为 `tid:<pid>` */
export function myLikedKey(tid: string, topAgreeId: string): string {
  return `${tid}:${topAgreeId.length > 0 ? topAgreeId : '0'}`;
}

function numOf(value: number | string | undefined): number {
  if (typeof value === 'number') {
    return Number.isFinite(value) ? value : 0;
  }
  if (typeof value === 'string' && value.length > 0) {
    const parsed: number = Number(value);
    return Number.isFinite(parsed) ? parsed : 0;
  }
  return 0;
}

/** 64 位 ID 一律进模型即 string，避免下游再被 number 精度或类型判断绕进去。 */
function idOf(value: number | string | undefined): string {
  if (value === undefined || value === null) {
    return '';
  }
  if (typeof value === 'number') {
    // 实测这些 ID 都在 11~12 位、2^53 以内；超界时 String() 会写科学计数，届时以服务端字符串形态为准
    return String(value);
  }
  return String(value).trim();
}

/** 内容数组拼纯文本；复用 model/Wire 的 wireString，与服务端字段缺失的兜底口径一致。 */
/**
 * 片段数组拼纯文本。与 ThreadList.joinAbstract 同口径（取片段 text），并额外兜住「元素直接是字符串」的形态：
 * 实测服务端下发的是 [{type,text}]，但一旦给成 string[]，只取 item.text 会让整段摘要退化成空串。
 */
function joinContent(items: Array<RawLikedText | string> | undefined): string {
  if (items === undefined || !Array.isArray(items)) {
    return '';
  }
  let text: string = '';
  for (let i = 0; i < items.length; i++) {
    const item: RawLikedText | string = items[i];
    if (item === undefined || item === null) {
      continue;
    }
    if (typeof item === 'string') {
      text += item;
    } else {
      text += wireString(item.text);
    }
  }
  return text;
}

function boolOf(value: number | string | boolean | undefined): boolean {
  if (typeof value === 'boolean') {
    return value;
  }
  return numOf(value) === 1;
}

/** 统一将 http:// 转为 https://，避免明文图片加载失败 */
export function toHttpsUrl(url: string): string {
  const trimmed: string = url.trim();
  if (trimmed.startsWith('http://')) {
    return 'https://' + trimmed.substring(7);
  }
  return trimmed;
}

/** 头像地址拼接，与 ThreadList.listPortraitUrl 同口径（portrait 是服务端给的标识，不是完整 URL）。 */
function portraitUrl(portrait: string): string {
  return portrait.length === 0 ? '' : toHttpsUrl(`https://himg.bdimg.com/sys/portrait/item/${portrait}`);
}

/** 正文图：只收 media 里 type=3 的项，src/big/origin 依次兜底（同 ThreadList 的取图优先级）。 */
function parseImages(items: RawLikedMedia[] | undefined): string[] {
  const images: string[] = [];
  if (items === undefined || !Array.isArray(items)) {
    return images;
  }
  for (let i = 0; i < items.length; i++) {
    const pic: RawLikedMedia = items[i];
    if (pic === undefined || pic === null || numOf(pic.type) !== 3) {
      continue;
    }
    const high: string = wireString(pic.src_pic);
    const thumb: string = wireString(pic.big_pic);
    const origin: string = wireString(pic.origin_pic);
    const url: string = toHttpsUrl(high || thumb || origin);
    if (url.length > 0) {
      images.push(url);
    }
  }
  return images;
}

/**
 * error_code 必须显式排除 undefined/null/空串：Number(null) 与 Number('') 都是 0，
 * 直接转数字会把「根本没给错误码」的响应误判成成功。
 */
function errorCodeOf(value: number | string | undefined | null): number {
  if (value === undefined || value === null || value === '') {
    return Number.NaN;
  }
  const parsed: number = Number(value);
  return Number.isFinite(parsed) ? parsed : Number.NaN;
}

interface RawLikedText {
  type?: number | string;
  text?: string;
}

interface RawLikedMedia {
  type?: number | string;
  big_pic?: string;
  src_pic?: string;
  origin_pic?: string;
  width?: number | string;
  height?: number | string;
  is_long_pic?: number | string;
}

interface RawLikedAgree {
  agree_num?: number | string;
  agree_type?: number | string;
  has_agree?: number | string | boolean;
}

interface RawLikedForumInfo {
  avatar?: string;
}

interface RawLikedUser {
  id?: number | string;
  name?: string;
  name_show?: string;
  portrait?: string;
}

interface RawLikedTopPost {
  id?: number | string;
  time?: number | string;
  content?: Array<RawLikedText | string>;
  author?: RawLikedUser;
  agree?: RawLikedAgree;
}

interface RawLikedThread {
  id?: number | string;
  tid?: number | string;
  fid?: number | string;
  first_post_id?: number | string;
  title?: string;
  fname?: string;
  forum_info?: RawLikedForumInfo;
  author?: RawLikedUser;
  author_id?: number | string;
  reply_num?: number | string;
  view_num?: number | string;
  share_num?: number | string;
  agree_num?: number | string;
  agree?: RawLikedAgree;
  create_time?: number | string;
  last_time_int?: number | string;
  is_deleted?: number | string;
  is_tiebaplus_ad?: number | string;
  media?: RawLikedMedia[];
  rich_abstract?: Array<RawLikedText | string>;
  abstract?: Array<RawLikedText | string>;
  first_post_content?: Array<RawLikedText | string>;
  top_agree_post?: RawLikedTopPost | null;
}

interface RawLikedData {
  thread_list?: RawLikedThread[];
  has_more?: number | string;
}

interface RawLikedRoot {
  error_code?: number | string;
  data?: RawLikedData;
}

function parseReply(raw: RawLikedTopPost): MyLikedReply {
  const reply: MyLikedReply = new MyLikedReply();
  reply.id = idOf(raw.id);
  reply.timeMs = numOf(raw.time) * 1000;
  const author: RawLikedUser | undefined = raw.author;
  reply.authorId = idOf(author?.id);
  reply.authorName = wireString(author?.name_show) || wireString(author?.name);
  reply.authorPortrait = wireString(author?.portrait);
  reply.authorAvatar = portraitUrl(reply.authorPortrait);
  reply.agreeCount = numOf(raw.agree?.agree_num);
  // 「我的点赞」列表里的 top_agree_post 若服务端未下发 has_agree，默认已点赞
  reply.hasAgree = raw.agree?.has_agree !== undefined ? boolOf(raw.agree.has_agree) : true;
  reply.summary = joinContent(raw.content);
  return reply;
}

function parseThread(raw: RawLikedThread): MyLikedThread {
  const item: MyLikedThread = new MyLikedThread();
  item.tid = idOf(raw.tid).length > 0 ? idOf(raw.tid) : idOf(raw.id);
  item.fid = idOf(raw.fid);
  item.firstPostId = idOf(raw.first_post_id);
  item.title = wireString(raw.title);
  item.forumName = wireString(raw.fname);
  item.forumAvatar = toHttpsUrl(wireString(raw.forum_info?.avatar));
  const author: RawLikedUser | undefined = raw.author;
  item.authorId = idOf(raw.author_id).length > 0 ? idOf(raw.author_id) : idOf(author?.id);
  item.authorName = wireString(author?.name_show) || wireString(author?.name);
  item.authorPortrait = wireString(author?.portrait);
  item.authorAvatar = portraitUrl(item.authorPortrait);
  const replyNum: number = numOf(raw.reply_num);
  item.replyCount = replyNum;
  item.replyNum = replyNum;
  item.viewCount = numOf(raw.view_num);
  const shareNum: number = numOf(raw.share_num);
  item.shareCount = shareNum;
  item.shareNum = shareNum;
  const agreeCount: number = numOf(raw.agree?.agree_num);
  item.agreeCount = agreeCount > 0 ? agreeCount : numOf(raw.agree_num);
  const top: RawLikedTopPost | null | undefined = raw.top_agree_post;
  // 纯主贴点赞记录（无 top_agree_post）若服务端未下发 has_agree，默认已点赞
  item.hasAgree = raw.agree?.has_agree !== undefined ? boolOf(raw.agree.has_agree) : (top === undefined || top === null);
  item.postedMs = numOf(raw.create_time) * 1000;
  item.lastTimeMs = numOf(raw.last_time_int) * 1000;
  // 摘要优先级与帖子列表一致：rich_abstract（带结构）> abstract > first_post_content
  const rich: string = joinContent(raw.rich_abstract);
  const plain: string = joinContent(raw.abstract);
  item.summary = rich.length > 0 ? rich : (plain.length > 0 ? plain : joinContent(raw.first_post_content));
  item.images = parseImages(raw.media);
  item.coverImage = item.images.length > 0 ? item.images[0] : '';
  // is_tiebaplus_ad 实测是字符串 "0"/"1"，但按 number 容错
  item.isAd = numOf(raw.is_tiebaplus_ad) === 1;
  item.isDeleted = numOf(raw.is_deleted) === 1;
  if (top !== undefined && top !== null) {
    item.topAgree = parseReply(top);
  }
  item.key = myLikedKey(item.tid, item.topAgree !== null ? item.topAgree.id : '');
  return item;
}

/**
 * 解析一页响应。
 *
 * 失败判定严格按协议：`Number(error_code) !== 0` 或没有 `data` 都算失败，
 * 未登录（error_code=1 / 无 data）单独标记为 `LIKED_ERROR_AUTH`，不能被当成空列表吞掉。
 */
export function parseMyLikedPage(text: string): MyLikedPage {
  const page: MyLikedPage = new MyLikedPage();
  if (text.length === 0) {
    page.errorCode = LIKED_ERROR_PARSE;
    page.errorMessage = '响应为空';
    return page;
  }
  let root: RawLikedRoot;
  try {
    root = JSON.parse(text) as RawLikedRoot;
  } catch (err) {
    page.errorCode = LIKED_ERROR_PARSE;
    page.errorMessage = '响应不是合法 JSON';
    return page;
  }
  if (root === null || root === undefined) {
    page.errorCode = LIKED_ERROR_PARSE;
    page.errorMessage = '响应不是合法 JSON';
    return page;
  }
  const code: number = errorCodeOf(root.error_code);
  if (Number.isNaN(code)) {
    page.errorCode = LIKED_ERROR_PARSE;
    page.errorMessage = '响应缺少 error_code';
    return page;
  }
  if (code !== 0) {
    page.errorCode = code;
    page.errorMessage = code === LIKED_ERROR_AUTH ? '登录态失效（error_code=1）' : `贴吧返回错误 ${code}`;
    return page;
  }
  const data: RawLikedData | undefined = root.data;
  if (data === undefined || data === null) {
    page.errorCode = LIKED_ERROR_AUTH;
    page.errorMessage = '登录态失效（响应缺少 data）';
    return page;
  }
  const list: RawLikedThread[] | undefined = data.thread_list;
  const rawCount: number = list !== undefined && list !== null && Array.isArray(list) ? list.length : 0;
  if (list !== undefined && list !== null && Array.isArray(list)) {
    for (let i = 0; i < list.length; i++) {
      const raw: RawLikedThread = list[i];
      if (raw !== null && raw !== undefined) {
        page.items.push(parseThread(raw));
      }
    }
  }
  // 止损按**原始** thread_list 长度：将来若在解析层过滤广告项，也不会因 entries 被清空而误停续页
  page.hasMore = rawCount > 0 && numOf(data.has_more) === 1;
  page.ok = true;
  return page;
}
