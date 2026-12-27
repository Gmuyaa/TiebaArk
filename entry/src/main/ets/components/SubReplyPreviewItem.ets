/**
 * 楼中楼预览里的一条：`昵称[楼主]：正文` 或 `昵称 回复 某人[楼主]：正文`。预览块要的是密度而不是又一张作者卡片，
 * 所以不显示头像与时间，正文里的图片退化成"查看图片"链接、不撑开高度；发言者用沉蓝色，回复对象与连接词用辅助灰。
 */

import { ContentPiece, SubPostItem, collectPreviewImageUrls, isolateInlineText } from '../model/ThreadDetail';
import { PostContentInline } from './PostContentInline';
import { openContentPiece } from '../navigation/ContentNavigation';
import { DetailTheme } from '../theme/Theme';
import { SUB_REPLY_BODY_SIZE, SUB_REPLY_PREVIEW_LINE_HEIGHT } from '../common/appearance/PostTypography';
import { SUB_PREVIEW_COLLAPSE_MAX_LINES, shouldCollapseSubPreviewItem } from '../model/LongTextCollapse';
import { CollapseToggleRow } from './CollapseToggleRow';
import {
  ThreadAuthorBadge, ThreadAuthorBadgeImage, ThreadAuthorBadgeInline, loadThreadAuthorBadgeImage
} from './ThreadAuthorBadge';
import { FontSizeScaleStore, fontScaleStore } from '../common/appearance/FontSizeScaleStore';
import { fontSizeScaleOf } from '../common/appearance/FontSizeScale';
import { ThemeModeStore, themeModeStore } from '../common/appearance/ThemeModeStore';
import { VisualThemeStore, visualThemeStore } from '../common/appearance/VisualThemeStore';
import { hilog } from '@kit.PerformanceAnalysisKit';

/** 预览里最多渲染多少张图；楼中楼预览只提示有图，不展开 */
const PREVIEW_IMAGE_HINT: string = '查看图片';

/**
 * 行内表情边长（vp）：正文 14fp、预览行高约 18.67vp，表情 18vp 不撑行。
 */
const PREVIEW_EMOJI_SIZE: number = 18;

@ComponentV2
export struct SubReplyPreviewItem {
  @Local badge: ThreadAuthorBadgeImage | undefined = undefined;
  @Local fontSettings: FontSizeScaleStore = fontScaleStore;
  @Local themeSettings: ThemeModeStore = themeModeStore;
  @Local visualSettings: VisualThemeStore = visualThemeStore;
  private badgeSeq: number = 0;
  @Require @Param sub: SubPostItem;
  @Param availableWidthVp: number = 0;
  @Param expanded: boolean = false;
  /** 点"查看图片"时回传图片地址 */
  @Event onViewImage: (url: string) => void = (): void => {};
  @Event onToggleExpand: () => void = (): void => {};

  @Computed
  get isLongPreview(): boolean {
    return shouldCollapseSubPreviewItem(
      this.sub.author.displayName,
      this.sub.replyToName,
      this.sub.isThreadAuthor,
      this.sub.replyToIsThreadAuthor,
      this.sub.contents,
      this.firstImageUrl().length > 0,
      this.availableWidthVp,
      SUB_REPLY_BODY_SIZE
    );
  }

  private isPreviewCollapsed(): boolean {
    return this.isLongPreview && !this.expanded;
  }

  aboutToAppear(): void {
    this.refreshBadge();
  }

  aboutToDisappear(): void {
    this.badgeSeq++;
  }

  @Builder
  BadgeSnapshot() {
    ThreadAuthorBadge();
  }

  @Monitor('fontSettings.pref', 'fontSettings.customSize', 'fontSettings.systemScale', 'themeSettings.isDark',
    'visualSettings.theme', 'sub')
  refreshBadge(): void {
    if (!this.sub.isThreadAuthor && !this.sub.replyToIsThreadAuthor) {
      return;
    }
    const seq: number = ++this.badgeSeq;
    const scale: number = fontSizeScaleOf(this.fontSettings.pref, this.fontSettings.systemScale,
      this.fontSettings.customSize);
    const key: string = `${this.visualSettings.theme}:${this.themeSettings.isDark}:${scale}`;
    loadThreadAuthorBadgeImage(this.getUIContext(), key, (): void => {
      this.BadgeSnapshot();
    }).then((badge: ThreadAuthorBadgeImage) => {
      if (seq === this.badgeSeq) {
        this.badge = badge;
      }
    }).catch((err: Error) => {
      hilog.warn(0x0, 'ThreadAuthorBadge', 'inline badge render failed: %{public}s', String(err));
    });
  }

  /** 正文里第一张可用图片；没有则空串 */
  private firstImageUrl(): string {
    const urls: string[] = collectPreviewImageUrls(this.sub.contents);
    return urls.length > 0 ? urls[0] : '';
  }

  build() {
    Column() {
      Text() {
        // 段首 LRM 锚定整段 LTR 对齐，避免中性昵称接 RTL 字符触发整段右对齐。
        Span(`\u200E${isolateInlineText(this.sub.author.displayName)}`)
          .fontColor(DetailTheme.SUB_REPLY_NAME)
          .fontWeight(FontWeight.Medium)
        if (this.sub.isThreadAuthor) {
          ThreadAuthorBadgeInline({ badge: this.badge });
        }
        if (this.sub.replyToName.length > 0) {
          Span(' 回复 ')
            .fontColor(DetailTheme.COMMENT_ACTION)
          Span(isolateInlineText(this.sub.replyToName))
            .fontColor(DetailTheme.SUB_REPLY_NAME)
            .fontWeight(FontWeight.Medium)
          if (this.sub.replyToIsThreadAuthor) {
            ThreadAuthorBadgeInline({ badge: this.badge });
          }
        }
        Span('：')
          .fontColor(DetailTheme.COMMENT_ACTION)

        PostContentInline({
          pieces: this.sub.contents,
          emojiSize: PREVIEW_EMOJI_SIZE,
          textColor: DetailTheme.SUB_REPLY_BODY,
          accentColor: DetailTheme.ACCENT_DARK,
          onActivate: (piece: ContentPiece): void => { openContentPiece(piece, this.getUIContext()); }
        })

        if (this.firstImageUrl().length > 0) {
          Span(` ${PREVIEW_IMAGE_HINT}`)
            .fontColor(DetailTheme.ACCENT_DARK)
            .fontWeight(FontWeight.Medium)
            .onClick(() => {
              this.onViewImage(this.firstImageUrl());
            })
        }
      }
      .fontSize(SUB_REPLY_BODY_SIZE)
      .lineHeight(`${SUB_REPLY_PREVIEW_LINE_HEIGHT}fp`)
      .maxLines(this.isPreviewCollapsed() ? SUB_PREVIEW_COLLAPSE_MAX_LINES : undefined)
      .textOverflow({ overflow: this.isPreviewCollapsed() ? TextOverflow.Ellipsis : TextOverflow.None })
      .width('100%')

      if (this.isLongPreview) {
        CollapseToggleRow({
          expanded: this.expanded,
          expandLabel: '展开',
          collapseLabel: '收起',
          textSize: 12.5,
          onToggle: (): void => { this.onToggleExpand(); }
        })
          .margin({ top: 2 })
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }
}
