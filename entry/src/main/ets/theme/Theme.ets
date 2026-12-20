import { visualThemeStore } from '../common/appearance/VisualThemeStore';

/** 主题选择必须在 getter 调用时实时求值，保证切换主题后复用中的组件立即取到新资源。 */
function pickTheme(classic: Resource, paper: Resource): Resource {
  return visualThemeStore.isPaper ? paper : classic;
}

/** 应用配色入口与共享尺寸。默认主题采用黑白中性骨架 + 精准语义彩，敦煌纸境采用暖宣矿物色系。 */
export class AppTheme {
  /** 通知角标：语义红底白字，深浅模式共用 */
  static get NOTIFY_BADGE_BACKGROUND(): Resource {
    return $r('app.color.notify_badge_background');
  }
  static get NOTIFY_BADGE_TEXT(): Resource {
    return $r('app.color.notify_badge_text');
  }
  /** 光边资源仅为历史兼容保留；官方材质下不再自绘光边。 */
  static get FORUM_TAB_GLOW_BORDER(): Resource {
    return $r('app.color.forum_tab_glow_border');
  }
  static get FORUM_TAB_GLOW_SHADOW(): Resource {
    return $r('app.color.forum_tab_glow_shadow');
  }
  static get SR_ACTIVE_BACKGROUND(): Resource {
    return pickTheme($r('app.color.sr_active_background'), $r('app.color.paper_sr_active_background'));
  }
  static get HELP_ANSWER(): Resource {
    return $r('app.color.help_answer_tag');
  }
  /** 主交互强调色：默认主题浅色墨黑 / 深色柔白，敦煌纸境为石青绿 */
  static get ACCENT(): Resource {
    return pickTheme($r('app.color.app_accent'), $r('app.color.paper_app_accent'));
  }
  /** 主强调浅底：计数徽章、选中背景 */
  static get ACCENT_LIGHT(): Resource {
    return pickTheme($r('app.color.app_accent_light'), $r('app.color.paper_app_accent_light'));
  }
  /** 浅底上的强调文字 */
  static get ACCENT_DARK(): Resource {
    return pickTheme($r('app.color.app_accent_dark'), $r('app.color.paper_app_accent_dark'));
  }

  static get ICON(): Resource {
    return pickTheme($r('app.color.app_icon'), $r('app.color.paper_app_icon'));
  }
  /** 页面背景 */
  static get BG(): Resource {
    return pickTheme($r('app.color.app_bg'), $r('app.color.paper_app_bg'));
  }
  /** 卡片底色：比页面底亮一档，维持卡片与页面的分层 */
  static get CARD(): Resource {
    return pickTheme($r('app.color.app_card'), $r('app.color.paper_app_card'));
  }
  static get TEXT_MAIN(): Resource {
    return pickTheme($r('app.color.app_text_main'), $r('app.color.paper_app_text_main'));
  }
  static get TEXT_SUB(): Resource {
    return pickTheme($r('app.color.app_text_sub'), $r('app.color.paper_app_text_sub'));
  }
  static get DIVIDER(): Resource {
    return pickTheme($r('app.color.app_divider'), $r('app.color.paper_app_divider'));
  }
  /** 弱化表面：搜索框、楼中楼、标签 */
  static get SURFACE_MUTED(): Resource {
    return pickTheme($r('app.color.app_surface_muted'), $r('app.color.paper_app_surface_muted'));
  }
  /** 三级说明文字与禁用态 */
  static get TEXT_MUTED(): Resource {
    return pickTheme($r('app.color.app_text_muted'), $r('app.color.paper_app_text_muted'));
  }

