/** 吧页底部液态玻璃导航与展开分区面板的统一色板，按深浅色与视觉主题求值。 */

import { AppTheme } from '../../theme/Theme';
import { themeModeStore } from './ThemeModeStore';
import { visualThemeStore } from './VisualThemeStore';

const NO_DOT_SHADOW: ShadowOptions = { radius: 0, color: Color.Transparent, offsetX: 0, offsetY: 0 };
const ACTIVE_DOT_SHADOW_CLASSIC: ShadowOptions = { radius: 8, color: '#CC5AC8FA', offsetX: 0, offsetY: 0 };
const ACTIVE_DOT_SHADOW_PAPER: ShadowOptions = { radius: 8, color: '#CC4E8F8A', offsetX: 0, offsetY: 0 };

export class ForumBottomNavStyle {
  static indicatorFill(): ResourceColor {
    if (visualThemeStore.isPaper) {
      return themeModeStore.isDark ? '#8C171410' : '#163F3424';
    }
    return themeModeStore.isDark ? '#94000000' : '#14000000';
  }

  static activeTabText(): ResourceColor {
    return themeModeStore.isDark ? '#FFFFFF' : AppTheme.ACCENT;
  }

  static inactiveTabText(): ResourceColor {
    return themeModeStore.isDark ? '#75FFFFFF' : AppTheme.TEXT_MAIN;
  }

  static panelBackdrop(): ResourceColor {
    if (visualThemeStore.isPaper) {
      return themeModeStore.isDark ? '#661A1712' : '#2EFBF7EE';
    }
    return themeModeStore.isDark ? '#5C0B0D12' : '#26FFFFFF';
  }

  static sortText(): ResourceColor {
    return themeModeStore.isDark ? '#E6FFFFFF' : AppTheme.TEXT_MAIN;
  }

  static sortArrow(): ResourceColor {
    return themeModeStore.isDark ? '#88FFFFFF' : AppTheme.TEXT_SUB;
  }

  static grabHandle(): ResourceColor {
    if (visualThemeStore.isPaper) {
      return themeModeStore.isDark ? '#66EFE5D0' : '#3D3F3424';
    }
    return themeModeStore.isDark ? '#66FFFFFF' : '#3D000000';
  }

  static panelHandle(): ResourceColor {
    if (visualThemeStore.isPaper) {
      return themeModeStore.isDark ? '#47EFE5D0' : '#2E3F3424';
    }
    return themeModeStore.isDark ? '#47FFFFFF' : '#2E000000';
  }

  static partitionDot(selected: boolean): ResourceColor {
    if (selected) {
      return visualThemeStore.isPaper ? '#4E8F8A' : '#5AC8FA';
    }
    if (visualThemeStore.isPaper) {
      return themeModeStore.isDark ? '#38EFE5D0' : '#303F3424';
    }
    return themeModeStore.isDark ? '#38FFFFFF' : '#30000000';
  }

  static partitionDotShadow(selected: boolean): ShadowOptions {
    if (!selected) { return NO_DOT_SHADOW; }
    return visualThemeStore.isPaper ? ACTIVE_DOT_SHADOW_PAPER : ACTIVE_DOT_SHADOW_CLASSIC;
  }

  static partitionLabel(selected: boolean): ResourceColor {
    if (selected) {
      return themeModeStore.isDark ? '#FFFFFF' : AppTheme.ACCENT;
    }
    return themeModeStore.isDark ? '#BDFFFFFF' : AppTheme.TEXT_MAIN;
  }

  static panelTitle(): ResourceColor {
    return themeModeStore.isDark ? '#F2FFFFFF' : AppTheme.TEXT_MAIN;
  }

  static panelCountText(): ResourceColor {
    return themeModeStore.isDark ? '#99FFFFFF' : AppTheme.TEXT_SUB;
  }

  static panelCountBg(): ResourceColor {
    if (visualThemeStore.isPaper) {
      return themeModeStore.isDark ? '#1AEFE5D0' : '#143F3424';
    }
    return themeModeStore.isDark ? '#1AFFFFFF' : '#12000000';
  }

  static panelSortText(selected: boolean): ResourceColor {
    if (selected) {
      return themeModeStore.isDark ? '#FFFFFF' : AppTheme.ACCENT;
    }
    return themeModeStore.isDark ? '#75FFFFFF' : AppTheme.TEXT_MUTED;
  }

  static panelSortSelectedBg(): ResourceColor {
    return themeModeStore.isDark ? ForumBottomNavStyle.indicatorFill() : AppTheme.CARD;
  }

  static panelSortTrackBg(): ResourceColor {
    return themeModeStore.isDark ? '#28000000' : AppTheme.SURFACE_MUTED;
  }

  static panelDivider(): ResourceColor {
    if (visualThemeStore.isPaper) {
      return themeModeStore.isDark ? '#16EFE5D0' : '#143F3424';
    }
    return themeModeStore.isDark ? '#16FFFFFF' : '#12000000';
  }
}
