/**
 * 帖子、信息流与互动域接口（App Form / Protobuf / Web 表单降级）。
 *
 * 覆盖：帖子详情、楼中楼、热点话题卡片、个性化推荐流、视频流、收藏读写、
 * 点赞、发帖、回帖（Protobuf + Web 降级 + 匿名可见性回查）、投票、删帖与权限管理。
 */
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AddPostResult } from '../model/AddPostResult';
import { ADD_THREAD_LOCAL, AddThreadResult, parseAddThreadResponse } from '../model/AddThreadResult';
import { HotTopicCardInfo, parseHotTopicCard } from '../model/HotTopicCard';
import { RawStoredThreadResponse, StoredThreadList } from '../model/MyContent';
import { parsePersonalizedErrorno, parsePersonalizedFeed } from '../model/PersonalizedFeed';
import { privacyWriteConfirmed } from '../model/PrivacyMarks';
import { RawSubPostPageResponse, RawThreadPage } from '../model/RawThreadPage';
import {
  RiskAction, RiskDecision, ShadowBanStatus, classifyReplyRisk, detectHttpRisk
} from '../model/RiskControl';
import {
  PollVoteOutcome, ReplySortType, SubPostPage, ThreadDetail, ThreadReplyPermission, parsePollVoteBytes,
  replyPermissionWriteValue
} from '../model/ThreadDetail';
import { VideoFeedEnvironment, VideoFeedResult, parseVideoFeed } from '../model/VideoFeed';
import { HttpResult } from '../net/HttpClient';
import {
  AddPollPostParams, AddPostParams, AddPostTarget, AddThreadParams, AgreeObjType, AgreeParams,
  AntiSpamParams, MyThreadParams, PersonalizedParams, StoreParams, TiebaCommonParams, TiebaDevice,
  TiebaHost, TiebaSession, TiebaVersion, VideoFeedParams
} from '../net/TiebaParams';
import { SignParam } from '../utils/CryptoUtil';
import { decodeUtf8 } from '../utils/TextCodec';
import { ApiResult } from './ApiResult';
import {
  AddThreadResponse, AgreeResponse, HotTopicCardResponse, PersonalizedFeedResponse, PollVoteResponse,
  ReplyResponse, StoreOpResponse, StoredThreadsResponse, SubPostResponse, ThreadDetailResponse,
  VideoFeedResponse
} from './ApiResponses';
import {
  AppRequestOptions, ERROR_OK, ERRNO_THREAD_DELETED, TiebaProtocol, WebRequestOptions,
  briefParamValue, paramValueOf
} from './TiebaProtocol';
import { userApi } from './UserApi';

export {
  ApiResult, AddThreadResponse, AgreeResponse, ERRNO_THREAD_DELETED, HotTopicCardResponse,
  PersonalizedFeedResponse, PollVoteResponse, ReplyResponse, StoreOpResponse, StoredThreadsResponse,
  SubPostResponse, ThreadDetailResponse, VideoFeedResponse
};

export class ThreadApi {
  /**
   * 拉取帖子详情（主题 + 一页楼层，`/c/f/pb/page`）。
   * 必须使用 `TiebaVersion.DETAIL`（不修改共享 device）：低版本会把预览图降级为 `[图片]`。
   */
  async fetchThreadDetail(device: TiebaDevice, session: TiebaSession, tid: number,
    page: number, pageSize: number, sortType: ReplySortType = ReplySortType.ASC,
    targetPid: number = 0): Promise<ThreadDetailResponse> {
    const response: ThreadDetailResponse = new ThreadDetailResponse();
    if (tid <= 0) {
      response.failLocal('帖子 id 无效');
      return response;
    }
    const deviceError: string = TiebaProtocol.checkDevice(device);
    if (TiebaProtocol.failOnCheck(deviceError, response)) {
      return response;
    }

    const onlyAuthor: boolean = sortType === ReplySortType.ONLY_AUTHOR
      || sortType === ReplySortType.ONLY_AUTHOR_DESC;
    const serverSort: number = sortType === ReplySortType.DESC || sortType === ReplySortType.ONLY_AUTHOR_DESC
      ? ReplySortType.DESC : ReplySortType.ASC;
    const business: SignParam[] = [
      new SignParam('kz', String(tid)),
      // pid 定位需要 pn=0；pn=1 会得到空 post_list
      new SignParam('pn', String(targetPid > 0 ? 0 : page)),
      new SignParam('rn', String(pageSize))
    ];
    if (targetPid > 0) {
      business.push(new SignParam('pid', String(targetPid)));
    }
    business.push(
      new SignParam('r', String(serverSort)),
      new SignParam('lz', onlyAuthor ? '1' : '0'),
      new SignParam('with_floor', '1'),
      new SignParam('floor_rn', '5')
    );

    const opts: AppRequestOptions = new AppRequestOptions();
    opts.versionOverride = TiebaVersion.DETAIL;
    const text: string | undefined = await TiebaProtocol.postAppFormText(
      device, session, '/c/f/pb/page', business, response, opts);
    if (text === undefined) {
      return response;
    }
    response.ok = true;
    const rawPage: RawThreadPage = JSON.parse(text) as RawThreadPage;
    response.data = ThreadDetail.fromRaw(rawPage, tid, Date.now());
    return response;
  }

