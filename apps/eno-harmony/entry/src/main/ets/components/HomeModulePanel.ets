import { PaneSheetScrollConnection, paneSheetScroll } from './common/PaneSheetScroll';
import { UiWindowPaneSheet, uiWindowPaneSheetOptions } from './common/UiWindowPaneSheet';
import { FileMediaPlayer } from './common/FileMediaPlayer';
import { exceedsAgentNetFileLimit } from '../core/files/InlineFile';
import { saveResolvedFile } from '../core/files/WorkdirDownload';
import { attachmentPreviewKind } from '../core/chat/groupCards';
import { AutomationsPanel } from './AutomationsPanel';
import { UiListGroup, UiListRow } from './common/UiList';
import { GlassListDivider } from './common/GlassListDivider';
import { UiActionButton, UiActionKind, UiIconButton } from './common/UiActions';
import { UiInlineError } from './common/UiStatus';
import { UI_FONT_SECONDARY, UI_FONT_TITLE_S, UI_SPACE_PAGE } from './UiKit';
import { uiConfirm, uiConfirmCopy, uiToast } from './common/UiOverlay';
import { ChatHomePanel } from './chat/ChatHomePanel';
import { pasteboard } from '@kit.BasicServicesKit';
import { SharedTasksStore } from '../core/shared-tasks/SharedTasksStore';
import { SharedTasksPanel } from './shared-tasks/SharedTasksPanel';
import { SharedTaskAccess } from '../core/shared-tasks/SharedTaskAccess';
import { createSharedTaskLabels } from './shared-tasks/SharedTaskStrings';
import { fileIo } from '@kit.CoreFileKit';
import { readStr, recordOrEmpty } from '../core/tasks/TaskModels';
import { common } from '@kit.AbilityKit';
import { image } from '@kit.ImageKit';
import { util } from '@kit.ArkTS';
import { AppServices } from '../core/AppServices';
import { harmonyV12String } from '../core/HarmonyStrings';
import { ProjectStore } from '../core/projects/ProjectStore';
import { ChatStore } from '../core/chat/ChatStore';
import { ChatAttachmentPicker } from '../core/chat/ChatAttachmentPicker';
import { createChatAuthenticatedRequest } from '../core/chat/ChatAuthenticatedRequest';
import { AppConfig } from '../AppConfig';
import { ChatOwnedTaskTarget } from '../core/chat/ChatCards';
import { ChatWorkspace } from '../pages/chat/ChatWorkspace';
import { ProjectSettingsPanel } from './projects/ProjectSettingsPanel';
import { createProjectLabels } from './projects/ProjectStrings';
import { pickImageUris } from '../core/attachments/ImagePicker';
import { readFileBytes } from '../core/attachments/ImagePreprocess';
import { OwnedHostMedia } from '../core/attachments/OwnedHostMedia';
import { TeammateRosterEntry } from '../core/tasks/TeammateRoster';

export interface HomeGroupReturn {
  deviceId: string;
  groupId: string;
  restoreDrawer: boolean;
}

export class HomeModuleRequest {
  restoreProject: boolean = false;
  kind: string = ''; // chat/shared/project
  deviceId: string = '';
  sessionId: string = '';
  invitation: string = '';
  groupId: string = '';
  cloudRoomId: string = '';
  passiveGroupRestore: boolean = false;
  presentationId: number = 0;
  restoreDrawer: boolean = false;
  returnGroup?: HomeGroupReturn;
  projectKey: string = '';
  title: string = '';
  create: boolean = false;
  /** chat：首页「+ → 新建群聊」的一次性进入令牌，0 表示不自动进入新建群聊。 */
  createToken: number = 0;
}

