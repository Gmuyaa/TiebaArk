import { common } from '@kit.AbilityKit';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import hilog from '@ohos.hilog';
import { AddThreadResponse } from '../api/ApiResponses';
import { ForumApi, ThreadListResponse } from '../api/ForumApi';
import { ThreadApi } from '../api/ThreadApi';
import { authSession } from '../auth/AuthSession';
import { UploadedPostImage, uploadedImageToken } from '../model/ImageUpload';
import { ForumTab, postableForumTabs } from '../model/ThreadList';
import { DeviceIdentity } from '../utils/DeviceIdentity';
import { prepareUploadImage } from '../utils/ImagePrepare';
import { ImageUploadVM } from './ImageUploadVM';
import { deleteForumSnapshot } from '../utils/ForumSnapshotStore';
import { cachedForumId, cachedForumTabs, ForumCacheGuard, publishForumRead } from './ForumReadCache';
import { accountWithPortrait } from './SessionOwner';

/** 标题长度区间：与发帖页输入框提示"5–31个字"、`maxLength(31)` 保持一致。 */
export const TITLE_MIN_LENGTH: number = 5;
export const TITLE_MAX_LENGTH: number = 31;
export const MAX_MEDIA_COUNT: number = 9;

export type MediaUploadState = 'idle' | 'pending' | 'uploading' | 'done' | 'failed';

