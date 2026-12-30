/**
 * 贴吧与目录域接口（App Form / Protobuf / H5 Hybrid）。
 *
 * 覆盖：吧主页帖子列表、通用分类与视频标签、吧头图、吧广场、吧头像补取、
 * 关注吧列表、吧成员与吧务团队、签到与官方批量签到、屏蔽吧管理、建吧验证码与公开目录页。
 */
import { hilog } from '@kit.PerformanceAnalysisKit';
import { parseCreateForumChallenge } from '../model/CreateForum';
import { FollowForumList } from '../model/FollowForum';
import { ForbiddenForums, forbiddenForumsContain, parseForbiddenForums } from '../model/ForbiddenForums';
import { recordFetchedForumAvatar } from '../model/ForumAvatarStore';
import { ForumHeadlineResult, parseForumHeadlineJson } from '../model/ForumHeadline';
import { BawuTeamResult, ForumMemberResult, parseBawuTeam, parseForumMembers } from '../model/ForumMember';
import { ForumSquareData, parseForumSquare } from '../model/ForumSquare';
import { parseOfficialSign, parseOfficialSignCapability } from '../model/OfficialSign';
import { DirectoryData, DirectoryKind, parseDirectory } from '../model/PageDirectory';
import { RawForumGuideResponse } from '../model/RawForumGuide';
import { RawFrsPage, RawGeneralTabList } from '../model/RawFrsPage';
import { parseSignStats } from '../model/SignStats';
import { ForumBrief, ForumTab, ThreadListResult } from '../model/ThreadList';
import { HttpClient, HttpResult } from '../net/HttpClient';
import {
  BawuTeamParams, CancelForbiddenForumParams, CreateForumParams, ForbiddenForumsParams, ForumMemberParams,
  FrsHeadlineParams, SubmitDislikeParams, TiebaCommonParams, TiebaDevice, TiebaHost, TiebaSession, TiebaVersion
} from '../net/TiebaParams';
import { SignParam } from '../utils/CryptoUtil';
import { decodeUtf8 } from '../utils/TextCodec';
import { ApiResult } from './ApiResult';
import {
  BawuTeamResponse, CreateForumChallengeResponse, DirectoryResponse, FollowForumsResponse,
  ForbiddenForumsResponse, ForumBlockResponse, ForumMemberResponse, OfficialSignCapabilityResponse,
  OfficialSignResponse, SignForumResponse, ThreadListResponse
} from './ApiResponses';
import {
  ApiEnvelope, AppRequestOptions, ERROR_OK, TiebaProtocol, WebRequestOptions, normalizeErrorCode
} from './TiebaProtocol';

export {
  ApiResult, BawuTeamResponse, CreateForumChallengeResponse, DirectoryResponse, FollowForumsResponse,
  ForbiddenForumsResponse, ForumBlockResponse, ForumMemberResponse, OfficialSignCapabilityResponse,
  OfficialSignResponse, SignForumResponse, ThreadListResponse
};

export class ForumSquareResponse extends ApiResult {
  data: ForumSquareData = new ForumSquareData();
}

interface SignForumUserInfo {
  sign_bonus_point?: string | number;
}
interface SignForumEnvelope {
  user_info?: SignForumUserInfo;
}

