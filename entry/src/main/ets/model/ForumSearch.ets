/**
 * 搜吧（web 端 `/mo/q/search/forum`）的领域模型。
 *
 * 服务端把结果分成 `exactMatch`（精确匹配吧）与 `fuzzyMatch[]`（模糊匹配列表），
 * 界面按"精确在前、模糊随后"合并成一张列表；按 forum_id 去重（精确吧常同时出现在模糊列表）。
 * 关注/帖子数直接用服务端格式化好的展示串（"2W"/"31W"），自己再做数字格式化属于重复劳动。
 */

import { RawForumMatch, RawForumSearchResponse } from './RawForumSearch';
import { wireString, wireNumber } from './Wire';
import { ProtoReader } from '../proto/ProtoWire';


function displayStr(value: string | number | undefined): string {
  return value === undefined ? '' : String(value);
}


export class ForumSearchItem {
  forumId: number = 0;
  /** 吧名（kw，进吧用这个） */
  forumName: string = '';
  forumNameShow: string = '';
  avatar: string = '';
  /** 关注数展示串（服务端格式化，如 "2W"） */
  concernNum: string = '';
  postNum: string = '';
  slogan: string = '';
  isOfficial: boolean = false;

  displayName(): string {
    return this.forumNameShow.length > 0 ? this.forumNameShow : this.forumName;
  }

  /** 头像拉不到时界面退占位图；吧名缺失的结果没有意义，进吧跳转会用它当 kw */
  usable(): boolean {
    return this.forumName.length > 0;
  }
}

export class ForumSearchPage {
  items: ForumSearchItem[] = [];
  /** 本结果的页码（请求时的 pn） */
  page: number = 1;
  hasMore: boolean = false;

  /** 追加下一页；按 forum_id 去重 */
  append(next: ForumSearchPage): void {
    const seen: Set<number> = new Set<number>();
    for (const item of this.items) {
      seen.add(item.forumId);
    }
    for (const item of next.items) {
      if (item.forumId > 0 && seen.has(item.forumId)) {
        continue;
      }
      seen.add(item.forumId);
      this.items.push(item);
    }
    if (next.page > this.page) {
      this.page = next.page;
    }
    this.hasMore = next.hasMore;
  }

  static fromRaw(raw: RawForumSearchResponse): ForumSearchPage {
    const result: ForumSearchPage = new ForumSearchPage();
    const data = raw.data;
    if (data === undefined) {
      return result;
    }
    result.page = wireNumber(data.pn) > 0 ? wireNumber(data.pn) : 1;
    result.hasMore = data.has_more === 1;

    // 精确在前，模糊随后；forum_id 去重（精确吧常重复出现在模糊列表）
    const matches: RawForumMatch[] = [];
    if (data.exactMatch !== undefined && data.exactMatch !== null) {
      matches.push(data.exactMatch);
    }
    if (data.fuzzyMatch !== undefined && data.fuzzyMatch !== null) {
      for (const m of data.fuzzyMatch) {
        matches.push(m);
      }
    }
    const seen: Set<number> = new Set<number>();
    for (const m of matches) {
      const item: ForumSearchItem = ForumSearchPage.fromMatch(m);
      if (!item.usable() || (item.forumId > 0 && seen.has(item.forumId))) {
        continue;
      }
      seen.add(item.forumId);
      result.items.push(item);
    }
    return result;
  }

  private static fromMatch(raw: RawForumMatch): ForumSearchItem {
    const item: ForumSearchItem = new ForumSearchItem();
    item.forumId = wireNumber(raw.forum_id);
    item.forumName = wireString(raw.forum_name);
    item.forumNameShow = wireString(raw.forum_name_show);
    item.avatar = wireString(raw.avatar);
    item.concernNum = displayStr(raw.concern_num);
    item.postNum = displayStr(raw.post_num);
    // slogan 缺省时退 intro（语义相同；精确匹配有 slogan，部分模糊结果只有 intro）
    item.slogan = wireString(raw.slogan).length > 0 ? wireString(raw.slogan) : wireString(raw.intro);
    item.isOfficial = raw.is_official_forum === 1;
    return item;
  }
}

export class SearchPostForumProtoResult {
  errorCode: number = 0;
  errorMessage: string = '';
  page: ForumSearchPage = new ForumSearchPage();
}

function parseSearchForumProto(bytes: Uint8Array): ForumSearchItem {
  const item: ForumSearchItem = new ForumSearchItem();
  let slogan: string = '';
  let intro: string = '';
  const reader: ProtoReader = new ProtoReader(bytes);
  while (reader.hasMore()) {
    const field: number = reader.readTag();
    switch (field) {
      case 1:
        item.forumId = Number(reader.readVarint());
        break;
      case 2:
        item.forumName = reader.readString();
        break;
      case 3:
        item.avatar = reader.readString();
        break;
      case 4:
        item.postNum = reader.readString();
        break;
      case 5:
        item.concernNum = reader.readString();
        break;
      case 6:
        slogan = reader.readString();
        break;
      case 7:
        intro = reader.readString();
        break;
      default:
        reader.skipField();
        break;
    }
  }
  item.slogan = slogan.length > 0 ? slogan : intro;
  return item;
}

/** 解析 App 端 SearchPostForumResIdl（cmd=309466）。 */
export function parseSearchPostForumProto(bytes: Uint8Array): SearchPostForumProtoResult {
  const result: SearchPostForumProtoResult = new SearchPostForumProtoResult();
  result.page.page = 1;
  result.page.hasMore = false;
  const root: ProtoReader = new ProtoReader(bytes);
  while (root.hasMore()) {
    const field: number = root.readTag();
    if (field === 1) {
      const errReader: ProtoReader = new ProtoReader(root.readBytes());
      while (errReader.hasMore()) {
        const ef: number = errReader.readTag();
        if (ef === 1) {
          result.errorCode = Number(errReader.readVarint());
        } else if (ef === 2) {
          const msg: string = errReader.readString();
          if (msg.length > 0 && result.errorMessage.length === 0) { result.errorMessage = msg; }
        } else if (ef === 3) {
          const userMsg: string = errReader.readString();
          if (userMsg.length > 0) { result.errorMessage = userMsg; }
        } else {
          errReader.skipField();
        }
      }
    } else if (field === 2) {
      const dataReader: ProtoReader = new ProtoReader(root.readBytes());
      const matches: ForumSearchItem[] = [];
      while (dataReader.hasMore()) {
        const df: number = dataReader.readTag();
        if (df === 1 || df === 2) {
          matches.push(parseSearchForumProto(dataReader.readBytes()));
        } else {
          dataReader.skipField();
        }
      }
      const seen: Set<number> = new Set<number>();
      for (const item of matches) {
        if (!item.usable() || (item.forumId > 0 && seen.has(item.forumId))) { continue; }
        seen.add(item.forumId);
        result.page.items.push(item);
      }
    } else {
      root.skipField();
    }
  }
  return result;
}