  static get TAB_PILL_TEXT(): Resource {
    return pickTheme($r('app.color.app_tab_pill_text'), $r('app.color.paper_app_tab_pill_text'));
  }
  /** 下划线式页签未选中字色 */
  static get TAB_UNDERLINE_TEXT(): Resource {
    return pickTheme($r('app.color.app_tab_underline_text'), $r('app.color.paper_app_tab_underline_text'));
  }
  /** 行内次级链接（如「返回推荐」）字色 */
  static get LINK_HINT(): Resource {
    return pickTheme($r('app.color.app_link_hint'), $r('app.color.paper_app_link_hint'));
  }
  /** 搜索胶囊占位字色 */
  static get SEARCH_HINT(): Resource {
    return pickTheme($r('app.color.app_search_hint'), $r('app.color.paper_app_search_hint'));
  }
  /** 楼中楼与弱化信息字色 */
  static get META_TEXT(): Resource {
    return pickTheme($r('app.color.app_meta_text'), $r('app.color.paper_app_meta_text'));
  }
  /** 吧页页签字色 */
  static get BAR_TAB_TEXT(): Resource {
    return pickTheme($r('app.color.app_bar_tab_text'), $r('app.color.paper_app_bar_tab_text'));
  }
  /** 「我的」页功能行字色 */
  static get TEXT_ROW(): Resource {
    return pickTheme($r('app.color.app_text_row'), $r('app.color.paper_app_text_row'));
  }
  /** 页脚小字 */
  static get TEXT_CAPTION(): Resource {
    return pickTheme($r('app.color.app_text_caption'), $r('app.color.paper_app_text_caption'));
  }
  /** 功能行右箭头 › 的颜色 */
  static get ARROW_ROW(): Resource {
    return pickTheme($r('app.color.app_arrow_row'), $r('app.color.paper_app_arrow_row'));
  }
  /** 消息列表右箭头 */
  static get ARROW_LIST(): Resource {
    return pickTheme($r('app.color.app_arrow_list'), $r('app.color.paper_app_arrow_list'));
  }
  /** 设置页右侧值文字 */
  static get VALUE_TEXT(): Resource {
    return pickTheme($r('app.color.app_value_text'), $r('app.color.paper_app_value_text'));
  }
  /** 设置页右侧细箭头 */
  static get CHEVRON_TINT(): Resource {
    return pickTheme($r('app.color.app_chevron_tint'), $r('app.color.paper_app_chevron_tint'));
  }
  /** 危险项字色（深色对齐官方 detail_error） */
  static get DANGER_TEXT(): Resource {
    return pickTheme($r('app.color.app_danger_text'), $r('app.color.paper_app_danger_text'));
  }
  /** 左滑删除按钮底色（鸿蒙标准删除红 `#E84026`） */
  static get SWIPE_DELETE_BG(): Resource {
    return $r('app.color.swipe_delete_bg');
  }
  /** 设置弹层选项分隔线 */
  static get POPUP_LINE(): Resource {
    return pickTheme($r('app.color.app_popup_line'), $r('app.color.paper_app_popup_line'));
  }
  /** 关于页数据说明字 */
  static get NOTE_TEXT(): Resource {
    return pickTheme($r('app.color.app_note_text'), $r('app.color.paper_app_note_text'));
  }
  /** 头像占位底色 */
  static get AVATAR_BG(): Resource {
    return pickTheme($r('app.color.app_avatar_bg'), $r('app.color.paper_app_avatar_bg'));
  }
  /** 吧页页签条底色 */
  static get FORUM_TAB_BG(): Resource {
    return pickTheme($r('app.color.app_forum_tab_bg'), $r('app.color.paper_app_forum_tab_bg'));
  }
  /** 设置页顶栏渐隐的起始色，透明终点沿用同一页面色相。
   *  ⚠️ 当前无调用点：设置页顶栏已改用官方玻璃材质，保留资源供后续复用。 */
  static get NAV_FADE(): Resource {
    return pickTheme($r('app.color.app_nav_fade'), $r('app.color.paper_app_nav_fade'));
  }

