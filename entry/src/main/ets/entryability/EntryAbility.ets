/**
 * 应用入口：创建时装载外观/材质/字号等设置、初始化吧头像索引、注入屏蔽名单的账号作用域，
 * 并异步恢复登录态（不 await，避免启动被存储 IO 拖住）；窗口与前后台生命周期在下方转发。
 */
import { visualThemeStore } from '../common/appearance/VisualThemeStore';
import { applyNativeTheme } from '../theme/NativeTheme';
import { forumLevelStore } from '../common/appearance/ForumLevelStore';
import { threadBadgeStore } from '../common/appearance/ThreadBadgeStore';
import { followLayoutStore } from '../common/appearance/FollowLayoutStore';
import { signStrategyStore } from '../common/appearance/SignStrategyStore';
import { AbilityConstant, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { ColorMetrics, window } from '@kit.ArkUI';
import { materialAdapter } from '../common/material/MaterialAdapter';
import { materialManager } from '../common/material/MaterialManager';
import { topBarBlurStore } from '../common/appearance/TopBarBlurStore';
import { threadActionBarStore } from '../common/appearance/ThreadActionBarStore';
import { feedCardStyleStore } from '../common/appearance/FeedCardStyleStore';
import { smWideColumnsStore } from '../common/appearance/SmWideColumnsStore';
import { threadDetailStyleStore } from '../common/appearance/ThreadDetailStyleStore';
import { homeTopNavStore } from '../common/appearance/HomeTopNavStore';
import { homeFollowTabStore } from '../common/appearance/HomeFollowTabStore';
import { splashAnimationStore } from '../common/appearance/SplashAnimationStore';
import { homeNavigationHideStore } from '../common/appearance/HomeNavigationHideStore';
import { themeModeStore } from '../common/appearance/ThemeModeStore';
import { fontScaleStore } from '../common/appearance/FontSizeScaleStore';
import { appIconStore } from '../common/appearance/AppIconStore';
import { imageLoadStore } from '../common/appearance/ImageLoadStore';
import { voicePlayerStyleStore } from '../common/appearance/VoicePlayerStyleStore';
import { forumDefaultTabStore } from '../common/appearance/ForumDefaultTabStore';
import { superResolutionStore } from '../common/appearance/SuperResolutionStore';
import { longImageMinimapStore } from '../common/appearance/LongImageMinimapStore';
import { smartReachStore } from '../common/appearance/SmartReachStore';
import { motionStore } from '../common/appearance/MotionStore';
import { windowBreakpoint } from '../common/appearance/WindowBreakpointStore';
import { videoPlayback } from '../viewmodel/VideoPlaybackVM';
import { voicePlayback } from '../viewmodel/VoicePlaybackVM';
import { threadBlockScope } from '../viewmodel/SessionOwner';
import { setThreadBlockScopeProvider } from '../utils/ThreadBlockStore';
import { foregroundRefresh } from '../viewmodel/ForegroundRefresh';
import app from '@system.app';
import { IMAGE_DISK_CACHE_BYTES } from '../model/CachePolicy';
import { trimExportCache } from '../utils/ExportCachePolicy';
import { flushForumAvatarCache } from '../utils/ForumAvatarPrefs';
import { flushBrowseHistoryProgress } from '../utils/BrowseHistory';
import { launchDisclaimerStore } from '../utils/LaunchDisclaimerStore';
import { commentRiskWarningStore } from '../utils/CommentRiskWarningStore';
import { closeSharedHttpSession } from '../net/HttpClient';
import { imSocket } from '../net/ImSocket';
import { startPostConsentServices, stopPostConsentServices } from '../viewmodel/AppStartup';
import { externalLinkRouter } from '../navigation/ExternalLinkRouter';

const DOMAIN = 0x0000;

export default class EntryAbility extends UIAbility {
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    launchDisclaimerStore.load(this.context);
    app.setImageFileCacheSize(IMAGE_DISK_CACHE_BYTES);
    // 导出缓存清理延后到首帧之后执行，避免冷启动 onCreate 主线程同步扫盘。
    setTimeout((): void => {
      try { trimExportCache(this.context); }
      catch (_) { hilog.warn(DOMAIN, 'CachePolicy', 'export cache maintenance failed'); }
    }, 0);
    hilog.info(DOMAIN, 'TiebaArk', '%{public}s', 'Ability onCreate');

    // 屏蔽名单按账号分键，但落盘层（utils/ThreadBlockStore）不该 import 认证层：
    // 账号作用域在这里注入一次，口径在 viewmodel/SessionOwner；惰性求值，只需早于第一个读取它的页面。
    setThreadBlockScopeProvider(threadBlockScope);

    visualThemeStore.load(this.context);
    themeModeStore.load(this.context);
    smartReachStore.load(this.context);
    motionStore.load(this.context);
    motionStore.startSystemTracking();

    fontScaleStore.load(this.context);
    appIconStore.refresh().catch(() => {});

    imageLoadStore.load(this.context).catch(() => {});
    voicePlayerStyleStore.load(this.context).catch(() => {});
    forumDefaultTabStore.load(this.context).catch(() => {});

    superResolutionStore.load(this.context).catch(() => {});
    longImageMinimapStore.load(this.context).catch(() => {});
    commentRiskWarningStore.load(this.context).catch(() => {});

    if (launchDisclaimerStore.accepted) {
      startPostConsentServices(this.context);
    }
    /*
     * 沉浸光感偏好：异步、不 await——`MaterialManager.load` 内部已吞异常并回落 `SYSTEM`。
     * 必须在首帧前发起：`mode` 是 `@Trace` 的，读到偏好后会自己刷新一次。
     */
    materialManager.load(this.context).catch(() => {});
    topBarBlurStore.load(this.context).catch(() => {});

    threadActionBarStore.load(this.context).catch(() => {});
    feedCardStyleStore.load(this.context).catch(() => {});
    smWideColumnsStore.load(this.context).catch(() => {});
    threadDetailStyleStore.load(this.context).catch(() => {});

    // 首页顶部频道页签样式偏好：同上（异步、不 await、异常已吞）；`style` 是 `@Trace` 的。
    forumLevelStore.load(this.context).catch(() => {});
    threadBadgeStore.load(this.context).catch(() => {});
    followLayoutStore.load(this.context).catch(() => {});
    signStrategyStore.load(this.context).catch(() => {});
    homeTopNavStore.load(this.context).catch(() => {});
    homeFollowTabStore.load(this.context).catch(() => {});
    splashAnimationStore.load(this.context);
    homeNavigationHideStore.load(this.context).catch(() => {});

    materialAdapter.probeSystemMaterialTypes();
    externalLinkRouter.handleWant(want, launchDisclaimerStore.accepted);
  }

  onNewWant(want: Want, _launchParam: AbilityConstant.LaunchParam): void {
    hilog.info(DOMAIN, 'TiebaArk', '%{public}s', 'Ability onNewWant');
    externalLinkRouter.handleWant(want, launchDisclaimerStore.accepted);
  }

  onDestroy(): void {
    motionStore.stopSystemTracking();
    stopPostConsentServices();
    void imSocket.close();
    closeSharedHttpSession();
    hilog.info(DOMAIN, 'TiebaArk', '%{public}s', 'Ability onDestroy');
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    hilog.info(DOMAIN, 'TiebaArk', '%{public}s', 'Ability onWindowStageCreate');

    windowStage.loadContent('pages/Index', (err) => {
      if (err.code) {
        hilog.error(DOMAIN, 'TiebaArk', 'Failed to load the content. Cause: %{public}s',
          JSON.stringify(err));
        return;
      }
      hilog.info(DOMAIN, 'TiebaArk', '%{public}s', 'Succeeded in loading the content.');
      const refreshThemeAndStartWindow = (): void => {
        applyNativeTheme();
        this.syncStartWindowBackground();
      };
      visualThemeStore.setThemeRefresher(refreshThemeAndStartWindow);
      themeModeStore.setPaletteRefresher(refreshThemeAndStartWindow);
      refreshThemeAndStartWindow();
    });

    windowStage.getMainWindow().then((win: window.Window) => {
      windowBreakpoint.attachWindow(win);

      win.setWindowLayoutFullScreen(true).catch((e: Error) => {
        hilog.warn(DOMAIN, 'TiebaArk', 'setWindowLayoutFullScreen failed: %{public}s', e.message);
      });
      this.applySystemBarContentColor(win);
      // 深色模式档位变化（设置页选档 / 跟随系统时系统切深浅色）后重设系统栏内容色
      themeModeStore.setSystemBarRefresher(() => {
        this.applySystemBarContentColor(win);
      });
    }).catch((e: Error) => {
      hilog.warn(DOMAIN, 'TiebaArk', 'getMainWindow failed: %{public}s', e.message);
    });
  }

  onWindowStageDestroy(): void {
    windowBreakpoint.detachWindow();
    visualThemeStore.setThemeRefresher(undefined);
    themeModeStore.setPaletteRefresher(undefined);
    // 系统栏回调持有 mainWindow：窗口销毁后必须撤销，否则主题变化会对着已销毁的 Window 调用
    themeModeStore.setSystemBarRefresher(undefined);
    hilog.info(DOMAIN, 'TiebaArk', '%{public}s', 'Ability onWindowStageDestroy');
  }

  private syncStartWindowBackground(): void {
    if (!canIUse('SystemCapability.Window.SessionManager')) {
      return;
    }
    const argb: number = visualThemeStore.isPaper
      ? (themeModeStore.isDark ? 0xFF202522 : 0xFFF3EEE4)
      : (themeModeStore.isDark ? 0xFF000000 : 0xFFF4F4F6);
    try {
      window.setStartWindowBackgroundColor('entry', 'EntryAbility', ColorMetrics.numeric(argb))
        .catch((e: Error) => {
          hilog.warn(DOMAIN, 'TiebaArk', 'setStartWindowBackgroundColor failed: %{public}s', e.message);
        });
    } catch (e) {
      hilog.warn(DOMAIN, 'TiebaArk', 'setStartWindowBackgroundColor threw: %{public}s', String(e));
    }
  }

  private applySystemBarContentColor(win: window.Window): void {
    let contentColor: string;
    try {
      const color: number = this.context.resourceManager
        .getColorSync($r('app.color.app_status_bar_content').id);
      // getColorSync 返回 0xAARRGGBB；系统栏 API 吃 '#RRGGBB' —— 剥掉 alpha（内容色恒不透明）
      contentColor = `#${(color & 0xFFFFFF).toString(16).padStart(6, '0').toUpperCase()}`;
    } catch (e) {
      contentColor = themeModeStore.isDark ? '#F2F3F4' : '#1B1B1B';
    }
    win.setWindowSystemBarProperties({
      statusBarColor: '#00000000',
      statusBarContentColor: contentColor,
      navigationBarColor: '#00000000',
      navigationBarContentColor: contentColor
    }).catch((e: Error) => {
      hilog.warn(DOMAIN, 'TiebaArk', 'setWindowSystemBarProperties failed: %{public}s',
        e.message);
    });
  }

  onForeground(): void {
    motionStore.startSystemTracking();
    smartReachStore.foreground = true;
    this.syncStartWindowBackground();
    if (launchDisclaimerStore.accepted) {
      foregroundRefresh.onForeground();
    }
    hilog.info(DOMAIN, 'TiebaArk', '%{public}s', 'Ability onForeground');
  }

  onBackground(): void {
    smartReachStore.foreground = false;
    foregroundRefresh.onBackground();
    void videoPlayback.stop();
    void voicePlayback.stop();
    void imSocket.close();
    // 切后台是落盘点：吧头像索引与长帖阅读进度都在这里主动写盘。
    void flushForumAvatarCache();
    void flushBrowseHistoryProgress();
    hilog.info(DOMAIN, 'TiebaArk', '%{public}s', 'Ability onBackground');
  }
}
