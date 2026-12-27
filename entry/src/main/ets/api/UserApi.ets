/**
 * 用户、鉴权与账号设置域接口（Protobuf / App Form / App Multipart / Web PC）。
 *
 * 覆盖：tbs 校验、json_userinfo/passport、本人与公开资料、用户发帖与回复、我的点赞、
 * 关注/取关/移粉、拉黑范围、头像上传、小尾巴管理、隐私标记/账号隐私/消息设置/水印/官方消息开关。
 */
import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  AccountPrivacy, AccountPrivacyField, parseAccountPrivacy, validAccountPrivacy
} from '../model/AccountPrivacy';
import { AuthorBlockScope, parseAuthorBlock } from '../model/AuthorBlock';
import {
  AvatarUploadInput, avatarUploadEnvelopeShape, avatarUploadInputError, parseAvatarUpload
} from '../model/AvatarUpload';
import { FollowKind, parseFollowWrite } from '../model/FollowOperation';
import { parseImageWatermark } from '../model/ImageWatermark';
import { MessageSettingField, parseMessageSettings, validMessageSetting } from '../model/MessageSettings';
import { UserPostItem, expandUserReplies, parseUserPostErrorno, parseUserPostProto } from '../model/MyContent';
import {
  LIKED_ERROR_AUTH, LIKED_ERROR_PARSE, MyLikedPage, MyLikedQueryParam, MyLikedThread,
  myLikedQueryParams, parseMyLikedPage
} from '../model/MyLikedThreads';
import { OfficialMessageSettings, parseOfficialMessages } from '../model/OfficialMessages';
import {
  PrivacyMarkField, PrivacyMarks, parsePrivacyMarks, privacyWriteConfirmed, validPrivacyMark
} from '../model/PrivacyMarks';
import { TailChange, TailList, parseTailWrite, parseTails, tailChangeError } from '../model/Tails';
import {
  UserProfileInfo, mergeProfile, parseProtoErrorno, parseSelfProfileProto, parseUserInfo
} from '../model/UserProfile';
import { HttpClient, HttpResult } from '../net/HttpClient';
import {
  AccountPrivacyParams, AuthorBlockParams, AvatarUploadParams, FollowParams, ImageWatermarkParams,
  MessageSettingsParams, OfficialMessagesParams, PrivacyMarksParams, RemoveFanParams, SelfProfileParams,
  TailsParams, TiebaCommonParams, TiebaDevice, TiebaHost, TiebaSession, TiebaVersion, UserPostParams
} from '../net/TiebaParams';
import { avatarTracePhase, avatarUptimeMs } from '../utils/AvatarTrace';
import { SignParam } from '../utils/CryptoUtil';
import { decodeUtf8 } from '../utils/TextCodec';
import { ApiResult } from './ApiResult';
import {
  AccountPrivacyResponse, AuthorBlockResponse, AvatarUploadResponse, ImageWatermarkResponse,
  MessageSettingsResponse, OfficialMessagesResponse, PrivacyMarksResponse, PublicProfileResponse,
  TailWriteResponse, TailsResponse, TbsResponse, UserPostsResponse
} from './ApiResponses';
import { ApiEnvelope, ERROR_OK, TiebaProtocol, WebRequestOptions } from './TiebaProtocol';

export {
  ApiResult, AccountPrivacyResponse, AuthorBlockResponse, AvatarUploadResponse, ImageWatermarkResponse,
  MessageSettingsResponse, OfficialMessagesResponse, PrivacyMarksResponse, PublicProfileResponse,
  TailWriteResponse, TailsResponse, TbsResponse, UserPostsResponse
};

const USERINFO_URL: string = 'https://tieba.baidu.com/f/user/json_userinfo';
const PASSPORT_INFO_URL: string = 'https://passport.baidu.com/v3/api/user/info';
const MY_LIKED_URL: string = 'https://tieba.baidu.com/c/u/feed/userAgree_pc';
const MY_LIKED_REFERER: string = 'https://tieba.baidu.com/home/main';

interface TbsEnvelope {
  error_code?: number | string;
  error_msg?: string;
  anti?: LoginAnti;
  user?: LoginUser;
}
interface LoginAnti { tbs?: string; }
interface LoginUser { id?: number | string; }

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

export class MyLikedResult extends ApiResult {
  items: MyLikedThread[] = [];
  hasMore: boolean = false;
}

/** 进程级账号 uid 缓存，切号由 `resetUidCache()` 统一作废。 */
let sharedCachedUid: number = 0;

export class UserApi {
  resetUidCache(): void {
    sharedCachedUid = 0;
  }

