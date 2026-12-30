/**
 * 帖子列表的领域模型。
 *
 * 与 `model/RawFrsPage.ets` 的分工：那边照抄服务端字段，这边只保留界面真正要用的、
 * 且保证有确定值的信息。转换集中在 `ThreadListResult.fromRaw`，服务端字段缺失时给安全
 * 默认值——UI 层永远不必写 `?? 0`。命名用「驼峰 + 语义化」而不是服务端的下划线字段名：
 * 服务端改字段名时，改动只落在 fromRaw 里，不会渗到页面。
 */

import {
  RawAbstractItem, RawFeed, RawFeedBizItem, RawFeedBizMap, RawFeedComponent, RawFeedHead, RawFeedItem,
  RawFeedPic, RawFeedSocial, RawFeedTextBlock, RawFeedTextInner, RawForum, RawForumThemeColor,
  RawForumThemeVariant, RawFrsMenu, RawFrsPage, RawFrsTab, RawListUser, RawPage, RawThread
} from './RawFrsPage';

import { rememberFeedImage } from './HomeFeedPresentation';
import { VideoClip, parseVideoClip } from './VideoClip';
// 卡片流响应里带上来的吧头像顺手灌进全局表（纯逻辑、不 import @kit，Node 可测）
import { putForumAvatar } from './ForumAvatarStore';
import { normalizeForumColor } from '../common/appearance/ForumHeroStyle';
import { wireString } from './Wire';

function flag(value: number | string | undefined): boolean {
  return value === 1 || value === '1';
}

function num(value: number | string | undefined): number {
  if (typeof value !== 'number' && (typeof value !== 'string' || !/^\d+$/.test(value))) { return 0; }
  const parsed: number = Number(value);
  return Number.isSafeInteger(parsed) && parsed >= 0 ? parsed : 0;
}

/** 旧格式 user_list 给的是 portrait 标识，需要拼成可加载的头像地址。 */
function listPortraitUrl(portrait: string): string {
  return portrait.length === 0 ? '' : `https://himg.bdimg.com/sys/portrait/item/${portrait}`;
}

function joinAbstract(items: RawAbstractItem[] | undefined): string {
  if (items === undefined || items.length === 0) {
    return '';
  }
  let text: string = '';
  for (let i = 0; i < items.length; i++) {
    const item: RawAbstractItem = items[i];
    // JSON 响应可在数组中下发 null；不能让一条异常摘要拖垮整页列表。
    if (item !== undefined && item !== null) {
      text += wireString(item.text);
    }
  }
  return text;
}

export class ForumBrief {
  followed: boolean | undefined = undefined;
  id: number = 0;
  name: string = '';
  threadCount: number = 0;
  postCount: number = 0;
  memberCount: number = 0;
  avatar: string = '';
  category: string = '';
  slogan: string = '';

  heroImage: string = '';
  /** 吧主题色（`theme_color.day.common_color`，已规范化为 `#RRGGBB`）。取不到为空串 */
  heroColor: string = '';
}

function membershipCount(raw: number | string | undefined): number {
  if (typeof raw !== 'number' && (typeof raw !== 'string' || !/^\d+$/.test(raw))) { return -1; }
  const value: number = Number(raw);
  return Number.isSafeInteger(value) && value >= 0 ? value : -1;
}

/** 仅表示本人在当前吧的关系数据，未知经验/签到不会被默认成零。 */
export class ForumMembership {
  level: number = -1;
  levelName: string = '';
  currentScore: number = -1;
  nextScore: number = -1;
  signed: boolean | undefined = undefined;
  missedDays: number = -1;
  continuousCount: number = -1;
  totalCount: number = -1;

  static fromRaw(raw: RawFrsPage): ForumMembership {
    const value: ForumMembership = new ForumMembership();
    if (raw.forum !== undefined && raw.forum !== null) {
      value.level = membershipCount(raw.forum.level_id);
      value.levelName = wireString(raw.forum.level_name);
      value.currentScore = membershipCount(raw.forum.cur_score);
      value.nextScore = membershipCount(raw.forum.levelup_score);
    }
    const sign = raw.sign_in_info?.user_info;
    if (sign !== undefined && sign !== null) {
      const state: number = membershipCount(sign.is_sign_in);
      value.signed = state === 1 ? true : (state === 0 ? false : undefined);
      value.missedDays = membershipCount(sign.miss_sign_num);
      value.continuousCount = membershipCount(sign.cont_sign_num);
      value.totalCount = membershipCount(sign.cout_total_sign_num);
    }
    return value;
  }
}

export class PageInfo {
  currentPage: number = 1;
  pageSize: number = 0;
  totalCount: number = 0;
  totalPage: number = 0;
  hasMore: boolean = false;
}

export class ForumTab {
  id: number = 0;
  name: string = '';
  isVideo: boolean = false;
  isGeneral: boolean = false;
  isHelp: boolean = false;
  /** 官方普通最新分区，且导航明确提供回复/发布排序。 */
  isLatest: boolean = false;
  /** 当前吧的官方导航明确提供回复(0)/发布(1)菜单。 */
  supportsPostOrder: boolean = false;
  /** 服务端标记不在发帖器中展示（tbclient.FrsTabInfo tag 17）。 */
  noShowInPublisher: boolean = false;
  /** 服务端标记不可向此分区发帖（tbclient.FrsTabInfo tag 23）。 */
  noCanPost: boolean = false;
  type: number = 0;
}

