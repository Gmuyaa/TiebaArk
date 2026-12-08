/**
 * 一级回复下方的楼中楼预览灰块：全页只有这一块用浅灰底，靠它把"主回复"与"讨论串"分成两层（不带阴影与边框）。
 * 五条以内全部展示，超过时显示"查看 X 条回复 ›"；点灰块任意位置与点底部入口是同一个动作 —— 弹出回复详情面板
 * （`SubReplyDetailSheet`），不跳独立页面。
 */

import { SubPostItem } from '../model/ThreadDetail';
import { DetailTheme } from '../theme/Theme';
import { SUB_REPLY_PREVIEW_LINE_HEIGHT } from '../common/appearance/PostTypography';
import { motionConfig } from '../common/appearance/MotionPolicy';
import { SubReplyPreviewItem } from './SubReplyPreviewItem';
import { CommentActionHost } from './CommentActionHost';
import { subCommentTarget } from '../model/CommentAction';

/** 灰块里最多展示几条楼中楼。多了就不是预览了 */
const PREVIEW_LIMIT: number = 5;
/** 预览条目与查看入口的额外留白缩小1/3。 */
const PREVIEW_ROW_GAP: number = 8 * 2 / 3;

@ComponentV2
export struct SubReplyPreviewBox {
  @Param tid: number = 0;
  @Param parentPid: number = 0;
  @Param threadTitle: string = '';
  @Param canDeleteSub: (sub: SubPostItem) => boolean = (_sub: SubPostItem): boolean => false;
  @Param deletePending: boolean = false;
  @Event onDeleteSub: (sub: SubPostItem) => void = (_sub: SubPostItem): void => {};
  /** 已加载的楼中楼；仅在本组件统一截取预览条数。 */
  @Require @Param subPosts: SubPostItem[];
  /** 该楼层的回复总数，用于"查看 X 条回复 ›" */
  @Param totalCount: number = 0;
  @Param loading: boolean = false;
  /** 首页加载失败提示；为空表示没有失败 */
  @Param errorText: string = '';
  /** 方案 B 一楼一卡模式：脱壳防套娃，改用顶部分割细线 + 左侧竖导轨附着在卡片内。 */
  @Param attachedRail: boolean = false;
  @Event onOpenDetail: () => void = (): void => {};
  @Event onRetry: () => void = (): void => {};
  @Event onViewImage: (url: string) => void = (): void => {};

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

  /**
   * 只要有条数就给入口：服务端并非每层都下发内联预览，没有预览的层若连入口都藏起来，整块灰区就是空的。
   * 高度因此固定，不随异步数据变化。
   */
  private shouldShowEntry(): boolean {
    return this.totalForEntry() > 0;
  }

  @Builder
  PreviewContent(sub: SubPostItem) {
    SubReplyPreviewItem({ sub: sub, onViewImage: this.onViewImage })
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
            CommentActionHost({ target: subCommentTarget(sub, this.tid, this.parentPid, this.threadTitle),
              canDelete: this.canDeleteSub(sub), deletePending: this.deletePending,
              onDelete: (): void => { this.onDeleteSub(sub); },
              content: (): void => { this.PreviewContent(sub); } })
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .transition(motionConfig.subReplyTransition())
        }, (sub: SubPostItem) => `${sub.pid}:${sub.isThreadAuthor ? 1 : 0}:${sub.replyToIsThreadAuthor ? 1 : 0}:${sub.author.displayName}:${sub.replyToName}`)
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .transition(motionConfig.subReplyTransition())

      if (this.shouldShowEntry()) {
        Text(`查看 ${this.totalForEntry()} 条回复 ›`)
          .fontSize(12.5)
          .fontWeight(FontWeight.Medium)
          .lineHeight(SUB_REPLY_PREVIEW_LINE_HEIGHT)
          .fontFeature('"tnum" 1')
          .fontColor(DetailTheme.ACCENT)
          .width('100%')
          // 原8vp间隔与额外2vp均保留2/3，合成约6.67vp。
          .margin({ top: 2 * 2 / 3 })
      }
    }
  }

  build() {
    if (this.attachedRail) {
      Column() {
        Divider()
          .strokeWidth(0.5)
          .color(DetailTheme.DIVIDER)
        Column({ space: PREVIEW_ROW_GAP }) {
          this.PreviewBody();
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding({ left: 10 })
        .margin({ top: 9 })
        .border({ width: { left: 2 }, color: DetailTheme.DIVIDER })
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .transition(motionConfig.subReplyTransition())
      .onClick(() => {
        this.onOpenDetail();
      })
    } else {
      Column({ space: PREVIEW_ROW_GAP }) {
        this.PreviewBody();
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding(10)
      .borderRadius(10)
      .backgroundColor(DetailTheme.SUB_REPLY_BACKGROUND)
      .transition(motionConfig.subReplyTransition())
      .onClick(() => {
        this.onOpenDetail();
      })
    }
  }
}
