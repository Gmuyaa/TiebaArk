/**
 * 官方系统消息的数据模型：聚合通知（type=8 组的 msgType=10 JSON）与展示条目。
 *
 * 边界：只解析、不改数据；所有字段宽容处理，缺键/畸形一律回退为空，不向上抛。
 * 协议依据见 docs/协议/协议证据-官方系统消息.md §6 与 §10.4（实测 16 个顶层键）。
 */

/** 聚合通知的顶层键数实测为 16，比 APK 静态类多 zan/ueg/absmsg/latest_invite_time。 */
export class ChatSysNotifyMsgData {
  fans: number = -1;
  replyme: number = -1;
  atme: number = -1;
  zan: number = -1;
  agree: number = -1;
  feed: number = -1;
  gift: number = -1;
  godfeed: number = -1;
  isInvite: number = -1;
  newInviteNum: number = -1;
  latestInviteTime: number = 0;
  /** 违规/处罚类提示（可能为字符串或对象）。 */
  uegText: string = '';
  /** 未读/摘要类提示。 */
  absMsgText: string = '';
  /** agent 类提示（官方助手）。 */
  agentText: string = '';
  /** last_content 内的系统向摘要；已剔除与消息页四个入口重复的互动文案，只保留非空项。 */
  lastContentText: string = '';
  /** jump_schema 只取字符串，不解析成可执行跳转。 */
  jumpSchema: string = '';
  parsed: boolean = false;
}

function numOf(value: Object | undefined): number {
  if (typeof value === 'number') {
    const n: number = value as number;
    return Number.isFinite(n) ? Math.round(n) : -1;
  }
  if (typeof value === 'string') {
    const n: number = Number(value as string);
    return Number.isFinite(n) ? Math.round(n) : -1;
  }
  return -1;
}

/**
 * 把任意 JSON 值压成可读文本：只接受真正的文案。
 *
 * 计数类字段是 number（例如聚合通知里的 `0`），一旦直接 String() 就会在页面上出现
 * 「系统通知 / 0」这种脏卡，所以数字、布尔与纯数字字符串一律视为「无文案」。
 */
export function displayTextOf(value: Object | undefined): string {
  if (value === undefined || value === null) { return ''; }
  if (typeof value === 'string') {
    const text: string = (value as string).trim();
    return /^[0-9.+-]+$/.test(text) ? '' : text;
  }
  if (typeof value === 'number' || typeof value === 'boolean') { return ''; }
  if (Array.isArray(value)) {
    const list: Object[] = value as Object[];
    const parts: string[] = [];
    for (let i = 0; i < list.length; i++) {
      const one: string = displayTextOf(list[i]);
      if (one.length > 0) { parts.push(one); }
    }
    return parts.join('\n');
  }
  const obj: Record<string, Object> = value as Record<string, Object>;
  const keys: string[] = ['title', 'text', 'content', 'desc', 'summary', 'msg', 'tip'];
  for (let i = 0; i < keys.length; i++) {
    const one: string = displayTextOf(obj[keys[i]]);
    if (one.length > 0) { return one; }
  }
  return '';
}

function objectOf(value: Object | undefined): Record<string, Object> | undefined {
  if (value === undefined || value === null || Array.isArray(value) || typeof value !== 'object') {
    return undefined;
  }
  return value as Record<string, Object>;
}

/**
 * `last_content` 里与「回复我 / @我 / 赞我 / 粉丝」四个消息页入口重复的分类。
 *
 * 协议证据 §6 记实的子键为 `fans_content / replyme_content / atme_content / agree_content`，
 * 另有 `agent_content`（官方助手，属系统向，不在此列）。
 */
const INTERACTION_CONTENT_TOKENS: string[] = ['fans', 'replyme', 'atme', 'agree', 'zan'];

/** `reply_me_content` 归一化为 `replyme`：去分隔符后剥掉 `content` 后缀再比对。 */
function interactionToken(key: string): string {
  const compact: string = key.toLowerCase().replace(/[^a-z0-9]/g, '');
  const suffix: string = 'content';
  return compact.endsWith(suffix) ? compact.substring(0, compact.length - suffix.length) : compact;
}

function isInteractionContentKey(key: string): boolean {
  return INTERACTION_CONTENT_TOKENS.indexOf(interactionToken(key)) >= 0;
}

/** 宽容解析 msgType=10 的聚合 JSON；任何异常都返回 parsed=false。 */
export function parseChatSysNotify(text: string): ChatSysNotifyMsgData {
  const out: ChatSysNotifyMsgData = new ChatSysNotifyMsgData();
  const trimmed: string = text.trim();
  if (trimmed.length === 0 || !trimmed.startsWith('{')) { return out; }
  try {
    const root: Record<string, Object> = JSON.parse(trimmed) as Record<string, Object>;
    out.fans = numOf(root['fans']);
    out.replyme = numOf(root['replyme']);
    out.atme = numOf(root['atme']);
    out.zan = numOf(root['zan']);
    out.agree = numOf(root['agree']);
    out.feed = numOf(root['feed']);
    out.gift = numOf(root['gift']);
    out.godfeed = numOf(root['godfeed']);
    out.isInvite = numOf(root['is_invite']);
    out.newInviteNum = numOf(root['new_invite_num']);
    const inviteTime: number = numOf(root['latest_invite_time']);
    out.latestInviteTime = inviteTime > 0 ? inviteTime : 0;
    out.uegText = displayTextOf(root['ueg']);
    out.absMsgText = displayTextOf(root['absmsg']);
    out.agentText = displayTextOf(root['agent']);
    const lastContent: Record<string, Object> | undefined = objectOf(root['last_content']);
    if (lastContent !== undefined) {
      const parts: string[] = [];
      const keys: string[] = Object.keys(lastContent);
      for (let i = 0; i < keys.length; i++) {
        if (isInteractionContentKey(keys[i])) { continue; }
        const one: string = displayTextOf(lastContent[keys[i]]);
        if (one.length > 0) { parts.push(one); }
      }
      out.lastContentText = parts.join('\n');
    }
    const jump: Record<string, Object> | undefined = objectOf(root['jump_schema']);
    if (jump !== undefined) {
      out.jumpSchema = displayTextOf(jump['agent']);
      if (out.jumpSchema.length === 0) {
        const keys: string[] = Object.keys(jump);
        for (let i = 0; i < keys.length && out.jumpSchema.length === 0; i++) {
          out.jumpSchema = displayTextOf(jump[keys[i]]);
        }
      }
    }
    out.parsed = true;
  } catch (err) {
    out.parsed = false;
  }
  return out;
}

/** 聚合卡是否值得展示：只有系统向内容（ueg/absmsg/agent/last_content）非空才生成条目。 */
export function hasSystemNoticeContent(data: ChatSysNotifyMsgData): boolean {
  return data.uegText.length > 0 || data.absMsgText.length > 0
    || data.agentText.length > 0 || data.lastContentText.length > 0;
}

/** 聚合卡正文：优先违规/处罚提示，其次未读摘要，再次助手与分类摘要；不含任何计数。 */
export function systemNoticeBody(data: ChatSysNotifyMsgData): string {
  const parts: string[] = [];
  if (data.uegText.length > 0) { parts.push(data.uegText); }
  if (data.absMsgText.length > 0) { parts.push(data.absMsgText); }
  if (data.agentText.length > 0) { parts.push(data.agentText); }
  if (parts.length === 0 && data.lastContentText.length > 0) { parts.push(data.lastContentText); }
  return parts.join('\n');
}
