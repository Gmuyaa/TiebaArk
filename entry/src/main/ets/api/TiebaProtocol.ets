/**
 * 贴吧统一协议通道执行器。
 *
 * 将 App Form/JSON、App Multipart、Protobuf Multipart、Web/H5/PC 四类通道的
 * 公共参数注入、签名（含大写签名与 WebPcSign）、Header/UA 组装与信封校验收口在一处，
 * 各业务域 API 只负责参数校验、端点路由与响应模型解析。
 */
import { hilog } from '@kit.PerformanceAnalysisKit';
import { ApiResult } from './ApiResult';
import { AgreeTrace } from '../net/AgreeTrace';
import { getClientProfile } from '../net/ClientProfile';
import { TiebaProtoEnvelope } from '../net/CommonReq';
import { HttpClient, HttpResult } from '../net/HttpClient';
import { TiebaCommonParams, TiebaDevice, TiebaHost, TiebaSession } from '../net/TiebaParams';
import { WebPcSign } from '../net/WebPcSign';
import { CryptoUtil, SignParam, SignSalt } from '../utils/CryptoUtil';
import { decodeUtf8 } from '../utils/TextCodec';

export const ERROR_OK: number = 0;
/** `error_code` 存在但无法解析成数字时的兜底码；宁可判失败也不猜成成功。 */
export const ERROR_UNKNOWN: number = -2;
/** 帖子不存在或已删除的业务码。 */
export const ERRNO_THREAD_DELETED: number = 4;

/** 业务错误在模型解析前检查。error_code 可能为数字或字符串，统一归一后比较。 */
export interface ApiEnvelope {
  error_code?: number | string;
  error_msg?: string;
}

/**
 * 把 `error_code` 归一到数字：服务端数字与字符串两种形态都出现过，必须都认。
 * 无值视为成功码 0；非数字字符串按未知非零错误处理（保守判失败，不猜成成功）。
 */
export function normalizeErrorCode(raw: number | string | undefined): number {
  if (raw === undefined) {
    return ERROR_OK;
  }
  if (typeof raw === 'number') {
    return raw;
  }
  const parsed: number = Number.parseInt(raw, 10);
  return Number.isNaN(parsed) ? ERROR_UNKNOWN : parsed;
}

export function paramValueOf(params: SignParam[], key: string): string {
  for (let i = 0; i < params.length; i++) {
    if (params[i].key === key) {
      return params[i].value;
    }
  }
  return '<missing>';
}

/** 日志用短摘要：只留前缀与长度（不输出完整指纹）。 */
export function briefParamValue(value: string): string {
  if (value.length === 0) {
    return '(empty)';
  }
  return `${value.length > 12 ? value.slice(0, 12) : value}…(len=${value.length})`;
}

export class AppRequestOptions {
  host: string = TiebaHost.APP;
  versionOverride: string = '';
  uppercaseSign: boolean = false;
  extraHeaders: Record<string, string> | undefined = undefined;
}

export class WebRequestOptions {
  useDesktopUa: boolean = false;
  session: TiebaSession | undefined = undefined;
  extraHeaders: Record<string, string> | undefined = undefined;
}

export class TiebaProtocol {
  /** 公共前置校验：设备身份。返回空串表示通过。 */
  static checkDevice(device: TiebaDevice): string {
    if (!device.isUsable()) {
      return '设备身份不完整，无法构造请求';
    }
    return '';
  }

  static failOnCheck(check: string, response: ApiResult): boolean {
    if (check.length === 0) {
      return false;
    }
    response.failLocal(check);
    return true;
  }

  static failNotJson(out: ApiResult, what: string): void {
    out.failLocal(`${what}响应不是合法 JSON`);
  }

  static failNotJsonDetail(out: ApiResult, detail: string): void {
    out.failLocal(`响应不是合法 JSON：${detail}`);
  }

  /** 为当前调用创建独立 `HttpClient`，不共享 UA 状态也不原地修改 `device.clientVersion`。 */
  static requestClient(userAgent: string): HttpClient {
    const client: HttpClient = new HttpClient();
    client.userAgent = userAgent;
    return client;
  }

  static resolveAppVersion(device?: TiebaDevice, versionOverride: string = ''): string {
    if (versionOverride.length > 0) {
      return versionOverride;
    }
    if (device !== undefined && device.clientVersion.length > 0) {
      return device.clientVersion;
    }
    return getClientProfile().clientVersion;
  }

  static appClient(device?: TiebaDevice, versionOverride: string = ''): HttpClient {
    const version: string = TiebaProtocol.resolveAppVersion(device, versionOverride);
    return TiebaProtocol.requestClient(getClientProfile().appUserAgent(version));
  }

  static mobileWebClient(): HttpClient {
    return TiebaProtocol.requestClient(getClientProfile().mobileWebUserAgent());
  }

  static desktopWebClient(): HttpClient {
    return TiebaProtocol.requestClient(getClientProfile().desktopWebUserAgent());
  }

