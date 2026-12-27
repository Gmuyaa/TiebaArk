import { motionEdgeEffect } from '../common/appearance/MotionPolicy';
import { themeModeStore } from '../common/appearance/ThemeModeStore';
import { haptics } from '../common/appearance/Haptics';
import { PageState, ListFooter } from '../components/PageState';
import { PullRefreshHeader, PULL_REFRESH_OFFSET } from '../components/RefreshSpinner';
import { FollowButton } from '../components/FollowButton';
import { followChanges } from '../viewmodel/FollowActionVM';
import { authSession, AuthSession } from '../auth/AuthSession';
/** 吧资料/吧规/吧务团队/关注/粉丝：同一共享导航栈中的独立内容页面。 */
import { common } from '@kit.AbilityKit';
import { HdsNavDestination } from '@kit.UIDesignKit';
import { PageHeader } from '../components/PageHeader';
import { AvatarComponent } from '../components/AvatarComponent';
import { ForumLevelBadge } from '../components/ForumLevelBadge';
import { RoleBadge } from '../components/RoleBadge';
import {
  RoleBadgeKind, formatMemberRoleBadgeLabel, resolveMemberRoleKind
} from '../common/appearance/RoleBadgeDesign';
import { ForumAvatarImage, forumAvatarRadius } from '../components/ForumAvatarImage';
import { PostContentInline } from '../components/PostContentInline';
import { DirectoryKind, DirectoryRoleGroup, DirectoryUser, ForumRuleSection, fanFollowTime, groupUsersByRole } from '../model/PageDirectory';
import { ContentKind, ContentPiece } from '../model/ThreadDetail';
import { formatCount } from '../model/UserProfile';
import { DirectoryPageParams, NavigationService } from '../navigation/AppNavigation';
import { openContentPiece } from '../navigation/ContentNavigation';
import { DirectoryVM } from '../viewmodel/DirectoryVM';
import { AppTheme } from '../theme/Theme';
import { CardSurfaceStyle } from '../common/appearance/CardSurfaceStyle';
import { UiLayout } from '../common/appearance/UiLayout';
import { topBarBlurStore } from '../common/appearance/TopBarBlurStore';
import { buildHdsTitleBarBlurStyle } from '../common/appearance/TopBarBlurStyleBuilder';
import { TopBarFogScrim, isTopFogTriggered } from '../components/TopBarBlurScrim';
import { STATUS_BAR_FALLBACK_VP, readStatusBarVp } from '../utils/SafeArea';

@ComponentV2
export struct DirectoryPage {
  @Local pullRefreshDragging: boolean = false;
  @Local private topFogVisible: boolean = false;
  private listScroller: ListScroller = new ListScroller();
  private refreshHapticFired: boolean = false;
  @Param routeParams: DirectoryPageParams | undefined = undefined;
  @Local vm: DirectoryVM = new DirectoryVM();
  @Local statusBarH: number = STATUS_BAR_FALLBACK_VP;
  @Local refreshing: boolean = false;
  @Local auth: AuthSession = authSession;
  @Local removeDialogUid: number = 0;

  @Monitor('auth.snapshot')
  onAccountChanged(): void { void this.reload(); }

