/**
 * 贴吧 Protobuf wire format 读写原语。手写而非用现成库：ArkTS 无反射，官方运行时与 Wire 类代码生成不可用。
 *
 * 只有本文件触碰字节级读写，上层 Proto 类只声明字段编号并调用这里；越界与非法编码统一抛 `ProtoError`，
 * 由协议层转为业务错误。字段编号依据由上层模型与参数类记录，已复核部分取自基准包 22.11.1.0 的反编译 wire 类
 * （`@ProtoField(tag = N)`），开源参考与待补证部分见 `THIRD_PARTY_NOTICES.md`。
 */

import { decodeUtf8, encodeUtf8 } from '../utils/TextCodec';

/** Protobuf 的 wire type。贴吧接口实际只用到 0/1/2/5。 */
export enum WireType {
  VARINT = 0,
  FIXED64 = 1,
  LENGTH_DELIMITED = 2,
  START_GROUP = 3,
  END_GROUP = 4,
  FIXED32 = 5
}

/** 协议层解码异常。上层必须捕获并转为可理解的业务错误。 */
export class ProtoError extends Error {
  constructor(message: string) {
    super(message);
  }
}

const VARINT_MAX_BYTES: number = 10;

/** 写入端：按字段逐个 append，最后 `toUint8Array()` 取结果；内部缓冲按需倍增。 */
export class ProtoWriter {
  private buffer: Uint8Array = new Uint8Array(256);
  private pos: number = 0;

  get length(): number {
    return this.pos;
  }

  private ensureCapacity(extra: number): void {
    const required: number = this.pos + extra;
    if (required <= this.buffer.length) {
      return;
    }
    let next: number = this.buffer.length;
    while (next < required) {
      next = next * 2;
    }
    const grown: Uint8Array = new Uint8Array(next);
    grown.set(this.buffer.subarray(0, this.pos), 0);
    this.buffer = grown;
  }

  private putByte(value: number): void {
    this.ensureCapacity(1);
    this.buffer[this.pos] = value & 0xff;
    this.pos += 1;
  }

  writeTag(fieldNumber: number, wireType: WireType): void {
    this.writeUint64(BigInt(fieldNumber) * BigInt(8) + BigInt(wireType));
  }

  writeUint64(value: bigint): void {
    if (value < BigInt(0)) {
      throw new ProtoError('varint cannot encode a negative value; use writeSint64 for signed');
    }
    let remaining: bigint = value;
    const mask: bigint = BigInt(0x7f);
    const highBit: bigint = BigInt(0x80);
    const seven: bigint = BigInt(7);
    for (let i = 0; i < VARINT_MAX_BYTES; i++) {
      if (remaining < highBit) {
        this.putByte(Number(remaining));
        return;
      }
      this.putByte(Number((remaining & mask) | highBit));
      remaining = remaining >> seven;
    }
    throw new ProtoError('varint exceeds 10 bytes');
  }

  writeSint64(value: bigint): void {
    const zigzag: bigint = (value << BigInt(1)) ^ (value >> BigInt(63));
    this.writeUint64(zigzag);
  }

  /** int32 字段：负数按补码写满 10 字节，与 protobuf 规范一致 */
  writeInt32(fieldNumber: number, value: number): void {
    this.writeTag(fieldNumber, WireType.VARINT);
    const v: bigint = BigInt(value);
    if (v < BigInt(0)) {
      this.writeUint64(BigInt.asUintN(64, v));
    } else {
      this.writeUint64(v);
    }
  }

  writeInt64(fieldNumber: number, value: bigint): void {
    this.writeTag(fieldNumber, WireType.VARINT);
    if (value < BigInt(0)) {
      this.writeUint64(BigInt.asUintN(64, value));
    } else {
      this.writeUint64(value);
    }
  }

  writeBool(fieldNumber: number, value: boolean): void {
    this.writeInt32(fieldNumber, value ? 1 : 0);
  }

  writeString(fieldNumber: number, value: string): void {
    const bytes: Uint8Array = encodeUtf8(value);
    this.writeBytes(fieldNumber, bytes);
  }

  writeBytes(fieldNumber: number, value: Uint8Array): void {
    this.writeTag(fieldNumber, WireType.LENGTH_DELIMITED);
    this.writeUint64(BigInt(value.length));
    this.ensureCapacity(value.length);
    this.buffer.set(value, this.pos);
    this.pos += value.length;
  }

