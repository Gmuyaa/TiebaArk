import { common } from '@kit.AbilityKit';
import {
  buildThreadShareUrl, formatForumShareTitle, formatShareDescription, formatShareTitle
} from '../model/SharePayload';
import { ShareWebPageOptions, shareWebPage } from '../utils/SystemShare';
import { threadLikeStore } from './ThreadLikeStore';

export class ThreadCardShareMeta {
  forumName: string = '';
  summary: string = '';
  authorName: string = '';
  thumbnailUrl: string = '';
}

export function buildCardShareMeta(forumName: string = '', summary: string = '',
  authorName: string = '', thumbnailUrl: string = ''): ThreadCardShareMeta {
  const meta: ThreadCardShareMeta = new ThreadCardShareMeta();
  meta.forumName = forumName;
  meta.summary = summary;
  meta.authorName = authorName;
  meta.thumbnailUrl = thumbnailUrl;
  return meta;
}

/** 列表卡片公共动作（点赞统一走跨页共享的 threadLikeStore；分享保持轻量防重入）。 */
@ObservedV2
export class ThreadCardActionsVM {
  private sharing: boolean = false;

  async toggleLike(context: common.UIAbilityContext, tid: number, fallbackCount: number): Promise<string> {
    return threadLikeStore.toggleCardLike(context, tid, fallbackCount);
  }

  async share(context: common.UIAbilityContext, tid: number, title: string,
    meta?: ThreadCardShareMeta): Promise<string> {
    const url: string = buildThreadShareUrl(tid);
    if (url.length === 0) { return '帖子链接暂不可用'; }
    if (this.sharing) { return ''; }
    this.sharing = true;
    try {
      const resolvedTitle: string = formatShareTitle(title, '贴吧帖子');
      if (meta !== undefined) {
        const opts: ShareWebPageOptions = new ShareWebPageOptions();
        const parts: string[] = [];
        if (meta.forumName.trim().length > 0) {
          parts.push(formatForumShareTitle(meta.forumName));
        }
        if (meta.authorName.trim().length > 0) {
          parts.push(meta.authorName.trim());
        }
        if (meta.summary.trim().length > 0 && meta.summary.trim() !== resolvedTitle) {
          parts.push(meta.summary.trim());
        }
        opts.description = formatShareDescription(parts);
        opts.thumbnailUrl = meta.thumbnailUrl.trim();
        await shareWebPage(context, resolvedTitle, url, opts);
      } else {
        await shareWebPage(context, resolvedTitle, url);
      }
      return '';
    } catch (_err) {
      return '暂时无法打开系统分享，请稍后重试';
    } finally {
      this.sharing = false;
    }
  }
}