  /** 背景补卡片取首页两楼；rn=1 会对有效帖子回 29，仍须严格检查业务码与主题身份。 */
  async fetchHotTopicCard(device: TiebaDevice, session: TiebaSession, tid: number): Promise<HotTopicCardResponse> {
    const response: HotTopicCardResponse = new HotTopicCardResponse();
    if (!Number.isSafeInteger(tid) || tid <= 0) {
      response.failLocal('帖子 id 无效');
      return response;
    }
    const deviceError: string = TiebaProtocol.checkDevice(device);
    if (TiebaProtocol.failOnCheck(deviceError, response)) {
      return response;
    }
    const opts: AppRequestOptions = new AppRequestOptions();
    opts.versionOverride = TiebaVersion.LATEST;
    const text: string | undefined = await TiebaProtocol.postAppFormText(device, session, '/c/f/pb/page', [
      new SignParam('kz', String(tid)),
      new SignParam('pn', '1'),
      new SignParam('rn', '2'),
      new SignParam('r', String(ReplySortType.ASC)),
      new SignParam('lz', '0')
    ], response, opts);
    if (text === undefined) {
      return response;
    }
    let data: HotTopicCardInfo | undefined = undefined;
    try {
      data = parseHotTopicCard(JSON.parse(text) as RawThreadPage, tid);
    } catch (_) {
      response.failLocal('帖子卡片资料无法解析');
      return response;
    }
    if (data === undefined) {
      response.failLocal('帖子卡片资料与请求不匹配');
      return response;
    }
    response.data = data;
    response.ok = true;
    return response;
  }

  async isThreadDeleted(device: TiebaDevice, session: TiebaSession, tid: number): Promise<boolean> {
    if (tid <= 0) {
      return false;
    }
    const res: ThreadDetailResponse = await this.fetchThreadDetail(device, session, tid, 1, 1);
    if (res.ok) {
      return false;
    }
    if (res.errorCode === ERRNO_THREAD_DELETED) {
      return true;
    }
    throw new Error('帖子状态暂时无法确认');
  }

  /** 拉取某楼的楼中楼（`/c/f/pb/floor`）。 */
  async fetchSubPosts(device: TiebaDevice, session: TiebaSession, tid: number, pid: number,
    threadAuthorId: number, page: number, pageSize: number): Promise<SubPostResponse> {
    const response: SubPostResponse = new SubPostResponse();
    if (tid <= 0 || pid <= 0) {
      response.failLocal('帖子 id 或楼层 id 无效');
      return response;
    }
    const deviceError: string = TiebaProtocol.checkDevice(device);
    if (TiebaProtocol.failOnCheck(deviceError, response)) {
      return response;
    }
    const opts: AppRequestOptions = new AppRequestOptions();
    opts.versionOverride = TiebaVersion.SUB_POST;
    const text: string | undefined = await TiebaProtocol.postAppFormText(device, session, '/c/f/pb/floor', [
      new SignParam('kz', String(tid)),
      new SignParam('pid', String(pid)),
      new SignParam('pn', String(page)),
      new SignParam('rn', String(pageSize))
    ], response, opts);
    if (text === undefined) {
      return response;
    }
    response.ok = true;
    response.data = SubPostPage.fromRaw(JSON.parse(text) as RawSubPostPageResponse, threadAuthorId, Date.now());
    return response;
  }

  /** 按楼中楼子回复 id（`spid`）反查所属父楼层（`post.id`）及所在子回复页。 */
  async fetchSubPostsBySpid(device: TiebaDevice, session: TiebaSession, tid: number, spid: number,
    threadAuthorId: number, pageSize: number): Promise<SubPostResponse> {
    const response: SubPostResponse = new SubPostResponse();
    if (tid <= 0 || spid <= 0) {
      response.failLocal('帖子 id 或子回复 id 无效');
      return response;
    }
    const deviceError: string = TiebaProtocol.checkDevice(device);
    if (TiebaProtocol.failOnCheck(deviceError, response)) {
      return response;
    }
    const opts: AppRequestOptions = new AppRequestOptions();
    opts.versionOverride = TiebaVersion.SUB_POST;
    const text: string | undefined = await TiebaProtocol.postAppFormText(device, session, '/c/f/pb/floor', [
      new SignParam('kz', String(tid)),
      new SignParam('spid', String(spid)),
      // spid 定位与 pb/page 一致，传 pn=0 由服务端定位子回复所在页
      new SignParam('pn', '0'),
      new SignParam('rn', String(pageSize))
    ], response, opts);
    if (text === undefined) {
      return response;
    }
    response.ok = true;
    response.data = SubPostPage.fromRaw(JSON.parse(text) as RawSubPostPageResponse, threadAuthorId, Date.now());
    return response;
  }

