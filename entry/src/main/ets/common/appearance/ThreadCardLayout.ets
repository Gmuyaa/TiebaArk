/** 帖子卡片的共用视觉参数；紧凑卡与回复卡后续迁移时复用，不改变其信息结构。 */
export class ThreadCardLayout {
  static readonly RADIUS: number = 16;
  static readonly CARD_OUTER_MARGIN: number = 16;
  static readonly SIDE_PADDING: number = 14;
  static readonly TOP_PADDING: number = 13;
  static readonly BOTTOM_PADDING: number = 12;
  static readonly FULL_BLEED_TOP_PADDING: number = 15;
  static readonly FULL_BLEED_BOTTOM_PADDING: number = 14;
  static readonly SECTION_GAP: number = 10;
  /**
   * 标题 → 摘要的行盒间距。标题与正文的行盒上下都自带留白，按 SECTION_GAP 给会让标题与摘要的
   * 墨迹间距明显大于摘要与图片；收到 4vp 后两者一致。
   */
  static readonly TITLE_BODY_GAP: number = 4;
  static readonly AVATAR_SIZE: number = 36;
  static readonly AUTHOR_SIZE: number = 14;
  static readonly TITLE_SIZE: number = 16.5;
  static readonly TITLE_LINE: number = 22.5;
  static readonly SUMMARY_SIZE: number = 15.5;
  static readonly SUMMARY_LINE: number = 23;
  static readonly BODY_SIZE: number = 15.5;
  static readonly META_SIZE: number = 12;
  static readonly LINE_HEIGHT: number = 23;
  static readonly COMPACT_FORUM_AVATAR: number = 20;
  static readonly COMPACT_USER_AVATAR: number = 24;
  static readonly FULL_BLEED_SIDE_PADDING: number = 16;
  static readonly METRIC_ICON_SIZE: number = 14 * 1.2;
  static readonly METRIC_TEXT_SIZE: number = 12;
  static readonly METRIC_ITEM_GAP: number = 4 * 1.2;
  /** 卡片外距 8vp + 内距 4vp，与首页频道行的 12vp 边界一致。 */
  static readonly METRIC_SIDE_PADDING: number = 4;
  /**
   * 帖子卡片列表的竖向间距（分组卡片模式统一 10vp）。
   * 敦煌纸境与通栏列表为紧贴连排，由调用方传 0。
   */
  static readonly LIST_GAP: number = 10;
}
