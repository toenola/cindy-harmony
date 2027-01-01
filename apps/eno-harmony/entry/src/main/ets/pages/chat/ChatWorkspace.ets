import { ChatPluginSheet } from '../../components/chat/ChatPluginSheet';
import { uiWindowPaneSheetOptions } from '../../components/common/UiWindowPaneSheet';
import { SharePlugin, buildBotGroupPluginCard } from '../../core/chat/groupCards';
import { ChatReadingPosition, ChatTimelineScroll } from '../../components/chat/ChatTimelineScroll';
import { MessageDiagramViewer } from '../../components/MessageDiagramViewer';
import { AppServices } from '../../core/AppServices';
import { ChatUploadOperation } from '../../core/chat/ChatUploadLifetime';
import { DraftFileSource } from '../../components/common/ComposerDraftFilePreview';
import { isWideSingleTaskPane } from '../TaskSplitLayout';
import { UI_CONVERSATION_SEGMENT_MAX_WIDTH } from '../../components/common/UiSurfaceTokens';
import { ConversationHeaderSurface, ConversationHeaderButton } from '../../components/ConversationNavigation';
import { ConversationContextSheet, conversationContextSheetOptions } from '../../components/ConversationContextSheet';
import { ConversationScaffold } from '../../components/ConversationScaffold';
import { cloudMemberAvatar } from '../../core/chat/ChatMemberAvatar';
import { ChatSelectText } from '../../components/chat/ChatSelectText';
import { ChatRecentReactions, GROUP_REACTION_EMOJIS, quickGroupReactions } from '../../core/chat/ChatRecentReactions';
import { ChatImageGallery } from '../../components/chat/ChatImageGallery';
import { ChatConversationSummary } from '../../core/chat/ChatConversationSummary';
import { ChatHostThumbnailQueue } from '../../core/chat/ChatHostMedia';
import { chatMentionQuery, chatInsertMention } from '../../core/chat/ChatTimelinePresentation';
import { ChatMentionDwell } from '../../core/chat/ChatMentionDwell';
import { chatTopicTitle } from '../../core/chat/groupCards';
import lazy { serverMentionOptions } from '../../core/chat/groupMentionPicker';
import type { GroupMentionOption } from '../../core/chat/groupMentionPicker';
import { ChatMentionPicker } from '../../components/chat/ChatMentionPicker';
import { ChatTopicRenameSheet } from '../../components/chat/ChatTopicRenameSheet';
import { FloatingGlass } from '../../components/common/UiSurfaceModifiers';
import { CONVERSATION_HEADER_TITLE_MASK_HEIGHT, GROUP_HEADER_AVATAR_SIZE, GROUP_HEADER_NOTIFICATION_DOT, CHAT_SINGLE_PANE_MAX_WIDTH } from '../../components/common/UiSurfaceTokens';
import { TaskCenteredHeader } from '../TaskCenteredHeader';
import { UiPaneSheet } from '../../components/common/UiPaneSheet';
import { UiCard, UiListRow } from '../../components/common/UiList';
import { BotGroupDuoAvatar } from '../../components/companions/BotGroupDuoAvatar';
import { HomeGroupRow } from '../../core/chat/HomeGroupRows';
import { UI_FONT_TITLE_S } from '../../components/UiKit';
import { ConversationComposer, ComposerImage } from '../../components/ConversationComposer';
import { ComposerFile } from '../../core/attachments/ComposerAttachmentItems';
import { ConversationAttachmentPicker } from '../../components/ComposerAttachmentActions';
import { ChatReactionSheet } from '../../components/chat/ChatReactions';
import { ChatReactor } from '../../core/chat/ChatServerApi';
import { ComposerInputSession } from '../../core/messages/ComposerInputSession';
import { UiActionButton, UiActionKind, UiIconButton } from '../../components/common/UiActions';
import { UI_FONT_SECONDARY, UI_RADIUS_CAPSULE, UI_SPACE_GROUP, UI_SPACE_INLINE, UI_SPACE_PAGE,
  UI_TOUCH_TARGET_MIN } from '../../components/UiKit';
import { slowDuration } from '../../components/chat/ChatSlowmode';
import { harmonyV12String } from '../../core/HarmonyStrings';
import { UiPanelHeading } from '../../components/common/UiNavigation';
import { UiEmptyState, UiInlineError } from '../../components/common/UiStatus';
import { uiMenuOptions, uiToast, uiConfirm, uiConfirmCopy } from '../../components/common/UiOverlay';
import { ChatInvitationStore } from '../../core/chat/ChatInvitationStore';
import { ChatInvitePanel } from '../../components/chat/ChatInvitePanel';
import { TeammateRosterEntry } from '../../core/tasks/TeammateRoster';
import { ownedChatTask, ChatOwnedTaskTarget } from '../../core/chat/ChatCards';
import { util } from '@kit.ArkTS';
import { ChatStore } from '../../core/chat/ChatStore';
import { chatDisplayName, ChatActor, ChatMember, ChatMessage, ChatPending, ChatSendBody, ChatReaction, ChatBlock, chatMessageText, chatManager, compareChatSequence, ChatRead } from '../../core/chat/ChatModels';
import { chatStrings, chatActionStrings, chatErrorText, chatDestructiveText } from '../../core/chat/ChatStrings';
import { ChatAttachmentPickerPort, ChatAttachmentSource } from '../../core/chat/ChatAttachmentPicker';
import { ChatConversationList } from '../../components/chat/ChatConversationList';
import { ChatTimeline } from '../../components/chat/ChatTimeline';
import { ChatIconButton, ChatTextButton, ChatSegmented } from '../../components/chat/ChatChrome';
import { ChatDraftBook, ChatDraftContent, ChatDraftEditor, emptyChatDraft } from '../../core/chat/ChatDraftHandoff';

/** Embeddable native detail pane. Root owns fold navigation, account lifecycle and media presentation. */
@Component
export struct ChatWorkspace {
  @Prop keyboardInset: number = 0;
  @Prop bottomInset: number = 0;
  private conversationScroller: Scroller = new Scroller();
  @Prop passiveRestore: boolean = false;
  onRestoredInteraction: () => void = (): void => {};
  private interactedAfterRestore: boolean = false;
  @State private hasNewMessages: boolean = false;
  private timelineScroll: ChatTimelineScroll = new ChatTimelineScroll();
  private topicReturnRoom: string = '';
  private topicReturnPosition?: ChatReadingPosition;
  @State private readingPosition: ChatReadingPosition | undefined = undefined;
  @State @Watch('updateMentionRead') private fullScreenInput: boolean = false;
  @State private paneHeight: number = 0;
  @State private dockViewport: number = 0;
  @State private editorMinimum: number = 0;
  @State private pickerViewport: number = 0;
  @State private paneWidth: number = 0;

  private changeFullScreen(open: boolean): void {
    if (open) this.readingPosition = undefined;
    this.restoreInputFocus = open || this.inputFocused;
    this.fullScreenInput = open;
  }
  @Prop localCompanions: TeammateRosterEntry[] = [];
  onLocalCompanion: (entry: TeammateRosterEntry) => void = (_entry: TeammateRosterEntry): void => {};
  deviceName: (deviceId: string) => string = (_device: string): string => '';
  invitation: ChatInvitationStore | null = null;
  store: ChatStore | null = null;
  canControlDevice: (deviceId: string) => boolean = (_deviceId: string): boolean => false;
  onOwnedTask: (target: ChatOwnedTaskTarget) => void = (_target: ChatOwnedTaskTarget): void => {};
  attachmentPicker: ChatAttachmentPickerPort | null = null;
  @Prop locale: string = 'zh-CN';
  @Prop conversationOnly: boolean = false;
  @Prop @Watch('updateMentionRead') covered: boolean = false;
  @Prop @Watch('foregroundChanged') foreground: boolean = true;
  registerPaneBack: (handler: (() => boolean) | undefined) => void = () => {};
  onBack: () => void = (): void => {};
  onRetryOpen: () => void = (): void => {};
  @Builder noLeading() {}
  @BuilderParam listLeading: () => void = this.noLeading;
  onCompanion: ((actor: ChatActor) => void) | null = null;
  onSettings: (store: ChatStore) => void = (_store: ChatStore): void => {};
  onMedia: (room: string, mediaId: string, save?: boolean) => void = (_room: string, _media: string): void => {};
  @State private version: number = 0;
  @State private inputFocused: boolean = false;
  private restoreInputFocus: boolean = false;
  private recentReactions?: ChatRecentReactions;
  @State private quickReactions: string[] = quickGroupReactions([]);
  private inputSession: ComposerInputSession = new ComposerInputSession();
  @State private inputGeneration: number = 0;
  @State private draft: string = '';
  @State private pluginPicker: boolean = false;
  @State private pickedPlugin: SharePlugin | null = null;

