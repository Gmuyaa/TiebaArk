/** 个人资料编辑页：设置页同款顶部头像更换 + 七项资料卡片 + 昵称/简介修改弹窗。 */

import { common } from '@kit.AbilityKit';
import { pasteboard } from '@kit.BasicServicesKit';
import { HdsNavDestination } from '@kit.UIDesignKit';
import { themeModeStore } from '../common/appearance/ThemeModeStore';
import { authSession } from '../auth/AuthSession';
import { AuthSnapshot } from '../auth/AuthModel';
import { AvatarCrop } from '../model/AvatarUpload';
import { portraitUrl } from '../model/ThreadDetail';
import { UserProfileInfo } from '../model/UserProfile';
import { NavigationService, ProfileEditParams } from '../navigation/AppNavigation';
import { AppTheme } from '../theme/Theme';
import { CardSurfaceStyle } from '../common/appearance/CardSurfaceStyle';
import { SettingsLayout } from '../common/appearance/SettingsLayout';
import { UiLayout } from '../common/appearance/UiLayout';
import { topBarBlurStore } from '../common/appearance/TopBarBlurStore';
import { buildHdsTitleBarBlurStyle } from '../common/appearance/TopBarBlurStyleBuilder';
import { TopBarFogScrim, isTopFogTriggered } from '../components/TopBarBlurScrim';
import { windowBreakpoint } from '../common/appearance/WindowBreakpointStore';
import { STATUS_BAR_FALLBACK_VP, readStatusBarVp } from '../utils/SafeArea';
import { AvatarEditVM } from '../viewmodel/AvatarEditVM';
import { AvatarComponent } from '../components/AvatarComponent';
import { AvatarCropPage } from '../components/AvatarCropPage';
import { PageHeader } from '../components/PageHeader';
import {
  SettingsCard, SettingsInfoRow, SettingsStatusKind, SettingsStatusLine
} from '../components/SettingsComponents';

@ComponentV2
export struct ProfileEditPage {
  @Param routeParams: ProfileEditParams | undefined = undefined;
  @Local statusBarH: number = STATUS_BAR_FALLBACK_VP;
  @Local private topFogVisible: boolean = false;
  private scroller: Scroller = new Scroller();
  @Local avatarVm: AvatarEditVM = new AvatarEditVM();
  @Local cropOpen: boolean = false;
  @Local editField: '' | 'nickname' | 'intro' = '';
  @Local editDraft: string = '';
  @Local sexDialogOpen: boolean = false;
  @Local selectedSex: number = 0;
  @Local sexDraft: number = 0;
  @Local sexTouched: boolean = false;

  private hostContext(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  aboutToAppear(): void {
    readStatusBarVp(this.hostContext()).then((vp: number) => { this.statusBarH = vp; }).catch(() => {});
    const p: UserProfileInfo | undefined = this.routeProfile();
    this.selectedSex = (p !== undefined && p.sex > 0) ? p.sex : authSession.snapshot.sex;
  }

  aboutToDisappear(): void {
    this.avatarVm.dispose();
  }

  private showToast(message: string): void {
    try { this.getUIContext().getPromptAction().showToast({ message, duration: 2200 }); } catch (_) {}
  }

  private async copyText(label: string, value: string): Promise<void> {
    if (value.length === 0 || value === '—') { return; }
    try {
      const data: pasteboard.PasteData = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, value);
      await pasteboard.getSystemPasteboard().setData(data);
      this.showToast(`已复制${label}`);
    } catch (_) {
      this.showToast(`复制${label}失败`);
    }
  }

  private routeProfile(): UserProfileInfo | undefined {
    return this.routeParams?.profile;
  }

  private nicknameText(): string {
    const snapshot: AuthSnapshot = authSession.snapshot;
    if (snapshot.nickname.length > 0) { return snapshot.nickname; }
    const p: UserProfileInfo | undefined = this.routeProfile();
    if (p !== undefined && p.nickName.length > 0) { return p.nickName; }
    return snapshot.userName.length > 0 ? snapshot.userName : '未设置';
  }

