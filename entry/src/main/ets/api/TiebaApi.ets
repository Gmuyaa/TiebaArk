/**
 * 接口层：每个方法对应一个端点，负责组参数（`net/TiebaParams`）、发请求（`net/HttpClient`）与判成功，
 * 响应体交给 `model/` 的 `parse*` 解析。这里不持有状态、不做缓存；失败按 `ApiResult.ok` 如实返回，
 * 服务端 errno/errmsg 原样带回，不伪造成功。
 */
import { hilog } from '@kit.PerformanceAnalysisKit';
import { ForumSquareData, parseForumSquare } from '../model/ForumSquare';
import { AddPostResult } from '../model/AddPostResult';
import {
  RiskAction, RiskDecision, ShadowBanStatus, classifyReplyRisk, detectHttpRisk
} from '../model/RiskControl';
import { ADD_THREAD_LOCAL, AddThreadResult, parseAddThreadResponse } from '../model/AddThreadResult';
import { AtCandidateKind, AtCandidates, parseAtCandidates, validAtKind } from '../model/AtCandidates';
import { parseAtMentions } from '../model/AtMentions';
import { AuthorBlockScope, parseAuthorBlock } from '../model/AuthorBlock';
import {
  AvatarUploadInput, avatarUploadEnvelopeShape, avatarUploadInputError, parseAvatarUpload
} from '../model/AvatarUpload';
import { parseCreateForumChallenge } from '../model/CreateForum';
import { FollowForumList } from '../model/FollowForum';
import { FollowKind, parseFollowWrite } from '../model/FollowOperation';
import { ForbiddenForums, forbiddenForumsContain, parseForbiddenForums } from '../model/ForbiddenForums';
import { ForumHeadlineResult, parseForumHeadlineJson } from '../model/ForumHeadline';
import { recordFetchedForumAvatar } from '../model/ForumAvatarStore';
import { BawuTeamResult, ForumMemberResult, parseBawuTeam, parseForumMembers } from '../model/ForumMember';
import { ForumSearchPage, SearchPostForumProtoResult, parseSearchPostForumProto } from '../model/ForumSearch';
import { RawHotTopicResponse, parseHotTopics } from '../model/HotTopic';
import { HotTopicCardInfo, parseHotTopicCard } from '../model/HotTopicCard';
import { ImageUploadChunk, imageUploadChunkError, parseImageUpload } from '../model/ImageUpload';
import { parseImageWatermark } from '../model/ImageWatermark';
import { MemeEmojiData } from '../model/MemeEmoji';
import { MessageSettingField, parseMessageSettings, validMessageSetting } from '../model/MessageSettings';
import {
  RawStoredThreadResponse, StoredThreadList, UserPostItem, expandUserReplies, parseUserPostErrorno,
  parseUserPostProto
} from '../model/MyContent';
import { NotifyKind, NotifyResult, parseNotifyAgree, parseNotifyReply } from '../model/Notify';
import { NotifyUnreadResult, parseNotifyUnread } from '../model/NotifyUnread';
import { OfficialMessageSettings, parseOfficialMessages } from '../model/OfficialMessages';
import { DirectoryData, DirectoryKind, parseDirectory } from '../model/PageDirectory';
import { parsePersonalizedErrorno, parsePersonalizedFeed } from '../model/PersonalizedFeed';
import {
  PrivacyMarkField, PrivacyMarks, parsePrivacyMarks, privacyWriteConfirmed, validPrivacyMark
} from '../model/PrivacyMarks';
import {
  AccountPrivacy, AccountPrivacyField, parseAccountPrivacy, validAccountPrivacy
} from '../model/AccountPrivacy';
import { SearchPostPage, searchScopeForum, searchPostAuthorAvatar } from '../model/SearchPost';
import { parseSignStats } from '../model/SignStats';
import { parseOfficialSign, parseOfficialSignCapability } from '../model/OfficialSign';
import { OfficialSignResponse, OfficialSignCapabilityResponse } from './ApiResponses';
import { TailChange, TailList, parseTailWrite, parseTails, tailChangeError } from '../model/Tails';
import {
  PollVoteOutcome, ReplySortType, SubPostPage, ThreadDetail, ThreadReplyPermission, parsePollVoteBytes,
  replyPermissionWriteValue
} from '../model/ThreadDetail';
import { ForumBrief, ForumTab, ThreadListResult } from '../model/ThreadList';
import { UserProfileInfo, mergeProfile, parseProtoErrorno, parseSelfProfileProto, parseUserInfo } from '../model/UserProfile';
import { parseUserSearch, UserSearchParseResult } from '../model/UserSearch';
import { VideoFeedEnvironment, VideoFeedResult, parseVideoFeed } from '../model/VideoFeed';
import { voicePayloadError } from '../model/VoiceClip';
import { AgreeTrace } from '../net/AgreeTrace';
import { HttpClient, HttpResult } from '../net/HttpClient';
import {
  AddPollPostParams, AddPostParams, AddPostTarget, AddThreadParams, AgreeMeParams, AgreeObjType, AgreeParams, AntiSpamParams,
  AtCandidatesParams,
  AtMentionsParams, AuthorBlockParams, AvatarUploadParams, BawuTeamParams, CancelForbiddenForumParams,
  CreateForumParams, FollowParams, ForbiddenForumsParams, ForumMemberParams, FrsHeadlineParams,
  ImageUploadParams, ImageWatermarkParams, MemeEmojiParams, MessageSettingsParams, OfficialMessagesParams,
  SearchPostForumParams,
  MyThreadParams, NotifyUnreadParams, PersonalizedParams, PrivacyMarksParams, AccountPrivacyParams, RemoveFanParams, ReplyMeParams, SelfProfileParams, StoreParams, SubmitDislikeParams,
  TailsParams, TiebaCommonParams, TiebaDevice, TiebaHost, TiebaSession, TiebaVersion, UserPostParams,
  VideoFeedParams, VoiceAudioParams
} from '../net/TiebaParams';
import { PC_SEARCH_REFERER, WebPcSign } from '../net/WebPcSign';
import { avatarTracePhase, avatarUptimeMs } from '../utils/AvatarTrace';
import { CryptoUtil, SignParam, SignSalt } from '../utils/CryptoUtil';
import { decodeUtf8 } from '../utils/TextCodec';
import { RawForumGuideResponse } from '../model/RawForumGuide';
import { RawFrsPage, RawGeneralTabList } from '../model/RawFrsPage';
import { RawSearchPostResponse } from '../model/RawSearchPost';
import { RawSubPostPageResponse, RawThreadPage } from '../model/RawThreadPage';
import { MyLikedApi, MyLikedResult } from './MyLikedApi';
import { ApiResult } from './ApiResult';
import {
  ThreadListResponse, ThreadDetailResponse, HotTopicCardResponse, SubPostResponse, StoredThreadsResponse, UserPostsResponse,
  PersonalizedFeedResponse, SearchPostResponse, ForumSearchResponse, HotTopicsResponse, FollowForumsResponse,
  SignForumResponse, TbsResponse, AgreeResponse, StoreOpResponse, PollVoteResponse, MemeEmojiResponse, MemeCollectResponse,
  AddThreadResponse, ReplyResponse, DirectoryResponse, PublicProfileResponse, AuthorBlockResponse, ForumMemberResponse,
  BawuTeamResponse, NotifyResponse, NotifyUnreadResponse, MessageSettingsResponse, PrivacyMarksResponse,
  AccountPrivacyResponse, AtCandidatesResponse,
  VoiceAudioResponse, ImageUploadChunkResponse, ImageWatermarkResponse, OfficialMessagesResponse,
  VideoFeedResponse, ForbiddenForumsResponse, ForumBlockResponse, TailsResponse, TailWriteResponse,
  AvatarUploadResponse, CreateForumChallengeResponse, UserSearchResponse
} from './ApiResponses';

// 保留既有导入路径；响应类型集中维护在独立模块。
export {
  ApiResult, ThreadListResponse, ThreadDetailResponse, HotTopicCardResponse, SubPostResponse, StoredThreadsResponse,
  UserPostsResponse, PersonalizedFeedResponse, SearchPostResponse, ForumSearchResponse, HotTopicsResponse,
  FollowForumsResponse, SignForumResponse, TbsResponse, AgreeResponse, StoreOpResponse, PollVoteResponse, MemeEmojiResponse,
  MemeCollectResponse, ReplyResponse, DirectoryResponse, PublicProfileResponse, AuthorBlockResponse,
  ForumMemberResponse, BawuTeamResponse, NotifyResponse, NotifyUnreadResponse, MessageSettingsResponse, PrivacyMarksResponse,
  AccountPrivacyResponse, AtCandidatesResponse, VoiceAudioResponse, ImageUploadChunkResponse, ImageWatermarkResponse,
  OfficialMessagesResponse, VideoFeedResponse, ForbiddenForumsResponse, ForumBlockResponse, TailsResponse,
  TailWriteResponse, AvatarUploadResponse, CreateForumChallengeResponse, UserSearchResponse
};

/** 贴吧接口编排：参数、签名、传输、业务错误检查与模型解析。HTTP 200 仍可能携带业务错误。 */

const ERROR_OK: number = 0;
/** `error_code` 存在但无法解析成数字时的兜底码；宁可判失败也不猜成成功 */
const ERROR_UNKNOWN: number = -2;
/** 帖子不存在或已删除的业务码。 */
export const ERRNO_THREAD_DELETED: number = 4;
/** 网页 userinfo 接口需要浏览器 UA，并同时携带 BDUSS 与 STOKEN。 */
const BROWSER_UA: string = 'Mozilla/5.0 (Linux; Android 14; HarmonyOS) AppleWebKit/537.36';
const USERINFO_URL: string = 'https://tieba.baidu.com/f/user/json_userinfo';

/** 社交资料走 protobuf 通道，由 SelfProfileParams 打包、parseSelfProfileProto 解析。 */

/** 业务错误在模型解析前检查。error_code 可能为数字或字符串，统一归一后比较。 */
interface ApiEnvelope {
  error_code?: number | string;
  error_msg?: string;
}

/**
 * 把 `error_code` 归一到数字：服务端数字与字符串两种形态都出现过，必须都认。
 * 无值视为成功码 0；非数字字符串按未知非零错误处理（保守判失败，不猜成成功）。
 */
function normalizeErrorCode(raw: number | string | undefined): number {
  if (raw === undefined) {
    return ERROR_OK;
  }
  if (typeof raw === 'number') {
    return raw;
  }
  const parsed: number = Number.parseInt(raw, 10);
  return Number.isNaN(parsed) ? ERROR_UNKNOWN : parsed;
}

function valueOf(params: SignParam[], key: string): string {
  for (let i = 0; i < params.length; i++) {
    if (params[i].key === key) {
      return params[i].value;
    }
  }
  return '<missing>';
}

/** 日志用短摘要：只留前缀与长度（设备指纹不是凭据，但也没必要整条打出来） */
function briefValue(value: string): string {
  if (value.length === 0) {
    return '(empty)';
  }
  return `${value.length > 12 ? value.slice(0, 12) : value}…(len=${value.length})`;
}

/** HTTPS APP `/c/s/login` 的响应信封；除业务错误还要读 `anti.tbs` 与 `user.id` 确认凭据有效。 */
interface TbsEnvelope {
  error_code?: number | string;
  error_msg?: string;
  anti?: LoginAnti;
  user?: LoginUser;
}
interface LoginAnti { tbs?: string; }
interface LoginUser { id?: number | string; }

/** `/c/c/forum/sign` 成功响应里取签到奖励用的最小信封 */
interface SignForumUserInfo {
  sign_bonus_point?: string | number;
}

interface SignForumEnvelope {
  user_info?: SignForumUserInfo;
}

/** passport.baidu.com/v3/api/user/info 响应 */
interface PassportInfoData {
  uid?: number;
  uname?: string;
  displayName?: string;
  portrait?: string;
}

interface PassportInfo {
  errorCode?: number;
  errorMsg?: string;
  data?: PassportInfoData;
}

export class ForumSquareResponse extends ApiResult {
  data: ForumSquareData = new ForumSquareData();
}

export class TiebaApi {
  /** 「我赞过的」一页（PC 网页端点 userAgree_pc，只读）。tab：0 全部 / 1 主贴 / 2 回贴。 */
  async fetchMyLikedThreads(session: TiebaSession, tab: number, pn: number): Promise<MyLikedResult> {
    return new MyLikedApi().fetchMyLikedThreads(session, tab, pn);
  }

  /** 读取建吧验证码资料；不请求图片、不发送创建，类型未知时不推断可完成。 */
  async fetchCreateForumChallenge(device: TiebaDevice, session: TiebaSession): Promise<CreateForumChallengeResponse> {
    const response: CreateForumChallengeResponse = new CreateForumChallengeResponse();
    if (!session.hasBduss()) { response.failLocal('登录后才能读取创建吧验证码'); return response; }
    const check: string = TiebaApi.checkDevice(device);
    if (TiebaApi.failOnCheck(check, response)) { return response; }
    const userAgent: string = `bdtb for Android ${device.clientVersion}`;
    const signed: SignParam[] = await CryptoUtil.appendSign(CreateForumParams.challenge(device, session), SignSalt.APP);
    // 当前NetWorkCoreByBdHttp.postNetData使用xa.c大写签名。
    for (const p of signed) { if (p.key === 'sign') { p.value = p.value.toUpperCase(); } }
    const client: HttpClient = TiebaApi.requestClient(userAgent);
    const transport: HttpResult = await client.postForm(`https://${TiebaHost.APP}${CreateForumParams.CHALLENGE_PATH}`,
      TiebaCommonParams.encodeForm(signed));
    if (!transport.ok) { response.transportError = transport.error; return response; }
    if (transport.code !== 200) { response.failLocal('创建吧验证码HTTP结果未确认'); return response; }
    response.data = parseCreateForumChallenge(decodeUtf8(transport.bytes));
    if (response.data.code === -1) { response.failLocal(response.data.message); return response; }
    if (response.data.code !== 0) { response.failBusiness(response.data.code, response.data.message); return response; }
    if (!response.data.available()) { response.failLocal(response.data.message); return response; }
    response.ok = true; return response;
  }

