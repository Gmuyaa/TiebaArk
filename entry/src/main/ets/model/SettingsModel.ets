/** 设置分类、入口、检索索引与展示文案的纯逻辑模型。 */

/** 设置页的分类、内容页与选项页。`NONE` = 入口列表。枚举值持久化/稳定，不得复用已退役编号。 */
export enum SettingsPane {
  NONE = 0,
  /** 玻璃通透度（原沉浸材质厚度） */
  MATERIAL = 1,
  /** 帖子页底栏样式 */
  ACTION_BAR = 2,
  /** 首页顶栏样式 */
  TOP_NAV = 3,
  /** 关于贴吧Ark */
  ABOUT = 4,
  DARK_MODE = 5,
  /** 吧页分类栏样式（经典 / 胶囊 / 长胶囊 / 悬浮） */
  FORUM_TABS_STYLE = 6,
  ACCOUNT = 7,
  APPEARANCE = 8,
  BROWSING = 9,
  FONT_SIZE = 12,
  CACHE = 13,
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
  HIDDEN_THREADS = 33,
  IMAGE_MENU = 34,
  MOTION = 35,
  INTERACTION = 36,
  /** 已退役顶层分类（可编辑的签到方式并入浏览与看图，只读发帖状态合并至账号与资料）。 */
  POSTING = 37,
  NAVIGATION_LAYOUT = 38,
  /** 已退役中转分类（玻璃通透度与顶栏模糊并入界面与布局，低阶兼容材质折叠入高级动效页）。 */
  MATERIAL_EFFECTS = 39,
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
  /** 消息与互动下的合并只读页：图片水印 / 小尾巴 / 吧务身份标记。 */
  ACCOUNT_TIEBA_STATUS = 52,
  /** 设置首页一级入口：反馈与联系（GitHub Issues / QQ 群）。 */
  FEEDBACK = 53,
  /** 关于贴吧Ark 二级子页：更新日志。 */
  CHANGELOG = 54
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
  topBarBlurLabel?: string;
  actionBarLabel: string;
  topNavLabel: string;
  darkModeLabel: string;
  fontLabel: string;
  appIconLabel?: string;
  forumDefaultTabLabel: string;
  imageLayoutLabel?: string;
  signStrategyLabel?: string;
  hideStatusBar: boolean;
  hideTopNavigation: boolean;
  hideBottomNavigation: boolean;
  imageQualityWifiLabel?: string;
  imageQualityMobileLabel?: string;
  gifAutoPlayLabel?: string;
  voicePlayerStyleLabel?: string;
  superResolution: boolean;
  longImageMinimap?: boolean;
  smartReach?: boolean;
  homeComposeSmartReach?: boolean;
  homeComposeVisible?: boolean;
  followRecentVisible?: boolean;
  imageMenuSmartReach?: boolean;
  imageMenuLongPress?: boolean;
  forumTabsSmartReach?: boolean;
  forumTabsFloating?: boolean;
  forumTitlePillEnabled?: boolean;
  forumTabsStyle?: number;
  forumTabsStyleLabel?: string;
  motionEnabled?: boolean;
  privacyFollowLabel?: string;
  privacyLikeLabel?: string;
  privacyReplyLabel?: string;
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

export const SETTINGS_APP_VERSION: string = '1.0.275';
export const SETTINGS_VERSION_CODE: string = '2611127';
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

/** 设置首页：按用户目的聚合成三张柔和分组卡片，右侧展示核心实时状态。 */
export function buildSettingsGroups(state: SettingsState): SettingsGroup[] {
  const appearanceValue: string = state.visualThemeLabel !== undefined && state.visualThemeLabel.trim().length > 0
    ? state.visualThemeLabel.trim()
    : appearanceSummaryOf(state.darkModeLabel, state.fontLabel);
  const browsingValue: string = state.imageLayoutLabel !== undefined ? state.imageLayoutLabel.trim() : '';
  return [
    {
      key: 'experience', title: '个性与体验', entries: [
        paneEntry('appearance', '外观与显示', appearanceValue, SettingsPane.APPEARANCE),
        paneEntry('navigation_layout', '界面与布局', state.topNavLabel.trim(), SettingsPane.NAVIGATION_LAYOUT),
        paneEntry('browsing', '浏览与看图', browsingValue, SettingsPane.BROWSING)
      ]
    },
    {
      key: 'social', title: '社交与隐私', entries: [
        paneEntry('messages', '消息与互动', '', SettingsPane.MESSAGE),
        paneEntry('permissions', '屏蔽与隐私', '', SettingsPane.PRIVACY_SETTINGS)
      ]
    },
    {
      key: 'system', title: '交互与系统', entries: [
        paneEntry('interaction', '操作与动效', '', SettingsPane.INTERACTION),
        paneEntry('cache_clean', '缓存清理', state.cacheLabel, SettingsPane.CACHE),
        paneEntry('feedback', '反馈与联系', '', SettingsPane.FEEDBACK),
        paneEntry('about', '关于贴吧Ark', SETTINGS_APP_VERSION, SettingsPane.ABOUT)
      ]
    }
  ];
}

/** 各分类页中的设置条目；视觉主题/深浅模式/字号/等级标签由外观页可视化卡片直接渲染。 */
export function buildSettingsCategoryEntries(pane: SettingsPane, state: SettingsState): SettingsEntry[] {
  switch (pane) {
    case SettingsPane.APPEARANCE:
      return [
        paneEntry('app_icon', '应用图标', state.appIconLabel ?? '默认', SettingsPane.APP_ICON),
        paneEntry('material_mode', '沉浸材质厚度', state.materialLabel.trim(), SettingsPane.MATERIAL),
        paneEntry('hds_material_level', '沉浸材质档位', state.hdsMaterialLabel ?? '精美', SettingsPane.HDS_MATERIAL),
        paneEntry('top_bar_blur', '顶栏模糊', state.topBarBlurLabel ?? '沉浸渐变 · 80', SettingsPane.TOP_BAR_BLUR)
      ];
    case SettingsPane.NAVIGATION_LAYOUT:
      return [
        paneEntry('home_top_nav_style', '首页顶栏样式', state.topNavLabel.trim(), SettingsPane.TOP_NAV),
        paneEntry('action_bar_style', '帖子页底栏', state.actionBarLabel.trim(), SettingsPane.ACTION_BAR),
        paneEntry('forum_tabs_style', '吧页分类栏', state.forumTabsStyleLabel ?? '悬浮', SettingsPane.FORUM_TABS_STYLE),
        switchEntry('forum_title_pill', '顶栏吧名胶囊', state.forumTitlePillEnabled ?? true),
        switchEntry('home_compose_visible', '显示首页发帖按钮', state.homeComposeVisible ?? true),
        switchEntry('follow_recent_visible', '显示我的足迹', state.followRecentVisible ?? true),
        switchEntry('hide_top_navigation', '滑动隐藏顶部栏', state.hideTopNavigation),
        switchEntry('hide_bottom_navigation', '滑动隐藏底部栏', state.hideBottomNavigation),
        switchEntry('hide_status_bar', '滑动隐藏状态栏', state.hideStatusBar)
      ];
    case SettingsPane.BROWSING:
      return [
        paneEntry('forum_default_tab', '进吧默认分区', state.forumDefaultTabLabel, SettingsPane.FORUM_DEFAULT_TAB),
        paneEntry('image_layout', '帖子图片排布', state.imageLayoutLabel ?? '紧凑纵排', SettingsPane.IMAGE_LAYOUT),
        paneEntry('voice_player_style', '语音条样式', state.voicePlayerStyleLabel ?? '滑块条',
          SettingsPane.VOICE_PLAYER_STYLE),
        paneEntry('sign_settings', '签到方式', state.signStrategyLabel ?? '逐个签到', SettingsPane.SIGN_SETTINGS),
        paneEntry('image_quality_wifi', 'Wi-Fi 图片画质', state.imageQualityWifiLabel ?? '原图',
          SettingsPane.IMAGE_QUALITY_WIFI),
        paneEntry('image_quality_mobile', '移动数据图片画质', state.imageQualityMobileLabel ?? '高清',
          SettingsPane.IMAGE_QUALITY_MOBILE),
        paneEntry('gif_autoplay', '动图自动播放', state.gifAutoPlayLabel ?? '仅 Wi-Fi', SettingsPane.GIF_AUTOPLAY),
        paneEntry('image_menu', '看图操作菜单', state.imageMenuLongPress ? '长按显示' : '常显胶囊',
          SettingsPane.IMAGE_MENU),
        switchEntry('super_resolution', '显示超分按钮', state.superResolution),
        switchEntry('long_image_minimap', '显示长图定位条', state.longImageMinimap ?? true)
      ];
    case SettingsPane.INTERACTION:
      return [
        switchEntry('smart_reach', '智感握姿', state.smartReach ?? true),
        switchEntry('home_compose_smart_reach', '首页发帖按钮跟随握姿', state.homeComposeSmartReach ?? true,
          state.smartReach ?? true),
        switchEntry('forum_tabs_smart_reach', '吧页分类胶囊跟随握姿', state.forumTabsSmartReach ?? true,
          state.smartReach ?? true),
        switchEntry('image_menu_smart_reach', '看图胶囊跟随握姿', state.imageMenuSmartReach ?? true,
          state.smartReach ?? true),
        switchEntry('motion_enabled', '界面动效', state.motionEnabled ?? true),
        paneEntry('motion', '细分动效设置', '', SettingsPane.MOTION)
      ];
    case SettingsPane.PRIVACY_SETTINGS:
      return [
        paneEntry('forbidden_forums', '屏蔽吧', '', SettingsPane.FORBIDDEN_FORUMS),
        paneEntry('block_manage', '黑名单', '', SettingsPane.BLOCK_MANAGE),
        paneEntry('hidden_threads', '隐藏的帖子', '', SettingsPane.HIDDEN_THREADS),
        paneEntry('privacy_follow', '关注与粉丝列表', state.privacyFollowLabel ?? '', SettingsPane.PRIVACY_FOLLOW_LIST),
        paneEntry('privacy_like', '关注的吧', state.privacyLikeLabel ?? '', SettingsPane.PRIVACY_LIKED_FORUMS),
        paneEntry('privacy_reply', '谁可以评论我的贴子', state.privacyReplyLabel ?? '', SettingsPane.PRIVACY_REPLY_WHO),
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
  { key: 'search_tieba_status', title: '贴吧发帖状态', section: '消息与互动', keywords: '水印 图片水印 小尾巴 吧务 身份 标记 只读', targetPane: SettingsPane.ACCOUNT_TIEBA_STATUS },
  { key: 'search_theme', title: '视觉主题', section: '外观与显示', keywords: '颜色 配色 皮肤 经典鸿蒙 敦煌纸境 雾松 烟紫 砂陶 晴空 莓果 橘光', targetPane: SettingsPane.APPEARANCE },
  { key: 'search_dark_mode', title: '深色模式', section: '外观与显示', keywords: '暗黑 夜间 浅色 深浅色 跟随系统', targetPane: SettingsPane.APPEARANCE },
  { key: 'search_font_size', title: '字体大小', section: '外观与显示', keywords: '字号 缩放 放大 缩小 阅读', targetPane: SettingsPane.APPEARANCE },
  { key: 'search_forum_level', title: '吧等级标签', section: '外观与显示', keywords: '等级 徽章 头衔 简洁 官方', targetPane: SettingsPane.APPEARANCE },
  { key: 'search_app_icon', title: '应用图标', section: '外观与显示', keywords: '桌面 图标 换图标 墨绿 松青 蔚蓝', targetPane: SettingsPane.APP_ICON },
  { key: 'search_top_nav', title: '首页顶栏样式', section: '界面与布局', keywords: '导航栏 顶栏 官方沉浸 一体玻璃 双排', targetPane: SettingsPane.NAVIGATION_LAYOUT },
  { key: 'search_action_bar', title: '帖子页底栏', section: '界面与布局', keywords: '底部 操作栏 分离式 弹出式', targetPane: SettingsPane.NAVIGATION_LAYOUT },
  { key: 'search_forum_tabs', title: '吧页分类栏', section: '界面与布局', keywords: '分类 经典 吸顶 胶囊 长胶囊 悬浮 页签', targetPane: SettingsPane.NAVIGATION_LAYOUT },
  { key: 'search_forum_title_pill', title: '顶栏吧名胶囊', section: '界面与布局', keywords: '吧名 胶囊 顶栏 帖子页 吧页 标题', targetPane: SettingsPane.NAVIGATION_LAYOUT },
  { key: 'search_home_compose', title: '显示首页发帖按钮', section: '界面与布局', keywords: '悬浮按钮 发帖 隐藏 按钮', targetPane: SettingsPane.NAVIGATION_LAYOUT },
  { key: 'search_follow_recent', title: '显示我的足迹', section: '界面与布局', keywords: '进吧 足迹 最近逛的吧 隐藏 历史', targetPane: SettingsPane.NAVIGATION_LAYOUT },
  { key: 'search_home_hide', title: '首页滑动自动隐藏', section: '界面与布局', keywords: '状态栏 顶部栏 底部栏 沉浸 滚动隐藏', targetPane: SettingsPane.NAVIGATION_LAYOUT },
  { key: 'search_top_bar_blur', title: '顶栏模糊', section: '外观与显示', keywords: '毛玻璃 高斯 渐隐 模糊强度 灵敏度', targetPane: SettingsPane.TOP_BAR_BLUR },
  { key: 'search_material', title: '沉浸材质厚度与档位', section: '外观与显示', keywords: '玻璃 通透度 材质 厚度 超薄 超厚 沉浸光感 精美 轻柔 流畅', targetPane: SettingsPane.APPEARANCE },
  { key: 'search_default_tab', title: '进吧默认分区', section: '浏览与看图', keywords: '热门 最新 默认 看贴 排序', targetPane: SettingsPane.BROWSING },
  { key: 'search_image_layout', title: '帖子图片排布', section: '浏览与看图', keywords: '紧凑纵排 横向图集 新版 旧版 配图', targetPane: SettingsPane.BROWSING },
  { key: 'search_voice_style', title: '语音条样式', section: '浏览与看图', keywords: '语音 音频 滑块 波形 气泡', targetPane: SettingsPane.BROWSING },
  { key: 'search_sign', title: '签到方式', section: '浏览与看图', keywords: '签到方案 一键签到 逐个 官方 混合', targetPane: SettingsPane.BROWSING },
  { key: 'search_image_quality', title: '图片画质与流量', section: '浏览与看图', keywords: 'wifi 移动数据 原图 高清 省流 不自动加载', targetPane: SettingsPane.BROWSING },
  { key: 'search_gif', title: '动图自动播放', section: '浏览与看图', keywords: 'gif 表情 动画 流量', targetPane: SettingsPane.BROWSING },
  { key: 'search_image_viewer', title: '全屏看图（菜单 / 超分 / 长图定位）', section: '浏览与看图', keywords: '长按 胶囊 超分 清晰度 长图 定位条 鹰眼', targetPane: SettingsPane.BROWSING },
  { key: 'search_message', title: '消息与互动', section: '社交与隐私', keywords: '私信 接收范围 好友 提醒 消息设置', targetPane: SettingsPane.MESSAGE },
  { key: 'search_official_msg', title: '官方账号消息提醒', section: '消息与互动', keywords: '官方 通知 公告', targetPane: SettingsPane.OFFICIAL_MESSAGES },
  { key: 'search_forbidden', title: '屏蔽吧', section: '屏蔽与隐私', keywords: '不感兴趣 屏蔽 贴吧', targetPane: SettingsPane.FORBIDDEN_FORUMS },
  { key: 'search_blacklist', title: '黑名单', section: '屏蔽与隐私', keywords: '拉黑 屏蔽用户 禁评 禁私信', targetPane: SettingsPane.BLOCK_MANAGE },
  { key: 'search_hidden_threads', title: '隐藏的帖子', section: '屏蔽与隐私', keywords: '隐藏 帖子 取消隐藏', targetPane: SettingsPane.HIDDEN_THREADS },
  { key: 'search_privacy_who', title: '主页与评论权限', section: '屏蔽与隐私', keywords: '关注 粉丝 关注的吧 谁可以评论 隐私', targetPane: SettingsPane.PRIVACY_SETTINGS },
  { key: 'search_permissions', title: '系统权限', section: '屏蔽与隐私', keywords: '相册 存储 权限', targetPane: SettingsPane.APP_PERMISSIONS },
  { key: 'search_data_use', title: '数据使用说明', section: '屏蔽与隐私', keywords: '隐私 凭据 历史 安全', targetPane: SettingsPane.DATA_USE },
  { key: 'search_smart_reach', title: '智感握姿', section: '操作与动效', keywords: '单手 左手 右手 跟随握姿 胶囊', targetPane: SettingsPane.INTERACTION },
  { key: 'search_motion', title: '细分动效设置', section: '操作与动效', keywords: '动画 动效 光效 流光 粒子 高级', targetPane: SettingsPane.MOTION },
  { key: 'search_cache', title: '缓存清理', section: '交互与系统', keywords: '清理 空间 存储 临时文件 释放', targetPane: SettingsPane.CACHE },
  { key: 'search_feedback', title: '反馈与联系', section: '交互与系统', keywords: '反馈 联系 建议 bug issues qq群 交流群', targetPane: SettingsPane.FEEDBACK },
  { key: 'search_about', title: '关于贴吧Ark', section: '交互与系统', keywords: '版本 更新 github', targetPane: SettingsPane.ABOUT },
  { key: 'search_changelog', title: '更新日志', section: '关于贴吧Ark', keywords: '更新 日志 版本记录 新功能 修复 变更', targetPane: SettingsPane.CHANGELOG },
  { key: 'search_third_party', title: '第三方库', section: '关于贴吧Ark', keywords: '开源 致谢 许可', targetPane: SettingsPane.THIRD_PARTY_LIBS },
  { key: 'search_disclaimer', title: '免责声明', section: '关于贴吧Ark', keywords: '条款 协议 声明', targetPane: SettingsPane.DISCLAIMER }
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
      return '吧等级标签';
    case SettingsPane.SIGN_SETTINGS:
      return '签到方式';
    case SettingsPane.MATERIAL:
      return '沉浸材质厚度';
    case SettingsPane.HDS_MATERIAL:
      return '沉浸材质档位';
    case SettingsPane.ACTION_BAR:
      return '帖子页底栏';
    case SettingsPane.TOP_NAV:
      return '首页顶栏样式';
    case SettingsPane.FORUM_TABS_STYLE:
      return '吧页分类栏';
    case SettingsPane.IMAGE_MENU:
      return '看图操作菜单';
    case SettingsPane.IMAGE_LAYOUT:
      return '帖子图片排布';
    case SettingsPane.IMAGE_QUALITY_WIFI:
      return 'Wi-Fi 图片画质';
    case SettingsPane.IMAGE_QUALITY_MOBILE:
      return '移动数据图片画质';
    case SettingsPane.GIF_AUTOPLAY:
      return '动图自动播放';
    case SettingsPane.VOICE_PLAYER_STYLE:
      return '语音条样式';
    case SettingsPane.FORUM_DEFAULT_TAB:
      return '进吧默认分区';
    case SettingsPane.DARK_MODE:
      return '深色模式';
    case SettingsPane.ABOUT:
      return '关于贴吧Ark';
    case SettingsPane.FEEDBACK:
      return '反馈与联系';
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
      return '外观与显示';
    case SettingsPane.BROWSING:
      return '浏览与看图';
    case SettingsPane.INTERACTION:
      return '操作与动效';
    case SettingsPane.POSTING:
      return '发帖与互动';
    case SettingsPane.NAVIGATION_LAYOUT:
      return '界面与布局';
    case SettingsPane.MATERIAL_EFFECTS:
      return '材质效果';
    case SettingsPane.APP_ICON:
      return '应用图标';
    case SettingsPane.TOP_BAR_BLUR:
      return '顶栏模糊';
    case SettingsPane.HARMONY_FEATURES:
      return '鸿蒙特性设置';
    case SettingsPane.MOTION:
      return '细分动效设置';
    case SettingsPane.PERSONALIZATION:
      return '个性化';
    case SettingsPane.OTHER_SETTINGS:
      return '其它设置';
    case SettingsPane.FONT_SIZE:
      return '字体大小';
    case SettingsPane.CACHE:
      return '缓存清理';
    case SettingsPane.MESSAGE:
      return '消息与互动';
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
      return '屏蔽与隐私';
    case SettingsPane.PRIVACY_FOLLOW_LIST:
      return '关注与粉丝列表';
    case SettingsPane.PRIVACY_LIKED_FORUMS:
      return '关注的吧';
    case SettingsPane.PRIVACY_REPLY_WHO:
      return '谁可以评论我的贴子';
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

/** 内容页和选项菜单的逻辑父页；顶栏、系统返回与返回手势共用。 */
export function settingsParentPane(pane: SettingsPane): SettingsPane {
  switch (pane) {
    case SettingsPane.APP_ICON:
    case SettingsPane.DARK_MODE:
    case SettingsPane.FONT_SIZE:
    case SettingsPane.FORUM_LEVEL:
    case SettingsPane.MATERIAL:
    case SettingsPane.HDS_MATERIAL:
    case SettingsPane.TOP_BAR_BLUR:
      return SettingsPane.APPEARANCE;
    case SettingsPane.TOP_NAV:
    case SettingsPane.FORUM_TABS_STYLE:
    case SettingsPane.ACTION_BAR:
      return SettingsPane.NAVIGATION_LAYOUT;
    case SettingsPane.FORUM_DEFAULT_TAB:
    case SettingsPane.IMAGE_MENU:
    case SettingsPane.IMAGE_LAYOUT:
    case SettingsPane.IMAGE_QUALITY_WIFI:
    case SettingsPane.IMAGE_QUALITY_MOBILE:
    case SettingsPane.GIF_AUTOPLAY:
    case SettingsPane.VOICE_PLAYER_STYLE:
    case SettingsPane.SIGN_SETTINGS:
      return SettingsPane.BROWSING;
    case SettingsPane.MOTION:
      return SettingsPane.INTERACTION;
    case SettingsPane.ACCOUNT_TIEBA_STATUS:
    case SettingsPane.IMAGE_WATERMARK:
    case SettingsPane.TAILS:
    case SettingsPane.PRIVACY_MARKS:
    case SettingsPane.OFFICIAL_MESSAGES:
      return SettingsPane.MESSAGE;
    case SettingsPane.FORBIDDEN_FORUMS:
    case SettingsPane.BLOCK_MANAGE:
    case SettingsPane.HIDDEN_THREADS:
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
    case SettingsPane.TOP_NAV:
    case SettingsPane.FORUM_TABS_STYLE:
    case SettingsPane.DARK_MODE:
    case SettingsPane.FONT_SIZE:
    case SettingsPane.FORUM_LEVEL:
    case SettingsPane.IMAGE_MENU:
    case SettingsPane.FORUM_DEFAULT_TAB:
    case SettingsPane.IMAGE_LAYOUT:
    case SettingsPane.IMAGE_QUALITY_WIFI:
    case SettingsPane.IMAGE_QUALITY_MOBILE:
    case SettingsPane.GIF_AUTOPLAY:
    case SettingsPane.VOICE_PLAYER_STYLE:
    case SettingsPane.SIGN_SETTINGS:
    case SettingsPane.PRIVACY_FOLLOW_LIST:
    case SettingsPane.PRIVACY_LIKED_FORUMS:
    case SettingsPane.PRIVACY_REPLY_WHO:
      return SettingsPanePresentation.POPUP;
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
    '设备标识：应用在本机生成并保存匿名设备标识，用于构造贴吧客户端请求；请求中的设备信息会发送至贴吧服务端。',
    '登录凭据：手动登录得到的 BDUSS 与写操作令牌（tbs）只保存在本机系统级安全存储'
      + '（Asset Store Kit）中，不写入应用配置文件、不打印到日志、不上传任何第三方。'
      + '退出登录会清除这些凭据，但不会重置上面的匿名设备标识。',
    '浏览历史：访问过的帖子会保存在本机，供「浏览历史」页面展示。浏览使用贴吧接口；登录后才可能发出点赞等写请求。'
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
