/**
 * 帖子详情页与楼中楼的长文/长评论折叠策略与悬浮「收起」视口决策。
 * 纯函数实现，不依赖 ArkUI 运行时，便于 Node 侧单元测试覆盖全部边界条件。
 */

import { ContentBlock, ContentKind, ContentPiece, groupContentBlocks } from './ThreadDetail';

/** 评论默认折叠展示的最大行数（约 6 行，贴近 X 风格长回复折叠密度）。 */
export const COMMENT_COLLAPSE_MAX_LINES: number = 6;
/** 楼中楼预览区单条回复默认折叠的最大行数（保持预览灰块紧凑）。 */
export const SUB_PREVIEW_COLLAPSE_MAX_LINES: number = 4;
/** 图文混排长评论折叠态最大显示高度（vp）。 */
export const COMMENT_COLLAPSE_MAX_HEIGHT_VP: number = 148;
/** 主帖手动收起后的正文预览最大高度（vp）。 */
export const MAIN_POST_COLLAPSED_HEIGHT_VP: number = 168;
/** 主帖展开正文高度达到此值（vp）视为长文，提供收起能力与悬浮入口。 */
export const MAIN_POST_MIN_COLLAPSIBLE_HEIGHT_VP: number = 420;
/** 楼中楼锚点评论正文高度达到此值（vp）时允许手动收起并触发悬浮入口。 */
export const ANCHOR_MIN_COLLAPSIBLE_HEIGHT_VP: number = 320;
/** 已展开评论在列表中的高度达到此值（vp）时，超屏即触发悬浮「收起内容」按钮。 */
export const COMMENT_FLOATING_MIN_HEIGHT_VP: number = 320;
/** 内容底部距离视口底边小于此值（vp）时隐藏悬浮钮，避免与末尾内联「收起」同时出现。 */
export const FLOATING_TAIL_HIDE_MARGIN_VP: number = 96;
/** 候选内容在视口内至少占据此高度（vp）才认定为用户当前正在阅读的长条目。 */
export const FLOATING_MIN_VISIBLE_HEIGHT_VP: number = 140;
/** 评论默认宽度兜底（vp），仅在容器尚未完成首帧测量时使用。 */
const DEFAULT_COMMENT_WIDTH_VP: number = 310;
/** 折叠边缘渐隐遮罩高度（vp）。 */
export const COLLAPSE_FADE_HEIGHT_VP: number = 36;

export enum FloatingCollapseKind {
  NONE = 0,
  MAIN_POST = 1,
  COMMENT = 2,
  SUB_ANCHOR = 3,
  SUB_COMMENT = 4
}

export enum CollapseSurface {
  CARD = 0,
  DETAIL = 1,
  SHEET = 2
}

export interface FloatingCollapseCandidate {
  kind: FloatingCollapseKind;
  pid: number;
  listIndex: number;
  topVp: number;
  heightVp: number;
}

export interface FloatingCollapseTarget {
  kind: FloatingCollapseKind;
  pid: number;
  listIndex: number;
}

/** 估算纯文本在指定宽度和字号下渲染的行数；按全角 1.0、ASCII 0.55 折算视觉宽度。 */
export function estimateTextLines(text: string, availableWidthVp: number, fontSizeFp: number): number {
  if (text.length === 0) {
    return 0;
  }
  const width: number = Number.isFinite(availableWidthVp) && availableWidthVp > 80
    ? availableWidthVp : DEFAULT_COMMENT_WIDTH_VP;
  const fontSize: number = Number.isFinite(fontSizeFp) && fontSizeFp > 6 ? fontSizeFp : 15.5;
  const charsPerLine: number = Math.max(8, Math.floor(width / (fontSize * 1.02)));
  const normalized: string = text.replace(/\r\n/g, '\n').replace(/\r/g, '\n');
  const paragraphs: string[] = normalized.split('\n');
  let totalLines: number = 0;
  for (let i: number = 0; i < paragraphs.length; i++) {
    const line: string = paragraphs[i];
    if (line.length === 0) {
      totalLines += 1;
      continue;
    }
    let units: number = 0;
    for (let j: number = 0; j < line.length; j++) {
      const code: number = line.charCodeAt(j);
      units += code < 0x80 ? 0.55 : 1.0;
    }
    totalLines += Math.max(1, Math.ceil(units / charsPerLine));
  }
  return totalLines;
}

