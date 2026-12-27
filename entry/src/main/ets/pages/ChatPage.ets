/**
 * 私信会话页：历史消息 + 悬浮多行输入栏 + 原生材质表情面板。
 *
 * 页面结构沿用帖子正文页：列表铺满整页、`ignoreLayoutSafeArea` 到屏底、头尾走内容占位，
 * 以便标题栏滚动模糊、输入栏与表情面板的官方材质都能对背后消息实时取样。
 */

import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AnimatorResult, KeyboardAvoidMode as PageKeyboardAvoidMode, LengthMetrics, display, window } from '@kit.ArkUI';
import { HdsNavDestination } from '@kit.UIDesignKit';
import { topBarBlurStore } from '../common/appearance/TopBarBlurStore';
import { buildHdsTitleBarBlurStyle } from '../common/appearance/TopBarBlurStyleBuilder';
import { TopBarFogScrim, isTopFogTriggered } from '../components/TopBarBlurScrim';
import { ChatBubble } from '../components/ChatBubble';
import { ForumTitlePill } from '../components/ForumTitlePill';
import { emojiPanelDialogOptions, emojiPanelGridHeight, emojiPanelHeight } from '../components/EmojiPanelDialog';
import { GlassBackButton } from '../components/GlassBackButton';
import { GlassMoreButton } from '../components/GlassMoreButton';
import { ImageTransitionGallery, closeImageTransition, imageLayerRetentionTransition } from '../components/ImageTransition';
import { ImageViewer } from '../components/ImageViewer';
import { MaterialTabs } from '../components/MaterialTabs';
import { PageState } from '../components/PageState';
import { authSession } from '../auth/AuthSession';
import { motionConfig } from '../common/appearance/MotionPolicy';
import { ThemeModeStore, themeModeStore } from '../common/appearance/ThemeModeStore';
import { VisualThemeStore, visualThemeStore } from '../common/appearance/VisualThemeStore';
import { windowBreakpoint } from '../common/appearance/WindowBreakpointStore';
import { emojiSrc } from '../common/emoji/EmojiSrc';
import { MaterialSlot } from '../common/material/MaterialConfig';
import { materialManager } from '../common/material/MaterialManager';
import { ChatImageContent, ChatMessage, MSG_TYPE_IMAGE, MSG_TYPE_READED } from '../model/Chat';
import { ViewerImage } from '../model/ImageLoadPolicy';
import { ListDataSource } from '../model/ListDataSource';
import { UploadedPostImage } from '../model/ImageUpload';
import { REPLY_EMOTICON_CODES, emojiImageUrl, emojiTokenFromUrl, portraitUrl } from '../model/ThreadDetail';
import { ChatPageParams, NavigationService } from '../navigation/AppNavigation';
import { AppTheme, DetailTheme } from '../theme/Theme';
import { readEmojiEditor, updateEmojiEditorTextColor } from '../utils/EmojiEditor';
import { STATUS_BAR_FALLBACK_VP, readBottomInsetVp, readStatusBarVp } from '../utils/SafeArea';
import { ChatVM } from '../viewmodel/ChatVM';
import { ImageUploadVM } from '../viewmodel/ImageUploadVM';

const TIME_GAP_MS: number = 5 * 60 * 1000;
const COMPOSER_MIN_HEIGHT: number = 48;
const COMPOSER_MAX_HEIGHT: number = 116;
const COMPOSER_RADIUS: number = 24;
const COMPOSER_GAP: number = 10;
const BAR_SIDE_MARGIN: number = 16;
const ACTION_BUTTON_SIZE: number = 36;
const NAV_BAR_HEIGHT: number = 52;
const EMOJI_COLUMNS: string = '1fr 1fr 1fr 1fr 1fr 1fr 1fr';
const EMOJI_ICON: number = 30;
const EMOJI_VISIBLE_ROWS: number = 5;
const EMOJI_ROW_GAP: number = 14;
const EMOJI_TAB_SIZE: number = 36;
const EMOJI_TAB_BAR_H: number = 40;
const EMOJI_PANEL_TOP_PADDING: number = 8;
const EMOJI_PANEL_BOTTOM_PADDING: number = 12;
const LIST_DISMISS_DRAG_VP: number = 12;
/** 输入栏抬升补间时长（ms）：与系统软键盘升起动画同量级。 */
const LIFT_ANIM_MS: number = 260;
const LIFT_ANIM_MIN_MS: number = 80;
/** 抬升补间按距离缩放的参考量（vp）：一次满高键盘约为该值。 */
const LIFT_ANIM_REFERENCE_VP: number = 260;

@ComponentV2
export struct ChatPage {
  @Param routeParams: ChatPageParams | undefined = undefined;
  @Local visualSettings: VisualThemeStore = visualThemeStore;
  @Local themeSettings: ThemeModeStore = themeModeStore;
  @Local vm: ChatVM = new ChatVM();
  @Local imageUpload: ImageUploadVM = new ImageUploadVM();
  @Local viewerOpen: boolean = false;
  @Local viewerUrls: string[] = [];
  @Local viewerItems: ViewerImage[] = [];
  @Local viewerIndex: number = 0;
  @Local msgSource: ListDataSource<ChatMessage> = new ListDataSource<ChatMessage>();
  @Local navPillSlotWidth: number = 0;
  private loadingOlder: boolean = false;
  private imageGallery: ImageTransitionGallery = new ImageTransitionGallery();
  private imageIndexByKey: Map<string, number> = new Map<string, number>();
  private readMessageKeys: Set<string> = new Set<string>();
  private visibleMessages: ChatMessage[] = [];

  private syncMessageSource(): void {
    this.imageIndexByKey.clear();
    this.readMessageKeys.clear();
    let lastReadedIndex: number = -1;
    for (let i: number = 0; i < this.vm.messages.length; i++) {
      if (this.vm.messages[i].msgType === MSG_TYPE_READED) {
        lastReadedIndex = i;
      }
    }
    const visible: ChatMessage[] = [];
    let imageIdx: number = 0;
    for (let i: number = 0; i < this.vm.messages.length; i++) {
      const m: ChatMessage = this.vm.messages[i];
      if (m.msgType === MSG_TYPE_READED) { continue; }
      if (m.fromSelf && i < lastReadedIndex) {
        this.readMessageKeys.add(m.key());
      }
      visible.push(m);
      if (m.msgType !== MSG_TYPE_IMAGE) { continue; }
      const img: ChatImageContent | undefined = m.imageContent();
      if (img === undefined) { continue; }
      const url: string = img.bigSrc.length > 0 ? img.bigSrc : img.src;
      if (url.length > 0) {
        this.imageIndexByKey.set(m.key(), imageIdx++);
      }
    }
    this.visibleMessages = visible;
    this.msgSource.sync(visible,
      (item: ChatMessage): string => `${item.key()}-${item.sendState}-${this.readMessageKeys.has(item.key()) ? 1 : 0}`,
      (item: ChatMessage): string => item.key());
  }

