import { motionEdgeEffect } from '../common/appearance/MotionPolicy';
import { haptics } from '../common/appearance/Haptics';
/** 消息页的通知列表与登录引导。 */

import { RootPageHeader } from './PageHeader';
import { GlassCircleButton } from './GlassCircleButton';
import { PageState } from './PageState';
import { common } from '@kit.AbilityKit';
import { router } from '@kit.ArkUI';
import { authSession, AuthSession } from '../auth/AuthSession';
import { LoginEmptyView } from './LoginEmptyView';
import { NavigationService } from '../navigation/AppNavigation';
import { AppTheme } from '../theme/Theme';
import { visualThemeStore } from '../common/appearance/VisualThemeStore';
import { NotifyUnreadKind } from '../model/NotifyUnread';
import { NotifyUnreadVM, notifyUnreadVM } from '../viewmodel/NotifyUnreadVM';
import { PullRefreshHeader, PULL_REFRESH_OFFSET } from './RefreshSpinner';
import { ChatConversationRow } from './ChatConversationRow';
import { ChatGroup } from '../model/Chat';
import { ChatListVM, chatListVM } from '../viewmodel/ChatListVM';
import { chatStore } from '../viewmodel/ChatStore';

/** 通知页快捷分类的静态描述 */
interface NotifyRow {
  icon?: Resource;
  symbol?: Resource;
  title: string;
  subtitle: string;
  bg: ResourceColor;
  fg: ResourceColor;
  /** 通知列表、官方系统消息或当前账号的粉丝列表。 */
  action: NotifyUnreadKind | 'official';
}

/** 顶部四联快捷通知入口（无白底框，纯实心圆角方块图标）。 */
function quickNotifyRows(): NotifyRow[] {
  return [
    {
      symbol: $r('sys.symbol.message_on_message'),
      title: '回复我的',
      subtitle: '',
      bg: '#0A84FF',
      fg: Color.White,
      action: 'reply'
    },
    {
      icon: $r('app.media.icon_at_symbol'),
      title: '@我的',
      subtitle: '',
      bg: '#10B981',
      fg: Color.White,
      action: 'at'
    },
    {
      symbol: $r('sys.symbol.hand_thumbsup'),
      title: '收到的赞',
      subtitle: '',
      bg: '#E11D48',
      fg: Color.White,
      action: 'agree'
    },
    {
      symbol: $r('sys.symbol.bell'),
      title: '系统通知',
      subtitle: '',
      bg: '#F59E0B',
      fg: Color.White,
      action: 'official'
    }
  ];
}

function fansNotifyRow(): NotifyRow {
  return {
    icon: $r('app.media.icon_person'),
    title: '新关注我的',
    subtitle: '查看全部粉丝',
    bg: '#0EA5E9',
    fg: Color.White,
    action: 'fans'
  };
}

