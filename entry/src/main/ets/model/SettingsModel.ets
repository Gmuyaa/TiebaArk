/** 设置分类、入口、检索索引与展示文案的纯逻辑模型。 */

/** 设置页的分类、内容页与选项页。`NONE` = 入口列表。枚举值持久化/稳定，不得复用已退役编号。 */
export enum SettingsPane {
  NONE = 0,
  /** 材质厚度 */
  MATERIAL = 1,
  /** 帖子底栏 */
  ACTION_BAR = 2,
  /** 首页顶栏 */
  TOP_NAV = 3,
  /** 关于 */
  ABOUT = 4,
  DARK_MODE = 5,
  ACCOUNT = 7,
  APPEARANCE = 8,
  BROWSING = 9,
  FONT_SIZE = 12,
  CACHE = 13,
  /** 已退役入口：设置-通知已移除，仅保留消息-系统消息-通知设置。 */
  MESSAGE = 14,
  TAILS = 15,
  FORBIDDEN_FORUMS = 16,
  PRIVACY_MARKS = 17,
  APP_PERMISSIONS = 18,
  IMAGE_WATERMARK = 19,
  PRIVACY_SETTINGS = 21,
  DATA_USE = 22,
  VERSION = 23,
  OFFICIAL_MESSAGES = 24,
  BLOCK_MANAGE = 25,
  FORUM_LEVEL = 26,
  SIGN_SETTINGS = 27,
  /** 已退役分类编号，保留不复用。 */
  PERSONALIZATION = 28,
  HARMONY_FEATURES = 29,
  OTHER_SETTINGS = 30,
  FORUM_DEFAULT_TAB = 31,
  HDS_MATERIAL = 32,
  /** 已退役页面：隐私设置「隐藏的帖子」入口与面板已移除，编号保留不复用。 */
  HIDDEN_THREADS = 33,
  IMAGE_MENU = 34,
  MOTION = 35,
  /** 已退役中转页：单手握姿迁至「通用」，动效直达「动效」。 */
  INTERACTION = 36,
  /** 已退役顶层分类。 */
  POSTING = 37,
  NAVIGATION_LAYOUT = 38,
  /** 已退役中转分类。 */
  MATERIAL_EFFECTS = 39,
  /** 已退役选项：旧版横滑图集已移除，统一采用新版图片容器。 */
  IMAGE_LAYOUT = 40,
  IMAGE_QUALITY_WIFI = 41,
  IMAGE_QUALITY_MOBILE = 42,
  GIF_AUTOPLAY = 43,
  DISCLAIMER = 44,
  VOICE_PLAYER_STYLE = 45,
  PRIVACY_FOLLOW_LIST = 46,
  PRIVACY_LIKED_FORUMS = 47,
  PRIVACY_REPLY_WHO = 48,
  THIRD_PARTY_LIBS = 49,
  APP_ICON = 50,
  TOP_BAR_BLUR = 51,
  /** 贴吧发帖状态合并只读页：图片水印 / 小尾巴 / 吧务身份标记。 */
  ACCOUNT_TIEBA_STATUS = 52,
  /** 设置首页一级入口：反馈（GitHub Issues / QQ 群）。 */
  FEEDBACK = 53,
  /** 关于二级子页：更新日志。 */
  CHANGELOG = 54,
  FEED_CARD_STYLE = 55,
  /** 帖子页详情排版样式（一楼一卡 / 经典通栏）。 */
  THREAD_DETAIL_STYLE = 56,
  /** 外观三级子页：沉浸材质（材质等级 / 材质厚度 / 顶栏模糊）。 */
  IMMERSIVE_MATERIAL = 57,
  /** 设置首页一级入口：通用（单手握姿 / 浏览与启动 / 发帖状态）。 */
  GENERAL = 58,
  /** 通用页启动方式选项（直接进入 / 无缝衔接）。 */
  SPLASH_STYLE = 59,
  /** 隐私页私信权限选项。 */
  PRIVACY_MESSAGE_WHO = 60,
  /** 阔直板信息流列数（双列 / 单列）。 */
  SM_WIDE_COLUMNS = 61,
  /** 外观二级子页：视觉主题选择（默认 / 敦煌纸境）。 */
  VISUAL_THEME = 62
}

export enum SettingsEntryKind {
  PANE = 0,
  ACTION = 1,
  INFO = 2,
  SWITCH = 3
}

export const SETTINGS_ACTION_LOGIN: string = 'login';
export const SETTINGS_ACTION_LOGOUT: string = 'logout';

export interface SettingsEntry {
  key: string;
  label: string;
  value: string;
  subtitle?: string;
  kind: SettingsEntryKind;
  pane: SettingsPane;
  action: string;
  enabled: boolean;
  danger: boolean;
  checked?: boolean;
}

