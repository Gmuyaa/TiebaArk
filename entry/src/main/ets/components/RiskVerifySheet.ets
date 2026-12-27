/**
 * 嵌入式 ArkWeb 风控验证容器。
 *
 * 流程：
 * 1. 清理无痕态并预灌当前账号的 .baidu.com (BDUSS) 与 tieba.baidu.com (STOKEN) Cookie；
 * 2. 加载百度官方安全验证页（tuxing*.html / authwidget / passport）；
 * 3. 监听脱离 wappass/passport 域回跳至 tieba.baidu.com（兼容二次验证，不提前关闭）；
 * 4. 回读无痕 CookieStore 中的最新凭证，校验 sessionRevision 代际未变化后回写 AuthSession 并刷新 tbs；
 * 5. 通知上层执行冻结评论草稿的有界自动重发。
 */

import { common } from '@kit.AbilityKit';
import { webview } from '@kit.ArkWeb';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { authSession } from '../auth/AuthSession';
import { extractBdussFromCookie, extractStokenFromCookie } from '../auth/AuthModel';
import { TiebaSession } from '../net/TiebaParams';
import { getClientProfile } from '../net/ClientProfile';
import { DEFAULT_WAPPASS_VERIFY_URL, isWappassChallengeUrl } from '../model/RiskControl';
import { AppTheme } from '../theme/Theme';

const TAG: string = 'RiskVerifySheet';
function riskVerifyWebUa(): string {
  return getClientProfile().mobileWebUserAgent();
}

@ComponentV2
export struct RiskVerifySheet {
  @Param challengeUrl: string = DEFAULT_WAPPASS_VERIFY_URL;
  @Param titleText: string = '百度安全验证';
  @Param reasonText: string = '请完成安全验证，完成后将自动重发评论';
  @Param onVerified: () => void = () => {};
  @Param onDismiss: () => void = () => {};

  private controller: webview.WebviewController = new webview.WebviewController();
  private expectedSessionKey: string = '';
  private finishing: boolean = false;
  private disposed: boolean = false;

  @Local webReady: boolean = false;
  @Local pageLoading: boolean = true;
  @Local statusText: string = '正在加载官方安全验证页…';
  @Local syncError: string = '';

  aboutToAppear(): void {
    this.disposed = false;
    this.finishing = false;
    this.expectedSessionKey = authSession.sessionKey();
    this.prepareIncognitoCookies();
  }

  aboutToDisappear(): void {
    this.disposed = true;
    this.clearIncognitoWebState();
  }

  private clearIncognitoWebState(): void {
    try { webview.WebCookieManager.clearAllCookiesSync(true); } catch (_) {}
    try { webview.WebStorage.deleteAllData(true); } catch (_) {}
  }

  /** 启动前清理无痕态并预灌当前账号双域凭证，避免用户被迫重新输账号密码。 */
  private prepareIncognitoCookies(): void {
    this.clearIncognitoWebState();
    const session: TiebaSession = authSession.session();
    try {
      if (session.bduss.length > 0) {
        webview.WebCookieManager.configCookieSync(
          'https://www.baidu.com/',
          `BDUSS=${session.bduss}; Domain=.baidu.com; Path=/; Secure`,
          true
        );
        webview.WebCookieManager.configCookieSync(
          'https://wappass.baidu.com/',
          `BDUSS=${session.bduss}; Domain=.baidu.com; Path=/; Secure`,
          true
        );
        webview.WebCookieManager.configCookieSync(
          'https://tieba.baidu.com/',
          `BDUSS=${session.bduss}; Domain=.baidu.com; Path=/; Secure`,
          true
        );
      }
      if (session.stoken.length > 0) {
        webview.WebCookieManager.configCookieSync(
          'https://tieba.baidu.com/',
          `STOKEN=${session.stoken}; Domain=tieba.baidu.com; Path=/; Secure`,
          true
        );
      }
    } catch (err) {
      const e: Error = err as Error;
      hilog.warn(0x0000, TAG, 'pre-seed cookie failed: %{public}s', e.message);
    }
    this.webReady = true;
  }

  private isTiebaReturnUrl(rawUrl: string): boolean {
    if (rawUrl.length === 0 || isWappassChallengeUrl(rawUrl)) {
      return false;
    }
    const lower: string = rawUrl.toLowerCase();
    if (lower.includes('wappass.baidu.com') || lower.includes('passport.baidu.com')) {
      return false;
    }
    return lower.startsWith('https://tieba.baidu.com/') || lower.startsWith('http://tieba.baidu.com/');
  }