export class ForumApi {
  async fetchThreadList(device: TiebaDevice, session: TiebaSession, forumName: string,
    page: number, pageSize: number, tabId: number = 0, sortType: number = -1,
    allowTabFallback: boolean = false, feedBehaviorContext: string = ''): Promise<ThreadListResponse> {
    const response: ThreadListResponse = new ThreadListResponse();
    if (sortType !== -1 && (tabId <= 0 || (sortType !== 0 && sortType !== 1))) {
      response.failLocal('吧内排序参数无效');
      return response;
    }
    if (forumName.length === 0 || forumName.trim().length === 0) {
      response.failLocal('吧名不能为空');
      return response;
    }
    const deviceError: string = TiebaProtocol.checkDevice(device);
    if (TiebaProtocol.failOnCheck(deviceError, response)) {
      return response;
    }

    const business: SignParam[] = [
      new SignParam('kw', forumName),
      new SignParam('pn', String(page)),
      new SignParam('rn', String(pageSize)),
      new SignParam('st_type', 'frs')
    ];
    if (tabId > 0) {
      business.push(new SignParam('tab_id', String(tabId)));
    }
    // FRS 的 301 精华分类仍需显式筛选；只传 tab_id 会回退热门/最新。
    if (tabId === 301) {
      business.push(new SignParam('is_good', '1'));
    }
    if (sortType >= 0) {
      business.push(new SignParam('sort_type', String(sortType)));
    }
    // 22.10+ 热门流（tab_id=1/0）依赖客户端上报已下发 tid 去重续页，缺省时会在约第 3 页重复回传头部池。
    if ((tabId === 0 || tabId === 1) && feedBehaviorContext.length > 0) {
      business.push(new SignParam('feed_behavior_context', feedBehaviorContext));
    }

    const opts: AppRequestOptions = new AppRequestOptions();
    opts.versionOverride = TiebaVersion.LATEST;
    const raw: RawFrsPage | undefined =
      await TiebaProtocol.postAppFormObject<RawFrsPage>(device, session, '/c/f/frs/page', business, response, opts);
    if (raw === undefined) {
      return response;
    }
    if (!allowTabFallback && tabId > 0 && String(raw.page_data_tab_id) !== String(tabId)) {
      response.failLocal('服务端未确认请求分类');
      return response;
    }
    if (sortType >= 0 && String(raw.sort_type) !== String(sortType)) {
      response.failLocal('服务端未确认分类排序');
      return response;
    }
    response.ok = true;
    response.data = ThreadListResult.fromRaw(raw);
    return response;
  }

  /** 吧内视频通用分类；tab_id 来自本吧导航，分页/排序以接口真实字段为准。 */
  async fetchForumVideos(device: TiebaDevice, session: TiebaSession, forum: ForumBrief,
    tab: ForumTab, page: number, sortType: number = 0): Promise<ThreadListResponse> {
    return this.fetchForumGeneralTab(device, session, forum, tab, page, sortType);
  }

  /** 通用分类共享接口；互助以 partition_type=0/1 区分全部与未回答。 */
  async fetchForumGeneralTab(device: TiebaDevice, session: TiebaSession, forum: ForumBrief,
    tab: ForumTab, page: number, sortType: number = 0, partitionType: number = 0): Promise<ThreadListResponse> {
    const response: ThreadListResponse = new ThreadListResponse();
    if ((!tab.isGeneral && !tab.isVideo) || tab.id <= 0 || forum.id <= 0 || forum.name.length === 0 || page < 1 ||
      (sortType !== 0 && sortType !== 1) || (partitionType !== 0 && partitionType !== 1) ||
      (!tab.isHelp && partitionType !== 0)) {
      response.failLocal('分类参数不完整');
      return response;
    }
    const check: string = TiebaProtocol.checkDevice(device);
    if (TiebaProtocol.failOnCheck(check, response)) {
      return response;
    }
    const business: SignParam[] = [
      new SignParam('forum_id', String(forum.id)),
      new SignParam('forum_name', forum.name),
      new SignParam('tab_id', String(tab.id)),
      new SignParam('tab_name', tab.name),
      new SignParam('tab_type', String(tab.type)),
      new SignParam('is_general_tab', '1'),
      new SignParam('partition_type', String(partitionType)),
      new SignParam('pn', String(page)),
      new SignParam('rn', '20'),
      new SignParam('sort_type', String(sortType))
    ];
    if (tab.isVideo) {
      business.push(new SignParam('is_video_doublerow', '1'));
    }
    const raw: RawGeneralTabList | undefined = await TiebaProtocol.postAppFormObject<RawGeneralTabList>(
      device, session, '/c/f/frs/generalTabList', business, response);
    if (raw === undefined) {
      return response;
    }
    if (!Array.isArray(raw.general_list) || (String(raw.has_more) !== '0' && String(raw.has_more) !== '1')) {
      response.failLocal('分类响应不完整');
      return response;
    }
    if (String(raw.sort_type) !== String(sortType)) {
      response.failLocal('服务端未确认分类排序');
      return response;
    }
    response.data = ThreadListResult.fromRaw({ thread_list: raw.general_list, user_list: raw.user_list });
    if (tab.isGeneral && tab.type === 15 && !tab.isVideo && !tab.isHelp && tab.name.trim().length > 0) {
      const sectionName: string = tab.name.trim();
      for (const thread of response.data.threads) {
        if (!thread.isHelp && thread.tabName.length === 0) {
          if (thread.tabId <= 0) {
            thread.tabId = tab.id;
          }
          thread.tabName = sectionName;
        }
      }
    }
    response.data.forum = forum;
    response.data.selectedTabId = tab.id;
    response.data.page.currentPage = page;
    response.data.page.hasMore = String(raw.has_more) === '1';
    response.ok = true;
    return response;
  }