  private isMessageRead(message: ChatMessage): boolean {
    return this.readMessageKeys.has(message.key());
  }

  private navPillMaxWidth(): number {
    if (this.navPillSlotWidth > 0) { return Math.floor(this.navPillSlotWidth); }
    return this.screenW > 0 ? Math.max(120, Math.floor(this.screenW - 120)) : 220;
  }

  private peerAvatarUrl(): string {
    return this.vm.portrait.length > 0 ? portraitUrl(this.vm.portrait) : '';
  }

  private openPeerProfile(): void {
    const uid: number = Number(this.vm.uidText);
    if (!Number.isSafeInteger(uid) || uid <= 0) { return; }
    NavigationService.openUser({
      uid: uid,
      portrait: this.vm.portrait,
      name: this.vm.title
    });
  }

  private openChatSettings(): void {
    const groupIdText: string = this.routeParams?.groupIdText ?? '';
    NavigationService.openChatSettings({
      groupIdText: groupIdText.length > 0 ? groupIdText : `u:${this.vm.uidText}`,
      peerUidText: this.vm.uidText,
      peerName: this.vm.title,
      peerPortrait: this.vm.portrait
    });
  }

  private imageIndexFor(message: ChatMessage): number {
    const idx: number | undefined = this.imageIndexByKey.get(message.key());
    return idx !== undefined ? idx : -1;
  }
  @Local draft: string = '';
  @Local statusBarH: number = STATUS_BAR_FALLBACK_VP;
  @Local private topFogVisible: boolean = false;

  private syncTopFog(): void {
    const next: boolean = isTopFogTriggered(this.scroller);
    if (next !== this.topFogVisible) {
      this.topFogVisible = next;
    }
  }
  @Local bottomInset: number = 0;
  @Local showEmoji: boolean = false;
  @Local emojiAwaitKeyboard: boolean = false;
  @Local lastKeyboardVp: number = 0;
  @Local keyboardVp: number = 0;
  /** 输入栏实际抬升量（vp）：由键盘高度或表情面板高度逐帧补间而来，键盘升起期间与系统键盘同步上升。 */
  @Local liftVp: number = 0;
  @Local screenW: number = 0;
  @Local barWidth: number = 0;
  @Local composerHeight: number = COMPOSER_MIN_HEIGHT;

  private editor: RichEditorController = new RichEditorController();
  private editorReady: boolean = false;
  private editorFocused: boolean = false;
  private syncingDraft: boolean = false;
  private previousKeyboardMode: PageKeyboardAvoidMode | undefined = undefined;
  private scroller: Scroller = new Scroller();
  private scrollTimer: number = -1;
  private retryTimers: number[] = [];
  private listHeightVp: number = 0;
  private avoidWin: window.Window | undefined = undefined;
  private avoidAreaCb: ((data: window.AvoidAreaOptions) => void) | undefined = undefined;
  private keyboardWatchSeq: number = 0;
  private keyboardWaitTimer: number = -1;
  private emojiDialogId: number = 0;
  private emojiDialogSeq: number = 0;
  private emojiDialogOpening: boolean = false;
  private listTouching: boolean = false;
  private listTouchY: number = 0;
  private liftAnimator: AnimatorResult | undefined = undefined;
  private liftVersion: number = 0;
  /** 本次进页是否已读到首帧键盘高度：首读直接落位，不做补间。 */
  private keyboardPrimed: boolean = false;

  @Monitor('keyboardVp', 'showEmoji', 'emojiAwaitKeyboard', 'lastKeyboardVp')
  onLiftInputChanged(): void {
    this.syncLift();
  }

  /**
   * 逐帧补间输入栏抬升量。
   *
   * 系统在键盘开始升起时就把最终高度报给 avoidAreaChange，比键盘面板到达还早约 200ms；
   * 直接把高度写进布局会让人看到输入栏先跳到半空、随后被键盘追上。这里按键盘同量级的
   * 缓动把抬升量补完，使输入栏和消息内容看起来是跟键盘一起升上来的。
   */
  private syncLift(): void {
    const target: number = this.targetLift();
    const from: number = this.liftVp;
    this.liftAnimator?.cancel();
    this.liftAnimator = undefined;
    const version: number = ++this.liftVersion;
    if (Math.abs(target - from) < 0.5) {
      this.liftVp = target;
      return;
    }
    const ratio: number = Math.abs(target - from) / LIFT_ANIM_REFERENCE_VP;
    if (motionConfig.isOff) {
      this.liftVp = target;
      this.pinToBottom();
      return;
    }
    const animator: AnimatorResult = this.getUIContext().createAnimator({
      duration: Math.max(LIFT_ANIM_MIN_MS, Math.round(motionConfig.duration(LIFT_ANIM_MS) * Math.min(1, ratio))),
      easing: 'cubic-bezier(0.2, 0, 0.2, 1)',
      delay: 0,
      fill: 'forwards',
      direction: 'normal',
      iterations: 1,
      begin: from,
      end: target
    });
    this.liftAnimator = animator;
    animator.onFrame = (progress: number): void => {
      if (version !== this.liftVersion) { return; }
      this.liftVp = Math.max(0, progress);
      // 尾部占位随抬升量逐帧变长，滚动位置必须同帧跟上，否则内容会先露出空白再被拉回。
      this.pinToBottom();
    };
    animator.onFinish = (): void => {
      if (version !== this.liftVersion) { return; }
      this.liftVp = target;
      this.liftAnimator = undefined;
      this.pinToBottom();
    };
    animator.play();
  }

  private settleLift(): void {
    this.stopLiftAnimation();
    this.liftVp = this.targetLift();
  }

  private stopLiftAnimation(): void {
    ++this.liftVersion;
    this.liftAnimator?.cancel();
    this.liftAnimator = undefined;
  }

