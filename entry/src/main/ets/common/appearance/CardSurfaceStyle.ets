/** 全站分组卡片与媒体区的统一表面质感参数；预分配只读对象避免高频列表复用重复分配。 */
import { themeModeStore } from './ThemeModeStore';
import { visualThemeStore } from './VisualThemeStore';
import { DetailTheme } from '../../theme/Theme';

const NO_SHADOW: ShadowOptions = { radius: 0, color: Color.Transparent, offsetX: 0, offsetY: 0 };
const CLASSIC_LIGHT_SHADOW: ShadowOptions = { radius: 12, color: '#0B000000', offsetX: 0, offsetY: 2 };
const PAPER_LIGHT_SHADOW: ShadowOptions = { radius: 12, color: '#0F3F3424', offsetX: 0, offsetY: 2 };
const SUBTLE_SHADOW_LIGHT: ShadowOptions = { radius: 4, color: '#14000000', offsetX: 0, offsetY: 1 };
const SUBTLE_SHADOW_PAPER_LIGHT: ShadowOptions = { radius: 4, color: '#163F3424', offsetX: 0, offsetY: 1 };
const SUBTLE_SHADOW_DARK: ShadowOptions = { radius: 4, color: '#30000000', offsetX: 0, offsetY: 1 };
const SHEET_SHADOW_LIGHT: ShadowOptions = { radius: 24, color: '#26000000', offsetX: 0, offsetY: 8 };
const SHEET_SHADOW_PAPER_LIGHT: ShadowOptions = { radius: 24, color: '#293F3424', offsetX: 0, offsetY: 8 };
const SHEET_SHADOW_DARK: ShadowOptions = { radius: 24, color: '#45000000', offsetX: 0, offsetY: 8 };

const MEDIA_BORDER_LIGHT: BorderOptions = { width: 0.5, color: '#12000000' };
const MEDIA_BORDER_PAPER_LIGHT: BorderOptions = { width: 0.5, color: '#163D3222' };
const MEDIA_BORDER_DARK: BorderOptions = { width: 0.5, color: '#18FFFFFF' };

const FORUM_PILL_BORDER_LIGHT: BorderOptions = { width: 0.5, color: '#1718181B' };
const FORUM_PILL_BORDER_PAPER_LIGHT: BorderOptions = { width: 0.5, color: '#1E302C24' };
const FORUM_PILL_BORDER_DARK: BorderOptions = { width: 0.5, color: '#14FFFFFF' };
const FORUM_PILL_BORDER_PAPER_DARK: BorderOptions = { width: 0.5, color: '#18EFE5D0' };

const NO_PILL_GRADIENT: LinearGradientOptions = {
  angle: 180,
  colors: [['#00000000', 0], ['#00000000', 1]]
};
const FORUM_PILL_GRADIENT_LIGHT: LinearGradientOptions = {
  angle: 180,
  colors: [['#FAFAFC', 0], ['#EFEFF3', 1]]
};
const FORUM_PILL_GRADIENT_PAPER_LIGHT: LinearGradientOptions = {
  angle: 180,
  colors: [['#F7F3EA', 0], ['#EBE4D6', 1]]
};

const FORUM_PILL_SHADOW_LIGHT: ShadowOptions = { radius: 3, color: '#0D000000', offsetX: 0, offsetY: 1 };
const FORUM_PILL_SHADOW_PAPER_LIGHT: ShadowOptions = { radius: 3, color: '#103F3424', offsetX: 0, offsetY: 1 };

const SUB_REPLY_BORDER_LIGHT: BorderOptions = { width: 0.5, color: '#1018181B' };
const SUB_REPLY_BORDER_PAPER_LIGHT: BorderOptions = { width: 0.5, color: '#182D5B5D' };
const SUB_REPLY_BORDER_DARK: BorderOptions = { width: 0.5, color: '#12FFFFFF' };
const SUB_REPLY_BORDER_PAPER_DARK: BorderOptions = { width: 0.5, color: '#1A9EC8BF' };

const AUTHOR_REPLY_PILL_GRADIENT_LIGHT: LinearGradientOptions = {
  angle: 180,
  colors: [['#F5F9FF', 0], ['#E6EFFF', 1]]
};
const AUTHOR_REPLY_PILL_GRADIENT_PAPER_LIGHT: LinearGradientOptions = {
  angle: 180,
  colors: [['#F9EEE5', 0], ['#EEDAC8', 1]]
};
const AUTHOR_REPLY_PILL_BORDER_LIGHT: BorderOptions = { width: 0.5, color: '#2B2965DB' };
const AUTHOR_REPLY_PILL_BORDER_PAPER_LIGHT: BorderOptions = { width: 0.5, color: '#2997462F' };
const AUTHOR_REPLY_PILL_BORDER_DARK: BorderOptions = { width: 0.5, color: '#306EA4FF' };
const AUTHOR_REPLY_PILL_BORDER_PAPER_DARK: BorderOptions = { width: 0.5, color: '#2EE8B699' };
const AUTHOR_REPLY_PILL_SHADOW_LIGHT: ShadowOptions = { radius: 2, color: '#0A2965DB', offsetX: 0, offsetY: 0.5 };
const AUTHOR_REPLY_PILL_SHADOW_PAPER_LIGHT: ShadowOptions = { radius: 2, color: '#0C97462F', offsetX: 0, offsetY: 0.5 };

