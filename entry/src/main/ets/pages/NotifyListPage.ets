import { motionEdgeEffect } from '../common/appearance/MotionPolicy';
import { haptics } from '../common/appearance/Haptics';
import { PageState, ListFooter } from '../components/PageState';
import { PullRefreshHeader, PULL_REFRESH_OFFSET } from '../components/RefreshSpinner';

import { common } from '@kit.AbilityKit';
import { HdsNavDestination } from '@kit.UIDesignKit';
import { AvatarComponent } from '../components/AvatarComponent';
import { OfficialBannerImage } from '../components/OfficialBannerImage';
import { FeedListCardShell } from '../components/FeedListCardShell';
import { GlassCircleButton } from '../components/GlassCircleButton';
import { PageHeader } from '../components/PageHeader';
import { NotifyAuthor, NotifyItem, NotifyKind } from '../model/Notify';
import { SettingsPane } from '../model/SettingsModel';
import { ListDataSource } from '../model/ListDataSource';
import { formatFeedTime } from '../model/TimeFormatter';
import { NavigationService, NotifyListParams } from '../navigation/AppNavigation';
import { AppTheme } from '../theme/Theme';
import { feedCardStyleStore } from '../common/appearance/FeedCardStyleStore';
import { visualThemeStore } from '../common/appearance/VisualThemeStore';
import { ThreadCardLayout } from '../common/appearance/ThreadCardLayout';
import { windowBreakpoint } from '../common/appearance/WindowBreakpointStore';
import { STATUS_BAR_FALLBACK_VP, readStatusBarVp } from '../utils/SafeArea';
import { NotifyVM } from '../viewmodel/NotifyVM';
import { OfficialNoticeItem } from '../model/OfficialNotice';
import { OfficialNoticeVM, officialNoticeVM } from '../viewmodel/OfficialNoticeVM';
import { authSession, AuthSession } from '../auth/AuthSession';

/** 官方图文配图：单图按原图比例满宽展示（见 OfficialBannerImage）；多图沿用 96vp 横向缩略图。 */
const OFFICIAL_THUMB_SIZE: number = 96;
const OFFICIAL_IMAGE_RADIUS: number = 10;

/** kind → 页面标题（也是唯一被消费的文案真值源） */
export function notifyPageTitle(kind: NotifyKind): string {
  if (kind === 'at') { return '@我的'; }
  return kind === 'reply' ? '回复我的' : '赞我的';
}

@ComponentV2
export struct NotifyListPage {
  @Local pullRefreshDragging: boolean = false;
  private refreshHapticFired: boolean = false;
  @Param routeParams: NotifyListParams | undefined = undefined;
  /** kind 只在 aboutToAppear 解析一次（同 MyListPage 的 parseKind 约定） */
  @Local kind: NotifyKind = 'reply';
  @Local isOfficial: boolean = false;
  @Local official: OfficialNoticeVM = officialNoticeVM;
  @Local vm: NotifyVM = new NotifyVM('reply');
  @Local notifySource: ListDataSource<NotifyItem> = new ListDataSource<NotifyItem>();
  @Local statusBarH: number = STATUS_BAR_FALLBACK_VP;
  @Local refreshing: boolean = false;
  @Local auth: AuthSession = authSession;
  @Monitor('auth.snapshot')
  onAccountChanged(): void {
    if (this.isOfficial) { this.official.reset(); }
    void this.reload();
  }
  @Monitor('vm.items')
  syncNotifySource(): void {
    this.notifySource.sync(this.vm.items, (item: NotifyItem): string => item.key());
  }
  private scroller: ListScroller = new ListScroller();

