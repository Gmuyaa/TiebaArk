/**
 * 统一的虚拟安卓设备配置常量（红米 K90 国行版）。
 * 所有贴吧客户端接口统一从此处读取，不再混入鸿蒙真机的 device.model 或系统 API 等级。
 */
export class TiebaClientProfile {
  static readonly CLIENT_TYPE: string = '2';
  static readonly CLIENT_VERSION: string = '22.12.1.1';
  static readonly USER_AGENT: string = `bdtb for Android ${TiebaClientProfile.CLIENT_VERSION}`;
  static readonly OS_VERSION: string = '16';
  static readonly BRAND: string = 'Redmi';
  static readonly MODEL: string = '2510DRK44C';
  static readonly FROM: string = '1020011';
}
