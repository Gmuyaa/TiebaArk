import { visualThemeStore } from '../common/appearance/VisualThemeStore';
import { feedCardStyleStore } from '../common/appearance/FeedCardStyleStore';
import { themeModeStore } from '../common/appearance/ThemeModeStore';
import { threadLikeStore } from '../viewmodel/ThreadLikeStore';
import { PostLikeButton } from './PostLikeButton';
import { AppTheme } from '../theme/Theme';
import { ThreadCardLayout } from '../common/appearance/ThreadCardLayout';
import { CardMode } from '../common/appearance/ContainerLayout';
import { PaperLayout } from '../common/appearance/VisualTheme';
import { ContentKind, ContentPiece } from '../model/ThreadDetail';
import { emojiSrc } from '../common/emoji/EmojiSrc';
import { fontScaleStore } from '../common/appearance/FontSizeScaleStore';
import {
  clampedFontScale, FONT_SCALE_MAX_META, FONT_SCALE_MAX_TITLE, fontSizeScaleOf
} from '../common/appearance/FontSizeScale';
import { HighlightSegment, splitHighlightSegments } from '../utils/SearchFormat';
import { ThreadPreviewImages } from './ThreadPreviewImages';
import { ForumAvatarImage, forumAvatarRadius } from './ForumAvatarImage';
import { AvatarComponent } from './AvatarComponent';
import { PostContentInline } from './PostContentInline';
import { TaggedThreadText } from './TaggedThreadText';
import { materialAdapter } from '../common/material/MaterialAdapter';
import { materialManager } from '../common/material/MaterialManager';
import { MaterialSlot } from '../common/material/MaterialConfig';
import {
  motionConfig, popupMotion
} from '../common/appearance/MotionPolicy';
import { hdsEffect } from '@kit.UIDesignKit';

interface HighlightRichPiece {
  emojiUrl: string;
  text: string;
  matched: boolean;
}

let cachedEmptyCardEffect: VisualEffect | undefined = undefined;
const cachedLitCardEffects: Map<number, VisualEffect> = new Map<number, VisualEffect>();

function sharedCardVisualEffect(litType: hdsEffect.PointLightIlluminatedType, ambientOn: boolean): VisualEffect {
  if (litType !== hdsEffect.PointLightIlluminatedType.NONE && ambientOn) {
    const key: number = litType as number;
    let effect: VisualEffect | undefined = cachedLitCardEffects.get(key);
    if (effect === undefined) {
      effect = new hdsEffect.HdsEffectBuilder().pointLight({ illuminatedType: litType }).buildEffect();
      cachedLitCardEffects.set(key, effect);
    }
    return effect;
  }
  if (cachedEmptyCardEffect === undefined) {
    cachedEmptyCardEffect = new hdsEffect.HdsEffectBuilder().buildEffect();
  }
  return cachedEmptyCardEffect;
}

/** 标准帖子卡：页面传入展示值与动作，组件不发请求、不执行导航。 */
@ReusableV2
@ComponentV2
export struct ThreadPreviewCard {
  @Param tid: number = 0;
  @Param authorName: string = '';
  @Param authorAvatar: string = '';
  @Param forumName: string = '';
  @Param forumAvatar: string = '';
  @Param forumAvatarRevision: number = 0;
  /** 我的帖子复用吧内卡片布局，以吧身份替代作者身份。 */
  @Param forumIdentity: boolean = false;
  @Param headerStatus: string = '';
  @Param menuBusy: boolean = false;
  /** 仅传已确认的发帖日期；不要将最后回复时间填到作者信息中。 */
  @Param postedTime: string = '';
  @Param title: string = '';
  /** 仅吧内列表传入帖子所属独立分区名；首页/搜索/我的等外部列表保持空串不展示。 */
  @Param sectionLabel: string = '';
  @Param summary: string = '';
  @Param contentPieces: ContentPiece[] = [];
  @Event onActivateContent: (piece: ContentPiece) => void = (_piece: ContentPiece): void => {};
  @Param images: string[] = [];
  @Param originImages: string[] = [];
  @Param contentWidthHint: number = 0;
  /** 卡片形态分级：RICH（完整重内容）/ COMPACT（封面优先紧凑态）/ MICRO（极矮外屏态）。 */
  @Param cardMode: CardMode = CardMode.RICH;
  /** 是否处于多列瀑布流中；多列时强制使用圆角卡片形态，不走单列通栏底线。 */
  @Param multiColumn: boolean = false;
  /** 媒体区最大高度（vp，0 表示不额外截断）；用于落地官方 50% 屏高红线。 */
  @Param maxMediaHeightVp: number = 0;
  @Param isTop: boolean = false;
  @Param isGood: boolean = false;
  @Param isHelp: boolean = false;
  /** 搜索结果高亮关键词；空串走默认渲染，零额外开销。 */
  @Param highlightQuery: string = '';
  /** 搜索回复结果角标；为 true 时在标题前渲染轻量「回」胶囊。 */
  @Param replyBadge: boolean = false;
  /**
   * 点光源受光类型（`PointLightIlluminatedType`），默认 NONE = 不受光。官方语义：受光端只写 `illuminatedType`，
   * 光源由别处的 `pointLight({ options })` 提供。默认必须是 NONE —— 本组件有 6 处调用，只有首页入口显式开启。
   * 约束：受光组件若设置了 border 的颜色和宽度，会覆盖掉点光源效果。
   */
  @Param litType: hdsEffect.PointLightIlluminatedType = hdsEffect.PointLightIlluminatedType.NONE;
  @Local private reuseEpoch: number = 0;
  @Event onToggleLike: () => void = (): void => {};
  @Event onOpenComments: () => void = (): void => {};
  @Event onShare: () => void = (): void => {};
  @Param agreeCount: number = 0;
  @Param replyCount: number = 0;
  @Param shareCount: number = 0;
  @Param menu: MenuElement[] = [];
  @Param canOpenAuthor: boolean = false;
  @Param canOpenForum: boolean = false;
  @Event onOpenAuthor: () => void = (): void => {};
  @Event onOpenForum: () => void = (): void => {};
  @Event onOpenThread: () => void = (): void => {};
  @Event onOpenImage: (index: number) => void = (_index: number): void => {};