/** 筛出可在发帖页作为「版块分区」选择的吧内自定义分区，排除热门/最新/精华/视频/互助及服务端禁发项。 */
export function postableForumTabs(tabs: ForumTab[]): ForumTab[] {
  const result: ForumTab[] = [];
  const seen: Set<number> = new Set<number>();
  for (const tab of tabs) {
    const name: string = tab.name.trim();
    if (tab.id <= 0 || name.length === 0 || seen.has(tab.id)) { continue; }
    if (!tab.isGeneral || tab.type !== 15 || tab.isVideo || tab.isHelp) { continue; }
    if (tab.noShowInPublisher || tab.noCanPost) { continue; }
    seen.add(tab.id);
    result.push(tab);
  }
  return result;
}

export class ThreadBrief {
  isHelp: boolean = false;
  answerPreview: string = '';
  answerPid: number = 0;
  answerIsHighQuality: boolean = false;
  answerAvatars: string[] = [];
  /** 回复推荐的稳定条目身份，不能用于详情请求；普通主题为0。 */
  feedItemId: number = 0;
  /** 回复推荐对应的楼层；详情加载失败或目标已删时保留原帖入口。 */
  targetPid: number = 0;
  isVideo: boolean = false;
  video: VideoClip | undefined = undefined;
  tid: number = 0;
  title: string = '';
  /** 帖子所属的吧内独立分区（仅吧内卡片标题前缀展示；无分区为空串）。 */
  tabId: number = 0;
  tabName: string = '';
  /**
   * 作者 uid。
   * 旧格式帖子对象只返回 uid，昵称与头像需要从响应顶层 `user_list` 关联；
   * 新版卡片则直接把作者信息放在 `feed_head`。
   */
  authorId: number = 0;
  /**
   * 作者昵称。旧格式来自顶层 `user_list`，新版来自 `feed_head`；服务端缺失时为空串。
   */
  authorName: string = '';
  /** 作者头像。旧格式由 portrait 拼接，新版直接使用 feed_head 的 img_url。 */
  authorAvatar: string = '';
  /** 帖子封面图（新版卡片的首图）。旧格式为空串 */
  coverImage: string = '';
  /** 新版卡片的全部预览图；旧格式为空数组。 */
  images: string[] = [];
  /**
   * 回帖数。旧格式取 `reply_num`，新版取 `comment_num`——
   * 两个端点的字段语义**恰好相反**，由 fromRaw 按格式分派时填好，
   * 见 model/RawFrsPage.ets 头部说明。
   */
  replyCount: number = 0;
  /** 点赞与分享数；接口未提供时为 0，界面不伪造数据。 */
  agreeCount: number = 0;
  shareCount: number = 0;
  viewCount: number = 0;
  /** 服务端给的相对时间，如 "4-17" */
  lastTimeText: string = '';
  /** 绝对时间戳（毫秒）；服务端给的是秒，转换时乘 1000 */
  lastTimeMs: number = 0;
  /** 纯文本摘要，可能为空 */
  summary: string = '';
  isGood: boolean = false;
  isNotice: boolean = false;
  /** 置顶。认 `is_top`；mtop/bakan/activity 恒为 0，保留是防服务端换用它们 */
  isTop: boolean = false;
  /**
   * 来源吧名。首页推荐流里每条帖子可能来自不同吧，卡片展示与进吧跳转都要带上；
   * 指定吧列表模式下由界面用当前吧名兜底。
   */
  sourceForum: string = '';

  sourceForumId: number = 0;
  /**
   * 来源吧头像。推荐流按吧分批拉取，吧头像随响应的 `forum` 一起打点到每条帖子上；
   * 拉不到时为空串，界面退回占位图标，不为它再发一次请求。
   */
  sourceForumAvatar: string = '';

  postedMs: number = 0;

  avatarStamp: number = 0;
}

export function threadBriefIdentity(item: ThreadBrief): number {
  return item.feedItemId > 0 ? item.feedItemId : item.tid;
}

/**
 * 追加列表分页结果，按推荐条目身份（普通主题使用 tid）去重并保留服务端顺序。
 *
 * 置顶帖可能在后续页重复返回；这里只去掉重复项，不按置顶、时间或热度重排。
 */
export function mergeThreadPages(current: ThreadBrief[], incoming: ThreadBrief[]): ThreadBrief[] {
  const merged: ThreadBrief[] = [];
  const tids: Set<number> = new Set<number>();
  for (let i = 0; i < current.length; i++) {
    merged.push(current[i]);
    if (current[i].tid > 0) {
      tids.add(threadBriefIdentity(current[i]));
    }
  }
  for (let i = 0; i < incoming.length; i++) {
    const item: ThreadBrief = incoming[i];
    if (item.tid > 0 && tids.has(threadBriefIdentity(item))) {
      continue;
    }
    merged.push(item);
    if (item.tid > 0) {
      tids.add(threadBriefIdentity(item));
    }
  }
  return merged;
}

