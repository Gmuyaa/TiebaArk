import { motionConfig, motionEdgeEffect } from '../common/appearance/MotionPolicy';
import { haptics } from '../common/appearance/Haptics';
/** 消息页的极简互动三联、顶栏系统通知入口与私信会话分组。 */

import { GlassCircleButton } from './GlassCircleButton';
import { PageState } from './PageState';
import { common } from '@kit.AbilityKit';
import { ContainerReader, Size } from '@kit.ArkUI';
import { HdsNavigation, HdsNavigationTitleMode } from '@kit.UIDesignKit';
import { authSession, AuthSession } from '../auth/AuthSession';
import { LoginEmptyView } from './LoginEmptyView';
import { NavigationService } from '../navigation/AppNavigation';
import { AppTheme } from '../theme/Theme';
import { SettingsLayout } from '../common/appearance/SettingsLayout';
import { UiLayout } from '../common/appearance/UiLayout';
import { FONT_SCALE_MAX_CHROME, FONT_SCALE_MAX_DISPLAY } from '../common/appearance/FontSizeScale';
import { readStatusBarVp, STATUS_BAR_FALLBACK_VP } from '../utils/SafeArea';
import { themeModeStore } from '../common/appearance/ThemeModeStore';
import { visualThemeStore } from '../common/appearance/VisualThemeStore';
import { topBarBlurStore } from '../common/appearance/TopBarBlurStore';
import { buildHdsTitleBarBlurStyle } from '../common/appearance/TopBarBlurStyleBuilder';
import { TopBarFogScrim, isTopFogTriggered } from './TopBarBlurScrim';
import { windowBreakpoint } from '../common/appearance/WindowBreakpointStore';
import {
  FEED_CONTAINER_BREAKPOINTS, containerReadingMaxWidth, resolveContainerWidthVp
} from '../common/appearance/ContainerLayout';
import { NotifyUnreadKind } from '../model/NotifyUnread';
import { NotifyUnreadVM, notifyUnreadVM } from '../viewmodel/NotifyUnreadVM';
import { PullRefreshHeader, PULL_REFRESH_OFFSET, RefreshSpinner } from './RefreshSpinner';
import { ChatConversationRow } from './ChatConversationRow';
import { ChatGroup } from '../model/Chat';
import { ChatListVM, chatListVM } from '../viewmodel/ChatListVM';
import { chatStore } from '../viewmodel/ChatStore';

/** 通知页快捷分类的静态描述 */
interface NotifyRow {
  icon?: Resource;
  symbol?: Resource;
  glyphText?: string;
  title: string;
  subtitle: string;
  bg: ResourceColor;
  fg: ResourceColor;
  /** 通知列表、官方系统消息或当前账号的粉丝列表。 */
  action: NotifyUnreadKind | 'official';
}

const MESSAGE_NAV_BAR_HEIGHT: number = 56;
const HEADER_BUTTON: number = 38;
const HEADER_ICON: number = 20;
const QUICK_BADGE_SIZE: number = 50;
const QUICK_BADGE_RADIUS: number = 16;
const SWIPE_BUTTON_SIZE: number = 42;

/** 顶部极简三联纯互动入口（全带实时未读红点；系统通知收至顶栏玻璃圆钮）。 */
function quickNotifyRows(): NotifyRow[] {
  return [
    {
      symbol: $r('sys.symbol.message_on_message'),
      title: '回复和 @',
      subtitle: '',
      bg: AppTheme.MSG_BADGE_BLUE_BG,
      fg: AppTheme.MSG_BADGE_BLUE_FG,
      action: 'reply'
    },
    {
      symbol: $r('sys.symbol.hand_thumbsup'),
      title: '收到的赞',
      subtitle: '',
      bg: AppTheme.MSG_BADGE_RED_BG,
      fg: AppTheme.MSG_BADGE_RED_FG,
      action: 'agree'
    },
    {
      symbol: $r('sys.symbol.person_badge_plus'),
      title: '新增粉丝',
      subtitle: '查看全部粉丝',
      bg: AppTheme.MSG_BADGE_GREEN_BG,
      fg: AppTheme.MSG_BADGE_GREEN_FG,
      action: 'fans'
    }
  ];
}