  private tiebaIdText(): string {
    const snapshot: AuthSnapshot = authSession.snapshot;
    if (snapshot.tiebaUid.length > 0) { return snapshot.tiebaUid; }
    const p: UserProfileInfo | undefined = this.routeProfile();
    if (p !== undefined && p.tiebaUid.length > 0) { return p.tiebaUid; }
    return snapshot.userName.length > 0 ? snapshot.userName : '—';
  }

  private uidText(): string {
    const snapshot: AuthSnapshot = authSession.snapshot;
    if (snapshot.uid > 0) { return `${snapshot.uid}`; }
    const p: UserProfileInfo | undefined = this.routeProfile();
    return p !== undefined && p.uid > 0 ? `${p.uid}` : '—';
  }

  private sexText(): string {
    if (this.selectedSex === 1) { return '男'; }
    if (this.selectedSex === 2) { return '女'; }
    return this.sexTouched ? '保密' : '未设置';
  }

  private tbAgeText(): string {
    const p: UserProfileInfo | undefined = this.routeProfile();
    const age: string = (p !== undefined && p.tbAge.length > 0) ? p.tbAge : authSession.snapshot.tbAge;
    return age.length > 0 ? `${age}年` : '—';
  }

  private constellationText(): string {
    const p: UserProfileInfo | undefined = this.routeProfile();
    const c: string = (p !== undefined && p.constellation.length > 0)
      ? p.constellation : authSession.snapshot.constellation;
    return c.length > 0 ? c : '未设置';
  }

  private introText(): string {
    const p: UserProfileInfo | undefined = this.routeProfile();
    const intro: string = (p !== undefined && p.intro.length > 0)
      ? p.intro : authSession.snapshot.intro;
    return intro.length > 0 ? intro : '未填写';
  }

  private startAvatarEdit(): void {
    if (this.avatarVm.busy || this.avatarVm.preparing || this.cropOpen) { return; }
    void this.pickAvatarForCrop();
  }

  private async pickAvatarForCrop(): Promise<void> {
    await this.avatarVm.select();
    if (!this.avatarVm.ready || this.avatarVm.sourceUri().length === 0) { return; }
    if (this.avatarVm.sourceWidthPx() <= 0 || this.avatarVm.sourceHeightPx() <= 0) { return; }
    this.cropOpen = true;
  }

  private commitAvatarCrop(crop: AvatarCrop): void {
    void this.uploadCroppedAvatar(crop);
  }

  private async uploadCroppedAvatar(crop: AvatarCrop): Promise<void> {
    const uri: string = this.avatarVm.sourceUri();
    if (uri.length === 0) { return; }
    await this.avatarVm.prepare(uri, crop);
    if (!this.avatarVm.ready || this.avatarVm.error.length > 0) { return; }
    await this.avatarVm.confirmUpload(this.hostContext());
  }

  private avatarActionLabel(): string {
    if (this.avatarVm.preparing) { return '选择中…'; }
    if (this.avatarVm.submitting) { return '上传中…'; }
    if (this.avatarVm.syncing) { return '读取中…'; }
    return '修改';
  }

  private openFieldDialog(field: 'nickname' | 'intro'): void {
    this.editField = field;
    if (field === 'nickname') {
      const current: string = this.nicknameText();
      this.editDraft = current === '未设置' ? '' : current;
    } else {
      const current: string = this.introText();
      this.editDraft = current === '未填写' ? '' : current;
    }
  }

  private closeFieldDialog(): void {
    this.editField = '';
    this.editDraft = '';
  }

  private submitFieldDialog(): void {
    const trimmed: string = this.editDraft.trim();
    if (this.editField === 'nickname' && trimmed.length === 0) {
      this.showToast('请输入昵称');
      return;
    }
    const label: string = this.editField === 'nickname' ? '昵称' : '简介';
    this.closeFieldDialog();
    // 官方客户端资料文字编辑位于网页容器，原生写协议契约未取证；如实提示不伪造服务端保存。
    this.showToast(`${label}修改接口暂未接入，本次未提交到服务端`);
  }

  private openSexDialog(): void {
    this.sexDraft = (this.selectedSex === 1 || this.selectedSex === 2) ? this.selectedSex : 0;
    this.sexDialogOpen = true;
  }

