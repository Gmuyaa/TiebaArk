/** 页面级帖子/评论官方沉浸材质动作面板与自由选词半模态（单 Sheet 承载，零列表重复挂载）。 */

import { common } from '@kit.AbilityKit';
import { pasteboard } from '@kit.BasicServicesKit';
import { AuthSession, authSession } from '../auth/AuthSession';
import { haptics } from '../common/appearance/Haptics';
import { windowBreakpoint } from '../common/appearance/WindowBreakpointStore';
import { MaterialSlot } from '../common/material/MaterialConfig';
import { materialManager } from '../common/material/MaterialManager';
import {
  CommentTarget, commentLink, commentPreviewSummary, commentShareLink, commentText
} from '../model/CommentAction';
import {
  formatForumShareTitle, formatShareDescription, formatShareTitle
} from '../model/SharePayload';
import { ContentKind } from '../model/ThreadDetail';
import { AppTheme, DetailTheme } from '../theme/Theme';
import { ShareWebPageOptions, shareWebPage } from '../utils/SystemShare';
import { threadBlockStore } from '../utils/ThreadBlockStore';
import { AuthorBlockVM, authorBlockAction } from '../viewmodel/AuthorBlockVM';
import { syncImBlacklistMask } from '../viewmodel/BlacklistVM';
import { GlassCircleButton } from './GlassCircleButton';
import { GlassPillButton } from './GlassPillButton';

export type CommentActionSheetMode = 'actions' | 'copy';

export class CommentActionRequest {
  target: CommentTarget = new CommentTarget();
  canDelete: boolean = false;
  deletePending: boolean = false;
  canReply: boolean = false;
  canToggleOnlyAuthor: boolean = false;
  onlyAuthorActive: boolean = false;
  onReply?: () => void;
  onDelete?: () => void;
  onOpenAuthor?: () => void;
  onToggleOnlyAuthor?: () => void;
}

@ObservedV2
export class CommentActionSheetState {
  @Trace sheetOpen: boolean = false;
  @Trace mode: CommentActionSheetMode = 'actions';
  @Trace target: CommentTarget = new CommentTarget();
  @Trace canDelete: boolean = false;
  @Trace deletePending: boolean = false;
  @Trace canReply: boolean = false;
  @Trace selectionText: string = '';
  @Trace selectionStart: number = -1;
  @Trace selectionEnd: number = -1;
  @Trace copyIncludeTitle: boolean = true;
  @Trace copyExpanded: boolean = false;
  @Trace openedFromActions: boolean = false;
  @Trace blockVM: AuthorBlockVM = new AuthorBlockVM(0);

  private ownerSessionKey: string = '';
  private snapTid: number = 0;
  private snapPid: number = 0;
  private snapParentPid: number = 0;
  private snapAuthorId: number = 0;
  private lastLongPressMs: number = 0;
  private onReplyCb?: () => void;
  private onDeleteCb?: () => void;

  /**
   * 同一长按手势内先命中内层（如楼中楼预览），260ms 内屏蔽外层重复拉起，避免嵌套冲突。
   */
  openActions(req: CommentActionRequest, withHaptic: boolean = true, auth: AuthSession = authSession): boolean {
    const now: number = Date.now();
    if (withHaptic && now - this.lastLongPressMs < 260) {
      return false;
    }
    if (withHaptic) {
      this.lastLongPressMs = now;
      haptics.longPress();
    }
    this.ownerSessionKey = auth.sessionKey();
    this.snapTid = req.target.tid;
    this.snapPid = req.target.pid;
    this.snapParentPid = req.target.parentPid;
    this.snapAuthorId = req.target.author.id;
    this.target = req.target;
    this.canDelete = req.canDelete;
    this.deletePending = req.deletePending;
    this.canReply = req.canReply;
    this.onReplyCb = req.onReply;
    this.onDeleteCb = req.onDelete;
    this.blockVM = authorBlockAction(req.target.author.id);
    this.mode = 'actions';
    this.openedFromActions = true;
    this.sheetOpen = true;
    return true;
  }

