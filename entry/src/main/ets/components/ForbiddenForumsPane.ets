
import { AppTheme } from '../theme/Theme';
import { SettingsLayout } from '../common/appearance/SettingsLayout';
import { common } from '@kit.AbilityKit';
import { authSession } from '../auth/AuthSession';
import { ForbiddenForum } from '../model/ForbiddenForums';
import { ListDataSource } from '../model/ListDataSource';
import { ForbiddenForumsVM } from '../viewmodel/ForbiddenForumsVM';
import { threadBlockStore } from '../utils/ThreadBlockStore';
import { SettingsEntryRow, SettingsInfoRow, SettingsStatusKind, SettingsStatusLine } from './SettingsComponents';
import { SwipeDeleteButton } from './SwipeDeleteButton';

@ComponentV2
export struct ForbiddenForumsPane {
  @Event onPageStarted: () => void = (): void => {};
  @Event onPageSettled: () => void = (): void => {};
  @Require @Param vm: ForbiddenForumsVM;
  @Param unblockSeq: number = 0;
  @Param scroller: Scroller = new Scroller();
  @Param topInset: number = 0;
  @Event onScrolled: () => void = (): void => {};
  private itemSource: ListDataSource<ForbiddenForum> = new ListDataSource<ForbiddenForum>();

  @Monitor('vm.items')
  private syncItemSource(): void {
    this.itemSource.sync(this.vm.items, (item: ForbiddenForum): string => item.id);
  }