  static get NAV_FADE_CLEAR(): Resource {
    return pickTheme($r('app.color.app_nav_fade_clear'), $r('app.color.paper_app_nav_fade_clear'));
  }
  /** 首页底栏 `gradientMask.maskColor`。
   *  ⚠️ 当前首页底栏不再叠这层蒙层（`Index` 传 `Color.Transparent`），保留资源供后续复用。 */
  static get BOTTOM_BAR_MASK(): Resource {
    return pickTheme($r('app.color.app_bottom_mask'), $r('app.color.paper_app_bottom_mask'));
  }
  /** 消息页分类徽章四组「浅彩底 + 彩字」；深色为深彩底 + 亮字 */
  static get MSG_BADGE_RED_BG(): Resource {
    return pickTheme($r('app.color.app_msg_badge_red_bg'), $r('app.color.paper_emphasis_light'));
  }
  static get MSG_BADGE_RED_FG(): Resource {
    return pickTheme($r('app.color.app_msg_badge_red_fg'), $r('app.color.paper_emphasis'));
  }
  static get MSG_BADGE_ORANGE_BG(): Resource {
    return pickTheme($r('app.color.app_msg_badge_orange_bg'), $r('app.color.paper_gold_light'));
  }
  static get MSG_BADGE_ORANGE_FG(): Resource {
    return pickTheme($r('app.color.app_msg_badge_orange_fg'), $r('app.color.paper_gold'));
  }
  static get MSG_BADGE_GREEN_BG(): Resource {
    return pickTheme($r('app.color.app_msg_badge_green_bg'), $r('app.color.paper_jade_light'));
  }
  static get MSG_BADGE_GREEN_FG(): Resource {
    return pickTheme($r('app.color.app_msg_badge_green_fg'), $r('app.color.paper_jade'));
  }
  static get MSG_BADGE_BLUE_BG(): Resource {
    return pickTheme($r('app.color.app_msg_badge_blue_bg'), $r('app.color.paper_app_accent_light'));
  }
  static get MSG_BADGE_BLUE_FG(): Resource {
    return pickTheme($r('app.color.app_msg_badge_blue_fg'), $r('app.color.paper_app_accent_dark'));
  }
  /** 系统状态栏 / 手势条的内容色（EntryAbility 按 `themeModeStore.isDark` 取值） */
  static get STATUS_BAR_CONTENT(): Resource {
    return $r('app.color.app_status_bar_content');
  }

  /** 情感强调（点赞高亮、醒目标签）与金色、绿色语义分别独立映射，与黑白主强调解耦。 */
  static get EMPHASIS(): Resource {
    return pickTheme($r('app.color.app_emphasis'), $r('app.color.paper_emphasis'));
  }
  static get EMPHASIS_LIGHT(): Resource {
    return pickTheme($r('app.color.app_emphasis_light'), $r('app.color.paper_emphasis_light'));
  }
  static get ON_ACCENT(): Resource {
    return pickTheme($r('app.color.theme_classic_on_accent'), $r('app.color.paper_on_accent'));
  }
  static get ON_EMPHASIS(): Resource {
    return pickTheme($r('app.color.app_on_emphasis'), $r('app.color.paper_on_emphasis'));
  }
  static get GOLD(): Resource {
    return pickTheme($r('app.color.app_gold'), $r('app.color.paper_gold'));
  }
  static get GOLD_LIGHT(): Resource {
    return pickTheme($r('app.color.app_gold_light'), $r('app.color.paper_gold_light'));
  }
  static get JADE(): Resource {
    return pickTheme($r('app.color.app_jade'), $r('app.color.paper_jade'));
  }
  static get JADE_LIGHT(): Resource {
    return pickTheme($r('app.color.app_jade_light'), $r('app.color.paper_jade_light'));
  }
  static get HEADER_START(): Resource {
    return pickTheme($r('app.color.app_card'), $r('app.color.paper_header_start'));
  }
  static get HEADER_END(): Resource {
    return pickTheme($r('app.color.app_card'), $r('app.color.paper_header_end'));
  }
  /** 底部导航未选中前景：默认主题采用克制中性灰，与黑白选中态拉开层次。 */
  static get NAV_TEXT(): Resource {
    return pickTheme($r('app.color.app_nav_text'), $r('app.color.paper_nav_text'));
  }
  /** 底部导航选中前景：默认主题跟随黑白主强调，敦煌纸境使用朱砂暖调。 */
  static get NAV_SELECTED(): Resource {
    return pickTheme($r('app.color.app_accent'), $r('app.color.paper_nav_selected'));
  }

