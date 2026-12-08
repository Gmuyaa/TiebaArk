/** 材质配置与偏好的统一管理入口。参数与槽位映射由 MaterialConfig 提供；mode 与 hdsLevel 使用独立 @Trace。 */

import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { uiMaterial } from '@kit.ArkUI';
import { motionStore } from '../appearance/MotionStore';
import { visualThemeStore } from '../appearance/VisualThemeStore';
import { themeModeStore } from '../appearance/ThemeModeStore';
import { AppTheme } from '../../theme/Theme';
import {
  DEFAULT_MODE, HdsMaterialEffect, MaterialMode, MaterialSlot,
  MATERIAL_KEY_MODE, MATERIAL_KEY_HDS_LEVEL, MATERIAL_STORE,
  immersiveStyleOf, hdsLevelOf, hdsTypeOf, modeLabel, normalizeMode, resolveMode
} from './MaterialConfig';
import { DEFAULT_HDS_LEVEL, HdsMaterialLevelPref, normalizeHdsLevel } from './MaterialStrength';

const DOMAIN: number = 0x0000;
const TAG: string = 'TiebaMaterial';

type MaterialCache = Map<string, uiMaterial.ImmersiveMaterial>;

@ObservedV2
export class MaterialManager {
  @Trace mode: MaterialMode = DEFAULT_MODE;
  @Trace hdsLevel: HdsMaterialLevelPref = DEFAULT_HDS_LEVEL;
  @Trace saveError: string = '';
  /** 由已就绪页面的 UI 作用域检测；ArkUI 不可用时悬浮面才回退 HDS。 */
  @Trace useArkUI: boolean = true;

  private cache: MaterialCache = new Map<string, uiMaterial.ImmersiveMaterial>();
  private loaded: boolean = false;
  private appearanceKey: string = '';
  private writes: Promise<void> = Promise.resolve();
  private revisions: Map<string, number> = new Map<string, number>();
  private failedKeys: Set<string> = new Set<string>();

  async load(context: common.UIAbilityContext): Promise<void> {
    if (this.loaded) {
      return;
    }
    const modeRevision: number = this.revisions.get(MATERIAL_KEY_MODE) ?? 0;
    const hdsRevision: number = this.revisions.get(MATERIAL_KEY_HDS_LEVEL) ?? 0;
    try {
      const store: preferences.Preferences = await preferences.getPreferences(context, MATERIAL_STORE);
      const raw: number = (await store.get(MATERIAL_KEY_MODE, DEFAULT_MODE as number)) as number;
      const rawHds: number = (await store.get(MATERIAL_KEY_HDS_LEVEL, DEFAULT_HDS_LEVEL as number)) as number;
      if (modeRevision === (this.revisions.get(MATERIAL_KEY_MODE) ?? 0)) { this.mode = normalizeMode(raw); }
      if (hdsRevision === (this.revisions.get(MATERIAL_KEY_HDS_LEVEL) ?? 0)) {
        this.hdsLevel = normalizeHdsLevel(rawHds);
      }
      this.loaded = true;
      hilog.info(DOMAIN, TAG, 'material mode loaded: %{public}s', this.describe());
    } catch (e) {
      this.loaded = true;
      hilog.warn(DOMAIN, TAG, 'material mode load failed, fallback to SYSTEM: %{public}s', String(e));
    }
  }

  /**
   * 仅由已就绪页面通过 UIContext.runScopedTask 调用（经由 MaterialAdapter 统一收口）。
   */
  refreshCapabilities(): void {
    try {
      this.useArkUI = uiMaterial.isImmersiveMaterialSupported();
      hilog.info(DOMAIN, TAG, 'ArkUI material capability in UI scope: %{public}s', `${this.useArkUI}`);
    } catch (error) {
      this.useArkUI = false;
      hilog.warn(DOMAIN, TAG, 'ArkUI material capability query failed: %{public}s', String(error));
    }
  }

  async setMode(mode: MaterialMode, context: common.UIAbilityContext): Promise<void> {
    const next: MaterialMode = normalizeMode(mode as number);
    if (next === this.mode) {
      if (this.failedKeys.has(MATERIAL_KEY_MODE)) { await this.saveValue(MATERIAL_KEY_MODE, next, context); }
      return;
    }
    this.mode = next;
    this.cache.clear();
    hilog.info(DOMAIN, TAG, 'material mode -> %{public}s', `${next}(${modeLabel(next)})`);
    await this.saveValue(MATERIAL_KEY_MODE, next, context);
  }

