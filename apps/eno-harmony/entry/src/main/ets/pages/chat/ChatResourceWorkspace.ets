import { ComposerInputSession } from '../../core/messages/ComposerInputSession';
import { slowDuration } from '../../components/chat/ChatSlowmode';
import { harmonyV12String } from '../../core/HarmonyStrings';
import { HostMessageCards } from '../../components/chat/HostMessageCards';
import { ChatOwnedTaskTarget } from '../../core/chat/ChatCards';
import { UiActionButton, UiActionKind, UiIconButton } from '../../components/common/UiActions';
import { UiPanelHeading } from '../../components/common/UiNavigation';
import { UiInlineError } from '../../components/common/UiStatus';
import { uiAccessibleString } from '../../components/common/UiAccessibility';
import { UI_FONT_BODY, UI_FONT_SECONDARY, UI_RADIUS_CAPSULE, UI_SPACE_GROUP, UI_SPACE_INLINE, UI_SPACE_TIGHT,
  UI_TOUCH_TARGET_MIN, UI_ICON_SIZE_STANDARD } from '../../components/UiKit';
import { ComposerImage } from '../../components/ConversationComposer';
import { common } from '@kit.AbilityKit';
import { LengthMetrics } from '@kit.ArkUI';
import { util } from '@kit.ArkTS';
import { ChatResourceStore, ChatHostMessage, ChatHostPending } from '../../core/chat/ChatResourceStore';
import { ChatResource, ChatResourceBlock } from '../../core/chat/ChatResourceAdapter';
import { ComposerFileQueue, ComposerFile } from '../../core/attachments/ComposerFileQueue';
import { ComposerImageQueue } from '../../core/attachments/ComposerImageQueue';
import { RemoteSerializedAttachment, RemoteImageRef } from '../../core/attachments/AttachmentModels';
import { chatActionStrings, chatStrings, chatErrorText } from '../../core/chat/ChatStrings';
import { ChatHostAttachment, ChatHostMediaResolver, ChatHostMediaOpen, ChatHostThumbnailQueue } from '../../core/chat/ChatHostMedia';
import { ChatHostAttachmentRow } from '../../components/chat/ChatHostAttachmentRow';
import { ChatDraftText, consumeChatDraftText } from '../../core/chat/ChatDraftHandoff';

