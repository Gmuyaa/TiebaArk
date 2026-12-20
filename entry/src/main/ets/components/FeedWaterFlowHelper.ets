/**
 * WaterFlowSections 三分组（头部通栏 + 主体多列贴子流 + 底部加载通栏）构建与更新辅助。
 * 严格保证所有分组 itemsCount 非负且总和等于数据源总条数，避免 splice/update 静默失效。
 */

import { FeedGridMetrics } from '../common/appearance/ContainerLayout';

export interface FeedSectionsConfig {
  headerCount: number;
  feedCount: number;
  footerCount: number;
  metrics: FeedGridMetrics;
  fullBleedSingleColumn: boolean;
  onGetHeaderMainSize?: (index: number) => number;
  onGetFeedMainSize?: (feedIndex: number) => number;
  onGetFooterMainSize?: (index: number) => number;
}

/** 按配置同步 WaterFlowSections；返回是否成功更新。 */
export function syncFeedWaterFlowSections(sections: WaterFlowSections, config: FeedSectionsConfig): boolean {
  const headerCount: number = Math.max(0, Math.floor(config.headerCount));
  const feedCount: number = Math.max(0, Math.floor(config.feedCount));
  const footerCount: number = Math.max(0, Math.floor(config.footerCount));
  const cols: number = Math.max(1, Math.floor(config.metrics.columns));
  const hMargin: number = cols === 1 && config.fullBleedSingleColumn ? 0 : config.metrics.horizontalMargin;
  const rGap: number = cols === 1 && config.fullBleedSingleColumn ? 0 : config.metrics.rowGap;

  const list: SectionOptions[] = [];
  if (headerCount > 0) {
    list.push({
      itemsCount: headerCount,
      crossCount: 1,
      columnsGap: 0,
      rowsGap: 0,
      margin: { top: 0, bottom: 0, left: 0, right: 0 },
      onGetItemMainSizeByIndex: config.onGetHeaderMainSize
    });
  }
  if (feedCount > 0) {
    const offset: number = headerCount;
    list.push({
      itemsCount: feedCount,
      crossCount: cols,
      columnsGap: cols > 1 ? config.metrics.columnGap : 0,
      rowsGap: rGap,
      margin: { top: 0, bottom: 0, left: hMargin, right: hMargin },
      onGetItemMainSizeByIndex: config.onGetFeedMainSize !== undefined
        ? (index: number): number => config.onGetFeedMainSize!(Math.max(0, index - offset))
        : undefined
    });
  }
  if (footerCount > 0) {
    const footerOffset: number = headerCount + feedCount;
    list.push({
      itemsCount: footerCount,
      crossCount: 1,
      columnsGap: 0,
      rowsGap: 0,
      margin: { top: 0, bottom: 0, left: 0, right: 0 },
      onGetItemMainSizeByIndex: config.onGetFooterMainSize !== undefined
        ? (index: number): number => config.onGetFooterMainSize!(Math.max(0, index - footerOffset))
        : undefined
    });
  }

  const currentLen: number = sections.length();
  return sections.splice(0, currentLen, list);
}