  async accountUid(session: TiebaSession): Promise<number> {
    if (sharedCachedUid > 0) {
      return sharedCachedUid;
    }
    if (!session.hasBduss()) {
      return 0;
    }
    const opts: WebRequestOptions = new WebRequestOptions();
    opts.session = session;
    try {
      const res: HttpResult = await TiebaProtocol.getWeb(USERINFO_URL, opts);
      if (!res.ok) {
        hilog.warn(0x0000, 'UserApi', 'account uid: userinfo not ok (code=%{public}d)', res.code);
        return 0;
      }
      const safe: number = parseUserInfo(decodeUtf8(res.bytes)).uid;
      if (safe > 0) {
        sharedCachedUid = safe;
      }
      hilog.info(0x0000, 'UserApi', 'account uid resolved: %{public}s',
        safe > 0 ? 'yes' : 'no (falls back to 0)');
      return safe;
    } catch (err) {
      const e: Error = err as Error;
      hilog.warn(0x0000, 'UserApi', 'account uid fetch failed: %{public}s', e.message);
      return 0;
    }
  }

  /** 用裸 BDUSS 校验并取 `anti.tbs`（HTTPS APP `/c/s/login`）；不把待校验凭据写进当前会话。 */
  async fetchTbsWithBduss(bduss: string): Promise<TbsResponse> {
    const response: TbsResponse = new TbsResponse();
    if (bduss.length === 0) {
      response.failLocal('缺少 BDUSS');
      return response;
    }
    const version: string = TiebaVersion.LATEST;
    const signed: SignParam[] = await TiebaProtocol.signAppParams([
      new SignParam('_client_version', version),
      new SignParam('bdusstoken', bduss)
    ]);
    const client: HttpClient = TiebaProtocol.appClient(undefined, version);
    const transport: HttpResult = await client.postForm(
      `https://${TiebaHost.APP}/c/s/login`, TiebaCommonParams.encodeForm(signed));
    if (!transport.ok) {
      response.transportError = transport.error;
      return response;
    }
    try {
      const parsed: TbsEnvelope = JSON.parse(decodeUtf8(transport.bytes)) as TbsEnvelope;
      if (parsed === null || parsed.error_code === undefined ||
        !/^[0-9]+$/.test(String(parsed.error_code))) {
        response.failLocal('登录校验响应缺少有效状态码');
        return response;
      }
      const code: number = Number(parsed.error_code);
      if (code !== ERROR_OK) {
        response.failBusiness(code, parsed.error_msg ?? '登录校验失败');
        return response;
      }
      const uid: string = String(parsed.user?.id ?? '');
      const tbs: string = parsed.anti?.tbs ?? '';
      if (!/^[1-9][0-9]*$/.test(uid) || typeof tbs !== 'string' || tbs.length === 0) {
        response.failLocal('登录校验响应缺少账号或 tbs');
        return response;
      }
      response.ok = true;
      response.isLogin = true;
      response.tbs = tbs;
    } catch (_) {
      response.failLocal('登录校验响应无法解析');
    }
    return response;
  }

  /** 当前账号的昵称、头像与 uid 来自 `/f/user/json_userinfo`；社交资料由 `fetchSelfProfile` 单独读取。 */
  async fetchUserInfo(session: TiebaSession): Promise<UserProfileInfo> {
    if (session.bduss.length === 0) {
      return new UserProfileInfo();
    }
    const opts: WebRequestOptions = new WebRequestOptions();
    opts.session = session;
    try {
      const res: HttpResult = await TiebaProtocol.getWeb(USERINFO_URL, opts);
      if (!res.ok) {
        hilog.warn(0x0000, 'UserApi', 'json_userinfo not ok: code=%{public}d', res.code);
        return new UserProfileInfo();
      }
      const info: UserProfileInfo = parseUserInfo(decodeUtf8(res.bytes));
      if (info.nickName.length === 0 || info.portrait.length === 0) {
        await this.tryPassportApi(session, info);
      }
      hilog.info(0x0000, 'UserApi',
        'json_userinfo: uid=%{public}s nick=%{public}s portrait=%{public}s',
        info.uid > 0 ? 'yes' : 'no',
        info.nickName.length > 0 ? 'yes' : 'no',
        info.portrait.length > 0 ? 'yes' : 'no');
      return info;
    } catch (err) {
      const e: Error = err as Error;
      hilog.warn(0x0000, 'UserApi', 'json_userinfo failed: %{public}s', e.message);
      return new UserProfileInfo();
    }
  }

