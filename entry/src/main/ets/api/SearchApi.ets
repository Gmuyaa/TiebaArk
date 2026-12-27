/**
 * 搜索与热议话题域接口（App Form / Protobuf / PC Web 签名 / H5）。
 *
 * 覆盖：搜帖、搜吧、搜人、搜帖作者头像回填、热议榜与话题详情。
 */
import { hilog } from '@kit.PerformanceAnalysisKit';
import { ForumSearchPage, SearchPostForumProtoResult, parseSearchPostForumProto } from '../model/ForumSearch';
import { RawHotTopicResponse, parseHotTopics } from '../model/HotTopic';
import {
  HotTopicDetail, HotTopicDetailPage, RawHotTopicInfoResponse, RawHotTopicMobileArea, RawHotTopicThreadResponse,
  applyHotTopicSupplements, hotTopicErrorCode, hotTopicRequestError, parseHotTopicInfo, parseHotTopicThreads
} from '../model/HotTopicDetail';
import { RawSearchPostResponse } from '../model/RawSearchPost';
import { SearchPostPage, searchPostAuthorAvatar, searchScopeForum } from '../model/SearchPost';
import { ReplySortType } from '../model/ThreadDetail';
import { UserSearchParseResult, parseUserSearch } from '../model/UserSearch';
import { HttpResult } from '../net/HttpClient';
import {
  SearchPostForumParams, TiebaDevice, TiebaHost, TiebaSession, TiebaVersion
} from '../net/TiebaParams';
import { PC_SEARCH_REFERER } from '../net/WebPcSign';
import { SignParam } from '../utils/CryptoUtil';
import { decodeUtf8 } from '../utils/TextCodec';
import { ApiResult } from './ApiResult';
import {
  ForumSearchResponse, HotTopicsResponse, SearchPostResponse, ThreadDetailResponse, UserSearchResponse
} from './ApiResponses';
import {
  AppRequestOptions, ERROR_OK, TiebaProtocol, WebRequestOptions, normalizeErrorCode
} from './TiebaProtocol';
import { threadApi } from './ThreadApi';

export {
  ApiResult, ForumSearchResponse, HotTopicsResponse, SearchPostResponse, UserSearchResponse
};

export class HotTopicDetailResponse extends ApiResult {
  data: HotTopicDetailPage = new HotTopicDetailPage();
}

const TOPIC_ORIGIN: string = 'https://tieba.baidu.com';

export class SearchApi {
  async searchPosts(device: TiebaDevice, session: TiebaSession, word: string,
    page: number, pageSize: number, forumName?: string,
    sortMode: number = 0, onlyThread: boolean = false): Promise<SearchPostResponse> {
    const response: SearchPostResponse = new SearchPostResponse();
    const clean: string = word.trim();
    if (clean.length === 0) {
      response.failLocal('搜索词不能为空');
      return response;
    }
    const deviceError: string = TiebaProtocol.checkDevice(device);
    if (TiebaProtocol.failOnCheck(deviceError, response)) {
      return response;
    }
    const business: SignParam[] = [
      new SignParam('word', clean),
      new SignParam('pn', String(page)),
      new SignParam('rn', String(pageSize)),
      // sm=1 按时间倒序（最新），sm=2 按相关性排序（相关）
      new SignParam('sm', sortMode === 1 ? '1' : '2')
    ];
    if (onlyThread) {
      business.push(new SignParam('only_thread', '1'));
    }
    const scope: string = searchScopeForum(forumName);
    if (scope.length > 0) {
      business.push(new SignParam('kw', scope));
    }
    const opts: AppRequestOptions = new AppRequestOptions();
    opts.versionOverride = TiebaVersion.LATEST;
    const text: string | undefined = await TiebaProtocol.postAppFormText(
      device, session, '/c/s/searchpost', business, response, opts);
    if (text === undefined) {
      return response;
    }
    response.ok = true;
    response.data = SearchPostPage.fromRaw(JSON.parse(text) as RawSearchPostResponse);
    return response;
  }

