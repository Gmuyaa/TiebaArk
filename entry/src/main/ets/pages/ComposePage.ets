/**
 * 发帖页：单一发帖编辑流，顶栏选吧胶囊与实底发布按钮、吸顶进度/草稿提示、
 * 沉浸式标题与正文编辑器、响应式三列九宫格（含单图上传态）、紧凑元信息胶囊与精简悬浮工具栏。
 */
import { common } from '@kit.AbilityKit';
import { KeyboardAvoidMode as PageKeyboardAvoidMode, LengthMetrics, window } from '@kit.ArkUI';
import { HdsNavDestination } from '@kit.UIDesignKit';
import { ComposeForumPill } from '../components/ComposeForumPill';
import { ComposeMaterialBar } from '../components/ComposeMaterialBar';
import { EmojiPickerPanel } from '../components/EmojiPickerPanel';
import { emojiPanelHeight, emojiPanelGridHeight, emojiPanelDialogOptions } from '../components/EmojiPanelDialog';
import { EmojiPickerVM } from '../viewmodel/EmojiPickerVM';
import { MemePicItem } from '../model/MemeEmoji';
import { emojiImageUrl } from '../model/ThreadDetail';
import { emojiSrc } from '../common/emoji/EmojiSrc';
import { readEmojiEditor, restoreEmojiEditor, updateEmojiEditorTextColor } from '../utils/EmojiEditor';
import { VisualThemeStore, visualThemeStore } from '../common/appearance/VisualThemeStore';
import { ThemeModeStore, themeModeStore } from '../common/appearance/ThemeModeStore';
import { windowBreakpoint } from '../common/appearance/WindowBreakpointStore';
import { motionConfig } from '../common/appearance/MotionPolicy';
import { ComposeOptionSheet } from '../components/ComposeOptionSheet';
import { CloseIcon } from '../components/CloseIcon';
import { ForumAvatarImage, forumAvatarRadius } from '../components/ForumAvatarImage';
import { GlassCircleButton } from '../components/GlassCircleButton';
import { ImageViewer } from '../components/ImageViewer';
import { ForumTab } from '../model/ThreadList';
import { ComposePageParams, NavigationService } from '../navigation/AppNavigation';
import { AppTheme } from '../theme/Theme';
import { authSession } from '../auth/AuthSession';
import {
  SavedComposeSnapshot, SavedComposeTab, buildSingleComposeSnapshot, clearComposeDraft,
  hasSavedComposeContent, loadComposeDraft, pickPrimaryComposeTab, saveComposeDraft
} from '../utils/DraftStore';
import { readStatusBarVp, STATUS_BAR_FALLBACK_VP } from '../utils/SafeArea';
import { ComposeForumOption, ComposeOptionsVM } from '../viewmodel/ComposeOptionsVM';
import {
  TITLE_MIN_LENGTH, TITLE_MAX_LENGTH, MAX_MEDIA_COUNT, MediaUploadState,
  ComposeDraft, ComposePublishResult, ComposeVM, normalizeTopicName
} from '../viewmodel/ComposeVM';

const TOP_BAR_HEIGHT: number = 40;
const PUBLISH_BTN_WIDTH: number = 72;
const MEDIA_GRID_GAP: number = 8;

@ComponentV2
export struct ComposePage {
  @Param routeParams: ComposePageParams | undefined = undefined;
  @Local visualSettings: VisualThemeStore = visualThemeStore;
  @Local themeSettings: ThemeModeStore = themeModeStore;
  @Local vm: ComposeVM = new ComposeVM();
  @Local quickOptions: ComposeOptionsVM = new ComposeOptionsVM();
  @Local previewUrls: string[] = [];
  @Local previewIndex: number = 0;
  @Local statusBarH: number = STATUS_BAR_FALLBACK_VP;
  @Local topChromeH: number = STATUS_BAR_FALLBACK_VP + TOP_BAR_HEIGHT + 20;
  @Local editorContentW: number = 320;
  @Local sheet: boolean = false;
  @Local sheetKind: string = '';
  @Local optionDraft: ComposeDraft = new ComposeDraft();
  @Local emojiPicker: EmojiPickerVM = new EmojiPickerVM();
  @Local emojiOpen: boolean = false;
  @Local emojiManaging: boolean = false;
  @Local emojiTab: number = 0;
  @Local keyboardVp: number = 0;
  @Local lastKeyboardVp: number = 0;
  @Local emojiAwaitKeyboard: boolean = false;
  @Local draggingMediaIndex: number = -1;
  @Local safeBottomVp: number = AppTheme.BAR_SAFE_H;
  @Local draftBannerVisible: boolean = false;
  @Local draftOriginForum: string = '';
  private draftOriginForumId: number = 0;
  private draftOriginForumAvatar: string = '';
  private initialRouteForum: string = '';
  private keyboardWin: window.Window | undefined = undefined;
  private keyboardAreaCb: ((data: window.AvoidAreaOptions) => void) | undefined = undefined;
  private keyboardWatchSeq: number = 0;
  private keyboardWaitTimer: number = -1;
  private emojiDialogId: number = 0;
  private emojiDialogSeq: number = 0;
  private emojiDialogOpening: boolean = false;
  @Local screenWvp: number = 360;
  private bodyController: RichEditorController = new RichEditorController();
  private rebuildingBody: boolean = false;
  private bodyReady: boolean = false;
  private closing: boolean = false;
  private draftSaveTimer: number = -1;
  private discardingDraft: boolean = false;
  private publishedOk: boolean = false;
  private draftLoadSeq: number = 0;
  private previousKeyboardMode: PageKeyboardAvoidMode | undefined = undefined;

