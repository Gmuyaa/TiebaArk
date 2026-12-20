/** 共享导航入口。业务组件通过 NavigationService 使用根 NavPathStack。 */

import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { DirectoryKind } from '../model/PageDirectory';
import { getForumAvatar } from '../model/ForumAvatarStore';
import { ForumTab } from '../model/ThreadList';
import { UserProfileInfo } from '../model/UserProfile';
import { addForumVisit } from '../utils/BrowseHistory';

/** 路由名注册表。只登记真实有 Shared 消费者的页面；测试页继续用 debug 常量 */
export class AppRoute {
  static readonly COMPOSE_PAGE: string = 'ComposePage';
  static readonly THREAD_DETAIL: string = 'ThreadDetail';
  static readonly FORUM_PAGE: string = 'ForumPage';
  static readonly FORUM_SQUARE_PAGE: string = 'ForumSquarePage';
  static readonly SEARCH_RESULT_PAGE: string = 'SearchResultPage';
  static readonly SEARCH_PAGE: string = 'SearchPage';
  static readonly MY_LIST_PAGE: string = 'MyListPage';
  static readonly MY_LIKED_PAGE: string = 'MyLikedPage';
  static readonly HOT_TOPIC_PAGE: string = 'HotTopicPage';
  static readonly USER_PAGE: string = 'UserPage';
  static readonly PROFILE_EDIT_PAGE: string = 'ProfileEditPage';
  static readonly DIRECTORY_PAGE: string = 'DirectoryPage';
  static readonly FORUM_MEMBER_PAGE: string = 'ForumMemberPage';
  static readonly NOTIFY_LIST_PAGE: string = 'NotifyListPage';
  static readonly CHAT_PAGE: string = 'ChatPage';
  static readonly CHAT_SETTINGS_PAGE: string = 'ChatSettingsPage';
  static readonly SCAN_PAGE: string = 'ScanPage';
  static readonly VIDEO_FEED_PAGE: string = 'VideoFeedPage';
}

/** 详情页路由参数，由 Index.PageMap 注入。 */
export interface ThreadDetailParams {
  tid: number;
  /** 卡片评论入口：加载完成并布局后定位回复区。 */
  openComments?: boolean;
  /** 吧内视频卡进入沉浸观看，仍共享原帖回复与写操作。 */
  videoMode?: boolean;
  /** 我的回复入口携带真实回复 id；缺省仍按普通首页加载。 */
  targetPid?: number;
  /** 目标回复为楼中楼子回复（`targetPid` 为 `spid`）；置 true 时先经 `/c/f/pb/floor` 反查父楼层。 */
  targetIsSubPost?: boolean;
  /** 列表页已归一化的回复数，先显示；加载完成后以详情响应为准。没有就缺省 */
  replyCount?: number;
  /** 来源吧名兜底；不知道就别传，空串等同缺省 */
  forumName?: string;
}

export interface ForumPageParams {
  /** 吧名。缺省时页面走「没有拿到吧名」空态，不发空请求 */
  forumName?: string;
}

export interface SearchResultParams {
  /** 搜索关键词。缺省/空串时页面走空关键词状态，不发起请求 */
  word?: string;
  /** 吧内搜索的范围（吧名）。缺省/空串 = 全站搜索；只影响请求的 `kw` 与文案，不影响结果解析 */
  forumName?: string;
}

export interface MyListParams {
  /** 列表类型：'history' | 'fav' | 'reply' | 'thread'。缺省时按浏览历史处理 */
  kind?: string;
}

/** 原生话题详情使用榜单提供的 ID 和标题读取公开话题数据。 */
export interface HotTopicParams {
  topicId: number;
  topicName: string;
}

export interface UserPageParams {
  uid: number;
  tab?: number;
  /** 可传原始头像标识或列表中的完整头像 URL；页面只提取已知的头像路径。 */
  portrait?: string;
  name?: string;
}

export interface ProfileEditParams {
  profile?: UserProfileInfo;
}

/**
 * 通知列表页（F-01）的唯一路由参数。
 *
 * `reply`＝回复我，`agree`＝赞我，`at`＝表单/JSON @我；未知值由页面回退到 reply。
 */
export interface NotifyListParams {
  kind?: string;
}

/**
 * 私信会话页参数。
 *
 * `groupIdText` 是 **IM 分组 id 的字符串形式**（64 位，不能用 number 承载）；
 * 其余字段只用于标题与头像的即时占位，进入页面后以握手/同步结果为准。
 */
export interface ChatPageParams {
  /** 已有会话的 IM 分组 id；从个人主页直接开聊时可缺省。 */
  groupIdText?: string;
  peerUidText?: string;
  peerName?: string;
  peerPortrait?: string;
}