  @Builder
  private choosePlugin() {
    ChatPluginSheet({ close: (): void => { this.pluginPicker = false; },
      onPick: (item: SharePlugin): void => { this.pickedPlugin = item; } })
  }

  @State private sending: boolean = false;
  @State private picking: boolean = false;
  @State private error: string = '';
  @State private mentions: string[] = [];
  @State private mentionAll: boolean = false;
  @State private quoteId: string = '';
  @State private attachments: ChatBlock[] = [];
  @State @Watch('updateMentionRead') private menu: string = '';
  @State @Watch('updateMentionRead') private detailsId: string = '';
  @State @Watch('updateMentionRead') private renameTarget: ChatMessage | null = null;
  @State private topicMenuOpen: boolean = false;
  private initialEmoji: string = '';
  @State private reactionId: string = '';
  @State private targetMessage: string = '';
  @State @Watch('updateMentionRead') private selectionText: string = '';
  @State @Watch('updateMentionRead') private diagramSource: string = '';
  @State @Watch('updateMentionRead') private gallery: string[] = [];
  @State @Watch('updateMentionRead') private publicImages: string[] = [];
  private publicImageIndex: number = 0;
  @State private galleryIndex: number = 0;
  private thumbnails: ChatHostThumbnailQueue | null = null;
  @State private topicSearch: string = '';
  @State private topicScope: number = 1;
  @State private panelLoaded: boolean = false;
  private panelLoadRevision: number = 0;
  @State private showMentionNotice: boolean = true;
  @State private firstUnreadId: string = '';
  @State private atLatest: boolean = true;
  @State private scrollToLatestRevision: number = 0;
  @State private stoppingTopic: boolean = false;
  private locatingMention: boolean = false;
  private visibleMessages: string[] = [];
  private mentionDwell: ChatMentionDwell = new ChatMentionDwell();

  private timelineCovered(): boolean {
    return this.covered || (!!this.menu && this.menu !== 'members') || this.fullScreenInput || this.attachmentMenu ||
      !!this.detailsId || !!this.renameTarget || !!this.selectionText || !!this.diagramSource ||
      this.gallery.length > 0 || this.publicImages.length > 0;
  }

  private updateMentionRead(): void {
    const store = this.store;
    if (!store || !this.alive || !this.foreground || this.locatingMention || this.timelineCovered() ||
      (this.passiveRestore && !this.interactedAfterRestore)) {
      this.mentionDwell.clear();
      return;
    }
    const unread = store.unreadMentionCount() ? store.timelineMessages().filter((message: ChatMessage): boolean =>
      !message.deleted && store.mentionUnread(message.id)).map((message: ChatMessage): string => message.id) : [];
    this.mentionDwell.update(unread, (id: string): boolean => this.timelineScroll.readable(id, this.conversationScroller),
      (id: string): void => { store.markMentionRead(id).catch((): void => {}); });
  }
  private draftKey: string = '';
  private attachmentPick?: ChatUploadOperation;
  private attachmentRoom: string = '';
  private stopAttachmentAuthWatch?: () => void;
  drafts: ChatDraftBook = new ChatDraftBook();
  private readonly draftEditor: ChatDraftEditor = {
    content: (): ChatDraftContent => this.draftContent(),
    consumed: (next: ChatDraftContent, sent: ChatDraftContent): void => this.draftConsumed(next, sent),
  };
  private draftRevision: number = 0;
  private flushDictation?: () => void;
  private quoteRevision: number = 0;
  private mentionRevision: number = 0;
  private readGeneration: number = 0;
  private unreadGeneration: number = -1;
  private returnAnchor: string = '';
  private reading: boolean = false;
  private off: (() => void) | null = null;
  private alive: boolean = false;
  private draftContent(): ChatDraftContent {
    return { text: this.draft, revision: this.draftRevision, attachments: this.attachments.slice(), images: [], files: [], mentions: this.mentions.slice(),
      mentionAll: this.mentionAll, mentionRevision: this.mentionRevision, quoteId: this.quoteId, quoteRevision: this.quoteRevision };
  }
  private applyDraft(value: ChatDraftContent): void {
    this.draft = value.text; this.draftRevision = value.revision; this.attachments = value.attachments; this.mentions = value.mentions;
    this.mentionAll = value.mentionAll; this.mentionRevision = value.mentionRevision; this.quoteId = value.quoteId; this.quoteRevision = value.quoteRevision;
  }
  private draftConsumed(next: ChatDraftContent, sent: ChatDraftContent): void {
    if (this.draftRevision === sent.revision && this.draft === sent.text) {
      this.restoreInputFocus = this.inputFocused;
      this.inputGeneration = this.inputSession.advance();
    }
    this.applyDraft(next);
  }
  private switchDraft(key: string): void {
    this.flushDictation?.();
    if (this.draftKey) this.drafts.close(this.draftKey, this.draftEditor);
    this.pickedPlugin = null;
    this.pluginPicker = false;
    this.draftKey = key;
    this.applyDraft(key ? this.drafts.open(key, this.draftEditor) : emptyChatDraft());
  }
  private lastMembers?: ChatMember[];
  private memberCount: number = 0;
  private memberLabels: string = '';
  @State private memberRevision: number = 0;

  private sync(): void {
    const page = this.store?.page;
    if (this.attachmentPick && page?.snapshot.room.id !== this.attachmentRoom) this.cancelAttachmentPick();
    const members = page?.snapshot.members;
    const count = members?.length ?? 0;
    if (members !== this.lastMembers || count !== this.memberCount) {
      this.lastMembers = members;
      this.memberCount = count;
      const labels = JSON.stringify(members?.map((member: ChatMember) =>
        [member.id, member.name, member.nickname, member.kind, member.ownerActorId, member.state, member.assistant, member.avatar, member.groupAvatar]) ?? []);
      if (labels !== this.memberLabels) { this.memberLabels = labels; this.memberRevision++; }
    }
    const next = page ? JSON.stringify([this.store?.owner, page.snapshot.room.id, page.threadRootId]) : '';
    const messages = this.store?.timelineMessages() ?? [];
    if (next !== this.draftKey) {
      this.readGeneration++; this.reading = false;
      this.switchDraft(next);
      this.mentionDwell.clear(); this.visibleMessages = []; this.atLatest = true; this.hasNewMessages = false;
      this.firstUnreadId = '';
      this.selectionText = ''; this.diagramSource = ''; this.gallery = []; this.publicImages = []; this.thumbnails?.reset(); this.showMentionNotice = true;
      if (page && page.snapshot.room.id !== this.topicReturnRoom) {
        this.topicReturnRoom = '';
        this.topicReturnPosition = undefined;
        this.readingPosition = undefined;
      }
      this.readingPosition = page && !page.threadRootId && this.topicReturnRoom === page.snapshot.room.id &&
        this.topicReturnPosition && messages.some((message: ChatMessage): boolean => message.id === this.topicReturnPosition?.id)
        ? this.topicReturnPosition : undefined;
      if (page && !page.threadRootId) this.topicReturnPosition = undefined;
      this.menu = ''; this.reactionId = ''; this.detailsId = ''; this.renameTarget = null;
      this.targetMessage = page && !page.threadRootId && !this.readingPosition ? this.returnAnchor : '';
    }
    if (page && page.verified !== false && this.unreadGeneration !== this.readGeneration) {
      this.unreadGeneration = this.readGeneration;
      const read = page.snapshot.reads?.find((row: ChatRead): boolean => row.thread_key === (page.threadRootId || 'main'));
      this.firstUnreadId = read && read.read_seq !== '0' ? messages.find((message: ChatMessage): boolean =>
        !message.deleted && message.origin !== 'import' && message.authorId !== this.store?.me?.actor.id && compareChatSequence(message.seq, read.read_seq) > 0)?.id ?? '' : '';
      if (this.visibleMessages.length) void this.viewport(this.visibleMessages, this.atLatest);
    }
    this.syncCooldown();
    this.updateMentionRead();
    this.version++;
  }
  aboutToAppear(): void {
    this.registerPaneBack((): boolean => this.handlePaneBack());
    this.alive = true;
    const store = this.store;
    const context = this.getUIContext().getHostContext();
    if (store && context) {
      this.recentReactions = new ChatRecentReactions(context, store.owner);
      this.quickReactions = this.recentReactions.choices();
    }
    if (store) this.thumbnails = new ChatHostThumbnailQueue((room: string, id: string): Promise<string> => store.imageSource(room, id),
      (): boolean => this.alive && this.foreground && this.store === store);
    this.off = store?.onChanged((): void => this.sync()) ?? null;
    this.sync();
  }
  aboutToDisappear(): void { this.switchDraft(''); this.cancelAttachmentPick(); this.thumbnails?.release(); this.registerPaneBack(undefined); clearTimeout(this.cooldownTimer); this.readGeneration++; this.reading = false; this.mentionDwell.clear(); this.alive = false; this.off?.(); this.off = null; }
  private closeMenu(): void {
    if (this.menu === 'topics') this.store?.closeTopics();
    this.menu = '';
  }

