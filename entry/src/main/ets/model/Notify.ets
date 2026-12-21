/** 回复和提及通知的解析、去重与分页信息。接口无权访问或读取失败时不生成空成功结果。 */
import { ProtoReader, WireType } from '../proto/ProtoWire';
import { portraitUrl } from './ThreadDetail';

export type NotifyKind = 'reply' | 'agree' | 'at';

/**
 * 游标：reply 用页码（pn 从 1 起、翻页 +1），agree 用上一批最后一条的 id。
 * 用一个类统一承载，VM 与页面不感知两种分页方式的差异。
 */
export class NotifyCursor {
  page: number = 1;
  agreeId: number = 0;
}

export class NotifyResult {
  /** JSON @我服务端返回的当前页；缺失为 0，不伪造。 */
  page: number = 0;
  /** 0 = 成功；-1 = 解析失败（**不能伪装成"没有通知"**） */
  code: number = -1;
  message: string = '';
  items: NotifyItem[] = [];

  hasMore: boolean = false;
  /** agree：游标（最后一条的 id；0 = 无） */
  nextAgreeId: number = 0;
  agreeHasMore: boolean = false;
}

/** 通知中不同角色的身份；缺少名称时保持空，不把动作人冒充原帖作者。 */
export class NotifyAuthor {
  userIdText: string = '';
  userId: number = 0;
  userName: string = '';
  nameShow: string = '';
  portrait: string = '';
  avatar: string = '';
  displayName(): string { return this.nameShow || this.userName; }
}

/** 一条通知（两类 kind 的展示并集；不用的字段保持空值，页面按 kind 取用） */
export class NotifyItem {
  /** 点赞记录标识，仅用于去重和翻页，不能当作楼层 ID。 */
  agreeIdText: string = '';
  deleted: boolean = false;
  threadAuthor: NotifyAuthor = new NotifyAuthor();
  quoteAuthor: NotifyAuthor = new NotifyAuthor();
  postAuthor: NotifyAuthor = new NotifyAuthor();
  hasPost: boolean = false;
  /** @我 JSON 的精确 ID；超出当前 number 导航范围时仍保留且禁止舍入跳转。 */
  threadIdText: string = '';
  postIdText: string = '';
  userIdText: string = '';
  kind: NotifyKind = 'reply';
  userId: number = 0;
  userName: string = '';
  nameShow: string = '';
  portrait: string = '';
  avatar: string = '';
  threadId: number = 0;
  postId: number = 0;
  /** 帖子标题（回复我=被回复的帖；赞我=被赞的帖/楼） */
  title: string = '';
  forumId: number = 0;
  forumName: string = '';
  /** 吧头像完整地址；接口不直接下发，由 NotifyVM 按吧名/fid 懒解析补上 */
  forumAvatar: string = '';
  /** 当前层级引用对象（被赞或被回复的那一层）：是否为主帖（false = 楼层/楼中楼） */
  targetIsThread: boolean = false;
  /** 当前层级引用对象是否为楼中楼子回复（点赞需传 SUB_POST + targetParentPid） */
  targetIsSubPost: boolean = false;
  /** 当前层级引用对象的定位 pid（主帖为首楼 pid，楼层/楼中楼为对应 pid） */
  targetPid: number = 0;
  /** 当引用对象为楼中楼时，其所属父楼层 pid */
  targetParentPid: number = 0;
  /** 当前层级引用对象作者（后台补齐后优先使用，缺失时页面回退到 quoteAuthor/postAuthor/threadAuthor） */
  targetAuthor: NotifyAuthor = new NotifyAuthor();
  /** 当前层级引用对象的点赞数（-1 表示尚未取到）与点赞态 */
  targetAgreeCount: number = -1;
  targetHasAgree: boolean = false;
  /** 当前层级上下文是否已由 VM 补齐 */
  contextLoaded: boolean = false;
  /** 对方说的话：回复=回复内容；赞=被赞的正文片段（quote/content 里取） */
  excerpt: string = '';
  /** 被回复对象说的话（回复我才有：你当时写的内容） */
  quoteContent: string = '';
  /** 楼层标记：1 = 楼中楼回复（决定详情定位方式） */
  isFloor: number = 0;
  /** 秒级时间戳（模型统一乘 1000 存毫秒） */
  timeMs: number = 0;

