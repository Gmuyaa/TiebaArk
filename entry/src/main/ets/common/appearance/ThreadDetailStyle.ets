/** 帖子详情页排版样式定义与归一逻辑：一楼一卡（方案 B）或经典通栏。 */

export enum ThreadDetailStyle {
  CARD = 0,
  CLASSIC = 1
}

export const DEFAULT_THREAD_DETAIL_STYLE: ThreadDetailStyle = ThreadDetailStyle.CARD;

export const ALL_THREAD_DETAIL_STYLES: ThreadDetailStyle[] = [
  ThreadDetailStyle.CARD,
  ThreadDetailStyle.CLASSIC
];

export function normalizeThreadDetailStyle(raw: number): ThreadDetailStyle {
  return raw === ThreadDetailStyle.CLASSIC ? ThreadDetailStyle.CLASSIC : ThreadDetailStyle.CARD;
}

export function threadDetailStyleLabel(style: ThreadDetailStyle): string {
  switch (style) {
    case ThreadDetailStyle.CLASSIC:
      return '经典通栏';
    case ThreadDetailStyle.CARD:
    default:
      return '一楼一卡';
  }
}