  /** 个性化推荐流（Protobuf cmd=309264）。 */
  async fetchPersonalizedFeed(device: TiebaDevice, session: TiebaSession,
    loadType: number, pn: number, pageThreadCount: number): Promise<PersonalizedFeedResponse> {
    const response: PersonalizedFeedResponse = new PersonalizedFeedResponse();
    if (!session.hasBduss()) {
      response.failLocal('未登录，无法获取推荐流');
      return response;
    }
    const check: string = TiebaProtocol.checkDevice(device);
    if (TiebaProtocol.failOnCheck(check, response)) {
      return response;
    }
    const body: Uint8Array = PersonalizedParams.wrapMultipart(
      PersonalizedParams.buildRequest(loadType, pn, pageThreadCount, device, session));
    const bytes: Uint8Array | undefined = await TiebaProtocol.postProtobuf(
      device, session, PersonalizedParams.url(TiebaHost.APP), body, response);
    if (bytes === undefined) {
      return response;
    }
    const errorno: number = parsePersonalizedErrorno(bytes);
    if (errorno !== 0) {
      response.failBusiness(errorno, `服务端错误 ${errorno}`);
      hilog.warn(0x0000, 'ThreadApi', 'personalized errorno=%{public}d loadType=%{public}d pn=%{public}d',
        errorno, loadType, pn);
      return response;
    }
    response.ok = true;
    response.data = parsePersonalizedFeed(bytes);
    return response;
  }

  async fetchVideoFeed(device: TiebaDevice, session: TiebaSession, environment: VideoFeedEnvironment,
    loadType: number): Promise<VideoFeedResponse> {
    const response: VideoFeedResponse = new VideoFeedResponse();
    const check: string = TiebaProtocol.checkDevice(device);
    if (TiebaProtocol.failOnCheck(check, response)) {
      return response;
    }
    if (!VideoFeedParams.valid(environment, loadType)) {
      response.failLocal('视频请求参数未确认');
      return response;
    }
    const source: string | undefined = await TiebaProtocol.postSignedFormText(
      device, VideoFeedParams.PATH, VideoFeedParams.build(device, session, environment, loadType), response);
    if (source === undefined) {
      return response;
    }
    const data: VideoFeedResult = parseVideoFeed(source);
    if (data.code !== 0) {
      response.failBusiness(data.code, data.message);
      return response;
    }
    response.data = data;
    response.ok = true;
    return response;
  }

  /**
   * 我的收藏列表（`POST /c/f/post/threadstore`）。
   * 翻页游标只能是 `offset`（条目偏移，从 0 起），服务端忽略 `pn`。
   */
  async fetchStoredThreads(device: TiebaDevice, session: TiebaSession, uid: number,
    offset: number, pageSize: number): Promise<StoredThreadsResponse> {
    const response: StoredThreadsResponse = new StoredThreadsResponse();
    if (!session.hasBduss()) {
      response.failLocal('未登录，无法获取收藏');
      return response;
    }
    const params: SignParam[] = TiebaCommonParams.build(device, session);
    params.push(
      new SignParam('user_id', String(uid)),
      new SignParam('offset', String(offset)),
      new SignParam('rn', String(pageSize))
    );
    const signed: SignParam[] = await TiebaProtocol.signAppParams(params);
    const transport: HttpResult = await TiebaProtocol.appClient(device).postForm(
      `https://${TiebaHost.APP}/c/f/post/threadstore`,
      TiebaCommonParams.encodeForm(signed));
    if (!transport.ok) {
      response.transportError = transport.error;
      return response;
    }
    const text: string = decodeUtf8(transport.bytes);
    let envelope: RawStoredThreadResponse;
    try {
      envelope = JSON.parse(text) as RawStoredThreadResponse;
    } catch (err) {
      TiebaProtocol.failNotJsonDetail(response, (err as Error).message);
      return response;
    }
    const list: StoredThreadList = StoredThreadList.fromRaw(envelope);
    if (list.errorCode !== ERROR_OK) {
      response.failBusiness(list.errorCode, list.errorMsg);
      return response;
    }
    response.ok = true;
    response.data = list.items;
    return response;
  }

  async addStoreThread(device: TiebaDevice, session: TiebaSession, tid: number,
    pid: number): Promise<StoreOpResponse> {
    const response: StoreOpResponse = new StoreOpResponse();
    if (tid <= 0) {
      response.failLocal('帖子 id 无效');
      return response;
    }
    if (pid <= 0) {
      response.failLocal('首楼 id 无效，无法提交收藏');
      return response;
    }
    if (!session.hasBduss()) {
      response.failLocal('需要登录后才能收藏');
      return response;
    }
    if (session.tbs.length === 0) {
      response.failLocal('缺少 tbs，无法提交收藏');
      return response;
    }
    const deviceError: string = TiebaProtocol.checkDevice(device);
    if (TiebaProtocol.failOnCheck(deviceError, response)) {
      return response;
    }
    const params: SignParam[] = StoreParams.buildAdd(device, session, tid, pid);
    const text: string | undefined = await TiebaProtocol.postSignedFormText(
      device, StoreParams.ADD_PATH, params, response);
    if (text !== undefined) {
      response.ok = true;
    }
    hilog.info(0x0000, 'ThreadApi',
      'store result: path=%{public}s op=add tid=%{public}d pid=%{public}d'
        + ' responded=%{public}s ok=%{public}s errorCode=%{public}s errorMsg=%{public}s',
      StoreParams.ADD_PATH, tid, pid, String(text !== undefined), String(response.ok),
      String(response.errorCode), response.errorMessage);
    return response;
  }

