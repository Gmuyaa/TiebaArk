import { EmojiPickerPanel } from '../components/EmojiPickerPanel';
import { emojiPanelHeight as sharedEmojiPanelHeight, emojiPanelGridHeight,
  emojiPanelDialogOptions } from '../components/EmojiPanelDialog';
import { CloseIcon } from '../components/CloseIcon';
import { VisualThemeStore, visualThemeStore } from '../common/appearance/VisualThemeStore';
import { TaggedThreadText } from '../components/TaggedThreadText';
import { PaperLayout } from '../common/appearance/VisualTheme';
import { ThreadCardLayout } from '../common/appearance/ThreadCardLayout';
import { CardSurfaceStyle } from '../common/appearance/CardSurfaceStyle';
import { UiLayout } from '../common/appearance/UiLayout';
import { PageState, ListFooter } from '../components/PageState';
import { ThemeModeStore, themeModeStore } from '../common/appearance/ThemeModeStore';
import { windowBreakpoint } from '../common/appearance/WindowBreakpointStore';
import {
  containerEffectiveListWidthVp, containerReadingMaxCapVp, containerReadingMaxWidth, resolveContainerWidthVp
} from '../common/appearance/ContainerLayout';
import { ForumLevelBadge } from '../components/ForumLevelBadge';
import { UserGrowthBadge } from '../components/UserGrowthBadge';
import { forumLevelStore } from '../common/appearance/ForumLevelStore';
import { threadBadgeStore } from '../common/appearance/ThreadBadgeStore';
import { PullRefreshHeader, PULL_REFRESH_OFFSET } from '../components/RefreshSpinner';
import { FollowButton } from '../components/FollowButton';
import { PostLikeButton } from '../components/PostLikeButton';
import {
  CommentTarget, commentShareLink, commentText, mainPostCommentTarget, postCommentTarget, subCommentTarget
} from '../model/CommentAction';
import {
  ShareCardContent, ShareCardKind, buildThreadShareUrl, formatCardBody,
  formatForumShareTitle, formatShareDescription, formatShareTitle
} from '../model/SharePayload';
import { CommentActionHost } from '../components/CommentActionHost';
import {
  CommentActionRequest, CommentActionSheetContent, CommentActionSheetState
} from '../components/CommentActionSheet';
import { ShareCardPreviewContent, ShareCardSheetState } from '../components/ShareCardPreviewSheet';
/**
 * 帖子详情页：只负责展示与发起已有阅读动作，分页、楼中楼分页、排序筛选、跳层、回顶与图片查看器都交给
 * ThreadDetailVM；点赞/收藏/回复走 VM 的乐观更新 + 服务端写接口，未登录时如实提示而不是伪造成成功。
 */

import { openUserByIdentity } from '../navigation/UserNavigation';
import { common } from '@kit.AbilityKit';
import { VoicePlayer } from '../components/VoicePlayer';
import { VideoPlayer } from '../components/VideoPlayer';
import { ThreadPollCard } from '../components/ThreadPollCard';
import { ThreadAuthorBar, ThreadMoreMenu } from '../components/ThreadDetailHeader';
import { videoPlayback } from '../viewmodel/VideoPlaybackVM';
import { voicePlayback } from '../viewmodel/VoicePlaybackVM';
import {
  ShareWebPageOptions, openShareLinkInBrowser, shareWebPage
} from '../utils/SystemShare';
import { SCROLL_TO_TOP_GLIDE_ANIMATION, TwoStageScrollToTop } from '../utils/SmoothScrollToTop';
import { PostContentInline } from '../components/PostContentInline';
import { RiskVerifySheet } from '../components/RiskVerifySheet';
import { openContentPiece } from '../navigation/ContentNavigation';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

import { ContainerReader, FrameCallback, LengthMetrics, Size, promptAction, UIUtils, window, display } from '@kit.ArkUI';

import { HdsNavDestination } from '@kit.UIDesignKit';
import { topBarBlurStore } from '../common/appearance/TopBarBlurStore';
import { buildDisabledHdsTitleBarStyle, buildHdsTitleBarBlurStyle } from '../common/appearance/TopBarBlurStyleBuilder';
import {
  STATUS_BAR_FOG_FEATHER_VP,
  TOP_BAR_FOG_FEATHER_VP,
  TOP_BAR_FOG_SCROLL_THRESHOLD_VP,
  TopBarFogScrim
} from '../components/TopBarBlurScrim';
import {
  ContentBlock, ContentImage, ContentKind, ContentPiece, PostItem, ReplySortType, SubPostItem, UserBrief,
  ThreadReplyPermission, ThreadReplyPermissionOption, THREAD_REPLY_PERMISSION_OPTIONS,
  REPLY_EMOTICON_CODES, collectPreviewImageUrls, collectViewerImages, emojiCodeFromReplyToken, emojiImageUrl,
  forumChipText, groupContentBlocks,
  isOnlyAuthorSort, isReverseReplySort, resolveForumName, subPostsHaveThreadAuthor
} from '../model/ThreadDetail';
import { ViewerImage, bodyTransitionKey, isGifBodyImage } from '../model/ImageLoadPolicy';
import {
  DETAIL_REPLY_CACHED_COUNT, DETAIL_REPLY_PREFETCH_LEAD, DETAIL_WARM_DELAY_MS,
  shouldPrefetchByIndex, shouldWarmFirstPage
} from '../model/InfiniteScrollPrefetch';
import { formatCommentTime } from '../model/TimeFormatter';
import { emojiSrc } from '../common/emoji/EmojiSrc';
import { POST_BODY_SIZE, POST_BODY_LINE_HEIGHT, POST_NICKNAME_SIZE, POST_TITLE_SIZE,
  POST_TITLE_LINE_HEIGHT, COMMENT_BODY_SIZE, COMMENT_BODY_LINE_HEIGHT, COMMENT_NICKNAME_SIZE,
  SUB_REPLY_BODY_SIZE, SUB_REPLY_LINE_HEIGHT } from '../common/appearance/PostTypography';
import { FONT_SCALE_MAX_CHROME, FONT_SCALE_MAX_TITLE } from '../common/appearance/FontSizeScale';
import { CARD_IMAGE_GAP, FULL_BLEED_IMAGE_GAP } from '../model/HomeFeedPresentation';
import { MemePicItem } from '../model/MemeEmoji';
import { FloorJumpResult, FloorJumpStatus, ThreadDetailVM } from '../viewmodel/ThreadDetailVM';
import { buildViewportAnchorFromList, CommentViewportAnchor } from '../model/CommentInsertAnchor';
import { AgreeState } from '../viewmodel/AgreeActionVM';
import { MyListVM } from '../viewmodel/MyListVM';
import { ReplyImagesVM } from '../viewmodel/ReplyImagesVM';
import { UploadedPostImage } from '../model/ImageUpload';
import { ReplyEditorContent } from '../model/ReplyEditor';
import { readEmojiEditor, updateEmojiEditorTextColor } from '../utils/EmojiEditor';
import { authSession } from '../auth/AuthSession';
import { BrowseProgress, readBrowseProgress, saveBrowseProgress } from '../utils/BrowseHistory';
import {
  clearReplyDraft, loadReplyDraft, peekReplyDraft, saveReplyDraft, warmReplyDrafts
} from '../utils/DraftStore';
import { ERRNO_THREAD_DELETED } from '../api/ThreadApi';
import { AgreeObjType } from '../net/TiebaParams';
import { ImageViewer } from '../components/ImageViewer';
import { ImageTransitionGallery, closeImageTransition } from '../components/ImageTransition';
import { ImageTransitionGalleryScope } from '../components/ImageTransitionGalleryScope';
import { GlassBackButton } from '../components/GlassBackButton';
import { ThreadPopupButton } from '../components/ThreadPopupButton';
import { ThreadCommentPermissionSheet, ThreadJumpFloorDialog } from '../components/ThreadDetailDialogs';
import {
  CommentRiskWarningContent, commentRiskWarningDialogOptions
} from '../components/CommentRiskWarningDialog';
import {
  COMMENT_LOGIN_REQUIRED_TOAST, CommentEntryAction, resolveCommentEntryAction,
  shouldPersistWarningDisabled
} from '../model/CommentRiskWarning';
import { commentRiskWarningStore } from '../utils/CommentRiskWarningStore';
import { GlassCircleButton } from '../components/GlassCircleButton';
import { THREAD_ACTION_BUTTON_SIZE, floatingButtonHitRegion } from '../model/SmartReach';
import { PostImageFlow } from '../components/PostImageFlow';
import { readingViewerIndex } from '../model/PostImageLayout';
import { smartReachStore } from '../common/appearance/SmartReachStore';
import { ReplyItem, replyReuseId } from '../components/ReplyItem';
import { CollapseToggleRow } from '../components/CollapseToggleRow';
import { FloatingCollapsePill } from '../components/FloatingCollapsePill';
import {
  COLLAPSE_FADE_HEIGHT_VP, CollapseSurface, FloatingCollapseCandidate, FloatingCollapseKind,
  FloatingCollapseTarget, MAIN_POST_COLLAPSED_HEIGHT_VP, addPidToList, collapseFadeColors,
  isMainPostCollapsible, removePidFromList, selectFloatingCollapseCandidate,
  shouldShowMainPostFloatingCollapse
} from '../model/LongTextCollapse';
import { ModernThreadPreviewImage } from '../components/ThreadPreviewImages';
import {
  modernFeedColumns, modernFeedGapForColumns, modernFeedPreviewIndices
} from '../model/FeedImageLayout';
import { AvatarComponent } from '../components/AvatarComponent';
import { ForumAvatarImage, forumAvatarRadius } from '../components/ForumAvatarImage';
import { ForumTitlePill } from '../components/ForumTitlePill';
import { formatCount, formatForumCount } from '../model/UserProfile';
import { ThreadAuthorBadge } from '../components/ThreadAuthorBadge';
import { UserBawuBadge } from '../components/RoleBadge';
import { SubReplyDetailSheet } from '../components/SubReplyDetailSheet';
import { AppTheme as BrandTheme, DetailTheme as AppTheme } from '../theme/Theme';
import { STATUS_BAR_FALLBACK_VP, readStatusBarVp } from '../utils/SafeArea';
import { materialManager } from '../common/material/MaterialManager';
import {
  motionConfig, motionDuration, motionLikeBounceEffect, motionSwiperCurve, popupMotion
} from '../common/appearance/MotionPolicy';
import { haptics } from '../common/appearance/Haptics';
import { homeNavigationHideStore } from '../common/appearance/HomeNavigationHideStore';
import { MaterialTabs } from '../components/MaterialTabs';
import { MaterialSlot } from '../common/material/MaterialConfig';
// 底部操作栏样式：设置页「鸿蒙特性设置」可切，`@Trace` 下一帧生效。
import { ThreadActionBarStyle } from '../common/appearance/ThreadActionBarStyle';
import { threadActionBarStore } from '../common/appearance/ThreadActionBarStore';
import { threadDetailStyleStore } from '../common/appearance/ThreadDetailStyleStore';
import { NavigationService, ThreadDetailParams } from '../navigation/AppNavigation';

/**
 * 正文行内表情边长（vp）：正文字号 15、行高 23.25，21 与汉字等高略大又不撑高行
 * （撑高会让含表情的行与纯文字行行距一跳一跳）。
 */
const BODY_EMOJI_SIZE: number = 21;

/** 帖子操作胶囊内容高（vp），与首页悬浮底栏导航（BAR_CONTENT_H = 56）保持同高 */
const ACTION_PILL_HEIGHT: number = 56;
/** 顶栏右上角「分享 + 更多」合并长条胶囊尺寸（vp），高与返回圆钮保持一致 */
const TOP_ACTION_PILL_HEIGHT: number = 40;
const TOP_ACTION_PILL_WIDTH: number = 74;
/** 底部三操作（回复/点赞/收藏）胶囊宽（vp）：左右各配 56vp 独立圆钮 + 10vp 间距，总宽 312vp */
const ACTION_TRIPLE_PILL_WIDTH: number = 180;
/** 底部三操作胶囊与左右独立圆钮之间的间距（vp） */
const ACTION_BAR_ITEM_GAP: number = 10;
/** 平板双栏左侧三操作胶囊宽（vp） */
const DUAL_PANE_ACTION_PILL_WIDTH: number = 156;
/** 胶囊圆角（vp）= 高度的一半 */
const ACTION_PILL_RADIUS: number = 28;
const ACTION_TRIPLE_PADDING: number = 8;
/** 底部行距屏底的边距（vp） */
const BOTTOM_BAR_BOTTOM_MARGIN: number = 24;
/** 评论区筛选 / 排序双态胶囊尺寸（vp） */
const REPLY_CAPSULE_HEIGHT: number = 32;
const REPLY_CAPSULE_PAD: number = 3;
const REPLY_CAPSULE_THUMB_HEIGHT: number = REPLY_CAPSULE_HEIGHT - REPLY_CAPSULE_PAD * 2;
const REPLY_CAPSULE_ITEM_WIDTH: number = 50;
/** 回复输入弹窗占位文案 */
const REPLY_INPUT_PLACEHOLDER: string = '写评论…';

/** 弹窗左右外边距（vp）：与顶栏「更多」按钮外侧 padding(12) 同值 */
const REPLY_SHEET_SIDE_MARGIN: number = 12;
const REPLY_SHEET_BOTTOM_GAP: number = 8;
const REPLY_SHEET_RADIUS: number = 16;
/** 输入框最小高度（vp）= 两行（lineHeight 22 × 2）+ 上下内边距 16 */
const REPLY_INPUT_MIN_H: number = 60;
/** 输入框默认最大高度（vp）：约 7–8 行文字，兼顾单张行内插图与长评论内部滚动 */
const REPLY_INPUT_MAX_H: number = 180;
/** 回复弹窗固定外框高（vp）：上下内边距 24 + 工具行 32 + 快捷表情行 28 + 两处行间距 16 */
const REPLY_SHEET_BASE_CHROME_H: number = 100;
const REPLY_SHEET_TOP_MARGIN: number = 16;
const REPLY_SHEET_KEYBOARD_AVOID_GAP: number = 16;
const REPLY_TARGET_LINE_H: number = 28;
const REPLY_IMAGE_LIST_CHROME_H: number = 120;
const REPLY_UPLOAD_STATUS_CHROME_H: number = 26;
/** 工具行三入口的间隙（vp）：图标盒 32 + 间隙 20 = 中心距 52。写成间隙而非中心距，否则加上「发布」放不下 */
const REPLY_TOOL_GAP: number = 20;
/** 「发布」按钮宽（vp）；高度按可点性抬到 32，18vp 点不中 */
const REPLY_PUBLISH_W: number = 92;
const REPLY_PUBLISH_H: number = 32;
/** 输入框内嵌表情的 ImageSpan 尺寸（vp）：约两倍行高，与文本基线自然对齐 */
const REPLY_EMOJI_INLINE: number = 22;

const REPLY_EMOTICON_QUICK_CODES: number[] = REPLY_EMOTICON_CODES.slice(0, 7);
/** 常用表情行图标的显示边长（vp）：取整 28 保可点性 */
const REPLY_QUICK_EMOJI_SIZE: number = 28;

const REPLY_INPUT_PANEL_GAP: number = 16;
/** 面板升降动画：跟手且避免键盘收起后长时间留白 */
const REPLY_PANEL_TRANSITION_MS: number = 220;

function replyImageSize(image: UploadedPostImage): [number, number] {
  const scale: number = Math.min(160 / image.width, 112 / image.height);
  return [Math.max(1, Math.floor(image.width * scale)), Math.max(1, Math.floor(image.height * scale))];
}

/**
 * 单条回复的最大字数：先在输入阶段截断并给出计数，比写满一篇才发现被服务端拒要好。
 * 服务端另有自己的限制，真被拒时 VM 会把服务端给的原因原样透出来。
 */
const REPLY_MAX_LENGTH: number = 500;

/**
 * 弹出菜单的系统材质走 popup 选项里的 `systemMaterial`（`PopupCommonOptions.systemMaterial`，@since 26.0.0），
 * 不是普通组件的 `CommonMethod.systemMaterial`（那在本机真机上是空操作，TD-12）。
 * 该通道确实生效但只到"弱玻璃"（无折射 / 高光 / 边缘光学）；厚度经 SHEET 槽位读取，跟随系统时默认 THICK。
 */

class ThreadCommentsFrame extends FrameCallback {
  private ready: () => void;
  constructor(ready: () => void) { super(); this.ready = ready; }
  onIdle(_timeLeft: number): void { this.ready(); }
}

@ComponentV2
export struct ThreadDetailPage {
  private commentsJumpPending: boolean = false;
  private commentsFramePending: boolean = false;
  private commentsActive: boolean = false;
  @Local pullRefreshDragging: boolean = false;
  private pullOverDragLatched: boolean = false;
  @Local private mainLikeEffectTrigger: number = 0;
  @Local private mainStoreEffectTrigger: number = 0;

  @Param routeParams: ThreadDetailParams | undefined = undefined;

  @Local vm: ThreadDetailVM = new ThreadDetailVM();
  /** 从列表进入时，以列表页已经归一化的回复数为准；直接打开详情时为 -1 */
  @Local sourceReplyCount: number = -1;
  /** 正在全屏查看的图片地址；空串表示查看器未挂载 */
  @Local viewerUrl: string = '';
  /** 正在预览的同一楼层图片集合与初始位置 */
  @Local viewerUrls: string[] = [];
  @Local viewerItems: ViewerImage[] = [];
  @Local viewerIndex: number = 0;
  // 标题栏单独控制：恢复材质必须先于图片关闭动画同步落地。
  @Local viewerHidesTitleBar: boolean = false;
  @Local refreshing: boolean = false;
  /** 非零表示正在展开该一级回复的全屏回复详情面板 */
  @Local subDetailPid: number = 0;
  /** 面板展开后要自动定位的目标楼中楼子回复 id */
  @Local subDetailTargetPid: number = 0;
  /** 回复详情面板是否可见。内容层关闭后要在 onDisappear 里同步回落 */
  @Local showSubSheet: boolean = false;
  @Local private subSheetCloseTrigger: number = 0;
  private pendingUser: UserBrief | undefined = undefined;
  /**
   * 底部操作栏「弹出式」菜单可见性。`bindPopup` 的 `show` 是单向的（不是 `$$`），
   * 点外部 / 按系统 Back 关闭时系统不回写状态，必须用 `onStateChange` 自己同步，否则下次再点不再弹出。
   */
  @Local popupMenuShow: boolean = false;
  /** 外层原生 Swiper（全部 ↔ 楼主）实时进度 0..1，直接驱动胶囊滑块 1:1 跟手 */
  @Local private filterSwipeProgress: number = 0;
  /** 内层原生 Swiper（正序 ↔ 倒序）选中索引 0/1 */
  @Local private orderThumbIndex: number = 0;
  @Local private replySwiperWidthVp: number = 360;
  @Local private postListAreaHeight: number = 0;
  @Local private threadIntroHeight: number = 0;
  private replySummaryHeight: number = 48;
  @Local private mainPostCollapsed: boolean = false;
  @Local private mainBodyExpandedHeight: number = 0;
  @Local private expandedCommentPids: number[] = [];
  @Local private floatingCollapseKind: FloatingCollapseKind = FloatingCollapseKind.NONE;
  @Local private floatingCollapsePid: number = 0;
  private floatingCollapseIndex: number = -1;
  private collapseProbeTimer: number = -1;
  private filterSwiperController: SwiperController = new SwiperController();
  private allOrderSwiperController: SwiperController = new SwiperController();
  private authorOrderSwiperController: SwiperController = new SwiperController();
  /** 列表首可见项下标（由 onScrollIndex 驱动），用于底栏评论数 / 两段回顶切换 */
  @Local listStartIndex: number = 0;
  /** 是否刚触发“回到评论区顶部”，供第二次点击直接回到帖子顶部 */
  @Local atCommentsTopStage: boolean = false;
  private commentsTopLatchUntil: number = 0;
  @Local popupViewportWidth: number = 0;
  @Local popupViewportHeight: number = 0;
  @Local pageVisible: boolean = true;

  /**
   * 底部手势区（导航条）高度（vp）：由官方避让区接口运行时读出，不能写死 —— 换机型或切成三键导航后必然错位。
   * 取不到时保持 0，由使用方用视觉间距兜底。
   */
  @Local safeBottomVp: number = 0;

  @Local keyboardVp: number = 0;
  /** 最近一次真实键盘高度；键盘收起后仍用于表情面板和输入卡片的等高定位。 */
  @Local lastKeyboardVp: number = 0;
  /** 键盘避让监听的窗口与回调引用（`aboutToDisappear` 注销用；未注册时为 null） */
  private avoidWin: window.Window | null = null;
  private keyboardWatchSeq: number = 0;
  private keyboardAreaCb: ((data: window.AvoidAreaOptions) => void) | null = null;

  @Local statusBarH: number = STATUS_BAR_FALLBACK_VP;
  @Local private topFogVisible: boolean = false;

  @Local titleBarH: number = STATUS_BAR_FALLBACK_VP + 52;
  @Local showJump: boolean = false;
  @Local jumpText: string = '';

  @Local showReply: boolean = false;
  @Local private showCommentRiskWarning: boolean = false;
  private commentRiskWarningDialogId: number = 0;
  private commentRiskWarningDialogSeq: number = 0;
  private pendingRiskReplyPid: number = 0;
  private pendingRiskReplySubPost: SubPostItem | undefined = undefined;

  @Local screenWvp: number = 0;
  @Local navBarWidth: number = 0;
  @Local private containerSize: Size = { width: 0, height: 0 };
  @Local private containerWidthBp: WidthBreakpoint = WidthBreakpoint.WIDTH_SM;
  /** 屏幕密度（px/vp），方阵瓦片按源图原始像素计算解码预算用 */
  private screenDensity: number = 1;
  /** 回复弹窗句柄；0 表示未打开。页面销毁时关闭弹窗，避免其生命周期超出页面。 */
  private replyDialogId: number = 0;
  /** 表情态卡片使用固定屏幕位置，不随输入法开合移动。 */
  private replyCardPinned: boolean = false;
  /** 替换弹窗尚未打开完成时阻止第二次替换。 */
  private replyCardSwitching: boolean = false;
  /** 从表情面板点输入框后，等待键盘升起期间不把卡片落回屏底。 */
  private replyAwaitKeyboard: boolean = false;

  private dismissVetoUntilMs: number = 0;
  /** 打开代次（序号守卫，见 `openReplyDialog`）：每次打开/关闭自增，作废在途回调 */
  private replyDialogSeq: number = 0;

  private emojiDialogId: number = 0;
  private emojiDialogOpening: boolean = false;
  /** 面板弹窗的代次守卫（同 `replyDialogSeq` 的道理） */
  private emojiDialogSeq: number = 0;
  /**
   * 回复内容的纯文本镜像（RichEditor 化后）：表情以 token（`#25`）计入，由 `syncReplyMirror()` 每次变化后刷新；
   * 只喂字数计数与提交校验，不回写输入框。
   */
  @Local replyText: string = '';
  @Local mainReplyDraft: string = '';
  @Local resumeFloor: number = 0;
  @Local resumingFloor: boolean = false;
  @Local replyImages: ReplyImagesVM = new ReplyImagesVM();
  private replyEditEpoch: number = 0;
  private replyDraftTimer: number = -1;
  private insertVisibilityTimer: number = -1;
  private replyReconcileTimer: number = -1;
  @Local private threadScrollHidden: boolean = false;
  private threadScrollAccumY: number = 0;
  private trackedFloor: number = 0;
  private trackedPid: number = 0;
  private progressSaveTimer: number = -1;
  private resumeHideTimer: number = -1;
  private rebuildingReply: boolean = false;
  private videoFullscreen: boolean = false;
  @Local videoMode: boolean = false;
  @Local videoComments: boolean = false;
  /**
   * 回复目标楼层 pid：0 = 对主帖发表一级评论，>0 = 回复某一层楼；子评论再由 replyTargetSubPost 指定。
   */
  @Local replyTargetPid: number = 0;
  /** 回复目标的作者昵称，资料暂不可用时作为提示行回退。 */
  @Local replyTargetName: string = '';
  /** 回复某条楼中楼时，独立保留子评论；replyTargetPid 仍指所属父楼层。 */
  @Local replyTargetSubPost: SubPostItem | undefined = undefined;

  @Local showEmojiPanel: boolean = false;

  @Local emojiTab: number = 0;

  richCtl: RichEditorController = new RichEditorController();
  private replyEditorReady: boolean = false;
  @Local visualSettings: VisualThemeStore = visualThemeStore;
  @Local themeSettings: ThemeModeStore = themeModeStore;

  @Monitor('visualSettings.theme', 'themeSettings.isDark')
  refreshReplyEditorColors(): void {
    if (!this.replyEditorReady || this.rebuildingReply) { return; }
    this.richCtl.setTypingStyle({ fontColor: AppTheme.TEXT_MAIN });
    updateEmojiEditorTextColor(this.richCtl, AppTheme.TEXT_MAIN);
  }
  @Local showMore: boolean = false;
  @Local actionSheet: CommentActionSheetState = new CommentActionSheetState();
  @Local shareCardSheet: ShareCardSheetState = new ShareCardSheetState();
  private shareCardDelayTimer: number = -1;
  @Local showCommentPermission: boolean = false;
  @Local pendingCommentPermission: ThreadReplyPermission = ThreadReplyPermission.UNKNOWN;
  private commentPermissionOwner: string = '';
  private commentPermissionDialogId: number = 0;
  private commentPermissionDialogSeq: number = 0;
  private deleteConfirming: boolean = false;
  private mainPostScroller: Scroller = new Scroller();
  /** 外层纵向滚动器（承接主帖 + 评论筛选条，滚过主帖后交棒给内层回复列表）。 */
  private outerScroller: Scroller = new Scroller();
  /** 四路独立回复列表滚动器，分别绑定原生双层 Swiper 里的四个回复页。 */
  private allAscScroller: ListScroller = new ListScroller();
  private allDescScroller: ListScroller = new ListScroller();
  private authorAscScroller: ListScroller = new ListScroller();
  private authorDescScroller: ListScroller = new ListScroller();
  /** 自动补页的探测定时器；-1 表示当前没有排队中的探测 */
  private atEndProbeTimer: number = -1;
  private warmNextPageTimer: number = -1;
  private warmedFirstPageKey: string = '';

  private clearWarmNextPageTimer(): void {
    if (this.warmNextPageTimer >= 0) {
      clearTimeout(this.warmNextPageTimer);
      this.warmNextPageTimer = -1;
    }
  }

  /**
   * 楼层列表变化后补一次"是否已停在末尾"的探测：第一页较短撑不满一屏时 List 不会触发 `onReachEnd`，
   * 数据落地后量一次滚动位置，确实在末尾且还有下一页才继续请求。
   */
  @Monitor('vm.visiblePosts', 'vm.hasMore')
  onReplyListChanged(): void {
    this.loadNextPageIfAtEnd();
  }

  @Monitor('vm.loadedOnce', 'vm.loading', 'vm.isRefreshing', 'vm.isSwitchingSort', 'vm.hasMore', 'vm.sortType')
  onDetailWarmupStateChanged(): void {
    if (this.vm.loading || this.vm.isRefreshing || this.vm.isSwitchingSort) {
      this.clearWarmNextPageTimer();
      this.warmedFirstPageKey = '';
      return;
    }
    this.scheduleFirstPageWarmup();
  }

  private activeReplyScroller(): ListScroller {
    switch (this.vm.sortType) {
      case ReplySortType.DESC:
        return this.allDescScroller;
      case ReplySortType.ONLY_AUTHOR:
        return this.authorAscScroller;
      case ReplySortType.ONLY_AUTHOR_DESC:
        return this.authorDescScroller;
      case ReplySortType.ASC:
      default:
        return this.allAscScroller;
    }
  }

  /** 评论区 Swiper 取列表容器全高：继续上滑时筛选胶囊自然滚出屏顶，不吸顶。 */
  private replySwiperViewportH(): number {
    if (this.postListAreaHeight > 0) {
      return Math.max(360, this.postListAreaHeight);
    }
    const viewportH: number = this.popupViewportHeight > 0 ? this.popupViewportHeight : 760;
    return Math.max(360, viewportH);
  }

  @Monitor('vm.sortType')
  onReplySortTypeChanged(): void {
    const targetFilter: number = isOnlyAuthorSort(this.vm.sortType) ? 1 : 0;
    const targetOrder: number = isReverseReplySort(this.vm.sortType) ? 1 : 0;
    const animate: boolean = !motionConfig.isOff;
    if (Math.abs(this.filterSwipeProgress - targetFilter) > 0.001) {
      motionConfig.animate(this.getUIContext(), motionConfig.standardParam(220), (): void => {
        this.filterSwipeProgress = targetFilter;
      });
    }
    if (this.orderThumbIndex !== targetOrder) {
      motionConfig.animate(this.getUIContext(), motionConfig.standardParam(220), (): void => {
        this.orderThumbIndex = targetOrder;
      });
    }
    try {
      this.filterSwiperController.changeIndex(targetFilter, animate);
      this.allOrderSwiperController.changeIndex(targetOrder, targetFilter === 0 ? animate : false);
      this.authorOrderSwiperController.changeIndex(targetOrder, targetFilter === 1 ? animate : false);
    } catch (_) {
      // Swiper 尚未挂载时忽略，onAppear 会按当前状态落位
    }
  }

  private scheduleFirstPageWarmup(): void {
    if (!this.commentsActive || !this.vm.isFirstPageLoaded) {
      return;
    }
    const key: string = `${this.vm.tid}:${this.vm.sortType}`;
    if (this.warmedFirstPageKey === key || this.warmNextPageTimer >= 0) {
      return;
    }
    if (!shouldWarmFirstPage(this.vm.visibleReplies.length, this.vm.hasMore,
      this.vm.loading || this.vm.isRefreshing || this.vm.isSwitchingSort || this.vm.isJumpingFloor,
      this.vm.isLoadingMore, this.vm.errorText.length > 0)) {
      return;
    }
    this.warmNextPageTimer = setTimeout((): void => {
      this.warmNextPageTimer = -1;
      if (!this.commentsActive || this.pullRefreshDragging || this.refreshing || this.resumingFloor ||
        !this.vm.isFirstPageLoaded || this.warmedFirstPageKey === key) {
        return;
      }
      if (!shouldWarmFirstPage(this.vm.visibleReplies.length, this.vm.hasMore,
        this.vm.loading || this.vm.isRefreshing || this.vm.isSwitchingSort || this.vm.isJumpingFloor,
        this.vm.isLoadingMore, this.vm.errorText.length > 0)) {
        return;
      }
      this.warmedFirstPageKey = key;
      void this.vm.loadMore(this.hostContext());
    }, DETAIL_WARM_DELAY_MS);
  }

