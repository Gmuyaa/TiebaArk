/**
 * 「我的点赞」只读接口（PC 网页端点 c/u/feed/userAgree_pc）。
 *
 * 入口链：官方 c/u/user/profile(303012) 的 zone_info.common_func 下发 H5
 * /mo/q/hybrid-main-usercenter/myLike，页面内 XHR 即本端点。
 *
 * 最小必需：Cookie（BDUSS/STOKEN）+ 5 个业务参数 + PC 签名；Referer 与 X-Requested-With
 * 按官方请求原样保留（实测非硬性，但缺省即偏离官方口径）。
 *
 * 只读：全是 GET 列表查询，不产生任何写操作。
 */

import { HttpClient, HttpResult } from '../net/HttpClient';
import { TiebaSession } from '../net/TiebaParams';
import { WebPcSign } from '../net/WebPcSign';
import { SignParam } from '../utils/CryptoUtil';
import { decodeUtf8 } from '../utils/TextCodec';
import { ApiResult } from './ApiResult';
import {
  LIKED_ERROR_AUTH, LIKED_ERROR_PARSE, MyLikedPage, MyLikedQueryParam, MyLikedThread,
  myLikedQueryParams, parseMyLikedPage
} from '../model/MyLikedThreads';

const BASE_URL: string = 'https://tieba.baidu.com/c/u/feed/userAgree_pc';
const REFERER: string = 'https://tieba.baidu.com/home/main';
/** 网页端点按桌面浏览器 UA 发；实测换成 App UA 也能通，但保持与官方页面一致。 */
const DESKTOP_UA: string =
  'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/158.0.0.0 Safari/537.36';

export class MyLikedResult extends ApiResult {
  items: MyLikedThread[] = [];
  hasMore: boolean = false;
}

export class MyLikedApi {
  /**
   * 读取一页「我赞过的」。
   *
   * @param tab 0 全部 / 1 主贴 / 2 回贴（见 model 的 LIKED_TAB_*）
   * @param pn 页码，从 1 开始；续页用 hasMore 判断，不看条数
   */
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

    const client: HttpClient = new HttpClient();
    client.userAgent = DESKTOP_UA;
    const declared: MyLikedQueryParam[] = myLikedQueryParams(tab, pn);
    const signParams: SignParam[] = declared.map((param: MyLikedQueryParam): SignParam =>
      new SignParam(param.key, param.value));
    const sign: string = await WebPcSign.sign(signParams);
    const pairs: string[] = declared.map((param: MyLikedQueryParam): string =>
      param.key + '=' + encodeURIComponent(param.value));
    pairs.push('sign=' + encodeURIComponent(sign));
    const url: string = BASE_URL + '?' + pairs.join('&');

    const transport: HttpResult = await client.getWithCookie(
      url, 'BDUSS=' + session.bduss + '; STOKEN=' + session.stoken,
      { 'Referer': REFERER, 'X-Requested-With': 'XMLHttpRequest' });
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
}
