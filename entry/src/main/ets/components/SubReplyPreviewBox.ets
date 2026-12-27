/**
 * 一级回复下方的楼中楼预览块：用内嵌柔底 + 极细轮廓把"主回复"与"讨论串"分成两层。
 * 点预览块任意位置与点底部入口是同一个动作 —— 弹出回复详情面板（`SubReplyDetailSheet`），不跳独立页面。
 */

import { SubPostItem } from '../model/ThreadDetail';
import { DetailTheme } from '../theme/Theme';
import { CardSurfaceStyle } from '../common/appearance/CardSurfaceStyle';
import { openUserByIdentity } from '../navigation/UserNavigation';
import { SubReplyPreviewItem } from './SubReplyPreviewItem';
import { CommentActionHost } from './CommentActionHost';
import { CommentActionSheetState } from './CommentActionSheet';
import { subCommentTarget } from '../model/CommentAction';
import { addPidToList, removePidFromList } from '../model/LongTextCollapse';

const PREVIEW_LIMIT: number = 3;
const PREVIEW_ROW_GAP: number = 5;

@ComponentV2
export struct SubReplyPreviewBox {
  @Param tid: number = 0;
  @Param parentPid: number = 0;
  @Param threadTitle: string = '';
  @Param actionSheet: CommentActionSheetState | undefined = undefined;
  @Param canDeleteSub: (sub: SubPostItem) => boolean = (_sub: SubPostItem): boolean => false;
  @Param deletePending: boolean = false;
  @Event onDeleteSub: (sub: SubPostItem) => void = (_sub: SubPostItem): void => {};
  @Event onReplySub: (sub: SubPostItem) => void = (_sub: SubPostItem): void => {};
  /** 已加载的楼中楼；仅在本组件统一截取预览条数。 */
  @Require @Param subPosts: SubPostItem[];
  /** 该楼层的回复总数，用于"查看 X 条回复 ›" */
  @Param totalCount: number = 0;
  @Param loading: boolean = false;
  /** 首页加载失败提示；为空表示没有失败 */
  @Param errorText: string = '';
  @Param contentWidthVp: number = 0;
  @Event onOpenDetail: () => void = (): void => {};
  @Event onRetry: () => void = (): void => {};
  @Event onViewImage: (url: string) => void = (): void => {};

  @Local private expandedSubPids: number[] = [];
  private lastToggleAt: number = 0;

  @Monitor('parentPid')
  private onParentFloorChanged(): void {
    this.expandedSubPids = [];
    this.lastToggleAt = 0;
  }

  private toggleSubPreviewExpand(spid: number): void {
    this.lastToggleAt = Date.now();
    if (this.expandedSubPids.includes(spid)) {
      this.expandedSubPids = removePidFromList(this.expandedSubPids, spid);
    } else {
      this.expandedSubPids = addPidToList(this.expandedSubPids, spid);
    }
  }

  /** 预览条数：不超过上限，也不超过已加载条数 */
  private previewItems(): SubPostItem[] {
    const loaded: number = this.subPosts.length;
    const limit: number = loaded < PREVIEW_LIMIT ? loaded : PREVIEW_LIMIT;
    return this.subPosts.slice(0, limit);
  }

  /** 底部入口显示的条数：服务端总数优先，缺失时用已加载条数 */
  private totalForEntry(): number {
    return this.totalCount > 0 ? this.totalCount : this.subPosts.length;
  }

  /** 超过预览上限才显示底部入口；3 条及以内预览区已完整展示，点灰块任意处仍可进入回复详情面板。 */
  private shouldShowEntry(): boolean {
    return this.totalForEntry() > PREVIEW_LIMIT;
  }

  @Builder
  PreviewContent(sub: SubPostItem) {
    SubReplyPreviewItem({
      sub: sub,
      availableWidthVp: this.contentWidthVp,
      expanded: this.expandedSubPids.includes(sub.pid),
      onViewImage: this.onViewImage,
      onToggleExpand: (): void => { this.toggleSubPreviewExpand(sub.pid); }
    })
  }

  @Builder
  PreviewBody() {
    if (this.loading && this.subPosts.length === 0) {
      Text('正在加载回复…')
        .fontSize(13)
        .fontColor(DetailTheme.TEXT_SUB)
        .width('100%')
    } else if (this.errorText.length > 0 && this.subPosts.length === 0) {
      Text(this.errorText)
        .fontSize(12)
        .fontColor(DetailTheme.ERROR)
        .width('100%')
      Text('重试')
        .fontSize(13)
        .fontColor(DetailTheme.ACCENT_DARK)
        .onClick(() => {
          this.onRetry();
        })
    } else {
      Column({ space: PREVIEW_ROW_GAP }) {
        ForEach(this.previewItems(), (sub: SubPostItem) => {
          Column() {
            CommentActionHost({
              target: subCommentTarget(sub, this.tid, this.parentPid, this.threadTitle),
              actionSheet: this.actionSheet,
              canDelete: this.canDeleteSub(sub),
              deletePending: this.deletePending,
              canReply: true,
              onDelete: (): void => { this.onDeleteSub(sub); },
              onReply: (): void => { this.onReplySub(sub); },
              onOpenAuthor: (): void => {
                openUserByIdentity(sub.author.id, sub.author.portraitUrl, sub.author.displayName, this.getUIContext());
              },
              content: (): void => { this.PreviewContent(sub); }
            })
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
        }, (sub: SubPostItem) => `${sub.pid}:${sub.isThreadAuthor ? 1 : 0}:${sub.replyToIsThreadAuthor ? 1 : 0}:${sub.author.displayName}:${sub.replyToName}`)
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)

      if (this.shouldShowEntry()) {
        Row({ space: 2 }) {
          Text(`查看 ${this.totalForEntry()} 条回复`)
            .fontSize(12.5)
            .fontWeight(FontWeight.Medium)
            .fontFeature('"tnum" 1')
            .fontColor(CardSurfaceStyle.subReplyEntryColor())
          SymbolGlyph($r('sys.symbol.chevron_right'))
            .fontSize(11)
            .maxFontScale(1)
            .fontWeight(FontWeight.Medium)
            .fontColor([CardSurfaceStyle.subReplyEntryColor()])
        }
        .alignItems(VerticalAlign.Center)
        .margin({ top: this.previewItems().length > 0 ? 4 : 0 })
      }
    }
  }

  build() {
    Column({ space: PREVIEW_ROW_GAP }) {
      this.PreviewBody();
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ left: 12, right: 12, top: 10, bottom: 10 })
    .borderRadius(12)
    .backgroundColor(DetailTheme.SUB_REPLY_BACKGROUND)
    .border(CardSurfaceStyle.subReplyBorder())
    .onClick(() => {
      if (Date.now() - this.lastToggleAt < 250) { return; }
      if (this.actionSheet !== undefined && this.actionSheet.consumeRecentLongPress()) { return; }
      this.onOpenDetail();
    })
  }
}