  private context(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  aboutToAppear(): void {
    try { this.screenW = this.getUIContext().px2vp(display.getDefaultDisplaySync().width); } catch (_) {}
    readStatusBarVp(this.context())
      .then((vp: number): void => { this.statusBarH = vp; }).catch(() => {});
    readBottomInsetVp(this.context())
      .then((vp: number): void => { this.bottomInset = vp; }).catch(() => {});
    this.useEditorKeyboardMode();
    this.trackKeyboard();
    void this.open();
  }

  aboutToDisappear(): void {
    this.clearScrollTimers();
    this.stopKeyboardTracking();
    this.restoreKeyboardMode();
    this.imageGallery.dispose();
    this.imageUpload.dispose();
    this.vm.dispose();
  }

  private useEditorKeyboardMode(): void {
    if (this.previousKeyboardMode !== undefined) { return; }
    const ui: UIContext = this.getUIContext();
    this.previousKeyboardMode = ui.getKeyboardAvoidMode();
    // 页面不随键盘整体缩放：输入栏抬起量自行计算，保证键盘与表情面板切换零跳变。
    ui.setKeyboardAvoidMode(PageKeyboardAvoidMode.NONE);
  }

  private restoreKeyboardMode(): void {
    if (this.previousKeyboardMode === undefined) { return; }
    this.getUIContext().setKeyboardAvoidMode(this.previousKeyboardMode);
    this.previousKeyboardMode = undefined;
  }

  private trackKeyboard(): void {
    if (this.avoidWin !== undefined) { return; }
    const seq: number = ++this.keyboardWatchSeq;
    window.getLastWindow(this.context()).then((win: window.Window): void => {
      if (seq !== this.keyboardWatchSeq) { return; }
      this.avoidWin = win;
      const ui = this.getUIContext();
      this.screenW = ui.px2vp(win.getWindowProperties().windowRect.width);
      this.bottomInset = ui.px2vp(win.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR).bottomRect.height);
      this.updateKeyboard(ui.px2vp(win.getWindowAvoidArea(window.AvoidAreaType.TYPE_KEYBOARD).bottomRect.height));
      this.avoidAreaCb = (data: window.AvoidAreaOptions): void => {
        if (data.type === window.AvoidAreaType.TYPE_KEYBOARD) {
          this.updateKeyboard(ui.px2vp(data.area.bottomRect.height));
        } else if (data.type === window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR) {
          this.bottomInset = ui.px2vp(data.area.bottomRect.height);
        }
      };
      win.on('avoidAreaChange', this.avoidAreaCb);
    }).catch((err: Error): void => {
      hilog.warn(0x0000, 'ChatPage', 'keyboard listener failed: %{public}s', err.message);
    });
  }

  private stopKeyboardTracking(): void {
    ++this.keyboardWatchSeq;
    this.clearKeyboardWait();
    this.closeEmojiPanelDialog();
    if (this.avoidWin !== undefined && this.avoidAreaCb !== undefined) {
      this.avoidWin.off('avoidAreaChange', this.avoidAreaCb);
    }
    this.avoidWin = undefined;
    this.avoidAreaCb = undefined;
    this.stopLiftAnimation();
    this.keyboardPrimed = false;
    this.emojiAwaitKeyboard = false;
    this.showEmoji = false;
    this.keyboardVp = 0;
    this.liftVp = 0;
  }

  private updateKeyboard(height: number): void {
    const next: number = Math.max(0, height);
    const priming: boolean = !this.keyboardPrimed;
    this.keyboardPrimed = true;
    if (next > 0) { this.lastKeyboardVp = next; }
    if (next > 0 && this.showEmoji) { this.awaitEmojiKeyboard(); }
    if (next > 0 && (this.showEmoji || this.emojiAwaitKeyboard)) {
      // 键盘接管表情面板：两种形态板高一致，抬升量不变，直接落定即可。
      this.emojiAwaitKeyboard = false;
      this.clearKeyboardWait();
    }
    if (Math.abs(next - this.keyboardVp) >= 0.5) { this.keyboardVp = next; }
    // 进页时读到的既有键盘高度直接落位，不补间，否则页面一出现输入栏就先滑一段。
    if (priming) { this.settleLift(); }
    this.scrollToBottom();
  }

  private clearKeyboardWait(): void {
    if (this.keyboardWaitTimer >= 0) {
      clearTimeout(this.keyboardWaitTimer);
      this.keyboardWaitTimer = -1;
    }
  }

  private awaitEmojiKeyboard(): void {
    if (!this.showEmoji) { return; }
    this.emojiAwaitKeyboard = true;
    this.showEmoji = false;
    this.closeEmojiPanelDialog();
    this.clearKeyboardWait();
    this.keyboardWaitTimer = setTimeout((): void => {
      this.keyboardWaitTimer = -1;
      this.emojiAwaitKeyboard = false;
    }, 1200);
  }

  private collapseEmoji(): void {
    this.clearKeyboardWait();
    this.closeEmojiPanelDialog();
    this.showEmoji = false;
    this.emojiAwaitKeyboard = false;
    this.scrollToBottom();
  }

  private dismissInput(): void {
    if (this.showEmoji || this.emojiAwaitKeyboard) {
      this.collapseEmoji();
    }
    if (this.keyboardVp > 0 || this.editorFocused) {
      this.editor.stopEditing();
      this.getUIContext().getFocusController().clearFocus();
    }
  }

  private openEmojiPanelDialog(): void {
    if (this.emojiDialogId !== 0 || this.emojiDialogOpening || !this.showEmoji) { return; }
    this.emojiDialogOpening = true;
    const seq: number = ++this.emojiDialogSeq;
    const prompt = this.getUIContext().getPromptAction();
    prompt.openCustomDialog(emojiPanelDialogOptions(
      (): void => { this.ChatEmojiSheet(); },
      this.screenW,
      this.emojiPanelVp(),
      (): void => { if (this.emojiDialogSeq === seq) { this.collapseEmoji(); } },
      (): void => {
        if (this.emojiDialogSeq === seq) {
          this.emojiDialogId = 0;
          this.emojiDialogOpening = false;
          this.collapseEmoji();
        }
      }
    )).then((id: number): void => {
      if (this.emojiDialogSeq !== seq || !this.showEmoji) {
        prompt.closeCustomDialog(id);
        return;
      }
      this.emojiDialogId = id;
      this.emojiDialogOpening = false;
    }).catch((): void => {
      if (this.emojiDialogSeq === seq) {
        this.emojiDialogOpening = false;
        this.collapseEmoji();
      }
    });
  }

