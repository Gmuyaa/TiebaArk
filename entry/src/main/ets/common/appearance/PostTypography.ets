/** 帖子文字层级：正文 15.5fp，昵称 14fp，标题 17.5fp（与默认及纸境主题统一）。 */
export const POST_BODY_SIZE: number = 15.5;
export const POST_BODY_LINE_HEIGHT: number = 24;
export const POST_NICKNAME_SIZE: number = 14;
export const POST_TITLE_SIZE: number = 17.5;
export const POST_TITLE_LINE_HEIGHT: number = 24.5;

/** 评论区字阶：一级评论与主帖正文一致，楼中楼保持紧凑。 */
export const COMMENT_BODY_SIZE: number = 15.5;
export const COMMENT_BODY_LINE_HEIGHT: number = 23.25;
export const COMMENT_NICKNAME_SIZE: number = 14;
export const SUB_REPLY_BODY_SIZE: number = 14;
export const SUB_REPLY_LINE_HEIGHT: number = 21;
/** 预览区行高：1.6 倍字号（14fp × 1.6 = 22.4fp） */
export const SUB_REPLY_PREVIEW_LINE_HEIGHT: number = SUB_REPLY_BODY_SIZE * 1.6;
