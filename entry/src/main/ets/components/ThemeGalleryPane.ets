/** 设置 → 外观 → 主题：入口微缩预览行与专属大卡片画廊主题页。 */
import { common } from '@kit.AbilityKit';
import { haptics } from '../common/appearance/Haptics';
import { motionConfig } from '../common/appearance/MotionPolicy';
import { SettingsLayout } from '../common/appearance/SettingsLayout';
import {
  ALL_VISUAL_THEMES, VisualTheme, visualThemeFeatureNote, visualThemeLabel, visualThemeSubtitle
} from '../common/appearance/VisualTheme';
import { visualThemeStore } from '../common/appearance/VisualThemeStore';
import { windowBreakpoint } from '../common/appearance/WindowBreakpointStore';
import { AppTheme } from '../theme/Theme';
import { SettingsFooter } from './SettingsComponents';

interface ThemePreviewPalette {
  bg: Resource;
  card: Resource;
  surfaceMuted: Resource;
  divider: Resource;
  textMain: Resource;
  textSub: Resource;
  textMuted: Resource;
  accent: Resource;
  accentLight: Resource;
  onAccent: Resource;
  emphasis: Resource;
  emphasisLight: Resource;
  detailAccent: Resource;
  detailAccentBg: Resource;
  navSelected: Resource;
  navText: Resource;
}

function previewPaletteOf(theme: VisualTheme): ThemePreviewPalette {
  if (theme === VisualTheme.PAPER) {
    return {
      bg: $r('app.color.paper_app_bg'),
      card: $r('app.color.paper_app_card'),
      surfaceMuted: $r('app.color.paper_app_surface_muted'),
      divider: $r('app.color.paper_app_divider'),
      textMain: $r('app.color.paper_app_text_main'),
      textSub: $r('app.color.paper_app_text_sub'),
      textMuted: $r('app.color.paper_app_text_muted'),
      accent: $r('app.color.paper_app_accent'),
      accentLight: $r('app.color.paper_app_accent_light'),
      onAccent: $r('app.color.paper_on_accent'),
      emphasis: $r('app.color.paper_emphasis'),
      emphasisLight: $r('app.color.paper_emphasis_light'),
      detailAccent: $r('app.color.paper_gold'),
      detailAccentBg: $r('app.color.paper_gold_light'),
      navSelected: $r('app.color.paper_nav_selected'),
      navText: $r('app.color.paper_nav_text')
    };
  }
  return {
    bg: $r('app.color.app_bg'),
    card: $r('app.color.app_card'),
    surfaceMuted: $r('app.color.app_surface_muted'),
    divider: $r('app.color.app_divider'),
    textMain: $r('app.color.app_text_main'),
    textSub: $r('app.color.app_text_sub'),
    textMuted: $r('app.color.app_text_muted'),
    accent: $r('app.color.app_accent'),
    accentLight: $r('app.color.app_accent_light'),
    onAccent: $r('app.color.theme_classic_on_accent'),
    emphasis: $r('app.color.app_emphasis'),
    emphasisLight: $r('app.color.app_emphasis_light'),
    detailAccent: $r('app.color.detail_accent'),
    detailAccentBg: $r('app.color.detail_accent_background'),
    navSelected: $r('app.color.app_accent'),
    navText: $r('app.color.app_nav_text')
  };
}

/** 外观页入口行左侧的微缩主题预览缩略图（48×36vp，实时跟随当前深浅色）。 */
@ComponentV2
struct ThemeEntryThumbnail {
  @Param theme: VisualTheme = VisualTheme.CLASSIC;