  private hostContext(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  private buildDraftSnapshot(): SavedComposeSnapshot {
    const src: ComposeDraft = this.vm.draft;
    const tab: SavedComposeTab = new SavedComposeTab();
    tab.title = src.title;
    tab.body = src.body;
    tab.forum = src.forum;
    tab.forumId = src.forumId;
    tab.forumAvatar = src.forumAvatar;
    tab.tabId = src.tabId;
    tab.tabName = src.tabName;
    tab.topic = src.topic;
    tab.topicId = src.topicId;
    tab.visibility = src.visibility;
    tab.declaration = src.declaration;
    tab.media = src.media.slice();
    return buildSingleComposeSnapshot(tab);
  }

  private scheduleDraftSave(): void {
    if (this.discardingDraft || this.publishedOk) { return; }
    if (this.draftSaveTimer >= 0) { clearTimeout(this.draftSaveTimer); }
    this.draftSaveTimer = setTimeout((): void => {
      this.draftSaveTimer = -1;
      if (this.discardingDraft || this.publishedOk) { return; }
      this.syncBody();
      const snap: SavedComposeSnapshot = this.buildDraftSnapshot();
      void saveComposeDraft(this.hostContext(), authSession.forumCacheSessionKey(), snap);
    }, 800);
  }

  private clearDraftTimer(): void {
    if (this.draftSaveTimer >= 0) { clearTimeout(this.draftSaveTimer); this.draftSaveTimer = -1; }
  }

  private async restorePersistedDraft(context: common.UIAbilityContext, hasRouteForum: boolean): Promise<void> {
    const seq: number = ++this.draftLoadSeq;
    const saved: SavedComposeSnapshot | undefined =
      await loadComposeDraft(context, authSession.forumCacheSessionKey());
    if (seq !== this.draftLoadSeq || saved === undefined || !hasSavedComposeContent(saved)) { return; }
    const primary: SavedComposeTab | undefined = pickPrimaryComposeTab(saved);
    if (primary === undefined) { return; }
    if (this.vm.hasUserEdits(this.initialRouteForum)) { return; }

    const routeForumName: string = hasRouteForum ? (this.routeParams?.forumName ?? '').trim() : '';
    const routeForumId: number = hasRouteForum ? (this.routeParams?.forumId ?? 0) : 0;
    const routeForumAvatar: string = hasRouteForum ? (this.routeParams?.forumAvatar ?? '') : '';
    const routeTabs: ForumTab[] | undefined = hasRouteForum ? this.routeParams?.tabs : undefined;

    const dst: ComposeDraft = this.vm.draft;
    dst.title = primary.title;
    dst.body = primary.body;
    dst.topic = primary.topic;
    dst.topicId = primary.topicId;
    dst.visibility = primary.visibility;
    dst.declaration = primary.declaration;
    dst.media = primary.media.slice();
    this.vm.resetMediaUploadStates();

    const savedForum: string = primary.forum.trim();
    if (hasRouteForum && routeForumName.length > 0) {
      if (savedForum.length > 0 && savedForum !== routeForumName) {
        this.draftOriginForum = savedForum;
        this.draftOriginForumId = primary.forumId;
        this.draftOriginForumAvatar = primary.forumAvatar;
      } else if (savedForum === routeForumName) {
        dst.tabId = primary.tabId;
        dst.tabName = primary.tabName;
      }
      if (dst.forum !== routeForumName) {
        void this.vm.selectForum(context, routeForumName, routeForumId, routeForumAvatar, routeTabs);
      } else {
        this.vm.syncSections(context);
      }
    } else if (savedForum.length > 0) {
      dst.forum = savedForum;
      dst.forumId = primary.forumId;
      dst.forumAvatar = primary.forumAvatar;
      dst.tabId = primary.tabId;
      dst.tabName = primary.tabName;
      this.vm.syncSections(context);
    }

    if (this.bodyReady) {
      this.restoreBody();
    }
    this.draftBannerVisible = true;
  }

  private clearRestoredDraft(): void {
    if (this.vm.publishing) { return; }
    this.clearDraftTimer();
    this.draftBannerVisible = false;
    this.draftOriginForum = '';
    this.draftOriginForumId = 0;
    this.draftOriginForumAvatar = '';
    const keepForum: boolean = this.initialRouteForum.length > 0;
    this.vm.resetDraft(keepForum);
    if (this.bodyReady) {
      this.restoreBody();
    }
    void clearComposeDraft(this.hostContext(), authSession.forumCacheSessionKey());
    try { this.getUIContext().getPromptAction().showToast({ message: '已清空草稿', duration: 1400 }); } catch (_) {}
  }

  private switchToDraftOriginForum(): void {
    const origin: string = this.draftOriginForum.trim();
    if (origin.length === 0 || this.vm.publishing) { return; }
    void this.vm.selectForum(this.hostContext(), origin, this.draftOriginForumId, this.draftOriginForumAvatar);
    this.draftOriginForum = '';
    this.draftOriginForumId = 0;
    this.draftOriginForumAvatar = '';
    this.scheduleDraftSave();
  }

  aboutToAppear(): void {
    this.useEditorKeyboardMode();
    this.trackKeyboard();
    const context: common.UIAbilityContext = this.hostContext();
    readStatusBarVp(context)
      .then((height: number): void => {
        this.statusBarH = height;
        if (this.topChromeH < height + TOP_BAR_HEIGHT + 16) {
          this.topChromeH = height + TOP_BAR_HEIGHT + 20;
        }
      }).catch((): void => {});
    void this.quickOptions.loadForums(context);
    const routeName: string = (this.routeParams?.forumName ?? '').trim();
    const hasRouteForum: boolean = this.routeParams !== undefined && routeName.length > 0;
    this.initialRouteForum = hasRouteForum ? routeName : '';
    if (hasRouteForum && this.routeParams !== undefined) {
      void this.vm.selectForum(context, routeName, this.routeParams.forumId ?? 0,
        this.routeParams.forumAvatar ?? '', this.routeParams.tabs);
    }
    void this.restorePersistedDraft(context, hasRouteForum);
  }

  aboutToDisappear(): void {
    ++this.draftLoadSeq;
    this.clearDraftTimer();
    if (!this.discardingDraft && !this.publishedOk) {
      this.syncBody();
      const snap: SavedComposeSnapshot = this.buildDraftSnapshot();
      if (hasSavedComposeContent(snap)) {
        void saveComposeDraft(this.hostContext(), authSession.forumCacheSessionKey(), snap);
      }
    }
    this.stopKeyboardTracking();
    this.quickOptions.dispose();
    this.vm.dispose();
    this.restoreKeyboardMode();
  }

  private trackKeyboard(): void {
    if (this.keyboardWin !== undefined) { return; }
    const seq: number = ++this.keyboardWatchSeq;
    window.getLastWindow(this.getUIContext().getHostContext() as common.UIAbilityContext).then((win: window.Window): void => {
      if (seq !== this.keyboardWatchSeq) { return; }
      this.keyboardWin = win;
      const ui = this.getUIContext();
      this.screenWvp = ui.px2vp(win.getWindowProperties().windowRect.width);
      this.safeBottomVp = ui.px2vp(win.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR).bottomRect.height);
      this.updateKeyboard(ui.px2vp(win.getWindowAvoidArea(window.AvoidAreaType.TYPE_KEYBOARD).bottomRect.height));
      this.keyboardAreaCb = (data: window.AvoidAreaOptions): void => {
        if (data.type === window.AvoidAreaType.TYPE_KEYBOARD) {
          this.updateKeyboard(ui.px2vp(data.area.bottomRect.height));
        }
      };
      win.on('avoidAreaChange', this.keyboardAreaCb);
    }).catch((): void => {});
  }

  private updateKeyboard(height: number): void {
    this.keyboardVp = Math.max(0, height);
    if (this.keyboardVp > 0) {
      this.lastKeyboardVp = this.keyboardVp;
      if (this.emojiOpen) { this.awaitEmojiKeyboard(); }
      if (this.emojiAwaitKeyboard) {
        this.emojiAwaitKeyboard = false;
        this.clearKeyboardWait();
      }
    }
  }

  private clearKeyboardWait(): void {
    if (this.keyboardWaitTimer >= 0) { clearTimeout(this.keyboardWaitTimer); this.keyboardWaitTimer = -1; }
  }

  private stopKeyboardTracking(): void {
    ++this.keyboardWatchSeq;
    this.clearKeyboardWait();
    this.closeEmojiPanelDialog();
    if (this.keyboardWin !== undefined && this.keyboardAreaCb !== undefined) {
      this.keyboardWin.off('avoidAreaChange', this.keyboardAreaCb);
    }
    this.keyboardWin = undefined;
    this.keyboardAreaCb = undefined;
    this.emojiAwaitKeyboard = false;
    this.emojiOpen = false;
    this.keyboardVp = 0;
  }

  private emojiPanelHeight(): number {
    return emojiPanelHeight(this.lastKeyboardVp);
  }

