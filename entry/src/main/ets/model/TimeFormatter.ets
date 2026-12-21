/**
 * 全工程统一的时间格式化工具模块（单一出口，纯函数，无页面状态或全局定时器依赖）。
 *
 * 6 类语义入口：
 * - `formatFeedTime`        帖子流 / 通知卡片：刚刚 → X分钟前 → X小时前 → 昨天 → MM-dd → yyyy-MM-dd
 * - `formatCommentTime`     帖子正文 / 楼层 / 楼中楼：刚刚 → X分钟前 → X小时前 → 昨天 HH:mm → MM-dd → yyyy-MM-dd
 * - `formatChatListTime`    私信会话列表：HH:mm → 昨天 → MM-dd → yyyy-MM-dd
 * - `formatChatDividerTime` 私信聊天内页分割线：HH:mm → 昨天 HH:mm → MM-dd HH:mm → yyyy-MM-dd HH:mm
 * - `formatFullTime`        精确兜底 / 提示 / 截止时间：yyyy-MM-dd HH:mm
 * - `formatDateYmd`         固定日期分组标签：yyyy-MM-dd（用于浏览历史按天分割等）
 */

export type TimeInput = number | string | null | undefined;

const MINUTE_MS: number = 60_000;
const HOUR_MS: number = 3_600_000;
const FUTURE_TOLERANCE_MS: number = 5 * MINUTE_MS;
const SECONDS_THRESHOLD: number = 1e12;

function normalizeTimestamp(input: TimeInput): number {
  if (input === null || input === undefined) {
    return NaN;
  }
  let value: number = NaN;
  if (typeof input === 'number') {
    value = input;
  } else if (typeof input === 'string') {
    const trimmed: string = input.trim();
    if (trimmed.length === 0) {
      return NaN;
    }
    value = Number(trimmed);
  }
  if (!Number.isFinite(value) || value <= 0) {
    return NaN;
  }
  const ms: number = value < SECONDS_THRESHOLD ? value * 1000 : value;
  const check: Date = new Date(ms);
  return Number.isFinite(check.getTime()) ? ms : NaN;
}

function pad2(value: number): string {
  return value < 10 ? `0${value}` : String(value);
}

function formatHm(date: Date): string {
  return `${pad2(date.getHours())}:${pad2(date.getMinutes())}`;
}

function formatMd(date: Date): string {
  return `${pad2(date.getMonth() + 1)}-${pad2(date.getDate())}`;
}

function formatChatMd(date: Date): string {
  return `${date.getMonth() + 1}月${date.getDate()}日`;
}

function formatYmd(date: Date): string {
  return `${date.getFullYear()}-${pad2(date.getMonth() + 1)}-${pad2(date.getDate())}`;
}

function getDayStartMs(date: Date, dayOffset: number = 0): number {
  return new Date(date.getFullYear(), date.getMonth(), date.getDate() + dayOffset, 0, 0, 0, 0).getTime();
}

function formatDateFallback(targetDate: Date, nowDate: Date, includeHm: boolean, useChatMd: boolean = false): string {
  const datePart: string = targetDate.getFullYear() === nowDate.getFullYear()
    ? (useChatMd ? formatChatMd(targetDate) : formatMd(targetDate))
    : formatYmd(targetDate);
  return includeHm ? `${datePart} ${formatHm(targetDate)}` : datePart;
}

function formatContentTime(input: TimeInput, nowMs: number, includeYesterdayHm: boolean): string {
  const targetMs: number = normalizeTimestamp(input);
  if (!Number.isFinite(targetMs)) {
    return '';
  }
  const targetDate: Date = new Date(targetMs);
  const nowDate: Date = new Date(nowMs);
  const diffMs: number = nowMs - targetMs;

  if (diffMs < 0) {
    if (diffMs >= -FUTURE_TOLERANCE_MS) {
      return '刚刚';
    }
    return formatDateFallback(targetDate, nowDate, false);
  }

  if (diffMs < MINUTE_MS) {
    return '刚刚';
  }
  if (diffMs < HOUR_MS) {
    return `${Math.floor(diffMs / MINUTE_MS)}分钟前`;
  }

  const todayStart: number = getDayStartMs(nowDate, 0);
  if (targetMs >= todayStart) {
    const hours: number = Math.max(1, Math.floor(diffMs / HOUR_MS));
    return `${hours}小时前`;
  }

  const yesterdayStart: number = getDayStartMs(nowDate, -1);
  if (targetMs >= yesterdayStart) {
    return includeYesterdayHm ? `昨天 ${formatHm(targetDate)}` : '昨天';
  }

  return formatDateFallback(targetDate, nowDate, false);
}