  private changes = followChanges;
  private relationshipRefreshPending: boolean = false;
  @Monitor('changes.users')
  refreshRelationships(): void {
    if ((this.kind() === 'fans' || this.kind() === 'following') && this.routeParams?.id === authSession.snapshot.uid) {
      this.relationshipRefreshPending = true;
      this.applyRelationshipRefresh();
    }
  }
  @Monitor('vm.loading', 'vm.loadingMore', 'vm.removingUid')
  applyRelationshipRefresh(): void {
    if (!this.relationshipRefreshPending || this.vm.loading || this.vm.loadingMore || this.vm.removingUid > 0) { return; }
    this.relationshipRefreshPending = false;
    this.reload();
  }
  private context(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }
  private kind(): DirectoryKind { return this.routeParams?.kind ?? 'forum'; }
  private ownFans(): boolean {
    return this.kind() === 'fans' && authSession.isLoggedIn() && this.routeParams?.id === authSession.snapshot.uid;
  }
  private listPreface(): string {
    const text: string = this.vm.data.preface;
    return this.kind() === 'fans' && text === '仅展示登录粉丝和正常账号' ? '' : text;
  }
  private title(): string {
    if (this.ownFans()) { return '全部粉丝'; }
    if (this.routeParams?.title) { return this.routeParams.title; }
    if (this.kind() === 'rules') { return '吧规'; }
    if (this.kind() === 'team') { return '吧务团队'; }
    if (this.kind() === 'fans') { return '粉丝'; }
    if (this.kind() === 'following') { return '关注的人'; }
    return '吧资料';
  }
  aboutToAppear(): void {
    readStatusBarVp(this.context()).then((vp: number) => { this.statusBarH = vp; }).catch(() => {});
    this.vm = new DirectoryVM();
    this.reload();
  }
  aboutToDisappear(): void { this.vm.dispose(); }
  private async reload(more: boolean = false): Promise<void> {
    await this.vm.load(this.context(), this.kind(), this.routeParams?.id ?? 0, more);
  }
  private openForumPart(kind: DirectoryKind): void {
    NavigationService.openDirectory({ kind, id: this.routeParams?.id ?? 0,
      forumName: this.vm.data.forum.name || this.routeParams?.forumName });
  }
  private roleLabel(role: string): string {
    if (role === 'manager') { return '吧主'; }
    if (role === 'assist') { return '小吧主'; }
    if (role === 'forum_helper') { return '贴吧助手'; }
    return /^[A-Za-z_]+$/.test(role) ? '吧务成员' : role;
  }
  private openUser(user: DirectoryUser): void {
    if (user.uid <= 0 && user.portrait.length === 0) {
      this.getUIContext().getPromptAction().showToast({ message: '没有取得用户身份' }); return;
    }
    NavigationService.openUser({ uid: user.uid, portrait: user.portrait, name: user.name });
  }

  private async confirmRemoveFan(user: DirectoryUser): Promise<void> {
    if (!this.ownFans() || !Number.isSafeInteger(user.uid) || user.uid <= 0 ||
      this.removeDialogUid > 0 || this.vm.removingUid > 0) { return; }
    const account: string = authSession.sessionKey();
    const target: DirectoryVM = this.vm;
    this.removeDialogUid = user.uid;
    try {
      const confirm = await this.getUIContext().getPromptAction().showDialog({
        title: '移除粉丝', message: '移除粉丝后，对方将不再关注你，也不会给TA发送消息',
        buttons: [{ text: '取消', color: AppTheme.TEXT_SUB }, { text: '确定', color: AppTheme.ACCENT }]
      });
      if (confirm.index !== 1 || account !== authSession.sessionKey() || !this.ownFans()) { return; }
      const message: string = await target.removeFan(this.context(), user, account);
      if (message.length > 0 && account === authSession.sessionKey()) {
        this.getUIContext().getPromptAction().showToast({ message });
      }
    } catch (err) { /* 取消或关闭确认框不执行移除。 */ }
    finally { this.removeDialogUid = 0; }
  }

  private headerTotalHeight(): number {
    return this.statusBarH + UiLayout.HEADER_HEIGHT;
  }

  private syncTopFog(): void {
    const next: boolean = isTopFogTriggered(this.listScroller);
    if (next !== this.topFogVisible) {
      this.topFogVisible = next;
    }
  }

  @Builder
  private HdsTopBar() {
    Column() {
      PageHeader({ title: this.title(), topInset: this.statusBarH, onBack: (): void => { NavigationService.back(); } })
    }
    .width('100%')
    .height('100%')
    .alignItems(HorizontalAlign.Start)
    .clip(false)
    .transition(TransitionEffect.IDENTITY)
  }

  @Builder
  PullHeader() { PullRefreshHeader({ inset: this.headerTotalHeight(), active: this.refreshing || this.pullRefreshDragging }) }