  private handlePaneBack(): boolean {
    if (this.diagramSource) { this.diagramSource = ''; return true; }
    if (this.selectionText) { this.selectionText = ''; return true; }
    if (this.publicImages.length) { this.publicImages = []; return true; }
    if (this.gallery.length) { this.gallery = []; return true; }
    if (this.renameTarget) { this.renameTarget = null; return true; }
    if (this.detailsId) { this.detailsId = ''; return true; }
    if (this.attachmentMenu) { this.attachmentMenu = false; return true; }
    if (this.menu) { this.closeMenu(); return true; }
    if (this.fullScreenInput) { this.changeFullScreen(false); return true; }
    const store = this.store;
    const page = store?.page;
    if (!store || !page?.threadRootId) return false;
    const anchor = page.threadRootId;
    void this.run(async (): Promise<void> => {
      this.returnAnchor = anchor;
      try { await store.open(page.snapshot.room.id, '', true); } finally { this.returnAnchor = ''; }
    });
    return true;
  }

  private openTopic(id: string): void {
    const store = this.store;
    const page = store?.page;
    if (!store || !page) return;
    this.rememberMainPosition();
    this.closeMenu();
    void this.run((): Promise<void> => store.open(page.snapshot.room.id, id));
  }

  private rememberMainPosition(): void {
    const page = this.store?.page;
    if (!page || page.threadRootId) return;
    this.topicReturnRoom = page.snapshot.room.id;
    this.topicReturnPosition = this.timelineScroll.readingPosition(this.conversationScroller);
  }

  private openMenu(menu: string): void {
    this.closeMenu();
    this.menu = menu;
    this.topicSearch = '';
    this.panelLoaded = false;
    const revision = ++this.panelLoadRevision;
    const store = this.store;
    if (!store) return;
    void this.run(async (): Promise<void> => {
      if (menu === 'topics') await store.loadTopics();
      else await store.loadMentions();
      if (this.panelLoadRevision === revision && this.menu === menu) this.panelLoaded = true;
    });
  }

  private topicsEmptyText(): Resource {
    if (this.topicSearch.trim()) return $r('app.string.group169_topics_empty_search');
    return this.topicScope === 0 ? $r('app.string.group169_topics_empty_mine') : $r('app.string.group169_topics_empty_all');
  }

  private groupMark(): HomeGroupRow {
    const row = new HomeGroupRow();
    const snapshot = this.version >= 0 ? this.store?.page?.snapshot : undefined;
    row.title = snapshot?.room.name ?? '';
    const avatar = snapshot?.room.avatar ?? '';
    row.picture = /^https:\/\//i.test(avatar) ? avatar : '';
    row.members = (snapshot?.members ?? []).filter((member: ChatMember): boolean => member.state === 'joined')
      .map((member: ChatMember): TeammateRosterEntry => cloudMemberAvatar(member, member.nickname || member.name));
    return row;
  }

  @Builder
  headerLeading() {
    ConversationHeaderButton({ glyph: this.conversationOnly && !this.store?.page?.threadRootId ? $r('sys.symbol.open_sidebar') : $r('sys.symbol.chevron_left'),
      label: this.conversationOnly && !this.store?.page?.threadRootId ? this.copy('v134_pane_list_expand') : chatStrings(this.locale).back,
      onAction: (): void => { if (!this.handlePaneBack()) this.onBack(); } })
  }

  private headerStatusText(): string {
    return this.store?.page?.snapshot.room.kind === 'group' ?
      harmonyV12String(getContext(this), 'g1_member_count', String(this.groupMark().members.length)) : '';
  }

  private openHeaderSettings(): void {
    if (this.store?.page?.snapshot.room.kind === 'group') this.onSettings(this.store);
  }

  private headerText(): string {
    const root = this.version >= 0 ? this.store?.threadRoot() : undefined;
    return (root && !root.deleted ? chatTopicTitle(root) : '') || (this.store?.page?.snapshot.room.name ?? '');
  }

  private renamableRoot(): ChatMessage | undefined {
    const root = this.version >= 0 ? this.store?.threadRoot() : undefined;
    return root && this.store?.canRename(root) ? root : undefined;
  }

  @Builder
  topicMenu(root: ChatMessage) {
    Menu() {
      MenuItem({ content: $r('app.string.g2_rename_topic') }).onClick((): void => { this.renameTarget = root; })
      if (this.store?.canLock(root)) {
        MenuItem({ content: root.locked ? $r('app.string.link162_unlockTopic') : $r('app.string.link162_lockTopic') })
          .onClick((): void => this.toggleLock(root))
      }
      MenuItem({ content: chatStrings(this.locale).settings }).onClick((): void => this.openHeaderSettings())
    }
  }