  async removeStoreThread(device: TiebaDevice, session: TiebaSession, tid: number): Promise<StoreOpResponse> {
    const response: StoreOpResponse = new StoreOpResponse();
    if (tid <= 0) {
      response.failLocal('帖子 id 无效');
      return response;
    }
    if (!session.hasBduss()) {
      response.failLocal('需要登录后才能操作收藏');
      return response;
    }
    if (session.tbs.length === 0) {
      response.failLocal('缺少 tbs，无法提交收藏');
      return response;
    }
    const deviceError: string = TiebaProtocol.checkDevice(device);
    if (TiebaProtocol.failOnCheck(deviceError, response)) {
      return response;
    }
    const uid: number = await userApi.accountUid(session);
    const params: SignParam[] = StoreParams.buildRemove(device, session, tid, uid);
    const text: string | undefined = await TiebaProtocol.postSignedFormText(
      device, StoreParams.RM_PATH, params, response);
    if (text !== undefined) {
      response.ok = true;
    }
    hilog.info(0x0000, 'ThreadApi',
      'store result: path=%{public}s op=rm tid=%{public}d uid=%{public}s'
        + ' responded=%{public}s ok=%{public}s errorCode=%{public}s errorMsg=%{public}s',
      StoreParams.RM_PATH, tid, uid > 0 ? 'resolved' : '0(fallback)',
      String(text !== undefined), String(response.ok),
      String(response.errorCode), response.errorMessage);
    return response;
  }

  async agreePost(device: TiebaDevice, session: TiebaSession, tid: number, pid: number,
    agree: boolean, objType: AgreeObjType = AgreeObjType.POST,
    forumId: number = 0): Promise<AgreeResponse> {
    const response: AgreeResponse = new AgreeResponse();
    if (tid <= 0) {
      response.failLocal('帖子 id 无效');
      return response;
    }
    if (objType !== AgreeObjType.THREAD && pid <= 0) {
      response.failLocal('楼层 id 无效');
      return response;
    }
    if (!session.hasBduss()) {
      response.failLocal('需要登录后才能点赞');
      return response;
    }
    if (session.tbs.length === 0) {
      response.failLocal('缺少 tbs，无法提交点赞');
      return response;
    }
    const deviceError: string = TiebaProtocol.checkDevice(device);
    if (TiebaProtocol.failOnCheck(deviceError, response)) {
      return response;
    }

    const uid: number = await userApi.accountUid(session);
    const antiSpam: SignParam[] = AntiSpamParams.generate(Date.now());
    const params: SignParam[] = AgreeParams.build(
      device, session, uid, tid, pid, agree ? '0' : '1', objType, antiSpam, forumId);
    const headers: Record<string, string> = AgreeParams.headers(uid);
    const objTypeText: string = String(objType);
    const identityText: string = `host=${AgreeParams.HOST} uid=${uid > 0 ? 'set' : '(unknown)'}`
      + ` _client_version=${AgreeParams.CLIENT_VERSION}`
      + ` cuid=${briefParamValue(paramValueOf(params, 'cuid'))}`
      + ` cuid_galaxy2=${paramValueOf(params, 'cuid_galaxy2') === '<missing>' ? '(absent)' : 'present(same-as-cuid)'}`
      + ` _client_id=${paramValueOf(params, '_client_id') === '<missing>' ? '(absent)' : 'present'}`
      + ` _os_version=${paramValueOf(params, '_os_version')}`
      + ` model=${briefParamValue(paramValueOf(params, 'model'))}`
      + ` net_type=${paramValueOf(params, 'net_type')}`
      + ` _phone_imei=${paramValueOf(params, '_phone_imei')}`
      + ` from=${paramValueOf(params, 'from') === '<missing>' ? '(absent)' : 'PRESENT(!)'}`
      + ` stoken=${session.stoken.length > 0 ? 'present' : '(empty)'}`
      + ` cookie=${AgreeParams.COOKIE} client_user_token=${uid > 0 ? 'present' : 'empty'}`;

    const opts: AppRequestOptions = new AppRequestOptions();
    opts.host = AgreeParams.HOST;
    opts.versionOverride = AgreeParams.CLIENT_VERSION;
    opts.extraHeaders = headers;
    const text: string | undefined = await TiebaProtocol.postSignedFormText(
      device, AgreeParams.PATH, params, response, opts);
    if (text === undefined) {
      hilog.info(0x0000, 'ThreadApi',
        'agree result: path=/c/c/agree/opAgree agree_type=2 op_type=%{public}s obj_type=%{public}s'
          + ' identity[%{public}s] responded=false ok=false errorCode=%{public}s errorMsg=%{public}s'
          + ' transportErr=%{public}s',
        agree ? '0' : '1', objTypeText, identityText, String(response.errorCode), response.errorMessage,
        response.transportError.length === 0 ? '(none)' : response.transportError);
      return response;
    }

    response.ok = true;
    try {
      const obj: object = JSON.parse(text);
      if (typeof obj === 'object' && obj !== null) {
        const data: Record<string, object> = obj as Record<string, object>;
        const agreeRaw: object | undefined = (data['data'] as Record<string, object> | undefined)?.['agree'];
        if (agreeRaw !== undefined) {
          const agreeObj: Record<string, string> = agreeRaw as Record<string, string>;
          response.agreeScore = typeof agreeObj['score'] === 'string' ? agreeObj['score'] : '';
          response.isFirstAgree = typeof agreeObj['is_first_agree'] === 'string' ? agreeObj['is_first_agree'] : '';
        }
      }
    } catch (_) { /* 解析失败不阻塞 */ }

    hilog.info(0x0000, 'ThreadApi',
      'agree result: path=/c/c/agree/opAgree agree_type=2 op_type=%{public}s obj_type=%{public}s'
        + ' identity[%{public}s] responded=true ok=true bodyBytes=%{public}s'
        + ' agreeScore=%{public}s isFirstAgree=%{public}s',
      agree ? '0' : '1', objTypeText, identityText, String(text.length),
      response.agreeScore, response.isFirstAgree);
    return response;
  }

