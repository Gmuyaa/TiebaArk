/** 页面级顶栏「更多」快捷分享菜单（复制链接、复制分享文案、在浏览器中打开）。 */
import { UIContext } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import { copyShareLink, copyShareText, openShareLinkInBrowser } from '../utils/SystemShare';

function toast(ui: UIContext, message: string): void {
  try {
    ui.getPromptAction().showToast({ message, duration: 2000 });
  } catch (_) {}
}

export function buildShareMoreMenu(
  ui: UIContext,
  title: string,
  url: string,
  description: string = ''
): MenuElement[] {
  const cleanUrl: string = url.trim();
  const context: common.UIAbilityContext = ui.getHostContext() as common.UIAbilityContext;
  return [
    {
      value: '复制链接',
      action: (): void => {
        if (cleanUrl.length === 0) {
          toast(ui, '链接暂不可用');
          return;
        }
        void copyShareLink(cleanUrl).then((ok: boolean): void => {
          toast(ui, ok ? '已复制链接' : '复制失败，请重试');
        });
      }
    },
    {
      value: '复制分享文案',
      action: (): void => {
        if (cleanUrl.length === 0) {
          toast(ui, '链接暂不可用');
          return;
        }
        void copyShareText(title, cleanUrl, description).then((ok: boolean): void => {
          toast(ui, ok ? '已复制分享文案' : '复制失败，请重试');
        });
      }
    },
    {
      value: '浏览器打开',
      action: (): void => {
        if (cleanUrl.length === 0) {
          toast(ui, '链接暂不可用');
          return;
        }
        void openShareLinkInBrowser(context, cleanUrl).then((ok: boolean): void => {
          if (!ok) {
            toast(ui, '无法打开浏览器');
          }
        });
      }
    }
  ];
}