export class ThreadListResult {
  forum: ForumBrief = new ForumBrief();
  page: PageInfo = new PageInfo();
  threads: ThreadBrief[] = [];
  tabs: ForumTab[] = [];
  selectedTabId: number = 0;
  membership: ForumMembership = new ForumMembership();

  /** 从原始响应构造领域模型。缺字段一律落到默认值，绝不抛异常。 */
  static fromRaw(raw: RawFrsPage): ThreadListResult {
    const result: ThreadListResult = new ThreadListResult();
    result.membership = ForumMembership.fromRaw(raw);

    const rawTabs: RawFrsTab[] = raw.frs_main_tab_list === undefined ? [] : raw.frs_main_tab_list;
    for (let i = 0; i < rawTabs.length; i++) {
      const rawTab: RawFrsTab = rawTabs[i];
      if (rawTab === undefined || rawTab === null) {
        continue;
      }
      const tabUrl: string = wireString(rawTab.tab_url);
      const tabType: number = num(rawTab.net_tab_type);
      if (num(rawTab.tab_id) <= 0 || wireString(rawTab.tab_name).length === 0 || tabUrl.length > 0 || tabType === 4) {
        continue;
      }
      const tab: ForumTab = new ForumTab();
      tab.id = num(rawTab.tab_id);
      tab.name = wireString(rawTab.tab_name);
      if (tab.id === 301 && num(rawTab.tab_type) === 12) { tab.name = '精华'; }
      tab.isVideo = tabType === 3 && num(rawTab.tab_type) === 100;
      tab.type = num(rawTab.tab_type);
      tab.isGeneral = tabType === 3 && flag(rawTab.is_general_tab);
      tab.noShowInPublisher = flag(rawTab.is_no_show_in_publisher);
      tab.noCanPost = flag(rawTab.no_can_post);
      const sortMenu: RawFrsMenu[] = Array.isArray(rawTab.sort_menu) ? rawTab.sort_menu : [];
      tab.supportsPostOrder = sortMenu.some((menu: RawFrsMenu): boolean => menu?.text === '回复' &&
        (menu.source_id === undefined || menu.source_id === 0 || menu.source_id === '0')) &&
        sortMenu.some((menu: RawFrsMenu): boolean => menu?.text === '发布' && (menu.source_id === 1 || menu.source_id === '1'));
      tab.isLatest = tabType === 1 && tab.type === 14 && tab.supportsPostOrder;
      tab.isHelp = tab.isGeneral && tab.type === 15 &&
        (rawTab.partition_menu ?? []).some((menu) => num(menu.source_id) === 1 && menu.text === '未回答');
      result.tabs.push(tab);
    }
    // 核心三分区按「热门、最新、精华」置首，其余自定义分区保持服务端相对顺序，视频置尾。
    const hotTab: ForumTab | undefined = result.tabs.find((tab: ForumTab): boolean =>
      !tab.isVideo && (tab.name.trim() === '热门' || tab.name.includes('热门'))
    );
    const latestTab: ForumTab | undefined = result.tabs.find((tab: ForumTab): boolean =>
      !tab.isVideo && tab !== hotTab && (tab.isLatest || tab.name.trim() === '最新' || tab.name.includes('最新'))
    );
    const essenceTab: ForumTab | undefined = result.tabs.find((tab: ForumTab): boolean =>
      !tab.isVideo && tab !== hotTab && tab !== latestTab
        && ((tab.id === 301 && tab.type === 12) || tab.name.trim() === '精华' || tab.name.includes('精华'))
    );
    const pinnedCore: ForumTab[] = [];
    if (hotTab !== undefined) { pinnedCore.push(hotTab); }
    if (latestTab !== undefined) { pinnedCore.push(latestTab); }
    if (essenceTab !== undefined) { pinnedCore.push(essenceTab); }
    const otherTabs: ForumTab[] = result.tabs.filter((tab: ForumTab): boolean =>
      !tab.isVideo && tab !== hotTab && tab !== latestTab && tab !== essenceTab
    );
    const videoTabs: ForumTab[] = result.tabs.filter((tab: ForumTab): boolean => tab.isVideo);
    result.tabs = pinnedCore.concat(otherTabs).concat(videoTabs);
    const preferredTabId: number = num(raw.frs_tab_default);
    const fallbackTabId: number = num(raw.page_data_tab_id);
    // 实际内容分类优先；frs_tab_default 可能只是请求意向，不能证明内容匹配。
    result.selectedTabId = fallbackTabId > 0 ? fallbackTabId : preferredTabId;

    const rawForum: RawForum | undefined = raw.forum;
    if (rawForum !== undefined && rawForum !== null) {
      result.forum.followed = rawForum.is_like === 1 || rawForum.is_like === '1' ? true :
        (rawForum.is_like === 0 || rawForum.is_like === '0' ? false : undefined);
      result.forum.id = num(rawForum.id);
      result.forum.name = wireString(rawForum.name);
      result.forum.threadCount = num(rawForum.thread_num);
      result.forum.postCount = num(rawForum.post_num);
      result.forum.memberCount = num(rawForum.member_num);
      result.forum.avatar = wireString(rawForum.avatar);
      result.forum.category = wireString(rawForum.first_class);
      result.forum.slogan = wireString(rawForum.slogan);

      const themeColor: RawForumThemeColor | undefined = rawForum.theme_color;
      if (themeColor !== undefined && themeColor !== null) {
        const dayTheme: RawForumThemeVariant | undefined = themeColor.day;
        if (dayTheme !== undefined && dayTheme !== null) {
          result.forum.heroImage = wireString(dayTheme.pattern_image);
          result.forum.heroColor = normalizeForumColor(wireString(dayTheme.common_color));
        }
      }
    }

    const rawPage: RawPage | undefined = raw.page;
    if (rawPage !== undefined && rawPage !== null) {
      result.page.currentPage = num(rawPage.current_page) === 0 ? 1 : num(rawPage.current_page);
      result.page.pageSize = num(rawPage.page_size);
      result.page.totalCount = num(rawPage.total_count);
      result.page.totalPage = num(rawPage.total_page);
      result.page.hasMore = flag(rawPage.has_more);
    }

    // 两种响应形态二选一：小吧给 `thread_list`，大吧给 `page_data.feed_list`。
    // harmonyos 走前者、iphone 走后者，必须都支持。
    const list: RawThread[] | undefined = raw.thread_list;
    if (list !== undefined && list.length > 0) {
      const users: RawListUser[] = raw.user_list === undefined ? [] : raw.user_list;
      const userMap: Map<number, RawListUser> = ThreadListResult.indexUsers(users);
      for (let i = 0; i < list.length; i++) {
        const rawThread: RawThread = list[i];
        if (rawThread !== undefined && rawThread !== null) {
          result.threads.push(ThreadListResult.threadFromRaw(rawThread, userMap));
        }
      }
    } else {
      result.threads = ThreadListResult.threadsFromFeed(raw);
    }

    if (result.tabs.length > 0 && result.threads.length > 0) {
      const sectionById: Map<number, string> = new Map<number, string>();
      const nonSectionIds: Set<number> = new Set<number>();
      for (const tab of result.tabs) {
        if (tab.id <= 0) { continue; }
        if (tab.isGeneral && tab.type === 15 && !tab.isVideo && !tab.isHelp && tab.name.trim().length > 0) {
          sectionById.set(tab.id, tab.name.trim());
        } else {
          nonSectionIds.add(tab.id);
        }
      }
      for (const thread of result.threads) {
        if (thread.isHelp || (thread.tabId > 0 && nonSectionIds.has(thread.tabId))) {
          thread.tabName = '';
        } else if (thread.tabName.length === 0 && thread.tabId > 0) {
          thread.tabName = sectionById.get(thread.tabId) ?? '';
        }
      }
    }

    return result;
  }

