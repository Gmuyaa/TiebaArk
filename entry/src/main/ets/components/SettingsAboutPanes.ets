/** 设置页关于分卷的说明子页与扩展面板：免责声明、数据使用说明、版本详情、第三方库、反馈与联系。 */

import { SettingsLayout } from '../common/appearance/SettingsLayout';
import { appIconPreviewResource, appIconStore } from '../common/appearance/AppIconStore';
import { visualThemeStore } from '../common/appearance/VisualThemeStore';
import {
  ChangelogCategory, ChangelogRelease, ChangelogSection, SupportGroup, ThirdPartyLibrary,
  changelogReleases, supportGroups, thirdPartyLibraries
} from '../model/AboutInfo';
import { DisclaimerSection, disclaimerSections } from '../model/LaunchDisclaimer';
import {
  SettingsAboutItem, aboutItems, aboutNotes
} from '../model/SettingsModel';
import { AppTheme } from '../theme/Theme';
import {
  SettingsCard, SettingsEntryRow, SettingsGroupTitle, SettingsInfoRow
} from './SettingsComponents';

@ComponentV2
export struct SettingsDisclaimerPane {
  build() {
    SettingsCard({
      content: (): void => { this.Rows(); }
    })
  }

  @Builder
  private Rows() {
    Column({ space: 16 }) {
      ForEach(disclaimerSections(), (section: DisclaimerSection, secIndex: number) => {
        Column({ space: 8 }) {
          Text(section.title)
            .fontSize(SettingsLayout.VALUE_SIZE)
            .fontWeight(FontWeight.Medium)
            .fontColor(AppTheme.TEXT_MAIN)
            .width('100%')
          ForEach(section.paragraphs, (paragraph: string, pIndex: number) => {
            Text(paragraph)
              .fontSize(SettingsLayout.SUB_SIZE)
              .fontColor(AppTheme.NOTE_TEXT)
              .lineHeight(20)
              .width('100%')
          }, (_p: string, pIndex: number) => `disclaimer_${secIndex}_${pIndex}`)
        }
        .width('100%')
      }, (section: DisclaimerSection, secIndex: number) => `disclaimer_sec_${secIndex}`)
    }
    .width('100%')
    .padding(SettingsLayout.ROW_PAD_L)
  }
}

@ComponentV2
export struct SettingsDataUsePane {
  build() {
    SettingsCard({
      content: (): void => { this.Rows(); }
    })
  }

  @Builder
  private Rows() {
    Column({ space: 14 }) {
      ForEach(aboutNotes(), (note: string, index: number) => {
        Text(note)
          .fontSize(SettingsLayout.SUB_SIZE)
          .fontColor(AppTheme.NOTE_TEXT)
          .lineHeight(20)
          .width('100%')
      }, (note: string, index: number) => `data_use_${index}`)
    }
    .width('100%')
    .padding(SettingsLayout.ROW_PAD_L)
  }
}

@ComponentV2
export struct SettingsVersionPane {
  @Param versionName: string = '';
  @Param versionCode: string = '';

  private items(): SettingsAboutItem[] {
    return aboutItems(this.versionName, this.versionCode);
  }

  build() {
    SettingsCard({
      content: (): void => { this.Rows(); }
    })
  }

  @Builder
  private Rows() {
    ForEach(this.items(), (item: SettingsAboutItem, index: number) => {
      SettingsInfoRow({
        label: item.label,
        value: item.value,
        showDivider: index < this.items().length - 1
      })
    }, (item: SettingsAboutItem) => `version_${item.label}`)
  }
}

@ComponentV2
export struct SettingsThirdPartyLibsPane {
  @Event onOpenLibrary: (lib: ThirdPartyLibrary) => void = (_lib: ThirdPartyLibrary): void => {};
  private readonly libraries: ThirdPartyLibrary[] = thirdPartyLibraries();

  private indexLabel(index: number): string {
    const num: number = index + 1;
    return num < 10 ? `0${num}` : `${num}`;
  }

  private countLabel(): string {
    const count: number = this.libraries.length;
    return count < 10 ? `0${count} 项` : `${count} 项`;
  }

  private accentBg(index: number): Resource {
    const slot: number = index % 4;
    if (slot === 0) { return AppTheme.MSG_BADGE_BLUE_BG; }
    if (slot === 1) { return AppTheme.MSG_BADGE_ORANGE_BG; }
    if (slot === 2) { return AppTheme.MSG_BADGE_GREEN_BG; }
    return AppTheme.MSG_BADGE_RED_BG;
  }