  /** 发表回复或楼层评论（Protobuf `/c/c/post/add?cmd=309731`）。 */
  async replyToThread(device: TiebaDevice, session: TiebaSession, tid: number, fid: number,
    forumName: string, content: string, target?: AddPostTarget, withTail?: boolean): Promise<ReplyResponse> {
    const response: ReplyResponse = new ReplyResponse();
    const text: string = content.trim();
    if (withTail !== undefined && typeof withTail !== 'boolean') {
      response.failLocal('小尾巴附加选项无效');
      return response;
    }
    if (tid <= 0) {
      response.failLocal('帖子 id 无效');
      return response;
    }
    if (fid <= 0) {
      response.failLocal('吧 id 无效，无法发表回复');
      return response;
    }
    if (forumName.length === 0) {
      response.failLocal('吧名缺失，无法发表回复');
      return response;
    }
    if (text.length === 0) {
      response.failLocal('回复内容为空');
      return response;
    }
    if (!session.hasBduss()) {
      response.failLocal('需要登录后才能发表回复');
      return response;
    }
    if (session.tbs.length === 0) {
      response.failLocal('缺少 tbs，无法发表回复');
      return response;
    }
    const check: string = TiebaProtocol.checkDevice(device);
    if (TiebaProtocol.failOnCheck(check, response)) {
      return response;
    }

    const body: Uint8Array = AddPostParams.wrapMultipart(
      AddPostParams.buildRequest(text, String(fid), forumName, String(tid), device, session, target, undefined, withTail));
    const transport: HttpResult = await TiebaProtocol.postProtobufRaw(
      device, session, AddPostParams.url(TiebaHost.APP), body);
    if (!transport.ok) {
      const httpRisk: RiskDecision = detectHttpRisk(transport.effectiveUrl, transport.headers);
      if (httpRisk.action !== RiskAction.NONE) {
        response.risk = httpRisk;
        response.failBusiness(transport.code, httpRisk.userMessage);
        return response;
      }
      response.transportError = transport.error;
      return response;
    }
    const httpRisk: RiskDecision = detectHttpRisk(transport.effectiveUrl, transport.headers);
    if (httpRisk.action !== RiskAction.NONE) {
      response.risk = httpRisk;
      response.failBusiness(transport.code, httpRisk.userMessage);
      return response;
    }
    const parsed: AddPostResult = AddPostResult.fromBytes(transport.bytes);
    response.result = parsed;
    if (!parsed.accepted()) {
      const msg: string = parsed.errorMsg.length > 0 ? parsed.errorMsg : `服务端错误 ${parsed.errorCode}`;
      response.risk = classifyReplyRisk(parsed.errorCode, msg);
      response.failBusiness(parsed.errorCode, msg);
      hilog.warn(0x0000, 'ThreadApi',
        'reply rejected tid=%{public}d errorCode=%{public}d riskAction=%{public}d msg=%{public}s',
        tid, parsed.errorCode, response.risk.action, parsed.errorMsg);
      return response;
    }
    response.ok = true;
    hilog.info(0x0000, 'ThreadApi',
      'reply accepted tid=%{public}d fid=%{public}d pid=%{public}d targetPid=%{public}s',
      tid, fid, parsed.pid, String(target !== undefined && target.postId.length > 0));
    return response;
  }