const AUTHOR_LIKE_PILL_GRADIENT_LIGHT: LinearGradientOptions = {
  angle: 180,
  colors: [['#FFF5F6', 0], ['#FDE6E9', 1]]
};
const AUTHOR_LIKE_PILL_GRADIENT_PAPER_LIGHT: LinearGradientOptions = {
  angle: 180,
  colors: [['#F7EAE0', 0], ['#EDD5C4', 1]]
};
const AUTHOR_LIKE_PILL_BORDER_LIGHT: BorderOptions = { width: 0.5, color: '#29E5484D' };
const AUTHOR_LIKE_PILL_BORDER_PAPER_LIGHT: BorderOptions = { width: 0.5, color: '#29974B35' };
const AUTHOR_LIKE_PILL_BORDER_DARK: BorderOptions = { width: 0.5, color: '#2EFF6B7A' };
const AUTHOR_LIKE_PILL_BORDER_PAPER_DARK: BorderOptions = { width: 0.5, color: '#2EE1AE90' };
const AUTHOR_LIKE_PILL_SHADOW_LIGHT: ShadowOptions = { radius: 2, color: '#0AE5484D', offsetX: 0, offsetY: 0.5 };
const AUTHOR_LIKE_PILL_SHADOW_PAPER_LIGHT: ShadowOptions = { radius: 2, color: '#0C974B35', offsetX: 0, offsetY: 0.5 };

export class CardSurfaceStyle {
  static readonly MEDIA_BADGE_BG: string = '#99141416';
  static readonly MEDIA_BADGE_BORDER: BorderOptions = { width: 0.5, color: '#24FFFFFF' };
  static readonly MEDIA_BADGE_RADIUS: number = 6;
  static readonly MEDIA_BADGE_SMALL_RADIUS: number = 5;
  static readonly IMAGE_FADE_DURATION: number = 160;

  static cardShadow(elevated: boolean): ShadowOptions {
    if (!elevated || themeModeStore.isDark) {
      return NO_SHADOW;
    }
    return visualThemeStore.isPaper ? PAPER_LIGHT_SHADOW : CLASSIC_LIGHT_SHADOW;
  }

  static mediaBorder(): BorderOptions {
    if (themeModeStore.isDark) {
      return MEDIA_BORDER_DARK;
    }
    return visualThemeStore.isPaper ? MEDIA_BORDER_PAPER_LIGHT : MEDIA_BORDER_LIGHT;
  }

  static forumPillBg(): ResourceColor {
    if (visualThemeStore.isPaper) {
      return themeModeStore.isDark ? '#18EFE5D0' : '#F1ECE1';
    }
    return themeModeStore.isDark ? '#12FFFFFF' : '#F4F4F7';
  }

  static forumPillGradient(): LinearGradientOptions {
    if (themeModeStore.isDark) {
      return NO_PILL_GRADIENT;
    }
    return visualThemeStore.isPaper ? FORUM_PILL_GRADIENT_PAPER_LIGHT : FORUM_PILL_GRADIENT_LIGHT;
  }

  static forumPillShadow(): ShadowOptions {
    if (themeModeStore.isDark) {
      return NO_SHADOW;
    }
    return visualThemeStore.isPaper ? FORUM_PILL_SHADOW_PAPER_LIGHT : FORUM_PILL_SHADOW_LIGHT;
  }

  static forumPillBorder(): BorderOptions {
    if (visualThemeStore.isPaper) {
      return themeModeStore.isDark ? FORUM_PILL_BORDER_PAPER_DARK : FORUM_PILL_BORDER_PAPER_LIGHT;
    }
    return themeModeStore.isDark ? FORUM_PILL_BORDER_DARK : FORUM_PILL_BORDER_LIGHT;
  }

  static subReplyBorder(): BorderOptions {
    if (visualThemeStore.isPaper) {
      return themeModeStore.isDark ? SUB_REPLY_BORDER_PAPER_DARK : SUB_REPLY_BORDER_PAPER_LIGHT;
    }
    return themeModeStore.isDark ? SUB_REPLY_BORDER_DARK : SUB_REPLY_BORDER_LIGHT;
  }

  static subReplyEntryColor(): ResourceColor {
    if (visualThemeStore.isPaper) {
      return DetailTheme.ACCENT;
    }
    return themeModeStore.isDark ? '#6EA4FF' : '#2965DB';
  }