export interface SettingsGroup {
  key: string;
  title: string;
  entries: SettingsEntry[];
}

export interface SettingsState {
  loggedIn: boolean;
  visualThemeLabel?: string;
  materialLabel: string;
  hdsMaterialLabel?: string;
  immersiveMaterialLabel?: string;
  topBarBlurLabel?: string;
  actionBarLabel: string;
  topNavLabel: string;
  darkModeLabel: string;
  fontLabel: string;
  appIconLabel?: string;
  forumDefaultTabLabel: string;
  signStrategyLabel?: string;
  splashStyleLabel?: string;
  hideStatusBar: boolean;
  hideTopNavigation: boolean;
  hideBottomNavigation: boolean;
  imageQualityWifiLabel?: string;
  imageQualityMobileLabel?: string;
  gifAutoPlayLabel?: string;
  voicePlayerStyleLabel?: string;
  superResolution: boolean;
  longImageMinimap?: boolean;
  commentRiskWarning?: boolean;
  smartReach?: boolean;
  homeComposeSmartReach?: boolean;
  homeComposeVisible?: boolean;
  homeFollowTabVisible?: boolean;
  forumRefreshVisible?: boolean;
  followRecentVisible?: boolean;
  threadPersonalLevelVisible?: boolean;
  threadForumLevelVisible?: boolean;
  threadBawuBadgeVisible?: boolean;
  imageMenuSmartReach?: boolean;
  imageMenuLongPress?: boolean;
  forumSortSmartReach?: boolean;
  forumTitlePillEnabled?: boolean;
  motionEnabled?: boolean;
  motionSummaryLabel?: string;
  privacyMessageLabel?: string;
  privacyFollowLabel?: string;
  privacyLikeLabel?: string;
  privacyReplyLabel?: string;
  feedCardStyleLabel?: string;
  isSmWide?: boolean;
  smWideColumnsLabel?: string;
  threadDetailStyleLabel?: string;
  cacheLabel: string;
}

export interface SettingsAboutItem {
  label: string;
  value: string;
}

export interface SettingsSearchItem {
  key: string;
  title: string;
  section: string;
  keywords: string;
  targetPane: SettingsPane;
}

export const SETTINGS_APP_VERSION: string = '1.3.1';
export const SETTINGS_VERSION_CODE: string = '2612006';
export const SETTINGS_TARGET_PLATFORM: string = 'HarmonyOS API 26';

function paneEntry(key: string, label: string, value: string, pane: SettingsPane): SettingsEntry {
  return {
    key: key, label: label, value: value, kind: SettingsEntryKind.PANE,
    pane: pane, action: '', enabled: true, danger: false
  };
}

function switchEntry(key: string, label: string, checked: boolean, enabled: boolean = true,
  subtitle: string = ''): SettingsEntry {
  return {
    key: key, label: label, value: '', subtitle: subtitle, kind: SettingsEntryKind.SWITCH,
    pane: SettingsPane.NONE, action: key, enabled: enabled, danger: false, checked: checked
  };
}

/** 设置首页：三卡九项，用卡片留白替代分组小标题，仅为核心状态项保留右侧摘要。 */
export function buildSettingsGroups(state: SettingsState): SettingsGroup[] {
  const appearanceValue: string = state.visualThemeLabel !== undefined && state.visualThemeLabel.trim().length > 0
    ? state.visualThemeLabel.trim()
    : appearanceSummaryOf(state.darkModeLabel, state.fontLabel);
  const motionValue: string = state.motionSummaryLabel !== undefined && state.motionSummaryLabel.trim().length > 0
    ? state.motionSummaryLabel.trim()
    : '柔顺';
  return [
    {
      key: 'visual_motion', title: '', entries: [
        paneEntry('appearance', '外观', appearanceValue, SettingsPane.APPEARANCE),
        paneEntry('navigation_layout', '布局', '', SettingsPane.NAVIGATION_LAYOUT),
        paneEntry('browsing', '媒体', '', SettingsPane.BROWSING),
        paneEntry('motion', '动效', motionValue, SettingsPane.MOTION)
      ]
    },
    {
      key: 'prefs_data', title: '', entries: [
        paneEntry('general', '通用', '', SettingsPane.GENERAL),
        paneEntry('permissions', '隐私', '', SettingsPane.PRIVACY_SETTINGS),
        paneEntry('cache_clean', '缓存', state.cacheLabel, SettingsPane.CACHE)
      ]
    },
    {
      key: 'app_info', title: '', entries: [
        paneEntry('feedback', '反馈', '', SettingsPane.FEEDBACK),
        paneEntry('about', '关于', SETTINGS_APP_VERSION, SettingsPane.ABOUT)
      ]
    }
  ];
}