  writeMessage(fieldNumber: number, value: Uint8Array): void {
    this.writeBytes(fieldNumber, value);
  }

  writeFixed32(fieldNumber: number, value: number): void {
    this.writeTag(fieldNumber, WireType.FIXED32);
    this.ensureCapacity(4);
    const v: number = value >>> 0;
    this.buffer[this.pos] = v & 0xff;
    this.buffer[this.pos + 1] = (v >>> 8) & 0xff;
    this.buffer[this.pos + 2] = (v >>> 16) & 0xff;
    this.buffer[this.pos + 3] = (v >>> 24) & 0xff;
    this.pos += 4;
  }

  writeFixed64(fieldNumber: number, value: bigint): void {
    this.writeTag(fieldNumber, WireType.FIXED64);
    this.ensureCapacity(8);
    const v: bigint = BigInt.asUintN(64, value);
    const mask: bigint = BigInt(0xff);
    for (let i = 0; i < 8; i++) {
      this.buffer[this.pos + i] = Number((v >> BigInt(i * 8)) & mask);
    }
    this.pos += 8;
  }

  /** 取出完整结果。返回副本，避免后续写入影响已取出的数据。 */
  toUint8Array(): Uint8Array {
    return this.buffer.slice(0, this.pos);
  }
}

/** 读取端：构造时给定完整响应体，按字段推进。 */
export class ProtoReader {
  private buf: Uint8Array;
  private pos: number = 0;
  private limit: number = 0;
  private lastWireType: WireType = WireType.VARINT;

  constructor(buffer: Uint8Array) {
    this.buf = buffer;
    this.limit = buffer.length;
  }

  /** 以子视图构造，用于解析嵌套消息而不复制字节 */
  static fromSlice(buffer: Uint8Array, start: number, length: number): ProtoReader {
    const sub: Uint8Array = buffer.subarray(start, start + length);
    return new ProtoReader(sub);
  }

  get position(): number {
    return this.pos;
  }

  get size(): number {
    return this.limit;
  }

  hasMore(): boolean {
    return this.pos < this.limit;
  }

  private require(count: number): void {
    if (this.pos + count > this.limit) {
      throw new ProtoError(`unexpected end of message: need ${count} byte(s) at offset ${this.pos}`);
    }
  }

  private readByte(): number {
    this.require(1);
    const b: number = this.buf[this.pos];
    this.pos += 1;
    return b;
  }

  /** 32 位 varint 快路径（无 BigInt 分配），兼容负数 int32 的 10 字节补码编码。 */
  private readVarint32(): number {
    const b0: number = this.readByte();
    if ((b0 & 0x80) === 0) { return b0; }
    let value: number = b0 & 0x7f;
    const b1: number = this.readByte();
    value |= (b1 & 0x7f) << 7;
    if ((b1 & 0x80) === 0) { return value; }
    const b2: number = this.readByte();
    value |= (b2 & 0x7f) << 14;
    if ((b2 & 0x80) === 0) { return value; }
    const b3: number = this.readByte();
    value |= (b3 & 0x7f) << 21;
    if ((b3 & 0x80) === 0) { return value; }
    const b4: number = this.readByte();
    value = (value | ((b4 & 0x0f) << 28)) | 0;
    if ((b4 & 0x80) === 0) { return value; }
    for (let i = 5; i < VARINT_MAX_BYTES; i++) {
      if ((this.readByte() & 0x80) === 0) {
        return value;
      }
    }
    throw new ProtoError('varint exceeds 10 bytes');
  }

  /** 读取非负长度前缀（1~2 字节走零 BigInt 快路径，异常负值与超限统一报错）。 */
  private readLength(): number {
    const b0: number = this.readByte();
    if ((b0 & 0x80) === 0) { return b0; }
    const b1: number = this.readByte();
    if ((b1 & 0x80) === 0) { return (b0 & 0x7f) | ((b1 & 0x7f) << 7); }
    this.pos -= 2;
    const len: number = Number(this.readVarint());
    if (len < 0) {
      throw new ProtoError(`negative length ${len}`);
    }
    return len;
  }

  private skipVarint(): void {
    for (let i = 0; i < VARINT_MAX_BYTES; i++) {
      if ((this.readByte() & 0x80) === 0) {
        return;
      }
    }
    throw new ProtoError('varint exceeds 10 bytes');
  }