  static authorReplyPillGradient(): LinearGradientOptions {
    if (themeModeStore.isDark) {
      return NO_PILL_GRADIENT;
    }
    return visualThemeStore.isPaper ? AUTHOR_REPLY_PILL_GRADIENT_PAPER_LIGHT : AUTHOR_REPLY_PILL_GRADIENT_LIGHT;
  }

  static authorReplyPillBorder(): BorderOptions {
    if (visualThemeStore.isPaper) {
      return themeModeStore.isDark ? AUTHOR_REPLY_PILL_BORDER_PAPER_DARK : AUTHOR_REPLY_PILL_BORDER_PAPER_LIGHT;
    }
    return themeModeStore.isDark ? AUTHOR_REPLY_PILL_BORDER_DARK : AUTHOR_REPLY_PILL_BORDER_LIGHT;
  }

  static authorReplyPillShadow(): ShadowOptions {
    if (themeModeStore.isDark) {
      return NO_SHADOW;
    }
    return visualThemeStore.isPaper ? AUTHOR_REPLY_PILL_SHADOW_PAPER_LIGHT : AUTHOR_REPLY_PILL_SHADOW_LIGHT;
  }

  static authorLikePillGradient(): LinearGradientOptions {
    if (themeModeStore.isDark) {
      return NO_PILL_GRADIENT;
    }
    return visualThemeStore.isPaper ? AUTHOR_LIKE_PILL_GRADIENT_PAPER_LIGHT : AUTHOR_LIKE_PILL_GRADIENT_LIGHT;
  }

  static authorLikePillBorder(): BorderOptions {
    if (visualThemeStore.isPaper) {
      return themeModeStore.isDark ? AUTHOR_LIKE_PILL_BORDER_PAPER_DARK : AUTHOR_LIKE_PILL_BORDER_PAPER_LIGHT;
    }
    return themeModeStore.isDark ? AUTHOR_LIKE_PILL_BORDER_DARK : AUTHOR_LIKE_PILL_BORDER_LIGHT;
  }

  static authorLikePillShadow(): ShadowOptions {
    if (themeModeStore.isDark) {
      return NO_SHADOW;
    }
    return visualThemeStore.isPaper ? AUTHOR_LIKE_PILL_SHADOW_PAPER_LIGHT : AUTHOR_LIKE_PILL_SHADOW_LIGHT;
  }

  static compactCoverSeamColor(): ResourceColor {
    return themeModeStore.isDark ? '#14FFFFFF' : '#0E000000';
  }

  /** 分段滑块等小型凸起控件的轻量投影；暗色下可按需保留微弱层次或关闭。 */
  static subtleShadow(showInDark: boolean = false): ShadowOptions {
    if (themeModeStore.isDark) {
      return showInDark ? SUBTLE_SHADOW_DARK : NO_SHADOW;
    }
    return visualThemeStore.isPaper ? SUBTLE_SHADOW_PAPER_LIGHT : SUBTLE_SHADOW_LIGHT;
  }

  /** 浮层对话框与弹板的统一抬升投影。 */
  static elevatedSheetShadow(): ShadowOptions {
    if (themeModeStore.isDark) {
      return SHEET_SHADOW_DARK;
    }
    return visualThemeStore.isPaper ? SHEET_SHADOW_PAPER_LIGHT : SHEET_SHADOW_LIGHT;
  }

  /** 悬浮分段胶囊在 HDS 降级路径的半透明底色、描边与选中滑块色，随经典/纸境和深浅模式联动。 */
  static floatingCapsuleBg(): ResourceColor {
    if (visualThemeStore.isPaper) {
      return themeModeStore.isDark ? '#CC231E18' : '#E6FBF7EE';
    }
    return themeModeStore.isDark ? '#CC1C1E24' : '#D9FFFFFF';
  }

  static floatingCapsuleBorder(): ResourceColor {
    if (visualThemeStore.isPaper) {
      return themeModeStore.isDark ? '#28EFE5D0' : '#1E3F3424';
    }
    return themeModeStore.isDark ? '#28FFFFFF' : '#1A000000';
  }

  static floatingCapsuleThumb(): ResourceColor {
    if (visualThemeStore.isPaper) {
      return themeModeStore.isDark ? '#2EEFE5D0' : '#163F3424';
    }
    return themeModeStore.isDark ? '#33FFFFFF' : '#14000000';
  }

  /** 引用/楼中楼嵌套块的背景色，避免冷灰在纸境暖宣下发青。 */
  static quoteSurfaceBg(): ResourceColor {
    if (visualThemeStore.isPaper) {
      return themeModeStore.isDark ? '#14EFE5D0' : '#F3EDE1';
    }
    return themeModeStore.isDark ? '#1E2128' : '#F4F5F7';
  }
}
