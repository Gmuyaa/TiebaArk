import { forumLevelStore } from '../common/appearance/ForumLevelStore';
import { themeModeStore } from '../common/appearance/ThemeModeStore';

interface LevelColorToken {
  badgeLight: string;
  badgeBase: string;
  textColor: string;
  pillBg: string;
}

const DIAMOND_W: number = 16.5;
const DIAMOND_H: number = 15.5;

/** 官方五边圆角钻石轮廓（vp 坐标，平顶宽肩收尖底）。 */
const DIAMOND_POINTS: Array<[number, number]> = [
  [4.3, 0.4], [12.2, 0.4], [13.3, 0.7],
  [15.6, 5.2], [16.1, 6.2], [15.6, 7.2],
  [9.2, 14.3], [8.25, 14.9], [7.3, 14.3],
  [0.9, 7.2], [0.4, 6.2], [0.9, 5.2],
  [3.2, 0.7]
];

/** 左上对角高光切面：从顶边中右斜切至左下腰线，贴合官方贴吧等级徽章光泽。 */
const DIAMOND_GLOSS_POINTS: Array<[number, number]> = [
  [4.3, 0.4], [10.5, 0.4], [3.6, 10.2],
  [0.9, 7.2], [0.4, 6.2], [0.9, 5.2],
  [3.2, 0.7]
];

/** 官方 4 阶吧内等级色板（浅深双态）：Lv 1-3 薄荷翡翠绿、Lv 4-9 晴空天蓝、Lv 10-15 明黄琥珀金、Lv 16-18 落日炽橙。 */
function getLevelToken(level: number, isDark: boolean): LevelColorToken {
  if (level <= 3) {
    return isDark
      ? { badgeLight: '#5EE0A8', badgeBase: '#38BA80', textColor: '#5EE0A8', pillBg: '#2B45CD90' }
      : { badgeLight: '#64DEA7', badgeBase: '#45CD90', textColor: '#24B878', pillBg: '#E7FAF1' };
  }
  if (level <= 9) {
    return isDark
      ? { badgeLight: '#78B8FF', badgeBase: '#408EF8', textColor: '#78B8FF', pillBg: '#2E4D9BFF' }
      : { badgeLight: '#70B0FF', badgeBase: '#4D9BFF', textColor: '#2B87FF', pillBg: '#E7F2FF' };
  }
  if (level <= 15) {
    return isDark
      ? { badgeLight: '#FFE047', badgeBase: '#F29D00', textColor: '#FFC642', pillBg: '#2EFFA800' }
      : { badgeLight: '#FFD81A', badgeBase: '#FFA800', textColor: '#E69200', pillBg: '#FFF7E6' };
  }
  return isDark
    ? { badgeLight: '#FFC057', badgeBase: '#F57300', textColor: '#FFA24D', pillBg: '#33FF7A00' }
    : { badgeLight: '#FFB940', badgeBase: '#FF7A00', textColor: '#F26C00', pillBg: '#FFF2E6' };
}

/** 纯代码矢量吧内等级徽章：Route A（默认）为官方五边圆角钻石 + 头衔胶囊，Route B 为极简双色微胶囊。 */
@ComponentV2
export struct ForumLevelBadge {
  @Param level: number = -1;
  @Param levelName: string = '';
  @Param onHero: boolean = false;
  @Param forceOfficial: boolean = false;
  private preference = forumLevelStore;

  private token(): LevelColorToken {
    return getLevelToken(this.level, themeModeStore.isDark);
  }

  private badgeAccessibilityText(): string {
    return this.levelName.length > 0 ? `等级 ${this.level} ${this.levelName}` : `等级 ${this.level}`;
  }