  build() {
    Column({ space: 4 }) {
      Row({ space: 3 }) {
        Row()
          .width(12)
          .height(3.5)
          .borderRadius(2)
          .backgroundColor(previewPaletteOf(this.theme).navSelected)
        Row()
          .width(8)
          .height(3.5)
          .borderRadius(2)
          .backgroundColor(previewPaletteOf(this.theme).textMuted)
          .opacity(0.45)
        Blank()
        Row()
          .width(5)
          .height(5)
          .borderRadius(2.5)
          .backgroundColor(previewPaletteOf(this.theme).emphasis)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Column({ space: 3 }) {
        Row()
          .width('86%')
          .height(3.5)
          .borderRadius(2)
          .backgroundColor(previewPaletteOf(this.theme).textMain)
          .opacity(0.78)
        Row({ space: 3 }) {
          Row()
            .width(12)
            .height(3)
            .borderRadius(1.5)
            .backgroundColor(previewPaletteOf(this.theme).detailAccent)
            .opacity(0.85)
          Row()
            .width(10)
            .height(3)
            .borderRadius(1.5)
            .backgroundColor(previewPaletteOf(this.theme).textSub)
            .opacity(0.35)
        }
      }
      .width('100%')
      .padding({ left: 4, right: 4, top: 4, bottom: 4 })
      .borderRadius(this.theme === VisualTheme.PAPER ? 4 : 6)
      .backgroundColor(previewPaletteOf(this.theme).card)
      .alignItems(HorizontalAlign.Start)
    }
    .width(48)
    .height(36)
    .padding(5)
    .borderRadius(10)
    .backgroundColor(previewPaletteOf(this.theme).bg)
    .border({ width: 0.5, color: AppTheme.DIVIDER })
    .justifyContent(FlexAlign.SpaceBetween)
  }
}

/** 外观页主题入口行：左侧当前主题微缩预览，中间标题与风格简介，右侧当前主题名与箭头。 */
@ComponentV2
export struct SettingsThemeEntryRow {
  @Event onTap: () => void = (): void => {};