  private context(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  aboutToAppear(): void {
    const kind: string = this.routeParams?.kind ?? 'reply';
    this.isOfficial = kind === 'official';
    this.kind = kind === 'at' ? 'at' : kind === 'agree' ? 'agree' : 'reply';
    readStatusBarVp(this.context()).then((vp: number) => { this.statusBarH = vp; }).catch(() => {});
    if (this.isOfficial) {
      void this.official.refresh(this.context());
    } else {
      // kind 只解析一次，VM 与之同生（运行中不切换种类）
      this.vm = new NotifyVM(this.kind);
      void this.vm.refresh(this.context());
    }
  }

  aboutToDisappear(): void { this.vm.dispose(); }

  private async reload(): Promise<void> {
    if (this.isOfficial) {
      await this.official.refresh(this.context());
      this.refreshing = false;
      return;
    }
    await this.vm.refresh(this.context());
    this.refreshing = false;
  }

  private openOfficialSettings(): void {
    try {
      void this.getUIContext().getRouter().pushUrl({
        url: 'pages/Settings',
        params: { pane: SettingsPane.OFFICIAL_MESSAGES }
      });
    } catch (_) {}
  }

  @Builder
  HeaderActions() {
    if (this.isOfficial) {
      GlassCircleButton({
        symbol: $r('sys.symbol.gearshape'),
        diameter: 40,
        iconSize: 20,
        iconWeight: FontWeight.Regular,
        accessibilityLabel: '官方账号消息提醒设置',
        onTap: (): void => { this.openOfficialSettings(); }
      })
        .id('notify-official-settings')
    }
  }

  /** 点一条通知进帖子：带 targetPid（回复我=被回的那楼；赞我=被赞的楼，主题帖被赞则不带） */
  private openTarget(item: NotifyItem, original: boolean = false): void {
    if (item.deleted && (item.kind === 'reply' || !original)) {
      this.getUIContext().getPromptAction().showToast({ message: item.kind === 'reply' ? '原帖已删除' : '原内容已删除' });
      return;
    }
    if ((item.threadIdText.length > 0 && item.threadId === 0) ||
      (!original && item.postIdText.length > 0 && item.postIdText !== '0' && item.postId === 0)) {
      this.getUIContext().getPromptAction().showToast({ message: '帖子标识超出当前导航支持范围' }); return;
    }
    if (item.threadId <= 0) {
      this.getUIContext().getPromptAction().showToast({ message: '这条通知没有可跳转的帖子' });
      return;
    }
    NavigationService.openThreadDetail({
      tid: item.threadId,
      targetPid: !original && item.postId > 0 ? item.postId : undefined,
      targetIsSubPost: !original && item.postId > 0 && item.isFloor === 1 ? true : undefined,
      forumName: item.forumName
    });
  }

  private openUser(item: NotifyItem): void {
    if (item.userId <= 0 && item.portrait.length === 0) {
      this.getUIContext().getPromptAction().showToast({ message: '没有取得可用的用户身份' }); return;
    }
    NavigationService.openUser({ uid: item.userId, portrait: item.portrait, name: item.displayName() });
  }

  /** 通知行主文案：谁、做了什么、在哪（不编造：字段缺失就少显示一段） */
  private lineOf(item: NotifyItem): string {
    const parts: string[] = [];
    if (item.excerpt.length > 0) { parts.push(item.excerpt); }
    else if (item.quoteContent.length > 0) { parts.push(item.quoteContent); }
    if (item.forumName.length > 0) { parts.push(`来自 ${item.forumName}吧`); }
    return parts.join('  ');
  }

  private isFullBleed(): boolean {
    return visualThemeStore.isPaper || feedCardStyleStore.isFullBleed;
  }

  @Builder
  PullHeader() { PullRefreshHeader({ active: this.refreshing || this.pullRefreshDragging }) }

  build() {
    HdsNavDestination() {
      Column() {
        PageHeader({
          title: this.isOfficial ? '系统通知' : notifyPageTitle(this.kind),
          onBack: (): void => { NavigationService.back(); },
          actions: (): void => { this.HeaderActions(); }
        })
        if (this.isOfficial) {
          this.OfficialBody()
        } else {
        Refresh({ refreshing: $$this.refreshing, builder: (): void => { this.PullHeader(); } }) {
          List({ space: this.isFullBleed() ? 0 : ThreadCardLayout.LIST_GAP, scroller: this.scroller }) {
            if (this.vm.error.length > 0) {
              ListItem() {
                PageState({ compact: true, title: '加载失败', message: this.vm.error, actionLabel: '重试',
                  onAction: (): void => { void this.reload(); } })
              }
            }
            if (!this.vm.loadedOnce && this.vm.loading) {
              ListItem() { PageState({ loading: true, message: '正在加载…' }) }
            } else {
              LazyForEach(this.notifySource, (item: NotifyItem) => {
                ListItem() { this.NotifyRow(item) }
              }, (item: NotifyItem) => item.key())
              if (!this.vm.hasItems() && this.vm.error.length === 0) {
                ListItem() { PageState({ message: '还没有通知' }) }
              }
              ListItem() { this.PageFooter() }
            }
          /*
           * 底部**不留**安全区留白（全站列表同口径，见 AGENTS.md）。
           */
          }.width('100%').height('100%').constraintSize({ maxWidth: windowBreakpoint.readingMaxWidth() })
          .alignSelf(ItemAlign.Center).padding({
            left: this.isFullBleed() ? 0 : ThreadCardLayout.CARD_OUTER_MARGIN,
            right: this.isFullBleed() ? 0 : ThreadCardLayout.CARD_OUTER_MARGIN,
            top: this.isFullBleed() ? 0 : 8
          })
          .cachedCount(4)
          .edgeEffect(motionEdgeEffect())
          .scrollBar(BarState.Off)
          .onReachEnd(() => {
            if (this.vm.loadMoreError.length === 0) { void this.vm.loadMore(this.context()); }
          })
        }.refreshOffset(PULL_REFRESH_OFFSET)
        .onStateChange((state: RefreshStatus) => {
          this.pullRefreshDragging = state === RefreshStatus.Drag || state === RefreshStatus.OverDrag;
          if (state === RefreshStatus.OverDrag) {
            if (!this.refreshHapticFired) {
              this.refreshHapticFired = true;
              haptics.refreshThreshold();
            }
          } else {
            this.refreshHapticFired = false;
          }
        }).layoutWeight(1).onRefreshing(() => {
          void this.reload();
        })
        }
      }.width('100%').height('100%').padding({ top: this.statusBarH }).backgroundColor(AppTheme.BG)
    }.hideTitleBar(true)
  }

  @Builder
  PageFooter() {
    if (this.vm.hasItems()) {
      ListFooter({ loading: this.vm.loadingMore, error: this.vm.loadMoreError, hasMore: this.vm.hasMore,
        onRetry: (): void => { void this.vm.loadMore(this.context()); } })
    }
  }

  /** 官方系统消息主体：加载/失败/空态/列表四态；列表底部保留一行克制提示。 */
  @Builder
  OfficialBody() {
    if (this.official.loading && !this.official.loaded) {
      PageState({ fillRemaining: true, loading: true, message: '正在读取官方消息…' })
        .layoutWeight(1)
    } else if (this.official.error.length > 0 && this.official.items.length === 0) {
      PageState({ fillRemaining: true, title: '官方消息读取失败', message: this.official.error,
        actionLabel: '重试', onAction: (): void => { void this.reload(); } })
        .layoutWeight(1)
    } else if (this.official.items.length === 0) {
      PageState({ fillRemaining: true, title: '暂无官方系统消息',
        message: '当前账号没有可展示的官方公告或系统通知' })
        .layoutWeight(1)
    } else {
      Refresh({ refreshing: $$this.refreshing, builder: (): void => { this.PullHeader(); } }) {
        List({ space: ThreadCardLayout.LIST_GAP, scroller: this.scroller }) {
          ForEach(this.official.items, (item: OfficialNoticeItem) => {
            ListItem() { this.OfficialRow(item) }
          }, (item: OfficialNoticeItem) => item.key)
          ListItem() { this.OfficialFooter() }
        }
        .width('100%').height('100%').constraintSize({ maxWidth: windowBreakpoint.readingMaxWidth() })
        .alignSelf(ItemAlign.Center).padding({
          left: this.isFullBleed() ? 0 : ThreadCardLayout.CARD_OUTER_MARGIN,
          right: this.isFullBleed() ? 0 : ThreadCardLayout.CARD_OUTER_MARGIN,
          top: this.isFullBleed() ? 0 : 8
        })
        .cachedCount(4)
        .edgeEffect(motionEdgeEffect())
        .scrollBar(BarState.Off)
      }.refreshOffset(PULL_REFRESH_OFFSET)
      .onStateChange((state: RefreshStatus): void => {
        this.pullRefreshDragging = state === RefreshStatus.Drag || state === RefreshStatus.OverDrag;
      })
      .layoutWeight(1)
      .onRefreshing((): void => { void this.reload(); })
    }
  }

  @Builder
  OfficialRow(item: OfficialNoticeItem) {
    if (item.kind === 'system') { this.OfficialSystemRow(item) }
    else { this.OfficialCard(item) }
  }

  /** 居中小字：7001-7022 / 22 / -7013 这类系统提示不画卡片。 */
  @Builder
  OfficialSystemRow(item: OfficialNoticeItem) {
    Row() {
      Text(item.body.length > 0 ? item.body : '系统提示')
        .fontSize(12).fontColor(AppTheme.TEXT_MUTED).maxLines(4)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .textAlign(TextAlign.Center).width('100%')
    }
    .width('100%').padding({ top: 10, bottom: 10, left: 24, right: 24 })
    .justifyContent(FlexAlign.Center)
  }

  @Builder
  OfficialCard(item: OfficialNoticeItem) {
    FeedListCardShell({
      onTap: (): void => { this.openOfficial(item); },
      content: (): void => { this.OfficialCardBody(item); }
    })
  }

  @Builder
  OfficialCardBody(item: OfficialNoticeItem) {
    Column({ space: 10 }) {
      Row({ space: 8 }) {
        AvatarComponent({
          url: item.senderAvatar,
          avatarSize: 28,
          fallbackName: item.senderName.length > 0 ? item.senderName : '官方账号'
        })
        Text(item.senderName.length > 0 ? item.senderName : '官方账号')
          .fontSize(13).fontWeight(FontWeight.Medium).fontColor(AppTheme.TEXT_SUB)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
        if (item.timeMs > 0) {
          Text(this.timeText(item.timeMs)).fontSize(11).fontColor(AppTheme.TEXT_MUTED)
        }
      }.width('100%').alignItems(VerticalAlign.Center)
      if (item.title.length > 0) {
        Text(item.title).fontSize(16).fontWeight(FontWeight.Medium).fontColor(AppTheme.TEXT_MAIN)
          .maxLines(3).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
      }
      if (item.body.length > 0) {
        Text(item.body).fontSize(14).fontColor(AppTheme.TEXT_SUB).lineHeight(22)
          .maxLines(6).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
      }
      if (item.images.length > 0) { this.OfficialImages(item) }
      if (item.forumName.length > 0) {
        Text(item.forumName.endsWith('吧') ? item.forumName : item.forumName + '吧')
          .fontSize(11).fontColor(AppTheme.TEXT_MUTED).maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
      }
    }.width('100%').alignItems(HorizontalAlign.Start)
  }

  @Builder
  OfficialImages(item: OfficialNoticeItem) {
    if (item.images.length === 1) {
      // 单图是横版活动 Banner：比例未知先按 2.2 占位，加载后按原图比例（限幅）回正，不裁左右文字
      OfficialBannerImage({ url: item.images[0], radius: OFFICIAL_IMAGE_RADIUS })
    } else {
      Row({ space: 6 }) {
        ForEach(item.images, (url: string) => {
          Image(url).width(OFFICIAL_THUMB_SIZE).height(OFFICIAL_THUMB_SIZE)
            .borderRadius(OFFICIAL_IMAGE_RADIUS).objectFit(ImageFit.Cover).accessibilityLevel('no')
        }, (url: string) => url)
      }.width('100%')
    }
  }

  @Builder
  OfficialFooter() {
    Text('当前仅展示最近官方消息')
      .fontSize(11).fontColor(AppTheme.TEXT_MUTED).width('100%')
      .textAlign(TextAlign.Center).padding({ top: 14, bottom: 14 })
  }

  /** 只接受安全整数的 tid/uid；schema 与外链一律不跳（第一版不做端内协议承接）。 */
  private safeId(text: string): number {
    if (!/^[0-9]+$/.test(text)) { return 0; }
    const value: number = Number(text);
    return Number.isSafeInteger(value) && value > 0 ? value : 0;
  }

  private openOfficial(item: OfficialNoticeItem): void {
    const tid: number = this.safeId(item.threadIdText);
    if (tid > 0) {
      if (item.forumName.length > 0) {
        NavigationService.openThreadDetail({ tid: tid, forumName: item.forumName });
      } else {
        NavigationService.openThreadDetail({ tid: tid });
      }
      return;
    }
    if (item.linkDisabled) { return; }
    const uid: number = this.safeId(item.uidText);
    if (uid > 0) {
      NavigationService.openUser({ uid: uid, portrait: item.portrait, name: '官方账号' });
    }
  }

  private ownName(): string { return authSession.snapshot.nickname || authSession.snapshot.userName || '我'; }

  private openAuthor(author: NotifyAuthor): void {
    if (author.userId <= 0 && author.portrait.length === 0) { return; }
    NavigationService.openUser({ uid: author.userId, portrait: author.portrait, name: author.displayName() });
  }

  @Builder
  NotifyRow(item: NotifyItem) {
    if (item.kind === 'at') { this.MentionRow(item) }
    else { this.InteractionCard(item) }
  }

  @Builder
  InteractionCard(item: NotifyItem) {
    FeedListCardShell({
      onTap: (): void => { this.openTarget(item); },
      content: (): void => { this.InteractionCardBody(item); }
    })
  }

  @Builder
  InteractionCardBody(item: NotifyItem) {
    Column({ space: 14 }) {
      Row({ space: 10 }) {
        AvatarComponent({ url: item.avatar, avatarSize: 42, fallbackName: item.displayName() })
          .onClick(() => { this.openUser(item); })
        Column({ space: 4 }) {
          Text(item.displayName()).fontSize(15).fontWeight(FontWeight.Medium).fontColor(AppTheme.TEXT_MAIN)
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            .onClick(() => { this.openUser(item); })
          if (item.timeMs > 0) {
            Text(this.timeText(item.timeMs)).fontSize(11).fontColor(AppTheme.TEXT_MUTED)
          }
        }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      }.width('100%')

      if (item.kind === 'agree') {
        Column({ space: 8 }) {
          Text(item.hasPost ? '赞了你的回复' : item.threadId > 0 ? '赞了你的帖子' : '赞了你的内容')
            .fontSize(14).fontColor(AppTheme.TEXT_MAIN).width('100%')
          if (item.excerpt.length > 0) {
            Text(`${item.postAuthor.displayName() || this.ownName()}：${item.excerpt}`)
              .fontSize(14).fontColor(AppTheme.TEXT_SUB).lineHeight(22)
              .maxLines(4).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
              .padding({ left: 10, top: 8, right: 10, bottom: 8 })
              .backgroundColor(AppTheme.SURFACE_MUTED).borderRadius(8)
          }
        }.width('100%').alignItems(HorizontalAlign.Start)
        .onClick(() => { this.openTarget(item); })
      } else {
        Text(item.replyText(this.ownName()))
          .fontSize(15).fontColor(AppTheme.TEXT_MAIN).lineHeight(24)
          .maxLines(5).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
          .onClick(() => { this.openTarget(item); })
      }
      if (item.deleted) {
        Text(item.kind === 'reply' ? '原帖已删除' : '原内容已删除').fontSize(12).fontColor(AppTheme.TEXT_MUTED)
      }
      this.ThreadContext(item)
    }.width('100%').alignItems(HorizontalAlign.Start)
  }

  @Builder
  ThreadContext(item: NotifyItem) {
    Column({ space: 8 }) {
      if (item.threadAuthor.displayName().length > 0 || item.threadAuthor.avatar.length > 0) {
        Row({ space: 8 }) {
          AvatarComponent({ url: item.threadAuthor.avatar, avatarSize: 24,
            fallbackName: item.threadAuthor.displayName() })
          if (item.threadAuthor.displayName().length > 0) {
            Text(item.threadAuthor.displayName()).fontSize(12).fontColor(AppTheme.TEXT_SUB)
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
          }
        }.width('100%').onClick(() => { this.openAuthor(item.threadAuthor); })
      }
      Text(item.title || '查看原帖')
        .fontSize(14).fontWeight(FontWeight.Medium)
        .fontColor(item.kind === 'reply' && item.deleted ? AppTheme.TEXT_MUTED : AppTheme.TEXT_MAIN).lineHeight(22)
        .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
      if (item.forumName.length > 0) {
        Text(item.forumName.endsWith('吧') ? item.forumName : `${item.forumName}吧`)
          .fontSize(12).fontColor(AppTheme.TEXT_MUTED).maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
      }
    }.alignItems(HorizontalAlign.Start).width('100%').padding(12)
    .borderRadius(10).backgroundColor(AppTheme.SURFACE_MUTED)
    .onClick(() => { this.openTarget(item, true); })
  }

  @Builder
  MentionRow(item: NotifyItem) {
    FeedListCardShell({
      onTap: (): void => { this.openTarget(item); },
      content: (): void => { this.MentionRowBody(item); }
    })
  }

  @Builder
  MentionRowBody(item: NotifyItem) {
    Row({ space: 12 }) {
      AvatarComponent({ url: item.avatar, avatarSize: 42, fallbackName: item.displayName() })
        .onClick(() => { this.openUser(item); })
      Column({ space: 5 }) {
        Row({ space: 6 }) {
          Text(item.displayName())
            .fontSize(15).fontWeight(FontWeight.Medium).fontColor(AppTheme.TEXT_MAIN)
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            .onClick(() => { this.openUser(item); })
          Text(item.kind === 'agree' ? '赞了你的内容' : item.kind === 'at' ? '提到了你' : '回复了你')
            .fontSize(13).fontColor(AppTheme.TEXT_SUB)
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
        }
        .width('100%')
        if (item.deleted) {
          Text('原内容已删除').fontSize(13).fontColor(AppTheme.TEXT_SUB)
        }
        if (item.title.length > 0) {
          Text(item.title).fontSize(14).fontWeight(FontWeight.Medium).fontColor(AppTheme.TEXT_MAIN)
            .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
        }
        if (this.lineOf(item).length > 0) {
          Text(this.lineOf(item))
            .fontSize(13).fontColor(AppTheme.TEXT_MAIN).maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
        }
        if (item.timeMs > 0) {
          Text(this.timeText(item.timeMs))
            .fontSize(11).fontColor(AppTheme.TEXT_MUTED)
        }
        if (item.quoteContent.length > 0 && item.excerpt.length > 0 && item.quoteContent !== item.excerpt) {
          Text(`我的内容：${item.quoteContent}`).fontSize(12).fontColor(AppTheme.TEXT_SUB)
            .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(14).fontColor([AppTheme.ARROW_ROW])
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
  }

  /** 时间文案：与全站统一（`model/TimeText`），不再自带一份「当天只给时分」的实现。 */
  private timeText(timeMs: number): string {
    return formatFeedTime(timeMs, Date.now());
  }
}