  private static threadFromRaw(raw: RawThread, users: Map<number, RawListUser>): ThreadBrief {
    const t: ThreadBrief = new ThreadBrief();
    t.video = parseVideoClip(raw.video_info);
    t.isVideo = raw.video_info !== undefined && raw.video_info !== null || num(raw.thread_type) === 40;
    t.isHelp = num(raw.thread_type) === 71;
    const shown = raw.show_post_content;
    if (shown !== undefined && shown !== null && !Array.isArray(shown)) {
      t.answerPreview = joinAbstract(shown.text);
      t.answerPid = num(shown.post_id);
      t.answerIsHighQuality = num(shown.type) === 1;
    }
    t.answerAvatars = (raw.show_user_list ?? []).filter((user: RawListUser): boolean =>
      user !== null && user !== undefined && wireString(user.portrait).length > 0)
      .slice(0, 5).map((user: RawListUser): string => listPortraitUrl(wireString(user.portrait)));
    if (Array.isArray(raw.media)) {
      for (const pic of raw.media) {
        if (pic === undefined || pic === null || num(pic.type) !== 3) { continue; }
        const high: string = wireString(pic.src_pic);
        const thumb: string = wireString(pic.big_pic);
        const origin: string = wireString(pic.origin_pic);
        const url: string = high || thumb || origin;
        if (url.length === 0) { continue; }
        t.images.push(url);
        rememberFeedImage(url, num(pic.width), num(pic.height), flag(pic.is_long_pic),
          origin || high, { thumb: thumb, high: high, staticUrl: thumb, gif: flag(pic.is_gif), originBytes: num(pic.origin_size) });
      }
      t.coverImage = t.images.length > 0 ? t.images[0] : '';
    }

    // tid 与 id 相等，优先取 tid，缺失时退回 id
    const tid: number = num(raw.tid);
    t.tid = tid === 0 ? num(raw.id) : tid;

    t.title = wireString(raw.title);
    t.tabId = num(raw.tab_id);
    t.tabName = t.isHelp ? '' : wireString(raw.tab_name).trim();
    t.authorId = num(raw.author_id);
    if (t.authorId === 0) { t.authorId = num(raw.author?.id); }
    const author: RawListUser | undefined = t.authorId > 0 ? users.get(t.authorId) : undefined;
    t.authorName = wireString(raw.author?.name_show) || wireString(author?.name_show) || wireString(raw.author?.name) || wireString(author?.name);
    t.authorAvatar = listPortraitUrl(wireString(raw.author?.portrait) || wireString(author?.portrait));
    // reply_num 是本端点的真值；万一服务端哪天改成只给 comment_num，这里兜住
    const replies: number = num(raw.reply_num);
    t.replyCount = replies > 0 ? replies : num(raw.comment_num);
    if (t.isHelp && raw.reply_num === undefined && raw.comment_num === undefined) { t.replyCount = -1; }
    t.viewCount = num(raw.view_num);
    t.shareCount = num(raw.share_num);

    if (raw.agree !== undefined && raw.agree !== null) {
      t.agreeCount = num(raw.agree.agree_num);
    }
    t.postedMs = num(raw.create_time) * 1000;
    t.lastTimeText = wireString(raw.last_time);
    t.lastTimeMs = num(raw.last_time_int) * 1000;

    // 摘要优先用 rich_abstract（带结构），退回 abstract
    const summary: string = joinAbstract(raw.rich_abstract);
    t.summary = summary.length > 0 ? summary : joinAbstract(raw.abstract);

    // 精品：两个候选字段都认（都没见过非零样本，等遇到精品帖再收敛）
    t.isGood = flag(raw.is_good) || flag(raw.is_excellent_thread);
    t.isNotice = flag(raw.is_notice);
    // 置顶只由 is_top 标识；另三个字段恒为 0，保留以防服务端改回
    t.isTop = flag(raw.is_top) || flag(raw.is_membertop) || flag(raw.is_bakan) || flag(raw.is_activity);

    return t;
  }

