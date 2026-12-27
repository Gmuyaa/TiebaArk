/**
 * 吧广场：一级/二级分类、吧列表分页与关注按钮。数据与分页在 `ForumSquareVM`，
 * 换号即重置；分类切换要同时把两级列表滚回顶部。
 */
import { common } from '@kit.AbilityKit';
import { ForumSquareVM } from '../viewmodel/ForumSquareVM';
import { SquareCategory, SquareForum } from '../model/ForumSquare';
import { NavigationService } from '../navigation/AppNavigation';
import { AppTheme } from '../theme/Theme';
import { formatCount } from '../model/UserProfile';
import { ForumAvatarImage, forumAvatarRadius } from './ForumAvatarImage';
import { isTopFogTriggered } from './TopBarBlurScrim';
import { PageState } from './PageState';
import { authSession, AuthSession } from '../auth/AuthSession';
import { FollowButton } from './FollowButton';

@ComponentV2
export struct ForumSquareView {
  @Param active: boolean = true;
  @Local vm: ForumSquareVM = new ForumSquareVM();
  @Local auth: AuthSession = authSession;
  private account: string = authSession.sessionKey();
  @Monitor('auth.snapshot')
  onAccountChanged(): void {
    const account: string = authSession.sessionKey();
    if (this.account === account) { return; }
    this.account = account;
    void this.vm.reset(this.context());
  }
  @Param bottomBarOcclusion: number = 0;
  @Param topInset: number = 0;
  @Param externalForumsScroller: Scroller | undefined = undefined;
  @Event onTopFogChange: (visible: boolean) => void = (_visible: boolean): void => {};
  private internalForumsScroller: Scroller = new Scroller();
  private subcategoryScroller: Scroller = new Scroller();
  private activeForumsScroller(): Scroller {
    return this.externalForumsScroller ?? this.internalForumsScroller;
  }
  private context(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }
  aboutToAppear(): void { void this.vm.load(this.context()); }
  aboutToDisappear(): void { this.vm.dispose(); }
  private select(id: string): void {
    if (this.vm.selected === id) { return; }
    this.activeForumsScroller().scrollTo({ xOffset: 0, yOffset: 0 });
    this.subcategoryScroller.scrollTo({ xOffset: 0, yOffset: 0 });
    this.onTopFogChange(false);
    void this.vm.select(this.context(), id);
  }
  private forumMetaText(item: SquareForum): string {
    const parts: string[] = [];
    if (item.members.length > 0) { parts.push(`关注 ${formatCount(Number(item.members))}`); }
    if (item.threads.length > 0) { parts.push(`帖子 ${formatCount(Number(item.threads))}`); }
    return parts.join(' · ');
  }