/** 规范化话题名称：剥离首尾空白及多余的 `#`。 */
export function normalizeTopicName(raw: string): string {
  return raw.trim().replace(/^#+/, '').replace(/#+$/, '').trim();
}

/**
 * 组装正文：文字在前，已上传图片的 `#(pic,<id>,<w>,<h>)` 逐行追加在后。这是官方客户端的正文形态
 * （见 `model/ImageUpload.ets` 的 `uploadedImageToken`）。
 */
export function composeBodyContent(body: string, images: UploadedPostImage[]): string {
  const text: string = body.trim();
  const tokens: string[] = [];
  for (const image of images) {
    const token: string = uploadedImageToken(image);
    if (token.length > 0) { tokens.push(token); }
  }
  if (tokens.length === 0) { return text; }
  return text.length > 0 ? `${text}\n${tokens.join('\n')}` : tokens.join('\n');
}

/**
 * 话题不能只发 `topic_id`，还要以 `#话题名#` 文本出现在帖子里。取证：官方 PC 发帖页的话题是编辑器
 * 里的内联 chip（`innerText = "#" + name + "#"`），提交体只带正文、不带话题 id；话题联想接口
 * `/c/f/recommend/getSugTopic_pc` 里「常用话题」项的 `topic_id` 直接就是 `"0"`。服务端按 `#名字#`
 * 认话题，缺文本时整条被忽略。用户已在标题或正文里手打过同一个话题就不重复插。
 */
export function composeBodyWithTopic(body: string, title: string, topic: string): string {
  const name: string = normalizeTopicName(topic);
  if (name.length === 0) { return body; }
  const tag: string = `#${name}#`;
  if (title.includes(tag) || body.includes(tag)) { return body; }
  return body.length > 0 ? `${tag}\n${body}` : tag;
}

/** 发布结果：`message` 失败时是原因，成功时是提示文案。 */
export class ComposePublishResult {
  ok: boolean = false;
  message: string = '';
  /** 新帖 id；0 = 响应里没带，界面只能提示成功、无法跳转 */
  tid: number = 0;
  tidText: string = '';
}

class ResolvedForumMeta {
  id: number = 0;
  avatar: string = '';
}

/** 单一发帖编辑流草稿状态。 */
@ObservedV2
export class ComposeDraft {
  @Trace title: string = '';
  @Trace body: string = '';
  @Trace forum: string = '';
  @Trace forumId: number = 0;
  @Trace forumAvatar: string = '';
  @Trace tabId: number = 0;
  @Trace tabName: string = '';
  @Trace topic: string = '';
  @Trace topicId: number = 0;
  @Trace visibility: string = '全场景可见';
  @Trace declaration: string = '';
  @Trace media: string[] = [];
}

@ObservedV2
export class ComposeVM {
  @Trace draft: ComposeDraft = new ComposeDraft();
  @Trace picking: boolean = false;
  @Trace error: string = '';
  /** 当前所选吧的可发帖版块分区；空数组表示无分区或未选吧。 */
  @Trace forumSections: ForumTab[] = [];
  @Trace sectionsLoading: boolean = false;
  @Trace sectionsError: string = '';
  /** 发布进行中：发布按钮、编辑输入与关闭动作均让位，避免重复提交。 */
  @Trace publishing: boolean = false;
  /** 发布阶段提示（如"正在上传图片 2/3"）；空闲时为空串。 */
  @Trace publishStep: string = '';
  /** 与 `draft.media` 按下标对齐的单张图片上传状态。 */
  @Trace mediaUploadStates: MediaUploadState[] = [];
  private alive: boolean = true;
  private publishEpoch: number = 0;
  private sectionEpoch: number = 0;
  private sectionCache: Map<string, ForumTab[]> = new Map<string, ForumTab[]>();
  private forumMetaCache: Map<string, ResolvedForumMeta> = new Map<string, ResolvedForumMeta>();
  private forumApi: ForumApi = new ForumApi();
  private threadApi: ThreadApi = new ThreadApi();
  private uploader: ImageUploadVM = new ImageUploadVM();

  clearError(): void {
    if (this.error.length > 0) { this.error = ''; }
  }

  private fillUploadStates(count: number, state: MediaUploadState): MediaUploadState[] {
    const out: MediaUploadState[] = [];
    for (let i = 0; i < count; i++) { out.push(state); }
    return out;
  }

  resetMediaUploadStates(): void {
    this.mediaUploadStates = this.fillUploadStates(this.draft.media.length, 'idle');
  }

  private setMediaUploadState(index: number, state: MediaUploadState): void {
    if (index < 0 || index >= this.mediaUploadStates.length) { return; }
    const next: MediaUploadState[] = this.mediaUploadStates.slice();
    next[index] = state;
    this.mediaUploadStates = next;
  }

  removeMedia(uri: string): void {
    if (this.publishing) { return; }
    const idx: number = this.draft.media.indexOf(uri);
    if (idx < 0) { return; }
    const nextMedia: string[] = this.draft.media.slice();
    nextMedia.splice(idx, 1);
    this.draft.media = nextMedia;
    this.mediaUploadStates = this.fillUploadStates(nextMedia.length, 'idle');
    this.clearError();
  }

  moveMedia(from: number, to: number): void {
    if (this.publishing) { return; }
    const list: string[] = this.draft.media;
    if (from === to || from < 0 || to < 0 || from >= list.length || to >= list.length) { return; }
    const next: string[] = list.slice();
    const moved: string = next.splice(from, 1)[0];
    next.splice(to, 0, moved);
    this.draft.media = next;
    this.mediaUploadStates = this.fillUploadStates(next.length, 'idle');
    this.clearError();
  }

  setCustomTopic(raw: string): boolean {
    const normalized: string = normalizeTopicName(raw);
    if (normalized.length === 0) { return false; }
    this.draft.topic = normalized;
    this.draft.topicId = 0;
    this.clearError();
    return true;
  }

  clearTopic(): void {
    this.draft.topic = '';
    this.draft.topicId = 0;
    this.clearError();
  }

  /**
   * 判断用户是否产生了值得挽留的编辑内容。
   * 从某个吧点进发帖页时系统自动带入的 `initialRouteForum` 不算用户编辑，
   * 避免零输入退出也弹出「保留草稿？」弹窗。
   */
  hasUserEdits(initialRouteForum: string = ''): boolean {
    const d: ComposeDraft = this.draft;
    if (d.title.trim().length > 0 || d.body.trim().length > 0 || d.media.length > 0 ||
      d.tabId > 0 || d.topic.trim().length > 0 || d.declaration.length > 0 ||
      d.visibility !== '全场景可见') {
      return true;
    }
    const routeForum: string = initialRouteForum.trim();
    const currentForum: string = d.forum.trim();
    if (currentForum.length > 0 && currentForum !== routeForum) {
      return true;
    }
    return false;
  }

  hasContent(initialRouteForum: string = ''): boolean {
    return this.hasUserEdits(initialRouteForum);
  }

  /** 一键清空草稿；`keepForum = true` 时保留当前选中的吧与已加载版块。 */
  resetDraft(keepForum: boolean = false): void {
    if (this.publishing) { return; }
    const prevForum: string = keepForum ? this.draft.forum : '';
    const prevForumId: number = keepForum ? this.draft.forumId : 0;
    const prevForumAvatar: string = keepForum ? this.draft.forumAvatar : '';
    const next: ComposeDraft = new ComposeDraft();
    next.forum = prevForum;
    next.forumId = prevForumId;
    next.forumAvatar = prevForumAvatar;
    this.draft = next;
    this.mediaUploadStates = [];
    this.error = '';
    if (!keepForum) {
      this.sectionEpoch++;
      this.forumSections = [];
      this.sectionsError = '';
      this.sectionsLoading = false;
    }
  }

  dispose(): void {
    this.alive = false;
    this.publishEpoch++;
    this.sectionEpoch++;
    this.publishing = false;
    this.publishStep = '';
    this.sectionsLoading = false;
    this.uploader.dispose();
  }

  private rememberForumMeta(name: string, id: number, avatar: string): void {
    const existing: ResolvedForumMeta = this.forumMetaCache.get(name) ?? new ResolvedForumMeta();
    if (id > 0) { existing.id = id; }
    if (avatar.trim().length > 0) { existing.avatar = avatar.trim(); }
    this.forumMetaCache.set(name, existing);
  }

  private applySections(forumName: string, sections: ForumTab[]): void {
    if (this.draft.forum !== forumName) { return; }
    this.forumSections = sections.slice();
    this.sectionsError = '';
    this.sectionsLoading = false;
    if (this.draft.tabId > 0 && !sections.some((tab: ForumTab): boolean => tab.id === this.draft.tabId)) {
      this.draft.tabId = 0;
      this.draft.tabName = '';
    }
  }

  /**
   * 选中发布目标吧：切到不同的吧时清空旧版块分区，按需从缓存或 `frs/page` 补齐版块列表与缺失的 `forumId`。
   */
  async selectForum(context: common.UIAbilityContext | undefined, name: string, id: number,
    avatar: string = '', knownTabs?: ForumTab[]): Promise<void> {
    if (!this.alive) { return; }
    const trimmed: string = name.trim();
    if (trimmed.length === 0) { return; }
    const draft: ComposeDraft = this.draft;
    const changed: boolean = draft.forum !== trimmed;
    const cachedMeta: ResolvedForumMeta | undefined = this.forumMetaCache.get(trimmed);
    const resolvedId: number = id > 0 ? id
      : (cachedMeta !== undefined && cachedMeta.id > 0 ? cachedMeta.id : cachedForumId(trimmed));
    const resolvedAvatar: string = avatar.trim().length > 0 ? avatar.trim() : (cachedMeta?.avatar ?? '');
    draft.forum = trimmed;
    draft.forumId = resolvedId;
    if (changed || resolvedAvatar.length > 0) { draft.forumAvatar = resolvedAvatar; }
    if (changed) {
      draft.tabId = 0;
      draft.tabName = '';
    }
    this.clearError();
    if (resolvedId > 0 || resolvedAvatar.length > 0) {
      this.rememberForumMeta(trimmed, resolvedId, resolvedAvatar);
    }

    if (knownTabs !== undefined && knownTabs.length > 0) {
      const sections: ForumTab[] = postableForumTabs(knownTabs);
      this.sectionCache.set(trimmed, sections);
      this.applySections(trimmed, sections);
      if (draft.forumId > 0 || context === undefined) { return; }
    } else {
      const cachedSections: ForumTab[] | undefined = this.sectionCache.get(trimmed);
      if (cachedSections !== undefined && draft.forumId > 0) {
        this.applySections(trimmed, cachedSections);
        return;
      }
      const readCacheTabs: ForumTab[] | undefined = cachedForumTabs(trimmed);
      if (readCacheTabs !== undefined) {
        const sections: ForumTab[] = postableForumTabs(readCacheTabs);
        this.sectionCache.set(trimmed, sections);
        this.applySections(trimmed, sections);
        if (draft.forumId > 0 || context === undefined) { return; }
      }
    }

    if (context === undefined) {
      this.forumSections = [];
      this.sectionsError = '';
      this.sectionsLoading = false;
      return;
    }
    await this.fetchForumSections(context, trimmed);
  }

  async retryForumSections(context: common.UIAbilityContext): Promise<void> {
    const name: string = this.draft.forum.trim();
    if (name.length === 0) { return; }
    await this.fetchForumSections(context, name);
  }

  /** 将当前所选吧的版块分区从缓存或网络同步到界面（用于恢复草稿等场景）。 */
  syncSections(context: common.UIAbilityContext | undefined): void {
    this.sectionEpoch++;
    this.sectionsLoading = false;
    this.sectionsError = '';
    const name: string = this.draft.forum.trim();
    if (name.length === 0) {
      this.forumSections = [];
      return;
    }
    const cachedSections: ForumTab[] | undefined = this.sectionCache.get(name);
    if (cachedSections !== undefined) {
      this.applySections(name, cachedSections);
      if (this.draft.forumId > 0 || context === undefined) { return; }
    } else {
      const readCacheTabs: ForumTab[] | undefined = cachedForumTabs(name);
      if (readCacheTabs !== undefined) {
        const sections: ForumTab[] = postableForumTabs(readCacheTabs);
        this.sectionCache.set(name, sections);
        this.applySections(name, sections);
        if (this.draft.forumId > 0 || context === undefined) { return; }
      }
    }
    this.forumSections = [];
    if (context !== undefined) {
      void this.fetchForumSections(context, name);
    }
  }

  toggleSection(tab: ForumTab): void {
    if (this.publishing) { return; }
    const name: string = tab.name.trim();
    if (tab.id <= 0 || name.length === 0) { return; }
    if (this.draft.tabId === tab.id) {
      this.draft.tabId = 0;
      this.draft.tabName = '';
    } else {
      this.draft.tabId = tab.id;
      this.draft.tabName = name;
    }
    this.clearError();
  }

  private async fetchForumSections(context: common.UIAbilityContext, forumName: string): Promise<void> {
    if (!this.alive || forumName.length === 0) { return; }
    const epoch: number = ++this.sectionEpoch;
    const owner: string = authSession.sessionKey();
    this.sectionsLoading = true;
    this.sectionsError = '';
    this.forumSections = [];
    const current = (): boolean => this.alive && epoch === this.sectionEpoch &&
      owner === authSession.sessionKey() && this.draft.forum === forumName;
    try {
      const device = await DeviceIdentity.ensure(context);
      if (!current()) { return; }
      const guard: ForumCacheGuard = new ForumCacheGuard(forumName);
      const response: ThreadListResponse = await this.forumApi.fetchThreadList(device, authSession.session(), forumName, 1, 1);
      if (!current()) { return; }
      if (!response.ok) {
        this.sectionsError = response.describeFailure() || '版块分区读取失败，请重试';
        return;
      }
      publishForumRead(guard, forumName, response);
      const fetchedId: number = response.data.forum.id;
      const fetchedAvatar: string = response.data.forum.avatar;
      this.rememberForumMeta(forumName, fetchedId, fetchedAvatar);
      if (this.draft.forum === forumName) {
        if (this.draft.forumId <= 0 && fetchedId > 0) { this.draft.forumId = fetchedId; }
        if (this.draft.forumAvatar.length === 0 && fetchedAvatar.length > 0) { this.draft.forumAvatar = fetchedAvatar; }
      }
      const sections: ForumTab[] = postableForumTabs(response.data.tabs);
      this.sectionCache.set(forumName, sections);
      this.applySections(forumName, sections);
    } catch (err) {
      if (current()) { this.sectionsError = '版块分区读取失败，请重试'; }
    } finally {
      if (this.alive && epoch === this.sectionEpoch) { this.sectionsLoading = false; }
    }
  }

  async pickMedia(): Promise<void> {
    if (this.picking || this.publishing || !this.alive) { return; }
    const remaining: number = MAX_MEDIA_COUNT - this.draft.media.length;
    if (remaining <= 0) { this.error = `最多添加${MAX_MEDIA_COUNT}张图片`; return; }
    this.picking = true;
    this.error = '';
    try {
      const picker: photoAccessHelper.PhotoViewPicker = new photoAccessHelper.PhotoViewPicker();
      const selected = await picker.select({
        MIMEType: photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE,
        maxSelectNumber: remaining
      });
      if (!this.alive || selected.photoUris.length === 0) { return; }
      const merged: string[] = Array.from(new Set<string>(this.draft.media.concat(selected.photoUris)))
        .slice(0, MAX_MEDIA_COUNT);
      this.draft.media = merged;
      this.mediaUploadStates = this.fillUploadStates(merged.length, 'idle');
    } catch (err) {
      if (this.alive) { this.error = '选择图片失败，请重试'; }
    } finally {
      if (this.alive) { this.picking = false; }
    }
  }

  /**
   * 发布前的本地校验；返回空串表示可以发。只挡确定发不出去或违背平台规则的情况，
   * 不预先猜测服务端风控。
   */
  publishBlocked(): string {
    const draft: ComposeDraft = this.draft;
    if (!authSession.isLoggedIn()) { return '登录后才能发布'; }
    if (draft.forum.trim().length === 0) { return '请先选择要发布到哪个吧'; }
    if (draft.forumId <= 0) {
      return this.sectionsLoading ? '正在获取吧信息，请稍候' : '请先选择要发布到哪个吧';
    }
    const title: string = draft.title.trim();
    if (title.length === 0) { return '请输入标题'; }
    if (title.length < TITLE_MIN_LENGTH || title.length > TITLE_MAX_LENGTH) {
      return `标题需要 ${TITLE_MIN_LENGTH}–${TITLE_MAX_LENGTH} 个字`;
    }
    if (draft.body.trim().length === 0 && draft.media.length === 0) { return '请输入正文或添加图片'; }
    return '';
  }

  /**
   * 发布：校验 → 串行上传图片（逐张同步状态） → 拼正文 → 提交 `/c/c/thread/add` → 成功后清空草稿与吧缓存。
   */
  async publish(context: common.UIAbilityContext): Promise<ComposePublishResult> {
    const result: ComposePublishResult = new ComposePublishResult();
    const fail = (message: string): ComposePublishResult => {
      result.message = message;
      this.error = message;
      hilog.warn(0x0000, 'ComposeVM', 'publish failed step=%{public}s reason=%{public}s',
        this.publishStep.length > 0 ? this.publishStep : 'precheck', message);
      return result;
    };
    if (this.publishing) { return fail('正在发布中，请稍候'); }
    const blocked: string = this.publishBlocked();
    if (blocked.length > 0) { return fail(blocked); }

    const account: string = accountWithPortrait();
    if (account.length === 0) { return fail('账号信息未就绪，请稍后重试'); }
    const draft: ComposeDraft = this.draft;
    const title: string = draft.title.trim();
    const body: string = draft.body;
    const media: string[] = draft.media.slice();
    const forumName: string = draft.forum.trim();
    const fid: number = draft.forumId;
    const tabId: number = draft.tabId;
    const tabName: string = tabId > 0 ? draft.tabName.trim() : '';
    const topicId: number = draft.topicId;
    const topicName: string = draft.topic.trim();
    const isHide: string = draft.visibility === '个人主页不可见' ? '1' : '0';
    const contentStatement: string = draft.declaration;
    const mine: number = ++this.publishEpoch;
    const current = (): boolean => this.alive && mine === this.publishEpoch && account === accountWithPortrait();

    this.publishing = true;
    this.publishStep = '';
    this.error = '';
    this.mediaUploadStates = this.fillUploadStates(media.length, 'pending');
    try {
      const images: UploadedPostImage[] = [];
      for (let i = 0; i < media.length; i++) {
        if (!current()) { return fail('发布已取消'); }
        this.publishStep = `正在上传图片 ${i + 1}/${media.length}`;
        this.setMediaUploadState(i, 'uploading');
        const prepared = await prepareUploadImage(media[i], forumName, current);
        if (!current()) { return fail('发布已取消'); }
        if (prepared.cancelled) {
          this.setMediaUploadState(i, 'failed');
          return fail('图片上传已中断，请重试');
        }
        if (prepared.input === undefined) {
          this.setMediaUploadState(i, 'failed');
          return fail(prepared.message.length > 0 ? prepared.message : '图片准备失败，请重试');
        }
        await this.uploader.upload(context, prepared.input);
        if (!current()) { return fail('发布已取消'); }
        if (this.uploader.error.length > 0) {
          this.setMediaUploadState(i, 'failed');
          return fail(this.uploader.error);
        }
        const uploaded: UploadedPostImage | undefined = this.uploader.image;
        if (uploaded === undefined || uploadedImageToken(uploaded).length === 0) {
          this.setMediaUploadState(i, 'failed');
          return fail('图片上传未确认完成，请重试');
        }
        this.setMediaUploadState(i, 'done');
        const snapshot: UploadedPostImage = new UploadedPostImage();
        snapshot.id = uploaded.id;
        snapshot.width = uploaded.width;
        snapshot.height = uploaded.height;
        snapshot.previewUrl = uploaded.previewUrl;
        snapshot.localPreview = uploaded.localPreview;
        images.push(snapshot);
      }

      this.publishStep = '正在提交…';
      const content: string = composeBodyContent(composeBodyWithTopic(body, title, topicName), images);
      const device = await DeviceIdentity.ensure(context);
      if (!current()) { result.message = '发布已取消'; return result; }
      const session = authSession.session();
      const nickname: string = authSession.snapshot.nickname;
      const response: AddThreadResponse = await this.threadApi.addThread(device, session, title, content,
        fid, forumName, nickname, topicId, isHide, contentStatement, tabId, tabName);
      if (!current()) { return result; }
      if (!response.ok) {
        return fail(response.describeFailure());
      }
      result.ok = true;
      result.tid = response.result.tid;
      result.tidText = response.result.tidText;
      result.message = '发布成功';
      try { await deleteForumSnapshot(context, authSession.forumCacheUid()); } catch (err) { /* 清缓存失败不影响发布结果 */ }
      this.clearDraft();
      return result;
    } finally {
      if (mine === this.publishEpoch) {
        this.publishing = false;
        this.publishStep = '';
        this.uploader.cancel();
      }
    }
  }

  /** 发布成功后清空草稿与状态。 */
  private clearDraft(): void {
    this.draft = new ComposeDraft();
    this.mediaUploadStates = [];
    this.forumSections = [];
    this.sectionsError = '';
    this.sectionsLoading = false;
  }
}