function formatChatTime(input: TimeInput, nowMs: number, includePastHm: boolean): string {
  const targetMs: number = normalizeTimestamp(input);
  if (!Number.isFinite(targetMs)) {
    return '';
  }
  const targetDate: Date = new Date(targetMs);
  const nowDate: Date = new Date(nowMs);
  const diffMs: number = nowMs - targetMs;

  if (diffMs < -FUTURE_TOLERANCE_MS) {
    return formatDateFallback(targetDate, nowDate, includePastHm, true);
  }
  if (diffMs < 0) {
    return formatHm(targetDate);
  }

  const todayStart: number = getDayStartMs(nowDate, 0);
  if (targetMs >= todayStart) {
    return formatHm(targetDate);
  }

  const yesterdayStart: number = getDayStartMs(nowDate, -1);
  if (targetMs >= yesterdayStart) {
    return includePastHm ? `昨天 ${formatHm(targetDate)}` : '昨天';
  }

  return formatDateFallback(targetDate, nowDate, includePastHm, true);
}

/** 帖子流 / 通知卡片时间。 */
export function formatFeedTime(input: TimeInput, nowMs: number = Date.now()): string {
  return formatContentTime(input, nowMs, false);
}

/** 帖子正文 / 楼层评论 / 楼中楼时间。 */
export function formatCommentTime(input: TimeInput, nowMs: number = Date.now()): string {
  return formatContentTime(input, nowMs, true);
}

/** 私信会话列表右侧时间。 */
export function formatChatListTime(input: TimeInput, nowMs: number = Date.now()): string {
  return formatChatTime(input, nowMs, false);
}

/** 私信聊天内页分组时间分割线。 */
export function formatChatDividerTime(input: TimeInput, nowMs: number = Date.now()): string {
  return formatChatTime(input, nowMs, true);
}

/** 完整精确时间：`yyyy-MM-dd HH:mm`（用于点击/长按提示、截止时间、日志等）。 */
export function formatFullTime(input: TimeInput): string {
  const targetMs: number = normalizeTimestamp(input);
  if (!Number.isFinite(targetMs)) {
    return '';
  }
  const targetDate: Date = new Date(targetMs);
  return `${formatYmd(targetDate)} ${formatHm(targetDate)}`;
}

/** 固定日期格式：`yyyy-MM-dd`（用于按天分组的浏览历史日期分割等）。 */
export function formatDateYmd(input: TimeInput): string {
  const targetMs: number = normalizeTimestamp(input);
  if (!Number.isFinite(targetMs)) {
    return '';
  }
  return formatYmd(new Date(targetMs));
}

/** 按有序时间戳计算每日首条的日期分割标签（`yyyy-MM-dd`）；同一天仅首条返回日期，无效时间留空且不打断当前分组。 */
export function resolveDateDividers(timestamps: TimeInput[]): string[] {
  const result: string[] = [];
  let lastDate: string = '';
  for (let i: number = 0; i < timestamps.length; i++) {
    const date: string = formatDateYmd(timestamps[i]);
    if (date.length === 0 || date === lastDate) {
      result.push('');
    } else {
      lastDate = date;
      result.push(date);
    }
  }
  return result;
}

/** 过滤空项后拼接元信息（如 `楼层 · 时间 · IP属地`），避免时间为空时残留孤立分隔符。 */
export function joinMetaParts(parts: string[], separator: string = ' · '): string {
  const nonEmpty: string[] = [];
  for (let i = 0; i < parts.length; i++) {
    const trimmed: string = parts[i].trim();
    if (trimmed.length > 0) {
      nonEmpty.push(trimmed);
    }
  }
  return nonEmpty.join(separator);
}