  aboutToReuse(): void {
    this.reuseEpoch += 1;
  }

  private metricText(label: string): string {
    const count: number = this.metricCount(label);
    return count < 0 ? '—' : `${count}`;
  }

  private cardVisualEffect(): VisualEffect {
    return sharedCardVisualEffect(this.litType, materialAdapter.ambientLightEnabled());
  }

  /** 复用正文解析器识别列表摘要里的官方表情编码，并用 `@Computed` 缓存结果避免每次渲染重复跑正则。 */
  @Computed
  get cachedSummaryPieces(): ContentPiece[] {
    if (this.summary.length === 0) {
      return [];
    }
    return ContentPiece.listFromRaw([{ type: 0, text: this.summary }]);
  }

  private titleLabels(): string[] {
    const labels: string[] = [];
    if (this.isTop) { labels.push('置顶'); }
    if (this.isGood) { labels.push('精华'); }
    if (this.isHelp) { labels.push('求助'); }
    return labels;
  }

  private metricCount(label: string): number {
    return label === '评论' ? this.replyCount : this.shareCount;
  }

  private activateMetric(label: string): void {
    if (label === '评论') { this.onOpenComments(); }
    else { this.onShare(); }
  }

  private inactiveMetricColor(): ResourceColor {
    return visualThemeStore.isPaper ? AppTheme.TEXT_SUB : AppTheme.TEXT_MUTED;
  }

  private activeLikeColor(): ResourceColor {
    return AppTheme.EMPHASIS;
  }

  /** 独立动作读取稳定观察态，避免在列表复用时捕获旧计数。 */
  @Builder
  Metric(icon: Resource, label: string) {
    Row({ space: ThreadCardLayout.METRIC_ITEM_GAP }) {
      SymbolGlyph(icon)
        .fontSize(ThreadCardLayout.METRIC_ICON_SIZE).maxFontScale(1)
        .fontColor([this.inactiveMetricColor()])
      if (label !== '分享' || this.metricCount(label) !== 0) {
        Text(this.metricText(label)).fontSize(ThreadCardLayout.METRIC_TEXT_SIZE)
          .lineHeight('15fp')
          .fontFeature('"tnum" 1')
          .fontColor(this.inactiveMetricColor())
      }
    }
    .constraintSize({ minWidth: 44 })
    .justifyContent(label === '分享' ? FlexAlign.End : FlexAlign.Start)
    // 留白放在操作项自身而非外层容器：避免加 minHeight 叠加多余空白，同时保持内容底边到卡片底边的完整点击区。
    .padding({ top: ThreadCardLayout.SECTION_GAP, bottom: this.bottomPadding(), left: 4, right: 6 })
    .clickEffect(motionConfig.clickEffect(ClickEffectLevel.MIDDLE))
    .accessibilityGroup(true)
    .id(label === '评论' ? 'thread-card-comment' : 'thread-card-share')
    .accessibilityText(label === '分享' && this.metricCount(label) === 0
      ? '分享'
      : `${label} ${this.metricCount(label) < 0 ? '数量未知' : this.metricCount(label)}`)
    .onClick(() => {
      this.activateMetric(label);
    })
  }

  private openAuthor(): void {
    if (this.canOpenAuthor) { this.onOpenAuthor(); } else { this.onOpenThread(); }
  }
  private openForum(): void {
    if (this.canOpenForum) { this.onOpenForum(); } else { this.onOpenThread(); }
  }

  /** 单卡实际宽度 < 280vp 视为窄卡（如阔直板双列），字号、内边距与摘要行数均降档。 */
  private isNarrowCard(): boolean {
    return this.multiColumn && this.contentWidthHint > 0 && this.contentWidthHint < 280;
  }