  /** 长按抬手瞬间抑制紧随其后的点击回调（回复/进楼中楼），防止手势穿透。 */
  consumeRecentLongPress(): boolean {
    return Date.now() - this.lastLongPressMs < 320;
  }

  openCopyDirect(target: CommentTarget, includeTitle: boolean = true): boolean {
    const text: string = commentText(target, includeTitle);
    if (text.length === 0) {
      return false;
    }
    this.target = target;
    this.copyIncludeTitle = includeTitle;
    this.copyExpanded = false;
    this.selectionText = text;
    this.selectionStart = -1;
    this.selectionEnd = -1;
    this.openedFromActions = false;
    this.mode = 'copy';
    this.sheetOpen = true;
    return true;
  }

  switchToCopy(): boolean {
    const includeTitle: boolean = this.target.isMainPost;
    const text: string = commentText(this.target, includeTitle);
    if (text.length === 0) {
      return false;
    }
    this.copyIncludeTitle = includeTitle;
    this.copyExpanded = false;
    this.selectionText = text;
    this.selectionStart = -1;
    this.selectionEnd = -1;
    this.openedFromActions = true;
    this.mode = 'copy';
    return true;
  }

  backToActions(): void {
    this.copyExpanded = false;
    this.selectionStart = -1;
    this.selectionEnd = -1;
    this.mode = 'actions';
  }

  setCopyIncludeTitle(includeTitle: boolean): void {
    if (!this.target.isMainPost || this.copyIncludeTitle === includeTitle) {
      return;
    }
    const nextText: string = commentText(this.target, includeTitle);
    if (nextText.length === 0) {
      return;
    }
    this.copyIncludeTitle = includeTitle;
    this.selectionText = nextText;
    this.selectionStart = -1;
    this.selectionEnd = -1;
  }

  updateSelection(start: number, end: number): void {
    this.selectionStart = start;
    this.selectionEnd = end;
  }

  selectedLength(): number {
    if (this.selectionStart < 0 || this.selectionEnd <= this.selectionStart ||
      this.selectionEnd > this.selectionText.length) {
      return 0;
    }
    return this.selectionEnd - this.selectionStart;
  }

  selectedText(): string {
    if (this.selectedLength() <= 0) {
      return '';
    }
    return this.selectionText.substring(this.selectionStart, this.selectionEnd);
  }

  isAllSelected(): boolean {
    return this.selectionText.length > 0 && this.selectionStart === 0 &&
      this.selectionEnd === this.selectionText.length;
  }

  toggleSelectAll(): void {
    if (this.isAllSelected()) {
      this.selectionStart = -1;
      this.selectionEnd = -1;
    } else if (this.selectionText.length > 0) {
      this.selectionStart = 0;
      this.selectionEnd = this.selectionText.length;
    }
  }

  isOwnTarget(auth: AuthSession = authSession): boolean {
    return auth.isLoggedIn() && Number.isSafeInteger(this.target.author.id) &&
      this.target.author.id > 0 && this.target.author.id === auth.snapshot.uid;
  }

  isSessionCurrent(auth: AuthSession = authSession): boolean {
    return this.ownerSessionKey === auth.sessionKey() && this.snapTid === this.target.tid &&
      this.snapPid === this.target.pid && this.snapParentPid === this.target.parentPid &&
      this.snapAuthorId === this.target.author.id;
  }

  hasMainPostTitleAndBody(): boolean {
    if (!this.target.isMainPost) { return false; }
    return this.target.title.trim().length > 0 && commentText(this.target, false).length > 0;
  }

  invokeReply(): void {
    const cb = this.onReplyCb;
    this.dismiss();
    if (cb !== undefined) { cb(); }
  }

  invokeDelete(auth: AuthSession = authSession): boolean {
    if (!this.isSessionCurrent(auth) || !this.isOwnTarget(auth) || !this.canDelete || this.deletePending) {
      this.dismiss();
      return false;
    }
    const cb = this.onDeleteCb;
    this.dismiss();
    if (cb !== undefined) { cb(); }
    return true;
  }

  dismiss(): void {
    this.sheetOpen = false;
    this.copyExpanded = false;
    this.selectionStart = -1;
    this.selectionEnd = -1;
    this.mode = 'actions';
  }

