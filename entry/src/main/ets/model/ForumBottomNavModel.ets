/**
 * 贴吧吧页底部液态玻璃导航（方案 B）槽位状态机（纯逻辑，无平台依赖）。
 *
 * 规则：
 * 1. 绝不修改源数组 `allPartitions`，仅计算视图渲染槽位。
 * 2. 小吧自适应（`allPartitions.length <= 3`）：按原序平铺渲染，不启用动态槽，自动隐藏展开按钮 `⌃`。
 * 3. 大吧方案 B（`allPartitions.length > 3`）：固定 3 槽 + 右侧展开按钮 `⌃`：
 *    - 槽位 1（锁死）：优先「最新」（`tab.isLatest` 或名称含「最新」），兜底首项。
 *    - 槽位 2（锁死）：优先「热门」（名称含「热门」且非槽位 1），兜底剩余首项。
 *    - 槽位 3（动态槽）：优先 `dynamicSlotId`；若未指定或不在剩余项中，优先「精华」（名称含「精华」），再兜底剩余首项。
 *    - 定点替换：用户在弹层选中非槽位 1/2 的分区时，调用方将 `dynamicSlotId` 设为该分区 id。
 *    - 切回不复位：用户点回槽位 1/2 时，保留 `dynamicSlotId` 不变。
 */

import { ForumTab } from './ThreadList';

export interface VisibleTabsResult {
  /** 视图渲染的分区列表（小吧 <= 3 项，大吧固定 3 项）。 */
  slots: ForumTab[];
  /** 是否显示右侧展开按钮 `⌃`（仅大吧 > 3 时为 true）。 */
  showExpandButton: boolean;
  /** 槽位 1 的分区 id（大吧锁死位 1）。 */
  lockedSlot1Id: number;
  /** 槽位 2 的分区 id（大吧锁死位 2）。 */
  lockedSlot2Id: number;
  /** 当前实际落在动态槽（槽位 3）的分区 id。 */
  resolvedDynamicSlotId: number;
}

function isLatestTab(tab: ForumTab): boolean {
  return tab.isLatest || tab.name.trim() === '最新' || tab.name.includes('最新');
}

function isHotTab(tab: ForumTab): boolean {
  const name: string = tab.name.trim();
  return name === '热门' || name.includes('热门');
}

function isGoodTab(tab: ForumTab): boolean {
  const name: string = tab.name.trim();
  return name === '精华' || name.includes('精华');
}

/** 只有「热门」和「精华」两个分区不显示排序按钮，其他分区都显示。 */
export function shouldShowSortButton(allPartitions: ForumTab[], activeId: number): boolean {
  if (allPartitions.length === 0) { return false; }
  const activeTab: ForumTab | undefined = allPartitions.find((tab: ForumTab): boolean => tab.id === activeId)
    ?? allPartitions[0];
  if (activeTab === undefined) { return false; }
  return !isHotTab(activeTab) && !isGoodTab(activeTab);
}

export function computeVisibleTabs(
  allPartitions: ForumTab[],
  activeId: number,
  dynamicSlotId: number
): VisibleTabsResult {
  if (allPartitions.length === 0) {
    return {
      slots: [],
      showExpandButton: false,
      lockedSlot1Id: 0,
      lockedSlot2Id: 0,
      resolvedDynamicSlotId: 0
    };
  }

  // 小吧自适应：<= 3 个分区直接按原序平铺，不启用动态槽，自动隐藏展开按钮。
  if (allPartitions.length <= 3) {
    return {
      slots: allPartitions.slice(),
      showExpandButton: false,
      lockedSlot1Id: allPartitions[0].id,
      lockedSlot2Id: allPartitions.length > 1 ? allPartitions[1].id : 0,
      resolvedDynamicSlotId: allPartitions.length > 2 ? allPartitions[2].id : 0
    };
  }

  // 槽位 1（锁死）：优先「最新」，兜底第 0 项。
  const slot1: ForumTab = allPartitions.find((tab: ForumTab): boolean => isLatestTab(tab)) ?? allPartitions[0];

  // 槽位 2（锁死）：优先「热门」（排除槽位 1），兜底剩余首项。
  const slot2: ForumTab = allPartitions.find((tab: ForumTab): boolean => tab.id !== slot1.id && isHotTab(tab))
    ?? allPartitions.find((tab: ForumTab): boolean => tab.id !== slot1.id)
    ?? allPartitions[1];

  const remaining: ForumTab[] = allPartitions.filter((tab: ForumTab): boolean =>
    tab.id !== slot1.id && tab.id !== slot2.id
  );

  // 槽位 3（动态槽）：
  // 1) 若当前选中项本身就在剩余项中，优先确保可见（覆盖外部首次进入直接定位到某子分区的场景）。
  // 2) 否则优先沿用 dynamicSlotId（切回最新/热门时不复位）。
  // 3) 初始默认优先「精华」，再兜底剩余首项。
  let slot3: ForumTab | undefined = undefined;
  if (activeId > 0 && activeId !== slot1.id && activeId !== slot2.id) {
    slot3 = remaining.find((tab: ForumTab): boolean => tab.id === activeId);
  }
  if (slot3 === undefined && dynamicSlotId > 0) {
    slot3 = remaining.find((tab: ForumTab): boolean => tab.id === dynamicSlotId);
  }
  if (slot3 === undefined) {
    slot3 = remaining.find((tab: ForumTab): boolean => isGoodTab(tab)) ?? remaining[0];
  }

  const slots: ForumTab[] = slot3 !== undefined ? [slot1, slot2, slot3] : [slot1, slot2];
  return {
    slots,
    showExpandButton: true,
    lockedSlot1Id: slot1.id,
    lockedSlot2Id: slot2.id,
    resolvedDynamicSlotId: slot3 !== undefined ? slot3.id : 0
  };
}