/** 判断内容片段是否不含图片与语音，可完全走单节点原生 Text 内联流以支持精确 maxLines 截断。 */
export function isInlineTextOnlyPieces(pieces: ContentPiece[]): boolean {
  for (let i: number = 0; i < pieces.length; i++) {
    const kind: ContentKind = pieces[i].kind;
    if (kind === ContentKind.IMAGE || kind === ContentKind.VOICE) {
      return false;
    }
  }
  return true;
}

/** 估算富文本片段内所有文字与行内表情占据的行数。 */
export function estimatePiecesTextLines(pieces: ContentPiece[], availableWidthVp: number,
  fontSizeFp: number): number {
  if (pieces.length === 0) {
    return 0;
  }
  let merged: string = '';
  for (let i: number = 0; i < pieces.length; i++) {
    const piece: ContentPiece = pieces[i];
    if (piece.kind === ContentKind.IMAGE || piece.kind === ContentKind.VOICE) {
      if (merged.length > 0 && !merged.endsWith('\n')) {
        merged += '\n';
      }
      continue;
    }
    if (piece.kind === ContentKind.EMOJI) {
      // 行内表情宽约 1.3 个汉字，按两字宽略宽松计入不会低估折行。
      merged += '表';
      continue;
    }
    if (piece.text.length > 0) {
      merged += piece.text;
    }
  }
  return estimateTextLines(merged, availableWidthVp, fontSizeFp);
}

/** 粗略估算富文本块列表的展示高度（vp），用于多段长图文评论与首帧主帖长文判定。 */
export function estimatePiecesHeightVp(pieces: ContentPiece[], availableWidthVp: number,
  fontSizeFp: number, lineHeightFp: number): number {
  if (pieces.length === 0) {
    return 0;
  }
  const blocks: ContentBlock[] = groupContentBlocks(pieces);
  let totalVp: number = 0;
  for (let i: number = 0; i < blocks.length; i++) {
    if (i > 0) {
      totalVp += 9;
    }
    const block: ContentBlock = blocks[i];
    if (block.isVoice) {
      totalVp += 46;
    } else if (block.isImage) {
      if (block.images.length >= 2) {
        const rows: number = Math.ceil(Math.min(block.images.length, 9) / 3);
        totalVp += rows * 110;
      } else {
        totalVp += 200;
      }
    } else {
      const lines: number = estimatePiecesTextLines(block.pieces, availableWidthVp, fontSizeFp);
      totalVp += lines * lineHeightFp;
    }
  }
  return totalVp;
}

/**
 * 评论默认是否需要折叠：
 * - 纯文字 / 含行内表情链接：估算超过 6 行即折叠；
 * - 含图片或语音：普通「短文字 + 晒图」不折，避免误伤贴吧常见图评；仅当文字超过 7 行或
 *   多段混排总估算高度超长时才默认折叠。
 */
export function shouldCollapseCommentPieces(pieces: ContentPiece[], availableWidthVp: number,
  fontSizeFp: number, lineHeightFp: number = 23.25): boolean {
  if (pieces.length === 0) {
    return false;
  }
  const textLines: number = estimatePiecesTextLines(pieces, availableWidthVp, fontSizeFp);
  if (isInlineTextOnlyPieces(pieces)) {
    return textLines > COMMENT_COLLAPSE_MAX_LINES;
  }
  if (textLines > COMMENT_COLLAPSE_MAX_LINES + 1) {
    return true;
  }
  const blocks: ContentBlock[] = groupContentBlocks(pieces);
  if (blocks.length >= 4) {
    const heightVp: number = estimatePiecesHeightVp(pieces, availableWidthVp, fontSizeFp, lineHeightFp);
    return heightVp >= MAIN_POST_MIN_COLLAPSIBLE_HEIGHT_VP;
  }
  return false;
}