  private async tryPassportApi(session: TiebaSession, profile: UserProfileInfo): Promise<void> {
    const opts: WebRequestOptions = new WebRequestOptions();
    opts.session = session;
    try {
      const res: HttpResult = await TiebaProtocol.getWeb(PASSPORT_INFO_URL, opts);
      if (!res.ok) {
        hilog.info(0x0000, 'UserApi', 'passport api: not ok (code=%{public}d)', res.code);
        return;
      }
      const raw: string = decodeUtf8(res.bytes);
      if (raw.length === 0) {
        return;
      }
      const parsed: PassportInfo = JSON.parse(raw) as PassportInfo;
      if (parsed.errorCode !== 0 || parsed.data === undefined) {
        hilog.info(0x0000, 'UserApi', 'passport api: errorCode=%{public}d', parsed.errorCode);
        return;
      }
      if (profile.nickName.length === 0) {
        profile.nickName = parsed.data.displayName ?? parsed.data.uname ?? '';
      }
      if (profile.portrait.length === 0 && (parsed.data.portrait ?? '').length > 0) {
        const fullUrl: string = parsed.data.portrait ?? '';
        const lastSlash: number = fullUrl.lastIndexOf('/');
        profile.portrait = lastSlash >= 0 ? fullUrl.substring(lastSlash + 1) : fullUrl;
      }
      const puid: number = parsed.data.uid ?? 0;
      if (profile.uid === 0 && puid > 0) {
        profile.uid = puid;
      }
      hilog.info(0x0000, 'UserApi', 'passport api: resolved nick=%{public}s portrait=%{public}s',
        profile.nickName.length > 0 ? 'yes' : 'no',
        profile.portrait.length > 0 ? 'yes' : 'no');
    } catch (err) {
      hilog.warn(0x0000, 'UserApi', 'passport api fetch failed: %{public}s', (err as Error).message);
    }
  }

  /** 读取当前账号的社交资料（关注、粉丝、等级、成长经验、关注贴吧），走 multipart protobuf（cmd=303012）。 */
  async fetchSelfProfile(session: TiebaSession, device: TiebaDevice,
    portrait: string = '', knownUid: number = 0): Promise<UserProfileInfo | undefined> {
    if (session.bduss.length === 0) {
      return undefined;
    }
    const check: string = TiebaProtocol.checkDevice(device);
    if (check.length > 0) {
      hilog.warn(0x0000, 'UserApi', 'self profile skipped: %{public}s', check);
      return undefined;
    }
    if (knownUid > 0) {
      const rich: UserProfileInfo | undefined = await this.postSelfProfile(
        session, device, SelfProfileParams.buildByUid(knownUid, device, session));
      if (rich !== undefined) {
        return rich;
      }
      hilog.warn(0x0000, 'UserApi', 'self profile(uid) failed, fallback to portrait');
    }
    if (portrait.length === 0) {
      hilog.warn(0x0000, 'UserApi', 'self profile skipped: portrait unavailable');
      return undefined;
    }
    const basic: UserProfileInfo | undefined = await this.postSelfProfile(
      session, device, SelfProfileParams.buildRequest(portrait, device, session));
    if (basic === undefined || basic.uid <= 0) {
      return basic;
    }
    const rich: UserProfileInfo | undefined = await this.postSelfProfile(
      session, device, SelfProfileParams.buildByUid(basic.uid, device, session));
    if (rich === undefined) {
      return basic;
    }
    return mergeProfile(basic, rich);
  }

  private async postSelfProfile(session: TiebaSession, device: TiebaDevice,
    pb: Uint8Array): Promise<UserProfileInfo | undefined> {
    const body: Uint8Array = SelfProfileParams.wrapMultipart(pb);
    const transport: HttpResult = await TiebaProtocol.postProtobufRaw(
      device, session, SelfProfileParams.url(TiebaHost.APP), body);
    if (!transport.ok) {
      hilog.warn(0x0000, 'UserApi', 'self profile transport failed: %{public}s', transport.error);
      return undefined;
    }
    const errorno: number = parseProtoErrorno(transport.bytes);
    if (errorno !== 0) {
      hilog.warn(0x0000, 'UserApi', 'self profile errorno=%{public}d', errorno);
      return undefined;
    }
    const info: UserProfileInfo = parseSelfProfileProto(transport.bytes);
    hilog.info(0x0000, 'UserApi',
      'self profile(pb): concern=%{public}d fans=%{public}d level=%{public}d'
        + ' score=%{public}d target=%{public}d likeForum=%{public}d thread=%{public}d post=%{public}d',
      info.concernNum, info.fansNum, info.levelId,
      info.levelScore, info.levelTargetScore, info.likeForumNum, info.threadNum, info.postNum);
    return info;
  }