  private loadNextPageIfAtEnd(): void {
    if (this.atEndProbeTimer >= 0 || !this.vm.hasMore || this.vm.isLoadingMore || this.vm.loading ||
      this.vm.isRefreshing || this.vm.isSwitchingSort) {
      return;
    }
    // 新楼层要等这一帧布局算完高度，否则量到的还是上一帧的位置
    this.atEndProbeTimer = setTimeout((): void => {
      this.atEndProbeTimer = -1;
      if (!this.vm.hasMore || this.vm.isLoadingMore || this.vm.loading || this.vm.isRefreshing ||
        this.vm.isSwitchingSort) {
        return;
      }
      // 滚动器还没绑定到列表时会抛异常，这一帧就不判断了，等下一次数据变化
      let atEnd: boolean = false;
      try {
        atEnd = this.activeReplyScroller().isAtEnd();
      } catch (err) {
        return;
      }
      if (atEnd) {
        void this.vm.loadMore(this.hostContext());
      }
    }, 120);
  }

  private goBack(): void {
    if (windowBreakpoint.isWide) {
      NavigationService.clearToHome();
    } else {
      NavigationService.back();
    }
  }

  /** 确认时绑定当前账号和内容代次，等待期间离页或换账号由 VM 拒绝旧操作。 */
  private async confirmDeleteThread(): Promise<void> {
    if (this.deleteConfirming || this.vm.deletePending || !this.vm.canDeleteThread()) { return; }
    const owner: string = this.vm.deletionOwner();
    const tid: number = this.vm.tid;
    this.showMore = false;
    this.deleteConfirming = true;
    try {
      const result = await this.getUIContext().getPromptAction().showDialog({
        title: '删除帖子',
        message: '确定删除这条帖子？帖子及其评论将无法恢复。',
        buttons: [{ text: '取消', color: BrandTheme.TEXT_SUB },
          { text: '删除', color: BrandTheme.DANGER_TEXT }]
      });
      if (result.index !== 1 || !this.commentsActive) { return; }
      const message: string = await this.vm.deleteThread(this.hostContext(), owner);
      if (!this.commentsActive) { return; }
      if (message.length > 0) {
        this.getUIContext().getPromptAction().showToast({ message });
      } else if (this.vm.threadDeleted) {
        await MyListVM.markDeleted(this.hostContext(), tid).catch((): void => {});
        if (!this.commentsActive) { return; }
        this.getUIContext().getPromptAction().showToast({ message: '帖子已删除' });
        this.goBack();
      }
    } catch (_) {
      // 关闭确认框不发请求，接口失败由 VM 提供真实结果。
    } finally { this.deleteConfirming = false; }
  }

  private openCommentPermissionSheet(): void {
    if (this.vm.deletePending || !this.vm.canManageReplyPermission()) { return; }
    this.commentPermissionOwner = this.vm.deletionOwner();
    this.showMore = false;
    this.pendingCommentPermission = ThreadReplyPermission.UNKNOWN;
    this.showCommentPermission = true;
    if (this.commentPermissionDialogId !== 0) { return; }
    const seq: number = ++this.commentPermissionDialogSeq;
    const width: number = this.rawContainerWidthVp() > 0
      ? Math.min(Math.max(this.rawContainerWidthVp() - 48, 280), 328) : 312;
    this.getUIContext().getPromptAction().openCustomDialog({
      builder: (): void => { this.CommentPermissionSheet(); },
      alignment: DialogAlignment.Center,
      width,
      cornerRadius: 24,
      isModal: true,
      autoCancel: true,
      dialogTransition: popupMotion(),
      maskTransition: popupMotion(),
      systemMaterial: materialManager.officialOf(MaterialSlot.SHEET, true, true),
      backgroundColor: materialManager.useArkUI ? undefined : AppTheme.CARD,
      onWillDismiss: (action: DismissDialogAction): void => {
        if (!this.vm.replyPermissionPending) { action.dismiss(); }
      },
      onDidDisappear: (): void => {
        if (this.commentPermissionDialogSeq === seq) {
          this.commentPermissionDialogId = 0;
          this.showCommentPermission = false;
          this.pendingCommentPermission = ThreadReplyPermission.UNKNOWN;
        }
      }
    }).then((id: number): void => {
      if (this.commentPermissionDialogSeq !== seq || !this.showCommentPermission || !this.commentsActive) {
        try { this.getUIContext().getPromptAction().closeCustomDialog(id); } catch (_) {}
        return;
      }
      this.commentPermissionDialogId = id;
    }).catch((): void => {
      if (this.commentPermissionDialogSeq === seq) {
        this.commentPermissionDialogId = 0;
        this.showCommentPermission = false;
      }
    });
  }

  private closeCommentPermissionDialog(): void {
    this.commentPermissionDialogSeq++;
    this.showCommentPermission = false;
    this.pendingCommentPermission = ThreadReplyPermission.UNKNOWN;
    const id: number = this.commentPermissionDialogId;
    this.commentPermissionDialogId = 0;
    if (id !== 0) {
      try { this.getUIContext().getPromptAction().closeCustomDialog(id); } catch (_) {}
    }
  }

  private async selectCommentPermission(target: ThreadReplyPermission): Promise<void> {
    if (this.vm.replyPermissionPending || !this.commentsActive) { return; }
    if (this.vm.replyPermission === target) {
      this.closeCommentPermissionDialog();
      return;
    }
    const previous: ThreadReplyPermission = this.vm.replyPermission;
    this.pendingCommentPermission = target;
    try {
      const message: string = await this.vm.setReplyPermission(
        this.hostContext(), target, this.commentPermissionOwner);
      if (!this.commentsActive) { return; }
      if (message.length > 0) {
        this.safeToast(message);
        return;
      }
      if (previous === ThreadReplyPermission.SELF_ONLY || target === ThreadReplyPermission.SELF_ONLY) {
        this.sourceReplyCount = -1;
      }
      this.closeCommentPermissionDialog();
      this.safeToast('设置成功');
    } finally {
      this.pendingCommentPermission = ThreadReplyPermission.UNKNOWN;
    }
  }

  private safeToast(message: string, duration?: number): void {
    try {
      if (duration !== undefined) {
        this.getUIContext().getPromptAction().showToast({ message, duration });
      } else {
        this.getUIContext().getPromptAction().showToast({ message });
      }
    } catch (_) {}
  }

  private async handleSubmitPoll(optionIds: number[]): Promise<void> {
    if (!authSession.isLoggedIn()) {
      this.safeToast('请先登录后再投票');
      return;
    }
    const err: string = await this.vm.submitPoll(this.hostContext(), optionIds);
    this.safeToast(err.length > 0 ? err : '投票成功');
  }

  private async confirmDeleteComment(post: PostItem, sub?: SubPostItem): Promise<void> {
    if (this.deleteConfirming || this.vm.deletePending ||
      !(sub === undefined ? this.vm.canDeletePost(post) : this.vm.canDeleteSubPost(post.pid, sub))) { return; }
    const owner: string = this.vm.deletionOwner();
    this.deleteConfirming = true;
    try {
      const result = await this.getUIContext().getPromptAction().showDialog({
        title: '删除评论',
        message: sub === undefined && post.subPostCount > 0
          ? '确定删除这条评论及其楼中楼回复？删除后无法恢复。' : '确定删除这条评论？删除后无法恢复。',
        buttons: [{ text: '取消', color: BrandTheme.TEXT_SUB },
          { text: '删除', color: BrandTheme.DANGER_TEXT }]
      });
      if (result.index !== 1 || !this.commentsActive) { return; }
      const message: string = sub === undefined
        ? await this.vm.deletePost(this.hostContext(), post, owner)
        : await this.vm.deleteSubPost(this.hostContext(), post.pid, sub, owner);
      if (!this.commentsActive) { return; }
      if (message.length > 0) {
        this.getUIContext().getPromptAction().showToast({ message });
        return;
      }
      this.sourceReplyCount = -1;
      if (sub === undefined && this.subDetailPid === post.pid) { this.closeSubSheet(); }
      this.getUIContext().getPromptAction().showToast({ message: '评论已删除' });
    } catch (_) {
      // 取消确认不改变评论；请求异常由 VM 处理。
    } finally { this.deleteConfirming = false; }
  }

  private prepareImageClose(): void {
    // V2 状态普通赋值可能与随后的 animateTo 合批，用同步刷新隔离标题栏恢复。
    UIUtils.applySync((): void => { this.viewerHidesTitleBar = false; });
  }

  private clearImagePreview(): void {
    this.viewerUrl = '';
    this.viewerUrls = [];
    this.viewerItems = [];
    this.viewerIndex = 0;
    this.viewerHidesTitleBar = false;
  }

  private handleSystemBack(): boolean {
    if (this.showCommentRiskWarning) {
      this.closeCommentRiskWarningDialog();
      return true;
    }
    if (this.showCommentPermission) {
      if (!this.vm.replyPermissionPending) { this.closeCommentPermissionDialog(); }
      return true;
    }
    if (this.popupMenuShow) { this.popupMenuShow = false; return true; }
    if (this.showJump) { this.closeJumpDialog(); return true; }
    if (this.viewerUrl.length > 0 || this.viewerUrls.length > 0) {
      closeImageTransition(this.getUIContext(), (): void => {
        this.clearImagePreview();
      }, (): void => { this.prepareImageClose(); });
      return true;
    }
    if (this.videoMode && this.videoComments) { this.videoComments = false; return true; }
    return false;
  }

  aboutToAppear(): void {
    this.commentsActive = true;
    void commentRiskWarningStore.load(this.hostContext());
    this.commentsJumpPending = this.routeParams?.openComments === true;
    this.videoMode = this.routeParams?.videoMode === true;

    let tid: number = 0;
    if (this.routeParams !== undefined) {
      if (this.routeParams.tid > 0) {
        tid = this.routeParams.tid;
      }
      if (this.routeParams.replyCount !== undefined && this.routeParams.replyCount >= 0) {
        this.sourceReplyCount = this.routeParams.replyCount;
      }

      this.vm.setForumNameHint(this.routeParams.forumName);
    }
    if (tid === 0) {
      hilog.error(0x0, 'ThreadDetail', 'no valid tid in routeParams');
    }
    const context: common.UIAbilityContext =
      this.getUIContext().getHostContext() as common.UIAbilityContext;

    const tidForHistory: number = this.vm.tid > 0 ? this.vm.tid : tid;
    const targetPid: number = this.routeParams?.targetPid ?? 0;
    const targetIsSubPost: boolean = this.routeParams?.targetIsSubPost === true;
    const accountKey: string = authSession.forumCacheSessionKey();
    void warmReplyDrafts(context).then((): void => {
      if (!this.commentsActive) { return; }
      this.mainReplyDraft = peekReplyDraft(accountKey, tidForHistory, 0, 0);
    });
    const shouldCheckResume: boolean = targetPid <= 0 && !this.commentsJumpPending;
    const progressTask: Promise<BrowseProgress> = shouldCheckResume
      ? readBrowseProgress(context, tidForHistory)
      : Promise.resolve(new BrowseProgress());
    this.vm.load(context, tid, targetPid, targetIsSubPost).then(() => {
      this.requestCommentsJump();
      if (shouldCheckResume && this.vm.errorText.length === 0 && this.vm.loadedOnce && !this.videoMode) {
        void progressTask.then((progress: BrowseProgress): void => {
          if (!this.commentsActive || this.videoMode || this.vm.sortType !== ReplySortType.ASC) { return; }
          if (progress.floor >= 5 && this.trackedFloor < progress.floor) {
            this.resumeFloor = progress.floor;
            this.scheduleResumeAutoHide();
          }
        });
      }
      if (targetPid > 0 && this.vm.errorText.length === 0) {
        const focusPid: number = this.vm.focusedReplyPid > 0 ? this.vm.focusedReplyPid : targetPid;
        const focusSubPid: number = this.vm.focusedSubPostPid;
        const index: number = this.vm.visiblePosts.findIndex((post: PostItem) => post.pid === focusPid);
        if (index >= 0 && (focusSubPid > 0 || !targetIsSubPost)) {
          this.getUIContext().runScopedTask(() => {
            setTimeout(() => {
              this.jumpToPost(index);
              if (focusSubPid > 0) {
                this.openSubDetailByPid(focusPid, focusSubPid);
              }
            }, 200);
          });
        } else {
          this.getUIContext().getPromptAction().showToast({
            message: '已打开原帖，暂未定位到这条回复', duration: 2000
          });
        }
      }

      if (this.vm.lastErrorCode === ERRNO_THREAD_DELETED) {
        MyListVM.markDeleted(context, tidForHistory);
        return;
      }
      if (this.vm.errorText.length > 0 || !this.vm.loadedOnce) { return; }
      // 封面 = 首楼第一张图的展示地址（列表卡片右侧要用）；同时顺手提取首楼摘要与图片总数
      let cover: string = '';
      let coverIsGif: boolean = false;
      let imageCount: number = 0;
      let summaryParts: string = '';
      for (const post of this.vm.posts) {
        if (post.floor === 1) {
          for (const piece of post.contents) {
            if (piece.kind === ContentKind.IMAGE) {
              const url: string = piece.imageUrl.length > 0 ? piece.imageUrl : piece.originImageUrl;
              if (url.length > 0) {
                if (cover.length === 0) {
                  cover = url;
                  coverIsGif = isGifBodyImage(piece);
                }
                imageCount++;
              }
            } else if (piece.kind === ContentKind.TEXT || piece.kind === ContentKind.REPLY_TARGET ||
              piece.kind === ContentKind.LINK || piece.kind === ContentKind.TOPIC) {
              if (summaryParts.length < 120) {
                summaryParts += piece.text;
              }
            } else if (piece.kind === ContentKind.EMOJI) {
              if (summaryParts.length < 120 && piece.emojiName.length > 0) {
                summaryParts += piece.emojiName.startsWith('#(')
                  ? piece.emojiName
                  : (piece.emojiName.startsWith('(') ? `#${piece.emojiName}` : `#(${piece.emojiName})`);
              }
            }
          }
          break;
        }
      }
      const normalizedSummary: string = summaryParts.replace(/\s+/g, ' ').trim().slice(0, 120);
      const historySummary: string = normalizedSummary === this.vm.detail.title.trim() ? '' : normalizedSummary;
      const forumName: string = this.vm.detail.forumName;
      MyListVM.record(context, tidForHistory,
        this.vm.detail.title, forumName,
        cover, this.vm.detail.forumAvatar,
        // 标题与吧名都没有 → 这个帖子在服务端已经不存在，历史里就标成已删除
        this.vm.detail.title.length === 0 && forumName.length === 0,
        this.vm.detail.forumId, coverIsGif,
        historySummary, imageCount, this.vm.detail.replyCount);
    }).catch(() => {
      // 加载失败不记历史，也不打断页面
    });

    this.readSafeArea();
    this.readStatusBar();
  }

  private requestCommentsJump(): void {
    if (!this.commentsJumpPending || !this.commentsActive || this.commentsFramePending ||
      this.vm.loading || !this.vm.loadedOnce || this.vm.errorText.length > 0) { return; }
    this.commentsFramePending = true;
    this.getUIContext().postFrameCallback(new ThreadCommentsFrame((): void => {
      this.commentsFramePending = false;
      if (!this.commentsActive || !this.commentsJumpPending || this.vm.loading || this.vm.errorText.length > 0) { return; }
      this.commentsJumpPending = false;
      if (this.videoMode) { this.videoComments = true; }
      else { this.jumpToReplies(false); }
    }));
  }

  /** 滚动动画跟随设置里的「动画效果」。 */
  private scrollAnimate(): boolean {
    return !motionConfig.isOff;
  }

  /** 换算当前整体滚动距离（vp）= 外层主帖滚动量 + 内层当前回复页滚动量。 */
  private listScrollDistanceVp(): number {
    let outerY: number = 0;
    let innerY: number = 0;
    try {
      const rawOuter: number = this.outerScroller.currentOffset().yOffset;
      if (Number.isFinite(rawOuter)) { outerY = Math.max(0, rawOuter); }
    } catch (_) {}
    try {
      const rawInner: number = this.activeReplyScroller().currentOffset().yOffset;
      if (Number.isFinite(rawInner)) { innerY = Math.max(0, rawInner); }
    } catch (_) {}
    return outerY + innerY;
  }

  private scrollTopController: TwoStageScrollToTop = new TwoStageScrollToTop();
  private replyFirstIndexBySort: Map<ReplySortType, number> = new Map<ReplySortType, number>();

  private replyFirstIndexOf(sortType: ReplySortType = this.vm.sortType): number {
    return this.replyFirstIndexBySort.get(sortType) ?? 0;
  }

  private scrollActiveRepliesToTop(animate: boolean, onStage2?: () => void): void {
    const scroller: ListScroller = this.activeReplyScroller();
    const currentIndex: number = this.replyFirstIndexOf();
    let currentOffset: number = 0;
    try {
      const raw: number = scroller.currentOffset().yOffset;
      if (Number.isFinite(raw)) { currentOffset = Math.max(0, raw); }
    } catch (_) {}
    // 评论楼层常带图片与楼中楼，3~5 层即超过一屏；不能用已分桶为 0/1/2 的 listStartIndex 判断远近。
    const isFar: boolean = currentIndex > 4 || currentOffset > 1200;
    this.scrollTopController.runByOffset(
      scroller,
      isFar,
      0,
      animate,
      (): void => {
        if (currentIndex > 1) {
          const safeJump: number = Math.max(1, Math.min(2, currentIndex - 1));
          scroller.scrollToIndex(safeJump, false, ScrollAlign.START);
        } else {
          scroller.scrollTo({ xOffset: 0, yOffset: 800, animation: false });
        }
      },
      onStage2
    );
  }

  private jumpToTop(): void {
    this.atCommentsTopStage = false;
    this.commentsTopLatchUntil = 0;
    this.threadScrollAccumY = 0;
    const animate: boolean = this.scrollAnimate();
    this.scrollActiveRepliesToTop(animate, (): void => {
      this.setThreadScrollHidden(false);
      if (!this.isDualPaneDetail()) {
        try {
          this.outerScroller.scrollTo({
            xOffset: 0,
            yOffset: 0,
            animation: animate ? SCROLL_TO_TOP_GLIDE_ANIMATION : false
          });
        } catch (_) {}
      }
    });
  }

  /** 滚到评论区顶部（外层滚过主帖到筛选胶囊，内层回复页回到下标 0）。 */
  private jumpToCommentsTop(animate: boolean = this.scrollAnimate()): void {
    this.threadScrollAccumY = 0;
    this.scrollActiveRepliesToTop(animate, (): void => {
      this.setThreadScrollHidden(false);
      if (!this.isDualPaneDetail() && this.threadIntroHeight > 0) {
        try {
          this.outerScroller.scrollTo({
            xOffset: 0,
            yOffset: this.threadIntroHeight,
            animation: animate ? SCROLL_TO_TOP_GLIDE_ANIMATION : false
          });
        } catch (_) {}
      }
    });
  }

  /** 当前底栏评论位是否展示回顶图标：滚动进入评论区或处于“评论顶待二点回贴顶”阶段时显示。 */
  private showBottomBackToTop(): boolean {
    if (this.isDualPaneDetail()) {
      return this.listStartIndex >= 1;
    }
    return this.atCommentsTopStage || this.listStartIndex >= 1;
  }

  /** 当前是否处于第二段回顶（已在评论区顶部，再点一次回到帖子顶部）。 */
  private isAtCommentsTopForBackToPostTop(): boolean {
    if (this.isDualPaneDetail()) {
      return false;
    }
    return this.atCommentsTopStage || this.listStartIndex === 1;
  }

  /**
   * 底栏评论数 / 两段回顶点击分发：
   * - 在主帖区域：跳到评论区顶部；
   * - 在评论区深处（listStartIndex >= 2）：先回到评论区顶部，并保持回顶态等待二次点击；
   * - 已在评论区顶部（atCommentsTopStage 或 listStartIndex === 1）：回到帖子最顶部。
   */
  private handleBottomReplyOrTopTap(): void {
    haptics.tapLight();
    if (this.isDualPaneDetail()) {
      this.jumpToCommentsTop();
      return;
    }
    if (!this.showBottomBackToTop()) {
      if (this.vm.visiblePosts.length > 0) {
        this.jumpToCommentsTop();
        this.commentsTopLatchUntil = Date.now() + 700;
        setTimeout((): void => {
          if (!this.commentsActive) { return; }
          try {
            if (this.listScrollDistanceVp() > 24) {
              this.atCommentsTopStage = true;
            }
          } catch (_) {}
        }, 200);
      } else {
        this.jumpToTop();
      }
      return;
    }
    if (this.isAtCommentsTopForBackToPostTop()) {
      this.jumpToTop();
      return;
    }
    this.atCommentsTopStage = true;
    this.commentsTopLatchUntil = Date.now() + 700;
    this.jumpToCommentsTop();
  }

  /** 滚到回复区首条回复；无回复时回顶。 */
  private jumpToReplies(animate: boolean = this.scrollAnimate()): void {
    if (this.vm.visiblePosts.length > 0) {
      this.jumpToCommentsTop(animate);
    } else {
      this.jumpToTop();
    }
  }

  /** 按 `visiblePosts` 的下标定位到某一楼（0 = 主帖，>= 1 对应内层回复列表下标 `index - 1`）。 */
  private jumpToPost(index: number): void {
    this.scrollTopController.cancel();
    if (index <= 0) {
      this.jumpToTop();
      return;
    }
    if (!this.isDualPaneDetail() && this.threadIntroHeight > 0) {
      try {
        this.outerScroller.scrollTo({ xOffset: 0, yOffset: this.threadIntroHeight, animation: this.scrollAnimate() });
      } catch (_) {}
    }
    try {
      this.activeReplyScroller().scrollToIndex(index - 1, this.scrollAnimate(), ScrollAlign.START);
    } catch (_) {}
  }

  aboutToDisappear(): void {
    this.scrollTopController.cancel();
    ++this.keyboardWatchSeq;
    this.commentsActive = false;
    this.flushReadingProgress();
    this.clearResumeTimers();
    this.clearReplyDraftTimer();
    if (this.insertVisibilityTimer >= 0) {
      clearTimeout(this.insertVisibilityTimer);
      this.insertVisibilityTimer = -1;
    }
    this.clearReplyReconcileTimer();
    this.closeCommentPermissionDialog();
    this.closeCommentRiskWarningDialog();
    if (this.actionSheet !== undefined) {
      this.actionSheet.dismiss();
    }
    if (this.shareCardDelayTimer >= 0) {
      clearTimeout(this.shareCardDelayTimer);
      this.shareCardDelayTimer = -1;
    }
    if (this.shareCardSheet !== undefined) {
      this.shareCardSheet.dismiss();
    }
    // 离页后不再补页：探测回调哪怕排上了队也一并撤掉
    if (this.atEndProbeTimer >= 0) {
      clearTimeout(this.atEndProbeTimer);
      this.atEndProbeTimer = -1;
    }
    this.clearCollapseProbeTimer();
    this.clearWarmNextPageTimer();
    this.vm.dispose();
    void voicePlayback.stop();
    this.videoFullscreen = false;

    this.closeReplyBox();
    this.replyImages.dispose();

    if (this.avoidWin !== null && this.keyboardAreaCb !== null) {
      try {
        this.avoidWin.off('avoidAreaChange', this.keyboardAreaCb);
      } catch (err) {
        // 窗口可能已随页面释放，静默兜底
      }
      this.avoidWin = null;
      this.keyboardAreaCb = null;
    }
  }

  /**
   * 读状态栏高度（vp），供页头让位。与 `readSafeArea` 分开：那个管底部手势区（弹层用），这个管顶部。
   */
  private readStatusBar(): void {
    readStatusBarVp(this.hostContext()).then((vp: number) => {
      this.statusBarH = vp;
      // HDS titleBar 接管后顶栏悬浮层没了，onAreaChange 不再有回调来源；
      // 全高改由「状态栏 + 导航行 52」推导，供 PostList 顶部让位与 MoreMenu 定位。
      this.titleBarH = vp + 52;
    }).catch(() => {
      // 保持兜底值
    });
  }