/** Host resource groups keep their existing path. Cloud-only topic/reaction controls are not fabricated. */
@Component
export struct ChatResourceWorkspace {
  store: ChatResourceStore | null = null;
  onTask: (target: ChatOwnedTaskTarget) => void = () => {};
  @Prop locale: string = 'zh-CN';
  @Prop @Watch('foregroundChanged') foreground: boolean = true;
  resolveHostMedia: ChatHostMediaResolver = async (_device: string, _reference: string, _thumbnail: boolean): Promise<string> => '';
  onHostMedia: ChatHostMediaOpen = (_device: string, _reference: string, _name: string, _mime: string): void => {};
  onBack: () => void = (): void => {};
  onSettings: (resource: ChatResource) => void = (_resource: ChatResource): void => {};
  @State private version: number = 0;
  private inputFocused: boolean = false;
  private restoreInputFocus: boolean = false;
  private inputSession: ComposerInputSession = new ComposerInputSession();
  @State private inputGeneration: number = 0;
  @State private draft: string = '';
  private draftRevision: number = 0;
  @State private sending: boolean = false;
  @State private error: string = '';
  @State private images: ComposerImage[] = [];
  @State private files: ComposerFile[] = [];
  private imageQueue: ComposerImageQueue = new ComposerImageQueue();
  private fileQueue: ComposerFileQueue = new ComposerFileQueue();
  private visibleIds: Set<string> = new Set();
  private atEnd: boolean = false;
  private async readVisible(): Promise<void> { try { await this.store?.markRead(Array.from(this.visibleIds), this.atEnd, this.foreground); } catch (_) {} }
  private off: (() => void) | null = null;
  private alive: boolean = false;
  private media: ChatHostThumbnailQueue | null = null;
  @State private remaining: number = 0;
  private cooldownTimer: number = -1;
  private foregroundChanged(): void { this.syncCooldown(); if (!this.foreground) this.media?.reset(); }
  private syncCooldown(): void {
    clearTimeout(this.cooldownTimer);
    const until = this.store?.cooldownDeadline() ?? 0;
    const tick = (): void => {
      this.remaining = Math.max(0, Math.ceil((until - Date.now()) / 1000));
      if (this.remaining && this.foreground) this.cooldownTimer = setTimeout(tick, 1000);
    };
    tick();
  }
  aboutToAppear(): void {
    this.alive = true;
    const store = this.store;
    this.media = new ChatHostThumbnailQueue(this.resolveHostMedia, (): boolean => this.alive && this.foreground && this.store === store && (store?.isActive() ?? false));
    this.off = this.store?.onChanged((): void => { this.version++; this.syncCooldown(); }) ?? null;
    this.syncCooldown();
    this.imageQueue.targetDevice = (): string => this.store?.adapter.deviceId ?? '';
    this.fileQueue.targetDevice = (): string => this.store?.adapter.deviceId ?? '';
    this.imageQueue.isBusy = (): boolean => this.sending;
    this.fileQueue.isBusy = (): boolean => this.sending;
    this.imageQueue.occupiedByOtherAttachments = (): number => this.files.length;
    this.fileQueue.occupiedByOtherAttachments = (): number => this.images.length;
    this.imageQueue.onChanged = (rows: ComposerImage[]): void => { this.images = rows; };
    this.fileQueue.onChanged = (rows: ComposerFile[]): void => { this.files = rows; };
  }
  aboutToDisappear(): void { clearTimeout(this.cooldownTimer); this.alive = false; this.media?.release(); this.media = null; this.off?.(); this.off = null; this.imageQueue.cancelPicking(); this.fileQueue.cancelPicking(); }
  private attachmentsAllowed(): boolean { return this.store?.resource?.blocks.find((b: ChatResourceBlock): boolean => b.primitive === 'bot-group-chat')?.data['supportsAttachments'] === true; }
  private title(): string { const value = this.store?.resource?.blocks.find((b: ChatResourceBlock): boolean => b.primitive === 'bot-group-chat')?.data['name']; return typeof value === 'string' ? value : chatStrings(this.locale).groups; }
  private async toggleLock(message: ChatHostMessage): Promise<void> {
    try {
      await this.store?.perform('lockTopic', { 'messageId': message.id, 'locked': !message.locked });
      this.error = '';
    } catch (error) { this.error = error instanceof Error ? error.message : 'CHAT_UNAVAILABLE'; }
  }

