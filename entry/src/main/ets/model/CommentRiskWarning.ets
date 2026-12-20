/** 评论风险提示的文案真值源、门控决策与弹窗宽度计算；纯逻辑，供页面与单测共用。 */

export const COMMENT_RISK_TITLE: string = '评论风险提示';
export const COMMENT_RISK_PARAGRAPHS: string[] = [
  '当前通过第三方客户端发表评论或回复，可能触发贴吧平台风控，存在吞楼、安全验证、限流甚至账号封禁等风险。',
  '请确认知悉上述风险后再继续操作；如担心账号安全，建议前往百度贴吧官方客户端发表评论。'
];
export const COMMENT_RISK_DONT_SHOW_LABEL: string = '不再提示';
export const COMMENT_RISK_FOOTER_HINT: string =
  '关闭后可随时在「设置 → 通用 → 评论风险提示」重新开启。';
export const COMMENT_RISK_CANCEL_LABEL: string = '取消';
export const COMMENT_RISK_CONFIRM_LABEL: string = '继续评论';
export const COMMENT_LOGIN_REQUIRED_TOAST: string = '请先登录';

const DIALOG_MIN_WIDTH: number = 280;
const DIALOG_MAX_WIDTH: number = 360;
const DIALOG_FALLBACK_WIDTH: number = 328;
const DIALOG_SIDE_INSET: number = 24;

export enum CommentEntryAction {
  REQUIRE_LOGIN = 0,
  SHOW_WARNING = 1,
  OPEN_EDITOR = 2
}

/** 评论入口统一门控：未登录优先提示登录；已登录按提醒开关决定弹窗或直接打开输入框。 */
export function resolveCommentEntryAction(loggedIn: boolean, warningEnabled: boolean): CommentEntryAction {
  if (!loggedIn) {
    return CommentEntryAction.REQUIRE_LOGIN;
  }
  return warningEnabled ? CommentEntryAction.SHOW_WARNING : CommentEntryAction.OPEN_EDITOR;
}

/** 只有用户点击「继续评论」且勾选「不再提示」时才持久化关闭提醒；取消或误关不生效。 */
export function shouldPersistWarningDisabled(confirmed: boolean, dontShowAgain: boolean): boolean {
  return confirmed && dontShowAgain;
}

export function commentRiskDialogWidth(viewportWidthVp: number): number {
  if (!Number.isFinite(viewportWidthVp) || viewportWidthVp <= 0) {
    return DIALOG_FALLBACK_WIDTH;
  }
  return Math.min(Math.max(viewportWidthVp - DIALOG_SIDE_INSET * 2, DIALOG_MIN_WIDTH), DIALOG_MAX_WIDTH);
}