  @Builder
  headerTitle() {
    Row({ space: UI_SPACE_INLINE }) {
      if (this.store?.page?.snapshot.room.kind === 'group') {
        BotGroupDuoAvatar({ group: this.groupMark(), diameter: GROUP_HEADER_AVATAR_SIZE })
      }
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
    if (this.store?.page?.snapshot.room.kind === 'group') {
      if (this.store.capability('personalMask')) {
        ConversationHeaderButton({ glyph: $r('sys.symbol.at'), label: chatActionStrings(this.locale).mentions,
          unread: (this.live()?.unreadMentionCount() ?? 0) > 0 || this.store.summaries.some((row: ChatConversationSummary): boolean =>
            row.roomId === this.store?.page?.snapshot.room.id && row.mentioned),
          onAction: (): void => this.openMenu('mentions') })
      }
      ConversationHeaderButton({ glyph: $r('sys.symbol.message'), label: chatActionStrings(this.locale).topics,
        unread: (this.live()?.unreadTopics().length ?? 0) > 0, onAction: (): void => this.openMenu('topics') })
      if (this.renamableRoot()) {
        Column() {
          ConversationHeaderButton({ glyph: $r('sys.symbol.ellipsis_circle'), label: this.copy('home_list_more'),
            onAction: (): void => { this.topicMenuOpen = true; } })
        }.bindMenu(this.topicMenuOpen, this.topicMenu(this.renamableRoot()!),
          uiMenuOptions((): void => { this.topicMenuOpen = false; }, Placement.BottomRight))
      } else {
        ConversationHeaderButton({ glyph: $r('sys.symbol.ellipsis_circle'), label: chatStrings(this.locale).settings,
          onAction: (): void => { if (this.store) this.onSettings(this.store); } })
      }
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

  private panelRows(): ChatMessage[] {
    if (this.menu !== 'topics') return this.store?.mentionMessages ?? [];
    const rows = (this.store?.topicRoots ?? []).filter((row: ChatMessage): boolean => this.topicScope === 1 ||
      this.store?.topicRelevant(row) === true);
    const query = this.topicSearch.trim().toLocaleLowerCase();
    return query ? rows.filter((message: ChatMessage): boolean => this.panelText(message).toLocaleLowerCase().includes(query)) : rows;
  }

  @Builder
  panelHeaderAction() {
    if (this.menu === 'mentions' && this.version >= 0 && this.store?.unreadMentionCount()) {
      UiActionButton({ label: $r('app.string.g1_mark_mentions_read'), compact: true,
        onAction: (): void => { void this.run(async (): Promise<void> => { await this.store?.markLoadedMentionsRead(util.generateRandomUUID()); }); } })
    }
  }

  @Builder
  panelContent() {
    Column({ space: UI_SPACE_INLINE }) {
      if (this.menu === 'topics' && this.store?.activityError) {
        UiInlineError({ message: this.errorText(this.store.activityError) })
      }
      if (this.menu === 'topics') {
        Row() {
        ChatSegmented({ labels: [this.copy('g1_thread_related'), this.copy('g1_thread_all')], selected: this.topicScope,
          onSelect: (index: number): void => { this.topicScope = index; } })
        }.width('100%').constraintSize({ maxWidth: UI_CONVERSATION_SEGMENT_MAX_WIDTH })
        Search({ value: this.topicSearch, placeholder: $r('app.string.g1_search_topics') })
          .onChange((value: string): void => { this.topicSearch = value; })
      }
      if (this.version >= 0 && this.menu === 'topics' && this.panelLoaded && !this.panelRows().length) {
        UiEmptyState({ heading: this.topicsEmptyText() })
      } else if (this.version >= 0 && this.menu === 'mentions' && this.panelLoaded && !this.panelRows().length) {
        UiEmptyState({ heading: $r('app.string.group169_mentions_empty') })
      }
      if (this.version >= 0 && this.panelRows().length) {
        UiCard({ inset: 0 }) {
          ForEach(this.panelRows(), (message: ChatMessage) => {
            UiListRow({ label: this.memberName(message.authorId, message.author.name), detail: this.panelText(message), showChevron: true,
              leadingDot: this.store?.mentionUnread(message.id) ? $r('app.color.accent') : undefined, onRowClick: (): void => {
              if (this.menu === 'mentions') { void this.run((): Promise<void> => this.selectMention(message)); return; }
              this.openTopic(message.id);
            } })
          }, (message: ChatMessage): string => message.id + ':' + this.panelText(message))
        }
      }
      if (this.menu === 'topics' && this.store?.topicBefore) {
        UiActionButton({ label: chatStrings(this.locale).older, compact: true,
          onAction: (): void => { void this.run(async (): Promise<void> => { await this.store?.loadTopics(true); }); } })
      }
    }.width('100%').alignItems(HorizontalAlign.Start).padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE })
  }

  private async run(action: () => Promise<void>): Promise<void> {
    try { await action(); this.error = ''; } catch (e) { this.error = e instanceof Error ? e.message : 'CHAT_UNAVAILABLE'; }
  }
  private cancelAttachmentPick(): void {
    this.attachmentPick?.cancel();
    this.finishAttachmentPick();
  }

  private finishAttachmentPick(): void {
    this.stopAttachmentAuthWatch?.();
    this.stopAttachmentAuthWatch = undefined;
    this.attachmentPick = undefined;
    this.attachmentRoom = '';
    this.picking = false;
  }

  private async pick(source: ChatAttachmentSource, recent: string[] = []): Promise<void> {
    const picker = this.attachmentPicker, page = this.store?.page;
    if (!picker || !page || this.picking) return;
    const key = this.draftKey;
    const room = page.snapshot.room.id;
    const operation = new ChatUploadOperation();
    const auth = AppServices.instance.auth;
    const epoch = auth.sessionEpoch;
    const account = auth.cacheAccountId;
    this.attachmentPick = operation;
    this.attachmentRoom = room;
    this.stopAttachmentAuthWatch = auth.onChanged((): void => {
      if (auth.sessionEpoch !== epoch || auth.cacheAccountId !== account) this.cancelAttachmentPick();
    });
    this.attachmentMenu = false;
    this.picking = true;
    const upload = (block: ChatBlock, imageUri: string, size: number): void => {
      if (imageUri) this.drafts.imageUris.set(block.mediaId ?? '', imageUri);
      else this.drafts.fileSizes.set(block.mediaId ?? '', size);
      if (key === this.draftKey) this.attachments = this.attachments.concat([block]);
      else { const draft = this.drafts.read(key); draft.attachments.push(block); this.drafts.write(key, draft); }
    };
    try {
      const remaining = 20 - this.attachments.length;
      if (recent.length) await picker.uploadPhotos(room, recent.slice(0, remaining), upload, operation);
      else await picker.pick(room, source, remaining, upload, operation);
      if (operation.active) this.error = '';
    } catch (e) {
      if (operation.active) this.error = e instanceof Error ? e.message : 'CHAT_UNAVAILABLE';
    } finally {
      if (this.attachmentPick === operation) this.finishAttachmentPick();
    }
  }
  private copy(key: string): string {
    return harmonyV12String(this.getUIContext().getHostContext(), key);
  }
  private errorText(code: string): string {
    if (code === 'ATTACHMENT_TOO_LARGE') return this.copy('chat_attachment_too_large');
    if (code === 'ATTACHMENT_EMPTY') return this.copy('composer_attachment_empty');
    if (code === 'ATTACHMENT_READ_FAILED') return this.copy('composer_attachment_read_failed');
    if (code === 'MEDIA_UPLOAD_FAILED') return this.copy('composer_attachment_upload_failed');
    if (code === 'HTTP_409') return this.copy('v161_chat_conflict');
    if (code === 'NOTHING_TO_STOP') return this.copy('v161_nothing_to_stop');
    if (code === 'MESSAGE_UNAVAILABLE' || code === 'QUOTE_UNAVAILABLE') return this.copy('v161_message_unavailable');
    return chatErrorText(this.locale, code);
  }
  private panelText(message: ChatMessage): string {
    if (this.menu === 'topics') return this.store?.topicText(message, this.copy('v143_ui_status_running')) ?? '';
    return (this.store?.mentionUnread(message.id) ? '● ' : '') + this.memberName(message.authorId, message.author.name) + ': ' + chatMessageText(message).slice(0, 100);
  }
  private async selectMention(message: ChatMessage): Promise<void> {
    const store = this.store;
    if (!store || this.locatingMention) return;
    this.locatingMention = true;
    try {
      this.mentionDwell.clear(); this.targetMessage = '';
      if (message.threadRootId) this.rememberMainPosition();
      this.panelLoaded = false;
      this.panelLoadRevision++;
      const target = await store.locate(message, (): boolean => this.alive && this.foreground && this.store === store && this.menu === 'mentions');
      if (target && this.alive && this.store === store) {
        this.readingPosition = undefined;
        this.targetMessage = target;
        this.menu = '';
      }
    } finally { this.locatingMention = false; this.updateMentionRead(); }
  }
  private async stopTopic(): Promise<void> {
    const store = this.store;
    if (!store || this.stoppingTopic) return;
    this.stoppingTopic = true;
    try { await store.stopTopic(util.generateRandomUUID(), (): boolean => this.alive && this.foreground && this.store === store); }
    finally { this.stoppingTopic = false; }
  }
  @State private remaining: number = 0;
  private cooldownTimer: number = -1;

  private foregroundChanged(): void { this.syncCooldown(); this.updateMentionRead(); }

  private syncCooldown(): void {
    clearTimeout(this.cooldownTimer);
    const until = this.store?.cooldownDeadline() ?? 0;
    const tick = (): void => {
      this.remaining = Math.max(0, Math.ceil((until - Date.now()) / 1000));
      if (this.remaining && this.foreground) this.cooldownTimer = setTimeout(tick, 1000);
    };
    tick();
  }

  private async deleteMessage(message: ChatMessage): Promise<void> {
    const store = this.store, page = store?.page;
    if (!store || !page) return;
    const confirmed = await uiConfirm(this.getUIContext(), uiConfirmCopy(this.copy('g1_delete_message_title'),
      this.copy('g1_delete_message_body'), this.copy('g1_delete_message'), chatActionStrings(this.locale).cancel, true));
    if (!confirmed || this.store !== store || store.page?.snapshot.room.id !== page.snapshot.room.id) return;
    await this.run(async (): Promise<void> => {
      await store.manage('deleteMessage', { 'messageId': message.id }, util.generateRandomUUID());
    });
  }

  private async renameTopic(message: ChatMessage, title: string): Promise<void> {
    await this.store?.manage('renameTopic', { 'messageId': message.id, 'title': title }, util.generateRandomUUID());
  }

  private toggleLock(message: ChatMessage): void {
    const input: Record<string, Object | null> = { 'messageId': message.id, 'locked': !message.locked };
    this.run(async (): Promise<void> => { await this.store?.manage('lockTopic', input, util.generateRandomUUID()); });
  }

  private memberName(id: string, name: string): string {
    const page = this.store?.page;
    return page ? chatDisplayName(page.snapshot, id, name) : name;
  }
  private async sendRich(message: ChatMessage, value: string, operationId: string): Promise<boolean> {
    const store = this.store, page = store?.page;
    if (!store || !page || page.snapshot.room.archived || page.snapshot.room.dissolved_at || store.threadRoot()?.locked) return false;
    const mentions = page.snapshot.room.kind !== 'direct' && message.author.kind === 'bot'
      && page.snapshot.members.some((member: ChatMember): boolean => member.id === message.authorId && member.state === 'joined')
      ? [message.authorId] : [];
    const body: ChatSendBody = { operationId, content: [{ type: 'text', text: value }], mentions };
    if (page.threadRootId) body.threadRootId = page.threadRootId;
    const key = this.draftKey;
    try {
      await store.send(body, '', (): void => this.followOwnSend(store, key));
      return true;
    }
    catch (_error) { return false; }
  }

  private async send(): Promise<void> {
    const store = this.store, page = store?.page;
    if (!store || !page || this.sending || this.picking || (!this.pickedPlugin && !this.draft.trim() && !this.attachments.length)) return;
    this.sending = true; const sent = this.draftContent(), key = this.draftKey, text = sent.text;
    const content: ChatBlock[] = text ? [{ type: 'text', text }] : [];
    if (this.pickedPlugin) content.push(buildBotGroupPluginCard(this.pickedPlugin.pluginId, this.pickedPlugin.scope, this.pickedPlugin.name,
          harmonyV12String(getContext(this), this.pickedPlugin.scope === 'organization' ? 'v171_organizationPlugins' : 'v171_pluginTitle')) as ChatBlock);
    const body: ChatSendBody = { operationId: util.generateRandomUUID(), content: content.concat(sent.attachments), mentions: sent.mentions.filter((id: string): boolean => {
      const member = page.snapshot.members.find((item: ChatMember): boolean => item.id === id);
      return member !== undefined && text.includes('@' + this.memberName(id, member.name));
    }) };
    if (page.threadRootId) body.threadRootId = page.threadRootId;
    if (sent.mentionAll) body.mentionAudience = 'humans';
    await this.run(async (): Promise<void> => {
      await store.send(body, sent.quoteId, (): void => {
        if (key === this.draftKey) this.pickedPlugin = null;
        this.drafts.consume(key, sent);
        this.followOwnSend(store, key);
      });
    }); this.sending = false;
  }
  private refreshNow(): void {
    this.run(async (): Promise<void> => { if (this.store?.page) await this.store.refresh(); else await this.store?.loadConversations(); });
  }
  private markTranscriptInteraction(): boolean {
    if (!this.passiveRestore || this.interactedAfterRestore) return false;
    this.interactedAfterRestore = true;
    this.onRestoredInteraction();
    return true;
  }

  private followOwnSend(store: ChatStore, key: string): void {
    if (!this.alive || this.store !== store || this.draftKey !== key) return;
    this.hasNewMessages = false;
    this.targetMessage = '';
    this.timelineScroll.jumpLatest(this.conversationScroller);
  }

  private async viewport(ids: string[], atEnd: boolean): Promise<void> {
    this.visibleMessages = ids;
    this.atLatest = atEnd;
    if (atEnd) this.hasNewMessages = false;
    this.updateMentionRead();
    if (this.targetMessage && !ids.includes(this.targetMessage) && atEnd) this.targetMessage = '';
    if ((this.passiveRestore && !this.interactedAfterRestore) || this.locatingMention || this.menu === 'mentions' || this.reading || !this.foreground || !atEnd) return;
    const store = this.store, generation = this.readGeneration;
    if (!store || !this.alive) return;
    this.reading = true;
    try { await store.markRead(ids, atEnd, this.foreground); }
    catch (error) {
      if (this.alive && this.foreground && this.store === store && generation === this.readGeneration) {
        uiToast(this.getUIContext(), chatErrorText(this.locale, (error as Error).message));
      }
    } finally { if (generation === this.readGeneration) this.reading = false; }
  }
  @State private pullRefreshing: boolean = false;

  private async pullRefresh(): Promise<void> {
    const store = this.store;
    if (!store || this.pullRefreshing) return;
    this.pullRefreshing = true;
    try {
      await store.loadConversations();
      if (this.alive && store === this.store && store.error) {
        uiToast(this.getUIContext(), chatErrorText(this.locale, store.error));
      }
    } catch (_error) {
      if (this.alive && store === this.store) uiToast(this.getUIContext(), chatErrorText(this.locale, 'CHAT_UNAVAILABLE'));
    } finally {
      this.pullRefreshing = false;
    }
  }

  @State @Watch('updateMentionRead') private attachmentMenu: boolean = false;

  private draftImages(): ComposerImage[] {
    return this.attachments.filter((block: ChatBlock): boolean => this.drafts.imageUris.has(block.mediaId ?? ''))
      .map((block: ChatBlock): ComposerImage => {
        const image = new ComposerImage();
        image.localId = block.mediaId ?? '';
        image.uri = this.drafts.imageUris.get(image.localId) ?? '';
        image.name = block.caption ?? '';
        image.status = 'ready';
        return image;
      });
  }

  private draftFiles(): ComposerFile[] {
    return this.attachments.filter((block: ChatBlock): boolean => !this.drafts.imageUris.has(block.mediaId ?? ''))
      .map((block: ChatBlock): ComposerFile => {
        const file = new ComposerFile();
        file.localId = block.mediaId ?? '';
        file.name = block.caption ?? '';
        file.size = this.drafts.fileSizes.get(file.localId) ?? 0;
        file.status = 'ready';
        return file;
      });
  }

  private removeAttachment(id: string): void {
    this.attachments = this.attachments.filter((block: ChatBlock): boolean => block.mediaId !== id);
    this.drafts.imageUris.delete(id);
    this.drafts.fileSizes.delete(id);
  }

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
    if (this.store?.page?.snapshot.room.kind !== 'direct') {
      UiListRow({ label: $r('app.string.v171_sendPlugin'), showChevron: true, onRowClick: (): void => {
        this.attachmentMenu = false;
        this.pluginPicker = true;
      } })
    }
    ConversationAttachmentPicker({ remaining: 20 - this.attachments.length,
      onRecent: (uris: string[]): void => { void this.pick('photos', uris); }, actionEnabled: !this.picking && this.attachments.length < 20,
      onPhotos: (): void => { void this.pick('photos'); }, onCamera: (): void => { void this.pick('camera'); },
      onFiles: (): void => { void this.pick('files'); } })
  }

