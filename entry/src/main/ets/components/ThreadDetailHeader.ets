import { openUserByIdentity } from '../navigation/UserNavigation';
import { POST_NICKNAME_SIZE } from '../common/appearance/PostTypography';
import { threadBadgeStore } from '../common/appearance/ThreadBadgeStore';
import { isOnlyAuthorSort, ReplySortType, UserBrief } from '../model/ThreadDetail';
import { AppTheme as BrandTheme, DetailTheme as AppTheme } from '../theme/Theme';
import { AvatarComponent } from './AvatarComponent';
import { FollowButton } from './FollowButton';
import { ForumLevelBadge } from './ForumLevelBadge';
import { UserBawuBadge } from './RoleBadge';
import { UserGrowthBadge } from './UserGrowthBadge';

@ComponentV2
export struct ThreadAuthorBar {
  @Param @Require author: UserBrief;
  @Param levelText: string = '';
  @Param metaLine: string = '';

  @Builder
  LevelChip(text: string) {
    Text(text)
      .fontSize(10)
      .fontWeight(FontWeight.Medium)
      .constraintSize({ minHeight: 16 })
      .fontColor(AppTheme.ACCENT_DARK)
      .backgroundColor(AppTheme.ACCENT_LIGHT)
      .borderRadius(5)
      .padding({ left: 5, right: 5, top: 2, bottom: 2 })
      .margin({ right: 6 })
  }

  build() {
    Row({ space: 10 }) {
      AvatarComponent({ url: this.author.portraitUrl, avatarSize: 40, fallbackName: this.author.displayName })
        .id('thread-author-avatar').flexShrink(0)
        .onClick(() => {
          openUserByIdentity(this.author.id, this.author.portraitUrl, this.author.displayName, this.getUIContext());
        })

      Column({ space: 4 }) {
        Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center }) {
          Text(this.author.displayName.length > 0 ? this.author.displayName : '匿名用户')
            .fontSize(POST_NICKNAME_SIZE)
            .fontWeight(FontWeight.Medium)
            .lineHeight('17fp')
            .fontColor(AppTheme.TEXT_MAIN)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .id('thread-author-name')
            .onClick(() => {
              openUserByIdentity(this.author.id, this.author.portraitUrl, this.author.displayName, this.getUIContext());
            })
            .margin({ right: 6 })

          if (threadBadgeStore.showPersonalLevel && this.author.growthLevel >= 0) {
            Row() {
              UserGrowthBadge({ level: this.author.growthLevel })
            }
            .margin({ right: 6 })
          }

          if (threadBadgeStore.showForumLevel && this.levelText.length > 0) {
            if (this.author.level > 0) {
              Row() {
                ForumLevelBadge({ level: this.author.level, levelName: this.author.levelName })
              }
              .margin({ right: 6 })
            } else {
              this.LevelChip(this.levelText)
            }
          }
          if (threadBadgeStore.showBawuBadge && this.author.isBawu) {
            Row() {
              UserBawuBadge({
                isBawu: this.author.isBawu,
                bawuType: this.author.bawuType,
                bawuTitle: this.author.bawuTitle
              })
            }
            .margin({ right: 6 })
          }
        }
        .width('100%')
        .id('thread-author-identities')

        if (this.metaLine.length > 0) {
          Text(this.metaLine)
            .fontSize(12)
            .lineHeight('15fp')
            .fontFeature('"tnum" 1')
            .fontColor(AppTheme.TEXT_SUB)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
            .id('thread-author-meta')
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      .id('thread-author-info')

      FollowButton({
        kind: 'user',
        targetId: this.author.id,
        portrait: this.author.portraitUrl,
        targetName: this.author.displayName,
        flatStyle: true
      })
        .id('thread-author-follow').flexShrink(0)
    }
    .width('100%')
    .padding({ bottom: 2 })
    .alignItems(VerticalAlign.Center)
  }
}