  async setHdsLevel(level: HdsMaterialLevelPref, context: common.UIAbilityContext): Promise<void> {
    const next: HdsMaterialLevelPref = normalizeHdsLevel(level as number);
    if (next === this.hdsLevel) {
      if (this.failedKeys.has(MATERIAL_KEY_HDS_LEVEL)) {
        await this.saveValue(MATERIAL_KEY_HDS_LEVEL, next, context);
      }
      return;
    }
    this.hdsLevel = next;
    await this.saveValue(MATERIAL_KEY_HDS_LEVEL, next, context);
  }

  private async saveValue(key: string, value: number, context: common.UIAbilityContext): Promise<void> {
    const revision: number = (this.revisions.get(key) ?? 0) + 1;
    this.revisions.set(key, revision);
    const operation: Promise<void> = this.writes.then(async (): Promise<void> => {
      const store: preferences.Preferences = await preferences.getPreferences(context, MATERIAL_STORE);
      await store.put(key, value);
      await store.flush();
    });
    this.writes = operation.catch(() => {});
    try {
      await operation;
      if (revision === this.revisions.get(key)) { this.failedKeys.delete(key); }
    } catch (e) {
      if (revision === this.revisions.get(key)) { this.failedKeys.add(key); }
      hilog.warn(DOMAIN, TAG, 'material preference save failed: %{public}s', String(e));
    }
    this.saveError = this.failedKeys.size > 0
      ? '材质设置本次已生效，保存失败，重启后可能恢复旧值' : '';
  }

  async retrySave(context: common.UIAbilityContext): Promise<void> {
    const retryMode: boolean = this.failedKeys.has(MATERIAL_KEY_MODE);
    const retryHds: boolean = this.failedKeys.has(MATERIAL_KEY_HDS_LEVEL);
    const operations: Promise<void>[] = [];
    if (retryMode) { operations.push(this.saveValue(MATERIAL_KEY_MODE, this.mode, context)); }
    if (retryHds) { operations.push(this.saveValue(MATERIAL_KEY_HDS_LEVEL, this.hdsLevel, context)); }
    await Promise.all(operations);
  }

  modeOf(slot: MaterialSlot): MaterialMode {
    return resolveMode(slot, this.mode);
  }

  officialOf(slot: MaterialSlot, applyShadow: boolean = true, forceStatic: boolean = false): uiMaterial.ImmersiveMaterial | undefined {
    if (!this.useArkUI) {
      return undefined;
    }
    const interactive: boolean = !forceStatic && motionStore.isFull();
    const light: boolean = !forceStatic && motionStore.touchGlowEnabled();
    const appearanceKey: string = `${visualThemeStore.theme}:${themeModeStore.isDark}:${this.mode}:${interactive}:${light}`;
    if (appearanceKey !== this.appearanceKey) {
      this.cache.clear();
      this.appearanceKey = appearanceKey;
    }
    const mode: MaterialMode = this.modeOf(slot);
    const key: string = `${slot}:${mode}:${applyShadow}:${interactive}:${light}`;
    const hit: uiMaterial.ImmersiveMaterial | undefined = this.cache.get(key);
    if (hit !== undefined) {
      return hit;
    }
    const created: uiMaterial.ImmersiveMaterial = new uiMaterial.ImmersiveMaterial({
      style: immersiveStyleOf(mode),
      applyShadow: applyShadow,
      interactive: interactive,
      lightEffect: light && slot !== MaterialSlot.COMPOSE_BUTTON ? { color: AppTheme.TOUCH_LIGHT } : null,
      materialColor: slot === MaterialSlot.FORUM_TAB_SELECTION ? AppTheme.MATERIAL_TINT :
        (slot === MaterialSlot.COMPOSE_BUTTON ? AppTheme.COMPOSE_TINT : undefined)
    });
    this.cache.set(key, created);
    return created;
  }

  hdsEffectOf(_slot: MaterialSlot): HdsMaterialEffect {
    return {
      materialType: hdsTypeOf(MaterialMode.SYSTEM),
      materialLevel: hdsLevelOf(this.hdsLevel)
    };
  }

  describe(): string {
    return `backend=${this.useArkUI ? 'ArkUI' : 'HDS'},mode=${this.mode}(${modeLabel(this.mode)})`;
  }
}

export const materialManager: MaterialManager = new MaterialManager();