/**
 * 楼中楼预览区单条回复是否需要默认折叠：
 * 连同「昵称[楼主] 回复 某人[楼主]：」前缀与尾部「查看图片」提示一并估算，超过 4 行即默认折叠。
 */
export function shouldCollapseSubPreviewItem(authorName: string, replyToName: string,
  isThreadAuthor: boolean, replyToIsThreadAuthor: boolean, pieces: ContentPiece[],
  hasImageHint: boolean, availableWidthVp: number, fontSizeFp: number = 14): boolean {
  let prefix: string = authorName;
  if (isThreadAuthor) {
    prefix += '楼主';
  }
  if (replyToName.length > 0) {
    prefix += ` 回复 ${replyToName}`;
    if (replyToIsThreadAuthor) {
      prefix += '楼主';
    }
  }
  prefix += '：';

  let merged: string = prefix;
  for (let i: number = 0; i < pieces.length; i++) {
    const piece: ContentPiece = pieces[i];
    if (piece.kind === ContentKind.IMAGE || piece.kind === ContentKind.VOICE) {
      continue;
    }
    if (piece.kind === ContentKind.EMOJI) {
      merged += '表';
      continue;
    }
    if (piece.text.length > 0) {
      merged += piece.text;
    }
  }
  if (hasImageHint) {
    merged += ' 查看图片';
  }
  const width: number = Number.isFinite(availableWidthVp) && availableWidthVp > 80
    ? availableWidthVp : DEFAULT_COMMENT_WIDTH_VP - 24;
  return estimateTextLines(merged, width, fontSizeFp) > SUB_PREVIEW_COLLAPSE_MAX_LINES;
}

/**
 * 主帖是否达到可收起长文标准：
 * 优先看是否超过当前屏幕可视内容高度，或展开态实测正文高度达到长文阈值，首帧未测出前以估算兜底。
 */
export function isMainPostCollapsible(expandedBodyHeightVp: number, pieces: ContentPiece[],
  availableWidthVp: number, fontSizeFp: number, lineHeightFp: number = 24,
  introHeightVp: number = 0, contentViewportHeightVp: number = 0): boolean {
  if (introHeightVp > 0 && contentViewportHeightVp > 0 && introHeightVp > contentViewportHeightVp) {
    return true;
  }
  if (expandedBodyHeightVp >= MAIN_POST_MIN_COLLAPSIBLE_HEIGHT_VP) {
    return true;
  }
  if (expandedBodyHeightVp > 0) {
    return false;
  }
  return estimatePiecesHeightVp(pieces, availableWidthVp, fontSizeFp, lineHeightFp) >=
    MAIN_POST_MIN_COLLAPSIBLE_HEIGHT_VP;
}

/**
 * 单栏或双栏主帖是否应在下方中间显示悬浮「收起内容」按钮：
 * 只要主帖内容高度超过当前屏幕可视内容区（一屏装不下），默认即显示；
 * 当主帖底部滚入视口底区（末尾内联「收起」已可见）或滑离主帖时自动隐藏。
 */