  private closeEmojiPanelDialog(): void {
    ++this.emojiDialogSeq;
    this.emojiDialogOpening = false;
    const id: number = this.emojiDialogId;
    this.emojiDialogId = 0;
    if (id !== 0) {
      try { this.getUIContext().getPromptAction().closeCustomDialog(id); } catch (_) { /* 已被系统回收 */ }
    }
  }

  @Monitor('vm.messages')
  onMessagesChanged(): void {
    this.syncMessageSource();
    if (this.loadingOlder) { return; }
    this.scrollToBottom();
  }

  @Monitor('visualSettings.theme', 'themeSettings.isDark')
  refreshEditorColors(): void {
    if (!this.editorReady) { return; }
    try {
      this.applyTypingStyle();
      updateEmojiEditorTextColor(this.editor, AppTheme.TEXT_MAIN);
    } catch (_) { /* 编辑器尚未挂载或已卸载 */ }
  }

  private applyTypingStyle(): void {
    this.editor.setTypingStyle({
      fontColor: AppTheme.TEXT_MAIN,
      fontSize: 15,
      lineHeight: 22,
      halfLeading: true
    });
  }

  private async open(): Promise<void> {
    const groupIdText: string = this.routeParams?.groupIdText ?? '';
    const peerUidText: string = this.routeParams?.peerUidText ?? '';
    if (groupIdText.length === 0 && peerUidText.length === 0) {
      this.vm.error = '缺少会话标识';
      return;
    }
    await this.vm.open(this.context(), groupIdText, peerUidText,
      this.routeParams?.peerName ?? '', this.routeParams?.peerPortrait ?? '');
    this.syncMessageSource();
    this.scrollToBottom();
  }

  /** 首次进页列表会二次量尺，单次 scrollEdge 常停在末条上方，按 30/160/380ms 补滚。 */
  private scrollToBottom(): void {
    this.clearScrollTimers();
    this.scrollTimer = setTimeout((): void => {
      this.scrollTimer = -1;
      this.pinToBottom();
    }, 30);
    this.retryTimers.push(setTimeout((): void => { this.pinToBottom(); }, 160));
    this.retryTimers.push(setTimeout((): void => { this.pinToBottom(); }, 380));
  }

  private clearScrollTimers(): void {
    if (this.scrollTimer >= 0) { clearTimeout(this.scrollTimer); this.scrollTimer = -1; }
    for (const id of this.retryTimers) { clearTimeout(id); }
    this.retryTimers = [];
  }

  private pinToBottom(): void {
    try { this.scroller.scrollEdge(Edge.Bottom); } catch (_) { /* 列表尚未挂载 */ }
  }

  private repinAfterResize(height: number): void {
    if (!(height > 0) || Math.abs(height - this.listHeightVp) < 0.5) { return; }
    this.listHeightVp = height;
    this.scrollToBottom();
  }

  /** 传原始 portrait（`tb.1.xxx`）给 ChatBubble 统一拼 URL，避免二次拼接导致头像加载失败。 */
  private selfPortrait(): string {
    return authSession.snapshot.portrait;
  }

  private showTime(index: number): boolean {
    const list: ChatMessage[] = this.visibleMessages;
    if (index <= 0) { return true; }
    if (index >= list.length) { return false; }
    const current: ChatMessage = list[index];
    const previous: ChatMessage = list[index - 1];
    if (current.createTimeMs <= 0 || previous.createTimeMs <= 0) { return false; }
    return current.createTimeMs - previous.createTimeMs > TIME_GAP_MS;
  }

  private loadOlderMessages(): void {
    if (!this.vm.hasOlderHistory) { return; }
    this.clearScrollTimers();
    this.loadingOlder = true;
    try {
      const added: number = this.vm.loadOlder();
      if (added > 0) {
        this.syncMessageSource();
      }
    } finally {
      setTimeout((): void => { this.loadingOlder = false; }, 120);
    }
  }

  private closeViewer(): void {
    this.viewerOpen = false;
    this.viewerUrls = [];
    this.viewerItems = [];
    this.viewerIndex = 0;
  }

  private viewerImageOf(img: ChatImageContent): ViewerImage {
    const bigUrl: string = img.bigSrc.length > 0 ? img.bigSrc : img.src;
    const item: ViewerImage = new ViewerImage();
    item.thumb = img.src;
    item.high = bigUrl;
    item.origin = bigUrl;
    item.fallback = img.src;
    return item;
  }

  private openChatImage(targetMessage: ChatMessage): void {
    this.dismissInput();
    const urls: string[] = [];
    const items: ViewerImage[] = [];
    const targetKey: string = targetMessage.key();
    let idx: number = -1;
    for (let i: number = 0; i < this.vm.messages.length; i++) {
      const m: ChatMessage = this.vm.messages[i];
      if (m.msgType !== MSG_TYPE_IMAGE) { continue; }
      const img: ChatImageContent | undefined = m.imageContent();
      if (img === undefined) { continue; }
      const url: string = img.bigSrc.length > 0 ? img.bigSrc : img.src;
      if (url.length === 0) { continue; }
      if (m.key() === targetKey) { idx = urls.length; }
      urls.push(url);
      items.push(this.viewerImageOf(img));
    }
    if (idx < 0) {
      const targetImg: ChatImageContent | undefined = targetMessage.imageContent();
      if (targetImg === undefined) { return; }
      const targetUrl: string = targetImg.bigSrc.length > 0 ? targetImg.bigSrc : targetImg.src;
      if (targetUrl.length === 0) { return; }
      urls.push(targetUrl);
      items.push(this.viewerImageOf(targetImg));
      idx = urls.length - 1;
    }
    this.viewerUrls = urls;
    this.viewerItems = items;
    this.viewerIndex = idx;
    this.viewerOpen = true;
  }