  build() {
    Row({ space: 12 }) {
      ThemeEntryThumbnail({ theme: visualThemeStore.theme })

      Column({ space: 3 }) {
        Text('主题')
          .fontSize(SettingsLayout.LABEL_SIZE)
          .fontWeight(FontWeight.Medium)
          .fontColor(AppTheme.TEXT_MAIN)
          .maxLines(1)
        Text(visualThemeSubtitle(visualThemeStore.theme))
          .fontSize(SettingsLayout.SUB_SIZE)
          .fontColor(AppTheme.NOTE_TEXT)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Row({ space: 6 }) {
        Text(visualThemeLabel(visualThemeStore.theme))
          .fontSize(SettingsLayout.VALUE_SIZE)
          .fontColor(AppTheme.VALUE_TEXT)
          .maxLines(1)
        SymbolGlyph($r('sys.symbol.chevron_right'))
          .fontSize(14)
          .maxFontScale(1)
          .fontColor([AppTheme.CHEVRON_TINT])
      }
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .constraintSize({ minHeight: 64 })
    .padding({
      left: SettingsLayout.ROW_PAD_L,
      right: SettingsLayout.ROW_PAD_R,
      top: 12,
      bottom: 12
    })
    .alignItems(VerticalAlign.Center)
    .clickEffect(motionConfig.clickEffect(ClickEffectLevel.LIGHT))
    .accessibilityGroup(true)
    .accessibilityText(`主题，当前${visualThemeLabel(visualThemeStore.theme)}`)
    .id('settings-appearance-theme-entry')
    .onClick((): void => {
      this.onTap();
    })
  }
}

/** 单套主题的微缩界面展陈舞台（高保真还原该主题底色、版式、层级与语义点缀）。 */
@ComponentV2
struct ThemeGalleryStage {
  @Param theme: VisualTheme = VisualTheme.CLASSIC;

  private isPaper(): boolean {
    return this.theme === VisualTheme.PAPER;
  }

  build() {
    Stack({ alignContent: Alignment.BottomEnd }) {
      Column({ space: 0 }) {
        // 顶部微缩导航栏
        Row({ space: 10 }) {
          if (this.isPaper()) {
            Column({ space: 2 }) {
              Text('推荐')
                .fontSize(12)
                .fontWeight(FontWeight.Bold)
                .fontColor(previewPaletteOf(this.theme).navSelected)
              Row()
                .width(14)
                .height(2)
                .borderRadius(1)
                .backgroundColor(previewPaletteOf(this.theme).navSelected)
            }
            .alignItems(HorizontalAlign.Center)

            Text('关注')
              .fontSize(11)
              .fontColor(previewPaletteOf(this.theme).textMuted)
              .padding({ bottom: 4 })
          } else {
            Text('推荐')
              .fontSize(12)
              .fontWeight(FontWeight.Bold)
              .fontColor(previewPaletteOf(this.theme).navSelected)
              .padding({ left: 8, right: 8, top: 3, bottom: 3 })
              .borderRadius(10)
              .backgroundColor(previewPaletteOf(this.theme).card)

            Text('关注')
              .fontSize(11)
              .fontColor(previewPaletteOf(this.theme).navText)
          }

          Blank()

          Row() {
            SymbolGlyph($r('sys.symbol.magnifyingglass'))
              .fontSize(11)
              .maxFontScale(1)
              .fontColor([previewPaletteOf(this.theme).textSub])
          }
          .width(22)
          .height(22)
          .borderRadius(11)
          .backgroundColor(previewPaletteOf(this.theme).card)
          .border({ width: 0.5, color: previewPaletteOf(this.theme).divider })
          .justifyContent(FlexAlign.Center)
          .alignItems(VerticalAlign.Center)
        }
        .width('100%')
        .padding({ left: 12, right: 12, top: 10, bottom: 8 })
        .alignItems(VerticalAlign.Center)

        if (this.isPaper()) {
          Divider()
            .color(previewPaletteOf(this.theme).divider)
            .strokeWidth(0.5)
        }

        // 微缩帖子卡片（默认呈圆角卡片，纸境呈通栏连排）
        Column({ space: 7 }) {
          Row({ space: 7 }) {
            Row()
              .width(18)
              .height(18)
              .borderRadius(9)
              .backgroundColor(previewPaletteOf(this.theme).accentLight)
            Row()
              .width(46)
              .height(7)
              .borderRadius(3.5)
              .backgroundColor(previewPaletteOf(this.theme).textMain)
              .opacity(0.62)
            Text('楼主')
              .fontSize(8.5)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.isPaper() ? '#FFFDF9' : '#FFFFFF')
              .padding({ left: 4.5, right: 4.5, top: 1.5, bottom: 1.5 })
              .borderRadius(3.5)
              .backgroundColor(this.isPaper() ? '#356D70' : '#3B7BF2')
            Blank()
            Row()
              .width(24)
              .height(6)
              .borderRadius(3)
              .backgroundColor(previewPaletteOf(this.theme).textMuted)
              .opacity(0.32)
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)

          Row()
            .width('82%')
            .height(9)
            .borderRadius(4.5)
            .backgroundColor(previewPaletteOf(this.theme).textMain)
            .opacity(0.84)

          Row()
            .width('94%')
            .height(6.5)
            .borderRadius(3.25)
            .backgroundColor(previewPaletteOf(this.theme).textSub)
            .opacity(0.36)

          Row({ space: 10 }) {
            Text(this.isPaper() ? '敦煌壁画吧' : '# 贴吧Ark')
              .fontSize(9.5)
              .fontWeight(FontWeight.Medium)
              .fontColor(previewPaletteOf(this.theme).detailAccent)
              .padding({ left: 6, right: 6, top: 2, bottom: 2 })
              .borderRadius(6)
              .backgroundColor(previewPaletteOf(this.theme).detailAccentBg)

            Blank()

            Row({ space: 3 }) {
              SymbolGlyph($r('sys.symbol.message'))
                .fontSize(10.5)
                .maxFontScale(1)
                .fontColor([previewPaletteOf(this.theme).textMuted])
              Text('28')
                .fontSize(9.5)
                .fontColor(previewPaletteOf(this.theme).textMuted)
            }
            .alignItems(VerticalAlign.Center)

            Row({ space: 3 }) {
              SymbolGlyph($r('sys.symbol.hand_thumbsup_fill'))
                .fontSize(10.5)
                .maxFontScale(1)
                .fontColor([previewPaletteOf(this.theme).emphasis])
              Text('128')
                .fontSize(9.5)
                .fontWeight(FontWeight.Medium)
                .fontColor(previewPaletteOf(this.theme).emphasis)
            }
            .alignItems(VerticalAlign.Center)
          }
          .width('100%')
          .padding({ top: 2 })
          .alignItems(VerticalAlign.Center)
        }
        .width('100%')
        .padding({ left: 11, right: 11, top: 10, bottom: 10 })
        .margin(this.isPaper() ? 0 : { left: 10, right: 10 })
        .borderRadius(this.isPaper() ? 0 : 12)
        .backgroundColor(previewPaletteOf(this.theme).card)
        .border(this.isPaper()
          ? { width: { bottom: 0.5 }, color: previewPaletteOf(this.theme).divider }
          : { width: 0 })
        .alignItems(HorizontalAlign.Start)

        // 次级卡片露头，增强画布分层感
        Row({ space: 8 }) {
          Row()
            .width('52%')
            .height(7)
            .borderRadius(3.5)
            .backgroundColor(previewPaletteOf(this.theme).textMain)
            .opacity(0.24)
          Blank()
          Row()
            .width(30)
            .height(7)
            .borderRadius(3.5)
            .backgroundColor(previewPaletteOf(this.theme).surfaceMuted)
        }
        .width('100%')
        .padding({ left: 11, right: 11, top: 9, bottom: 9 })
        .margin(this.isPaper() ? 0 : { left: 10, right: 10, top: 7 })
        .borderRadius(this.isPaper() ? 0 : 11)
        .backgroundColor(previewPaletteOf(this.theme).card)
        .alignItems(VerticalAlign.Center)
      }
      .width('100%')
      .height('100%')
      .alignItems(HorizontalAlign.Start)

      // 右下角微缩发帖浮钮（直观呈现主强调反色 / 纸境石青）
      Row() {
        SymbolGlyph($r('sys.symbol.plus'))
          .fontSize(12)
          .maxFontScale(1)
          .fontWeight(FontWeight.Bold)
          .fontColor([previewPaletteOf(this.theme).onAccent])
      }
      .width(26)
      .height(26)
      .borderRadius(13)
      .backgroundColor(previewPaletteOf(this.theme).accent)
      .shadow({ radius: 6, color: '#24000000', offsetX: 0, offsetY: 2 })
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)
      .margin({ right: 12, bottom: 10 })
    }
    .width('100%')
    .height(158)
    .clip(true)
    .borderRadius(14)
    .backgroundColor(previewPaletteOf(this.theme).bg)
    .border({ width: 0.5, color: previewPaletteOf(this.theme).divider })
  }
}

/** 专属主题页单张大卡片。 */
@ComponentV2
struct ThemeGalleryCard {
  @Param theme: VisualTheme = VisualTheme.CLASSIC;
  @Event onSelect: (theme: VisualTheme) => void = (_theme: VisualTheme): void => {};

