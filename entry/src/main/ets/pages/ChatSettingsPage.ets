/**
 * 私信「消息设置」页：透明顶栏（无底色）+ 四组圆角卡片（用户信息、免打扰/置顶、清空聊天记录、拉黑/举报）。
 */

import { common } from '@kit.AbilityKit';
import { HdsNavDestination } from '@kit.UIDesignKit';
import { themeModeStore } from '../common/appearance/ThemeModeStore';
import { topBarBlurStore } from '../common/appearance/TopBarBlurStore';
import { buildHdsTitleBarBlurStyle } from '../common/appearance/TopBarBlurStyleBuilder';
import { TopBarFogScrim, isTopFogTriggered } from '../components/TopBarBlurScrim';
import { UserApi } from '../api/UserApi';
import { PublicProfileResponse } from '../api/ApiResponses';
import { authSession } from '../auth/AuthSession';
import { AvatarComponent } from '../components/AvatarComponent';
import { GlassBackButton } from '../components/GlassBackButton';
import { portraitUrl } from '../model/ThreadDetail';
import { ChatSettingsParams, NavigationService } from '../navigation/AppNavigation';
import { AppTheme } from '../theme/Theme';
import { DeviceIdentity } from '../utils/DeviceIdentity';
import { STATUS_BAR_FALLBACK_VP, readStatusBarVp } from '../utils/SafeArea';
import { chatStore } from '../viewmodel/ChatStore';

const NAV_BAR_HEIGHT: number = 52;

@ComponentV2
export struct ChatSettingsPage {
  @Param routeParams: ChatSettingsParams | undefined = undefined;
  @Local statusBarH: number = STATUS_BAR_FALLBACK_VP;
  @Local private topFogVisible: boolean = false;
  private scroller: Scroller = new Scroller();
  @Local muted: boolean = false;
  @Local pinned: boolean = false;
  @Local peerIntro: string = '';
  @Local peerTiebaUid: string = '';
  @Local profileLoaded: boolean = false;
  private groupIdText: string = '';
  private peerUidText: string = '';
  private peerName: string = '';
  private peerPortrait: string = '';