  /** 顶层用户表按 id 索引，避免每条帖子线性扫描。 */
  private static indexUsers(users: RawListUser[]): Map<number, RawListUser> {
    const out: Map<number, RawListUser> = new Map<number, RawListUser>();
    for (let i = 0; i < users.length; i++) {
      const user: RawListUser = users[i];
      if (user === undefined || user === null) { continue; }
      const id: number = num(user.id);
      if (id > 0 && !out.has(id)) {
        out.set(id, user);
      }
    }
    return out;
  }

  /* ==========================================================================
   * 新版卡片流（page_data.feed_list）
   *
   * 大吧不返回 `thread_list`，而返回 `page_data.feed_list`——一个混合卡片流
   * （热话题卡 + 帖子卡），帖子卡的内容又分散在 components 数组里。
   * ========================================================================== */

  /** 新版卡片流 → 领域模型。非帖子卡会被过滤掉 */
  private static threadsFromFeed(raw: RawFrsPage): ThreadBrief[] {
    const out: ThreadBrief[] = [];
    const pageData = raw.page_data;
    if (pageData === undefined || pageData.feed_list === undefined) {
      return out;
    }
    const feeds: RawFeedItem[] = pageData.feed_list;
    for (let i = 0; i < feeds.length; i++) {
      const item: RawFeedItem = feeds[i];
      if (item === undefined || item === null) {
        continue;
      }
      const t: ThreadBrief | undefined = ThreadListResult.threadFromFeedCard(item);
      if (t !== undefined) {
        out.push(t);
      }
    }
    return out;
  }

