

import { util } from '@kit.ArkTS';

const UTF8: string = 'utf-8';
let sharedEncoder: util.TextEncoder | undefined = undefined;
let sharedDecoder: util.TextDecoder | undefined = undefined;

/**
 * 字符串 → UTF-8 字节。
 * 空串返回长度为 0 的数组，绝不返回 undefined。
 */
export function encodeUtf8(text: string): Uint8Array {
  if (text.length === 0) {
    return new Uint8Array(0);
  }
  if (sharedEncoder === undefined) {
    sharedEncoder = new util.TextEncoder();
  }
  const encoded: Uint8Array | undefined = sharedEncoder.encodeInto(text);
  if (encoded === undefined) {
    return new Uint8Array(0);
  }
  return encoded;
}

/**
 * UTF-8 字节 → 字符串。
 * 空数组返回空串，不构造解码器。
 */
export function decodeUtf8(bytes: Uint8Array): string {
  if (bytes.length === 0) {
    return '';
  }
  if (sharedDecoder === undefined) {
    sharedDecoder = util.TextDecoder.create(UTF8);
  }
  if (sharedDecoder === undefined) {
    return '';
  }
  return sharedDecoder.decodeToString(bytes);
}