  /** 交互前景、选择与官方材质支持的色调；透明度已包含在资源中。 */
  static get BUSY_ACCENT(): Resource {
    return pickTheme($r('app.color.theme_classic_busy_accent'), $r('app.color.theme_paper_busy_accent'));
  }
  static get SELECTION_BACKGROUND(): Resource {
    return pickTheme($r('app.color.theme_classic_selection_background'), $r('app.color.theme_paper_selection_background'));
  }
  static get MATERIAL_TINT(): Resource {
    return pickTheme($r('app.color.theme_classic_material_tint'), $r('app.color.theme_paper_material_tint'));
  }
  static get TOUCH_LIGHT(): Resource {
    return pickTheme($r('app.color.theme_classic_touch_light'), $r('app.color.theme_paper_touch_light'));
  }
  static get FLOW_EDGE_PRIMARY(): Resource {
    return pickTheme($r('app.color.theme_classic_flow_edge_primary'), $r('app.color.theme_paper_flow_edge_primary'));
  }
  static get FLOW_EDGE_SECONDARY(): Resource {
    return pickTheme($r('app.color.theme_classic_flow_edge_secondary'), $r('app.color.theme_paper_flow_edge_secondary'));
  }
  static get FLOW_BACKGROUND_START(): Resource {
    return pickTheme($r('app.color.theme_classic_flow_background_start'), $r('app.color.theme_paper_flow_background_start'));
  }
  static get FLOW_BACKGROUND_MIDDLE(): Resource {
    return pickTheme($r('app.color.theme_classic_flow_background_middle'), $r('app.color.theme_paper_flow_background_middle'));
  }
  static get FLOW_BACKGROUND_END(): Resource {
    return pickTheme($r('app.color.theme_classic_flow_background_end'), $r('app.color.theme_paper_flow_background_end'));
  }
  static get MEDIA_ACCENT(): Resource {
    return pickTheme($r('app.color.theme_classic_media_accent'), $r('app.color.theme_paper_media_accent'));
  }
  /** 首页顶栏「明度保护层」的渐隐色（页面底 → 透明）。
   *  ⚠️ 当前无调用点：顶栏不再铺这层渐隐，保留资源供后续复用。 */
  static get HOME_TOP_BACKDROP(): Resource {
    return pickTheme($r('app.color.theme_classic_home_top_backdrop'), $r('app.color.theme_paper_home_top_backdrop'));
  }
  static get HOME_TOP_BACKDROP_CLEAR(): Resource {
    return pickTheme($r('app.color.theme_classic_home_top_backdrop_clear'), $r('app.color.theme_paper_home_top_backdrop_clear'));
  }
  /** 发帖按钮的沉浸光感着色：默认主题随深浅呈墨黑 / 柔白反色，圆内图标必须跟随 `ON_ACCENT`。 */
  static get COMPOSE_TINT(): Resource {
    return pickTheme($r('app.color.theme_classic_compose_tint'), $r('app.color.theme_paper_compose_tint'));
  }
  static get FOLLOW_LEVEL_SIGNED_BG(): Resource {
    return pickTheme($r('app.color.follow_level_signed_bg'), $r('app.color.paper_follow_level_signed_bg'));
  }
  static get FOLLOW_LEVEL_UNSIGNED_BG(): Resource {
    return pickTheme($r('app.color.follow_level_unsigned_bg'), $r('app.color.paper_follow_level_unsigned_bg'));
  }

  static readonly PAGE_GUTTER: number = 12;
  static readonly CARD_RADIUS: number = 16;
  static readonly PILL_RADIUS: number = 28;

  /** 悬浮底栏内容高，与 `BAR_SAFE_H` 共同决定 `BAR_TOTAL_H` */
  static readonly BAR_CONTENT_H: number = 56;

  static readonly BAR_SIDE: number = 24;
  /** 悬浮底栏底边到物理屏底的距离 */
  static readonly BAR_SAFE_H: number = 28;

  static readonly BAR_TOTAL_H: number = AppTheme.BAR_CONTENT_H + AppTheme.BAR_SAFE_H;
}