  build() {
    HdsNavDestination() {
      Stack({ alignContent: Alignment.Top }) {
        Refresh({ refreshing: $$this.refreshing, builder: (): void => { this.PullHeader(); } }) {
          List({ space: (this.kind() === 'fans' || this.kind() === 'following') ? 0 : (this.kind() === 'team' ? 8 : 12), scroller: this.listScroller }) {
            if (this.vm.error.length > 0) {
              ListItem() {
                PageState({ compact: true, title: '加载失败', message: this.vm.error, actionLabel: '重试',
                  onAction: (): void => { void this.reload(); } })
              }
            }
            if (!this.vm.loaded && this.vm.loading) {
              ListItem() { PageState({ loading: true, message: '正在加载…' }) }
            } else if (this.vm.loaded) {
              if (this.kind() === 'forum' && this.vm.data.forum.id > 0) {
                ListItem() { this.ForumCard() }
                ListItem() {
                  Column() {
                    Column() {
                      this.GroupedEntryRow($r('sys.symbol.doc_plaintext'), '吧规', (): void => { this.openForumPart('rules'); })
                      Divider().color(AppTheme.DIVIDER).strokeWidth(0.5).margin({ left: 48 })
                      this.GroupedEntryRow($r('sys.symbol.person_2'), '吧务团队', (): void => { this.openForumPart('team'); })
                    }
                    .width('100%')
                    .borderRadius(AppTheme.CARD_RADIUS)
                    .backgroundColor(AppTheme.CARD)
                    .clip(true)
                  }
                  .width('100%')
                  .borderRadius(AppTheme.CARD_RADIUS)
                  .shadow(CardSurfaceStyle.cardShadow(true))
                }
                if (this.routeParams?.fromForum !== true) {
                  ListItem() {
                    Row() {
                      Text('进入吧页')
                        .fontSize(15.5)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(AppTheme.ACCENT)
                    }
                    .width('100%')
                    .height(48)
                    .borderRadius(AppTheme.CARD_RADIUS)
                    .backgroundColor(AppTheme.CARD)
                    .shadow(CardSurfaceStyle.cardShadow(true))
                    .justifyContent(FlexAlign.Center)
                    .alignItems(VerticalAlign.Center)
                    .onClick((): void => {
                      NavigationService.openForum({ forumName: this.vm.data.forum.name });
                    })
                  }
                }
              } else if (this.kind() === 'rules') {
                if (this.vm.data.title.length > 0 || this.vm.data.preface.length > 0) {
                  ListItem() {
                    Column({ space: 10 }) {
                      Text(this.vm.data.title).fontSize(19).fontWeight(FontWeight.Medium).fontColor(AppTheme.TEXT_MAIN)
                      Text(this.vm.data.preface).fontSize(14).fontColor(AppTheme.TEXT_SUB)
                    }.alignItems(HorizontalAlign.Start).width('100%').padding(18)
                  }
                }
                ForEach(this.vm.data.rules, (rule: ForumRuleSection) => {
                  ListItem() { this.RuleCard(rule) }
                }, (rule: ForumRuleSection) => rule.title)
                if (this.vm.data.rules.length === 0 && this.vm.error.length === 0) {
                  ListItem() { PageState({ message: '该吧暂未公布吧规' }) }
                }
              } else if (this.kind() === 'team') {
                ForEach(groupUsersByRole(this.vm.data.users), (group: DirectoryRoleGroup) => {
                  ListItem() {
                    Column() {
                      Text(`${this.roleLabel(group.role)}  ${group.users.length}`)
                        .fontSize(13)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(AppTheme.NOTE_TEXT)
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                        .width('100%')
                        .padding({ left: 16, top: 10, bottom: 6 })
                      Column() {
                        Column() {
                          ForEach(group.users, (user: DirectoryUser, index: number) => {
                            Column() {
                              this.TeamMemberRow(user)
                              if (index < group.users.length - 1) {
                                Divider().color(AppTheme.DIVIDER).strokeWidth(0.5).margin({ left: 68 })
                              }
                            }
                          }, (user: DirectoryUser) => `${user.uid}-${user.portrait}`)
                        }
                        .width('100%')
                        .borderRadius(AppTheme.CARD_RADIUS)
                        .backgroundColor(AppTheme.CARD)
                        .clip(true)
                      }
                      .width('100%')
                      .borderRadius(AppTheme.CARD_RADIUS)
                      .shadow(CardSurfaceStyle.cardShadow(true))
                    }
                    .width('100%')
                    .alignItems(HorizontalAlign.Start)
                  }
                }, (group: DirectoryRoleGroup) => this.roleLabel(group.role))
                if (this.vm.data.users.length === 0 && this.vm.error.length === 0) {
                  ListItem() { PageState({ message: '暂无可展示的内容' }) }
                }
              } else if (this.kind() !== 'forum') {
                if (this.listPreface().length > 0) {
                  ListItem() { Text(this.listPreface()).fontColor(AppTheme.TEXT_SUB).fontSize(13).padding(16) }
                }
                ForEach(this.vm.data.users, (user: DirectoryUser, index: number) => {
                  ListItem() {
                    if (this.kind() === 'fans') { this.FanRow(user) }
                    else { this.FollowingRow(user, index, this.vm.data.users.length) }
                  }.swipeAction({ end: this.ownFans() && user.uid > 0 ? (): void => { this.RemoveFanAction(user); } : undefined,
                    edgeEffect: SwipeEdgeEffect.None })
                }, (user: DirectoryUser) => `${user.uid}-${user.portrait}-${user.role}`)
                if (this.vm.data.users.length === 0 && this.vm.error.length === 0) {
                  ListItem() { PageState({ message: '暂无可展示的内容' }) }
                }
                if (this.kind() === 'fans' || this.kind() === 'following') {
                  ListItem() {
                    ListFooter({ loading: this.vm.loadingMore, error: this.vm.pagingError,
                      hasMore: this.vm.data.hasMore, endText: this.vm.pagingNeedsRefresh ? '列表已变化，下拉刷新后继续查看' : '已显示全部可见用户',
                      onRetry: (): void => { void this.reload(true); } })
                  }
                }
              }
            }

          }.width('100%').height('100%')
          .contentStartOffset(this.headerTotalHeight() + 8)
          .padding({ left: 12, right: 12 })
          .edgeEffect(motionEdgeEffect())
          .onDidScroll((): void => { this.syncTopFog(); })
          .onReachStart((): void => { if (this.topFogVisible) { this.topFogVisible = false; } })
          .onReachEnd(() => {
            if (this.vm.pagingError.length === 0) { this.reload(true); }
          })
        }.width('100%').height('100%').refreshOffset(PULL_REFRESH_OFFSET)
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
        }).onRefreshing(async () => {
          await this.reload(); this.refreshing = false;
        })

        TopBarFogScrim({
          visible: this.topFogVisible,
          coreHeight: this.headerTotalHeight(),
          hdsPaired: true
        })
          .position({ x: 0, y: 0 })
      }
      .width('100%').height('100%').backgroundColor(AppTheme.BG)
      .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.TOP, LayoutSafeAreaEdge.BOTTOM])
    }
    .titleBar({
      style: buildHdsTitleBarBlurStyle(topBarBlurStore.snapshot(), true),
      content: { stackBuilder: (): void => { this.HdsTopBar(); } }
    })
    .hideBackButton(true)
    .hideTitleBar(false)
    .bindToScrollable([this.listScroller])
    .systemBarStyle(
      { statusBarContentColor: AppTheme.statusBarColor(themeModeStore.isDark) },
      { statusBarContentColor: AppTheme.statusBarColor(themeModeStore.isDark) }
    )
  }

  @Builder
  GroupedEntryRow(icon: Resource, label: string, onTap: () => void) {
    Row({ space: 14 }) {
      SymbolGlyph(icon).fontSize(18).fontColor([AppTheme.TEXT_SUB])
      Text(label).fontSize(15.5).fontColor(AppTheme.TEXT_MAIN).layoutWeight(1)
      SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(14).fontColor([AppTheme.ARROW_ROW])
    }
    .width('100%')
    .constraintSize({ minHeight: 52 })
    .padding({ left: 16, right: 16, top: 14, bottom: 14 })
    .alignItems(VerticalAlign.Center)
    .onClick(onTap)
  }

  @Builder
  ForumCard() {
    Column({ space: 14 }) {
      Row({ space: 14 }) {
        ForumAvatarImage({ url: this.vm.data.forum.avatar, forumName: this.vm.data.forum.name,
          avatarSize: 64, radius: forumAvatarRadius(64) })
        Column({ space: 6 }) {
          Text(this.vm.data.forum.name.endsWith('吧') ? this.vm.data.forum.name : `${this.vm.data.forum.name}吧`)
            .fontSize(22).fontWeight(FontWeight.Bold).fontColor(AppTheme.TEXT_MAIN)
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          if (this.vm.data.forum.category.length > 0) {
            Text(this.vm.data.forum.category)
              .fontSize(11.5)
              .fontColor(AppTheme.TEXT_SUB)
              .padding({ left: 8, right: 8, top: 2, bottom: 2 })
              .borderRadius(8)
              .backgroundColor(AppTheme.SURFACE_MUTED)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
        }.alignItems(HorizontalAlign.Start).layoutWeight(1)
        FollowButton({ kind: 'forum', targetId: this.vm.data.forum.id, targetName: this.vm.data.forum.name,
          flatStyle: true })
      }.width('100%').alignItems(VerticalAlign.Center)
      Row({ space: 14 }) {
        Row({ space: 4 }) {
          Text('关注').fontSize(13).fontColor(AppTheme.TEXT_SUB)
          Text(formatCount(this.vm.data.forum.members))
            .fontSize(14).fontWeight(FontWeight.Bold).fontColor(AppTheme.TEXT_MAIN)
            .fontFeature('"tnum" 1')
        }.alignItems(VerticalAlign.Center)
        Row({ space: 4 }) {
          Text('主题').fontSize(13).fontColor(AppTheme.TEXT_SUB)
          Text(formatCount(this.vm.data.forum.threads))
            .fontSize(14).fontWeight(FontWeight.Bold).fontColor(AppTheme.TEXT_MAIN)
            .fontFeature('"tnum" 1')
        }.alignItems(VerticalAlign.Center)
      }.width('100%').alignItems(VerticalAlign.Center)
      if (this.vm.data.forum.slogan.length > 0 || this.vm.data.forum.description.length > 0) {
        Divider().color(AppTheme.DIVIDER).strokeWidth(0.5)
      }
      if (this.vm.data.forum.slogan.length > 0) {
        Text(this.vm.data.forum.slogan).fontSize(16).fontColor(AppTheme.TEXT_MAIN)
      }
      if (this.vm.data.forum.description.length > 0) {
        if (this.vm.data.forum.descriptionPieces.length > 0) {
          Text() {
            PostContentInline({ pieces: this.vm.data.forum.descriptionPieces, emojiSize: 18,
              textColor: AppTheme.TEXT_SUB, accentColor: AppTheme.ACCENT_DARK,
              onActivate: (piece: ContentPiece): void => { openContentPiece(piece, this.getUIContext()); } })
          }.fontSize(14).lineHeight(23)
        } else {
          Text(this.vm.data.forum.description).fontSize(14).fontColor(AppTheme.TEXT_SUB).lineHeight(23)
        }
      }
    }.width('100%').alignItems(HorizontalAlign.Start).padding(20)
    .borderRadius(AppTheme.CARD_RADIUS).backgroundColor(AppTheme.CARD)
    .shadow(CardSurfaceStyle.cardShadow(true))
  }

  @Builder
  FanRow(user: DirectoryUser) {
    Row({ space: 12 }) {
      Row({ space: 12 }) {
        AvatarComponent({ url: user.avatar, avatarSize: 44, fallbackName: user.name })
        Column({ space: 5 }) {
          Text(user.name).fontSize(16).fontWeight(FontWeight.Medium).fontColor(AppTheme.TEXT_MAIN)
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(fanFollowTime(user.followTimeMs, Date.now(), this.ownFans()))
            .fontSize(13).fontColor(AppTheme.TEXT_SUB).maxLines(2)
        }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      }.layoutWeight(1).onClick(() => { this.openUser(user); })
      FollowButton({ targetId: user.uid, portrait: user.portrait, targetName: user.name,
        fansStyle: this.ownFans(), flatStyle: true })
    }.width('100%').padding({ left: 4, right: 4, top: 10, bottom: 10 })
    .backgroundColor(AppTheme.BG).enabled(this.vm.removingUid !== user.uid)
    .accessibilityDescription(this.ownFans() ? '左划可移除粉丝' : '')
  }

  @Builder
  RemoveFanAction(user: DirectoryUser) {
    Row() {
      Text(this.vm.removingUid === user.uid ? '移除中' : '移除')
        .fontSize(16).fontWeight(FontWeight.Medium).fontColor(AppTheme.NOTIFY_BADGE_TEXT)
    }.width(80).height('100%').justifyContent(FlexAlign.Center)
    .backgroundColor(AppTheme.NOTIFY_BADGE_BACKGROUND)
    .enabled(this.vm.removingUid === 0 && this.removeDialogUid === 0)
    .accessibilityGroup(true).accessibilityText('移除粉丝')
    .onClick(() => { void this.confirmRemoveFan(user); })
  }

  private teamExtraText(user: DirectoryUser): string {
    const intro: string = user.intro.trim();
    if (intro.length === 0) { return ''; }
    if (intro === user.role || intro === this.roleLabel(user.role)) { return ''; }
    return intro;
  }

  @Builder
  TeamMemberRow(user: DirectoryUser) {
    Row({ space: 14 }) {
      AvatarComponent({ url: user.avatar, avatarSize: 40, fallbackName: user.name })
      Column({ space: 4 }) {
        Text(user.name).fontSize(15.5).fontWeight(FontWeight.Medium).fontColor(AppTheme.TEXT_MAIN)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        if (resolveMemberRoleKind(user.role) !== RoleBadgeKind.NONE || user.level > 0 || this.teamExtraText(user).length > 0) {
          Row({ space: 6 }) {
            if (resolveMemberRoleKind(user.role) !== RoleBadgeKind.NONE) {
              RoleBadge({
                kind: resolveMemberRoleKind(user.role),
                label: formatMemberRoleBadgeLabel(user.role)
              })
            }
            if (user.level > 0) {
              ForumLevelBadge({ level: user.level, levelName: user.levelName })
            }
            if (this.teamExtraText(user).length > 0) {
              Text(this.teamExtraText(user)).fontSize(12).fontColor(AppTheme.TEXT_SUB)
                .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).flexShrink(1)
            }
          }
          .alignItems(VerticalAlign.Center)
        }
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(14).fontColor([AppTheme.ARROW_ROW])
    }
    .width('100%')
    .constraintSize({ minHeight: 58 })
    .padding({ left: 14, right: 14, top: 9, bottom: 9 })
    .alignItems(VerticalAlign.Center)
    .onClick(() => { this.openUser(user); })
  }

  @Builder
  FollowingRow(user: DirectoryUser, index: number, total: number) {
    Column() {
      Row({ space: 14 }) {
        AvatarComponent({ url: user.avatar, avatarSize: 40, fallbackName: user.name })
        Column({ space: 4 }) {
          Text(user.name).fontSize(15.5).fontWeight(FontWeight.Medium).fontColor(AppTheme.TEXT_MAIN)
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          if (user.intro.length > 0) {
            Text(user.intro).fontSize(12).fontColor(AppTheme.TEXT_SUB)
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          }
        }.alignItems(HorizontalAlign.Start).layoutWeight(1)
        SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(14).fontColor([AppTheme.ARROW_ROW])
      }
      .width('100%')
      .constraintSize({ minHeight: 58 })
      .padding({ left: 14, right: 14, top: 9, bottom: 9 })
      .alignItems(VerticalAlign.Center)
      .onClick(() => { this.openUser(user); })

      if (index < total - 1) {
        Divider().color(AppTheme.DIVIDER).strokeWidth(0.5).margin({ left: 68 })
      }
    }
    .width('100%')
    .backgroundColor(AppTheme.CARD)
    .borderRadius({
      topLeft: index === 0 ? 16 : 0,
      topRight: index === 0 ? 16 : 0,
      bottomLeft: index === total - 1 ? 16 : 0,
      bottomRight: index === total - 1 ? 16 : 0
    })
    .clip(true)
  }

  @Builder
  RuleCard(rule: ForumRuleSection) {
    Column({ space: 12 }) {
      if (rule.title.length > 0) {
        Text(rule.title).fontSize(17).fontWeight(FontWeight.Medium).fontColor(AppTheme.TEXT_MAIN)
      }
      ForEach(rule.paragraphs, (pieces: ContentPiece[]) => {
        Text() {
          PostContentInline({ pieces, emojiSize: 18, textColor: AppTheme.TEXT_MAIN,
            accentColor: AppTheme.ACCENT_DARK,
            onActivate: (piece: ContentPiece): void => { openContentPiece(piece, this.getUIContext()); } })
        }.fontSize(14).lineHeight(23).width('100%')
        ForEach(pieces.filter((piece: ContentPiece) => piece.kind === ContentKind.IMAGE), (piece: ContentPiece) => {
          Image(piece.imageUrl).width('100%').objectFit(ImageFit.Contain)
        }, (piece: ContentPiece, index: number) => `${index}:${piece.imageUrl}`)
      }, (pieces: ContentPiece[], index: number) =>
        `${index}:${pieces.map((piece: ContentPiece): string => piece.text.length > 0 ? piece.text : piece.imageUrl).join('|')}`)
    }.width('100%').alignItems(HorizontalAlign.Start).padding(18)
    .borderRadius(AppTheme.CARD_RADIUS).backgroundColor(AppTheme.CARD)
    .shadow(CardSurfaceStyle.cardShadow(true))
  }
}