  /** Web 表单回帖降级探测通道（`POST https://tieba.baidu.com/f/commit/post/add`）。 */
  async replyToThreadWebFallback(session: TiebaSession, tid: number, fid: number,
    forumName: string, content: string, target?: AddPostTarget): Promise<ReplyResponse> {
    const response: ReplyResponse = new ReplyResponse();
    if (!session.hasBduss() || session.tbs.length === 0) {
      response.failLocal('缺少登录凭据或 tbs，无法执行 Web 降级探测');
      return response;
    }
    const pairs: string[] = [
      `ie=utf-8`,
      `kw=${encodeURIComponent(forumName)}`,
      `fid=${encodeURIComponent(String(fid))}`,
      `tid=${encodeURIComponent(String(tid))}`,
      `tbs=${encodeURIComponent(session.tbs)}`,
      `content=${encodeURIComponent(content.trim())}`,
      `__type__=reply`
    ];
    if (target !== undefined && target.postId.length > 0) {
      pairs.push(`quote_id=${encodeURIComponent(target.postId)}`);
      pairs.push(`repostid=${encodeURIComponent(target.postId)}`);
    }
    const opts: WebRequestOptions = new WebRequestOptions();
    opts.session = session;
    opts.extraHeaders = {
      'Referer': `https://${TiebaHost.WEB}/p/${tid}`,
      'Origin': `https://${TiebaHost.WEB}`,
      'X-Requested-With': 'XMLHttpRequest'
    };
    const transport: HttpResult = await TiebaProtocol.postWebForm(
      `https://${TiebaHost.WEB}/f/commit/post/add`, pairs.join('&'), opts);
    const bodyText: string = transport.bytes.length > 0 ? decodeUtf8(transport.bytes) : '';
    const httpRisk: RiskDecision = detectHttpRisk(transport.effectiveUrl, transport.headers, bodyText);
    if (httpRisk.action !== RiskAction.NONE) {
      response.risk = httpRisk;
      response.failBusiness(transport.code, httpRisk.userMessage);
      return response;
    }
    if (!transport.ok) {
      response.transportError = transport.error;
      return response;
    }
    try {
      const raw: Record<string, Object> = JSON.parse(bodyText) as Record<string, Object>;
      const codeVal: Object | undefined = raw['no'] !== undefined ? raw['no'] : raw['err_code'];
      const errCode: number = typeof codeVal === 'number' ? codeVal : Number.parseInt(String(codeVal ?? -1), 10);
      const errMsg: string = typeof raw['error'] === 'string'
        ? raw['error'] as string
        : (typeof raw['err_msg'] === 'string' ? raw['err_msg'] as string : '');
      const dataObj: Record<string, Object> | undefined =
        raw['data'] !== undefined && typeof raw['data'] === 'object' ? raw['data'] as Record<string, Object> : undefined;
      if (errCode === 0) {
        const res: AddPostResult = new AddPostResult();
        res.errorCode = 0;
        res.tid = tid;
        if (dataObj !== undefined && dataObj['pid'] !== undefined) {
          const parsedPid: number = Number.parseInt(String(dataObj['pid']), 10);
          if (!Number.isNaN(parsedPid) && parsedPid > 0) {
            res.pid = parsedPid;
          }
        }
        response.result = res;
        response.ok = true;
        return response;
      }
      let needVcode: boolean = false;
      let vcodeStr: string = '';
      let vcodeType: number = 0;
      let vcodeReason: string = '';
      if (dataObj !== undefined && dataObj['vcode'] !== undefined && typeof dataObj['vcode'] === 'object') {
        const vcodeObj: Record<string, Object> = dataObj['vcode'] as Record<string, Object>;
        needVcode = Number(vcodeObj['need_vcode'] ?? 0) === 1;
        vcodeStr = typeof vcodeObj['captcha_vcode_str'] === 'string' ? vcodeObj['captcha_vcode_str'] as string : '';
        vcodeType = Number(vcodeObj['captcha_code_type'] ?? 0);
        vcodeReason = typeof vcodeObj['str_reason'] === 'string' ? vcodeObj['str_reason'] as string : '';
      }
      const finalMsg: string = vcodeReason.length > 0 ? vcodeReason : (errMsg.length > 0 ? errMsg : `服务端错误 ${errCode}`);
      response.risk = classifyReplyRisk(errCode, finalMsg, needVcode, vcodeStr, vcodeType);
      response.failBusiness(errCode, finalMsg);
      return response;
    } catch (_) {
      response.failBusiness(-1, 'Web 降级响应解析失败');
      return response;
    }
  }

  /** 隐性风控双态差分匿名回查。 */
  async probeReplyPublicVisibility(device: TiebaDevice, tid: number, pid: number,
    parentPid: number = 0): Promise<ShadowBanStatus> {
    if (tid <= 0 || pid <= 0) {
      return ShadowBanStatus.CHECK_FAILED;
    }
    const anonSession: TiebaSession = new TiebaSession();
    if (parentPid > 0) {
      const firstPage: SubPostResponse = await this.fetchSubPosts(device, anonSession, tid, parentPid, 0, 1, 30);
      if (!firstPage.ok) {
        return ShadowBanStatus.CHECK_FAILED;
      }
      if (firstPage.data.subPosts.some((item): boolean => item.pid === pid)) {
        return ShadowBanStatus.PUBLIC_VISIBLE;
      }
      const totalPage: number = firstPage.data.totalPage;
      if (totalPage > 1) {
        const lastPage: SubPostResponse =
          await this.fetchSubPosts(device, anonSession, tid, parentPid, 0, totalPage, 30);
        if (!lastPage.ok) {
          return ShadowBanStatus.CHECK_FAILED;
        }
        if (lastPage.data.subPosts.some((item): boolean => item.pid === pid)) {
          return ShadowBanStatus.PUBLIC_VISIBLE;
        }
      }
      return ShadowBanStatus.SUSPECTED_HIDDEN;
    }
    const descPage: ThreadDetailResponse =
      await this.fetchThreadDetail(device, anonSession, tid, 1, 30, ReplySortType.DESC);
    if (!descPage.ok) {
      return ShadowBanStatus.CHECK_FAILED;
    }
    if (descPage.data.posts.some((post): boolean => post.pid === pid)) {
      return ShadowBanStatus.PUBLIC_VISIBLE;
    }
    const totalPage: number = descPage.data.page.totalPage;
    if (totalPage > 1) {
      const tailPage: ThreadDetailResponse =
        await this.fetchThreadDetail(device, anonSession, tid, totalPage, 30, ReplySortType.ASC);
      if (!tailPage.ok) {
        return ShadowBanStatus.CHECK_FAILED;
      }
      if (tailPage.data.posts.some((post): boolean => post.pid === pid)) {
        return ShadowBanStatus.PUBLIC_VISIBLE;
      }
    }
    return ShadowBanStatus.SUSPECTED_HIDDEN;
  }