  static webCookie(session?: TiebaSession): string {
    if (session === undefined || !session.hasBduss()) {
      return '';
    }
    if (session.stoken.length > 0) {
      return `BDUSS=${session.bduss}; STOKEN=${session.stoken}`;
    }
    return `BDUSS=${session.bduss}`;
  }

  static async signAppParams(params: SignParam[], uppercaseSign: boolean = false): Promise<SignParam[]> {
    const signed: SignParam[] = await CryptoUtil.appendSign(params, SignSalt.APP);
    if (uppercaseSign) {
      for (let i = 0; i < signed.length; i++) {
        if (signed[i].key === 'sign') {
          signed[i].value = signed[i].value.toUpperCase();
        }
      }
    }
    return signed;
  }

  /**
   * App Form/JSON 通道（自动注入公共参数）：
   * 合并 `TiebaCommonParams.build(device, session, versionOverride)` 与业务参数，
   * 统一签名、POST 并校验 JSON 信封错误码。
   */
  static async postAppFormText(device: TiebaDevice, session: TiebaSession, path: string,
    businessParams: SignParam[], out: ApiResult, options?: AppRequestOptions): Promise<string | undefined> {
    const versionOverride: string = options?.versionOverride ?? '';
    const params: SignParam[] = TiebaCommonParams.build(device, session, versionOverride);
    for (let i = 0; i < businessParams.length; i++) {
      params.push(businessParams[i]);
    }
    return TiebaProtocol.postSignedFormText(device, path, params, out, options);
  }

  /** App Form/JSON 通道（自动注入公共参数 + 单次 `JSON.parse` 供大载荷接口复用）。 */
  static async postAppFormObject<T>(device: TiebaDevice, session: TiebaSession, path: string,
    businessParams: SignParam[], out: ApiResult, options?: AppRequestOptions): Promise<T | undefined> {
    const versionOverride: string = options?.versionOverride ?? '';
    const params: SignParam[] = TiebaCommonParams.build(device, session, versionOverride);
    for (let i = 0; i < businessParams.length; i++) {
      params.push(businessParams[i]);
    }
    return TiebaProtocol.postSignedFormObject<T>(device, path, params, out, options);
  }

  /** App Form/JSON 通道（调用方已通过专用 `*Params.build` 组装参数表）。 */
  static async postSignedFormText(device: TiebaDevice, path: string, params: SignParam[],
    out: ApiResult, options?: AppRequestOptions): Promise<string | undefined> {
    const host: string = options?.host ?? TiebaHost.APP;
    const client: HttpClient = TiebaProtocol.appClient(device, options?.versionOverride ?? '');
    const signed: SignParam[] = await TiebaProtocol.signAppParams(params, options?.uppercaseSign ?? false);
    if (path === '/c/c/agree/opAgree') {
      AgreeTrace.logOpAgree(signed);
    }
    const url: string = `https://${host}${path}`;
    const transport: HttpResult = await client.postForm(
      url, TiebaCommonParams.encodeForm(signed), options?.extraHeaders);
    if (!transport.ok) {
      out.transportError = transport.error;
      return undefined;
    }

    const text: string = decodeUtf8(transport.bytes);
    let envelope: ApiEnvelope;
    try {
      envelope = JSON.parse(text) as ApiEnvelope;
    } catch (err) {
      const e: Error = err as Error;
      TiebaProtocol.failNotJsonDetail(out, e.message);
      return undefined;
    }

    const code: number = normalizeErrorCode(envelope.error_code);
    if (code !== ERROR_OK) {
      out.failBusiness(code, envelope.error_msg === undefined ? '' : envelope.error_msg);
      hilog.info(0x0000, 'TiebaProtocol',
        'postSignedFormText business error: path=%{public}s error_code=%{public}s error_msg=%{public}s',
        path, String(code), envelope.error_msg === undefined ? '(none)' : envelope.error_msg);
      return undefined;
    }
    return text;
  }

  /** 同 `postSignedFormText`，但只做一次 `JSON.parse`，供大载荷接口复用。 */
  static async postSignedFormObject<T>(device: TiebaDevice, path: string, params: SignParam[],
    out: ApiResult, options?: AppRequestOptions): Promise<T | undefined> {
    const host: string = options?.host ?? TiebaHost.APP;
    const client: HttpClient = TiebaProtocol.appClient(device, options?.versionOverride ?? '');
    const signed: SignParam[] = await TiebaProtocol.signAppParams(params, options?.uppercaseSign ?? false);
    if (path === '/c/c/agree/opAgree') {
      AgreeTrace.logOpAgree(signed);
    }
    const url: string = `https://${host}${path}`;
    const transport: HttpResult = await client.postForm(
      url, TiebaCommonParams.encodeForm(signed), options?.extraHeaders);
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
      TiebaProtocol.failNotJsonDetail(out, e.message);
      return undefined;
    }