  private async completeVerification(): Promise<void> {
    if (this.finishing || this.disposed) {
      return;
    }
    this.finishing = true;
    this.syncError = '';
    this.statusText = '正在同步最新会话凭证并刷新令牌…';

    // 吸收 WebView 异步落盘延迟
    await new Promise<void>((resolve: () => void) => {
      setTimeout(() => resolve(), 100);
    });
    if (this.disposed) {
      return;
    }
    if (authSession.sessionKey() !== this.expectedSessionKey) {
      this.finishing = false;
      this.syncError = '当前账号已切换，已取消凭证回写';
      return;
    }

    try {
      const tiebaCookie: string = await webview.WebCookieManager.fetchCookie('https://tieba.baidu.com/', true);
      const baiduCookie: string = await webview.WebCookieManager.fetchCookie('https://www.baidu.com/', true);
      if (this.disposed) {
        return;
      }
      const merged: string = `${tiebaCookie}; ${baiduCookie}`;
      const newBduss: string = extractBdussFromCookie(merged);
      const newStoken: string = extractStokenFromCookie(merged);
      const current: TiebaSession = authSession.session();

      const bdussChanged: boolean = newBduss.length > 0 && newBduss !== current.bduss;
      const stokenChanged: boolean = newStoken.length > 0 && newStoken !== current.stoken;

      if (bdussChanged || stokenChanged) {
        const finalBduss: string = newBduss.length > 0 ? newBduss : current.bduss;
        const finalStoken: string = newStoken.length > 0 ? newStoken : current.stoken;
        const loginRes = await authSession.loginFromWebCookies(
          finalBduss,
          finalStoken,
          (): boolean => !this.disposed && authSession.sessionKey() === this.expectedSessionKey
        );
        if (!loginRes.ok) {
          this.finishing = false;
          this.syncError = loginRes.message.length > 0 ? loginRes.message : '凭证同步失败，请重试';
          return;
        }
      } else {
        const context: common.UIAbilityContext =
          this.getUIContext().getHostContext() as common.UIAbilityContext;
        const tbsRes = await authSession.refreshTbs(context);
        if (!tbsRes.ok) {
          this.finishing = false;
          this.syncError = tbsRes.message.length > 0 ? tbsRes.message : '刷新会话令牌失败，请重试';
          return;
        }
      }

      if (this.disposed) {
        return;
      }
      this.clearIncognitoWebState();
      hilog.info(0x0000, TAG, 'risk verification synced ok');
      this.onVerified();
    } catch (err) {
      const e: Error = err as Error;
      this.finishing = false;
      this.syncError = `凭证同步异常：${e.message}`;
      hilog.warn(0x0000, TAG, 'verify sync failed: %{public}s', e.message);
    }
  }

  build() {
    Column() {
      // 顶栏
      Row({ space: 8 }) {
        Button('取消')
          .type(ButtonType.Normal)
          .backgroundColor(Color.Transparent)
          .fontColor(AppTheme.TEXT_SUB)
          .fontSize(14)
          .onClick(() => this.onDismiss())

        Column({ space: 2 }) {
          Text(this.titleText)
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor(AppTheme.TEXT_MAIN)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(this.syncError.length > 0 ? this.syncError : (this.reasonText.length > 0 ? this.reasonText : this.statusText))
            .fontSize(11)
            .fontColor(this.syncError.length > 0 ? '#D93025' : AppTheme.TEXT_SUB)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Center)

        Button('已完成')
          .type(ButtonType.Normal)
          .backgroundColor(Color.Transparent)
          .fontColor(AppTheme.ACCENT)
          .fontSize(14)
          .enabled(!this.finishing)
          .onClick(() => {
            void this.completeVerification();
          })
      }
      .width('100%')
      .padding({ left: 12, right: 12, top: 10, bottom: 10 })
      .backgroundColor(AppTheme.CARD)

      if (this.pageLoading) {
        Progress({ value: 30, total: 100, type: ProgressType.Linear })
          .width('100%')
          .height(2)
          .color(AppTheme.ACCENT)
      }

      if (this.webReady) {
        Web({
          src: this.challengeUrl.length > 0 ? this.challengeUrl : DEFAULT_WAPPASS_VERIFY_URL,
          controller: this.controller,
          incognitoMode: true
        })
          .domStorageAccess(true)
          .javaScriptAccess(true)
          .onlineImageAccess(true)
          .mixedMode(MixedMode.Compatible)
          .userAgent(riskVerifyWebUa())
          .onPageBegin((event) => {
            this.pageLoading = true;
            const url: string = event?.url ?? '';
            if (this.isTiebaReturnUrl(url)) {
              void this.completeVerification();
            }
          })
          .onPageEnd((event) => {
            this.pageLoading = false;
            const url: string = event?.url ?? '';
            this.statusText = '请在页面中完成安全验证';
            if (this.isTiebaReturnUrl(url)) {
              void this.completeVerification();
            }
          })
          .layoutWeight(1)
          .width('100%')
      } else {
        Column() {
          LoadingProgress().width(32).height(32).color(AppTheme.ACCENT)
          Text(this.statusText)
            .fontSize(13)
            .fontColor(AppTheme.TEXT_SUB)
            .margin({ top: 10 })
        }
        .layoutWeight(1)
        .width('100%')
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(AppTheme.BG)
  }
}