  /** App 端搜吧（Protobuf `POST /c/f/forum/searchPostForum?cmd=309466`）。 */
  async searchForums(device: TiebaDevice, session: TiebaSession, word: string,
    page: number = 1): Promise<ForumSearchResponse> {
    const response: ForumSearchResponse = new ForumSearchResponse();
    const clean: string = word.trim();
    if (clean.length === 0) {
      response.failLocal('搜索词不能为空');
      return response;
    }
    const payload: Uint8Array = SearchPostForumParams.wrapMultipart(
      SearchPostForumParams.buildRequest(clean, device, session));
    const bytes: Uint8Array | undefined = await TiebaProtocol.postProtobuf(
      device, session, SearchPostForumParams.url(TiebaHost.APP), payload, response, TiebaVersion.LATEST);
    if (bytes === undefined) {
      return response;
    }
    let parsed: SearchPostForumProtoResult;
    try {
      parsed = parseSearchPostForumProto(bytes);
    } catch (err) {
      response.failLocal(`搜吧响应解析失败：${(err as Error).message}`);
      return response;
    }
    if (parsed.errorCode !== ERROR_OK) {
      response.failBusiness(parsed.errorCode, parsed.errorMessage);
      hilog.info(0x0000, 'SearchApi', 'searchForums business error: code=%{public}s msg=%{public}s',
        String(parsed.errorCode), parsed.errorMessage.length > 0 ? parsed.errorMessage : '(none)');
      return response;
    }
    parsed.page.page = page;
    response.ok = true;
    response.data = parsed.page;
    return response;
  }

  async fetchSearchPostAuthorAvatar(device: TiebaDevice, session: TiebaSession,
    tid: number, pid: number,
    onForumAvatar?: (forumName: string, avatarUrl: string) => void,
    onMetrics?: (agreeCount: number, replyCount: number, shareCount: number) => void): Promise<string> {
    if (!Number.isSafeInteger(tid) || tid <= 0 || !Number.isSafeInteger(pid) || pid <= 0) {
      return '';
    }
    const response: ThreadDetailResponse =
      await threadApi.fetchThreadDetail(device, session, tid, 1, 1, ReplySortType.ASC, pid);
    if (!response.ok) {
      return '';
    }
    if (onForumAvatar !== undefined && response.data.forumName.length > 0
      && response.data.forumAvatar.length > 0) {
      onForumAvatar(response.data.forumName, response.data.forumAvatar);
    }
    if (onMetrics !== undefined && response.data.tid === tid) {
      onMetrics(response.data.agreeCount, response.data.replyCount, response.data.shareCount);
    }
    return searchPostAuthorAvatar(response.data, tid, pid);
  }

  /** Hybrid 搜人接口（PC 签名）；登录态下附带 BDUSS/STOKEN Cookie 避免匿名风控。 */
  async searchUsers(word: string, page: number, pageSize: number, session?: TiebaSession): Promise<UserSearchResponse> {
    const response: UserSearchResponse = new UserSearchResponse();
    const query: string = word.trim();
    if (query.length === 0 || !Number.isInteger(page) || page < 1
      || !Number.isInteger(pageSize) || pageSize < 1 || pageSize > 100) {
      response.failLocal('搜索参数无效');
      return response;
    }
    const params: SignParam[] = [
      new SignParam('_client_type', '20'),
      new SignParam('pn', String(page)),
      new SignParam('rn', String(pageSize)),
      new SignParam('st', '0'),
      new SignParam('subapp_type', 'pc'),
      new SignParam('tt', '1'),
      new SignParam('word', query)
    ];
    const opts: WebRequestOptions = new WebRequestOptions();
    opts.session = session;
    opts.extraHeaders = { 'Referer': PC_SEARCH_REFERER };
    const transport: HttpResult = await TiebaProtocol.getPcSigned(
      'https://tieba.baidu.com/mo/q/search/user', params, opts);
    if (!transport.ok) {
      response.transportError = transport.error;
      return response;
    }
    const parsed: UserSearchParseResult = parseUserSearch(decodeUtf8(transport.bytes));
    if (!parsed.ok) {
      if (parsed.errorCode === -1) {
        response.failLocal(parsed.error);
      } else {
        response.failBusiness(parsed.errorCode, parsed.error);
      }
      return response;
    }
    response.data = parsed.data;
    response.ok = true;
    return response;
  }

  /** 网页首页侧栏热议榜（PC 签名）。 */
  async fetchHotTopics(): Promise<HotTopicsResponse> {
    const response: HotTopicsResponse = new HotTopicsResponse();
    const params: SignParam[] = [
      new SignParam('subapp_type', 'pc'),
      new SignParam('_client_type', '20')
    ];
    const opts: WebRequestOptions = new WebRequestOptions();
    opts.extraHeaders = {
      'Referer': 'https://tieba.baidu.com/',
      'X-Requested-With': 'XMLHttpRequest'
    };
    const transport: HttpResult = await TiebaProtocol.getPcSigned(
      'https://tieba.baidu.com/c/f/pc/homeSidebarRight', params, opts);
    if (!transport.ok) {
      response.transportError = transport.error;
      return response;
    }
    let envelope: RawHotTopicResponse;
    try {
      envelope = JSON.parse(decodeUtf8(transport.bytes)) as RawHotTopicResponse;
    } catch (_) {
      TiebaProtocol.failNotJson(response, '热榜');
      return response;
    }
    const code: number = normalizeErrorCode(envelope.error_code);
    if (code !== ERROR_OK) {
      response.failBusiness(code, envelope.error_msg ?? '');
      return response;
    }
    if (!Array.isArray(envelope.data?.hot_topic_list)) {
      response.failLocal('热榜响应缺少话题列表');
      return response;
    }
    response.data = parseHotTopics(envelope.data);
    response.ok = true;
    return response;
  }

