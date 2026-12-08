import { common } from '@kit.AbilityKit';
import { shareWebPage } from '../utils/SystemShare';
import { threadLikeStore } from './ThreadLikeStore';

/** 列表卡片公共动作（点赞统一走跨页共享的 threadLikeStore；分享保持轻量防重入）。 */
@ObservedV2
export class ThreadCardActionsVM {
  private sharing: boolean = false;

  async toggleLike(context: common.UIAbilityContext, tid: number, fallbackCount: number): Promise<string> {
    return threadLikeStore.toggleCardLike(context, tid, fallbackCount);
  }

  async share(context: common.UIAbilityContext, tid: number, title: string): Promise<string> {
    if (!Number.isSafeInteger(tid) || tid <= 0) { return '帖子链接暂不可用'; }
    if (this.sharing) { return ''; }
    this.sharing = true;
    try {
      await shareWebPage(context, title.trim().length > 0 ? title.trim() : '贴吧帖子',
        `https://tieba.baidu.com/p/${tid}`);
      return '';
    } catch (_err) {
      return '暂时无法打开系统分享，请稍后重试';
    } finally {
      this.sharing = false;
    }
  }
}