@ComponentV2
export struct ThreadMoreMenu {
  @Param sortType: ReplySortType = ReplySortType.ASC;
  @Param canManageReplyPermission: boolean = false;
  @Param canDeleteThread: boolean = false;
  @Param deletePending: boolean = false;
  @Event onToggleOnlyAuthor: () => void = (): void => {};
  @Event onJumpFloor: () => void = (): void => {};
  @Event onJumpTop: () => void = (): void => {};
  @Event onCopyLink: () => void = (): void => {};
  @Event onCopyShareText: () => void = (): void => {};
  @Event onGenerateShareCard: () => void = (): void => {};
  @Event onOpenInBrowser: () => void = (): void => {};
  @Event onCommentPermission: () => void = (): void => {};
  @Event onDeleteThread: () => void = (): void => {};

  build() {
    Column({ space: 2 }) {
      Text(isOnlyAuthorSort(this.sortType) ? '显示全部回复' : '只看楼主')
        .fontSize(14)
        .textAlign(TextAlign.Center)
        .fontColor(AppTheme.TEXT_MAIN)
        .width('100%')
        .padding({ left: 14, right: 14, top: 12, bottom: 12 })
        .onClick((): void => { this.onToggleOnlyAuthor(); })

      Text('跳转楼层')
        .fontSize(14)
        .textAlign(TextAlign.Center)
        .fontColor(AppTheme.TEXT_MAIN)
        .width('100%')
        .padding({ left: 14, right: 14, top: 12, bottom: 12 })
        .onClick((): void => { this.onJumpFloor(); })

      Text('回到顶部')
        .fontSize(14)
        .textAlign(TextAlign.Center)
        .fontColor(AppTheme.TEXT_MAIN)
        .width('100%')
        .padding({ left: 14, right: 14, top: 12, bottom: 12 })
        .onClick((): void => { this.onJumpTop(); })

      Divider()
        .color(AppTheme.DIVIDER)
        .strokeWidth(0.5)
        .margin({ left: 12, right: 12, top: 2, bottom: 2 })

      Text('复制链接')
        .fontSize(14)
        .textAlign(TextAlign.Center)
        .fontColor(AppTheme.TEXT_MAIN)
        .width('100%')
        .padding({ left: 14, right: 14, top: 12, bottom: 12 })
        .id('thread-copy-link-entry')
        .onClick((): void => { this.onCopyLink(); })

      Text('复制分享文案')
        .fontSize(14)
        .textAlign(TextAlign.Center)
        .fontColor(AppTheme.TEXT_MAIN)
        .width('100%')
        .padding({ left: 14, right: 14, top: 12, bottom: 12 })
        .id('thread-copy-share-text-entry')
        .onClick((): void => { this.onCopyShareText(); })

      Text('生成分享卡片')
        .fontSize(14)
        .textAlign(TextAlign.Center)
        .fontColor(AppTheme.TEXT_MAIN)
        .width('100%')
        .padding({ left: 14, right: 14, top: 12, bottom: 12 })
        .id('thread-share-card-entry')
        .onClick((): void => { this.onGenerateShareCard(); })

      Text('浏览器打开')
        .fontSize(14)
        .textAlign(TextAlign.Center)
        .fontColor(AppTheme.TEXT_MAIN)
        .width('100%')
        .padding({ left: 14, right: 14, top: 12, bottom: 12 })
        .id('thread-open-browser-entry')
        .onClick((): void => { this.onOpenInBrowser(); })

      if (this.canManageReplyPermission) {
        Text('评论权限')
          .fontSize(14)
          .textAlign(TextAlign.Center)
          .fontColor(AppTheme.TEXT_MAIN)
          .width('100%')
          .padding({ left: 14, right: 14, top: 12, bottom: 12 })
          .enabled(!this.deletePending)
          .id('thread-comment-permission-entry')
          .onClick((): void => { this.onCommentPermission(); })
      }
      if (this.canDeleteThread) {
        Text(this.deletePending ? '正在删除…' : '删除帖子')
          .fontSize(14)
          .textAlign(TextAlign.Center)
          .fontColor(BrandTheme.DANGER_TEXT)
          .width('100%')
          .padding({ left: 14, right: 14, top: 12, bottom: 12 })
          .enabled(!this.deletePending)
          .id('thread-delete-entry')
          .onClick((): void => { this.onDeleteThread(); })
      }
    }
    .width(136)
    .padding({ top: 4, bottom: 4 })
    .id('thread-more-menu')
  }
}
