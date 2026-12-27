import { motionEdgeEffect } from '../common/appearance/MotionPolicy';
import { themeModeStore } from '../common/appearance/ThemeModeStore';
import { haptics } from '../common/appearance/Haptics';
import { PageState, ListFooter } from '../components/PageState';
import { ForumLevelBadge } from '../components/ForumLevelBadge';
import { RoleBadge } from '../components/RoleBadge';
import {
  RoleBadgeKind, formatMemberRoleBadgeLabel, resolveMemberRoleKind
} from '../common/appearance/RoleBadgeDesign';
import { PullRefreshHeader, PULL_REFRESH_OFFSET } from '../components/RefreshSpinner';

import { common } from '@kit.AbilityKit';
import { HdsNavDestination } from '@kit.UIDesignKit';
import { AvatarComponent } from '../components/AvatarComponent';
import { PageHeader } from '../components/PageHeader';
import { ForumMemberGroup, ForumMemberItem, groupTitle, previewNote, roleLabel } from '../model/ForumMember';
import { ForumMemberPageParams, NavigationService } from '../navigation/AppNavigation';
import { AppTheme } from '../theme/Theme';
import { UiLayout } from '../common/appearance/UiLayout';
import { topBarBlurStore } from '../common/appearance/TopBarBlurStore';
import { buildHdsTitleBarBlurStyle } from '../common/appearance/TopBarBlurStyleBuilder';
import { TopBarFogScrim, isTopFogTriggered } from '../components/TopBarBlurScrim';
import { STATUS_BAR_FALLBACK_VP, readStatusBarVp } from '../utils/SafeArea';
import { ForumMemberVM } from '../viewmodel/ForumMemberVM';

@ComponentV2
export struct ForumMemberPage {
  @Local pullRefreshDragging: boolean = false;
  @Local private topFogVisible: boolean = false;
  private listScroller: ListScroller = new ListScroller();
  private refreshHapticFired: boolean = false;
  @Param routeParams: ForumMemberPageParams | undefined = undefined;
  @Local vm: ForumMemberVM = new ForumMemberVM();
  @Local statusBarH: number = STATUS_BAR_FALLBACK_VP;
  @Local refreshing: boolean = false;

  private context(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  private title(): string {
    const custom: string | undefined = this.routeParams?.title;
    if (custom !== undefined && custom.length > 0) { return custom; }
    const name: string = this.vm.forumName.length > 0 ? this.vm.forumName
      : (this.routeParams?.forumName ?? '');
    return name.length > 0 ? `${name}吧成员` : '吧成员';
  }

  aboutToAppear(): void {
    readStatusBarVp(this.context()).then((vp: number) => { this.statusBarH = vp; }).catch(() => {});
    void this.reload();
  }

  private async reload(): Promise<void> {
    await this.vm.load(this.context(), this.routeParams?.forumId ?? 0, this.routeParams?.forumName ?? '');
  }

  /** 成员二级行：角色与等级可能有、可能都没有，都没有就不画这一行（不编占位文字） */
  private detailOf(member: ForumMemberItem): string {
    const parts: string[] = [];
    const role: string = roleLabel(member.roleName);
    if (role.length > 0) { parts.push(role); }
    if (member.userLevel > 0) {
      parts.push(member.levelName.length > 0 ? `Lv.${member.userLevel} ${member.levelName}`
        : `Lv.${member.userLevel}`);
    }
    return parts.join('  ');
  }

  private openUser(member: ForumMemberItem): void {
    if (member.userId <= 0 && member.portrait.length === 0) {
      this.getUIContext().getPromptAction().showToast({ message: '没有取得用户身份' }); return;
    }
    NavigationService.openUser({ uid: member.userId, portrait: member.portrait, name: member.displayName() });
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
          List({ space: 12, scroller: this.listScroller }) {
            if (this.vm.error.length > 0) {
              ListItem() {
                PageState({ compact: true, title: '加载失败', message: this.vm.error, actionLabel: '重试',
                  onAction: (): void => { void this.reload(); } })
              }
            }
            if (!this.vm.loaded && this.vm.loading) {
              ListItem() { PageState({ loading: true, message: '正在加载…' }) }
            } else if (this.vm.loaded) {
              ForEach(this.vm.groups, (group: ForumMemberGroup) => {
                ListItem() { this.GroupHeader(group) }
                ForEach(group.members, (member: ForumMemberItem) => {
                  ListItem() { this.MemberRow(member) }
                }, (member: ForumMemberItem) => `${group.type}-${member.userId}-${member.portrait}`)
              }, (group: ForumMemberGroup) => group.type)
              if (!this.vm.hasGroups() && this.vm.error.length === 0) {
                ListItem() { PageState({ message: '这个吧暂时没有可展示的成员' }) }
              }
            }

          }.width('100%').height('100%')
          .contentStartOffset(this.headerTotalHeight() + 8)
          .padding({ left: 12, right: 12 })
          .edgeEffect(motionEdgeEffect())
          .onDidScroll((): void => { this.syncTopFog(); })
          .onReachStart((): void => { if (this.topFogVisible) { this.topFogVisible = false; } })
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
      }.width('100%').height('100%').backgroundColor(AppTheme.BG)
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
  GroupHeader(group: ForumMemberGroup) {
    Column({ space: 4 }) {
      Text(groupTitle(group.type)).fontSize(17).fontWeight(FontWeight.Medium).fontColor(AppTheme.TEXT_MAIN)
        .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      if (previewNote(group.total, group.members.length).length > 0) {
        Text(previewNote(group.total, group.members.length)).fontSize(12).fontColor(AppTheme.TEXT_SUB)
      }
    }.width('100%').alignItems(HorizontalAlign.Start).padding({ left: 4, top: 6, bottom: 2 })
  }

  @Builder
  MemberRow(member: ForumMemberItem) {
    Row({ space: 14 }) {
      AvatarComponent({ url: member.avatar, avatarSize: 46, fallbackName: member.displayName() })
      Column({ space: 7 }) {
        Text(member.displayName()).fontSize(16).fontWeight(FontWeight.Medium).fontColor(AppTheme.TEXT_MAIN)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        if (member.userLevel > 0 || resolveMemberRoleKind(member.roleName) !== RoleBadgeKind.NONE) {
          Row({ space: 6 }) {
            if (resolveMemberRoleKind(member.roleName) !== RoleBadgeKind.NONE) {
              RoleBadge({
                kind: resolveMemberRoleKind(member.roleName),
                label: formatMemberRoleBadgeLabel(member.roleName)
              })
            }
            if (member.userLevel > 0) {
              ForumLevelBadge({ level: member.userLevel, levelName: member.levelName })
            }
          }
          .alignItems(VerticalAlign.Center)
        } else if (this.detailOf(member).length > 0) {
          Text(this.detailOf(member)).fontSize(12).fontColor(AppTheme.TEXT_SUB).maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(14).fontColor([AppTheme.ARROW_ROW])
    }.width('100%').padding(16).borderRadius(AppTheme.CARD_RADIUS).backgroundColor(AppTheme.CARD)
    .onClick(() => { this.openUser(member); })
  }
}
