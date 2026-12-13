/**
 * 百度贴吧显性风控状态机与错误码/HTTP 重定向联合分类器。
 *
 * 严格遵循“真实用户人机核验 + 协议对齐降噪 + 遇阻熔断”合规边界：
 * - 不绕过验证码、不自动打码；
 * - 联合校验 HTTP 跳转、need_vcode 字段、错误码与文本语义；
 * - 命中频控/受限/封禁时立即熔断止损。
 */

export enum RiskAction {
  NONE = 0,
  /** 传统图形码 / 旋转滑块 / 网页安全验证（交由 ArkWeb 托管官方验证页） */
  WEB_CAPTCHA = 1,
  /** 手机短信 / 身份二次核验 / 实名认证（交由 ArkWeb 托管百度通行证页） */
  IDENTITY_VERIFY = 2,
  /** tbs 失效或登录态异常，需刷新 tbs 后重试或提示重新登录 */
  REFRESH_TBS = 3,
  /** 频控 / 账号受限 / 封禁 / 敏感词拦截：直接熔断停止自动重试 */
  COOLDOWN_FUSE = 4
}

export class RiskDecision {
  action: RiskAction = RiskAction.NONE;
  challengeUrl: string = '';
  vcodeStr: string = '';
  vcodeType: number = 0;
  cooldownMs: number = 0;
  userMessage: string = '';
  /** Protobuf 通道返回不透明异常码（如 110001）时，建议降级探测一次 Web 表单接口 */
  shouldFallbackWebProbe: boolean = false;

  needsWebVerify(): boolean {
    return this.action === RiskAction.WEB_CAPTCHA || this.action === RiskAction.IDENTITY_VERIFY;
  }

  static none(): RiskDecision {
    return new RiskDecision();
  }
}

/** 百度官方移动安全校验兜底入口（当接口未下发显式 challengeUrl 时使用） */
export const DEFAULT_WAPPASS_VERIFY_URL: string =
  'https://wappass.baidu.com/passport/?login&u=https%3A%2F%2Ftieba.baidu.com%2Findex%2Ftbwise%2Fmine';

const COOLDOWN_RATE_LIMIT_MS: number = 30 * 60 * 1000;
const COOLDOWN_ACCOUNT_LIMIT_MS: number = 24 * 60 * 60 * 1000;

/** 判断 URL 是否属于百度风控验证域（wappass 安全验证或 authwidget 身份核验） */
export function isWappassChallengeUrl(rawUrl: string): boolean {
  if (rawUrl.length === 0) {
    return false;
  }
  const lower: string = rawUrl.toLowerCase();
  return lower.includes('wappass.baidu.com/static/captcha/tuxing') ||
    lower.includes('wappass.baidu.com/v6/authwidget') ||
    lower.includes('wappass.baidu.com/passport/authwidget');
}

/** 判断 URL 是否为短信/身份二次核验页 */
export function isAuthWidgetUrl(rawUrl: string): boolean {
  const lower: string = rawUrl.toLowerCase();
  return lower.includes('wappass.baidu.com/v6/authwidget') ||
    lower.includes('wappass.baidu.com/passport/authwidget');
}

/** HTTP 传输层显性风控探测：优先检查最终 URL、Location 头与 HTML 安全验证指纹 */
export function detectHttpRisk(effectiveUrl: string, headers: Record<string, string>,
  bodyText: string = ''): RiskDecision {
  const location: string = headers['location'] ?? '';
  const targetUrl: string = isWappassChallengeUrl(location)
    ? location
    : (isWappassChallengeUrl(effectiveUrl) ? effectiveUrl : '');

  if (targetUrl.length > 0) {
    const decision: RiskDecision = new RiskDecision();
    decision.challengeUrl = targetUrl;
    if (isAuthWidgetUrl(targetUrl)) {
      decision.action = RiskAction.IDENTITY_VERIFY;
      decision.userMessage = '需要进行手机短信或身份安全核验，完成后将自动重发';
    } else {
      decision.action = RiskAction.WEB_CAPTCHA;
      decision.userMessage = '触发百度安全验证，请完成验证后自动重发';
    }
    return decision;
  }

  const contentType: string = (headers['content-type'] ?? '').toLowerCase();
  if (contentType.includes('text/html') && bodyText.length > 0 &&
    (bodyText.includes('百度安全验证') || bodyText.includes('tuxing_v2.html') || bodyText.includes('wappass.baidu.com'))) {
    const decision: RiskDecision = new RiskDecision();
    decision.action = RiskAction.WEB_CAPTCHA;
    decision.challengeUrl = effectiveUrl.length > 0 ? effectiveUrl : DEFAULT_WAPPASS_VERIFY_URL;
    decision.userMessage = '触发百度安全验证，请完成验证后自动重发';
    return decision;
  }

  return RiskDecision.none();
}

