/** 搜索结果数字格式化（统一 万/亿）与关键词高亮切分工具。 */

export interface HighlightSegment {
  text: string;
  matched: boolean;
}

/**
 * 将服务端原始数值或字符串（如 `2W`、`20150W`、`31.5w`、`283.2万`、`1.2亿`、`4560`）
 * 统一规范为中文 `万 / 亿` 格式，避免混杂英文 `W` 或超大 `20150万`。
 */
export function formatSearchCount(raw: string | number): string {
  let value: number = 0;
  if (typeof raw === 'number') {
    if (!Number.isFinite(raw) || raw < 0) {
      return '0';
    }
    value = raw;
  } else {
    const trimmed: string = raw.trim();
    if (trimmed.length === 0) {
      return '0';
    }
    const normalized: string = trimmed.replace(/,/g, '');
    let multiplier: number = 1;
    let numericText: string = normalized;
    if (normalized.endsWith('亿')) {
      multiplier = 100000000;
      numericText = normalized.substring(0, normalized.length - 1).trim();
    } else if (normalized.endsWith('万') || normalized.endsWith('w') || normalized.endsWith('W')) {
      multiplier = 10000;
      numericText = normalized.substring(0, normalized.length - 1).trim();
    } else if (normalized.endsWith('k') || normalized.endsWith('K')) {
      multiplier = 1000;
      numericText = normalized.substring(0, normalized.length - 1).trim();
    }
    const parsed: number = Number(numericText);
    if (!Number.isFinite(parsed) || parsed < 0 || numericText.length === 0) {
      return trimmed;
    }
    value = parsed * multiplier;
  }

  if (value >= 100000000) {
    return `${(value / 100000000).toFixed(1)}亿`;
  }
  if (value >= 10000) {
    const wan: string = (value / 10000).toFixed(1);
    return wan.endsWith('.0') ? `${wan.substring(0, wan.length - 2)}万` : `${wan}万`;
  }
  return `${Math.round(value)}`;
}

/**
 * 大小写不敏感地按关键词（支持空格分词，长词优先）切分文本，供 `Span` 零开销高亮渲染。
 */
export function splitHighlightSegments(text: string, query: string): HighlightSegment[] {
  if (text.length === 0) {
    return [];
  }
  const cleanQuery: string = query.trim().toLowerCase();
  if (cleanQuery.length === 0) {
    return [{ text: text, matched: false }];
  }

  const rawTokens: string[] = cleanQuery.split(/\s+/);
  const seen: Set<string> = new Set<string>();
  const tokens: string[] = [];
  for (let i = 0; i < rawTokens.length; i++) {
    const token: string = rawTokens[i];
    if (token.length > 0 && !seen.has(token)) {
      seen.add(token);
      tokens.push(token);
    }
  }
  if (tokens.length === 0) {
    return [{ text: text, matched: false }];
  }
  // 长词优先：同一位置命中多个词时优先匹配更长片段。
  tokens.sort((a: string, b: string): number => b.length - a.length);

  const lowerText: string = text.toLowerCase();
  const segments: HighlightSegment[] = [];
  let cursor: number = 0;

  while (cursor < text.length) {
    let bestIndex: number = -1;
    let bestLen: number = 0;
    for (let i = 0; i < tokens.length; i++) {
      const token: string = tokens[i];
      const idx: number = lowerText.indexOf(token, cursor);
      if (idx >= 0 && (bestIndex < 0 || idx < bestIndex)) {
        bestIndex = idx;
        bestLen = token.length;
      }
    }
    if (bestIndex < 0) {
      segments.push({ text: text.substring(cursor), matched: false });
      break;
    }
    if (bestIndex > cursor) {
      segments.push({ text: text.substring(cursor, bestIndex), matched: false });
    }
    segments.push({ text: text.substring(bestIndex, bestIndex + bestLen), matched: true });
    cursor = bestIndex + bestLen;
  }

  return segments;
}