  key(): string {
    if (this.kind === 'agree' && this.agreeIdText.length > 0) { return `agree-${this.agreeIdText}`; }
    return `${this.kind}-${this.threadIdText || this.threadId}-${this.postIdText || this.postId}-${this.userIdText || this.userId}-${this.timeMs}`;
  }

  displayName(): string {
    if (this.nameShow.length > 0) { return this.nameShow; }
    if (this.userName.length > 0) { return this.userName; }
    return '贴吧用户';
  }

  /** 部分历史通知正文自带“回复 昵称：”前缀，保留服务端文本，避免重复拼接。 */
  replyText(fallbackName: string): string {
    if (this.excerpt.length === 0) { return '回复了你'; }
    if (/^回复\s*[^：:\r\n]{1,256}[：:]/.test(this.excerpt)) { return this.excerpt; }
    return `回复 ${this.quoteAuthor.displayName() || fallbackName || '我'}：${this.excerpt}`;
  }

  /**
   * 卡片正文展示用回复文本：顶部动作栏已标明「回复了你的评论 / 评论了你的帖子」，
   * 若服务端前缀指向的正是当前用户（或被回复的自己），剥离重复称呼以突出对方说的话；
   * 若指向第三方，保留原前缀以免丢掉对话对象。
   */
  replyBodyText(ownName: string): string {
    const raw: string = this.excerpt.trim();
    if (raw.length === 0) { return ''; }
    const matched: RegExpMatchArray | null = raw.match(/^回复\s*([^：:\r\n]{1,256})[：:]\s*([\s\S]*)$/);
    if (matched === null) { return raw; }
    const targetName: string = matched[1].trim();
    const rest: string = matched[2].trim();
    if (rest.length === 0) { return raw; }
    const quoted: string = this.quoteAuthor.displayName().trim();
    const selfName: string = ownName.trim();
    if ((selfName.length > 0 && targetName === selfName) ||
      (quoted.length > 0 && targetName === quoted && (selfName.length === 0 || quoted === selfName))) {
      return rest;
    }
    return raw;
  }

  /** 页面主文案（不编造：各字段有什么画什么） */
  headline(): string {
    if (this.kind === 'at') { return this.title.length > 0 ? this.title : '提到了你'; }
    if (this.kind === 'reply') {
      return this.title.length > 0 ? this.title : '回复了你的帖子';
    }
    return this.title.length > 0 ? this.title : '赞了你的内容';
  }
}

/** 保留精确 ID；现有 number 路由不能安全表示的值保持 0，页面禁止舍入跳转。 */
function safeId(value: string): number {
  const parsed: number = Number(value);
  return Number.isSafeInteger(parsed) && parsed > 0 ? parsed : 0;
}

/** 读 `Error`：errorno=1、errmsg=2、usermsg=3（优先展示非空 usermsg） */
function readError(reader: ProtoReader, out: NotifyResult): void {
  let message: string = '';
  while (reader.hasMore()) {
    const tag: number = reader.readTag();
    if (tag === 1 && reader.wireType === WireType.VARINT) {
      out.code = reader.readInt32();
    } else if ((tag === 2 || tag === 3) && reader.wireType === WireType.LENGTH_DELIMITED) {
      const text: string = reader.readString();
      if (text.length > 0 && (tag === 3 || message.length === 0)) { message = text; }
    } else {
      reader.skipField();
    }
  }
  out.message = message;
}

/** 读 `User` 的展示三件套：id=2(int64)、name=3、name_show=4、portrait=5 */
function readAuthor(reader: ProtoReader): NotifyAuthor {
  const item: NotifyAuthor = new NotifyAuthor();
  while (reader.hasMore()) {
    const tag: number = reader.readTag();
    if (tag === 2 && reader.wireType === WireType.VARINT) {
      item.userIdText = reader.readInt64().toString();
      item.userId = safeId(item.userIdText);
    } else if (tag === 3 && reader.wireType === WireType.LENGTH_DELIMITED) {
      item.userName = reader.readString();
    } else if (tag === 4 && reader.wireType === WireType.LENGTH_DELIMITED) {
      item.nameShow = reader.readString();
    } else if (tag === 5 && reader.wireType === WireType.LENGTH_DELIMITED) {
      item.portrait = reader.readString();
      item.avatar = portraitUrl(item.portrait);
    } else {
      reader.skipField();
    }
  }
  return item;
}