  private async send(): Promise<void> {
    const store = this.store; if (!store || this.sending || !this.imageQueue.allSettled() || !this.fileQueue.allSettled()) return;
    this.sending = true; const sent: ChatDraftText = { text: this.draft, revision: this.draftRevision };
    const attachments = this.fileQueue.readyFiles().slice();
    this.imageQueue.readyImages().forEach((image: RemoteImageRef): void => {
      const file = new RemoteSerializedAttachment(); file.id = util.generateRandomUUID(); file.name = image.originalName; file.path = image.url;
      file.mimeType = image.mimeType; file.size = image.size; file.category = 'image'; file.sha256 = image.sha256; attachments.push(file);
    });
    const imageIds = this.images.map((i: ComposerImage): string => i.localId), fileIds = this.files.map((f: ComposerFile): string => f.localId);
    try {
      await store.send(sent.text, [], util.generateRandomUUID(), attachments, (): void => {
        if (!this.alive || this.store !== store) return;
        const current: ChatDraftText = { text: this.draft, revision: this.draftRevision };
        if (current.revision === sent.revision && current.text === sent.text) {
          this.restoreInputFocus = this.inputFocused;
          this.inputGeneration = this.inputSession.advance();
        }
        this.draft = consumeChatDraftText(current, sent).text;
        this.imageQueue.removeSent(imageIds); this.fileQueue.removeSent(fileIds);
      }); this.error = '';
    }
    catch (e) { this.error = e instanceof Error ? e.message : 'CHAT_UNAVAILABLE'; }
    finally { this.sending = false; }
  }
  @Builder
  attachmentChip(name: string, remove: () => void) {
    Row() {
      Text(name).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_primary')).maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis }).constraintSize({ maxWidth: 200 }).padding({ left: UI_SPACE_GROUP })
      UiIconButton({ glyph: $r('sys.symbol.xmark'), label: uiAccessibleString(this.getUIContext(), $r('app.string.vh_remove')) + ' ' + name,
        actionEnabled: !this.sending, onAction: remove })
    }.constraintSize({ minHeight: UI_TOUCH_TARGET_MIN }).backgroundColor($r('app.color.bg_chip')).borderRadius(UI_RADIUS_CAPSULE)
  }
  build() {
    Column({ space: UI_SPACE_INLINE }) {
      Row() {
        UiIconButton({ glyph: $r('sys.symbol.chevron_left'), label: chatStrings(this.locale).back, onAction: this.onBack })
        Column() { UiPanelHeading({ heading: this.title() }) }.layoutWeight(1)
        UiIconButton({ glyph: $r('sys.symbol.arrow_clockwise'), label: chatStrings(this.locale).refresh,
          onAction: (): void => { this.store?.refresh(); } })
        if (this.version >= 0 && this.store?.resource) {
          UiIconButton({ glyph: $r('sys.symbol.gearshape'), label: chatStrings(this.locale).settings,
            onAction: (): void => { if (this.store?.resource) this.onSettings(this.store.resource); } })
        }
      }.width('100%')
      if (this.version >= 0 && this.store?.loading && !this.store.resource) {
        LoadingProgress().width(UI_ICON_SIZE_STANDARD).height(UI_ICON_SIZE_STANDARD)
      } else if (this.error || this.store?.error) {
        UiInlineError({ message: chatErrorText(this.locale, this.error || this.store?.error || ''),
          actionLabel: chatStrings(this.locale).retry,
          onAction: this.store && !this.store.resource ? (): void => { void this.store?.refresh(); } : undefined })
      }
      List({ space: 12 }) {
        ForEach(this.version >= 0 ? this.store?.messages.filter((m: ChatHostMessage): boolean => !m.threadRootId) ?? [] : [], (message: ChatHostMessage) => {
          ListItem() {
            Column({ space: UI_SPACE_INLINE }) {
              Text(message.authorName).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
              if (message.deleted || message.content) {
                Text(message.deleted ? chatStrings(this.locale).removed : message.content).fontSize(UI_FONT_BODY).fontColor($r('app.color.text_primary')).copyOption(CopyOptions.LocalDevice)
              }
              if (message.card && this.store && (message.card.kind === 'plan' || message.card.task || message.card.liveTask ||
                message.card.liveTasks?.length || message.card.process?.startedTasks?.length)) {
                HostMessageCards({ store: this.store, card: message.card, foreground: this.foreground, onTask: this.onTask })
              }
              if (message.locked) { Text($r('app.string.link162_lockedBadge')).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary')) }
              if (message.canLock && !message.deleted) {
                UiActionButton({ label: message.locked ? $r('app.string.link162_unlockTopic') : $r('app.string.link162_lockTopic'),
                  compact: true, onAction: () => { void this.toggleLock(message); } })
              }
              ForEach(message.attachments, (attachment: ChatHostAttachment) => {
                ChatHostAttachmentRow({ attachment, deviceId: this.store?.adapter.deviceId ?? '', locale: this.locale,
                  foreground: this.foreground, queue: this.media, onOpen: this.onHostMedia })
              }, (attachment: ChatHostAttachment): string => JSON.stringify([attachment.id, attachment.reference, attachment.state, attachment.category]))
            }.width('100%').padding(UI_SPACE_GROUP).alignItems(HorizontalAlign.Start)
          }.onVisibleAreaChange([0,0.5,1], (visible: boolean, ratio: number): void => { if (visible && ratio>=0.5) this.visibleIds.add(message.id); else this.visibleIds.delete(message.id); this.readVisible(); })
        }, (message: ChatHostMessage): string => message.id + JSON.stringify([message.locked, message.canLock, message.card]) +
          (message.card?.kind === 'plan' ? String(this.version) : ''))
      }.onScrollIndex((_start: number,end: number): void => { this.atEnd=end >= (this.store?.messages.filter((m: ChatHostMessage): boolean => !m.threadRootId).length ?? 0)-1; this.readVisible(); }).layoutWeight(1).width('100%')
      if (this.attachmentsAllowed()) {
        Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center, space: { main: LengthMetrics.vp(UI_SPACE_TIGHT), cross: LengthMetrics.vp(UI_SPACE_TIGHT) } }) {
          UiIconButton({ glyph: $r('sys.symbol.picture'), label: chatActionStrings(this.locale).photos, actionEnabled: !this.sending,
            onAction: (): void => { this.imageQueue.pickImages(); } })
          UiIconButton({ glyph: $r('sys.symbol.doc'), label: chatActionStrings(this.locale).files, actionEnabled: !this.sending,
            onAction: (): void => { this.fileQueue.pick(getContext(this) as common.UIAbilityContext); } })
          ForEach(this.images, (image: ComposerImage) => { this.attachmentChip(image.name, (): void => { this.imageQueue.remove(image.localId); }) }, (image: ComposerImage): string => `${image.localId}:${image.status}`)
          ForEach(this.files, (file: ComposerFile) => { this.attachmentChip(file.name, (): void => { this.fileQueue.remove(file.localId); }) }, (file: ComposerFile): string => `${file.localId}:${file.status}`)
        }.width('100%')
      }
      ForEach(this.store?.pending ?? [], (pending: ChatHostPending) => {
        Row({ space: UI_SPACE_INLINE }) {
          Text(pending.state === 'unknown' ? chatStrings(this.locale).unknown : chatErrorText(this.locale, pending.state))
            .fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary')).layoutWeight(1)
          UiActionButton({ label: chatStrings(this.locale).retry, compact: true, actionEnabled: pending.state !== 'sending',
            onAction: (): void => { this.store?.retry(pending.clientId); } })
        }.width('100%')
      }, (pending: ChatHostPending): string => pending.clientId)
      if (this.version >= 0 && this.store?.interval()) {
        Text(harmonyV12String(getContext(this), this.store?.groupData()?.['chatMode'] === 'topic' ?
          (this.remaining ? 'link162_slowmodeTopicCooldown' : 'link162_slowmodeTopicActive') :
          (this.remaining ? 'link162_slowmodeCooldown' : 'link162_slowmodeActive'),
          slowDuration(getContext(this), this.remaining || this.store!.interval()))).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
      }
      Row({ space: UI_SPACE_INLINE }) {
        ForEach([this.inputGeneration], (generation: number) => {
          TextInput({ text: this.draft, placeholder: chatStrings(this.locale).message }).layoutWeight(1)
            .id('ChatResourceWorkspace-input')
            .onFocus((): void => { this.inputFocused = true; })
            .onBlur((): void => { if (this.inputSession.accepts(generation)) this.inputFocused = false; })
            .onAppear((): void => {
              if (!this.restoreInputFocus) return;
              this.restoreInputFocus = false;
              focusControl.requestFocus('ChatResourceWorkspace-input');
            })
            .onChange((value: string): void => { if (!this.inputSession.accepts(generation)) return; this.draftRevision++; this.draft = value; })
        }, (generation: number): string => String(generation))
        UiActionButton({ label: chatStrings(this.locale).send, kind: UiActionKind.Primary,
          actionEnabled: !this.remaining && !this.sending && (!!this.draft.trim() || !!this.files.length || !!this.images.length),
          onAction: (): void => { this.send(); } })
      }.width('100%')
    }.padding(12).width('100%').height('100%').backgroundColor(Color.Transparent)
  }
}