/** Native detail content; parent owns the same single node across folding changes. */
@Component
export struct HomeModulePanel {
  @Prop passiveGroupRestore: boolean = false;
  onRestoredInteraction: () => void = (): void => {};
  @Prop conversationDetail: boolean = false;
  @Prop conversationKeyboardInset: number = 0;
  @Prop conversationBottomInset: number = 0;
  @Prop @Watch('configure') request: HomeModuleRequest = new HomeModuleRequest();
  registerBack: (handler: (() => boolean) | undefined) => void = () => {};
  onToggleConversationDrawer?: () => void;
  onUnavailableRestore: () => void = (): void => {};
  onGroupSelection: (device: string, group: string) => void = (): void => {};
  onClose: () => void = (): void => {};
  onGuestOpened?: (device: string, session: string) => void;
  onOpenTask: (device: string, session: string, message?: string) => void = (): void => {};
  onProjectSaved: (device: string, projectKey: string) => void = (): void => {};
  @Prop localCompanions: TeammateRosterEntry[] = [];
  onChooseComputer: () => void = (): void => {};
  onLocalCompanion: (entry: TeammateRosterEntry) => void = (): void => {};
  @State private revision: number = 0;
  @State private error: string = '';
  @State private chatReady: boolean = false;
  @State private sharedReady: boolean = false;
  private shared: SharedTasksStore | null = null;
  @State private settings: boolean = false;
  private mediaName: string = '';
  @State private mediaUrl: string = '';
  @State private mediaOwner: string = '';
  private hostMedia: OwnedHostMedia | null = null;
  @State private choosingDirectory: boolean = false;
  @State private directoryPath: string = '~';
  @State private directoryParent: string = '';
  @State private directoryEntries: string[] = [];
  @State private directoryLoading: boolean = false;
  private directoryResolve: ((path: string) => void) | null = null;
  private directoryGeneration: number = 0;
  @State private mediaKind: string = '';
  private cloud: ChatStore | null = null;
  private picker: ChatAttachmentPicker | null = null;
  private generation: number = 0;
  private chatNavigation: number = 0;
  private alive: boolean = false;
  private foreground: boolean = true;
  private configuration: string = '';
  private off: Array<() => void> = [];
  @StorageProp('cindyLanguage') private locale: string = 'zh-CN';
  private projects: ProjectStore = new ProjectStore((device: string, channel: string, args: Object[], timeout?: number): Promise<Object | undefined> =>
    AppServices.instance.invokeOwnedModule(device, channel, args, timeout));
  private copy(key: string): string { return harmonyV12String(this.getUIContext().getHostContext(), 'v139_home_' + key); }
  aboutToAppear(): void {
    this.alive = true;
    const services = AppServices.instance;
    if (this.request.kind === 'chat') this.chatNavigation = services.cloudChat.claimNavigation();
    this.off.push(services.auth.onChanged((): void => this.configure()));
    this.off.push(services.onStatus((): void => this.configure()));
    this.off.push(services.tasks.onChanged((): void => this.configure()));
    this.off.push(services.cloudChat.onChanged((): void => {
      if (this.alive) { this.cloud = services.cloudChat.store; this.chatReady = this.cloud !== null; this.revision++; }
    }));
    this.off.push(services.onModulePush((device: string, channel: string, payload: Object | undefined): void => {
      if (channel === 'app-foreground') { this.foreground = payload === true; this.configuration = ''; this.configure(); return; }
      if (device !== this.request.deviceId) return;
      if (channel === 'link-closed') {
        this.projects.revoke(); this.configuration = ''; return;
      }
      this.projects.handlePush(device, channel);
    }));
    this.configure();
  }
  aboutToDisappear(): void {
    this.alive = false; this.generation++;
    this.hostMedia?.dispose(); this.hostMedia = null; this.mediaUrl = ''; this.mediaOwner = '';
    this.finishDirectory('');
    for (const off of this.off) off(); this.off = [];
    this.picker?.dispose(); this.picker = null;
    this.projects.dispose();
    if (this.chatNavigation > 0) AppServices.instance.cloudChat.releaseNavigation(this.chatNavigation);
  }
  private configure(): void {
    if (!this.alive) return;
    const services = AppServices.instance;
    const device = services.tasks.deviceList.find((row): boolean => row.deviceId === this.request.deviceId);
    const online = this.foreground && services.client.getStatus() === 'online'
      && device?.online === true && device.remoteControlEnabled;
    const key = JSON.stringify([services.moduleScope, this.request.kind, this.request.deviceId,
      this.request.projectKey, online, this.foreground]);
    if (this.configuration === key) return;
    this.configuration = key; this.generation++;
    this.mediaUrl = ''; this.mediaOwner = ''; this.error = '';
    this.hostMedia?.dispose(); this.hostMedia = services.createOwnedHostMedia();
    this.projects.configure(services.moduleScope, this.request.deviceId, online);
    this.projects.setVisible(this.request.kind === 'project' && this.foreground);
    if (this.request.kind === 'chat' && services.auth.isLoggedIn && this.foreground) void this.prepareChat();
    if (this.request.kind === 'shared' && services.auth.isLoggedIn && this.foreground) void this.prepareShared();
    this.revision++;
  }
  private async prepareShared(): Promise<void> {
    const generation = this.generation;
    try {
      const store = await AppServices.instance.prepareSharedTasks();
      if (!this.alive || generation !== this.generation) return;
      this.shared = store; this.sharedReady = true; this.revision++;
    } catch (_error) { if (this.alive && generation === this.generation) this.error = this.copy('unavailable'); }
  }
  private async prepareChat(): Promise<void> {
    const generation = this.generation;
    const services = AppServices.instance;
    const epoch = services.auth.sessionEpoch;
    const current = (): boolean => this.alive && generation === this.generation && epoch === services.auth.sessionEpoch;
    this.error = '';
    try {
      const store = await services.cloudChat.prepare(); if (!current()) return;
      this.cloud = store; this.chatReady = true;
      if (!this.request.groupId && !this.request.cloudRoomId) await store.loadConversations();
      if (current()) this.revision++;
    } catch (_error) { if (current()) this.error = this.copy('unavailable'); }
  }
  private async exportAttachment(url: string, name: string, current: () => boolean): Promise<void> {
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    await saveResolvedFile(context, url, name, current);
  }