function readUser(reader: ProtoReader, item: NotifyItem): void {
  const author: NotifyAuthor = readAuthor(reader);
  item.userIdText = author.userIdText; item.userId = author.userId;
  item.userName = author.userName; item.nameShow = author.nameShow;
  item.portrait = author.portrait; item.avatar = author.avatar;
}

/**
 * 读一条 `ReplyList`（字段号见 `proto/ReplyMe/ReplyList.proto`；探针已逐字段核对）。
 * 只取展示需要的字段；`thread_id`/`post_id`/`quote_pid` 都是 uint64，**按 64 位读**。
 */
function readReplyItem(reader: ProtoReader): NotifyItem {
  const item: NotifyItem = new NotifyItem();
  item.kind = 'reply';
  let hideForum: boolean = false;
  while (reader.hasMore()) {
    const tag: number = reader.readTag();
    if (tag === 1 && reader.wireType === WireType.VARINT) {
      item.threadIdText = reader.readInt64().toString();
      item.threadId = safeId(item.threadIdText);
    } else if (tag === 2 && reader.wireType === WireType.VARINT) {
      item.postIdText = reader.readInt64().toString();
      item.postId = safeId(item.postIdText);
    } else if (tag === 3 && reader.wireType === WireType.VARINT) {
      item.timeMs = reader.readInt32() * 1000;
    } else if (tag === 4 && reader.wireType === WireType.LENGTH_DELIMITED) {
      item.title = reader.readString();
    } else if (tag === 5 && reader.wireType === WireType.LENGTH_DELIMITED) {
      item.forumName = reader.readString();
    } else if (tag === 6 && reader.wireType === WireType.LENGTH_DELIMITED) {
      item.excerpt = reader.readString();
    } else if (tag === 7 && reader.wireType === WireType.VARINT) {
      item.isFloor = reader.readInt32();
    } else if (tag === 8 && reader.wireType === WireType.LENGTH_DELIMITED) {
      item.quoteContent = reader.readString();
    } else if (tag === 9 && reader.wireType === WireType.LENGTH_DELIMITED) {
      readUser(reader.readMessageView(), item);
    } else if (tag === 15 && reader.wireType === WireType.LENGTH_DELIMITED) {
      item.quoteAuthor = readAuthor(reader.readMessageView());
    } else if (tag === 25 && reader.wireType === WireType.LENGTH_DELIMITED) {
      item.threadAuthor = readAuthor(reader.readMessageView());
    } else if (tag === 19 && reader.wireType === WireType.VARINT) {
      hideForum = reader.readInt32() === 1;
    } else if (tag === 32 && reader.wireType === WireType.VARINT) {
      item.deleted = reader.readInt32() === 1;
    } else {
      reader.skipField();
    }
  }
  if (hideForum) { item.forumName = ''; }
  item.targetIsThread = item.quoteContent.trim().length === 0;
  return item;
}

/** 读 `DataRes{ page=1, reply_list=2 }` */
function readReplyData(reader: ProtoReader, out: NotifyResult): void {
  while (reader.hasMore()) {
    const tag: number = reader.readTag();
    if (tag === 1 && reader.wireType === WireType.LENGTH_DELIMITED) {

      const page: ProtoReader = reader.readMessageView();
      while (page.hasMore()) {
        const f: number = page.readTag();
        if (f === 6 && page.wireType === WireType.VARINT) {
          out.hasMore = page.readInt32() === 1;
        } else {
          page.skipField();
        }
      }
    } else if (tag === 2 && reader.wireType === WireType.LENGTH_DELIMITED) {
      out.items.push(readReplyItem(reader.readMessageView()));
    } else {
      reader.skipField();
    }
  }
}

/**
 * 读一条 `AgreeList`（字段号见 `proto/AgreeList.proto`；探针实测条目形如
 * `f1(ThreadInfo) f4(time) f5(is_del) f6(type) f7(id) f8(agreeer) f9(Post) f12`）。
 * `id=7` 是**游标**；被赞内容在 `thread_info`（主题帖被赞）或 `post_info`（楼层被赞）里。
 */