  @Builder
  DiamondBadge(token: LevelColorToken) {
    Stack({ alignContent: Alignment.Center }) {
      if (this.levelName.length > 0) {
        Polygon({ width: DIAMOND_W, height: DIAMOND_H })
          .points(DIAMOND_POINTS)
          .fill(Color.Transparent)
          .stroke(themeModeStore.isDark ? '#1A1A1E' : '#FFFFFF')
          .strokeWidth(1.5)
          .strokeLineJoin(LineJoinStyle.Round)
          .antiAlias(true)
      }
      Polygon({ width: DIAMOND_W, height: DIAMOND_H })
        .points(DIAMOND_POINTS)
        .fill(token.badgeBase)
        .antiAlias(true)
      Polygon({ width: DIAMOND_W, height: DIAMOND_H })
        .points(DIAMOND_GLOSS_POINTS)
        .fill(token.badgeLight)
        .antiAlias(true)
      Text(`${this.level}`)
        .fontSize(this.level >= 10 ? 8.5 : 9)
        .maxFontScale(1)
        .fontWeight(FontWeight.Bold)
        .fontColor('#FFFFFF')
        .fontFeature('"tnum" 1')
        .letterSpacing(this.level >= 10 ? -0.35 : 0)
        .maxLines(1)
        .margin({ bottom: 1.5 })
    }
    .width(DIAMOND_W)
    .height(DIAMOND_H)
    .flexShrink(0)
  }

  @Builder
  RouteABadge(token: LevelColorToken) {
    if (this.levelName.length > 0) {
      Stack({ alignContent: Alignment.Start }) {
        Row() {
          Text(this.levelName)
            .fontSize(10)
            .maxFontScale(1)
            .fontWeight(FontWeight.Medium)
            .fontColor(token.textColor)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .constraintSize({ maxWidth: 88 })
        }
        .height(15)
        .margin({ left: 7 })
        .padding({ left: 12, right: 6 })
        .borderRadius({ topLeft: 4, bottomLeft: 4, topRight: 5, bottomRight: 5 })
        .backgroundColor(token.pillBg)
        .alignItems(VerticalAlign.Center)

        this.DiamondBadge(token)
      }
      .height(16)
      .flexShrink(0)
    } else {
      Stack({ alignContent: Alignment.Center }) {
        this.DiamondBadge(token)
      }
      .width(DIAMOND_W)
      .height(16)
      .flexShrink(0)
    }
  }

  @Builder
  RouteBBadge(token: LevelColorToken) {
    if (this.onHero) {
      Row({ space: 4 }) {
        Text(`LV${this.level}`)
          .fontSize(11)
          .maxFontScale(1)
          .fontWeight(FontWeight.Bold)
          .fontColor('#FFFFFF')
          .fontFeature('"tnum" 1')
          .maxLines(1)
        if (this.levelName.length > 0) {
          Text(this.levelName)
            .fontSize(11)
            .maxFontScale(1)
            .fontWeight(FontWeight.Medium)
            .fontColor('#E6FFFFFF')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .constraintSize({ maxWidth: 88 })
        }
      }
      .height(18)
      .padding({ left: 6, right: 6 })
      .borderRadius(5)
      .backgroundColor('#33FFFFFF')
      .alignItems(VerticalAlign.Center)
      .flexShrink(0)
    } else {
      Row({ space: 4 }) {
        Text(`Lv.${this.level}`)
          .fontSize(10.5)
          .maxFontScale(1)
          .fontWeight(FontWeight.Bold)
          .fontColor(token.textColor)
          .fontFeature('"tnum" 1')
          .maxLines(1)
        if (this.levelName.length > 0) {
          Text(this.levelName)
            .fontSize(10.5)
            .maxFontScale(1)
            .fontWeight(FontWeight.Medium)
            .fontColor(token.textColor)
            .opacity(0.9)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .constraintSize({ maxWidth: 88 })
        }
      }
      .height(17)
      .padding({ left: 6, right: 6 })
      .borderRadius(5)
      .backgroundColor(token.pillBg)
      .alignItems(VerticalAlign.Center)
      .flexShrink(0)
    }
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