  private context(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message });
  }

  aboutToAppear(): void {
    this.syncItemSource();
    this.reload();
  }

  /** 离开面板即停掉在途准备/取消；页面销毁时还会再 dispose 一次（幂等，见 `Settings.aboutToDisappear`）。 */
  aboutToDisappear(): void {
    this.vm.dispose();
  }

  /** 读服务端列表：分页未完只合并已知项，确认全部读完才覆盖镜像 */
  private reload(): void {
    this.vm.load(this.context(), false, (): void => {}, this.onPageSettled).then((): void => {
      this.syncMirror();
    });
  }

  private syncMirror(): void {
    if (!this.vm.loaded || this.vm.error.length > 0 || !this.vm.ownsCurrentAccount()) { return; }
    const names: string[] = [];
    for (const item of this.vm.items) {
      if (item.name.length > 0) { names.push(item.name); }
    }
    void threadBlockStore.replaceBlockedForums(this.context(), names, !this.vm.hasMore && !this.vm.stalled && this.vm.pagingError.length === 0);
  }

  @Monitor('unblockSeq')
  onUnblockRequested(): void {
    if (this.unblockSeq > 0) { void this.confirmUnblock(this.vm.selectedIds); }
  }

  private async confirmUnblock(ids: string[]): Promise<void> {
    if (this.vm.prepareItems(ids)) { await this.confirmPrepared(); }
  }

  private async confirmPrepared(): Promise<void> {
    const owner: string = authSession.sessionKey();
    const context: common.UIAbilityContext = this.context();
    try {
      const confirm = await this.getUIContext().getPromptAction().showDialog({
        title: '取消屏蔽',
        message: `将取消所选 ${this.vm.preparedCount} 个吧的屏蔽，相关帖子会重新出现在推荐与关注列表中，并同步到贴吧账号。`,
        buttons: [{ text: '取消', color: AppTheme.TEXT_SUB }, { text: '取消屏蔽', color: AppTheme.DANGER_TEXT }]
      });
      if (confirm.index !== 1) { return; }
      if (!this.vm.ownsCurrentAccount() || owner !== authSession.sessionKey()) { return; }
      await this.vm.executePrepared(context, async (items: ForbiddenForum[]): Promise<void> => {
        await threadBlockStore.forgetBlockedForums(context, items.map((item: ForbiddenForum): string => item.name));
      });
      if (this.vm.ownsCurrentAccount() && threadBlockStore.forumsSaveError.length > 0) {
        this.vm.actionMessage += `；${threadBlockStore.forumsSaveError}`;
      }
      if (this.vm.ownsCurrentAccount()) { this.toast(this.vm.actionMessage); }
    } catch (err) {
      if (this.vm.ownsCurrentAccount()) { this.toast('操作已取消'); }
    } finally {
      this.vm.cancelPrepared();
    }
  }

  build() {
    List({ space: 10, scroller: this.scroller }) {
      ListItem() { Row().height(Math.max(0, this.topInset - 10)).width('100%') }
      if (this.vm.items.length === 0 && (this.vm.loading || (this.vm.loaded && this.vm.error.length === 0))) {
        ListItem() {
          SettingsInfoRow({ label: this.vm.loading ? '正在读取…' : '暂无屏蔽吧', showDivider: false })
        }.backgroundColor(AppTheme.CARD).borderRadius(SettingsLayout.CARD_RADIUS)
      }
      LazyForEach(this.itemSource, (item: ForbiddenForum) => {
        ListItem() { this.ForumRow(item) }
          .swipeAction({
            end: this.vm.selecting ? undefined : (): void => { this.DeleteSwipeAction(item); },
            edgeEffect: SwipeEdgeEffect.Spring
          })
      }, (item: ForbiddenForum): string => item.id)
      ListItem() {
        Column() {
          if (this.vm.error.length > 0) {
            SettingsStatusLine({
              kind: SettingsStatusKind.ERROR,
              message: this.vm.error,
              retryLabel: '重试',
              onRetry: (): void => { this.reload(); }
            })
          }
          if (threadBlockStore.readError.length > 0) {
            SettingsStatusLine({ kind: SettingsStatusKind.ERROR, message: threadBlockStore.readError,
              retryLabel: '重新读取', onRetry: (): void => { void threadBlockStore.reload(this.context()); } })
          }
          if (threadBlockStore.forumsSaveError.length > 0) {
            SettingsStatusLine({ kind: SettingsStatusKind.ERROR, message: threadBlockStore.forumsSaveError })
          }
          this.BottomState()
          if (this.vm.actionMessage.length > 0) {
            SettingsStatusLine({ kind: SettingsStatusKind.LOADING, message: this.vm.actionMessage })
          }
        }.width('100%').padding({ bottom: SettingsLayout.PAGE_BOTTOM_GAP + (this.vm.selecting ? 84 : 0) })
      }
    }
    .width('100%').height('100%').padding({ left: SettingsLayout.PAGE_GUTTER, right: SettingsLayout.PAGE_GUTTER })
    .scrollBar(BarState.Off).cachedCount(4)
    .onDidScroll(() => { this.onScrolled(); })
    .onReachEnd(() => {
      void this.vm.load(this.context(), true, this.onPageStarted, this.onPageSettled).then((): void => { this.syncMirror(); });
    })
  }

  @Builder
  ForumRow(item: ForbiddenForum) {
    Row() {
      SettingsEntryRow({
        label: item.name.length > 0 ? (item.name.endsWith('吧') ? item.name : `${item.name}吧`) : '未知贴吧',
        summary: '',
        avatarUrl: item.avatar, avatarName: item.name,
        showChevron: false,
        showDivider: false,
        onTap: (): void => {
          if (this.vm.selecting) { this.vm.toggleItem(item.id); }
        }
      }).layoutWeight(1)
      if (this.vm.selecting) {
        Checkbox().select(this.vm.isSelected(item.id)).width(20).height(20)
          .selectedColor(AppTheme.ACCENT).unselectedColor(AppTheme.TEXT_MUTED)
          .mark({ strokeColor: AppTheme.ON_ACCENT })
          .margin({ right: 16 }).enabled(!this.vm.actionBusy)
          .accessibilityText(`选择${item.name}`)
          .onChange((selected: boolean) => {
            if (selected !== this.vm.isSelected(item.id)) { this.vm.toggleItem(item.id); }
          })
      }
    }
    .width('100%')
    .backgroundColor(AppTheme.CARD)
    .borderRadius(SettingsLayout.CARD_RADIUS)
    .clip(true)
    .enabled(!this.vm.actionBusy)
  }

  @Builder
  DeleteSwipeAction(item: ForbiddenForum) {
    SwipeDeleteButton({
      accessibilityLabel: `取消屏蔽${item.name}`,
      buttonEnabled: !this.vm.actionBusy && !this.vm.loading && !this.vm.loadingMore,
      onTap: (): void => { void this.confirmUnblock([item.id]); }
    })
  }

  @Builder
  BottomState() {
    if (this.vm.items.length > 0) {
      Row() {
        if (this.vm.loadingMore) {
          Text('正在加载…').fontSize(SettingsLayout.SUB_SIZE).fontColor(AppTheme.NOTE_TEXT)
        } else if (this.vm.pagingError.length > 0) {
          Text('加载失败，点击重试').fontSize(SettingsLayout.SUB_SIZE).fontColor(AppTheme.ACCENT)
            .onClick(() => {
              // 手动重试：清错误并请求失败的那一页（自动触底在失败期间是暂停的）
              void this.vm.retryPaging(this.context()).then((): void => { this.syncMirror(); });
            })
        } else if (this.vm.hasMore) {
          Text('点击加载更多').fontSize(SettingsLayout.SUB_SIZE).fontColor(AppTheme.ACCENT)
            .onClick(() => { void this.vm.load(this.context(), true, this.onPageStarted, this.onPageSettled).then((): void => { this.syncMirror(); }); })
        } else if (this.vm.stalled) {
          Text('暂时无法加载更多').fontSize(SettingsLayout.SUB_SIZE).fontColor(AppTheme.NOTE_TEXT)
        } else if (!this.vm.hasMore && this.vm.loaded) {
          Text('已全部加载').fontSize(SettingsLayout.SUB_SIZE).fontColor(AppTheme.NOTE_TEXT)
        }
      }
      .width('100%')
      .justifyContent(FlexAlign.Center)
      .padding({ top: 16 })
    }
  }
}
