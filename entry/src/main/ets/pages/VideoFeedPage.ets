import { motionEdgeEffect } from '../common/appearance/MotionPolicy';
import { haptics } from '../common/appearance/Haptics';
import { PageState, ListFooter } from '../components/PageState';
import { PullRefreshHeader, PULL_REFRESH_OFFSET } from '../components/RefreshSpinner';
import { common } from '@kit.AbilityKit';
import { HdsNavDestination } from '@kit.UIDesignKit';
import { themeModeStore } from '../common/appearance/ThemeModeStore';
import { PageHeader } from '../components/PageHeader';
import { imageLoadStore } from '../common/appearance/ImageLoadStore';
import { ListDataSource } from '../model/ListDataSource';
import { VideoFeedItem } from '../model/VideoFeed';
import { NavigationService } from '../navigation/AppNavigation';
import { AppTheme } from '../theme/Theme';
import { STATUS_BAR_FALLBACK_VP, readStatusBarVp } from '../utils/SafeArea';
import { pxSourceSize } from '../utils/ImageDecodeSize';
import { VideoFeedVM } from '../viewmodel/VideoFeedVM';

@ComponentV2
export struct VideoFeedPage {
  @Local pullRefreshDragging: boolean = false;
  private refreshHapticFired: boolean = false;
  @Local vm: VideoFeedVM = new VideoFeedVM();
  @Local statusBarH: number = STATUS_BAR_FALLBACK_VP;
  @Local refreshing: boolean = false;
  private itemSource: ListDataSource<VideoFeedItem> = new ListDataSource<VideoFeedItem>();

  @Monitor('vm.items')
  private syncItemSource(): void {
    this.itemSource.sync(this.vm.items, (item: VideoFeedItem): string => item.id);
  }

  private context(): common.UIAbilityContext { return this.getUIContext().getHostContext() as common.UIAbilityContext; }
  aboutToAppear(): void {
    this.syncItemSource();
    readStatusBarVp(this.context()).then((vp: number) => { this.statusBarH = vp; }).catch(() => {});
    void this.vm.refresh(this.context());
  }
  aboutToDisappear(): void { this.vm.dispose(); }
  private async reload(): Promise<void> { await this.vm.refresh(this.context()); this.refreshing = false; }
  private open(item: VideoFeedItem): void {
    const tid: number = Number(item.id);
    if (!Number.isSafeInteger(tid) || tid <= 0) {
      this.getUIContext().getPromptAction().showToast({ message: '帖子标识超出当前导航支持范围' }); return;
    }
    NavigationService.openThreadDetail({ tid: tid, forumName: item.forumName });
  }
  @Builder
  Card(item: VideoFeedItem) {
    Column({ space: 10 }) {
      if (item.clip.cover.length > 0) {
        if (imageLoadStore.isAutoLoadOff()) {
          Text('未自动加载封面').width('100%').height(190).textAlign(TextAlign.Center)
            .fontSize(12).fontColor(AppTheme.TEXT_SUB).backgroundColor(AppTheme.SURFACE_MUTED).borderRadius(12)
        } else {
          Image(item.clip.cover).width('100%').height(190).objectFit(ImageFit.Cover).borderRadius(12)
            .sourceSize(pxSourceSize(360, 190)).autoResize(true)
        }
      }
      Text(item.title.length > 0 ? item.title : '视频帖').fontSize(16).fontColor(AppTheme.TEXT_MAIN)
        .maxLines(3).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
      if (item.authorName.length > 0 || item.forumName.length > 0) {
        Text([item.authorName, item.forumName.length > 0 ? (item.forumName.endsWith('吧') ? item.forumName : `${item.forumName}吧`) : ''].filter((value: string) => value.length > 0).join('  '))
          .fontSize(12).fontColor(AppTheme.TEXT_SUB).width('100%')
      }
    }.width('100%').padding(14).backgroundColor(AppTheme.CARD).borderRadius(16)
      .onClick(() => { this.open(item); })
  }
  @Builder
  Footer() {
    if (this.vm.items.length > 0) {
      ListFooter({ loading: this.vm.loadingMore, error: this.vm.moreError, hasMore: this.vm.canContinue,
        endText: '本次没有新视频，可下拉刷新',
        onRetry: (): void => { void this.vm.loadMore(this.context()); } })
    }
  }
  @Builder
  PullHeader() { PullRefreshHeader({ active: this.refreshing || this.pullRefreshDragging }) }

  build() {
    HdsNavDestination() {
      Column() {
        PageHeader({ title: '视频', onBack: (): void => { NavigationService.back(); } })
        Refresh({ refreshing: $$this.refreshing, builder: (): void => { this.PullHeader(); } }) {
          List({ space: 10 }) {
            if (this.vm.error.length > 0) {
              ListItem() { PageState({ compact: true, title: '加载失败', message: this.vm.error,
                actionLabel: '重试', onAction: (): void => { void this.reload(); } }) }
            }
            if (this.vm.loading && !this.vm.loaded) { ListItem() { PageState({ loading: true, message: '正在加载…' }) } }
            LazyForEach(this.itemSource, (item: VideoFeedItem) => { ListItem() { this.Card(item) } }, (item: VideoFeedItem): string => item.id)
            if (this.vm.loaded && this.vm.items.length === 0 && this.vm.error.length === 0) {
              ListItem() { PageState({ message: '暂无视频' }) }
            }
            if (this.vm.loaded) { ListItem() { this.Footer() } }
          }.width('100%').height('100%').padding({ left: 12, right: 12, top: 8 }).scrollBar(BarState.Off)
            .cachedCount(6)
            .edgeEffect(motionEdgeEffect()).onReachEnd(() => {
              if (this.vm.moreError.length === 0) { void this.vm.loadMore(this.context()); }
            })
        }.refreshOffset(PULL_REFRESH_OFFSET)
        .onStateChange((state: RefreshStatus) => {
          this.pullRefreshDragging = state === RefreshStatus.Drag || state === RefreshStatus.OverDrag;
          if (state === RefreshStatus.OverDrag) {
            if (!this.refreshHapticFired) {
              this.refreshHapticFired = true;
              haptics.refreshThreshold();
            }
          } else {
            this.refreshHapticFired = false;
          }
        }).layoutWeight(1).onRefreshing(() => { void this.reload(); })
      }.width('100%').height('100%').padding({ top: this.statusBarH }).backgroundColor(AppTheme.BG)
    }.hideTitleBar(true)
    .systemBarStyle(
      { statusBarContentColor: AppTheme.statusBarColor(themeModeStore.isDark) },
      { statusBarContentColor: AppTheme.statusBarColor(themeModeStore.isDark) }
    )
  }
}