  /** 发表主题帖（App Form `/c/c/thread/add`）。 */
  async addThread(device: TiebaDevice, session: TiebaSession, title: string, content: string,
    fid: number, forumName: string, nickname: string, topicId: number,
    isHide: string, contentStatement: string, tabId: number = 0, tabName: string = ''): Promise<AddThreadResponse> {
    const response: AddThreadResponse = new AddThreadResponse();
    const trimmedTitle: string = title.trim();
    const trimmedContent: string = content.trim();
    const forum: string = forumName.trim();
    if (trimmedTitle.length === 0 && trimmedContent.length === 0) {
      response.failLocal('标题和正文不能都为空');
      return response;
    }
    if (fid <= 0) {
      response.failLocal('还没有选择要发布到哪个吧');
      return response;
    }
    if (forum.length === 0) {
      response.failLocal('吧名缺失，无法发布');
      return response;
    }
    if (!session.hasBduss()) {
      response.failLocal('需要登录后才能发布');
      return response;
    }
    if (session.tbs.length === 0) {
      response.failLocal('缺少 tbs，无法发布');
      return response;
    }
    if (session.stoken.length === 0) {
      response.failLocal('登录态缺少 STOKEN，无法发布');
      return response;
    }
    const check: string = TiebaProtocol.checkDevice(device);
    if (TiebaProtocol.failOnCheck(check, response)) {
      return response;
    }
    const params: SignParam[] = AddThreadParams.build(device, session, trimmedTitle, trimmedContent,
      fid, forum, nickname.trim(), topicId, isHide, contentStatement, tabId, tabName);
    const text: string | undefined = await TiebaProtocol.postSignedFormText(
      device, AddThreadParams.PATH, params, response);
    if (text === undefined) {
      hilog.warn(0x0000, 'ThreadApi', 'thread add not accepted fid=%{public}d tabId=%{public}d code=%{public}d local=%{public}s',
        fid, tabId, response.errorCode, response.localMessage);
      return response;
    }
    const parsed: AddThreadResult = parseAddThreadResponse(text);
    response.result = parsed;
    if (!parsed.accepted()) {
      if (parsed.code === ADD_THREAD_LOCAL) {
        response.failLocal(parsed.describeFailure());
      } else {
        response.failBusiness(parsed.code, parsed.message);
      }
      hilog.warn(0x0000, 'ThreadApi', 'thread add rejected fid=%{public}d tabId=%{public}d code=%{public}d msg=%{public}s',
        fid, tabId, parsed.code, parsed.message);
      return response;
    }
    response.ok = true;
    hilog.info(0x0000, 'ThreadApi',
      'thread add accepted fid=%{public}d tabId=%{public}d titleLen=%{public}d contentLen=%{public}d tidKnown=%{public}s',
      fid, tabId, trimmedTitle.length, trimmedContent.length, String(parsed.tid > 0));
    return response;
  }

  /** 提交帖子投票（Protobuf `POST /c/c/post/addPollPost?cmd=309006`）。 */
  async submitPoll(device: TiebaDevice, session: TiebaSession, tid: number, forumId: number,
    optionIds: number[]): Promise<PollVoteResponse> {
    const response: PollVoteResponse = new PollVoteResponse();
    if (tid <= 0 || forumId <= 0) {
      response.failLocal('帖子或贴吧信息缺失，无法投票');
      return response;
    }
    if (optionIds.length === 0) {
      response.failLocal('请先选择投票项');
      return response;
    }
    if (!session.hasBduss()) {
      response.failLocal('需要登录后才能投票');
      return response;
    }
    if (session.tbs.length === 0) {
      response.failLocal('缺少 tbs，无法投票');
      return response;
    }
    const check: string = TiebaProtocol.checkDevice(device);
    if (TiebaProtocol.failOnCheck(check, response)) {
      return response;
    }
    const body: Uint8Array = AddPollPostParams.build(device, session, tid, forumId, optionIds);
    const bytes: Uint8Array | undefined = await TiebaProtocol.postProtobuf(
      device, session, AddPollPostParams.url(), body, response);
    if (bytes === undefined) {
      return response;
    }
    const outcome: PollVoteOutcome = parsePollVoteBytes(bytes);
    if (!outcome.accepted()) {
      response.failBusiness(outcome.errorCode,
        outcome.errorMsg.length > 0 ? outcome.errorMsg : `投票失败（错误码 ${outcome.errorCode}）`);
      return response;
    }
    response.ok = true;
    return response;
  }