function readAgreeItem(reader: ProtoReader): NotifyItem {
  const item: NotifyItem = new NotifyItem();
  item.kind = 'agree';
  let actionTime: number = 0;
  let threadFirstPid: number = 0;
  let threadAgreeNum: number = -1;
  while (reader.hasMore()) {
    const tag: number = reader.readTag();
    if (tag === 1 && reader.wireType === WireType.LENGTH_DELIMITED) {
      const thread: ProtoReader = reader.readMessageView();
      let fallbackId: string = '';
      while (thread.hasMore()) {
        const f: number = thread.readTag();
        if (f === 1 && thread.wireType === WireType.VARINT) {
          fallbackId = thread.readInt64().toString();
        } else if (f === 2 && thread.wireType === WireType.VARINT) {
          item.threadIdText = thread.readInt64().toString();
          item.threadId = safeId(item.threadIdText);
        } else if (f === 3 && thread.wireType === WireType.LENGTH_DELIMITED) {
          item.title = thread.readString();
        } else if (f === 18 && thread.wireType === WireType.LENGTH_DELIMITED) {
          item.threadAuthor = readAuthor(thread.readMessageView());
        } else if (f === 27 && thread.wireType === WireType.VARINT) {
          item.forumId = safeId(thread.readInt64().toString());
        } else if (f === 28 && thread.wireType === WireType.LENGTH_DELIMITED) {
          item.forumName = thread.readString();
        } else if (f === 45 && thread.wireType === WireType.VARINT) {
          item.timeMs = thread.readInt32() * 1000;
        } else if (f === 52 && thread.wireType === WireType.VARINT) {
          threadFirstPid = safeId(thread.readInt64().toString());
        } else if (f === 124 && thread.wireType === WireType.VARINT) {
          threadAgreeNum = Math.max(-1, thread.readInt32());
        } else {
          thread.skipField();
        }
      }
      // 官方 ThreadData.getTid：非零 tid 优先，否则 id；不能拿舍入后的 0 触发回退。
      if (item.threadIdText.length === 0 || item.threadIdText === '0') {
        item.threadIdText = fallbackId; item.threadId = safeId(fallbackId);
      }
    } else if (tag === 4 && reader.wireType === WireType.VARINT) {
      // 动作时间优先于发帖时间；无论是否有兜底值，都必须消费当前 varint。
      actionTime = reader.readInt32() * 1000;
    } else if (tag === 5 && reader.wireType === WireType.VARINT) {
      item.deleted = reader.readInt32() === 1;
    } else if (tag === 7 && reader.wireType === WireType.VARINT) {
      item.agreeIdText = reader.readInt64().toString();
    } else if (tag === 8 && reader.wireType === WireType.LENGTH_DELIMITED) {
      readUser(reader.readMessageView(), item);
    } else if (tag === 9 && reader.wireType === WireType.LENGTH_DELIMITED) {
      item.hasPost = true;
      const post: ProtoReader = reader.readMessageView();
      let content: string = '';
      while (post.hasMore()) {
        const f: number = post.readTag();
        if (f === 1 && post.wireType === WireType.VARINT) {
          item.postIdText = post.readInt64().toString(); item.postId = safeId(item.postIdText);
        } else if (f === 2 && post.wireType === WireType.LENGTH_DELIMITED) {
          item.excerpt = post.readString();
        } else if (f === 23 && post.wireType === WireType.LENGTH_DELIMITED) {
          item.postAuthor = readAuthor(post.readMessageView());
        } else if (f === 5 && post.wireType === WireType.LENGTH_DELIMITED) {
          const piece: ProtoReader = post.readMessageView();
          let pieceType: number = 0;
          let pieceText: string = '';
          let pieceEmojiName: string = '';
          while (piece.hasMore()) {
            const field: number = piece.readTag();
            if (field === 1 && piece.wireType === WireType.VARINT) {
              pieceType = piece.readInt32();
            } else if (field === 2 && piece.wireType === WireType.LENGTH_DELIMITED) {
              pieceText = piece.readString();
            } else if (field === 3 && piece.wireType === WireType.LENGTH_DELIMITED) {
              pieceEmojiName = piece.readString();
            } else {
              piece.skipField();
            }
          }
          if (pieceType === 3) {
            content += '[图片]';
          } else if (pieceType === 10) {
            content += '[语音]';
          } else if (pieceType === 2) {
            if (pieceText.length > 0) {
              content += pieceText;
            } else if (pieceEmojiName.length > 0) {
              content += pieceEmojiName.startsWith('#(')
                ? pieceEmojiName
                : (pieceEmojiName.startsWith('(') ? `#${pieceEmojiName}` : `#(${pieceEmojiName})`);
            }
          } else if (pieceText.length > 0) {
            content += pieceText;
          }
        } else {
          post.skipField();
        }
      }
      if (content.length > 0) { item.excerpt = content; }
    } else {
      reader.skipField();
    }
  }
  if (actionTime > 0) { item.timeMs = actionTime; }
  item.targetIsThread = !item.hasPost;
  if (item.hasPost) {
    item.targetPid = item.postId;
  } else {
    item.targetPid = threadFirstPid;
    item.targetAgreeCount = threadAgreeNum;
  }
  return item;
}