  /**
   * 解析一张卡片。
   *
   * 不是 `layout === 'feed'` 的卡（如 hot_topic_card）直接跳过；
   * 拿不到 tid 的也跳过——宁可少一条，也不要显示点不进去的死链。
   */
  static threadFromFeedCard(item: RawFeedItem): ThreadBrief | undefined {
    if (item === null || item === undefined || item.layout !== 'feed') {
      return undefined;
    }
    const feed: RawFeed | undefined = item.feed;
    if (feed === undefined || feed === null) {
      return undefined;
    }
    const components: RawFeedComponent[] = feed.components === undefined ? [] : feed.components;

    const socialComp: RawFeedComponent | undefined = ThreadListResult.componentNamed(components, 'feed_social');
    const social: RawFeedSocial | undefined = socialComp === undefined ? undefined : socialComp.feed_social;
    if (social === undefined || social === null) {
      return undefined;
    }
    const tid: number = num(social.tid);
    if (tid === 0) {
      return undefined;
    }

    const t: ThreadBrief = new ThreadBrief();
    t.tid = tid;
    t.title = ThreadListResult.blockText(components, 'feed_title');
    t.summary = ThreadListResult.blockText(components, 'feed_abstract');
    const videoComp: RawFeedComponent | undefined = ThreadListResult.componentNamed(components, 'feed_video');
    t.isVideo = videoComp !== undefined;
    if (videoComp?.feed_video?.video_info !== undefined) {
      const video = videoComp.feed_video.video_info;
      t.video = parseVideoClip({ video_url: video.url, thumbnail_url: video.thumbnail?.url,
        video_width: video.width, video_height: video.height, video_duration: video.duration });
    }
    // 新版回帖数在 comment_num —— 与旧格式（用 reply_num）恰好相反
    t.replyCount = num(social.comment_num);
    t.shareCount = num(social.share_num);
    if (social.agree !== undefined && social.agree !== null) {
      t.agreeCount = num(social.agree.agree_num);
    }

    const map: RawFeedBizMap | undefined = feed.business_info_map;
    t.viewCount = ThreadListResult.bizNumber(feed.business_info, 'view_num', map);
    t.isHelp = ThreadListResult.bizNumber(feed.business_info, 'thread_type', map) === 71;
    t.tabId = ThreadListResult.bizNumber(feed.business_info, 'tab_id', map);
    t.tabName = t.isHelp ? '' : ThreadListResult.bizText(feed.business_info, 'tab_name', map).trim();
    // 新版卡片不带这些标记，保持默认值而不是猜
    t.isGood = false;
    t.isTop = false;
    t.isNotice = false;

    const headComp: RawFeedComponent | undefined = ThreadListResult.componentNamed(components, 'feed_head');
    if (headComp !== undefined) {
      const head: RawFeedHead | undefined = headComp.feed_head;
      if (head !== undefined && head !== null) {
        t.authorName = ThreadListResult.headNickname(head);
        if (head.image_data !== undefined && head.image_data !== null) {
          t.authorAvatar = wireString(head.image_data.img_url);
        }
      }
    }

    const avatar: string = ThreadListResult.bizText(feed.business_info, 'forum_avatar', map);
    const forumName: string = ThreadListResult.bizText(feed.business_info, 'forum_name', map);
    // `forum_id` 与吧头像同在这份 business_info 里：记下来，之后缺图就能按 ID 走轻量端点。
    const forumId: number = ThreadListResult.bizNumber(feed.business_info, 'forum_id', map);
    if (avatar.length > 0) {
      t.sourceForumAvatar = avatar;
      // 顺带灌进全局表：推荐流（响应里确实没有这个字段）也就能白拿这份
      if (forumName.length > 0) { putForumAvatar(forumName, avatar, forumId); }
    }
    if (t.sourceForum.length === 0 && forumName.length > 0) { t.sourceForum = forumName; }
    if (t.sourceForumId <= 0 && forumId > 0) { t.sourceForumId = forumId; }

    const createdSec: number = ThreadListResult.bizNumber(feed.business_info, 'create_time', map);
    t.postedMs = createdSec * 1000;
    if (createdSec > 0) {
      t.lastTimeMs = createdSec * 1000;
      t.lastTimeText = ThreadListResult.monthDayText(createdSec);
    }

    const picComp: RawFeedComponent | undefined = ThreadListResult.componentNamed(components, 'feed_pic');
    if (picComp !== undefined && picComp.feed_pic !== undefined) {
      const pics: RawFeedPic[] | undefined = picComp.feed_pic.pics;
      if (pics !== undefined && pics.length > 0) {
        for (let i = 0; i < pics.length; i++) {
          const pic: RawFeedPic = pics[i];
          if (pic === undefined || pic === null) {
            continue;
          }
          const imageUrl: string = wireString(pic.small_pic_url);
          if (imageUrl.length > 0) {
            const high: string = wireString(pic.big_pic_url);
            const origin: string = wireString(pic.origin_pic_url);
            t.images.push(imageUrl);
            rememberFeedImage(imageUrl, num(pic.width), num(pic.height), pic.is_long_pic === 1,
              origin || high, { thumb: imageUrl, high: high, staticUrl: imageUrl, gif: flag(pic.is_gif), originBytes: num(pic.origin_size) });
          }
        }
        if (t.images.length > 0) {
          t.coverImage = t.images[0];
        }
      }
    }

    return t;
  }

  /**
   * 从卡片体的统计里按 key 取**字符串**：`feed.business_info`（数组形态，手机端）或
   * `feed.business_info_map`（对象形态，PC 网页版）—— 两者内容同源（HAR 取证，见 RawFeedBizMap）。
   *
   * 服务端给的值一律是字符串（`{key:'view_num', value:'49081'}`），直接当数字用会得到 NaN。
   */
  private static bizText(items: RawFeedBizItem[] | undefined, key: string,
    map?: RawFeedBizMap): string {
    if (items !== undefined) {
      for (let i = 0; i < items.length; i++) {
        const item: RawFeedBizItem = items[i];
        if (item === undefined || item === null || item.key !== key) {
          continue;
        }
        const raw: string = wireString(item.value);
        if (raw.length > 0) {
          return raw;
        }
      }
    }
    if (map === undefined) {
      return '';
    }
    if (key === 'forum_avatar') { return wireString(map.forum_avatar); }
    if (key === 'forum_name') { return wireString(map.forum_name); }
    if (key === 'create_time') { return wireString(map.create_time); }
    if (key === 'view_num') { return wireString(map.view_num); }
    if (key === 'thread_type') { return wireString(map.thread_type); }
    if (key === 'tab_id') { return wireString(map.tab_id); }
    if (key === 'tab_name') { return wireString(map.tab_name); }
    return '';
  }

  /** 同上，取**数值**；解析不出来就给 0，由调用方决定显示与否。 */
  private static bizNumber(items: RawFeedBizItem[] | undefined, key: string,
    map?: RawFeedBizMap): number {
    const raw: string = ThreadListResult.bizText(items, key, map);
    if (raw.length === 0) {
      return 0;
    }
    const parsed: number = Number.parseInt(raw, 10);
    return Number.isNaN(parsed) ? 0 : parsed;
  }

