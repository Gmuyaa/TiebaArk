/**
 * 外部 Deep Linking 路由桥接：
 * - EntryAbility 在 onCreate / onNewWant 投递 Want，不直接触碰 UI 或导航栈；
 * - Index 在 HdsNavigation 真实挂载（onAppear）后注册宿主交付函数，卸载时注销；
 * - 遵守首次启动免责声明门禁（未同意前只暂存，不跳转、不弹提示）；
 * - 不支持的外部链接仅轻提示，绝不回抛 openLink，避免与自身 Deep Link 回环。
 */
import { Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  ExternalLinkKind, ExternalLinkTarget, PendingExternalLinkDelivery, PendingExternalLinkQueue
} from '../model/ExternalLink';
import { NavigationService } from './AppNavigation';

const DOMAIN: number = 0x0000;
const TAG: string = 'ExternalLinkRouter';

export type ExternalLinkDeliverer = (target: ExternalLinkTarget) => void;

class ExternalLinkRouter {
  private queue: PendingExternalLinkQueue = new PendingExternalLinkQueue();
  private deliverer: ExternalLinkDeliverer | null = null;

  hasPending(): boolean {
    return this.queue.hasPending;
  }

  /** EntryAbility.onCreate / onNewWant 入口；仅记录目标种类，不记录原始链接文本。 */
  handleWant(want: Want | undefined, consentAccepted: boolean): void {
    if (want === undefined) {
      return;
    }
    const accepted: boolean = this.queue.enqueue(want.action, want.uri);
    if (!accepted) {
      return;
    }
    hilog.info(DOMAIN, TAG, 'queued external link revision=%{public}d', this.queue.revision);
    this.flush(consentAccepted);
  }

  /** HdsNavigation 挂载就绪后绑定交付函数并尝试消费挂起的外链。 */
  attachHost(deliverer: ExternalLinkDeliverer, consentAccepted: boolean): void {
    this.deliverer = deliverer;
    this.flush(consentAccepted);
  }

  detachHost(deliverer?: ExternalLinkDeliverer): void {
    if (deliverer === undefined || this.deliverer === deliverer) {
      this.deliverer = null;
    }
  }

  /** 免责声明确认完成后放行可能挂起的冷启动外链。 */
  onConsentAccepted(): void {
    this.flush(true);
  }

  private flush(consentAccepted: boolean): void {
    const activeDeliverer: ExternalLinkDeliverer | null = this.deliverer;
    const delivery: PendingExternalLinkDelivery | null =
      this.queue.takeIfReady(consentAccepted, activeDeliverer !== null);
    if (delivery === null || activeDeliverer === null) {
      return;
    }
    hilog.info(DOMAIN, TAG, 'delivering external link kind=%{public}d revision=%{public}d',
      delivery.target.kind, delivery.revision);
    activeDeliverer(delivery.target);
  }
}

export const externalLinkRouter: ExternalLinkRouter = new ExternalLinkRouter();

/** 在已挂载的 UIContext 中把外链目标压入共享导航栈。 */
export function dispatchExternalLinkTarget(target: ExternalLinkTarget, uiContext: UIContext): void {
  // 若当前 router 栈顶停留在 Settings / Login / WebLogin，先回到承载共享导航栈的 Index 页。
  try {
    const router = uiContext.getRouter();
    if (Number(router.getLength()) > 1) {
      router.back({ url: 'pages/Index' });
    }
  } catch (_) {
    // 退栈失败不阻断共享导航入栈
  }

  if (target.kind === ExternalLinkKind.THREAD) {
    NavigationService.openThreadDetail({
      tid: target.tid,
      targetPid: target.targetPid > 0 ? target.targetPid : undefined,
      targetIsSubPost: target.targetPid > 0 && target.targetIsSubPost ? true : undefined
    });
  } else if (target.kind === ExternalLinkKind.FORUM) {
    NavigationService.openForum({ forumName: target.forumName });
  } else if (target.kind === ExternalLinkKind.TOPIC) {
    NavigationService.openHotTopic({
      topicId: target.topicId,
      topicName: target.topicName
    });
  } else if (target.kind === ExternalLinkKind.USER) {
    NavigationService.openUser({
      uid: target.uid,
      portrait: target.portrait.length > 0 ? target.portrait : undefined
    });
  } else {
    try {
      uiContext.getPromptAction().showToast({
        message: '暂不支持打开此贴吧链接',
        duration: 2000
      });
    } catch (_) {}
  }
}