  private isFullBleed(): boolean {
    if (this.multiColumn || this.cardMode !== CardMode.RICH) {
      return false;
    }
    return visualThemeStore.isPaper || feedCardStyleStore.isFullBleed;
  }

  private sidePadding(): number {
    if (this.isNarrowCard()) { return 10; }
    return this.isFullBleed() && !visualThemeStore.isPaper
      ? ThreadCardLayout.FULL_BLEED_SIDE_PADDING : ThreadCardLayout.SIDE_PADDING;
  }

  private topPadding(): number {
    if (this.isNarrowCard()) { return 10; }
    return this.isFullBleed() && !visualThemeStore.isPaper
      ? ThreadCardLayout.FULL_BLEED_TOP_PADDING : ThreadCardLayout.TOP_PADDING;
  }

  private bottomPadding(): number {
    if (this.isNarrowCard()) { return 8; }
    return this.isFullBleed() && !visualThemeStore.isPaper
      ? ThreadCardLayout.FULL_BLEED_BOTTOM_PADDING : ThreadCardLayout.BOTTOM_PADDING;
  }

  private sectionGap(): number {
    if (this.isNarrowCard()) { return 8; }
    return visualThemeStore.isPaper ? PaperLayout.CARD_CONTENT_GAP : ThreadCardLayout.SECTION_GAP;
  }

  private titleBodyGap(): number {
    if (this.isNarrowCard()) { return 5; }
    return visualThemeStore.isPaper ? PaperLayout.CARD_TEXT_GAP : ThreadCardLayout.TITLE_BODY_GAP;
  }

  private fullBleedDividerColor(): ResourceColor {
    return themeModeStore.isDark ? '#18FFFFFF' : '#14000000';
  }

  private surfaceBackground(): ResourceColor {
    return !visualThemeStore.isPaper && feedCardStyleStore.isFullBleed ? AppTheme.BG : AppTheme.CARD;
  }

  private hasPrimaryTitle(): boolean {
    return this.title.length > 0 || this.replyBadge || this.isTop || this.isGood || this.isHelp;
  }

  private fontRatio(): number {
    return fontSizeScaleOf(fontScaleStore.pref, fontScaleStore.systemScale, fontScaleStore.customSize);
  }

  private titleFontRatio(): number {
    return clampedFontScale(this.fontRatio(), FONT_SCALE_MAX_TITLE);
  }

  private titleSize(): number {
    if (this.isNarrowCard()) { return 14.5; }
    return ThreadCardLayout.TITLE_SIZE;
  }

  private titleLine(): number {
    if (this.isNarrowCard()) { return 20; }
    return ThreadCardLayout.TITLE_LINE;
  }

  private summarySize(): number {
    if (this.isNarrowCard()) { return 12.5; }
    return this.hasPrimaryTitle() ? ThreadCardLayout.SUMMARY_SIZE : ThreadCardLayout.BODY_SIZE;
  }

  private summaryLine(): number {
    if (this.isNarrowCard()) { return 18; }
    return this.hasPrimaryTitle() ? ThreadCardLayout.SUMMARY_LINE : ThreadCardLayout.LINE_HEIGHT;
  }

  private summaryMaxLines(): number {
    if (this.isNarrowCard()) { return 4; }
    return 3;
  }

  private shouldShowSummary(): boolean {
    if (!((this.summary.length > 0 || this.contentPieces.length > 0) && this.summary !== this.title)) {
      return false;
    }
    // 窄卡下有图贴直接隐藏正文摘要，把空间留给图片；纯文字贴保留 3~4 行摘要避免卡片过扁。
    if (this.isNarrowCard() && this.images.length > 0) {
      return false;
    }
    return true;
  }

  private highlightedRichPieces(text: string): HighlightRichPiece[] {
    const pieces: ContentPiece[] = ContentPiece.listFromRaw([{ type: 0, text: text.length > 0 ? text : '\u200b' }]);
    const result: HighlightRichPiece[] = [];
    for (let i = 0; i < pieces.length; i++) {
      const piece: ContentPiece = pieces[i];
      if (piece.kind === ContentKind.EMOJI && piece.emojiUrl.length > 0) {
        result.push({ emojiUrl: piece.emojiUrl, text: '', matched: false });
      } else {
        const segments: HighlightSegment[] = splitHighlightSegments(piece.text, this.highlightQuery);
        for (let j = 0; j < segments.length; j++) {
          result.push({ emojiUrl: '', text: segments[j].text, matched: segments[j].matched });
        }
      }
    }
    return result;
  }