  /** 头像上传；`accepted` 只表示服务端已接收，不等于资料已更新。 */
  async uploadAvatar(device: TiebaDevice, session: TiebaSession, input: AvatarUploadInput,
    traceId: number = 0): Promise<AvatarUploadResponse> {
    const response: AvatarUploadResponse = new AvatarUploadResponse();
    if (!session.hasBduss()) { response.failLocal('登录后才能修改头像'); return response; }
    const check: string = TiebaApi.checkDevice(device);
    const invalid: string = avatarUploadInputError(input);
    if (check.length > 0 || invalid.length > 0) { response.failLocal(check.length > 0 ? check : invalid); return response; }
    const userAgent: string = `bdtb for Android ${device.clientVersion}`;
    const bytes: Uint8Array = input.bytes.slice();
    const params: SignParam[] = AvatarUploadParams.build(device, session);
    const signed: SignParam[] = await CryptoUtil.appendSign(params, SignSalt.APP);
    for (const p of signed) { if (p.key === 'sign') { p.value = p.value.toUpperCase(); } }
    const body: Uint8Array = AvatarUploadParams.multipart(signed, bytes);
    if (body.length === 0) { response.failLocal('头像内容与请求边界冲突'); return response; }
    const client: HttpClient = TiebaApi.requestClient(userAgent);
    // 只记传输耗时与请求体大小：正文含头像字节，绝不进日志。
    const startedMs: number = avatarUptimeMs();
    const transport: HttpResult = await client.postBinary(`https://${TiebaHost.APP}${AvatarUploadParams.PATH}`, body,
      { 'Content-Type': `multipart/form-data; boundary=${AvatarUploadParams.BOUNDARY}` });
    avatarTracePhase('upload-transport', traceId, startedMs,
      `ok=${transport.ok} code=${transport.code} body=${body.length} image=${bytes.length}`);
    if (!transport.ok) { response.transportError = transport.error; return response; }
    if (transport.code !== 200) { response.failLocal('头像上传HTTP结果未确认'); return response; }
    const rawBody: string = decodeUtf8(transport.bytes);
    response.data = parseAvatarUpload(rawBody);
    // 只记形态与业务码，不记响应正文、头像 hash、URL 或图片字节；目的是把"服务器明确拒绝"与"没认出成功字段"分开。
    const message: string = response.data.message.length > 80
      ? response.data.message.substring(0, 80) : response.data.message;
    avatarTracePhase('upload-parse', traceId, startedMs,
      `code=${response.data.code} pending=${response.data.pendingReview()} len=${transport.bytes.length}`
        + ` msg=${message} ${avatarUploadEnvelopeShape(rawBody)}`);
    if (response.data.code === -1) { response.failLocal(response.data.message); return response; }
    // `code=0` 与 `code=300003`（审核中）都算服务端已接收；审核中不等于资料已更新，界面必须如实标注。
    if (!response.data.received()) { response.failBusiness(response.data.code, response.data.message); return response; }
    response.ok = true; return response;
  }

  /** 单张图片分片上传；不重试未知写结果，不把中间片当完整图片。 */
  async uploadImageChunk(device: TiebaDevice, session: TiebaSession, chunk: ImageUploadChunk): Promise<ImageUploadChunkResponse> {
    const response: ImageUploadChunkResponse = new ImageUploadChunkResponse();
    if (!session.hasBduss()) { response.failLocal('登录后才能上传图片'); return response; }
    const check: string = TiebaApi.checkDevice(device);
    const invalid: string = imageUploadChunkError(chunk);
    if (check.length > 0 || invalid.length > 0) { response.failLocal(check.length > 0 ? check : invalid); return response; }
    const userAgent: string = `bdtb for Android ${device.clientVersion}`;
    const finalChunk: boolean = chunk.finish();
    const params: SignParam[] = ImageUploadParams.build(device, session, chunk);
    // 在异步签名前拷贝本片；调用方后续改变缓冲区不能修改已经准备的请求。
    const bytes: Uint8Array = chunk.bytes.slice();
    const signed: SignParam[] = await CryptoUtil.appendSign(params, SignSalt.APP);
    // NetWork→xa.c 使用大写十六进制签名；只有上传通道需要这个形态。
    for (const param of signed) { if (param.key === 'sign') { param.value = param.value.toUpperCase(); } }
    const body: Uint8Array = ImageUploadParams.multipart(signed, bytes);
    if (body.length === 0) { response.failLocal('图片分片与请求边界冲突'); return response; }
    const client: HttpClient = TiebaApi.requestClient(userAgent);
    const transport: HttpResult = await client.postBinary(`https://${TiebaHost.APP}${ImageUploadParams.PATH}`, body,
      { 'Content-Type': `multipart/form-data; boundary=${ImageUploadParams.BOUNDARY}` });
    if (!transport.ok) { response.transportError = transport.error; return response; }
    response.data = parseImageUpload(decodeUtf8(transport.bytes));
    if (response.data.code === -1) { response.failLocal(response.data.message.length > 0 ? response.data.message : '图片上传响应未确认'); return response; }
    if (response.data.code !== 0) { response.failBusiness(response.data.code, response.data.message); return response; }
    if (finalChunk && !response.data.complete()) { response.failLocal(response.data.message); return response; }
    response.ok = true;
    return response;
  }

  async fetchImageWatermark(device: TiebaDevice, session: TiebaSession): Promise<ImageWatermarkResponse> {
    const response: ImageWatermarkResponse = new ImageWatermarkResponse();
    if (!session.hasBduss()) { response.failLocal('登录后才能读取图片水印设置'); return response; }
    const check: string = TiebaApi.checkDevice(device);
    if (TiebaApi.failOnCheck(check, response)) { return response; }
    const client: HttpClient = TiebaApi.requestClient(`bdtb for Android ${device.clientVersion}`);
    const text: string | undefined = await this.postJsonText(client, ImageWatermarkParams.READ_PATH,
      ImageWatermarkParams.build(device, session), response);
    if (text === undefined) { return response; }
    response.data = parseImageWatermark(text);
    if (response.data.type < 0) { response.failLocal('图片水印设置响应未确认'); return response; }
    response.ok = true;
    return response;
  }

  async fetchMessageSettings(device: TiebaDevice, session: TiebaSession): Promise<MessageSettingsResponse> {
    const response: MessageSettingsResponse = new MessageSettingsResponse();
    if (!session.hasBduss()) { response.failLocal('登录后才能读取消息设置'); return response; }
    const check: string = TiebaApi.checkDevice(device);
    if (TiebaApi.failOnCheck(check, response)) { return response; }
    const client: HttpClient = TiebaApi.requestClient(`bdtb for Android ${device.clientVersion}`);
    const text: string | undefined = await this.postJsonText(client, MessageSettingsParams.READ_PATH,
      MessageSettingsParams.build(device, session), response);
    if (text === undefined) { return response; }
    response.data = parseMessageSettings(text);
    if (response.data.maskType < 0 && response.data.pushType < 0) {
      response.failLocal('消息设置响应缺少已确认的字段'); return response;
    }
    response.ok = true;
    return response;
  }

  async setMessageSetting(device: TiebaDevice, session: TiebaSession,
    field: MessageSettingField, value: number): Promise<ApiResult> {
    const response: ApiResult = new ApiResult();
    if (!session.hasBduss() || !validMessageSetting(field, value)) {
      response.failLocal('未登录或消息设置值无效'); return response;
    }
    const check: string = TiebaApi.checkDevice(device);
    if (TiebaApi.failOnCheck(check, response)) { return response; }
    const client: HttpClient = TiebaApi.requestClient(`bdtb for Android ${device.clientVersion}`);
    const text: string | undefined = await this.postJsonText(client, MessageSettingsParams.WRITE_PATH,
      MessageSettingsParams.build(device, session, field, value), response);
    if (text === undefined) { return response; }
    try {
      const envelope: ApiEnvelope = JSON.parse(text) as ApiEnvelope;
      response.ok = envelope.error_code === 0 || envelope.error_code === '0';
    } catch (err) { /* 成功必须有明确的 error_code。 */ }
    if (!response.ok) { response.failLocal('消息设置提交结果未确认，请重新读取'); }
    return response;
  }
  /**
   * 吧务团队全量名单（cmd 301007）。`fetchForumMembers` 给的吧务组只有预览，
   * 两者都成功时由 `composeMemberGroups()` 用角色组替换预览组。
   */
  async fetchBawuTeam(device: TiebaDevice, session: TiebaSession,
    forumId: number): Promise<BawuTeamResponse> {
    const response: BawuTeamResponse = new BawuTeamResponse();
    if (!Number.isSafeInteger(forumId) || forumId <= 0) {
      response.failLocal('吧身份无效'); return response;
    }
    const check: string = TiebaApi.checkDevice(device);
    if (TiebaApi.failOnCheck(check, response)) { return response; }
    const client: HttpClient = TiebaApi.requestClient(`bdtb for Android ${device.clientVersion}`);
    const transport: HttpResult = await client.postBinary(BawuTeamParams.url(),
      BawuTeamParams.build(device, session, forumId), SelfProfileParams.headers(session));
    if (!transport.ok) { response.transportError = transport.error; return response; }
    const parsed: BawuTeamResult = parseBawuTeam(transport.bytes);
    if (parsed.code !== 0) {
      response.failBusiness(parsed.code, parsed.message || '吧务团队请求失败'); return response;
    }
    response.total = parsed.total;
    response.roles = parsed.roles;
    response.ok = true;
    return response;
  }

  /** 公开语音二进制读取：无凭据、不签名，编码由平台实际解析后裁决。 */
  async fetchVoiceAudio(device: TiebaDevice, id: string): Promise<VoiceAudioResponse> {
    const response: VoiceAudioResponse = new VoiceAudioResponse();
    const source: string = VoiceAudioParams.url(id);
    if (source.length === 0) { response.failLocal('语音来源无效'); return response; }
    const client: HttpClient = TiebaApi.requestClient(`bdtb for Android ${device.clientVersion}`);
    const transport: HttpResult = await client.get(source);
    if (!transport.ok) { response.transportError = '语音下载失败，请重试'; return response; }
    const failure: string = voicePayloadError(transport.bytes);
    if (failure.length > 0) { response.failBusiness(-1, failure); return response; }
    response.bytes = transport.bytes; response.ok = true; return response;
  }

  async fetchOfficialMessages(device: TiebaDevice, session: TiebaSession): Promise<OfficialMessagesResponse> {
    const response: OfficialMessagesResponse = new OfficialMessagesResponse();
    if (!session.hasBduss()) { response.failLocal('登录后才能读取官方消息设置'); return response; }
    const check: string = TiebaApi.checkDevice(device);
    if (TiebaApi.failOnCheck(check, response)) { return response; }
    const client: HttpClient = TiebaApi.requestClient(`bdtb for Android ${device.clientVersion}`);
    const transport: HttpResult = await client.postBinary(OfficialMessagesParams.url(),
      OfficialMessagesParams.build(device, session), SelfProfileParams.headers(session));
    if (!transport.ok) { response.transportError = transport.error; return response; }
    const data: OfficialMessageSettings = parseOfficialMessages(transport.bytes);
    if (data.code !== 0) { response.failBusiness(data.code, data.message || '官方消息设置读取失败'); return response; }
    response.data = data; response.ok = true; return response;
  }

  async fetchVideoFeed(device: TiebaDevice, session: TiebaSession, environment: VideoFeedEnvironment,
    loadType: number): Promise<VideoFeedResponse> {
    const response: VideoFeedResponse = new VideoFeedResponse();
    const check: string = TiebaApi.checkDevice(device);
    if (TiebaApi.failOnCheck(check, response)) { return response; }
    if (!VideoFeedParams.valid(environment, loadType)) { response.failLocal('视频请求参数未确认'); return response; }
    const client: HttpClient = TiebaApi.requestClient(`bdtb for Android ${device.clientVersion}`);
    const source: string | undefined = await this.postJsonText(client, VideoFeedParams.PATH,
      VideoFeedParams.build(device, session, environment, loadType), response);
    if (source === undefined) { return response; }
    const data: VideoFeedResult = parseVideoFeed(source);
    if (data.code !== 0) { response.failBusiness(data.code, data.message); return response; }
    response.data = data; response.ok = true; return response;
  }

  /** @ 候选人读取；普通选人契约，发送文本与界面仍待证实。 */
  async fetchAtCandidates(device: TiebaDevice, session: TiebaSession, kind: AtCandidateKind,
    word: string = ''): Promise<AtCandidatesResponse> {
    const response: AtCandidatesResponse = new AtCandidatesResponse();
    if (!session.hasBduss() || !validAtKind(kind)) { response.failLocal('未登录或选人类型无效'); return response; }
    const check: string = TiebaApi.checkDevice(device);
    if (TiebaApi.failOnCheck(check, response)) { return response; }
    const client: HttpClient = TiebaApi.requestClient(`bdtb for Android ${device.clientVersion}`);
    const text: string | undefined = await this.postJsonText(client, AtCandidatesParams.path(kind),
      AtCandidatesParams.build(device, session, kind, word), response);
    if (text === undefined) { return response; }
    const data: AtCandidates = parseAtCandidates(text);
    if (data.code !== 0) { response.failBusiness(data.code, data.message || '选人读取失败'); return response; }
    response.data = data; response.ok = true; return response;
  }

  /** 账号隐私标记读取；当前只有 APK 静态契约，服务端待验收。 */
  async fetchPrivacyMarks(device: TiebaDevice, session: TiebaSession, uid: number): Promise<PrivacyMarksResponse> {
    const response: PrivacyMarksResponse = new PrivacyMarksResponse();
    if (!session.hasBduss()) { response.failLocal('登录后才能读取隐私标记'); return response; }
    const check: string = TiebaApi.checkDevice(device);
    if (TiebaApi.failOnCheck(check, response)) { return response; }
    if (!Number.isSafeInteger(uid) || uid <= 0) { response.failLocal('隐私标记账号参数无效'); return response; }
    const client: HttpClient = TiebaApi.requestClient(`bdtb for Android ${device.clientVersion}`);
    const transport = await client.postBinary(PrivacyMarksParams.url(), PrivacyMarksParams.build(device, session, uid),
      SelfProfileParams.headers(session));
    if (!transport.ok) { response.transportError = transport.error; return response; }
    const data: PrivacyMarks = parsePrivacyMarks(transport.bytes);
    if (data.code !== 0) { response.failBusiness(data.code, data.message || '隐私标记读取失败'); return response; }
    response.data = data; response.ok = true;
    return response;
  }

  async setPrivacyMark(device: TiebaDevice, session: TiebaSession, field: PrivacyMarkField, value: number): Promise<ApiResult> {
    const response: ApiResult = new ApiResult();
    if (!session.hasBduss() || session.tbs.length === 0 || !validPrivacyMark(field, value)) {
      response.failLocal('登录凭据或隐私标记值无效'); return response;
    }
    const check: string = TiebaApi.checkDevice(device);
    if (TiebaApi.failOnCheck(check, response)) { return response; }
    const client: HttpClient = TiebaApi.requestClient(`bdtb for Android ${device.clientVersion}`);
    const text: string | undefined = await this.postJsonText(client, PrivacyMarksParams.WRITE_PATH,
      PrivacyMarksParams.buildChange(device, session, field, value), response);
    if (text === undefined) { return response; }
    response.ok = privacyWriteConfirmed(text);
    if (!response.ok) { response.failLocal('隐私标记提交结果未确认，请重新读取'); }
    return response;
  }

  /** 读取账号全局隐私设置（复用 GetPrivateInfo 303016）。 */
  async fetchAccountPrivacy(device: TiebaDevice, session: TiebaSession, uid: number): Promise<AccountPrivacyResponse> {
    const response: AccountPrivacyResponse = new AccountPrivacyResponse();
    if (!session.hasBduss()) { response.failLocal('登录后才能读取隐私设置'); return response; }
    const check: string = TiebaApi.checkDevice(device);
    if (TiebaApi.failOnCheck(check, response)) { return response; }
    if (!Number.isSafeInteger(uid) || uid <= 0) { response.failLocal('隐私设置账号参数无效'); return response; }
    const client: HttpClient = TiebaApi.requestClient(`bdtb for Android ${device.clientVersion}`);
    const transport = await client.postBinary(PrivacyMarksParams.url(), PrivacyMarksParams.build(device, session, uid),
      SelfProfileParams.headers(session));
    if (!transport.ok) { response.transportError = transport.error; return response; }
    const data: AccountPrivacy = parseAccountPrivacy(transport.bytes);
    if (data.code !== 0) { response.failBusiness(data.code, data.message || '隐私设置读取失败'); return response; }
    response.data = data;
    response.ok = true;
    return response;
  }

