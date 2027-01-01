import { ChatBlock } from '../../core/chat/ChatModels';
import { ChatPluginSheet } from '../../components/chat/ChatPluginSheet';
import { uiWindowPaneSheetOptions } from '../../components/common/UiWindowPaneSheet';
import { SharePlugin, buildBotGroupPluginCard } from '../../core/chat/groupCards';
import { groupAvatarEntry } from '../../core/chat/ChatMemberAvatar';
import { ChatReadingPosition, ChatTimelineScroll } from '../../components/chat/ChatTimelineScroll';
import { SURFACE_SELECTED_OPACITY } from '../../components/common/UiSurfaceTokens';
import { brandOverlay } from '../../components/common/UiSurfaceModifiers';
import { uiAnimateState } from '../../components/UiKit';
import { chatEntryIndex } from '../../core/chat/ChatTimelinePresentation';
import { compareChatSequence } from '../../core/chat/ChatModels';
import { hostChatBody } from '../../core/chat/HostCards';
import { MessageDiagramViewer } from '../../components/MessageDiagramViewer';
import { ChatMessageBody } from '../../components/chat/ChatMessageBody';
import { ChatProcessLine } from '../../components/chat/ChatProcessLine';
import { ChatMember } from '../../core/chat/ChatModels';
import { ChatMentionSegment, chatMentionSegments } from '../../core/chat/groupCards';
import lazy { hostMentionOptions } from '../../core/chat/groupMentionPicker';
import type { GroupMentionOption } from '../../core/chat/groupMentionPicker';
import { ChatMentionDwell } from '../../core/chat/ChatMentionDwell';
import { ChatMentionPicker } from '../../components/chat/ChatMentionPicker';
import { ChatTopicRenameSheet } from '../../components/chat/ChatTopicRenameSheet';
import { uiMenuOptions } from '../../components/common/UiOverlay';
import { GROUP_QUOTE_STRIPE } from '../../components/common/UiSurfaceTokens';
import { CONVERSATION_HEADER_TITLE_MASK_HEIGHT, CONVERSATION_LIST_TOP_INSET } from '../../components/common/UiSurfaceTokens';
import { readStr, recordOrEmpty } from '../../core/tasks/TaskModels';
import { isWideSingleTaskPane } from '../TaskSplitLayout';
import { ConversationHeaderSurface, ConversationHeaderButton } from '../../components/ConversationNavigation';
import { ConversationContextSheet, conversationContextSheetOptions } from '../../components/ConversationContextSheet';
import { ConversationScaffold } from '../../components/ConversationScaffold';
import { DrawerGesture } from '../../components/common/TaskDrawer';
import { hostMemberAvatar } from '../../components/chat/settings/HostGroupSettings';
import { ChatSelectText } from '../../components/chat/ChatSelectText';
import { ChatThreadEntry } from '../../components/chat/ChatThreadEntry';
import { ThreadResponder, latestThreadResponders } from '../../core/chat/ChatTimelinePresentation';
import { ChatSwipeReply } from '../../components/chat/ChatSwipeReply';
import { ChatImageGallery } from '../../components/chat/ChatImageGallery';
import { TaskCenteredHeader } from '../TaskCenteredHeader';
import { UiPaneSheet } from '../../components/common/UiPaneSheet';
import { UiCard, UiListRow } from '../../components/common/UiList';
import { BotGroupDuoAvatar } from '../../components/companions/BotGroupDuoAvatar';
import { TeammateAvatar } from '../../components/TeammateAvatar';
import { HomeGroupRow } from '../../core/chat/HomeGroupRows';
import { TeammateRosterEntry } from '../../core/tasks/TeammateRoster';
import { GROUP_HEADER_AVATAR_SIZE, GROUP_AVATAR_SIZE, GROUP_AUTHOR_GAP,
  CHAT_SINGLE_PANE_MAX_WIDTH, GROUP_IMAGE_TILE_NARROW, GROUP_IMAGE_TILE_WIDE, GROUP_IMAGE_TILE_SINGLE } from '../../components/common/UiSurfaceTokens';
import { UI_FONT_TITLE_S, UI_FONT_CAPTION, UI_RADIUS_CONTENT, UI_SPACE_SECTION, UI_SPACE_PAGE } from '../../components/UiKit';
import { chatContinuesAuthor, chatInsertMention, chatMentionQuery } from '../../core/chat/ChatTimelinePresentation';
import { FloatingGlass } from '../../components/common/UiSurfaceModifiers';
import { ConversationAttachmentPicker } from '../../components/ComposerAttachmentActions';
import { ComposerInputSession } from '../../core/messages/ComposerInputSession';
import { slowDuration } from '../../components/chat/ChatSlowmode';
import { harmonyV12String } from '../../core/HarmonyStrings';
import { HostMessageCards } from '../../components/chat/HostMessageCards';
import { ChatOwnedTaskTarget } from '../../core/chat/ChatCards';
import { UiActionButton, UiActionKind, UiIconButton } from '../../components/common/UiActions';
import { UiPanelHeading } from '../../components/common/UiNavigation';
import { UiEmptyState, UiInlineError } from '../../components/common/UiStatus';
import { UI_FONT_BODY, UI_FONT_SECONDARY, UI_RADIUS_CAPSULE, UI_SPACE_GROUP, UI_SPACE_INLINE, UI_SPACE_TIGHT,
  UI_TOUCH_TARGET_MIN, UI_ICON_SIZE_STANDARD } from '../../components/UiKit';
import { ConversationComposer, ComposerImage } from '../../components/ConversationComposer';
import { common } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';
import { ChatResourceStore, ChatHostMessage, ChatHostPending } from '../../core/chat/ChatResourceStore';
import { ChatResource, ChatResourceBlock } from '../../core/chat/ChatResourceAdapter';
import { ComposerFileCandidate } from '../../core/attachments/ComposerFileCandidate';
import { ComposerFileQueue, ComposerFile } from '../../core/attachments/ComposerFileQueue';
import { ComposerImageQueue } from '../../core/attachments/ComposerImageQueue';
import { RemoteSerializedAttachment, RemoteImageRef } from '../../core/attachments/AttachmentModels';
import { chatActionStrings, chatStrings, chatErrorText } from '../../core/chat/ChatStrings';
import { ChatHostAttachment, ChatHostMediaResolver, ChatHostMediaOpen, ChatHostThumbnailQueue, chatHostMediaStrings } from '../../core/chat/ChatHostMedia';
import { ChatHostAttachmentRow } from '../../components/chat/ChatHostAttachmentRow';
import { ChatDraftBook, ChatDraftContent, ChatDraftEditor } from '../../core/chat/ChatDraftHandoff';

/** Host resource groups keep their existing path. Cloud-only topic/reaction controls are not fabricated. */
@Component
export struct ChatResourceWorkspace {
  @Prop localCompanions: TeammateRosterEntry[] = [];
  @Prop keyboardInset: number = 0;
  @Prop bottomInset: number = 0;
  private conversationScroller: Scroller = new Scroller();
  @Prop passiveRestore: boolean = false;
  onRestoredInteraction: () => void = (): void => {};
  private interactedAfterRestore: boolean = false;
  @State private hasNewMessages: boolean = false;
  private timelineScroll: ChatTimelineScroll = new ChatTimelineScroll();
  private returnFromTopic: string = '';
  private topicReturnPosition?: ChatReadingPosition;

  private enterTopic(id: string): void {
    if (!this.topicId) this.topicReturnPosition = this.timelineScroll.readingPosition(this.conversationScroller);
    this.returnFromTopic = id;
    this.topicId = id;
  }
  @State @Watch('updateMentionRead') private fullScreenInput: boolean = false;
  @State private paneHeight: number = 0;
  @State private dockViewport: number = 0;
  @State private editorMinimum: number = 0;
  @State private pickerViewport: number = 0;
  @State private paneWidth: number = 0;

