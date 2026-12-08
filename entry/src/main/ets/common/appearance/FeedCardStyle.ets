/** 信息流卡片展示样式定义与归一逻辑。 */

export enum FeedCardStyle {
  GROUPED_CARD = 0,
  FULL_BLEED_LIST = 1
}

export const DEFAULT_FEED_CARD_STYLE: FeedCardStyle = FeedCardStyle.GROUPED_CARD;

export const ALL_FEED_CARD_STYLES: FeedCardStyle[] = [
  FeedCardStyle.GROUPED_CARD,
  FeedCardStyle.FULL_BLEED_LIST
];

export function normalizeFeedCardStyle(raw: number): FeedCardStyle {
  return raw === FeedCardStyle.FULL_BLEED_LIST ? FeedCardStyle.FULL_BLEED_LIST : FeedCardStyle.GROUPED_CARD;
}

export function feedCardStyleLabel(style: FeedCardStyle): string {
  switch (style) {
    case FeedCardStyle.FULL_BLEED_LIST:
      return '通栏';
    case FeedCardStyle.GROUPED_CARD:
    default:
      return '卡片';
  }
}