function fansNotifyRow(): NotifyRow {
  return quickNotifyRows()[2];
}

/** 保留全量通知分类定义供兼容与预览计算。 */
function notifyRows(): NotifyRow[] {
  return [
    quickNotifyRows()[1],
    quickNotifyRows()[0],
    {
      glyphText: '@',
      title: '@我的',
      subtitle: '',
      bg: AppTheme.MSG_BADGE_ORANGE_BG,
      fg: AppTheme.MSG_BADGE_ORANGE_FG,
      action: 'at'
    },
    fansNotifyRow()
  ];
}

@ComponentV2
export struct MessageView {
  /** 顶部页签：0 = 通知，1 = 聊天（⚠️ 不能叫 tabIndex，与 ArkUI 内置属性 .tabIndex() 冲突） */
  @Local msgTabIndex: number = 0;
  @Param active: boolean = true;
  @Param bottomBarOcclusion: number = 0;
  @Local auth: AuthSession = authSession;
  @Local unread: NotifyUnreadVM = notifyUnreadVM;
  @Local chat: ChatListVM = chatListVM;
  @Local refreshing: boolean = false;
  @Local private topFogVisible: boolean = false;

  private syncTopFog(): void {
    const next: boolean = isTopFogTriggered(this.listScroller);
    if (next !== this.topFogVisible) {
      this.topFogVisible = next;
    }
  }
  @Local pullRefreshDragging: boolean = false;
  private overDragLatched: boolean = false;
  @Local readDialogPending: boolean = false;
  @Local private deleteDialogPending: boolean = false;
  @Local private pressedQuickAction: string = '';
  @Local private containerSize: Size = { width: 0, height: 0 };
  @Local private containerWidthBp: WidthBreakpoint = WidthBreakpoint.WIDTH_SM;
  @Local private statusBarH: number = STATUS_BAR_FALLBACK_VP;
  private navStack: NavPathStack = new NavPathStack();
  private listScroller: ListScroller = new ListScroller();
  private refreshRevision: number = 0;
  private viewRevision: number = 0;

  private headerHeight(): number {
    return this.statusBarH + MESSAGE_NAV_BAR_HEIGHT;
  }

