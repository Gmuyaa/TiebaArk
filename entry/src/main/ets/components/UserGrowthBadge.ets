import {
  UserGrowthColorToken, getUserGrowthToken
} from '../common/appearance/LevelBadgeDesign';
import { themeModeStore } from '../common/appearance/ThemeModeStore';
import { visualThemeStore } from '../common/appearance/VisualThemeStore';

/**
 * 个人成长等级微标牌（仿小黑盒风格：无边框微圆角扁平实色/横向渐变底 + 纯白正体粗字「Lv x」）；
 * 吧内等级使用 ForumLevelBadge，缺失值（< 0）不展示。
 * 支持 compact（12.5vp，评论/作者行）与 regular（15.5vp，个人主页与经验条）两档尺寸。
 */
@ComponentV2
export struct UserGrowthBadge {
  @Param level: number = -1;
  /** true 时用于个人主页与经验条（15.5vp），默认 false 为行内紧凑尺寸（12.5vp）。 */
  @Param regular: boolean = false;

  private token(): UserGrowthColorToken {
    return getUserGrowthToken(this.level, themeModeStore.isDark, visualThemeStore.isPaper);
  }

  private badgeHeight(): number {
    return this.regular ? 15.5 : 12.5;
  }

  private badgeRadius(): number {
    return this.regular ? 3 : 2.5;
  }

  @Builder
  CapsuleBadge(token: UserGrowthColorToken) {
    Row() {
      Text(`Lv ${this.level}`)
        .fontSize(this.regular ? 11 : 9)
        .maxFontScale(1)
        .fontWeight(FontWeight.Bold)
        .fontColor(token.capsuleText)
        .fontFeature('"tnum" 1')
        .letterSpacing(this.regular ? 0 : -0.15)
        .maxLines(1)
    }
    .height(this.badgeHeight())
    .padding({ left: this.regular ? 4.5 : 3.5, right: this.regular ? 4.5 : 3.5 })
    .borderRadius(this.badgeRadius())
    .linearGradient({
      angle: 90,
      colors: [
        [token.capsuleBgStart, 0.0],
        [token.capsuleBgEnd, 1.0]
      ]
    })
    .alignItems(VerticalAlign.Center)
    .flexShrink(0)
  }

  build() {
    if (this.level >= 0) {
      Row() {
        this.CapsuleBadge(this.token())
      }
      .alignItems(VerticalAlign.Center)
      .flexShrink(0)
      .id('user-growth-badge')
      .accessibilityGroup(true)
      .accessibilityText(`个人等级 ${this.level}`)
    }
  }
}
