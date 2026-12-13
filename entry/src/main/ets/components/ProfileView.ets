/** 个人中心：账号资料、内容入口与设置入口。 */

import { RootPageHeader } from './PageHeader';
import { SettingsCard, SettingsEntryRow } from './SettingsComponents';
import { router } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import { authSession } from '../auth/AuthSession';
import { AuthSnapshot, LoginResult } from '../auth/AuthModel';
import { AppTheme } from '../theme/Theme';
import { visualThemeStore } from '../common/appearance/VisualThemeStore';
import { windowBreakpoint } from '../common/appearance/WindowBreakpointStore';
import {
  AccountSwitcherDialogContent, AccountSwitcherEntry, accountSwitcherDialogOptions,
  accountSwitcherListMaxHeight
} from './AccountSwitcherDialog';
import { AvatarComponent } from './AvatarComponent';
import { ForumActionButton } from './ForumActionButton';
import { GlassCircleButton } from './GlassCircleButton';
import { ThemeModeIcon } from './ThemeModeIcon';
import { portraitUrl } from '../model/ThreadDetail';
import { formatCount } from '../model/UserProfile';
import { NavigationService } from '../navigation/AppNavigation';
import { avatarTrace } from '../utils/AvatarTrace';
import { themeModeStore } from '../common/appearance/ThemeModeStore';
import { nextThemeModePref, themeModeLabel } from '../common/appearance/ThemeMode';
// 页面边距 / 卡片圆角 / 行内距统一读设置页的同一份真值源，两页同宽同规格
import { SettingsLayout } from '../common/appearance/SettingsLayout';

const HEADER_BUTTON: number = 38;
const HEADER_ICON: number = 20;
/** 统计单元格最小高度 */
const STAT_MIN_HEIGHT: number = 52;

interface ProfileRow {
  symbol: Resource;
  icon?: Resource;
  label: string;
  kind: string;
  iconColor: string;
  showDivider: boolean;
}

@ComponentV2
export struct ProfileView {
  @Param rows: ProfileRow[] = [
    {
      symbol: $r('sys.symbol.star_fill'), label: '我的收藏',
      kind: 'fav', iconColor: '#F59E0B', showDivider: true
    },
    {
      symbol: $r('sys.symbol.hand_thumbsup_fill'), label: '我的点赞',
      kind: 'like', iconColor: '#E11D48', showDivider: true
    },
    {
      symbol: $r('sys.symbol.clock_fill'), label: '浏览记录',
      kind: 'history', iconColor: '#8B5CF6', showDivider: false
    }
  ];
  /** 主标题按昵称、用户名、兜底文案依次选择。 */
  private accountTitle(snapshot: AuthSnapshot): string {
    if (!snapshot.isLoggedIn()) {
      return '未登录';
    }
    if (snapshot.nickname.length > 0) {
      return snapshot.nickname;
    }
    if (snapshot.userName.length > 0) {
      return snapshot.userName;
    }
    return '贴吧用户';
  }

  /**
   * "我的"页头像只来自服务端资料：编辑页的本机候选预览不经过这里 —— 待审核/传播延迟期间继续显示服务端
   * 当前生效的头像，不用本地候选图冒充已生效（见 KNOWN_ISSUES #18）。
   */
  private avatarUrl(): string {
    return portraitUrl(authSession.snapshot.portrait, authSession.avatarRevision);
  }

  private expValueText(snapshot: AuthSnapshot): string {
    if (!snapshot.socialLoaded) { return '—'; }
    if (snapshot.levelTargetScore > 0) {
      return `${snapshot.levelScore}/${snapshot.levelTargetScore}`;
    }
    if (snapshot.levelScore > 0) {
      return `经验 ${snapshot.levelScore}`;
    }
    return '—';
  }

  private expProgressPercent(snapshot: AuthSnapshot): number {
    if (!snapshot.socialLoaded || snapshot.levelTargetScore <= 0) { return 0; }
    const ratio: number = Math.min(1, Math.max(0, snapshot.levelScore / snapshot.levelTargetScore));
    return Math.round(ratio * 100);
  }

  /**
   * 经验条底轨色：用**中性叠加色**，不用 `SURFACE_MUTED`。
   *
   * 这一格直接落在页面背景上（`AppTheme.BG`），而 `SURFACE_MUTED`（浅色 #F0F0F4、纸色 #EFEAE0）
   * 与背景（#F2F2F7 / #F3EEE4）几乎是同一个灰，整条底轨看不出来、右端边界也糊。
   * 0.09 黑 / 0.14 白在深浅两套背景下都能压出可见边界，且不随主题色偏移。
   */
  private expTrackColor(): ResourceColor {
    return themeModeStore.isDark ? '#24FFFFFF' : '#17000000';
  }