  @Builder
  HeaderMenu() {
    if (this.headerStatus.length > 0 || this.menu.length > 0) {
      Row({ space: 6 }) {
        if (this.headerStatus.length > 0) {
          Text(this.headerStatus).fontSize(11).fontColor(AppTheme.TEXT_SUB)
            .padding({ left: 6, right: 6, top: 2, bottom: 2 })
            .backgroundColor(AppTheme.BG).borderRadius(4)
            .maxLines(1).flexShrink(0).id('thread-card-header-status')
        }
        if (this.menu.length > 0) {
          if (this.menuBusy) {
            LoadingProgress().width(32).height(24).accessibilityText('正在处理帖子')
          } else {
            // SDK没有裸横向三点符号，复用官方圆点组合，避免文字字体的基线偏移。
            Row() {
              SymbolGlyph($r('sys.symbol.dot')).fontSize(8).maxFontScale(1).fontColor([AppTheme.TEXT_MUTED])
              SymbolGlyph($r('sys.symbol.dot')).fontSize(8).maxFontScale(1).fontColor([AppTheme.TEXT_MUTED])
              SymbolGlyph($r('sys.symbol.dot')).fontSize(8).maxFontScale(1).fontColor([AppTheme.TEXT_MUTED])
            }.width(32).height(24).justifyContent(FlexAlign.Center).alignItems(VerticalAlign.Center)
              .responseRegion({ x: -8, y: -12, width: 48, height: 48 })
              .id('thread-card-more').accessibilityGroup(true).accessibilityText('更多').bindMenu(this.menu, {
                systemMaterial: materialManager.officialOf(MaterialSlot.SHEET), transition: popupMotion()
              })
          }
        }
      }.alignItems(VerticalAlign.Center).flexShrink(0)
    }
  }