  /** 我的帖子主页可见性修改（`/c/c/thread/setPrivacy`）。 */
  async setMyThreadVisibility(device: TiebaDevice, session: TiebaSession, uid: number,
    fid: number, tid: number, pid: number, hidden: boolean): Promise<ApiResult> {
    const response: ApiResult = new ApiResult();
    if (![uid, fid, tid, pid].every((id: number): boolean => Number.isSafeInteger(id) && id > 0)) {
      response.failLocal('帖子或账号身份不完整，无法修改主页可见性');
      return response;
    }
    if (!session.hasBduss() || session.tbs.length === 0) {
      response.failLocal('登录凭据未就绪，请重新登录后操作');
      return response;
    }
    const check: string = TiebaProtocol.checkDevice(device);
    if (TiebaProtocol.failOnCheck(check, response)) {
      return response;
    }
    const text: string | undefined = await TiebaProtocol.postSignedFormText(
      device, MyThreadParams.VISIBILITY_PATH,
      MyThreadParams.visibility(device, session, uid, fid, tid, pid, hidden), response);
    if (text === undefined) {
      return response;
    }
    response.ok = privacyWriteConfirmed(text);
    if (!response.ok) {
      response.failLocal('主页可见性修改结果未确认，请刷新核对');
    }
    return response;
  }

  async deleteMyThread(device: TiebaDevice, session: TiebaSession, fid: number, tid: number): Promise<ApiResult> {
    const response: ApiResult = new ApiResult();
    if (![fid, tid].every((id: number): boolean => Number.isSafeInteger(id) && id > 0)) {
      response.failLocal('帖子身份不完整，无法删除');
      return response;
    }
    if (!session.hasBduss() || session.tbs.length === 0) {
      response.failLocal('登录凭据未就绪，请重新登录后操作');
      return response;
    }
    const check: string = TiebaProtocol.checkDevice(device);
    if (TiebaProtocol.failOnCheck(check, response)) {
      return response;
    }
    const text: string | undefined = await TiebaProtocol.postSignedFormText(
      device, MyThreadParams.DELETE_PATH,
      MyThreadParams.deleteThread(device, session, fid, tid), response);
    if (text === undefined) {
      return response;
    }
    response.ok = privacyWriteConfirmed(text);
    if (!response.ok) {
      response.failLocal('删除结果未确认，请刷新核对');
    }
    return response;
  }

  /** 删除本人普通回复或楼中楼。 */
  async deleteMyPost(device: TiebaDevice, session: TiebaSession, fid: number, tid: number,
    pid: number, isSubPost: boolean): Promise<ApiResult> {
    const response: ApiResult = new ApiResult();
    if (![fid, tid, pid].every((id: number): boolean => Number.isSafeInteger(id) && id > 0)) {
      response.failLocal('评论身份不完整，无法删除');
      return response;
    }
    if (!session.hasBduss() || session.tbs.length === 0) {
      response.failLocal('登录凭据未就绪，请重新登录后操作');
      return response;
    }
    const check: string = TiebaProtocol.checkDevice(device);
    if (TiebaProtocol.failOnCheck(check, response)) {
      return response;
    }
    const text: string | undefined = await TiebaProtocol.postSignedFormText(
      device, MyThreadParams.DELETE_POST_PATH,
      MyThreadParams.deletePost(device, session, fid, tid, pid, isSubPost), response);
    if (text === undefined) {
      return response;
    }
    response.ok = privacyWriteConfirmed(text);
    if (!response.ok) {
      response.failLocal('删除结果未确认，请刷新核对');
    }
    return response;
  }

  async setMyThreadReplyPermission(device: TiebaDevice, session: TiebaSession, tid: number,
    permission: ThreadReplyPermission): Promise<ApiResult> {
    const response: ApiResult = new ApiResult();
    const writeValue: number = replyPermissionWriteValue(permission);
    if (!Number.isSafeInteger(tid) || tid <= 0 || writeValue <= 0) {
      response.failLocal('帖子身份或评论权限参数无效');
      return response;
    }
    if (!session.hasBduss()) {
      response.failLocal('登录凭据未就绪，请重新登录后操作');
      return response;
    }
    const check: string = TiebaProtocol.checkDevice(device);
    if (TiebaProtocol.failOnCheck(check, response)) {
      return response;
    }
    const text: string | undefined = await TiebaProtocol.postSignedFormText(
      device, MyThreadParams.REPLY_PERMISSION_PATH,
      MyThreadParams.replyPermission(device, session, tid, writeValue), response);
    if (text === undefined) {
      return response;
    }
    response.ok = privacyWriteConfirmed(text);
    if (!response.ok) {
      response.failLocal('评论权限设置结果未确认，请刷新核对');
    }
    return response;
  }
}

export const threadApi: ThreadApi = new ThreadApi();
