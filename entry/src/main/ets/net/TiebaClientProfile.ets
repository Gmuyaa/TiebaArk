/**
 * 兼容旧静态访问入口，实际统一委托给 `ClientProfile`。
 * 新代码优先直接读取 `getClientProfile()`。
 */
import { ClientProfile, getClientProfile } from './ClientProfile';

export class TiebaClientProfile {
  static current(): ClientProfile {
    return getClientProfile();
  }

  static get CLIENT_TYPE(): string {
    return getClientProfile().clientType;
  }

  static get CLIENT_VERSION(): string {
    return getClientProfile().clientVersion;
  }

  static get USER_AGENT(): string {
    return getClientProfile().appUserAgent();
  }

  static get MOBILE_WEB_USER_AGENT(): string {
    return getClientProfile().mobileWebUserAgent();
  }

  static get DESKTOP_WEB_USER_AGENT(): string {
    return getClientProfile().desktopWebUserAgent();
  }

  static get OS_VERSION(): string {
    return getClientProfile().osVersion;
  }

  static get BRAND(): string {
    return getClientProfile().brand;
  }

  static get MODEL(): string {
    return getClientProfile().model;
  }

  static get FROM(): string {
    return getClientProfile().from;
  }

  static appUserAgent(versionOverride: string = ''): string {
    return getClientProfile().appUserAgent(versionOverride);
  }
}
