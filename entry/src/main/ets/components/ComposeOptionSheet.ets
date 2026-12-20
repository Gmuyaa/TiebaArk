/**
 * 发帖页的选项面板：按 `kind` 切换「选择的吧」「添加话题」「设置展示范围」「内容声明」与「帖子设置」。
 * 吧列表与热榜话题由 `ComposeOptionsVM` 取数，本组件负责搜索、自定义话题输入与选中回填。
 */
import { common } from '@kit.AbilityKit';
import { AppTheme } from '../theme/Theme';
import { ComposeDraft, normalizeTopicName } from '../viewmodel/ComposeVM';
import { ComposeForumOption, ComposeOptionsVM } from '../viewmodel/ComposeOptionsVM';
import { HotTopicItem, hotDiscussLabel } from '../model/HotTopic';
import { AvatarComponent } from './AvatarComponent';
import { ForumAvatarImage, forumAvatarRadius } from './ForumAvatarImage';
import { ForumLevelBadge } from './ForumLevelBadge';
import { GlassCircleButton } from './GlassCircleButton';
import { SearchField } from './SearchField';

const TOPIC_MAX_LENGTH: number = 30;

@ComponentV2
export struct ComposeOptionSheet {
  @Param kind: string = '';
  @Param draft: ComposeDraft = new ComposeDraft();
  /** 与 `ComposePage` 共享的选项 VM，复用已预热的吧列表与头像补图队列。 */
  @Param sharedVm: ComposeOptionsVM | undefined = undefined;
  @Event onSelectForum: (item: ComposeForumOption) => void = (_item: ComposeForumOption): void => {};
  @Event onDraftChanged: () => void = (): void => {};
  @Event onClose: () => void = (): void => {};
  @Local ownedVm: ComposeOptionsVM = new ComposeOptionsVM();
  @Local customTopicInput: string = '';

  private get vm(): ComposeOptionsVM {
    return this.sharedVm !== undefined ? this.sharedVm : this.ownedVm;
  }

  aboutToAppear(): void {
    if (this.kind === '选择的吧') {
      this.vm.ensureForumsLoaded(this.getUIContext().getHostContext() as common.UIAbilityContext);
    } else if (this.kind === '添加话题') {
      this.customTopicInput = '';
      if (this.vm.topics.length === 0 || this.vm.topicError.length > 0) {
        void this.vm.loadTopics();
      }
    }
  }
  aboutToDisappear(): void {
    if (this.sharedVm === undefined) {
      this.ownedVm.dispose();
    }
  }

  private forumStats(item: ComposeForumOption): string {
    const parts: string[] = [];
    if (item.followers.length > 0) { parts.push(`关注 ${item.followers}`); }
    if (item.posts.length > 0) { parts.push(`帖子 ${item.posts}`); }
    return parts.join('  ');
  }

  private chooseForum(item: ComposeForumOption): void {
    this.onSelectForum(item);
    this.onClose();
  }

  private applyCustomTopic(): void {
    const normalized: string = normalizeTopicName(this.customTopicInput);
    if (normalized.length === 0) { return; }
    this.draft.topic = normalized;
    this.draft.topicId = 0;
    this.customTopicInput = '';
    this.onDraftChanged();
    this.onClose();
  }

  private hasCustomTopicReady(): boolean {
    return normalizeTopicName(this.customTopicInput).length > 0;
  }

  @Builder
  Header() {
    Row() {
      GlassCircleButton({ symbol: $r('sys.symbol.xmark'), diameter: 36, iconSize: 22, iconWeight: FontWeight.Regular,
        accessibilityLabel: '关闭' + this.kind, onTap: (): void => { this.onClose(); } })
      Text(this.kind).fontSize(18).fontWeight(FontWeight.Bold).fontColor(AppTheme.TEXT_MAIN)
        .layoutWeight(1).textAlign(TextAlign.Center)
      if (this.kind === '帖子设置') {
        Text('完成').fontSize(15).fontWeight(FontWeight.Medium).fontColor(AppTheme.ACCENT_DARK)
          .width(36).textAlign(TextAlign.End)
          .onClick((): void => { this.onClose(); })
      } else {
        Blank().width(36)
      }
    }.width('100%').height(56).padding({ left: 16, right: 16 })
  }