  private inputPanelHeight(): number {
    return this.emojiOpen || this.emojiAwaitKeyboard ? this.emojiPanelHeight() : this.keyboardVp;
  }

  private awaitEmojiKeyboard(): void {
    if (!this.emojiOpen) { return; }
    this.emojiAwaitKeyboard = true;
    this.emojiOpen = false;
    this.closeEmojiPanelDialog();
    this.clearKeyboardWait();
    this.keyboardWaitTimer = setTimeout((): void => {
      this.keyboardWaitTimer = -1;
      this.animateEmojiLayout((): void => { this.emojiAwaitKeyboard = false; });
    }, 1200);
  }

  /** 仅由表情开关引起的布局变化补间；系统键盘高度回调直接跟随系统。 */
  private animateEmojiLayout(action: () => void): void {
    motionConfig.animate(this.getUIContext(), motionConfig.standardParam(), action);
  }

  private collapseEmoji(): void {
    this.clearKeyboardWait();
    this.closeEmojiPanelDialog();
    this.animateEmojiLayout((): void => { this.emojiOpen = false; this.emojiAwaitKeyboard = false; });
  }

  private dismissInput(): void {
    this.collapseEmoji();
    this.bodyController.stopEditing();
    this.getUIContext().getFocusController().clearFocus();
  }

  private openEmojiPanelDialog(): void {
    if (this.emojiDialogId !== 0 || this.emojiDialogOpening || !this.emojiOpen) { return; }
    this.emojiDialogOpening = true;
    const seq: number = ++this.emojiDialogSeq;
    const prompt = this.getUIContext().getPromptAction();
    prompt.openCustomDialog(emojiPanelDialogOptions((): void => { this.EmojiPanel(); },
      this.screenWvp, this.emojiPanelHeight(),
      (): void => { if (this.emojiDialogSeq === seq) { this.collapseEmoji(); } },
      (): void => {
        if (this.emojiDialogSeq === seq) {
          this.emojiDialogId = 0; this.emojiDialogOpening = false;
          this.collapseEmoji();
        }
      })).then((id: number): void => {
      if (this.emojiDialogSeq !== seq || !this.emojiOpen) {
        prompt.closeCustomDialog(id); return;
      }
      this.emojiDialogId = id; this.emojiDialogOpening = false;
    }).catch((): void => {
      if (this.emojiDialogSeq === seq) { this.emojiDialogOpening = false; this.collapseEmoji(); }
    });
  }

  private closeEmojiPanelDialog(): void {
    ++this.emojiDialogSeq;
    this.emojiDialogOpening = false;
    const id: number = this.emojiDialogId;
    this.emojiDialogId = 0;
    if (id !== 0) {
      try { this.getUIContext().getPromptAction().closeCustomDialog(id); } catch (_) { /* 已被系统回收。 */ }
    }
  }

  private useEditorKeyboardMode(): void {
    if (this.previousKeyboardMode !== undefined) { return; }
    const ui = this.getUIContext();
    this.previousKeyboardMode = ui.getKeyboardAvoidMode();
    // 与详情页固定输入卡片相同：系统不移动页面，由固定层统一安排键盘/表情占位。
    ui.setKeyboardAvoidMode(PageKeyboardAvoidMode.NONE);
  }

  private restoreKeyboardMode(): void {
    if (this.previousKeyboardMode === undefined) { return; }
    this.getUIContext().setKeyboardAvoidMode(this.previousKeyboardMode);
    this.previousKeyboardMode = undefined;
  }

  private close(): void {
    if (this.closing) { return; }
    if (this.vm.publishing) {
      try { this.getUIContext().getPromptAction().showToast({ message: '正在发布中，请稍候' }); } catch (_) {}
      return;
    }
    this.syncBody();
    if (!this.vm.hasContent(this.initialRouteForum)) {
      NavigationService.back();
      return;
    }
    this.closing = true;
    this.getUIContext().getPromptAction().showDialog({
      title: '保留草稿？',
      message: '你可以保存草稿下次继续编辑，或放弃当前未发布内容。',
      buttons: [
        { text: '继续编辑', color: AppTheme.TEXT_MAIN },
        { text: '放弃', color: AppTheme.DANGER_TEXT },
        { text: '保存草稿', color: AppTheme.ACCENT }
      ]
    }).then((result): void => {
      if (result.index === 1) {
        this.discardingDraft = true;
        this.clearDraftTimer();
        void clearComposeDraft(this.hostContext(), authSession.forumCacheSessionKey());
        NavigationService.back();
      } else if (result.index === 2) {
        this.clearDraftTimer();
        void saveComposeDraft(this.hostContext(), authSession.forumCacheSessionKey(), this.buildDraftSnapshot());
        NavigationService.back();
      }
    }).catch((): void => {}).finally((): void => { this.closing = false; });
  }

  private openOption(kind: string): void {
    if (this.vm.publishing) { return; }
    this.collapseEmoji();
    this.getUIContext().getFocusController().clearFocus();
    this.sheetKind = kind;
    this.optionDraft = this.vm.draft;
    this.sheet = true;
  }

  private syncBody(): void {
    if (!this.bodyReady || this.rebuildingBody) { return; }
    const next: string = readEmojiEditor(this.bodyController, this.emojiPicker.memeTokenTable(),
      new Map<string, string>()).text;
    if (next !== this.vm.draft.body) {
      this.vm.draft.body = next;
      this.vm.clearError();
      this.scheduleDraftSave();
    }
  }

  @Monitor('visualSettings.theme', 'themeSettings.isDark')
  refreshEditorColors(): void {
    if (!this.bodyReady || this.rebuildingBody) { return; }
    this.bodyController.setTypingStyle({ fontSize: 16, fontColor: AppTheme.TEXT_MAIN });
    updateEmojiEditorTextColor(this.bodyController, AppTheme.TEXT_MAIN);
  }

  private restoreBody(): void {
    this.bodyReady = true;
    this.rebuildingBody = true;
    try {
      this.bodyController.setTypingStyle({ fontSize: 16, fontColor: AppTheme.TEXT_MAIN });
      restoreEmojiEditor(this.bodyController, this.vm.draft.body, this.emojiPicker.memeTokenTable(), AppTheme.TEXT_MAIN);
    }
    finally { this.rebuildingBody = false; }
  }

  private toggleEmoji(): void {
    if (this.vm.publishing) { return; }
    this.syncBody();
    if (this.emojiOpen) {
      this.awaitEmojiKeyboard();
      this.getUIContext().getFocusController().activate(true, false);
      try { this.getUIContext().getFocusController().requestFocus('compose-body'); } catch (_) {}
    } else {
      this.clearKeyboardWait();
      this.animateEmojiLayout((): void => { this.emojiAwaitKeyboard = false; this.emojiOpen = true; });
      this.bodyController.stopEditing();
      this.getUIContext().getFocusController().clearFocus();
      this.openEmojiPanelDialog();
    }
  }

  private insertEmoji(url: string): void {
    if (url.length === 0 || this.vm.publishing) { return; }
    const caret: number = this.bodyController.getCaretOffset();
    const options: RichEditorImageSpanOptions = { imageStyle: { size: [22, 22] } };
    if (caret >= 0) { options.offset = caret; }
    this.bodyController.addImageSpan(emojiSrc(url), options);
    this.syncBody();
  }