/** 各分类页中的设置条目。 */
export function buildSettingsCategoryEntries(pane: SettingsPane, state: SettingsState): SettingsEntry[] {
  switch (pane) {
    case SettingsPane.APPEARANCE: {
      const materialSummary: string = state.immersiveMaterialLabel !== undefined &&
        state.immersiveMaterialLabel.trim().length > 0
        ? state.immersiveMaterialLabel.trim()
        : `${state.materialLabel.trim()} · ${state.hdsMaterialLabel ?? '自动'}`;
      return [
        paneEntry('visual_theme', '主题', state.visualThemeLabel ?? '默认', SettingsPane.VISUAL_THEME),
        paneEntry('app_icon', '应用图标', state.appIconLabel ?? '默认', SettingsPane.APP_ICON),
        paneEntry('immersive_material', '沉浸材质', materialSummary, SettingsPane.IMMERSIVE_MATERIAL)
      ];
    }
    case SettingsPane.NAVIGATION_LAYOUT: {
      const entries: SettingsEntry[] = [
        paneEntry('home_top_nav_style', '首页顶栏', state.topNavLabel.trim(), SettingsPane.TOP_NAV),
        paneEntry('feed_card_style', '帖子列表', state.feedCardStyleLabel ?? '卡片', SettingsPane.FEED_CARD_STYLE),
        paneEntry('thread_detail_style', '帖子详情', state.threadDetailStyleLabel ?? '卡片',
          SettingsPane.THREAD_DETAIL_STYLE),
        paneEntry('action_bar_style', '帖子底栏', state.actionBarLabel.trim(), SettingsPane.ACTION_BAR),
        switchEntry('hide_top_navigation', '顶栏', state.hideTopNavigation),
        switchEntry('hide_bottom_navigation', '底栏', state.hideBottomNavigation),
        switchEntry('hide_status_bar', '状态栏', state.hideStatusBar),
        switchEntry('forum_title_pill', '顶栏吧名胶囊', state.forumTitlePillEnabled ?? true),
        switchEntry('home_compose_visible', '首页发帖按钮', state.homeComposeVisible ?? true),
        switchEntry('home_follow_tab_visible', '首页关注频道', state.homeFollowTabVisible ?? true),
        switchEntry('forum_refresh_visible', '吧页刷新按钮', state.forumRefreshVisible ?? true),
        switchEntry('follow_recent_visible', '进吧页我的足迹', state.followRecentVisible ?? true),
        switchEntry('thread_personal_level_visible', '个人等级', state.threadPersonalLevelVisible ?? true),
        switchEntry('thread_forum_level_visible', '吧等级', state.threadForumLevelVisible ?? true),
        switchEntry('thread_bawu_badge_visible', '吧务图标', state.threadBawuBadgeVisible ?? true)
      ];
      if (state.isSmWide === true) {
        entries.splice(2, 0,
          paneEntry('sm_wide_columns', '帖子列数', state.smWideColumnsLabel ?? '双列', SettingsPane.SM_WIDE_COLUMNS));
      }
      return entries;
    }
    case SettingsPane.BROWSING:
      return [
        paneEntry('voice_player_style', '语音样式', state.voicePlayerStyleLabel ?? '进度条',
          SettingsPane.VOICE_PLAYER_STYLE),
        paneEntry('image_quality_wifi', 'Wi-Fi 画质', state.imageQualityWifiLabel ?? '原图',
          SettingsPane.IMAGE_QUALITY_WIFI),
        paneEntry('image_quality_mobile', '移动网络画质', state.imageQualityMobileLabel ?? '高清',
          SettingsPane.IMAGE_QUALITY_MOBILE),
        paneEntry('gif_autoplay', '动图自动播放', state.gifAutoPlayLabel ?? '仅 Wi-Fi', SettingsPane.GIF_AUTOPLAY),
        switchEntry('super_resolution', '画质增强按钮', state.superResolution),
        switchEntry('long_image_minimap', '长图导航条', state.longImageMinimap ?? true)
      ];
    case SettingsPane.GENERAL:
      return [
        switchEntry('smart_reach', '智感握姿', state.smartReach ?? true),
        switchEntry('home_compose_smart_reach', '首页发帖按钮', state.homeComposeSmartReach ?? true,
          state.smartReach ?? true),
        switchEntry('forum_sort_smart_reach', '吧页排序按钮', state.forumSortSmartReach ?? true,
          state.smartReach ?? true),
        paneEntry('forum_default_tab', '进吧默认分区', state.forumDefaultTabLabel, SettingsPane.FORUM_DEFAULT_TAB),
        paneEntry('sign_settings', '签到方式', state.signStrategyLabel ?? '逐个签到', SettingsPane.SIGN_SETTINGS),
        paneEntry('splash_style', '启动方式', state.splashStyleLabel ?? '开屏过渡', SettingsPane.SPLASH_STYLE),
        switchEntry('comment_risk_warning', '评论风险提示', state.commentRiskWarning ?? true),
        paneEntry('tieba_status', '贴吧发帖状态', '', SettingsPane.ACCOUNT_TIEBA_STATUS)
      ];
    case SettingsPane.PRIVACY_SETTINGS:
      return [
        paneEntry('forbidden_forums', '屏蔽吧', '', SettingsPane.FORBIDDEN_FORUMS),
        paneEntry('block_manage', '黑名单', '', SettingsPane.BLOCK_MANAGE),
        paneEntry('privacy_message', '私信权限', state.privacyMessageLabel ?? '', SettingsPane.PRIVACY_MESSAGE_WHO),
        paneEntry('privacy_reply', '评论权限', state.privacyReplyLabel ?? '', SettingsPane.PRIVACY_REPLY_WHO),
        paneEntry('privacy_follow', '关注与粉丝列表', state.privacyFollowLabel ?? '', SettingsPane.PRIVACY_FOLLOW_LIST),
        paneEntry('privacy_like', '关注的吧', state.privacyLikeLabel ?? '', SettingsPane.PRIVACY_LIKED_FORUMS),
        paneEntry('app_permissions', '系统权限', '', SettingsPane.APP_PERMISSIONS),
        paneEntry('data_use', '数据使用说明', '', SettingsPane.DATA_USE)
      ];
    default:
      return [];
  }
}