/**
 * 业务响应显性风控分类器：联合校验 need_vcode、错误码与文本语义。
 */
export function classifyReplyRisk(errorCode: number, errorMsg: string,
  needVcode: boolean = false, vcodeStr: string = '', vcodeType: number = 0,
  challengeUrl: string = ''): RiskDecision {
  const msg: string = errorMsg.trim();
  const decision: RiskDecision = new RiskDecision();

  if (challengeUrl.length > 0 && isWappassChallengeUrl(challengeUrl)) {
    decision.challengeUrl = challengeUrl;
    decision.action = isAuthWidgetUrl(challengeUrl) ? RiskAction.IDENTITY_VERIFY : RiskAction.WEB_CAPTCHA;
    decision.userMessage = decision.action === RiskAction.IDENTITY_VERIFY
      ? '需要完成手机或身份安全核验'
      : '需要完成百度安全验证';
    return decision;
  }

  // 1. 显式 need_vcode 或验证码相关错误码（4/5/6/7/38/39/40/257）或文案命中验证码
  if (needVcode || errorCode === 4 || errorCode === 5 || errorCode === 6 || errorCode === 7 ||
    errorCode === 38 || errorCode === 39 || errorCode === 40 || errorCode === 257 ||
    msg.includes('验证码')) {
    decision.action = RiskAction.WEB_CAPTCHA;
    decision.vcodeStr = vcodeStr;
    decision.vcodeType = vcodeType;
    decision.challengeUrl = DEFAULT_WAPPASS_VERIFY_URL;
    decision.userMessage = msg.length > 0 ? msg : '请完成安全验证后继续发送评论';
    return decision;
  }

  // 2. 身份 / 手机短信 / 实名核验（4010/7001/120021/400031/1990055）
  if (errorCode === 4010 || errorCode === 7001 || errorCode === 120021 ||
    errorCode === 400031 || errorCode === 1990055 ||
    msg.includes('实名') || msg.includes('绑定手机') || msg.includes('短信') || msg.includes('密保')) {
    decision.action = RiskAction.IDENTITY_VERIFY;
    decision.challengeUrl = DEFAULT_WAPPASS_VERIFY_URL;
    decision.userMessage = msg.length > 0 ? msg : '账号需要完成实名或手机短信安全核验';
    return decision;
  }

  // 3. tbs 缺失/过期或登录态失效（230308/110001/260005/265/2101/100023）
  if (errorCode === 230308 || errorCode === 110001 || errorCode === 260005 ||
    errorCode === 265 || errorCode === 2101 || errorCode === 100023) {
    decision.action = RiskAction.REFRESH_TBS;
    decision.shouldFallbackWebProbe = errorCode === 110001;
    decision.userMessage = msg.length > 0 ? msg : '会话令牌已失效，正在尝试刷新';
    return decision;
  }

  // 4. 频控 / 账号受限 / 封禁 / 敏感词 / 先审后发：直接熔断止损
  if (errorCode === 30 || errorCode === 31) {
    decision.action = RiskAction.COOLDOWN_FUSE;
    decision.cooldownMs = COOLDOWN_ACCOUNT_LIMIT_MS;
    decision.userMessage = msg.length > 0 ? `${msg}（建议暂停发评 24 小时）` : '账号当前受限，已暂停自动重试（建议静置 24 小时）';
    return decision;
  }

  if (errorCode === 220034 || msg.includes('频繁') || msg.includes('上限')) {
    decision.action = RiskAction.COOLDOWN_FUSE;
    decision.cooldownMs = COOLDOWN_RATE_LIMIT_MS;
    decision.userMessage = msg.length > 0 ? `${msg}（已触发频控保护）` : '发言过于频繁或已达上限，请稍后再试';
    return decision;
  }

  if (errorCode === 8 || errorCode === 9 || errorCode === 12 || errorCode === 13 ||
    errorCode === 220 || errorCode === 340008 || errorCode === 22 ||
    errorCode === 36 || (errorCode >= 41 && errorCode <= 43) ||
    (errorCode >= 60 && errorCode <= 71) || errorCode === 501) {
    decision.action = RiskAction.COOLDOWN_FUSE;
    decision.cooldownMs = 0;
    decision.userMessage = msg.length > 0 ? msg : `触发平台限制（错误码 ${errorCode}），已停止重发`;
    return decision;
  }

  return RiskDecision.none();
}