  onDetentHeightChanged(heightVp: number): void {
    if (this.mode !== 'copy' || windowBreakpoint.isLarge || windowBreakpoint.isCompactSquare) {
      this.copyExpanded = false;
      return;
    }
    const winH: number = windowBreakpoint.heightVp > 0 ? windowBreakpoint.heightVp : 820;
    this.copyExpanded = Number.isFinite(heightVp) && heightVp >= winH * 0.72;
  }

  sheetDetents(): [(SheetSize | Length), (SheetSize | Length)?] {
    if (this.mode === 'copy') {
      if (windowBreakpoint.isLarge || windowBreakpoint.isCompactSquare) {
        return [windowBreakpoint.sheetHeight(SheetSize.LARGE)];
      }
      return [SheetSize.FIT_CONTENT, SheetSize.LARGE];
    }
    return [windowBreakpoint.sheetHeight(SheetSize.FIT_CONTENT)];
  }

  sheetHeight(): SheetSize | Length {
    if (this.mode === 'copy' && (this.copyExpanded || windowBreakpoint.isLarge || windowBreakpoint.isCompactSquare)) {
      return windowBreakpoint.sheetHeight(SheetSize.LARGE);
    }
    return windowBreakpoint.sheetHeight(SheetSize.FIT_CONTENT);
  }
}

const ACTION_CIRCLE_DIAMETER: number = 56;
const ACTION_ICON_SIZE: number = 24;
const CANCEL_PILL_HEIGHT: number = 46;
const SHEET_SIDE_PADDING: number = 20;

@ComponentV2
export struct CommentActionSheetContent {
  @Require @Param state: CommentActionSheetState;
  @Param safeBottomVp: number = 0;
  @Param forumName: string = '';
  @Event onShareCard: (target: CommentTarget) => void = (_target: CommentTarget): void => {};
  @Local auth: AuthSession = authSession;
  @Local sheetWidthVp: number = 390;
  private busy: boolean = false;

  @Monitor('auth.snapshot', 'auth.sessionRevision')
  onSessionChanged(): void {
    if (this.state.sheetOpen) {
      this.state.dismiss();
    }
  }

  private context(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  private toast(message: string): void {
    try { this.getUIContext().getPromptAction().showToast({ message }); } catch (_) {}
  }

  private cancelPillWidth(): number {
    return Math.max(200, Math.floor(this.sheetWidthVp - SHEET_SIDE_PADDING * 2));
  }

  private copyFillsSheet(): boolean {
    return this.state.copyExpanded || windowBreakpoint.isLarge || windowBreakpoint.isCompactSquare;
  }

  private copyScrollMaxHeight(): number {
    const winH: number = windowBreakpoint.heightVp > 0 ? windowBreakpoint.heightVp : 820;
    return Math.round(Math.max(200, Math.min(420, winH * 0.46)));
  }

  private async copyPlainText(text: string, successToast: string = '已复制'): Promise<boolean> {
    if (text.length === 0) {
      this.toast('没有可复制的文字');
      return false;
    }
    try {
      await pasteboard.getSystemPasteboard().setData(
        pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text)
      );
      haptics.tapLight();
      this.toast(successToast);
      return true;
    } catch (_) {
      this.toast('复制失败，请重试');
      return false;
    }
  }

  private async handleCopyFull(): Promise<void> {
    if (this.busy) { return; }
    this.busy = true;
    try {
      const text: string = commentText(this.state.target, this.state.target.isMainPost);
      if (await this.copyPlainText(text, '已复制全文')) {
        this.state.dismiss();
      }
    } catch (_) {
      this.toast('复制失败，请重试');
    } finally {
      this.busy = false;
    }
  }

  private firstImageUrl(target: CommentTarget): string {
    for (let i = 0; i < target.contents.length; i++) {
      const piece = target.contents[i];
      if (piece.kind === ContentKind.IMAGE) {
        const url: string = piece.imageUrl.length > 0 ? piece.imageUrl : piece.originImageUrl;
        if (url.length > 0) { return url; }
      }
    }
    return '';
  }