/** 本机即时检索索引：每条均指向真实可达页面，支持中文名与口语同义词。 */
const SETTINGS_SEARCH_INDEX: SettingsSearchItem[] = [
  { key: 'search_account', title: '账号与资料', section: '账号', keywords: '登录 退出 头像 昵称 切换 多账号 贴吧id uid', targetPane: SettingsPane.ACCOUNT },
  { key: 'search_theme', title: '主题', section: '外观', keywords: '主题 皮肤 风格 配色 默认 黑白彩 敦煌纸境', targetPane: SettingsPane.VISUAL_THEME },
  { key: 'search_dark_mode', title: '深色模式', section: '外观', keywords: '暗黑 夜间 浅色 深浅色 跟随系统', targetPane: SettingsPane.APPEARANCE },
  { key: 'search_font_size', title: '文字大小', section: '外观', keywords: '字号 字体 缩放 放大 缩小 阅读', targetPane: SettingsPane.APPEARANCE },
  { key: 'search_forum_level', title: '等级标签', section: '外观', keywords: '吧等级 个人等级 徽章 头衔 简约 经典 钻石 宝石 胶囊', targetPane: SettingsPane.APPEARANCE },
  { key: 'search_app_icon', title: '应用图标', section: '外观', keywords: '桌面 图标 换图标 墨绿 松青 蔚蓝', targetPane: SettingsPane.APP_ICON },
  { key: 'search_material', title: '沉浸材质', section: '外观', keywords: '毛玻璃 液态 透明 玻璃 通透度 材质 厚度 超薄 薄 常规 厚 超厚 轻薄 适中 厚重 材质等级 自动 极致 均衡 轻柔 流畅 光感', targetPane: SettingsPane.IMMERSIVE_MATERIAL },
  { key: 'search_top_bar_blur', title: '顶栏模糊', section: '外观 · 沉浸材质', keywords: '毛玻璃 淡雾 通透渐变 沉浸渐变 顶栏柔雾 强度 模糊强度', targetPane: SettingsPane.IMMERSIVE_MATERIAL },
  { key: 'search_top_nav', title: '首页顶栏', section: '布局', keywords: '导航栏 顶栏 大字标题 下拉切换 左侧胶囊 居中胶囊 杂志大字号 大标题下拉 微胶囊', targetPane: SettingsPane.NAVIGATION_LAYOUT },
  { key: 'search_feed_card_style', title: '帖子列表', section: '布局', keywords: '卡片 平铺 通栏 列表 边距 分割线 信息流', targetPane: SettingsPane.NAVIGATION_LAYOUT },
  { key: 'search_sm_wide_columns', title: '帖子列数', section: '布局', keywords: '双列 单列 分栏 阔直板 信息流 列数', targetPane: SettingsPane.NAVIGATION_LAYOUT },
  { key: 'search_thread_detail_style', title: '帖子详情', section: '布局', keywords: '帖子页 帖子页样式 详情 卡片 平铺 通栏 一楼一卡 经典通栏 评论 楼中楼', targetPane: SettingsPane.NAVIGATION_LAYOUT },
  { key: 'search_action_bar', title: '帖子底栏', section: '布局', keywords: '底部 操作栏 沉浸底栏 悬浮展开 弹出式', targetPane: SettingsPane.NAVIGATION_LAYOUT },
  { key: 'search_home_hide', title: '滑动隐藏', section: '布局', keywords: '状态栏 顶栏 底栏 顶部栏 底部栏 沉浸 滚动隐藏 自动隐藏', targetPane: SettingsPane.NAVIGATION_LAYOUT },
  { key: 'search_forum_title_pill', title: '顶栏吧名胶囊', section: '布局', keywords: '吧名 胶囊 顶栏 帖子页 吧页 标题', targetPane: SettingsPane.NAVIGATION_LAYOUT },
  { key: 'search_home_compose', title: '首页发帖按钮', section: '布局', keywords: '悬浮按钮 发帖 隐藏 按钮', targetPane: SettingsPane.NAVIGATION_LAYOUT },
  { key: 'search_home_follow_tab', title: '首页关注频道', section: '布局', keywords: '首页 关注 页签 频道 标签 隐藏', targetPane: SettingsPane.NAVIGATION_LAYOUT },
  { key: 'search_forum_refresh', title: '吧页刷新按钮', section: '布局', keywords: '悬浮按钮 刷新 吧页 隐藏 按钮', targetPane: SettingsPane.NAVIGATION_LAYOUT },
  { key: 'search_follow_recent', title: '进吧页我的足迹', section: '布局', keywords: '进吧 足迹 我的足迹 最近逛的吧 隐藏 历史', targetPane: SettingsPane.NAVIGATION_LAYOUT },
  { key: 'search_thread_badges', title: '帖子页徽章', section: '布局', keywords: '帖子页 个人等级 吧等级 吧务图标 吧主 小吧 徽章 标识 标签 隐藏 显示', targetPane: SettingsPane.NAVIGATION_LAYOUT },
  { key: 'search_voice_style', title: '语音样式', section: '媒体', keywords: '语音 音频 进度条 声波 气泡', targetPane: SettingsPane.BROWSING },
  { key: 'search_image_quality', title: '画质与播放', section: '媒体', keywords: 'wifi 移动网络 移动数据 画质 原图 高清 省流 不自动加载', targetPane: SettingsPane.BROWSING },
  { key: 'search_gif', title: '动图自动播放', section: '媒体', keywords: 'gif 表情 动画 流量', targetPane: SettingsPane.BROWSING },
  { key: 'search_image_viewer', title: '全屏看图', section: '媒体', keywords: '底部底栏 看图工具栏 画质增强按钮 超分按钮 长图导航条 长图定位条 鹰眼', targetPane: SettingsPane.BROWSING },
  { key: 'search_motion', title: '动效', section: '动效', keywords: '动画 动效模式 完整 简约 关闭 弹簧手感 手感风格 回弹阻尼 柔顺 轻快 减弱动态 一镜到底转场 共享元素转场 触控光效 触感反馈 震动', targetPane: SettingsPane.MOTION },
  { key: 'search_smart_reach', title: '智感握姿', section: '通用', keywords: '单手 左手 右手 跟随握姿 首页发帖按钮 悬浮刷新按钮 吧页排序按钮', targetPane: SettingsPane.GENERAL },
  { key: 'search_default_tab', title: '进吧默认分区', section: '通用', keywords: '热门 最新 默认 看帖 排序 分区', targetPane: SettingsPane.GENERAL },
  { key: 'search_sign', title: '签到方式', section: '通用', keywords: '签到方案 一键签到 逐个 官方 混合', targetPane: SettingsPane.GENERAL },
  { key: 'search_splash', title: '启动方式', section: '通用', keywords: '开屏 启动 直接进入 开屏过渡 无缝衔接', targetPane: SettingsPane.GENERAL },
  { key: 'search_comment_risk_warning', title: '评论风险提示', section: '通用', keywords: '评论 提醒 风险 弹窗 风控 不再提示 回复', targetPane: SettingsPane.GENERAL },
  { key: 'search_tieba_status', title: '贴吧发帖状态', section: '通用', keywords: '水印 图片水印 小尾巴 吧务 身份 标记', targetPane: SettingsPane.ACCOUNT_TIEBA_STATUS },
  { key: 'search_forbidden', title: '屏蔽吧', section: '隐私', keywords: '不感兴趣 屏蔽 贴吧', targetPane: SettingsPane.FORBIDDEN_FORUMS },
  { key: 'search_blacklist', title: '黑名单', section: '隐私', keywords: '拉黑 屏蔽用户 禁评 禁私信', targetPane: SettingsPane.BLOCK_MANAGE },
  { key: 'search_privacy_who', title: '互动权限与主页可见性', section: '隐私', keywords: '私信权限 评论权限 关注 粉丝 关注的吧 隐私', targetPane: SettingsPane.PRIVACY_SETTINGS },
  { key: 'search_permissions', title: '系统权限', section: '隐私', keywords: '相册 存储 权限 触感反馈 握姿', targetPane: SettingsPane.APP_PERMISSIONS },
  { key: 'search_data_use', title: '数据使用说明', section: '隐私', keywords: '隐私 凭据 历史 安全', targetPane: SettingsPane.DATA_USE },
  { key: 'search_cache', title: '缓存', section: '缓存', keywords: '清理 空间 存储 临时文件 释放', targetPane: SettingsPane.CACHE },
  { key: 'search_feedback', title: '反馈', section: '反馈', keywords: '反馈 联系 建议 bug issues qq群 交流群', targetPane: SettingsPane.FEEDBACK },
  { key: 'search_about', title: '关于', section: '关于', keywords: '版本 更新 github 关于贴吧', targetPane: SettingsPane.ABOUT },
  { key: 'search_changelog', title: '更新日志', section: '关于', keywords: '更新 日志 版本记录 新功能 修复 变更', targetPane: SettingsPane.CHANGELOG },
  { key: 'search_third_party', title: '第三方库', section: '关于', keywords: '开源 致谢 许可', targetPane: SettingsPane.THIRD_PARTY_LIBS },
  { key: 'search_disclaimer', title: '免责声明', section: '关于', keywords: '条款 协议 声明', targetPane: SettingsPane.DISCLAIMER }
];