  private closeSexDialog(): void {
    this.sexDialogOpen = false;
  }

  private submitSexDialog(): void {
    this.selectedSex = this.sexDraft;
    this.sexTouched = true;
    this.sexDialogOpen = false;
    this.showToast('性别修改接口暂未接入，本次未提交到服务端');
  }

  @Builder
  AvatarHeader() {
    Column({ space: 10 }) {
      Stack({ alignContent: Alignment.BottomEnd }) {
        AvatarComponent({
          url: portraitUrl(authSession.snapshot.portrait, authSession.avatarRevision),
          avatarSize: 76,
          fallbackName: this.nicknameText(),
          traceTag: 'profile-edit-avatar'
        })
        Row() {
          SymbolGlyph($r('sys.symbol.camera'))
            .fontSize(14).maxFontScale(1)
            .fontColor([AppTheme.ON_ACCENT])
        }
        .width(26)
        .height(26)
        .borderRadius(13)
        .backgroundColor(AppTheme.ACCENT)
        .border({ width: 2, color: AppTheme.BG })
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
      }
      .accessibilityGroup(true)
      .accessibilityText('点击头像更换')
      .onClick((): void => { this.startAvatarEdit(); })

      if (this.avatarActionLabel() !== '修改') {
        Text(this.avatarActionLabel())
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor(AppTheme.ACCENT_DARK)
          .padding({ left: 10, right: 10, top: 3, bottom: 3 })
          .borderRadius(10)
          .backgroundColor(AppTheme.ACCENT_LIGHT)
      }
    }
    .width('100%')
    .padding({ top: 18, bottom: 18 })
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  ProfileEditableRow(label: string, value: string, showDivider: boolean, onTap: () => void) {
    Column() {
      Row({ space: 12 }) {
        Text(label)
          .fontSize(SettingsLayout.LABEL_SIZE)
          .fontColor(AppTheme.TEXT_MAIN)
          .flexShrink(0)
        Text(value)
          .fontSize(SettingsLayout.VALUE_SIZE)
          .fontColor(AppTheme.TEXT_SUB)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .textAlign(TextAlign.End)
          .layoutWeight(1)
        SymbolGlyph($r('sys.symbol.chevron_right'))
          .fontSize(SettingsLayout.CHEVRON_SIZE)
          .maxFontScale(1)
          .fontColor([AppTheme.CHEVRON_TINT])
          .margin({ right: SettingsLayout.CHEVRON_INSET })
          .flexShrink(0)
      }
      .width('100%')
      .constraintSize({ minHeight: SettingsLayout.ROW_MIN_H })
      .padding({
        left: SettingsLayout.ROW_PAD_L,
        right: SettingsLayout.ROW_PAD_R,
        top: SettingsLayout.ROW_PAD_V,
        bottom: SettingsLayout.ROW_PAD_V
      })
      .alignItems(VerticalAlign.Center)

      if (showDivider) {
        Divider()
          .color(AppTheme.DIVIDER)
          .strokeWidth(0.5)
          .margin({ left: SettingsLayout.ROW_PAD_L })
      }
    }
    .width('100%')
    .onClick(onTap)
  }

  @Builder
  ProfileFieldsCard() {
    Column() {
      if (this.avatarVm.error.length > 0) {
        SettingsStatusLine({
          kind: SettingsStatusKind.ERROR,
          message: this.avatarVm.error,
          retryLabel: '重试',
          onRetry: (): void => { this.startAvatarEdit(); }
        })
        Divider()
          .color(AppTheme.DIVIDER)
          .strokeWidth(0.5)
          .margin({ left: SettingsLayout.ROW_PAD_L })
      }

      this.ProfileEditableRow('昵称', this.nicknameText(), true, (): void => {
        this.openFieldDialog('nickname');
      })
      SettingsInfoRow({
        label: '贴吧ID',
        value: this.tiebaIdText(),
        copyable: this.tiebaIdText() !== '—',
        showDivider: true,
        onCopy: (): void => { void this.copyText('贴吧ID', this.tiebaIdText()); }
      })
      SettingsInfoRow({
        label: 'UID',
        value: this.uidText(),
        copyable: this.uidText() !== '—',
        showDivider: true,
        onCopy: (): void => { void this.copyText('UID', this.uidText()); }
      })
      this.ProfileEditableRow('性别', this.sexText(), true, (): void => {
        this.openSexDialog();
      })
      SettingsInfoRow({
        label: '吧龄',
        value: this.tbAgeText(),
        showDivider: true
      })
      SettingsInfoRow({
        label: '星座',
        value: this.constellationText(),
        showDivider: true
      })
      this.ProfileEditableRow('简介', this.introText(), false, (): void => {
        this.openFieldDialog('intro');
      })
    }
    .width('100%')
  }

  @Builder
  SexOptionRow(label: string, value: number) {
    Row() {
      Text(label)
        .fontSize(15)
        .fontWeight(this.sexDraft === value ? FontWeight.Medium : FontWeight.Regular)
        .fontColor(this.sexDraft === value ? AppTheme.ACCENT_DARK : AppTheme.TEXT_MAIN)
        .layoutWeight(1)
      if (this.sexDraft === value) {
        SymbolGlyph($r('sys.symbol.checkmark'))
          .fontSize(16)
          .maxFontScale(1)
          .fontColor([AppTheme.ACCENT])
      }
    }
    .width('100%')
    .height(46)
    .padding({ left: 14, right: 14 })
    .borderRadius(12)
    .backgroundColor(this.sexDraft === value ? AppTheme.ACCENT_LIGHT : AppTheme.BG)
    .alignItems(VerticalAlign.Center)
    .onClick((): void => {
      this.sexDraft = value;
    })
  }

  @Builder
  SexPickerDialog() {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#66000000')
        .onClick((): void => { this.closeSexDialog(); })

      Column({ space: 16 }) {
        Text('性别')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppTheme.TEXT_MAIN)
          .width('100%')
          .textAlign(TextAlign.Start)

        Column({ space: 8 }) {
          this.SexOptionRow('男', 1)
          this.SexOptionRow('女', 2)
          this.SexOptionRow('保密', 0)
        }
        .width('100%')

        Row({ space: 12 }) {
          Blank().layoutWeight(1)
          Text('取消')
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor(AppTheme.TEXT_SUB)
            .padding({ left: 14, right: 14, top: 8, bottom: 8 })
            .borderRadius(10)
            .onClick((): void => { this.closeSexDialog(); })
          Text('保存')
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .fontColor(AppTheme.ACCENT_DARK)
            .padding({ left: 14, right: 14, top: 8, bottom: 8 })
            .borderRadius(10)
            .onClick((): void => { this.submitSexDialog(); })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
      }
      .width('86%')
      .constraintSize({ maxWidth: 380 })
      .padding(20)
      .borderRadius(20)
      .backgroundColor(AppTheme.CARD)
      .shadow(CardSurfaceStyle.elevatedSheetShadow())
    }
    .width('100%')
    .height('100%')
    .zIndex(90)
  }

