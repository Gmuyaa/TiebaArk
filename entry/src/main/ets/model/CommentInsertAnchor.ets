/**
 * 评论中间插入（方案 A）的视口锚点计算纯逻辑。
 *
 * 与 UI/VM 解耦，便于单元测试覆盖空列表、倒序、正序尾页、顶部正文区、
 * 正序/热门/只看楼主中段以及连续发评等边界场景。
 */

import { isReverseReplySort, ReplySortType } from './ThreadDetail';

export interface CommentViewportAnchor {
  /** 当前视口第一条可见回复在 replies 中的下标；未看到回复时可为 -1 或 0 */
  visibleStartIndex: number;
  /** 当前视口中上部主阅读回复在 replies 中的下标（锚点首选） */
  visibleCenterIndex: number;
  /** 当前视口最后一条可见回复在 replies 中的下标；未看到回复时为 -1 */
  visibleEndIndex: number;
  /** 列表是否停在最顶部（如正在看主楼正文） */
  isAtTop: boolean;
}

export function createDefaultViewportAnchor(): CommentViewportAnchor {
  return {
    visibleStartIndex: 0,
    visibleCenterIndex: 0,
    visibleEndIndex: -1,
    isAtTop: true
  };
}

/**
 * 将 List 的 (start, end, center) 下标转换为回复列表（replies）坐标系下的视口锚点。
 *
 * `headerCount` 是回复列表之前的固定 ListItem 数量（通常为 2：主楼 + 回复摘要栏）。
 */
export function buildViewportAnchorFromList(
  listStart: number,
  listEnd: number,
  listCenter: number,
  replyCount: number,
  headerCount: number = 2
): CommentViewportAnchor {
  const isAtTop: boolean = listStart <= 0;
  if (replyCount <= 0 || listEnd < headerCount) {
    return {
      visibleStartIndex: 0,
      visibleCenterIndex: 0,
      visibleEndIndex: -1,
      isAtTop
    };
  }
  const maxReplyIdx: number = replyCount - 1;
  const visibleStartIndex: number = Math.max(0, Math.min(listStart - headerCount, maxReplyIdx));
  const visibleEndIndex: number = Math.max(0, Math.min(listEnd - headerCount, maxReplyIdx));
  const rawCenter: number = listCenter >= headerCount
    ? listCenter - headerCount
    : Math.floor((visibleStartIndex + visibleEndIndex) / 2);
  const visibleCenterIndex: number = Math.max(visibleStartIndex, Math.min(rawCenter, visibleEndIndex));
  return {
    visibleStartIndex,
    visibleCenterIndex,
    visibleEndIndex,
    isAtTop
  };
}

/**
 * 动态计算新评论在回复列表（不含主楼）中的插入下标。
 */
export function resolveCommentInsertIndex(
  replyCount: number,
  viewport: CommentViewportAnchor,
  sortType: ReplySortType,
  hasMore: boolean
): number {
  if (replyCount <= 0) {
    return 0;
  }

  // 倒序浏览，真实位置就在顶部
  if (isReverseReplySort(sortType)) {
    return 0;
  }

  // 正序且已加载到尾页、且当前视口就在底部附近，直接追加到真实尾楼
  if (sortType === ReplySortType.ASC && !hasMore && viewport.visibleEndIndex >= replyCount - 1) {
    return replyCount;
  }

  // 停在页面最顶部（正在看主贴正文），插在评论区第一条
  if (viewport.isAtTop && viewport.visibleStartIndex <= 0) {
    return 0;
  }

  // 正序/热门/只看楼主中段：插在当前主阅读锚点楼层的正上方
  const anchorIndex: number = Math.max(0, Math.min(viewport.visibleCenterIndex, replyCount - 1));
  return anchorIndex;
}
