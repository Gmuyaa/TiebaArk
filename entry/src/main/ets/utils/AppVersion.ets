import { bundleManager } from '@kit.AbilityKit';

export interface AppVersionInfo {
  versionName: string;
  versionCode: string;
}

let cachedVersion: AppVersionInfo | undefined = undefined;

/** 从系统包管理器同步读取 AppScope/app.json5 中的版本信息（唯一真值源）。 */
export function getAppVersionInfo(): AppVersionInfo {
  if (cachedVersion !== undefined) {
    return cachedVersion;
  }
  try {
    const info: bundleManager.BundleInfo =
      bundleManager.getBundleInfoForSelfSync(bundleManager.BundleFlag.GET_BUNDLE_INFO_DEFAULT);
    cachedVersion = {
      versionName: info.versionName ?? '',
      versionCode: info.versionCode > 0 ? `${info.versionCode}` : ''
    };
    return cachedVersion;
  } catch (_err) {
    return { versionName: '', versionCode: '' };
  }
}