  /**
   * 读底部系统避让区高度，供弹层悬浮胶囊避让手势条。接口给的是 px，必须 `px2vp` 转换后参与 ArkUI 布局；
   * 取不到时保持 0，弹层退化为纯视觉间距，不会把胶囊顶出屏幕。
   */
  private readSafeArea(): void {
    const seq: number = ++this.keyboardWatchSeq;
    try {
      window.getLastWindow(this.hostContext()).then((win: window.Window) => {
        if (seq !== this.keyboardWatchSeq) { return; }
        const area: window.AvoidArea =
          win.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR);
        const ui = this.getUIContext();
        this.safeBottomVp = ui.px2vp(area.bottomRect.height);

        this.screenWvp = ui.px2vp(win.getWindowProperties().windowRect.width);
        try {
          this.screenDensity = display.getDefaultDisplaySync().densityPixels;
        } catch (_) {
          // 密度拿不到就用 1：只影响瓦片解码预算的精度，不影响布局
        }

        this.keyboardAreaCb = (data: window.AvoidAreaOptions) => {
          if (data.type === window.AvoidAreaType.TYPE_KEYBOARD) {
            this.keyboardVp = ui.px2vp(data.area.bottomRect.height);
            if (this.keyboardVp > 0) {
              this.lastKeyboardVp = this.keyboardVp;
              this.replyAwaitKeyboard = false;
            }
            // 表情面板与键盘互斥（同一块屏下区域）：键盘弹起（用户点了输入框）
            // → 面板让位（独立弹窗一并关掉 + 输入卡片落回键盘档）；
            // 面板开着时点表情钮是收键盘（keyboardVp 归 0，不进这分支）
            if (this.keyboardVp > 0 && this.showEmojiPanel) {
              this.setEmojiPanel(false, true);
            } else if (this.keyboardVp === 0 && !this.showEmojiPanel && this.replyCardPinned
              && !this.replyAwaitKeyboard && this.showReply) {
              this.switchReplyCard(false);
            }
          }
        };
        win.on('avoidAreaChange', this.keyboardAreaCb);
        this.avoidWin = win;
      }).catch(() => {
        // 拿不到就保持 0，弹层用兜底间距
      });
    } catch (err) {
      // 同上：静默兜底，不影响详情页其他功能
    }
  }

  /** 表情面板占据最近一次输入法占据的屏幕高度。 */
  private emojiPanelHeight(): number {
    return sharedEmojiPanelHeight(this.lastKeyboardVp);
  }

  /** 固定 tab 与内边距后，剩余高度全给两类可滚动表情格子。 */
  private emojiGridHeight(): number {
    return emojiPanelGridHeight(this.emojiPanelHeight());
  }

  /** 按当前视口、键盘/表情面板与附件占位收紧输入框上限，防止长文本把底部发布栏顶出弹窗。 */
  private replyInputMaxHeight(): number {
    const viewportH: number = this.popupViewportHeight > 0 ? this.popupViewportHeight : this.containerSize.height;
    if (viewportH <= 0) {
      return REPLY_INPUT_MAX_H;
    }
    const bottomOccupied: number = this.showEmojiPanel
      ? this.emojiPanelHeight() + REPLY_INPUT_PANEL_GAP
      : (this.keyboardVp > 0
        ? this.keyboardVp + REPLY_SHEET_BOTTOM_GAP + REPLY_SHEET_KEYBOARD_AVOID_GAP
        : REPLY_SHEET_BOTTOM_GAP + this.safeBottomVp);
    let chromeH: number = REPLY_SHEET_BASE_CHROME_H;
    if (this.replyTargetLine().length > 0) {
      chromeH += REPLY_TARGET_LINE_H;
    }
    if (this.replyImages.images.length > 0) {
      chromeH += REPLY_IMAGE_LIST_CHROME_H;
    }
    if (this.replyImages.upload.selecting || this.replyImages.upload.busy || this.replyImages.upload.error.length > 0) {
      chromeH += REPLY_UPLOAD_STATUS_CHROME_H;
    }
    const available: number = Math.floor(viewportH - this.statusBarH - REPLY_SHEET_TOP_MARGIN - bottomOccupied - chromeH);
    return Math.max(REPLY_INPUT_MIN_H, Math.min(REPLY_INPUT_MAX_H, available));
  }

  private hostContext(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  /** 列表上下文存在时保持两页一致；直接进入详情时使用详情协议归一化结果。 */
  private displayedReplyCount(): number {
    return this.sourceReplyCount >= 0 ? this.sourceReplyCount : this.vm.detail.replyCount;
  }

  private async handleRefresh(): Promise<void> {
    if (this.refreshing) {
      return;
    }
    this.setThreadScrollHidden(false);
    this.threadScrollAccumY = 0;
    this.atCommentsTopStage = false;
    this.commentsTopLatchUntil = 0;
    this.listStartIndex = 0;
    this.refreshing = true;
    try {
      await this.vm.refresh(this.hostContext());
    } finally {
      this.refreshing = false;
    }
  }

  private previewSubPosts(item: PostItem): SubPostItem[] {
    // 展示上限只由预览组件负责，页面不再提前丢弃第四、第五条。
    return this.vm.subState(item.pid).subPosts;
  }

  /** ForEach 同 pid 会复用原回调，数量必须读当前状态，不能取闭包里的旧楼层。 */
  private subPreviewCount(item: PostItem): number {
    const state = this.vm.subState(item.pid);
    if (state.loadedOnce) { return state.page.totalCount; }
    const current: PostItem | undefined = this.vm.postByPid(item.pid);
    return current === undefined ? item.subPostCount : current.subPostCount;
  }

  /** 楼中楼里是否出现过楼主回复。预览没加载出来时不猜，按"没有"处理 */
  private hasAuthorReply(item: PostItem): boolean {
    return subPostsHaveThreadAuthor(this.vm.subState(item.pid).subPosts);
  }

  /**
   * 打开某条一级回复的全屏回复详情面板。
   *
   * 面板里既要有锚点回复的完整内容，也要有完整回复列表，所以：
   *   1. 先记下 pid 并打开弹层——锚点卡立刻就有内容，不存在整页空白；
   *   2. 列表数据若还没加载过，补一次首屏请求（失败过则走重试），
   *      加载态只体现在列表区域。
   * `item` 为空表示从别处（如主帖展开区）按 pid 打开。
   */
  private openSubDetailByPid(pid: number, targetSubPid: number = 0): void {
    if (pid <= 0) {
      return;
    }
    const anchor: PostItem = this.anchorPost(pid);
    if (anchor.pid <= 0) {
      this.toastNotAvailable('回复');
      return;
    }
    const authorId: number = this.vm.detail.author.id;
    if (this.showSubSheet) {
      this.showSubSheet = false;
      this.subDetailPid = pid;
      this.subDetailTargetPid = targetSubPid;
      setTimeout((): void => {
        if (this.commentsActive && this.subDetailPid === pid) {
          this.showSubSheet = true;
        }
      }, 16);
    } else {
      this.subDetailPid = pid;
      this.subDetailTargetPid = targetSubPid;
      this.showSubSheet = true;
    }
    const state = this.vm.subState(pid);
    if (!state.loadedOnce && !state.loading) {
      if (state.errorText.length > 0) {
        this.vm.retrySubPosts(this.hostContext(), pid, authorId);
      } else {
        /*
         * 弹层要完整第 1 页：楼层内联预览只有几条，`page` 也是默认值，
         * 走预取守卫（有预览就跳过）会让弹层停在预览上，接着"加载更多"就跳到第 2 页。
         */
        this.vm.ensureSubPostPage(this.hostContext(), pid, authorId);
      }
    }
  }

  private closeSubSheet(): void {
    this.showSubSheet = false;
    this.subDetailPid = 0;
    this.subDetailTargetPid = 0;
    if (this.pendingUser !== undefined) {
      setTimeout((): void => {
        const user: UserBrief | undefined = this.pendingUser;
        this.pendingUser = undefined;
        if (user !== undefined) {
          openUserByIdentity(user.id, user.portraitUrl, user.displayName, this.getUIContext());
        }
      }, 60);
    }
  }

  /** 按 pid 找已加载的楼层，用作面板顶部的锚点回复；找不到返回空对象（与 `vm.postByPid` 同源，不再自己扫一遍） */
  private anchorPost(pid: number): PostItem {
    return this.vm.postByPid(pid) ?? new PostItem();
  }

  /** 面板里列表区失败后的重试：首屏没过就重拉首屏，否则重试翻页 */
  private retrySubSheet(pid: number): void {
    const authorId: number = this.vm.detail.author.id;
    if (this.vm.subState(pid).loadedOnce) {
      this.vm.loadMoreSubPosts(this.hostContext(), pid, authorId);
    } else {
      this.vm.retrySubPosts(this.hostContext(), pid, authorId);
    }
  }

  /**
   * 点赞 / 取消点赞：未登录时 VM 返回"需要登录"，界面如实提示，不假装成功；已登录走乐观更新 → 调服务端 → 失败回滚。
   * `objType` 只影响发给服务端的 `obj_type`/`post_id`，不改界面：主帖按"赞主题"发（`obj_type=3`、`post_id=0`）。
   */
  private toggleLike(item: PostItem, objType: AgreeObjType = AgreeObjType.POST): void {
    this.vm.toggleAgree(this.hostContext(), item, objType).then((reason: string) => {
      if (reason.length > 0) {
        this.getUIContext().getPromptAction().showToast({ message: reason, duration: 1800 });
      }
    });
  }

  private toggleMainLike(triggerFeedback: boolean = true): void {
    const main: PostItem | undefined = this.vm.mainPost();
    if (main === undefined) {
      return;
    }
    if (triggerFeedback) {
      haptics.tapLight();
      if (!this.vm.isLiked(main)) {
        this.mainLikeEffectTrigger += 1;
      }
    }
    this.toggleLike(main, AgreeObjType.THREAD);
  }

  /** 楼中楼预览里的图片：只用单图打开查看器，不改动楼层图片集合 */
  private openPreviewImage(url: string): void {
    if (url.length === 0) {
      return;
    }
    this.viewerHidesTitleBar = true;
    this.viewerUrls = [url];
    this.viewerItems = [];
    this.viewerIndex = 0;
    this.viewerUrl = url;
  }

  /** 全部评论/回复入口的统一门控：未登录先提示登录；已登录按提醒开关决定弹窗或直接打开输入框。 */
  private openReplyBox(pid: number, sub?: SubPostItem): void {
    if (this.vm.replyPending || this.showCommentRiskWarning) { return; }
    const action: CommentEntryAction = resolveCommentEntryAction(
      authSession.isLoggedIn(), commentRiskWarningStore.enabled);
    if (action === CommentEntryAction.REQUIRE_LOGIN) {
      this.safeToast(COMMENT_LOGIN_REQUIRED_TOAST, 1800);
      return;
    }
    if (action === CommentEntryAction.SHOW_WARNING) {
      this.openCommentRiskWarningDialog(pid, sub);
      return;
    }
    this.presentReplyBox(pid, sub);
  }

  private openCommentRiskWarningDialog(pid: number, sub?: SubPostItem): void {
    if (this.commentRiskWarningDialogId !== 0 || this.showCommentRiskWarning) { return; }
    this.pendingRiskReplyPid = pid > 0 ? pid : 0;
    this.pendingRiskReplySubPost = sub;
    this.showCommentRiskWarning = true;
    const seq: number = ++this.commentRiskWarningDialogSeq;
    const viewportWidth: number = this.rawContainerWidthVp() > 0 ? this.rawContainerWidthVp() : this.screenWvp;
    this.getUIContext().getPromptAction().openCustomDialog(
      commentRiskWarningDialogOptions(
        (): void => { this.CommentRiskWarningDialog(); },
        viewportWidth,
        (action: DismissDialogAction): void => {
          action.dismiss();
        },
        (): void => {
          if (this.commentRiskWarningDialogSeq === seq) {
            this.commentRiskWarningDialogId = 0;
            this.showCommentRiskWarning = false;
            this.pendingRiskReplyPid = 0;
            this.pendingRiskReplySubPost = undefined;
          }
        }
      )
    ).then((id: number): void => {
      if (this.commentRiskWarningDialogSeq !== seq || !this.showCommentRiskWarning || !this.commentsActive) {
        try { this.getUIContext().getPromptAction().closeCustomDialog(id); } catch (_) {}
        return;
      }
      this.commentRiskWarningDialogId = id;
    }).catch((): void => {
      if (this.commentRiskWarningDialogSeq === seq) {
        this.commentRiskWarningDialogId = 0;
        this.showCommentRiskWarning = false;
        this.pendingRiskReplyPid = 0;
        this.pendingRiskReplySubPost = undefined;
      }
    });
  }

  private closeCommentRiskWarningDialog(): void {
    this.commentRiskWarningDialogSeq++;
    this.showCommentRiskWarning = false;
    this.pendingRiskReplyPid = 0;
    this.pendingRiskReplySubPost = undefined;
    const id: number = this.commentRiskWarningDialogId;
    this.commentRiskWarningDialogId = 0;
    if (id !== 0) {
      try { this.getUIContext().getPromptAction().closeCustomDialog(id); } catch (_) {}
    }
  }

  private confirmCommentRiskWarning(dontShowAgain: boolean): void {
    const pid: number = this.pendingRiskReplyPid;
    const sub: SubPostItem | undefined = this.pendingRiskReplySubPost;
    this.closeCommentRiskWarningDialog();
    if (shouldPersistWarningDisabled(true, dontShowAgain)) {
      void commentRiskWarningStore.setEnabled(false, this.hostContext());
    }
    if (!this.commentsActive || this.vm.replyPending) { return; }
    if (!authSession.isLoggedIn()) {
      this.safeToast(COMMENT_LOGIN_REQUIRED_TOAST, 1800);
      return;
    }
    this.presentReplyBox(pid, sub);
  }

  private presentReplyBox(pid: number, sub?: SubPostItem): void {
    if (this.vm.replyPending) { return; }
    this.setThreadScrollHidden(false);
    this.threadScrollAccumY = 0;
    this.clearReplyReconcileTimer();
    this.replyEditEpoch++;
    const epoch: number = this.replyEditEpoch;
    this.replyImages.reset();
    this.replyTargetPid = pid > 0 ? pid : 0;
    this.replyTargetSubPost = sub;
    this.replyTargetName = sub !== undefined ? sub.author.displayName : pid > 0 ? this.authorNameOf(pid) : '';
    // RichEditor 是同一 controller 跨弹窗复用：先清掉上一次的图文残留
    this.richCtl.deleteSpans();
    const accountKey: string = authSession.forumCacheSessionKey();
    const subPid: number = sub !== undefined ? sub.pid : 0;
    const cachedDraft: string = peekReplyDraft(accountKey, this.vm.tid, this.replyTargetPid, subPid);
    this.replyText = cachedDraft;
    if (cachedDraft.length === 0 && this.vm.tid > 0) {
      void loadReplyDraft(this.hostContext(), accountKey, this.vm.tid, this.replyTargetPid, subPid)
        .then((loaded: string): void => {
          if (epoch !== this.replyEditEpoch || !this.showReply || loaded.length === 0 || this.replyText.length > 0) {
            return;
          }
          this.replyText = loaded;
          if (this.replyEditorReady) {
            this.rebuildReplySpansIfAny();
          }
        });
    }
    // 上次展开的面板不带进下一次：打开即紧凑输入形态
    this.showEmojiPanel = false;
    this.replyCardPinned = false;
    this.replyCardSwitching = false;
    this.replyAwaitKeyboard = false;
    this.closeEmojiPanelDialog(); // 防御：面板弹窗理论上随上一次回复一起关了
    this.showReply = true;
    this.openReplyDialog(false);
  }

  /** 打开回复弹窗。使用组件上下文创建内容，使本地状态变化能更新弹窗；句柄用于关闭和重复打开保护。 */
  private openReplyDialog(lifted: boolean, replacing: boolean = false): void {
    if (this.replyDialogId !== 0 && !replacing) {
      return; // 已开着（操作栏在 showReply 时隐藏，正常不会走到，防重入兜底）
    }
    if (this.replyCardSwitching) {
      return;
    }
    const oldId: number = replacing ? this.replyDialogId : 0;
    this.replyCardSwitching = replacing;
    let oldClosed: boolean = false;
    /*
     * 序号守卫：弹窗消失回调异步迟到——卡片交接或发送成功关窗时，旧弹窗的 onDidDisappear 可能在新弹窗打开后
     * 才触发，无守卫会把新弹窗的句柄和 showReply 一并误清。每次打开自增，回调只认自己那一代。
     */
    const seq: number = ++this.replyDialogSeq;
    this.getUIContext().getPromptAction().openCustomDialog({
      builder: (): void => {
        this.ReplyDialog()
      },
      // 贴窗口底 + 上抬手势区：弹窗底边离屏幕底 = 8vp 视觉间距 + 手势条高度
      // （⚠️ offset 类型是 Offset{dx,dy}，bindPopup 是 Position{x,y}，相反！）
      alignment: DialogAlignment.Bottom,
      offset: {
        dx: 0,
        /*
         * 键盘态卡片底边距屏底 = 键盘高度 + 系统默认的 16vp 避让。键盘收起后弹窗容器会重新让出手势区，
         * 故这里减去 safeBottomVp，让卡片在键盘与表情面板两态保持同一垂直位置。
         */
        dy: lifted
          ? -(this.emojiPanelHeight() + REPLY_INPUT_PANEL_GAP - this.safeBottomVp)
          : -(REPLY_SHEET_BOTTOM_GAP + this.safeBottomVp)
      },
      // 表情态卡片固定在键盘态的位置，键盘收起或重新弹起时不再跟随系统移动。
      keyboardAvoidMode: lifted ? KeyboardAvoidMode.NONE : KeyboardAvoidMode.DEFAULT,
      // 替换卡片时两张卡从同一位置交接；收面板时新卡随面板一起滑回屏底。
      dialogTransition: replacing ? (lifted ? TransitionEffect.IDENTITY
        : TransitionEffect.translate({ y: -this.emojiPanelHeight() })
          .animation({ duration: motionDuration(REPLY_PANEL_TRANSITION_MS) })) : popupMotion(),
      maskTransition: replacing ? TransitionEffect.IDENTITY : popupMotion(),
      autoCancel: true,

      width: windowBreakpoint.dialogWidth(REPLY_SHEET_SIDE_MARGIN, 560,
        this.rawContainerWidthVp() > 0 ? this.rawContainerWidthVp() - REPLY_SHEET_SIDE_MARGIN * 2 : 336),
      cornerRadius: REPLY_SHEET_RADIUS,

      systemMaterial: materialManager.officialOf(MaterialSlot.REPLY_SHEET),
      onWillAppear: (): void => {
        if (oldId !== 0 && !oldClosed && this.replyDialogSeq === seq) {
          oldClosed = true;
          try {
            this.getUIContext().getPromptAction().closeCustomDialog(oldId);
          } catch (err) {
            // 旧卡可能已被系统回收；新卡继续接替。
          }
        }
      },
      onDidAppear: (): void => {
        // 写评论入口都走首次打开；等编辑器进入弹窗节点树后再唤起输入法。
        // 卡片因表情面板切换而重建时不抢焦点。
        if (this.replyDialogSeq !== seq || !this.showReply || replacing || lifted) {
          return;
        }
        try {
          const focusController = this.getUIContext().getFocusController();
          focusController.activate(true, false);
          focusController.requestFocus('tdReplyRich');
        } catch (err) {
          hilog.warn(0x0, 'ReplyFocus', 'initial focus failed code=%{public}s',
            String((err as BusinessError).code ?? '?'));
        }
      },
      onWillDismiss: (action: DismissDialogAction): void => {

        if (Date.now() < this.dismissVetoUntilMs) {
          hilog.info(0x0, 'ReplyFocus', 'onWillDismiss vetoed (reopen echo)');
          return;
        }
        // 点蒙层 / Back / Esc 等系统关闭路径统一从这里放行并同步状态；
        // 面板还开着的话一并收掉（点空白 = 整组回复 UI 关闭，口径不变）
        action.dismiss();
        if (this.replyDialogSeq === seq) {
          this.persistCurrentReplyDraft();
          this.showReply = false;
          this.replyEditEpoch++;
          this.replyImages.cancel();
          this.closeEmojiPanelDialog();
        }
      },
      onDidDisappear: (): void => {
        // 兜底同步：任何绕过 onWillDismiss 的消失路径也不留悬挂句柄
        hilog.info(0x0, 'ReplyFocus', 'card onDidDisappear seqMatch=%{public}s',
          String(this.replyDialogSeq === seq));
        if (this.replyDialogSeq === seq) {
          this.persistCurrentReplyDraft();
          this.replyDialogId = 0;
          this.replyCardPinned = false;
          this.replyCardSwitching = false;
          this.showReply = false;
          this.replyEditEpoch++;
          this.replyImages.cancel();
          this.closeEmojiPanelDialog();
        }
      }
    }).then((id: number) => {
      hilog.info(0x0, 'ReplyFocus', 'openReplyDialog ok id=%{public}d lifted=%{public}s',
        id, String(lifted));
      if (this.replyDialogSeq !== seq) {
        this.getUIContext().getPromptAction().closeCustomDialog(id);
        return;
      }
      if (oldId !== 0 && !oldClosed) {
        oldClosed = true;
        try {
          this.getUIContext().getPromptAction().closeCustomDialog(oldId);
        } catch (err) {
          // 旧卡可能已被系统回收。
        }
      }
      this.replyDialogId = id;
      this.replyCardPinned = lifted;
      this.replyCardSwitching = false;
      if (lifted && this.showEmojiPanel) {
        this.openEmojiPanelDialog();
      } else if (lifted !== this.showEmojiPanel && this.keyboardVp === 0) {
        this.switchReplyCard(this.showEmojiPanel);
      }
    }).catch((err: BusinessError) => {
      // 打开失败（页面已在销毁流程等）：回退语义状态，不留"看起来开着"的假象。
      // hilog 探针：新旧卡交接异常定位用
      hilog.error(0x0, 'ReplyFocus', 'openReplyDialog reject code=%{public}d msg=%{public}s',
        err.code ?? -1, String(err.message ?? ''));
      if (this.replyDialogSeq === seq) {
        this.replyCardSwitching = false;
        if (oldId !== 0 && !oldClosed) {
          try {
            this.getUIContext().getPromptAction().closeCustomDialog(oldId);
          } catch (closeErr) {
            // 旧卡可能已被系统回收。
          }
        }
        this.replyDialogId = 0;
        this.replyCardPinned = false;
        this.showReply = false;
        this.replyEditEpoch++;
        this.replyImages.cancel();
        this.closeEmojiPanelDialog();
      }
    });
  }

  /** 关闭回复输入框。未发出的文字按回复目标持久化为草稿。 */
  private closeReplyBox(clearCurrentDraft: boolean = false): void {
    this.clearReplyDraftTimer();
    if (this.insertVisibilityTimer >= 0) {
      clearTimeout(this.insertVisibilityTimer);
      this.insertVisibilityTimer = -1;
    }
    this.clearReplyReconcileTimer();
    const targetPid: number = this.replyTargetPid;
    const targetSubPid: number = this.replyTargetSubPost !== undefined ? this.replyTargetSubPost.pid : 0;
    if (this.showReply && this.vm.tid > 0) {
      const accountKey: string = authSession.forumCacheSessionKey();
      if (clearCurrentDraft) {
        void clearReplyDraft(this.hostContext(), accountKey, this.vm.tid, targetPid, targetSubPid);
        if (targetPid === 0 && targetSubPid === 0) { this.mainReplyDraft = ''; }
      } else {
        const cleaned: string = this.replyDraftPayload(this.replyText);
        void saveReplyDraft(this.hostContext(), accountKey, this.vm.tid, targetPid, targetSubPid, cleaned);
        if (targetPid === 0 && targetSubPid === 0) { this.mainReplyDraft = cleaned; }
      }
    }
    this.replyEditEpoch++;
    this.replyImages.cancel();
    if (this.replyDialogId !== 0) {
      try {
        this.getUIContext().getPromptAction().closeCustomDialog(this.replyDialogId);
      } catch (err) {
        // 弹窗可能已被系统回收，静默兜底
      }
      this.replyDialogId = 0;
    }
    // 序号自增 = 作废所有在途回调（迟到的 onDidDisappear 不再误清新弹窗状态）
    this.replyDialogSeq++;
    this.showReply = false;
    this.replyCardPinned = false;
    this.replyCardSwitching = false;
    this.replyAwaitKeyboard = false;

    this.closeEmojiPanelDialog();
  }

  /** 表情选择使用独立弹窗；回复框关闭时同步关闭，避免遗留面板。 */
  private openEmojiPanelDialog(): void {
    if (this.emojiDialogId !== 0 || this.emojiDialogOpening || !this.showReply || !this.showEmojiPanel) {
      return;
    }
    const seq: number = ++this.emojiDialogSeq;
    this.emojiDialogOpening = true;
    this.getUIContext().getPromptAction().openCustomDialog(emojiPanelDialogOptions(
      (): void => {
        this.EmojiSheet()
      },
      this.screenWvp, this.emojiPanelHeight(),
      (): void => {
        // Back 只收面板、不动输入卡片（对齐输入法面板的返回语义）；
        // 必须走 setEmojiPanel——除了关弹窗还要把输入卡片落回原位
        hilog.info(0x0, 'ReplyFocus', 'panel onWillDismiss');
        if (this.emojiDialogSeq === seq) {
          this.setEmojiPanel(false);
        }
      },
      (): void => {
        if (this.emojiDialogSeq === seq) {
          this.emojiDialogId = 0;
          this.emojiDialogOpening = false;
          ++this.emojiDialogSeq;
          this.showEmojiPanel = false;
        }
      }
    )).then((id: number) => {
      if (this.emojiDialogSeq !== seq || !this.showReply || !this.showEmojiPanel) {
        if (this.emojiDialogSeq === seq) {
          this.emojiDialogOpening = false;
          ++this.emojiDialogSeq;
        }
        try {
          this.getUIContext().getPromptAction().closeCustomDialog(id);
        } catch (err) {
          // 面板已由系统回收；迟到句柄不再写回当前代次。
        }
        return;
      }
      this.emojiDialogOpening = false;
      this.emojiDialogId = id;
    }).catch(() => {
      // 打开失败：走唯一入口回收——除状态外还要把已抬起的输入卡片落回
      if (this.emojiDialogSeq === seq) {
        this.emojiDialogOpening = false;
        this.setEmojiPanel(false);
      }
    });
  }

  /** 收表情面板弹窗并作废尚未返回的打开请求，不动 `showEmojiPanel` 语义态。 */
  private closeEmojiPanelDialog(): void {
    const id: number = this.emojiDialogId;
    ++this.emojiDialogSeq;
    this.emojiDialogOpening = false;
    this.emojiDialogId = 0;
    if (id === 0) { return; }
    try {
      this.getUIContext().getPromptAction().closeCustomDialog(id);
    } catch (err) {
      // 弹窗可能已被系统回收，静默兜底
    }
  }

  setEmojiPanel(open: boolean, refocusAfterCollapse: boolean = false): void {
    if (open === this.showEmojiPanel) {
      return;
    }
    hilog.info(0x0, 'ReplyFocus', 'setEmojiPanel open=%{public}s refocus=%{public}s',
      String(open), String(refocusAfterCollapse));
    this.showEmojiPanel = open;
    if (open) {
      this.replyAwaitKeyboard = false;
      this.richCtl.stopEditing();
      if (this.replyCardPinned) {
        this.openEmojiPanelDialog();
      } else {
        this.switchReplyCard(true);
      }
    } else {
      this.closeEmojiPanelDialog();
      if (refocusAfterCollapse) {
        // 点输入框时保留固定卡片；键盘从下方升起，卡片始终留在原位。
        this.replyAwaitKeyboard = this.keyboardVp === 0;
        setTimeout(() => {
          if (this.replyAwaitKeyboard && this.keyboardVp === 0 && !this.showEmojiPanel) {
            this.replyAwaitKeyboard = false;
            this.switchReplyCard(false);
          }
        }, 1200);
      } else {
        this.replyAwaitKeyboard = false;
        this.switchReplyCard(false);
      }
    }
  }

  /** 表情态工具按钮：收起表情面板并主动唤起输入法。 */
  private showReplyKeyboard(): void {
    if (!this.showReply || !this.showEmojiPanel) {
      return;
    }
    this.setEmojiPanel(false, true);
    try {
      const focusController = this.getUIContext().getFocusController();
      focusController.activate(true, false);
      focusController.requestFocus('tdReplyRich');
    } catch (err) {
      hilog.warn(0x0, 'ReplyFocus', 'keyboard button focus failed code=%{public}s',
        String((err as BusinessError).code ?? '?'));
    }
  }

  /** 新卡先在旧卡位置接替，再关旧卡；避免先关后开造成的空白帧。 */
  private switchReplyCard(lifted: boolean): void {
    if (this.replyDialogId === 0 || this.replyCardSwitching || this.replyCardPinned === lifted) {
      return;
    }
    this.dismissVetoUntilMs = Date.now() + REPLY_PANEL_TRANSITION_MS + 100;
    this.openReplyDialog(lifted, true);
  }

  private rebuildReplySpansIfAny(): void {
    if (this.replyText.length === 0) {
      return;
    }
    const text: string = this.replyText;
    this.rebuildingReply = true;
    try {
      this.richCtl.deleteSpans();
      let i: number = 0;
      while (i < text.length) {
        if (text.charAt(i) === '#') {
          if (text.startsWith('#(pic,', i)) {
            const close: number = text.indexOf(')', i);
            const image: UploadedPostImage | undefined = close > i ?
              this.replyImages.inlineImageFor(text.substring(i, close + 1)) : undefined;
            if (image !== undefined) {
              try {
                if (this.richCtl.addImageSpan(image.localPreview,
                  { imageStyle: { size: replyImageSize(image) } }) < 0) { this.replyImages.restoreAttachment(image); }
              } catch (err) { this.replyImages.restoreAttachment(image); }
              i = close + 1; continue;
            }
          }
          // 收藏表情：#(meme,collect_...) —— 反查 VM 的 url→token 表
          if (text.startsWith('#(meme,', i)) {
            const close: number = text.indexOf(')', i);
            if (close > i) {
              const url: string = this.vm.memeUrlFor(text.substring(i, close + 1));
              if (url.length > 0) {
                this.richCtl.addImageSpan(url, {
                  imageStyle: { size: [REPLY_EMOJI_INLINE, REPLY_EMOJI_INLINE] }
                });
                i = close + 1;
                continue;
              }
            }
          }
          const close: number = text.indexOf(')', i);
          if (text.startsWith('#(', i) && close > i) {
            const code: string = emojiCodeFromReplyToken(text.substring(i, close + 1));
            if (code.length > 0) {
              this.richCtl.addImageSpan(emojiSrc(emojiImageUrl(code)), {
                imageStyle: { size: [REPLY_EMOJI_INLINE, REPLY_EMOJI_INLINE] }
              });
              i = close + 1;
              continue;
            }
          }
        }
        // 普通文本：吃到下一个 '#'（没有就到串尾）
        let k: number = text.indexOf('#', i + 1);
        if (k < 0) {
          k = text.length;
        }
        this.richCtl.addTextSpan(text.substring(i, k), { style: { fontColor: AppTheme.TEXT_MAIN } });
        i = k;
      }
    } finally { this.rebuildingReply = false; }
    // 重建后镜像重算（幂等：结果应与原值一致；有漂移也以 spans 为准自愈）
    this.syncReplyMirror();
  }

  /**
   * 失败文案由 VM 返回（未登录 / 在途 / 缺少吧信息 / 服务端报错），页面只负责展示；成功后保留阅读位置。
   */
  async submitReplyText(): Promise<void> {
    if (this.vm.replyPending) { return; }
    this.syncReplyMirror();
    const invalid: string = this.replyImages.submissionError(this.replyText, REPLY_MAX_LENGTH);
    if (invalid.length > 0) {
      this.safeToast(invalid, 1800);
      return;
    }
    const text: string = this.replyImages.content(this.replyText);
    const editEpoch: number = this.replyEditEpoch;
    const targetPid: number = this.replyTargetPid;
    const targetSubPost: SubPostItem | undefined = this.replyTargetSubPost;

    const tip: string = await this.vm.submitReply(this.hostContext(), text, targetPid,
      undefined, targetSubPost);
    if (editEpoch !== this.replyEditEpoch) { return; }
    if (this.vm.pendingRiskDraft !== undefined) {
      // 命中显性风控：保留当前输入草稿，等待嵌入式 ArkWeb 验证完成后自动重发
      return;
    }
    if (tip.length > 0) {
      this.safeToast(tip, 2200);
      return;
    }
    this.closeReplyBox(true);
    // 成功后清输入区：图文一起删（deleteSpans 不传参 = 全部），镜像归零
    this.richCtl.deleteSpans();
    this.replyText = '';
    this.replyImages.reset();
    if (targetPid > 0) {
      const visible: boolean = this.vm.subState(targetPid).subPosts.some(
        (sub: SubPostItem): boolean => sub.pid === this.vm.lastReplyPid);
      this.safeToast(visible ? '回复已发布' : '回复已发布，可在本层回复里查看', 2200);
      return;
    }
    const insertedIdx: number = this.vm.lastInsertedReplyIndex;
    this.safeToast(insertedIdx >= 0 ? '评论已发布' : '评论已发布，可刷新查看', 2200);
    if (insertedIdx >= 0) {
      this.ensureInsertedReplyVisible(insertedIdx);
    }
  }

  private async handleRiskVerified(): Promise<void> {
    const tip: string = await this.vm.retryFrozenReplyAfterVerify(this.hostContext());
    if (this.vm.pendingRiskDraft !== undefined) {
      return;
    }
    if (tip.length > 0) {
      this.safeToast(tip, 2400);
      return;
    }
    this.closeReplyBox(true);
    this.richCtl.deleteSpans();
    this.replyText = '';
    this.replyImages.reset();
    this.safeToast('验证通过，评论已发送', 1800);
  }

  /**
   * 超长楼层可视性兜底：先等软键盘收起引起视口高度变化后，再检查插入位是否落在当前可视区内；
   * 若超出视口（如超长主楼或超长锚点楼层把新评论顶到下方），平滑滚入可视区中部。
   */
  private ensureInsertedReplyVisible(insertIndex: number): void {
    if (this.insertVisibilityTimer >= 0) {
      clearTimeout(this.insertVisibilityTimer);
      this.insertVisibilityTimer = -1;
    }
    this.insertVisibilityTimer = setTimeout((): void => {
      this.insertVisibilityTimer = -1;
      if (!this.commentsActive) {
        return;
      }
      const anchor: CommentViewportAnchor = this.vm.currentViewportAnchor();
      const inView: boolean = anchor.visibleEndIndex >= 0 &&
        insertIndex >= anchor.visibleStartIndex &&
        insertIndex <= anchor.visibleEndIndex;
      if (!inView) {
        if (!this.isDualPaneDetail() && this.threadIntroHeight > 0) {
          try {
            this.outerScroller.scrollTo({ xOffset: 0, yOffset: this.threadIntroHeight, animation: this.scrollAnimate() });
          } catch (_) {}
        }
        try {
          this.activeReplyScroller().scrollToIndex(insertIndex, this.scrollAnimate(), ScrollAlign.CENTER);
        } catch (_) {}
      }
    }, 120);
  }

  /** 回复目标作者的昵称。找不到返回空串，占位文案退回通用的「发表评论」 */
  private authorNameOf(pid: number): string {
    const post: PostItem | undefined = this.vm.postByPid(pid);
    // `displayName` 是 name_show 优先的结果，与楼层里显示的名字同源
    return post === undefined ? '' : post.author.displayName;
  }

  /** 防止分享面板启动期间连续点击重复打开。 */
  private shareOpening: boolean = false;

  private threadShareForumName(): string {
    return resolveForumName(this.vm.detail.forumName, this.vm.forumNameHint);
  }

  private threadShareTitle(): string {
    return formatShareTitle(this.vm.detail.title, '贴吧帖子');
  }

  private threadShareUrl(): string {
    return buildThreadShareUrl(this.vm.tid);
  }

  private threadMainBodyText(): string {
    const main: PostItem | undefined = this.vm.mainPost();
    if (main === undefined) { return ''; }
    return commentText(mainPostCommentTarget(main, this.vm.tid, this.vm.detail.title), false);
  }

  private threadFirstImageUrl(): string {
    const main: PostItem | undefined = this.vm.mainPost();
    if (main !== undefined) {
      for (let i = 0; i < main.contents.length; i++) {
        const piece = main.contents[i];
        if (piece.kind === ContentKind.IMAGE) {
          const url: string = piece.imageUrl.length > 0 ? piece.imageUrl : piece.originImageUrl;
          if (url.length > 0) { return url; }
        }
      }
    }
    if (this.vm.detail.video !== undefined && this.vm.detail.video.cover.length > 0) {
      return this.vm.detail.video.cover;
    }
    return '';
  }

  private threadShareDescription(): string {
    const parts: string[] = [];
    const forum: string = this.threadShareForumName();
    if (forum.length > 0) {
      parts.push(formatForumShareTitle(forum));
    }
    const main: PostItem | undefined = this.vm.mainPost();
    if (main !== undefined && main.author.displayName.length > 0) {
      parts.push(main.author.displayName);
    }
    const body: string = this.threadMainBodyText().replace(/\s+/g, ' ').trim();
    if (body.length > 0) {
      parts.push(body);
    }
    return formatShareDescription(parts);
  }

  private async shareThread(): Promise<void> {
    if (this.shareOpening) {
      return;
    }
    const url: string = this.threadShareUrl();
    if (url.length === 0) {
      this.safeToast('帖子链接暂不可用');
      return;
    }
    this.shareOpening = true;
    try {
      const opts: ShareWebPageOptions = new ShareWebPageOptions();
      opts.description = this.threadShareDescription();
      opts.thumbnailUrl = this.threadFirstImageUrl();
      await shareWebPage(this.hostContext(), this.threadShareTitle(), url, opts);
    } catch (err) {
      const error: BusinessError = err as BusinessError;
      hilog.error(0x0, 'ThreadShare', 'system share failed code=%{public}d', error.code);
      this.safeToast('暂时无法打开系统分享，请稍后重试');
    } finally {
      this.shareOpening = false;
    }
  }

  private async openThreadInBrowser(): Promise<void> {
    const url: string = this.threadShareUrl();
    if (url.length === 0) {
      this.safeToast('帖子链接暂不可用');
      return;
    }
    const ok: boolean = await openShareLinkInBrowser(this.hostContext(), url);
    if (!ok) {
      this.safeToast('无法打开浏览器');
    }
  }

  private buildThreadCardContent(): ShareCardContent {
    const card: ShareCardContent = new ShareCardContent();
    card.kind = ShareCardKind.THREAD;
    card.title = this.threadShareTitle();
    const bodyResult: [string, boolean] = formatCardBody(this.threadMainBodyText());
    card.body = bodyResult[0];
    card.truncated = bodyResult[1];
    card.forumName = this.threadShareForumName();
    const main: PostItem | undefined = this.vm.mainPost();
    card.authorName = main !== undefined ? main.author.displayName : '';
    const replyCount: number = this.displayedReplyCount();
    card.metaText = replyCount > 0 ? `${replyCount} 回复` : '';
    card.url = this.threadShareUrl();
    card.imageUrl = this.threadFirstImageUrl();
    return card;
  }

  private openThreadShareCard(): void {
    const url: string = this.threadShareUrl();
    if (url.length === 0) {
      this.safeToast('帖子链接暂不可用');
      return;
    }
    this.shareCardSheet.present(this.buildThreadCardContent());
  }

  private openCommentShareCard(target: CommentTarget): void {
    const url: string = commentShareLink(target);
    if (url.length === 0) {
      this.safeToast('链接暂不可用');
      return;
    }
    let card: ShareCardContent;
    if (target.isMainPost) {
      card = this.buildThreadCardContent();
    } else {
      card = new ShareCardContent();
      card.kind = ShareCardKind.COMMENT;
      card.title = formatShareTitle(target.title || this.vm.detail.title, '贴吧帖子');
      const bodyResult: [string, boolean] = formatCardBody(commentText(target, false));
      card.body = bodyResult[0];
      card.truncated = bodyResult[1];
      card.forumName = this.threadShareForumName();
      card.authorName = target.author.displayName;
      card.metaText = target.parentPid > 0 ? '楼中楼' : (target.floor > 0 ? `${target.floor}楼` : '');
      card.url = url;
    }
    // 等评论动作半模态退场完毕后再展示分享卡片，避免双 bindSheet 同帧争夺窗口。
    if (this.shareCardDelayTimer >= 0) {
      clearTimeout(this.shareCardDelayTimer);
    }
    this.shareCardDelayTimer = setTimeout((): void => {
      this.shareCardDelayTimer = -1;
      this.shareCardSheet.present(card);
    }, 180);
  }

  /** 写接口尚未实现时的统一反馈，避免给出虚假的操作结果 */
  toastNotAvailable(action: string): void {
    this.safeToast(`${action}暂未开放`, 2000);
  }

  private forumTitleText(): string {
    const name: string = forumChipText(this.vm.detail.forumName, this.vm.forumNameHint);
    return name.endsWith('吧') ? name : `${name}吧`;
  }

  private forumTitleSubtitle(): string {
    return this.vm.detail.forumMemberNum > 0 ? `${formatForumCount(this.vm.detail.forumMemberNum)} 关注` : '';
  }

  private rawContainerWidthVp(): number {
    return resolveContainerWidthVp(this.containerSize.width,
      this.screenWvp > 0 ? this.screenWvp : windowBreakpoint.widthVp);
  }

  private effectiveDetailWidthVp(): number {
    const w: number = this.rawContainerWidthVp();
    return containerEffectiveListWidthVp(w, containerReadingMaxCapVp(w));
  }

  private navPillMaxWidth(): number {
    const fallbackBarW: number = this.isDualPaneDetail()
      ? this.rawContainerWidthVp() / 2
      : this.rawContainerWidthVp();
    const barW: number = this.navBarWidth > 0 ? this.navBarWidth : fallbackBarW;
    const innerW: number = Math.max(0, barW - 24);
    const leftSideW: number = 40;
    const hasExpandCommentsBtn: boolean = windowBreakpoint.isWide && !this.isDualPaneDetail();
    const rightSideW: number = TOP_ACTION_PILL_WIDTH + (hasExpandCommentsBtn ? 40 + 10 : 0);
    const symmetricSide: number = Math.max(leftSideW, rightSideW) + 10;
    return Math.max(0, Math.floor(innerW - symmetricSide * 2));
  }

  private openForum(): void {
    const name: string = resolveForumName(this.vm.detail.forumName, this.vm.forumNameHint);
    if (name.length === 0) {
      this.safeToast('吧信息还没加载出来', 1800);
      return;
    }

    NavigationService.openForum({ forumName: name });
  }

  /**
   * 主帖作者名后的等级文案：贴吧展示等级名而不是裸数字，所以 level_name 优先，只给了数字才退回 `Lv.N`；
   * 两者都没有就不显示徽章，不编 Lv.0。
   */
  private authorLevelText(): string {
    const author: UserBrief = this.vm.detail.author;
    if (author.levelName.length > 0) {
      return author.levelName;
    }
    return author.level > 0 ? `Lv.${author.level}` : '';
  }

  /**
   * 作者行第二行的「时间 / 地区 / 内容声明」：时间取 1 楼发布时间（同 `model/TimeText`），地区取作者 IP 归属地
   * （`thread.author` 常缺，由 `mergeAuthorFallback` 从 `user_list` 补齐），声明取 `thread.content_statement`。
   * 三段都缺返回空串，界面据此整行不渲染。
   */
  private authorMetaLine(): string {
    const parts: string[] = [];
    const time: string = this.mainPostTimeText();
    if (time.length > 0) {
      parts.push(time);
    }
    const region: string = this.vm.detail.author.ipLocation;
    if (region.length > 0) {
      parts.push(region);
    }
    // 没写内容声明的帖子这个字段是空串，不显示（不是所有帖子都有声明）
    const statement: string = this.vm.detail.contentStatement;
    if (statement.length > 0) {
      parts.push(statement);
    }
    return parts.join('  ');
  }

  /** 主帖（1 楼）的发布时间文案；详情还没回来时为空串 */
  private mainPostTimeText(): string {
    const posts: PostItem[] = this.vm.visiblePosts;
    if (posts.length === 0) {
      return '';
    }
    return formatCommentTime(posts[0].timeMs, Date.now());
  }

  /**
   * 导航层右侧三个图标的点击分发。没把回调当参数传进 `@Builder`（Builder 参数按值传入，
   * 传函数引用在本项目里有过崩溃先例），这里按 label 分发。
   */
  private onNavTap(label: string): void {
    if (label === '更多') {
      this.showMore = !this.showMore;
      return;
    }
    this.toastNotAvailable(label);
  }

  private replyDraftPayload(raw: string): string {
    return raw.replace(/#\(pic,[^)]+\)/g, '').trim();
  }

  private clearReplyDraftTimer(): void {
    if (this.replyDraftTimer >= 0) {
      clearTimeout(this.replyDraftTimer);
      this.replyDraftTimer = -1;
    }
  }

  private clearReplyReconcileTimer(): void {
    if (this.replyReconcileTimer >= 0) {
      clearTimeout(this.replyReconcileTimer);
      this.replyReconcileTimer = -1;
    }
  }

  private reconcileReplyDialogAfterReturn(): void {
    if (!this.showReply || this.replyImages.upload.selecting || this.replyCardSwitching) {
      return;
    }
    if (this.replyDialogId !== 0 && this.replyEditorReady) {
      return;
    }
    this.clearReplyReconcileTimer();
    this.replyReconcileTimer = setTimeout((): void => {
      this.replyReconcileTimer = -1;
      if (this.showReply && !this.replyEditorReady && !this.replyImages.upload.selecting &&
        !this.replyCardSwitching) {
        this.closeReplyBox();
      }
    }, 160);
  }

  private setThreadScrollHidden(hidden: boolean): void {
    if (this.threadScrollHidden === hidden) { return; }
    this.threadScrollHidden = hidden;
    if (hidden) {
      this.showMore = false;
      this.popupMenuShow = false;
    }
  }

  private topBarHiddenByScroll(): boolean {
    return this.threadScrollHidden && homeNavigationHideStore.hideTopNavigation &&
      !this.videoMode && !this.viewerHidesTitleBar && !this.showReply;
  }

  private bottomBarHiddenByScroll(): boolean {
    return this.threadScrollHidden && homeNavigationHideStore.hideBottomNavigation &&
      !this.showReply;
  }

  private handlePostListDidScroll(scrollOffset: number, scrollState: ScrollState): void {
    if (this.videoMode) {
      this.setThreadScrollHidden(false);
      this.threadScrollAccumY = 0;
      return;
    }
    let yOffset: number = 0;
    try {
      yOffset = this.listScrollDistanceVp();
    } catch (_) {
      return;
    }
    const nextFog: boolean = Number.isFinite(yOffset) && yOffset > TOP_BAR_FOG_SCROLL_THRESHOLD_VP;
    if (nextFog !== this.topFogVisible) {
      this.topFogVisible = nextFog;
    }
    if (yOffset <= 24) {
      this.threadScrollAccumY = 0;
      this.setThreadScrollHidden(false);
      if (Date.now() >= this.commentsTopLatchUntil) {
        this.atCommentsTopStage = false;
        this.listStartIndex = 0;
      }
      this.updateFloatingCollapseTarget();
      return;
    }
    if (scrollState === ScrollState.Scroll && this.atCommentsTopStage) {
      this.atCommentsTopStage = false;
      this.commentsTopLatchUntil = 0;
    }
    if (this.showReply || this.showCommentRiskWarning || this.showJump || this.showSubSheet || this.subDetailPid !== 0) {
      this.setFloatingCollapseTarget(FloatingCollapseKind.NONE, 0, -1);
      return;
    }
    if (scrollState === ScrollState.Idle) {
      this.threadScrollAccumY = 0;
      this.updateFloatingCollapseTarget();
      return;
    }
    const dy: number = scrollOffset;
    if (dy > 0 && yOffset > 64) {
      this.threadScrollAccumY = this.threadScrollAccumY < 0 ? dy : this.threadScrollAccumY + dy;
      if (this.threadScrollAccumY >= 36) {
        this.setThreadScrollHidden(true);
        this.threadScrollAccumY = 0;
      }
    } else if (dy < 0) {
      this.threadScrollAccumY = this.threadScrollAccumY > 0 ? dy : this.threadScrollAccumY + dy;
      if (this.threadScrollAccumY <= -18) {
        this.setThreadScrollHidden(false);
        this.threadScrollAccumY = 0;
      }
    }
    this.updateFloatingCollapseTarget();
  }

  private clearCollapseProbeTimer(): void {
    if (this.collapseProbeTimer >= 0) {
      clearTimeout(this.collapseProbeTimer);
      this.collapseProbeTimer = -1;
    }
  }

  private scheduleFloatingCollapseProbe(): void {
    this.clearCollapseProbeTimer();
    this.collapseProbeTimer = setTimeout((): void => {
      this.collapseProbeTimer = -1;
      if (!this.commentsActive) { return; }
      this.updateFloatingCollapseTarget();
    }, 80);
  }

  private mainPostBodyPieces(item: PostItem): ContentPiece[] {
    if (!this.videoMode) {
      return item.contents;
    }
    return item.contents.filter((piece: ContentPiece): boolean =>
      !(piece.kind === ContentKind.LINK &&
        (piece.link === this.vm.detail.video?.url || /^https?:\/\/tb-video\.bdstatic\.com\//.test(piece.link))));
  }

  private isMainPostLong(item: PostItem): boolean {
    const viewportH: number = this.popupViewportHeight > 0 ? this.popupViewportHeight : this.postListAreaHeight;
    const contentViewportH: number = viewportH > 0 ? Math.max(240, viewportH - this.titleBarH) : 0;
    const introH: number = this.isDualPaneDetail()
      ? (this.mainBodyExpandedHeight > 0 ? this.mainBodyExpandedHeight + 120 : 0)
      : this.threadIntroHeight;
    return isMainPostCollapsible(this.mainBodyExpandedHeight, this.mainPostBodyPieces(item),
      this.mainImageWidth(), POST_BODY_SIZE, POST_BODY_LINE_HEIGHT, introH, contentViewportH);
  }

  private setFloatingCollapseTarget(kind: FloatingCollapseKind, pid: number, listIndex: number): void {
    if (this.floatingCollapseKind !== kind) {
      this.floatingCollapseKind = kind;
    }
    if (this.floatingCollapsePid !== pid) {
      this.floatingCollapsePid = pid;
    }
    this.floatingCollapseIndex = listIndex;
  }

  private findReplyListIndexByPid(pid: number): number {
    if (pid <= 0) {
      return -1;
    }
    const source = this.vm.floorsFor !== undefined ? this.vm.floorsFor(this.vm.sortType) : this.vm.floors;
    const total: number = source.totalCount();
    for (let i: number = 0; i < total; i++) {
      const row: PostItem = source.getData(i);
      if (row !== undefined && row.pid === pid) {
        return i;
      }
    }
    return -1;
  }

  private updateFloatingCollapseTarget(): void {
    if (this.videoMode || this.vm.visiblePosts.length === 0) {
      this.setFloatingCollapseTarget(FloatingCollapseKind.NONE, 0, -1);
      return;
    }
    const viewportH: number = this.popupViewportHeight > 0 ? this.popupViewportHeight : this.postListAreaHeight;
    if (viewportH <= 0) {
      this.setFloatingCollapseTarget(FloatingCollapseKind.NONE, 0, -1);
      return;
    }
    const safeTop: number = this.topBarHiddenByScroll() ? this.statusBarH : this.titleBarH;

    // 1. 先检查当前已展开的长评论是否在视口阅读中段（用户主动展开的评论优先级高）。
    if (this.expandedCommentPids.length > 0) {
      let outerY: number = 0;
      if (!this.isDualPaneDetail()) {
        try {
          const rawOuter: number = this.outerScroller.currentOffset().yOffset;
          if (Number.isFinite(rawOuter)) { outerY = Math.max(0, rawOuter); }
        } catch (_) {}
      }
      const listTopInScreen: number = this.isDualPaneDetail()
        ? (this.titleBarH + this.replySummaryHeight)
        : Math.max(0, this.titleBarH + this.threadIntroHeight + this.replySummaryHeight - outerY);
      const scroller: ListScroller = this.activeReplyScroller();
      const candidates: FloatingCollapseCandidate[] = [];
      for (let i: number = 0; i < this.expandedCommentPids.length; i++) {
        const pid: number = this.expandedCommentPids[i];
        const listIdx: number = this.findReplyListIndexByPid(pid);
        if (listIdx < 0) { continue; }
        try {
          const rect: RectResult = scroller.getItemRect(listIdx);
          if (rect !== undefined && rect.height > 0) {
            candidates.push({
              kind: FloatingCollapseKind.COMMENT,
              pid: pid,
              listIndex: listIdx,
              topVp: listTopInScreen + rect.y,
              heightVp: rect.height
            });
          }
        } catch (_) {}
      }
      const picked: FloatingCollapseTarget | undefined = selectFloatingCollapseCandidate(
        candidates, viewportH, safeTop);
      if (picked !== undefined) {
        this.setFloatingCollapseTarget(picked.kind, picked.pid, picked.listIndex);
        return;
      }
    }

    // 2. 再检查超长主帖正文是否处于中段阅读。
    const main: PostItem = this.vm.visiblePosts[0];
    const mainCollapsible: boolean = this.isMainPostLong(main);
    let mainScrollY: number = 0;
    try {
      const rawY: number = this.isDualPaneDetail()
        ? this.mainPostScroller.currentOffset().yOffset
        : this.outerScroller.currentOffset().yOffset;
      if (Number.isFinite(rawY)) { mainScrollY = Math.max(0, rawY); }
    } catch (_) {}
    const mainIntroH: number = this.isDualPaneDetail()
      ? (this.mainBodyExpandedHeight > 0 ? this.mainBodyExpandedHeight + 120 : 0)
      : this.threadIntroHeight;
    if (shouldShowMainPostFloatingCollapse(!this.mainPostCollapsed, mainCollapsible,
      mainScrollY, mainIntroH, this.titleBarH, viewportH)) {
      this.setFloatingCollapseTarget(FloatingCollapseKind.MAIN_POST, main.pid, 0);
      return;
    }

    this.setFloatingCollapseTarget(FloatingCollapseKind.NONE, 0, -1);
  }

  private collapseMainPostAndScroll(): void {
    let scrolledDown: boolean = false;
    try {
      const y: number = this.isDualPaneDetail()
        ? this.mainPostScroller.currentOffset().yOffset
        : this.outerScroller.currentOffset().yOffset;
      scrolledDown = Number.isFinite(y) && y > 16;
    } catch (_) {}
    this.mainPostCollapsed = true;
    this.setFloatingCollapseTarget(FloatingCollapseKind.NONE, 0, -1);
    if (scrolledDown) {
      try {
        if (this.isDualPaneDetail()) {
          this.mainPostScroller.scrollTo({ xOffset: 0, yOffset: 0, animation: this.scrollAnimate() });
        } else {
          this.outerScroller.scrollTo({ xOffset: 0, yOffset: 0, animation: this.scrollAnimate() });
        }
      } catch (_) {}
    }
  }

  private toggleMainPostCollapse(): void {
    if (!this.mainPostCollapsed) {
      this.collapseMainPostAndScroll();
    } else {
      this.mainPostCollapsed = false;
      this.scheduleFloatingCollapseProbe();
    }
  }

  private toggleCommentExpand(pid: number): void {
    if (pid <= 0) {
      return;
    }
    if (this.expandedCommentPids.includes(pid)) {
      this.collapseCommentByPid(pid, false);
    } else {
      this.expandedCommentPids = addPidToList(this.expandedCommentPids, pid);
      this.scheduleFloatingCollapseProbe();
    }
  }

  private collapseCommentByPid(pid: number, forceScrollBack: boolean): void {
    const listIdx: number = this.findReplyListIndexByPid(pid);
    const scroller: ListScroller = this.activeReplyScroller();
    let shouldScrollBack: boolean = forceScrollBack;
    if (!shouldScrollBack && listIdx >= 0) {
      try {
        const rect: RectResult = scroller.getItemRect(listIdx);
        const safeTop: number = this.topBarHiddenByScroll() ? this.statusBarH : this.titleBarH;
        let outerY: number = 0;
        if (!this.isDualPaneDetail()) {
          const rawOuter: number = this.outerScroller.currentOffset().yOffset;
          if (Number.isFinite(rawOuter)) { outerY = Math.max(0, rawOuter); }
        }
        const listTopInScreen: number = this.isDualPaneDetail()
          ? (this.titleBarH + this.replySummaryHeight)
          : Math.max(0, this.titleBarH + this.threadIntroHeight + this.replySummaryHeight - outerY);
        if (rect !== undefined && listTopInScreen + rect.y < safeTop) {
          shouldScrollBack = true;
        }
      } catch (_) {}
    }

    this.expandedCommentPids = removePidFromList(this.expandedCommentPids, pid);
    if (this.floatingCollapseKind === FloatingCollapseKind.COMMENT && this.floatingCollapsePid === pid) {
      this.setFloatingCollapseTarget(FloatingCollapseKind.NONE, 0, -1);
    }
    if (shouldScrollBack && listIdx >= 0) {
      const animate: boolean = this.scrollAnimate();
      const extraTopVp: number = this.isDualPaneDetail()
        ? 0
        : (this.topBarHiddenByScroll() ? -(this.statusBarH + 8) : -(this.titleBarH + 6));
      setTimeout((): void => {
        if (!this.commentsActive) { return; }
        try {
          if (extraTopVp !== 0) {
            scroller.scrollToIndex(listIdx, animate, ScrollAlign.START, {
              extraOffset: LengthMetrics.vp(extraTopVp)
            });
          } else {
            scroller.scrollToIndex(listIdx, animate, ScrollAlign.START);
          }
        } catch (_) {}
        this.scheduleFloatingCollapseProbe();
      }, 24);
    } else {
      this.scheduleFloatingCollapseProbe();
    }
  }

  private shouldShowFloatingCollapse(): boolean {
    return this.floatingCollapseKind !== FloatingCollapseKind.NONE &&
      !this.videoMode &&
      !this.showReply &&
      !this.showSubSheet &&
      !this.showJump &&
      !this.showMore &&
      !this.showCommentPermission &&
      !this.showCommentRiskWarning &&
      !this.popupMenuShow &&
      this.viewerUrl.length === 0 &&
      this.viewerUrls.length === 0 &&
      this.vm.pendingRiskDraft === undefined;
  }

  private floatingCollapseBottomMargin(): number {
    const resumeOffset: number = (this.resumeFloor >= 5 && this.viewerUrl.length === 0 &&
      !this.showReply && !this.showSubSheet) ? 48 : 0;
    if (this.isDualPaneDetail()) {
      return (this.bottomBarHiddenByScroll()
        ? BOTTOM_BAR_BOTTOM_MARGIN + 10
        : BOTTOM_BAR_BOTTOM_MARGIN + ACTION_PILL_HEIGHT + 12) + resumeOffset;
    }
    const isPopupMode: boolean = !visualThemeStore.isPaper &&
      threadActionBarStore.style !== ThreadActionBarStyle.SPLIT_IMMERSIVE;
    if (isPopupMode) {
      return BOTTOM_BAR_BOTTOM_MARGIN + ACTION_PILL_HEIGHT + 24 + resumeOffset;
    }
    return (this.bottomBarHiddenByScroll()
      ? BOTTOM_BAR_BOTTOM_MARGIN + 10
      : BOTTOM_BAR_BOTTOM_MARGIN + ACTION_PILL_HEIGHT + 12) + resumeOffset;
  }

  private handleFloatingCollapseTap(): void {
    if (this.floatingCollapseKind === FloatingCollapseKind.MAIN_POST) {
      this.collapseMainPostAndScroll();
    } else if (this.floatingCollapseKind === FloatingCollapseKind.COMMENT && this.floatingCollapsePid > 0) {
      this.collapseCommentByPid(this.floatingCollapsePid, true);
    }
  }

  @Builder
  FloatingCollapseAction() {
    Row() {
      if (this.isDualPaneDetail()) {
        if (this.floatingCollapseKind === FloatingCollapseKind.MAIN_POST) {
          Row() {
            FloatingCollapsePill({
              visible: this.shouldShowFloatingCollapse(),
              label: '收起内容',
              accessibilityLabel: '收起长正文并返回顶部',
              onCollapse: (): void => { this.handleFloatingCollapseTap(); }
            })
          }
          .width('50%')
          .justifyContent(FlexAlign.Center)
          .hitTestBehavior(HitTestMode.Transparent)
        } else {
          Blank().width('50%').hitTestBehavior(HitTestMode.Transparent)
          Row() {
            FloatingCollapsePill({
              visible: this.shouldShowFloatingCollapse(),
              label: '收起内容',
              accessibilityLabel: '收起长评论并返回顶部',
              onCollapse: (): void => { this.handleFloatingCollapseTap(); }
            })
          }
          .width('50%')
          .justifyContent(FlexAlign.Center)
          .hitTestBehavior(HitTestMode.Transparent)
        }
      } else {
        FloatingCollapsePill({
          visible: this.shouldShowFloatingCollapse(),
          label: '收起内容',
          accessibilityLabel: this.floatingCollapseKind === FloatingCollapseKind.MAIN_POST
            ? '收起长正文并返回顶部' : '收起长评论并返回顶部',
          onCollapse: (): void => { this.handleFloatingCollapseTap(); }
        })
      }
    }
    .width('100%')
    .justifyContent(this.isDualPaneDetail() ? FlexAlign.Start : FlexAlign.Center)
    .margin({ bottom: this.floatingCollapseBottomMargin() })
    .animation(motionConfig.standardParam(220))
    .hitTestBehavior(HitTestMode.Transparent)
    .clip(false)
  }

  private persistCurrentReplyDraft(): void {
    this.clearReplyDraftTimer();
    if (this.vm.tid <= 0) { return; }
    const targetPid: number = this.replyTargetPid;
    const targetSubPid: number = this.replyTargetSubPost !== undefined ? this.replyTargetSubPost.pid : 0;
    const cleaned: string = this.replyDraftPayload(this.replyText);
    void saveReplyDraft(this.hostContext(), authSession.forumCacheSessionKey(),
      this.vm.tid, targetPid, targetSubPid, cleaned);
    if (targetPid === 0 && targetSubPid === 0) {
      this.mainReplyDraft = cleaned;
    }
  }

  private scheduleReplyDraftSave(): void {
    if (!this.showReply || this.vm.tid <= 0) { return; }
    this.clearReplyDraftTimer();
    this.replyDraftTimer = setTimeout((): void => {
      this.replyDraftTimer = -1;
      if (!this.showReply) { return; }
      this.persistCurrentReplyDraft();
    }, 600);
  }

  private clearResumeTimers(): void {
    if (this.progressSaveTimer >= 0) {
      clearTimeout(this.progressSaveTimer);
      this.progressSaveTimer = -1;
    }
    if (this.resumeHideTimer >= 0) {
      clearTimeout(this.resumeHideTimer);
      this.resumeHideTimer = -1;
    }
  }

  private scheduleResumeAutoHide(): void {
    if (this.resumeHideTimer >= 0) { clearTimeout(this.resumeHideTimer); }
    this.resumeHideTimer = setTimeout((): void => {
      this.resumeHideTimer = -1;
      if (!this.resumingFloor) {
        this.resumeFloor = 0;
      }
    }, 8000);
  }

  private onPostScrollIndex(start: number, end: number, center: number = -1): void {
    this.replyFirstIndexBySort.set(this.vm.sortType, Math.max(0, start));
    // 业务仅区分 0（主帖）/ 1（评论顶）/ 2（评论深处）三态，避免评论区每滚一楼都写 @Local 触发根组件重绘。
    const atComments: boolean = this.isDualPaneDetail() || this.outerPassedIntro();
    const startBucket: number = start >= 1 ? 2 : (atComments ? 1 : 0);
    if (this.listStartIndex !== startBucket) {
      this.listStartIndex = startBucket;
    }
    if (Date.now() >= this.commentsTopLatchUntil && start >= 1 && this.atCommentsTopStage) {
      this.atCommentsTopStage = false;
    }
    const headerCount: number = 0;
    const anchor: CommentViewportAnchor = buildViewportAnchorFromList(
      start, end, center, this.vm.visibleReplies.length, headerCount);
    this.vm.updateViewportAnchor(anchor);
    if ((start > 0 || end >= 0) &&
      this.vm.hasMore && !this.vm.isLoadingMore && !this.vm.loading && !this.vm.isRefreshing &&
      !this.vm.isSwitchingSort && !this.vm.isJumpingFloor && this.vm.focusedReplyPid === 0 &&
      this.vm.errorText.length === 0 &&
      !(this.vm.isFirstPageLoaded && start === 0 && this.warmNextPageTimer >= 0) &&
      shouldPrefetchByIndex(end, headerCount, this.vm.visibleReplies.length, DETAIL_REPLY_PREFETCH_LEAD)) {
      this.clearWarmNextPageTimer();
      void this.vm.loadMore(this.hostContext());
    }
    if (this.vm.sortType !== ReplySortType.ASC || this.vm.visiblePosts.length <= 1) { return; }
    const replyIdx: number = start >= 0 ? start : (end >= 0 ? end : -1);
    if (replyIdx < 0) { return; }
    const postIdx: number = replyIdx + 1;
    if (postIdx <= 0 || postIdx >= this.vm.visiblePosts.length) { return; }
    const post: PostItem = this.vm.visiblePosts[postIdx];
    if (post.floor < 2) { return; }
    if (this.resumeFloor > 0 && !this.resumingFloor && post.floor >= this.resumeFloor) {
      this.resumeFloor = 0;
    }
    if (post.floor === this.trackedFloor && post.pid === this.trackedPid) { return; }
    this.trackedFloor = post.floor;
    this.trackedPid = post.pid;
    if (this.progressSaveTimer >= 0) { clearTimeout(this.progressSaveTimer); }
    this.progressSaveTimer = setTimeout((): void => {
      this.progressSaveTimer = -1;
      this.flushReadingProgress();
    }, 1200);
  }

  private flushReadingProgress(): void {
    if (this.vm.tid <= 0 || this.trackedFloor < 2) { return; }
    void saveBrowseProgress(this.hostContext(), this.vm.tid, this.trackedFloor, this.trackedPid);
  }

  private async triggerResumeFloor(): Promise<void> {
    const target: number = this.resumeFloor;
    if (target < 2 || this.resumingFloor || this.vm.isJumpingFloor) { return; }
    this.resumingFloor = true;
    if (this.resumeHideTimer >= 0) {
      clearTimeout(this.resumeHideTimer);
      this.resumeHideTimer = -1;
    }
    try {
      const result: FloorJumpResult = await this.vm.jumpToFloor(this.hostContext(), target);
      if (!this.commentsActive) { return; }
      this.resumeFloor = 0;
      if (result.status === FloorJumpStatus.FOUND) {
        if (result.loadedNewPage) {
          this.getUIContext().postFrameCallback(new ThreadCommentsFrame((): void => {
            if (!this.commentsActive) { return; }
            this.jumpToPost(result.index);
          }));
        } else {
          this.jumpToPost(result.index);
        }
      } else if (result.message.length > 0 && result.status !== FloorJumpStatus.CANCELLED) {
        this.safeToast(result.message, 2000);
      }
    } finally {
      this.resumingFloor = false;
    }
  }

  @Builder
  ResumeProgressPill() {
    Row({ space: 8 }) {
      if (this.resumingFloor) {
        LoadingProgress().width(14).height(14).color(AppTheme.ACCENT)
      } else {
        SymbolGlyph($r('sys.symbol.bookmark')).fontSize(14).maxFontScale(1).fontColor([AppTheme.ACCENT])
      }
      Text(this.resumingFloor ? `正在定位第 ${this.resumeFloor} 楼…` : `上次看到第 ${this.resumeFloor} 楼`)
        .fontSize(13).fontColor(AppTheme.TEXT_MAIN).fontFeature('"tnum" 1').maxLines(1)
      if (!this.resumingFloor) {
        Text('定位').fontSize(13).fontWeight(FontWeight.Medium).fontColor(AppTheme.ACCENT)
        SymbolGlyph($r('sys.symbol.xmark')).fontSize(12).maxFontScale(1).fontColor([AppTheme.TEXT_MUTED])
          .padding({ left: 4, top: 4, bottom: 4 })
          .accessibilityText('关闭上次阅读位置提示')
          .onClick((): void => {
            this.resumeFloor = 0;
            if (this.resumeHideTimer >= 0) { clearTimeout(this.resumeHideTimer); this.resumeHideTimer = -1; }
          })
      }
    }
    .padding({ left: 14, right: 12, top: 9, bottom: 9 })
    .borderRadius(20)
    .backgroundColor(AppTheme.CARD)
    .border({ width: 0.5, color: AppTheme.DIVIDER })
    .shadow({ radius: 14, color: '#24000000', offsetX: 0, offsetY: 4 })
    .margin({ bottom: BOTTOM_BAR_BOTTOM_MARGIN + ACTION_PILL_HEIGHT + 12 })
    .id('thread-resume-floor-pill')
    .onClick((): void => { void this.triggerResumeFloor(); })
  }

  private closeJumpDialog(): void {
    this.showJump = false;
    this.vm.cancelJumpToFloor();
  }

  private async jumpToFloor(): Promise<void> {
    if (this.vm.isJumpingFloor) { return; }
    const raw: string = this.jumpText.trim();
    if (!/^\d+$/.test(raw)) {
      this.safeToast('请输入有效的楼层号', 1800);
      return;
    }
    const floor: number = Number(raw);
    if (!Number.isSafeInteger(floor) || floor < 1) {
      this.safeToast('请输入有效的楼层号', 1800);
      return;
    }

    const result: FloorJumpResult = await this.vm.jumpToFloor(this.hostContext(), floor);
    if (!this.commentsActive) { return; }
    if (result.status === FloorJumpStatus.FOUND) {
      this.showJump = false;
      if (result.loadedNewPage) {
        this.getUIContext().postFrameCallback(new ThreadCommentsFrame((): void => {
          if (!this.commentsActive) { return; }
          this.jumpToPost(result.index);
        }));
      } else {
        this.jumpToPost(result.index);
      }
      return;
    }
    if (result.status === FloorJumpStatus.CANCELLED) { return; }
    if (result.message.length > 0) {
      this.safeToast(result.message, 2200);
    }
  }

  @Builder
  PullHeader() { PullRefreshHeader({ inset: this.titleBarH, active: this.refreshing || this.pullRefreshDragging }) }

  @Builder
  VideoRailAction(icon: Resource, label: string, selected: boolean, tap: () => void, bounceTrigger: number = -1,
    activeColor: ResourceColor = BrandTheme.MEDIA_ACCENT) {
    Column({ space: 4 }) {
      SymbolGlyph(icon).fontSize(30).fontColor([selected ? activeColor : Color.White])
        .symbolEffect(bounceTrigger >= 0 ? motionLikeBounceEffect() : new SymbolEffect(),
          bounceTrigger >= 0 ? bounceTrigger : 0)
      Text(label).fontSize(11).fontColor(Color.White).fontFeature('"tnum" 1').maxLines(1)
        .contentTransition(motionConfig.numericTransition(label))
    }.width(48).height(62).justifyContent(FlexAlign.Center)
      .clickEffect(motionConfig.clickEffect(ClickEffectLevel.MIDDLE))
      .onClick(tap)
  }
  @Builder
  VideoExperience() {
    Column() {
      Stack() {
        if (this.vm.detail.video !== undefined) {
          VideoPlayer({ video: this.vm.detail.video, stage: true, autoPlay: true,
            controlBottomGap: this.videoComments ? 0 : this.safeBottomVp })
        } else if (this.vm.loading) {
          Text('正在加载视频…').fontColor(Color.White)
        } else {
          Column({ space: 14 }) {
            Text(this.vm.errorText || '视频暂不可播放').fontColor(Color.White)
            Button('重试').fontColor(BrandTheme.ON_ACCENT).backgroundColor(AppTheme.ACCENT)
              .onClick(() => { void this.handleRefresh(); })
          }
        }
        if (!this.videoComments) {
          Column() {
            Row() {
              Row() {
                SymbolGlyph($r('sys.symbol.chevron_left')).fontSize(24).maxFontScale(1).fontColor([Color.White])
              }
              .width(44).height(44)
              .justifyContent(FlexAlign.Center).alignItems(VerticalAlign.Center)
              .accessibilityGroup(true).accessibilityText('返回')
              .onClick(() => {
                if (windowBreakpoint.isWide) { NavigationService.clearToHome(); } else { NavigationService.back(); }
              })
              Row({ space: 8 }) {
                ForumAvatarImage({ url: this.vm.detail.forumAvatar, forumName: this.vm.forumNameHint,
                  avatarSize: 28, radius: forumAvatarRadius(28), onHero: true })
                Text(this.forumTitleText()).fontSize(16).fontWeight(FontWeight.Medium)
                  .fontColor(Color.White).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
              }.layoutWeight(1).justifyContent(FlexAlign.Center).onClick(() => { this.openForum(); })
              Blank().width(44)
            }.width('100%').padding({ top: this.statusBarH, left: 8, right: 8 })
              .linearGradient({ angle: 180, colors: [['#88000000', 0], ['#00000000', 1]] })
            Blank()
            Row({ space: 12 }) {
              Column({ space: 10 }) {
                Row({ space: 8 }) {
                  AvatarComponent({ url: this.vm.detail.author.portraitUrl, avatarSize: 32, fallbackName: this.vm.detail.author.displayName })
                  Text(this.vm.detail.author.displayName || '用户').fontSize(16).fontWeight(FontWeight.Medium)
                    .fontColor(Color.White).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                }.onClick(() => { openUserByIdentity(this.vm.detail.author.id, this.vm.detail.author.portraitUrl,
                  this.vm.detail.author.displayName, this.getUIContext()); })
                Text(this.vm.detail.title || '查看帖子与评论').fontSize(15).fontColor(Color.White).maxLines(3)
                  .textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
                  .onClick(() => { this.videoComments = true; })
              }.layoutWeight(1).alignItems(HorizontalAlign.Start)
              Column({ space: 8 }) {
                this.VideoRailAction(this.mainLiked() ? $r('sys.symbol.hand_thumbsup_fill') : $r('sys.symbol.hand_thumbsup'),
                  this.mainLikeDisplayText(), this.mainLiked(), (): void => { this.toggleMainLike(); }, this.mainLikeEffectTrigger)
                this.VideoRailAction($r('sys.symbol.message'), `${this.displayedReplyCount()}`, false,
                  (): void => { this.videoComments = true; })
                this.VideoRailAction(this.vm.collected ? $r('sys.symbol.star_fill') : $r('sys.symbol.star'),
                  this.vm.collected ? '已收藏' : '收藏', this.vm.collected, (): void => { this.toggleMainStore(); },
                  this.mainStoreEffectTrigger, '#F2C258')
                this.VideoRailAction($r('sys.symbol.share'), '分享', false, (): void => { this.shareThread(); })
              }.margin({ bottom: 24 })
            }.width('100%').alignItems(VerticalAlign.Bottom).padding({ left: 16, right: 12, bottom: 40 + this.safeBottomVp })
              .linearGradient({ angle: 180, colors: [['#00000000', 0], ['#B3000000', 1]] })
          }.width('100%').height('100%').hitTestBehavior(HitTestMode.Transparent)
        }
      }.width('100%').height(this.videoComments ? '28%' : '100%').backgroundColor(Color.Black).clip(true)
      if (this.videoComments) {
        Column() {
          Row() {
            Row() {
              CloseIcon({ iconSize: 20 }).width(20).height(20)
            }.width(44).height(44).justifyContent(FlexAlign.Center).alignItems(VerticalAlign.Center)
              .accessibilityText('关闭回复').onClick(() => { this.videoComments = false; })
            Text(`${this.displayedReplyCount()}条回复`).fontSize(15).fontColor(AppTheme.TEXT_MAIN)
              .fontFeature('"tnum" 1').layoutWeight(1).textAlign(TextAlign.Center)
            Blank().width(44)
          }.width('100%').height(48)
          this.PostList()
          Row({ space: 14 }) {
            Row() {
              SymbolGlyph($r('sys.symbol.square_and_pencil')).fontSize(22)
                .fontColor([this.mainReplyDraft.length > 0 ? AppTheme.ACCENT : AppTheme.TEXT_MAIN])
            }
            .width(40)
            .height(40)
            .borderRadius(20)
            .backgroundColor(AppTheme.CARD)
            .justifyContent(FlexAlign.Center)
            .alignItems(VerticalAlign.Center)
            .accessibilityGroup(true)
            .accessibilityText('发表评论')
            .clickEffect(motionConfig.clickEffect(ClickEffectLevel.MIDDLE))
            .onClick(() => { this.openReplyBox(0); })
            Blank().layoutWeight(1)
            SymbolGlyph(this.vm.collected ? $r('sys.symbol.star_fill') : $r('sys.symbol.star')).fontSize(24)
              .fontColor([this.vm.collected ? BrandTheme.GOLD : AppTheme.TEXT_MAIN])
              .symbolEffect(motionLikeBounceEffect(), this.mainStoreEffectTrigger)
              .clickEffect(motionConfig.clickEffect(ClickEffectLevel.MIDDLE))
              .onClick(() => { this.toggleMainStore(); })
            SymbolGlyph($r('sys.symbol.share')).fontSize(24).fontColor([AppTheme.TEXT_MAIN])
              .clickEffect(motionConfig.clickEffect(ClickEffectLevel.MIDDLE))
              .onClick(() => { this.shareThread(); })
            Row({ space: 3 }) {
              SymbolGlyph(isReverseReplySort(this.vm.sortType)
                ? $r('sys.symbol.text_and_arrow_up')
                : $r('sys.symbol.text_and_arrow_down'))
                .fontSize(16)
                .fontColor([AppTheme.TEXT_MAIN])
              Text(isReverseReplySort(this.vm.sortType) ? '倒序' : '正序')
                .fontSize(12)
                .fontColor(AppTheme.TEXT_MAIN)
            }
            .height(36)
            .padding({ left: 10, right: 10 })
            .borderRadius(18)
            .backgroundColor(AppTheme.CARD)
            .alignItems(VerticalAlign.Center)
            .accessibilityGroup(true)
            .accessibilityText(isReverseReplySort(this.vm.sortType)
              ? '当前倒序，点击切换为正序' : '当前正序，点击切换为倒序')
            .clickEffect(motionConfig.clickEffect(ClickEffectLevel.MIDDLE))
            .onClick(() => { this.switchReplyOrder(!isReverseReplySort(this.vm.sortType)); })
          }.width('100%').padding({ left: 12, right: 16, top: 8, bottom: 8 }).alignItems(VerticalAlign.Center)
        }.width('100%').layoutWeight(1).backgroundColor(AppTheme.BG).borderRadius({ topLeft: 20, topRight: 20 }).clip(true)
      }
    }.width('100%').height('100%').backgroundColor(Color.Black)
  }

  private lightStatusBar(): boolean {
    return themeModeStore.isDark || this.videoMode || this.viewerUrl.length > 0 || this.viewerUrls.length > 0;
  }

  private isCardLayout(): boolean {
    return !visualThemeStore.isPaper && threadDetailStyleStore.isCard;
  }

  build() {
    /** 详情页使用根共享导航栈，打开吧页与用户页时保持返回路径。 */
    HdsNavDestination() {
      ContainerReader({
        size: this.containerSize!!,
        widthBreakpoint: this.containerWidthBp!!
      }) {
        Stack({ alignContent: Alignment.Bottom }) {
          if (this.videoMode) {
            this.VideoExperience()
          } else {
          Column() {
            if (this.vm.loading && !this.vm.loadedOnce) {
              this.StatusView('正在加载…');
            } else if (this.vm.errorText.length > 0 && this.vm.posts.length === 0) {
              this.ErrorView();
            } else {
              this.PostList();
            }
          }
          .width('100%')
          .height(LayoutPolicy.matchParent)
          .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.TOP, LayoutSafeAreaEdge.BOTTOM])
          .clip(false)
          .backgroundColor(this.isCardLayout() ? BrandTheme.BG : AppTheme.BG)
          .onTouch((event: TouchEvent): void => {
            if (event.type === TouchType.Down) { this.popupMenuShow = false; }
          })

          TopBarFogScrim({
            visible: this.topFogVisible && !this.viewerHidesTitleBar && this.viewerUrls.length === 0 &&
              this.vm.pendingRiskDraft === undefined && !this.showJump,
            coreHeight: this.topBarHiddenByScroll() ? this.statusBarH : this.statusBarH + 52,
            featherHeight: this.topBarHiddenByScroll() ? STATUS_BAR_FOG_FEATHER_VP : TOP_BAR_FOG_FEATHER_VP,
            hdsPaired: !this.topBarHiddenByScroll()
          })
            .position({ x: 0, y: 0 })
          }

          // 查看图片及回复输入时保留底栏原生材质，避免跨窗口/图库返回后悬浮面重建异常。
          // 底部操作栏 / 菜单 / 弹层 / 查看器：悬浮层语义不变（Stack 后声明者在上）
          if (!this.videoMode && this.vm.posts.length > 0 && !this.showJump) {
            if (this.resumeFloor >= 5 && this.viewerUrl.length === 0 && !this.showReply && !this.showSubSheet) {
              this.ResumeProgressPill();
            }
            this.FloatingCollapseAction();
            this.BottomActionBar();
          }

          if (this.showJump) {
            this.JumpDialog();
          }

          if (this.viewerUrl.length > 0 && !this.showSubSheet) {
            this.ImagePreview();
          }

          // 独立挂载评论长按半模态，禁止与外层 Stack 的 bindContentCover 共用同一宿主节点（ArkUI 同宿主会互相销毁）。
          Row()
            .width(0)
            .height(0)
            .hitTestBehavior(HitTestMode.None)
            .accessibilityLevel('no')
            .bindSheet(this.actionSheet.sheetOpen && !this.showSubSheet, this.CommentActionSheetBuilder(), {
              preferType: windowBreakpoint.sheetType(),
              detents: this.actionSheet.sheetDetents(),
              dragBar: true,
              showClose: false,
              blurStyle: materialManager.useArkUI ? BlurStyle.NONE : BlurStyle.COMPONENT_THICK,
              backgroundColor: materialManager.useArkUI ? Color.Transparent : BrandTheme.BG,
              systemMaterial: materialManager.officialOf(MaterialSlot.SHEET, true, true),
              onDetentsDidChange: (heightPx: number): void => {
                try {
                  this.actionSheet.onDetentHeightChanged(this.getUIContext().px2vp(heightPx));
                } catch (_) {}
              },
              onDisappear: (): void => {
                if (!this.showSubSheet) {
                  this.actionSheet.dismiss();
                }
              }
            })

          Row()
            .width(0)
            .height(0)
            .hitTestBehavior(HitTestMode.None)
            .accessibilityLevel('no')
            .bindSheet(this.shareCardSheet.open && !this.showSubSheet, this.ShareCardSheetBuilder(), {
              preferType: windowBreakpoint.sheetType(),
              height: SheetSize.FIT_CONTENT,
              dragBar: true,
              showClose: false,
              backgroundColor: AppTheme.BG,
              onDisappear: (): void => {
                if (!this.showSubSheet) {
                  this.shareCardSheet.dismiss();
                }
              }
            })

        }
        .width('100%')
        .height(LayoutPolicy.matchParent)
        .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.TOP, LayoutSafeAreaEdge.BOTTOM])
        .clip(false)
        .backgroundColor(this.isCardLayout() ? BrandTheme.BG : AppTheme.BG)
        .onSizeChange((_old: SizeOptions, area: SizeOptions): void => {
          this.popupViewportWidth = Number(area.width);
          this.popupViewportHeight = Number(area.height);
          this.updateFloatingCollapseTarget();
        })
        // 楼中楼内容需画到屏幕底部；bindSheet 的内容区仍会在手势区上沿截断。
        .bindContentCover(this.showSubSheet, this.SubReplySheet(), {
          modalTransition: ModalTransition.NONE,
          enableSafeArea: false,
          backgroundColor: Color.Transparent,
          onWillDismiss: (_action: DismissContentCoverAction): void => {
            if (this.viewerUrl.length > 0 || this.viewerUrls.length > 0) {
              this.handleSystemBack();
              return;
            }
            // 系统侧滑返回同样走弹层内部退出动画，播完后由 onClose 真正收起 showSubSheet。
            this.subSheetCloseTrigger++;
          },
          // 点 X 或系统返回关闭时把状态收回来，
          // 否则开关停在 true 会让下一次"打开"变成无效操作
          onDisappear: (): void => {
            this.showSubSheet = false;
            this.subDetailPid = 0;
            this.subDetailTargetPid = 0;
            this.actionSheet.dismiss();
            this.clearImagePreview();
            const user: UserBrief | undefined = this.pendingUser;
            this.pendingUser = undefined;
            if (user !== undefined) {
              openUserByIdentity(user.id, user.portraitUrl, user.displayName, this.getUIContext());
            }
          }
        })
        if (this.vm.pendingRiskDraft !== undefined) {
          RiskVerifySheet({
            challengeUrl: this.vm.pendingRiskDraft.challengeUrl,
            titleText: this.vm.pendingRiskDraft.titleText,
            reasonText: this.vm.pendingRiskDraft.reasonText,
            onVerified: (): void => {
              void this.handleRiskVerified();
            },
            onDismiss: (): void => {
              this.vm.dismissRiskVerify();
            }
          })
            .width('100%')
            .height('100%')
            .zIndex(999)
        }
      }
      .breakpointConfig({ width: [600, 840] })
      .width('100%')
      .height('100%')
      } // HdsNavDestination 内容
      .titleBar({
        style: this.topBarHiddenByScroll()
          ? buildDisabledHdsTitleBarStyle()
          : buildHdsTitleBarBlurStyle(topBarBlurStore.snapshot(), true),
        content: { stackBuilder: (): void => { this.HdsNavBar(); } }
      })
      .hideBackButton(true)
      .hideTitleBar(this.videoMode || this.viewerHidesTitleBar || this.vm.pendingRiskDraft !== undefined)
      .bindToScrollable([this.outerScroller, this.allAscScroller, this.allDescScroller,
        this.authorAscScroller, this.authorDescScroller, this.mainPostScroller])
      .systemBarStyle(
        { statusBarContentColor: BrandTheme.statusBarColor(this.lightStatusBar()) },
        { statusBarContentColor: BrandTheme.statusBarColor(this.lightStatusBar()) }
      )
      .onShown((): void => {
        this.pageVisible = true;
        this.reconcileReplyDialogAfterReturn();
      })
      .onHidden((reason: VisibilityChangeReason): void => {
        this.pageVisible = false;
        this.flushReadingProgress();
        // 全屏视频的 ContentCover 会隐藏 destination，但仍使用同一 AVPlayer。
        // 导航离开、退后台及其它覆盖层仍释放；未知原因也不跳过释放。
        if (reason === VisibilityChangeReason.CONTENT_COVER && this.videoFullscreen) { return; }
        void voicePlayback.stop();
        void videoPlayback.stop();
      })

      .onBackPressed((): boolean => {
        return this.handleSystemBack();
      })

  }

  @Builder
  CommentActionSheetBuilder() {
    CommentActionSheetContent({
      state: this.actionSheet,
      safeBottomVp: this.safeBottomVp,
      forumName: this.threadShareForumName(),
      onShareCard: (target: CommentTarget): void => {
        this.openCommentShareCard(target);
      }
    })
  }

  @Builder
  ShareCardSheetBuilder() {
    ShareCardPreviewContent({
      state: this.shareCardSheet,
      safeBottomVp: this.safeBottomVp
    })
  }

  /**
   * 回复详情面板：锚点回复按 pid 从已加载楼层里取，列表直接挂 VM 的楼中楼状态，分页与重试与主列表同源。
   */
  @Builder
  SubReplySheet() {
    Stack() {
      this.SubReplyContent();
      if (this.viewerUrl.length > 0) {
        this.ImagePreview();
      }
      Row()
        .width(0)
        .height(0)
        .hitTestBehavior(HitTestMode.None)
        .accessibilityLevel('no')
        .bindSheet(this.shareCardSheet.open && this.showSubSheet, this.ShareCardSheetBuilder(), {
          preferType: windowBreakpoint.sheetType(),
          height: SheetSize.FIT_CONTENT,
          dragBar: true,
          showClose: false,
          backgroundColor: AppTheme.BG,
          onDisappear: (): void => {
            if (this.showSubSheet) {
              this.shareCardSheet.dismiss();
            }
          }
        })
    }
    .width('100%')
    .height(LayoutPolicy.matchParent)
    .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM],
      this.isCardLayout() ? [LayoutSafeAreaEdge.TOP, LayoutSafeAreaEdge.BOTTOM] : [LayoutSafeAreaEdge.BOTTOM])
    .bindSheet(this.actionSheet.sheetOpen && this.showSubSheet, this.CommentActionSheetBuilder(), {
      preferType: windowBreakpoint.sheetType(),
      detents: this.actionSheet.sheetDetents(),
      dragBar: true,
      showClose: false,
      blurStyle: materialManager.useArkUI ? BlurStyle.NONE : BlurStyle.COMPONENT_THICK,
      backgroundColor: materialManager.useArkUI ? Color.Transparent : BrandTheme.BG,
      systemMaterial: materialManager.officialOf(MaterialSlot.SHEET, true, true),
      onDetentsDidChange: (heightPx: number): void => {
        try {
          this.actionSheet.onDetentHeightChanged(this.getUIContext().px2vp(heightPx));
        } catch (_) {}
      },
      onDisappear: (): void => {
        if (this.showSubSheet) {
          this.actionSheet.dismiss();
        }
      }
    })
  }

  @Builder
  ImagePreview() {
    ImageViewer({
      imageUrl: this.viewerUrl,
      imageUrls: this.viewerUrls,
      images: this.viewerItems,
      initialIndex: this.viewerIndex,
      onBeforeClose: (): void => { this.prepareImageClose(); },
      onClose: (): void => { this.clearImagePreview(); }
    });
  }

  @Builder
  SubReplyContent() {
    SubReplyDetailSheet({
      tid: this.vm.tid,
      threadTitle: this.vm.detail.title,
      actionSheet: this.actionSheet,
      closeTrigger: this.subSheetCloseTrigger,
      fullPageCard: this.isCardLayout(),
      onViewportChange: (anchor: CommentViewportAnchor): void => {
        this.vm.updateSubViewportAnchor(this.subDetailPid, anchor);
      },
      onOpenUser: (user: UserBrief): void => {
        if (user.id <= 0 && user.portraitUrl.length === 0) {
          openUserByIdentity(user.id, user.portraitUrl, user.displayName, this.getUIContext());
          return;
        }
        this.pendingUser = user;
        this.closeSubSheet();
      },
      anchor: this.anchorPost(this.subDetailPid),
      anchorIsThreadAuthor: this.anchorPost(this.subDetailPid).author.id === this.vm.detail.author.id,
      anchorAgreeState: this.vm.agreeState(this.subDetailPid),
      canDeleteAnchor: this.vm.canDeletePost(this.anchorPost(this.subDetailPid)),
      canDeleteSub: (sub: SubPostItem): boolean => this.vm.canDeleteSubPost(this.subDetailPid, sub),
      deletePending: this.vm.deletePending,
      onDeleteAnchor: (): void => { void this.confirmDeleteComment(this.anchorPost(this.subDetailPid)); },
      onDeleteSub: (sub: SubPostItem): void => {
        void this.confirmDeleteComment(this.anchorPost(this.subDetailPid), sub);
      },
      subPosts: this.vm.subState(this.subDetailPid).subPosts,
      targetSubPid: this.subDetailTargetPid,
      totalReplies: this.vm.subState(this.subDetailPid).loadedOnce
        ? this.vm.subState(this.subDetailPid).page.totalCount
        : this.anchorPost(this.subDetailPid).subPostCount > 0
          ? this.anchorPost(this.subDetailPid).subPostCount : -1,
      subAgreeState: (sub: SubPostItem): AgreeState => this.vm.subAgreeState(sub),
      loading: this.vm.subState(this.subDetailPid).loading,
      errorText: this.vm.subState(this.subDetailPid).errorText,
      hasMore: this.vm.subState(this.subDetailPid).hasMore,
      safeTopVp: this.statusBarH,
      safeBottomVp: this.safeBottomVp,
      // 必须传箭头函数而不是 `this.xxx` 方法引用：
      // 方法引用会把 `this` 摘掉，Builder 内部再调 this.RichBody 时读到 undefined，
      // 实测崩在 "Cannot read property bind of undefined"。
      anchorBody: (): void => {
        this.SheetAnchorBody();
      },
      subBody: (sub: SubPostItem): void => {
        this.SheetSubBody(sub);
      },
      onClose: (): void => {
        this.closeSubSheet();
      },
      onToggleAnchorLike: (): void => {
        this.toggleLike(this.anchorPost(this.subDetailPid));
      },
      onToggleSubLike: (sub: SubPostItem): void => {
        this.vm.toggleAgree(this.hostContext(), sub, AgreeObjType.SUB_POST, this.subDetailPid)
          .then((reason: string) => {
            if (reason.length > 0) {
              this.getUIContext().getPromptAction().showToast({ message: reason, duration: 1800 });
            }
          });
      },
      onReply: (): void => {
        this.openReplyBox(this.subDetailPid);
      },
      onReplySub: (sub: SubPostItem): void => {
        this.openReplyBox(this.subDetailPid, sub);
      },
      onRetry: (): void => {
        this.retrySubSheet(this.subDetailPid);
      },
      onLoadMore: (): void => {
        this.vm.loadMoreSubPosts(this.hostContext(), this.subDetailPid,
          this.vm.detail.author.id);
      }
    })
  }

  /** 面板顶部锚点回复的正文：与面板内楼中楼同一宽度口径，多图走方阵 */
  @Builder
  SheetAnchorBody() {
    this.RichPieces(this.anchorPost(this.subDetailPid).contents, COMMENT_BODY_SIZE, COMMENT_BODY_LINE_HEIGHT,
      AppTheme.COMMENT_BODY, 9, true, true, this.sheetImageWidth());
  }

  /** 面板里一条回复的正文：多图同样走方阵；宽度与面板内锚点卡一致 */
  @Builder
  SheetSubBody(sub: SubPostItem) {
    this.RichPieces(this.subReplyPieces(sub), COMMENT_BODY_SIZE, COMMENT_BODY_LINE_HEIGHT, AppTheme.SUB_REPLY_BODY, 9, true,
      true, this.sheetImageWidth())
  }

  /** 将服务端已有的回复对象前缀放回正文首行，沿用正文的图文混排。 */
  private subReplyPieces(sub: SubPostItem): ContentPiece[] {
    if (sub.replyToName.length === 0) {
      return sub.contents;
    }
    const lead: ContentPiece = new ContentPiece();
    lead.kind = ContentKind.TEXT;
    lead.text = '回复 ';
    const target: ContentPiece = new ContentPiece();
    target.kind = ContentKind.REPLY_TARGET;
    target.text = sub.replyToName;
    const separator: ContentPiece = new ContentPiece();
    separator.kind = ContentKind.TEXT;
    separator.text = '：';
    return [lead, target, separator, ...sub.contents];
  }

  @Builder
  HdsNavBar() {
    Row() {
      this.ForumNavBar()
      if (this.isDualPaneDetail()) {
        Row() {
          GlassCircleButton({
            symbol: $r('sys.symbol.arrowshape_up_to_line'),
            accessibilityLabel: '收起评论区',
            onTap: (): void => {
              this.getUIContext().animateTo(motionConfig.standardParam(), (): void => {
                windowBreakpoint.detailCommentsExpanded = false;
              });
            }
          })
          .rotate({ angle: 90 })
          Blank()
        }
        .width('50%')
        .height(52)
        .margin({ top: this.statusBarH })
        .padding({ left: 12, right: 12 })
        .alignItems(VerticalAlign.Center)
        .hitTestBehavior(HitTestMode.Transparent)
      }
    }
    .width('100%')
    .height('100%')
    .alignItems(VerticalAlign.Top)
    .hitTestBehavior(HitTestMode.Transparent)
    .clip(false)
    .transition(TransitionEffect.IDENTITY)
  }

  @Builder
  ForumNavBar() {
    Stack({ alignContent: Alignment.Center }) {
      Row({ space: 10 }) {
        // 返回：全站统一的玻璃圆按钮（`components/GlassBackButton.ets`），出口见 goBack。
        GlassBackButton({
          onTap: (): void => {
            this.goBack();
          }
        })

        // 吧标：**恒显示**，胶囊模式由外层 Stack 严格水平居中，经典模式左对齐占满中间剩余空间。
        if (smartReachStore.forumTitlePillEnabled) {
          Blank()
        } else {
          Row({ space: 8 }) {
            ForumAvatarImage({
              url: this.vm.detail.forumAvatar,
              glyphText: '吧',
              avatarSize: 30,
              radius: forumAvatarRadius(30),
              fontSize: 13,
              bgColor: AppTheme.SURFACE_MUTED
            })
            Text(this.forumTitleText())
              .fontSize(UiLayout.HEADER_TITLE)
              .maxFontScale(FONT_SCALE_MAX_CHROME)
              .fontWeight(600)
              .fontColor(AppTheme.TEXT_MAIN)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
          }
          .layoutWeight(1)
          .height(40)
          .padding({ left: 4, right: 6 })
          .alignItems(VerticalAlign.Center)
          .onClick((): void => {
            this.openForum();
          })
        }

        // 两栏 1:1 状态下在更多按钮左侧显示展开评论栏按钮（复用 GlassCircleButton 外壳，向左旋转 90°）
        if (windowBreakpoint.isWide && !this.isDualPaneDetail()) {
          GlassCircleButton({
            symbol: $r('sys.symbol.arrowshape_up_to_line'),
            accessibilityLabel: '展开三栏评论区',
            onTap: (): void => {
              this.getUIContext().animateTo(motionConfig.standardParam(), (): void => {
                windowBreakpoint.detailCommentsExpanded = true;
              });
            }
          })
          .rotate({ angle: -90 })
        }

        // 分享 + 更多：合并为右上角长条玻璃胶囊，与返回按钮共用 BACK_BUTTON 材质槽位
        this.TopRightActionCapsule()
      }
      .width('100%')
      .height(40)
      .alignItems(VerticalAlign.Center)
      .clip(false)

      if (smartReachStore.forumTitlePillEnabled && this.navPillMaxWidth() > 0) {
        ForumTitlePill({
          forumName: this.forumTitleText(),
          avatarUrl: this.vm.detail.forumAvatar,
          subtitle: this.forumTitleSubtitle(),
          fallbackGlyph: '吧',
          maxWidth: this.navPillMaxWidth(),
          pillHeight: 40,
          onTap: (): void => {
            this.openForum();
          }
        })
      }
    }
    .width(this.isDualPaneDetail() ? '50%' : '100%')
    .height(52)
    .margin({ top: this.statusBarH })
    .padding({ left: 12, right: 12 })
    .clip(false)
    .onSizeChange((_old: SizeOptions, area: SizeOptions): void => {
      const width: number = Number(area.width);
      if (width > 0 && Math.abs(width - this.navBarWidth) > 0.5) {
        this.navBarWidth = width;
      }
    })
    .translate({ y: this.topBarHiddenByScroll() ? -(52 + this.statusBarH) : 0 })
    .opacity(this.topBarHiddenByScroll() ? 0 : 1)
    .animation(motionConfig.standardParam())
    .hitTestBehavior(this.topBarHiddenByScroll() ? HitTestMode.None : HitTestMode.Default)
  }

  @Builder
  TopRightActionCapsuleContent() {
    Row() {
      Row() {
        SymbolGlyph($r('sys.symbol.share'))
          .fontSize(20)
          .maxFontScale(1)
          .fontWeight(FontWeight.Bold)
          .fontColor([AppTheme.TEXT_MAIN])
      }
      .layoutWeight(1)
      .height('100%')
      .padding({ left: 8 })
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)
      .clickEffect(motionConfig.clickEffect(ClickEffectLevel.MIDDLE))
      .id('thread-nav-share')
      .accessibilityGroup(true)
      .accessibilityText('分享')
      .onClick((): void => {
        this.shareThread();
      })

      Row() {
        SymbolGlyph($r('sys.symbol.dot_grid_1x2'))
          .fontSize(20)
          .maxFontScale(1)
          .fontWeight(FontWeight.Bold)
          .fontColor([AppTheme.TEXT_MAIN])
      }
      .layoutWeight(1)
      .height('100%')
      .padding({ right: 8 })
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)
      .clickEffect(motionConfig.clickEffect(ClickEffectLevel.MIDDLE))
      .id('thread-nav-more')
      .accessibilityGroup(true)
      .accessibilityText('更多操作')
      .onClick((): void => {
        this.onNavTap('更多');
      })
    }
    .width('100%')
    .height('100%')
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  TopRightActionCapsuleMaterialBody() {
    if (materialManager.useArkUI) {
      Row() {
        this.TopRightActionCapsuleContent()
      }
      .width(TOP_ACTION_PILL_WIDTH)
      .height(TOP_ACTION_PILL_HEIGHT)
      .borderRadius(TOP_ACTION_PILL_HEIGHT / 2)
      .backgroundColor(Color.Transparent)
      .systemMaterial(materialManager.officialOf(MaterialSlot.BACK_BUTTON, true))
    } else {
      this.TopRightActionCapsuleContent()
    }
  }

  @Builder
  TopRightActionCapsule() {
    Stack() {
      MaterialTabs({
        slot: MaterialSlot.BACK_BUTTON,
        barHeight: TOP_ACTION_PILL_HEIGHT,
        barWidth: TOP_ACTION_PILL_WIDTH,
        applyShadow: true,
        componentMaterial: true,
        barContent: (): void => { this.TopRightActionCapsuleMaterialBody(); }
      })
        .borderRadius(TOP_ACTION_PILL_HEIGHT / 2)
        .clip(false)
        .width(TOP_ACTION_PILL_WIDTH)
        .height(TOP_ACTION_PILL_HEIGHT)
    }
    .width(TOP_ACTION_PILL_WIDTH)
    .height(TOP_ACTION_PILL_HEIGHT)
    .borderRadius(TOP_ACTION_PILL_HEIGHT / 2)
    .clip(false)
    .flexShrink(0)
    .id('thread-nav-action-capsule')
    .bindPopup(this.showMore, {
      builder: (): void => { this.MoreMenu(); },
      placement: Placement.BottomRight, enableArrow: false,
      width: 120, radius: 16, targetSpace: 8,
      mask: { color: Color.Transparent }, autoCancel: true,
      systemMaterial: materialManager.officialOf(MaterialSlot.SHEET),
      transition: popupMotion(),
      onStateChange: (event: PopupStateChangeParam): void => {
        this.showMore = event.isVisible;
      }
    })
  }

  @Builder
  AuthorBar() {
    ThreadAuthorBar({
      author: this.vm.detail.author,
      levelText: this.authorLevelText(),
      metaLine: this.authorMetaLine()
    })
  }

  private outerPassedIntro(): boolean {
    if (this.threadIntroHeight <= 0) { return false; }
    try {
      const y: number = this.outerScroller.currentOffset().yOffset;
      return Number.isFinite(y) && y >= Math.max(0, this.threadIntroHeight - 24);
    } catch (_) {
      return false;
    }
  }

  private handleOuterScroll(yOffset: number, scrollState: ScrollState): void {
    if (!this.isDualPaneDetail() && this.threadIntroHeight > 0) {
      let y: number = 0;
      try {
        const raw: number = this.outerScroller.currentOffset().yOffset;
        if (Number.isFinite(raw)) { y = Math.max(0, raw); }
      } catch (_) {}
      const passedIntro: boolean = y >= Math.max(0, this.threadIntroHeight - 24);
      const passedSummary: boolean = y > this.threadIntroHeight + 24;
      if (passedSummary) {
        if (this.listStartIndex !== 2) { this.listStartIndex = 2; }
      } else if (passedIntro) {
        if (this.listStartIndex === 0) { this.listStartIndex = 1; }
      } else if (this.listStartIndex !== 0 && Date.now() >= this.commentsTopLatchUntil) {
        this.listStartIndex = 0;
      }
    }
    this.handlePostListDidScroll(yOffset, scrollState);
  }

  private toggleOnlyAuthorSort(): void {
    this.switchReplyFilter(!isOnlyAuthorSort(this.vm.sortType));
  }

  private switchReplyFilter(onlyAuthor: boolean, driveSwiper: boolean = true): void {
    if (isOnlyAuthorSort(this.vm.sortType) === onlyAuthor) { return; }
    haptics.tapLight();
    const targetIndex: number = onlyAuthor ? 1 : 0;
    if (driveSwiper) {
      try {
        this.filterSwiperController.changeIndex(targetIndex, !motionConfig.isOff);
      } catch (_) {}
    }
    const reverse: boolean = isReverseReplySort(this.vm.sortType);
    const target: ReplySortType = onlyAuthor
      ? (reverse ? ReplySortType.ONLY_AUTHOR_DESC : ReplySortType.ONLY_AUTHOR)
      : (reverse ? ReplySortType.DESC : ReplySortType.ASC);
    this.vm.switchReplySort(this.hostContext(), target);
    this.scheduleFloatingCollapseProbe();
  }

  private switchReplyOrder(reverse: boolean): void {
    if (isReverseReplySort(this.vm.sortType) === reverse) { return; }
    haptics.tapLight();
    const onlyAuthor: boolean = isOnlyAuthorSort(this.vm.sortType);
    const targetOrder: number = reverse ? 1 : 0;
    const animate: boolean = !motionConfig.isOff;
    try {
      this.allOrderSwiperController.changeIndex(targetOrder, !onlyAuthor ? animate : false);
      this.authorOrderSwiperController.changeIndex(targetOrder, onlyAuthor ? animate : false);
    } catch (_) {}
    const target: ReplySortType = onlyAuthor
      ? (reverse ? ReplySortType.ONLY_AUTHOR_DESC : ReplySortType.ONLY_AUTHOR)
      : (reverse ? ReplySortType.DESC : ReplySortType.ASC);
    this.vm.switchReplySort(this.hostContext(), target);
    this.scheduleFloatingCollapseProbe();
  }

  private resolveMainPostTarget(item?: PostItem): CommentTarget | undefined {
    const main: PostItem | undefined = item ?? this.vm.mainPost() ??
      (this.vm.visiblePosts.length > 0 ? this.vm.visiblePosts[0] : undefined);
    if (main === undefined) { return undefined; }
    return mainPostCommentTarget(main, this.vm.tid, this.vm.detail.title);
  }

  private openMainPostActionSheet(item: PostItem): void {
    const target: CommentTarget | undefined = this.resolveMainPostTarget(item);
    if (target === undefined) { return; }
    const req: CommentActionRequest = new CommentActionRequest();
    req.target = target;
    req.canDelete = this.vm.canDeleteThread();
    req.deletePending = this.vm.deletePending;
    req.canReply = true;
    req.canToggleOnlyAuthor = true;
    req.onlyAuthorActive = isOnlyAuthorSort(this.vm.sortType);
    req.onReply = (): void => { this.openReplyBox(0); };
    req.onDelete = (): void => { void this.confirmDeleteThread(); };
    req.onOpenAuthor = (): void => {
      openUserByIdentity(target.author.id, target.author.portraitUrl, target.author.displayName, this.getUIContext());
    };
    req.onToggleOnlyAuthor = (): void => { this.toggleOnlyAuthorSort(); };
    this.actionSheet.openActions(req, true, authSession);
  }

  @Builder
  MoreMenu() {
    ThreadMoreMenu({
      sortType: this.vm.sortType,
      canManageReplyPermission: this.vm.canManageReplyPermission(),
      canDeleteThread: this.vm.canDeleteThread(),
      deletePending: this.vm.deletePending,
      onToggleOnlyAuthor: (): void => {
        this.toggleOnlyAuthorSort();
        this.showMore = false;
      },
      onJumpFloor: (): void => {
        this.jumpText = '';
        this.showMore = false;
        this.showJump = true;
      },
      onJumpTop: (): void => {
        this.jumpToTop();
        this.showMore = false;
      },
      onGenerateShareCard: (): void => {
        this.showMore = false;
        this.openThreadShareCard();
      },
      onOpenInBrowser: (): void => {
        this.showMore = false;
        void this.openThreadInBrowser();
      },
      onCommentPermission: (): void => { this.openCommentPermissionSheet(); },
      onDeleteThread: (): void => { void this.confirmDeleteThread(); }
    })
  }

  @Builder
  CommentRiskWarningDialog() {
    CommentRiskWarningContent({
      onCancel: (): void => {
        this.closeCommentRiskWarningDialog();
      },
      onConfirm: (dontShowAgain: boolean): void => {
        this.confirmCommentRiskWarning(dontShowAgain);
      }
    })
  }

  @Builder
  CommentPermissionSheet() {
    ThreadCommentPermissionSheet({
      currentPermission: this.vm.replyPermission,
      pending: this.vm.replyPermissionPending,
      pendingPermission: this.pendingCommentPermission,
      onSelect: (permission: ThreadReplyPermission): void => {
        void this.selectCommentPermission(permission);
      },
      onCancel: (): void => {
        this.closeCommentPermissionDialog();
      }
    })
  }

  @Builder
  JumpDialog() {
    ThreadJumpFloorDialog({
      text: this.jumpText,
      jumping: this.vm.isJumpingFloor,
      onChange: (value: string): void => {
        this.jumpText = value;
      },
      onSubmit: (): void => {
        void this.jumpToFloor();
      },
      onClose: (): void => {
        this.closeJumpDialog();
      }
    })
  }

  /** 回复弹窗内容；尺寸与圆角由弹窗配置提供，键盘避让交给弹窗处理。 */
  @Builder
  ReplyDialog() {

    Column({ space: 8 }) {
      // 提示行：回复他人评论时显示作者和评论摘要，直接回主帖时不占位。
      if (this.replyTargetLine().length > 0) {
        Text(this.replyTargetLine())
          .fontSize(13)
          .fontColor(AppTheme.TEXT_MUTED)
          .width('100%')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }

      RichEditor({ controller: this.richCtl })
        .caretColor(AppTheme.ACCENT)
        .selectedBackgroundColor(BrandTheme.SELECTION_BACKGROUND)
        .enabled(!this.vm.replyPending)
        .placeholder(REPLY_INPUT_PLACEHOLDER, { font: { size: 15 }, fontColor: AppTheme.TEXT_MUTED })
        .padding({ left: 0, right: 0 })
        .backgroundColor(Color.Transparent)
        // 保留光标与输入法焦点，只去掉系统绘制在整块编辑区外的蓝色焦点框。
        .focusBox({ strokeWidth: LengthMetrics.vp(0) })
        .width('100%')
        // 两行起步、内容变多自动向上长；达上限后内部滚动，避免把底部发布栏顶出弹窗。
        .constraintSize({ minHeight: REPLY_INPUT_MIN_H, maxHeight: this.replyInputMaxHeight() })
        .onIMEInputComplete(() => {
          this.syncReplyMirror();
        })
        .onDeleteComplete(() => {
          this.syncReplyMirror();
        })
        .onPaste(() => {
          // 粘贴回调先于内容落地触发，稍等一拍再提取（丢一次也只是计数滞后）
          setTimeout(() => {
            this.syncReplyMirror();
          }, 100);
        })
        // 首次进入表情态和最终落回仍需重挂——
        // 镜像非空时把草稿（文本 + 表情 token）重建回 spans，见 rebuildReplySpansIfAny
        .onReady(() => {
          this.replyEditorReady = true;
          this.richCtl.setTypingStyle({ fontColor: AppTheme.TEXT_MAIN });
          this.rebuildReplySpansIfAny();
          this.refreshReplyEditorColors();
        })
        .onDisAppear((): void => { this.replyEditorReady = false; })
        // 表情面板让位：用户点输入框时保留当前卡片，键盘从下方升起。
        .onFocus(() => {
          this.setEmojiPanel(false, true);
        })
        .id('tdReplyRich')

      if (this.replyImages.images.length > 0) {
        Scroll() {
          Column({ space: 4 }) {
            ForEach(this.replyImages.images, (image: UploadedPostImage, index: number) => {
              Row({ space: 8 }) {
                if (image.previewUrl.length > 0) {
                  Image(image.previewUrl).width(44).height(44)
                    .objectFit(ImageFit.Contain).borderRadius(6)
                    .accessibilityText(`回复图片 ${index + 1}`)
                } else {
                  SymbolGlyph($r('sys.symbol.picture')).fontSize(20).fontColor([AppTheme.ICON])
                }
                Text(`图片 ${index + 1}  ${image.width} × ${image.height}`)
                  .fontSize(12).fontColor(AppTheme.TEXT_MAIN).fontFeature('"tnum" 1').layoutWeight(1)
                Text('移除').fontSize(12).fontColor(AppTheme.ACCENT)
                  .onClick(() => { if (!this.vm.replyPending) { this.replyImages.remove(index); } })
              }.width('100%')
            }, (image: UploadedPostImage, index: number) => image.id.length > 0 ? image.id : `local:${index}`)
            Text('图片按顺序附在回复文字之后')
              .fontSize(11).fontColor(AppTheme.TEXT_MUTED)
          }.width('100%')
        }.width('100%').constraintSize({ maxHeight: 112 })
      }
      if (this.replyImages.upload.selecting || this.replyImages.upload.busy) {
        Row({ space: 8 }) {
          Text(this.replyImages.upload.selecting ? '正在选择和准备图片…' :
            `正在上传图片 ${Math.floor(this.replyImages.upload.uploadedBytes * 100 /
              Math.max(1, this.replyImages.upload.totalBytes))}%`)
            .fontSize(12).fontColor(AppTheme.TEXT_MUTED).fontFeature('"tnum" 1').layoutWeight(1)
          Text('停止').fontSize(12).fontColor(AppTheme.ACCENT)
            .onClick(() => { this.replyImages.cancel(); })
        }.width('100%')
      } else if (this.replyImages.upload.error.length > 0) {
        Text(this.replyImages.upload.error).fontSize(12).fontColor(AppTheme.TEXT_MUTED).width('100%')
      }

      // 工具行：三个入口 + 发布按钮（无分隔线，参考图口径）
      Row({ space: REPLY_TOOL_GAP }) {

        Row() {
          SymbolGlyph(this.showEmojiPanel ? $r('sys.symbol.keyboard') : $r('sys.symbol.face_smiling'))
            .fontSize(22)
            .fontColor([AppTheme.ICON])
        }
        .width(32)
        .height(32)
        .justifyContent(FlexAlign.Center)
        .focusable(false)
        .accessibilityText(this.showEmojiPanel ? '切换到键盘' : '切换到表情')
        .onClick(() => {
          if (this.showEmojiPanel) {
            this.showReplyKeyboard();
          } else {
            this.setEmojiPanel(true);
          }
        })
        Row() {
          SymbolGlyph($r('sys.symbol.picture'))
            .fontSize(22)
            .fontColor([AppTheme.ICON])
        }
        .width(32)
        .height(32)
        .justifyContent(FlexAlign.Center)
        .focusable(false)
        .onClick(() => {
          if (this.vm.replyPending) { return; }
          if (this.showEmojiPanel) {
            this.setEmojiPanel(false, true);
          }
          void this.pickReplyImage();
        })
        Text('@')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppTheme.TEXT_MAIN)
          .width(32)
          .height(32)
          .textAlign(TextAlign.Center)
          .focusable(false)
          .onClick(() => {
            this.appendReplyText('@');
          })

        Blank()

        Text(this.vm.replyPending ? '发布中…' : '发布')
          .fontSize(14)
          .fontColor(BrandTheme.ON_ACCENT)
          .textAlign(TextAlign.Center)
          .width(REPLY_PUBLISH_W)
          .height(REPLY_PUBLISH_H)
          .borderRadius(REPLY_PUBLISH_H / 2)
          // 在途时不改宽度只改底色的 alpha，避免"按钮变窄"把整行推着动
          .backgroundColor(this.vm.replyPending ? BrandTheme.BUSY_ACCENT : AppTheme.ACCENT)
          .onClick(() => {
            if (this.vm.replyPending) {
              return;
            }
            this.submitReplyText();
          })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      .flexShrink(0)

      Row() {
        ForEach(REPLY_EMOTICON_QUICK_CODES, (code: number) => {
          Image(emojiSrc(emojiImageUrl(`image_emoticon${code}`)))
            .width(REPLY_QUICK_EMOJI_SIZE)
            .height(REPLY_QUICK_EMOJI_SIZE)
            .objectFit(ImageFit.Contain)
            // 内置源 90px 在 28vp（约 74px 物理）内 1:1 以内：高插值只作保险
            .interpolation(ImageInterpolation.High)

            .onClick(() => {
              this.insertReplyEmoji(code);
            })
        }, (code: number) => `quick_${code}`)
      }
      .width('100%')
      .justifyContent(FlexAlign.SpaceBetween)
      .padding({ left: 4, right: 4 })
      .flexShrink(0)
    }
    .padding({ left: 16, right: 16, top: 12, bottom: 12 })

    .width('100%')
  }

  @Builder
  EmojiSheet() {
    EmojiPickerPanel({ picker: this.vm.emojiPicker, tab: this.emojiTab,
      gridHeight: this.emojiGridHeight(), safeBottom: this.safeBottomVp,
      onTabChange: (tab: number): void => { this.emojiTab = tab; },
      onLoad: (): void => { void this.vm.loadMemePics(this.hostContext()); },
      onRetry: (): void => { void this.vm.retryMemePics(this.hostContext()); },
      onBuiltin: (code: number): void => { this.insertReplyEmoji(code); },
      onMeme: (item: MemePicItem): void => { this.insertMemeEmoji(item); },
      onDelete: (): void => { this.deleteReplyLastChar(); } })
  }

  replyTargetLine(): string {
    if (this.replyTargetPid <= 0) {
      return '';
    }
    const sub: SubPostItem | undefined = this.replyTargetSubPost;
    if (sub !== undefined) {
      const text: string = commentText(subCommentTarget(sub, this.vm.tid, this.replyTargetPid,
        this.vm.detail.title));
      const name: string = sub.author.displayName;
      return text.length > 0 ? `回复 ${name}：${text}` : `回复 ${name}`;
    }
    const target: PostItem | undefined = this.vm.postByPid(this.replyTargetPid);
    const name: string = target === undefined ? this.replyTargetName : target.author.displayName;
    if (name.length === 0) { return '回复该评论'; }
    const text: string = target === undefined ? '' :
      commentText(postCommentTarget(target, this.vm.tid, this.vm.detail.title));
    return text.length > 0 ? `回复 ${name}：${text}` : `回复 ${name}`;
  }

  /** 选图前记录光标；若上传期间文字改变，采用编辑器当前光标。 */
  private async pickReplyImage(): Promise<void> {
    if (this.vm.replyPending || this.replyImages.upload.busy || this.replyImages.upload.selecting) { return; }
    this.syncReplyMirror();
    const original: string = this.replyText;
    const caret: number = this.richCtl.getCaretOffset();
    const editEpoch: number = this.replyEditEpoch;
    try {
      const image: UploadedPostImage | undefined = await this.replyImages.pick(this.hostContext(),
        resolveForumName(this.vm.detail.forumName, this.vm.forumNameHint));
      if (image === undefined || editEpoch !== this.replyEditEpoch || !this.showReply || this.vm.replyPending) { return; }
      this.syncReplyMirror();
      if (!this.replyImages.canInline(image) || this.vm.memeTokenTable().has(image.localPreview)) { return; }
      const offset: number = original === this.replyText ? caret : this.richCtl.getCaretOffset();
      if (!this.replyImages.moveInline(image)) { return; }
      this.rebuildingReply = true;
      try {
        const options: RichEditorImageSpanOptions = { imageStyle: { size: replyImageSize(image) } };
        if (offset >= 0) { options.offset = offset; }
        const inserted: number = this.richCtl.addImageSpan(image.localPreview, options);
        if (inserted < 0) { this.replyImages.restoreAttachment(image); return; }
      } catch (err) {
        this.replyImages.restoreAttachment(image);
        this.safeToast('图片未插入输入框，已保留为回复附件', 1800);
      } finally { this.rebuildingReply = false; }
      this.syncReplyMirror();
    } finally {
      this.reconcileReplyDialogAfterReturn();
    }
  }

  /** IME/删除/粘贴/插入后提取实际span，更新正文及行内图片引用。 */
  syncReplyMirror(): void {
    if (this.rebuildingReply) { return; }
    const content: ReplyEditorContent = readEmojiEditor(this.richCtl, this.vm.memeTokenTable(),
      this.replyImages.inlineTokenTable());
    this.replyText = content.text;
    this.replyImages.reconcileInline(content.imageCounts);
    this.scheduleReplyDraftSave();

  }

  /**
   * 追加文本（@ 等符号入口）：addTextSpan 不传 offset = **追加到末尾**
   * （SDK 官方注释口径，与旧 TextArea 的追加语义一致）。
   * 超限时提示并丢弃，避免再塞进去被服务端拒。
   */
  appendReplyText(text: string): void {
    if (this.vm.replyPending) { return; }
    if (this.replyText.length + text.length > REPLY_MAX_LENGTH) {
      this.safeToast('已达 500 字上限', 1500);
      return;
    }
    this.richCtl.addTextSpan(text, { style: { fontColor: AppTheme.TEXT_MAIN } });
    this.syncReplyMirror();
  }

  insertReplyEmoji(code: number): void {
    if (this.vm.replyPending) { return; }
    const url: string = emojiImageUrl(`image_emoticon${code}`);
    this.richCtl.addImageSpan(emojiSrc(url), {
      imageStyle: { size: [REPLY_EMOJI_INLINE, REPLY_EMOJI_INLINE] }
    });
    this.syncReplyMirror();
  }

  /**
   * 插入收藏表情：ImageSpan 显示缩略图（Contain 保比例）。token 不从 URL 反推（收藏表情的 picId 与原图尺寸
   * 推不出来），而是在镜像提取时查 VM 的映射表 —— 建表先于放列表，这里只管插图。
   */
  private insertMemeEmoji(item: MemePicItem): void {
    if (this.vm.replyPending) { return; }
    const url: string = this.vm.memeDisplayUrl(item);
    if (url.length === 0 || this.vm.memeTokenFor(url).length === 0) {
      return;
    }
    this.richCtl.addImageSpan(url, {
      imageStyle: { size: [REPLY_EMOJI_INLINE, REPLY_EMOJI_INLINE] }
    });
    this.syncReplyMirror();
  }

  /**
   * 右下角退格键：删 RichEditor 末尾一个字符位。ImageSpan 占 1 个字符位，恰好整删一个表情；文字一次退 1 字符。
   * span 的 `offsetInSpan` 是全局文档坐标，末尾 = 最后一个 span 的 `offsetInSpan[1]`；
   * `deleteSpans` 收 `{ start, end }` 对象（不是两个数字）。
   */
  private deleteReplyLastChar(): void {
    if (this.vm.replyPending) { return; }
    const spans: Array<RichEditorImageSpanResult | RichEditorTextSpanResult> = this.richCtl.getSpans();
    if (spans.length === 0) {
      return;
    }
    const last: RichEditorImageSpanResult | RichEditorTextSpanResult = spans[spans.length - 1];
    const endPos: number = last.offsetInSpan[1];
    if (endPos <= 0) {
      return;
    }
    const range: RichEditorRange = { start: endPos - 1, end: endPos };
    this.richCtl.deleteSpans(range);
    this.syncReplyMirror();
  }

  /** 平板/折叠屏右栏宽 ≥ 600vp 且未收起评论栏时，拆分“中：贴子正文 + 右：评论区”，与左侧首页构成三栏布局。 */
  private isDualPaneDetail(): boolean {
    return !this.videoMode && windowBreakpoint.detailCommentsExpanded && this.rawContainerWidthVp() >= 600;
  }

  /** 主帖 + 回复分组；宽屏三栏时主帖固定在中栏独立滚动，右栏专责评论区。 */
  @Builder
  PostList() {
    Row() {
      if (this.isDualPaneDetail()) {
        Scroll(this.mainPostScroller) {
          Column() {
            if (this.vm.visiblePosts.length > 0) {
              this.ThreadIntro(this.vm.visiblePosts[0])
            }
          }
          .width('100%')
          .padding({
            top: this.titleBarH + 6,
            bottom: 96,
            left: this.isCardLayout() ? ThreadCardLayout.CARD_OUTER_MARGIN : 0,
            right: this.isCardLayout() ? ThreadCardLayout.CARD_OUTER_MARGIN : 0
          })
        }
        .layoutWeight(1)
        .height('100%')
        .scrollBar(BarState.Off)
        .edgeEffect(motionConfig.edgeEffect())
        .onDidScroll((): void => {
          this.updateFloatingCollapseTarget();
        })

        Divider()
          .vertical(true)
          .strokeWidth(0.5)
          .color(AppTheme.DIVIDER)
          .height('100%')
      }

      Stack({ alignContent: Alignment.TopStart }) {
        Refresh({ refreshing: this.refreshing, builder: (): void => { this.PullHeader(); } }) {
          if (this.isDualPaneDetail()) {
            Column() {
              if (!this.videoMode) {
                Row()
                  .width('100%')
                  .height(this.titleBarH)
                  .hitTestBehavior(HitTestMode.None)
              }
              this.ReplySummary()
              this.ReplySwiperArea()
            }
            .width('100%')
            .height('100%')
          } else {
            Scroll(this.outerScroller) {
              Column() {
                if (!this.videoMode) {
                  Row()
                    .width('100%')
                    .height(this.titleBarH)
                    .hitTestBehavior(HitTestMode.None)
                }

                if (this.vm.visiblePosts.length > 0) {
                  Column() {
                    this.ThreadIntro(this.vm.visiblePosts[0])
                  }
                  .width('100%')
                  .padding(this.isCardLayout() ? { left: ThreadCardLayout.CARD_OUTER_MARGIN,
                    right: ThreadCardLayout.CARD_OUTER_MARGIN, top: 6 } : {})
                  .onSizeChange((_old: SizeOptions, area: SizeOptions): void => {
                    const h: number = Number(area.height);
                    if (h > 0 && Math.abs(h - this.threadIntroHeight) > 0.5) {
                      this.threadIntroHeight = h;
                      this.updateFloatingCollapseTarget();
                    }
                  })
                }

                this.ReplySummary()
                this.ReplySwiperArea()
              }
              .width('100%')
              .constraintSize({ maxWidth: containerReadingMaxWidth(this.rawContainerWidthVp()) })
            }
            .width('100%')
            .height('100%')
            .scrollBar(BarState.Off)
            .edgeEffect(motionConfig.edgeEffect())
            .onDidScroll((_xOffset: number, yOffset: number, scrollState: ScrollState): void => {
              this.handleOuterScroll(yOffset, scrollState);
            })
            .onAppear((): void => {
              this.requestCommentsJump();
            })
          }
        }
        .refreshOffset(PULL_REFRESH_OFFSET)
        .onStateChange((state: RefreshStatus) => {
          this.pullRefreshDragging = state === RefreshStatus.Drag || state === RefreshStatus.OverDrag;
          if (state === RefreshStatus.OverDrag) {
            if (!this.pullOverDragLatched) {
              this.pullOverDragLatched = true;
              haptics.refreshThreshold();
            }
          } else {
            this.pullOverDragLatched = false;
          }
        })
        .onRefreshing(() => {
          this.handleRefresh();
        })
        .width('100%')
        .height('100%')
      }
      .layoutWeight(1)
      .height('100%')
      .onSizeChange((_old: SizeOptions, area: SizeOptions): void => {
        const h: number = Number(area.height);
        if (h > 0 && Math.abs(h - this.postListAreaHeight) > 0.5) {
          this.postListAreaHeight = h;
          this.updateFloatingCollapseTarget();
        }
      })
    }
    .width('100%')
    .layoutWeight(1)
  }

  /**
   * 评论区原生双层 Swiper（对齐首页推荐/热榜 Swiper 连续平推观感）：
   * 外层支持左右滑动切换「全部 / 楼主」并实时回传进度驱动胶囊滑块 1:1 跟手；
   * 内层负责「正序 / 倒序」同款双页并排平推（disableSwipe 避免抢占外层左右滑）。
   */
  @Builder
  ReplySwiperArea() {
    Swiper(this.filterSwiperController) {
      Swiper(this.allOrderSwiperController) {
        this.ReplyTabList(ReplySortType.ASC, this.allAscScroller)
        this.ReplyTabList(ReplySortType.DESC, this.allDescScroller)
      }
      .width('100%')
      .height('100%')
      .indicator(false)
      .loop(false)
      .disableSwipe(true)
      .duration(motionDuration(360))
      .curve(motionSwiperCurve())
      .onAppear((): void => {
        try {
          this.allOrderSwiperController.changeIndex(isReverseReplySort(this.vm.sortType) ? 1 : 0, false);
        } catch (_) {}
      })

      Swiper(this.authorOrderSwiperController) {
        this.ReplyTabList(ReplySortType.ONLY_AUTHOR, this.authorAscScroller)
        this.ReplyTabList(ReplySortType.ONLY_AUTHOR_DESC, this.authorDescScroller)
      }
      .width('100%')
      .height('100%')
      .indicator(false)
      .loop(false)
      .disableSwipe(true)
      .duration(motionDuration(360))
      .curve(motionSwiperCurve())
      .onAppear((): void => {
        try {
          this.authorOrderSwiperController.changeIndex(isReverseReplySort(this.vm.sortType) ? 1 : 0, false);
        } catch (_) {}
      })
    }
    .width('100%')
    .height(this.isDualPaneDetail() ? undefined : this.replySwiperViewportH())
    .layoutWeight(this.isDualPaneDetail() ? 1 : 0)
    .indicator(false)
    .loop(false)
    .duration(motionDuration(400))
    .curve(motionSwiperCurve())
    .onAppear((): void => {
      const idx: number = isOnlyAuthorSort(this.vm.sortType) ? 1 : 0;
      this.filterSwipeProgress = idx;
      try {
        this.filterSwiperController.changeIndex(idx, false);
      } catch (_) {}
    })
    .onSizeChange((_old: SizeOptions, area: SizeOptions): void => {
      const w: number = Number(area.width);
      if (w > 0 && Math.abs(w - this.replySwiperWidthVp) > 0.5) {
        this.replySwiperWidthVp = w;
      }
    })
    .onGestureSwipe((index: number, extraInfo: SwiperAnimationEvent): void => {
      const w: number = Math.max(1, this.replySwiperWidthVp);
      const raw: number = index - (extraInfo.currentOffset / w);
      this.filterSwipeProgress = Math.max(0, Math.min(1, raw));
    })
    .onAnimationStart((_index: number, targetIndex: number): void => {
      motionConfig.animate(this.getUIContext(), motionConfig.standardParam(220), (): void => {
        this.filterSwipeProgress = targetIndex;
      });
      const wantOnlyAuthor: boolean = targetIndex === 1;
      if (wantOnlyAuthor !== isOnlyAuthorSort(this.vm.sortType)) {
        this.switchReplyFilter(wantOnlyAuthor, false);
      }
    })
    .onChange((index: number): void => {
      this.filterSwipeProgress = index;
      const wantOnlyAuthor: boolean = index === 1;
      if (wantOnlyAuthor !== isOnlyAuthorSort(this.vm.sortType)) {
        this.switchReplyFilter(wantOnlyAuthor, false);
      }
    })
  }

  @Builder
  ReplyTabList(sortType: ReplySortType, listScroller: ListScroller) {
    List({ space: this.isCardLayout() ? ThreadCardLayout.LIST_GAP : 0, scroller: listScroller }) {
      LazyForEach(this.vm.floorsFor !== undefined ? this.vm.floorsFor(sortType) : this.vm.floors, (row: PostItem) => {
        ListItem() {
          Column() {
            if (this.vm.isSuspectedHidden(row.pid)) {
              Row({ space: 6 }) {
                Text('匿名回查未见，该评论疑似仅自己可见或仍在审核中')
                  .fontSize(11)
                  .fontColor('#B26A00')
              }
              .width('100%')
              .padding({ left: 16, right: 16, top: 6, bottom: 2 })
            }
            ReplyItem({
              tid: this.vm.tid,
              threadTitle: this.vm.detail.title,
              actionSheet: this.actionSheet,
              item: this.vm.postByPid(row.pid) ?? row,
              isThreadAuthor: row.author.id === this.vm.detail.author.id,
              agreeState: this.vm.agreeState(row.pid),
              canDelete: this.vm.canDeletePost(this.vm.postByPid(row.pid) ?? row),
              canToggleOnlyAuthor: true,
              onlyAuthorActive: isOnlyAuthorSort(this.vm.sortType),
              canDeleteSub: (sub: SubPostItem): boolean => this.vm.canDeleteSubPost(row.pid, sub),
              deletePending: this.vm.deletePending,
              onDelete: (): void => {
                void this.confirmDeleteComment(this.vm.postByPid(row.pid) ?? row);
              },
              onDeleteSub: (sub: SubPostItem): void => {
                void this.confirmDeleteComment(this.vm.postByPid(row.pid) ?? row, sub);
              },
              onReplySub: (sub: SubPostItem): void => {
                this.openReplyBox(row.pid, sub);
              },
              onToggleOnlyAuthor: (): void => {
                this.toggleOnlyAuthorSort();
              },
              subPosts: this.previewSubPosts(row),
              subTotalCount: this.subPreviewCount(row),
              subLoading: this.vm.subState(row.pid).loading,
              subErrorText: this.vm.subState(row.pid).errorText,
              hasAuthorReply: this.hasAuthorReply(row),
              cardStyle: this.isCardLayout(),
              isHighlighted: this.vm.isPostHighlighted(row.pid),
              bodyImageWidth: this.commentImageWidth(),
              screenDensity: this.screenDensity,
              bodyExpanded: this.expandedCommentPids.includes(row.pid),
              onToggleExpand: (): void => {
                this.toggleCommentExpand(row.pid);
              },
              onToggleLike: (): void => {
                this.toggleLike(row);
              },
              onReply: (): void => {
                this.openReplyBox(row.pid);
              },
              onOpenSubDetail: (): void => {
                this.openSubDetailByPid(row.pid);
              },
              onRetrySubPosts: (): void => {
                this.vm.retrySubPosts(this.hostContext(), row.pid, this.vm.detail.author.id);
              },
              onViewImage: (url: string): void => {
                this.openPreviewImage(url);
              },
              onOpenGalleryImage: (imageUrls: string[], index: number, pieces: ContentPiece[]): void => {
                this.openGalleryImage(imageUrls, index, pieces);
              }
            })
            .reuse({
              reuseId: (): string => replyReuseId(
                this.vm.postByPid(row.pid) ?? row,
                this.isCardLayout(),
                this.previewSubPosts(row).length > 0 || this.vm.subState(row.pid).loading ||
                  this.vm.subState(row.pid).errorText.length > 0
              )
            })
          }
        }
        .padding(this.isCardLayout() ? { left: ThreadCardLayout.CARD_OUTER_MARGIN,
          right: ThreadCardLayout.CARD_OUTER_MARGIN } : {})
        .backgroundColor(Color.Transparent)
        .transition(row.isLocalInserted
          ? TransitionEffect.OPACITY.combine(TransitionEffect.scale({ x: 1, y: 0.94 }))
            .animation({ duration: 240, curve: Curve.EaseOut })
          : TransitionEffect.IDENTITY)
      }, (row: PostItem): string => `${sortType}:${row.pid}`)

      if ((this.vm.replyCountFor !== undefined ? this.vm.replyCountFor(sortType) : this.vm.visibleReplies.length) === 0 &&
        !this.vm.loading) {
        if (this.vm.isTabHydrated !== undefined && !this.vm.isTabHydrated(sortType)) {
          ListItem() {
            PageState({ compact: true, loading: true, message: '正在加载回复…' })
          }
          .backgroundColor(Color.Transparent)
        } else {
          ListItem() {
            this.EmptyReplies()
          }
          .backgroundColor(Color.Transparent)
        }
      }

      if (sortType === this.vm.sortType) {
        ListItem() {
          this.Footer()
        }
        .backgroundColor(Color.Transparent)
      } else {
        ListItem() {
          Row().width('100%').height(this.videoMode ? 0 : 88)
        }
        .backgroundColor(Color.Transparent)
      }
    }
    .width('100%')
    .height('100%')
    .cachedCount(DETAIL_REPLY_CACHED_COUNT)
    .maintainVisibleContentPosition(true)
    .clip(false)
    .backgroundColor(Color.Transparent)
    .divider({ strokeWidth: 0 })
    .scrollBar(BarState.Off)
    .edgeEffect(motionConfig.edgeEffect())
    .nestedScroll(this.isDualPaneDetail()
      ? { scrollForward: NestedScrollMode.SELF_ONLY, scrollBackward: NestedScrollMode.SELF_ONLY }
      : { scrollForward: NestedScrollMode.PARENT_FIRST, scrollBackward: NestedScrollMode.SELF_FIRST })
    .onDidScroll((scrollOffset: number, scrollState: ScrollState): void => {
      if (sortType === this.vm.sortType) {
        this.handlePostListDidScroll(scrollOffset, scrollState);
      }
    })
    .onScrollIndex((start: number, end: number, center: number): void => {
      if (sortType === this.vm.sortType) {
        this.onPostScrollIndex(start, end, center);
      }
    })
    .onTouch((event: TouchEvent): void => {
      if (event.type === TouchType.Down && sortType === this.vm.sortType) {
        this.scrollTopController.cancel();
      }
    })
    .onReachEnd((): void => {
      if (sortType !== this.vm.sortType) { return; }
      try {
        listScroller.scrollBy(0, -1);
      } catch (_) {}
      this.vm.loadMore(this.hostContext());
    })
  }

  @Builder
  MainThreadTitle(title: string) {
    TaggedThreadText({ text: title, labels: this.vm.detail.isHelp ? ['求助'] : [],
      textSize: POST_TITLE_SIZE,
      lineSize: POST_TITLE_LINE_HEIGHT,
      weight: 600,
      maxScale: FONT_SCALE_MAX_TITLE,
      textColor: AppTheme.TEXT_MAIN, lines: Number.MAX_SAFE_INTEGER })
  }

  /**
   * 主帖标题 → 正文的堆叠间距：两者行盒上下各自留白，按 9vp 给会让标题到正文的墨迹间距明显大于正文到图片，
   * 无视频时收到 2vp 才一致；有视频时视频框本身无留白，保持 9vp 不动。
   */
  private introStackGap(): number {
    if (visualThemeStore.isPaper) { return 9; }
    return (!this.videoMode && this.vm.detail.video !== undefined) ? 9 : 2;
  }

  /** 主帖区域包括作者信息、标题、正文与首帖楼中楼。 */
  @Builder
  ThreadIntro(item: PostItem) {
    Column({ space: 14 }) {

      if (visualThemeStore.isPaper && item.title.length > 0) {
        Column() {
          this.MainThreadTitle(item.title)
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .gesture(
          LongPressGesture({ duration: 420, repeat: false })
            .onAction((): void => { this.openMainPostActionSheet(item); })
        )
      }
      this.AuthorBar()

      // 外层标题/视频间距按 introStackGap()；纸境仅对下方主帖富文本内部传入独立块距。
      Column({ space: this.introStackGap() }) {
        if (!visualThemeStore.isPaper && item.title.length > 0) {
          this.MainThreadTitle(item.title)
        }

        if (!this.videoMode && this.vm.detail.video !== undefined) {
          VideoPlayer({ video: this.vm.detail.video,
            onFullscreenChange: (shown: boolean): void => { this.videoFullscreen = shown; } })
        }
        // 正文多图走等大方格并铺开全部图片；单图走正文几何（commentPreview = false）：
        // 按评论口径会把长截图压成细条，这里不能传 true。
        if (this.mainPostCollapsed && this.isMainPostLong(item)) {
          Stack({ alignContent: Alignment.Bottom }) {
            Column() {
              this.RichPieces(this.mainPostBodyPieces(item), POST_BODY_SIZE,
                POST_BODY_LINE_HEIGHT, AppTheme.TEXT_MAIN,
                visualThemeStore.isPaper ? PaperLayout.READING_BLOCK_GAP : 9, false, true,
                this.mainImageWidth(), true)
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
            .constraintSize({ maxHeight: MAIN_POST_COLLAPSED_HEIGHT_VP })
            .clip(true)

            Column()
              .width('100%')
              .height(COLLAPSE_FADE_HEIGHT_VP)
              .linearGradient({
                direction: GradientDirection.Bottom,
                colors: collapseFadeColors(themeModeStore.isDark, visualThemeStore.isPaper,
                  this.isCardLayout() ? CollapseSurface.CARD : CollapseSurface.DETAIL)
              })
              .hitTestBehavior(HitTestMode.Transparent)
              .accessibilityLevel('no')
          }
          .width('100%')
        } else {
          Column() {
            this.RichPieces(this.mainPostBodyPieces(item), POST_BODY_SIZE,
              POST_BODY_LINE_HEIGHT, AppTheme.TEXT_MAIN,
              visualThemeStore.isPaper ? PaperLayout.READING_BLOCK_GAP : 9, false, true,
              this.mainImageWidth(), true)
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .onSizeChange((_old: SizeOptions, area: SizeOptions): void => {
            const h: number = Number(area.height);
            if (!this.mainPostCollapsed && h > 0 && Math.abs(h - this.mainBodyExpandedHeight) > 0.5) {
              this.mainBodyExpandedHeight = h;
              this.updateFloatingCollapseTarget();
            }
          })
        }

        if (this.isMainPostLong(item)) {
          CollapseToggleRow({
            expanded: !this.mainPostCollapsed,
            expandLabel: '展开全文',
            collapseLabel: '收起正文',
            onToggle: (): void => { this.toggleMainPostCollapse(); }
          })
            .margin({ top: 4 })
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .gesture(
        LongPressGesture({ duration: 420, repeat: false })
          .onAction((): void => { this.openMainPostActionSheet(item); })
      )

      if (this.vm.poll !== undefined) {
        ThreadPollCard({
          poll: this.vm.poll,
          pending: this.vm.pollPending,
          loggedIn: authSession.isLoggedIn(),
          onVote: (optionIds: number[]): void => {
            this.handleSubmitPoll(optionIds);
          },
          onOpenImage: (url: string): void => {
            this.openGalleryImage([url], 0);
          }
        })
      }

      if (item.subPostCount > 0) {
        this.SubPostEntry(item)
        // 主帖的楼中楼仍旧就地展开：它不在回复列表里，没有"点进详情"的去处
        if (this.vm.subState(item.pid).expanded) {
          this.SubPostList(item)
        }
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(this.isCardLayout()
      ? { left: ThreadCardLayout.SIDE_PADDING, right: ThreadCardLayout.SIDE_PADDING, top: 15, bottom: 16 }
      : { left: ThreadCardLayout.FULL_BLEED_SIDE_PADDING, right: ThreadCardLayout.FULL_BLEED_SIDE_PADDING, top: 18 })
    .borderRadius(this.isCardLayout() ? ThreadCardLayout.RADIUS : 0)
    .backgroundColor(this.isCardLayout() ? BrandTheme.CARD : Color.Transparent)
    .shadow(CardSurfaceStyle.cardShadow(this.isCardLayout()))
  }

  private replyCapsuleTrackColor(): ResourceColor {
    if (visualThemeStore.isPaper || themeModeStore.isDark) {
      return AppTheme.SURFACE_MUTED;
    }
    return this.isCardLayout() ? '#E6E6EB' : AppTheme.SURFACE_MUTED;
  }

  private replyCapsuleThumbColor(): ResourceColor {
    if (themeModeStore.isDark) {
      return visualThemeStore.isPaper ? '#495349' : '#3A3A40';
    }
    return AppTheme.CARD;
  }

  private replyCapsuleProgress(filterCapsule: boolean): number {
    return filterCapsule ? this.filterSwipeProgress : this.orderThumbIndex;
  }

  private replyCapsuleSecondActive(filterCapsule: boolean): boolean {
    return this.replyCapsuleProgress(filterCapsule) >= 0.5;
  }

  private handleReplyCapsuleSelect(filterCapsule: boolean, second: boolean): void {
    if (filterCapsule) {
      this.switchReplyFilter(second);
    } else {
      this.switchReplyOrder(second);
    }
  }

  /**
   * 左侧筛选胶囊直接绑定外层 `Swiper.onGestureSwipe` 实时进度（1:1 跟手），
   * 右侧排序胶囊绑定内层排序索引；均在节点内部直接读 `@Local` 确保 ArkUI V2 正确订阅。
   */
  @Builder
  ReplySegmentCapsule(firstLabel: string, secondLabel: string, filterCapsule: boolean, capsuleId: string) {
    Stack({ alignContent: Alignment.Start }) {
      Row()
        .width(REPLY_CAPSULE_ITEM_WIDTH)
        .height(REPLY_CAPSULE_THUMB_HEIGHT)
        .borderRadius(REPLY_CAPSULE_THUMB_HEIGHT / 2)
        .backgroundColor(this.replyCapsuleThumbColor())
        .shadow(themeModeStore.isDark
          ? { radius: 0, color: Color.Transparent }
          : { radius: 5, color: '#1A000000', offsetX: 0, offsetY: 1 })
        .translate({ x: this.replyCapsuleProgress(filterCapsule) * REPLY_CAPSULE_ITEM_WIDTH })

      Row() {
        Row() {
          Text(firstLabel)
            .fontSize(13)
            .maxFontScale(FONT_SCALE_MAX_CHROME)
            .fontWeight(!this.replyCapsuleSecondActive(filterCapsule) ? FontWeight.Medium : FontWeight.Regular)
            .fontColor(!this.replyCapsuleSecondActive(filterCapsule) ? AppTheme.TEXT_MAIN : AppTheme.TEXT_SUB)
            .maxLines(1)
            .animation(motionConfig.fadeParam(180, 110))
        }
        .width(REPLY_CAPSULE_ITEM_WIDTH)
        .height(REPLY_CAPSULE_THUMB_HEIGHT)
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
        .accessibilityGroup(true)
        .accessibilityText(firstLabel)
        .accessibilitySelected(!this.replyCapsuleSecondActive(filterCapsule))
        .id(`${capsuleId}-first`)
        .onClick((): void => { this.handleReplyCapsuleSelect(filterCapsule, false); })

        Row() {
          Text(secondLabel)
            .fontSize(13)
            .maxFontScale(FONT_SCALE_MAX_CHROME)
            .fontWeight(this.replyCapsuleSecondActive(filterCapsule) ? FontWeight.Medium : FontWeight.Regular)
            .fontColor(this.replyCapsuleSecondActive(filterCapsule) ? AppTheme.TEXT_MAIN : AppTheme.TEXT_SUB)
            .maxLines(1)
            .animation(motionConfig.fadeParam(180, 110))
        }
        .width(REPLY_CAPSULE_ITEM_WIDTH)
        .height(REPLY_CAPSULE_THUMB_HEIGHT)
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
        .accessibilityGroup(true)
        .accessibilityText(secondLabel)
        .accessibilitySelected(this.replyCapsuleSecondActive(filterCapsule))
        .id(`${capsuleId}-second`)
        .onClick((): void => { this.handleReplyCapsuleSelect(filterCapsule, true); })
      }
      .height(REPLY_CAPSULE_THUMB_HEIGHT)
    }
    .height(REPLY_CAPSULE_HEIGHT)
    .padding(REPLY_CAPSULE_PAD)
    .borderRadius(REPLY_CAPSULE_HEIGHT / 2)
    .backgroundColor(this.replyCapsuleTrackColor())
    .clickEffect(motionConfig.clickEffect(ClickEffectLevel.LIGHT))
    .id(capsuleId)
  }

  /** 回复区筛选与排序栏：左侧「全部 / 楼主」双态胶囊（同步支持左右滑动切换），右侧「正序 / 倒序」双态胶囊。 */
  @Builder
  ReplySummary() {
    Row() {
      this.ReplySegmentCapsule('全部', '楼主', true, 'thread-reply-filter-capsule')

      Blank()
        .layoutWeight(1)

      if (this.vm.isFetchingSortWithoutPreview) {
        LoadingProgress()
          .width(14)
          .height(14)
          .color(AppTheme.ACCENT)
          .margin({ right: 8 })
      }

      this.ReplySegmentCapsule('正序', '倒序', false, 'thread-reply-order-capsule')
    }
    .width('100%')
    .id('thread-comments-summary')
    .alignItems(VerticalAlign.Center)
    .padding({
      left: this.isCardLayout() ? ThreadCardLayout.CARD_OUTER_MARGIN : ThreadCardLayout.FULL_BLEED_SIDE_PADDING,
      right: this.isCardLayout() ? ThreadCardLayout.CARD_OUTER_MARGIN : ThreadCardLayout.FULL_BLEED_SIDE_PADDING,
      top: this.isCardLayout() ? ThreadCardLayout.LIST_GAP : 14,
      bottom: this.isCardLayout() ? ThreadCardLayout.LIST_GAP : 8
    })
    .backgroundColor(this.isCardLayout() ? Color.Transparent : AppTheme.BG)
    .onSizeChange((_old: SizeOptions, area: SizeOptions): void => {
      const h: number = Number(area.height);
      if (h > 0 && Math.abs(h - this.replySummaryHeight) > 0.5) {
        this.replySummaryHeight = h;
      }
    })
  }

  /**
   * 评论及面板锚点正文。`inCommentList` 只在真正的一级评论列表里为 true（那里图片宽度可由屏宽推出）；
   * 详情面板宽度不同，由 `SheetSubBody`/`SheetAnchorBody` 自行传 `imageWidth`。
   */
  @Builder
  RichBody(item: PostItem, inCommentList: boolean = true) {
    this.RichPieces(item.contents, COMMENT_BODY_SIZE, COMMENT_BODY_LINE_HEIGHT, AppTheme.COMMENT_BODY, 9, true,
      inCommentList, inCommentList ? this.commentImageWidth() : 0)
  }

  private cardHorizontalInset(): number {
    return (ThreadCardLayout.CARD_OUTER_MARGIN + ThreadCardLayout.SIDE_PADDING) * 2;
  }

  /** 主帖正文图片可用宽度：通栏左右各 16vp；卡片外距 16 + 内距 14 */
  private mainImageWidth(): number {
    const w: number = this.effectiveDetailWidthVp();
    return w > 0
      ? Math.max(0, w - (this.isCardLayout() ? this.cardHorizontalInset() : ThreadCardLayout.FULL_BLEED_SIDE_PADDING * 2))
      : 0;
  }

  /** 评论正文图片可用宽度：通栏扣头像列 80vp；卡片无正文左缩进，仅扣外距 16 + 内距 14 */
  private commentImageWidth(): number {
    const w: number = this.effectiveDetailWidthVp();
    return w > 0 ? Math.max(0, w - (this.isCardLayout() ? this.cardHorizontalInset() : 80)) : 0;
  }

  /**
   * 方格内容宽：调用方给的内容宽优先，没给才按评论口径兜底。
   * 主帖无头像列（屏宽 − 32）、评论有（屏宽 − 80），一律按评论口径算会让主帖那行窄 48vp。
   */
  private gridContentWidth(widthHint: number): number {
    if (Number.isFinite(widthHint) && widthHint > 0) { return widthHint; }
    return this.commentImageWidth();
  }

  /** 详情面板内图片可用宽度：半屏抽屉扣头像列 86vp；全页卡片基于容器宽扣减卡片外内距 */
  private sheetImageWidth(): number {
    const w: number = this.rawContainerWidthVp();
    return w > 0 ? Math.max(0, w - (this.isCardLayout() ? this.cardHorizontalInset() : 86)) : 0;
  }

  /** 富文本片段渲染：文本块流式排布，图片块独占一行 */
  @Builder
  RichPieces(pieces: ContentPiece[], fontSize: number = POST_BODY_SIZE, lineHeight: number = 24,
    textColor: ResourceColor = AppTheme.TEXT_MAIN, blockGap: number = 9,
    commentPreview: boolean = false, gridImages: boolean = false, imageWidth: number = 0,
    gridAll: boolean = false) {
    ImageTransitionGalleryScope({ blockGap: blockGap,
      content: (gallery: ImageTransitionGallery): void => {
        this.RichPiecesBlocks(pieces, fontSize, lineHeight, textColor, commentPreview, gallery,
          gridImages, imageWidth, gridAll);
      } })
  }

  private contentBlockKey(block: ContentBlock, index: number): string {
    if (block.isVoice && block.voice !== undefined) {
      return `v:${index}:${block.voice.id}:${block.voice.durationMs}`;
    }
    if (block.isImage) {
      const urls: string[] = [];
      for (let i: number = 0; i < block.images.length; i++) {
        urls.push(block.images[i].imageUrl);
      }
      return `i:${index}:${block.imageStartIndex}:${urls.join('|')}`;
    }
    const parts: string[] = [];
    for (let i: number = 0; i < block.pieces.length; i++) {
      const p: ContentPiece = block.pieces[i];
      parts.push(`${p.kind}:${p.text}:${p.emojiUrl}:${p.link}`);
    }
    return `t:${index}:${parts.join('|')}`;
  }

  /** 图片被文字拆成不同区段时，仍共享当前渲染实例的完整图库。 */
  @Builder
  RichPiecesBlocks(pieces: ContentPiece[], fontSize: number, lineHeight: number, textColor: ResourceColor,
    commentPreview: boolean, gallery: ImageTransitionGallery,
    gridImages: boolean = false, imageWidth: number = 0, gridAll: boolean = false) {
    ForEach(groupContentBlocks(pieces), (block: ContentBlock, index: number) => {
      if (block.isVoice && block.voice !== undefined) {
        VoicePlayer({ voice: block.voice })
      } else if (block.isImage) {
        this.ImageBlock(block, collectPreviewImageUrls(pieces), pieces, commentPreview, gallery,
          gridImages, imageWidth, gridAll)
      } else {
        this.TextBlock(block, fontSize, lineHeight, textColor)
      }
    }, (block: ContentBlock, index: number) => this.contentBlockKey(block, index))
  }

  @Builder
  TextBlock(block: ContentBlock, fontSize: number, lineHeight: number, textColor: ResourceColor) {
    Text() {
      PostContentInline({
        pieces: block.pieces,
        emojiSize: lineHeight === SUB_REPLY_LINE_HEIGHT ? 18 : BODY_EMOJI_SIZE,
        textColor: textColor,
        accentColor: AppTheme.ACCENT_DARK,
        onActivate: (piece: ContentPiece): void => { openContentPiece(piece, this.getUIContext()); }
      })
    }
    .fontSize(fontSize)
    .fontColor(textColor)
    .lineHeight(`${lineHeight}fp`)
    .width('100%')
  }

  /** 主帖、评论及楼中楼图片块：多图方阵或单图纵向流式展示。 */
  @Builder
  ImageBlock(block: ContentBlock, imageUrls: string[], pieces: ContentPiece[],
    commentPreview: boolean = false, gallery: ImageTransitionGallery | undefined = undefined,
    gridImages: boolean = false, imageWidth: number = 0, gridAll: boolean = false) {
    if (gridImages && block.images.length >= 2) {
      // 多图一律等大方格：高度不随图片比例变化，连发几张照片也不会把首楼撑成长龙。
      // 格子宽度取调用方传来的内容宽——主帖没有头像列，不能按评论口径留白。
      // 主帖正文（gridAll）铺开全部图片，评论只露前三张并用「共 N 张」收口。
      this.CommentImageGrid(block, imageUrls, pieces, gallery, imageWidth, gridAll);
    } else {
      PostImageFlow({
        images: block.images, startIndex: block.imageStartIndex,
        viewerIndices: this.blockViewerIndices(pieces, block), transitionGallery: gallery,
        commentPreview: commentPreview,
        contentWidthHint: imageWidth,
        onOpenImage: (globalIndex: number): void => {
          const index: number = readingViewerIndex(pieces, globalIndex);
          if (index >= 0) { this.openGalleryImage(imageUrls, index, pieces); }
        }
      })
    }
  }

  /**
   * 内容多图方阵，主帖与评论共用一套瓦片：主帖（`all`）铺开全部图片、末行左对齐且不挂「共 N 张」，评论只露前三张。
   *
   * 瓦片复用 `ModernThreadPreviewImage`，`index` 用查看器序号注册进 gallery，与翻页后 `gallery.prepare` 的
   * 查询键一致，切图返回仍能配对；每格高度由行宽与列数推出，首帧即定，不依赖图片实测尺寸。
   */
  @Builder
  CommentImageGrid(block: ContentBlock, imageUrls: string[], pieces: ContentPiece[],
    gallery: ImageTransitionGallery | undefined = undefined, widthHint: number = 0,
    all: boolean = false) {
    if (all) {
      Flex({ wrap: FlexWrap.Wrap,
        space: {
          main: LengthMetrics.vp(this.gridGap(widthHint, block.images.length, true)),
          cross: LengthMetrics.vp(this.gridGap(widthHint, block.images.length, true))
        } }) {
        ForEach(this.gridIndices(block.images.length, true), (i: number) => {
          ModernThreadPreviewImage({
            url: this.gridImageSource(block, i),
            origin: this.gridImageOrigin(block, i),
            bodyImage: block.images[i],
            index: this.gridViewerIndex(pieces, block, i),
            total: block.images.length,
            columns: this.gridColumns(block.images.length, true),
            contentWidth: this.gridContentWidth(widthHint),
            density: this.screenDensity,
            imageGap: this.preferredGridGap(),
            transitionGallery: gallery,
            showTotalLabel: false,
            onOpen: (): void => {
              const viewer: number = this.gridViewerIndex(pieces, block, i);
              if (viewer >= 0) { this.openGalleryImage(imageUrls, viewer, pieces); }
            }
          })
        }, (i: number) => `${i}:${this.gridImageSource(block, i)}`)
      }
      .width('100%')
    } else {
      Row({ space: this.gridGap(widthHint, block.images.length, false) }) {
        ForEach(modernFeedPreviewIndices(block.images.length), (i: number) => {
          ModernThreadPreviewImage({
            url: this.gridImageSource(block, i),
            origin: this.gridImageOrigin(block, i),
            bodyImage: block.images[i],
            index: this.gridViewerIndex(pieces, block, i),
            total: block.images.length,
            contentWidth: this.gridContentWidth(widthHint),
            density: this.screenDensity,
            imageGap: this.preferredGridGap(),
            transitionGallery: gallery,
            onOpen: (): void => {
              const index: number = this.gridViewerIndex(pieces, block, i);
              if (index >= 0) { this.openGalleryImage(imageUrls, index, pieces); }
            }
          })
        }, (i: number) => `${i}:${this.gridImageSource(block, i)}`)
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)
    }
  }

  private preferredGridGap(): number {
    return this.isCardLayout() ? CARD_IMAGE_GAP : FULL_BLEED_IMAGE_GAP;
  }

  /** 图格间距：卡片 6vp、通栏 4vp，随内容宽和列数收缩 */
  private gridGap(widthHint: number, total: number, all: boolean): number {
    return modernFeedGapForColumns(this.gridContentWidth(widthHint), this.gridColumns(total, all),
      this.preferredGridGap());
  }

  /** 方阵列数：全量模式看真实张数，收口模式看实际露出的张数 */
  private gridColumns(total: number, all: boolean): number {
    return modernFeedColumns(all ? total : modernFeedPreviewIndices(total).length);
  }

  /** 方阵下标：全量模式铺开所有图，收口模式只给前 3 张预览 */
  private gridIndices(total: number, all: boolean): number[] {
    if (!all) { return modernFeedPreviewIndices(total); }
    const indices: number[] = [];
    for (let index: number = 0; index < total; index++) { indices.push(index); }
    return indices;
  }

  /** 方阵里第 i 张的展示地址：活动图优先，缺失时退回原图 */
  private gridImageSource(block: ContentBlock, index: number): string {
    if (index < 0 || index >= block.images.length) {
      return '';
    }
    const image: ContentImage = block.images[index];
    return image.imageUrl.length > 0 ? image.imageUrl : image.originImageUrl;
  }

  /**
   * 方阵里第 i 张的原图地址（转场身份与查看器配对用）。
   *
   * 与 `openGalleryImage` 的 `viewerUrls` 口径一致：原图优先、缺失退展示图。
   * 瓦片侧空 origin 会跳过返回注册，查看器就找不到返回目标。
   */
  private gridImageOrigin(block: ContentBlock, index: number): string {
    if (index < 0 || index >= block.images.length) {
      return '';
    }
    return bodyTransitionKey(block.images[index]);
  }

  /** 方阵里第 i 张在整篇内容图片序列里的查看器下标；无效返回 -1 */
  private gridViewerIndex(pieces: ContentPiece[], block: ContentBlock, index: number): number {
    return readingViewerIndex(pieces, block.imageStartIndex + index);
  }

  private blockViewerIndices(pieces: ContentPiece[], block: ContentBlock): number[] {
    const indices: number[] = [];
    for (let index: number = 0; index < block.images.length; index++) {
      indices.push(readingViewerIndex(pieces, block.imageStartIndex + index));
    }
    return indices;
  }

  /**
   * 打开图集里的某一张（`globalIndex` 是它在整篇内容图片序列里的下标）。初始页直接用全局下标算、不按 URL 反查
   * —— 同一张图可能在正文里出现多次，反查会永远定位到第一处。
   */
  private openGalleryImage(imageUrls: string[], globalIndex: number, pieces: ContentPiece[] = []): void {
    if (imageUrls.length === 0) {
      return;
    }
    const index: number = Math.max(0, Math.min(imageUrls.length - 1, globalIndex));
    this.viewerHidesTitleBar = true;
    this.viewerUrls = imageUrls;
    this.viewerItems = pieces.length > 0 ? collectViewerImages(pieces) : [];
    this.viewerIndex = index;
    this.viewerUrl = imageUrls[index];
  }

  /** 首帖回复入口，展开后显示为浅灰圆角聚合卡 */
  @Builder
  SubPostEntry(item: PostItem) {
    Row() {
      Text(this.vm.subState(item.pid).expanded ? '收起回复' : `${item.subPostCount} 条回复`)
        .fontSize(13)
        .fontColor(AppTheme.ACCENT_DARK)
        .fontFeature('"tnum" 1')
      Blank()
        .layoutWeight(1)
      Text(this.vm.subState(item.pid).expanded ? '⌃' : '⌄')
        .fontSize(16)
        .fontColor(AppTheme.ACCENT_DARK)
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 10, bottom: 10 })
    .borderRadius(10)
    .backgroundColor(AppTheme.ACCENT_LIGHT)
    .onClick(() => {
      this.vm.toggleSubPosts(this.hostContext(), item.pid, this.vm.detail.author.id);
    })
  }

  /** 主帖的回复聚合区：仍是就地展开（它不在回复列表里，没有可弹层的锚点） */
  @Builder
  SubPostList(item: PostItem) {
    Column({ space: 8 }) {
      if (this.vm.subState(item.pid).loading && !this.vm.subState(item.pid).loadedOnce) {
        Text('正在加载回复…')
          .fontSize(13)
          .fontColor(AppTheme.TEXT_SUB)
          .padding({ top: 4, bottom: 4 })
      } else if (this.vm.subState(item.pid).errorText.length > 0
        && this.vm.subState(item.pid).subPosts.length === 0) {
        Text(this.vm.subState(item.pid).errorText)
          .fontSize(12)
          .fontColor(AppTheme.ERROR)
        Text('重试')
          .fontSize(13)
          .fontColor(AppTheme.ACCENT_DARK)
          .onClick(() => {
            this.vm.retrySubPosts(this.hostContext(), item.pid, this.vm.detail.author.id);
          })
      } else {
        ForEach(this.previewSubPosts(item), (sub: SubPostItem) => {
          CommentActionHost({
            target: subCommentTarget(sub, this.vm.tid, item.pid, this.vm.detail.title),
            actionSheet: this.actionSheet,
            canDelete: this.vm.canDeleteSubPost(item.pid, sub),
            deletePending: this.vm.deletePending,
            canReply: true,
            onDelete: (): void => { void this.confirmDeleteComment(item, sub); },
            onReply: (): void => { this.openReplyBox(item.pid, sub); },
            onOpenAuthor: (): void => {
              openUserByIdentity(sub.author.id, sub.author.portraitUrl, sub.author.displayName, this.getUIContext());
            },
            content: (): void => { this.SubPostRow(sub); }
          })
        }, (sub: SubPostItem) => `${sub.pid}`)
        if (this.vm.subState(item.pid).subPosts.length > 0) {
          Text(`查看 ${item.subPostCount} 条回复 ›`)
            .fontSize(14)
            .fontColor(AppTheme.ACCENT_DARK)
            .fontFeature('"tnum" 1')
            .padding({ top: 5, bottom: 4 })
            .onClick(() => {
              this.openSubDetailByPid(item.pid);
            })
        }
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ left: 12, right: 12, top: 10, bottom: 8 })
    .borderRadius(14)
    .backgroundColor(AppTheme.SURFACE_MUTED)
  }

  @Builder
  EmptyReplies() {
    Column({ space: 6 }) {
      Text('暂无回复')
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor(AppTheme.TEXT_MAIN)
      Text('来抢沙发吧')
        .fontSize(13)
        .fontColor(AppTheme.TEXT_SUB)
    }
    .width('100%')
    .padding({ top: 44, bottom: 44 })
  }

  @Builder
  SubPostRow(sub: SubPostItem) {
    Column({ space: 5 }) {
      Row({ space: 8 }) {
        AvatarComponent({ url: sub.author.portraitUrl, avatarSize: 28, fallbackName: sub.author.displayName })
        Column({ space: 2 }) {
          Row({ space: 6 }) {
            Text(sub.author.displayName)
              .fontSize(POST_NICKNAME_SIZE)
              .fontColor(AppTheme.SUB_REPLY_NAME)
              .flexShrink(1)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            if (threadBadgeStore.showPersonalLevel) {
              UserGrowthBadge({ level: sub.author.growthLevel })
            }
            if (threadBadgeStore.showForumLevel && sub.author.level > 0) {
              ForumLevelBadge({ level: sub.author.level, levelName: sub.author.levelName })
                .flexShrink(0).accessibilityText(`吧内等级 ${sub.author.level} ${sub.author.levelName}`)
            }
            if (sub.isThreadAuthor) {
              ThreadAuthorBadge()
            }
            if (threadBadgeStore.showBawuBadge && sub.author.isBawu) {
              UserBawuBadge({
                isBawu: sub.author.isBawu,
                bawuType: sub.author.bawuType,
                bawuTitle: sub.author.bawuTitle
              })
            }
          }
          .alignItems(VerticalAlign.Center)
          if (sub.timeText.length > 0) {
            Text(sub.timeText)
              .fontSize(11)
              .fontColor(AppTheme.TEXT_SUB)
              .fontFeature('"tnum" 1')
          }
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)

      // "回复某人"的前缀在解析层已从正文里拆走（见 model.parseReplyTarget），
      // 完整列表这边要自己补回来，否则会丢掉"谁回复谁"
      if (sub.replyToName.length > 0) {
        Row({ space: 5 }) {
          Text('回复')
            .fontSize(12)
            .fontColor(AppTheme.TEXT_SUB)
          Text(sub.replyToName)
            .fontSize(12)
            .fontColor(AppTheme.COMMENT_ACTION)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          if (sub.replyToIsThreadAuthor) {
            ThreadAuthorBadge()
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
      }

      this.RichPieces(sub.contents, SUB_REPLY_BODY_SIZE, SUB_REPLY_LINE_HEIGHT, AppTheme.SUB_REPLY_BODY, 9,
        true, true, this.commentImageWidth())
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ top: 7, bottom: 7 })
  }

  /** 底部三操作（回复数 / 点赞 / 收藏）胶囊内容，分离式沉浸底栏与纸境底栏共用。 */
  @Builder
  BottomTripleActionTab() {
    Row() {
      this.BottomReplyCount()
      this.BottomLikeAction()
      this.BottomStoreAction()
    }
    .width('100%')
    .height('100%')
    .padding({ left: ACTION_TRIPLE_PADDING, right: ACTION_TRIPLE_PADDING })
    .alignItems(VerticalAlign.Center)
  }

  /** 独立圆形发帖/回复按钮：与三操作胶囊同高且共用官方沉浸材质，仅保留图标与可选草稿红点。 */
  @Builder
  BottomComposeCircleButton() {
    Stack({ alignContent: Alignment.TopEnd }) {
      GlassCircleButton({
        diameter: ACTION_PILL_HEIGHT,
        iconSize: 24,
        iconWeight: FontWeight.Normal,
        symbol: $r('sys.symbol.square_and_pencil'),
        slot: MaterialSlot.BOTTOM_BAR,
        iconColor: this.mainReplyDraft.length > 0
          ? AppTheme.ACCENT
          : (visualThemeStore.isPaper ? AppTheme.FLOAT_BAR_FG : AppTheme.TEXT_MAIN),
        accessibilityLabel: this.mainReplyDraft.length > 0 ? '继续编辑评论草稿' : '发表评论',
        onTap: (): void => {
          this.openReplyBox(0);
        }
      })
      if (this.mainReplyDraft.length > 0) {
        Row()
          .width(8)
          .height(8)
          .borderRadius(4)
          .backgroundColor(AppTheme.ACCENT)
          .margin({ top: 10, right: 10 })
          .hitTestBehavior(HitTestMode.None)
      }
    }
    .width(ACTION_PILL_HEIGHT)
    .height(ACTION_PILL_HEIGHT)
    .borderRadius(ACTION_PILL_RADIUS)
    .clip(false)
    .id('thread-bottom-reply-entry')
  }

  /** 底部右侧独立排序圆钮图标与状态文案：正序 / 倒序一键切换，与顶部胶囊联动。 */
  @Builder
  BottomSortCircleContent() {
    Column({ space: 2 }) {
      SymbolGlyph(isReverseReplySort(this.vm.sortType)
        ? $r('sys.symbol.text_and_arrow_up')
        : $r('sys.symbol.text_and_arrow_down'))
        .fontSize(20)
        .maxFontScale(1)
        .fontColor([visualThemeStore.isPaper ? AppTheme.FLOAT_BAR_FG : AppTheme.TEXT_MAIN])
      Text(isReverseReplySort(this.vm.sortType) ? '倒序' : '正序')
        .fontSize(10)
        .maxFontScale(1)
        .fontColor(visualThemeStore.isPaper ? AppTheme.FLOAT_BAR_FG : AppTheme.TEXT_SUB)
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
  }

  /** 底部右侧独立圆形排序按钮：与左侧回复按钮、中间三操作胶囊同高且共用官方沉浸材质。 */
  @Builder
  BottomSortCircleButton() {
    Stack() {
      GlassCircleButton({
        diameter: ACTION_PILL_HEIGHT,
        slot: MaterialSlot.BOTTOM_BAR,
        useCustomIcon: true,
        customIcon: (): void => { this.BottomSortCircleContent(); },
        accessibilityLabel: isReverseReplySort(this.vm.sortType)
          ? '当前倒序，点击切换为正序' : '当前正序，点击切换为倒序',
        onTap: (): void => {
          this.switchReplyOrder(!isReverseReplySort(this.vm.sortType));
        }
      })
    }
    .width(ACTION_PILL_HEIGHT)
    .height(ACTION_PILL_HEIGHT)
    .borderRadius(ACTION_PILL_RADIUS)
    .clip(false)
    .id('thread-bottom-sort-entry')
  }

  /** 平板双栏左侧（正文下）三操作胶囊：回复数 / 点赞 / 收藏。 */
  @Builder
  DualPaneActionPill() {
    MaterialTabs({ slot: MaterialSlot.BOTTOM_BAR, barHeight: ACTION_PILL_HEIGHT, barWidth: DUAL_PANE_ACTION_PILL_WIDTH,
      barContent: (): void => { this.BottomTripleActionTab(); } })
      .borderRadius(ACTION_PILL_RADIUS)
      .clip(false)
      .width(DUAL_PANE_ACTION_PILL_WIDTH)
      .height(ACTION_PILL_HEIGHT)
  }

  @Builder
  PopupActionAt(index: number) {
    if (index === 0) {
      this.PopupMenuItem($r('sys.symbol.square_and_pencil'), '回复', 'reply', '回复', (): void => {
        this.popupMenuShow = false;
        this.openReplyBox(0);
      });
    } else if (index === 1) {
      this.PopupMenuItem($r('sys.symbol.message'), `${this.displayedReplyCount()}`, 'comments', '查看评论', (): void => {
        this.popupMenuShow = false;
        this.jumpToReplies();
      });
    } else if (index === 2) {
      this.PopupMenuItem(this.mainLiked() ? $r('sys.symbol.hand_thumbsup_fill')
        : $r('sys.symbol.hand_thumbsup'), this.mainLikeDisplayText(), 'like', '点赞', (): void => {
        this.popupMenuShow = false;
        this.toggleMainLike();
      }, this.mainLikeEffectTrigger, this.mainLiked() ? BrandTheme.EMPHASIS : AppTheme.TEXT_MAIN);
    } else if (index === 3) {
      this.PopupMenuItem(this.vm.collected ? $r('sys.symbol.star_fill') : $r('sys.symbol.star'),
        this.popupCount(this.vm.detail.collectCount), 'collect', this.vm.collected ? '取消收藏，累计收藏' : '收藏，累计收藏', (): void => {
        this.popupMenuShow = false;
        this.toggleMainStore();
      }, this.mainStoreEffectTrigger, this.vm.collected ? BrandTheme.GOLD : AppTheme.TEXT_MAIN);
    } else if (index === 4) {
      this.PopupMenuItem($r('sys.symbol.share'), this.popupCount(this.vm.detail.shareCount), 'share', '分享', (): void => {
        this.popupMenuShow = false;
        this.shareThread();
      });
    }
  }

  private popupCount(count: number): string { return count >= 0 ? `${count}` : '—'; }

  @Builder
  PopupMenuItem(icon: Resource, label: string, action: string, description: string, onTap: () => void,
    bounceTrigger: number = -1, fgColor: ResourceColor = AppTheme.TEXT_MAIN) {
    Stack() {
      GlassCircleButton({
        diameter: THREAD_ACTION_BUTTON_SIZE,
        slot: MaterialSlot.BOTTOM_BAR,
        useCustomIcon: true,
        customIcon: (): void => { this.PopupActionContent(icon, label, bounceTrigger, fgColor); }
      }).hitTestBehavior(HitTestMode.BLOCK_DESCENDANTS)
    }
    .width(THREAD_ACTION_BUTTON_SIZE).height(THREAD_ACTION_BUTTON_SIZE)
    .responseRegion(floatingButtonHitRegion(THREAD_ACTION_BUTTON_SIZE))
    .id(`thread-popup-${action}`)
    .accessibilityGroup(true)
    .accessibilityText(action === 'reply' ? description : `${description} ${label}`)
    .clickEffect(motionConfig.clickEffect(ClickEffectLevel.MIDDLE))
    .onClick((): void => { onTap(); })
  }

  @Builder
  PopupActionContent(icon: Resource, label: string, bounceTrigger: number = -1,
    fgColor: ResourceColor = AppTheme.TEXT_MAIN) {
    Column({ space: 1 }) {
      SymbolGlyph(icon).fontSize(21).maxFontScale(1).fontColor([fgColor])
        .symbolEffect(bounceTrigger >= 0 ? motionLikeBounceEffect() : new SymbolEffect(),
          bounceTrigger >= 0 ? bounceTrigger : 0)
      Text(label).fontSize(12).maxFontScale(1).fontColor(fgColor)
        .fontFeature('"tnum" 1')
        .width(44).maxLines(1).minFontSize(8).maxFontSize(12).textAlign(TextAlign.Center)
        .contentTransition(motionConfig.numericTransition(label))
    }
    .justifyContent(FlexAlign.Center)
    .width(THREAD_ACTION_BUTTON_SIZE).height(THREAD_ACTION_BUTTON_SIZE)
  }

  @Builder
  BottomActionBar() {
    if (this.isDualPaneDetail()) {
      this.DualPaneActionBar()
    } else if (visualThemeStore.isPaper) {
      this.PaperActionBar()
    } else if (threadActionBarStore.style === ThreadActionBarStyle.SPLIT_IMMERSIVE) {
      this.SplitImmersiveActionBar()
    } else {
      this.PopupActionBar()
    }
  }

  /** 三栏底栏：左半（正文下）保留三操作胶囊，右半（评论区下）左回复、右排序。 */
  @Builder
  DualPaneActionBar() {
    Row() {
      Row() {
        Stack() {
          this.DualPaneActionPill()
        }
        .height(ACTION_PILL_HEIGHT)
        .borderRadius(ACTION_PILL_RADIUS)
      }
      .width('50%')
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)
      .padding({ left: 12, right: 12 })

      Row() {
        this.BottomComposeCircleButton()
        Blank().layoutWeight(1)
        this.BottomSortCircleButton()
      }
      .width('50%')
      .alignItems(VerticalAlign.Center)
      .padding({ left: 20, right: 20 })
    }
    .width('100%')
    .margin({ bottom: BOTTOM_BAR_BOTTOM_MARGIN })
    .visibility(this.showReply || this.showSubSheet ? Visibility.Hidden : Visibility.Visible)
    .opacity(this.bottomBarHiddenByScroll() ? 0 : 1)
    .translate({ y: this.bottomBarHiddenByScroll() ? 96 : 0 })
    .animation(motionConfig.standardParam())
    .hitTestBehavior(this.showReply || this.showSubSheet || this.bottomBarHiddenByScroll()
      ? HitTestMode.None
      : (this.viewerUrl.length === 0 ? HitTestMode.Default : HitTestMode.BLOCK_DESCENDANTS))
  }

  /** 纸境悬浮底栏：左独立回复圆钮 + 中三操作沉浸胶囊 + 右独立排序圆钮。 */
  @Builder
  PaperActionBar() {
    Row({ space: ACTION_BAR_ITEM_GAP }) {
      this.BottomComposeCircleButton()

      Stack() {
        MaterialTabs({
          slot: MaterialSlot.BOTTOM_BAR,
          barHeight: ACTION_PILL_HEIGHT,
          barWidth: ACTION_TRIPLE_PILL_WIDTH,
          barContent: (): void => { this.BottomTripleActionTab(); }
        })
          .borderRadius(ACTION_PILL_RADIUS)
          .clip(false)
          .width(ACTION_TRIPLE_PILL_WIDTH)
          .height(ACTION_PILL_HEIGHT)
      }
      .width(ACTION_TRIPLE_PILL_WIDTH)
      .height(ACTION_PILL_HEIGHT)
      .borderRadius(ACTION_PILL_RADIUS)
      .clip(false)

      this.BottomSortCircleButton()
    }
    .width('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .padding({ bottom: BOTTOM_BAR_BOTTOM_MARGIN })
    .id('paper-thread-action-bar')
    .visibility(this.showReply || this.showSubSheet ? Visibility.Hidden : Visibility.Visible)
    .opacity(this.bottomBarHiddenByScroll() ? 0 : 1)
    .translate({ y: this.bottomBarHiddenByScroll() ? 96 : 0 })
    .animation(motionConfig.standardParam())
    .hitTestBehavior(this.showReply || this.showSubSheet || this.bottomBarHiddenByScroll()
      ? HitTestMode.None
      : (this.viewerUrl.length === 0 ? HitTestMode.Default : HitTestMode.BLOCK_DESCENDANTS))
    .accessibilityLevel(this.showReply || this.showSubSheet || this.bottomBarHiddenByScroll() || this.viewerUrl.length > 0
      ? 'no-hide-descendants' : 'auto')
  }

  @Builder
  SplitImmersiveActionBar() {
    Row({ space: ACTION_BAR_ITEM_GAP }) {
      this.BottomComposeCircleButton()

      Stack() {
        MaterialTabs({
          slot: MaterialSlot.BOTTOM_BAR,
          barHeight: ACTION_PILL_HEIGHT,
          barWidth: ACTION_TRIPLE_PILL_WIDTH,
          barContent: (): void => { this.BottomTripleActionTab(); }
        })
          .borderRadius(ACTION_PILL_RADIUS)
          .clip(false)
          .width(ACTION_TRIPLE_PILL_WIDTH)
          .height(ACTION_PILL_HEIGHT)
      }
      .width(ACTION_TRIPLE_PILL_WIDTH)
      .height(ACTION_PILL_HEIGHT)
      .borderRadius(ACTION_PILL_RADIUS)
      .clip(false)
      .id('thread-unified-action-bar')

      this.BottomSortCircleButton()
    }
    .width('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .padding({ bottom: BOTTOM_BAR_BOTTOM_MARGIN })
    .visibility(this.showReply || this.showSubSheet ? Visibility.Hidden : Visibility.Visible)
    .opacity(this.bottomBarHiddenByScroll() ? 0 : 1)
    .translate({ y: this.bottomBarHiddenByScroll() ? 96 : 0 })
    .animation(motionConfig.standardParam())
    .hitTestBehavior(this.showReply || this.showSubSheet || this.bottomBarHiddenByScroll()
      ? HitTestMode.None
      : (this.viewerUrl.length === 0 ? HitTestMode.Default : HitTestMode.BLOCK_DESCENDANTS))
    .accessibilityLevel(this.showReply || this.showSubSheet || this.bottomBarHiddenByScroll() || this.viewerUrl.length > 0
      ? 'no-hide-descendants' : 'auto')
  }

  /** 弹出式按钮的位置、触摸与握姿由独立组件管理；不外挂通用属性，避免 ArkUI 生成的全屏 __Common__ 节点吞掉列表滑动。 */
  @Builder
  PopupActionBar() {
    ThreadPopupButton({
      viewportWidth: this.popupViewportWidth,
      viewportHeight: this.popupViewportHeight,
      topInset: this.titleBarH,
      active: this.pageVisible && !this.showMore && !this.showCommentPermission &&
        this.viewerUrl.length === 0 && !this.showReply && !this.showSubSheet,
      hiddenByOverlay: this.showReply || this.showSubSheet,
      open: this.popupMenuShow,
      onOpenChange: (open: boolean): void => { this.popupMenuShow = open; },
      action: (index: number): void => { this.PopupActionAt(index); }
    })
  }

  /**
   * 底栏点赞按钮：状态与计数读主帖对象（`vm.mainPost()`）而不是 `vm.detail.agreeCount`，
   * 与楼层列表读同一份，才不会"楼里已高亮、底栏还显示未点赞"。主帖定位不到时按未点赞渲染，点击被直接忽略。
   */
  @Builder
  BottomLikeAction() {
    PostLikeButton({
      liked: this.mainLiked(),
      count: this.mainLikeCount(),
      resetKey: `${this.vm.detail.tid}`,
      vertical: true,
      itemGap: 2,
      iconSize: 22,
      textSize: 10,
      zeroText: '赞',
      compactCount: true,
      activeIconColor: BrandTheme.EMPHASIS,
      inactiveIconColor: visualThemeStore.isPaper ? AppTheme.FLOAT_BAR_FG : AppTheme.TEXT_MAIN,
      activeTextColor: BrandTheme.EMPHASIS,
      inactiveTextColor: visualThemeStore.isPaper ? AppTheme.FLOAT_BAR_FG : AppTheme.TEXT_SUB,
      minTapHeight: visualThemeStore.isPaper ? 44 : 0,
      onToggle: (): void => {
        this.toggleMainLike(false);
      }
    })
      .layoutWeight(1)
  }

  /** 底栏点赞态：主帖定位不到时按未点赞渲染（不猜） */
  private mainLiked(): boolean {
    const main: PostItem | undefined = this.vm.mainPost();
    return main === undefined ? false : this.vm.isLiked(main);
  }

  /** 底栏点赞数：主帖定位不到时显示 0 */
  private mainLikeCount(): number {
    const main: PostItem | undefined = this.vm.mainPost();
    return main === undefined ? 0 : this.vm.agreeCountOf(main);
  }

  private mainLikeDisplayText(): string {
    const count: number = this.mainLikeCount();
    return count > 0 ? formatCount(count) : '赞';
  }

  /**
   * 底栏收藏 / 取消收藏：状态读 `vm.collected`（权威值来自详情响应 `thread.is_stored`，每次 load/refresh 重置），
   * 点击走 `vm.toggleStore` 的乐观翻转 + 失败回滚，与点赞同一套语义。三种底栏形态共用本 builder。
   */
  @Builder
  BottomStoreAction() {
    Column({ space: 2 }) {
      SymbolGlyph(this.vm.collected ? $r('sys.symbol.star_fill') : $r('sys.symbol.star'))
        .fontSize(22)
        .fontColor([this.vm.collected ? BrandTheme.GOLD : (visualThemeStore.isPaper ? AppTheme.FLOAT_BAR_FG : AppTheme.TEXT_MAIN)])
        .symbolEffect(motionLikeBounceEffect(), this.mainStoreEffectTrigger)
      Text(this.vm.collected ? '已收藏' : '收藏')
        .fontSize(10)
        .fontColor(this.vm.collected ? BrandTheme.GOLD : (visualThemeStore.isPaper ? AppTheme.FLOAT_BAR_FG : AppTheme.COMMENT_ACTION))
    }
    .layoutWeight(1)
    .height('100%')
    .constraintSize({ minHeight: visualThemeStore.isPaper ? 44 : 0 })
    .justifyContent(FlexAlign.Center)
    .clickEffect(motionConfig.clickEffect(ClickEffectLevel.MIDDLE))
    .onClick(() => {
      this.toggleMainStore();
    })
  }

  /**
   * 收藏 / 取消收藏主帖（三形态底栏 + 弹出菜单共用）。
   * 交互与 `toggleLike` 同构：VM 返回非空文案时 toast，成功保持静默（文案已变）。
   */
  private toggleMainStore(): void {
    haptics.tapLight();
    if (!this.vm.collected) {
      this.mainStoreEffectTrigger += 1;
    }
    this.vm.toggleStore(this.hostContext()).then((reason: string) => {
      if (reason.length > 0) {
        this.getUIContext().getPromptAction().showToast({ message: reason, duration: 1800 });
      }
    });
  }

  @Builder
  BottomReplyCount() {
    Column({ space: 2 }) {
      // 主帖区域显示评论图标与回复数；进入评论区后切换为纯回顶图标（两段回顶：先回评论区顶部，再点回帖子顶部）
      if (this.showBottomBackToTop()) {
        SymbolGlyph($r('sys.symbol.arrow_up_to_line'))
          .fontSize(24)
          .maxFontScale(1)
          .fontColor([visualThemeStore.isPaper ? AppTheme.FLOAT_BAR_FG : AppTheme.TEXT_MAIN])
      } else {
        SymbolGlyph($r('sys.symbol.message'))
          .fontSize(22)
          .maxFontScale(1)
          .fontColor([visualThemeStore.isPaper ? AppTheme.FLOAT_BAR_FG : AppTheme.TEXT_MAIN])
        Text(`${this.displayedReplyCount()}`)
          .fontSize(10)
          .maxFontScale(1)
          .fontFeature('"tnum" 1')
          .fontColor(visualThemeStore.isPaper ? AppTheme.FLOAT_BAR_FG : AppTheme.TEXT_SUB)
          .contentTransition(motionConfig.numericTransition(`${this.displayedReplyCount()}`))
      }
    }
    .layoutWeight(1)
    .height('100%')
    .constraintSize({ minHeight: visualThemeStore.isPaper ? 44 : 0 })
    .justifyContent(FlexAlign.Center)
    .accessibilityGroup(true)
    .accessibilityText(this.showBottomBackToTop()
      ? (this.isAtCommentsTopForBackToPostTop() ? '回到帖子顶部' : '回到评论区顶部')
      : `查看评论，共 ${this.displayedReplyCount()} 条`)
    .clickEffect(motionConfig.clickEffect(ClickEffectLevel.MIDDLE))
    .onClick(() => {
      this.handleBottomReplyOrTopTap();
    })
  }

  /** 列表底部：加载中 / 没有更多 / 加载失败可重试 */
  @Builder
  Footer() {
    Column() {
      if (this.vm.isFetchingSortWithoutPreview) {
        PageState({ compact: true, loading: true, message: '正在切换回复…' })
      } else if (this.vm.focusedReplyPid > 0 && this.vm.errorText.length === 0) {
        PageState({ compact: true, message: '当前显示定位回复', actionLabel: '查看全部回复',
          onAction: (): void => {
            this.vm.load(this.hostContext(), this.vm.tid).then(() => {
              this.jumpToReplies();
            });
          } })
      } else {
        // moreText 让"还有下一页"在底部有常驻提示：滑到底先看到"上拉加载更多"，
        // 请求发出后原位换成"正在加载更多…"，不会整块跳出来
        ListFooter({ loading: this.vm.isLoadingMore, error: this.vm.errorText, hasMore: this.vm.hasMore,
          moreText: '上拉加载更多',
          endText: this.vm.posts.length > 0 ? '已经到底了' : '',
          onRetry: (): void => { void this.vm.loadMore(this.hostContext()); } })
      }
    }.width('100%').padding({ bottom: this.videoMode ? 0 : 88 })
  }

  @Builder
  StatusView(text: string) {
    PageState({ fillRemaining: true, message: text, loading: this.vm.loading && !this.vm.loadedOnce }).layoutWeight(1)
  }

  @Builder
  ErrorView() {
    PageState({ fillRemaining: true, title: '加载失败', message: this.vm.errorText, actionLabel: '重试',
      onAction: (): void => { void this.vm.load(this.hostContext(), this.vm.tid); } }).layoutWeight(1)
  }
}