  private saveFailure(error?: Error): void {
    const context = this.getUIContext();
    if (error && exceedsAgentNetFileLimit(error.message)) {
      uiToast(context, harmonyV12String(context.getHostContext(), 'v170_agent_net_file_limit'));
    } else {
      uiToast(context, error?.message === 'DOWNLOAD_LIMIT' ? $r('app.string.workdir_download_limit') : $r('app.string.vh_failed'));
    }
  }

  private async preview(room: string, id: string, save: boolean = false): Promise<void> {
    const generation = this.generation;
    const owner = this.mediaScope();
    const current = (): boolean => this.alive && generation === this.generation && !!owner && owner === this.mediaScope();
    let saving = save;
    try {
      const media = await AppServices.instance.cloudChat.api?.media(room, id);
      if (!current()) return;
      const kind = media ? attachmentPreviewKind(media.name, media.type) : '';
      saving = save || kind === 'file';
      if (!media?.url) {
        if (saving) this.saveFailure();
        return;
      }
      if (saving) {
        await this.exportAttachment(media.url, media.name, current);
        return;
      }
      await this.openResolvedMedia(kind, media.url, media.type, owner, media.name);
    } catch (error) {
      if (!current()) return;
      if (saving) this.saveFailure(error as Error);
      else this.error = this.copy('unavailable');
    }
  }
  private mediaScope(): string {
    const auth = AppServices.instance.auth;
    return auth.isLoggedIn ? JSON.stringify([auth.cacheAccountId, auth.sessionEpoch]) : '';
  }
  private async previewHost(device: string, reference: string, name: string, mime: string, save: boolean = false): Promise<void> {
    const generation = this.generation, owner = this.mediaScope(), resolver = this.hostMedia;
    if (!owner) return;
    const kind = attachmentPreviewKind(name, mime);
    const saving = save || kind === 'file';
    if (!resolver) {
      if (saving) this.saveFailure();
      return;
    }
    const current = (): boolean => this.alive && generation === this.generation && owner === this.mediaScope();
    try {
      const source = await resolver.resolve(device, reference, false); if (!current()) return;
      if (saving) await this.exportAttachment(source, name, current);
      else await this.openResolvedMedia(kind, source, mime, owner, name);
    } catch (error) {
      if (!current()) return;
      if (saving) this.saveFailure(error as Error);
      else this.error = error instanceof Error && exceedsAgentNetFileLimit(error.message)
        ? harmonyV12String(this.getUIContext().getHostContext(), 'v170_agent_net_file_limit') : this.copy('unavailable');
    }
  }
  private async openResolvedMedia(kind: string, url: string, mime: string, owner: string, name: string): Promise<void> {
    if (kind === 'image' || kind === 'video' || kind === 'audio') {
      this.mediaName = name; this.mediaKind = kind; this.mediaOwner = owner; this.mediaUrl = url;
      return;
    }
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    await context.startAbility({ action: 'ohos.want.action.viewData', uri: url, type: mime || 'application/octet-stream' });
  }
  private chooseDirectory(): Promise<string> {
    if (this.directoryResolve) return Promise.resolve('');
    this.choosingDirectory = true;
    void this.loadDirectory('~');
    return new Promise<string>((resolve) => { this.directoryResolve = resolve; });
  }
  private finishDirectory(path: string): void {
    this.directoryGeneration++; this.choosingDirectory = false;
    const resolve = this.directoryResolve; this.directoryResolve = null; resolve?.(path);
  }
  private async loadDirectory(path: string): Promise<void> {
    const generation = ++this.directoryGeneration, scope = AppServices.instance.moduleScope;
    const device = this.request.deviceId;
    this.directoryLoading = true; this.error = '';
    try {
      const request: Record<string, Object> = {}; request['path'] = path;
      const row = recordOrEmpty(await AppServices.instance.invokeOwnedModule(device, 'fs:list-dir', [request]));
      if (!this.alive || generation !== this.directoryGeneration || scope !== AppServices.instance.moduleScope) return;
      this.directoryPath = readStr(row, 'resolvedPath'); this.directoryParent = readStr(row, 'parent');
      const entries = row['entries']; this.directoryEntries = [];
      if (Array.isArray(entries)) this.directoryEntries = (entries as Object[]).filter((entry: Object): boolean => {
        const item = recordOrEmpty(entry); return (readStr(item, 'kind') || 'dir') === 'dir';
      }).map((entry: Object): string => readStr(recordOrEmpty(entry), 'path')).filter((value: string): boolean => value.length > 0);
    } catch (_error) { if (this.alive && generation === this.directoryGeneration) this.error = this.copy('unavailable'); }
    finally { if (this.alive && generation === this.directoryGeneration) this.directoryLoading = false; }
  }
  private readonly directoryScroller: Scroller = new Scroller();

