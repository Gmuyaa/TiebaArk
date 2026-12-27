/**
 * 媒体与表情域接口（App Multipart / 公开二进制 GET / App Form）。
 *
 * 覆盖：帖图分片上传、语音音频读取、收藏表情读取与全量同步。
 */
import { hilog } from '@kit.PerformanceAnalysisKit';
import { ImageUploadChunk, imageUploadChunkError, parseImageUpload } from '../model/ImageUpload';
import { MemeEmojiData } from '../model/MemeEmoji';
import { voicePayloadError } from '../model/VoiceClip';
import { HttpClient, HttpResult } from '../net/HttpClient';
import {
  ImageUploadParams, MemeEmojiParams, TiebaDevice, TiebaHost, TiebaSession, VoiceAudioParams
} from '../net/TiebaParams';
import { SignParam } from '../utils/CryptoUtil';
import { decodeUtf8 } from '../utils/TextCodec';
import {
  ImageUploadChunkResponse, MemeCollectResponse, MemeEmojiResponse, VoiceAudioResponse
} from './ApiResponses';
import { TiebaProtocol } from './TiebaProtocol';

export { ImageUploadChunkResponse, MemeCollectResponse, MemeEmojiResponse, VoiceAudioResponse };

export class MediaApi {
  /** 单张图片分片上传；不重试未知写结果，不把中间片当完整图片。 */
  async uploadImageChunk(device: TiebaDevice, session: TiebaSession,
    chunk: ImageUploadChunk): Promise<ImageUploadChunkResponse> {
    const response: ImageUploadChunkResponse = new ImageUploadChunkResponse();
    if (!session.hasBduss()) {
      response.failLocal('登录后才能上传图片');
      return response;
    }
    const check: string = TiebaProtocol.checkDevice(device);
    const invalid: string = imageUploadChunkError(chunk);
    if (check.length > 0 || invalid.length > 0) {
      response.failLocal(check.length > 0 ? check : invalid);
      return response;
    }
    const finalChunk: boolean = chunk.finish();
    const params: SignParam[] = ImageUploadParams.build(device, session, chunk);
    // 在异步签名前拷贝本片；调用方后续改变缓冲区不能修改已经准备的请求。
    const bytes: Uint8Array = chunk.bytes.slice();
    // NetWork→xa.c 使用大写十六进制签名；只有上传通道需要这个形态。
    const signed: SignParam[] = await TiebaProtocol.signAppParams(params, true);
    const body: Uint8Array = ImageUploadParams.multipart(signed, bytes);
    if (body.length === 0) {
      response.failLocal('图片分片与请求边界冲突');
      return response;
    }
    const client: HttpClient = TiebaProtocol.appClient(device);
    const transport: HttpResult = await client.postBinary(
      `https://${TiebaHost.APP}${ImageUploadParams.PATH}`, body,
      { 'Content-Type': `multipart/form-data; boundary=${ImageUploadParams.BOUNDARY}` });
    if (!transport.ok) {
      response.transportError = transport.error;
      return response;
    }
    response.data = parseImageUpload(decodeUtf8(transport.bytes));
    if (response.data.code === -1) {
      response.failLocal(response.data.message.length > 0 ? response.data.message : '图片上传响应未确认');
      return response;
    }
    if (response.data.code !== 0) {
      response.failBusiness(response.data.code, response.data.message);
      return response;
    }
    if (finalChunk && !response.data.complete()) {
      response.failLocal(response.data.message);
      return response;
    }
    response.ok = true;
    return response;
  }

  /** 公开语音二进制读取：无凭据、不签名，编码由平台实际解析后裁决。 */
  async fetchVoiceAudio(device: TiebaDevice, id: string): Promise<VoiceAudioResponse> {
    const response: VoiceAudioResponse = new VoiceAudioResponse();
    const source: string = VoiceAudioParams.url(id);
    if (source.length === 0) {
      response.failLocal('语音来源无效');
      return response;
    }
    const client: HttpClient = TiebaProtocol.appClient(device);
    const transport: HttpResult = await client.get(source);
    if (!transport.ok) {
      response.transportError = '语音下载失败，请重试';
      return response;
    }
    const failure: string = voicePayloadError(transport.bytes);
    if (failure.length > 0) {
      response.failBusiness(-1, failure);
      return response;
    }
    response.bytes = transport.bytes;
    response.ok = true;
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
    const deviceError: string = TiebaProtocol.checkDevice(device);
    if (deviceError.length > 0) {
      response.failLocal(deviceError);
      return response;
    }
    const params: SignParam[] = MemeEmojiParams.buildAll(device, session);
    const text: string | undefined = await TiebaProtocol.postSignedFormText(
      device, MemeEmojiParams.ALL_PATH, params, response);
    if (text !== undefined) {
      response.ok = true;
      try {
        response.data = MemeEmojiData.fromEnvelope(JSON.parse(text) as Record<string, Object>);
      } catch (err) {
        response.ok = false;
        response.failLocal(`收藏表情响应解析失败：${(err as Error).message}`);
      }
    }
    hilog.info(0x0000, 'MediaApi',
      'meme result: path=%{public}s responded=%{public}s ok=%{public}s'
        + ' pics=%{public}d diy=%{public}d errorCode=%{public}s errorMsg=%{public}s',
      MemeEmojiParams.ALL_PATH, String(text !== undefined), String(response.ok),
      response.data.pics.length, response.data.diyPics.length,
      String(response.errorCode), response.errorMessage);
    return response;
  }

  /**
   * 收藏表情全量推送（`POST /c/e/meme/collect`）。
   * 调用方必须给完整目标态，写后读回确认，未知写结果不自动重试。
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
    const deviceError: string = TiebaProtocol.checkDevice(device);
    if (deviceError.length > 0) {
      response.failLocal(deviceError);
      return response;
    }
    if (pics.length === 0) {
      response.failLocal('pics 为空串：全量推送要么给 JSON 数组、要么给 all_delete');
      return response;
    }
    const params: SignParam[] = MemeEmojiParams.buildCollect(device, session, pics, picUpdateTimeMs);
    const text: string | undefined = await TiebaProtocol.postSignedFormText(
      device, MemeEmojiParams.COLLECT_PATH, params, response);
    if (text !== undefined) {
      const raw: Record<string, Object> = JSON.parse(text) as Record<string, Object>;
      if (raw['error_code'] === 0 || raw['error_code'] === '0') {
        response.ok = true;
      } else {
        response.failLocal('收藏同步响应缺少明确成功结果');
      }
    }
    hilog.info(0x0000, 'MediaApi',
      'meme result: path=%{public}s op=collect picsLen=%{public}d'
        + ' responded=%{public}s ok=%{public}s errorCode=%{public}s errorMsg=%{public}s',
      MemeEmojiParams.COLLECT_PATH, pics.length, String(text !== undefined), String(response.ok),
      String(response.errorCode), response.errorMessage);
    return response;
  }
}

export const mediaApi: MediaApi = new MediaApi();