  async fetchPublicProfile(device: TiebaDevice, session: TiebaSession, uid: number,
    portrait: string, page: number = 1): Promise<PublicProfileResponse> {
    const response: PublicProfileResponse = new PublicProfileResponse();
    if ((!Number.isSafeInteger(uid) || uid <= 0) && portrait.length === 0) {
      response.failLocal('未取得用户身份');
      return response;
    }
    const check: string = TiebaProtocol.checkDevice(device);
    if (TiebaProtocol.failOnCheck(check, response)) {
      return response;
    }
    const body: Uint8Array = SelfProfileParams.wrapMultipart(
      SelfProfileParams.buildForUser(uid, portrait, device, page));
    const bytes: Uint8Array | undefined = await TiebaProtocol.postProtobuf(
      device, session, SelfProfileParams.url(TiebaHost.APP), body, response);
    if (bytes === undefined) {
      return response;
    }
    const code: number = parseProtoErrorno(bytes);
    if (code !== 0) {
      response.failBusiness(code, '无法读取用户资料');
      return response;
    }
    const data: UserProfileInfo = parseSelfProfileProto(bytes);
    if (!data.hasAny()) {
      response.failLocal('用户资料为空或格式无效');
      return response;
    }
    response.ok = true;
    response.data = data;
    return response;
  }

  /** 我的回复 / 我的主题（pb `POST /c/u/feed/userpost?cmd=303002`）：`isThread` 0 = 回复、1 = 主题。 */
  async fetchUserPosts(device: TiebaDevice, session: TiebaSession, uid: number,
    isThread: number, page: number, pageSize: number): Promise<UserPostsResponse> {
    if (!session.hasBduss()) {
      const response: UserPostsResponse = new UserPostsResponse();
      response.failLocal('未登录，无法获取帖子列表');
      return response;
    }
    return this.fetchPublicUserPosts(device, session, uid, isThread, page, pageSize);
  }

  /** 他人主页的公开帖子；登录会话可选，服务端隐私/权限拒绝仍按业务失败处理。 */
  async fetchPublicUserPosts(device: TiebaDevice, session: TiebaSession, uid: number,
    isThread: number, page: number, pageSize: number): Promise<UserPostsResponse> {
    const response: UserPostsResponse = new UserPostsResponse();
    if (!Number.isSafeInteger(uid) || uid <= 0 || page < 1 || pageSize < 1) {
      response.failLocal('用户帖子参数无效');
      return response;
    }
    const check: string = TiebaProtocol.checkDevice(device);
    if (TiebaProtocol.failOnCheck(check, response)) {
      return response;
    }
    const body: Uint8Array = UserPostParams.wrapMultipart(
      UserPostParams.buildRequest(uid, isThread, page, pageSize, device, session));
    const bytes: Uint8Array | undefined = await TiebaProtocol.postProtobuf(
      device, session, UserPostParams.url(TiebaHost.APP), body, response);
    if (bytes === undefined) {
      return response;
    }
    const errorno: number = parseUserPostErrorno(bytes);
    if (errorno !== 0) {
      response.failBusiness(errorno, `服务端错误 ${errorno}`);
      hilog.warn(0x0000, 'UserApi', 'userpost errorno=%{public}d isThread=%{public}d', errorno, isThread);
      return response;
    }
    response.ok = true;
    const groups: UserPostItem[] = parseUserPostProto(bytes);
    response.hasMore = groups.length > 0;
    response.data = isThread === 0 ? expandUserReplies(groups) : groups;
    return response;
  }

  /** 「我赞过的」一页（PC 网页端点 `userAgree_pc`，只读）。tab：0 全部 / 1 主贴 / 2 回贴。 */
  async fetchMyLikedThreads(session: TiebaSession, tab: number, pn: number): Promise<MyLikedResult> {
    const out: MyLikedResult = new MyLikedResult();
    if (!session.hasBduss()) {
      out.failBusiness(LIKED_ERROR_AUTH, '未登录，无法读取点赞记录');
      return out;
    }
    if (!Number.isInteger(tab) || tab < 0 || tab > 2) {
      out.failLocal('点赞筛选无效');
      return out;
    }
    if (!Number.isInteger(pn) || pn < 1) {
      out.failLocal('分页页码无效');
      return out;
    }
    const declared: MyLikedQueryParam[] = myLikedQueryParams(tab, pn);
    const signParams: SignParam[] = declared.map((param: MyLikedQueryParam): SignParam =>
      new SignParam(param.key, param.value));
    const opts: WebRequestOptions = new WebRequestOptions();
    opts.useDesktopUa = true;
    opts.session = session;
    opts.extraHeaders = { 'Referer': MY_LIKED_REFERER, 'X-Requested-With': 'XMLHttpRequest' };
    const transport: HttpResult = await TiebaProtocol.getPcSigned(MY_LIKED_URL, signParams, opts);
    if (!transport.ok) {
      out.transportError = transport.error;
      return out;
    }
    const page: MyLikedPage = parseMyLikedPage(decodeUtf8(transport.bytes));
    if (!page.ok) {
      if (page.errorCode === LIKED_ERROR_AUTH) {
        out.failBusiness(LIKED_ERROR_AUTH, page.errorMessage);
      } else if (page.errorCode === LIKED_ERROR_PARSE) {
        out.failLocal(page.errorMessage);
      } else {
        out.failBusiness(page.errorCode, page.errorMessage);
      }
      return out;
    }
    out.items = page.items;
    out.hasMore = page.hasMore;
    out.ok = true;
    return out;
  }

