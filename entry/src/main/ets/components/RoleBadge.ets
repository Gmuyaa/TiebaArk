import {
  ROLE_BADGE_FONT_SIZE_VP, ROLE_BADGE_HEIGHT_VP, ROLE_BADGE_HORIZONTAL_PADDING_VP,
  ROLE_BADGE_RADIUS_VP, RoleBadgeColorToken, RoleBadgeKind,
  getRoleBadgeToken, resolveBawuRoleKind
} from '../common/appearance/RoleBadgeDesign';
import { themeModeStore } from '../common/appearance/ThemeModeStore';
import { visualThemeStore } from '../common/appearance/VisualThemeStore';

/**
 * 统一角色标签组件（「楼主、吧主、小吧、吧务」）：
 * - 统一 14vp 高度、4vp 圆角、9vp 字号（`maxFontScale(1)`），纯文字无图标，与 `ForumLevelBadge` 严格齐平。
 * - 四大核心角色统一无边框实底渐变白字：「楼主」钴蓝/石青、「吧主」绯红/朱砂、「小吧」靛紫/青金、「吧务」青碧/松绿。
 */
@ComponentV2
export struct RoleBadge {
  @Param kind: RoleBadgeKind = RoleBadgeKind.NONE;
  /** 可选自定义文案（如吧成员页的「语音小编」「贴吧助手」）；留空则使用角色默认文案。 */
  @Param label: string = '';

  private token(): RoleBadgeColorToken {
    return getRoleBadgeToken(this.kind, themeModeStore.isDark, visualThemeStore.isPaper);
  }

  private resolvedLabel(token: RoleBadgeColorToken): string {
    const custom: string = this.label.trim();
    return custom.length > 0 ? custom : token.label;
  }

  @Builder
  BadgeBody(token: RoleBadgeColorToken) {
    Row() {
      Text(this.resolvedLabel(token))
        .fontSize(ROLE_BADGE_FONT_SIZE_VP)
        .maxFontScale(1)
        .fontWeight(FontWeight.Bold)
        .fontColor(token.textColor)
        .letterSpacing(0.15)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .constraintSize({ maxWidth: 68 })
    }
    .height(ROLE_BADGE_HEIGHT_VP)
    .padding({ left: ROLE_BADGE_HORIZONTAL_PADDING_VP, right: ROLE_BADGE_HORIZONTAL_PADDING_VP })
    .borderRadius(ROLE_BADGE_RADIUS_VP)
    .linearGradient({
      angle: 90,
      colors: [
        [token.bgStart, 0.0],
        [token.bgEnd, 1.0]
      ]
    })
    .alignItems(VerticalAlign.Center)
    .flexShrink(0)
  }

  build() {
    if (this.kind !== RoleBadgeKind.NONE) {
      Row() {
        this.BadgeBody(this.token())
      }
      .alignItems(VerticalAlign.Center)
      .flexShrink(0)
      .id('role-badge')
      .accessibilityGroup(true)
      .accessibilityText(this.resolvedLabel(this.token()))
    }
  }
}

/** 帖子详情与评论区共用的吧务身份徽章：自动区分「吧主 / 小吧 / 吧务」。 */
@ComponentV2
export struct UserBawuBadge {
  @Param isBawu: boolean = false;
  @Param bawuType: string = '';
  @Param bawuTitle: string = '';

  private resolvedKind(): RoleBadgeKind {
    return resolveBawuRoleKind(this.isBawu, this.bawuType, this.bawuTitle);
  }

  build() {
    if (this.resolvedKind() !== RoleBadgeKind.NONE) {
      RoleBadge({ kind: this.resolvedKind() })
    }
  }
}