/** 按空格拆词的本机大小写不敏感匹配；空查询返回空列表。 */
export function searchSettingsItems(query: string): SettingsSearchItem[] {
  const trimmed: string = query.trim().toLowerCase();
  if (trimmed.length === 0) {
    return [];
  }
  const tokens: string[] = trimmed.split(/\s+/).filter((token: string): boolean => token.length > 0);
  if (tokens.length === 0) {
    return [];
  }
  const results: SettingsSearchItem[] = [];
  for (let i = 0; i < SETTINGS_SEARCH_INDEX.length; i++) {
    const item: SettingsSearchItem = SETTINGS_SEARCH_INDEX[i];
    const haystack: string = `${item.title} ${item.section} ${item.keywords}`.toLowerCase();
    let matched: boolean = true;
    for (let j = 0; j < tokens.length; j++) {
      if (haystack.indexOf(tokens[j]) < 0) {
        matched = false;
        break;
      }
    }
    if (matched) {
      results.push(item);
    }
  }
  return results;
}

/** 设置行 key 包含影响展示的状态值，确保状态变化后 ForEach 重建对应行。 */
export function settingsEntryRenderKey(entry: SettingsEntry): string {
  return `${entry.key}|${entry.label}|${entry.value}|${entry.enabled ? 1 : 0}|${entry.checked ? 1 : 0}`;
}