export interface ChatSettingsParams {
  groupIdText: string;
  peerUidText?: string;
  peerName?: string;
  peerPortrait?: string;
}

export interface DirectoryPageParams {
  kind: DirectoryKind;
  id: number;
  title?: string;
  forumName?: string;
  fromForum?: boolean;
}

/**
 * 吧成员页（A-01）的唯一路由参数。
 *
 * `forumId` 是**必需**的：官方 `getMemberInfo` 只认 `forum_id`，不认吧名，
 * 所以入口必须先把 fid 拿到（吧页的 `vm.forum.id`）。缺失时页面如实报"拿不到吧 id"，
 * 不发一个必然失败的请求。`forumName` 只用于标题与"点人进主页"的兜底，不参与请求。
 */
export interface ForumMemberPageParams {
  forumId: number;
  forumName?: string;
  title?: string;
}

export interface ComposePageParams {
  forumName?: string;
  forumId?: number;
  forumAvatar?: string;
  tabs?: ForumTab[];
}

const TAG: string = 'NavigationService';

export class NavigationService {
  /** Root 共享导航栈。由 Index 在 aboutToAppear 注入一次 */
  private static stack: NavPathStack | null = null;
  private static hostContext: common.UIAbilityContext | null = null;
  private static forumPrefetcher: ((context: common.UIAbilityContext, forumName: string) => void) | null = null;

  static setForumPrefetcher(context: common.UIAbilityContext | null,
    handler: ((context: common.UIAbilityContext, forumName: string) => void) | null): void {
    NavigationService.hostContext = context;
    NavigationService.forumPrefetcher = handler;
  }

  static openUser(params: UserPageParams): void {
    if (NavigationService.stack === null) {
      hilog.error(0x0, TAG, 'openUser failed: stack not set'); return;
    }
    NavigationService.stack.pushPathByName(AppRoute.USER_PAGE, params);
  }

  static openProfileEdit(params?: ProfileEditParams): void {
    if (NavigationService.stack === null) {
      hilog.error(0x0, TAG, 'openProfileEdit failed: stack not set'); return;
    }
    NavigationService.stack.pushPathByName(AppRoute.PROFILE_EDIT_PAGE, params ?? null);
  }

  static openDirectory(params: DirectoryPageParams): void {
    if (NavigationService.stack === null) {
      hilog.error(0x0, TAG, 'openDirectory failed: stack not set'); return;
    }
    NavigationService.stack.pushPathByName(AppRoute.DIRECTORY_PAGE, params);
  }

  /** Index aboutToAppear 调用；重复调用以最后一次为准（幂等，无害） */
  static setStack(stack: NavPathStack): void {
    NavigationService.stack = stack;
  }

  static openThreadDetail(params: ThreadDetailParams): void {
    const stack: NavPathStack | null = NavigationService.stack;
    if (stack === null) {
      hilog.error(0x0, TAG, 'openThreadDetail failed: stack not set');
      return;
    }
    stack.pushPathByName(AppRoute.THREAD_DETAIL, params);
  }

  static openForum(params: ForumPageParams): void {
    const stack: NavPathStack | null = NavigationService.stack;
    if (stack === null) {
      hilog.error(0x0, TAG, 'openForum failed: stack not set');
      return;
    }
    const name: string = params.forumName !== undefined ? params.forumName.trim() : '';
    if (name.length > 0 && NavigationService.hostContext !== null) {
      const context: common.UIAbilityContext = NavigationService.hostContext;
      // 足迹以点击时刻为准（顺序=点击顺序），不依赖吧页生命周期；缺头像由足迹列表的补图通道自愈。
      void addForumVisit(context, name, getForumAvatar(name));
      if (NavigationService.forumPrefetcher !== null) {
        NavigationService.forumPrefetcher(context, name);
      }
    }
    stack.pushPathByName(AppRoute.FORUM_PAGE, params);
  }

  static openSearchResult(params: SearchResultParams): void {
    const stack: NavPathStack | null = NavigationService.stack;
    if (stack === null) {
      hilog.error(0x0, TAG, 'openSearchResult failed: stack not set');
      return;
    }
    // 搜索过程保持顶部原位；destination 的 NONE 不会关闭导航栈自身的过渡。
    stack.pushPathByName(AppRoute.SEARCH_RESULT_PAGE, params, false);
  }

  static openForumSquare(): void {
    const stack: NavPathStack | null = NavigationService.stack;
    if (stack === null) {
      hilog.error(0x0, TAG, 'openForumSquare failed: stack not set');
      return;
    }
    stack.pushPathByName(AppRoute.FORUM_SQUARE_PAGE, null);
  }

