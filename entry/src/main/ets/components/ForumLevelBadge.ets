import { PathShape } from '@kit.ArkUI';
import { forumLevelStore } from '../common/appearance/ForumLevelStore';
import {
  ForumLevelColorToken, buildForumDiamondFacetPath, buildForumDiamondPath,
  buildForumDiamondRimPath, buildForumMiniDiamondPath,
  getForumLevelToken
} from '../common/appearance/LevelBadgeDesign';
import { themeModeStore } from '../common/appearance/ThemeModeStore';
import { visualThemeStore } from '../common/appearance/VisualThemeStore';

const DIAMOND_W: number = 15.8;
const DIAMOND_H: number = 14;
const BADGE_H: number = 14;
const MINI_DIAMOND_SIZE: number = 5.4;

/**
 * 纯代码矢量吧内等级徽章：
 * - 经典态（Route A，默认）：贴合贴吧官方的宽肩五边圆角渐变钻石 + 轻透左上晶面反光 + 无边框浅底齐高头衔胶囊（14vp）。
 * - 简约态（Route B）：微菱钻标志 + 柔和浅底胶囊（统一 14vp 行高）。
 */
@ComponentV2
export struct ForumLevelBadge {
  @Param level: number = -1;
  @Param levelName: string = '';
  @Param onHero: boolean = false;
  @Param forceOfficial: boolean = false;
  private preference = forumLevelStore;

  private token(): ForumLevelColorToken {
    return getForumLevelToken(this.level, themeModeStore.isDark, visualThemeStore.isPaper);
  }

  private badgeAccessibilityText(): string {
    return this.levelName.length > 0 ? `等级 ${this.level} ${this.levelName}` : `等级 ${this.level}`;
  }

  private diamondWidthPx(): number {
    return this.getUIContext().vp2px(DIAMOND_W);
  }

  private diamondHeightPx(): number {
    return this.getUIContext().vp2px(DIAMOND_H);
  }

  private diamondCommands(): string {
    return buildForumDiamondPath(this.diamondWidthPx(), this.diamondHeightPx());
  }

  private diamondFacetCommands(): string {
    return buildForumDiamondFacetPath(this.diamondWidthPx(), this.diamondHeightPx());
  }

  private diamondClipShape(): PathShape {
    return new PathShape({ commands: this.diamondCommands() });
  }

  private miniDiamondCommands(): string {
    return buildForumMiniDiamondPath(this.getUIContext().vp2px(MINI_DIAMOND_SIZE));
  }

  @Builder
  DiamondBadge(token: ForumLevelColorToken) {
    Stack({ alignContent: Alignment.Center }) {
      // 连续三停点线性渐变宝石本体 + 顶冠柔光 + 官方标志性轻透左上晶面反光
      Stack() {
        Row()
          .width(DIAMOND_W)
          .height(DIAMOND_H)
          .linearGradient({
            angle: 145,
            colors: [
              [token.badgeLight, 0.0],
              [token.badgeBase, 0.5],
              [token.badgeDeep, 1.0]
            ]
          })
        Row()
          .width(DIAMOND_W)
          .height(DIAMOND_H)
          .linearGradient({
            angle: 165,
            colors: [
              ['#38FFFFFF', 0.0],
              ['#10FFFFFF', 0.38],
              ['#00FFFFFF', 0.65]
            ]
          })
        Path()
          .commands(this.diamondFacetCommands())
          .width(DIAMOND_W)
          .height(DIAMOND_H)
          .fill('#22FFFFFF')
          .stroke(Color.Transparent)
          .strokeWidth(0)
          .antiAlias(true)
      }
      .width(DIAMOND_W)
      .height(DIAMOND_H)
      .clipShape(this.diamondClipShape())
      // 顶部微高光内缘（Lv.16-18 顶阶叠加更显著的暖金顶光）
      Path()
        .commands(buildForumDiamondRimPath(this.diamondWidthPx(), this.diamondHeightPx()))
        .width(DIAMOND_W)
        .height(DIAMOND_H)
        .fill(Color.Transparent)
        .stroke(token.badgeRim)
        .strokeWidth(token.isTopTier ? 0.8 : 0.55)
        .strokeLineCap(LineCapStyle.Round)
        .strokeLineJoin(LineJoinStyle.Round)
        .antiAlias(true)

      Text(`${this.level}`)
        .fontSize(this.level >= 10 ? 7.8 : 8.4)
        .maxFontScale(1)
        .fontWeight(FontWeight.Bold)
        .fontColor(token.numeralColor)
        .fontFeature('"tnum" 1')
        .letterSpacing(this.level >= 10 ? -0.3 : 0)
        .maxLines(1)
        .margin({ bottom: 0.9 })
    }
    .width(DIAMOND_W)
    .height(DIAMOND_H)
    .flexShrink(0)
  }