  /** 客户端关注写接口（用户或贴吧）。 */
  async setFollow(device: TiebaDevice, session: TiebaSession, kind: FollowKind,
    id: number, portrait: string, following: boolean): Promise<ApiResult> {
    const result: ApiResult = new ApiResult();
    if (!session.hasBduss() || session.tbs.length === 0) {
      result.failLocal('需要登录并取得有效验证信息');
      return result;
    }
    if ((kind === 'forum' && (!Number.isSafeInteger(id) || id <= 0))
      || (kind === 'user' && !/^[A-Za-z0-9_.-]+$/.test(portrait))) {
      result.failLocal('关注对象身份无效');
      return result;
    }
    const check: string = TiebaProtocol.checkDevice(device);
    if (TiebaProtocol.failOnCheck(check, result)) {
      return result;
    }
    const text: string | undefined = await TiebaProtocol.postSignedFormText(
      device, FollowParams.path(kind, following),
      FollowParams.build(device, session, kind, id, portrait), result);
    if (text === undefined) {
      return result;
    }
    const parsed = parseFollowWrite(text);
    if (parsed.code !== 0) {
      result.failBusiness(parsed.code, parsed.message || '关注操作失败');
      return result;
    }
    result.ok = true;
    return result;
  }

  /** 用户确认后的单个粉丝移除，只有明确业务成功才报告完成。 */
  async removeFan(device: TiebaDevice, session: TiebaSession, uid: number): Promise<ApiResult> {
    const response: ApiResult = new ApiResult();
    const check: string = TiebaProtocol.checkDevice(device);
    const params: SignParam[] = RemoveFanParams.build(device, session, uid);
    if (check.length > 0 || params.length === 0) {
      response.failLocal(check || '移除粉丝参数或登录状态无效');
      return response;
    }
    const text: string | undefined = await TiebaProtocol.postSignedFormText(
      device, RemoveFanParams.PATH, params, response);
    if (text === undefined) {
      return response;
    }
    const parsed = parseFollowWrite(text);
    if (parsed.code === -1) {
      response.failLocal('移除粉丝响应未确认');
      return response;
    }
    if (parsed.code !== 0) {
      response.failBusiness(parsed.code, parsed.message || '移除粉丝失败');
      return response;
    }
    response.ok = true;
    return response;
  }

  /** 官方 protobuf 拉黑接口（309697 写 / 309698 读）。 */
  async authorBlock(device: TiebaDevice, session: TiebaSession, uid: number,
    blocked?: boolean): Promise<AuthorBlockResponse> {
    const response: AuthorBlockResponse = new AuthorBlockResponse();
    if (!session.hasBduss() || (blocked !== undefined && session.tbs.length === 0)) {
      response.failLocal('需要登录并取得有效验证信息');
      return response;
    }
    if (!Number.isSafeInteger(uid) || uid <= 0) {
      response.failLocal('作者身份无效');
      return response;
    }
    const check: string = TiebaProtocol.checkDevice(device);
    if (TiebaProtocol.failOnCheck(check, response)) {
      return response;
    }
    const bytes: Uint8Array | undefined = await TiebaProtocol.postProtobuf(
      device, session, AuthorBlockParams.url(blocked !== undefined),
      AuthorBlockParams.build(device, session, uid, blocked), response);
    if (bytes === undefined) {
      return response;
    }
    response.result = parseAuthorBlock(bytes, blocked === undefined);
    if (response.result.code !== 0) {
      response.failBusiness(response.result.code, response.result.message || '拉黑状态请求失败');
      return response;
    }
    response.ok = true;
    return response;
  }

  /** 按关注/互动/私信三项分别设置单用户拉黑范围（309697）。 */
  async setAuthorBlockScope(device: TiebaDevice, session: TiebaSession, uid: number,
    scope: AuthorBlockScope): Promise<AuthorBlockResponse> {
    const response: AuthorBlockResponse = new AuthorBlockResponse();
    if (!session.hasBduss() || session.tbs.length === 0) {
      response.failLocal('需要登录并取得有效验证信息');
      return response;
    }
    if (!Number.isSafeInteger(uid) || uid <= 0) {
      response.failLocal('用户身份无效');
      return response;
    }
    const check: string = TiebaProtocol.checkDevice(device);
    if (TiebaProtocol.failOnCheck(check, response)) {
      return response;
    }
    const bytes: Uint8Array | undefined = await TiebaProtocol.postProtobuf(
      device, session, AuthorBlockParams.url(true),
      AuthorBlockParams.buildScope(device, session, uid, scope), response);
    if (bytes === undefined) {
      return response;
    }
    response.result = parseAuthorBlock(bytes, false);
    if (response.result.code !== 0) {
      response.failBusiness(response.result.code, response.result.message || '拉黑范围设置失败');
      return response;
    }
    response.ok = true;
    return response;
  }