export function settingsGroupRenderKey(group: SettingsGroup): string {
  return `${group.key}#${group.entries.map(settingsEntryRenderKey).join(',')}`;
}

export function settingsRowHasChevron(entry: SettingsEntry): boolean {
  if (entry.danger) {
    return false;
  }
  if (entry.kind === SettingsEntryKind.INFO) {
    return !entry.enabled;
  }
  if (entry.kind === SettingsEntryKind.SWITCH) {
    return false;
  }
  return true;
}

export function settingsPaneTitle(pane: SettingsPane): string {
  switch (pane) {
    case SettingsPane.FORUM_LEVEL:
      return '等级标签';
    case SettingsPane.SIGN_SETTINGS:
      return '签到方式';
    case SettingsPane.SPLASH_STYLE:
      return '启动方式';
    case SettingsPane.MATERIAL:
      return '材质厚度';
    case SettingsPane.HDS_MATERIAL:
      return '材质等级';
    case SettingsPane.IMMERSIVE_MATERIAL:
      return '沉浸材质';
    case SettingsPane.ACTION_BAR:
      return '帖子底栏';
    case SettingsPane.FEED_CARD_STYLE:
      return '帖子列表';
    case SettingsPane.THREAD_DETAIL_STYLE:
      return '帖子详情';
    case SettingsPane.TOP_NAV:
      return '首页顶栏';
    case SettingsPane.IMAGE_MENU:
      return '操作菜单';
    case SettingsPane.IMAGE_LAYOUT:
      return '图片排布';
    case SettingsPane.IMAGE_QUALITY_WIFI:
      return 'Wi-Fi 画质';
    case SettingsPane.IMAGE_QUALITY_MOBILE:
      return '移动网络画质';
    case SettingsPane.GIF_AUTOPLAY:
      return '动图自动播放';
    case SettingsPane.VOICE_PLAYER_STYLE:
      return '语音样式';
    case SettingsPane.FORUM_DEFAULT_TAB:
      return '进吧默认分区';
    case SettingsPane.DARK_MODE:
      return '深色模式';
    case SettingsPane.ABOUT:
      return '关于';
    case SettingsPane.FEEDBACK:
      return '反馈';
    case SettingsPane.CHANGELOG:
      return '更新日志';
    case SettingsPane.DISCLAIMER:
      return '免责声明';
    case SettingsPane.THIRD_PARTY_LIBS:
      return '第三方库';
    case SettingsPane.ACCOUNT:
      return '账号与资料';
    case SettingsPane.ACCOUNT_TIEBA_STATUS:
      return '贴吧发帖状态';
    case SettingsPane.APPEARANCE:
      return '外观';
    case SettingsPane.VISUAL_THEME:
      return '主题';
    case SettingsPane.BROWSING:
      return '媒体';
    case SettingsPane.GENERAL:
      return '通用';
    case SettingsPane.INTERACTION:
      return '通用';
    case SettingsPane.POSTING:
      return '通用';
    case SettingsPane.NAVIGATION_LAYOUT:
      return '布局';
    case SettingsPane.MATERIAL_EFFECTS:
      return '沉浸材质';
    case SettingsPane.APP_ICON:
      return '应用图标';
    case SettingsPane.TOP_BAR_BLUR:
      return '顶栏模糊';
    case SettingsPane.HARMONY_FEATURES:
      return '通用';
    case SettingsPane.MOTION:
      return '动效';
    case SettingsPane.PERSONALIZATION:
      return '外观';
    case SettingsPane.OTHER_SETTINGS:
      return '通用';
    case SettingsPane.FONT_SIZE:
      return '文字大小';
    case SettingsPane.CACHE:
      return '缓存';
    case SettingsPane.MESSAGE:
      return '通知';
    case SettingsPane.TAILS:
      return '小尾巴';
    case SettingsPane.FORBIDDEN_FORUMS:
      return '屏蔽吧';
    case SettingsPane.BLOCK_MANAGE:
      return '黑名单';
    case SettingsPane.HIDDEN_THREADS:
      return '隐藏的帖子';
    case SettingsPane.PRIVACY_MARKS:
      return '吧务身份标记';
    case SettingsPane.IMAGE_WATERMARK:
      return '图片水印';
    case SettingsPane.APP_PERMISSIONS:
      return '系统权限';
    case SettingsPane.PRIVACY_SETTINGS:
      return '隐私';
    case SettingsPane.PRIVACY_MESSAGE_WHO:
      return '私信权限';
    case SettingsPane.PRIVACY_FOLLOW_LIST:
      return '关注与粉丝列表';
    case SettingsPane.PRIVACY_LIKED_FORUMS:
      return '关注的吧';
    case SettingsPane.PRIVACY_REPLY_WHO:
      return '评论权限';
    case SettingsPane.DATA_USE:
      return '数据使用说明';
    case SettingsPane.VERSION:
      return '版本详情';
    case SettingsPane.OFFICIAL_MESSAGES:
      return '官方账号消息提醒';
    case SettingsPane.NONE:
    default:
      return '设置';
  }
}

