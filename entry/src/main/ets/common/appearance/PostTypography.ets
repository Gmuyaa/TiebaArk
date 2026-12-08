/** 帖子文字层级：正文 15fp，昵称 14fp，标题 18fp。 */
export const POST_BODY_SIZE: number = 15;
export const POST_BODY_LINE_HEIGHT: number = 23.25;
export const POST_NICKNAME_SIZE: number = 14;
export const POST_TITLE_SIZE: number = 18;

/** 评论区试调：一级评论清晰，楼中楼保持紧凑。 */
export const COMMENT_BODY_SIZE: number = 15;
export const COMMENT_BODY_LINE_HEIGHT: number = 22.5;
export const COMMENT_NICKNAME_SIZE: number = 14;
export const SUB_REPLY_BODY_SIZE: number = 14;
export const SUB_REPLY_LINE_HEIGHT: number = 21;
/** 仅预览：14fp 字号不变，行间留白缩小 1/3，保留 18vp 表情空间 */
export const SUB_REPLY_PREVIEW_LINE_HEIGHT: number =
  SUB_REPLY_BODY_SIZE + (SUB_REPLY_LINE_HEIGHT - SUB_REPLY_BODY_SIZE) * 2 / 3;