  /** 头像上传；`accepted` 只表示服务端已接收，不等于资料已更新。 */
  async uploadAvatar(device: TiebaDevice, session: TiebaSession, input: AvatarUploadInput,
    traceId: number = 0): Promise<AvatarUploadResponse> {
    const response: AvatarUploadResponse = new AvatarUploadResponse();
    if (!session.hasBduss()) {
      response.failLocal('登录后才能修改头像');
      return response;
    }
    const check: string = TiebaProtocol.checkDevice(device);
    const invalid: string = avatarUploadInputError(input);
    if (check.length > 0 || invalid.length > 0) {
      response.failLocal(check.length > 0 ? check : invalid);
      return response;
    }
    const bytes: Uint8Array = input.bytes.slice();
    const params: SignParam[] = AvatarUploadParams.build(device, session);
    const signed: SignParam[] = await TiebaProtocol.signAppParams(params, true);
    const body: Uint8Array = AvatarUploadParams.multipart(signed, bytes);
    if (body.length === 0) {
      response.failLocal('头像内容与请求边界冲突');
      return response;
    }
    const client: HttpClient = TiebaProtocol.appClient(device);
    const startedMs: number = avatarUptimeMs();
    const transport: HttpResult = await client.postBinary(
      `https://${TiebaHost.APP}${AvatarUploadParams.PATH}`, body,
      { 'Content-Type': `multipart/form-data; boundary=${AvatarUploadParams.BOUNDARY}` });
    avatarTracePhase('upload-transport', traceId, startedMs,
      `ok=${transport.ok} code=${transport.code} body=${body.length} image=${bytes.length}`);
    if (!transport.ok) {
      response.transportError = transport.error;
      return response;
    }
    if (transport.code !== 200) {
      response.failLocal('头像上传HTTP结果未确认');
      return response;
    }
    const rawBody: string = decodeUtf8(transport.bytes);
    response.data = parseAvatarUpload(rawBody);
    const message: string = response.data.message.length > 80
      ? response.data.message.substring(0, 80) : response.data.message;
    avatarTracePhase('upload-parse', traceId, startedMs,
      `code=${response.data.code} pending=${response.data.pendingReview()} len=${transport.bytes.length}`
        + ` msg=${message} ${avatarUploadEnvelopeShape(rawBody)}`);
    if (response.data.code === -1) {
      response.failLocal(response.data.message);
      return response;
    }
    if (!response.data.received()) {
      response.failBusiness(response.data.code, response.data.message);
      return response;
    }
    response.ok = true;
    return response;
  }

  async fetchTails(device: TiebaDevice, session: TiebaSession): Promise<TailsResponse> {
    const response: TailsResponse = new TailsResponse();
    if (!session.hasBduss()) {
      response.failLocal('登录后才能读取小尾巴');
      return response;
    }
    const check: string = TiebaProtocol.checkDevice(device);
    if (TiebaProtocol.failOnCheck(check, response)) {
      return response;
    }
    const bytes: Uint8Array | undefined = await TiebaProtocol.postProtobuf(
      device, session, TailsParams.url(), TailsParams.build(device, session), response);
    if (bytes === undefined) {
      return response;
    }
    const data: TailList = parseTails(bytes);
    if (data.code !== 0) {
      response.failBusiness(data.code, data.message || '小尾巴读取失败');
      return response;
    }
    response.data = data;
    response.ok = true;
    return response;
  }

  async addTail(device: TiebaDevice, session: TiebaSession, content: string, fontColor: string,
    fontKeyName: string): Promise<TailWriteResponse> {
    const change: TailChange = new TailChange();
    change.content = content;
    change.fontColor = fontColor;
    change.fontKeyName = fontKeyName;
    return this.submitTailChange(device, session, change);
  }

  async updateTail(device: TiebaDevice, session: TiebaSession, id: number, content: string,
    fontColor: string, fontKeyName: string): Promise<TailWriteResponse> {
    const change: TailChange = new TailChange();
    change.action = 'update';
    change.id = id;
    change.content = content;
    change.fontColor = fontColor;
    change.fontKeyName = fontKeyName;
    return this.submitTailChange(device, session, change);
  }