  @Builder
  Status(message: string, retry: () => void) {
    Column({ space: 10 }) {
      Text(message).fontSize(14).fontColor(AppTheme.TEXT_SUB).textAlign(TextAlign.Center)
      Button('重试').height(32).fontSize(13).fontColor(AppTheme.ACCENT_DARK)
        .backgroundColor(AppTheme.ACCENT_LIGHT).onClick(retry)
    }.width('100%').padding(20)
  }

  @Builder
  ForumRow(item: ComposeForumOption) {
    Row({ space: 12 }) {
      ForumAvatarImage({
        url: item.avatar,
        forumName: item.name,
        avatarSize: 44,
        radius: forumAvatarRadius(44),
        onLoadError: (): void => { void this.vm.retryAvatar(item.name, item.id); }
      })
      Column({ space: 5 }) {
        Row({ space: 5 }) {
          Text(item.name).fontSize(16).fontColor(AppTheme.TEXT_MAIN).maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis }).constraintSize({ maxWidth: '62%' })
          if (item.level > 0 && item.level <= 18) { ForumLevelBadge({ level: item.level }) }
          if (item.source.length > 0) {
            Text(item.source).fontSize(10).fontColor(AppTheme.ACCENT_DARK).maxLines(1)
              .padding({ left: 4, right: 4, top: 2, bottom: 2 }).borderRadius(4).backgroundColor(AppTheme.ACCENT_LIGHT)
          }
        }.width('100%')
        if (this.forumStats(item).length > 0) {
          Text(this.forumStats(item)).fontSize(12).fontColor(AppTheme.TEXT_SUB).maxLines(1)
        }
      }.layoutWeight(1).alignItems(HorizontalAlign.Start)
      if (this.draft.forum === item.name) {
        SymbolGlyph($r('sys.symbol.checkmark')).fontSize(18).fontColor([AppTheme.ACCENT])
      }
    }.width('100%').constraintSize({ minHeight: 56 }).padding({ left: 12, right: 12, top: 6, bottom: 6 })
      .accessibilityGroup(true).accessibilityText('选择' + item.name + '吧')
      .onAppear((): void => { this.vm.ensureAvatar(item, true); })
      .onClick((): void => { this.chooseForum(item); })
  }

  private rowsOf(group: string): ComposeForumOption[] {
    if (group === 'search') { return this.vm.searchRows; }
    return this.vm.forumTab === 0 ? this.vm.recent : this.vm.followed;
  }

  @Builder
  ForumContent() {
    Column({ space: 12 }) {
      Row() {
        SearchField({ text: this.vm.query, placeholder: '搜索吧', minimumHeight: 40,
          onChange: (value: string): void => { this.vm.changeQuery(value); },
          onSubmit: (): void => { void this.vm.search(); } }).layoutWeight(1)
      }.padding({ left: 12, right: 12 })

      if (this.vm.query.trim().length > 0) {
        List() {
          ForEach(this.rowsOf('search'), (item: ComposeForumOption) => {
            ListItem() { this.ForumRow(item) }
          }, (item: ComposeForumOption): string => JSON.stringify(
            [item.name, item.id, item.avatar, item.level, item.followers, item.posts, item.source]))
          ListItem() {
            Column({ space: 10 }) {
              if (this.vm.searchLoading) { LoadingProgress().width(28).height(28).color(AppTheme.ACCENT) }
              if (this.vm.searchError.length > 0) {
                this.Status(this.vm.searchError, (): void => { void this.vm.search(this.vm.searchRows.length > 0); })
              } else if (!this.vm.searchLoading && !this.vm.searched) {
                Text('输入关键词后搜索').fontSize(14).fontColor(AppTheme.TEXT_SUB).padding(24)
              } else if (!this.vm.searchLoading && this.vm.searchRows.length === 0) {
                Text('没有找到相关吧').fontSize(14).fontColor(AppTheme.TEXT_SUB).padding(24)
              }
              if (this.vm.searchMore && !this.vm.searchLoading) {
                Button('加载更多').fontColor(AppTheme.ACCENT_DARK).backgroundColor(AppTheme.ACCENT_LIGHT)
                  .onClick((): void => { void this.vm.search(true); })
              }
            }.width('100%').alignItems(HorizontalAlign.Center).padding({ bottom: 20 })
          }
        }
        .width('100%').layoutWeight(1).scrollBar(BarState.Off)
        .padding({ left: 12, right: 12 })
      } else {
        Column() {
          Column() {
            Row({ space: 24 }) {
              ForEach(['最近在逛', '我的关注'], (title: string, index: number) => {
                Column({ space: 5 }) {
                  Text(title).fontSize(15)
                    .fontWeight(this.vm.forumTab === index ? FontWeight.Bold : FontWeight.Normal)
                    .fontColor(this.vm.forumTab === index ? AppTheme.TEXT_MAIN : AppTheme.TEXT_SUB)
                  Row().width(16).height(3).borderRadius(2)
                    .backgroundColor(this.vm.forumTab === index ? AppTheme.ACCENT : Color.Transparent)
                }.padding({ top: 14, bottom: 10 }).onClick((): void => { this.vm.forumTab = index; })
              }, (title: string): string => title)
            }.width('100%').padding({ left: 12 })

            List() {
              ForEach(this.rowsOf('personal'), (item: ComposeForumOption) => {
                ListItem() { this.ForumRow(item) }
              }, (item: ComposeForumOption): string => JSON.stringify(
                [item.name, item.id, item.avatar, item.level, item.followers, item.posts, item.source]))
              ListItem() {
                Column() {
                  if (this.vm.forumsLoading) { LoadingProgress().width(28).height(28).color(AppTheme.ACCENT).margin(16) }
                  if (!this.vm.forumsLoading && this.vm.forumError.length === 0 &&
                    (this.vm.forumTab === 0 ? this.vm.recent.length : this.vm.followed.length) === 0) {
                    Text(this.vm.forumTab === 0 ? '还没有最近浏览的吧' : '暂无关注的吧')
                      .fontSize(14).fontColor(AppTheme.TEXT_SUB).padding(20)
                  }
                  if (this.vm.forumError.length > 0) {
                    this.Status(this.vm.forumError, (): void => {
                      void this.vm.loadForums(this.getUIContext().getHostContext() as common.UIAbilityContext);
                    })
                  }
                }.width('100%').alignItems(HorizontalAlign.Center).padding({ bottom: 16 })
              }
            }
            .width('100%').layoutWeight(1).scrollBar(BarState.Off)
          }
          .width('100%').layoutWeight(1).backgroundColor(AppTheme.CARD).borderRadius(16)
        }
        .width('100%').layoutWeight(1).padding({ left: 12, right: 12, bottom: 16 })
      }
    }.width('100%').layoutWeight(1)
  }

  @Builder
  TopicRow(item: HotTopicItem) {
    Row({ space: 10 }) {
      AvatarComponent({ url: item.imageUrl, avatarSize: 34, fallbackName: item.name })
      Column({ space: 4 }) {
        Text('#' + item.name.replace(/^#|#$/g, '') + '#').fontSize(15).fontColor(AppTheme.TEXT_MAIN)
          .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(hotDiscussLabel(item.discussCount)).fontSize(12).fontColor(AppTheme.TEXT_SUB)
      }.layoutWeight(1).alignItems(HorizontalAlign.Start)
      Button(this.draft.topicId === item.id ? '已添加' : '添加').height(30).fontSize(13)
        .backgroundColor(this.draft.topicId === item.id ? AppTheme.SURFACE_MUTED : AppTheme.ACCENT_LIGHT)
        .fontColor(this.draft.topicId === item.id ? AppTheme.TEXT_SUB : AppTheme.ACCENT_DARK)
        .onClick((): void => {
          if (this.draft.topicId === item.id) {
            this.draft.topic = ''; this.draft.topicId = 0;
            this.onDraftChanged();
            return;
          }
          this.draft.topic = item.name; this.draft.topicId = item.id;
          this.onDraftChanged();
          this.onClose();
        })
    }.width('100%').padding({ left: 12, right: 12, top: 10, bottom: 10 })
  }

  @Builder
  Topics() {
    Column({ space: 12 }) {
      Row() {
        Row({ space: 8 }) {
          SymbolGlyph($r('sys.symbol.hash')).fontSize(16).maxFontScale(1).fontColor([AppTheme.ACCENT_DARK])
            .flexShrink(0).accessibilityLevel('no')
          TextInput({ text: this.customTopicInput, placeholder: '输入自定义话题' })
            .id('compose-custom-topic-input')
            .layoutWeight(1).height(40).fontSize(15).fontColor(AppTheme.TEXT_MAIN)
            .placeholderColor(AppTheme.TEXT_SUB).backgroundColor(Color.Transparent).padding(0)
            .maxLength(TOPIC_MAX_LENGTH).enterKeyType(EnterKeyType.Done)
            .caretColor(AppTheme.ACCENT).selectedBackgroundColor(AppTheme.SELECTION_BACKGROUND)
            .onChange((value: string): void => { this.customTopicInput = value; })
            .onSubmit((): void => { this.applyCustomTopic(); })
          Text('使用').fontSize(13).fontWeight(FontWeight.Medium)
            .fontColor(this.hasCustomTopicReady() ? AppTheme.ON_ACCENT : AppTheme.TEXT_SUB)
            .padding({ left: 12, right: 12, top: 6, bottom: 6 }).borderRadius(14)
            .backgroundColor(this.hasCustomTopicReady() ? AppTheme.ACCENT : AppTheme.SURFACE_MUTED)
            .enabled(this.hasCustomTopicReady())
            .id('compose-custom-topic-apply')
            .onClick((): void => { this.applyCustomTopic(); })
        }
        .layoutWeight(1).height(46).padding({ left: 12, right: 8 })
        .backgroundColor(AppTheme.CARD).borderRadius(14)
      }
      .width('100%').padding({ left: 12, right: 12 })

      Scroll() {
        Column() {
          if (normalizeTopicName(this.draft.topic).length > 0) {
            Row({ space: 10 }) {
              Text(`已选 #${normalizeTopicName(this.draft.topic)}#`)
                .fontSize(14).fontColor(AppTheme.ACCENT_DARK).fontWeight(FontWeight.Medium)
                .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
              Text('移除').fontSize(13).fontColor(AppTheme.TEXT_SUB).padding({ left: 8, top: 4, bottom: 4 })
                .onClick((): void => {
                  this.draft.topic = ''; this.draft.topicId = 0;
                  this.onDraftChanged();
                })
            }.width('100%').padding({ left: 14, right: 14, top: 12, bottom: 12 })
              .border({ width: { bottom: 0.5 }, color: AppTheme.DIVIDER })
          }
          Row({ space: 8 }) {
            Text('贴吧热榜').fontSize(17).fontWeight(FontWeight.Bold).fontColor(AppTheme.TEXT_MAIN).layoutWeight(1)
            if (this.vm.topics.length > 0) {
              Text(`${this.vm.topics.length} 个话题`).fontSize(12).fontColor(AppTheme.TEXT_SUB)
            }
          }.width('100%').padding(14)
          ForEach(this.vm.topics,
            (item: HotTopicItem) => { this.TopicRow(item) }, (item: HotTopicItem): string => String(item.id))
          if (this.vm.topicsLoading) { LoadingProgress().width(28).height(28).color(AppTheme.ACCENT) }
          if (this.vm.topicError.length > 0) {
            this.Status(this.vm.topicError, (): void => { void this.vm.loadTopics(); })
          } else if (!this.vm.topicsLoading && this.vm.topics.length === 0) {
            Text('暂无热榜话题').fontSize(14).fontColor(AppTheme.TEXT_SUB).padding(24)
          }
        }.width('100%').backgroundColor(AppTheme.CARD).borderRadius(16)
      }.width('100%').layoutWeight(1).align(Alignment.TopStart).scrollBar(BarState.Off)
        .padding({ left: 12, right: 12, bottom: 20 })
    }.width('100%').layoutWeight(1)
  }

  @Builder
  RadioRow(title: string, description: string, selected: boolean, showDivider: boolean, action: () => void) {
    Row({ space: 12 }) {
      Column({ space: 4 }) {
        Text(title).fontSize(16).fontColor(AppTheme.TEXT_MAIN)
        if (description.length > 0) { Text(description).fontSize(13).fontColor(AppTheme.TEXT_SUB) }
      }.layoutWeight(1).alignItems(HorizontalAlign.Start)
      Stack() {
        Circle().width(20).height(20).fill(selected ? AppTheme.ACCENT : Color.Transparent)
          .stroke(selected ? AppTheme.ACCENT : AppTheme.DIVIDER).strokeWidth(1)
        if (selected) { SymbolGlyph($r('sys.symbol.checkmark')).fontSize(13).fontColor([AppTheme.ON_ACCENT]) }
      }.width(24).height(24)
    }.width('100%').constraintSize({ minHeight: description.length > 0 ? 66 : 54 })
      .padding({ left: 16, right: 16, top: 10, bottom: 10 })
      .border({ width: { bottom: showDivider ? 0.5 : 0 }, color: AppTheme.DIVIDER })
      .accessibilityGroup(true).accessibilityText(title).accessibilitySelected(selected).onClick(action)
  }

  @Builder
  PostSettingsSheet() {
    Scroll() {
      Column({ space: 14 }) {
        Column({ space: 6 }) {
          Text('展示范围').fontSize(13).fontColor(AppTheme.TEXT_SUB).padding({ left: 16 })
          Column() {
            this.RadioRow('全场景可见', '吧内、个人主页均可见',
              this.draft.visibility === '全场景可见', true, (): void => {
                this.draft.visibility = '全场景可见';
                this.onDraftChanged();
              })
            this.RadioRow('个人主页不可见', '个人主页中该贴对其他用户不展示',
              this.draft.visibility === '个人主页不可见', false, (): void => {
                this.draft.visibility = '个人主页不可见';
                this.onDraftChanged();
              })
          }.width('100%').backgroundColor(AppTheme.CARD).borderRadius(16)
        }.width('100%').alignItems(HorizontalAlign.Start)

        Column({ space: 6 }) {
          Text('内容声明').fontSize(13).fontColor(AppTheme.TEXT_SUB).padding({ left: 16 })
          Column() {
            this.RadioRow('不声明', '', this.draft.declaration.length === 0, true, (): void => {
              this.draft.declaration = '';
              this.onDraftChanged();
            })
            this.RadioRow('帖子原创声明', '', this.draft.declaration === '帖子原创声明', true, (): void => {
              this.draft.declaration = '帖子原创声明';
              this.onDraftChanged();
            })
            this.RadioRow('帖子含AI内容', '', this.draft.declaration === '帖子含AI内容', false, (): void => {
              this.draft.declaration = '帖子含AI内容';
              this.onDraftChanged();
            })
          }.width('100%').backgroundColor(AppTheme.CARD).borderRadius(16)
        }.width('100%').alignItems(HorizontalAlign.Start)
      }.width('100%').padding({ left: 12, right: 12, top: 4, bottom: 24 })
    }.width('100%').layoutWeight(1).align(Alignment.TopStart).scrollBar(BarState.Off)
  }

  @Builder
  SmallOptions() {
    Column() {
      if (this.kind === '内容声明') {
        Text('内容声明').fontSize(18).fontWeight(FontWeight.Bold).fontColor(AppTheme.TEXT_MAIN)
          .height(50).textAlign(TextAlign.Center)
        ForEach(['帖子原创声明', '帖子含AI内容'], (title: string, index: number) => {
          this.RadioRow(title, '', this.draft.declaration === title, index === 0, (): void => {
            this.draft.declaration = this.draft.declaration === title ? '' : title;
            this.onDraftChanged();
            this.onClose();
          })
        }, (title: string): string => title)
      } else {
        this.RadioRow('全场景可见', '吧内、个人主页均可见',
          this.draft.visibility === '全场景可见', true, (): void => {
            this.draft.visibility = '全场景可见';
            this.onDraftChanged();
            this.onClose();
          })
        this.RadioRow('个人主页不可见', '个人主页中该贴对其他用户不展示',
          this.draft.visibility === '个人主页不可见', false, (): void => {
            this.draft.visibility = '个人主页不可见';
            this.onDraftChanged();
            this.onClose();
          })
      }
      Row().width('100%').height(8).backgroundColor(AppTheme.BG)
      Text('取消').fontSize(16).fontColor(AppTheme.TEXT_MAIN).width('100%').height(52).textAlign(TextAlign.Center)
        .onClick((): void => { this.onClose(); })
    }.width('100%').backgroundColor(AppTheme.CARD)
  }

  build() {
    Column() {
      if (this.kind === '设置展示范围' || this.kind === '内容声明') {
        this.SmallOptions()
      } else {
        this.Header()
        if (this.kind === '选择的吧') {
          this.ForumContent()
        } else if (this.kind === '帖子设置') {
          this.PostSettingsSheet()
        } else {
          this.Topics()
        }
      }
    }.width('100%').height('100%').backgroundColor(
      this.kind === '设置展示范围' || this.kind === '内容声明' ? AppTheme.CARD : AppTheme.BG)
  }
}
