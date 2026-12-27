/**
 * 信息流、吧页、评论区与楼中楼的提前预取阈值与离屏缓存策略。
 * 统一用纯函数计算，保证四条核心浏览路径共用“首屏静默预热 1 页 + 滑动提前预取”口径。
 */

export const FEED_WARM_DELAY_MS: number = 260;
export const FORUM_WARM_DELAY_MS: number = 280;
export const DETAIL_WARM_DELAY_MS: number = 260;
export const SUB_REPLY_WARM_DELAY_MS: number = 240;

export const DETAIL_REPLY_PREFETCH_LEAD: number = 12;
export const DETAIL_REPLY_CACHED_COUNT: number = 8;

export const SUB_REPLY_PREFETCH_LEAD: number = 10;
export const SUB_REPLY_CACHED_COUNT: number = 8;

export function feedPrefetchLeadItems(columns: number): number {
  const safeCols: number = Math.max(1, Math.floor(columns));
  return Math.max(14, safeCols * 7);
}

export function feedPrefetchLeadRows(columns: number): number {
  const safeCols: number = Math.max(1, Math.floor(columns));
  return Math.max(6, Math.ceil(feedPrefetchLeadItems(safeCols) / safeCols));
}

export function feedCachedCount(columns: number, isRowList: boolean): number {
  const safeCols: number = Math.max(1, Math.floor(columns));
  if (isRowList) {
    return 5;
  }
  return Math.max(8, safeCols * 4);
}

/** 推荐/关注流首屏条数低于该水位时静默预热第 2 页，避免刚滑一两屏就触底。 */
export function feedWarmTargetCount(columns: number): number {
  const safeCols: number = Math.max(1, Math.floor(columns));
  return Math.max(24, safeCols * 16);
}

export function shouldPrefetchByIndex(lastVisibleIndex: number, headerCount: number, bodyCount: number,
  leadCount: number): boolean {
  if (bodyCount <= 0 || lastVisibleIndex < 0) {
    return false;
  }
  const safeHeader: number = Math.max(0, headerCount);
  const safeLead: number = Math.max(1, leadCount);
  return lastVisibleIndex + safeLead >= safeHeader + bodyCount;
}

export function shouldWarmFirstPage(itemCount: number, hasMore: boolean, loading: boolean, loadingMore: boolean,
  hasError: boolean, maxWarmCount: number = Number.MAX_SAFE_INTEGER): boolean {
  if (!hasMore || loading || loadingMore || hasError || itemCount <= 0) {
    return false;
  }
  return itemCount < maxWarmCount;
}
