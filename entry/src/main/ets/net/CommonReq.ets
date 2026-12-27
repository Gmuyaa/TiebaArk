/**
 * 贴吧 Protobuf 通道公共信封与 `CommonReq` 构造器。
 *
 * 所有 Protobuf 端点统一复用此处编码 `CommonReq`、封装 multipart 请求体与构造请求头，
 * 确保客户端版本、机型、系统版本与 HTTP Header / UA 来自同一个 `ClientProfile`。
 */
import { ProtoWriter } from '../proto/ProtoWire';
import { encodeUtf8 } from '../utils/TextCodec';
import { ClientProfile, getClientProfile } from './ClientProfile';

/** 避免与 TiebaParams 循环依赖的最小设备视图。 */
export interface CommonReqDevice {
  androidId: string;
  cuid: string;
  cuidGalaxy2: string;
  c3Aid: string;
  clientId: string;
  clientVersion: string;
  netType: string;
}

/** 避免与 TiebaParams 循环依赖的最小会话视图。 */
export interface CommonReqSession {
  bduss: string;
  stoken: string;
  tbs: string;
}

export class CommonReqOptions {
  clientVersionOverride: string = '';
  includeTimestamp: boolean = true;
  nowMs: number = 0;
  profile: ClientProfile | undefined = undefined;
}

export class TiebaProtoEnvelope {
  /** multipart 分隔符（沿用 aiotieba 固定值） */
  static readonly BOUNDARY: string = '-*_r1999';
  static readonly PROTO_HEADER: string = 'x_bd_data_type';
  static readonly PROTO_HEADER_VALUE: string = 'protobuf';

  static resolveClientVersion(device: CommonReqDevice, versionOverride: string = '',
    profile: ClientProfile = getClientProfile()): string {
    if (versionOverride.length > 0) {
      return versionOverride;
    }
    return device.clientVersion.length > 0 ? device.clientVersion : profile.clientVersion;
  }

  /**
   * 编码贴吧 `CommonReq` Protobuf 字节。
   * 字段号均来自已核对的官方 `CommonReq` 定义（1/2/3/5/7/8/9/10/11/12/25/30/32/35）。
   */
  static buildCommonReq(device: CommonReqDevice, session?: CommonReqSession,
    options?: CommonReqOptions): Uint8Array {
    const profile: ClientProfile = options?.profile ?? getClientProfile();
    const version: string = TiebaProtoEnvelope.resolveClientVersion(
      device, options?.clientVersionOverride ?? '', profile);
    const common: ProtoWriter = new ProtoWriter();
    common.writeInt32(1, profile.clientTypeCode);
    common.writeString(2, version);
    if (device.clientId.length > 0) {
      common.writeString(3, device.clientId);
    }
    if (device.androidId.length > 0) {
      common.writeString(5, device.androidId);
    }
    if (device.cuid.length > 0) {
      common.writeString(7, device.cuid);
    }
    if (options === undefined || options.includeTimestamp) {
      const ts: number = options !== undefined && options.nowMs > 0 ? options.nowMs : Date.now();
      common.writeInt64(8, BigInt(ts));
    }
    common.writeString(9, profile.model);
    if (session !== undefined && session.bduss.length > 0) {
      common.writeString(10, session.bduss);
    }
    if (session !== undefined && session.tbs.length > 0) {
      common.writeString(11, session.tbs);
    }
    const parsedNet: number = Number.parseInt(device.netType, 10);
    common.writeInt32(12, !Number.isNaN(parsedNet) && parsedNet > 0 ? parsedNet : profile.defaultNetTypeCode);
    common.writeString(25, profile.osVersion);
    if (session !== undefined && session.stoken.length > 0) {
      common.writeString(30, session.stoken);
    }
    if (device.cuidGalaxy2.length > 0) {
      common.writeString(32, device.cuidGalaxy2);
    }
    if (device.c3Aid.length > 0) {
      common.writeString(35, device.c3Aid);
    }
    return common.toUint8Array();
  }

  /** 将 `data` Protobuf 打包为 `root{ data=1 }` 并封装为 multipart/form-data 字节。 */
  static wrapDataMultipart(data: Uint8Array): Uint8Array {
    const root: ProtoWriter = new ProtoWriter();
    root.writeMessage(1, data);
    return TiebaProtoEnvelope.wrapMultipart(root.toUint8Array());
  }

  static wrapMultipart(pb: Uint8Array): Uint8Array {
    const head: Uint8Array = encodeUtf8(
      `--${TiebaProtoEnvelope.BOUNDARY}\r\nContent-Disposition: form-data;`
        + ` name="data"; filename="file"\r\n\r\n`);
    const tail: Uint8Array = encodeUtf8(`\r\n--${TiebaProtoEnvelope.BOUNDARY}--\r\n`);
    const out: Uint8Array = new Uint8Array(head.length + pb.length + tail.length);
    out.set(head, 0);
    out.set(pb, head.length);
    out.set(tail, head.length + pb.length);
    return out;
  }

  /** Protobuf 通道标准请求头：含 `x_bd_data_type: protobuf`、与当前 Profile 一致的 UA 以及 Cookie。 */
  static headers(session: CommonReqSession, versionOverride: string = '',
    profile: ClientProfile = getClientProfile()): Record<string, string> {
    const h: Record<string, string> = {};
    h['Content-Type'] = `multipart/form-data; boundary=${TiebaProtoEnvelope.BOUNDARY}`;
    h[TiebaProtoEnvelope.PROTO_HEADER] = TiebaProtoEnvelope.PROTO_HEADER_VALUE;
    h['User-Agent'] = profile.appUserAgent(versionOverride);
    h['Cookie'] = `BDUSS=${session.bduss}; STOKEN=${session.stoken}`;
    return h;
  }
}