  private selected(): boolean {
    return visualThemeStore.theme === this.theme;
  }

  private swatchDots(): Resource[] {
    const p: ThemePreviewPalette = previewPaletteOf(this.theme);
    return [p.bg, p.card, p.accent, p.emphasis, p.detailAccent];
  }

  build() {
    Column({ space: 12 }) {
      ThemeGalleryStage({ theme: this.theme })

      Row({ space: 10 }) {
        Column({ space: 4 }) {
          Row({ space: 8 }) {
            Text(visualThemeLabel(this.theme))
              .fontSize(17)
              .fontWeight(FontWeight.Bold)
              .fontColor(AppTheme.TEXT_MAIN)
              .maxLines(1)
            Text(visualThemeFeatureNote(this.theme))
              .fontSize(11)
              .fontColor(AppTheme.TEXT_MUTED)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)

          Text(visualThemeSubtitle(this.theme))
            .fontSize(13)
            .fontColor(AppTheme.NOTE_TEXT)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })

          Row({ space: 6 }) {
            ForEach(this.swatchDots(), (swatch: Resource, idx: number) => {
              Row()
                .width(12)
                .height(12)
                .borderRadius(6)
                .backgroundColor(swatch)
                .border({ width: 0.5, color: AppTheme.DIVIDER })
            }, (_swatch: Resource, idx: number) => `theme_${this.theme}_dot_${idx}`)
          }
          .padding({ top: 3 })
          .alignItems(VerticalAlign.Center)
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        if (this.selected()) {
          Row({ space: 4 }) {
            SymbolGlyph($r('sys.symbol.checkmark'))
              .fontSize(12)
              .maxFontScale(1)
              .fontWeight(FontWeight.Bold)
              .fontColor([AppTheme.ON_ACCENT])
            Text('使用中')
              .fontSize(12.5)
              .fontWeight(FontWeight.Medium)
              .fontColor(AppTheme.ON_ACCENT)
          }
          .height(30)
          .padding({ left: 11, right: 12 })
          .borderRadius(15)
          .backgroundColor(AppTheme.ACCENT)
          .justifyContent(FlexAlign.Center)
          .alignItems(VerticalAlign.Center)
        } else {
          Row() {
            Text('使用')
              .fontSize(12.5)
              .fontWeight(FontWeight.Medium)
              .fontColor(AppTheme.TEXT_MAIN)
          }
          .height(30)
          .padding({ left: 14, right: 14 })
          .borderRadius(15)
          .backgroundColor(AppTheme.SURFACE_MUTED)
          .justifyContent(FlexAlign.Center)
          .alignItems(VerticalAlign.Center)
        }
      }
      .width('100%')
      .padding({ left: 2, right: 2 })
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .padding(12)
    .borderRadius(SettingsLayout.CARD_RADIUS + 2)
    .backgroundColor(AppTheme.CARD)
    .border({
      width: this.selected() ? 2 : 0.5,
      color: this.selected() ? AppTheme.ACCENT : AppTheme.DIVIDER
    })
    .clickEffect(motionConfig.clickEffect(ClickEffectLevel.LIGHT))
    .animation(motionConfig.fadeParam(200, 100))
    .accessibilityGroup(true)
    .accessibilityText(`${visualThemeLabel(this.theme)}，${visualThemeSubtitle(this.theme)}，${this.selected() ? '当前使用中' : '轻点切换'}`)
    .id(`settings-theme-${this.theme}`)
    .onClick((): void => {
      this.onSelect(this.theme);
    })
  }
}

/** 专属主题页：窄屏单列大卡、宽屏双列并排展陈，点击即时平滑切换。 */
@ComponentV2
export struct ThemeGalleryPane {
  private selectTheme(theme: VisualTheme): void {
    if (visualThemeStore.theme === theme) {
      return;
    }
    haptics.tapLight();
    const context: common.UIAbilityContext =
      this.getUIContext().getHostContext() as common.UIAbilityContext;
    let saved: boolean = true;
    motionConfig.animate(this.getUIContext(), motionConfig.fadeParam(200, 100), (): void => {
      saved = visualThemeStore.setTheme(theme, context);
    });
    if (!saved) {
      try {
        this.getUIContext().getPromptAction().showToast({ message: '主题未能保存，请重试' });
      } catch (_) {}
    }
  }