  private detailsReactions(_version: number): ChatReaction[] {
    const message = this.store?.page?.messages.find((item: ChatMessage) => item.id === this.detailsId);
    return message?.deleted ? [] : message?.reactions ?? [];
  }

  private toggleReaction(id: string, reaction: ChatReaction): void {
    const recent = this.recentReactions;
    const order = reaction.me ? undefined : recent?.reserve();
    this.run(async (): Promise<void> => {
      await this.store?.react(id, reaction.emoji, !reaction.me, util.generateRandomUUID(), (): void => {
        if (recent && order !== undefined) this.quickReactions = recent.accept(reaction.emoji, order);
      });
    });
  }

  private showConversationList(): boolean {
    return !this.conversationOnly && !this.store?.page;
  }

  @Builder
  workspaceContent() {
    Column({ space: UI_SPACE_INLINE }) {
      if (this.showConversationList()) {
        Row() {
          Column() { this.listLeading() }.layoutWeight(1).alignItems(HorizontalAlign.Start)
          ChatIconButton({ symbol: $r('sys.symbol.arrow_clockwise'), label: chatStrings(this.locale).refresh, onTap: (): void => { this.refreshNow(); } })
          if (this.invitation) {
            ChatIconButton({ symbol: $r('sys.symbol.link'), label: chatActionStrings(this.locale).join, onTap: (): void => { this.menu = this.menu === 'join' ? '' : 'join'; } })
          }
        }.width('100%').alignItems(VerticalAlign.Center).padding({ left: 16, right: 8 })
      }
      if (this.error || this.store?.error) {
        UiInlineError({ message: this.errorText(this.error || this.store?.error || ''),
          actionLabel: chatStrings(this.locale).retry,
          onAction: this.store?.loading ? undefined : this.store?.page ? (): void => this.refreshNow() : this.onRetryOpen })
      }
      if (this.version >= 0 && this.store?.loading) { LoadingProgress().width(32).height(32) }
      if (this.showConversationList()) {
        if (this.menu === 'join' && this.invitation) {
          ChatInvitePanel({store:this.invitation,locale:this.locale,inputLabel:chatActionStrings(this.locale).invite,previewLabel:chatActionStrings(this.locale).preview,
            acceptLabel:chatActionStrings(this.locale).join,openLabel:chatStrings(this.locale).groups,retryLabel:chatStrings(this.locale).retry,
            uncertainLabel:chatStrings(this.locale).unknown,onJoined:(id:string):void=>{this.run(async():Promise<void>=>{await this.store?.loadConversations();await this.store?.open(id);this.menu='';});}})
        }
        Refresh({ refreshing: this.pullRefreshing }) {
        ChatConversationList({ showEmpty: this.store !== null && !this.store?.loading && !this.error && !this.store?.error, localCompanions: this.localCompanions, onLocalCompanion: this.onLocalCompanion, deviceName: this.deviceName, summaries: this.store?.summaries ?? [],
          onVisibleGroups: (ids: string[]): void => { this.run(async (): Promise<void> => { await this.store?.loadSummaries(ids); }); }, rooms: (this.store?.rooms ?? []).slice(), actors: this.store?.me?.capabilities?.['companionHome'] === true ? this.store.actors : [], labels: chatStrings(this.locale),
          onOpenCompanion: (actor: ChatActor): void => { if (this.onCompanion) this.onCompanion(actor); else this.run(async (): Promise<void> => { await this.store?.openCompanion(actor); }); },
          onOpenGroup: (id: string): void => { this.run(async (): Promise<void> => { await this.store?.open(id); }); },
        }).layoutWeight(1)
        }
        .onRefreshing((): void => { void this.pullRefresh(); }).layoutWeight(1).width('100%')
      }
    }.width('100%').height('100%').constraintSize({ maxWidth: CHAT_SINGLE_PANE_MAX_WIDTH })
  }

