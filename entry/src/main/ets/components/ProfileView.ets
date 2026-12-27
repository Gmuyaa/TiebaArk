/** 个人中心：账号资料、内容入口与设置入口。 */

import { RootPageHeader } from './PageHeader';
import { SettingsCard, SettingsEntryRow } from './SettingsComponents';
import { common } from '@kit.AbilityKit';
import { authSession } from '../auth/AuthSession';
import { AuthSnapshot } from '../auth/AuthModel';
import { AppTheme } from '../theme/Theme';
import { visualThemeStore } from '../common/appearance/VisualThemeStore';
import { AvatarComponent } from './AvatarComponent';
import { GlassCircleButton } from './GlassCircleButton';
import { ThemeModeIcon } from './ThemeModeIcon';
import { UserGrowthBadge } from './UserGrowthBadge';
import { portraitUrl } from '../model/ThreadDetail';
import { formatCount } from '../model/UserProfile';
import { NavigationService } from '../navigation/AppNavigation';
import { avatarTrace } from '../utils/AvatarTrace';
import { themeModeStore } from '../common/appearance/ThemeModeStore';
import { nextThemeModePref, themeModeLabel } from '../common/appearance/ThemeMode';
// 页面边距 / 卡片圆角 / 行内距统一读设置页的同一份真值源，两页同宽同规格
import { SettingsLayout } from '../common/appearance/SettingsLayout';
import { readStatusBarVp, STATUS_BAR_FALLBACK_VP } from '../utils/SafeArea';
import {
  STATUS_BAR_FOG_FEATHER_VP,
  TopBarFogScrim,
  isTopFogTriggered
} from './TopBarBlurScrim';

const HEADER_BUTTON: number = 38;
const HEADER_ICON: number = 20;
/** 统计单元格最小高度 */
const STAT_MIN_HEIGHT: number = 52;

interface ProfileRow {
  symbol: Resource;
  icon?: Resource;
  label: string;
  kind: string;
  showDivider: boolean;
}

@ComponentV2
export struct ProfileView {
  @Local private statusBarH: number = STATUS_BAR_FALLBACK_VP;
  @Local private topFogVisible: boolean = false;
  private scroller: Scroller = new Scroller();

  aboutToAppear(): void {
    readStatusBarVp(this.hostContext())
      .then((height: number): void => { this.statusBarH = height; })
      .catch(() => {});
  }

  private syncTopFog(): void {
    const next: boolean = isTopFogTriggered(this.scroller);
    if (next !== this.topFogVisible) {
      this.topFogVisible = next;
    }
  }

  @Param rows: ProfileRow[] = [
    {
      symbol: $r('sys.symbol.star_fill'), label: '我的收藏',
      kind: 'fav', showDivider: true
    },
    {
      symbol: $r('sys.symbol.hand_thumbsup_fill'), label: '我的点赞',
      kind: 'like', showDivider: true
    },
    {
      symbol: $r('sys.symbol.clock_fill'), label: '浏览记录',
      kind: 'history', showDivider: false
    }
  ];

  private entryIconColor(kind: string): ResourceColor {
    const dark: boolean = themeModeStore.isDark;
    if (visualThemeStore.isPaper) {
      switch (kind) {
        case 'compose': return dark ? '#69A9A3' : '#356E6D';
        case 'fav': return dark ? '#D6A358' : '#B88435';
        case 'like': return dark ? '#DF7C68' : '#B8503A';
        case 'history': return dark ? '#988EC2' : '#6E6396';
        default: return AppTheme.ICON;
      }
    }
    switch (kind) {
      case 'compose': return dark ? '#409CFF' : '#0A84FF';
      case 'fav': return dark ? '#FBBF24' : '#F59E0B';
      case 'like': return dark ? '#FB4D6F' : '#E11D48';
      case 'history': return dark ? '#A78BFA' : '#8B5CF6';
      default: return AppTheme.ICON;
    }
  }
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

  private accountSubtitle(snapshot: AuthSnapshot): string {
    if (snapshot.tiebaUid.length > 0) {
      return `贴吧 ID ${snapshot.tiebaUid}`;
    }
    return '查看个人主页';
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

  /**
   * 外观切换按钮的图标：当前档位对应的原生图标（太阳 / 月亮 / 左右半实心圆）。直接读 `themeModeStore.pref`
   * 与 `isDark`（`@Trace`），档位或系统深浅一变就重跑 Builder，图标自动换到新档位那一态。
   */
  @Builder
  appearanceIcon() {
    ThemeModeIcon({ mode: themeModeStore.pref, isDark: themeModeStore.isDark, iconSize: HEADER_ICON })
  }

  private hostContext(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  private cycleThemeMode(): void {
    themeModeStore.setMode(nextThemeModePref(themeModeStore.pref), this.hostContext());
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
    Stack({ alignContent: Alignment.Top }) {
    Scroll(this.scroller) {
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
              Row({ space: 6 }) {
                Text(this.accountTitle(authSession.snapshot))
                  .fontSize(21)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(AppTheme.TEXT_MAIN)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .flexShrink(1)
                if (authSession.snapshot.isLoggedIn() && authSession.snapshot.socialLoaded &&
                  authSession.snapshot.levelId >= 0) {
                  UserGrowthBadge({ level: authSession.snapshot.levelId, regular: true })
                }
              }
              .width('100%')
              .alignItems(VerticalAlign.Center)
              if (authSession.snapshot.isLoggedIn()) {
                Text(this.accountSubtitle(authSession.snapshot))
                  .fontSize(13)
                  .fontColor(AppTheme.TEXT_MUTED)
                  .fontFeature('"tnum" 1')
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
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

          if (!authSession.snapshot.isLoggedIn()) {
            Button('登录')
              .fontSize(SettingsLayout.VALUE_SIZE)
              .constraintSize({ minWidth: 64, minHeight: 40 })
              .borderRadius(AppTheme.PILL_RADIUS)
              .backgroundColor(AppTheme.ACCENT)
              .fontColor(AppTheme.ON_ACCENT)
              .onClick((): void => { void this.getUIContext().getRouter().pushUrl({ url: 'pages/Login' }); })
          }
        }
        .width('100%')
        .constraintSize({ minHeight: 76 })
        .padding({ top: 6, bottom: 6 })
        .margin({ top: 12 })
        .alignItems(VerticalAlign.Center)
        .onClick((): void => {
          if (authSession.snapshot.isLoggedIn()) {
            NavigationService.openUser({ uid: authSession.snapshot.uid,
              portrait: authSession.snapshot.portrait, name: this.accountTitle(authSession.snapshot) });
          }
        })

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
    .onDidScroll((): void => { this.syncTopFog(); })
    .onReachStart((): void => { if (this.topFogVisible) { this.topFogVisible = false; } })
    // 只记"我的页真的出现在屏幕上"：页面隐藏期间的状态发布不算用户已看到。
    .onVisibleAreaChange([0.0, 1.0], (isVisible: boolean, ratio: number): void => {
      if (isVisible && ratio > 0) { avatarTrace('page-visible', 0, 'page=mine'); }
    })

    TopBarFogScrim({
      visible: this.topFogVisible,
      coreHeight: this.statusBarH,
      featherHeight: STATUS_BAR_FOG_FEATHER_VP,
      hdsPaired: false
    })
    }
    .width('100%')
    .height('100%')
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
      iconColor: this.entryIconColor('compose'),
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
      iconColor: this.entryIconColor(row.kind),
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