  private accentFg(index: number): Resource {
    const slot: number = index % 4;
    if (slot === 0) { return AppTheme.MSG_BADGE_BLUE_FG; }
    if (slot === 1) { return AppTheme.MSG_BADGE_ORANGE_FG; }
    if (slot === 2) { return AppTheme.MSG_BADGE_GREEN_FG; }
    return AppTheme.MSG_BADGE_RED_FG;
  }

  build() {
    Column() {
      Column({ space: 6 }) {
        Row() {
          Text('开源社区致谢')
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor(AppTheme.ACCENT_DARK)
            .layoutWeight(1)
          Text(this.countLabel())
            .fontSize(SettingsLayout.SUB_SIZE)
            .fontWeight(FontWeight.Medium)
            .fontColor(AppTheme.ACCENT_DARK)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        Text('贴吧Ark 使用或参考了以下开源项目，许可条款以各项目原始声明为准，点击卡片可前往开源主页。')
          .fontSize(SettingsLayout.SUB_SIZE)
          .fontColor(AppTheme.NOTE_TEXT)
          .lineHeight(20)
          .width('100%')
      }
      .width('100%')
      .padding(SettingsLayout.ROW_PAD_L)
      .backgroundColor(AppTheme.ACCENT_LIGHT)
      .borderRadius(SettingsLayout.CARD_RADIUS)

      ForEach(this.libraries, (lib: ThirdPartyLibrary, index: number) => {
        SettingsCard({
          marginTop: SettingsLayout.GROUP_GAP,
          content: (): void => { this.LibraryCardContent(lib, index); }
        })
      }, (lib: ThirdPartyLibrary) => `third_party_${lib.id}`)
    }
    .width('100%')
  }

  @Builder
  private LibraryCardContent(lib: ThirdPartyLibrary, index: number) {
    Row({ space: 12 }) {
      Column({ space: 6 }) {
        Text(this.indexLabel(index))
          .fontSize(SettingsLayout.SUB_SIZE)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.accentFg(index))
        Column()
          .width(3)
          .height(56)
          .borderRadius(2)
          .backgroundColor(this.accentBg(index))
      }
      .alignItems(HorizontalAlign.Center)
      .padding({ top: 2 })

      Column({ space: 6 }) {
        Row({ space: 8 }) {
          Text(lib.name)
            .fontSize(SettingsLayout.LABEL_SIZE)
            .fontWeight(FontWeight.Bold)
            .fontColor(AppTheme.TEXT_MAIN)
            .layoutWeight(1)
          SymbolGlyph($r('sys.symbol.arrow_up_right'))
            .fontSize(15)
            .maxFontScale(1)
            .fontColor([AppTheme.CHEVRON_TINT])
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        Text(lib.description)
          .fontSize(SettingsLayout.VALUE_SIZE)
          .fontColor(AppTheme.NOTE_TEXT)
          .lineHeight(20)
          .width('100%')

        Text(lib.author)
          .fontSize(SettingsLayout.SUB_SIZE)
          .fontColor(AppTheme.TEXT_MUTED)
          .width('100%')

        Flex({ wrap: FlexWrap.Wrap }) {
          Text(lib.version)
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.accentFg(index))
            .backgroundColor(this.accentBg(index))
            .borderRadius(8)
            .padding({ left: 8, right: 8, top: 4, bottom: 4 })
            .margin({ right: 8, bottom: 4 })
          Text(lib.license)
            .fontSize(12)
            .fontColor(AppTheme.NOTE_TEXT)
            .backgroundColor(AppTheme.SURFACE_MUTED)
            .borderRadius(8)
            .padding({ left: 8, right: 8, top: 4, bottom: 4 })
            .margin({ bottom: 4 })
        }
        .width('100%')
        .margin({ top: 4 })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
    .padding(SettingsLayout.ROW_PAD_L)
    .onClick((): void => {
      this.onOpenLibrary(lib);
    })
  }
}

@ComponentV2
export struct SettingsFeedbackPane {
  @Event onTapIssues: () => void = (): void => {};
  @Event onOpenGroup: (group: SupportGroup) => void = (_group: SupportGroup): void => {};
  private readonly groups: SupportGroup[] = supportGroups();

  build() {
    Column() {
      SettingsCard({
        content: (): void => { this.HeroHeader(); }
      })

      SettingsGroupTitle({ title: '反馈渠道' })
      SettingsCard({
        content: (): void => { this.FeedbackRows(); }
      })
    }
    .width('100%')
  }

  @Builder
  private HeroHeader() {
    Row({ space: 14 }) {
      Row() {
        SymbolGlyph($r('sys.symbol.paperplane_right_fill'))
          .fontSize(21).maxFontScale(1)
          .fontColor([Color.White])
      }
      .width(44)
      .height(44)
      .borderRadius(12)
      .linearGradient({
        direction: GradientDirection.Bottom,
        colors: visualThemeStore.isPaper
          ? [['#56829B', 0.0], ['#386077', 1.0]]
          : [['#38BDF8', 0.0], ['#0284C7', 1.0]]
      })
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)

      Column({ space: 3 }) {
        Text('反馈与联系')
          .fontSize(SettingsLayout.LABEL_SIZE)
          .fontWeight(FontWeight.Medium)
          .fontColor(AppTheme.TEXT_MAIN)
        Text('提交问题反馈、功能建议或加入用户交流群')
          .fontSize(SettingsLayout.SUB_SIZE)
          .fontColor(AppTheme.NOTE_TEXT)
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .padding({ left: SettingsLayout.ROW_PAD_L, right: SettingsLayout.ROW_PAD_R, top: 16, bottom: 16 })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  private FeedbackRows() {
    this.ExternalChannelRow('GitHub Issues', '提交缺陷报告或功能建议', this.groups.length > 0, (): void => {
      this.onTapIssues();
    })
    ForEach(this.groups, (group: SupportGroup, index: number) => {
      this.ExternalChannelRow(group.label, '加入交流群讨论与反馈', index < this.groups.length - 1, (): void => {
        this.onOpenGroup(group);
      })
    }, (group: SupportGroup) => `support_group_${group.id}`)
  }

  @Builder
  private ExternalChannelRow(label: string, sub: string, showDivider: boolean, onTap: () => void) {
    Column() {
      Row({ space: 12 }) {
        Column({ space: 3 }) {
          Text(label)
            .fontSize(SettingsLayout.LABEL_SIZE)
            .fontColor(AppTheme.TEXT_MAIN)
          Text(sub)
            .fontSize(SettingsLayout.SUB_SIZE)
            .fontColor(AppTheme.NOTE_TEXT)
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        SymbolGlyph($r('sys.symbol.arrow_up_right'))
          .fontSize(15).maxFontScale(1)
          .fontColor([AppTheme.CHEVRON_TINT])
      }
      .width('100%')
      .constraintSize({ minHeight: SettingsLayout.ROW_MIN_H_TALL })
      .padding({ left: SettingsLayout.ROW_PAD_L, right: SettingsLayout.ROW_PAD_R, top: 12, bottom: 12 })
      .alignItems(VerticalAlign.Center)
      .onClick((): void => { onTap(); })

      if (showDivider) {
        Divider()
          .color(AppTheme.DIVIDER)
          .strokeWidth(0.5)
          .margin({ left: SettingsLayout.ROW_PAD_L })
      }
    }
    .width('100%')
  }
}

@ComponentV2
struct ChangelogReleaseCard {
  @Param release: ChangelogRelease = { version: '', date: '', highlight: '', sections: [] };
  @Param isLatest: boolean = false;
  @Param defaultExpanded: boolean = false;
  @Local expanded: boolean = false;

  aboutToAppear(): void {
    this.expanded = this.defaultExpanded;
  }

  private totalItemCount(): number {
    let count: number = 0;
    for (let i = 0; i < this.release.sections.length; i++) {
      count += this.release.sections[i].items.length;
    }
    return count;
  }

  private badgeBg(category: ChangelogCategory): Resource {
    if (category === 'feature') { return AppTheme.MSG_BADGE_GREEN_BG; }
    if (category === 'improve') { return AppTheme.MSG_BADGE_BLUE_BG; }
    return AppTheme.MSG_BADGE_ORANGE_BG;
  }

  private badgeFg(category: ChangelogCategory): Resource {
    if (category === 'feature') { return AppTheme.MSG_BADGE_GREEN_FG; }
    if (category === 'improve') { return AppTheme.MSG_BADGE_BLUE_FG; }
    return AppTheme.MSG_BADGE_ORANGE_FG;
  }

  private metaLabel(): string {
    if (this.release.date.length > 0 && this.release.date !== '最新版本') {
      return this.release.date;
    }
    return `${this.totalItemCount()} 项变更`;
  }

  build() {
    Column() {
      Column({ space: 6 }) {
        Row({ space: 8 }) {
          Column()
            .width(3.5)
            .height(18)
            .borderRadius(2)
            .backgroundColor(this.isLatest ? AppTheme.ACCENT : AppTheme.DIVIDER)

          Text(`v${this.release.version}`)
            .fontSize(17)
            .fontWeight(FontWeight.Bold)
            .fontColor(AppTheme.TEXT_MAIN)

          if (this.isLatest) {
            Text('当前版本')
              .fontSize(11)
              .fontWeight(FontWeight.Medium)
              .fontColor(AppTheme.ON_ACCENT)
              .padding({ left: 7, right: 7, top: 2, bottom: 2 })
              .borderRadius(9)
              .backgroundColor(AppTheme.ACCENT)
          }

          Blank().layoutWeight(1)

          Text(this.metaLabel())
            .fontSize(12)
            .fontColor(AppTheme.NOTE_TEXT)

          SymbolGlyph(this.expanded ? $r('sys.symbol.chevron_up') : $r('sys.symbol.chevron_down'))
            .fontSize(13).maxFontScale(1)
            .fontColor([AppTheme.CHEVRON_TINT])
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        if (this.release.highlight.length > 0) {
          Text(this.release.highlight)
            .fontSize(13)
            .fontColor(AppTheme.NOTE_TEXT)
            .lineHeight(19)
            .width('100%')
            .padding({ left: 11 })
        }
      }
      .width('100%')
      .padding({ left: SettingsLayout.ROW_PAD_L, right: SettingsLayout.ROW_PAD_R, top: 14, bottom: 14 })
      .onClick((): void => {
        this.expanded = !this.expanded;
      })

      if (this.expanded) {
        Divider()
          .color(AppTheme.DIVIDER)
          .strokeWidth(0.5)
          .margin({ left: SettingsLayout.ROW_PAD_L, right: SettingsLayout.ROW_PAD_R })

        Column({ space: 14 }) {
          ForEach(this.release.sections, (section: ChangelogSection, secIndex: number) => {
            Column({ space: 8 }) {
              Row() {
                Text(section.title)
                  .fontSize(12)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.badgeFg(section.category))
                  .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                  .borderRadius(8)
                  .backgroundColor(this.badgeBg(section.category))
              }
              .width('100%')

              Column({ space: 7 }) {
                ForEach(section.items, (item: string, itemIndex: number) => {
                  Row({ space: 8 }) {
                    Column()
                      .width(5)
                      .height(5)
                      .borderRadius(2.5)
                      .backgroundColor(this.badgeFg(section.category))
                      .margin({ top: 8 })
                    Text(item)
                      .fontSize(14)
                      .fontColor(AppTheme.TEXT_MAIN)
                      .lineHeight(21)
                      .layoutWeight(1)
                  }
                  .width('100%')
                  .alignItems(VerticalAlign.Top)
                }, (_item: string, itemIndex: number) => `cl_${this.release.version}_${secIndex}_${itemIndex}`)
              }
              .width('100%')
            }
            .width('100%')
          }, (section: ChangelogSection, secIndex: number) => `cl_sec_${this.release.version}_${secIndex}_${section.category}`)
        }
        .width('100%')
        .padding({ left: SettingsLayout.ROW_PAD_L, right: SettingsLayout.ROW_PAD_R, top: 14, bottom: 16 })
      }
    }
    .width('100%')
    .backgroundColor(AppTheme.CARD)
    .borderRadius(SettingsLayout.CARD_RADIUS)
    .clip(true)
  }
}

@ComponentV2
export struct SettingsChangelogPane {
  @Param currentVersion: string = '';
  private readonly releases: ChangelogRelease[] = changelogReleases();

  build() {
    Column({ space: SettingsLayout.GROUP_GAP }) {
      SettingsCard({
        content: (): void => { this.BannerHeader(); }
      })

      ForEach(this.releases, (release: ChangelogRelease, index: number) => {
        ChangelogReleaseCard({
          release: release,
          isLatest: index === 0,
          defaultExpanded: index < 2
        })
      }, (release: ChangelogRelease) => `changelog_release_${release.version}`)
    }
    .width('100%')
  }

  @Builder
  private BannerHeader() {
    Row({ space: 14 }) {
      Image(appIconPreviewResource(appIconStore.currentName))
        .width(44)
        .height(44)
        .borderRadius(11)
        .objectFit(ImageFit.Cover)
        .border({ width: 0.5, color: AppTheme.DIVIDER })

      Column({ space: 3 }) {
        Text('贴吧Ark 更新日志')
          .fontSize(SettingsLayout.LABEL_SIZE)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppTheme.TEXT_MAIN)
        Text(this.currentVersion.length > 0
          ? `当前 v${this.currentVersion}  共 ${this.releases.length} 个版本记录`
          : `共 ${this.releases.length} 个版本记录`)
          .fontSize(12)
          .fontColor(AppTheme.NOTE_TEXT)
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .padding({ left: SettingsLayout.ROW_PAD_L, right: SettingsLayout.ROW_PAD_R, top: 14, bottom: 14 })
    .alignItems(VerticalAlign.Center)
  }
}