    const envelope: ApiEnvelope = parsed as ApiEnvelope;
    const code: number = normalizeErrorCode(envelope.error_code);
    if (code !== ERROR_OK) {
      out.failBusiness(code, envelope.error_msg === undefined ? '' : envelope.error_msg);
      hilog.info(0x0000, 'TiebaProtocol',
        'postSignedFormObject business error: path=%{public}s error_code=%{public}s error_msg=%{public}s',
        path, String(code), envelope.error_msg === undefined ? '(none)' : envelope.error_msg);
      return undefined;
    }
    return parsed as T;
  }

  /** App GET 签名通道（如 `getForumSquare`）：公共参数 + 业务参数 + App 签名，返回原始 `HttpResult`。 */
  static async getSignedAppForm(device: TiebaDevice, session: TiebaSession, path: string,
    businessParams: SignParam[], options?: AppRequestOptions): Promise<HttpResult> {
    const versionOverride: string = options?.versionOverride ?? '';
    const host: string = options?.host ?? TiebaHost.APP;
    const params: SignParam[] = TiebaCommonParams.build(device, session, versionOverride);
    for (let i = 0; i < businessParams.length; i++) {
      params.push(businessParams[i]);
    }
    const signed: SignParam[] = await TiebaProtocol.signAppParams(params, options?.uppercaseSign ?? false);
    const client: HttpClient = TiebaProtocol.appClient(device, versionOverride);
    return client.get(`https://${host}${path}?${TiebaCommonParams.encodeForm(signed)}`);
  }

  /** Protobuf Multipart 通道：统一 App UA、`x_bd_data_type: protobuf` 与 Cookie，返回原始传输结果。 */
  static async postProtobufRaw(device: TiebaDevice, session: TiebaSession, url: string,
    multipartBody: Uint8Array, versionOverride: string = ''): Promise<HttpResult> {
    const client: HttpClient = TiebaProtocol.appClient(device, versionOverride);
    const version: string = TiebaProtocol.resolveAppVersion(device, versionOverride);
    return client.postBinary(url, multipartBody, TiebaProtoEnvelope.headers(session, version));
  }

  /** Protobuf Multipart 通道：传输失败自动写入 `out.transportError` 并返回 `undefined`。 */
  static async postProtobuf(device: TiebaDevice, session: TiebaSession, url: string,
    multipartBody: Uint8Array, out: ApiResult, versionOverride: string = ''): Promise<Uint8Array | undefined> {
    const transport: HttpResult =
      await TiebaProtocol.postProtobufRaw(device, session, url, multipartBody, versionOverride);
    if (!transport.ok) {
      out.transportError = transport.error;
      return undefined;
    }
    return transport.bytes;
  }

  /** PC 网页签名查询串拼装：自动追加 `WebPcSign.sign`。 */
  static async buildPcSignedQuery(params: SignParam[]): Promise<string> {
    const sign: string = await WebPcSign.sign(params);
    const pairs: string[] = [];
    for (let i = 0; i < params.length; i++) {
      pairs.push(`${encodeURIComponent(params[i].key)}=${encodeURIComponent(params[i].value)}`);
    }
    pairs.push(`sign=${encodeURIComponent(sign)}`);
    return pairs.join('&');
  }

  /** Web / H5 / PC GET 通道：统一 UA、Cookie 与扩展头。 */
  static async getWeb(url: string, options?: WebRequestOptions): Promise<HttpResult> {
    const client: HttpClient = options?.useDesktopUa
      ? TiebaProtocol.desktopWebClient() : TiebaProtocol.mobileWebClient();
    const cookie: string = TiebaProtocol.webCookie(options?.session);
    return client.getWithCookie(url, cookie, options?.extraHeaders);
  }

  /** PC 签名 GET 通道：统一签名查询串 + Web GET。 */
  static async getPcSigned(baseUrl: string, params: SignParam[],
    options?: WebRequestOptions): Promise<HttpResult> {
    const query: string = await TiebaProtocol.buildPcSignedQuery(params);
    return TiebaProtocol.getWeb(`${baseUrl}?${query}`, options);
  }

  /** Web / H5 表单 POST 通道：统一 UA、Cookie 与扩展头。 */
  static async postWebForm(url: string, body: string, options?: WebRequestOptions): Promise<HttpResult> {
    const client: HttpClient = options?.useDesktopUa
      ? TiebaProtocol.desktopWebClient() : TiebaProtocol.mobileWebClient();
    const headers: Record<string, string> = {};
    const cookie: string = TiebaProtocol.webCookie(options?.session);
    if (cookie.length > 0) {
      headers['Cookie'] = cookie;
    }
    if (options?.extraHeaders !== undefined) {
      const keys: string[] = Object.keys(options.extraHeaders);
      for (let i = 0; i < keys.length; i++) {
        headers[keys[i]] = options.extraHeaders[keys[i]];
      }
    }
    return client.postForm(url, body, headers);
  }
}