  private mentionOptions(): GroupMentionOption[] {
    const store = this.store, page = this.version >= 0 ? store?.page : undefined;
    if (!store || !page) return [];
    const room = page.snapshot.room, self = store.me?.actor.id ?? '';
    const quote = this.quoteId ? page.messages.find((message: ChatMessage): boolean => message.id === this.quoteId) : undefined;
    const allowAll = store.capability('groupMentionAudiences') && room.kind === 'group' &&
      (room.allow_member_mention_all === true || !!chatManager(page.snapshot, self));
    return serverMentionOptions(page.snapshot.members, self, store.timelineMessages(), store.threadRoot(), {
      query: chatMentionQuery(this.draft) ?? '', all: allowAll ? chatActionStrings(this.locale).mentionAll.slice(1) : undefined,
      direct: room.kind === 'direct', assistantEnabled: room.assistant !== false,
      context: { mode: page.threadRootId ? 'thread' : 'group', quoteMessageId: this.quoteId || undefined,
        quoteAuthorName: quote ? this.memberName(quote.authorId, quote.author.name) : undefined,
        topicText: page.threadRootId ? undefined : room.name + ' ' + (room.topic ?? '') }
    });
  }

  private pickMention(option: GroupMentionOption): void {
    this.mentionRevision++;
    this.draftRevision++;
    if (!option.id) this.mentionAll = true;
    else if (!this.mentions.includes(option.id)) this.mentions = this.mentions.concat([option.id]);
    this.draft = chatInsertMention(this.draft, '@' + option.label);
    this.menu = '';
  }