  @Builder
  private directoryOverlay() {
    UiWindowPaneSheet({ heading: createProjectLabels(this.locale).directory, scrollBody: false,
      onRequestClose: (): void => this.finishDirectory(''),
      nestedContent: (scroll: PaneSheetScrollConnection): void => { this.directoryPicker(scroll); } })
  }

  @Builder
  private directoryPicker(scroll: PaneSheetScrollConnection) {
    Column({ space: 12 }) {
      Text(this.directoryPath).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_primary')).maxLines(2).width('100%')
      if (this.directoryLoading) { LoadingProgress().width(28).height(28) }
      if (this.directoryParent) {
        UiActionButton({ label: '..', onAction: (): void => { void this.loadDirectory(this.directoryParent); } })
      }
      Scroll(this.directoryScroller) {
        Column() {
          if (this.directoryEntries.length > 0) {
            UiListGroup({ heading: '', headingHidden: true }) {
              ForEach(this.directoryEntries, (path: string, index: number) => {
                if (index > 0) GlassListDivider({ start: UI_SPACE_PAGE })
                UiListRow({
                  label: path.slice(path.lastIndexOf('/') + 1) || path,
                  showChevron: true,
                  onRowClick: (): void => { void this.loadDirectory(path); },
                })
              }, (path: string): string => path)
            }
          }
        }.width('100%').onSizeChange(() => scroll.measure())
      }.width('100%').layoutWeight(1).align(Alignment.TopStart)
        .attributeModifier(paneSheetScroll(scroll, this.directoryScroller))
      if (this.error) { UiInlineError({ message: this.error }) }
      Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.End }) {
        UiActionButton({ label: this.copy('cancel'), onAction: (): void => this.finishDirectory('') }).margin({ right: 8 })
        UiActionButton({
          label: this.copy('confirm'), kind: UiActionKind.Primary,
          actionEnabled: !this.directoryLoading && this.directoryPath.length > 0,
          onAction: (): void => this.finishDirectory(this.directoryPath),
        })
      }.width('100%').flexShrink(0)
    }.width('100%').height('100%').padding({ left: 20, right: 20, top: 8, bottom: 20 })
  }
  private async pickProjectImage(): Promise<string> {
    const generation = this.generation;
    const uris = await pickImageUris(1); if (!uris.length) return '';
    const stat = await fileIo.stat(uris[0]);
    if (stat.size <= 0 || stat.size > 20 * 1024 * 1024) throw new Error('IMAGE_TOO_LARGE');
    const bytes = await readFileBytes(uris[0]);
    if (bytes.byteLength > 20 * 1024 * 1024) throw new Error('IMAGE_TOO_LARGE');
    const source = image.createImageSource(bytes);
    const packer = image.createImagePacker();
    let bitmap: image.PixelMap | undefined;
    try {
      const info = await source.getImageInfo();
      const scale = Math.min(1, 512 / Math.max(info.size.width, info.size.height));
      bitmap = await source.createPixelMap({ desiredSize: {
        width: Math.max(1, Math.round(info.size.width * scale)),
        height: Math.max(1, Math.round(info.size.height * scale)),
      } });
      const packed = await packer.packing(bitmap, { format: 'image/jpeg', quality: 75 });
      if (!this.alive || generation !== this.generation) return '';
      if (packed.byteLength > 220000) throw new Error('IMAGE_TOO_LARGE');
      return 'data:image/jpeg;base64,' + new util.Base64Helper().encodeToStringSync(new Uint8Array(packed));
    } finally { bitmap?.release(); packer.release(); source.release(); }
  }
  private async confirm(title: string, message: string): Promise<boolean> {
    return uiConfirm(this.getUIContext(), uiConfirmCopy(title, message, this.copy('confirm'), this.copy('cancel')));
  }
  @Builder
  private content() {
    if (this.request.kind === 'automations') {
      AutomationsPanel({ onClose: this.onClose, onOpenTask: this.onOpenTask, registerBack: this.registerBack })
    } else if (this.request.kind === 'shared' && this.sharedReady) {
      SharedTasksPanel({ store: this.shared ?? undefined, labels: createSharedTaskLabels(this.locale),
        ownerDeviceId: this.request.deviceId, ownerSessionId: this.request.sessionId,
        initialInvitation: this.request.invitation, onClose: this.onClose,
        onOpenGuest: (access: SharedTaskAccess): void => {
          if (AppServices.instance.openSharedTask(access.target)) this.onGuestOpened?.(access.target.peer, access.target.sessionId);
          this.onClose();
        },
        onCopy: async (text: string): Promise<void> => {
          await pasteboard.getSystemPasteboard().setData(pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text));
        } })
    } else if (this.request.kind === 'chat' && this.chatReady) {
      ChatHomePanel({ conversationKeyboardInset: this.conversationKeyboardInset, conversationBottomInset: this.conversationBottomInset, cloudStore: this.cloud, cloudApi: AppServices.instance.cloudChat.api,
        auth: AppServices.instance.auth, secureStore: AppServices.instance.privateClientStorage,
        ownerScope: AppServices.instance.catalogOwnerScope, selectedDevice: this.request.deviceId,
        current: (): boolean => this.alive && AppServices.instance.cloudChat.ownsNavigation(this.chatNavigation)
          && this.cloud === AppServices.instance.cloudChat.store && AppServices.instance.auth.isLoggedIn,
        resourceInvoke: (device: string, channel: string, args: Object[]): Promise<Object | undefined> =>
          AppServices.instance.invokeOwnedModule(device, channel, args),
        subscribePush: (listener) => AppServices.instance.onModulePush(listener),
        subscribeStatus: (listener: (status: string) => void): (() => void) => AppServices.instance.onStatus(listener),
        relayOnline: (): boolean => AppServices.instance.client.getStatus() === 'online',
        foreground: this.foreground, locale: this.locale, region: AppConfig.region, realm: AppConfig.region,
        chatBaseUrl: AppConfig.chatApiBaseUrl, shareBaseUrl: AppConfig.shareBaseUrl, ossBaseUrl: AppConfig.ossApiBaseUrl,
        initialInvitation: this.request.invitation, title: this.request.title || this.copy('chat'),
        initialCreate: this.request.createToken, initialGroupId: this.request.groupId, initialCloudRoomId: this.request.cloudRoomId,
        onToggleConversationDrawer: this.onToggleConversationDrawer, onGroupSelection: this.onGroupSelection,
        passiveGroupRestore: this.passiveGroupRestore, onRestoredInteraction: this.onRestoredInteraction, onUnavailableRestore: this.onUnavailableRestore,
        registerBack: this.registerBack,
        localCompanions: this.localCompanions, onLocalCompanion: this.onLocalCompanion,
        deviceName: (device: string): string => AppServices.instance.tasks.getDeviceName(device),
        canControlDevice: (device: string): boolean => AppServices.instance.tasks.deviceList.some((row): boolean => row.deviceId === device && row.remoteControlEnabled),
        onOwnedTask: (target: ChatOwnedTaskTarget): void => this.onOpenTask(target.deviceId, target.sessionId, target.clientId),
        onMedia: (room: string, media: string, save?: boolean): void => { void this.preview(room, media, save); }, onClose: this.onClose,
        resolveHostMedia: (device: string, reference: string, thumbnail: boolean): Promise<string> =>
          this.hostMedia?.resolve(device, reference, thumbnail) ?? Promise.reject(new Error('OWNER_CHANGED')),
        onHostMedia: (device: string, reference: string, name: string, mime: string, save?: boolean): void => { void this.previewHost(device, reference, name, mime, save); },
        onSelectDevice: this.onChooseComputer,
        onCloudVisibility: (visible: boolean, list: boolean): void => {
          const runtime = AppServices.instance.cloudChat;
          if (runtime.ownsNavigation(this.chatNavigation)) runtime.setVisible(visible, list);
        },
      })
    } else if (this.request.kind === 'project') {
      ProjectSettingsPanel({ deviceId: this.request.deviceId, restoreProject: this.request.restoreProject, store: this.projects, projectKey: this.request.projectKey, title: this.request.title,
        create: this.request.create, deviceName: AppServices.instance.tasks.getDeviceName(this.request.deviceId),
        labels: createProjectLabels(this.locale),
        onChooseDirectory: this.request.projectKey.startsWith('remote:') ? undefined : (): Promise<string> => this.chooseDirectory(),
        onPickImage: (): Promise<string> => this.pickProjectImage(),
        onSaved: (key: string): void => this.onProjectSaved(this.request.deviceId, key), onClose: this.onClose })
    } else {
      Text(this.copy('loading')).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary')).padding(20)
    }
  }
  build() {
    Stack() {
      if (this.conversationDetail && this.chatReady && !this.choosingDirectory) {
        this.content()
      } else {
      Column() {
        // Project settings owns its title bar, including discard confirmation.
        // Chat also owns its title bar once ready.
        if (this.request.kind !== 'project' && this.request.kind !== 'automations' && !(this.request.kind === 'shared' && this.sharedReady) &&
          !(this.request.kind === 'chat' && this.chatReady && !this.choosingDirectory)) {
          Row({ space: 4 }) {
            UiIconButton({
              glyph: $r('sys.symbol.chevron_left'),
              label: this.copy('back'),
              onAction: this.onClose,
            })
            Text(this.request.title || this.copy(this.request.kind)).fontSize(UI_FONT_TITLE_S).fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.text_primary')).layoutWeight(1).maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .textAlign(TextAlign.Start)
          }.constraintSize({ minHeight: 56 }).width('100%').padding({ left: 4, right: UI_SPACE_PAGE })
            .alignItems(VerticalAlign.Center)
        }
        if (this.error) {
          if (this.request.kind === 'chat') {
            UiInlineError({
              message: this.error,
              actionLabel: this.copy('refresh'),
              onAction: (): void => { void this.prepareChat(); },
            })
          } else {
            UiInlineError({ message: this.error })
          }
        }
        Column() { if (this.revision >= 0) this.content() }.width('100%').layoutWeight(1)
      }.width('100%').height('100%').backgroundColor($r('app.color.bg_page'))
      }
      if (this.mediaUrl && this.mediaOwner && this.mediaOwner === this.mediaScope()) {
        Stack({ alignContent: Alignment.TopEnd }) {
          if (this.mediaKind === 'image') {
            Image(this.mediaUrl).width('100%').height('100%').objectFit(ImageFit.Contain)
          } else {
            FileMediaPlayer({ source: this.mediaUrl })
          }
          Row() {
            UiActionButton({ label: this.copy('back'), onAction: (): void => { this.mediaUrl = ''; } })
            if (this.mediaKind === 'image') {
              UiIconButton({ glyph: $r('sys.symbol.arrow_down_to_line'), label: harmonyV12String(this.getUIContext().getHostContext(), 'v171_saveToPhone'),
                onAction: (): void => {
                  const url = this.mediaUrl, owner = this.mediaOwner;
                  const current = (): boolean => this.alive && this.mediaUrl === url && owner === this.mediaScope();
                  void this.exportAttachment(url, this.mediaName, current).catch((error: Error): void => {
                    if (current()) this.saveFailure(error);
                  });
                } })
            }
          }.margin(UI_SPACE_PAGE)
        }.width('100%').height('100%').backgroundColor($r('app.color.bg_page'))
      }
    }.width('100%').height('100%')
    .bindContentCover($$this.choosingDirectory, this.directoryOverlay(),
      uiWindowPaneSheetOptions((): void => this.finishDirectory('')))
  }
}