  /** 修改单项账号全局隐私设置（/c/c/friend/setprivate，不带 tid）。 */
  async setAccountPrivacy(device: TiebaDevice, session: TiebaSession,
    field: AccountPrivacyField, value: number): Promise<ApiResult> {
    const response: ApiResult = new ApiResult();
    if (!session.hasBduss() || !validAccountPrivacy(field, value)) {
      response.failLocal('登录凭据或隐私设置值无效'); return response;
    }
    const check: string = TiebaApi.checkDevice(device);
    if (TiebaApi.failOnCheck(check, response)) { return response; }
    const client: HttpClient = TiebaApi.requestClient(`bdtb for Android ${device.clientVersion}`);
    const text: string | undefined = await this.postJsonText(client, AccountPrivacyParams.WRITE_PATH,
      AccountPrivacyParams.buildWrite(device, session, field, value), response);
    if (text === undefined) { return response; }
    response.ok = privacyWriteConfirmed(text);
    if (!response.ok) { response.failLocal('隐私设置提交结果未确认，请重新读取'); }
    return response;
  }

  /** 账号屏蔽吧读取；APK 静态契约已核对，服务端待验收。 */
  async fetchForbiddenForums(device: TiebaDevice, session: TiebaSession, uid: number,
    page: number): Promise<ForbiddenForumsResponse> {
    const response: ForbiddenForumsResponse = new ForbiddenForumsResponse();
    if (!session.hasBduss()) { response.failLocal('登录后才能读取屏蔽吧'); return response; }
    const check: string = TiebaApi.checkDevice(device);
    if (TiebaApi.failOnCheck(check, response)) { return response; }
    if (!Number.isSafeInteger(uid) || uid <= 0 || !Number.isInteger(page) || page < 1 || page > 2147483647) {
      response.failLocal('屏蔽吧请求参数无效'); return response;
    }
    const client: HttpClient = TiebaApi.requestClient(`bdtb for Android ${device.clientVersion}`);
    const transport = await client.postBinary(ForbiddenForumsParams.url(),
      ForbiddenForumsParams.build(device, session, uid, page), SelfProfileParams.headers(session));
    if (!transport.ok) { response.transportError = transport.error; return response; }
    const data: ForbiddenForums = parseForbiddenForums(transport.bytes);
    if (data.code !== 0) { response.failBusiness(data.code, data.message || '屏蔽吧读取失败'); return response; }
    response.data = data; response.ok = true;
    return response;
  }