  @Builder
  EditFieldDialog() {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#66000000')
        .onClick((): void => { this.closeFieldDialog(); })

      Column({ space: 16 }) {
        Text(this.editField === 'nickname' ? '昵称' : '简介')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppTheme.TEXT_MAIN)
          .width('100%')
          .textAlign(TextAlign.Start)

        if (this.editField === 'nickname') {
          TextInput({ text: this.editDraft, placeholder: '请输入昵称' })
            .width('100%')
            .height(44)
            .fontSize(15)
            .fontColor(AppTheme.TEXT_MAIN)
            .placeholderColor(AppTheme.TEXT_MUTED)
            .backgroundColor(AppTheme.BG)
            .borderRadius(12)
            .padding({ left: 12, right: 12 })
            .maxLength(30)
            .onChange((val: string): void => { this.editDraft = val; })
        } else {
          TextArea({ text: this.editDraft, placeholder: '介绍一下自己吧' })
            .width('100%')
            .height(104)
            .fontSize(15)
            .fontColor(AppTheme.TEXT_MAIN)
            .placeholderColor(AppTheme.TEXT_MUTED)
            .backgroundColor(AppTheme.BG)
            .borderRadius(12)
            .padding(12)
            .maxLength(140)
            .onChange((val: string): void => { this.editDraft = val; })
        }

        Row({ space: 12 }) {
          Blank().layoutWeight(1)
          Text('取消')
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor(AppTheme.TEXT_SUB)
            .padding({ left: 14, right: 14, top: 8, bottom: 8 })
            .borderRadius(10)
            .onClick((): void => { this.closeFieldDialog(); })
          Text('保存')
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .fontColor(AppTheme.ACCENT_DARK)
            .padding({ left: 14, right: 14, top: 8, bottom: 8 })
            .borderRadius(10)
            .onClick((): void => { this.submitFieldDialog(); })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
      }
      .width('86%')
      .constraintSize({ maxWidth: 380 })
      .padding(20)
      .borderRadius(20)
      .backgroundColor(AppTheme.CARD)
      .shadow(CardSurfaceStyle.elevatedSheetShadow())
    }
    .width('100%')
    .height('100%')
    .zIndex(90)
  }

  private headerTotalHeight(): number {
    return this.statusBarH + UiLayout.HEADER_HEIGHT;
  }

  private syncTopFog(): void {
    const next: boolean = isTopFogTriggered(this.scroller);
    if (next !== this.topFogVisible) {
      this.topFogVisible = next;
    }
  }

  @Builder
  private HdsTopBar() {
    Column() {
      PageHeader({ title: '编辑资料', topInset: this.statusBarH, onBack: (): void => { NavigationService.back(); } })
    }
    .width('100%')
    .height('100%')
    .alignItems(HorizontalAlign.Start)
    .clip(false)
    .transition(TransitionEffect.IDENTITY)
  }

  build() {
    HdsNavDestination() {
      Stack({ alignContent: Alignment.Top }) {
        Scroll(this.scroller) {
          Column() {
            this.AvatarHeader()
            SettingsCard({
              marginTop: 4,
              content: (): void => { this.ProfileFieldsCard(); }
            })
          }
          .width('100%')
          .constraintSize({ maxWidth: windowBreakpoint.readingMaxWidth() })
          .padding({
            left: SettingsLayout.PAGE_GUTTER,
            right: SettingsLayout.PAGE_GUTTER,
            top: this.headerTotalHeight(),
            bottom: SettingsLayout.PAGE_BOTTOM_GAP
          })
        }
        .width('100%')
        .height('100%')
        .align(Alignment.Top)
        .scrollBar(BarState.Off)
        .backgroundColor(AppTheme.BG)
        .onDidScroll((): void => { this.syncTopFog(); })
        .onReachStart((): void => { if (this.topFogVisible) { this.topFogVisible = false; } })

        TopBarFogScrim({
          visible: this.topFogVisible && !this.cropOpen,
          coreHeight: this.headerTotalHeight(),
          hdsPaired: true
        })
          .position({ x: 0, y: 0 })

        if (this.editField.length > 0) {
          this.EditFieldDialog()
        }

        if (this.sexDialogOpen) {
          this.SexPickerDialog()
        }

        if (this.cropOpen) {
          AvatarCropPage({
            uri: this.avatarVm.sourceUri(),
            sourceWidth: this.avatarVm.sourceWidthPx(),
            sourceHeight: this.avatarVm.sourceHeightPx(),
            statusBarH: this.statusBarH,
            onCancel: (): void => { this.cropOpen = false; },
            onDone: (crop: AvatarCrop): void => {
              this.cropOpen = false;
              this.commitAvatarCrop(crop);
            }
          })
            .zIndex(100)
        }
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
    .hideTitleBar(this.cropOpen)
    .bindToScrollable([this.scroller])
    .systemBarStyle(
      { statusBarContentColor: AppTheme.statusBarColor(this.cropOpen || themeModeStore.isDark) },
      { statusBarContentColor: AppTheme.statusBarColor(this.cropOpen || themeModeStore.isDark) }
    )
    .onBackPressed((): boolean => {
      if (this.cropOpen) {
        this.cropOpen = false;
        return true;
      }
      if (this.sexDialogOpen) {
        this.closeSexDialog();
        return true;
      }
      if (this.editField.length > 0) {
        this.closeFieldDialog();
        return true;
      }
      return false;
    })
  }
}