  /** 按组件名取组件。卡片里组件顺序不固定，不能按下标取 */
  private static componentNamed(components: RawFeedComponent[], name: string): RawFeedComponent | undefined {
    for (let i = 0; i < components.length; i++) {
      const component: RawFeedComponent = components[i];
      if (component !== undefined && component !== null && component.component === name) {
        return component;
      }
    }
    return undefined;
  }

  /** 取标题/摘要组件的文本。文本在 `data[].text_info.text`，要拼接 */
  private static blockText(components: RawFeedComponent[], name: string): string {
    const comp: RawFeedComponent | undefined = ThreadListResult.componentNamed(components, name);
    if (comp === undefined) {
      return '';
    }
    const block: RawFeedTextBlock | undefined =
      name === 'feed_title' ? comp.feed_title : comp.feed_abstract;
    if (block === undefined || block.data === undefined) {
      return '';
    }
    let out: string = '';
    for (let i = 0; i < block.data.length; i++) {
      const node = block.data[i];
      if (node === undefined || node === null) {
        continue;
      }
      const info = node.text_info;
      if (info !== undefined && info !== null && info.text !== undefined) {
        out += info.text;
      }
    }
    return out;
  }

  /** 昵称在 `main_data[0].text.text` —— 两层嵌套，`text` 是对象不是字符串 */
  private static headNickname(head: RawFeedHead): string {
    const main = head.main_data;
    if (main === undefined || main.length === 0) {
      return '';
    }
    const node = main[0];
    if (node === undefined || node === null) {
      return '';
    }
    const inner: RawFeedTextInner | undefined = node.text;
    return inner === undefined || inner === null ? '' : wireString(inner.text);
  }

  /**
   * 新版卡片只给时间戳，要自己在本地格式化成旧格式那种 "M-D"（日补零、月不补）。
   * 旧格式服务端给的就是这个样式，保持两边一致，界面才不用分情况处理。
   */
  private static monthDayText(sec: number): string {
    const d: Date = new Date(sec * 1000);
    const day: number = d.getDate();
    const dayText: string = day < 10 ? `0${day}` : String(day);
    return `${d.getMonth() + 1}-${dayText}`;
  }
}

/**
 * 从吧池里随机抽取 count 个不重复的吧名。
 *
 * 首页推荐流没有专属接口，做法是随机挑几个热门吧各取一页合并——
 * 抽取逻辑单独成纯函数，便于在 Node 上断言数量与去重。
 * count 超过池子大小时返回整个池子的随机排列。
 */
export function pickRandomForums(pool: string[], count: number): string[] {
  const shuffled: string[] = [];
  for (let i = 0; i < pool.length; i++) {
    shuffled.push(pool[i]);
  }
  // Fisher-Yates：从后往前，每个位置与剩余前缀里的随机位置交换
  for (let i = shuffled.length - 1; i > 0; i--) {
    const j: number = Math.floor(Math.random() * (i + 1));
    const tmp: string = shuffled[i];
    shuffled[i] = shuffled[j];
    shuffled[j] = tmp;
  }
  const take: number = count > shuffled.length ? shuffled.length : count;
  const out: string[] = [];
  for (let i = 0; i < take; i++) {
    out.push(shuffled[i]);
  }
  return out;
}

/**
 * 洗牌一份帖子列表（Fisher-Yates，返回新数组，不改入参）。
 * 推荐流把多个吧的帖子合并后打乱，避免"前几页全来自同一个吧"。
 */
export function shuffleThreadList(items: ThreadBrief[]): ThreadBrief[] {
  const out: ThreadBrief[] = [];
  for (let i = 0; i < items.length; i++) {
    out.push(items[i]);
  }
  for (let i = out.length - 1; i > 0; i--) {
    const j: number = Math.floor(Math.random() * (i + 1));
    const tmp: ThreadBrief = out[i];
    out[i] = out[j];
    out[j] = tmp;
  }
  return out;
}

/**
 * 按绝对发布时间**倒序**排列（最新在前），返回新数组、不改入参。
 *
 * 用于首页顶栏「关注」频道 —— 它的语义是"我关注的吧**最新**的帖子"，
 * 必须按时间排；推荐频道用 `shuffleThreadList` 打乱。**两者不能互换**：
 * 关注流打乱会变成"随机几个吧的随机几条"，时间线不再成立。
 *
 * 两个必须钉住的行为：
 *   1. **稳定**：时间戳相同（服务端只给到分钟，或老帖同秒）时保持传入顺序 ——
 *      也就是各吧内部的服务端顺序不被搅乱。所以这里用插入排序而不是
 *      `Array.sort`：后者在运行时是否稳定不由我们决定，而这条行为要能断言。
 *      数据量本身很小（每轮最多几个吧 × 几条），O(n²) 无代价。
 *   2. **时间戳缺失（0）排最后**：宁可沉底，也不让"没有时间的帖子"插在最新帖前面
 *      （`lastTimeMs` 缺失时是 0，按普通倒序它恰好自然落底，这里显式写出来当契约）。
 */
