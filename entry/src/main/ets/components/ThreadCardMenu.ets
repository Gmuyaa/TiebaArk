

import { UIContext } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import {
  buildThreadShareUrl, formatForumShareTitle, formatShareDescription, formatShareTitle
} from '../model/SharePayload';
import { normalizeForumName } from '../model/ThreadBlock';
import { ThreadBrief } from '../model/ThreadList';
import { copyShareLink, copyShareText } from '../utils/SystemShare';
import { threadBlockActions } from '../viewmodel/ThreadBlockActions';
import { DetailTheme } from '../theme/Theme';

/**
 * 菜单里那颗按钮的展示名：卡片上显示的是「XX吧」，这里保持一致
 * （先按 `normalizeForumName` 去掉可能的尾部「吧」，再补一个，避免出现「吧吧」）。
 */
function forumMenuLabel(forumName: string): string {
  const value: string = normalizeForumName(forumName);
  return value.length > 0 ? `屏蔽：${value}吧` : '屏蔽该吧';
}

function toast(ui: UIContext, message: string): void {
  ui.getPromptAction().showToast({ message });
}

/**
 * 构造屏蔽菜单项（屏蔽该吧 / 屏蔽该用户）。**每一项都先确认再执行**，执行结果一律如实显示
 * （服务端未确认时文案会明说"仅本机生效"，不会含糊成"已屏蔽"）。
 */
export function buildThreadCardMenu(ui: UIContext, thread: ThreadBrief): MenuElement[] {
  const context: common.UIAbilityContext = ui.getHostContext() as common.UIAbilityContext;
  const menu: MenuElement[] = [];
  const threadUrl: string = buildThreadShareUrl(thread.tid);
  if (threadUrl.length > 0) {
    menu.push({
      value: '复制帖子链接',
      action: (): void => {
        void copyShareLink(threadUrl).then((ok: boolean): void => {
          toast(ui, ok ? '已复制帖子链接' : '复制失败，请重试');
        });
      }
    });
    menu.push({
      value: '复制分享文案',
      action: (): void => {
        const title: string = formatShareTitle(thread.title, '贴吧帖子');
        const desc: string = formatShareDescription([
          thread.sourceForum.length > 0 ? formatForumShareTitle(thread.sourceForum) : '',
          thread.summary !== title ? thread.summary : ''
        ]);
        void copyShareText(title, threadUrl, desc).then((ok: boolean): void => {
          toast(ui, ok ? '已复制分享文案' : '复制失败，请重试');
        });
      }
    });
  }
  menu.push({
    value: forumMenuLabel(thread.sourceForum),
    action: (): void => { void confirmBlockForum(ui, context, thread); }
  });
  menu.push({
    value: '屏蔽该用户',
    action: (): void => { void confirmBlockAuthor(ui, context, thread); }
  });
  return menu;
}

async function confirmBlockForum(ui: UIContext, context: common.UIAbilityContext,
  thread: ThreadBrief): Promise<void> {
  const name: string = normalizeForumName(thread.sourceForum);
  const confirm = await ui.getPromptAction().showDialog({
    title: forumMenuLabel(thread.sourceForum),
    message: '该吧的帖子不再出现在本机列表里。屏蔽优先写服务端（官方客户端同步生效）；'
      + '服务端未确认时会退回本机屏蔽并明确提示。',
    buttons: [{ text: '取消', color: DetailTheme.TEXT_SUB },
      { text: '屏蔽', color: DetailTheme.ACCENT }]
  });
  if (confirm.index !== 1) { return; }
  const message: string = await threadBlockActions.blockForum(context, thread);
  toast(ui, message.length > 0 ? message : (name.length > 0 ? `已屏蔽${name}吧` : '已屏蔽该吧'));
}

async function confirmBlockAuthor(ui: UIContext, context: common.UIAbilityContext,
  thread: ThreadBrief): Promise<void> {
  const who: string = thread.authorName.length > 0 ? thread.authorName : '该用户';
  const confirm = await ui.getPromptAction().showDialog({
    title: `屏蔽该用户`,
    message: `将${who}加入贴吧黑名单（拉黑）：限制关注、互动和私信，并隐藏其内容。`,
    buttons: [{ text: '取消', color: DetailTheme.TEXT_SUB },
      { text: '屏蔽', color: DetailTheme.ACCENT }]
  });
  if (confirm.index !== 1) { return; }
  const message: string = await threadBlockActions.blockAuthor(context, thread);
  toast(ui, message.length > 0 ? message : '已屏蔽该用户');
}