/** 读 `AgreeMe DataRes{ has_more=1, agree_list=2 }` */
function readAgreeData(reader: ProtoReader, out: NotifyResult): void {
  while (reader.hasMore()) {
    const tag: number = reader.readTag();
    if (tag === 1 && reader.wireType === WireType.VARINT) {
      out.agreeHasMore = reader.readInt32() === 1;
    } else if (tag === 2 && reader.wireType === WireType.LENGTH_DELIMITED) {
      out.items.push(readAgreeItem(reader.readMessageView()));
    } else {
      reader.skipField();
    }
  }
}

/**
 * 解析 replyme（`ReplyMeResIdl{ error=1, data=2 }`）。
 * 解析失败回 `code = -1`，由调用方按业务错误如实提示。
 */
export function parseNotifyReply(bytes: Uint8Array): NotifyResult {
  const out: NotifyResult = new NotifyResult();
  let dataSeen: boolean = false;
  try {
    const root: ProtoReader = new ProtoReader(bytes);
    while (root.hasMore()) {
      const field: number = root.readTag();
      if (field === 1 && root.wireType === WireType.LENGTH_DELIMITED) {
        readError(root.readMessageView(), out);
      } else if (field === 2 && root.wireType === WireType.LENGTH_DELIMITED) {
        dataSeen = true;
        readReplyData(root.readMessageView(), out);
      } else {
        root.skipField();
      }
    }
  } catch (err) {
    return new NotifyResult();
  }
  if (out.code !== 0 || !dataSeen) {
    if (out.code === 0) { out.code = -1; out.message = '通知响应缺少数据'; }
    out.items = []; out.hasMore = false; out.agreeHasMore = false; out.nextAgreeId = 0;
  }
  return out;
}

/**
 * 解析 agreeme（`AgreeMeResIdl{ error=1, data=2 }`）。
 * 返回的 `nextAgreeId` 是下一页游标（最后一条的 `AgreeList.id`）。
 */
export function parseNotifyAgree(bytes: Uint8Array): NotifyResult {
  const out: NotifyResult = new NotifyResult();
  let dataSeen: boolean = false;
  try {
    const root: ProtoReader = new ProtoReader(bytes);
    while (root.hasMore()) {
      const field: number = root.readTag();
      if (field === 1 && root.wireType === WireType.LENGTH_DELIMITED) {
        readError(root.readMessageView(), out);
      } else if (field === 2 && root.wireType === WireType.LENGTH_DELIMITED) {
        dataSeen = true;
        readAgreeData(root.readMessageView(), out);
      } else {
        root.skipField();
      }
    }
  } catch (err) {
    return new NotifyResult();
  }
  // 仅使用末条真实游标，不回退到较早记录或舍入 64 位值。
  if (out.items.length > 0) {
    out.nextAgreeId = safeId(out.items[out.items.length - 1].agreeIdText);
    if (out.agreeHasMore && out.nextAgreeId === 0) {
      out.code = -1; out.message = '点赞通知分页标识无效或超出支持范围';
    }
  }
  if (out.code !== 0 || !dataSeen) {
    if (out.code === 0) { out.code = -1; out.message = '通知响应缺少数据'; }
    out.items = []; out.hasMore = false; out.agreeHasMore = false; out.nextAgreeId = 0;
  }
  return out;
}