/**
 * 账号级内存熔断器：命中频控或账号受限时记录冷却截止时间，防止重复重试加重风控。
 */
export class RiskFuseTracker {
  private readonly cooldownUntil: Map<string, number> = new Map<string, number>();

  recordCooldown(accountKey: string, durationMs: number): void {
    if (accountKey.length === 0 || durationMs <= 0) {
      return;
    }
    const until: number = Date.now() + durationMs;
    const prev: number = this.cooldownUntil.get(accountKey) ?? 0;
    if (until > prev) {
      this.cooldownUntil.set(accountKey, until);
    }
  }

  remainingMs(accountKey: string): number {
    if (accountKey.length === 0) {
      return 0;
    }
    const until: number = this.cooldownUntil.get(accountKey) ?? 0;
    const diff: number = until - Date.now();
    if (diff <= 0) {
      if (until > 0) {
        this.cooldownUntil.delete(accountKey);
      }
      return 0;
    }
    return diff;
  }

  clear(accountKey: string): void {
    this.cooldownUntil.delete(accountKey);
  }
}

export const replyRiskFuse: RiskFuseTracker = new RiskFuseTracker();

/** 隐性风控（“仅自己可见” / 吞楼）双态差分探测状态 */
export enum ShadowBanStatus {
  NONE = 0,
  CHECKING = 1,
  PUBLIC_VISIBLE = 2,
  SUSPECTED_HIDDEN = 3,
  CHECK_FAILED = 4
}

/** 轻量风控监控事件（供后期风控监控页面直接消费） */
export class RiskMonitorEvent {
  timestamp: number = Date.now();
  kind: string = ''; // 'explicit' | 'shadow_ban' | 'fuse'
  tid: number = 0;
  pid: number = 0;
  parentPid: number = 0;
  code: number = 0;
  status: ShadowBanStatus = ShadowBanStatus.NONE;
  summary: string = '';
}

const MAX_MONITOR_EVENTS: number = 50;

export class RiskMonitorStore {
  private readonly events: RiskMonitorEvent[] = [];

  record(kind: string, tid: number, pid: number, parentPid: number,
    code: number, status: ShadowBanStatus, summary: string): void {
    const ev: RiskMonitorEvent = new RiskMonitorEvent();
    ev.timestamp = Date.now();
    ev.kind = kind;
    ev.tid = tid;
    ev.pid = pid;
    ev.parentPid = parentPid;
    ev.code = code;
    ev.status = status;
    ev.summary = summary;
    this.events.unshift(ev);
    if (this.events.length > MAX_MONITOR_EVENTS) {
      this.events.length = MAX_MONITOR_EVENTS;
    }
  }

  recent(): RiskMonitorEvent[] {
    return this.events.slice();
  }

  clear(): void {
    this.events.length = 0;
  }
}

export const riskMonitorStore: RiskMonitorStore = new RiskMonitorStore();