  async setTail(device: TiebaDevice, session: TiebaSession, id: number, type: number): Promise<TailWriteResponse> {
    const change: TailChange = new TailChange();
    change.action = 'set';
    change.id = id;
    change.type = type;
    return this.submitTailChange(device, session, change);
  }

  async deleteTail(device: TiebaDevice, session: TiebaSession, id: number): Promise<TailWriteResponse> {
    const change: TailChange = new TailChange();
    change.action = 'delete';
    change.id = id;
    return this.submitTailChange(device, session, change);
  }

  private async submitTailChange(device: TiebaDevice, session: TiebaSession,
    change: TailChange): Promise<TailWriteResponse> {
    const response: TailWriteResponse = new TailWriteResponse();
    const error: string = tailChangeError(change) || TiebaProtocol.checkDevice(device);
    if (error.length > 0) {
      response.failLocal(error);
      return response;
    }
    if (!session.hasBduss() || session.tbs.length === 0) {
      response.failLocal('登录状态未准备好，无法修改小尾巴');
      return response;
    }
    const bytes: Uint8Array | undefined = await TiebaProtocol.postProtobuf(
      device, session, TailsParams.changeUrl(change.action),
      TailsParams.buildChange(device, session, change), response);
    if (bytes === undefined) {
      return response;
    }
    const result = parseTailWrite(bytes);
    if (result.code !== 0) {
      response.failBusiness(result.code, result.message || '小尾巴提交未确认');
      return response;
    }
    response.id = result.id;
    response.ok = true;
    return response;
  }

  async fetchPrivacyMarks(device: TiebaDevice, session: TiebaSession, uid: number): Promise<PrivacyMarksResponse> {
    const response: PrivacyMarksResponse = new PrivacyMarksResponse();
    if (!session.hasBduss()) {
      response.failLocal('登录后才能读取隐私标记');
      return response;
    }
    const check: string = TiebaProtocol.checkDevice(device);
    if (TiebaProtocol.failOnCheck(check, response)) {
      return response;
    }
    if (!Number.isSafeInteger(uid) || uid <= 0) {
      response.failLocal('隐私标记账号参数无效');
      return response;
    }
    const bytes: Uint8Array | undefined = await TiebaProtocol.postProtobuf(
      device, session, PrivacyMarksParams.url(), PrivacyMarksParams.build(device, session, uid), response);
    if (bytes === undefined) {
      return response;
    }
    const data: PrivacyMarks = parsePrivacyMarks(bytes);
    if (data.code !== 0) {
      response.failBusiness(data.code, data.message || '隐私标记读取失败');
      return response;
    }
    response.data = data;
    response.ok = true;
    return response;
  }

  async setPrivacyMark(device: TiebaDevice, session: TiebaSession,
    field: PrivacyMarkField, value: number): Promise<ApiResult> {
    const response: ApiResult = new ApiResult();
    if (!session.hasBduss() || session.tbs.length === 0 || !validPrivacyMark(field, value)) {
      response.failLocal('登录凭据或隐私标记值无效');
      return response;
    }
    const check: string = TiebaProtocol.checkDevice(device);
    if (TiebaProtocol.failOnCheck(check, response)) {
      return response;
    }
    const text: string | undefined = await TiebaProtocol.postSignedFormText(
      device, PrivacyMarksParams.WRITE_PATH,
      PrivacyMarksParams.buildChange(device, session, field, value), response);
    if (text === undefined) {
      return response;
    }
    response.ok = privacyWriteConfirmed(text);
    if (!response.ok) {
      response.failLocal('隐私标记提交结果未确认，请重新读取');
    }
    return response;
  }

  async fetchAccountPrivacy(device: TiebaDevice, session: TiebaSession,
    uid: number): Promise<AccountPrivacyResponse> {
    const response: AccountPrivacyResponse = new AccountPrivacyResponse();
    if (!session.hasBduss()) {
      response.failLocal('登录后才能读取隐私设置');
      return response;
    }
    const check: string = TiebaProtocol.checkDevice(device);
    if (TiebaProtocol.failOnCheck(check, response)) {
      return response;
    }
    if (!Number.isSafeInteger(uid) || uid <= 0) {
      response.failLocal('隐私设置账号参数无效');
      return response;
    }
    const bytes: Uint8Array | undefined = await TiebaProtocol.postProtobuf(
      device, session, PrivacyMarksParams.url(), PrivacyMarksParams.build(device, session, uid), response);
    if (bytes === undefined) {
      return response;
    }
    const data: AccountPrivacy = parseAccountPrivacy(bytes);
    if (data.code !== 0) {
      response.failBusiness(data.code, data.message || '隐私设置读取失败');
      return response;
    }
    response.data = data;
    response.ok = true;
    return response;
  }