  private context(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  private effectiveContainerWidth(): number {
    return resolveContainerWidthVp(this.containerSize.width, windowBreakpoint.widthVp);
  }

  private readingMaxWidth(): Length {
    return containerReadingMaxWidth(this.effectiveContainerWidth());
  }

  private badgeBorderColor(): ResourceColor {
    return themeModeStore.isDark ? '#16FFFFFF' : '#0A000000';
  }

  private totalUnreadCount(): number {
    return this.unread.counts.total() + this.chat.unreadTotal;
  }

  private pinnedChatGroups(): ChatGroup[] {
    return this.chat.groups.filter((group: ChatGroup): boolean => group.pinned);
  }

  private regularChatGroups(): ChatGroup[] {
    return this.chat.groups.filter((group: ChatGroup): boolean => !group.pinned);
  }

  private openChatGroup(group: ChatGroup): void {
    NavigationService.openChat({
      groupIdText: group.groupIdText,
      peerUidText: group.peer.uidText,
      peerName: group.title(),
      peerPortrait: group.peer.portrait
    });
  }

  private togglePinChat(group: ChatGroup): void {
    haptics.tapLight();
    const ctx: common.UIAbilityContext = this.context();
    this.getUIContext().animateTo(motionConfig.standardParam(), (): void => {
      void chatStore.togglePin(ctx, group.groupIdText);
    });
  }

  private async confirmRemoveChat(group: ChatGroup): Promise<void> {
    if (this.deleteDialogPending) { return; }
    this.deleteDialogPending = true;
    const revision: number = this.viewRevision;
    const account: string = authSession.isLoggedIn() ? authSession.sessionKey() : '';
    try {
      const confirm = await this.getUIContext().getPromptAction().showDialog({
        title: '删除私信会话',
        message: `将「${group.title()}」从本地会话列表中移除？对方仍可查看历史消息。`,
        buttons: [
          { text: '取消', color: AppTheme.TEXT_SUB },
          { text: '删除', color: AppTheme.DANGER_TEXT }
        ]
      });
      if (confirm.index !== 1 || revision !== this.viewRevision || !this.active ||
        account !== authSession.sessionKey()) { return; }
      haptics.tapLight();
      const ctx: common.UIAbilityContext = this.context();
      this.getUIContext().animateTo(motionConfig.standardParam(), (): void => {
        void chatStore.removeGroup(ctx, group.groupIdText);
      });
    } catch (_) { /* 取消删除弹窗 */ }
    finally { this.deleteDialogPending = false; }
  }

  private chatRowKey(group: ChatGroup, index: number, total: number, gapAbove: boolean): string {
    return `${group.groupIdText}:${group.lastMsgIdText}:${group.pinned}:${group.unread}:` +
      `${chatStore.isMuted(group.groupIdText)}:${index === 0 ? 1 : 0}:` +
      `${index === total - 1 ? 1 : 0}:${gapAbove ? 1 : 0}:` +
      `${visualThemeStore.theme}:${themeModeStore.isDark ? 1 : 0}`;
  }

  @Monitor('active', 'msgTabIndex', 'auth.snapshot')
  onVisibleChanged(): void {
    if (this.active && authSession.isLoggedIn()) {
      // 切到聊天页会让未决的「全部标记为已读」确认失效（与旧行为一致），同时触发聊天列表加载
      if (this.msgTabIndex !== 0) { this.viewRevision++; }
      void this.reload();
    } else { this.viewRevision++; this.finishRefreshing(); }
  }

  @Monitor('unread.marking')
  onMarkingChanged(): void {
    if (this.unread.marking) { this.finishRefreshing(); }
  }

  private finishRefreshing(): void {
    this.refreshRevision++; this.refreshing = false; this.overDragLatched = false;
  }

  private async reload(forceChatReconnect: boolean = false): Promise<void> {
    const revision: number = ++this.refreshRevision;
    try {
      const ctx: common.UIAbilityContext = this.context();
      const reconnectChat: boolean = forceChatReconnect || this.chat.error.length > 0;
      await Promise.allSettled([this.unread.refresh(ctx), this.chat.refresh(ctx, reconnectChat)]);
    } finally {
      if (revision === this.refreshRevision) { this.refreshing = false; }
    }
  }

  private unreadCountOf(action: NotifyUnreadKind | 'official'): number {
    if (action === 'official') { return 0; }
    if (action === 'reply') {
      return this.unread.counts.count('reply') + this.unread.counts.count('at');
    }
    return this.unread.counts.count(action);
  }

  private badgeCountText(count: number): string {
    return count > 99 ? '99+' : `${count}`;
  }

  private openNotifyRow(row: NotifyRow): void {
    if (row.action === 'official') {
      NavigationService.openNotifyList({ kind: 'official' });
      return;
    }
    if (row.action === 'reply') {
      const openAt: boolean = this.unread.counts.count('reply') === 0 && this.unread.counts.count('at') > 0;
      NavigationService.openNotifyList({ kind: openAt ? 'at' : 'reply' });
      return;
    }
    if (row.action === 'fans') {
      const uid: number = authSession.snapshot.uid;
      if (!Number.isSafeInteger(uid) || uid <= 0) {
        this.getUIContext().getPromptAction().showToast({ message: '账号身份尚未准备好，请稍后重试' }); return;
      }
      NavigationService.openDirectory({ kind: 'fans', id: uid, title: '我的粉丝' }); return;
    }
    if (row.action.length > 0) {
      NavigationService.openNotifyList({ kind: row.action });
    }
  }

  private preview(row: NotifyRow): string {
    if (row.action === 'official') { return '查看官方系统通知'; }
    const text: string = this.unread.previews.text(row.action);
    if (text.length > 0) { return `上次查看：${text}`; }
    const count: number = this.unread.counts.count(row.action);
    if (row.action === 'fans') {
      return count > 0 ? `有 ${this.badgeCountText(count)} 位新粉丝关注了你` : '查看全部粉丝';
    }
    return count > 0 ? '有新消息，点击查看' : '点击查看最近消息';
  }

  private async confirmMarkAllRead(): Promise<void> {
    if (this.readDialogPending || this.unread.marking) { return; }
    if (this.unread.loaded && this.totalUnreadCount() === 0) {
      try {
        this.getUIContext().getPromptAction().showToast({ message: '暂无未读消息' });
      } catch (_) {}
      return;
    }
    this.readDialogPending = true;
    const revision: number = this.viewRevision;
    const account: string = authSession.isLoggedIn() ? authSession.sessionKey() : '';
    const target: NotifyUnreadVM = this.unread;
    try {
      const confirm = await this.getUIContext().getPromptAction().showDialog({
        title: '全部标记为已读',
        message: '将点赞、回复、@我的、粉丝和私信消息全部标记为已读？',
        buttons: [{ text: '取消', color: AppTheme.TEXT_SUB }, { text: '全部已读', color: AppTheme.ACCENT }]
      });
      if (confirm.index !== 1 || revision !== this.viewRevision || !this.active || this.msgTabIndex !== 0 ||
        account !== authSession.sessionKey()) { return; }
      const ctx: common.UIAbilityContext = this.context();
      const results = await Promise.all([
        target.markAllRead(ctx, account),
        chatStore.markAllRead(ctx)
      ]);
      let message: string = results[0];
      const clearedChats: number = results[1];
      if (message === '暂无未读消息' && clearedChats > 0) {
        message = '已将消息全部标记为已读';
      }
      if (message.length > 0 && this.active && account === authSession.sessionKey()) {
        this.getUIContext().getPromptAction().showToast({ message });
      }
    } catch (err) { /* 系统取消或关闭弹窗，不发起已读操作。 */ }
    finally { this.readDialogPending = false; }
  }

  @Builder
  ReadAction() {
    Row({ space: 8 }) {
      GlassCircleButton({
        symbol: $r('sys.symbol.bell'),
        diameter: HEADER_BUTTON,
        iconSize: HEADER_ICON,
        iconWeight: FontWeight.Regular,
        accessibilityLabel: '系统通知',
        onTap: (): void => { NavigationService.openNotifyList({ kind: 'official' }); }
      })

      Row() {
        if (this.unread.marking) {
          LoadingProgress().width(22).height(22).color(AppTheme.ACCENT)
        } else {
          GlassCircleButton({
            symbol: $r('sys.symbol.checkmark'),
            diameter: HEADER_BUTTON,
            iconSize: HEADER_ICON,
            iconWeight: FontWeight.Regular,
            iconColor: this.totalUnreadCount() > 0 ? AppTheme.TEXT_MAIN : AppTheme.TEXT_MUTED,
            accessibilityLabel: '将消息全部标记为已读',
            onTap: (): void => { void this.confirmMarkAllRead(); }
          })
        }
      }
      .width(HEADER_BUTTON)
      .height(HEADER_BUTTON)
      .justifyContent(FlexAlign.Center)
      .id('message-mark-all-read')
      .enabled(!this.readDialogPending && !this.unread.marking)
    }
    .alignItems(VerticalAlign.Center)
  }

  aboutToAppear(): void {
    readStatusBarVp(this.context()).then((vp: number): void => {
      if (vp > 0) { this.statusBarH = vp; }
    }).catch(() => {});
    this.onVisibleChanged();
  }

  aboutToDisappear(): void {
    this.viewRevision++; this.finishRefreshing();
  }

  @Builder
  PullHeader() {
    PullRefreshHeader({
      inset: this.headerHeight(),
      active: this.refreshing || this.pullRefreshDragging
    })
  }

  @Builder
  QuickNotifyGrid() {
    Row({ space: 6 }) {
      ForEach(quickNotifyRows(), (row: NotifyRow) => {
        Column({ space: 9 }) {
          Stack({ alignContent: Alignment.TopEnd }) {
            Stack({ alignContent: Alignment.Center }) {
              if (row.symbol !== undefined) {
                SymbolGlyph(row.symbol)
                  .fontSize(23).maxFontScale(1)
                  .fontWeight(FontWeight.Medium)
                  .fontColor([row.fg])
              } else if (row.glyphText !== undefined && row.glyphText.length > 0) {
                Text(row.glyphText)
                  .fontSize(22).maxFontScale(1)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(row.fg)
                  .offset({ y: -1 })
              } else if (row.icon !== undefined) {
                Image(row.icon).width(22).height(22).fillColor(row.fg)
              }
            }
            .width(QUICK_BADGE_SIZE).height(QUICK_BADGE_SIZE)
            .borderRadius(QUICK_BADGE_RADIUS)
            .backgroundColor(row.bg)
            .border({ width: 0.5, color: this.badgeBorderColor() })
            .accessibilityLevel('no')

            if (this.unreadCountOf(row.action) > 0) {
              Text(this.badgeCountText(this.unreadCountOf(row.action)))
                .fontSize(11)
                .maxFontScale(1)
                .fontWeight(FontWeight.Medium)
                .fontColor(AppTheme.NOTIFY_BADGE_TEXT)
                .fontFeature('"tnum" 1')
                .backgroundColor(AppTheme.NOTIFY_BADGE_BACKGROUND)
                .borderRadius(9.5)
                .border({
                  width: 1.5,
                  color: this.pressedQuickAction === row.action ? AppTheme.SURFACE_MUTED : AppTheme.CARD
                })
                .padding({ left: 5, right: 5 })
                .height(19)
                .constraintSize({ minWidth: 19 })
                .textAlign(TextAlign.Center)
                .offset({ x: 5, y: -5 })
                .accessibilityLevel('no')
            }
          }
          .width(QUICK_BADGE_SIZE)
          .height(QUICK_BADGE_SIZE)
          .clip(false)

          Text(row.title)
            .fontSize(13)
            .maxFontScale(FONT_SCALE_MAX_CHROME)
            .fontWeight(this.unreadCountOf(row.action) > 0 ? FontWeight.Bold : FontWeight.Medium)
            .fontColor(AppTheme.TEXT_MAIN)
            .maxLines(1)
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Center)
        .padding({ top: 8, bottom: 8 })
        .borderRadius(14)
        .backgroundColor(this.pressedQuickAction === row.action ? AppTheme.SURFACE_MUTED : Color.Transparent)
        .clickEffect(motionConfig.clickEffect(ClickEffectLevel.LIGHT))
        .onTouch((event: TouchEvent): void => {
          if (event.type === TouchType.Down) {
            this.pressedQuickAction = row.action;
          } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
            if (this.pressedQuickAction === row.action) {
              this.pressedQuickAction = '';
            }
          }
        })
        .accessibilityGroup(true)
        .accessibilityText(row.title + (this.unreadCountOf(row.action) > 0
          ? `，${this.unreadCountOf(row.action)} 条未读` : ''))
        .onClick(() => { this.openNotifyRow(row); })
      }, (row: NotifyRow) => `${row.action}:${visualThemeStore.theme}:${themeModeStore.isDark ? 1 : 0}`)
    }
    .width('100%')
    .padding({ left: 10, right: 10, top: 14, bottom: 12 })
    .backgroundColor(AppTheme.CARD)
    .borderRadius(SettingsLayout.CARD_RADIUS)
    .clip(false)
  }

