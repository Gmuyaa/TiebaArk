/**
 * 客户端设备与版本伪装配置（唯一真值源）。
 *
 * 确保 HTTP Header / User-Agent、App 表单公共参数、Protobuf CommonReq、
 * IM 握手设备串与内嵌 WebView 使用同一套虚拟安卓设备身份，避免泄露宿主机标识或各通道字段失配。
 */
export class ClientProfile {
  readonly id: string;
  readonly clientType: string;
  readonly clientTypeCode: number;
  readonly clientVersion: string;
  readonly osVersion: string;
  readonly brand: string;
  readonly model: string;
  readonly from: string;
  readonly defaultPhoneImei: string;
  readonly defaultNetType: string;
  readonly defaultNetTypeCode: number;
  readonly screenWidth: number;
  readonly screenHeight: number;
  readonly screenDensity: string;
  readonly mobileChromeVersion: string;
  readonly desktopChromeVersion: string;

  constructor(
    id: string,
    clientType: string,
    clientVersion: string,
    osVersion: string,
    brand: string,
    model: string,
    from: string,
    defaultPhoneImei: string = '000000000000000',
    defaultNetType: string = '1',
    screenWidth: number = 1080,
    screenHeight: number = 2340,
    screenDensity: string = '2.75',
    mobileChromeVersion: string = '131.0.0.0',
    desktopChromeVersion: string = '158.0.0.0'
  ) {
    this.id = id;
    this.clientType = clientType;
    const parsedType: number = Number.parseInt(clientType, 10);
    this.clientTypeCode = !Number.isNaN(parsedType) && parsedType > 0 ? parsedType : 2;
    this.clientVersion = clientVersion;
    this.osVersion = osVersion;
    this.brand = brand;
    this.model = model;
    this.from = from;
    this.defaultPhoneImei = defaultPhoneImei;
    this.defaultNetType = defaultNetType;
    const parsedNet: number = Number.parseInt(defaultNetType, 10);
    this.defaultNetTypeCode = !Number.isNaN(parsedNet) && parsedNet > 0 ? parsedNet : 1;
    this.screenWidth = screenWidth;
    this.screenHeight = screenHeight;
    this.screenDensity = screenDensity;
    this.mobileChromeVersion = mobileChromeVersion;
    this.desktopChromeVersion = desktopChromeVersion;
  }

  /** App 原生接口 User-Agent；允许在极少数协议需指定版本时单独覆盖版本号。 */
  appUserAgent(versionOverride: string = ''): string {
    const version: string = versionOverride.length > 0 ? versionOverride : this.clientVersion;
    return `bdtb for Android ${version}`;
  }

  /** 移动 Web / H5 / 内嵌 WebView User-Agent，与虚拟设备系统版本和机型保持一致。 */
  mobileWebUserAgent(): string {
    return `Mozilla/5.0 (Linux; Android ${this.osVersion}; ${this.brand} ${this.model})`
      + ` AppleWebKit/537.36 (KHTML, like Gecko) Chrome/${this.mobileChromeVersion} Mobile Safari/537.36`;
  }

  /** 桌面 Web / PC 签名接口 User-Agent。 */
  desktopWebUserAgent(): string {
    return `Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36`
      + ` (KHTML, like Gecko) Chrome/${this.desktopChromeVersion} Safari/537.36`;
  }
}

/** 默认伪装档位：红米 K90 国行版（Android 16 / 贴吧 22.12.1.1）。 */
export const DEFAULT_CLIENT_PROFILE: ClientProfile = new ClientProfile(
  'redmi_k90_cn',
  '2',
  '22.12.1.1',
  '16',
  'Redmi',
  '2510DRK44C',
  '1020011',
  '000000000000000',
  '1',
  1080,
  2340,
  '2.75',
  '131.0.0.0',
  '158.0.0.0'
);

let activeProfile: ClientProfile = DEFAULT_CLIENT_PROFILE;

export function getClientProfile(): ClientProfile {
  return activeProfile;
}

/** 切换进程级活动客户端伪装档位（预留扩展与测试注入入口）。 */
export function setClientProfile(profile: ClientProfile): void {
  activeProfile = profile;
}

export function resetClientProfile(): void {
  activeProfile = DEFAULT_CLIENT_PROFILE;
}