export function sortThreadsByTimeDesc(items: ThreadBrief[]): ThreadBrief[] {
  const out: ThreadBrief[] = [];
  for (let i = 0; i < items.length; i++) {
    out.push(items[i]);
  }
  for (let i = 1; i < out.length; i++) {
    const current: ThreadBrief = out[i];
    let j: number = i - 1;
    // 严格小于才继续前移 —— 相等就停，保证稳定性
    while (j >= 0 && out[j].lastTimeMs < current.lastTimeMs) {
      out[j + 1] = out[j];
      j--;
    }
    out[j + 1] = current;
  }
  return out;
}

/**
 * 从一个吧的一页里挑**进聚合流**的帖子：**跳过置顶**，最多取 `limit` 条。
 *
 * 只用于跨吧聚合流（首页「关注」频道），**单吧列表页不要用** ——
 * 那个语境下置顶帖是有效的吧内信息（吧规 / 答疑），必须照常显示。
 *
 * 跳过置顶的理由：聚合流是按时间排的"最新动态"，而各吧的置顶互不相干、
 * 时间戳常是好几年以前；混进来会让人以为"关注了吧里最新的是 2019 年的帖"。
 *
 * 返回新数组（元素是原引用，`sourceForum` 等字段由调用方补）。
 */
export function takeNonPinnedThreads(threads: ThreadBrief[], limit: number): ThreadBrief[] {
  const out: ThreadBrief[] = [];
  for (let i = 0; i < threads.length && out.length < limit; i++) {
    if (threads[i].isTop) {
      continue;
    }
    out.push(threads[i]);
  }
  return out;
}

/**
 * 多来源聚合流的**分页终止判据**：只要还有一个来源有下一页，就还能往下刷。
 *
 * 首页「关注」/「推荐」两条流都是"多个吧各取一页"拼出来的，各自的 `page.hasMore`
 * 相互独立（大吧能翻几十页、小吧一页到底），所以整体能不能继续只取决于
 * **是否还有任一来源没到底**。写成函数是为了让这条判据可被断言，
 * 而不是散在 VM 里各处 `.some()`。
 *
 * 空数组（一个来源都没成功）视为到底 —— 没有来源可翻，界面该显示"没有更多了"。
 */
export function anySourceHasMore(flags: boolean[]): boolean {
  for (let i = 0; i < flags.length; i++) {
    if (flags[i]) {
      return true;
    }
  }
  return false;
}

/**
 * 聚合流的**续页合并策略**：新一批按时间倒序后**追加到末尾**，不重排全表。
 *
 * 为什么不整体重排（那才是"严格时间倒序"）：触底加载时视口就在列表底部，
 * 若把新条目按时间插到用户上方，已看过的区域会整体下移 —— 表现是"页面猛跳一下"。
 * 取舍结果是**分段倒序**：段内严格递减、同一吧的相邻两页之间也递减
 * （下一页必然更旧），只有跨吧的段边界可能不是严格递减。
 *
 * 去重走 `mergeThreadPages`（按 tid，已存在的不再进流）。
 * 只用于首页这两条聚合流；单吧列表页的续页是服务端顺序，不需要它。
 */
export function appendTimeSortedBatch(current: ThreadBrief[], incoming: ThreadBrief[]): ThreadBrief[] {
  return mergeThreadPages(current, sortThreadsByTimeDesc(incoming));
}

/** 贴吧 22.10+ 热门流 `feed_behavior_context` 单次上报条数上限，防长滑请求体膨胀。 */
export const MAX_FRS_FEED_BEHAVIOR_IDS: number = 500;

interface FeedBehaviorUploadItem {
  id: string;
  show: number;
  show_ts: number;
}

interface FeedBehaviorContextPayload {
  upload_ids: FeedBehaviorUploadItem[];
}

/**
 * 构造 `/c/f/frs/page` 热门流（`tab_id=1/0`）翻页去重所需的 `feed_behavior_context` JSON。
 * 超过上限时保留头部最热一批与尾部最新一批，避免热门池顶部回流。
 */
export function buildFrsFeedBehaviorContext(
  threads: ThreadBrief[],
  maxItems: number = MAX_FRS_FEED_BEHAVIOR_IDS
): string {
  if (threads.length === 0 || maxItems <= 0) {
    return '';
  }
  const seen: Set<number> = new Set<number>();
  const uniqueIds: number[] = [];
  for (let i = 0; i < threads.length; i++) {
    const tid: number = threads[i].tid;
    if (tid > 0 && Number.isSafeInteger(tid) && !seen.has(tid)) {
      seen.add(tid);
      uniqueIds.push(tid);
    }
  }
  if (uniqueIds.length === 0) {
    return '';
  }
  let selected: number[] = uniqueIds;
  if (uniqueIds.length > maxItems) {
    const headCount: number = Math.min(100, Math.floor(maxItems / 2));
    const tailCount: number = maxItems - headCount;
    selected = uniqueIds.slice(0, headCount).concat(uniqueIds.slice(uniqueIds.length - tailCount));
  }
  const uploadIds: FeedBehaviorUploadItem[] = [];
  for (let i = 0; i < selected.length; i++) {
    uploadIds.push({ id: String(selected[i]), show: 0, show_ts: 0 });
  }
  const payload: FeedBehaviorContextPayload = { upload_ids: uploadIds };
  return JSON.stringify(payload);
}