/** 内容页和选项菜单的逻辑父页；全站常规设置控制在两层以内，仅「外观 → 沉浸材质」收拢为三层。 */
export function settingsParentPane(pane: SettingsPane): SettingsPane {
  switch (pane) {
    case SettingsPane.VISUAL_THEME:
    case SettingsPane.APP_ICON:
    case SettingsPane.DARK_MODE:
    case SettingsPane.FONT_SIZE:
    case SettingsPane.FORUM_LEVEL:
    case SettingsPane.IMMERSIVE_MATERIAL:
      return SettingsPane.APPEARANCE;
    case SettingsPane.MATERIAL:
    case SettingsPane.HDS_MATERIAL:
    case SettingsPane.TOP_BAR_BLUR:
      return SettingsPane.IMMERSIVE_MATERIAL;
    case SettingsPane.TOP_NAV:
    case SettingsPane.ACTION_BAR:
    case SettingsPane.FEED_CARD_STYLE:
    case SettingsPane.THREAD_DETAIL_STYLE:
      return SettingsPane.NAVIGATION_LAYOUT;
    case SettingsPane.IMAGE_MENU:
    case SettingsPane.IMAGE_QUALITY_WIFI:
    case SettingsPane.IMAGE_QUALITY_MOBILE:
    case SettingsPane.GIF_AUTOPLAY:
    case SettingsPane.VOICE_PLAYER_STYLE:
      return SettingsPane.BROWSING;
    case SettingsPane.FORUM_DEFAULT_TAB:
    case SettingsPane.SIGN_SETTINGS:
    case SettingsPane.SPLASH_STYLE:
    case SettingsPane.ACCOUNT_TIEBA_STATUS:
    case SettingsPane.IMAGE_WATERMARK:
    case SettingsPane.TAILS:
    case SettingsPane.PRIVACY_MARKS:
      return SettingsPane.GENERAL;
    case SettingsPane.FORBIDDEN_FORUMS:
    case SettingsPane.BLOCK_MANAGE:
    case SettingsPane.HIDDEN_THREADS:
    case SettingsPane.PRIVACY_MESSAGE_WHO:
    case SettingsPane.PRIVACY_FOLLOW_LIST:
    case SettingsPane.PRIVACY_LIKED_FORUMS:
    case SettingsPane.PRIVACY_REPLY_WHO:
    case SettingsPane.APP_PERMISSIONS:
    case SettingsPane.DATA_USE:
      return SettingsPane.PRIVACY_SETTINGS;
    case SettingsPane.VERSION:
    case SettingsPane.CHANGELOG:
    case SettingsPane.DISCLAIMER:
    case SettingsPane.THIRD_PARTY_LIBS:
      return SettingsPane.ABOUT;
    case SettingsPane.MOTION:
    case SettingsPane.GENERAL:
    default:
      return SettingsPane.NONE;
  }
}