  private changeFullScreen(open: boolean): void {
    if (open && !this.topicId) {
      this.topicReturnPosition = undefined;
      this.returnFromTopic = '';
    }
    this.restoreInputFocus = open || this.inputFocused;
    this.fullScreenInput = open;
  }
  store: ChatResourceStore | null = null;
  onTask: (target: ChatOwnedTaskTarget) => void = () => {};
  @Prop locale: string = 'zh-CN';
  @Prop @Watch('foregroundChanged') foreground: boolean = true;
  @Prop @Watch('updateMentionRead') covered: boolean = false;
  resolveHostMedia: ChatHostMediaResolver = async (_device: string, _reference: string, _thumbnail: boolean): Promise<string> => '';
  onHostMedia: ChatHostMediaOpen = (_device: string, _reference: string, _name: string, _mime: string): void => {};
  registerPaneBack: (handler: (() => boolean) | undefined) => void = () => {};
  onBack: () => void = (): void => {};
  onSettings: (resource: ChatResource) => void = (_resource: ChatResource): void => {};
  @State private version: number = 0;
  @State private inputFocused: boolean = false;
  private restoreInputFocus: boolean = false;
  private inputSession: ComposerInputSession = new ComposerInputSession();
  @State private inputGeneration: number = 0;
  @State private draft: string = '';
  private draftRevision: number = 0;
  private mentionRevision: number = 0;
  private quoteRevision: number = 0;
  drafts: ChatDraftBook = new ChatDraftBook();
  private draftKey: string = '';
  private readonly draftEditor: ChatDraftEditor = {
    content: (): ChatDraftContent => this.draftContent(),
    consumed: (next: ChatDraftContent, sent: ChatDraftContent): void => this.draftConsumed(next, sent),
  };

  private draftContent(): ChatDraftContent {
    return { text: this.draft, revision: this.draftRevision, attachments: [],
      images: this.imageQueue.images.filter((image: ComposerImage): boolean => image.status === 'ready'),
      files: this.fileQueue.files.filter((file: ComposerFile): boolean => file.status === 'ready'),
      mentions: this.mentionIds.slice(), mentionAll: false, mentionRevision: this.mentionRevision, quoteId: this.quoteId, quoteRevision: this.quoteRevision };
  }

  private applyDraft(value: ChatDraftContent): void {
    this.draft = value.text; this.draftRevision = value.revision;
    this.mentionIds = value.mentions; this.mentionRevision = value.mentionRevision; this.quoteId = value.quoteId; this.quoteRevision = value.quoteRevision;
  }

  private draftConsumed(next: ChatDraftContent, sent: ChatDraftContent): void {
    if (this.draftRevision === sent.revision && this.draft === sent.text) {
      this.restoreInputFocus = this.inputFocused;
      this.inputGeneration = this.inputSession.advance();
    }
    this.applyDraft(next);
    this.imageQueue.removeSent(sent.images.map((image: ComposerImage): string => image.localId));
    this.fileQueue.removeSent(sent.files.map((file: ComposerFile): string => file.localId));
  }

  private restoreDraft(): void {
    const store = this.store;
    if (!store) return;
    this.pickedPlugin = null;
    this.pluginPicker = false;
    this.draftKey = JSON.stringify(['host', store.owner, store.adapter.deviceId, store.groupId]);
    const draft = this.drafts.open(this.draftKey, this.draftEditor);
    this.applyDraft(draft);
    this.imageQueue.swapTray(draft.images); this.fileQueue.swapTray(draft.files);
  }

  private keepDraft(): void {
    this.flushDictation?.();
    this.imageQueue.images.filter((image: ComposerImage): boolean => image.status === 'uploading')
      .forEach((image: ComposerImage): void => this.imageQueue.remove(image.localId));
    this.fileQueue.files.filter((file: ComposerFile): boolean => file.status === 'uploading')
      .forEach((file: ComposerFile): void => this.fileQueue.remove(file.localId));
    if (this.draftKey) this.drafts.close(this.draftKey, this.draftEditor);
  }
  private flushDictation?: () => void;
  @State private pluginPicker: boolean = false;
  @State private pickedPlugin: SharePlugin | null = null;

  @Builder
  private choosePlugin() {
    ChatPluginSheet({ close: (): void => { this.pluginPicker = false; },
      onPick: (item: SharePlugin): void => { this.pickedPlugin = item; } })
  }

  @State private sending: boolean = false;
  @State private error: string = '';
  @State private images: ComposerImage[] = [];
  @State private files: ComposerFile[] = [];
  private imageQueue: ComposerImageQueue = new ComposerImageQueue();
  private fileQueue: ComposerFileQueue = new ComposerFileQueue();
  private visibleIds: Set<string> = new Set();
  @State private atEnd: boolean = false;
  private markTranscriptInteraction(): void {
    if (!this.passiveRestore || this.interactedAfterRestore) return;
    this.interactedAfterRestore = true;
    this.onRestoredInteraction();
    void this.readVisible();
    this.updateMentionRead();
  }

  private async readVisible(): Promise<void> {
    if (this.passiveRestore && !this.interactedAfterRestore) return;
    try { await this.store?.markRead(this.timelineScroll.readIds(this.visibleIds, this.atEnd), this.atEnd, this.foreground); } catch (_) {} }
  private mentionDwell: ChatMentionDwell = new ChatMentionDwell();

  private timelineCovered(): boolean {
    return this.covered || this.topicsOpen || this.mentionsOpen || this.fullScreenInput || this.attachmentMenu ||
      !!this.renameTarget || !!this.selectionText || !!this.diagramSource || this.gallery.length > 0 || this.publicImages.length > 0;
  }