  @Builder
  conversationAccessories() {
    Column() {
        if (this.quoteId) {
          Row({ space: UI_SPACE_INLINE }) {
            Text(`${chatActionStrings(this.locale).quote}: ${this.store?.page?.messages.find((m: ChatMessage): boolean => m.id === this.quoteId)?.author.name ?? ''}`)
              .fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary')).layoutWeight(1).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            UiIconButton({ glyph: $r('sys.symbol.xmark'), label: chatActionStrings(this.locale).cancel, onAction: (): void => { this.quoteRevision++; this.quoteId = ''; } })
          }.width('100%').padding({ left: UI_SPACE_GROUP }).attributeModifier(new FloatingGlass())
        }
    }.width('100%')
      .constraintSize({ maxWidth: CHAT_SINGLE_PANE_MAX_WIDTH })
      .padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE })
      .alignSelf(ItemAlign.Center)
  }

  private saveGalleryImage(index: number): void {
    const room = this.store?.page?.snapshot.room.id;
    const id = this.gallery[index];
    if (this.alive && this.foreground && room && id) this.onMedia(room, id, true);
  }

  private live(): ChatStore | null { return this.version >= 0 ? this.store : null; }

  private roomPending(): ChatPending[] {
    const store = this.live();
    return store?.pending.filter((p: ChatPending): boolean => p.roomId === store.page?.snapshot.room.id) ?? [];
  }

  private pendingText(item: ChatPending): string {
    return item.body.content.filter((block: ChatBlock): boolean => block.namespace !== 'cindy.quote')
      .map((block: ChatBlock): string => block.text ?? block.fallback ?? block.caption ?? '').join(' ').trim();
  }

  @Builder
  mentionCandidates() {
    Column() {
      if (this.version >= 0 && this.menu === 'members' && this.canShowEditor()) {
        Column() {
          ChatMentionPicker({ topGap: this.quoteId || (!this.fullScreenInput && this.roomPending().length) ? UI_SPACE_INLINE : 0,
            availableHeight: this.dockViewport - this.editorMinimum,
            options: this.mentionOptions(), query: chatMentionQuery(this.draft) ?? '',
            onPick: (option: GroupMentionOption): void => this.pickMention(option) })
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
    ConversationComposer({ input: this.draft, inputId: 'ChatWorkspace-input', focused: this.inputFocused,
          inputGeneration: this.inputGeneration, acceptsInput: (generation: number): boolean => this.inputSession.accepts(generation),
          images: this.draftImages(), files: this.draftFiles(), sending: this.sending, floatingGlass: !this.fullScreenInput, fullScreen: this.fullScreenInput,
          dictationScope: this.draftKey, dictationVisible: this.foreground,
          registerVoiceFlush: (flush: (() => void) | undefined): void => { this.flushDictation = flush; },
          dictationSendAllowed: !this.remaining && !this.sending && !this.picking,
          sendCollapseRevision: this.inputGeneration,
          editorViewportHeight: this.paneHeight, pickerWindowHeight: this.pickerViewport,
          onMinimumHeight: (height: number): void => { this.editorMinimum = height; },
          onOpenFullScreen: (): void => this.changeFullScreen(true),
          onExpand: (): void => { this.inputFocused = true; },
          maxContentWidth: CHAT_SINGLE_PANE_MAX_WIDTH,
          horizontalPadding: !this.fullScreenInput && isWideSingleTaskPane(this.paneWidth, false) ? UI_SPACE_PAGE : UI_SPACE_GROUP, floatingBottomInset: this.bottomInset,
          showAddButton: this.attachmentPicker !== null, showStreamingStatus: false, placeholder: this.store?.page?.threadRootId ? this.copy('g1_thread_reply') : this.copy('g1_group_draft'),
          hasContent: !!this.pickedPlugin || !!this.draft.trim() || this.attachments.length > 0,
          canSend: !this.remaining && !this.sending && !this.picking && (!!this.pickedPlugin || !!this.draft.trim() || this.attachments.length > 0),
          onInputChange: (text: string): void => {
            this.draftRevision++; this.draft = text;
            if (chatMentionQuery(text) !== undefined) this.menu = 'members';
            else if (this.menu === 'members') this.menu = '';
          },
          onFocusChange: (focused: boolean): void => { this.inputFocused = focused; },
          onInputReady: (): void => {
            if (!this.restoreInputFocus) return;
            this.restoreInputFocus = false;
            focusControl.requestFocus('ChatWorkspace-input');
          },
          mentionLabel: chatActionStrings(this.locale).members,
          onMention: (): void => {
            if (chatMentionQuery(this.draft) === undefined) this.draft = chatInsertMention(this.draft, '@').trimEnd();
            this.draftRevision++; this.menu = 'members'; focusControl.requestFocus('ChatWorkspace-input');
          },
          onAdd: (): void => { this.closeMenu(); this.openAttachmentMenu(); }, onSend: (): void => { void this.send(); },
          resolveDraftFile: async (file: ComposerFile): Promise<DraftFileSource> => {
            const store = this.store;
            const room = store?.page?.snapshot.room.id;
            if (!store || !room) throw new Error('ATTACHMENT_UNAVAILABLE');
            const media = await store.attachmentSource(room, file.localId);
            return { url: media.url, mimeType: media.type, size: Number(media.size) };
          },
          onRemoveImage: (id: string): void => this.removeAttachment(id), onRemoveFile: (id: string): void => this.removeAttachment(id) })
          .bindContentCover($$this.pluginPicker, this.choosePlugin(), uiWindowPaneSheetOptions((): void => { this.pluginPicker = false; }))
        .bindSheet($$this.attachmentMenu, this.attachmentActions(), conversationContextSheetOptions((): void => { this.attachmentMenu = false; }))
  }

  @Builder
  conversationMessages() {
      if (this.error || this.live()?.error) {
        UiInlineError({ message: this.errorText(this.error || this.live()?.error || ''),
          actionLabel: chatStrings(this.locale).retry,
          onAction: this.store?.loading ? undefined : this.store?.page ? (): void => this.refreshNow() : this.onRetryOpen })
      }
      if (this.version >= 0 && this.store?.loading) { LoadingProgress().width(32).height(32) }
    if (this.version >= 0 && this.store?.page) {
        if (this.store.page.threadRootId) {
          if (this.live()?.capability('groupSingleSpeaker') && this.live()?.page?.verified !== false) {
            ChatTextButton({ label: this.copy('v161_stop_topic'), enable: !this.stoppingTopic,
              onTap: (): void => { this.run(async (): Promise<void> => this.stopTopic()); } })
          }

        }
        if (this.live()?.timelineMessages().length) {
          ForEach([this.draftKey], (_scope: string) => {
            if (this.store?.page) {
        ChatTimeline({ diagramsActive: !this.diagramSource, scroller: this.conversationScroller, timelineScroll: this.timelineScroll,
          readingPosition: this.readingPosition, hasEarlier: !!this.store.page.threadRootId || !!this.store.page.before,
          hasOlder: !!this.store.page.before, olderStatus: this.version >= 0 ? this.store.olderStatus() : 'idle',
          onOlder: (retry: boolean): void => { void this.store?.loadOlder(retry); }, onNewMessages: (): void => { this.hasNewMessages = true; this.atLatest = false; }, paneWidth: this.paneWidth, onSelectText: (value: string): void => { this.selectionText = value; }, quickReactions: this.quickReactions, threadReplies: this.store.threadReplySamples(), threadReads: this.store.page.snapshot.reads ?? [], roomId: this.store.page.snapshot.room.id,
          richSendEnabled: !this.store.page.snapshot.room.archived && !this.store.threadRoot()?.locked,
          onDiagram: (source: string): void => { this.diagramSource = source; },
          onRichSend: (message: ChatMessage, value: string, id: string): Promise<boolean> => this.sendRich(message, value, id),
          processTarget: (message: ChatMessage): ChatOwnedTaskTarget | null => {
            const store = this.store, snapshot = store?.page?.snapshot;
            if (!store?.me || !snapshot) return null;
            const block = message.content.find((item: ChatBlock): boolean => item.namespace === 'cindy.work-record');
            return block ? ownedChatTask(message, block, snapshot, store.actors, store.me.actor.id, this.canControlDevice) : null;
          },
          foreground: this.foreground, thumbnailQueue: this.thumbnails,
          onPublicImage: (url: string, gallery: string[]): void => {
            const index = gallery.indexOf(url);
            this.publicImageIndex = Math.max(0, index);
            this.publicImages = index >= 0 ? gallery : [url];
          },
          onGallery: (ids: string[], index: number): void => { this.galleryIndex = index; this.gallery = ids; }, firstUnreadId: this.firstUnreadId, scrollToLatestRevision: this.scrollToLatestRevision, members: this.store.page.snapshot.members, memberRevision: this.memberRevision,
          canReact: !this.store.page.snapshot.room.archived && !this.store.threadRoot()?.locked,
          author: (m: ChatMessage): string => this.memberName(m.authorId, m.author.name), viewerId: this.store.me?.actor.id ?? '', messages: this.store.timelineMessages(), labels: chatStrings(this.locale), locale: this.locale,
          interactive: this.store.page.snapshot.room.kind !== 'direct', allowTopics: this.store.page.snapshot.room.kind === 'group', targetMessage: this.targetMessage,
          onCard: (message: ChatMessage): void => {
            const page = this.store?.page; if (!page || !this.store?.me) return;
            for (let i = 0; i < message.content.length; i++) {
              const target = ownedChatTask(message, message.content[i], page.snapshot, this.store.actors, this.store.me.actor.id, this.canControlDevice);
              if (target) { this.onOwnedTask(target); return; }
            }
          },
          onUserScroll: (): boolean => {
            const firstInteraction = this.markTranscriptInteraction();
            return (this.store?.resumeRoomReading() ?? false) || firstInteraction;
          },
          onMessageTap: (): void => {
            if (this.markTranscriptInteraction()) void this.viewport(this.visibleMessages, this.atLatest);
          },
          onViewport: (ids: string[], atEnd: boolean): void => { void this.viewport(ids, atEnd); },
          onQuote: (message: ChatMessage): void => { this.quoteRevision++; this.quoteId = message.id; },
          onAddReaction: (message: ChatMessage): void => { this.reactionId = message.id; },
          canDelete: (message: ChatMessage): boolean => this.store?.canDeleteMessage(message) === true,
          onDelete: (message: ChatMessage): void => { void this.deleteMessage(message); },
          canRename: (message: ChatMessage): boolean => this.store?.canRename(message) === true,
          onRename: (message: ChatMessage): void => { this.renameTarget = message; },
          canLock: (message: ChatMessage): boolean => this.store?.canLock(message) === true,
          toggleLock: (message: ChatMessage): void => this.toggleLock(message),
          onTopic: (message: ChatMessage): void => this.openTopic(message.threadRootId || message.id),
          onMention: (message: ChatMessage): void => { this.mentionRevision++; this.draftRevision++; if (!this.mentions.includes(message.authorId)) this.mentions = this.mentions.concat([message.authorId]); this.draft += `@${this.memberName(message.authorId, message.author.name)} `; },
          onMedia: (id: string, save?: boolean): void => { const room = this.store?.page?.snapshot.room.id; if (room) this.onMedia(room, id, save); },
          onDetails: (id: string, emoji: string): void => { this.initialEmoji = emoji; this.detailsId = id; },
          onReact: (message: ChatMessage, reaction: ChatReaction): void => this.toggleReaction(message.id, reaction),
        }).layoutWeight(1)
            }
          }, (scope: string): string => scope)
        } else if (!this.store.page.threadRootId && this.store.page.snapshot.room.kind === 'group') {
          UiEmptyState({ heading: $r('app.string.group169_timeline_empty_title'),
            message: $r('app.string.group169_timeline_empty_description') })
        }
    }
  }

  private canShowEditor(): boolean {
    const store = this.live();
    return this.fullScreenInput || (!!store?.page && store.page.snapshot.room.kind !== 'direct' && !store.threadRoot()?.locked);
  }

  @Builder
  conversationDockAccessories() {
    if (this.fullScreenInput) {
      this.conversationAccessories()
    } else if (this.live()?.page) {
      Column({ space: UI_SPACE_INLINE }) {
        if (this.showMentionNotice && this.live()!.unreadMentionCount()) {
          Row({ space: UI_SPACE_INLINE }) {
            UiActionButton({ label: chatActionStrings(this.locale).mentions + ' · ' + String(this.live()!.unreadMentionCount()), compact: true,
              onAction: (): void => {
                const message = this.store?.mentionMessages.find((item: ChatMessage): boolean => this.store?.mentionUnread(item.id) === true);
                if (message) { this.menu = 'mentions'; void this.run((): Promise<void> => this.selectMention(message)); }
              } })
            UiIconButton({ glyph: $r('sys.symbol.xmark'), label: chatActionStrings(this.locale).cancel,
              onAction: (): void => { this.showMentionNotice = false; } })
          }.attributeModifier(new FloatingGlass())
        }
        if (this.live()!.unreadTopics().length) {
          UiActionButton({ label: harmonyV12String(getContext(this), 'g1_topics_with_replies', String(this.live()!.unreadTopics().length)),
            compact: true, onAction: (): void => {
              const store = this.store;
              const unread = store?.unreadTopics() ?? [];
              if (unread.length === 1 && store?.page) {
                this.openTopic(unread[0].id);
              } else {
                this.topicScope = 0;
                this.openMenu('topics');
              }
            } }).attributeModifier(new FloatingGlass())
        }
        if (this.live()?.threadRoot()?.locked) {
          Text($r('app.string.link162_topicLocked')).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
            .padding(UI_SPACE_INLINE).attributeModifier(new FloatingGlass())
          if (this.live()!.canLock(this.live()!.threadRoot()!)) {
            UiActionButton({ label: $r('app.string.link162_unlockTopic'), onAction: () => this.toggleLock(this.store!.threadRoot()!) })
          }
        } else if (this.live()?.page?.snapshot.room.kind !== 'direct') {
        if (this.live()!.interval()) {
          Text(harmonyV12String(getContext(this), this.live()!.topicPost() ?
            (this.remaining ? 'link162_slowmodeTopicCooldown' : 'link162_slowmodeTopicActive') :
            (this.remaining ? 'link162_slowmodeCooldown' : 'link162_slowmodeActive'),
            slowDuration(getContext(this), this.remaining || this.live()!.interval()))).fontSize(UI_FONT_SECONDARY)
            .fontColor($r('app.color.text_secondary')).padding(UI_SPACE_INLINE).attributeModifier(new FloatingGlass())
        }
        if (this.reactionId) {
          Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center }) {
            ForEach(GROUP_REACTION_EMOJIS, (emoji: string) => { UiActionButton({ label: emoji, compact: true, onAction: (): void => { const id = this.reactionId; const picked = this.store?.page?.messages.find((message: ChatMessage): boolean => message.id === id)?.reactions?.find((reaction: ChatReaction): boolean => reaction.emoji === emoji); this.toggleReaction(id, picked ?? { emoji, count: 0, me: false }); this.reactionId = ''; } }) }, (emoji: string): string => emoji)
            UiActionButton({ label: chatActionStrings(this.locale).cancel, compact: true, onAction: (): void => { this.reactionId = ''; } })
          }.width('100%').attributeModifier(new FloatingGlass())
        }
        this.conversationAccessories()
        ForEach(this.roomPending(), (p: ChatPending) => {
          Row({ space: UI_SPACE_INLINE }) {
            Column() {
              if (this.pendingText(p)) {
                Text(this.pendingText(p)).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_primary')).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              Text(p.state === 'unknown' ? chatStrings(this.locale).unknown : chatErrorText(this.locale, p.state)).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
            }.layoutWeight(1).alignItems(HorizontalAlign.Start)
            if (p.state !== 'sending') {
              UiActionButton({ label: $r('app.string.v170_pending_remove'), compact: true, onAction: (): void => { this.run(async (): Promise<void> => { await this.store?.discard(p.body.operationId); }); } })
            }
            if (!this.remaining && p.state !== 'sending') {
              UiActionButton({ label: chatStrings(this.locale).retry, compact: true, onAction: (): void => { this.run(async (): Promise<void> => { await this.store?.retry(p.body.operationId); }); } })
            }
          }.width('100%').constraintSize({ minHeight: UI_TOUCH_TARGET_MIN }).padding({ left: UI_SPACE_GROUP, right: UI_SPACE_INLINE, top: UI_SPACE_INLINE, bottom: UI_SPACE_INLINE }).attributeModifier(new FloatingGlass())
        }, (p: ChatPending): string => p.body.operationId + ':' + p.state)
        }
      }.width('100%').padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE })
    }
  }

  build() {
    Stack() {
      if (this.version >= 0 && this.store?.page) {
        ForEach([this.version >= 0 ? this.readGeneration : 0], (_visit: number) => {
        ConversationScaffold({ scroller: this.conversationScroller, keyboardInset: this.keyboardInset,
          onEditorViewportHeight: (height: number): void => { this.paneHeight = height; },
          onDockViewportHeight: (height: number): void => { this.dockViewport = height; },
          fullScreenInput: this.fullScreenInput, atLatest: this.atLatest, showJump: !this.atLatest, hasNewMessages: this.hasNewMessages, jumpEnabled: this.foreground,
          header: (): void => this.conversationHeader(),
          messages: (): void => this.conversationMessages(),
          accessories: (): void => this.conversationDockAccessories(),
          candidates: (): void => this.mentionCandidates(),
          composer: (): void => { if (this.canShowEditor()) this.conversationEditor(); },
          onJump: (): void => { this.targetMessage = ''; this.scrollToLatestRevision++; },
        })
          .onAreaChange((_old: Area, area: Area) => {
            this.pickerViewport = Number(area.height);
            this.paneWidth = Number(area.width);
          })
        }, (visit: number): string => String(visit))
      } else {
        this.workspaceContent()
      }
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
      if (this.gallery.length && this.store?.page) {
        ChatImageGallery({ references: this.gallery, initialIndex: this.galleryIndex,
          onSave: (index: number): void => this.saveGalleryImage(index),
          load: (id: string): Promise<string> => this.store!.imageSource(this.store!.page!.snapshot.room.id, id),
          onClose: (): void => { this.gallery = []; } })
      }
      if (this.menu === 'topics' || this.menu === 'mentions') {
        Column() {
          UiPaneSheet({ heading: this.menu === 'topics' ? chatActionStrings(this.locale).topics : chatActionStrings(this.locale).mentions,
            keyboardInset: this.keyboardInset, headerAction: (): void => this.panelHeaderAction(), content: (): void => this.panelContent(),
            onRequestClose: (): void => this.closeMenu() })
        }.width('100%').height('100%').padding({ bottom: this.keyboardInset })
      }
      if (this.renameTarget) {
        ChatTopicRenameSheet({ initialTitle: chatTopicTitle(this.renameTarget), keyboardInset: this.keyboardInset,
          save: (title: string): Promise<void> => this.renameTopic(this.renameTarget!, title),
          onClose: (): void => { this.renameTarget = null; } })
      }
      if (this.version >= 0 && this.detailsId && this.store?.page) {
        ChatReactionSheet({
          messageId: this.detailsId, reactions: this.detailsReactions(this.version),
          emoji: this.initialEmoji, viewerId: this.store.me?.actor.id ?? '',
          interactive: !this.store.page.snapshot.room.archived && !this.store.threadRoot()?.locked,
          load: async (emoji: string, current: () => boolean): Promise<ChatReactor[]> =>
            this.store ? this.store.reactors(this.detailsId, emoji, current) : [],
          onToggle: (reaction: ChatReaction): void => this.toggleReaction(this.detailsId, reaction),
          onClose: (): void => { this.detailsId = ''; },
        })
      }
    }.width('100%').height('100%')
  }
}
