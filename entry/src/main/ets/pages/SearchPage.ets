/** 搜索页：输入、搜索历史管理与结果导航。 */

import { UiLayout } from '../common/appearance/UiLayout';
import { themeModeStore } from '../common/appearance/ThemeModeStore';
import { topBarBlurStore } from '../common/appearance/TopBarBlurStore';
import { buildHdsTitleBarBlurStyle } from '../common/appearance/TopBarBlurStyleBuilder';
import { TopBarFogScrim, isTopFogTriggered } from '../components/TopBarBlurScrim';
import { common } from '@kit.AbilityKit';
import { HdsNavDestination } from '@kit.UIDesignKit';
import { AppTheme } from '../theme/Theme';
import { SearchPageHeader } from '../components/SearchPageHeader';
import { STATUS_BAR_FALLBACK_VP, readStatusBarVp } from '../utils/SafeArea';
import {
  SearchDraftState, addSearchHistory, clearSearchHistory, loadSearchHistory, removeSearchHistory
} from '../utils/SearchHistory';
import { NavigationService, SearchResultParams } from '../navigation/AppNavigation';

@ComponentV2
export struct SearchPage {
  @Local input: string = '';
  /** 搜索历史，最近在前；进入页面与从结果页返回时都重新读一次 */
  @Local history: string[] = [];
  /** 编辑模式：防误触清空，允许单条删除或二次点击全部清空 */
  @Local private editingHistory: boolean = false;
  /** 跳转结果页期间防重复提交（连按搜索键会压两个同样的页面进栈） */
  private submitting: boolean = false;
  /** 状态栏高度（vp），见 SafeArea.ets */
  @Local statusBarH: number = STATUS_BAR_FALLBACK_VP;
  @Local private topFogVisible: boolean = false;
  private scroller: Scroller = new Scroller();

  private syncTopFog(): void {
    const next: boolean = isTopFogTriggered(this.scroller);
    if (next !== this.topFogVisible) {
      this.topFogVisible = next;
    }
  }

  private headerHeight(): number {
    return this.statusBarH + 58;
  }