  private updateMentionRead(): void {
    const store = this.store;
    if (!store || !this.alive || !this.foreground || this.timelineCovered() ||
      (this.passiveRestore && !this.interactedAfterRestore)) {
      this.mentionDwell.clear();
      return;
    }
    const mentioned = store.mentions.map((row: Record<string, Object>): string => readStr(row, 'messageId'));
    const unread = mentioned.length ? this.listedMessages().filter((message: ChatHostMessage): boolean =>
      message.kind === 'message' && !message.deleted && mentioned.includes(message.id))
      .map((message: ChatHostMessage): string => message.id) : [];
    this.mentionDwell.update(unread, (id: string): boolean => this.timelineScroll.readable(id, this.conversationScroller),
      (id: string): void => { store.markMentionRead(id).catch((): void => {}); });
  }
  private off: (() => void) | null = null;
  private alive: boolean = false;
  private media: ChatHostThumbnailQueue | null = null;
  @State private remaining: number = 0;
  private cooldownTimer: number = -1;
  private foregroundChanged(): void { this.syncCooldown(); if (!this.foreground) this.media?.reset(); this.updateMentionRead(); }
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
    this.alive = true; this.registerPaneBack((): boolean => this.handleBack());
    const store = this.store;
    this.media = new ChatHostThumbnailQueue(this.resolveHostMedia, (): boolean => this.alive && this.foreground && this.store === store && (store?.isActive() ?? false));
    this.topicChanged();
    this.off = this.store?.onChanged((): void => { this.version++; this.syncCooldown(); this.trackLatestMessage(); this.updateMentionRead(); }) ?? null;
    this.syncCooldown();
    this.imageQueue.targetDevice = (): string => this.store?.adapter.deviceId ?? '';
    this.fileQueue.targetDevice = (): string => this.store?.adapter.deviceId ?? '';
    this.imageQueue.isBusy = (): boolean => this.sending;
    this.fileQueue.isBusy = (): boolean => this.sending;
    this.imageQueue.occupiedByOtherAttachments = (): number => this.files.length;
    this.fileQueue.occupiedByOtherAttachments = (): number => this.images.length;
    this.imageQueue.onChanged = (rows: ComposerImage[]): void => { this.images = rows; };
    this.fileQueue.onChanged = (rows: ComposerFile[]): void => { this.files = rows; };
    this.restoreDraft();
  }
  aboutToDisappear(): void { clearTimeout(this.quoteTimer); this.keepDraft(); this.registerPaneBack(undefined); clearTimeout(this.cooldownTimer); this.alive = false; this.mentionDwell.clear(); this.media?.release(); this.media = null; this.off?.(); this.off = null; this.imageQueue.cancelPicking(); this.fileQueue.cancelPicking(); }
  private currentResource(): ChatResource | null {
    return this.version >= 0 ? this.store?.resource ?? null : null;
  }

  private attachmentsAllowed(): boolean { return this.currentResource()?.blocks.find((b: ChatResourceBlock): boolean => b.primitive === 'bot-group-chat')?.data['supportsAttachments'] === true; }
  private title(): string { const value = this.currentResource()?.blocks.find((b: ChatResourceBlock): boolean => b.primitive === 'bot-group-chat')?.data['name']; return typeof value === 'string' ? value : chatStrings(this.locale).groups; }
  @State @Watch('updateMentionRead') private renameTarget: ChatHostMessage | null = null;
  @State private topicMenuOpen: boolean = false;

  private async renameTopic(message: ChatHostMessage, title: string): Promise<void> {
    await this.store?.perform('renameTopic', { 'messageId': message.id, 'title': title });
  }

  private topicRoot(): ChatHostMessage | undefined {
    return this.topicId && this.version >= 0
      ? this.store?.messages.find((message: ChatHostMessage): boolean => message.id === this.topicId) : undefined;
  }

  private headerText(): string { return this.topicRoot()?.title || this.title(); }

  @Builder
  topicMenu(root: ChatHostMessage) {
    Menu() {
      MenuItem({ content: $r('app.string.g2_rename_topic') }).onClick((): void => { this.renameTarget = root; })
      if (root.canLock) {
        MenuItem({ content: root.locked ? $r('app.string.link162_unlockTopic') : $r('app.string.link162_lockTopic') })
          .onClick((): void => { void this.toggleLock(root); })
      }
      MenuItem({ content: chatStrings(this.locale).settings }).onClick((): void => this.openHeaderSettings())
    }
  }

  private async toggleLock(message: ChatHostMessage): Promise<void> {
    try {
      await this.store?.perform('lockTopic', { 'messageId': message.id, 'locked': !message.locked });
      this.error = '';
    } catch (error) { this.error = error instanceof Error ? error.message : 'CHAT_UNAVAILABLE'; }
  }

  private async sendRich(message: ChatHostMessage, value: string, clientId: string): Promise<boolean> {
    const store = this.store;
    const data = store?.groupData();
    if (!store || !data || data['archived'] || data['dissolvedAt'] || this.topicId) return false;
    const members = data['members'] as Record<string, Object>[];
    const mentions = message.authorKind === 'bot' && members.some((member: Record<string, Object>): boolean =>
      member['botId'] === message.authorBotId && member['status'] === 'active') ? [message.authorBotId] : [];
    try {
      await store.send(value, mentions, clientId, [], (): void => this.followOwnSend(store));
      return true;
    }
    catch (_error) { return false; }
  }

  private richMentions(text: string, message: ChatHostMessage): ChatMentionSegment[] {
    const people = (this.store?.groupData()?.['members'] ?? []) as Record<string, Object>[];
    const roster = people.map((row: Record<string, Object>): ChatMember => ({
      id: String(row['botId'] ?? ''), kind: String(row['actorKind'] ?? 'bot'), name: String(row['name'] ?? ''),
      ownerActorId: '', ownerName: String(row['ownerName'] ?? ''), state: String(row['status'] ?? ''), role: String(row['role'] ?? ''),
    }));
    const viewer = people.find((row: Record<string, Object>): boolean => row['isSelf'] === true);
    const audience = message.mentions?.all ? (message.mentions.allBots ? 'everyone' : 'humans')
      : message.mentions?.allBots ? 'bots' : '';
    const input: Record<string, Object> = { 'mentionAudience': audience, 'mentions': message.mentions?.botIds ?? [] };
    return chatMentionSegments(text, input, roster, String(viewer?.['botId'] ?? ''));
  }

  private processTarget(message: ChatHostMessage): ChatOwnedTaskTarget | null {
    const store = this.store, process = message.card?.process;
    if (!store || !process || process.groupId !== store.groupId || !process.sessionId || !process.clientId || !process.executionId) return null;
    const members = store.groupData()?.['members'] as Record<string, Object>[];
    const owned = members.some((member: Record<string, Object>): boolean =>
      member['botId'] === message.authorBotId && member['isOwned'] === true);
    const device = process.deviceId || store.adapter.deviceId;
    if (!owned || device !== store.adapter.deviceId) return null;
    return { deviceId: device, sessionId: process.sessionId, clientId: process.clientId, executionId: process.executionId, kind: 'process' };
  }

  private systemText(message: ChatHostMessage): string {
    const change = message.chatModeChange;
    if (!change || (change.chatMode !== 'standard' && change.chatMode !== 'topic')) return message.content;
    const context = this.getUIContext().getHostContext();
    const key = change.chatMode === 'topic' ? 'group169_mode_topic' : 'group169_mode_standard';
    const name = change.actorName?.trim() || message.authorName.trim();
    return name ? harmonyV12String(context, key + '_by', name) : harmonyV12String(context, key);
  }

  private async send(): Promise<void> {
    const store = this.store; if (!store || this.sending || !this.imageQueue.allSettled() || !this.fileQueue.allSettled()) return;
    this.sending = true; const sent = this.draftContent(), key = this.draftKey;
    const attachments = this.fileQueue.readyFiles().slice();
    this.imageQueue.readyImages().forEach((image: RemoteImageRef): void => {
      const file = new RemoteSerializedAttachment(); file.id = util.generateRandomUUID(); file.name = image.originalName; file.path = image.url;
      file.mimeType = image.mimeType; file.size = image.size; file.category = 'image'; file.sha256 = image.sha256; attachments.push(file);
    });
    try {
      await store.send(sent.text, sent.mentions.filter((id: string): boolean => this.groupMark().members.some((member: TeammateRosterEntry): boolean => member.id === id && sent.text.includes('@' + member.name))), util.generateRandomUUID(), attachments, (): void => {
        if (key === this.draftKey) this.pickedPlugin = null;
        this.drafts.consume(key, sent);
        this.followOwnSend(store);
      }, sent.quoteId, this.pickedPlugin ? buildBotGroupPluginCard(this.pickedPlugin.pluginId,
        this.pickedPlugin.scope, this.pickedPlugin.name,
          harmonyV12String(getContext(this), this.pickedPlugin.scope === 'organization' ? 'v171_organizationPlugins' : 'v171_pluginTitle')) as ChatBlock : undefined); this.error = '';
    }
    catch (e) { this.error = e instanceof Error ? e.message : 'CHAT_UNAVAILABLE'; }
    finally { this.sending = false; }
  }
  @State @Watch('updateMentionRead') private selectionText: string = '';
  @State @Watch('updateMentionRead') private diagramSource: string = '';
  @State @Watch('updateMentionRead') private gallery: ChatHostAttachment[] = [];
  @State @Watch('updateMentionRead') private publicImages: string[] = [];
  private publicImageIndex: number = 0;
  @State private galleryIndex: number = 0;
  @State private wideTimeline: boolean = false;
  @State private timelineWidth: number = 0;
  @State @Watch('topicChanged') private topicId: string = '';
  @State @Watch('updateMentionRead') private topicsOpen: boolean = false;
  @State @Watch('updateMentionRead') private mentionsOpen: boolean = false;
  @State private mentionsBusy: boolean = false;
  @State private mentionError: string = '';

  private async openMentions(): Promise<void> {
    if (this.mentionsBusy) return;
    const store = this.store;
    if (!store?.resource) return;
    this.mentionsOpen = true;
    this.mentionsBusy = true;
    this.mentionError = '';
    try {
      await store.refreshMentions();
    } catch (error) {
      this.mentionError = error instanceof Error ? error.message : 'CHAT_UNAVAILABLE';
    } finally {
      this.mentionsBusy = false;
    }
  }


  @State private quoteId: string = '';
  @State private mentionOpen: boolean = false;
  private mentionIds: string[] = [];

  @State private quoteHighlight: string = '';
  private quoteTimer: number = -1;

  private jumpToMessage(id: string): void {
    const index = this.listedMessages().findIndex((row: ChatHostMessage): boolean => row.id === id);
    if (index < 0) return;
    this.timelineScroll.release();
    this.conversationScroller.scrollToIndex(index, false, ScrollAlign.CENTER);
    clearTimeout(this.quoteTimer);
    uiAnimateState(this.getUIContext(), (): void => { this.quoteHighlight = id; });
    this.quoteTimer = setTimeout((): void => {
      uiAnimateState(this.getUIContext(), (): void => { this.quoteHighlight = ''; });
    }, 1360);
  }

  private bodyWidth(message: ChatHostMessage): number {
    const row = (this.timelineWidth || this.paneWidth) - 2 * UI_SPACE_PAGE;
    const bubble = message.isSelf ? row * 0.82 : row - GROUP_AVATAR_SIZE - GROUP_AUTHOR_GAP;
    return Math.max(0, bubble - 2 * UI_SPACE_GROUP);
  }

  private restoredReadingPosition(): ChatReadingPosition | undefined {
    const position = this.topicReturnPosition;
    return !this.topicId && position && this.messageIds().includes(position.id) ? position : undefined;
  }

  private entryIndex(): number {
    const position = this.restoredReadingPosition();
    if (position) return position.atEnd ? -1 : this.messageIds().indexOf(position.id);
    const rows = this.listedMessages();
    const incoming = rows.filter((row: ChatHostMessage): boolean =>
      row.kind === 'message' && !row.deleted && !row.isSelf && row.id !== this.topicId);
    let unread = '';
    const data = this.store?.groupData();
    if (this.topicId) {
      const count = rows.find((row: ChatHostMessage): boolean => row.id === this.topicId)?.threadUnreadCount ?? 0;
      if (count > 0) unread = incoming[Math.max(0, incoming.length - count)]?.id ?? '';
    } else {
      const readSeq = data?.['readSequence'];
      const lastReadAt = this.store?.resource?.display?.['lastReadAt'];
      unread = incoming.find((row: ChatHostMessage): boolean =>
        typeof readSeq === 'string' && readSeq !== '0' && !!row.serverSequence
          ? compareChatSequence(row.serverSequence, readSeq) > 0
          : typeof lastReadAt === 'number' && lastReadAt > 0 && row.createdAt > lastReadAt)?.id ?? '';
    }
    return chatEntryIndex(rows.map((row: ChatHostMessage): string => row.id),
      this.topicId ? '' : this.returnFromTopic, unread, !!this.topicId || data?.['hasMoreBefore'] === true);
  }

  private listedMessages(): ChatHostMessage[] {
    const rows = this.store?.messages ?? [];
    return rows.filter((row: ChatHostMessage): boolean => this.topicId ? row.id === this.topicId || row.threadRootId === this.topicId : !row.threadRootId);
  }

  private threadAvatars(message: ChatHostMessage): TeammateRosterEntry[] {
    const cached = message.responders;
    const people = cached?.length ? cached : latestThreadResponders((this.store?.messages ?? [])
      .filter((reply: ChatHostMessage): boolean => reply.threadRootId === message.id && !reply.deleted && reply.kind === 'message')
      .sort((a: ChatHostMessage, b: ChatHostMessage): number => b.sequence - a.sequence)
      .map((reply: ChatHostMessage): ThreadResponder => ({ id: reply.authorBotId || reply.authorName, name: reply.authorName })));
    const members = this.groupMark().members;
    return people.map((person: ThreadResponder): TeammateRosterEntry => {
      const known = members.find((member: TeammateRosterEntry): boolean => member.id === person.id);
      if (known) return known;
      const entry = new TeammateRosterEntry();
      entry.id = person.id; entry.avatarFallback = Array.from(person.name)[0] ?? '';
      return entry;
    });
  }

  private topics(): ChatHostMessage[] {
    const rows = this.store?.messages ?? [];
    const roots = new Set(rows.filter((row: ChatHostMessage): boolean => !!row.threadRootId).map((row: ChatHostMessage): string => row.threadRootId));
    return rows.filter((row: ChatHostMessage): boolean => !row.threadRootId && !row.deleted && (!!row.replyCount || roots.has(row.id))).reverse();
  }

  private groupMark(): HomeGroupRow {
    const row = new HomeGroupRow();
    row.title = this.title();
    const group = this.version >= 0 ? this.store?.groupData() : undefined;
    const deviceId = this.store?.adapter.deviceId ?? '';
    row.deviceId = deviceId;
    row.picture = readStr(group, 'avatarUrl');
    const members = group?.['members'] as Record<string, Object>[] | undefined;
    row.members = (members ?? []).map((member: Record<string, Object>): TeammateRosterEntry => {
      const entry = new TeammateRosterEntry();
      entry.id = String(member['botId'] ?? '');
      entry.name = String(member['name'] ?? member['botName'] ?? '');
      entry.avatarFallback = Array.from(entry.name)[0] ?? '';
      const avatar = hostMemberAvatar(member, entry.name, group?.['serverBacked'] === true, deviceId, this.localCompanions);
      entry.deviceId = avatar.deviceId;
      entry.avatarKind = avatar.avatarKind;
      entry.avatarValue = avatar.avatarValue;
      return entry;
    });
    return row;
  }

  private avatar(message: ChatHostMessage): TeammateRosterEntry {
    const group = this.version >= 0 ? this.store?.groupData() : undefined;
    const members = group?.['members'] as Record<string, Object>[] | undefined;
    const member = message.authorBotId ? members?.find((row: Record<string, Object>): boolean =>
      readStr(row, 'botId') === message.authorBotId) : undefined;
    return member ? hostMemberAvatar(member, message.authorName, group?.['serverBacked'] === true,
      this.store?.adapter.deviceId ?? '', this.localCompanions) : groupAvatarEntry(message.authorBotId, message.authorName, '');
  }

  private continued(message: ChatHostMessage, previous?: ChatHostMessage): boolean {
    if (!previous || previous.kind !== 'message' || message.kind !== 'message' || previous.isSelf !== message.isSelf) return false;
    if (message.isSelf) return Math.floor(previous.createdAt / 60_000) === Math.floor(message.createdAt / 60_000);
    return chatContinuesAuthor(previous.authorBotId || previous.authorName, message.authorBotId || message.authorName,
      previous.createdAt, message.createdAt);
  }

  private mentionOptions(): GroupMentionOption[] {
    const data = this.version >= 0 ? this.store?.groupData() : undefined;
    const members = data?.['members'] as Record<string, Object>[] | undefined;
    if (!data || !members) return [];
    const speakers = recordOrEmpty(data['round'])['speakers'] as Record<string, Object>[] | undefined;
    return hostMentionOptions(members, {
      query: chatMentionQuery(this.draft) ?? '', direct: data['conversationKind'] === 'direct',
      assistantEnabled: data['assistantEnabled'] === true,
      context: { mode: 'group', messages: this.store?.messages, quoteMessageId: this.quoteId || undefined,
        quoteAuthorName: this.store?.messages.find((message: ChatHostMessage): boolean => message.id === this.quoteId)?.authorName,
        activeSpeakerIds: (speakers ?? []).filter((speaker: Record<string, Object>): boolean => !speaker['threadRootId'])
          .map((speaker: Record<string, Object>): string => readStr(speaker, 'botId')),
        topicText: this.title() + ' ' + readStr(data, 'topic') }
    });
  }

  private mention(option: GroupMentionOption): void {
    if (!this.mentionIds.includes(option.id)) this.mentionIds = this.mentionIds.concat([option.id]);
    this.mentionRevision++;
    this.draft = chatInsertMention(this.draft, '@' + option.label);
    this.draftRevision++;
    this.mentionOpen = false;
  }

  private handleBack(): boolean {
    if (this.diagramSource) { this.diagramSource = ''; return true; }
    if (this.selectionText) { this.selectionText = ''; return true; }
    if (this.renameTarget) { this.renameTarget = null; return true; }
    if (this.publicImages.length) { this.publicImages = []; return true; }
    if (this.gallery.length) { this.gallery = []; return true; }
    if (this.attachmentMenu) { this.attachmentMenu = false; return true; }
    if (this.topicsOpen) { this.topicsOpen = false; return true; }
    if (this.mentionsOpen) { this.mentionsOpen = false; return true; }
    if (this.mentionOpen) { this.mentionOpen = false; return true; }
    if (this.fullScreenInput) { this.changeFullScreen(false); return true; }
    if (this.topicId) { this.topicId = ''; return true; }
    return false;
  }

  @Builder
  headerLeading() {
    ConversationHeaderButton({ glyph: this.topicId ? $r('sys.symbol.chevron_left') : $r('sys.symbol.open_sidebar'),
      label: this.topicId ? chatStrings(this.locale).back : harmonyV12String(getContext(this), 'v134_pane_list_expand'),
      onAction: (): void => { if (!this.handleBack()) this.onBack(); } })
  }

  private headerStatusText(): string {
    return harmonyV12String(getContext(this), 'g1_member_count', String(this.groupMark().members.length));
  }

  private openHeaderSettings(): void {
    const resource = this.currentResource();
    if (resource) this.onSettings(resource);
  }

  @Builder
  headerTitle() {
    Row({ space: UI_SPACE_INLINE }) {
      BotGroupDuoAvatar({ group: this.groupMark(), diameter: GROUP_HEADER_AVATAR_SIZE })
      Text(this.headerText()).fontSize(UI_FONT_TITLE_S).fontWeight(FontWeight.Bold)
        .flexShrink(1).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
    }.onClick((): void => this.openHeaderSettings())
  }

  @Builder
  headerTrailing() {
    if (this.fullScreenInput) {
      ConversationHeaderButton({ glyph: $r('sys.symbol.xmark'), label: harmonyV12String(getContext(this), 'v131_close'),
        onAction: (): void => this.changeFullScreen(false) })
    } else {
      this.groupHeaderActions()
    }
  }

  @Builder
  groupHeaderActions() {
    if (this.version >= 0 && this.store?.canReadMentions()) {
      ConversationHeaderButton({ glyph: $r('sys.symbol.at'), label: chatActionStrings(this.locale).mentions,
        unread: this.version >= 0 && this.store!.mentions.length > 0, onAction: (): void => { void this.openMentions(); } })
    }
    ConversationHeaderButton({ glyph: $r('sys.symbol.message'), label: chatActionStrings(this.locale).topics,
      unread: this.version >= 0 && this.topics().some((message: ChatHostMessage): boolean => message.threadUnread === true),
      onAction: (): void => { this.topicsOpen = true; } })
    if (this.topicRoot()?.canRename) {
      Column() {
        ConversationHeaderButton({ glyph: $r('sys.symbol.ellipsis_circle'), label: harmonyV12String(getContext(this), 'home_list_more'),
          onAction: (): void => { this.topicMenuOpen = true; } })
      }.bindMenu(this.topicMenuOpen, this.topicMenu(this.topicRoot()!),
        uiMenuOptions((): void => { this.topicMenuOpen = false; }, Placement.BottomRight))
    } else {
      ConversationHeaderButton({ glyph: $r('sys.symbol.ellipsis_circle'), label: chatStrings(this.locale).settings,
        actionEnabled: !!this.currentResource(), onAction: (): void => this.openHeaderSettings() })
    }
  }

  @Builder
  conversationHeader() {
    ConversationHeaderSurface({ tintControls: true, maskHeight: CONVERSATION_HEADER_TITLE_MASK_HEIGHT,
      content: (): void => this.centeredHeader() })
  }

  @Builder
  centeredHeader() {
    TaskCenteredHeader({ leading: (): void => this.headerLeading(), title: (): void => this.headerTitle(),
      titleText: this.headerText(), statusText: this.headerStatusText(),
      onStatusPress: (): void => this.openHeaderSettings(),
      trailing: (): void => this.headerTrailing() }).width('100%').clip(false).constraintSize({ minHeight: UI_TOUCH_TARGET_MIN })
  }

  private openGallery(message: ChatHostMessage, id: string): void {
    const images = this.imagesFor(message).filter((image: ChatHostAttachment): boolean => !!image.reference && !image.state);
    this.galleryIndex = images.findIndex((image: ChatHostAttachment): boolean => image.id === id);
    this.gallery = images;
  }

  private saveGalleryImage(index: number): void {
    const image = this.gallery[index];
    if (!this.alive || !this.foreground || !this.store?.isActive() || !image) return;
    this.onHostMedia(this.store.adapter.deviceId, image.reference,
      image.name || chatHostMediaStrings(this.locale).attachment, image.mimeType, true);
  }

  private imagesFor(message: ChatHostMessage): ChatHostAttachment[] {
    return message.attachments.filter((attachment: ChatHostAttachment): boolean => attachment.category === 'image');
  }

  @Builder
  imageStrip(message: ChatHostMessage) {
    Scroll() {
      Row({ space: UI_SPACE_TIGHT }) {
        ForEach(this.imagesFor(message), (attachment: ChatHostAttachment) => {
          ChatHostAttachmentRow({ attachment, deviceId: this.store?.adapter.deviceId ?? '', locale: this.locale,
            singleImage: this.imagesFor(message).length === 1, tile: this.imagesFor(message).length === 1 ? GROUP_IMAGE_TILE_SINGLE : this.wideTimeline ? GROUP_IMAGE_TILE_WIDE : GROUP_IMAGE_TILE_NARROW,
            foreground: this.foreground, queue: this.media,
            onOpen: (): void => this.openGallery(message, attachment.id) })
        }, (attachment: ChatHostAttachment): string => attachment.id)
      }
    }.scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off)
      .onGestureRecognizerJudgeBegin(DrawerGesture.imageStripGesture)
  }

  @Builder
  topicContent() {
    if (this.version >= 0 && this.topics().length) {
      UiCard({ inset: 0 }) {
        ForEach(this.topics(), (message: ChatHostMessage) => {
          UiListRow({ label: message.authorName, detail: message.title || message.content, showChevron: true,
            onRowClick: (): void => { this.topicsOpen = false; this.enterTopic(message.id); } })
        }, (message: ChatHostMessage): string => message.id + ':' + message.title)
      }
    } else {
      UiEmptyState({ heading: $r('app.string.group169_topics_empty_all') })
    }
  }

  @Builder
  mentionsContent() {
    Column() {
      if (this.mentionsBusy) {
        LoadingProgress().width(UI_ICON_SIZE_STANDARD).height(UI_ICON_SIZE_STANDARD)
      } else if (this.mentionError) {
        UiInlineError({ message: chatErrorText(this.locale, this.mentionError), actionLabel: chatStrings(this.locale).retry,
          onAction: (): void => { void this.openMentions(); } })
      } else if (this.version >= 0 && !this.store?.mentions.length) {
        UiEmptyState({ heading: $r('app.string.group169_mentions_empty') })
      } else {
        UiCard({ inset: 0 }) {
          ForEach(this.version >= 0 ? this.store?.mentions ?? [] : [], (row: Record<string, Object>) => {
            UiListRow({ label: readStr(row, 'authorName'), detail: readStr(row, 'text') })
          }, (row: Record<string, Object>): string => readStr(row, 'messageId'))
        }
      }
    }.width('100%').alignItems(HorizontalAlign.Start).padding(UI_SPACE_PAGE)
  }

  @Builder
  messageMenu(message: ChatHostMessage) {
    Menu() {
      if (!message.deleted && message.kind === 'message') {
        MenuItem({ content: $r('app.string.g1_select_text') }).onClick((): void => { this.selectionText = message.content; })
        MenuItem({ content: chatActionStrings(this.locale).quote }).onClick((): void => { this.quoteRevision++; this.quoteId = message.id; })
        if (!message.threadRootId && !!message.replyCount) {
          MenuItem({ content: chatActionStrings(this.locale).topics }).onClick((): void => { this.enterTopic(message.id); })
        }
      }
      if (message.canRename) {
        MenuItem({ content: $r('app.string.g2_rename_topic') }).onClick((): void => { this.renameTarget = message; })
      }
      if (message.canLock && !message.deleted) {
        MenuItem({ content: message.locked ? $r('app.string.link162_unlockTopic') : $r('app.string.link162_lockTopic') })
          .onClick((): void => { void this.toggleLock(message); })
      }
    }
  }

  @State @Watch('updateMentionRead') private attachmentMenu: boolean = false;

  private openAttachmentMenu(): void {
    this.getUIContext().getFocusController().clearFocus();
    this.attachmentMenu = true;
  }

  @Builder
  attachmentActions() {
    ConversationContextSheet({ title: $r('app.string.conversation_context_title'), onClose: (): void => { this.attachmentMenu = false; },
      content: (): void => this.contextActions() })
  }

  @Builder
  contextActions() {
    if (this.store?.groupData()?.['supportsPluginCards'] === true) {
      UiListRow({ label: $r('app.string.v171_sendPlugin'), showChevron: true, onRowClick: (): void => {
        this.attachmentMenu = false;
        this.pluginPicker = true;
      } })
    }
    ConversationAttachmentPicker({ remaining: this.imageQueue.remainingSlots(),
      onRecent: (uris: string[]): void => { this.attachmentMenu = false; this.imageQueue.enqueue(uris); },
      onPhotos: (): void => { this.attachmentMenu = false; this.imageQueue.pickImages(getContext(this) as common.UIAbilityContext,
        (files: ComposerFileCandidate[]): void => this.fileQueue.enqueueFiles(files)); },
      onCamera: (): void => { this.attachmentMenu = false; this.imageQueue.takePhoto(getContext(this) as common.UIAbilityContext); },
      onFiles: (): void => { this.attachmentMenu = false; void this.fileQueue.pick(getContext(this) as common.UIAbilityContext,
        (uris: string[]): void => this.imageQueue.enqueue(uris)); } })
  }

  @Builder
  conversationMessages() {
      if (this.version >= 0 && this.store?.loading && !this.store.resource) {
        LoadingProgress().width(UI_ICON_SIZE_STANDARD).height(UI_ICON_SIZE_STANDARD)
      } else if (this.error || this.store?.error) {
        UiInlineError({ message: chatErrorText(this.locale, this.error || (this.version >= 0 ? this.store?.error ?? '' : '')),
          actionLabel: chatStrings(this.locale).retry,
          onAction: this.store ? (): void => { void this.store?.refresh(); } : undefined })
      }
      if (this.version >= 0 && this.listedMessages().length > 0) {
        ForEach([this.topicId], (_topic: string) => {
      List({ scroller: this.conversationScroller, initialIndex: this.entryIndex() < 0 ? this.listedMessages().length - 1 : this.entryIndex() }) {
        ForEach(this.version >= 0 ? this.listedMessages() : [], (message: ChatHostMessage, index: number) => {
          ListItem() {
            Row({ space: GROUP_AUTHOR_GAP }) {
            if (!message.isSelf && message.authorKind !== 'system') {
              if (this.continued(message, this.listedMessages()[index - 1])) { Blank().width(GROUP_AVATAR_SIZE) }
              else { TeammateAvatar({ teammate: this.avatar(message), diameter: GROUP_AVATAR_SIZE }) }
            }
            Column({ space: UI_SPACE_INLINE }) {
              if (!this.continued(message, this.listedMessages()[index - 1])) {
                Row({ space: UI_SPACE_INLINE }) {
                  if (!message.isSelf) { Text(message.authorName).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_tertiary')) }
                  Text(new Intl.DateTimeFormat(this.locale, { hour: '2-digit', minute: '2-digit' }).format(new Date(message.createdAt)))
                    .fontSize(UI_FONT_CAPTION).fontColor($r('app.color.text_tertiary'))
                }
              }
              if (this.version >= 0 && this.processTarget(message) !== null) {
                ChatProcessLine({ diagramsActive: !this.diagramSource, onDisclosure: (): void => this.timelineScroll.release(), duration: message.card?.process?.durationMs ?? -1, foreground: this.foreground,
                  onPublicImage: (url: string, gallery: string[]): void => {
                            this.publicImageIndex = Math.max(0, gallery.indexOf(url));
                            this.publicImages = gallery.includes(url) ? gallery : [url];
                          },
                  target: (): ChatOwnedTaskTarget | null => this.processTarget(message) })
              }
              if (message.deleted || hostChatBody(message.content, this.store?.resource, message.card) || message.quote || message.title) {
                ChatSwipeReply({ replyEnabled: !message.deleted && message.kind === 'message' && !this.topicId, onReply: (): void => { this.quoteRevision++; this.quoteId = message.id; } }) {
                  Column({ space: UI_SPACE_INLINE }) {
                    if (!message.deleted && message.quote) {
                      Text(message.quote.authorName + ': ' + message.quote.excerpt).fontSize(UI_FONT_CAPTION)
                        .fontColor($r('app.color.text_secondary')).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                        .padding({ left: UI_SPACE_INLINE }).border({ width: { left: GROUP_QUOTE_STRIPE }, color: $r('app.color.border') })
                        .onClick((): void => this.jumpToMessage(message.quote?.messageId ?? ''))
                    }
                    if (message.title && message.authorKind !== 'system') {
                      Text(message.title).fontSize(UI_FONT_BODY).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
                    }
                    if (message.deleted || message.authorKind === 'system') {
                      Text(message.deleted ? chatStrings(this.locale).removed : this.systemText(message)).fontSize(UI_FONT_BODY)
                        .fontColor($r('app.color.text_primary'))
                    } else if (message.pluginCard || hostChatBody(message.content, this.store?.resource, message.card)) {
                      ChatMessageBody({ diagramsActive: !this.diagramSource, pluginBlocks: message.pluginCard ? [message.pluginCard] : [], content: hostChatBody(message.content, this.store?.resource, message.card), rich: message.authorKind === 'bot',
                        messageKey: JSON.stringify(['host-group', this.store?.adapter.deviceId, this.store?.groupId, message.id]), plain: message.isSelf === true,
                        availableWidth: this.bodyWidth(message),
                        onPublicImage: (url: string, gallery: string[]): void => {
                            this.publicImageIndex = Math.max(0, gallery.indexOf(url));
                            this.publicImages = gallery.includes(url) ? gallery : [url];
                          },
                        canSend: this.version >= 0 && !this.topicId && !this.store?.groupData()?.['archived'] && !this.store?.groupData()?.['dissolvedAt'],
                        onDiagram: (source: string): void => { this.diagramSource = source; },
                        onAttachmentLink: (id: string): void => {
                          const file = message.attachments.find((item: ChatHostAttachment): boolean => item.id === id);
                          if (file) this.onHostMedia(this.store?.adapter.deviceId ?? '', file.reference, file.name, file.mimeType);
                        },
                        mentions: (value: string): ChatMentionSegment[] => this.richMentions(value, message),
                        onSend: (value: string, id: string): Promise<boolean> => this.sendRich(message, value, id) })
                    }
                  }.alignItems(HorizontalAlign.Start).padding(message.authorKind === 'system' ? 0 : UI_SPACE_GROUP)
                    .borderRadius(UI_RADIUS_CONTENT)
                    .backgroundColor(message.isSelf ? $r('app.color.bg_chip') :
                      message.authorKind === 'system' ? Color.Transparent : $r('app.color.bg_card'))
                    .border({ width: message.isSelf || message.authorKind === 'system' ? 0 : 1, color: $r('app.color.border') })
                    .bindContextMenu(this.messageMenu(message), ResponseType.LongPress, { preview: MenuPreviewMode.IMAGE })
                    .bindContextMenu(this.messageMenu(message), ResponseType.RightClick)
                }
              }
              if (message.card && this.store && (message.card.kind === 'plan' || message.card.task || message.card.liveTask ||
                message.card.liveTasks?.length || message.card.process?.startedTasks?.length)) {
                HostMessageCards({ store: this.store, card: message.card, foreground: this.foreground, onTask: this.onTask })
              }
              if (message.locked) { Text($r('app.string.link162_lockedBadge')).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary')) }
              if (!this.topicId && message.replyCount) {
                ChatThreadEntry({ count: message.replyCount, avatars: this.threadAvatars(message), unread: message.threadUnread === true,
                  onOpen: (): void => { this.enterTopic(message.id); } })
              }
              if (this.imagesFor(message).length) { this.imageStrip(message) }
              ForEach(message.attachments.filter((item: ChatHostAttachment): boolean => item.category !== 'image'), (attachment: ChatHostAttachment) => {
                ChatHostAttachmentRow({ attachment, deviceId: this.store?.adapter.deviceId ?? '', locale: this.locale,
                  foreground: this.foreground, queue: this.media, onOpen: this.onHostMedia })
              }, (attachment: ChatHostAttachment): string => JSON.stringify([attachment.id, attachment.reference, attachment.state, attachment.category]))
            }.width(message.isSelf ? '82%' : '100%').layoutWeight(message.isSelf ? 0 : 1)
              .alignItems(message.isSelf ? HorizontalAlign.End : HorizontalAlign.Start)
            }.width('100%').alignItems(VerticalAlign.Top).justifyContent(message.isSelf ? FlexAlign.End : FlexAlign.Start)
              .borderRadius(UI_RADIUS_CONTENT)
              .backgroundColor(this.quoteHighlight === message.id ? brandOverlay(SURFACE_SELECTED_OPACITY) : Color.Transparent)
          }.padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE, top: index === 0 ? 0 :
            this.continued(message, this.listedMessages()[index - 1]) ? UI_SPACE_INLINE : UI_SPACE_SECTION }).onVisibleAreaChange([0,0.5,1], (visible: boolean, ratio: number): void => { if (visible && ratio>=0.5) this.visibleIds.add(message.id); else this.visibleIds.delete(message.id); this.reportViewport(); })
          .onAreaChange((previous: Area, area: Area): void => {
            this.timelineScroll.rowResized(message.id, Number(previous.height), Number(area.height), this.conversationScroller);
          })
        }, (message: ChatHostMessage): string => message.id + JSON.stringify([message.locked, message.canLock, message.title, message.canRename, message.card, message.replyCount, message.responders, message.threadUnread]) +
          (message.card?.kind === 'plan' ? String(this.version) : ''))
      }.onScrollIndex((start: number, end: number): void => {
        this.timelineScroll.layout(start, end, this.entryIndex() < 0, this.conversationScroller, this.restoredReadingPosition());
        this.reportViewport();
      }).onDidScroll((): void => this.reportViewport()).layoutWeight(1).width('100%')
        .onAreaChange((_old: Area, area: Area): void => { this.timelineScroll.viewportHeight = Number(area.height); })
        .contentStartOffset(CONVERSATION_LIST_TOP_INSET).clip(false)
        .onWillScroll((_offset: number, _state: ScrollState, source: ScrollSource): void => {
          if (source !== ScrollSource.DRAG && source !== ScrollSource.SCROLL_BAR && source !== ScrollSource.OTHER_USER_INPUT) return;
          this.markTranscriptInteraction();
          this.timelineScroll.userScroll();
        })
        .parallelGesture(TapGesture().onAction((): void => this.markTranscriptInteraction()))
        }, (topic: string): string => topic)
      } else if (this.currentResource() && !this.topicId) {
        UiEmptyState({ heading: $r('app.string.group169_timeline_empty_title'),
          message: $r('app.string.group169_timeline_empty_description') })
      }
  }

  private lockedTopic(): ChatHostMessage | undefined {
    if (!this.topicId || this.version < 0) return undefined;
    return this.store?.messages.find((message: ChatHostMessage): boolean => message.id === this.topicId && message.locked === true);
  }

  @Builder
  conversationDockAccessories() {
    if (this.fullScreenInput) {
      this.conversationAccessories()
    } else {
      Column({ space: UI_SPACE_INLINE }) {
      if (this.version >= 0 && this.lockedTopic()) {
        Row({ space: UI_SPACE_INLINE }) {
          Text($r('app.string.link162_topicLocked')).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
          if (this.lockedTopic()?.canLock && !this.lockedTopic()?.deleted) {
            UiActionButton({ label: $r('app.string.link162_unlockTopic'), compact: true,
              onAction: (): void => { const topic = this.lockedTopic(); if (topic) void this.toggleLock(topic); } })
          }
        }.padding(UI_SPACE_INLINE).attributeModifier(new FloatingGlass())
      }
      ForEach(this.version >= 0 ?
        this.store?.pending.filter((pending: ChatHostPending): boolean => pending.state !== 'sending') ?? [] : [],
        (pending: ChatHostPending) => {
        Row({ space: UI_SPACE_INLINE }) {
          Text(pending.state === 'unknown' ? chatStrings(this.locale).unknown : chatErrorText(this.locale, pending.state))
            .fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary')).layoutWeight(1)
          UiActionButton({ label: chatStrings(this.locale).retry, compact: true,
            onAction: (): void => { this.store?.retry(pending.clientId); } })
        }.width('100%').padding(UI_SPACE_INLINE).attributeModifier(new FloatingGlass())
      }, (pending: ChatHostPending): string => pending.clientId + ':' + pending.state)
      if (this.version >= 0 && this.store?.interval()) {
        Text(harmonyV12String(getContext(this), this.version >= 0 && this.store?.groupData()?.['chatMode'] === 'topic' ?
          (this.remaining ? 'link162_slowmodeTopicCooldown' : 'link162_slowmodeTopicActive') :
          (this.remaining ? 'link162_slowmodeCooldown' : 'link162_slowmodeActive'),
          slowDuration(getContext(this), this.remaining || this.store!.interval()))).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
          .padding(UI_SPACE_INLINE).attributeModifier(new FloatingGlass())
      }
      this.conversationAccessories()
      }.width('100%').padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE })
    }
  }

  @Builder
  conversationAccessories() {
    Column() {
      if (this.quoteId && !this.topicId) {
        Row({ space: UI_SPACE_INLINE }) {
          Text(this.version >= 0 ? this.store?.messages.find((message: ChatHostMessage): boolean => message.id === this.quoteId)?.content ?? '' : '')
            .fontSize(UI_FONT_SECONDARY).layoutWeight(1).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          UiIconButton({ glyph: $r('sys.symbol.xmark'), label: chatActionStrings(this.locale).cancel,
            onAction: (): void => { this.quoteRevision++; this.quoteId = ''; } })
        }.width('100%').padding({ left: UI_SPACE_GROUP }).attributeModifier(new FloatingGlass())
      }
    }.width('100%')
      .constraintSize({ maxWidth: CHAT_SINGLE_PANE_MAX_WIDTH })
      .padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE })
      .alignSelf(ItemAlign.Center)
  }

  @Builder
  mentionCandidates() {
    Column() {
      if (this.mentionOpen && !this.topicId) {
        Column() {
          ChatMentionPicker({ topGap: this.quoteId ? UI_SPACE_INLINE : 0,
            availableHeight: this.dockViewport - this.editorMinimum,
            options: this.mentionOptions(), query: chatMentionQuery(this.draft) ?? '',
            onPick: (option: GroupMentionOption): void => this.mention(option) })
        }.width('100%')
          .constraintSize({ maxWidth: CHAT_SINGLE_PANE_MAX_WIDTH })
          .padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE })
      }
    }.width('100%').padding(this.fullScreenInput ? 0 : { left: UI_SPACE_PAGE, right: UI_SPACE_PAGE })
  }

  @Builder
  conversationEditor() {
    if (this.pickedPlugin) {
      UiListRow({ label: this.pickedPlugin.name, value: $r('app.string.v171_removePlugin'), rowEnabled: !this.sending,
        onRowClick: (): void => { this.pickedPlugin = null; } })
    }
    ConversationComposer({ input: this.draft, inputId: 'ChatResourceWorkspace-input', focused: this.inputFocused,
        inputGeneration: this.inputGeneration, acceptsInput: (generation: number): boolean => this.inputSession.accepts(generation),
        images: this.images, files: this.files, sending: this.sending, floatingGlass: !this.fullScreenInput, fullScreen: this.fullScreenInput,
          dictationScope: this.store ? JSON.stringify([this.store.adapter.deviceId, this.store.groupId]) : '',
          dictationVisible: this.foreground,
          registerVoiceFlush: (flush: (() => void) | undefined): void => { this.flushDictation = flush; },
          dictationSendAllowed: !this.remaining && !this.sending && this.imageQueue.allSettled() && this.fileQueue.allSettled(),
          sendCollapseRevision: this.inputGeneration,
          editorViewportHeight: this.paneHeight, pickerWindowHeight: this.pickerViewport,
          onMinimumHeight: (height: number): void => { this.editorMinimum = height; },
          onOpenFullScreen: (): void => this.changeFullScreen(true),
          onExpand: (): void => { this.inputFocused = true; },
          maxContentWidth: CHAT_SINGLE_PANE_MAX_WIDTH,
          horizontalPadding: !this.fullScreenInput && isWideSingleTaskPane(this.paneWidth, false) ? UI_SPACE_PAGE : UI_SPACE_GROUP, floatingBottomInset: this.bottomInset,
        showAddButton: this.attachmentsAllowed() || this.store?.groupData()?.['supportsPluginCards'] === true, showStreamingStatus: false, placeholder: chatStrings(this.locale).message,
        hasContent: !!this.pickedPlugin || !!this.draft.trim() || this.images.length > 0 || this.files.length > 0,
        canSend: !this.remaining && !this.sending && this.imageQueue.allSettled() && this.fileQueue.allSettled() &&
          (!!this.pickedPlugin || !!this.draft.trim() || this.images.length > 0 || this.files.length > 0),
        onInputChange: (text: string): void => { this.draftRevision++; this.draft = text; this.mentionOpen = chatMentionQuery(text) !== undefined; },
        onFocusChange: (focused: boolean): void => { this.inputFocused = focused; },
        onInputReady: (): void => {
          if (!this.restoreInputFocus) return;
          this.restoreInputFocus = false;
          focusControl.requestFocus('ChatResourceWorkspace-input');
        },
        mentionLabel: chatActionStrings(this.locale).members,
        onMention: (): void => {
          if (chatMentionQuery(this.draft) === undefined) this.draft = chatInsertMention(this.draft, '@').trimEnd();
          this.draftRevision++; this.mentionOpen = true; focusControl.requestFocus('ChatResourceWorkspace-input');
        },
        onAdd: (): void => this.openAttachmentMenu(), onSend: (): void => { void this.send(); },
        onRemoveImage: (id: string): void => this.imageQueue.remove(id), onRetryImage: (id: string): void => this.imageQueue.retry(id),
        onRemoveFile: (id: string): void => this.fileQueue.remove(id), onRetryFile: (id: string): void => this.fileQueue.retry(id) })
        .bindContentCover($$this.pluginPicker, this.choosePlugin(), uiWindowPaneSheetOptions((): void => { this.pluginPicker = false; }))
        .bindSheet($$this.attachmentMenu, this.attachmentActions(), conversationContextSheetOptions((): void => { this.attachmentMenu = false; }))
  }

  private topicChanged(): void {
    clearTimeout(this.quoteTimer);
    this.quoteHighlight = '';
    this.flushDictation?.();
    this.publicImages = [];
    this.hasNewMessages = false;
    this.atEnd = false;
    this.visibleIds.clear();
    this.mentionDwell.clear();
    this.timelineScroll.reset(this.messageIds());
  }

  private messageIds(): string[] { return this.listedMessages().map((row: ChatHostMessage): string => row.id); }

  private trackLatestMessage(): void {
    if (this.timelineScroll.update(this.messageIds(), this.conversationScroller)) {
      this.hasNewMessages = true;
      this.atEnd = false;
    }
  }

  private followOwnSend(store: ChatResourceStore): void {
    if (!this.alive || this.store !== store || this.topicId) return;
    this.hasNewMessages = false;
    this.timelineScroll.jumpLatest(this.conversationScroller);
  }

  private reportViewport(): void {
    this.atEnd = this.conversationScroller.isAtEnd();
    this.timelineScroll.viewport(this.atEnd);
    if (this.atEnd) this.hasNewMessages = false;
    void this.readVisible();
    this.updateMentionRead();
  }

  build() {
    Stack() {
    ConversationScaffold({ scroller: this.conversationScroller, keyboardInset: this.keyboardInset,
      onEditorViewportHeight: (height: number): void => { this.paneHeight = height; },
      onDockViewportHeight: (height: number): void => { this.dockViewport = height; },
      fullScreenInput: this.fullScreenInput, atLatest: this.atEnd, showJump: !this.atEnd, hasNewMessages: this.hasNewMessages, jumpEnabled: this.foreground,
      header: (): void => this.conversationHeader(),
      messages: (): void => this.conversationMessages(),
      accessories: (): void => this.conversationDockAccessories(),
      candidates: (): void => this.mentionCandidates(),
      composer: (): void => { if (!this.topicId) this.conversationEditor(); },
      onJump: (): void => this.timelineScroll.jumpLatest(this.conversationScroller),
    })
          .onAreaChange((_old: Area, area: Area) => {
            this.pickerViewport = Number(area.height);
            this.paneWidth = Number(area.width);
          })
    if (this.diagramSource) {
      MessageDiagramViewer({ source: this.diagramSource, onClose: (): void => { this.diagramSource = ''; } })
    }
    if (this.selectionText) {
      ChatSelectText({ text: this.selectionText, onClose: (): void => { this.selectionText = ''; } })
    }
    if (this.publicImages.length) {
      ChatImageGallery({ references: this.publicImages, initialIndex: this.publicImageIndex,
        load: async (url: string): Promise<string> => url,
        onClose: (): void => { this.publicImages = []; } })
    }
    if (this.gallery.length) {
      ChatImageGallery({ references: this.gallery.map((image: ChatHostAttachment): string => image.reference), initialIndex: this.galleryIndex,
        onSave: (index: number): void => this.saveGalleryImage(index),
        load: (source: string): Promise<string> => this.resolveHostMedia(this.store?.adapter.deviceId ?? '', source, false),
        onClose: (): void => { this.gallery = []; } })
    }
    if (this.renameTarget) {
      ChatTopicRenameSheet({ initialTitle: this.renameTarget.title ?? '', keyboardInset: this.keyboardInset,
        save: (title: string): Promise<void> => this.renameTopic(this.renameTarget!, title),
        onClose: (): void => { this.renameTarget = null; } })
    }
    if (this.mentionsOpen) {
      Column() {
        UiPaneSheet({ heading: chatActionStrings(this.locale).mentions,
          keyboardInset: this.keyboardInset,
          content: (): void => this.mentionsContent(), onRequestClose: (): void => { this.mentionsOpen = false; } })
      }.width('100%').height('100%').padding({ bottom: this.keyboardInset })
    }
    if (this.topicsOpen) {
      Column() {
        UiPaneSheet({ heading: chatActionStrings(this.locale).topics, keyboardInset: this.keyboardInset,
          content: (): void => this.topicContent(), onRequestClose: (): void => { this.topicsOpen = false; } })
      }.width('100%').height('100%').padding({ bottom: this.keyboardInset })
    }
    }.width('100%').height('100%').onAreaChange((_old: Area, area: Area): void => {
      this.timelineWidth = Number(area.width);
      this.wideTimeline = this.timelineWidth >= 600;
    })
  }
}