  @Builder
  ChatSectionHeader() {
    Row() {
      Text('私信')
        .fontSize(SettingsLayout.SUB_SIZE)
        .fontWeight(FontWeight.Medium)
        .fontColor(AppTheme.NOTE_TEXT)
        .layoutWeight(1)

      if (this.chat.unreadTotal > 0) {
        Text(`${this.badgeCountText(this.chat.unreadTotal)} 条未读`)
          .fontSize(12)
          .fontColor(AppTheme.TEXT_MUTED)
          .fontFeature('"tnum" 1')
          .flexShrink(0)
      }
    }
    .width('100%')
    .padding({ left: 12, right: 8 })
    .margin({ top: 18, bottom: SettingsLayout.GROUP_TITLE_GAP })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  ChatEmptyCard() {
    Column({ space: 10 }) {
      Stack({ alignContent: Alignment.Center }) {
        SymbolGlyph($r('sys.symbol.envelope'))
          .fontSize(24)
          .maxFontScale(1)
          .fontColor([AppTheme.TEXT_MUTED])
      }
      .width(52)
      .height(52)
      .borderRadius(26)
      .backgroundColor(AppTheme.SURFACE_MUTED)
      .accessibilityLevel('no')

      Text('暂无私信会话')
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .fontColor(AppTheme.TEXT_MAIN)

      Text('收到或发起私信后，对话会出现在这里')
        .fontSize(12.5)
        .fontColor(AppTheme.TEXT_MUTED)
        .textAlign(TextAlign.Center)
    }
    .width('100%')
    .padding({ left: 24, right: 24, top: 32, bottom: 32 })
    .backgroundColor(AppTheme.CARD)
    .borderRadius(SettingsLayout.CARD_RADIUS)
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  ChatLoadingCard() {
    Row({ space: 10 }) {
      RefreshSpinner({ diameter: 18 })
      Text('正在同步私信…')
        .fontSize(13)
        .fontColor(AppTheme.TEXT_SUB)
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 24, bottom: 24 })
    .backgroundColor(AppTheme.CARD)
    .borderRadius(SettingsLayout.CARD_RADIUS)
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
  }

  build() {
    if (!this.auth.snapshot.isLoggedIn()) {
      // 登录后由账号状态监听刷新通知摘要。
      LoginEmptyView({
        icon: $r('app.media.icon_message'),
        title: '登录后查看通知',
        subtitle: '查看收到的赞、回复和 @ 提醒',
        onLogin: (): void => {
          void this.getUIContext().getRouter().pushUrl({ url: 'pages/Login' });
        }
      })
    } else {
      HdsNavigation(this.navStack) {
        ContainerReader({
          size: this.containerSize!!,
          widthBreakpoint: this.containerWidthBp!!
        }) {
          Stack({ alignContent: Alignment.Top }) {
            Column() {
              this.messageFeed()
            }
            .width('100%')
            .height('100%')
            .backgroundColor(AppTheme.BG)

            TopBarFogScrim({
              visible: this.topFogVisible,
              coreHeight: this.headerHeight(),
              hdsPaired: true
            })
          }
          .width('100%')
          .height('100%')
        }
        .breakpointConfig({ width: FEED_CONTAINER_BREAKPOINTS })
        .width('100%')
        .height('100%')
        .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM],
          [LayoutSafeAreaEdge.TOP, LayoutSafeAreaEdge.BOTTOM])
      }
      .titleBar({
        style: buildHdsTitleBarBlurStyle(topBarBlurStore.snapshot(), true),
        content: { stackBuilder: (): void => { this.MessageNavBar(); } }
      })
      .titleMode(HdsNavigationTitleMode.MINI)
      .hideBackButton(true)
      .hideTitleBar(false)
      .systemBarStyle(
        { statusBarContentColor: AppTheme.statusBarColor(themeModeStore.isDark) },
        { statusBarContentColor: AppTheme.statusBarColor(themeModeStore.isDark) }
      )
      .mode(NavigationMode.Stack)
      .bindToScrollable([this.listScroller])
      .width('100%')
      .height('100%')
    }
  }

  @Builder
  MessageNavBar() {
    Column() {
      Row({ space: 12 }) {
        Text('消息')
          .fontSize(UiLayout.ROOT_TITLE)
          .maxFontScale(FONT_SCALE_MAX_DISPLAY)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppTheme.TEXT_MAIN)
          .layoutWeight(1)
        this.ReadAction()
      }
      .width('100%')
      .height(MESSAGE_NAV_BAR_HEIGHT)
      .constraintSize({ maxWidth: this.readingMaxWidth() })
      .margin({ top: this.statusBarH })
      .padding({ left: UiLayout.PAGE_GUTTER, right: UiLayout.PAGE_GUTTER })
      .alignItems(VerticalAlign.Center)
      .clip(false)
      .onClick((): void => {})
    }
    .width('100%')
    .height('100%')
    .alignItems(HorizontalAlign.Center)
    .clip(false)
    .onClick((): void => {})
  }

  /** 两段式布局：上方极简三联互动大卡 + 下方私信分组大卡 / 空态卡。 */
  @Builder
  messageFeed() {
    Refresh({ refreshing: $$this.refreshing, builder: (): void => { this.PullHeader(); } }) {
      List({ space: 0, scroller: this.listScroller }) {
        ListItem() {
          Column().width('100%').height(this.headerHeight())
            .accessibilityLevel('no').hitTestBehavior(HitTestMode.None)
        }

        ListItem() {
          this.QuickNotifyGrid()
        }
        .margin({ top: 4 })

        if (this.unread.error.length > 0) {
          ListItem() {
            PageState({ compact: true,
              message: this.unread.loaded ? '提醒刷新失败，数字为上次结果' : '提醒读取失败',
              actionLabel: '重试', onAction: (): void => { void this.reload(); } })
          }
          .margin({ top: 8 })
        } else if (!this.unread.loaded && this.unread.loading) {
          ListItem() { PageState({ compact: true, loading: true, message: '正在读取提醒…' }) }
            .margin({ top: 8 })
        }

        ListItem() {
          this.ChatSectionHeader()
        }

        if (this.chat.error.length > 0) {
          ListItem() {
            Column() {
              PageState({ compact: true, title: '私信连不上', message: this.chat.error, actionLabel: '重试',
                onAction: (): void => { void this.chat.refresh(this.context(), true); } })
            }
            .width('100%')
            .padding({ top: 6, bottom: 14 })
            .backgroundColor(AppTheme.CARD)
            .borderRadius(SettingsLayout.CARD_RADIUS)
          }
          .margin({ bottom: this.chat.groups.length > 0 ? 10 : 0 })
        }

        if (this.chat.groups.length > 0) {
          ForEach(this.pinnedChatGroups(), (group: ChatGroup, index: number) => {
            ListItem() {
              ChatConversationRow({
                group: group,
                muted: chatStore.isMuted(group.groupIdText),
                isFirst: index === 0,
                isLast: index === this.pinnedChatGroups().length - 1,
                onTap: (): void => { this.openChatGroup(group); }
              })
            }
            .swipeAction({ end: (): void => { this.swipeEnd(group); }, edgeEffect: SwipeEdgeEffect.Spring })
          }, (group: ChatGroup, index: number) =>
            this.chatRowKey(group, index, this.pinnedChatGroups().length, false))

          ForEach(this.regularChatGroups(), (group: ChatGroup, index: number) => {
            ListItem() {
              ChatConversationRow({
                group: group,
                muted: chatStore.isMuted(group.groupIdText),
                isFirst: index === 0,
                isLast: index === this.regularChatGroups().length - 1,
                onTap: (): void => { this.openChatGroup(group); }
              })
            }
            .margin({ top: index === 0 && this.pinnedChatGroups().length > 0 ? 10 : 0 })
            .swipeAction({ end: (): void => { this.swipeEnd(group); }, edgeEffect: SwipeEdgeEffect.Spring })
          }, (group: ChatGroup, index: number) =>
            this.chatRowKey(group, index, this.regularChatGroups().length,
              index === 0 && this.pinnedChatGroups().length > 0))
        } else if (!this.chat.loaded && this.chat.loading) {
          ListItem() {
            this.ChatLoadingCard()
          }
        } else if (this.chat.error.length === 0) {
          ListItem() {
            this.ChatEmptyCard()
          }
        }

        if (this.bottomBarOcclusion > 0) {
          ListItem() {
            Column().width('100%').height(this.bottomBarOcclusion + 12)
              .accessibilityLevel('no').hitTestBehavior(HitTestMode.None)
          }.id('message-notify-bottom-occlusion')
        }
      }
      .width('100%')
      .height('100%')
      .constraintSize({ maxWidth: this.readingMaxWidth() })
      .alignSelf(ItemAlign.Center)
      .padding({ left: SettingsLayout.PAGE_GUTTER, right: SettingsLayout.PAGE_GUTTER })
      .edgeEffect(motionEdgeEffect()).scrollBar(BarState.Off)
      .onDidScroll((): void => { this.syncTopFog(); })
      .onReachStart((): void => { if (this.topFogVisible) { this.topFogVisible = false; } })
    }.layoutWeight(1).refreshOffset(PULL_REFRESH_OFFSET)
    .onStateChange((state: RefreshStatus): void => {
      this.pullRefreshDragging = state === RefreshStatus.Drag || state === RefreshStatus.OverDrag;
      if (state === RefreshStatus.OverDrag) {
        if (!this.overDragLatched) {
          this.overDragLatched = true;
          haptics.refreshThreshold();
        }
      } else {
        this.overDragLatched = false;
      }
    }).onRefreshing((): void => { void this.reload(); })
  }

  /** 左滑露出的鸿蒙标准圆形操作按钮：置顶 / 删除（均为本地行为，贴吧没有对应接口）。 */
  @Builder
  swipeEnd(group: ChatGroup) {
    Row({ space: 10 }) {
      Button({ type: ButtonType.Circle }) {
        SymbolGlyph($r('sys.symbol.pin'))
          .fontSize(19)
          .maxFontScale(1)
          .fontColor([group.pinned ? AppTheme.TEXT_SUB : AppTheme.ON_ACCENT])
          .rotate({ angle: group.pinned ? -45 : 0 })
      }
      .width(SWIPE_BUTTON_SIZE)
      .height(SWIPE_BUTTON_SIZE)
      .backgroundColor(group.pinned ? AppTheme.SURFACE_MUTED : AppTheme.ACCENT)
      .clickEffect(motionConfig.clickEffect(ClickEffectLevel.MIDDLE))
      .accessibilityText(group.pinned ? '取消置顶' : '置顶')
      .onClick((): void => { this.togglePinChat(group); })

      Button({ type: ButtonType.Circle }) {
        SymbolGlyph($r('sys.symbol.trash_fill'))
          .fontSize(19)
          .maxFontScale(1)
          .fontColor([Color.White])
      }
      .width(SWIPE_BUTTON_SIZE)
      .height(SWIPE_BUTTON_SIZE)
      .backgroundColor(AppTheme.SWIPE_DELETE_BG)
      .clickEffect(motionConfig.clickEffect(ClickEffectLevel.MIDDLE))
      .accessibilityText('删除')
      .onClick((): void => { void this.confirmRemoveChat(group); })
    }
    .height('100%')
    .padding({ left: 12, right: 4 })
    .alignItems(VerticalAlign.Center)
  }
}