  private async handleShare(): Promise<void> {
    if (this.busy) { return; }
    this.busy = true;
    const target: CommentTarget = this.state.target;
    this.state.dismiss();
    try {
      const link: string = commentShareLink(target);
      if (link.length === 0) {
        this.toast('链接暂不可用');
        return;
      }
      const shareTitle: string = formatShareTitle(target.title,
        target.isMainPost ? '贴吧帖子' : '贴吧评论');
      const opts: ShareWebPageOptions = new ShareWebPageOptions();
      const parts: string[] = [];
      if (this.forumName.trim().length > 0) {
        parts.push(formatForumShareTitle(this.forumName));
      }
      if (target.isMainPost) {
        if (target.author.displayName.length > 0) {
          parts.push(target.author.displayName);
        }
        const bodySummary: string = commentText(target, false).replace(/\s+/g, ' ').trim();
        if (bodySummary.length > 0) {
          parts.push(bodySummary);
        }
        opts.thumbnailUrl = this.firstImageUrl(target);
      } else {
        const authorLabel: string = target.author.displayName.length > 0 ? `@${target.author.displayName}` : '';
        const floorLabel: string = target.parentPid > 0 ? '楼中楼' : (target.floor > 0 ? `${target.floor}楼` : '');
        const commentSummary: string = commentPreviewSummary(target);
        if (authorLabel.length > 0) { parts.push(authorLabel); }
        if (floorLabel.length > 0) { parts.push(floorLabel); }
        if (commentSummary.length > 0) { parts.push(commentSummary); }
        opts.thumbnailUrl = this.firstImageUrl(target);
      }
      opts.description = formatShareDescription(parts);
      await shareWebPage(this.context(), shareTitle, link, opts);
    } catch (_) {
      this.toast('暂时无法打开系统分享');
    } finally {
      this.busy = false;
    }
  }

  private handleShareCard(): void {
    if (this.busy) { return; }
    const target: CommentTarget = this.state.target;
    this.state.dismiss();
    this.onShareCard(target);
  }

