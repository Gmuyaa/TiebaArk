/**
 * 账号代次（owner）的单一出处：各 VM 用它判断「这次异步结果还属于当前账号吗」。四种口径各留一个
 * 具名函数，**四种口径互不统一**——换口径是产品决定（会改变缓存失效时机），不在提取时顺手改。
 *
 * - `accountWithPortrait`：换号或换头像都让在途结果失效（列表行要按新头像重绘）；
 * - `loggedInSessionKey`：只有换号才失效，换头像不影响（未登录返回空串）；
 * - `rawSessionKey`：未登录也取键（目录类缓存要在未登录时也区分“当前无账号”）；
 * - `sessionWithPortrait`：通知流用，换号或换头像都重来（与分页游标绑定）。
 */
import { authSession } from '../auth/AuthSession';
import { ThreadBlockScope } from '../model/ThreadBlock';

/** `uid:portrait`；未登录为空串。 */
export function accountWithPortrait(): string {
  return authSession.isLoggedIn() ? `${authSession.snapshot.uid}:${authSession.snapshot.portrait}` : '';
}

/** 会话键；未登录为空串。 */
export function loggedInSessionKey(): string {
  return authSession.isLoggedIn() ? authSession.sessionKey() : '';
}

/** 裸会话键：未登录也返回当前会话号。 */
export function rawSessionKey(): string {
  return authSession.sessionKey();
}

/**
 * 私信本地历史库的账号作用域：只用**服务端确认过的账号 uid**，不用进程内的会话代次——代次每次启动
 * 都从 1 重新计数，拿它当落盘键会让重启后的新账号读进上一个账号的会话桶。
 * 取 `forumCacheUid()` 而不是 `snapshot.uid`：后者在资料降级时可能是 `json_userinfo.open_uid`
 * （与贴吧 uid 不是一套编号），同一账号会在两个桶之间来回跳。uid 未确认时为空串，此时不落盘。
 */
export function chatHistoryOwner(): string {
  const uid: number = authSession.forumCacheUid();
  return uid > 0 ? `u${uid}` : '';
}

/** `sessionKey:uid:portrait`；未登录为空串。 */
export function sessionWithPortrait(): string {
  return authSession.isLoggedIn()
    ? `${authSession.sessionKey()}:${authSession.snapshot.uid}:${authSession.snapshot.portrait}` : '';
}

/**
 * 屏蔽名单落盘的账号作用域（`utils/ThreadBlockStore` 的注入源）：`owner` 登录取 uid、未登录
 * `'anonymous'`，`session` 取会话键。注入点在 `EntryAbility.onCreate`，落盘层因此不必 import 认证层。
 */
export function threadBlockScope(): ThreadBlockScope {
  return {
    owner: authSession.isLoggedIn() ? String(authSession.snapshot.uid) : 'anonymous',
    session: authSession.sessionKey()
  };
}