  private hostContext(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  aboutToAppear(): void {
    const context: common.UIAbilityContext = this.hostContext();
    readStatusBarVp(context).then((vp: number) => {
      this.statusBarH = vp;
    }).catch(() => {
      // 拿不到就保持兜底值
    });
    this.reloadHistory();
  }

  private reloadHistory(): void {
    loadSearchHistory(this.hostContext()).then((words: string[]) => {
      this.history = words;
      if (words.length === 0) {
        this.editingHistory = false;
      }
    }).catch(() => {
      // 读失败按无历史处理
    });
  }

  /**
   * 执行搜索：trim → 空词不动作 → 记历史 → 进结果页。历史写入失败不阻断跳转（SearchHistory 内部已兜底）。
   */
  private submit(rawWord: string): void {
    if (this.submitting) {
      return;
    }
    const word: string = rawWord.trim();
    if (word.length === 0) {
      return;
    }
    this.submitting = true;
    this.editingHistory = false;
    addSearchHistory(this.hostContext(), word).then((words: string[]) => {
      this.history = words;
    }).catch(() => {
      // 历史落库失败照常搜索
    });
    this.input = word;

    NavigationService.openSearchResult({ word: word } as SearchResultParams);
    this.submitting = false;
  }

  private goBack(): void {
    NavigationService.back();
  }

  private removeHistoryWord(word: string): void {
    removeSearchHistory(this.hostContext(), word).then((words: string[]) => {
      this.history = words;
      if (words.length === 0) {
        this.editingHistory = false;
      }
    }).catch(() => {
      this.getUIContext().getPromptAction().showToast({ message: '删除失败，请重试', duration: 1600 });
    });
  }

  private clearHistory(): void {
    if (this.history.length === 0) {
      this.editingHistory = false;
      return;
    }
    clearSearchHistory(this.hostContext()).then(() => {
      this.history = [];
      this.editingHistory = false;
    }).catch(() => {
      this.getUIContext().getPromptAction().showToast({ message: '清空失败，请重试', duration: 1600 });
    });
  }

  build() {
    HdsNavDestination() {
      Stack({ alignContent: Alignment.Top }) {
        Column() {
          if (this.history.length > 0) {
            Scroll(this.scroller) {
              Column() {
                this.HistoryBlock()
              }
              .width('100%')
              .padding({ top: this.headerHeight() + 2, bottom: 24 })
              .alignItems(HorizontalAlign.Start)
            }
            .width('100%')
            .height('100%')
            .scrollBar(BarState.Off)
            .edgeEffect(EdgeEffect.Spring)
            .align(Alignment.TopStart)
            .onDidScroll((): void => { this.syncTopFog(); })
            .onReachStart((): void => { if (this.topFogVisible) { this.topFogVisible = false; } })
          }
        }
        .width('100%')
        .height('100%')
        .backgroundColor(AppTheme.BG)

        TopBarFogScrim({
          visible: this.topFogVisible && this.history.length > 0,
          coreHeight: this.headerHeight(),
          hdsPaired: true
        })
      }
      .width('100%')
      .height('100%')
      .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.TOP, LayoutSafeAreaEdge.BOTTOM])
    }
    .titleBar({
      style: buildHdsTitleBarBlurStyle(topBarBlurStore.snapshot(), true),
      content: { stackBuilder: (): void => { this.HdsTopBar(); } }
    })
    .hideBackButton(true)
    .hideTitleBar(false)
    .systemBarStyle(
      { statusBarContentColor: AppTheme.statusBarColor(themeModeStore.isDark) },
      { statusBarContentColor: AppTheme.statusBarColor(themeModeStore.isDark) }
    )
    .bindToScrollable([this.scroller])
    // 搜索前后保持顶栏原位，避免整页滑动让搜索框跟着移动。
    .systemTransition(NavigationSystemTransitionType.NONE)
    .onBackPressed((): boolean => { this.goBack(); return true; })
    .onShown(() => {
      this.editingHistory = false;
      if (SearchDraftState.dirty) {
        this.input = SearchDraftState.text;
        SearchDraftState.dirty = false;
      }
      this.reloadHistory();
    })
  }

  @Builder
  HdsTopBar() {
    Column() {
      this.TopBar()
    }
    .width('100%')
    .height('100%')
    .alignItems(HorizontalAlign.Start)
    .clip(false)
    .transition(TransitionEffect.IDENTITY)
  }

  @Builder
  TopBar() {
    SearchPageHeader({
      text: this.input,
      flatBackground: true,
      statusBarHeight: this.statusBarH,
      secondaryHeight: 0,
      onChange: (value: string): void => { this.input = value; },
      onSubmit: (): void => { this.submit(this.input); },
      onBack: (): void => { this.goBack(); }
    })
  }

  /** 搜索历史区块：与整页统一底色，编辑态防误删。 */
  @Builder
  HistoryBlock() {
    Column({ space: 12 }) {
      Row() {
        Text('搜索历史')
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(AppTheme.TEXT_MAIN)
        Blank()
        if (this.editingHistory) {
          Row({ space: 14 }) {
            Text('全部清空')
              .fontSize(13)
              .fontColor(AppTheme.TEXT_SUB)
              .padding({ top: 4, bottom: 4 })
              .accessibilityText('全部清空搜索历史')
              .id('search-history-clear-all')
              .onClick((): void => { this.clearHistory(); })
            Text('完成')
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor(AppTheme.ACCENT)
              .padding({ top: 4, bottom: 4 })
              .id('search-history-done')
              .onClick((): void => { this.editingHistory = false; })
          }
          .alignItems(VerticalAlign.Center)
        } else {
          Row() {
            SymbolGlyph($r('sys.symbol.trash'))
              .fontSize(16).maxFontScale(1)
              .fontColor([AppTheme.TEXT_MUTED])
          }
          .width(28).height(28)
          .justifyContent(FlexAlign.Center).alignItems(VerticalAlign.Center)
          .responseRegion({ x: -6, y: -6, width: 40, height: 40 })
          .accessibilityGroup(true)
          .accessibilityText('编辑搜索历史')
          .id('search-history-edit')
          .onClick((): void => { this.editingHistory = true; })
        }
      }
      .width('100%')
      .constraintSize({ minHeight: 28 })
      .alignItems(VerticalAlign.Center)
      .id('search-history-heading')

      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(this.history, (word: string) => {
          Row({ space: 6 }) {
            Text(word)
              .fontSize(14)
              .fontColor(AppTheme.TEXT_MAIN)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .flexShrink(1)
            if (this.editingHistory) {
              SymbolGlyph($r('sys.symbol.xmark'))
                .fontSize(11).maxFontScale(1)
                .fontColor([AppTheme.TEXT_MUTED])
                .flexShrink(0)
            }
          }
          .constraintSize({ maxWidth: '100%', minHeight: 30 })
          .padding({ left: 12, right: this.editingHistory ? 9 : 12, top: 5, bottom: 5 })
          .borderRadius(15)
          .backgroundColor(AppTheme.CARD)
          .margin({ right: 10, bottom: 10 })
          .id('search-history-tag')
          .justifyContent(FlexAlign.Center)
          .alignItems(VerticalAlign.Center)
          .accessibilityText(this.editingHistory ? `删除历史词 ${word}` : word)
          .onClick((): void => {
            if (this.editingHistory) {
              this.removeHistoryWord(word);
            } else {
              this.input = word;
              this.submit(word);
            }
          })
        }, (word: string) => `${word}_${this.editingHistory ? 1 : 0}`)
      }
      .width('100%')
    }
    .width('100%')
    .padding({ left: UiLayout.PAGE_GUTTER, right: UiLayout.PAGE_GUTTER })
    .alignItems(HorizontalAlign.Start)
  }
}