  @Builder
  Category(name: string, id: string) {
    Row({ space: 8 }) {
      Column().width(3).height(16).borderRadius(1.5)
        .backgroundColor(this.vm.selected === id ? AppTheme.ACCENT_DARK : Color.Transparent)
        .accessibilityLevel('no')
      Text(name).fontSize(13.5)
        .fontWeight(this.vm.selected === id ? FontWeight.Medium : FontWeight.Regular)
        .fontColor(this.vm.selected === id ? AppTheme.ACCENT_DARK : AppTheme.TEXT_SUB)
        .layoutWeight(1).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
        .textAlign(TextAlign.Start)
    }.width('100%').constraintSize({ minHeight: 42 }).padding({ left: 4, right: 6, top: 9, bottom: 9 })
      .borderRadius(10)
      .backgroundColor(this.vm.selected === id ? AppTheme.CARD : Color.Transparent)
      .alignItems(VerticalAlign.Center)
      .id(`square-category-${id}`)
      .accessibilityGroup(true).accessibilityText(name)
      .accessibilitySelected(this.vm.selected === id)
      .onClick((): void => { this.select(id); })
  }
  @Builder
  Forum(item: SquareForum, showDivider: boolean) {
    Column() {
      Row({ space: 10 }) {
        ForumAvatarImage({ url: item.avatar, forumName: item.name, avatarSize: 40, radius: forumAvatarRadius(40) })
        Column({ space: 4 }) {
          Text(item.name.endsWith('吧') ? item.name : `${item.name}吧`).fontSize(14.5)
            .fontWeight(FontWeight.Medium).fontColor(AppTheme.TEXT_MAIN)
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          if (this.forumMetaText(item).length > 0) {
            Text(this.forumMetaText(item))
              .fontSize(12).fontColor(AppTheme.TEXT_SUB).fontFeature('"tnum" 1')
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          }
        }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        if (item.followId() > 0) {
          FollowButton({ kind: 'forum', targetId: item.followId(), targetName: item.name, flatStyle: true })
            .flexShrink(0)
        }
      }.width('100%').padding({ left: 12, right: 12, top: 11, bottom: 11 })
        .alignItems(VerticalAlign.Center)
        .onClick((): void => { NavigationService.openForum({ forumName: item.name }); })
      if (showDivider) {
        Divider().strokeWidth(0.5).color(AppTheme.DIVIDER).margin({ left: 62, right: 12 })
      }
    }.width('100%')
  }
  @Builder
  Subcategory(name: string) {
    Column({ space: 6 }) {
      Text(name).fontSize(14).maxLines(1)
        .fontWeight(this.vm.selectedSub === name ? FontWeight.Medium : FontWeight.Regular)
        .fontColor(this.vm.selectedSub === name ? AppTheme.ACCENT_DARK : AppTheme.TEXT_SUB)
      Row().width(20).height(2).borderRadius(1)
        .backgroundColor(this.vm.selectedSub === name ? AppTheme.ACCENT_DARK : Color.Transparent)
        .accessibilityLevel('no')
    }.constraintSize({ minHeight: 44, minWidth: 52 })
      .padding({ left: 12, right: 12, top: 8, bottom: 6 })
      .justifyContent(FlexAlign.Center).flexShrink(0)
      .id(`square-subcategory-${name}`)
      .accessibilityGroup(true).accessibilityText(name)
      .accessibilitySelected(this.vm.selectedSub === name)
      .onClick((): void => {
        this.activeForumsScroller().scrollTo({ xOffset: 0, yOffset: 0 });
        this.onTopFogChange(false);
        void this.vm.selectSub(this.context(), name);
      })
  }
  @Builder
  Subcategories() {
    Scroll(this.subcategoryScroller) {
      Row({ space: 4 }) {
        ForEach(this.vm.subcategories, (name: string) => {
          this.Subcategory(name)
        }, (name: string): string => `${this.vm.selected}-${name}`)
      }.padding({ left: 10, right: 10 })
    }.width('100%').align(Alignment.TopStart)
      .scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off)
      .id('square-subcategories')
  }
  build() {
    Row() {
      List({ space: 2 }) {
        if (this.vm.categories.length === 0) { ListItem() { this.Category('推荐', '推荐') } }
        ForEach(this.vm.categories, (item: SquareCategory) => {
          ListItem() { this.Category(item.name, item.id) }
        }, (item: SquareCategory): string => item.id)
        ListItem() {
          Column().width('100%').height(this.bottomBarOcclusion)
            .accessibilityLevel('no').hitTestBehavior(HitTestMode.None)
        }.id('square-category-bottom-occlusion')
      }.width(92).height('100%')
        .contentStartOffset(this.topInset)
        .padding({ left: 6, right: 6, top: 6 }).scrollBar(BarState.Off)
        .backgroundColor(AppTheme.SURFACE_MUTED)
        .id('square-categories')
      Column() {
        if (this.vm.subcategories.length > 0) {
          this.Subcategories()
          Divider().strokeWidth(0.5).color(AppTheme.DIVIDER)
        }
        List({ scroller: this.activeForumsScroller() }) {
        if (this.vm.error.length > 0) {
          ListItem() {
            PageState({ title: '加载失败', message: this.vm.error, actionLabel: '重试',
              onAction: (): void => { void this.vm.load(this.context(), this.vm.loaded && this.vm.hasMore); } })
          }
        }
        ForEach(this.vm.forums, (item: SquareForum, index: number) => {
          ListItem() { this.Forum(item, index < this.vm.forums.length - 1) }
        }, (item: SquareForum): string => `${this.vm.selected}-${this.vm.selectedSub}-${item.id}`)
        if (this.vm.loading) {
          ListItem() { PageState({ loading: true, message: '正在加载…' }) }
        } else if (this.vm.loaded && this.vm.forums.length === 0 && this.vm.error.length === 0) {
          ListItem() { PageState({ message: '暂无贴吧' }) }
        } else if (this.vm.hasMore && this.vm.error.length === 0) {
          ListItem() {
            PageState({ compact: true, actionLabel: '加载更多',
              onAction: (): void => { void this.vm.load(this.context(), true); } })
          }
        }
        ListItem() {
          Column().width('100%').height(this.bottomBarOcclusion)
            .accessibilityLevel('no').hitTestBehavior(HitTestMode.None)
        }.id('square-forums-bottom-occlusion')
        }.width('100%').layoutWeight(1)
        .contentStartOffset(this.vm.subcategories.length > 0 ? 0 : this.topInset)
        .scrollBar(BarState.Off)
        .onDidScroll((): void => {
          this.onTopFogChange(isTopFogTriggered(this.activeForumsScroller()));
        })
        .onReachStart((): void => { this.onTopFogChange(false); })
        .onReachEnd((): void => {
          if (this.active && this.vm.error.length === 0) { void this.vm.load(this.context(), true); }
        })
      }.layoutWeight(1).height('100%')
        .padding({ top: this.vm.subcategories.length > 0 ? this.topInset : 0 })
    }.width('100%').height('100%').alignItems(VerticalAlign.Top)
  }
}