  private context(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  aboutToAppear(): void {
    readStatusBarVp(this.context())
      .then((vp: number): void => { this.statusBarH = vp; }).catch(() => {});
    this.groupIdText = this.routeParams?.groupIdText ?? '';
    this.peerUidText = this.routeParams?.peerUidText ?? '';
    this.peerName = this.routeParams?.peerName ?? '';
    this.peerPortrait = this.routeParams?.peerPortrait ?? '';
    if (this.groupIdText.length > 0) {
      this.muted = chatStore.isMuted(this.groupIdText);
      this.pinned = chatStore.isPinned(this.groupIdText);
    }
    void this.loadPeerProfile();
  }

  private async loadPeerProfile(): Promise<void> {
    const uid: number = Number(this.peerUidText);
    if ((!Number.isSafeInteger(uid) || uid <= 0) && this.peerPortrait.length === 0) {
      this.profileLoaded = true;
      return;
    }
    try {
      const device = await DeviceIdentity.ensure(this.context());
      const res: PublicProfileResponse = await new UserApi().fetchPublicProfile(device, authSession.session(),
        Number.isSafeInteger(uid) && uid > 0 ? uid : 0, this.peerPortrait, 1);
      if (res.ok) {
        this.peerIntro = res.data.intro.trim();
        this.peerTiebaUid = res.data.tiebaUid.trim();
      }
    } catch (_) { /* 加载失败保留贴吧Id兜底 */ }
    finally {
      this.profileLoaded = true;
    }
  }

  private profileSubtitle(): string {
    if (!this.profileLoaded) { return ''; }
    if (this.peerIntro.length > 0) { return this.peerIntro; }
    const idText: string = this.peerTiebaUid.length > 0 ? this.peerTiebaUid : this.peerUidText;
    return `贴吧 ID：${idText}`;
  }

  private displayName(): string {
    return this.peerName.length > 0 ? this.peerName : '私信用户';
  }

  private avatarUrl(): string {
    return this.peerPortrait.length > 0 ? portraitUrl(this.peerPortrait) : '';
  }

  private openPeerProfile(): void {
    const uid: number = Number(this.peerUidText);
    if (!Number.isSafeInteger(uid) || uid <= 0) { return; }
    NavigationService.openUser({
      uid: uid,
      portrait: this.peerPortrait,
      name: this.peerName
    });
  }

  private async confirmClearHistory(): Promise<void> {
    if (this.groupIdText.length === 0) { return; }
    try {
      const res = await this.getUIContext().getPromptAction().showDialog({
        title: '清空聊天记录',
        message: '确定要清空与该用户的本地聊天记录吗？',
        buttons: [
          { text: '取消', color: AppTheme.TEXT_SUB },
          { text: '清空', color: AppTheme.DANGER_TEXT }
        ]
      });
      if (res.index !== 1) { return; }
      await chatStore.clearMessages(this.context(), this.groupIdText);
      try { this.getUIContext().getPromptAction().showToast({ message: '已清空聊天记录' }); } catch (_) {}
    } catch (_) { /* 用户取消 */ }
  }

  private async confirmBlockUser(): Promise<void> {
    try {
      const res = await this.getUIContext().getPromptAction().showDialog({
        title: '拉黑',
        message: `确定将「${this.displayName()}」拉黑并移除该会话吗？`,
        buttons: [
          { text: '取消', color: AppTheme.TEXT_SUB },
          { text: '拉黑', color: AppTheme.DANGER_TEXT }
        ]
      });
      if (res.index !== 1) { return; }
      if (this.groupIdText.length > 0) {
        await chatStore.removeGroup(this.context(), this.groupIdText);
      }
      try { this.getUIContext().getPromptAction().showToast({ message: '已拉黑并移除会话' }); } catch (_) {}
      NavigationService.back();
    } catch (_) { /* 用户取消 */ }
  }

  private async confirmReportUser(): Promise<void> {
    try {
      const res = await this.getUIContext().getPromptAction().showDialog({
        title: '举报',
        message: `确定要举报「${this.displayName()}」的私信内容吗？`,
        buttons: [
          { text: '取消', color: AppTheme.TEXT_SUB },
          { text: '确认举报', color: AppTheme.DANGER_TEXT }
        ]
      });
      if (res.index !== 1) { return; }
      try { this.getUIContext().getPromptAction().showToast({ message: '已提交举报' }); } catch (_) {}
    } catch (_) { /* 用户取消 */ }
  }

  private headerTotalHeight(): number {
    return this.statusBarH + NAV_BAR_HEIGHT;
  }

  private syncTopFog(): void {
    const next: boolean = isTopFogTriggered(this.scroller);
    if (next !== this.topFogVisible) {
      this.topFogVisible = next;
    }
  }

  @Builder
  private HdsTopBar() {
    Column() {
      this.NavBar()
    }
    .width('100%')
    .height('100%')
    .alignItems(HorizontalAlign.Start)
    .clip(false)
    .transition(TransitionEffect.IDENTITY)
  }

  @Builder
  NavBar() {
    Row() {
      GlassBackButton({ onTap: (): void => { NavigationService.back(); } })
      Text('消息设置')
        .fontSize(17)
        .fontWeight(FontWeight.Medium)
        .fontColor(AppTheme.TEXT_MAIN)
        .textAlign(TextAlign.Center)
        .layoutWeight(1)
      Row().width(40).height(40).hitTestBehavior(HitTestMode.None)
    }
    .width('100%')
    .height(NAV_BAR_HEIGHT)
    .margin({ top: this.statusBarH })
    .padding({ left: 8, right: 12 })
    .backgroundColor(Color.Transparent)
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  Chevron() {
    SymbolGlyph($r('sys.symbol.chevron_right'))
      .fontSize(16)
      .fontColor([AppTheme.TEXT_MUTED])
  }

  @Builder
  Hairline() {
    Divider()
      .strokeWidth(0.5)
      .color(AppTheme.DIVIDER)
      .margin({ left: 16 })
  }

  build() {
    HdsNavDestination() {
      Stack({ alignContent: Alignment.Top }) {
        Scroll(this.scroller) {
          Column({ space: 12 }) {
            // 卡片 1：用户信息
            Row({ space: 12 }) {
              Stack() {
                AvatarComponent({
                  url: this.avatarUrl(),
                  avatarSize: 48,
                  fallbackName: this.displayName(),
                  traceTag: 'chat-settings-avatar'
                })
              }
              .width(48)
              .height(48)
              .borderRadius(24)
              .clip(true)
              .flexShrink(0)

              Column({ space: 4 }) {
                Text(this.displayName())
                  .fontSize(16)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(AppTheme.TEXT_MAIN)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                Text(this.profileSubtitle())
                  .fontSize(12.5)
                  .fontColor(AppTheme.TEXT_SUB)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)

              this.Chevron()
            }
            .width('100%')
            .padding({ left: 16, right: 16, top: 14, bottom: 14 })
            .borderRadius(16)
            .backgroundColor(AppTheme.CARD)
            .alignItems(VerticalAlign.Center)
            .onClick((): void => { this.openPeerProfile(); })

            // 卡片 2：消息免打扰 + 置顶聊天
            Column() {
              Row() {
                Text('消息免打扰')
                  .fontSize(15.5)
                  .fontColor(AppTheme.TEXT_MAIN)
                  .layoutWeight(1)
                Toggle({ type: ToggleType.Switch, isOn: this.muted })
                  .selectedColor(AppTheme.ACCENT)
                  .switchPointColor(AppTheme.ON_ACCENT)
                  .onChange((isOn: boolean): void => {
                    this.muted = isOn;
                    if (this.groupIdText.length > 0) {
                      void chatStore.setMuted(this.context(), this.groupIdText, isOn);
                    }
                  })
              }
              .width('100%')
              .height(54)
              .padding({ left: 16, right: 16 })
              .alignItems(VerticalAlign.Center)

              this.Hairline()

              Row() {
                Text('置顶聊天')
                  .fontSize(15.5)
                  .fontColor(AppTheme.TEXT_MAIN)
                  .layoutWeight(1)
                Toggle({ type: ToggleType.Switch, isOn: this.pinned })
                  .selectedColor(AppTheme.ACCENT)
                  .switchPointColor(AppTheme.ON_ACCENT)
                  .onChange((isOn: boolean): void => {
                    this.pinned = isOn;
                    if (this.groupIdText.length > 0) {
                      void chatStore.setPinned(this.context(), this.groupIdText, isOn);
                    }
                  })
              }
              .width('100%')
              .height(54)
              .padding({ left: 16, right: 16 })
              .alignItems(VerticalAlign.Center)
            }
            .width('100%')
            .borderRadius(16)
            .backgroundColor(AppTheme.CARD)
            .clip(true)

            // 卡片 3：清空聊天记录
            Row() {
              Text('清空聊天记录')
                .fontSize(15.5)
                .fontColor(AppTheme.TEXT_MAIN)
                .layoutWeight(1)
            }
            .width('100%')
            .height(54)
            .padding({ left: 16, right: 16 })
            .borderRadius(16)
            .backgroundColor(AppTheme.CARD)
            .alignItems(VerticalAlign.Center)
            .onClick((): void => { void this.confirmClearHistory(); })

            // 卡片 4：拉黑 + 举报
            Column() {
              Row() {
                Text('拉黑')
                  .fontSize(15.5)
                  .fontColor(AppTheme.TEXT_MAIN)
                  .layoutWeight(1)
                this.Chevron()
              }
              .width('100%')
              .height(54)
              .padding({ left: 16, right: 16 })
              .alignItems(VerticalAlign.Center)
              .onClick((): void => { void this.confirmBlockUser(); })

              this.Hairline()

              Row() {
                Text('举报')
                  .fontSize(15.5)
                  .fontColor(AppTheme.TEXT_MAIN)
                  .layoutWeight(1)
                this.Chevron()
              }
              .width('100%')
              .height(54)
              .padding({ left: 16, right: 16 })
              .alignItems(VerticalAlign.Center)
              .onClick((): void => { void this.confirmReportUser(); })
            }
            .width('100%')
            .borderRadius(16)
            .backgroundColor(AppTheme.CARD)
            .clip(true)
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: this.headerTotalHeight() + 8, bottom: 24 })
        }
        .width('100%')
        .height('100%')
        .align(Alignment.TopStart)
        .scrollBar(BarState.Off)
        .onDidScroll((): void => { this.syncTopFog(); })
        .onReachStart((): void => { if (this.topFogVisible) { this.topFogVisible = false; } })

        TopBarFogScrim({
          visible: this.topFogVisible,
          coreHeight: this.headerTotalHeight(),
          hdsPaired: true
        })
          .position({ x: 0, y: 0 })
      }
      .width('100%')
      .height('100%')
      .backgroundColor(AppTheme.BG)
      .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.TOP, LayoutSafeAreaEdge.BOTTOM])
    }
    .titleBar({
      style: buildHdsTitleBarBlurStyle(topBarBlurStore.snapshot(), true),
      content: { stackBuilder: (): void => { this.HdsTopBar(); } }
    })
    .hideBackButton(true)
    .hideTitleBar(false)
    .bindToScrollable([this.scroller])
    .systemBarStyle(
      { statusBarContentColor: AppTheme.statusBarColor(themeModeStore.isDark) },
      { statusBarContentColor: AppTheme.statusBarColor(themeModeStore.isDark) }
    )
    .backgroundColor(AppTheme.BG)
  }
}