  async fetchForumHeadline(device: TiebaDevice, session: TiebaSession,
    forumName: string): Promise<ForumHeadlineResult> {
    const empty: ForumHeadlineResult = new ForumHeadlineResult();
    const name: string = forumName.trim();
    if (name.length === 0) {
      return empty;
    }
    // 无登录态独立请求：走 `FrsHeadlineParams`（`/c/f/frs/frsBottom`，`_client_type=4`），未登录也发。
    const body: string = await FrsHeadlineParams.buildBody(name);
    const opts: WebRequestOptions = new WebRequestOptions();
    opts.useDesktopUa = true;
    const transport: HttpResult = await TiebaProtocol.postWebForm(FrsHeadlineParams.url(), body, opts);
    if (!transport.ok || transport.bytes.length === 0) {
      hilog.warn(0x0000, 'ForumApi',
        'forum headline transport failed forum=%{public}s error=%{public}s',
        name, transport.error ?? '');
      return empty;
    }
    const parsed: ForumHeadlineResult = parseForumHeadlineJson(decodeUtf8(transport.bytes));
    hilog.info(0x0000, 'ForumApi',
      'forum headline forum=%{public}s errorno=%{public}d hasImg=%{public}s',
      name, parsed.errorno, parsed.imgUrl.length > 0 ? 'yes' : 'no');
    return parsed;
  }

  /** 官方 hybrid-main-bawu/forumSquare：登录态、一级/二级分类与 20 条分页。 */
  async fetchForumSquare(device: TiebaDevice, session: TiebaSession, category: string = '推荐',
    subcategory: string = '全部', page: number = 1): Promise<ForumSquareResponse> {
    const response: ForumSquareResponse = new ForumSquareResponse();
    if (category.trim().length === 0 || subcategory.trim().length === 0 || !Number.isInteger(page) || page < 1) {
      response.failLocal('分类参数无效');
      return response;
    }
    const opts: AppRequestOptions = new AppRequestOptions();
    opts.versionOverride = TiebaVersion.SUB_POST;
    const transport: HttpResult = await TiebaProtocol.getSignedAppForm(
      device, session, '/c/f/forum/getForumSquare', [
        new SignParam('class_name', category),
        new SignParam('second_class_name', subcategory),
        new SignParam('pn', String(page)),
        new SignParam('rn', '20')
      ], opts);
    if (!transport.ok) {
      response.transportError = '广场网络请求失败';
      return response;
    }
    const text: string = decodeUtf8(transport.bytes);
    let envelope: ApiEnvelope;
    try {
      envelope = JSON.parse(text) as ApiEnvelope;
    } catch (_) {
      TiebaProtocol.failNotJson(response, '广场');
      return response;
    }
    const code: number = normalizeErrorCode(envelope.error_code);
    if (code !== ERROR_OK) {
      response.failBusiness(code, envelope.error_msg ?? '');
      return response;
    }
    response.data = parseForumSquare(text, category, page);
    if (response.data.error.length > 0) {
      hilog.warn(0x0000, 'ForumSquare', 'invalid schema %{public}s', response.data.schema);
      response.failLocal(response.data.error);
      return response;
    }
    hilog.info(0x0000, 'ForumSquare',
      'read class=%{public}s sub=%{public}s page=%{public}d categories=%{public}d forums=%{public}d login=%{public}s',
      response.data.category, subcategory, page, response.data.categories.length,
      response.data.forums.length, String(session.hasBduss()));
    response.ok = true;
    return response;
  }