  private async pickAndSendImage(): Promise<void> {
    if (this.vm.sending || this.imageUpload.busy || this.imageUpload.selecting) { return; }
    this.dismissInput();
    const imGroupId: string = this.vm.uploadGroupId();
    await this.imageUpload.pickAndUpload(this.context(), '', true, imGroupId);
    const uploaded: UploadedPostImage | undefined = this.imageUpload.image;
    if (uploaded === undefined) {
      if (this.imageUpload.error.length > 0) {
        try { this.getUIContext().getPromptAction().showToast({ message: this.imageUpload.error }); } catch (_) {}
      }
      return;
    }
    const srcUrl: string = uploaded.smallUrl.length > 0 ? uploaded.smallUrl
      : (uploaded.bigUrl.length > 0 ? uploaded.bigUrl : uploaded.previewUrl);
    const bigUrl: string = uploaded.bigUrl.length > 0 ? uploaded.bigUrl
      : (uploaded.previewUrl.length > 0 ? uploaded.previewUrl : srcUrl);
    if (srcUrl.length === 0) {
      try { this.getUIContext().getPromptAction().showToast({ message: '图片上传未返回可用地址' }); } catch (_) {}
      return;
    }
    const sendW: number = uploaded.smallWidth > 0 && uploaded.smallHeight > 0 ? uploaded.smallWidth : uploaded.width;
    const sendH: number = uploaded.smallWidth > 0 && uploaded.smallHeight > 0 ? uploaded.smallHeight : uploaded.height;
    const err: string = await this.vm.sendImage(this.context(), srcUrl, sendW, sendH,
      (): void => { this.scrollToBottom(); }, bigUrl);
    if (err.length > 0) {
      try { this.getUIContext().getPromptAction().showToast({ message: err }); } catch (_) {}
    }
  }

  private async send(): Promise<void> {
    this.syncDraft();
    const text: string = this.draft;
    if (text.trim().length === 0 || this.vm.sending) { return; }
    // 仅在消息通过前置校验并写入本地气泡后清空草稿，拦截报错时保留用户输入。
    const failure: string = await this.vm.send(this.context(), text, (): void => {
      this.clearDraft();
      this.scrollToBottom();
    });
    if (failure.length > 0) {
      try { this.getUIContext().getPromptAction().showToast({ message: failure }); } catch (_) {}
    }
    this.scrollToBottom();
  }

  private canSend(): boolean {
    return this.draft.trim().length > 0 && !this.vm.sending;
  }

  private syncDraft(): void {
    if (this.syncingDraft) { return; }
    this.syncingDraft = true;
    try {
      this.draft = readEmojiEditor(this.editor, new Map<string, string>(), new Map<string, string>()).text;
    } catch (_) {
      // 编辑器尚未就绪时保留上次镜像，不误清草稿
    } finally {
      this.syncingDraft = false;
    }
  }

  private clearDraft(): void {
    try {
      this.editor.deleteSpans();
      this.applyTypingStyle();
    } catch (_) { /* 编辑器未挂载 */ }
    this.draft = '';
  }

  private focusInput(): void {
    try {
      const focusController = this.getUIContext().getFocusController();
      focusController.activate(true, false);
      focusController.requestFocus('chat-input');
    } catch (_) {}
  }

  private toggleEmoji(): void {
    if (this.showEmoji) {
      this.awaitEmojiKeyboard();
      this.focusInput();
      return;
    }
    this.clearKeyboardWait();
    this.emojiAwaitKeyboard = false;
    this.showEmoji = true;
    this.editor.stopEditing();
    this.getUIContext().getFocusController().clearFocus();
    this.openEmojiPanelDialog();
    this.scrollToBottom();
    setTimeout((): void => { this.scrollToBottom(); }, 120);
  }

  private insertEmoji(code: number): void {
    const url: string = emojiImageUrl(`image_emoticon${code}`);
    if (emojiTokenFromUrl(url).length === 0) { return; }
    try {
      const caret: number = this.editor.getCaretOffset();
      const options: RichEditorImageSpanOptions = {
        imageStyle: { size: [20, 20], verticalAlign: ImageSpanAlignment.CENTER }
      };
      if (caret >= 0) { options.offset = caret; }
      this.editor.addImageSpan(emojiSrc(url), options);
    } catch (_) {
      return;
    }
    this.syncDraft();
  }

  private deleteBackward(): void {
    try {
      const spans: Array<RichEditorImageSpanResult | RichEditorTextSpanResult> = this.editor.getSpans();
      if (spans.length === 0) { return; }
      const caret: number = this.editor.getCaretOffset();
      const last: RichEditorImageSpanResult | RichEditorTextSpanResult = spans[spans.length - 1];
      const fallbackEnd: number = last.spanPosition.spanRange[1];
      const end: number = caret > 0 ? caret : fallbackEnd;
      if (end <= 0) { return; }
      this.editor.deleteSpans({ start: end - 1, end: end });
      this.syncDraft();
    } catch (_) { /* 编辑器未就绪 */ }
  }

  private async retry(message: ChatMessage): Promise<void> {
    const failure: string = await this.vm.retry(this.context(), message);
    if (failure.length > 0) {
      try { this.getUIContext().getPromptAction().showToast({ message: failure }); } catch (_) {}
    }
    this.scrollToBottom();
  }

  private conversationBroken(): boolean {
    return !this.vm.exists && this.vm.error.length > 0;
  }

  private bottomLift(): number {
    return this.liftVp;
  }

  private targetLift(): number {
    return this.showEmoji || this.emojiAwaitKeyboard ? this.emojiPanelVp() : this.keyboardVp;
  }

  private barBottomMargin(): number {
    // 键盘抬起时手势区被键盘盖住会报 0，收起后又恢复；两者取大值才能让收起末段停在手势区高度上，
    // 而不是先落到 0 再被手势区推回去。
    return COMPOSER_GAP + Math.max(this.bottomLift(), this.bottomInset);
  }

  private listTailSpace(): number {
    return this.composerHeight + this.barBottomMargin() + 8;
  }

  private emojiPanelVp(): number {
    return emojiPanelHeight(this.lastKeyboardVp);
  }

  private emojiGridHeight(): number {
    return emojiPanelGridHeight(this.emojiPanelVp());
  }

  private emojiGridRowGap(gridHeight: number): number {
    return Math.max(0, Math.min(EMOJI_ROW_GAP, (gridHeight - EMOJI_ICON * EMOJI_VISIBLE_ROWS) / (EMOJI_VISIBLE_ROWS - 1)));
  }

  private emojiGridRowHeight(gridHeight: number): number {
    const gap: number = this.emojiGridRowGap(gridHeight);
    return Math.max(EMOJI_ICON, (gridHeight - gap * (EMOJI_VISIBLE_ROWS - 1)) / EMOJI_VISIBLE_ROWS);
  }