  async setAccountPrivacy(device: TiebaDevice, session: TiebaSession,
    field: AccountPrivacyField, value: number): Promise<ApiResult> {
    const response: ApiResult = new ApiResult();
    if (!session.hasBduss() || !validAccountPrivacy(field, value)) {
      response.failLocal('登录凭据或隐私设置值无效');
      return response;
    }
    const check: string = TiebaProtocol.checkDevice(device);
    if (TiebaProtocol.failOnCheck(check, response)) {
      return response;
    }
    const text: string | undefined = await TiebaProtocol.postSignedFormText(
      device, AccountPrivacyParams.WRITE_PATH,
      AccountPrivacyParams.buildWrite(device, session, field, value), response);
    if (text === undefined) {
      return response;
    }
    response.ok = privacyWriteConfirmed(text);
    if (!response.ok) {
      response.failLocal('隐私设置提交结果未确认，请重新读取');
    }
    return response;
  }

  async fetchImageWatermark(device: TiebaDevice, session: TiebaSession): Promise<ImageWatermarkResponse> {
    const response: ImageWatermarkResponse = new ImageWatermarkResponse();
    if (!session.hasBduss()) {
      response.failLocal('登录后才能读取图片水印设置');
      return response;
    }
    const check: string = TiebaProtocol.checkDevice(device);
    if (TiebaProtocol.failOnCheck(check, response)) {
      return response;
    }
    const text: string | undefined = await TiebaProtocol.postSignedFormText(
      device, ImageWatermarkParams.READ_PATH, ImageWatermarkParams.build(device, session), response);
    if (text === undefined) {
      return response;
    }
    response.data = parseImageWatermark(text);
    if (response.data.type < 0) {
      response.failLocal('图片水印设置响应未确认');
      return response;
    }
    response.ok = true;
    return response;
  }

  async fetchMessageSettings(device: TiebaDevice, session: TiebaSession): Promise<MessageSettingsResponse> {
    const response: MessageSettingsResponse = new MessageSettingsResponse();
    if (!session.hasBduss()) {
      response.failLocal('登录后才能读取消息设置');
      return response;
    }
    const check: string = TiebaProtocol.checkDevice(device);
    if (TiebaProtocol.failOnCheck(check, response)) {
      return response;
    }
    const text: string | undefined = await TiebaProtocol.postSignedFormText(
      device, MessageSettingsParams.READ_PATH, MessageSettingsParams.build(device, session), response);
    if (text === undefined) {
      return response;
    }
    response.data = parseMessageSettings(text);
    if (response.data.maskType < 0 && response.data.pushType < 0) {
      response.failLocal('消息设置响应缺少已确认的字段');
      return response;
    }
    response.ok = true;
    return response;
  }

  async setMessageSetting(device: TiebaDevice, session: TiebaSession,
    field: MessageSettingField, value: number): Promise<ApiResult> {
    const response: ApiResult = new ApiResult();
    if (!session.hasBduss() || !validMessageSetting(field, value)) {
      response.failLocal('未登录或消息设置值无效');
      return response;
    }
    const check: string = TiebaProtocol.checkDevice(device);
    if (TiebaProtocol.failOnCheck(check, response)) {
      return response;
    }
    const text: string | undefined = await TiebaProtocol.postSignedFormText(
      device, MessageSettingsParams.WRITE_PATH,
      MessageSettingsParams.build(device, session, field, value), response);
    if (text === undefined) {
      return response;
    }
    try {
      const envelope: ApiEnvelope = JSON.parse(text) as ApiEnvelope;
      response.ok = envelope.error_code === 0 || envelope.error_code === '0';
    } catch (_) { /* 成功必须有明确的 error_code。 */ }
    if (!response.ok) {
      response.failLocal('消息设置提交结果未确认，请重新读取');
    }
    return response;
  }

  async fetchOfficialMessages(device: TiebaDevice, session: TiebaSession): Promise<OfficialMessagesResponse> {
    const response: OfficialMessagesResponse = new OfficialMessagesResponse();
    if (!session.hasBduss()) {
      response.failLocal('登录后才能读取官方消息设置');
      return response;
    }
    const check: string = TiebaProtocol.checkDevice(device);
    if (TiebaProtocol.failOnCheck(check, response)) {
      return response;
    }
    const bytes: Uint8Array | undefined = await TiebaProtocol.postProtobuf(
      device, session, OfficialMessagesParams.url(),
      OfficialMessagesParams.build(device, session), response);
    if (bytes === undefined) {
      return response;
    }
    const data: OfficialMessageSettings = parseOfficialMessages(bytes);
    if (data.code !== 0) {
      response.failBusiness(data.code, data.message || '官方消息设置读取失败');
      return response;
    }
    response.data = data;
    response.ok = true;
    return response;
  }
}

export const userApi: UserApi = new UserApi();
