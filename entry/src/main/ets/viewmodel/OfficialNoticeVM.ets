/**
 * 官方系统消息页的只读状态：从 ChatStore 的官方区（type=30）与系统摘要（type=8）组装条目。
 *
 * 边界：只读；不发已读、不拉历史、不落盘；换号即清空。
 */

import { common } from '@kit.AbilityKit';
import { ChatMessage } from '../model/Chat';
import { OfficialNoticeItem, buildOfficialNotices } from '../model/OfficialNotice';
import { chatStore } from './ChatStore';
import { loggedInSessionKey } from './SessionOwner';

@ObservedV2
export class OfficialNoticeVM {
  @Trace items: OfficialNoticeItem[] = [];
  @Trace loaded: boolean = false;
  @Trace loading: boolean = false;
  @Trace error: string = '';
  private inflight: Promise<void> | undefined = undefined;
  private owner: string = '';

  /** 进页/下拉刷新：并发调用复用同一请求；失败保留上一次已确认结果。 */
  async refresh(context: common.UIAbilityContext): Promise<void> {
    if (this.inflight !== undefined) { return this.inflight; }
    const owner: string = loggedInSessionKey();
    if (owner !== this.owner) { this.clear(); this.owner = owner; }
    if (owner.length === 0) { this.loaded = true; return; }
    this.loading = true;
    this.error = '';
    this.inflight = this.load(context, owner);
    try { await this.inflight; } finally { this.inflight = undefined; }
  }

  private async load(context: common.UIAbilityContext, owner: string): Promise<void> {
    try {
      const failure: string = await chatStore.refreshOfficial(context);
      if (owner !== loggedInSessionKey() || owner !== this.owner) { return; }
      if (failure.length > 0) {
        this.error = failure;
        return;
      }
      this.items = this.assemble();
      this.loaded = true;
    } catch (err) {
      this.error = '官方消息读取失败，请重试';
    } finally {
      if (owner === this.owner) { this.loading = false; }
    }
  }

  private assemble(): OfficialNoticeItem[] {
    const messages: ChatMessage[] = chatStore.officialAllMessages();
    const summary: string = chatStore.systemSummary();
    return buildOfficialNotices(messages, summary);
  }

  reset(): void { this.clear(); this.owner = ''; }

  private clear(): void {
    this.items = [];
    this.loaded = false;
    this.loading = false;
    this.error = '';
  }
}

export const officialNoticeVM: OfficialNoticeVM = new OfficialNoticeVM();