  /** 读取关注贴吧（H5 Hybrid `/c/f/forum/forumGuide`），使用 Cookie、tbs 与 `Subapp-Type: hybrid`。 */
  async fetchFollowForums(session: TiebaSession, page: number, pageSize: number): Promise<FollowForumsResponse> {
    const response: FollowForumsResponse = new FollowForumsResponse();
    if (!session.hasBduss()) {
      response.failLocal('未登录，无法获取关注吧列表');
      return response;
    }
    if (session.tbs.length === 0) {
      response.failLocal('缺少 tbs，无法获取关注吧列表');
      return response;
    }
    const params: SignParam[] = [
      new SignParam('tbs', session.tbs),
      new SignParam('sort_type', '3'),
      new SignParam('call_from', '3'),
      new SignParam('page_no', String(page)),
      new SignParam('res_num', String(pageSize))
    ];
    const opts: WebRequestOptions = new WebRequestOptions();
    opts.session = session;
    opts.extraHeaders = { 'Subapp-Type': 'hybrid' };
    const transport: HttpResult = await TiebaProtocol.postWebForm(
      `https://${TiebaHost.WEB}/c/f/forum/forumGuide`,
      TiebaCommonParams.encodeForm(params), opts);
    if (!transport.ok) {
      response.transportError = transport.error;
      return response;
    }
    const text: string = decodeUtf8(transport.bytes);
    let envelope: RawForumGuideResponse;
    try {
      envelope = JSON.parse(text) as RawForumGuideResponse;
    } catch (err) {
      TiebaProtocol.failNotJsonDetail(response, (err as Error).message);
      return response;
    }
    const code: number = normalizeErrorCode(envelope.error_code);
    if (code !== ERROR_OK) {
      response.failBusiness(code, envelope.error_msg === undefined ? '' : envelope.error_msg);
      return response;
    }
    response.ok = true;
    response.data = FollowForumList.fromRaw(envelope);
    return response;
  }

  /** 公开页面只读目录接口（吧信息/吧规/吧务/关注/粉丝）。 */
  async fetchDirectory(device: TiebaDevice, session: TiebaSession, kind: DirectoryKind,
    id: number, page: number = 1): Promise<DirectoryResponse> {
    const response: DirectoryResponse = new DirectoryResponse();
    if (!Number.isSafeInteger(id) || id <= 0 || !Number.isInteger(page) || page < 1) {
      response.failLocal('页面参数无效');
      return response;
    }
    const check: string = TiebaProtocol.checkDevice(device);
    if (TiebaProtocol.failOnCheck(check, response)) {
      return response;
    }
    let path: string = '/c/f/forum/getforumdetail';
    if (kind === 'rules') { path = '/c/f/forum/forumRuleDetail'; }
    else if (kind === 'team') { path = '/c/f/forum/getBawuInfo'; }
    else if (kind === 'fans') { path = '/c/u/fans/page'; }
    else if (kind === 'following') { path = '/c/u/follow/followList'; }
    const text: string | undefined = await TiebaProtocol.postAppFormText(device, session, path, [
      new SignParam(kind === 'fans' || kind === 'following' ? 'uid' : 'forum_id', String(id)),
      new SignParam('pn', String(page)),
      new SignParam('rn', '20')
    ], response);
    if (text === undefined) {
      return response;
    }
    const data: DirectoryData | undefined = parseDirectory(text, kind);
    if (data === undefined) {
      response.failLocal('页面数据格式无效');
      return response;
    }
    response.data = data;
    response.ok = true;
    return response;
  }

  /** 单个吧头像补取：已知 fid 时先走轻量 `getforumdetail`，未命中或吧名错配才回退 `frs/page`。 */
  async fetchForumAvatar(device: TiebaDevice, session: TiebaSession, forumName: string,
    forumId: number = 0, label: string = ''): Promise<string> {
    const name: string = forumName.trim();
    if (name.length === 0) {
      return '';
    }
    const startedAt: number = Date.now();
    if (Number.isSafeInteger(forumId) && forumId > 0) {
      const detail: DirectoryResponse = await this.fetchDirectory(device, session, 'forum', forumId);
      const sameForum: boolean = detail.ok && detail.data.forum.name.trim() === name;
      hilog.info(0x0000, 'ForumApi',
        'forum avatar detail %{public}s ok=%{public}s same=%{public}s ms=%{public}d',
        label, String(detail.ok), String(sameForum), Date.now() - startedAt);
      if (!detail.ok) {
        return '';
      }
      if (sameForum && detail.data.forum.avatar.trim().length > 0) {
        const avatar: string = detail.data.forum.avatar;
        recordFetchedForumAvatar(name, avatar, forumId);
        return avatar;
      }
    }
    const response: ThreadListResponse = await this.fetchThreadList(device, session, name, 1, 1);
    hilog.info(0x0000, 'ForumApi', 'forum avatar frs %{public}s ok=%{public}s ms=%{public}d',
      label, String(response.ok), Date.now() - startedAt);
    if (!response.ok) {
      return '';
    }
    const avatar: string = response.data.forum.avatar;
    if (avatar.trim().length > 0) {
      recordFetchedForumAvatar(name, avatar, response.data.forum.id);
    }
    return avatar;
  }