  private deleteEmoji(): void {
    if (this.vm.publishing) { return; }
    const spans: Array<RichEditorImageSpanResult | RichEditorTextSpanResult> = this.bodyController.getSpans();
    if (spans.length === 0) { return; }
    const caret: number = this.bodyController.getCaretOffset();
    const end: number = caret >= 0 ? caret : spans[spans.length - 1].offsetInSpan[1];
    if (end <= 0) { return; }
    this.bodyController.deleteSpans({ start: end - 1, end: end });
    this.syncBody();
  }

  @Builder
  EmojiPanel() {
    EmojiPickerPanel({ picker: this.emojiPicker, tab: this.emojiTab,
      gridHeight: emojiPanelGridHeight(this.emojiPanelHeight()), safeBottom: this.safeBottomVp,
      onTabChange: (tab: number): void => { this.emojiTab = tab; },
      onManagerChange: (open: boolean): void => { this.emojiManaging = open; },
      onLoad: (): void => { void this.emojiPicker.loadMemePics(this.getUIContext().getHostContext() as common.UIAbilityContext); },
      onRetry: (): void => { void this.emojiPicker.retryMemePics(this.getUIContext().getHostContext() as common.UIAbilityContext); },
      onBuiltin: (code: number): void => { this.insertEmoji(emojiImageUrl(`image_emoticon${code}`)); },
      onMeme: (item: MemePicItem): void => { this.insertEmoji(this.emojiPicker.memeDisplayUrl(item)); },
      onDelete: (): void => { this.deleteEmoji(); } })
  }

  private async pickImages(): Promise<void> {
    if (this.vm.publishing) { return; }
    const beforeCount: number = this.vm.draft.media.length;
    await this.vm.pickMedia();
    if (this.vm.draft.media.length !== beforeCount) {
      this.scheduleDraftSave();
    }
    if (this.vm.error.length > 0) {
      try { this.getUIContext().getPromptAction().showToast({ message: this.vm.error }); } catch (_) {}
    }
  }

  private isPublishReady(): boolean {
    return !this.vm.publishing && this.vm.publishBlocked().length === 0;
  }

  private async startPublish(): Promise<void> {
    if (this.vm.publishing) { return; }
    this.syncBody();
    const blocked: string = this.vm.publishBlocked();
    if (blocked.length > 0) {
      try { this.getUIContext().getPromptAction().showToast({ message: blocked }); } catch (_) {}
      return;
    }
    this.collapseEmoji();
    this.bodyController.stopEditing();
    this.getUIContext().getFocusController().clearFocus();
    const forumName: string = this.vm.draft.forum;
    const outcome: ComposePublishResult =
      await this.vm.publish(this.getUIContext().getHostContext() as common.UIAbilityContext);
    if (!outcome.ok) {
      try { this.getUIContext().getPromptAction().showToast({ message: outcome.message }); } catch (_) {}
      return;
    }
    this.publishedOk = true;
    this.draftBannerVisible = false;
    this.clearDraftTimer();
    void clearComposeDraft(this.hostContext(), authSession.forumCacheSessionKey());
    try { this.getUIContext().getPromptAction().showToast({ message: '发布成功' }); } catch (_) {}
    NavigationService.back();
    if (outcome.tid > 0) {
      NavigationService.openThreadDetail({ tid: outcome.tid, forumName: forumName });
    }
  }

  private forumPillMaxWidth(): number {
    const available: number = this.screenWvp - 32 - TOP_BAR_HEIGHT - PUBLISH_BTN_WIDTH - 24;
    return Math.max(120, Math.min(240, Math.floor(available)));
  }

  private mediaTileSize(): number {
    const width: number = this.editorContentW > 0 ? this.editorContentW : Math.max(240, this.screenWvp - 40);
    return Math.max(76, Math.floor((width - MEDIA_GRID_GAP * 2) / 3));
  }

  private mediaUploadStateAt(index: number): MediaUploadState {
    if (index < 0 || index >= this.vm.mediaUploadStates.length) { return 'idle'; }
    return this.vm.mediaUploadStates[index];
  }

  private openMediaPreview(index: number): void {
    if (this.vm.publishing || this.vm.draft.media.length === 0) { return; }
    this.collapseEmoji();
    this.getUIContext().getFocusController().clearFocus();
    this.previewUrls = this.vm.draft.media.slice();
    this.previewIndex = Math.max(0, Math.min(index, this.previewUrls.length - 1));
  }

  private showSectionHelp(): void {
    this.getUIContext().getPromptAction().showDialog({
      title: '版块分区',
      message: '选择分区后，帖子将归类展示在该吧对应的版块下；非必选，再次点击已选分区可取消。',
      buttons: [{ text: '知道了', color: AppTheme.ACCENT }]
    }).catch((): void => {});
  }

  private handleSelectForum(item: ComposeForumOption): void {
    void this.vm.selectForum(this.hostContext(), item.name, item.id, item.avatar);
    if (item.name.trim() === this.draftOriginForum) {
      this.draftOriginForum = '';
      this.draftOriginForumId = 0;
      this.draftOriginForumAvatar = '';
    }
    this.scheduleDraftSave();
  }

  private titleShortage(): number {
    const trimmed: number = this.vm.draft.title.trim().length;
    return trimmed > 0 && trimmed < TITLE_MIN_LENGTH ? TITLE_MIN_LENGTH - trimmed : 0;
  }

  private hasCustomSettings(): boolean {
    return this.vm.draft.visibility !== '全场景可见' || this.vm.draft.declaration.length > 0;
  }

  private formattedTopic(): string {
    return normalizeTopicName(this.vm.draft.topic);
  }

  private showSectionStrip(): boolean {
    return this.vm.draft.forum.length > 0 &&
      (this.vm.sectionsLoading || this.vm.sectionsError.length > 0 || this.vm.forumSections.length > 0);
  }

  private showQuickForumStrip(): boolean {
    return this.vm.draft.forum.length === 0 && this.quickOptions.quickForums.length > 0;
  }

