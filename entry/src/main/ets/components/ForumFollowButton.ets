import { common } from '@kit.AbilityKit';
import { router } from '@kit.ArkUI';
import { authSession } from '../auth/AuthSession';
import { themeModeStore } from '../common/appearance/ThemeModeStore';
import { AppTheme } from '../theme/Theme';
import { ensureForumIdentity, ForumIdentity, forumIdentity, toggleForumFollow } from '../viewmodel/ForumStateStore';
import { ForumActionButton } from './ForumActionButton';

/**
 * 吧的关注按钮（吧资料、吧广场）。状态来自 `ForumStateStore`：
 * 同一账号同一个吧与吧页头共享一份实例，关注/取关一次即可让所有挂载中的入口同步，
 * 不再各自发一次首页请求去确认关注关系。
 */
@ComponentV2
export struct ForumFollowButton {
  @Param targetId: number = 0;
  @Param targetName: string = '';
  /** 扁平无阴影胶囊态（吧资料页等纯色卡片内使用）。 */
  @Param flatStyle: boolean = false;
  @Local identity: ForumIdentity = new ForumIdentity();
  private auth = authSession;

  aboutToAppear(): void { this.bind(); }
  @Monitor('targetId', 'targetName', 'auth.snapshot')
  syncTarget(): void { this.bind(); }
  @Monitor('identity.verificationError')
  reportVerification(): void {
    if (this.identity.verificationError.length > 0) {
      this.getUIContext().getPromptAction().showToast({ message: this.identity.verificationError });
    }
  }
  private context(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }
  private bind(): void {
    const name: string = this.targetName.trim();
    if (this.targetId <= 0 && name.length === 0) { return; }
    const identity: ForumIdentity = forumIdentity(this.targetId, name);
    if (identity !== this.identity) { this.identity = identity; }
    void ensureForumIdentity(this.context(), this.targetId, name);
  }
  private async activate(): Promise<void> {
    if (!authSession.isLoggedIn()) { void this.getUIContext().getRouter().pushUrl({ url: 'pages/Login' }); return; }
    if (this.busy()) { return; }
    if (this.identity.known() && this.identity.follows()) {
      const confirm = await this.getUIContext().getPromptAction().showDialog({
        title: '取消关注', message: '确定取消关注这个吧吗？',
        buttons: [{ text: '保留关注', color: AppTheme.TEXT_SUB }, { text: '取消关注', color: AppTheme.ACCENT_DARK }]
      });
      if (confirm.index !== 1) { return; }
    }
    const message: string = await toggleForumFollow(this.context(), this.targetId, this.targetName.trim());
    if (message.length > 0) {
      this.getUIContext().getPromptAction().showToast({ message });
    }
  }
  private busy(): boolean {
    return this.identity.pending || this.identity.reading ||
      (this.identity.verifying && !this.identity.known());
  }
  /** 进行中只由按钮内的转圈表示，文案保持状态本身，不加「…中…」字样。 */
  private label(): string {
    if (!this.identity.known()) { return '重试'; }
    return this.identity.follows() ? '已关注' : '关注';
  }
  private followedAppearance(): boolean {
    return this.identity.known() && this.identity.follows() && !this.identity.pending;
  }
  private flatForeground(): ResourceColor {
    return this.followedAppearance() || (!this.identity.known() && !this.busy()) ? AppTheme.TEXT_SUB : AppTheme.ON_ACCENT;
  }

  private flatBackground(): ResourceColor {
    if (this.followedAppearance() || (!this.identity.known() && !this.busy())) {
      return themeModeStore.isDark ? '#14FFFFFF' : '#0D000000';
    }
    return AppTheme.ACCENT;
  }

  @Builder
  FlatFollowCapsule() {
    Column() {
      Row({ space: 4 }) {
        if (this.busy()) {
          LoadingProgress().width(12).height(12).color(this.flatForeground()).accessibilityLevel('no')
        } else {
          SymbolGlyph(!this.identity.known() ? $r('sys.symbol.arrow_clockwise') :
            (this.followedAppearance() ? $r('sys.symbol.checkmark') : $r('sys.symbol.plus')))
            .fontSize(12).fontWeight(FontWeight.Medium)
            .fontColor([this.flatForeground()]).accessibilityLevel('no')
        }
        Text(this.label()).fontSize(13).fontWeight(FontWeight.Medium)
          .fontColor(this.flatForeground()).maxLines(1)
      }
      .constraintSize({ minWidth: 74 }).height(32).padding({ left: 12, right: 12 })
      .borderRadius(16).backgroundColor(this.flatBackground())
      .border(this.followedAppearance() || (!this.identity.known() && !this.busy()) ? {
        width: 0.5,
        color: themeModeStore.isDark ? '#1FFFFFFF' : '#12000000'
      } : { width: 0, color: Color.Transparent })
      .justifyContent(FlexAlign.Center).alignItems(VerticalAlign.Center)
    }
    .constraintSize({ minHeight: 44 }).justifyContent(FlexAlign.Center).flexShrink(0)
    .accessibilityGroup(true).accessibilityText(`${this.targetName}，${this.label()}`)
    .onClick((): void => { void this.activate(); })
  }

  build() {
    if (this.targetId > 0 || this.targetName.trim().length > 0) {
      if (this.flatStyle) {
        this.FlatFollowCapsule()
      } else {
        ForumActionButton({ label: this.label(), busy: this.busy(), completed: this.followedAppearance(),
          retry: !this.identity.known() && !this.busy(),
          accessibilityLabel: `${this.targetName}，${this.label()}`,
          onTap: (): void => { void this.activate(); } })
      }
    }
  }
}