  private handleListTouch(event: TouchEvent): void {
    if (!event.touches || event.touches.length === 0) { return; }
    if (event.type === TouchType.Down) {
      this.listTouching = true;
      this.listTouchY = event.touches[0].y;
    } else if (event.type === TouchType.Move && this.listTouching) {
      if (Math.abs(event.touches[0].y - this.listTouchY) >= LIST_DISMISS_DRAG_VP) {
        this.listTouching = false;
        this.dismissInput();
      }
    } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
      this.listTouching = false;
    }
  }

  @Builder
  ChatNavBar() {
    Row({ space: 10 }) {
      GlassBackButton({ onTap: (): void => { NavigationService.back(); } })

      Row() {
        if (this.navPillMaxWidth() > 0) {
          ForumTitlePill({
            forumName: this.vm.title.length > 0 ? this.vm.title : '私信',
            avatarUrl: this.peerAvatarUrl(),
            fallbackGlyph: this.vm.title.length > 0 ? this.vm.title.substring(0, 1) : '私',
            appendBarSuffix: false,
            maxWidth: this.navPillMaxWidth(),
            pillHeight: 40,
            onTap: (): void => { this.openPeerProfile(); }
          })
        }
      }
      .layoutWeight(1)
      .height(40)
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)
      .clip(false)
      .onAreaChange((_old: Area, area: Area): void => {
        const width: number = Number(area.width);
        if (width > 0 && Math.abs(width - this.navPillSlotWidth) > 0.5) {
          this.navPillSlotWidth = width;
        }
      })

      GlassMoreButton({ onTap: (): void => { this.openChatSettings(); } })
    }
    .width('100%')
    .height(NAV_BAR_HEIGHT)
    .margin({ top: this.statusBarH })
    .padding({ left: 8, right: 12 })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  MessageList() {
    List({ space: 0, scroller: this.scroller }) {
      ListItem() {
        Column() {
          Row().width('100%').height(this.statusBarH + NAV_BAR_HEIGHT).hitTestBehavior(HitTestMode.None)
          if (this.vm.hasOlderHistory && this.vm.messages.length > 0) {
            Row() {
              Text('查看更早消息')
                .fontSize(13)
                .fontColor(AppTheme.ACCENT)
                .padding({ left: 14, right: 14, top: 6, bottom: 6 })
                .borderRadius(14)
                .backgroundColor(AppTheme.SURFACE_MUTED)
                .onClick((): void => { this.loadOlderMessages(); })
            }
            .width('100%')
            .justifyContent(FlexAlign.Center)
            .padding({ top: 10, bottom: 6 })
          }
        }
        .width('100%')
      }
      if (this.vm.loading && this.vm.messages.length === 0) {
        ListItem() { PageState({ loading: true, message: '正在读取聊天记录…' }).height(240) }
      } else if (this.vm.error.length > 0 && this.vm.messages.length === 0) {
        ListItem() {
          PageState({ title: '打不开这个会话', message: this.vm.error, actionLabel: '重试',
            onAction: (): void => { void this.open(); } }).height(260)
        }
      } else if (this.vm.messages.length === 0) {
        ListItem() { PageState({ message: '还没有聊天记录，打个招呼吧' }).height(240) }
      } else {
        if (this.vm.error.length > 0) {
          ListItem() {
            PageState({ compact: true, message: this.vm.error, actionLabel: '重试',
              onAction: (): void => { void this.open(); } })
          }
        }
        LazyForEach(this.msgSource, (item: ChatMessage, index: number) => {
          ListItem() {
            ChatBubble({
              message: item,
              showTime: this.showTime(index),
              isRead: this.isMessageRead(item),
              selfPortrait: this.selfPortrait(),
              gallery: this.imageGallery,
              galleryIndex: this.imageIndexFor(item),
              onRetry: (message: ChatMessage): void => { void this.retry(message); },
              onOpenImage: (message: ChatMessage): void => { this.openChatImage(message); }
            });
          }
        }, (item: ChatMessage) => `${item.key()}-${item.sendState}-${this.isMessageRead(item) ? 1 : 0}`)
        // 末尾避让放在列表内容里而不是 padding：padding 会在底部留出不画内容的死带，破坏悬浮材质透视。
        ListItem() {
          Row().width('100%').height(this.listTailSpace())
        }
        .hitTestBehavior(HitTestMode.None)
      }
    }
    .width('100%')
    .constraintSize({ maxWidth: windowBreakpoint.readingMaxWidth() })
    .alignSelf(ItemAlign.Center)
    .height('100%')
    .cachedCount(6)
    .maintainVisibleContentPosition(true)
    .edgeEffect(EdgeEffect.Spring)
    .scrollBar(BarState.Off)
    .onDidScroll((): void => { this.syncTopFog(); })
    .onReachStart((): void => { if (this.topFogVisible) { this.topFogVisible = false; } })
    .onClick((): void => { this.dismissInput(); })
    .onTouch((event: TouchEvent): void => { this.handleListTouch(event); })
    .onAreaChange((_old: Area, area: Area): void => {
      this.repinAfterResize(Number(area.height));
    })
  }

  /**
   * 悬浮单胶囊输入栏：底层官方材质与前景编辑层分离，避免 TabBar 截获选词/拖光标手势；
   * 外层不裁切，保留官方材质外部阴影。
   */
  @Builder
  ComposerBar() {
    Row({ space: 8 }) {
      Stack({ alignContent: Alignment.Bottom }) {
        this.ComposerMaterialShell()
        this.ComposerContent()
      }
      .layoutWeight(1)
      .borderRadius(COMPOSER_RADIUS)
      .clip(false)
      .onAreaChange((_old: Area, area: Area): void => {
        const width: number = Number(area.width);
        if (width > 0 && Math.abs(width - this.barWidth) >= 0.5) { this.barWidth = width; }
      })

      this.SendAction()
    }
    .width('100%')
    .constraintSize({ maxWidth: windowBreakpoint.readingMaxWidth() })
    .alignItems(VerticalAlign.Bottom)
    .padding({ left: BAR_SIDE_MARGIN, right: BAR_SIDE_MARGIN, bottom: this.barBottomMargin() })
  }

  @Builder
  ComposerMaterialShell() {
    if (materialManager.useArkUI) {
      MaterialTabs({
        slot: MaterialSlot.BOTTOM_BAR,
        barHeight: this.composerHeight,
        componentMaterial: true,
        barContent: (): void => { this.ArkUIComposerShell(); }
      })
        .width('100%')
        .height(this.composerHeight)
        .clip(false)
        .hitTestBehavior(HitTestMode.None)
    } else if (this.barWidth > 0) {
      MaterialTabs({
        slot: MaterialSlot.BOTTOM_BAR,
        barHeight: this.composerHeight,
        barWidth: this.barWidth
      })
        .width('100%')
        .height(this.composerHeight)
        .borderRadius(COMPOSER_RADIUS)
        .clip(false)
        .hitTestBehavior(HitTestMode.None)
    }
  }

  @Builder
  ArkUIComposerShell() {
    // 固定 24vp 圆角保证多行增高时不把左右首尾字符挤成椭圆；forceStatic 关闭纯背景壳按压形变。
    Row()
      .width('100%')
      .height(this.composerHeight)
      .borderRadius(COMPOSER_RADIUS)
      .systemMaterial(materialManager.officialOf(MaterialSlot.BOTTOM_BAR, true, true))
  }

  @Builder
  ComposerContent() {
    Row({ space: 4 }) {
      this.DraftInput()
      this.ImagePickAction()
      this.EmojiToggleAction()
    }
    .width('100%')
    .constraintSize({ minHeight: COMPOSER_MIN_HEIGHT })
    .padding({ left: 6, right: 6, top: 4, bottom: 4 })
    .alignItems(VerticalAlign.Bottom)
    .onAreaChange((_old: Area, area: Area): void => {
      const measured: number = Math.max(COMPOSER_MIN_HEIGHT, Math.min(COMPOSER_MAX_HEIGHT, Number(area.height)));
      if (Math.abs(measured - this.composerHeight) >= 0.5) {
        this.composerHeight = measured;
        this.scrollToBottom();
      }
    })
  }

  @Builder
  ImagePickAction() {
    Row() {
      if (this.imageUpload.busy || this.imageUpload.selecting) {
        LoadingProgress()
          .width(18)
          .height(18)
          .color(AppTheme.ACCENT)
      } else {
        SymbolGlyph($r('sys.symbol.picture'))
          .fontSize(21)
          .maxFontScale(1)
          .fontColor([AppTheme.TEXT_MAIN])
      }
    }
    .width(ACTION_BUTTON_SIZE)
    .height(ACTION_BUTTON_SIZE)
    .margin({ bottom: 2 })
    .justifyContent(FlexAlign.Center)
    .borderRadius(ACTION_BUTTON_SIZE / 2)
    .id('chat-image-button')
    .accessibilityText('发送图片')
    .onClick((): void => { void this.pickAndSendImage(); })
  }

  @Builder
  EmojiToggleAction() {
    Row() {
      SymbolGlyph(this.showEmoji ? $r('sys.symbol.keyboard') : $r('sys.symbol.face_smiling'))
        .fontSize(22)
        .maxFontScale(1)
        .fontColor([AppTheme.TEXT_MAIN])
    }
    .width(ACTION_BUTTON_SIZE)
    .height(ACTION_BUTTON_SIZE)
    .margin({ bottom: 2 })
    .justifyContent(FlexAlign.Center)
    .borderRadius(ACTION_BUTTON_SIZE / 2)
    .id('chat-emoji-button')
    .accessibilityText(this.showEmoji ? '切换到键盘' : '表情')
    .onClick((): void => { this.toggleEmoji(); })
  }

  @Builder
  SendActionIcon() {
    if (this.vm.sending) {
      LoadingProgress()
        .width(18)
        .height(18)
        .color(AppTheme.ON_ACCENT)
    } else {
      SymbolGlyph($r('sys.symbol.paperplane'))
        .fontSize(20)
        .maxFontScale(1)
        .fontColor([this.canSend() ? AppTheme.ON_ACCENT : AppTheme.TEXT_MUTED])
    }
  }

  @Builder
  SendActionIdleMaterial() {
    if (materialManager.useArkUI) {
      Button({ type: ButtonType.Circle }) {
        this.SendActionIcon()
      }
      .width(COMPOSER_MIN_HEIGHT)
      .height(COMPOSER_MIN_HEIGHT)
      .margin(0)
      .padding(0)
      .backgroundColor(Color.Transparent)
      .systemMaterial(materialManager.officialOf(MaterialSlot.BOTTOM_BAR, true))
      .accessibilityLevel('no')
      .onClick((): void => {})
    } else {
      Row() {
        this.SendActionIcon()
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)
      .hitTestBehavior(HitTestMode.None)
    }
  }

  @Builder
  SendAction() {
    if (this.vm.sending || this.canSend()) {
      Row() {
        this.SendActionIcon()
      }
      .width(COMPOSER_MIN_HEIGHT)
      .height(COMPOSER_MIN_HEIGHT)
      .flexShrink(0)
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)
      .borderRadius(COMPOSER_MIN_HEIGHT / 2)
      .backgroundColor(this.vm.sending ? AppTheme.BUSY_ACCENT : AppTheme.ACCENT)
      .id('chat-send-button')
      .accessibilityText(this.vm.sending ? '正在发送' : '发送')
      .onClick((): void => { void this.send(); })
    } else {
      Stack() {
        MaterialTabs({
          slot: MaterialSlot.BOTTOM_BAR,
          barHeight: COMPOSER_MIN_HEIGHT,
          barWidth: COMPOSER_MIN_HEIGHT,
          applyShadow: true,
          componentMaterial: true,
          barContent: (): void => { this.SendActionIdleMaterial(); }
        })
          .width(COMPOSER_MIN_HEIGHT)
          .height(COMPOSER_MIN_HEIGHT)
          .borderRadius(COMPOSER_MIN_HEIGHT / 2)
          .clip(false)
      }
      .width(COMPOSER_MIN_HEIGHT)
      .height(COMPOSER_MIN_HEIGHT)
      .flexShrink(0)
      .borderRadius(COMPOSER_MIN_HEIGHT / 2)
      .clip(false)
      .id('chat-send-button')
      .accessibilityText('发送')
      .parallelGesture(TapGesture().onAction((): void => { void this.send(); }))
    }
  }

  @Builder
  DraftInput() {
    // RichEditor 内容默认顶对齐：由外层 Row(minHeight=40) 负责单行垂直居中，避免纯文字偏上。
    Row() {
      // 发送在途不设 enabled(false)，避免连续聊天时把软键盘踢掉；节流由 send() 与发送按钮态负责。
      RichEditor({ controller: this.editor })
        .id('chat-input')
        .width('100%')
        .backgroundColor(Color.Transparent)
        .padding({ left: 10, right: 4, top: 8, bottom: 8 })
        .constraintSize({ maxHeight: COMPOSER_MAX_HEIGHT - 8 })
        .enterKeyType(EnterKeyType.NEW_LINE)
        .caretColor(AppTheme.ACCENT)
        .selectedBackgroundColor(AppTheme.SELECTION_BACKGROUND)
        .placeholder('发消息…', { font: { size: 15 }, fontColor: AppTheme.TEXT_SUB })
        .focusBox({ strokeWidth: LengthMetrics.vp(0) })
        .onReady((): void => {
          this.editorReady = true;
          this.applyTypingStyle();
        })
        .onDisAppear((): void => { this.editorReady = false; })
        .onIMEInputComplete((): void => { this.syncDraft(); })
        .onDeleteComplete((): void => { this.syncDraft(); })
        // 粘贴回调先于 spans 落地触发，延后同步镜像。
        .onPaste((): void => { setTimeout((): void => { this.syncDraft(); }, 100); })
        .onFocus((): void => {
          this.editorFocused = true;
          if (this.showEmoji) { this.awaitEmojiKeyboard(); }
          this.scrollToBottom();
          setTimeout((): void => { this.scrollToBottom(); }, 280);
        })
        .onBlur((): void => {
          this.editorFocused = false;
        })
    }
    .layoutWeight(1)
    .constraintSize({ minHeight: COMPOSER_MIN_HEIGHT - 8 })
    .alignItems(VerticalAlign.Center)
    .onClick((): void => { this.focusInput(); })
  }

  /** 原生材质弹窗内的内置表情面板：材质、圆角与升降由 `emojiPanelDialogOptions` 统一提供。 */
  @Builder
  ChatEmojiSheet() {
    Column() {
      Row({ space: 14 }) {
        Row() {
          SymbolGlyph($r('sys.symbol.face_smiling'))
            .fontSize(20)
            .fontColor([AppTheme.ACCENT])
        }
        .width(EMOJI_TAB_SIZE)
        .height(EMOJI_TAB_SIZE)
        .borderRadius(EMOJI_TAB_SIZE / 2)
        .justifyContent(FlexAlign.Center)
        .backgroundColor(AppTheme.CARD)
        .id('chat-emoji-tab-builtin')
        .accessibilityText('贴吧表情')
        .accessibilitySelected(true)

        Blank()

        Row() {
          SymbolGlyph($r('sys.symbol.delete_left'))
            .fontSize(20)
            .fontColor([DetailTheme.EMOJI_PANEL_TEXT])
        }
        .width(EMOJI_TAB_SIZE)
        .height(EMOJI_TAB_SIZE)
        .borderRadius(EMOJI_TAB_SIZE / 2)
        .justifyContent(FlexAlign.Center)
        .id('chat-emoji-delete')
        .accessibilityText('删除表情或文字')
        .onClick((): void => { this.deleteBackward(); })
      }
      .width('100%')
      .height(EMOJI_TAB_BAR_H)

      Grid() {
        ForEach(REPLY_EMOTICON_CODES, (code: number) => {
          GridItem() {
            Image(emojiSrc(emojiImageUrl(`image_emoticon${code}`)))
              .width(EMOJI_ICON)
              .height(EMOJI_ICON)
              .objectFit(ImageFit.Contain)
              .interpolation(ImageInterpolation.High)
          }
          .height(this.emojiGridRowHeight(this.emojiGridHeight()))
          .id(`chat-emoji-${code}`)
          .accessibilityText(emojiTokenFromUrl(emojiImageUrl(`image_emoticon${code}`)))
          .onClick((): void => { this.insertEmoji(code); })
        }, (code: number) => `chat_emoticon_${code}`)
      }
      .columnsTemplate(EMOJI_COLUMNS)
      .rowsGap(this.emojiGridRowGap(this.emojiGridHeight()))
      .height(this.emojiGridHeight())
      .width('100%')
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .padding({
      left: 16,
      right: 16,
      top: EMOJI_PANEL_TOP_PADDING,
      bottom: EMOJI_PANEL_BOTTOM_PADDING + this.bottomInset
    })
    .id('chat-emoji-panel')
  }

  build() {
    HdsNavDestination() {
      Stack({ alignContent: Alignment.Bottom }) {
        this.MessageList()

        TopBarFogScrim({
          visible: this.topFogVisible && !this.viewerOpen,
          coreHeight: this.statusBarH + NAV_BAR_HEIGHT,
          hdsPaired: true
        })
          .position({ x: 0, y: 0 })

        if (!this.conversationBroken()) {
          this.ComposerBar()
        }

        if (this.viewerOpen && this.viewerUrls.length > 0) {
          ImageViewer({
            imageUrls: this.viewerUrls,
            images: this.viewerItems,
            initialIndex: this.viewerIndex,
            onClose: (): void => { this.closeViewer(); }
          })
            .zIndex(100)
            .transition(imageLayerRetentionTransition())
        }
      }
      .width('100%')
      .height('100%')
      .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.TOP, LayoutSafeAreaEdge.BOTTOM])
      .clip(false)
      .backgroundColor(AppTheme.BG)
      .onAreaChange((_old: Area, area: Area): void => {
        const width: number = Number(area.width);
        if (width > 0 && Math.abs(width - this.screenW) >= 0.5) { this.screenW = width; }
      })
    }
    .titleBar({
      style: buildHdsTitleBarBlurStyle(topBarBlurStore.snapshot(), true),
      content: { stackBuilder: (): void => { this.ChatNavBar(); } }
    })
    .hideBackButton(true)
    .hideTitleBar(this.viewerOpen)
    .systemBarStyle(
      { statusBarContentColor: AppTheme.statusBarColor(this.viewerOpen || themeModeStore.isDark) },
      { statusBarContentColor: AppTheme.statusBarColor(this.viewerOpen || themeModeStore.isDark) }
    )
    .bindToScrollable([this.scroller])
    .onShown((): void => {
      this.useEditorKeyboardMode();
      this.trackKeyboard();
    })
    .onHidden((): void => {
      this.stopKeyboardTracking();
      this.restoreKeyboardMode();
    })
    .onBackPressed((): boolean => {
      if (this.viewerOpen) {
        closeImageTransition(this.getUIContext(), (): void => { this.closeViewer(); });
        return true;
      }
      if (this.showEmoji || this.emojiAwaitKeyboard) {
        this.collapseEmoji();
        return true;
      }
      return false;
    })
  }
}