export enum SettingsPanePresentation {
  POPUP = 0,
  PAGE = 1
}

export function settingsPanePresentation(pane: SettingsPane): SettingsPanePresentation {
  switch (pane) {
    case SettingsPane.MATERIAL:
    case SettingsPane.HDS_MATERIAL:
    case SettingsPane.ACTION_BAR:
    case SettingsPane.FEED_CARD_STYLE:
    case SettingsPane.THREAD_DETAIL_STYLE:
    case SettingsPane.TOP_NAV:
    case SettingsPane.DARK_MODE:
    case SettingsPane.FONT_SIZE:
    case SettingsPane.FORUM_LEVEL:
    case SettingsPane.IMAGE_MENU:
    case SettingsPane.FORUM_DEFAULT_TAB:
    case SettingsPane.IMAGE_QUALITY_WIFI:
    case SettingsPane.IMAGE_QUALITY_MOBILE:
    case SettingsPane.GIF_AUTOPLAY:
    case SettingsPane.VOICE_PLAYER_STYLE:
    case SettingsPane.SIGN_SETTINGS:
    case SettingsPane.SPLASH_STYLE:
    case SettingsPane.PRIVACY_MESSAGE_WHO:
    case SettingsPane.PRIVACY_FOLLOW_LIST:
    case SettingsPane.PRIVACY_LIKED_FORUMS:
    case SettingsPane.PRIVACY_REPLY_WHO:
      return SettingsPanePresentation.POPUP;
    case SettingsPane.VISUAL_THEME:
    case SettingsPane.IMMERSIVE_MATERIAL:
    case SettingsPane.GENERAL:
    case SettingsPane.MOTION:
    case SettingsPane.ABOUT:
    case SettingsPane.NONE:
    default:
      return SettingsPanePresentation.PAGE;
  }
}

export function settingsPageTitle(pane: SettingsPane): string {
  return settingsPanePresentation(pane) === SettingsPanePresentation.PAGE
    ? settingsPaneTitle(pane)
    : settingsPaneTitle(SettingsPane.NONE);
}

export interface SettingsOptionItem {
  key: string;
  label: string;
  selected: boolean;
  enabled?: boolean;
}

export function buildOptions(labels: string[], currentIndex: number, keyPrefix: string,
  disabledIndices: number[] = []): SettingsOptionItem[] {
  const items: SettingsOptionItem[] = [];
  for (let i = 0; i < labels.length; i++) {
    items.push({
      key: `${keyPrefix}_${i}`,
      label: labels[i],
      selected: i === currentIndex,
      enabled: disabledIndices.indexOf(i) < 0
    });
  }
  return items;
}

export function aboutItems(): SettingsAboutItem[] {
  return [
    { label: '版本', value: SETTINGS_APP_VERSION },
    { label: '版本代码', value: SETTINGS_VERSION_CODE },
    { label: '目标平台', value: SETTINGS_TARGET_PLATFORM }
  ];
}

export function aboutNotes(): string[] {
  return [
    '设备标识：应用会在本机生成匿名设备标识，用于正常请求贴吧服务。',
    '登录凭据：登录信息仅保存于本机系统安全存储中，不写入配置文件、不记录日志，也不上传第三方；退出登录后即清除。',
    '浏览记录：访问过的帖子与贴吧仅保存在本机，用于「浏览历史」与进吧页「我的足迹」。'
  ];
}

export function appearanceSummaryOf(darkModeLabel: string, fontLabel: string): string {
  const font: string = fontLabel.trim();
  if (font.length > 0 && font !== '跟随系统') {
    return `字号 ${font}`;
  }
  const theme: string = darkModeLabel.trim();
  if (theme === '深色模式') {
    return '深色主题';
  }
  if (theme === '浅色模式') {
    return '浅色主题';
  }
  return theme.length > 0 ? '主题随系统' : '';
}

export function browsingSummaryOf(topNavLabel: string): string {
  return topNavLabel.trim();
}