  @Builder
  PublishAction() {
    Row({ space: 4 }) {
      if (this.vm.publishing) {
        LoadingProgress().width(15).height(15).color(AppTheme.TEXT_SUB)
      }
      Text(this.vm.publishing ? '发布中' : '发布')
        .fontSize(14)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.isPublishReady() ? AppTheme.ON_ACCENT : AppTheme.TEXT_SUB)
        .maxLines(1)
        .maxFontScale(1.2)
    }
    .width(PUBLISH_BTN_WIDTH)
    .height(TOP_BAR_HEIGHT)
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .borderRadius(TOP_BAR_HEIGHT / 2)
    .backgroundColor(this.isPublishReady() ? AppTheme.ACCENT : AppTheme.SURFACE_MUTED)
    .opacity(this.vm.publishing ? 0.72 : 1)
    .enabled(!this.vm.publishing)
    .clickEffect(!this.vm.publishing ? motionConfig.clickEffect(ClickEffectLevel.MIDDLE) : null)
    .id('compose-publish')
    .accessibilityGroup(true)
    .accessibilityText(this.vm.publishing ? '正在发布' : '发布')
    .onClick((): void => { void this.startPublish(); })
  }

  @Builder
  Header() {
    Row({ space: 8 }) {
      GlassCircleButton({
        symbol: $r('sys.symbol.xmark'),
        diameter: TOP_BAR_HEIGHT,
        iconWeight: FontWeight.Regular,
        accessibilityLabel: '关闭发帖页',
        onTap: (): void => { this.close(); }
      })
        .borderRadius(TOP_BAR_HEIGHT / 2)

      Row() {
        ComposeForumPill({
          forumName: this.vm.draft.forum,
          avatarUrl: this.vm.draft.forumAvatar,
          maxWidth: this.forumPillMaxWidth(),
          pillHeight: TOP_BAR_HEIGHT,
          disabled: this.vm.publishing,
          onTap: (): void => { this.openOption('选择的吧'); }
        })
      }
      .layoutWeight(1)
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)

      this.PublishAction()
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: this.statusBarH + 8, bottom: 10 })
  }

  @Builder
  StickyBanners() {
    Column({ space: 8 }) {
      if (this.vm.publishing || this.vm.publishStep.length > 0) {
        Row({ space: 10 }) {
          LoadingProgress().width(16).height(16).color(AppTheme.ACCENT_DARK)
          Text(this.vm.publishStep.length > 0 ? this.vm.publishStep : '正在发布…')
            .fontSize(13).fontWeight(FontWeight.Medium).fontColor(AppTheme.TEXT_MAIN)
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
        }
        .width('100%')
        .padding({ left: 14, right: 14, top: 10, bottom: 10 })
        .borderRadius(14)
        .backgroundColor(AppTheme.ACCENT_LIGHT)
        .id('compose-publish-progress')
      } else if (this.vm.error.length > 0) {
        Row({ space: 10 }) {
          Text(`发布失败：${this.vm.error}`)
            .fontSize(13).fontColor(AppTheme.DANGER_TEXT).layoutWeight(1)
            .maxLines(3).textOverflow({ overflow: TextOverflow.Ellipsis })
          Text('重试')
            .fontSize(13).fontWeight(FontWeight.Medium).fontColor(AppTheme.ACCENT_DARK)
            .padding({ left: 10, right: 10, top: 5, bottom: 5 })
            .borderRadius(12).backgroundColor(AppTheme.CARD)
            .onClick((): void => { void this.startPublish(); })
          SymbolGlyph($r('sys.symbol.xmark')).fontSize(14).maxFontScale(1).fontColor([AppTheme.TEXT_SUB])
            .padding(4)
            .accessibilityText('关闭错误提示')
            .onClick((): void => { this.vm.clearError(); })
        }
        .width('100%')
        .padding({ left: 14, right: 10, top: 10, bottom: 10 })
        .borderRadius(14)
        .backgroundColor(AppTheme.SURFACE_MUTED)
        .alignItems(VerticalAlign.Center)
        .id('compose-publish-error')
      }

      if (this.draftBannerVisible && !this.vm.publishing) {
        Row({ space: 8 }) {
          Text(this.draftOriginForum.length > 0 && this.draftOriginForum !== this.vm.draft.forum
            ? `已恢复草稿（原属 ${this.draftOriginForum}吧）`
            : '已恢复上次草稿')
            .fontSize(12).fontColor(AppTheme.TEXT_SUB).layoutWeight(1)
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          if (this.draftOriginForum.length > 0 && this.draftOriginForum !== this.vm.draft.forum) {
            Text('切回原吧')
              .fontSize(12).fontWeight(FontWeight.Medium).fontColor(AppTheme.ACCENT_DARK)
              .padding({ left: 6, right: 6, top: 3, bottom: 3 })
              .onClick((): void => { this.switchToDraftOriginForum(); })
          }
          Text('清空')
            .fontSize(12).fontWeight(FontWeight.Medium).fontColor(AppTheme.DANGER_TEXT)
            .padding({ left: 6, right: 6, top: 3, bottom: 3 })
            .id('compose-draft-clear')
            .onClick((): void => { this.clearRestoredDraft(); })
          SymbolGlyph($r('sys.symbol.xmark')).fontSize(13).maxFontScale(1).fontColor([AppTheme.TEXT_MUTED])
            .padding(4)
            .accessibilityText('关闭草稿提示')
            .onClick((): void => { this.draftBannerVisible = false; })
        }
        .width('100%')
        .padding({ left: 12, right: 8, top: 8, bottom: 8 })
        .borderRadius(12)
        .backgroundColor(AppTheme.SURFACE_MUTED)
        .alignItems(VerticalAlign.Center)
        .id('compose-draft-banner')
      }
    }
    .width('100%')
    .constraintSize({ maxWidth: windowBreakpoint.wideMaxWidth() })
    .padding({ left: 16, right: 16, bottom: (this.vm.publishing || this.vm.error.length > 0 || this.draftBannerVisible) ? 8 : 0 })
  }

  @Builder
  ContextStrip() {
    if (this.showQuickForumStrip()) {
      Row({ space: 8 }) {
        Text('发到').fontSize(12).fontColor(AppTheme.TEXT_MUTED).flexShrink(0)
        Scroll() {
          Row({ space: 8 }) {
            ForEach(this.quickOptions.quickForums, (item: ComposeForumOption) => {
              Row({ space: 6 }) {
                ForumAvatarImage({
                  url: item.avatar,
                  forumName: item.name,
                  avatarSize: 18,
                  radius: forumAvatarRadius(18),
                  onLoadError: (): void => { void this.quickOptions.retryAvatar(item.name, item.id); }
                })
                Text(item.name).fontSize(13).maxLines(1).fontColor(AppTheme.TEXT_MAIN)
              }
              .padding({ left: 8, right: 10, top: 6, bottom: 6 })
              .borderRadius(14)
              .backgroundColor(AppTheme.SURFACE_MUTED)
              .accessibilityGroup(true)
              .accessibilityText(`快捷选择${item.name}吧`)
              .onClick((): void => { this.handleSelectForum(item); })
            }, (item: ComposeForumOption): string => `${item.name}|${item.avatar}|${item.id}`)
          }
        }
        .layoutWeight(1)
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
      }
      .width('100%')
      .padding({ top: 4, bottom: 10 })
      .alignItems(VerticalAlign.Center)
      .id('compose-quick-forums')
    } else if (this.showSectionStrip()) {
      Row({ space: 8 }) {
        Row({ space: 4 }) {
          Text('分区').fontSize(12).fontColor(AppTheme.TEXT_SUB).maxLines(1)
          SymbolGlyph($r('sys.symbol.info_circle')).fontSize(13).maxFontScale(1).fontColor([AppTheme.TEXT_MUTED])
        }
        .alignItems(VerticalAlign.Center)
        .flexShrink(0)
        .accessibilityGroup(true)
        .accessibilityText('版块分区说明')
        .onClick((): void => { this.showSectionHelp(); })

        if (this.vm.sectionsLoading) {
          Row({ space: 6 }) {
            LoadingProgress().width(14).height(14).color(AppTheme.TEXT_SUB)
            Text('读取版块中…').fontSize(12).fontColor(AppTheme.TEXT_SUB)
          }.layoutWeight(1)
        } else if (this.vm.sectionsError.length > 0) {
          Row({ space: 8 }) {
            Text('版块读取失败').fontSize(12).fontColor(AppTheme.TEXT_SUB)
            Text('重试').fontSize(12).fontWeight(FontWeight.Medium).fontColor(AppTheme.ACCENT_DARK)
              .padding({ left: 4, right: 4, top: 2, bottom: 2 })
              .onClick((): void => { void this.vm.retryForumSections(this.hostContext()); })
          }.layoutWeight(1)
        } else {
          Scroll() {
            Row({ space: 8 }) {
              ForEach(this.vm.forumSections, (tab: ForumTab) => {
                Text(tab.name)
                  .fontSize(12)
                  .maxLines(1)
                  .fontWeight(this.vm.draft.tabId === tab.id ? FontWeight.Medium : FontWeight.Normal)
                  .fontColor(this.vm.draft.tabId === tab.id ? AppTheme.ACCENT_DARK : AppTheme.TEXT_SUB)
                  .padding({ left: 11, right: 11, top: 5, bottom: 5 })
                  .borderRadius(13)
                  .backgroundColor(this.vm.draft.tabId === tab.id ? AppTheme.ACCENT_LIGHT : AppTheme.SURFACE_MUTED)
                  .id(`compose-section-${tab.id}`)
                  .accessibilityText(`版块分区，${tab.name}`)
                  .accessibilitySelected(this.vm.draft.tabId === tab.id)
                  .onClick((): void => {
                    this.vm.toggleSection(tab);
                    this.scheduleDraftSave();
                  })
              }, (tab: ForumTab): string => `${tab.id}|${tab.name}`)
            }
          }
          .layoutWeight(1)
          .scrollable(ScrollDirection.Horizontal)
          .scrollBar(BarState.Off)
        }
      }
      .width('100%')
      .padding({ top: 4, bottom: 10 })
      .alignItems(VerticalAlign.Center)
      .id('compose-section-row')
    }
  }

  @Builder
  MediaUploadOverlay(state: MediaUploadState) {
    if (state === 'pending') {
      Column() {
        Text('等待中').fontSize(11).fontColor(Color.White).fontWeight(FontWeight.Medium)
      }
      .width('100%').height('100%')
      .justifyContent(FlexAlign.Center).alignItems(HorizontalAlign.Center)
      .backgroundColor('#66000000')
    } else if (state === 'uploading') {
      Column({ space: 4 }) {
        LoadingProgress().width(20).height(20).color(Color.White)
        Text('上传中').fontSize(11).fontColor(Color.White).fontWeight(FontWeight.Medium)
      }
      .width('100%').height('100%')
      .justifyContent(FlexAlign.Center).alignItems(HorizontalAlign.Center)
      .backgroundColor('#78000000')
    } else if (state === 'failed') {
      Column() {
        Text('上传失败').fontSize(11).fontColor(Color.White).fontWeight(FontWeight.Medium)
      }
      .width('100%').height('100%')
      .justifyContent(FlexAlign.Center).alignItems(HorizontalAlign.Center)
      .backgroundColor('#99B3261E')
    } else if (state === 'done') {
      Row() {
        SymbolGlyph($r('sys.symbol.checkmark_circle_fill')).fontSize(18).maxFontScale(1).fontColor([AppTheme.JADE])
      }
      .padding(4)
      .borderRadius(12)
      .backgroundColor('#CCFFFFFF')
      .margin({ top: 6, right: 6 })
    }
  }

  @Builder
  MediaGrid() {
    if (this.vm.draft.media.length > 0) {
      Flex({
        wrap: FlexWrap.Wrap,
        space: { main: LengthMetrics.vp(MEDIA_GRID_GAP), cross: LengthMetrics.vp(MEDIA_GRID_GAP) }
      }) {
        ForEach(this.vm.draft.media, (uri: string, index: number) => {
          Stack({ alignContent: Alignment.TopEnd }) {
            Image(uri)
              .width(this.mediaTileSize())
              .height(this.mediaTileSize())
              .objectFit(ImageFit.Cover)
              .accessibilityText(`查看第${index + 1}张图片，长按可拖动调整顺序`)
              .onClick((): void => { this.openMediaPreview(index); })

            if (this.vm.draft.media.length > 1 && this.mediaUploadStateAt(index) === 'idle') {
              Text(`${index + 1}`)
                .fontSize(10)
                .fontWeight(FontWeight.Medium)
                .fontColor(Color.White)
                .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                .borderRadius(9)
                .backgroundColor('#80000000')
                .position({ x: 6, y: this.mediaTileSize() - 22 })
                .hitTestBehavior(HitTestMode.None)
            }

            if (this.mediaUploadStateAt(index) !== 'idle') {
              this.MediaUploadOverlay(this.mediaUploadStateAt(index))
            }

            if (!this.vm.publishing) {
              Row() { CloseIcon({ iconSize: 11 }).width(11).height(11) }
                .width(22).height(22).margin({ top: 5, right: 5 })
                .justifyContent(FlexAlign.Center).alignItems(VerticalAlign.Center)
                .backgroundColor(AppTheme.CARD).opacity(0.92).borderRadius(11)
                .accessibilityText(`移除第${index + 1}张图片`)
                .onClick((): void => {
                  this.vm.removeMedia(uri);
                  this.scheduleDraftSave();
                })
            }
          }
          .width(this.mediaTileSize())
          .height(this.mediaTileSize())
          .borderRadius(12)
          .clip(true)
          .opacity(this.draggingMediaIndex === index ? 0.55 : 1)
          .draggable(!this.vm.publishing && this.vm.draft.media.length > 1)
          .onDragStart((): void => {
            this.draggingMediaIndex = index;
          })
          .onDrop((): void => {
            const from: number = this.draggingMediaIndex;
            this.draggingMediaIndex = -1;
            if (from >= 0 && from !== index) {
              this.vm.moveMedia(from, index);
              this.scheduleDraftSave();
            }
          })
          .onDragEnd((): void => {
            this.draggingMediaIndex = -1;
          })
        }, (uri: string): string => uri)

        if (this.vm.draft.media.length < MAX_MEDIA_COUNT && !this.vm.publishing) {
          Column({ space: 6 }) {
            SymbolGlyph($r('sys.symbol.plus'))
              .fontSize(26).maxFontScale(1).fontWeight(FontWeight.Lighter).fontColor([AppTheme.TEXT_SUB])
            Text(this.vm.picking ? '选择中…' : `${this.vm.draft.media.length}/${MAX_MEDIA_COUNT}`)
              .fontSize(12).fontColor(AppTheme.TEXT_SUB)
          }
          .width(this.mediaTileSize())
          .height(this.mediaTileSize())
          .justifyContent(FlexAlign.Center)
          .backgroundColor(AppTheme.SURFACE_MUTED)
          .borderRadius(12)
          .enabled(!this.vm.picking)
          .opacity(this.vm.picking ? 0.5 : 1)
          .id('compose-add-media')
          .accessibilityGroup(true)
          .accessibilityText(`添加图片，已选${this.vm.draft.media.length}张，最多${MAX_MEDIA_COUNT}张`)
          .onClick((): void => { void this.pickImages(); })
        }
      }
      .width('100%')
      .padding({ top: 10, bottom: 14 })
      .id('compose-media-grid')
    }
  }

  @Builder
  MetaChipsRow() {
    Flex({
      wrap: FlexWrap.Wrap,
      space: { main: LengthMetrics.vp(8), cross: LengthMetrics.vp(8) }
    }) {
      // 话题胶囊：已选时高亮并附带一键清除 ×
      Row({ space: 5 }) {
        SymbolGlyph($r('sys.symbol.hash'))
          .fontSize(13).maxFontScale(1)
          .fontColor([this.formattedTopic().length > 0 ? AppTheme.ACCENT_DARK : AppTheme.TEXT_SUB])
          .accessibilityLevel('no')
        Text(this.formattedTopic().length > 0 ? this.formattedTopic() : '添加话题')
          .fontSize(13).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          .constraintSize({ maxWidth: 160 })
          .fontWeight(this.formattedTopic().length > 0 ? FontWeight.Medium : FontWeight.Normal)
          .fontColor(this.formattedTopic().length > 0 ? AppTheme.ACCENT_DARK : AppTheme.TEXT_SUB)
        if (this.formattedTopic().length > 0 && !this.vm.publishing) {
          SymbolGlyph($r('sys.symbol.xmark'))
            .fontSize(11).maxFontScale(1).fontColor([AppTheme.ACCENT_DARK])
            .padding({ left: 2, right: 2 })
            .accessibilityText('清除已选话题')
            .onClick((): void => {
              this.vm.clearTopic();
              this.scheduleDraftSave();
            })
        }
      }
      .padding({ left: 10, right: this.formattedTopic().length > 0 ? 8 : 11, top: 6, bottom: 6 })
      .borderRadius(15)
      .backgroundColor(this.formattedTopic().length > 0 ? AppTheme.ACCENT_LIGHT : AppTheme.SURFACE_MUTED)
      .alignItems(VerticalAlign.Center)
      .id('compose-chip-topic')
      .accessibilityText(this.formattedTopic().length > 0 ? `话题，${this.formattedTopic()}` : '添加话题')
      .onClick((): void => { this.openOption('添加话题'); })

      // 展示范围胶囊
      Row({ space: 5 }) {
        SymbolGlyph($r('sys.symbol.eye'))
          .fontSize(13).maxFontScale(1)
          .fontColor([this.vm.draft.visibility !== '全场景可见' ? AppTheme.ACCENT_DARK : AppTheme.TEXT_SUB])
          .accessibilityLevel('no')
        Text(this.vm.draft.visibility)
          .fontSize(13).maxLines(1)
          .fontWeight(this.vm.draft.visibility !== '全场景可见' ? FontWeight.Medium : FontWeight.Normal)
          .fontColor(this.vm.draft.visibility !== '全场景可见' ? AppTheme.ACCENT_DARK : AppTheme.TEXT_SUB)
      }
      .padding({ left: 10, right: 11, top: 6, bottom: 6 })
      .borderRadius(15)
      .backgroundColor(this.vm.draft.visibility !== '全场景可见' ? AppTheme.ACCENT_LIGHT : AppTheme.SURFACE_MUTED)
      .alignItems(VerticalAlign.Center)
      .id('compose-chip-visibility')
      .accessibilityGroup(true)
      .accessibilityText(`展示范围，${this.vm.draft.visibility}`)
      .onClick((): void => { this.openOption('设置展示范围'); })

      // 内容声明胶囊
      Row({ space: 5 }) {
        SymbolGlyph($r('sys.symbol.info_circle'))
          .fontSize(13).maxFontScale(1)
          .fontColor([this.vm.draft.declaration.length > 0 ? AppTheme.ACCENT_DARK : AppTheme.TEXT_SUB])
          .accessibilityLevel('no')
        Text(this.vm.draft.declaration.length > 0 ? this.vm.draft.declaration : '内容声明')
          .fontSize(13).maxLines(1)
          .fontWeight(this.vm.draft.declaration.length > 0 ? FontWeight.Medium : FontWeight.Normal)
          .fontColor(this.vm.draft.declaration.length > 0 ? AppTheme.ACCENT_DARK : AppTheme.TEXT_SUB)
      }
      .padding({ left: 10, right: 11, top: 6, bottom: 6 })
      .borderRadius(15)
      .backgroundColor(this.vm.draft.declaration.length > 0 ? AppTheme.ACCENT_LIGHT : AppTheme.SURFACE_MUTED)
      .alignItems(VerticalAlign.Center)
      .id('compose-chip-declaration')
      .accessibilityGroup(true)
      .accessibilityText(`内容声明，${this.vm.draft.declaration || '未设置'}`)
      .onClick((): void => { this.openOption('内容声明'); })
    }
    .width('100%')
    .padding({ top: 10, bottom: 12 })
    .id('compose-meta-chips')
  }

  @Builder
  Editor() {
    Column() {
      this.ContextStrip()

      // 沉浸式标题行：无多余表单栏头，右侧轻量显示字数与不足提醒
      Row({ space: 8 }) {
        TextInput({
          text: this.vm.draft.title,
          placeholder: `填写标题（${TITLE_MIN_LENGTH}–${TITLE_MAX_LENGTH}字）`
        })
          .id('compose-title')
          .layoutWeight(1)
          .height(50)
          .fontSize(19)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppTheme.TEXT_MAIN)
          .placeholderColor(AppTheme.TEXT_MUTED)
          .maxLength(TITLE_MAX_LENGTH)
          .caretColor(AppTheme.ACCENT)
          .selectedBackgroundColor(AppTheme.SELECTION_BACKGROUND)
          .accessibilityText(`标题，${TITLE_MIN_LENGTH}至${TITLE_MAX_LENGTH}个字`)
          .backgroundColor(Color.Transparent)
          .padding(0)
          .onFocus((): void => { this.awaitEmojiKeyboard(); })
          .onChange((value: string): void => {
            this.vm.draft.title = value;
            this.vm.clearError();
            this.scheduleDraftSave();
          })

        if (this.vm.draft.title.trim().length > 0) {
          Text(this.titleShortage() > 0
            ? `还差 ${this.titleShortage()} 字`
            : `${this.vm.draft.title.length}/${TITLE_MAX_LENGTH}`)
            .fontSize(12)
            .fontColor(this.titleShortage() > 0 ? AppTheme.DANGER_TEXT : AppTheme.TEXT_MUTED)
            .flexShrink(0)
            .id('compose-title-count')
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      .border({ width: { bottom: 0.5 }, color: AppTheme.DIVIDER })

      // 沉浸式正文编辑区
      RichEditor({ controller: this.bodyController })
        .caretColor(AppTheme.ACCENT)
        .selectedBackgroundColor(AppTheme.SELECTION_BACKGROUND)
        .id('compose-body')
        .width('100%')
        .constraintSize({ minHeight: 164 })
        .maxLength(20000)
        .placeholder('分享你的想法…', { font: { size: 16 }, fontColor: AppTheme.TEXT_MUTED })
        .backgroundColor(Color.Transparent)
        .padding({ top: 14, left: 0, right: 0, bottom: 8 })
        .accessibilityText('正文')
        .focusBox({ strokeWidth: LengthMetrics.vp(0) })
        .onReady((): void => { this.restoreBody(); })
        .onDisAppear((): void => { this.bodyReady = false; })
        .onDidChange((): void => { this.syncBody(); })
        .onFocus((): void => { this.awaitEmojiKeyboard(); })

      if (this.vm.draft.body.trim().length > 0) {
        Row() {
          Blank()
          Text(`${this.vm.draft.body.trim().length} 字`).fontSize(11).fontColor(AppTheme.TEXT_MUTED)
        }.width('100%').padding({ bottom: 4 })
      }

      this.MediaGrid()
      this.MetaChipsRow()
    }
    .width('100%')
    .constraintSize({ maxWidth: windowBreakpoint.wideMaxWidth() })
    .padding({ left: 20, right: 20 })
    .enabled(!this.vm.publishing)
    .opacity(this.vm.publishing ? 0.78 : 1)
    .onAreaChange((_old: Area, area: Area): void => {
      const inner: number = Math.floor(Number(area.width) - 40);
      if (inner > 120 && Math.abs(inner - this.editorContentW) >= 2) {
        this.editorContentW = inner;
      }
    })
  }

  @Builder
  ToolButton(symbol: Resource, label: string, highlighted: boolean, badge: string, action: () => void) {
    Row({ space: 3 }) {
      SymbolGlyph(symbol)
        .fontSize(22).maxFontScale(1)
        .fontColor([highlighted ? AppTheme.ACCENT_DARK : AppTheme.TEXT_MAIN])
      if (badge.length > 0) {
        Text(badge)
          .fontSize(11).fontWeight(FontWeight.Medium)
          .fontColor(highlighted ? AppTheme.ACCENT_DARK : AppTheme.TEXT_SUB)
          .maxLines(1)
      }
    }
    .layoutWeight(1)
    .height(AppTheme.BAR_CONTENT_H)
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .enabled(!this.vm.publishing)
    .opacity(this.vm.publishing ? 0.45 : 1)
    .accessibilityGroup(true)
    .accessibilityText(badge.length > 0 ? `${label}，${badge}` : label)
    .onClick(action)
  }

  @Builder
  Tools() {
    Row() {
      this.ToolButton(
        $r('sys.symbol.picture'),
        '图片',
        this.vm.draft.media.length > 0,
        this.vm.draft.media.length > 0 ? `${this.vm.draft.media.length}/${MAX_MEDIA_COUNT}` : '',
        (): void => { void this.pickImages(); }
      )
      this.ToolButton(
        this.emojiOpen ? $r('sys.symbol.keyboard') : $r('sys.symbol.face_smiling'),
        this.emojiOpen ? '键盘' : '表情',
        this.emojiOpen,
        '',
        (): void => { this.toggleEmoji(); }
      )
      this.ToolButton(
        $r('sys.symbol.hash'),
        '添加话题',
        this.formattedTopic().length > 0,
        '',
        (): void => { this.openOption('添加话题'); }
      )
      this.ToolButton(
        $r('sys.symbol.gearshape'),
        '帖子设置',
        this.hasCustomSettings(),
        '',
        (): void => { this.openOption('帖子设置'); }
      )
      if (this.keyboardVp > 0 || this.emojiOpen) {
        this.ToolButton(
          $r('sys.symbol.chevron_down'),
          '收起键盘',
          false,
          '',
          (): void => { this.dismissInput(); }
        )
      }
    }
    .id('compose-tools')
    .width('100%')
    .height('100%')
    .padding({ left: 8, right: 8 })
  }

  @Builder
  SheetContent() {
    ComposeOptionSheet({
      kind: this.sheetKind,
      draft: this.optionDraft,
      sharedVm: this.quickOptions,
      onSelectForum: (item: ComposeForumOption): void => { this.handleSelectForum(item); },
      onDraftChanged: (): void => { this.vm.clearError(); this.scheduleDraftSave(); },
      onClose: (): void => { this.sheet = false; this.vm.clearError(); }
    })
  }

  private sheetHeightValue(): SheetSize | number {
    if (this.sheetKind === '设置展示范围') { return 220; }
    if (this.sheetKind === '内容声明') { return 240; }
    if (this.sheetKind === '帖子设置') { return 440; }
    return SheetSize.LARGE;
  }

  build() {
    HdsNavDestination() {
      Stack({ alignContent: Alignment.TopStart }) {
        Scroll() {
          Column() {
            this.Editor()
            // 内容保留在原生面板背后供材质取样；末尾占位仍让最后一项能滚到工具栏上方。
            Column().width('100%').height(this.inputPanelHeight() + AppTheme.BAR_TOTAL_H)
              .id('compose-tools-occlusion').accessibilityLevel('no').hitTestBehavior(HitTestMode.None)
          }.width('100%').padding({ top: this.topChromeH })
        }
        .id('compose-editor-scroll')
        .width('100%')
        .height('100%')
        .scrollBar(BarState.Off)
        .align(Alignment.TopStart)

        // 顶部固定区：顶栏 + 吸顶进度/错误/草稿提示条
        Column() {
          this.Header()
          this.StickyBanners()
        }
        .width('100%')
        .alignItems(HorizontalAlign.Center)
        .id('compose-top-dock')
        .onAreaChange((_old: Area, area: Area): void => {
          const h: number = Math.ceil(Number(area.height));
          if (h > 0 && Math.abs(h - this.topChromeH) >= 1) {
            this.topChromeH = h;
          }
        })

        // 底部悬浮工具栏
        Stack({ alignContent: Alignment.Bottom }) {
          Column() {
            ComposeMaterialBar({ barHeight: AppTheme.BAR_CONTENT_H, content: (): void => { this.Tools(); } })
              .padding({ left: 16, right: 16 })
              .margin({ bottom: AppTheme.BAR_SAFE_H + this.inputPanelHeight() })
          }.width('100%')
        }
        .width('100%')
        .height('100%')
        .hitTestBehavior(HitTestMode.Transparent)

        if (this.previewUrls.length > 0) {
          ImageViewer({
            imageUrls: this.previewUrls,
            initialIndex: this.previewIndex,
            onClose: (): void => { this.previewUrls = []; this.previewIndex = 0; }
          })
            .zIndex(100)
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(AppTheme.CARD)
      .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.TOP, LayoutSafeAreaEdge.BOTTOM])
      .bindSheet($$this.sheet, this.SheetContent(), {
        preferType: windowBreakpoint.sheetType(),
        height: windowBreakpoint.sheetHeight(this.sheetHeightValue()),
        showClose: false,
        dragBar: false,
        backgroundColor: AppTheme.CARD
      })
    }
    .hideTitleBar(true)
    .systemBarStyle(
      { statusBarContentColor: AppTheme.statusBarColor(this.previewUrls.length > 0 || themeModeStore.isDark) },
      { statusBarContentColor: AppTheme.statusBarColor(this.previewUrls.length > 0 || themeModeStore.isDark) }
    )
    .onShown((): void => { this.useEditorKeyboardMode(); this.trackKeyboard(); })
    .onHidden((reason: VisibilityChangeReason): void => {
      // 收藏管理覆盖当前编辑页，保留源面板以便返回；真实离场仍释放监听。
      if (reason === VisibilityChangeReason.CONTENT_COVER && this.emojiManaging) { return; }
      this.stopKeyboardTracking(); this.restoreKeyboardMode();
    })
    .onBackPressed((): boolean => {
      if (this.previewUrls.length > 0) {
        this.previewUrls = []; this.previewIndex = 0; return true;
      }
      if (this.emojiOpen || this.emojiAwaitKeyboard) {
        this.collapseEmoji(); return true;
      }
      this.close(); return true;
    })
  }
}