  /** 未登录/失效时的一句话提示；已登录时返回空串（不占用渲染） */
  private noteLine(snapshot: AuthSnapshot): string {
    if (snapshot.isLoggedIn()) {
      return '';
    }
    if (snapshot.expiredReason.length > 0) {
      return snapshot.expiredReason;
    }
    return '登录后可点赞并使用写操作';
  }

  /** 关注/粉丝/发帖的显示值：没取到显示 `—`，取到了才显示数字 */
  private countText(snapshot: AuthSnapshot, value: number): string {
    return snapshot.socialLoaded ? formatCount(value) : '—';
  }

  // 在子节点的更新回调内读取 @Trace，不能把首帧格式化字符串传进 Builder 后固定下来。
  private statValue(label: string): string {
    const snapshot: AuthSnapshot = authSession.snapshot;
    if (label === '发帖') { return this.countText(snapshot, snapshot.threadNum); }
    if (label === '回帖') { return this.countText(snapshot, snapshot.postNum); }
    const value: number = label === '关注' ? snapshot.concernNum : snapshot.fansNum;
    return this.countText(snapshot, value);
  }

  /*
   * 等级与经验条**不接收参数**：@Builder 的按值参数在被替换的对象上不会触发内部刷新（快照整体替换时
   * 昵称会变、这里的 Lv. 与经验却停在上一个账号，切号后只有重启才正常），所以和 statValue 一样，
   * 在本 Builder 自己体内读 @Trace 源。
   */
  @Builder
  ProfileExperienceBar() {
    Column({ space: 5 }) {
      Row({ space: 6 }) {
        Text(authSession.snapshot.socialLoaded && authSession.snapshot.levelId > 0
          ? `Lv.${authSession.snapshot.levelId}` : 'Lv.—')
          .fontSize(12.5)
          .fontWeight(FontWeight.Bold)
          .fontStyle(FontStyle.Italic)
          .fontColor(AppTheme.ACCENT_DARK)
          .fontFeature('"tnum" 1')
          .flexShrink(0)
        Blank().layoutWeight(1)
        Text(this.expValueText(authSession.snapshot))
          .fontSize(11)
          .fontColor(AppTheme.TEXT_SUB)
          .fontFeature('"tnum" 1')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Stack({ alignContent: Alignment.Start }) {
        Row()
          .width('100%')
          .height(5)
          .borderRadius(2.5)
          .backgroundColor(this.expTrackColor())
        if (this.expProgressPercent(authSession.snapshot) > 0) {
          Row()
            .width(`${this.expProgressPercent(authSession.snapshot)}%`)
            .height(5)
            .borderRadius(2.5)
            .backgroundColor(AppTheme.ACCENT)
        }
      }
      .width('100%')
      .height(5)
    }
    .width('100%')
    .margin({ top: 2 })
    .alignItems(HorizontalAlign.Start)
  }

  /**
   * 外观切换按钮的图标：当前档位对应的原生图标（太阳 / 月亮 / 左右半实心圆）。直接读 `themeModeStore.pref`
   * 与 `isDark`（`@Trace`），档位或系统深浅一变就重跑 Builder，图标自动换到新档位那一态。
   */
  @Builder
  appearanceIcon() {
    ThemeModeIcon({ mode: themeModeStore.pref, isDark: themeModeStore.isDark, iconSize: HEADER_ICON })
  }

  @Local switchingAccountUid: number = 0;
  private accountDialogId: number = 0;
  private accountDialogSeq: number = 0;
  private accountDialogOpening: boolean = false;

  aboutToDisappear(): void {
    this.closeAccountSwitcher();
  }

  private hostContext(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  private showToast(message: string): void {
    try { this.getUIContext().getPromptAction().showToast({ message }); } catch (_) {}
  }

  private cycleThemeMode(): void {
    themeModeStore.setMode(nextThemeModePref(themeModeStore.pref), this.hostContext());
  }

  private openAccountSwitcher(): void {
    authSession.refreshSavedAccounts(this.hostContext());
    if (this.accountDialogOpening || this.accountDialogId !== 0) {
      return;
    }
    this.accountDialogOpening = true;
    const seq: number = ++this.accountDialogSeq;
    this.getUIContext().getPromptAction().openCustomDialog(
      accountSwitcherDialogOptions(
        (): void => { this.AccountSwitcherDialog(); },
        windowBreakpoint.widthVp,
        (): boolean => this.switchingAccountUid === 0 && !authSession.switchingAccount,
        (): void => {
          if (this.accountDialogSeq === seq) {
            this.accountDialogId = 0;
            this.accountDialogOpening = false;
          }
        }
      )
    ).then((id: number): void => {
      if (this.accountDialogSeq !== seq) {
        try { this.getUIContext().getPromptAction().closeCustomDialog(id); } catch (_) {}
        return;
      }
      this.accountDialogId = id;
      this.accountDialogOpening = false;
    }).catch((): void => {
      if (this.accountDialogSeq === seq) {
        this.accountDialogId = 0;
        this.accountDialogOpening = false;
      }
    });
  }

  private closeAccountSwitcher(): void {
    this.accountDialogSeq++;
    this.accountDialogOpening = false;
    const id: number = this.accountDialogId;
    this.accountDialogId = 0;
    if (id !== 0) {
      try {
        this.getUIContext().getPromptAction().closeCustomDialog(id);
      } catch (_) {}
    }
  }

  private async handleSwitchAccount(entry: AccountSwitcherEntry): Promise<void> {
    if (this.switchingAccountUid > 0 || authSession.switchingAccount || entry.isCurrent || entry.uid <= 0) {
      return;
    }
    this.switchingAccountUid = entry.uid;
    try {
      const result: LoginResult = await authSession.switchAccount(this.hostContext(), entry.uid);
      if (!result.ok) {
        this.showToast(result.message);
        return;
      }
      this.closeAccountSwitcher();
      this.showToast(`已切换到 ${entry.displayName}`);
    } finally {
      this.switchingAccountUid = 0;
    }
  }

  private handleAddAccount(): void {
    this.closeAccountSwitcher();
    try {
      void this.getUIContext().getRouter().pushUrl({ url: 'pages/Login' });
    } catch (_) {}
  }

  @Builder
  AccountSwitcherDialog() {
    AccountSwitcherDialogContent({
      maxListHeight: accountSwitcherListMaxHeight(windowBreakpoint.heightVp),
      switchingUid: this.switchingAccountUid,
      onSelectAccount: (entry: AccountSwitcherEntry): void => { void this.handleSwitchAccount(entry); },
      onAddAccount: (): void => { this.handleAddAccount(); }
    })
  }

  @Builder
  HeaderActions() {
    Row({ space: 8 }) {
      GlassCircleButton({
        diameter: HEADER_BUTTON,
        iconSize: HEADER_ICON,
        useCustomIcon: true,
        customIcon: (): void => { this.appearanceIcon() },
        accessibilityLabel: '外观：' + themeModeLabel(themeModeStore.pref),
        onTap: (): void => { this.cycleThemeMode(); }
      })

      GlassCircleButton({
        symbol: $r('sys.symbol.gearshape'),
        diameter: HEADER_BUTTON,
        iconSize: HEADER_ICON,
        iconWeight: FontWeight.Regular,
        accessibilityLabel: '设置',
        onTap: (): void => { void this.getUIContext().getRouter().pushUrl({ url: 'pages/Settings' }); }
      })
    }
  }

  build() {
    Scroll() {
      Column() {
        RootPageHeader({ title: '我的', gutter: 0,
          actions: (): void => { this.HeaderActions(); } })

        Row({ space: 12 }) {
          Row({ space: 14 }) {
            AvatarComponent({
              url: this.avatarUrl(),
              avatarSize: 64,
              fallbackName: this.accountTitle(authSession.snapshot),
              traceTag: 'self'
            })
            Column({ space: 5 }) {
              Text(this.accountTitle(authSession.snapshot))
                .fontSize(21)
                .fontWeight(FontWeight.Bold)
                .fontColor(AppTheme.TEXT_MAIN)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
              if (authSession.snapshot.isLoggedIn()) {
                this.ProfileExperienceBar()
              } else if (this.noteLine(authSession.snapshot).length > 0) {
                Text(this.noteLine(authSession.snapshot))
                  .fontSize(12.5)
                  .fontColor(AppTheme.TEXT_MUTED)
                  .maxLines(2)
              }
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
          }
          .layoutWeight(1)
          .alignItems(VerticalAlign.Center)
          .onClick((): void => {
            if (authSession.snapshot.isLoggedIn()) {
              NavigationService.openUser({ uid: authSession.snapshot.uid,
                portrait: authSession.snapshot.portrait, name: this.accountTitle(authSession.snapshot) });
            }
          })

          if (!authSession.snapshot.isLoggedIn()) {
            Button('登录')
              .fontSize(SettingsLayout.VALUE_SIZE)
              .constraintSize({ minWidth: 64, minHeight: 40 })
              .borderRadius(AppTheme.PILL_RADIUS)
              .backgroundColor(AppTheme.ACCENT)
              .fontColor(AppTheme.ON_ACCENT)
              .onClick((): void => { void this.getUIContext().getRouter().pushUrl({ url: 'pages/Login' }); })
          } else {
            ForumActionButton({
              label: '切换账号',
              actionSymbol: $r('sys.symbol.chevron_down'),
              trailingSymbol: true,
              pillWidth: 88,
              minTouchHeight: 32,
              useMaterial: true,
              accessibilityLabel: '切换账号',
              onTap: (): void => { this.openAccountSwitcher(); }
            })
          }
        }
        .width('100%')
        .constraintSize({ minHeight: 76 })
        .padding({ top: 6, bottom: 6 })
        .margin({ top: 12 })
        .alignItems(VerticalAlign.Center)

        if (authSession.snapshot.isLoggedIn()) {
          Row() {
            this.StatCell('发帖')
            this.StatCell('回帖')
            this.StatCell('关注')
            this.StatCell('粉丝')
          }
          .width('100%')
          .constraintSize({ minHeight: SettingsLayout.ROW_MIN_H })
          .padding({ left: 4, right: 4, top: 6, bottom: 6 })
          .margin({ top: 10 })
        }

        SettingsCard({
          marginTop: SettingsLayout.GROUP_GAP,
          content: (): void => {
            this.ContentGroupRows();
          }
        })

        Row().width('100%').height(AppTheme.BAR_TOTAL_H + 16)
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      // 当前 HdsNavigation 的 TabContent 从状态栏下沿起排；再加一次状态栏高度会留下双倍空白。
      // 左右边距用设置页的 PAGE_GUTTER（16vp）：两页卡片同宽。
      .padding({
        left: SettingsLayout.PAGE_GUTTER, right: SettingsLayout.PAGE_GUTTER,
        top: 0
      })
    }
    .scrollBar(BarState.Off).align(Alignment.Top)
    .width('100%')
    .height('100%')
    .backgroundColor(AppTheme.BG)
    // 只记"我的页真的出现在屏幕上"：页面隐藏期间的状态发布不算用户已看到。
    .onVisibleAreaChange([0.0, 1.0], (isVisible: boolean, ratio: number): void => {
      if (isVisible && ratio > 0) { avatarTrace('page-visible', 0, 'page=mine'); }
    })
  }

  /** 四格数据中的缺失值仍用 `—`，避免把取数失败误报为零。 */
  @Builder
  StatCell(label: string) {
    Column({ space: 4 }) {
      Text(this.statValue(label))
        .fontSize(19)
        .fontWeight(FontWeight.Bold)
        .fontColor(visualThemeStore.isPaper ? AppTheme.GOLD : AppTheme.TEXT_MAIN)
        .fontFeature('"tnum" 1')
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      Text(label)
        .fontSize(SettingsLayout.SUB_SIZE)
        .fontColor(AppTheme.TEXT_MUTED)
    }
    .layoutWeight(1)
    .constraintSize({ minHeight: STAT_MIN_HEIGHT })
    .justifyContent(FlexAlign.Center)
    .borderRadius(12)
    .accessibilityGroup(true)
    .accessibilityText(label + '，' + this.statValue(label))
    .alignItems(HorizontalAlign.Center)
    .onClick(() => {
      const uid: number = authSession.snapshot.uid;
      if (label === '发帖') {
        NavigationService.openMyList({ kind: 'thread' });
      } else if (label === '回帖') {
        NavigationService.openMyList({ kind: 'reply' });
      } else if (label === '关注' || label === '粉丝') {
        if (uid <= 0) {
          this.getUIContext().getPromptAction().showToast({ message: '用户资料尚未加载，请稍后重试' });
          return;
        }
        NavigationService.openDirectory({ kind: label === '关注' ? 'following' : 'fans', id: uid });
      }
    })
  }

  @Builder
  ContentGroupRows() {
    SettingsEntryRow({
      label: '发帖',
      icon: $r('sys.symbol.doc_plaintext_and_pencil_fill'),
      iconColor: '#0A84FF',
      showDivider: true,
      onTap: (): void => { NavigationService.openCompose(); }
    })
    this.FeatureRow(this.rows[0])
    this.FeatureRow(this.rows[1])
    this.FeatureRow(this.rows[2])
  }

  @Builder
  FeatureRow(row: ProfileRow) {
    SettingsEntryRow({
      label: row.label,
      icon: row.symbol,
      iconColor: row.iconColor,
      imageIcon: row.icon,
      showDivider: row.showDivider,
      onTap: (): void => {
        if (row.kind === 'like') {
          NavigationService.openMyLiked();
        } else {
          NavigationService.openMyList({ kind: row.kind });
        }
      }
    })
  }
}
