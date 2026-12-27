/** 评论长按与屏蔽占位宿主；菜单和选词统一上收至页面级 CommentActionSheet，零列表弹层开销。 */

import { common } from '@kit.AbilityKit';
import { AuthSession, authSession } from '../auth/AuthSession';
import { CommentTarget } from '../model/CommentAction';
import { DetailTheme } from '../theme/Theme';
import { threadBlockStore } from '../utils/ThreadBlockStore';
import { AuthorBlockVM, authorBlockAction } from '../viewmodel/AuthorBlockVM';
import { syncImBlacklistMask } from '../viewmodel/BlacklistVM';
import { CommentActionRequest, CommentActionSheetState } from './CommentActionSheet';

@ComponentV2
export struct CommentActionHost {
  @Require @Param target: CommentTarget;
  @Param actionSheet: CommentActionSheetState | undefined = undefined;
  @Param canDelete: boolean = false;
  @Param deletePending: boolean = false;
  @Param canReply: boolean = false;
  @Param canToggleOnlyAuthor: boolean = false;
  @Param onlyAuthorActive: boolean = false;
  @Event onDelete: () => void = (): void => {};
  @Event onReply: () => void = (): void => {};
  @Event onOpenAuthor: () => void = (): void => {};
  @Event onToggleOnlyAuthor: () => void = (): void => {};
  @BuilderParam content: () => void = this.emptyContent;
  @Local blockVM: AuthorBlockVM | undefined = undefined;
  @Local auth: AuthSession = authSession;
  private busy: boolean = false;
  private alive: boolean = false;
  private loadTimer: number = -1;

  aboutToAppear(): void {
    this.alive = true;
    this.bindAuthor();
    this.scheduleBlockLoad();
  }

  aboutToDisappear(): void {
    this.alive = false;
    if (this.loadTimer >= 0) {
      clearTimeout(this.loadTimer);
      this.loadTimer = -1;
    }
  }

  aboutToRecycle(): void {
    this.alive = false;
    if (this.loadTimer >= 0) {
      clearTimeout(this.loadTimer);
      this.loadTimer = -1;
    }
  }

  aboutToReuse(): void {
    this.alive = true;
    this.bindAuthor();
  }

  @Monitor('target', 'auth.snapshot', 'auth.sessionRevision')
  bindAuthor(): void {
    if (this.target.isMainPost || this.target.author.id <= 0) {
      if (this.blockVM !== undefined) { this.blockVM = undefined; }
      return;
    }
    const vm: AuthorBlockVM = authorBlockAction(this.target.author.id);
    if (vm !== this.blockVM) { this.blockVM = vm; }
    this.scheduleBlockLoad();
  }

  /** 延迟至停稳再核对拉黑态，避免全列表挂 onVisibleAreaChange 在滚动/回顶时集中触发几十个回调。 */
  private scheduleBlockLoad(): void {
    if (this.loadTimer >= 0) {
      clearTimeout(this.loadTimer);
      this.loadTimer = -1;
    }
    if (!this.alive || this.target.isMainPost || this.target.author.id <= 0 || !authSession.isLoggedIn()) {
      return;
    }
    const vm: AuthorBlockVM | undefined = this.blockVM;
    if (vm === undefined || vm.known) {
      return;
    }
    this.loadTimer = setTimeout((): void => {
      this.loadTimer = -1;
      if (!this.alive || this.target.isMainPost || this.blockVM === undefined) { return; }
      void this.blockVM.load(this.context());
    }, 220);
  }

  private context(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  private toast(message: string): void {
    try { this.getUIContext().getPromptAction().showToast({ message }); } catch (_) {}
  }

  private openMenu(): void {
    if (this.actionSheet === undefined) { return; }
    const req: CommentActionRequest = new CommentActionRequest();
    req.target = this.target;
    req.canDelete = this.canDelete;
    req.deletePending = this.deletePending;
    req.canReply = this.canReply;
    req.canToggleOnlyAuthor = this.canToggleOnlyAuthor;
    req.onlyAuthorActive = this.onlyAuthorActive;
    req.onDelete = this.onDelete;
    req.onReply = this.canReply ? this.onReply : undefined;
    req.onOpenAuthor = this.target.author.id > 0 ? this.onOpenAuthor : undefined;
    req.onToggleOnlyAuthor = this.canToggleOnlyAuthor ? this.onToggleOnlyAuthor : undefined;
    this.actionSheet.openActions(req, true, this.auth);
  }

  private async unmute(): Promise<void> {
    if (this.busy || this.blockVM === undefined) { return; }
    const vm: AuthorBlockVM = this.blockVM;
    this.busy = true;
    try {
      const message: string = await vm.set(this.context(), false);
      if (message.length > 0) {
        this.toast(message);
      } else if (vm.known && !vm.blocked) {
        void syncImBlacklistMask(this.context(), String(this.target.author.id), false);
        void threadBlockStore.forgetBlockedUser(this.context(), this.target.author.id);
      }
    } catch (_) {
      this.toast('取消拉黑失败，请重试');
    } finally {
      this.busy = false;
    }
  }

  @Builder
  emptyContent() {}

  build() {
    Column() {
      if (!this.target.isMainPost && this.blockVM !== undefined && this.blockVM.known && this.blockVM.blocked) {
        Row({ space: 12 }) {
          Text('已屏蔽该作者的评论')
            .fontSize(12)
            .fontColor(DetailTheme.TEXT_SUB)
            .layoutWeight(1)
          Text('取消屏蔽')
            .fontSize(12)
            .fontColor(DetailTheme.ACCENT)
            .constraintSize({ minHeight: 40 })
            .onClick((): void => { void this.unmute(); })
        }
        .width('100%')
        .padding({ left: 16, right: 16 })
      } else {
        Column() { this.content(); }
          .width('100%')
          .gesture(
            LongPressGesture({ duration: 420, repeat: false })
              .onAction((): void => { this.openMenu(); })
          )
      }
    }
    .width('100%')
    .id(`commentAction_${this.target.pid}`)
  }
}