/** 帖子详情页语义颜色；由 base/dark 资源自动跟随系统深浅色。 */
export class DetailTheme {
  /** 评论区昵称色；链接与楼主/吧务标识使用克制靛青 ACCENT。 */
  static get COMMENT_NICKNAME(): Resource {
    return pickTheme($r('app.color.detail_comment_nickname'), $r('app.color.paper_detail_comment_nickname'));
  }
  static get COMMENT_BODY(): Resource {
    return pickTheme($r('app.color.detail_comment_body'), $r('app.color.paper_detail_comment_body'));
  }
  static get COMMENT_META(): Resource {
    return pickTheme($r('app.color.detail_comment_meta'), $r('app.color.paper_detail_comment_meta'));
  }
  static get COMMENT_ACTION(): Resource {
    return pickTheme($r('app.color.detail_comment_action'), $r('app.color.paper_detail_comment_action'));
  }
  static get SUB_REPLY_BODY(): Resource {
    return pickTheme($r('app.color.detail_sub_reply_body'), $r('app.color.paper_detail_sub_reply_body'));
  }
  static get SUB_REPLY_NAME(): Resource {
    return pickTheme($r('app.color.detail_sub_reply_name'), $r('app.color.paper_detail_sub_reply_name'));
  }
  static get SUB_REPLY_BACKGROUND(): Resource {
    return pickTheme($r('app.color.detail_sub_reply_background'), $r('app.color.paper_detail_sub_reply_background'));
  }
  static get AUTHOR_BADGE_TEXT(): Resource {
    return pickTheme($r('app.color.detail_author_badge_text'), $r('app.color.paper_detail_author_badge_text'));
  }
  static get AUTHOR_BADGE_BACKGROUND(): Resource {
    return pickTheme($r('app.color.detail_author_badge_background'), $r('app.color.paper_detail_author_badge_background'));
  }
  static get BOTTOM_FLOAT_SHADOW(): Resource {
    return pickTheme($r('app.color.detail_bottom_float_shadow'), $r('app.color.paper_detail_bottom_float_shadow'));
  }
  static get BG(): Resource {
    return pickTheme($r('app.color.detail_page_background'), $r('app.color.paper_detail_page_background'));
  }
  static get CARD(): Resource {
    return pickTheme($r('app.color.detail_content_background'), $r('app.color.paper_detail_content_background'));
  }
  /** 楼中楼半屏抽屉底色：深色模式使用 #1C1C1E 高亮层级，与背后纯黑页面分层。 */
  static get SHEET_BG(): Resource {
    return pickTheme($r('app.color.detail_sheet_background'), $r('app.color.paper_detail_content_background'));
  }
  /** 楼中楼半屏抽屉顶边微高光：深色模式勾勒 24vp 圆角边界，浅色与纸境模式透明。 */
  static get SHEET_TOP_RIM(): ResourceColor {
    return visualThemeStore.isPaper ? Color.Transparent : $r('app.color.detail_sheet_top_rim');
  }
  static get SURFACE_MUTED(): Resource {
    return pickTheme($r('app.color.detail_secondary_background'), $r('app.color.paper_detail_secondary_background'));
  }
  static get TEXT_MAIN(): Resource {
    return pickTheme($r('app.color.detail_text_primary'), $r('app.color.paper_detail_text_primary'));
  }
  static get TEXT_SUB(): Resource {
    return pickTheme($r('app.color.detail_text_secondary'), $r('app.color.paper_detail_text_secondary'));
  }
  static get TEXT_MUTED(): Resource {
    return pickTheme($r('app.color.detail_text_tertiary'), $r('app.color.paper_detail_text_tertiary'));
  }
  static get DIVIDER(): Resource {
    return pickTheme($r('app.color.detail_divider'), $r('app.color.paper_detail_divider'));
  }
  static get ACCENT(): Resource {
    return pickTheme($r('app.color.detail_accent'), $r('app.color.paper_detail_accent'));
  }
  static get ACCENT_DARK(): Resource {
    return pickTheme($r('app.color.detail_accent'), $r('app.color.paper_detail_accent'));
  }
  static get ACCENT_LIGHT(): Resource {
    return pickTheme($r('app.color.detail_accent_background'), $r('app.color.paper_detail_accent_background'));
  }

  static get ICON(): Resource {
    return pickTheme($r('app.color.detail_icon'), $r('app.color.paper_detail_icon'));
  }
  static get ERROR(): Resource {
    return pickTheme($r('app.color.detail_error'), $r('app.color.paper_detail_error'));
  }
  static readonly OVERLAY: ResourceColor = $r('app.color.detail_overlay');
  static get BOTTOM_BAR(): Resource {
    return pickTheme($r('app.color.detail_bottom_bar_background'), $r('app.color.paper_detail_bottom_bar_background'));
  }

  static get EMOJI_PANEL_TEXT(): Resource {
    return pickTheme($r('app.color.app_emoji_panel_text'), $r('app.color.paper_app_emoji_panel_text'));
  }

  static get FLOAT_SHADOW(): Resource {
    return pickTheme($r('app.color.detail_float_shadow'), $r('app.color.paper_detail_float_shadow'));
  }
  static get EMOJI_PANEL_SUB_TEXT(): Resource {
    return pickTheme($r('app.color.app_emoji_panel_sub_text'), $r('app.color.paper_app_emoji_panel_sub_text'));
  }
  /** 详情页悬浮底栏普通动作前景：纸境深色单独收敛至暖白，不改全局 TEXT_SUB 与 HDS 材质参数。 */
  static get FLOAT_BAR_FG(): Resource {
    return pickTheme($r('app.color.detail_float_bar_fg'), $r('app.color.paper_detail_float_bar_fg'));
  }
}