  private async handleReport(): Promise<void> {
    if (this.busy) { return; }
    this.busy = true;
    const target: CommentTarget = this.state.target;
    this.state.dismiss();
    let reportCopied: boolean = false;
    try {
      const link: string = commentLink(target);
      if (link.length === 0) {
        this.toast('评论链接暂不可用');
        return;
      }
      // 官方公布的投诉入口；不代填理由、不自动提交举报。
      await pasteboard.getSystemPasteboard().setData(
        pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, link)
      );
      reportCopied = true;
      await this.context().openLink('https://tieba.baidu.com/tousu/new');
      this.toast('评论链接已复制，请在官方举报页面填写');
    } catch (_) {
      this.toast(reportCopied ? '无法打开官方举报页面，评论链接已复制' : '复制评论链接失败，请重试');
    } finally {
      this.busy = false;
    }
  }

  private async handleBlockAuthor(): Promise<void> {
    if (this.busy) { return; }
    const target: CommentTarget = this.state.target;
    const vm: AuthorBlockVM = this.state.blockVM;
    if (!this.auth.isLoggedIn()) {
      this.toast('需要登录后才能拉黑');
      return;
    }
    if (target.author.id <= 0 || target.author.id === this.auth.snapshot.uid) {
      this.toast('不能拉黑当前作者');
      return;
    }
    this.busy = true;
    this.state.dismiss();
    try {
      const confirm = await this.getUIContext().getPromptAction().showDialog({
        title: '拉黑作者',
        message: '将该作者加入贴吧黑名单，限制关注、互动和私信，并隐藏其评论。',
        buttons: [
          { text: '取消', color: AppTheme.TEXT_SUB },
          { text: '屏蔽', color: AppTheme.ACCENT_DARK }
        ]
      });
      if (confirm.index === 1) {
        const message: string = await vm.set(this.context(), true);
        if (message.length > 0) {
          this.toast(message);
        } else if (vm.known && vm.blocked) {
          const imErr: string = await syncImBlacklistMask(this.context(), String(target.author.id), true);
          void threadBlockStore.rememberBlockedUser(
            this.context(),
            target.author.id,
            target.author.displayName || target.author.userName,
            target.author.portraitUrl
          );
          this.toast(imErr.length > 0 ? `已拉黑该作者，但黑名单列表同步失败：${imErr}` : '已拉黑该作者');
        }
      }
    } catch (_) {
      this.toast('拉黑操作失败，请重试');
    } finally {
      this.busy = false;
    }
  }

  private async handleCopySelected(): Promise<void> {
    if (this.busy) { return; }
    const selected: string = this.state.selectedText();
    if (selected.length === 0) {
      this.toast('请先拖动选择要复制的文字');
      return;
    }
    this.busy = true;
    try {
      if (await this.copyPlainText(selected, '已复制所选文字')) {
        this.state.dismiss();
      }
    } catch (_) {
      this.toast('复制失败，请重试');
    } finally {
      this.busy = false;
    }
  }

  private async handleCopyAllFromSelection(): Promise<void> {
    if (this.busy) { return; }
    this.busy = true;
    try {
      if (await this.copyPlainText(this.state.selectionText, '已复制全部文字')) {
        this.state.dismiss();
      }
    } catch (_) {
      this.toast('复制失败，请重试');
    } finally {
      this.busy = false;
    }
  }

  @Builder
  ActionOrb(symbol: Resource, label: string, danger: boolean, disabled: boolean,
    idSuffix: string, action: () => void) {
    Column({ space: 8 }) {
      GlassCircleButton({
        symbol: symbol,
        diameter: ACTION_CIRCLE_DIAMETER,
        iconSize: ACTION_ICON_SIZE,
        iconWeight: FontWeight.Regular,
        iconColor: danger ? AppTheme.DANGER_TEXT : AppTheme.TEXT_MAIN,
        shadowEnabled: true,
        slot: MaterialSlot.BACK_BUTTON,
        accessibilityLabel: label,
        onTap: (): void => {
          if (!disabled) { action(); }
        }
      })
      Text(label)
        .fontSize(12.5)
        .fontColor(danger ? AppTheme.DANGER_TEXT : AppTheme.TEXT_MAIN)
        .maxLines(1)
        .textAlign(TextAlign.Center)
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Center)
    .clip(false)
    .enabled(!disabled)
    .opacity(disabled ? 0.45 : 1)
    .id(`comment-sheet-action-${idSuffix}`)
  }

  @Builder
  ActionsBody() {
    Column({ space: 20 }) {
      if (this.state.target.isMainPost) {
        // 主楼正文紧凑排布：复制全文、自由选词、分享、分享卡片（本人可删时次排补红色删除）。
        Column({ space: 18 }) {
          Row() {
            this.ActionOrb($r('sys.symbol.doc_text_on_doc_text'), '复制全文', false, false, 'copy-all', (): void => {
              void this.handleCopyFull();
            })
            this.ActionOrb($r('sys.symbol.character_textbox'), '自由选词', false, false, 'free-copy', (): void => {
              if (!this.state.switchToCopy()) {
                this.toast('没有可复制的文字');
              }
            })
            this.ActionOrb($r('sys.symbol.share'), '分享', false, false, 'share', (): void => {
              void this.handleShare();
            })
            this.ActionOrb($r('sys.symbol.picture'), '分享卡片', false, false, 'share-card', (): void => {
              this.handleShareCard();
            })
          }
          .width('100%')
          .clip(false)

          if (this.state.isOwnTarget(this.auth) && this.state.canDelete) {
            Row() {
              this.ActionOrb($r('sys.symbol.trash'),
                this.state.deletePending ? '删除中…' : '删除',
                true, this.state.deletePending, 'delete', (): void => {
                  this.state.invokeDelete(this.auth);
                })
              Blank().layoutWeight(1)
              Blank().layoutWeight(1)
              Blank().layoutWeight(1)
            }
            .width('100%')
            .clip(false)
          }
        }
        .width('100%')
        .clip(false)
      } else {
        // 评论与楼中楼：4 列圆钮网格（首排高频，次排分享卡片、举报、屏蔽/删除）。
        Column({ space: 18 }) {
          Row() {
            if (this.state.canReply) {
              this.ActionOrb($r('sys.symbol.arrowshape_turn_up_left'), '回复', false, false, 'reply', (): void => {
                this.state.invokeReply();
              })
            }
            this.ActionOrb($r('sys.symbol.doc_text_on_doc_text'), '复制全文', false, false, 'copy-all', (): void => {
              void this.handleCopyFull();
            })
            this.ActionOrb($r('sys.symbol.character_textbox'), '自由选词', false, false, 'free-copy', (): void => {
              if (!this.state.switchToCopy()) {
                this.toast('没有可复制的文字');
              }
            })
            this.ActionOrb($r('sys.symbol.share'), '分享', false, false, 'share', (): void => {
              void this.handleShare();
            })
          }
          .width('100%')
          .clip(false)

          Row() {
            this.ActionOrb($r('sys.symbol.picture'), '分享卡片', false, false, 'share-card', (): void => {
              this.handleShareCard();
            })
            this.ActionOrb($r('sys.symbol.flag'), '举报', false, false, 'report', (): void => {
              void this.handleReport();
            })
            if (this.state.isOwnTarget(this.auth)) {
              if (this.state.canDelete) {
                this.ActionOrb($r('sys.symbol.trash'),
                  this.state.deletePending ? '删除中…' : '删除',
                  true, this.state.deletePending, 'delete', (): void => {
                    this.state.invokeDelete(this.auth);
                  })
              } else {
                Blank().layoutWeight(1)
              }
            } else {
              this.ActionOrb($r('sys.symbol.nosign'), '屏蔽', true, false, 'block', (): void => {
                void this.handleBlockAuthor();
              })
            }
            Blank().layoutWeight(1)
          }
          .width('100%')
          .clip(false)
        }
        .width('100%')
        .clip(false)
      }

      // 底部通栏官方材质取消胶囊。
      GlassPillButton({
        label: '取消',
        accessibilityLabel: '取消',
        pillWidth: this.cancelPillWidth(),
        pillHeight: CANCEL_PILL_HEIGHT,
        applyShadow: false,
        slot: MaterialSlot.BACK_BUTTON,
        textColor: AppTheme.TEXT_MAIN,
        textWeight: FontWeight.Medium,
        onTap: (): void => { this.state.dismiss(); }
      })
    }
    .width('100%')
    .clip(false)
    .padding({ left: SHEET_SIDE_PADDING, right: SHEET_SIDE_PADDING, top: 14, bottom: 16 })
  }

  @Builder
  CopyScopePill(label: string, selected: boolean, onTap: () => void) {
    Text(label)
      .fontSize(12.5)
      .fontWeight(selected ? FontWeight.Medium : FontWeight.Regular)
      .fontColor(selected ? AppTheme.ON_ACCENT : AppTheme.TEXT_SUB)
      .backgroundColor(selected ? AppTheme.ACCENT : AppTheme.CARD)
      .borderRadius(14)
      .padding({ left: 12, right: 12, top: 6, bottom: 6 })
      .onClick(onTap)
  }

  @Builder
  CopyBody() {
    Column({ space: 12 }) {
      Row({ space: 10 }) {
        if (this.state.openedFromActions) {
          GlassCircleButton({
            symbol: $r('sys.symbol.chevron_left'),
            diameter: 34,
            iconSize: 16,
            iconWeight: FontWeight.Medium,
            accessibilityLabel: '返回',
            onTap: (): void => { this.state.backToActions(); }
          })
        }

        Text('自由选词')
          .fontSize(17)
          .fontWeight(FontWeight.Medium)
          .fontColor(AppTheme.TEXT_MAIN)
          .layoutWeight(1)

        GlassCircleButton({
          symbol: $r('sys.symbol.xmark'),
          diameter: 34,
          iconSize: 15,
          iconWeight: FontWeight.Medium,
          accessibilityLabel: '关闭',
          onTap: (): void => { this.state.dismiss(); }
        })
      }
      .width('100%')
      .clip(false)
      .alignItems(VerticalAlign.Center)

      if (this.state.hasMainPostTitleAndBody()) {
        Row({ space: 8 }) {
          this.CopyScopePill('标题与正文', this.state.copyIncludeTitle, (): void => {
            this.state.setCopyIncludeTitle(true);
          })
          this.CopyScopePill('仅正文', !this.state.copyIncludeTitle, (): void => {
            this.state.setCopyIncludeTitle(false);
          })
        }
        .width('100%')
      }

      Row() {
        Text(this.state.selectedLength() > 0
          ? `已选 ${this.state.selectedLength()} 字`
          : '长按或拖动文字自由选择片段')
          .fontSize(12.5)
          .fontFeature('"tnum" 1')
          .fontColor(AppTheme.TEXT_SUB)
          .layoutWeight(1)

        Text(this.state.isAllSelected() ? '取消全选' : '全选')
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor(DetailTheme.ACCENT_DARK)
          .padding({ left: 8, top: 4, bottom: 4 })
          .onClick((): void => { this.state.toggleSelectAll(); })
      }
      .width('100%')
      .padding({ left: 2, right: 2 })
      .alignItems(VerticalAlign.Center)

      // 纯净只读选词区：默认自适应高度（保底 120vp 供系统选词手柄施展），上拉至 LARGE 后自动撑满。
      Scroll() {
        Text(this.state.selectionText)
          .fontSize(16)
          .lineHeight(26)
          .fontColor(AppTheme.TEXT_MAIN)
          .width('100%')
          .copyOption(CopyOptions.LocalDevice)
          .selection(this.state.selectionStart, this.state.selectionEnd)
          .onTextSelectionChange((start: number, end: number): void => {
            this.state.updateSelection(start, end);
          })
      }
      .layoutWeight(this.copyFillsSheet() ? 1 : 0)
      .constraintSize(this.copyFillsSheet()
        ? { minHeight: 120 }
        : { minHeight: 120, maxHeight: this.copyScrollMaxHeight() })
      .width('100%')
      .align(Alignment.TopStart)
      .scrollBar(BarState.Auto)
      .padding(16)
      .borderRadius(18)
      .backgroundColor(AppTheme.CARD)

      Row({ space: 10 }) {
        Button('复制全文')
          .type(ButtonType.Capsule)
          .fontSize(14.5)
          .fontWeight(FontWeight.Medium)
          .fontColor(AppTheme.TEXT_MAIN)
          .backgroundColor(AppTheme.CARD)
          .height(44)
          .layoutWeight(1)
          .id('comment-copy-all-btn')
          .onClick((): void => { void this.handleCopyAllFromSelection(); })

        Button(this.state.selectedLength() > 0 ? `复制所选 (${this.state.selectedLength()})` : '复制所选')
          .type(ButtonType.Capsule)
          .fontSize(14.5)
          .fontWeight(FontWeight.Medium)
          .fontColor(AppTheme.ON_ACCENT)
          .backgroundColor(AppTheme.ACCENT)
          .height(44)
          .layoutWeight(1)
          .enabled(this.state.selectedLength() > 0)
          .opacity(this.state.selectedLength() > 0 ? 1 : 0.45)
          .id('comment-copy-selected-btn')
          .onClick((): void => { void this.handleCopySelected(); })
      }
      .width('100%')
    }
    .width('100%')
    .height(this.copyFillsSheet() ? '100%' : undefined)
    .padding({ left: 16, right: 16, top: 14, bottom: 16 })
  }

  build() {
    Column() {
      if (this.state.mode === 'copy') {
        this.CopyBody()
      } else {
        this.ActionsBody()
      }
    }
    .width('100%')
    .height(this.state.mode === 'copy' && this.copyFillsSheet() ? '100%' : undefined)
    .clip(false)
    .backgroundColor(materialManager.useArkUI ? Color.Transparent : AppTheme.BG)
    .onAreaChange((_old: Area, area: Area): void => {
      const w: number = Number(area.width);
      if (Number.isFinite(w) && w > 240 && Math.abs(w - this.sheetWidthVp) > 0.5) {
        this.sheetWidthVp = w;
      }
    })
  }
}
