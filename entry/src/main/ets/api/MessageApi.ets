/**
 * 消息通知与 @ 域接口（App Form + Protobuf）。
 *
 * 覆盖：新消息未读计数（`/c/s/msg`）、@我/回复我/赞我通知流，以及 @ 候选人列表。
 */
import { AtCandidateKind, AtCandidates, parseAtCandidates, validAtKind } from '../model/AtCandidates';
import { parseAtMentions } from '../model/AtMentions';
import { NotifyKind, NotifyResult, parseNotifyAgree, parseNotifyReply } from '../model/Notify';
import { NotifyUnreadResult, parseNotifyUnread } from '../model/NotifyUnread';
import {
  AgreeMeParams, AtCandidatesParams, AtMentionsParams, NotifyUnreadParams, ReplyMeParams, TiebaDevice, TiebaSession
} from '../net/TiebaParams';
import { SignParam } from '../utils/CryptoUtil';
import { AtCandidatesResponse, NotifyResponse, NotifyUnreadResponse } from './ApiResponses';
import { TiebaProtocol } from './TiebaProtocol';

export { AtCandidatesResponse, NotifyResponse, NotifyUnreadResponse };

export class MessageApi {
  async fetchNotifyUnread(device: TiebaDevice, session: TiebaSession): Promise<NotifyUnreadResponse> {
    const response: NotifyUnreadResponse = new NotifyUnreadResponse();
    const check: string = TiebaProtocol.checkDevice(device);
    if (check.length > 0 || !session.hasBduss()) {
      response.failLocal(check || '登录后才能读取新消息提醒');
      return response;
    }
    const text: string | undefined = await TiebaProtocol.postSignedFormText(
      device, NotifyUnreadParams.PATH, NotifyUnreadParams.build(device, session), response);
    if (text === undefined) {
      return response;
    }
    const parsed: NotifyUnreadResult = parseNotifyUnread(text);
    if (parsed.code !== 0) {
      response.failLocal(parsed.message);
      return response;
    }
    response.data = parsed.counts;
    response.ok = true;
    return response;
  }

  async fetchNotifyFeed(device: TiebaDevice, session: TiebaSession, kind: NotifyKind,
    page: number, agreeCursor: number, uid: number = 0): Promise<NotifyResponse> {
    const response: NotifyResponse = new NotifyResponse();
    const check: string = TiebaProtocol.checkDevice(device);
    if (TiebaProtocol.failOnCheck(check, response)) {
      return response;
    }
    if (kind === 'at') {
      const params: SignParam[] = AtMentionsParams.build(device, session, uid, page);
      if (!session.hasBduss() || params.length === 0) {
        response.failLocal('登录或通知页码无效');
        return response;
      }
      const text: string | undefined = await TiebaProtocol.postSignedFormText(
        device, AtMentionsParams.PATH, params, response);
      if (text === undefined) {
        return response;
      }
      const parsed: NotifyResult = parseAtMentions(text);
      if (parsed.code !== 0) {
        response.failBusiness(parsed.code, parsed.message);
        return response;
      }
      response.items = parsed.items;
      response.hasMore = parsed.hasMore;
      response.page = parsed.page;
      response.ok = true;
      return response;
    }
    const body: Uint8Array = kind === 'reply'
      ? ReplyMeParams.build(device, session, page)
      : AgreeMeParams.build(device, session, agreeCursor, 20);
    const url: string = kind === 'reply' ? ReplyMeParams.url() : AgreeMeParams.url();
    const bytes: Uint8Array | undefined = await TiebaProtocol.postProtobuf(device, session, url, body, response);
    if (bytes === undefined) {
      return response;
    }
    const parsed: NotifyResult = kind === 'reply'
      ? parseNotifyReply(bytes) : parseNotifyAgree(bytes);
    if (parsed.code !== 0) {
      response.failBusiness(parsed.code, parsed.message || '通知请求失败');
      return response;
    }
    response.items = parsed.items;
    response.hasMore = parsed.hasMore;
    response.nextAgreeId = parsed.nextAgreeId;
    response.agreeHasMore = parsed.agreeHasMore;
    response.ok = true;
    return response;
  }

  /** @ 候选人读取。 */
  async fetchAtCandidates(device: TiebaDevice, session: TiebaSession, kind: AtCandidateKind,
    word: string = ''): Promise<AtCandidatesResponse> {
    const response: AtCandidatesResponse = new AtCandidatesResponse();
    if (!session.hasBduss() || !validAtKind(kind)) {
      response.failLocal('未登录或选人类型无效');
      return response;
    }
    const check: string = TiebaProtocol.checkDevice(device);
    if (TiebaProtocol.failOnCheck(check, response)) {
      return response;
    }
    const text: string | undefined = await TiebaProtocol.postSignedFormText(
      device, AtCandidatesParams.path(kind), AtCandidatesParams.build(device, session, kind, word), response);
    if (text === undefined) {
      return response;
    }
    const data: AtCandidates = parseAtCandidates(text);
    if (data.code !== 0) {
      response.failBusiness(data.code, data.message || '选人读取失败');
      return response;
    }
    response.data = data;
    response.ok = true;
    return response;
  }
}

export const messageApi: MessageApi = new MessageApi();