  /** 公开话题详情：移动页元信息 + PC 热门/最新帖子流（无 Cookie）。 */
  async fetchHotTopicDetail(topicId: number, topicName: string, sort: number,
    page: number, lastId: string): Promise<HotTopicDetailResponse> {
    const response: HotTopicDetailResponse = new HotTopicDetailResponse();
    const parameterError: string = hotTopicRequestError(topicId, topicName, sort, page, lastId);
    if (parameterError.length > 0) {
      response.failLocal(parameterError);
      return response;
    }
    let detail: HotTopicDetail = new HotTopicDetail();
    let supplementAreas: RawHotTopicMobileArea[] | undefined = undefined;
    let requestName: string = topicName;
    if (page === 1) {
      const infoTransport: HttpResult = await TiebaProtocol.getWeb(
        `${TOPIC_ORIGIN}/c/f/hottopic/topicDetail?`
          + `topic_id=${topicId}&is_new=1&pn=1&rn=15&offset=0&last_id=0&is_share=1&_client_type=2`);
      if (!infoTransport.ok) {
        response.transportError = infoTransport.error;
        return response;
      }
      let info: RawHotTopicInfoResponse;
      try {
        info = JSON.parse(decodeUtf8(infoTransport.bytes)) as RawHotTopicInfoResponse;
      } catch (_) {
        response.failLocal('话题信息响应不是合法 JSON');
        return response;
      }
      if (info === null || typeof info !== 'object' || Array.isArray(info)) {
        response.failLocal('话题信息响应格式无效');
        return response;
      }
      const infoCode: number | undefined = hotTopicErrorCode(info.error_code);
      if (infoCode === undefined) {
        response.failLocal('话题信息响应缺少有效业务状态');
        return response;
      }
      if (infoCode !== 0) {
        response.failBusiness(infoCode, typeof info.error_msg === 'string' ? info.error_msg : '话题信息读取失败');
        return response;
      }
      const parsedInfo: HotTopicDetail | undefined = parseHotTopicInfo(info.topic_info, topicId);
      if (parsedInfo === undefined) {
        response.failLocal('话题信息缺失或与当前话题不符');
        return response;
      }
      detail = parsedInfo;
      requestName = detail.title;
      supplementAreas = info.area_card_list;
    }
    const cursor: string = page === 1 ? '0' : lastId;
    const url: string = `${TOPIC_ORIGIN}/hottopic/browse/getTopicRelateThread?`
      + `topic_name=${encodeURIComponent(requestName)}&page_no=${page}&last_id=${cursor}`
      + `&topic_id=${topicId}&sort_type=${sort}`;
    const transport: HttpResult = await TiebaProtocol.getWeb(url);
    if (!transport.ok) {
      response.transportError = transport.error;
      return response;
    }
    let envelope: RawHotTopicThreadResponse;
    try {
      envelope = JSON.parse(decodeUtf8(transport.bytes)) as RawHotTopicThreadResponse;
    } catch (_) {
      response.failLocal('话题帖子响应不是合法 JSON');
      return response;
    }
    if (envelope === null || typeof envelope !== 'object' || Array.isArray(envelope)) {
      response.failLocal('话题帖子响应格式无效');
      return response;
    }
    const code: number | undefined = hotTopicErrorCode(envelope.errno);
    if (code === undefined) {
      response.failLocal('话题帖子响应缺少有效业务状态');
      return response;
    }
    if (code !== 0) {
      response.failBusiness(code, typeof envelope.errmsg === 'string' ? envelope.errmsg : '话题帖子读取失败');
      return response;
    }
    const parsed: HotTopicDetailPage | undefined = parseHotTopicThreads(envelope.data, page);
    if (parsed === undefined) {
      response.failLocal('话题帖子或分页信息无效，请重试');
      return response;
    }
    applyHotTopicSupplements(parsed.items, supplementAreas);
    parsed.detail = detail;
    response.data = parsed;
    response.ok = true;
    return response;
  }
}

export const searchApi: SearchApi = new SearchApi();