  static openSearchPage(): void {
    const stack: NavPathStack | null = NavigationService.stack;
    if (stack === null) {
      hilog.error(0x0, TAG, 'openSearchPage failed: stack not set');
      return;
    }
    stack.pushPathByName(AppRoute.SEARCH_PAGE, null, false);
  }

  static openScanPage(): void {
    const stack: NavPathStack | null = NavigationService.stack;
    if (stack === null) {
      hilog.error(0x0, TAG, 'openScanPage failed: stack not set');
      return;
    }
    stack.pushPathByName(AppRoute.SCAN_PAGE, null);
  }

  static openVideoFeed(): void {
    const stack: NavPathStack | null = NavigationService.stack;
    if (stack === null) { hilog.error(0x0, TAG, 'openVideoFeed failed: stack not set'); return; }
    stack.pushPathByName(AppRoute.VIDEO_FEED_PAGE, null);
  }

  static openCompose(params?: ComposePageParams): void {
    const stack: NavPathStack | null = NavigationService.stack;
    if (stack === null) {
      hilog.error(0x0, TAG, 'openCompose failed: stack not set'); return;
    }
    stack.pushPathByName(AppRoute.COMPOSE_PAGE, params ?? null);
  }

  static openMyLiked(): void {
    const stack: NavPathStack | null = NavigationService.stack;
    if (stack === null) {
      hilog.error(0x0, TAG, 'openMyLiked failed: stack not set'); return;
    }
    stack.pushPathByName(AppRoute.MY_LIKED_PAGE, null);
  }

  static openMyList(params: MyListParams): void {
    const stack: NavPathStack | null = NavigationService.stack;
    if (stack === null) {
      hilog.error(0x0, TAG, 'openMyList failed: stack not set');
      return;
    }
    stack.pushPathByName(AppRoute.MY_LIST_PAGE, params);
  }

  static openHotTopic(params: HotTopicParams): void {
    const stack: NavPathStack | null = NavigationService.stack;
    if (stack === null) {
      hilog.error(0x0, TAG, 'openHotTopic failed: stack not set');
      return;
    }
    stack.pushPathByName(AppRoute.HOT_TOPIC_PAGE, params);
  }

  /**
   * 失败语义与其它 open* 一致：栈未注入时记错误日志、不跳转。
   * 日志只带 fid 与吧名（都不是凭据），便于复核入口有没有把 fid 带进来。
   */
  static openForumMember(params: ForumMemberPageParams): void {
    const stack: NavPathStack | null = NavigationService.stack;
    if (stack === null) {
      hilog.error(0x0, TAG, 'openForumMember failed: stack not set');
      return;
    }
    stack.pushPathByName(AppRoute.FORUM_MEMBER_PAGE, params);
  }

  static openNotifyList(params: NotifyListParams): void {
    const stack: NavPathStack | null = NavigationService.stack;
    if (stack === null) {
      hilog.error(0x0, TAG, 'openNotifyList failed: stack not set');
      return;
    }
    stack.pushPathByName(AppRoute.NOTIFY_LIST_PAGE, params);
  }

  static openChat(params: ChatPageParams): void {
    const stack: NavPathStack | null = NavigationService.stack;
    if (stack === null) { hilog.error(0x0, TAG, 'openChat failed: stack not set'); return; }
    stack.pushPathByName(AppRoute.CHAT_PAGE, params);
  }

  static openChatSettings(params: ChatSettingsParams): void {
    const stack: NavPathStack | null = NavigationService.stack;
    if (stack === null) { hilog.error(0x0, TAG, 'openChatSettings failed: stack not set'); return; }
    stack.pushPathByName(AppRoute.CHAT_SETTINGS_PAGE, params);
  }

  static back(): void {
    const stack: NavPathStack | null = NavigationService.stack;
    if (stack === null || stack.size() === 0) {
      hilog.error(0x0, TAG, 'back failed: stack empty or not set');
      return;
    }
    const names: string[] = stack.getAllPathName();
    const current: string = names[names.length - 1];
    const search: boolean = current === AppRoute.SEARCH_PAGE || current === AppRoute.SEARCH_RESULT_PAGE;
    stack.pop(!search);
  }

  /** 清空内容导航栈直接回到首页（平板/折叠屏下从贴子页直接返回四列首页）。 */
  static clearToHome(): void {
    const stack: NavPathStack | null = NavigationService.stack;
    if (stack === null || stack.size() === 0) {
      return;
    }
    stack.clear();
  }
}
