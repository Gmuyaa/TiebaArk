import { PostItem } from './ThreadDetail';

/**
 * 楼层列表的增量数据源。
 *
 * 不能退回 `@Trace` 数组整体替换：那样每次追加一页都要重建整段列表，List 重新测量所有
 * 子项高度，滚动位置会跟着动。`LazyForEach` + `onDataAdd` 只告诉列表「末尾多了 N 项」，
 * 已有项保持原位，这是 ArkUI 维护滚动位置的标准做法。
 */
export class FloorDataSource implements IDataSource {
  private items: PostItem[] = [];
  private listeners: DataChangeListener[] = [];

  totalCount(): number {
    return this.items.length;
  }

  getData(index: number): PostItem {
    return this.items[index];
  }

  registerDataChangeListener(listener: DataChangeListener): void {
    if (this.listeners.indexOf(listener) < 0) {
      this.listeners.push(listener);
    }
  }

  unregisterDataChangeListener(listener: DataChangeListener): void {
    const at: number = this.listeners.indexOf(listener);
    if (at >= 0) {
      this.listeners.splice(at, 1);
    }
  }

  /** 整表替换：首屏、刷新、切换排序、定位回复。 */
  reset(items: PostItem[]): void {
    this.items = items.slice();
    for (let i = 0; i < this.listeners.length; i++) {
      this.listeners[i].onDataReloaded();
    }
  }

  /** 尾部追加：逐项通知新增，已有项不动。 */
  append(items: PostItem[]): void {
    if (items.length === 0) {
      return;
    }
    const start: number = this.items.length;
    this.items = this.items.concat(items);
    for (let i = 0; i < items.length; i++) {
      for (let j = 0; j < this.listeners.length; j++) {
        this.listeners[j].onDataAdd(start + i);
      }
    }
  }

  /** 单点局部插入：仅通知该位置新增一项，严禁整表 reload。 */
  insertAt(index: number, item: PostItem): number {
    const clamped: number = Math.max(0, Math.min(index, this.items.length));
    this.items.splice(clamped, 0, item);
    for (let i = 0; i < this.listeners.length; i++) {
      this.listeners[i].onDataAdd(clamped);
    }
    return clamped;
  }

  /** 按 pid 单点移除：仅通知该位置删除一项，避免重刷整表。 */
  removeByPid(pid: number): number {
    const idx: number = this.items.findIndex((item: PostItem): boolean => item.pid === pid);
    if (idx < 0) {
      return -1;
    }
    this.items.splice(idx, 1);
    for (let i = 0; i < this.listeners.length; i++) {
      this.listeners[i].onDataDelete(idx);
    }
    return idx;
  }

  /** 按 pid 单点更新：替换该位置数据并仅通知该项重绘。 */
  replaceByPid(pid: number, item: PostItem): number {
    const idx: number = this.items.findIndex((row: PostItem): boolean => row.pid === pid);
    if (idx < 0) {
      return -1;
    }
    this.items[idx] = item;
    for (let i = 0; i < this.listeners.length; i++) {
      this.listeners[i].onDataChange(idx);
    }
    return idx;
  }
}