  async fetchForumMembers(device: TiebaDevice, session: TiebaSession,
    forumId: number): Promise<ForumMemberResponse> {
    const response: ForumMemberResponse = new ForumMemberResponse();
    if (!Number.isSafeInteger(forumId) || forumId <= 0) {
      response.failLocal('吧身份无效');
      return response;
    }
    const check: string = TiebaProtocol.checkDevice(device);
    if (TiebaProtocol.failOnCheck(check, response)) {
      return response;
    }
    const bytes: Uint8Array | undefined = await TiebaProtocol.postProtobuf(
      device, session, ForumMemberParams.url(), ForumMemberParams.build(device, session, forumId), response);
    if (bytes === undefined) {
      return response;
    }
    const parsed: ForumMemberResult = parseForumMembers(bytes);
    if (parsed.code !== 0) {
      response.failBusiness(parsed.code, parsed.message || '吧成员请求失败');
      return response;
    }
    response.groups = parsed.groups;
    response.ok = true;
    return response;
  }

  /** 吧务团队全量名单（Protobuf cmd=301007）。 */
  async fetchBawuTeam(device: TiebaDevice, session: TiebaSession, forumId: number): Promise<BawuTeamResponse> {
    const response: BawuTeamResponse = new BawuTeamResponse();
    if (!Number.isSafeInteger(forumId) || forumId <= 0) {
      response.failLocal('吧身份无效');
      return response;
    }
    const check: string = TiebaProtocol.checkDevice(device);
    if (TiebaProtocol.failOnCheck(check, response)) {
      return response;
    }
    const bytes: Uint8Array | undefined = await TiebaProtocol.postProtobuf(
      device, session, BawuTeamParams.url(), BawuTeamParams.build(device, session, forumId), response);
    if (bytes === undefined) {
      return response;
    }
    const parsed: BawuTeamResult = parseBawuTeam(bytes);
    if (parsed.code !== 0) {
      response.failBusiness(parsed.code, parsed.message || '吧务团队请求失败');
      return response;
    }
    response.total = parsed.total;
    response.roles = parsed.roles;
    response.ok = true;
    return response;
  }

  /** 官方批量签到能力与列表读取（`/c/f/forum/getforumlist`）。 */
  async fetchOfficialSignCapability(device: TiebaDevice, session: TiebaSession,
    uid: number): Promise<OfficialSignCapabilityResponse> {
    const response: OfficialSignCapabilityResponse = new OfficialSignCapabilityResponse();
    if (!session.hasBduss() || !Number.isSafeInteger(uid) || uid <= 0) {
      response.failLocal('请先登录');
      return response;
    }
    const deviceError: string = TiebaProtocol.checkDevice(device);
    if (TiebaProtocol.failOnCheck(deviceError, response)) {
      return response;
    }
    const opts: AppRequestOptions = new AppRequestOptions();
    opts.versionOverride = TiebaVersion.LATEST;
    const text: string | undefined = await TiebaProtocol.postAppFormText(
      device, session, '/c/f/forum/getforumlist', [new SignParam('user_id', String(uid))], response, opts);
    if (text === undefined) {
      return response;
    }
    response.data = parseOfficialSignCapability(text);
    hilog.info(0x0000, 'OfficialSign', 'capability schema %{public}s min=%{public}d count=%{public}d all=%{public}s',
      response.data.schema, response.data.minimumLevel, response.data.forums.length, String(response.data.canUseAll));
    if (response.data.error.length > 0) {
      response.failLocal(response.data.error);
      return response;
    }
    response.ok = true;
    return response;
  }