  private useTwoColumns(): boolean {
    return windowBreakpoint.widthVp >= 600;
  }

  private themeRows(): VisualTheme[][] {
    const cols: number = this.useTwoColumns() ? 2 : 1;
    const rows: VisualTheme[][] = [];
    for (let i: number = 0; i < ALL_VISUAL_THEMES.length; i += cols) {
      rows.push(ALL_VISUAL_THEMES.slice(i, i + cols));
    }
    return rows;
  }

  build() {
    Column({ space: 14 }) {
      ForEach(this.themeRows(), (row: VisualTheme[], rowIndex: number) => {
        if (this.useTwoColumns()) {
          Row({ space: 12 }) {
            ForEach(row, (theme: VisualTheme) => {
              Column() {
                ThemeGalleryCard({
                  theme: theme,
                  onSelect: (picked: VisualTheme): void => {
                    this.selectTheme(picked);
                  }
                })
              }
              .layoutWeight(1)
            }, (theme: VisualTheme) => `theme_card_${theme}_${visualThemeStore.theme === theme ? 1 : 0}`)
            if (row.length < 2) {
              Blank().layoutWeight(1)
            }
          }
          .width('100%')
          .alignItems(VerticalAlign.Top)
        } else {
          ThemeGalleryCard({
            theme: row[0],
            onSelect: (picked: VisualTheme): void => {
              this.selectTheme(picked);
            }
          })
        }
      }, (_row: VisualTheme[], rowIndex: number) => `theme_row_${this.useTwoColumns() ? 2 : 1}_${rowIndex}_${visualThemeStore.theme}`)

      SettingsFooter({ text: '主题会整体调整界面配色与视觉气质，可与深色模式自由搭配。' })
    }
    .width('100%')
    .padding({ top: 4 })
  }
}