  @Builder
  IdentityHeader() {
    Row({ space: 10 }) {
      if (this.forumIdentity) {
        ForumAvatarImage({ url: this.forumAvatar, forumName: this.forumName, retryRevision: this.forumAvatarRevision,
          avatarSize: ThreadCardLayout.AVATAR_SIZE, radius: forumAvatarRadius(ThreadCardLayout.AVATAR_SIZE) })
          .id('thread-card-primary-forum-avatar').flexShrink(0).onClick(() => { this.openForum(); })
      } else {
        AvatarComponent({ url: this.authorAvatar, avatarSize: ThreadCardLayout.AVATAR_SIZE,
          fallbackName: this.authorName })
          .id('thread-card-primary-author-avatar').flexShrink(0).onClick(() => { this.openAuthor(); })
      }

      Column({ space: 2 }) {
        Row({ space: 4 }) {
          Text(this.forumIdentity
            ? (this.forumName.length > 0 ? (this.forumName.endsWith('吧') ? this.forumName : `${this.forumName}吧`) : '贴吧')
            : (this.authorName.length > 0 ? this.authorName : '贴吧用户'))
            .fontSize(this.isNarrowCard() ? 11.5 : ThreadCardLayout.AUTHOR_SIZE).fontWeight(FontWeight.Medium)
            .maxFontScale(FONT_SCALE_MAX_META)
            .lineHeight(this.isNarrowCard() ? '15fp' : '17fp')
            .fontColor(AppTheme.TEXT_MAIN)
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
            .id(this.forumIdentity ? 'thread-card-primary-author-name' : 'thread-card-author-name')
            .onClick(() => {
              if (this.forumIdentity) { this.openForum(); } else { this.openAuthor(); }
            })

          if (this.isNarrowCard()) {
            PostLikeButton({
              liked: threadLikeStore.liked(this.tid),
              count: threadLikeStore.displayCount(this.tid, this.agreeCount),
              resetKey: `${this.tid}:${this.reuseEpoch}`,
              vertical: false,
              itemGap: 3,
              iconSize: 14,
              textSize: 11,
              textLineHeight: '14fp',
              activeIconColor: this.activeLikeColor(),
              inactiveIconColor: this.inactiveMetricColor(),
              activeTextColor: this.activeLikeColor(),
              inactiveTextColor: this.inactiveMetricColor(),
              controlId: 'thread-card-like',
              minTapWidth: 28,
              buttonPadding: { top: 0, bottom: 0, left: 4, right: 0 },
              onToggle: (): void => {
                this.onToggleLike();
              }
            })
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        if (this.isNarrowCard()) {
          if (this.forumName.length > 0 && !this.forumIdentity) {
            Row({ space: 4 }) {
              ForumAvatarImage({ url: this.forumAvatar, forumName: this.forumName, retryRevision: this.forumAvatarRevision,
                avatarSize: 13, radius: 6.5 })
                .id('thread-card-forum-avatar').flexShrink(0)
              Text(this.forumName.endsWith('吧') ? this.forumName : `${this.forumName}吧`)
                .fontSize(10.5).maxFontScale(FONT_SCALE_MAX_META).fontWeight(FontWeight.Medium)
                .fontColor(visualThemeStore.isPaper ? AppTheme.ACCENT_DARK : AppTheme.TEXT_SUB)
                .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                .constraintSize({ maxWidth: '100%' })
                .id('thread-card-forum-name')
            }
            .height(18)
            .padding({ left: 3, right: 6 })
            .borderRadius(9)
            .backgroundColor(AppTheme.SURFACE_MUTED)
            .alignItems(VerticalAlign.Center)
            .accessibilityGroup(true)
            .accessibilityText(`来自 ${this.forumName.endsWith('吧') ? this.forumName : `${this.forumName}吧`}`)
            .onClick(() => { this.openForum(); })
          }
        } else if (this.postedTime.length > 0) {
          Text(this.postedTime)
            .fontSize(ThreadCardLayout.META_SIZE)
            .maxFontScale(FONT_SCALE_MAX_META)
            .lineHeight('15fp')
            .fontFeature('"tnum" 1')
            .fontColor(AppTheme.TEXT_MUTED)
            .maxLines(1)
            .accessibilityText(`发帖日期 ${this.postedTime}`)
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      if (!this.isNarrowCard()) {
        this.HeaderMenu()
      }
    }.width('100%').alignItems(VerticalAlign.Center)
  }

  @Builder
  ForumSourcePill() {
    if (this.forumName.length > 0 && !this.forumIdentity) {
      Row({ space: 5 }) {
        ForumAvatarImage({ url: this.forumAvatar, forumName: this.forumName, retryRevision: this.forumAvatarRevision,
          avatarSize: 16, radius: 8 })
          .id('thread-card-forum-avatar').flexShrink(0)
        Text(this.forumName.endsWith('吧') ? this.forumName : `${this.forumName}吧`)
          .fontSize(this.isNarrowCard() ? 11 : 12).fontWeight(FontWeight.Medium)
          .maxFontScale(FONT_SCALE_MAX_META)
          .fontColor(visualThemeStore.isPaper ? AppTheme.ACCENT_DARK : AppTheme.TEXT_SUB)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          .constraintSize({ maxWidth: '72%' })
          .id('thread-card-forum-name')
      }
      .height(this.isNarrowCard() ? 22 : 24)
      .padding({ left: 5, right: this.isNarrowCard() ? 8 : 10 })
      .borderRadius(12)
      .backgroundColor(AppTheme.SURFACE_MUTED)
      .alignItems(VerticalAlign.Center)
      .margin({ left: this.sidePadding(), top: this.sectionGap() })
      .accessibilityGroup(true)
      .accessibilityText(`来自 ${this.forumName.endsWith('吧') ? this.forumName : `${this.forumName}吧`}`)
      .onClick(() => { this.openForum(); })
    }
  }

  /** 空阅读组不参与排布，纯图卡只产生一次身份到图片的间距。 */
  private hasReadingContent(): boolean {
    return this.hasPrimaryTitle() || this.shouldShowSummary();
  }

  @Builder
  ReadingContent() {
    Column({ space: this.titleBodyGap() }) {
      if (this.hasPrimaryTitle()) {
        if (this.highlightQuery.length > 0 || this.replyBadge) {
          Stack({ alignContent: Alignment.TopStart }) {
            Text() {
              ForEach(this.highlightedRichPieces(this.title),
                (seg: HighlightRichPiece, index: number) => {
                  if (seg.emojiUrl.length > 0) {
                    ImageSpan(emojiSrc(seg.emojiUrl))
                      .width(this.titleSize()).height(this.titleSize())
                      .verticalAlign(ImageSpanAlignment.CENTER).objectFit(ImageFit.Contain)
                  } else {
                    Span(seg.text).fontColor(seg.matched ? AppTheme.ACCENT : AppTheme.TEXT_MAIN)
                  }
                }, (seg: HighlightRichPiece, index: number) => `hl-t-${index}-${seg.matched ? 1 : 0}-${seg.emojiUrl}-${seg.text}`)
            }
            .fontSize(this.titleSize())
            .maxFontScale(FONT_SCALE_MAX_TITLE)
            .fontWeight(600)
            .fontColor(AppTheme.TEXT_MAIN)
            .lineHeight(`${this.titleLine()}fp`)
            .textIndent(this.replyBadge ? `${36 * this.titleFontRatio()}vp` : '0vp')
            .maxLines(this.isNarrowCard() ? 2 : (visualThemeStore.isPaper ? 3 : 2))
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
            .accessibilityText(`${this.replyBadge ? '回复 ' : ''}${this.title}`.trim())

            if (this.replyBadge) {
              Row() {
                Text('回复')
                  .fontSize(10.5)
                  .maxFontScale(FONT_SCALE_MAX_META)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(AppTheme.ACCENT_DARK)
                  .padding({ left: 5, right: 5, top: 1.5, bottom: 1.5 })
                  .borderRadius(6)
                  .backgroundColor(AppTheme.ACCENT_LIGHT)
              }
              .height(this.titleLine() * this.titleFontRatio())
              .alignItems(VerticalAlign.Center)
              .hitTestBehavior(HitTestMode.None)
              .accessibilityLevel('no')
            }
          }
          .width('100%')
        } else {
          TaggedThreadText({ text: this.title, labels: this.titleLabels(),
            prefix: this.title.length > 0 ? this.sectionLabel : '',
            textColor: AppTheme.TEXT_MAIN,
            textSize: this.titleSize(),
            lineSize: this.titleLine(),
            weight: 600,
            maxScale: FONT_SCALE_MAX_TITLE,
            lines: this.isNarrowCard() ? 2 : (visualThemeStore.isPaper ? 3 : 2) })
        }
      }
      if (this.shouldShowSummary()) {
        if (this.highlightQuery.length > 0 && this.contentPieces.length === 0) {
          Text() {
            ForEach(this.highlightedRichPieces(this.summary),
              (seg: HighlightRichPiece, index: number) => {
                if (seg.emojiUrl.length > 0) {
                  ImageSpan(emojiSrc(seg.emojiUrl))
                    .width(this.isNarrowCard() ? 16 : 20).height(this.isNarrowCard() ? 16 : 20)
                    .verticalAlign(ImageSpanAlignment.CENTER).objectFit(ImageFit.Contain)
                } else {
                  Span(seg.text).fontColor(seg.matched
                    ? AppTheme.ACCENT
                    : (this.hasPrimaryTitle() ? AppTheme.TEXT_SUB : AppTheme.TEXT_MAIN))
                }
              }, (seg: HighlightRichPiece, index: number) => `hl-s-${index}-${seg.matched ? 1 : 0}-${seg.emojiUrl}-${seg.text}`)
          }
          .fontSize(this.summarySize())
          .fontColor(this.hasPrimaryTitle() ? AppTheme.TEXT_SUB : AppTheme.TEXT_MAIN)
          .fontWeight(FontWeight.Normal)
          .lineHeight(`${this.summaryLine()}fp`)
          .maxLines(this.summaryMaxLines())
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
        } else {
          Text() {
            if (this.contentPieces.length > 0) {
              PostContentInline({ pieces: this.contentPieces, emojiSize: this.isNarrowCard() ? 16 : 20,
                textColor: this.hasPrimaryTitle() ? AppTheme.TEXT_SUB : AppTheme.TEXT_MAIN,
                accentColor: AppTheme.ACCENT_DARK,
                onActivate: (piece: ContentPiece): void => { this.onActivateContent(piece); } })
            } else {
              // 仅返回摘要字符串的接口仍需解析官方表情；渲染与正文使用同一组件。
              PostContentInline({ pieces: this.cachedSummaryPieces, emojiSize: this.isNarrowCard() ? 16 : 20,
                textColor: this.hasPrimaryTitle() ? AppTheme.TEXT_SUB : AppTheme.TEXT_MAIN,
                accentColor: AppTheme.ACCENT_DARK,
                onActivate: (piece: ContentPiece): void => { this.onActivateContent(piece); } })
            }
          }.fontSize(this.summarySize())
            .fontColor(this.hasPrimaryTitle() ? AppTheme.TEXT_SUB : AppTheme.TEXT_MAIN)
            .fontWeight(FontWeight.Normal)
            .lineHeight(`${this.summaryLine()}fp`)
            .maxLines(this.summaryMaxLines())
            .textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
        }
      }
    }.width('100%').alignItems(HorizontalAlign.Start)
  }

  @Builder
  Content() {
    Column({ space: this.sectionGap() }) {
      if (!this.isNarrowCard()) {
        this.IdentityHeader()
      }
      if (this.hasReadingContent()) {
        this.ReadingContent()
      }
      if (this.images.length > 0) {
        Column() {
          ThreadPreviewImages({ images: this.images, originImages: this.originImages,
            fullBleed: this.isFullBleed(),
            contentWidthHint: this.contentWidthHint,
            singlePreview: this.multiColumn,
            onOpenImage: (index: number): void => { this.onOpenImage(index); } })
        }
        .width('100%')
        .constraintSize(this.maxMediaHeightVp > 0 ? { maxHeight: this.maxMediaHeightVp } : {})
        .clip(this.maxMediaHeightVp > 0)
      }

    }.width('100%').alignItems(HorizontalAlign.Start)
      .padding({ left: this.sidePadding(), right: this.sidePadding() })
  }

  private compactDisplayTitle(): string {
    return this.title.length > 0 ? this.title : this.summary;
  }

  private compactAuthorText(): string {
    if (this.forumIdentity) {
      return this.forumName.length > 0 ? (this.forumName.endsWith('吧') ? this.forumName : `${this.forumName}吧`) : '贴吧';
    }
    return this.authorName.length > 0 ? this.authorName : '贴吧用户';
  }

  /** 超紧凑外屏态（MICRO）：左小图缩略 + 右 2 行标题 + 极简作者/点赞数，避免短屏截断。 */
  @Builder
  MicroCard() {
    Row({ space: 10 }) {
      if (this.images.length > 0) {
        Stack({ alignContent: Alignment.BottomEnd }) {
          Image(this.images[0])
            .width(72)
            .height(72)
            .objectFit(ImageFit.Cover)
            .borderRadius(10)
          if (this.images.length > 1) {
            Text(`+${this.images.length}`)
              .fontSize(10)
              .fontColor('#FFFFFFFF')
              .padding({ left: 4, right: 4, top: 1, bottom: 1 })
              .borderRadius(4)
              .backgroundColor('#88000000')
              .margin({ right: 4, bottom: 4 })
          }
        }
        .flexShrink(0)
      }
      Column({ space: 6 }) {
        Text(this.compactDisplayTitle())
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(AppTheme.TEXT_MAIN)
          .lineHeight(19)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
        Row({ space: 6 }) {
          Text(this.compactAuthorText())
            .fontSize(11)
            .fontColor(AppTheme.TEXT_MUTED)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
          Text(`${threadLikeStore.displayCount(this.tid, this.agreeCount)}`)
            .fontSize(11)
            .fontFeature('"tnum" 1')
            .fontColor(threadLikeStore.liked(this.tid) ? this.activeLikeColor() : this.inactiveMetricColor())
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .padding({ left: 10, right: 10, top: 10, bottom: 10 })
    .borderRadius(12)
    .backgroundColor(AppTheme.CARD)
    .onClick(() => { this.onOpenThread(); })
  }

  /** 封面优先紧凑态（COMPACT）：单张主封面图（多图 +N 角标）+ 2 行标题 + 单行作者与点赞。 */
  @Builder
  CompactCard() {
    Column({ space: 8 }) {
      if (this.images.length > 0) {
        Stack({ alignContent: Alignment.BottomEnd }) {
          Image(this.images[0])
            .width('100%')
            .constraintSize({
              minHeight: 110,
              maxHeight: this.maxMediaHeightVp > 0 ? this.maxMediaHeightVp : 260
            })
            .objectFit(ImageFit.Cover)
            .borderRadius({ topLeft: ThreadCardLayout.RADIUS, topRight: ThreadCardLayout.RADIUS })
          if (this.images.length > 1) {
            Text(`+${this.images.length}`)
              .fontSize(11)
              .fontWeight(FontWeight.Medium)
              .fontColor('#FFFFFFFF')
              .padding({ left: 6, right: 6, top: 2, bottom: 2 })
              .borderRadius(6)
              .backgroundColor('#88000000')
              .margin({ right: 8, bottom: 8 })
          }
        }
        .width('100%')
        .clip(true)
      }
      Column({ space: 6 }) {
        if (this.compactDisplayTitle().length > 0) {
          Text(this.compactDisplayTitle())
            .fontSize(this.isNarrowCard() ? 14 : 15)
            .maxFontScale(1.15)
            .fontWeight(FontWeight.Medium)
            .fontColor(AppTheme.TEXT_MAIN)
            .lineHeight(this.isNarrowCard() ? 19 : 21)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
        }
        Row({ space: 6 }) {
          AvatarComponent({ url: this.authorAvatar, avatarSize: 18, fallbackName: this.compactAuthorText() })
            .flexShrink(0)
          Text(this.compactAuthorText())
            .fontSize(this.isNarrowCard() ? 11 : 12)
            .maxFontScale(1.15)
            .fontColor(AppTheme.TEXT_MUTED)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
          PostLikeButton({
            liked: threadLikeStore.liked(this.tid),
            count: threadLikeStore.displayCount(this.tid, this.agreeCount),
            resetKey: `${this.tid}:${this.reuseEpoch}`,
            vertical: false,
            itemGap: 4,
            iconSize: 14,
            textSize: 11,
            textLineHeight: '14fp',
            activeIconColor: this.activeLikeColor(),
            inactiveIconColor: this.inactiveMetricColor(),
            activeTextColor: this.activeLikeColor(),
            inactiveTextColor: this.inactiveMetricColor(),
            controlId: 'thread-card-like',
            minTapWidth: 32,
            buttonPadding: { top: 2, bottom: 2, left: 2, right: 2 },
            onToggle: (): void => { this.onToggleLike(); }
          })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
      }
      .width('100%')
      .padding({ left: 10, right: 10, top: this.images.length > 0 ? 0 : 10, bottom: 10 })
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .borderRadius(ThreadCardLayout.RADIUS)
    .backgroundColor(AppTheme.CARD)
    .clickEffect(motionConfig.clickEffect(ClickEffectLevel.LIGHT))
    .visualEffect(this.cardVisualEffect())
    .onClick(() => { this.onOpenThread(); })
  }

  build() {
    if (this.cardMode === CardMode.MICRO) {
      this.MicroCard()
    } else if (this.cardMode === CardMode.COMPACT) {
      this.CompactCard()
    } else {
    Column() {
      this.Content()
      if (this.isNarrowCard()) {
        Row({ space: 6 }) {
          if (this.forumName.length > 0 && !this.forumIdentity) {
            Row({ space: 4 }) {
              ForumAvatarImage({ url: this.forumAvatar, forumName: this.forumName, retryRevision: this.forumAvatarRevision,
                avatarSize: 14, radius: 7 })
                .id('thread-card-narrow-forum-avatar').flexShrink(0)
              Text(this.forumName.endsWith('吧') ? this.forumName : `${this.forumName}吧`)
                .fontSize(10.5).maxFontScale(FONT_SCALE_MAX_META).fontWeight(FontWeight.Medium)
                .fontColor(visualThemeStore.isPaper ? AppTheme.ACCENT_DARK : AppTheme.TEXT_SUB)
                .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                .id('thread-card-narrow-forum-name')
            }
            .height(20)
            .padding({ left: 3, right: 7 })
            .borderRadius(10)
            .backgroundColor(AppTheme.SURFACE_MUTED)
            .alignItems(VerticalAlign.Center)
            .constraintSize({ maxWidth: '68%' })
            .accessibilityGroup(true)
            .accessibilityText(`来自 ${this.forumName.endsWith('吧') ? this.forumName : `${this.forumName}吧`}`)
            .onClick(() => { this.openForum(); })
          } else if (this.authorName.length > 0) {
            Row({ space: 4 }) {
              AvatarComponent({ url: this.authorAvatar, avatarSize: 14, fallbackName: this.authorName })
                .id('thread-card-narrow-author-avatar').flexShrink(0)
              Text(this.authorName)
                .fontSize(10.5).maxFontScale(FONT_SCALE_MAX_META).fontWeight(FontWeight.Medium)
                .fontColor(visualThemeStore.isPaper ? AppTheme.ACCENT_DARK : AppTheme.TEXT_SUB)
                .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                .id('thread-card-narrow-author-name')
            }
            .height(20)
            .padding({ left: 3, right: 7 })
            .borderRadius(10)
            .backgroundColor(AppTheme.SURFACE_MUTED)
            .alignItems(VerticalAlign.Center)
            .constraintSize({ maxWidth: '68%' })
            .accessibilityGroup(true)
            .accessibilityText(`作者 ${this.authorName}`)
            .onClick(() => { this.openAuthor(); })
          }
          Blank()
          PostLikeButton({
            liked: threadLikeStore.liked(this.tid),
            count: threadLikeStore.displayCount(this.tid, this.agreeCount),
            resetKey: `${this.tid}:${this.reuseEpoch}`,
            vertical: false,
            itemGap: 3,
            iconSize: 14,
            textSize: 11,
            textLineHeight: '14fp',
            activeIconColor: this.activeLikeColor(),
            inactiveIconColor: this.inactiveMetricColor(),
            activeTextColor: this.activeLikeColor(),
            inactiveTextColor: this.inactiveMetricColor(),
            controlId: 'thread-card-like',
            minTapWidth: 28,
            buttonPadding: { top: 2, bottom: 2, left: 4, right: 0 },
            onToggle: (): void => {
              this.onToggleLike();
            }
          })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        .padding({ left: this.sidePadding(), right: this.sidePadding(), top: this.sectionGap(), bottom: this.bottomPadding() })
      } else {
        this.ForumSourcePill()
        Row() {
          Row({ space: 10 }) {
            PostLikeButton({
              liked: threadLikeStore.liked(this.tid),
              count: threadLikeStore.displayCount(this.tid, this.agreeCount),
              resetKey: `${this.tid}:${this.reuseEpoch}`,
              vertical: false,
              itemGap: ThreadCardLayout.METRIC_ITEM_GAP,
              iconSize: ThreadCardLayout.METRIC_ICON_SIZE,
              textSize: ThreadCardLayout.METRIC_TEXT_SIZE,
              textLineHeight: '15fp',
              activeIconColor: this.activeLikeColor(),
              inactiveIconColor: this.inactiveMetricColor(),
              activeTextColor: this.activeLikeColor(),
              inactiveTextColor: this.inactiveMetricColor(),
              controlId: 'thread-card-like',
              minTapWidth: 44,
              buttonPadding: { top: ThreadCardLayout.SECTION_GAP, bottom: this.bottomPadding(), left: 4, right: 6 },
              onToggle: (): void => {
                this.onToggleLike();
              }
            })
            this.Metric($r('sys.symbol.message'), '评论')
          }.alignItems(VerticalAlign.Center)
          Blank()
          this.Metric($r('sys.symbol.share'), '分享')
        }.width('100%')
          .padding({ left: this.sidePadding() - 4, right: this.sidePadding() - 4 })
          .id('thread-card-metrics')
      }
      if (!this.multiColumn && !visualThemeStore.isPaper && feedCardStyleStore.isFullBleed) {
        Divider()
          .strokeWidth(0.5)
          .color(this.fullBleedDividerColor())
          .margin({ left: this.sidePadding(), right: this.sidePadding() })
      }
    }.width('100%').alignItems(HorizontalAlign.Start)
      .padding({ top: this.topPadding() })
      .borderRadius(this.isFullBleed() ? 0 : ThreadCardLayout.RADIUS)
      .backgroundColor(this.surfaceBackground())
      .clickEffect(this.isFullBleed() ? null : motionConfig.clickEffect(ClickEffectLevel.LIGHT))
      .border(visualThemeStore.isPaper && !this.multiColumn ? { width: { bottom: 0.5 }, color: AppTheme.DIVIDER } : { width: 0 })
      // 受光端：只声明"可以被照亮"，光源在发帖按钮上。
      .visualEffect(this.cardVisualEffect())
      .onClick(() => { this.onOpenThread(); })
    }
  }
}
