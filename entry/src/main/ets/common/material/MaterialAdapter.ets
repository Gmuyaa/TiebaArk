/**
 * 统一材质能力适配层（MaterialAdapter）。
 * 收口 uiMaterial 与 hdsMaterial 的系统能力检测与环境光感联动策略，
 * 设置页与业务组件仅读取布尔能力位，不直接暴露底层 SDK 细节。
 */
import { hilog } from '@kit.PerformanceAnalysisKit';
import { hdsMaterial } from '@kit.UIDesignKit';
import { motionStore } from '../appearance/MotionStore';
import { immersiveMaterialSummary } from './MaterialConfig';
import { materialManager } from './MaterialManager';
import {
  ambientLightFactorOf,
  isAmbientLightEnabledForLevel,
  isFlowLightEnabledForLevel
} from './MaterialStrength';

const DOMAIN: number = 0x0000;
const TAG: string = 'TiebaMaterialAdapter';

@ObservedV2
export class MaterialAdapter {
  @Trace systemMaterialTypes: number[] = [];
  /** 悬浮发帖/刷新按钮被按住时为 true，仅在按压期间激活卡片点光源受光，避免日常刷贴每帧走受光着色管线。 */
  @Trace pressLightActive: boolean = false;

  setPressLightActive(active: boolean): void {
    if (this.pressLightActive !== active) {
      this.pressLightActive = active;
    }
  }

  /** 当前系统是否支持材质厚度调节（底层 uiMaterial 能力位）。 */
  get supportsThickness(): boolean {
    return materialManager.useArkUI;
  }

  /** 在已就绪的 UIContext 作用域内刷新系统材质能力位。 */
  refreshInUiScope(): void {
    materialManager.refreshCapabilities();
  }

  /** 启动阶段探测设备支持的 HDS 材质类型（不依赖 UI 作用域）。 */
  probeSystemMaterialTypes(): number[] {
    try {
      const supported: number[] = hdsMaterial.getSystemMaterialTypes() as number[];
      this.systemMaterialTypes = supported;
      hilog.info(DOMAIN, TAG, 'system material types: %{public}s', JSON.stringify(supported));
      return supported;
    } catch (e) {
      this.systemMaterialTypes = [];
      hilog.warn(DOMAIN, TAG, 'getSystemMaterialTypes failed: %{public}s', String(e));
      return [];
    }
  }

  /** 环境光感特效（点光源与受光）是否启用：随「沉浸材质 → 材质等级」联动，流畅档或关闭动效时降级。 */
  ambientLightEnabled(): boolean {
    return !motionStore.isOff() && isAmbientLightEnabledForLevel(materialManager.hdsLevel);
  }

  /** 计算点光源实际强度：精美/自动全量，轻柔柔和衰减，流畅/关闭动效为 0。 */
  ambientLightIntensity(baseIntensity: number = 0.8): number {
    if (motionStore.isOff()) {
      return 0;
    }
    return baseIntensity * ambientLightFactorOf(materialManager.hdsLevel);
  }

  /** 边缘/背景流光是否启用：仅自动与精美档启用，轻柔/流畅/关闭动效降级关闭。 */
  flowLightEnabled(): boolean {
    return !motionStore.isOff() && isFlowLightEnabledForLevel(materialManager.hdsLevel);
  }

  /** 外观页「沉浸材质」组合摘要（如「超薄 · 精美」；不支持厚度时仅展示等级）。 */
  summary(): string {
    return immersiveMaterialSummary(
      materialManager.mode,
      materialManager.hdsLevel,
      this.supportsThickness
    );
  }
}

export const materialAdapter: MaterialAdapter = new MaterialAdapter();