  /** 读取 varint，返回 bigint 以免丢失 int64 精度 */
  readVarint(): bigint {
    let result: bigint = BigInt(0);
    let shift: bigint = BigInt(0);
    for (let i = 0; i < VARINT_MAX_BYTES; i++) {
      const b: number = this.readByte();
      result = result | (BigInt(b & 0x7f) << shift);
      if ((b & 0x80) === 0) {
        return result;
      }
      shift = shift + BigInt(7);
    }
    throw new ProtoError('varint exceeds 10 bytes');
  }

  /** 读取 tag，记录 wire type，返回字段编号 */
  readTag(): number {
    const tag: number = this.readVarint32() >>> 0;
    const fieldNumber: number = tag >>> 3;
    if (fieldNumber <= 0) {
      throw new ProtoError(`invalid field number ${fieldNumber}`);
    }
    this.lastWireType = (tag & 7) as WireType;
    return fieldNumber;
  }

  /** 上一步 readTag 得到的 wire type */
  get wireType(): WireType {
    return this.lastWireType;
  }

  readInt32(): number {
    return this.readVarint32();
  }

  readInt64(): bigint {
    return BigInt.asIntN(64, this.readVarint());
  }

  readUint64(): bigint {
    return this.readVarint();
  }

  readBool(): boolean {
    const b0: number = this.readByte();
    if ((b0 & 0x80) === 0) {
      return b0 !== 0;
    }
    let nonZero: boolean = (b0 & 0x7f) !== 0;
    for (let i = 1; i < VARINT_MAX_BYTES; i++) {
      const b: number = this.readByte();
      if ((b & 0x7f) !== 0) { nonZero = true; }
      if ((b & 0x80) === 0) {
        return nonZero;
      }
    }
    throw new ProtoError('varint exceeds 10 bytes');
  }

  readSint64(): bigint {
    const v: bigint = this.readVarint();
    return (v >> BigInt(1)) ^ -(v & BigInt(1));
  }

  readFixed32(): number {
    this.require(4);
    const p: number = this.pos;
    this.pos += 4;
    return (this.buf[p] | (this.buf[p + 1] << 8) | (this.buf[p + 2] << 16)
      | (this.buf[p + 3] << 24)) >>> 0;
  }

  readFixed64(): bigint {
    this.require(8);
    const p: number = this.pos;
    let out: bigint = BigInt(0);
    for (let i = 7; i >= 0; i--) {
      out = (out << BigInt(8)) | BigInt(this.buf[p + i]);
    }
    this.pos += 8;
    return out;
  }

  readBytes(): Uint8Array {
    const len: number = this.readLength();
    this.require(len);
    const out: Uint8Array = this.buf.slice(this.pos, this.pos + len);
    this.pos += len;
    return out;
  }

  readMessageBytes(): Uint8Array {
    return this.readBytes();
  }

  /**
   * 读取嵌套消息并返回零拷贝的子读取器——解析嵌套消息的推荐入口。
   * readTag() 之后的 position 指向长度前缀，自己 `fromSlice(position, len)` 会从长度字节开始解析而错位。
   */
  readMessageView(): ProtoReader {
    const len: number = this.readLength();
    this.require(len);
    const view: ProtoReader = ProtoReader.fromSlice(this.buf, this.pos, len);
    this.pos += len;
    return view;
  }

  readString(): string {
    const len: number = this.readLength();
    this.require(len);
    const slice: Uint8Array = this.buf.subarray(this.pos, this.pos + len);
    this.pos += len;
    return decodeUtf8(slice);
  }

  /** 跳过当前字段。遇到未知字段编号时必须调用，否则会读串位。 */
  skipField(): void {
    switch (this.lastWireType) {
      case WireType.VARINT:
        this.skipVarint();
        break;
      case WireType.FIXED64:
        this.require(8);
        this.pos += 8;
        break;
      case WireType.LENGTH_DELIMITED: {
        const len: number = this.readLength();
        this.require(len);
        this.pos += len;
        break;
      }
      case WireType.FIXED32:
        this.require(4);
        this.pos += 4;
        break;
      case WireType.START_GROUP:
      case WireType.END_GROUP:
        throw new ProtoError('group wire type is not supported by Tieba endpoints');
      default:
        throw new ProtoError(`cannot skip unknown wire type ${this.lastWireType}`);
    }
  }
}