  async blockForum(device: TiebaDevice, session: TiebaSession, uid: number, tid: number,
    forumId: number, forumName: string): Promise<ForumBlockResponse> {
    const response: ForumBlockResponse = new ForumBlockResponse();
    if (!session.hasBduss()) { response.failLocal('登录后才能屏蔽贴吧'); return response; }
    if (!Number.isSafeInteger(uid) || uid <= 0) { response.failLocal('账号身份无效，无法屏蔽'); return response; }
    if (!Number.isSafeInteger(tid) || tid <= 0) { response.failLocal('帖子身份无效，无法屏蔽'); return response; }
    if (!Number.isSafeInteger(forumId) || forumId <= 0) {
      response.failLocal('未取得吧 id，无法屏蔽该吧'); return response;
    }
    const check: string = TiebaApi.checkDevice(device);
    if (TiebaApi.failOnCheck(check, response)) { return response; }
    const client: HttpClient = TiebaApi.requestClient(`bdtb for Android ${device.clientVersion}`);
    const body: string = SubmitDislikeParams.buildBody(tid, forumId,
      SubmitDislikeParams.DISLIKE_ID_BLOCK_FORUM, SubmitDislikeParams.FROM_FRS);
    const params: SignParam[] = SubmitDislikeParams.build(device, session, body,
      SubmitDislikeParams.FROM_FRS);
    const text: string | undefined = await this.postJsonText(client, SubmitDislikeParams.PATH, params, response);
    if (text === undefined) { return response; }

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

  /** 解除屏蔽吧（官方 `submitCancelDislike`，只发 `forum_id`）；需要有效 tbs，调用方拿不到就显式刷新一次。 */
  async unblockForum(device: TiebaDevice, session: TiebaSession, forumId: string): Promise<ApiResult> {
    const result: ApiResult = new ApiResult();
    if (!session.hasBduss() || session.tbs.length === 0) {
      result.failLocal('需要登录并取得有效验证信息'); return result;
    }
    const check: string = TiebaApi.checkDevice(device);
    if (check.length > 0) { result.failLocal(check); return result; }
    let params: SignParam[];
    try {
      params = CancelForbiddenForumParams.build(device, session, forumId);
    } catch (err) {
      result.failLocal('解除屏蔽吧的参数无效'); return result;
    }
    const client: HttpClient = TiebaApi.requestClient(`bdtb for Android ${device.clientVersion}`);
    const text: string | undefined = await this.postJsonText(client, CancelForbiddenForumParams.PATH, params, result);
    if (text === undefined) { return result; }
    result.ok = true;
    return result;
  }

  /** 小尾巴读取；静态契约已核对，服务端待验收。 */
  async fetchTails(device: TiebaDevice, session: TiebaSession): Promise<TailsResponse> {
    const response: TailsResponse = new TailsResponse();
    if (!session.hasBduss()) { response.failLocal('登录后才能读取小尾巴'); return response; }
    const check: string = TiebaApi.checkDevice(device);
    if (TiebaApi.failOnCheck(check, response)) { return response; }
    const client: HttpClient = TiebaApi.requestClient(`bdtb for Android ${device.clientVersion}`);
    const transport = await client.postBinary(TailsParams.url(), TailsParams.build(device, session),
      SelfProfileParams.headers(session));
    if (!transport.ok) { response.transportError = transport.error; return response; }
    const data: TailList = parseTails(transport.bytes);
    if (data.code !== 0) { response.failBusiness(data.code, data.message || '小尾巴读取失败'); return response; }
    response.data = data;
    response.ok = true;
    return response;
  }

  async addTail(device: TiebaDevice, session: TiebaSession, content: string, fontColor: string,
    fontKeyName: string): Promise<TailWriteResponse> {
    const change: TailChange = new TailChange();
    change.content = content; change.fontColor = fontColor; change.fontKeyName = fontKeyName;
    return this.submitTailChange(device, session, change);
  }

  async updateTail(device: TiebaDevice, session: TiebaSession, id: number, content: string,
    fontColor: string, fontKeyName: string): Promise<TailWriteResponse> {
    const change: TailChange = new TailChange();
    change.action = 'update'; change.id = id; change.content = content;
    change.fontColor = fontColor; change.fontKeyName = fontKeyName;
    return this.submitTailChange(device, session, change);
  }

  async setTail(device: TiebaDevice, session: TiebaSession, id: number, type: number): Promise<TailWriteResponse> {
    const change: TailChange = new TailChange();
    change.action = 'set'; change.id = id; change.type = type;
    return this.submitTailChange(device, session, change);
  }

  async deleteTail(device: TiebaDevice, session: TiebaSession, id: number): Promise<TailWriteResponse> {
    const change: TailChange = new TailChange();
    change.action = 'delete'; change.id = id;
    return this.submitTailChange(device, session, change);
  }

  /** 写 UI 待取证；返回成功仅表示受理，VM 必须回读核对。 */
  private async submitTailChange(device: TiebaDevice, session: TiebaSession,
    change: TailChange): Promise<TailWriteResponse> {
    const response: TailWriteResponse = new TailWriteResponse();
    const error: string = tailChangeError(change) || TiebaApi.checkDevice(device);
    if (error.length > 0) { response.failLocal(error); return response; }
    if (!session.hasBduss() || session.tbs.length === 0) {
      response.failLocal('登录状态未准备好，无法修改小尾巴'); return response;
    }
    const client: HttpClient = TiebaApi.requestClient(`bdtb for Android ${device.clientVersion}`);
    const transport = await client.postBinary(TailsParams.changeUrl(change.action),
      TailsParams.buildChange(device, session, change), SelfProfileParams.headers(session));
    if (!transport.ok) { response.transportError = transport.error; return response; }
    const result = parseTailWrite(transport.bytes);
    if (result.code !== 0) { response.failBusiness(result.code, result.message || '小尾巴提交未确认'); return response; }
    response.id = result.id;
    response.ok = true;
    return response;
  }

  async fetchNotifyUnread(device: TiebaDevice, session: TiebaSession): Promise<NotifyUnreadResponse> {
    const response: NotifyUnreadResponse = new NotifyUnreadResponse();
    const check: string = TiebaApi.checkDevice(device);
    if (check.length > 0 || !session.hasBduss()) {
      response.failLocal(check || '登录后才能读取新消息提醒'); return response;
    }
    const client: HttpClient = TiebaApi.requestClient(`bdtb for Android ${device.clientVersion}`);
    const text: string | undefined = await this.postJsonText(client, NotifyUnreadParams.PATH,
      NotifyUnreadParams.build(device, session), response);
    if (text === undefined) { return response; }
    const parsed: NotifyUnreadResult = parseNotifyUnread(text);
    if (parsed.code !== 0) { response.failLocal(parsed.message); return response; }
    response.data = parsed.counts; response.ok = true; return response;
  }

  async fetchNotifyFeed(device: TiebaDevice, session: TiebaSession, kind: NotifyKind,
    page: number, agreeCursor: number, uid: number = 0): Promise<NotifyResponse> {
    const response: NotifyResponse = new NotifyResponse();
    const check: string = TiebaApi.checkDevice(device);
    if (TiebaApi.failOnCheck(check, response)) { return response; }
    const client: HttpClient = TiebaApi.requestClient(`bdtb for Android ${device.clientVersion}`);
    if (kind === 'at') {
      const params: SignParam[] = AtMentionsParams.build(device, session, uid, page);
      if (!session.hasBduss() || params.length === 0) { response.failLocal('登录或通知页码无效'); return response; }
      const text: string | undefined = await this.postJsonText(client, AtMentionsParams.PATH, params, response);
      if (text === undefined) { return response; }
      const parsed: NotifyResult = parseAtMentions(text);
      if (parsed.code !== 0) { response.failBusiness(parsed.code, parsed.message); return response; }
      response.items = parsed.items; response.hasMore = parsed.hasMore; response.page = parsed.page;
      response.ok = true; return response;
    }
    const body: Uint8Array = kind === 'reply'
      ? ReplyMeParams.build(device, session, page)
      : AgreeMeParams.build(device, session, agreeCursor, 20);
    const url: string = kind === 'reply' ? ReplyMeParams.url() : AgreeMeParams.url();
    const transport: HttpResult = await client.postBinary(url, body, SelfProfileParams.headers(session));
    if (!transport.ok) { response.transportError = transport.error; return response; }
    const parsed: NotifyResult = kind === 'reply'
      ? parseNotifyReply(transport.bytes) : parseNotifyAgree(transport.bytes);
    if (parsed.code !== 0) {
      response.failBusiness(parsed.code, parsed.message || '通知请求失败'); return response;
    }
    response.items = parsed.items;
    response.hasMore = parsed.hasMore;
    response.nextAgreeId = parsed.nextAgreeId;
    response.agreeHasMore = parsed.agreeHasMore;
    response.ok = true;
    return response;
  }

  async fetchForumMembers(device: TiebaDevice, session: TiebaSession,
    forumId: number): Promise<ForumMemberResponse> {
    const response: ForumMemberResponse = new ForumMemberResponse();
    if (!Number.isSafeInteger(forumId) || forumId <= 0) {
      response.failLocal('吧身份无效'); return response;
    }
    const check: string = TiebaApi.checkDevice(device);
    if (TiebaApi.failOnCheck(check, response)) { return response; }
    const client: HttpClient = TiebaApi.requestClient(`bdtb for Android ${device.clientVersion}`);
    const transport: HttpResult = await client.postBinary(ForumMemberParams.url(),
      ForumMemberParams.build(device, session, forumId), SelfProfileParams.headers(session));
    if (!transport.ok) { response.transportError = transport.error; return response; }
    const parsed: ForumMemberResult = parseForumMembers(transport.bytes);
    if (parsed.code !== 0) {
      response.failBusiness(parsed.code, parsed.message || '吧成员请求失败'); return response;
    }
    response.groups = parsed.groups;
    response.ok = true;
    return response;
  }

  /** 官方 protobuf 拉黑接口；不把传输成功或缺错误码当作业务成功。 */  async authorBlock(device: TiebaDevice, session: TiebaSession, uid: number,
    blocked?: boolean): Promise<AuthorBlockResponse> {
    const response: AuthorBlockResponse = new AuthorBlockResponse();
    if (!session.hasBduss() || (blocked !== undefined && session.tbs.length === 0)) {
      response.failLocal('需要登录并取得有效验证信息'); return response;
    }
    if (!Number.isSafeInteger(uid) || uid <= 0) { response.failLocal('作者身份无效'); return response; }
    const check: string = TiebaApi.checkDevice(device);
    if (TiebaApi.failOnCheck(check, response)) { return response; }
    const client: HttpClient = TiebaApi.requestClient(`bdtb for Android ${device.clientVersion}`);
    const transport: HttpResult = await client.postBinary(AuthorBlockParams.url(blocked !== undefined),
      AuthorBlockParams.build(device, session, uid, blocked), SelfProfileParams.headers(session));
    if (!transport.ok) { response.transportError = transport.error; return response; }
    response.result = parseAuthorBlock(transport.bytes, blocked === undefined);
    if (response.result.code !== 0) {
      response.failBusiness(response.result.code, response.result.message || '拉黑状态请求失败'); return response;
    }
    response.ok = true;
    return response;
  }

  /** 按关注/互动/私信三项分别设置单用户拉黑范围（309697）。 */
  async setAuthorBlockScope(device: TiebaDevice, session: TiebaSession, uid: number,
    scope: AuthorBlockScope): Promise<AuthorBlockResponse> {
    const response: AuthorBlockResponse = new AuthorBlockResponse();
    if (!session.hasBduss() || session.tbs.length === 0) {
      response.failLocal('需要登录并取得有效验证信息'); return response;
    }
    if (!Number.isSafeInteger(uid) || uid <= 0) {
      response.failLocal('用户身份无效'); return response;
    }
    const check: string = TiebaApi.checkDevice(device);
    if (TiebaApi.failOnCheck(check, response)) { return response; }
    const client: HttpClient = TiebaApi.requestClient(`bdtb for Android ${device.clientVersion}`);
    const transport: HttpResult = await client.postBinary(AuthorBlockParams.url(true),
      AuthorBlockParams.buildScope(device, session, uid, scope), SelfProfileParams.headers(session));
    if (!transport.ok) { response.transportError = transport.error; return response; }
    response.result = parseAuthorBlock(transport.bytes, false);
    if (response.result.code !== 0) {
      response.failBusiness(response.result.code, response.result.message || '拉黑范围设置失败'); return response;
    }
    response.ok = true;
    return response;
  }

  /** 客户端关注写接口；严格业务成功后更新关系，调用方可后台读回核对。 */
  async setFollow(device: TiebaDevice, session: TiebaSession, kind: FollowKind,
    id: number, portrait: string, following: boolean): Promise<ApiResult> {
    const result: ApiResult = new ApiResult();
    if (!session.hasBduss() || session.tbs.length === 0) {
      result.failLocal('需要登录并取得有效验证信息'); return result;
    }
    if ((kind === 'forum' && (!Number.isSafeInteger(id) || id <= 0))
      || (kind === 'user' && !/^[A-Za-z0-9_.-]+$/.test(portrait))) {
      result.failLocal('关注对象身份无效'); return result;
    }
    const check: string = TiebaApi.checkDevice(device);
    if (check.length > 0) { result.failLocal(check); return result; }
    const client: HttpClient = TiebaApi.requestClient(`bdtb for Android ${device.clientVersion}`);
    const text: string | undefined = await this.postJsonText(client, FollowParams.path(kind, following),
      FollowParams.build(device, session, kind, id, portrait), result);
    if (text === undefined) { return result; }
    const parsed = parseFollowWrite(text);
    if (parsed.code !== 0) { result.failBusiness(parsed.code, parsed.message || '关注操作失败'); return result; }
    result.ok = true;
    return result;
  }

  /** 用户确认后的单个粉丝移除，只有明确业务成功才报告完成。 */
  async removeFan(device: TiebaDevice, session: TiebaSession, uid: number): Promise<ApiResult> {
    const response: ApiResult = new ApiResult();
    const check: string = TiebaApi.checkDevice(device);
    const params: SignParam[] = RemoveFanParams.build(device, session, uid);
    if (check.length > 0 || params.length === 0) { response.failLocal(check || '移除粉丝参数或登录状态无效'); return response; }
    const client: HttpClient = TiebaApi.requestClient(`bdtb for Android ${device.clientVersion}`);
    const text: string | undefined = await this.postJsonText(client, RemoveFanParams.PATH, params, response);
    if (text === undefined) { return response; }
    const parsed = parseFollowWrite(text);
    if (parsed.code === -1) { response.failLocal('移除粉丝响应未确认'); return response; }
    if (parsed.code !== 0) { response.failBusiness(parsed.code, parsed.message || '移除粉丝失败'); return response; }
    response.ok = true; return response;
  }

  /** 公开页面只读接口，复用签名、业务错误判断与当前会话；不要求用户登录。 */
  async fetchDirectory(device: TiebaDevice, session: TiebaSession, kind: DirectoryKind,
    id: number, page: number = 1): Promise<DirectoryResponse> {
    const client: HttpClient = TiebaApi.requestClient(`bdtb for Android ${device.clientVersion}`);
    const response: DirectoryResponse = new DirectoryResponse();
    if (!Number.isSafeInteger(id) || id <= 0 || !Number.isInteger(page) || page < 1) {
      response.failLocal('页面参数无效');
      return response;
    }
    const check: string = TiebaApi.checkDevice(device);
    if (TiebaApi.failOnCheck(check, response)) { return response; }
    let path: string = '/c/f/forum/getforumdetail';
    if (kind === 'rules') { path = '/c/f/forum/forumRuleDetail'; }
    else if (kind === 'team') { path = '/c/f/forum/getBawuInfo'; }
    else if (kind === 'fans') { path = '/c/u/fans/page'; }
    else if (kind === 'following') { path = '/c/u/follow/followList'; }
    const params: SignParam[] = TiebaCommonParams.build(device, session);
    params.push(new SignParam(kind === 'fans' || kind === 'following' ? 'uid' : 'forum_id', String(id)));
    params.push(new SignParam('pn', String(page)));
    params.push(new SignParam('rn', '20'));
    const text: string | undefined = await this.postJsonText(client, path, params, response);
    if (text === undefined) { return response; }
    const data: DirectoryData | undefined = parseDirectory(text, kind);
    if (data === undefined) { response.failLocal('页面数据格式无效'); return response; }
    response.data = data;
    response.ok = true;
    return response;
  }

  /**
   * 单个吧的头像读取（用于手上这份响应没带吧头像的补取）。
   *
   * 已知 fid 时先走 `getforumdetail`：响应只有吧信息，比整页 `frs/page` 轻得多，
   * 见 `docs/开发记录/2026-11-13-吧头像加载提速.md`。只有"详情成功却没拿到可用头像"或
   * "返回的吧名与请求不一致"才回退 `frs/page` —— fid 过期/错配时宁可多查一次，也不能把别的吧的头像
   * 贴到这张卡上。传输层失败不回退，否则一次超时要等两遍。
   *
   * @param label 只用于日志区分调用点，不参与协议。
   */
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
      hilog.info(0x0000, 'TiebaApi',
        'forum avatar detail %{public}s ok=%{public}s same=%{public}s ms=%{public}d',
        label, String(detail.ok), String(sameForum), Date.now() - startedAt);
      if (!detail.ok) {
        return '';
      }
      if (sameForum && detail.data.forum.avatar.trim().length > 0) {
        const avatar: string = detail.data.forum.avatar;
        // 顺手记 fid 与"这次确认过"的时刻：别的页面查同一个吧就能直接走轻量端点/落盘地址。
        recordFetchedForumAvatar(name, avatar, forumId);
        return avatar;
      }
    }
    const response: ThreadListResponse = await this.fetchThreadList(device, session, name, 1, 1);
    hilog.info(0x0000, 'TiebaApi', 'forum avatar frs %{public}s ok=%{public}s ms=%{public}d',
      label, String(response.ok), Date.now() - startedAt);
    if (!response.ok) {
      return '';
    }
    const avatar: string = response.data.forum.avatar;
    if (avatar.trim().length > 0) {
      // 这次只能按吧名查：把响应里的 fid 与时刻记下来，本会话再查这个吧就走轻量端点。
      recordFetchedForumAvatar(name, avatar, response.data.forum.id);
    }
    return avatar;
  }

  async fetchPublicProfile(device: TiebaDevice, session: TiebaSession, uid: number,
    portrait: string, page: number = 1): Promise<PublicProfileResponse> {
    const client: HttpClient = TiebaApi.requestClient(`bdtb for Android ${device.clientVersion}`);
    const response: PublicProfileResponse = new PublicProfileResponse();
    if ((!Number.isSafeInteger(uid) || uid <= 0) && portrait.length === 0) {
      response.failLocal('未取得用户身份'); return response;
    }
    const check: string = TiebaApi.checkDevice(device);
    if (TiebaApi.failOnCheck(check, response)) { return response; }
    const body: Uint8Array = SelfProfileParams.wrapMultipart(
      SelfProfileParams.buildForUser(uid, portrait, device, page));
    const transport: HttpResult = await client.postBinary(
      SelfProfileParams.url(TiebaHost.APP).replace('http:', 'https:'), body, SelfProfileParams.headers(session));
    if (!transport.ok) { response.transportError = transport.error; return response; }
    const code: number = parseProtoErrorno(transport.bytes);
    if (code !== 0) { response.failBusiness(code, '无法读取用户资料'); return response; }
    const data: UserProfileInfo = parseSelfProfileProto(transport.bytes);
    if (!data.hasAny()) { response.failLocal('用户资料为空或格式无效'); return response; }
    response.ok = true;
    response.data = data;
    return response;
  }
  /** 请求配置只属于当前调用，异步签名或网页回包不能改写其他请求的 UA。 */
  private static requestClient(userAgent: string): HttpClient {
    const client: HttpClient = new HttpClient();
    client.userAgent = userAgent;
    return client;
  }

  /** 网页首页侧栏的热议榜；三个 GET 参数与 PC 签名经 HAR 核对。 */
  async fetchHotTopics(): Promise<HotTopicsResponse> {
    const response: HotTopicsResponse = new HotTopicsResponse();
    const client: HttpClient = TiebaApi.requestClient(BROWSER_UA);
    const params: SignParam[] = [
      new SignParam('subapp_type', 'pc'),
      new SignParam('_client_type', '20')
    ];
    const sign: string = await WebPcSign.sign(params);
    const url: string = `https://tieba.baidu.com/c/f/pc/homeSidebarRight?` +
      `subapp_type=pc&_client_type=20&sign=${encodeURIComponent(sign)}`;
    const transport: HttpResult = await client.getWithCookie(url, '', {
      'Referer': 'https://tieba.baidu.com/',
      'X-Requested-With': 'XMLHttpRequest'
    });
    if (!transport.ok) {
      response.transportError = transport.error;
      return response;
    }
    let envelope: RawHotTopicResponse;
    try {
      envelope = JSON.parse(decodeUtf8(transport.bytes)) as RawHotTopicResponse;
    } catch (err) {
      TiebaApi.failNotJson(response, '热榜');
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

  /** 官方 hybrid-main-bawu/forumSquare：登录态、一级/二级分类与 20 条分页。 */
  async fetchForumSquare(device: TiebaDevice, session: TiebaSession, category: string = '推荐',
    subcategory: string = '全部', page: number = 1): Promise<ForumSquareResponse> {
    const response: ForumSquareResponse = new ForumSquareResponse();
    if (category.trim().length === 0 || subcategory.trim().length === 0 || !Number.isInteger(page) || page < 1) {
      response.failLocal('分类参数无效'); return response;
    }
    device.clientVersion = TiebaVersion.SUB_POST;
    const client: HttpClient = TiebaApi.requestClient(`bdtb for Android ${device.clientVersion}`);
    const params: SignParam[] = TiebaCommonParams.build(device, session);
    params.push(new SignParam('class_name', category), new SignParam('second_class_name', subcategory),
      new SignParam('pn', String(page)), new SignParam('rn', '20'));
    const signed: SignParam[] = await CryptoUtil.appendSign(params, SignSalt.APP);
    // 与官方原生网络代理一致使用GET；此端点不启用请求选项跟踪，不输出URL或响应凭据。
    const transport: HttpResult = await client.get(
      `https://${TiebaHost.APP}/c/f/forum/getForumSquare?${TiebaCommonParams.encodeForm(signed)}`);
    if (!transport.ok) { response.transportError = '广场网络请求失败'; return response; }
    const text: string = decodeUtf8(transport.bytes);
    let envelope: ApiEnvelope;
    try { envelope = JSON.parse(text) as ApiEnvelope; }
    catch (_) { TiebaApi.failNotJson(response, '广场'); return response; }
    const code: number = normalizeErrorCode(envelope.error_code);
    if (code !== ERROR_OK) {
      response.failBusiness(code, envelope.error_msg ?? ''); return response;
    }
    response.data = parseForumSquare(text, category, page);
    if (response.data.error.length > 0) {
      hilog.warn(0x0000, 'ForumSquare', 'invalid schema %{public}s', response.data.schema);
      response.failLocal(response.data.error); return response;
    }
    hilog.info(0x0000, 'ForumSquare', 'read class=%{public}s sub=%{public}s page=%{public}d categories=%{public}d forums=%{public}d login=%{public}s',
      response.data.category, subcategory, page, response.data.categories.length, response.data.forums.length, String(session.hasBduss()));
    response.ok = true; return response;
  }

  private async postJsonText(client: HttpClient, path: string, params: SignParam[], out: ApiResult,
    host: string = TiebaHost.APP,
    extraHeaders?: Record<string, string>): Promise<string | undefined> {
    const signed: SignParam[] = await CryptoUtil.appendSign(params, SignSalt.APP);
    if (path === '/c/c/agree/opAgree') {
      // UI 点赞失效定位：每笔 opAgree 发送前记一行脱敏指纹（seq/时间/字段/body 哈希/sign）
      AgreeTrace.logOpAgree(signed);
    }
    const url: string = `https://${host}${path}`;
    const transport: HttpResult =
      await client.postForm(url, TiebaCommonParams.encodeForm(signed), extraHeaders);

    if (!transport.ok) {
      out.transportError = transport.error;
      return undefined;
    }

    const text: string = decodeUtf8(transport.bytes);

    // 先用最小信封查业务错误：出错时响应体不是预期结构，
    // 直接按具体类型解析会得到一片 undefined，看起来像"空数据"而非"被拒"
    let envelope: ApiEnvelope;
    try {
      envelope = JSON.parse(text) as ApiEnvelope;
    } catch (err) {
      const e: Error = err as Error;
      TiebaApi.failNotJsonDetail(out, e.message);
      return undefined;
    }

    // `error_code` 有数字与字符串两种形态，直接和 0 比较会把成功响应误判为失败（见 normalizeErrorCode）。
    const code: number = normalizeErrorCode(envelope.error_code);

    if (code !== ERROR_OK) {
      out.failBusiness(code, envelope.error_msg === undefined ? '' : envelope.error_msg);
      hilog.info(0x0000, 'TiebaApi',
        'postJsonText business error: path=%{public}s error_code=%{public}s error_msg=%{public}s',
        path, String(code), envelope.error_msg === undefined ? '(none)' : envelope.error_msg);
      return undefined;
    }
    return text;
  }

  /** 与 `postJsonText` 同口径校验信封错误码，但只做一次 `JSON.parse`，供大载荷接口复用已解析对象。 */
  private async postJsonObject<T>(client: HttpClient, path: string, params: SignParam[], out: ApiResult,
    host: string = TiebaHost.APP,
    extraHeaders?: Record<string, string>): Promise<T | undefined> {
    const signed: SignParam[] = await CryptoUtil.appendSign(params, SignSalt.APP);
    if (path === '/c/c/agree/opAgree') {
      AgreeTrace.logOpAgree(signed);
    }
    const url: string = `https://${host}${path}`;
    const transport: HttpResult =
      await client.postForm(url, TiebaCommonParams.encodeForm(signed), extraHeaders);

    if (!transport.ok) {
      out.transportError = transport.error;
      return undefined;
    }

    const text: string = decodeUtf8(transport.bytes);
    let parsed: Object;
    try {
      parsed = JSON.parse(text) as Object;
    } catch (err) {
      const e: Error = err as Error;
      TiebaApi.failNotJsonDetail(out, e.message);
      return undefined;
    }

    const envelope: ApiEnvelope = parsed as ApiEnvelope;
    const code: number = normalizeErrorCode(envelope.error_code);
    if (code !== ERROR_OK) {
      out.failBusiness(code, envelope.error_msg === undefined ? '' : envelope.error_msg);
      hilog.info(0x0000, 'TiebaApi',
        'postJsonObject business error: path=%{public}s error_code=%{public}s error_msg=%{public}s',
        path, String(code), envelope.error_msg === undefined ? '(none)' : envelope.error_msg);
      return undefined;
    }
    return parsed as T;
  }

  /** 本地设备校验失败的统一出口：返回 true 表示已把失败写进结果，调用方直接 return。 */
  private static failOnCheck(check: string, response: ApiResult): boolean {
    if (check.length === 0) { return false; }
    response.failLocal(check);
    return true;
  }

  private static failNotJson(out: ApiResult, what: string): void {
    out.failLocal(`${what}响应不是合法 JSON`);
  }

  private static failNotJsonDetail(out: ApiResult, detail: string): void {
    out.failLocal(`响应不是合法 JSON：${detail}`);
  }
  /** 公共前置校验：设备身份。返回空串表示通过 */
  private static checkDevice(device: TiebaDevice): string {
    if (!device.isUsable()) {
      return '设备身份不完整，无法构造请求';
    }
    return '';
  }

  /** 缓存的账号 uid，用于本项目请求头 `client_user_token`，会话切换后作废 */
  private cachedUid: number = 0;

  resetUidCache(): void {
    this.cachedUid = 0;
  }

  async accountUid(session: TiebaSession): Promise<number> {
    if (this.cachedUid > 0) {
      return this.cachedUid;
    }
    if (!session.hasBduss()) {
      return 0;
    }
    const client: HttpClient = TiebaApi.requestClient(BROWSER_UA);
    try {
      const res: HttpResult = await client.getWithCookie(
        USERINFO_URL, `BDUSS=${session.bduss}; STOKEN=${session.stoken}`);
      if (!res.ok) {
        hilog.warn(0x0000, 'TiebaApi', 'account uid: userinfo not ok (code=%{public}d)', res.code);
        return 0;
      }
      // 复用同一份解析（`model/UserProfile.ets`，Node 侧有同一套用例锁着）。
      // 不再自己 JSON.parse：键名一改就要改两处，是这类"静默解析成空"的经典来源
      const safe: number = parseUserInfo(decodeUtf8(res.bytes)).uid;
      if (safe > 0) {
        this.cachedUid = safe;
      }
      hilog.info(0x0000, 'TiebaApi', 'account uid resolved: %{public}s',
        safe > 0 ? 'yes' : 'no (falls back to 0)');
      return safe;
    } catch (err) {
      const e: Error = err as Error;
      hilog.warn(0x0000, 'TiebaApi', 'account uid fetch failed: %{public}s', e.message);
      return 0;
    }
  }

  /** 当前账号的昵称、头像与 uid 来自 /f/user/json_userinfo；社交资料由 fetchSelfProfile 单独读取。 */
  async fetchUserInfo(session: TiebaSession): Promise<UserProfileInfo> {
    if (session.bduss.length === 0) {
      return new UserProfileInfo();
    }
    const client: HttpClient = TiebaApi.requestClient(BROWSER_UA);
    try {
      const res: HttpResult = await client.getWithCookie(
        USERINFO_URL, `BDUSS=${session.bduss}; STOKEN=${session.stoken}`);
      if (!res.ok) {
        hilog.warn(0x0000, 'TiebaApi', 'json_userinfo not ok: code=%{public}d', res.code);
        return new UserProfileInfo();
      }
      const info: UserProfileInfo = parseUserInfo(decodeUtf8(res.bytes));

      // 兜底：json_userinfo 缺昵称或头像时再试一次 passport
      if (info.nickName.length === 0 || info.portrait.length === 0) {
        await this.tryPassportApi(session, info);
      }
      hilog.info(0x0000, 'TiebaApi',
        'json_userinfo: uid=%{public}s nick=%{public}s portrait=%{public}s',
        info.uid > 0 ? 'yes' : 'no',
        info.nickName.length > 0 ? 'yes' : 'no',
        info.portrait.length > 0 ? 'yes' : 'no');
      return info;
    } catch (err) {
      const e: Error = err as Error;
      hilog.warn(0x0000, 'TiebaApi', 'json_userinfo failed: %{public}s', e.message);
      return new UserProfileInfo();
    }
  }

  /**
   * 读取当前账号的社交资料（关注、粉丝、等级、成长经验、关注贴吧），走 multipart protobuf。
   *
   * 定位策略（2026-12-09 真机实测，见 docs/协议/协议证据-用户资料.md）：`1 = uid` 才带
   * `user_growth.score/target_score/tmoney`；`16 = friend_uid_portrait` 只回 `level_id`。
   * 所以 uid 已知时只发一次；仅当本地还没记住 `User.id`（首次登录）时，先按头像取回 uid，
   * 再用 uid 补拉一次。两种定位都不改账号状态。
   *
   * @param knownUid 已被服务端确认的真实 `User.id`；0 表示未知（**不能**传 `open_uid`）
   */
  async fetchSelfProfile(session: TiebaSession, device: TiebaDevice,
    portrait: string = '', knownUid: number = 0): Promise<UserProfileInfo | undefined> {
    if (session.bduss.length === 0) {
      return undefined;
    }
    const check: string = TiebaApi.checkDevice(device);
    if (check.length > 0) {
      hilog.warn(0x0000, 'TiebaApi', 'self profile skipped: %{public}s', check);
      return undefined;
    }

    if (knownUid > 0) {
      const rich: UserProfileInfo | undefined = await this.postSelfProfile(
        session, device, SelfProfileParams.buildByUid(knownUid, device, session));
      if (rich !== undefined) {
        return rich;
      }
      // uid 失败时回落到头像路线，保证主流程不断（可能是 uid 过期/账号切换后的旧值）
      hilog.warn(0x0000, 'TiebaApi', 'self profile(uid) failed, fallback to portrait');
    }

    if (portrait.length === 0) {
      hilog.warn(0x0000, 'TiebaApi', 'self profile skipped: portrait unavailable');
      return undefined;
    }
    const basic: UserProfileInfo | undefined = await this.postSelfProfile(
      session, device, SelfProfileParams.buildRequest(portrait, device, session));
    if (basic === undefined || basic.uid <= 0) {
      return basic;
    }
    // 首次登录：头像路线只能确认"我是谁"，成长经验要再用 uid 补一次
    const rich: UserProfileInfo | undefined = await this.postSelfProfile(
      session, device, SelfProfileParams.buildByUid(basic.uid, device, session));
    if (rich === undefined) {
      return basic;
    }
    return mergeProfile(basic, rich);
  }

  /** 单次 303012：发请求 → 判业务错误码 → 解析。失败返回 `undefined`，不抛异常。 */
  private async postSelfProfile(session: TiebaSession, device: TiebaDevice,
    pb: Uint8Array): Promise<UserProfileInfo | undefined> {
    const client: HttpClient = TiebaApi.requestClient(`bdtb for Android ${device.clientVersion}`);
    const body: Uint8Array = SelfProfileParams.wrapMultipart(pb);
    const transport: HttpResult = await client.postBinary(
      SelfProfileParams.url(TiebaHost.APP), body, SelfProfileParams.headers(session));
    if (!transport.ok) {
      hilog.warn(0x0000, 'TiebaApi', 'self profile transport failed: %{public}s',
        transport.error);
      return undefined;
    }
    // pb 通道的业务错误码在响应体里（error.errorno），**不是** HTTP 状态码
    const errorno: number = parseProtoErrorno(transport.bytes);
    if (errorno !== 0) {
      hilog.warn(0x0000, 'TiebaApi', 'self profile errorno=%{public}d', errorno);
      return undefined;
    }
    const info: UserProfileInfo = parseSelfProfileProto(transport.bytes);
    hilog.info(0x0000, 'TiebaApi',
      'self profile(pb): concern=%{public}d fans=%{public}d level=%{public}d'
        + ' score=%{public}d target=%{public}d likeForum=%{public}d thread=%{public}d post=%{public}d',
      info.concernNum, info.fansNum, info.levelId,
      info.levelScore, info.levelTargetScore, info.likeForumNum, info.threadNum, info.postNum);
    return info;
  }

  /**
   * 从 passport 取昵称与头像，是 `json_userinfo` 的第二兜底：只有那次请求缺字段时才会走到这里。
   */
  private async tryPassportApi(session: TiebaSession, profile: UserProfileInfo): Promise<void> {
    const client: HttpClient = TiebaApi.requestClient(BROWSER_UA);
    const PASSPORT_URL: string = 'https://passport.baidu.com/v3/api/user/info';
    try {
      const res: HttpResult = await client.getWithCookie(
        PASSPORT_URL, `BDUSS=${session.bduss}; STOKEN=${session.stoken}`);
      if (!res.ok) {
        hilog.info(0x0000, 'TiebaApi', 'passport api: not ok (code=%{public}d)', res.code);
        return;
      }
      const raw: string = decodeUtf8(res.bytes);
      if (raw.length === 0) {
        return;
      }
      const parsed: PassportInfo = JSON.parse(raw) as PassportInfo;
      if (parsed.errorCode !== 0 || parsed.data === undefined) {
        hilog.info(0x0000, 'TiebaApi', 'passport api: errorCode=%{public}d', parsed.errorCode);
        return;
      }
      if (profile.nickName.length === 0) {
        profile.nickName = parsed.data.displayName ?? parsed.data.uname ?? '';
      }
      if (profile.portrait.length === 0 && (parsed.data.portrait ?? '').length > 0) {
        // passport 返回完整 URL，需提取 hash
        const fullUrl: string = parsed.data.portrait ?? '';
        const lastSlash: number = fullUrl.lastIndexOf('/');
        profile.portrait = lastSlash >= 0 ? fullUrl.substring(lastSlash + 1) : fullUrl;
      }
      const puid: number = parsed.data.uid ?? 0;
      if (profile.uid === 0 && puid > 0) {
        profile.uid = puid;
      }
      hilog.info(0x0000, 'TiebaApi', 'passport api: resolved nick=%{public}s portrait=%{public}s',
        profile.nickName.length > 0 ? 'yes' : 'no',
        profile.portrait.length > 0 ? 'yes' : 'no');
    } catch (err) {
      hilog.warn(0x0000, 'TiebaApi', 'passport api fetch failed: %{public}s', (err as Error).message);
    }
  }

  async fetchThreadList(device: TiebaDevice, session: TiebaSession, forumName: string,
    page: number, pageSize: number, tabId: number = 0, sortType: number = -1,
    allowTabFallback: boolean = false): Promise<ThreadListResponse> {
    const response: ThreadListResponse = new ThreadListResponse();

    if (sortType !== -1 && (tabId <= 0 || (sortType !== 0 && sortType !== 1))) {
      response.failLocal('吧内排序参数无效'); return response;
    }

    if (forumName.length === 0 || forumName.trim().length === 0) {
      response.failLocal('吧名不能为空');
      return response;
    }
    const deviceError: string = TiebaApi.checkDevice(device);
    if (deviceError.length > 0) {
      response.failLocal(deviceError);
      return response;
    }

    device.clientVersion = TiebaVersion.LATEST;
    const client: HttpClient = TiebaApi.requestClient(`bdtb for Android ${TiebaVersion.LATEST}`);

    const params: SignParam[] = TiebaCommonParams.build(device, session);
    params.push(new SignParam('kw', forumName));
    params.push(new SignParam('pn', String(page)));
    params.push(new SignParam('rn', String(pageSize)));
    params.push(new SignParam('st_type', 'frs'));
    if (tabId > 0) {
      params.push(new SignParam('tab_id', String(tabId)));
    }
    // FRS 的 301 精华分类仍需显式筛选；只传 tab_id 会回退热门/最新。
    if (tabId === 301) { params.push(new SignParam('is_good', '1')); }
    if (sortType >= 0) { params.push(new SignParam('sort_type', String(sortType))); }

    const raw: RawFrsPage | undefined =
      await this.postJsonObject<RawFrsPage>(client, '/c/f/frs/page', params, response);
    if (raw === undefined) {
      return response;
    }

    if (!allowTabFallback && tabId > 0 && String(raw.page_data_tab_id) !== String(tabId)) {
      response.failLocal('服务端未确认请求分类'); return response;
    }
    if (sortType >= 0 && String(raw.sort_type) !== String(sortType)) {
      response.failLocal('服务端未确认分类排序'); return response;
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
    const client: HttpClient = TiebaApi.requestClient(`bdtb for Android ${device.clientVersion}`);
    const response: ThreadListResponse = new ThreadListResponse();
    if ((!tab.isGeneral && !tab.isVideo) || tab.id <= 0 || forum.id <= 0 || forum.name.length === 0 || page < 1 ||
      (sortType !== 0 && sortType !== 1) || (partitionType !== 0 && partitionType !== 1) || (!tab.isHelp && partitionType !== 0)) {
      response.failLocal('分类参数不完整'); return response;
    }
    const check: string = TiebaApi.checkDevice(device);
    if (TiebaApi.failOnCheck(check, response)) { return response; }
    const params: SignParam[] = TiebaCommonParams.build(device, session);
    params.push(new SignParam('forum_id', String(forum.id)), new SignParam('forum_name', forum.name),
      new SignParam('tab_id', String(tab.id)), new SignParam('tab_name', tab.name),
      new SignParam('tab_type', String(tab.type)), new SignParam('is_general_tab', '1'),
      new SignParam('partition_type', String(partitionType)),
      new SignParam('pn', String(page)), new SignParam('rn', '20'), new SignParam('sort_type', String(sortType)));
    if (tab.isVideo) { params.push(new SignParam('is_video_doublerow', '1')); }
    const raw: RawGeneralTabList | undefined =
      await this.postJsonObject<RawGeneralTabList>(client, '/c/f/frs/generalTabList', params, response);
    if (raw === undefined) { return response; }
    if (!Array.isArray(raw.general_list) || (String(raw.has_more) !== '0' && String(raw.has_more) !== '1')) {
      response.failLocal('分类响应不完整'); return response;
    }
    if (String(raw.sort_type) !== String(sortType)) { response.failLocal('服务端未确认分类排序'); return response; }
    response.data = ThreadListResult.fromRaw({ thread_list: raw.general_list, user_list: raw.user_list });
    if (tab.isGeneral && tab.type === 15 && !tab.isVideo && !tab.isHelp && tab.name.trim().length > 0) {
      const sectionName: string = tab.name.trim();
      for (const thread of response.data.threads) {
        if (!thread.isHelp && thread.tabName.length === 0) {
          if (thread.tabId <= 0) { thread.tabId = tab.id; }
          thread.tabName = sectionName;
        }
      }
    }
    response.data.forum = forum; response.data.selectedTabId = tab.id;
    response.data.page.currentPage = page; response.data.page.hasMore = String(raw.has_more) === '1';
    response.ok = true; return response;
  }

  async fetchForumHeadline(device: TiebaDevice, session: TiebaSession,
    forumName: string): Promise<ForumHeadlineResult> {
    const empty: ForumHeadlineResult = new ForumHeadlineResult();
    const name: string = forumName.trim();
    if (name.length === 0) {
      return empty;
    }

    // 网页端接口：浏览器 UA + form 签名（SignSalt.PC）。与登录态无关，未登录也发。
    const client: HttpClient = TiebaApi.requestClient('Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 ' +
      '(KHTML, like Gecko) Chrome/153.0.0.0 Safari/537.36');
    const body: string = await FrsHeadlineParams.buildBody(name);
    const transport: HttpResult = await client.postForm(FrsHeadlineParams.url(), body);
    if (!transport.ok || transport.bytes.length === 0) {
      hilog.warn(0x0000, 'TiebaApi',
        'forum headline transport failed forum=%{public}s error=%{public}s',
        name, transport.error ?? '');
      return empty;
    }

    const text: string = decodeUtf8(transport.bytes);
    const parsed: ForumHeadlineResult = parseForumHeadlineJson(text);
    hilog.info(0x0000, 'TiebaApi',
      'forum headline forum=%{public}s errorno=%{public}d hasImg=%{public}s',
      name, parsed.errorno, parsed.imgUrl.length > 0 ? 'yes' : 'no');
    return parsed;
  }

  async searchPosts(device: TiebaDevice, session: TiebaSession, word: string,
    page: number, pageSize: number, forumName?: string,
    sortMode: number = 0, onlyThread: boolean = false): Promise<SearchPostResponse> {
    const response: SearchPostResponse = new SearchPostResponse();

    const clean: string = word.trim();
    if (clean.length === 0) {
      response.failLocal('搜索词不能为空');
      return response;
    }
    const deviceError: string = TiebaApi.checkDevice(device);
    if (deviceError.length > 0) {
      response.failLocal(deviceError);
      return response;
    }

    device.clientVersion = TiebaVersion.LATEST;
    const client: HttpClient = TiebaApi.requestClient(`bdtb for Android ${TiebaVersion.LATEST}`);

    const params: SignParam[] = TiebaCommonParams.build(device, session);
    params.push(new SignParam('word', clean));
    params.push(new SignParam('pn', String(page)));
    params.push(new SignParam('rn', String(pageSize)));
    // sm=1 按时间倒序（最新），sm=2 按相关性排序（相关）；不传时服务端默认按最新。
    params.push(new SignParam('sm', sortMode === 1 ? '1' : '2'));
    if (onlyThread) {
      params.push(new SignParam('only_thread', '1'));
    }
    // 吧内搜索只多这一个参数；空串不发，避免把空 kw 当成查询条件
    const scope: string = searchScopeForum(forumName);
    if (scope.length > 0) {
      params.push(new SignParam('kw', scope));
    }

    const text: string | undefined = await this.postJsonText(client, '/c/s/searchpost', params, response);
    if (text === undefined) {
      return response;
    }

    response.ok = true;
    response.data = SearchPostPage.fromRaw(JSON.parse(text) as RawSearchPostResponse);
    return response;
  }

  /** App 端搜吧 POST /c/f/forum/searchPostForum?cmd=309466（protobuf，带完整设备参数与登录态）。 */
  async searchForums(device: TiebaDevice, session: TiebaSession, word: string,
    page: number = 1): Promise<ForumSearchResponse> {
    const response: ForumSearchResponse = new ForumSearchResponse();

    const clean: string = word.trim();
    if (clean.length === 0) {
      response.failLocal('搜索词不能为空');
      return response;
    }

    device.clientVersion = TiebaVersion.LATEST;
    const client: HttpClient = TiebaApi.requestClient(`bdtb for Android ${TiebaVersion.LATEST}`);
    const payload: Uint8Array = SearchPostForumParams.wrapMultipart(
      SearchPostForumParams.buildRequest(clean, device, session));

    const transport: HttpResult = await client.postBinary(
      SearchPostForumParams.url(TiebaHost.APP), payload, SearchPostForumParams.headers(session));
    if (!transport.ok) {
      response.transportError = transport.error;
      return response;
    }

    let parsed: SearchPostForumProtoResult;
    try {
      parsed = parseSearchPostForumProto(transport.bytes);
    } catch (err) {
      const e: Error = err as Error;
      response.failLocal(`搜吧响应解析失败：${e.message}`);
      return response;
    }

    if (parsed.errorCode !== ERROR_OK) {
      response.failBusiness(parsed.errorCode, parsed.errorMessage);
      hilog.info(0x0000, 'TiebaApi', 'searchForums business error: code=%{public}s msg=%{public}s',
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
    if (!Number.isSafeInteger(tid) || tid <= 0 || !Number.isSafeInteger(pid) || pid <= 0) { return ''; }
    const response: ThreadDetailResponse =
      await this.fetchThreadDetail(device, session, tid, 1, 1, ReplySortType.ASC, pid);
    if (!response.ok) { return ''; }
    // 同一次精确楼层读取已带吧资料与主题计数，调用方核对吧名与查询代次后可一起回填。
    if (onForumAvatar !== undefined && response.data.forumName.length > 0
      && response.data.forumAvatar.length > 0) {
      onForumAvatar(response.data.forumName, response.data.forumAvatar);
    }
    if (onMetrics !== undefined && response.data.tid === tid) {
      onMetrics(response.data.agreeCount, response.data.replyCount, response.data.shareCount);
    }
    return searchPostAuthorAvatar(response.data, tid, pid);
  }

  /** Hybrid 搜人接口；登录态下附带 BDUSS/STOKEN Cookie 避免匿名风控。 */
  async searchUsers(word: string, page: number, pageSize: number, session?: TiebaSession): Promise<UserSearchResponse> {
    const response: UserSearchResponse = new UserSearchResponse();
    const query: string = word.trim();
    if (query.length === 0 || !Number.isInteger(page) || page < 1
      || !Number.isInteger(pageSize) || pageSize < 1 || pageSize > 100) {
      response.failLocal('搜索参数无效'); return response;
    }
    const client: HttpClient = TiebaApi.requestClient(BROWSER_UA);
    const params: SignParam[] = [
      new SignParam('_client_type', '20'), new SignParam('pn', String(page)),
      new SignParam('rn', String(pageSize)), new SignParam('st', '0'),
      new SignParam('subapp_type', 'pc'), new SignParam('tt', '1'), new SignParam('word', query)
    ];
    const sign: string = await WebPcSign.sign(params);
    const pairs: string[] = params.map((param: SignParam) =>
      `${encodeURIComponent(param.key)}=${encodeURIComponent(param.value)}`);
    pairs.push(`sign=${encodeURIComponent(sign)}`);
    const cookieParts: string[] = [];
    if (session !== undefined && session.hasBduss()) {
      cookieParts.push(`BDUSS=${session.bduss}`);
      if (session.stoken.length > 0) {
        cookieParts.push(`STOKEN=${session.stoken}`);
      }
    }
    const transport: HttpResult = await client.getWithCookie(
      `https://tieba.baidu.com/mo/q/search/user?${pairs.join('&')}`,
      cookieParts.join('; '), { 'Referer': PC_SEARCH_REFERER });
    if (!transport.ok) { response.transportError = transport.error; return response; }
    const parsed: UserSearchParseResult = parseUserSearch(decodeUtf8(transport.bytes));
    if (!parsed.ok) {
      if (parsed.errorCode === -1) { response.failLocal(parsed.error); }
      else { response.failBusiness(parsed.errorCode, parsed.error); }
      return response;
    }
    response.data = parsed.data;
    response.ok = true;
    return response;
  }

  /** 读取关注贴吧，协议参考 aiotieba get_self_follow_forums（Unlicense）。使用 Cookie、tbs 与 Subapp-Type: hybrid，不加客户端签名。 */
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

    const client: HttpClient = TiebaApi.requestClient(BROWSER_UA);
    const params: SignParam[] = [
      new SignParam('tbs', session.tbs),
      new SignParam('sort_type', '3'),
      new SignParam('call_from', '3'),
      new SignParam('page_no', String(page)),
      new SignParam('res_num', String(pageSize))
    ];
    const body: string = TiebaCommonParams.encodeForm(params);
    const transport: HttpResult = await client.postForm(
      `https://${TiebaHost.WEB}/c/f/forum/forumGuide`, body,
      {
        'Cookie': `BDUSS=${session.bduss}; STOKEN=${session.stoken}`,
        'Subapp-Type': 'hybrid'
      });

    if (!transport.ok) {
      response.transportError = transport.error;
      return response;
    }

    const text: string = decodeUtf8(transport.bytes);
    let envelope: RawForumGuideResponse;
    try {
      envelope = JSON.parse(text) as RawForumGuideResponse;
    } catch (err) {
      const e: Error = err as Error;
      TiebaApi.failNotJsonDetail(response, e.message);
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

  /**
   * 我的收藏列表（`POST /c/f/post/threadstore`，旧版 form + 客户端签名）。
   *
   * **翻页游标是 `offset`（条目偏移，从 0 起），不是 `pn`**：`pn`/`page_no`/`start`/`last_tid` 都被忽略，
   * 一律返回同一批首 20 条，只有 `offset` 能翻页（`rn` 有效）。别再改回 `pn`，否则收藏永远只有 20 条。
   * 取证见 `entry/src/ohosTest/ets/test/StorePageProbe.test.ets`。
   */
  async fetchStoredThreads(device: TiebaDevice, session: TiebaSession, uid: number,
    offset: number, pageSize: number): Promise<StoredThreadsResponse> {
    const response: StoredThreadsResponse = new StoredThreadsResponse();
    if (!session.hasBduss()) {
      response.failLocal('未登录，无法获取收藏');
      return response;
    }

    const client: HttpClient = TiebaApi.requestClient(`bdtb for Android ${device.clientVersion}`);
    const params: SignParam[] = TiebaCommonParams.build(device, session);
    params.push(new SignParam('user_id', String(uid)));
    params.push(new SignParam('offset', String(offset)));
    params.push(new SignParam('rn', String(pageSize)));
    const signed: SignParam[] = await CryptoUtil.appendSign(params, SignSalt.APP);
    const transport: HttpResult = await client.postForm(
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
      const e: Error = err as Error;
      TiebaApi.failNotJsonDetail(response, e.message);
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

  /**
   * 我的回复 / 我的主题（pb `POST /c/u/feed/userpost?cmd=303002`）：`isThread` 0 = 回复、1 = 主题。
   * pb 通道不签名，身份靠 Cookie 与 `common.BDUSS`；响应解析在 `model/MyContent.ets`。
   */
  async fetchUserPosts(device: TiebaDevice, session: TiebaSession, uid: number,
    isThread: number, page: number, pageSize: number): Promise<UserPostsResponse> {
    if (!session.hasBduss()) {
      const response: UserPostsResponse = new UserPostsResponse();
      response.failLocal('未登录，无法获取帖子列表');
      return response;
    }
    return this.fetchPublicUserPosts(device, session, uid, isThread, page, pageSize);
  }

  /** 我的帖子：仅明确 error_code=0 才确认写入，不自动重发。 */
  async setMyThreadVisibility(device: TiebaDevice, session: TiebaSession, uid: number,
    fid: number, tid: number, pid: number, hidden: boolean): Promise<ApiResult> {
    const response: ApiResult = new ApiResult();
    if (![uid, fid, tid, pid].every((id: number): boolean => Number.isSafeInteger(id) && id > 0)) {
      response.failLocal('帖子或账号身份不完整，无法修改主页可见性'); return response;
    }
    if (!session.hasBduss() || session.tbs.length === 0) {
      response.failLocal('登录凭据未就绪，请重新登录后操作'); return response;
    }
    const check: string = TiebaApi.checkDevice(device);
    if (TiebaApi.failOnCheck(check, response)) { return response; }
    const client: HttpClient = TiebaApi.requestClient(`bdtb for Android ${device.clientVersion}`);
    const text: string | undefined = await this.postJsonText(client, MyThreadParams.VISIBILITY_PATH,
      MyThreadParams.visibility(device, session, uid, fid, tid, pid, hidden), response);
    if (text === undefined) { return response; }
    response.ok = privacyWriteConfirmed(text);
    if (!response.ok) { response.failLocal('主页可见性修改结果未确认，请刷新核对'); }
    return response;
  }

  async deleteMyThread(device: TiebaDevice, session: TiebaSession, fid: number, tid: number): Promise<ApiResult> {
    const response: ApiResult = new ApiResult();
    if (![fid, tid].every((id: number): boolean => Number.isSafeInteger(id) && id > 0)) {
      response.failLocal('帖子身份不完整，无法删除'); return response;
    }
    if (!session.hasBduss() || session.tbs.length === 0) {
      response.failLocal('登录凭据未就绪，请重新登录后操作'); return response;
    }
    const check: string = TiebaApi.checkDevice(device);
    if (TiebaApi.failOnCheck(check, response)) { return response; }
    const client: HttpClient = TiebaApi.requestClient(`bdtb for Android ${device.clientVersion}`);
    const text: string | undefined = await this.postJsonText(client, MyThreadParams.DELETE_PATH,
      MyThreadParams.deleteThread(device, session, fid, tid), response);
    if (text === undefined) { return response; }
    response.ok = privacyWriteConfirmed(text);
    if (!response.ok) { response.failLocal('删除结果未确认，请刷新核对'); }
    return response;
  }

  /** 删除本人普通回复或楼中楼；只认明确业务成功，不自动重发写请求。 */
  async deleteMyPost(device: TiebaDevice, session: TiebaSession, fid: number, tid: number,
    pid: number, isSubPost: boolean): Promise<ApiResult> {
    const response: ApiResult = new ApiResult();
    if (![fid, tid, pid].every((id: number): boolean => Number.isSafeInteger(id) && id > 0)) {
      response.failLocal('评论身份不完整，无法删除'); return response;
    }
    if (!session.hasBduss() || session.tbs.length === 0) {
      response.failLocal('登录凭据未就绪，请重新登录后操作'); return response;
    }
    const check: string = TiebaApi.checkDevice(device);
    if (TiebaApi.failOnCheck(check, response)) { return response; }
    const client: HttpClient = TiebaApi.requestClient(`bdtb for Android ${device.clientVersion}`);
    const text: string | undefined = await this.postJsonText(client, MyThreadParams.DELETE_POST_PATH,
      MyThreadParams.deletePost(device, session, fid, tid, pid, isSubPost), response);
    if (text === undefined) { return response; }
    response.ok = privacyWriteConfirmed(text);
    if (!response.ok) { response.failLocal('删除结果未确认，请刷新核对'); }
    return response;
  }

  async setMyThreadReplyPermission(device: TiebaDevice, session: TiebaSession, tid: number,
    permission: ThreadReplyPermission): Promise<ApiResult> {
    const response: ApiResult = new ApiResult();
    const writeValue: number = replyPermissionWriteValue(permission);
    if (!Number.isSafeInteger(tid) || tid <= 0 || writeValue <= 0) {
      response.failLocal('帖子身份或评论权限参数无效'); return response;
    }
    if (!session.hasBduss()) {
      response.failLocal('登录凭据未就绪，请重新登录后操作'); return response;
    }
    const check: string = TiebaApi.checkDevice(device);
    if (TiebaApi.failOnCheck(check, response)) { return response; }
    const client: HttpClient = TiebaApi.requestClient(`bdtb for Android ${device.clientVersion}`);
    const text: string | undefined = await this.postJsonText(client, MyThreadParams.REPLY_PERMISSION_PATH,
      MyThreadParams.replyPermission(device, session, tid, writeValue), response);
    if (text === undefined) { return response; }
    response.ok = privacyWriteConfirmed(text);
    if (!response.ok) { response.failLocal('评论权限设置结果未确认，请刷新核对'); }
    return response;
  }

  /** 他人主页的公开帖子；登录会话可选，服务端隐私/权限拒绝仍按业务失败处理。 */
  async fetchPublicUserPosts(device: TiebaDevice, session: TiebaSession, uid: number,
    isThread: number, page: number, pageSize: number): Promise<UserPostsResponse> {
    const client: HttpClient = TiebaApi.requestClient(`bdtb for Android ${device.clientVersion}`);
    const response: UserPostsResponse = new UserPostsResponse();
    if (!Number.isSafeInteger(uid) || uid <= 0 || page < 1 || pageSize < 1) {
      response.failLocal('用户帖子参数无效'); return response;
    }
    const check: string = TiebaApi.checkDevice(device);
    if (check.length > 0) {
      response.failLocal(check);
      return response;
    }

    const body: Uint8Array = UserPostParams.wrapMultipart(
      UserPostParams.buildRequest(uid, isThread, page, pageSize, device, session));
    const transport: HttpResult = await client.postBinary(
      UserPostParams.url(TiebaHost.APP), body, UserPostParams.headers(session));
    if (!transport.ok) {
      response.transportError = transport.error;
      return response;
    }
    const errorno: number = parseUserPostErrorno(transport.bytes);
    if (errorno !== 0) {
      response.failBusiness(errorno, `服务端错误 ${errorno}`);
      hilog.warn(0x0000, 'TiebaApi', 'userpost errorno=%{public}d isThread=%{public}d',
        errorno, isThread);
      return response;
    }
    response.ok = true;
    const groups: UserPostItem[] = parseUserPostProto(transport.bytes);
    response.hasMore = groups.length > 0;
    response.data = isThread === 0 ? expandUserReplies(groups) : groups;
    return response;
  }

  async fetchPersonalizedFeed(device: TiebaDevice, session: TiebaSession,
    loadType: number, pn: number, pageThreadCount: number): Promise<PersonalizedFeedResponse> {
    const client: HttpClient = TiebaApi.requestClient(`bdtb for Android ${device.clientVersion}`);
    const response: PersonalizedFeedResponse = new PersonalizedFeedResponse();
    if (!session.hasBduss()) {
      response.failLocal('未登录，无法获取推荐流');
      return response;
    }
    const check: string = TiebaApi.checkDevice(device);
    if (check.length > 0) {
      response.failLocal(check);
      return response;
    }

    const body: Uint8Array = PersonalizedParams.wrapMultipart(
      PersonalizedParams.buildRequest(loadType, pn, pageThreadCount, device, session));
    const transport: HttpResult = await client.postBinary(
      PersonalizedParams.url(TiebaHost.APP), body, PersonalizedParams.headers(session));
    if (!transport.ok) {
      response.transportError = transport.error;
      return response;
    }
    const errorno: number = parsePersonalizedErrorno(transport.bytes);
    if (errorno !== 0) {
      response.failBusiness(errorno, `服务端错误 ${errorno}`);
      hilog.warn(0x0000, 'TiebaApi',
        'personalized errorno=%{public}d loadType=%{public}d pn=%{public}d',
        errorno, loadType, pn);
      return response;
    }
    response.ok = true;
    response.data = parsePersonalizedFeed(transport.bytes);
    return response;
  }

  /** 官方 qpe.e 指定吧批量签到；普通路径不发送空 authsid，也不走全账号隐式分支。 */
  async fetchOfficialSignCapability(device: TiebaDevice, session: TiebaSession, uid: number): Promise<OfficialSignCapabilityResponse> {
    const response: OfficialSignCapabilityResponse = new OfficialSignCapabilityResponse();
    if (!session.hasBduss() || !Number.isSafeInteger(uid) || uid <= 0) { response.failLocal('请先登录'); return response; }
    const deviceError: string = TiebaApi.checkDevice(device);
    if (deviceError.length > 0) { response.failLocal(deviceError); return response; }
    device.clientVersion = TiebaVersion.LATEST;
    const client: HttpClient = TiebaApi.requestClient(`bdtb for Android ${TiebaVersion.LATEST}`);
    const params: SignParam[] = TiebaCommonParams.build(device, session);
    params.push(new SignParam('user_id', String(uid)));
    const text: string | undefined = await this.postJsonText(client, '/c/f/forum/getforumlist', params, response);
    if (text === undefined) { return response; }
    response.data = parseOfficialSignCapability(text);
    hilog.info(0x0000, 'OfficialSign', 'capability schema %{public}s min=%{public}d count=%{public}d all=%{public}s',
      response.data.schema, response.data.minimumLevel, response.data.forums.length, String(response.data.canUseAll));
    if (response.data.error.length > 0) { response.failLocal(response.data.error); return response; }
    response.ok = true; return response;
  }

  async signForumsOfficial(device: TiebaDevice, session: TiebaSession, uid: number,
    forumIds: number[]): Promise<OfficialSignResponse> {
    const response: OfficialSignResponse = new OfficialSignResponse();
    if (!session.hasBduss() || session.tbs.length === 0) { response.failLocal('请先登录并刷新签到凭据'); return response; }
    if (!Number.isSafeInteger(uid) || uid <= 0 || forumIds.length === 0 || forumIds.length > 50 ||
      forumIds.some((fid: number): boolean => !Number.isSafeInteger(fid) || fid <= 0) ||
      new Set(forumIds).size !== forumIds.length) {
      response.failLocal('官方签到参数无效（每批 1 至 50 个吧）'); return response;
    }
    const deviceError: string = TiebaApi.checkDevice(device);
    if (deviceError.length > 0) { response.failLocal(deviceError); return response; }
    device.clientVersion = TiebaVersion.LATEST;
    const client: HttpClient = TiebaApi.requestClient(`bdtb for Android ${TiebaVersion.LATEST}`);
    const params: SignParam[] = TiebaCommonParams.build(device, session);
    // 官方普通路径的 authsid 为 null，NetWorkCoreByBdHttp 省略空参数。
    params.push(new SignParam('user_id', String(uid)), new SignParam('forum_ids', forumIds.join(',')));
    const text: string | undefined = await this.postJsonText(client, '/c/c/forum/msign', params, response);
    if (text === undefined) { return response; }
    response.data = parseOfficialSign(text);
    hilog.info(0x0000, 'OfficialSign', 'response schema %{public}s', response.data.schema);
    if (response.data.error.length > 0) { response.failLocal(response.data.error); return response; }
    response.ok = true;
    return response;
  }

  /** 吧签到（/c/c/forum/sign），沿用 aiotieba sign_forum 参数；奖励仅用于提示。 */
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
    const deviceError: string = TiebaApi.checkDevice(device);
    if (deviceError.length > 0) {
      response.failLocal(deviceError);
      return response;
    }

    device.clientVersion = TiebaVersion.LATEST;
    const client: HttpClient = TiebaApi.requestClient(`bdtb for Android ${TiebaVersion.LATEST}`);

    const params: SignParam[] = TiebaCommonParams.build(device, session);
    params.push(new SignParam('kw', clean));

    const text: string | undefined = await this.postJsonText(client, '/c/c/forum/sign', params, response);
    if (text === undefined) {
      // 160002 = "已经签过了"：不是失败，按成功返回让界面把状态改成已签到
      if (response.errorCode === 160002) {
        response.alreadySigned = true;
        response.ok = true;
        return response;
      }
      return response;
    }

    response.stats = parseSignStats(text);
    // sign_bonus_point 拿不到不判失败（aiotieba 把 0 当异常，这里宽松处理：提示语降级）
    try {
      const parsed = JSON.parse(text) as SignForumEnvelope;
      if (parsed.user_info !== undefined && parsed.user_info.sign_bonus_point !== undefined) {
        response.bonusPoint = String(parsed.user_info.sign_bonus_point);
      }
    } catch {
      // 解析失败只影响提示语，不影响成功判定
    }

    response.ok = true;
    return response;
  }

  /**
   * 拉取帖子详情（主题 + 一页楼层）。
   *
   * `kz` 是帖子 id，`pn` 是**楼层页**页码（不是主题列表页）；`r=0/1/2` 为正序/倒序/热门，`lz=1` 只看楼主。
   * 带 `with_floor=1&floor_rn=5` 时每层附带最多 5 条楼中楼内联预览（外面还包一层
   * `sub_post_list: { pid, sub_post_list: [...] }`）；预览是摘要，完整一页仍要 `fetchSubPosts`。
   *
   * 版本必须是 `TiebaVersion.DETAIL`：低版本会把预览里的图片降级成 `[图片]` 文本。
   */
  async fetchThreadDetail(device: TiebaDevice, session: TiebaSession, tid: number,
    page: number, pageSize: number, sortType: ReplySortType = ReplySortType.ASC,
    targetPid: number = 0): Promise<ThreadDetailResponse> {
    const response: ThreadDetailResponse = new ThreadDetailResponse();

    if (tid <= 0) {
      response.failLocal('帖子 id 无效');
      return response;
    }
    const deviceError: string = TiebaApi.checkDevice(device);
    if (deviceError.length > 0) {
      response.failLocal(deviceError);
      return response;
    }

    device.clientVersion = TiebaVersion.DETAIL;
    const client: HttpClient = TiebaApi.requestClient(`bdtb for Android ${TiebaVersion.DETAIL}`);

    const params: SignParam[] = TiebaCommonParams.build(device, session);
    params.push(new SignParam('kz', String(tid)));
    // pid 定位需要 pn=0；pn=1 会得到空 post_list
    params.push(new SignParam('pn', String(targetPid > 0 ? 0 : page)));
    params.push(new SignParam('rn', String(pageSize)));
    if (targetPid > 0) {
      params.push(new SignParam('pid', String(targetPid)));
    }
    const onlyAuthor: boolean = sortType === ReplySortType.ONLY_AUTHOR
      || sortType === ReplySortType.ONLY_AUTHOR_DESC;
    const serverSort: number = sortType === ReplySortType.DESC || sortType === ReplySortType.ONLY_AUTHOR_DESC
      ? ReplySortType.DESC : ReplySortType.ASC;
    params.push(new SignParam('r', String(serverSort)));
    params.push(new SignParam('lz', onlyAuthor ? '1' : '0'));
    // 楼中楼内联预览：`with_floor=1&floor_rn=N` 让服务端随楼层下发前 N 条，预览块靠它一次成型；
    // 图片能否保留取决于上面的 `_client_version`，必须与 DETAIL 版本一起用。
    params.push(new SignParam('with_floor', '1'));
    params.push(new SignParam('floor_rn', '5'));

    const text: string | undefined = await this.postJsonText(client, '/c/f/pb/page', params, response);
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
    const deviceError: string = TiebaApi.checkDevice(device);
    if (deviceError.length > 0) { response.failLocal(deviceError); return response; }
    device.clientVersion = TiebaVersion.LATEST;
    const client: HttpClient = TiebaApi.requestClient(`bdtb for Android ${TiebaVersion.LATEST}`);
    const params: SignParam[] = TiebaCommonParams.build(device, session);
    params.push(new SignParam('kz', String(tid)));
    params.push(new SignParam('pn', '1'));
    params.push(new SignParam('rn', '2'));
    params.push(new SignParam('r', String(ReplySortType.ASC)));
    params.push(new SignParam('lz', '0'));
    const text: string | undefined = await this.postJsonText(client, '/c/f/pb/page', params, response);
    if (text === undefined) { return response; }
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
    const res: ThreadDetailResponse =
      await this.fetchThreadDetail(device, session, tid, 1, 1);
    if (res.ok) { return false; }
    if (res.errorCode === ERRNO_THREAD_DELETED) { return true; }
    throw new Error('帖子状态暂时无法确认');
  }

  /**
   * 拉取某楼的楼中楼。端点是 `/c/f/pb/floor`（`/c/f/pb/lfloor` 返回空体，不是它）；
   * `pid` 是楼层 id（不是 tid）。`threadAuthorId` 只能由调用方从详情页带过来——
   * 楼中楼响应里的内联作者没有主题作者 id。
   */
  async fetchSubPosts(device: TiebaDevice, session: TiebaSession, tid: number, pid: number,
    threadAuthorId: number, page: number, pageSize: number): Promise<SubPostResponse> {
    const response: SubPostResponse = new SubPostResponse();

    if (tid <= 0 || pid <= 0) {
      response.failLocal('帖子 id 或楼层 id 无效');
      return response;
    }
    const deviceError: string = TiebaApi.checkDevice(device);
    if (deviceError.length > 0) {
      response.failLocal(deviceError);
      return response;
    }

    device.clientVersion = TiebaVersion.SUB_POST;
    const client: HttpClient = TiebaApi.requestClient(`bdtb for Android ${TiebaVersion.SUB_POST}`);

    const params: SignParam[] = TiebaCommonParams.build(device, session);
    params.push(new SignParam('kz', String(tid)));
    params.push(new SignParam('pid', String(pid)));
    params.push(new SignParam('pn', String(page)));
    params.push(new SignParam('rn', String(pageSize)));

    const text: string | undefined = await this.postJsonText(client, '/c/f/pb/floor', params, response);
    if (text === undefined) {
      return response;
    }

    response.ok = true;
    response.data = SubPostPage.fromRaw(JSON.parse(text) as RawSubPostPageResponse,
      threadAuthorId, Date.now());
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
    const deviceError: string = TiebaApi.checkDevice(device);
    if (deviceError.length > 0) {
      response.failLocal(deviceError);
      return response;
    }

    device.clientVersion = TiebaVersion.SUB_POST;
    const client: HttpClient = TiebaApi.requestClient(`bdtb for Android ${TiebaVersion.SUB_POST}`);

    const params: SignParam[] = TiebaCommonParams.build(device, session);
    params.push(new SignParam('kz', String(tid)));
    params.push(new SignParam('spid', String(spid)));
    // spid 定位与 pb/page 一致，传 pn=0 由服务端定位子回复所在页
    params.push(new SignParam('pn', '0'));
    params.push(new SignParam('rn', String(pageSize)));

    const text: string | undefined = await this.postJsonText(client, '/c/f/pb/floor', params, response);
    if (text === undefined) {
      return response;
    }

    response.ok = true;
    response.data = SubPostPage.fromRaw(JSON.parse(text) as RawSubPostPageResponse,
      threadAuthorId, Date.now());
    return response;
  }

  /** 用裸 BDUSS 校验并取 `anti.tbs`（HTTPS `/c/s/login`，协议参考 aiotieba `api/login/_api.py`）；不把待校验凭据写进当前会话。 */
  async fetchTbsWithBduss(bduss: string): Promise<TbsResponse> {
    const response: TbsResponse = new TbsResponse();
    if (bduss.length === 0) { response.failLocal('缺少 BDUSS'); return response; }

    const signed: SignParam[] = await CryptoUtil.appendSign([
      new SignParam('_client_version', TiebaVersion.LATEST), new SignParam('bdusstoken', bduss)
    ], SignSalt.APP);
    const client: HttpClient = TiebaApi.requestClient(`bdtb for Android ${TiebaVersion.LATEST}`);
    const transport: HttpResult = await client.postForm(
      `https://${TiebaHost.APP}/c/s/login`, TiebaCommonParams.encodeForm(signed));
    if (!transport.ok) { response.transportError = transport.error; return response; }
    try {
      const parsed: TbsEnvelope = JSON.parse(decodeUtf8(transport.bytes)) as TbsEnvelope;
      if (parsed === null || parsed.error_code === undefined ||
        !/^[0-9]+$/.test(String(parsed.error_code))) {
        response.failLocal('登录校验响应缺少有效状态码'); return response;
      }
      const code: number = Number(parsed.error_code);
      if (code !== ERROR_OK) { response.failBusiness(code, parsed.error_msg ?? '登录校验失败'); return response; }
      const uid: string = String(parsed.user?.id ?? '');
      const tbs: string = parsed.anti?.tbs ?? '';
      if (!/^[1-9][0-9]*$/.test(uid) || typeof tbs !== 'string' || tbs.length === 0) {
        response.failLocal('登录校验响应缺少账号或 tbs'); return response;
      }
      response.ok = true; response.isLogin = true; response.tbs = tbs;
    } catch (err) { response.failLocal('登录校验响应无法解析'); }
    return response;
  }

  /** 点赞与取消点赞共用 opAgree，由 op_type 区分；obj_type 主题=3、楼层=1、楼中楼=2，主题状态读 thread.agree。签名覆盖最终全部字段（协议参考 aiotieba api/agree/_api.py，Unlicense）。 */
  async agreePost(device: TiebaDevice, session: TiebaSession, tid: number, pid: number,
    agree: boolean, objType: AgreeObjType = AgreeObjType.POST,
    forumId: number = 0): Promise<AgreeResponse> {
    const client: HttpClient = TiebaApi.requestClient(`bdtb for Android ${AgreeParams.CLIENT_VERSION}`);
    const response: AgreeResponse = new AgreeResponse();

    if (tid <= 0) {
      response.failLocal('帖子 id 无效');
      return response;
    }
    // 主帖发 post_id=0，本来就没有 pid；楼层/楼中楼没有 pid 才是真的没得点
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
    const deviceError: string = TiebaApi.checkDevice(device);
    if (deviceError.length > 0) {
      response.failLocal(deviceError);
      return response;
    }

    const uid: number = await this.accountUid(session);
    const antiSpam: SignParam[] = AntiSpamParams.generate(Date.now());
    const params: SignParam[] = AgreeParams.build(
      device, session, uid, tid, pid, agree ? '0' : '1', objType, antiSpam, forumId);
    const headers: Record<string, string> = AgreeParams.headers(uid);

    // 日志只记非凭据字段（agree_type/op_type/obj_type、身份与结果），绝不记 BDUSS/STOKEN/tbs
    const objTypeText: string = String(objType);
    const identityText: string = `host=${AgreeParams.HOST} uid=${uid > 0 ? 'set' : '(unknown)'}`
      + ` _client_version=${AgreeParams.CLIENT_VERSION}`
      + ` cuid=${briefValue(valueOf(params, 'cuid'))}`
      + ` cuid_galaxy2=${valueOf(params, 'cuid_galaxy2') === '<missing>' ? '(absent)' : 'present(same-as-cuid)'}`
      + ` _client_id=${valueOf(params, '_client_id') === '<missing>' ? '(absent)' : 'present'}`
      + ` _os_version=${valueOf(params, '_os_version')}`
      + ` model=${briefValue(valueOf(params, 'model'))}`
      + ` net_type=${valueOf(params, 'net_type')}`
      + ` _phone_imei=${valueOf(params, '_phone_imei')}`
      + ` from=${valueOf(params, 'from') === '<missing>' ? '(absent)' : 'PRESENT(!)'}`
      + ` stoken=${session.stoken.length > 0 ? 'present' : '(empty)'}`
      + ` cookie=${AgreeParams.COOKIE} client_user_token=${uid > 0 ? 'present' : 'empty'}`;

    // 成功必须拿到 JSON 且 error_code 为 0；空体/非 JSON 一律判失败
    const text: string | undefined = await this.postJsonText(client,
      AgreeParams.PATH, params, response, AgreeParams.HOST, headers);

    if (text === undefined) {
      /*
       * 诊断日志必须在判定之后：此处 ok 必然是 false。日志要反映最终状态，否则比没有更误导。
       */
      hilog.info(0x0000, 'TiebaApi',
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
          const agree: Record<string, string> = agreeRaw as Record<string, string>;
          response.agreeScore = typeof agree['score'] === 'string' ? agree['score'] : '';
          response.isFirstAgree = typeof agree['is_first_agree'] === 'string' ? agree['is_first_agree'] : '';
        }
      }
    } catch (_) { /* 解析失败不阻塞：沿用空串，后续靠确认读回调回服务端状态 */ }

    hilog.info(0x0000, 'TiebaApi',
      'agree result: path=/c/c/agree/opAgree agree_type=2 op_type=%{public}s obj_type=%{public}s'
        + ' identity[%{public}s] responded=true ok=true bodyBytes=%{public}s'
        + ' agreeScore=%{public}s isFirstAgree=%{public}s',
      agree ? '0' : '1', objTypeText, identityText, String(text.length),
      response.agreeScore, response.isFirstAgree);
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
    const deviceError: string = TiebaApi.checkDevice(device);
    if (deviceError.length > 0) {
      response.failLocal(deviceError);
      return response;
    }

    const client: HttpClient = TiebaApi.requestClient(`bdtb for Android ${device.clientVersion}`);
    const params: SignParam[] = StoreParams.buildAdd(device, session, tid, pid);
    const text: string | undefined = await this.postJsonText(client, StoreParams.ADD_PATH, params, response);
    // postJsonText 只负责标记失败；拿到响应文本就是成功，必须显式置 ok=true，否则会出现"服务端已收藏、客户端报失败"。
    if (text !== undefined) {
      response.ok = true;
    }
    hilog.info(0x0000, 'TiebaApi',
      'store result: path=%{public}s op=add tid=%{public}d pid=%{public}d'
        + ' responded=%{public}s ok=%{public}s errorCode=%{public}s errorMsg=%{public}s',
      StoreParams.ADD_PATH, tid, pid, String(text !== undefined), String(response.ok),
      String(response.errorCode), response.errorMessage);
    return response;
  }

  async removeStoreThread(device: TiebaDevice, session: TiebaSession,
    tid: number): Promise<StoreOpResponse> {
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
    const deviceError: string = TiebaApi.checkDevice(device);
    if (deviceError.length > 0) {
      response.failLocal(deviceError);
      return response;
    }

    const uid: number = await this.accountUid(session);
    const client: HttpClient = TiebaApi.requestClient(`bdtb for Android ${device.clientVersion}`);
    const params: SignParam[] = StoreParams.buildRemove(device, session, tid, uid);
    const text: string | undefined = await this.postJsonText(client, StoreParams.RM_PATH, params, response);
    // 同 addstore：拿到响应文本即成功（postJsonText 已标记失败），必须显式置 ok
    if (text !== undefined) {
      response.ok = true;
    }
    hilog.info(0x0000, 'TiebaApi',
      'store result: path=%{public}s op=rm tid=%{public}d uid=%{public}s'
        + ' responded=%{public}s ok=%{public}s errorCode=%{public}s errorMsg=%{public}s',
      StoreParams.RM_PATH, tid, uid > 0 ? 'resolved' : '0(fallback)',
      String(text !== undefined), String(response.ok),
      String(response.errorCode), response.errorMessage);
    return response;
  }

  async fetchAllMeme(device: TiebaDevice, session: TiebaSession): Promise<MemeEmojiResponse> {
    const response: MemeEmojiResponse = new MemeEmojiResponse();
    if (!session.hasBduss()) {
      response.failLocal('需要登录后才能看到收藏表情');
      return response;
    }
    if (session.tbs.length === 0) {
      response.failLocal('缺少 tbs，无法拉取收藏表情');
      return response;
    }
    const deviceError: string = TiebaApi.checkDevice(device);
    if (deviceError.length > 0) {
      response.failLocal(deviceError);
      return response;
    }
    const client: HttpClient = TiebaApi.requestClient(`bdtb for Android ${device.clientVersion}`);
    const params: SignParam[] = MemeEmojiParams.buildAll(device, session);
    const text: string | undefined = await this.postJsonText(client,
      MemeEmojiParams.ALL_PATH, params, response);
    if (text !== undefined) {
      response.ok = true;
      try {
        response.data = MemeEmojiData.fromEnvelope(JSON.parse(text) as Record<string, Object>);
      } catch (err) {
        response.ok = false;
        response.failLocal(`收藏表情响应解析失败：${(err as Error).message}`);
      }
    }
    hilog.info(0x0000, 'TiebaApi',
      'meme result: path=%{public}s responded=%{public}s ok=%{public}s'
        + ' pics=%{public}d diy=%{public}d errorCode=%{public}s errorMsg=%{public}s',
      MemeEmojiParams.ALL_PATH, String(text !== undefined), String(response.ok),
      response.data.pics.length, response.data.diyPics.length,
      String(response.errorCode), response.errorMessage);
    return response;
  }

  /**
   * 收藏表情全量推送（`POST /c/e/meme/collect`），协议见 `MemeEmojiParams`。
   *
   * 全量语义：调用方必须给完整目标态，不得用面板过滤后的列表；写前核对云端完整列表、写后读回确认，
   * 未知写结果不自动重试。
   */
  async pushMemeCollect(device: TiebaDevice, session: TiebaSession, pics: string,
    picUpdateTimeMs: number): Promise<MemeCollectResponse> {
    const response: MemeCollectResponse = new MemeCollectResponse();
    if (!session.hasBduss()) {
      response.failLocal('需要登录后才能管理收藏表情');
      return response;
    }
    if (session.tbs.length === 0) {
      response.failLocal('缺少 tbs，无法提交收藏表情');
      return response;
    }
    const deviceError: string = TiebaApi.checkDevice(device);
    if (deviceError.length > 0) {
      response.failLocal(deviceError);
      return response;
    }
    if (pics.length === 0) {
      response.failLocal('pics 为空串：全量推送要么给 JSON 数组、要么给 all_delete');
      return response;
    }
    const client: HttpClient = TiebaApi.requestClient(`bdtb for Android ${device.clientVersion}`);
    const params: SignParam[] = MemeEmojiParams.buildCollect(device, session, pics, picUpdateTimeMs);
    const text: string | undefined = await this.postJsonText(client,
      MemeEmojiParams.COLLECT_PATH, params, response);

    if (text !== undefined) {
      const raw: Record<string, Object> = JSON.parse(text) as Record<string, Object>;
      if (raw['error_code'] === 0 || raw['error_code'] === '0') { response.ok = true; }
      else { response.failLocal('收藏同步响应缺少明确成功结果'); }
    }
    hilog.info(0x0000, 'TiebaApi',
      'meme result: path=%{public}s op=collect picsLen=%{public}d'
        + ' responded=%{public}s ok=%{public}s errorCode=%{public}s errorMsg=%{public}s',
      MemeEmojiParams.COLLECT_PATH, pics.length, String(text !== undefined), String(response.ok),
      String(response.errorCode), response.errorMessage);
    return response;
  }

  /** 发表回复或楼层评论，使用 protobuf /c/c/post/add?cmd=309731。 */
  async replyToThread(device: TiebaDevice, session: TiebaSession, tid: number, fid: number,
    forumName: string, content: string, target?: AddPostTarget, withTail?: boolean): Promise<ReplyResponse> {
    const response: ReplyResponse = new ReplyResponse();
    const text: string = content.trim();
    if (withTail !== undefined && typeof withTail !== 'boolean') {
      response.failLocal('小尾巴附加选项无效'); return response;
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
    const check: string = TiebaApi.checkDevice(device);
    if (check.length > 0) {
      response.failLocal(check);
      return response;
    }

    const client: HttpClient = TiebaApi.requestClient(`bdtb for Android ${device.clientVersion}`);
    const body: Uint8Array = AddPostParams.wrapMultipart(
      AddPostParams.buildRequest(text, String(fid), forumName, String(tid), device, session, target, undefined, withTail));
    const transport: HttpResult = await client.postBinary(
      AddPostParams.url(TiebaHost.APP), body, AddPostParams.headers(session));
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
      // 逐个字段从服务端来，缺 error 段时 errorCode 是哨兵 -1，同样按失败处理
      const msg: string = parsed.errorMsg.length > 0 ? parsed.errorMsg : `服务端错误 ${parsed.errorCode}`;
      response.risk = classifyReplyRisk(parsed.errorCode, msg);
      response.failBusiness(parsed.errorCode, msg);
      hilog.warn(0x0000, 'TiebaApi',
        'reply rejected tid=%{public}d errorCode=%{public}d riskAction=%{public}d msg=%{public}s',
        tid, parsed.errorCode, response.risk.action, parsed.errorMsg);
      return response;
    }
    // 拿到 bytes 且 errorno=0 才算成功，必须显式置 ok
    response.ok = true;
    hilog.info(0x0000, 'TiebaApi',
      'reply accepted tid=%{public}d fid=%{public}d pid=%{public}d targetPid=%{public}s',
      tid, fid, parsed.pid, String(target !== undefined && target.postId.length > 0));
    return response;
  }

  /**
   * Web 表单回帖降级探测通道（POST https://tieba.baidu.com/f/commit/post/add）。
   * 当 Protobuf 通道返回不透明异常码（如 110001）时调用，用于捕获显性验证码或 wappass 跳转载荷。
   */
  async replyToThreadWebFallback(session: TiebaSession, tid: number, fid: number,
    forumName: string, content: string, target?: AddPostTarget): Promise<ReplyResponse> {
    const response: ReplyResponse = new ReplyResponse();
    if (!session.hasBduss() || session.tbs.length === 0) {
      response.failLocal('缺少登录凭据或 tbs，无法执行 Web 降级探测');
      return response;
    }
    const cookieParts: string[] = [`BDUSS=${session.bduss}`];
    if (session.stoken.length > 0) {
      cookieParts.push(`STOKEN=${session.stoken}`);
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
    const webClient: HttpClient = TiebaApi.requestClient(
      'Mozilla/5.0 (Linux; Android 16; Redmi 2510DRK44C) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36'
    );
    const transport: HttpResult = await webClient.postForm(
      `https://${TiebaHost.WEB}/f/commit/post/add`,
      pairs.join('&'),
      {
        'Cookie': cookieParts.join('; '),
        'Referer': `https://${TiebaHost.WEB}/p/${tid}`,
        'Origin': `https://${TiebaHost.WEB}`,
        'X-Requested-With': 'XMLHttpRequest'
      }
    );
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

  /**
   * 隐性风控（“仅自己可见”/吞楼）双态差分匿名回查：
   * 使用不带任何登录态凭据的独立匿名 TiebaSession，通过 Protobuf 通道精确匹配 pid。
   */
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

    // 主回复楼层：优先倒序查最新页，再以正序尾页兜底，避免前方楼层被吞导致页码顺延误报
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

  /**
   * 发表主题帖，走 form 通道 `POST /c/c/thread/add`（与回复的 protobuf addPost 是两条链路，见 `AddThreadParams`）。
   *
   * 拿到响应体且结果码为 0 才算受理，解析不出结果码按失败；响应带 tid 时回填给调用方跳转。
   */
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
    const check: string = TiebaApi.checkDevice(device);
    if (check.length > 0) {
      response.failLocal(check);
      return response;
    }

    const client: HttpClient = TiebaApi.requestClient(`bdtb for Android ${device.clientVersion}`);
    const params: SignParam[] = AddThreadParams.build(device, session, trimmedTitle, trimmedContent,
      fid, forum, nickname.trim(), topicId, isHide, contentStatement, tabId, tabName);
    // 与关注、点赞同一条通道：form + APP 盐签名，BDUSS/STOKEN/tbs 由公共参数进 body。
    // 免签 web 表单会回 110001（见 AddThreadParams 注释），不要回退。
    const text: string | undefined = await this.postJsonText(client, AddThreadParams.PATH, params, response);
    if (text === undefined) {
      hilog.warn(0x0000, 'TiebaApi', 'thread add not accepted fid=%{public}d tabId=%{public}d code=%{public}d local=%{public}s',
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
      // 服务端文案对定位「参数校验失败」有用，且不含凭证；一并落到 hilog，界面只给一行。
      hilog.warn(0x0000, 'TiebaApi', 'thread add rejected fid=%{public}d tabId=%{public}d code=%{public}d msg=%{public}s',
        fid, tabId, parsed.code, parsed.message);
      return response;
    }
    // 拿到响应体且结果码为 0 才算受理；必须显式置位
    response.ok = true;
    hilog.info(0x0000, 'TiebaApi',
      'thread add accepted fid=%{public}d tabId=%{public}d titleLen=%{public}d contentLen=%{public}d tidKnown=%{public}s',
      fid, tabId, trimmedTitle.length, trimmedContent.length, String(parsed.tid > 0));
    return response;
  }

  /** 提交帖子投票，协议为 protobuf POST /c/c/post/addPollPost?cmd=309006。 */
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
    const check: string = TiebaApi.checkDevice(device);
    if (check.length > 0) {
      response.failLocal(check);
      return response;
    }
    const client: HttpClient = TiebaApi.requestClient(`bdtb for Android ${device.clientVersion}`);
    const body: Uint8Array = AddPollPostParams.build(device, session, tid, forumId, optionIds);
    const transport: HttpResult = await client.postBinary(
      AddPollPostParams.url(), body, SelfProfileParams.headers(session));
    if (!transport.ok) {
      response.transportError = transport.error;
      return response;
    }
    const outcome: PollVoteOutcome = parsePollVoteBytes(transport.bytes);
    if (!outcome.accepted()) {
      response.failBusiness(outcome.errorCode,
        outcome.errorMsg.length > 0 ? outcome.errorMsg : `投票失败（错误码 ${outcome.errorCode}）`);
      return response;
    }
    response.ok = true;
    return response;
  }
}