  @Builder
  RouteABadge(token: ForumLevelColorToken) {
    if (this.levelName.length > 0) {
      Stack({ alignContent: Alignment.Start }) {
        Row() {
          Text(this.levelName)
            .fontSize(9)
            .maxFontScale(1)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.onHero ? token.heroTextColor : token.textColor)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .constraintSize({ maxWidth: 80 })
        }
        .height(BADGE_H)
        .margin({ left: 8.5 })
        .padding({ left: 9.5, right: 5.5 })
        .borderRadius({ topLeft: 0, bottomLeft: 0, topRight: 4, bottomRight: 4 })
        .backgroundColor(this.onHero ? token.heroPillBg : token.pillBg)
        .border({ width: this.onHero ? 0.5 : 0, color: token.heroPillBorder })
        .alignItems(VerticalAlign.Center)

        this.DiamondBadge(token)
      }
      .height(BADGE_H)
      .flexShrink(0)
    } else {
      Stack({ alignContent: Alignment.Center }) {
        this.DiamondBadge(token)
      }
      .width(DIAMOND_W)
      .height(BADGE_H)
      .flexShrink(0)
    }
  }

  @Builder
  RouteBBadge(token: ForumLevelColorToken) {
    Row({ space: 3.2 }) {
      Path()
        .commands(this.miniDiamondCommands())
        .width(MINI_DIAMOND_SIZE)
        .height(MINI_DIAMOND_SIZE)
        .fill(this.onHero ? token.heroMiniGem : token.badgeBase)
        .stroke(Color.Transparent)
        .strokeWidth(0)
        .antiAlias(true)
        .flexShrink(0)

      Text(`Lv.${this.level}`)
        .fontSize(9)
        .maxFontScale(1)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.onHero ? '#FFFFFF' : token.textColor)
        .fontFeature('"tnum" 1')
        .letterSpacing(-0.1)
        .maxLines(1)

      if (this.levelName.length > 0) {
        Text(this.levelName)
          .fontSize(9)
          .maxFontScale(1)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.onHero ? token.heroTextColor : token.textColor)
          .opacity(this.onHero ? 0.94 : 0.88)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .constraintSize({ maxWidth: 80 })
      }
    }
    .height(BADGE_H)
    .padding({ left: 4.5, right: 5 })
    .borderRadius(4)
    .backgroundColor(this.onHero ? token.heroPillBg : token.pillBg)
    .border({ width: this.onHero ? 0.5 : 0, color: token.heroPillBorder })
    .alignItems(VerticalAlign.Center)
    .flexShrink(0)
  }

  build() {
    Row() {
      if ((this.forceOfficial || this.preference.style === 1) && this.level >= 1) {
        this.RouteABadge(this.token())
      } else {
        this.RouteBBadge(this.token())
      }
    }
    .alignItems(VerticalAlign.Center)
    .flexShrink(0)
    .id('forum-level-badge')
    .accessibilityGroup(true)
    .accessibilityText(this.badgeAccessibilityText())
  }
}