  /** 官方指定吧批量签到（`/c/c/forum/msign`，每批 1~50 个）。 */
  async signForumsOfficial(device: TiebaDevice, session: TiebaSession, uid: number,
    forumIds: number[]): Promise<OfficialSignResponse> {
    const response: OfficialSignResponse = new OfficialSignResponse();
    if (!session.hasBduss() || session.tbs.length === 0) {
      response.failLocal('请先登录并刷新签到凭据');
      return response;
    }
    if (!Number.isSafeInteger(uid) || uid <= 0 || forumIds.length === 0 || forumIds.length > 50 ||
      forumIds.some((fid: number): boolean => !Number.isSafeInteger(fid) || fid <= 0) ||
      new Set(forumIds).size !== forumIds.length) {
      response.failLocal('官方签到参数无效（每批 1 至 50 个吧）');
      return response;
    }
    const deviceError: string = TiebaProtocol.checkDevice(device);
    if (TiebaProtocol.failOnCheck(deviceError, response)) {
      return response;
    }
    const opts: AppRequestOptions = new AppRequestOptions();
    opts.versionOverride = TiebaVersion.LATEST;
    const text: string | undefined = await TiebaProtocol.postAppFormText(
      device, session, '/c/c/forum/msign', [
        new SignParam('user_id', String(uid)),
        new SignParam('forum_ids', forumIds.join(','))
      ], response, opts);
    if (text === undefined) {
      return response;
    }
    response.data = parseOfficialSign(text);
    hilog.info(0x0000, 'OfficialSign', 'response schema %{public}s', response.data.schema);
    if (response.data.error.length > 0) {
      response.failLocal(response.data.error);
      return response;
    }
    response.ok = true;
    return response;
  }

  /** 单吧签到（`/c/c/forum/sign`）。 */
  async signForum(device: TiebaDevice, session: TiebaSession, fname: string): Promise<SignForumResponse> {
    const response: SignForumResponse = new SignForumResponse();
    const clean: string = fname.trim();
    if (clean.length === 0) {
      response.failLocal('吧名不能为空');
      return response;
    }
    if (!session.hasBduss()) {
      response.failLocal('未登录，无法签到');
      return response;
    }
    if (session.tbs.length === 0) {
      response.failLocal('缺少 tbs，无法签到');
      return response;
    }
    const deviceError: string = TiebaProtocol.checkDevice(device);
    if (TiebaProtocol.failOnCheck(deviceError, response)) {
      return response;
    }
    const opts: AppRequestOptions = new AppRequestOptions();
    opts.versionOverride = TiebaVersion.LATEST;
    const text: string | undefined = await TiebaProtocol.postAppFormText(
      device, session, '/c/c/forum/sign', [new SignParam('kw', clean)], response, opts);
    if (text === undefined) {
      // 160002 = "已经签过了"：按成功返回让界面切为已签到
      if (response.errorCode === 160002) {
        response.alreadySigned = true;
        response.ok = true;
        return response;
      }
      return response;
    }
    response.stats = parseSignStats(text);
    try {
      const parsed: SignForumEnvelope = JSON.parse(text) as SignForumEnvelope;
      if (parsed.user_info !== undefined && parsed.user_info.sign_bonus_point !== undefined) {
        response.bonusPoint = String(parsed.user_info.sign_bonus_point);
      }
    } catch (_) { /* 提示语降级，不影响签到成功 */ }
    response.ok = true;
    return response;
  }

  async fetchForbiddenForums(device: TiebaDevice, session: TiebaSession, uid: number,
    page: number): Promise<ForbiddenForumsResponse> {
    const response: ForbiddenForumsResponse = new ForbiddenForumsResponse();
    if (!session.hasBduss()) {
      response.failLocal('登录后才能读取屏蔽吧');
      return response;
    }
    const check: string = TiebaProtocol.checkDevice(device);
    if (TiebaProtocol.failOnCheck(check, response)) {
      return response;
    }
    if (!Number.isSafeInteger(uid) || uid <= 0 || !Number.isInteger(page) || page < 1 || page > 2147483647) {
      response.failLocal('屏蔽吧请求参数无效');
      return response;
    }
    const bytes: Uint8Array | undefined = await TiebaProtocol.postProtobuf(
      device, session, ForbiddenForumsParams.url(),
      ForbiddenForumsParams.build(device, session, uid, page), response);
    if (bytes === undefined) {
      return response;
    }
    const data: ForbiddenForums = parseForbiddenForums(bytes);
    if (data.code !== 0) {
      response.failBusiness(data.code, data.message || '屏蔽吧读取失败');
      return response;
    }
    response.data = data;
    response.ok = true;
    return response;
  }