/** 保留全量通知分类定义供兼容与预览计算。 */
function notifyRows(): NotifyRow[] {
  return [
    quickNotifyRows()[2],
    quickNotifyRows()[0],
    quickNotifyRows()[1],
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
  @Local pullRefreshDragging: boolean = false;
  private overDragLatched: boolean = false;
  @Local readDialogPending: boolean = false;
  private refreshRevision: number = 0;
  private viewRevision: number = 0;

  private context(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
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
    return this.unread.counts.count(row.action) > 0 ? '有新消息，点击查看' : '点击查看最近消息';
  }

  private async confirmMarkAllRead(): Promise<void> {
    if (this.readDialogPending || this.unread.marking) { return; }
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
    Row() {
      if (this.unread.marking) {
        LoadingProgress().width(24).height(24).color(AppTheme.ACCENT)
      } else {
        GlassCircleButton({
          symbol: $r('sys.symbol.checkmark'),
          diameter: 40,
          iconSize: 20,
          iconWeight: FontWeight.Regular,
          accessibilityLabel: '将消息全部标记为已读',
          onTap: (): void => { void this.confirmMarkAllRead(); }
        })
      }
    }.width(40).height(40).justifyContent(FlexAlign.Center)
    .id('message-mark-all-read').enabled(!this.readDialogPending && !this.unread.marking)
  }

  aboutToAppear(): void {
    this.onVisibleChanged();
  }

  aboutToDisappear(): void {
    this.viewRevision++; this.finishRefreshing();
  }

  @Builder
  PullHeader() { PullRefreshHeader({ active: this.refreshing || this.pullRefreshDragging }) }

  @Builder
  QuickNotifyGrid() {
    Row({ space: 6 }) {
      ForEach(quickNotifyRows(), (row: NotifyRow) => {
        Column({ space: 8 }) {
          Stack({ alignContent: Alignment.TopEnd }) {
            Stack({ alignContent: Alignment.Center }) {
              if (row.symbol !== undefined) {
                SymbolGlyph(row.symbol)
                  .fontSize(22).maxFontScale(1)
                  .fontWeight(FontWeight.Regular)
                  .fontColor([row.fg])
              } else if (row.icon !== undefined) {
                Image(row.icon).width(22).height(22)
              }
            }
            .width(46).height(46)
            .borderRadius(14)
            .backgroundColor(row.bg)
            .accessibilityLevel('no')

            if (this.unreadCountOf(row.action) > 0) {
              Badge({
                count: this.unreadCountOf(row.action),
                maxCount: 99,
                position: BadgePosition.RightTop,
                style: {
                  badgeSize: 18,
                  fontSize: 11,
                  fontWeight: FontWeight.Medium,
                  badgeColor: AppTheme.NOTIFY_BADGE_BACKGROUND,
                  color: AppTheme.NOTIFY_BADGE_TEXT
                }
              }) {
                Row().width(8).height(8)
              }
              .offset({ x: 4, y: -4 })
              .accessibilityLevel('no')
            }
          }
          .width(46)
          .height(46)
          .clip(false)

          Text(row.title)
            .fontSize(12.5)
            .fontWeight(FontWeight.Medium)
            .fontColor(AppTheme.TEXT_MAIN)
            .maxLines(1)
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Center)
        .padding({ top: 10, bottom: 8 })
        .accessibilityGroup(true)
        .accessibilityText(row.title + (this.unreadCountOf(row.action) > 0
          ? `，${this.unreadCountOf(row.action)} 条未读` : ''))
        .onClick(() => { this.openNotifyRow(row); })
      }, (row: NotifyRow) => `${row.action}:${visualThemeStore.theme}`)
    }
    .width('100%')
    .padding({ top: 4, bottom: 12 })
    .clip(false)
  }

  @Builder
  FansEntryRow() {
    Row({ space: 12 }) {
      Stack({ alignContent: Alignment.Center }) {
        Image($r('app.media.icon_person')).width(20).height(20).fillColor(Color.White)
      }
      .width(44).height(44).borderRadius(22).backgroundColor(fansNotifyRow().bg)
      .flexShrink(0).accessibilityLevel('no')

      Column({ space: 4 }) {
        Row({ space: 8 }) {
          Text(fansNotifyRow().title)
            .fontSize(15.5)
            .fontWeight(FontWeight.Bold)
            .fontColor(AppTheme.TEXT_MAIN)
            .maxLines(1)
            .layoutWeight(1)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        Row({ space: 8 }) {
          Text(this.preview(fansNotifyRow()))
            .fontSize(13)
            .fontColor(AppTheme.TEXT_SUB)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)

          if (this.unread.counts.count('fans') > 0) {
            Text(this.badgeCountText(this.unread.counts.count('fans')))
              .fontSize(11)
              .fontWeight(FontWeight.Medium)
              .fontColor(AppTheme.NOTIFY_BADGE_TEXT)
              .fontFeature('"tnum" 1')
              .backgroundColor(AppTheme.NOTIFY_BADGE_BACKGROUND)
              .borderRadius(9)
              .padding({ left: 5, right: 5 })
              .height(18)
              .constraintSize({ minWidth: 18 })
              .textAlign(TextAlign.Center)
              .flexShrink(0)
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 12, bottom: 12 })
    .backgroundColor(AppTheme.CARD)
    .borderRadius(16)
    .clip(true)
    .alignItems(VerticalAlign.Center)
    .accessibilityGroup(true)
    .accessibilityText(fansNotifyRow().title + '，' + this.preview(fansNotifyRow()) +
      (this.unread.counts.count('fans') > 0 ? `，${this.unread.counts.count('fans')} 条未读` : ''))
    .onClick(() => { this.openNotifyRow(fansNotifyRow()); })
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
      Column() {
        // 页头沿用共享状态栏避让。
        RootPageHeader({ title: '消息', actions: (): void => { this.ReadAction(); } })
        this.messageFeed()
      }
      .width('100%')
      .height('100%')
      .backgroundColor(AppTheme.BG)
    }
  }

  /** 合并视图：顶部四联无底框快捷入口 + 下方独立圆角消息卡片列表。 */
  @Builder
  messageFeed() {
    Refresh({ refreshing: $$this.refreshing, builder: (): void => { this.PullHeader(); } }) {
      List({ space: 10 }) {
        ListItem() {
          this.QuickNotifyGrid()
        }

        if (this.unread.error.length > 0) {
          ListItem() {
            PageState({ compact: true,
              message: this.unread.loaded ? '提醒刷新失败，数字为上次结果' : '提醒读取失败',
              actionLabel: '重试', onAction: (): void => { void this.reload(); } })
          }
        } else if (!this.unread.loaded && this.unread.loading) {
          ListItem() { PageState({ compact: true, loading: true, message: '正在读取提醒…' }) }
        }

        if (this.chat.error.length > 0) {
          ListItem() {
            PageState({ compact: true, title: '私信连不上', message: this.chat.error, actionLabel: '重试',
              onAction: (): void => { void this.chat.refresh(this.context(), true); } })
          }
        }

        ListItem() {
          this.FansEntryRow()
        }

        ForEach(this.chat.groups, (group: ChatGroup) => {
          ListItem() {
            ChatConversationRow({
              group: group,
              muted: chatStore.isMuted(group.groupIdText),
              onTap: (): void => {
                NavigationService.openChat({
                  groupIdText: group.groupIdText,
                  peerUidText: group.peer.uidText,
                  peerName: group.title(),
                  peerPortrait: group.peer.portrait
                });
              }
            })
          }
          .swipeAction({ end: (): void => { this.swipeEnd(group); }, edgeEffect: SwipeEdgeEffect.Spring })
        }, (group: ChatGroup) => `${group.groupIdText}:${group.lastMsgIdText}:${group.pinned}:${group.unread}:${chatStore.isMuted(group.groupIdText)}`)

        if (this.bottomBarOcclusion > 0) {
          ListItem() {
            Column().width('100%').height(this.bottomBarOcclusion)
              .accessibilityLevel('no').hitTestBehavior(HitTestMode.None)
          }.id('message-notify-bottom-occlusion')
        }
      }
      .width('100%')
      .height('100%')
      .padding({ left: 16, right: 16, top: 4 })
      .edgeEffect(motionEdgeEffect()).scrollBar(BarState.Off)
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

  /** 左滑露出的操作：置顶 / 删除（都是本地行为，贴吧没有对应接口）。 */
  @Builder
  swipeEnd(group: ChatGroup) {
    Row({ space: 8 }) {
      Text(group.pinned ? '取消置顶' : '置顶')
        .fontSize(13)
        .fontColor(AppTheme.ON_ACCENT)
        .backgroundColor(AppTheme.ACCENT)
        .borderRadius(12)
        .width(92)
        .height(64)
        .textAlign(TextAlign.Center)
        .onClick((): void => { void chatStore.togglePin(this.context(), group.groupIdText); })
      Text('删除')
        .fontSize(13)
        .fontColor(Color.White)
        .backgroundColor(AppTheme.DANGER_TEXT)
        .borderRadius(12)
        .width(72)
        .height(64)
        .textAlign(TextAlign.Center)
        .onClick((): void => { void chatStore.removeGroup(this.context(), group.groupIdText); })
    }
    .padding({ left: 8, right: 0 })
  }
}