export function shouldShowMainPostFloatingCollapse(expanded: boolean, collapsible: boolean,
  scrollYVp: number, introHeightVp: number, topInsetVp: number, viewportHeightVp: number): boolean {
  if (!expanded || !collapsible) {
    return false;
  }
  if (!Number.isFinite(scrollYVp) || !Number.isFinite(introHeightVp) || !Number.isFinite(viewportHeightVp)) {
    return false;
  }
  const safeTop: number = Number.isFinite(topInsetVp) && topInsetVp > 0 ? topInsetVp : 0;
  const contentViewportH: number = Math.max(240, viewportHeightVp - safeTop);
  if (viewportHeightVp <= 0 || introHeightVp <= contentViewportH) {
    return false;
  }
  const bottomInViewport: number = safeTop + introHeightVp - Math.max(0, scrollYVp);
  if (bottomInViewport <= viewportHeightVp - FLOATING_TAIL_HIDE_MARGIN_VP) {
    return false;
  }
  return bottomInViewport > safeTop + FLOATING_MIN_VISIBLE_HEIGHT_VP;
}

/**
 * 从当前视口内所有已展开的长评论候选中，选出最适合挂接悬浮「收起内容」按钮的一项：
 * 只要展开后的内容高度超过阈值且底部超出当前屏幕底区（一屏看不完），无需先滚动即可显示；
 * 滚到末尾露出身内联「收起」或离开视口后自动隐藏，多条同屏时取视口可见占比最大者。
 */
export function selectFloatingCollapseCandidate(candidates: FloatingCollapseCandidate[],
  viewportHeightVp: number, topSafeVp: number,
  minHeightVp: number = COMMENT_FLOATING_MIN_HEIGHT_VP): FloatingCollapseTarget | undefined {
  if (candidates.length === 0 || !Number.isFinite(viewportHeightVp) || viewportHeightVp <= 0) {
    return undefined;
  }
  const safeTop: number = Number.isFinite(topSafeVp) && topSafeVp > 0 ? topSafeVp : 0;
  let best: FloatingCollapseTarget | undefined = undefined;
  let bestVisible: number = 0;

  for (let i: number = 0; i < candidates.length; i++) {
    const item: FloatingCollapseCandidate = candidates[i];
    if (item.heightVp < minHeightVp) {
      continue;
    }
    const topVp: number = item.topVp;
    const bottomVp: number = topVp + item.heightVp;
    if (bottomVp <= viewportHeightVp - FLOATING_TAIL_HIDE_MARGIN_VP) {
      continue;
    }
    const visibleTop: number = Math.max(topVp, safeTop);
    const visibleBottom: number = Math.min(bottomVp, viewportHeightVp);
    const visibleHeight: number = visibleBottom - visibleTop;
    if (visibleHeight < FLOATING_MIN_VISIBLE_HEIGHT_VP) {
      continue;
    }
    if (visibleHeight > bestVisible) {
      bestVisible = visibleHeight;
      best = {
        kind: item.kind,
        pid: item.pid,
        listIndex: item.listIndex
      };
    }
  }
  return best;
}

export function addPidToList(pids: number[], pid: number): number[] {
  if (pid <= 0 || pids.includes(pid)) {
    return pids;
  }
  return [...pids, pid];
}

export function removePidFromList(pids: number[], pid: number): number[] {
  if (!pids.includes(pid)) {
    return pids;
  }
  return pids.filter((id: number): boolean => id !== pid);
}

/** 按当前主题、深浅模式与载体表面返回与底色零色差的折叠底部渐隐色表。 */
export function collapseFadeColors(isDark: boolean, isPaper: boolean,
  surface: CollapseSurface): Array<[string, number]> {
  let rgb: string = 'FFFFFF';
  if (isPaper) {
    rgb = isDark ? '2B302C' : 'FBF9F4';
  } else if (isDark) {
    if (surface === CollapseSurface.CARD) {
      rgb = '161619';
    } else if (surface === CollapseSurface.SHEET) {
      rgb = '1C1C1E';
    } else {
      rgb = '000000';
    }
  } else {
    rgb = 'FFFFFF';
  }
  return [
    [`#00${rgb}`, 0.0],
    [`#B8${rgb}`, 0.62],
    [`#FF${rgb}`, 1.0]
  ];
}