  async blockForum(device: TiebaDevice, session: TiebaSession, uid: number, tid: number,
    forumId: number, forumName: string): Promise<ForumBlockResponse> {
    const response: ForumBlockResponse = new ForumBlockResponse();
    if (!session.hasBduss()) {
      response.failLocal('登录后才能屏蔽贴吧');
      return response;
    }
    if (!Number.isSafeInteger(uid) || uid <= 0) {
      response.failLocal('账号身份无效，无法屏蔽');
      return response;
    }
    if (!Number.isSafeInteger(tid) || tid <= 0) {
      response.failLocal('帖子身份无效，无法屏蔽');
      return response;
    }
    if (!Number.isSafeInteger(forumId) || forumId <= 0) {
      response.failLocal('未取得吧 id，无法屏蔽该吧');
      return response;
    }
    const check: string = TiebaProtocol.checkDevice(device);
    if (TiebaProtocol.failOnCheck(check, response)) {
      return response;
    }
    const body: string = SubmitDislikeParams.buildBody(tid, forumId,
      SubmitDislikeParams.DISLIKE_ID_BLOCK_FORUM, SubmitDislikeParams.FROM_FRS);
    const params: SignParam[] = SubmitDislikeParams.build(device, session, body, SubmitDislikeParams.FROM_FRS);
    const text: string | undefined = await TiebaProtocol.postSignedFormText(
      device, SubmitDislikeParams.PATH, params, response);
    if (text === undefined) {
      return response;
    }
    const readBack: ForbiddenForumsResponse = await this.fetchForbiddenForums(device, session, uid, 1);
    if (!readBack.ok) {
      response.failLocal(`反馈已提交，但读回屏蔽吧列表失败：${readBack.describeFailure()}`);
      return response;
    }
    response.confirmed = forbiddenForumsContain(readBack.data.items, forumId, forumName);
    if (!response.confirmed) {
      response.failLocal('服务端未确认该吧已加入屏蔽列表');
      return response;
    }
    response.ok = true;
    return response;
  }

  async unblockForum(device: TiebaDevice, session: TiebaSession, forumId: string): Promise<ApiResult> {
    const result: ApiResult = new ApiResult();
    if (!session.hasBduss() || session.tbs.length === 0) {
      result.failLocal('需要登录并取得有效验证信息');
      return result;
    }
    const check: string = TiebaProtocol.checkDevice(device);
    if (TiebaProtocol.failOnCheck(check, result)) {
      return result;
    }
    let params: SignParam[];
    try {
      params = CancelForbiddenForumParams.build(device, session, forumId);
    } catch (_) {
      result.failLocal('解除屏蔽吧的参数无效');
      return result;
    }
    const text: string | undefined = await TiebaProtocol.postSignedFormText(
      device, CancelForbiddenForumParams.PATH, params, result);
    if (text === undefined) {
      return result;
    }
    result.ok = true;
    return result;
  }

  /** 读取建吧验证码资料；不请求图片、不发送创建。 */
  async fetchCreateForumChallenge(device: TiebaDevice, session: TiebaSession): Promise<CreateForumChallengeResponse> {
    const response: CreateForumChallengeResponse = new CreateForumChallengeResponse();
    if (!session.hasBduss()) {
      response.failLocal('登录后才能读取创建吧验证码');
      return response;
    }
    const check: string = TiebaProtocol.checkDevice(device);
    if (TiebaProtocol.failOnCheck(check, response)) {
      return response;
    }
    const signed: SignParam[] = await TiebaProtocol.signAppParams(CreateForumParams.challenge(device, session), true);
    const client: HttpClient = TiebaProtocol.appClient(device);
    const transport: HttpResult = await client.postForm(
      `https://${TiebaHost.APP}${CreateForumParams.CHALLENGE_PATH}`,
      TiebaCommonParams.encodeForm(signed));
    if (!transport.ok) {
      response.transportError = transport.error;
      return response;
    }
    if (transport.code !== 200) {
      response.failLocal('创建吧验证码HTTP结果未确认');
      return response;
    }
    response.data = parseCreateForumChallenge(decodeUtf8(transport.bytes));
    if (response.data.code === -1) {
      response.failLocal(response.data.message);
      return response;
    }
    if (response.data.code !== 0) {
      response.failBusiness(response.data.code, response.data.message);
      return response;
    }
    if (!response.data.available()) {
      response.failLocal(response.data.message);
      return response;
    }
    response.ok = true;
    return response;
  }
}

export const forumApi: ForumApi = new ForumApi();
