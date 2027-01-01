import { cloudMemberAvatar, groupAvatarEntry } from '../../core/chat/ChatMemberAvatar';
import { ChatReadingPosition, ChatTimelineScroll } from './ChatTimelineScroll';
import { ChatTimelineRows } from './ChatTimelineRows';
import { SURFACE_SELECTED_OPACITY } from '../common/UiSurfaceTokens';
import { uiAnimateState } from '../UiKit';
import { ChatMessageBody } from './ChatMessageBody';
import { ChatProcessLine, ChatProcessMemory } from './ChatProcessLine';
import { CONVERSATION_LIST_TOP_INSET } from '../common/UiSurfaceTokens';
import { DrawerGesture } from '../common/TaskDrawer';
import { ChatThreadEntry } from './ChatThreadEntry';
import { ThreadResponder, chatEntryIndex, latestThreadResponders } from '../../core/chat/ChatTimelinePresentation';
import { ChatOlderStatus, ChatRead, compareChatSequence } from '../../core/chat/ChatModels';
import { ChatSwipeReply } from './ChatSwipeReply';
import { ChatHostAttachmentRow } from './ChatHostAttachmentRow';
import { ChatHostAttachment, ChatHostThumbnailQueue } from '../../core/chat/ChatHostMedia';
import { attachmentPreviewKind } from '../../core/chat/groupCards';
import { GROUP_IMAGE_TILE_NARROW, GROUP_IMAGE_TILE_WIDE, GROUP_IMAGE_TILE_SINGLE } from '../common/UiSurfaceTokens';
import { chatContinuesAuthor, chatSameDay } from '../../core/chat/ChatTimelinePresentation';
import { harmonyV12String, localDateLabel } from '../../core/HarmonyStrings';
import { pasteboard } from '@kit.BasicServicesKit';
import { TeammateAvatar } from '../TeammateAvatar';
import { TeammateRosterEntry } from '../../core/tasks/TeammateRoster';
import { UI_FONT_CAPTION, UI_ICON_SIZE_COMPACT, UI_SPACE_SECTION, UI_RADIUS_CONTROL } from '../UiKit';
import { GROUP_AVATAR_SIZE, GROUP_AUTHOR_GAP,
  GROUP_QUOTE_MAX_WIDTH, GROUP_QUOTE_STRIPE, GROUP_UNREAD_LINE_OPACITY } from '../common/UiSurfaceTokens';
import { ChatReactionBar } from './ChatReactions';
import { UiActionButton, UiIconButton } from '../common/UiActions';
import { bubbleColors } from '../../core/settings/UserBubble';
import { BubbleColors } from '../../core/settings/display';
import { DEFAULT_READING_SIZE, READING_SIZE_KEY, readingFont } from '../../core/settings/ReadingAppearance';
import { UI_FONT_BODY, UI_FONT_SECONDARY, UI_RADIUS_CONTENT, UI_SPACE_GROUP, UI_SPACE_INLINE, UI_SPACE_PAGE, UI_SPACE_TIGHT,
  UI_TOUCH_TARGET_MIN } from '../UiKit';
import { ChatMentionSegment, chatMentionSegments, chatTopicTitle } from '../../core/chat/groupCards';
import { brandOverlay, UiCardSurface } from '../common/UiSurfaceModifiers';
import { chatBodyText, chatCards, chatModeNotice, chatProcess, ChatCardView, ChatOwnedTaskTarget } from '../../core/chat/ChatCards';
import { ChatMessage, ChatMember, ChatBlock, ChatReaction, chatMessageText } from '../../core/chat/ChatModels';
import { chatActionStrings } from '../../core/chat/ChatStrings';
import { ChatStrings } from '../../core/chat/ChatStrings';

@Component
export struct ChatTimeline {
  @Prop diagramsActive: boolean = true;
  @StorageProp(READING_SIZE_KEY) private readingSize: number = DEFAULT_READING_SIZE;
  author: (m: ChatMessage) => string = (m: ChatMessage): string => m.author.name;
  @Prop memberRevision: number = 0;
  @Prop members: ChatMember[] = [];
  @Prop viewerId: string = '';
  @StorageProp('cindyUserBubble') preference: string = 'default';
  @StorageProp('cindyColorMode') mode: number = -1;

  private colorsFor(message: ChatMessage): BubbleColors | null {
    return this.viewerId && this.viewerId === message.authorId && !message.deleted ?
      bubbleColors(this.preference, this.mode) : null;
  }

  @Prop locale: string = 'zh-CN';
  @Prop canReact: boolean = true;
  @Prop interactive: boolean = true;
  @Prop allowTopics: boolean = true;
  @Prop quickReactions: string[] = [];
  @Prop threadReplies: ChatMessage[] = [];
  @Prop threadReads: ChatRead[] = [];
  @Prop richSendEnabled: boolean = false;
  onDiagram: (source: string) => void = () => {};
  onRichSend: (message: ChatMessage, text: string, id: string) => Promise<boolean> = async (): Promise<boolean> => false;
  processTarget: (message: ChatMessage) => ChatOwnedTaskTarget | null = () => null;
  @Prop roomId: string = '';
  @Prop foreground: boolean = true;
  @State private wideTimeline: boolean = false;
  @State private timelineWidth: number = 0;
  @Prop paneWidth: number = 0;
  thumbnailQueue: ChatHostThumbnailQueue | null = null;
  onPublicImage: (url: string, gallery: string[]) => void = () => {};
  onGallery: (ids: string[], index: number) => void = () => {};
  @Prop readingPosition?: ChatReadingPosition;
  @Prop firstUnreadId: string = '';
  @Prop hasEarlier: boolean = false;
  @Prop @Watch('hasOlderChanged') hasOlder: boolean = false;
  @Prop olderStatus: ChatOlderStatus = 'idle';
  onOlder: (retry: boolean) => void = (_retry: boolean): void => {};
  @State private historySlot: boolean = false;
  @State private rowPositions: Map<string, number> = new Map();
  private historyPulled: boolean = false;
  private rows: ChatTimelineRows = new ChatTimelineRows();
  private processes: Map<string, ChatProcessMemory> = new Map();
  timelineScroll: ChatTimelineScroll = new ChatTimelineScroll();
  onNewMessages: () => void = () => {};
  @Prop @Watch('locate') targetMessage: string = '';
  @Prop @Watch('jumpLatest') scrollToLatestRevision: number = 0;
  private jumpLatest(): void {
    if (this.messages.length) this.timelineScroll.jumpLatest(this.scroller);
  }
  onSelectText: (text: string) => void = () => {};
  canDelete: (message: ChatMessage) => boolean = () => false;
  onDelete: (message: ChatMessage) => void = () => {};
  scroller: Scroller = new Scroller();
  private visible: Set<string> = new Set();
  onCard: (message: ChatMessage) => void = (_m: ChatMessage): void => {};
  onQuote: (message: ChatMessage) => void = (_m: ChatMessage): void => {};
  onAddReaction: (message: ChatMessage) => void = (_m: ChatMessage): void => {};
  onUserScroll: () => boolean = (): boolean => false;
  onMessageTap: () => void = (): void => {};
  onViewport: (ids: string[], atEnd: boolean) => void = (_ids: string[], _atEnd: boolean): void => {};
  private targetIndex(): number {
    return this.messages.findIndex((m: ChatMessage): boolean => m.id === this.targetMessage);
  }
  private locate(): void {
    const index = this.targetIndex();
    if (index >= 0) {
      this.timelineScroll.release();
      this.scroller.scrollToIndex(index, false, ScrollAlign.CENTER);
      this.highlight(this.targetMessage);
    }
  }
  @Prop @Watch('messagesChanged') messages: ChatMessage[] = [];
  aboutToAppear(): void {
    this.historySlot = this.hasOlder;
    this.timelineScroll.reset(this.messageIds());
    this.trackRows();
    if (this.targetMessage && this.targetIndex() >= 0) {
      this.timelineScroll.release();
      this.highlight(this.targetMessage);
    }
  }

  private messageIds(): string[] { return this.messages.map((message: ChatMessage): string => message.id); }

  private trackRows(): void {
    this.rowPositions = new Map(this.messageIds().map((id: string, index: number): [string, number] => [id, index]));
    this.rows.replace(this.messages, (message: ChatMessage): string => this.rowKey(message));
  }

  private processMemory(id: string): ChatProcessMemory {
    const memory = this.processes.get(id) ?? new ChatProcessMemory();
    this.processes.set(id, memory);
    return memory;
  }

  private dropHidden(): void {
    Array.from(this.visible).forEach((id: string): void => {
      if (!this.timelineScroll.displayed(id)) this.visible.delete(id);
    });
  }

  private hasOlderChanged(): void {
    if (!this.hasOlder || this.historySlot) return;
    this.historySlot = true;
    this.timelineScroll.holdFirst(this.scroller);
  }

  private pullHistory(offset: number): void {
    if (!this.timelineScroll.nearStart(offset, this.scroller)) {
      this.historyPulled = false;
    } else if (!this.historyPulled && this.hasOlder && this.olderStatus === 'idle') {
      this.historyPulled = true;
      this.onOlder(false);
    }
  }

  private fillHistory(): void {
    if (this.hasOlder && this.olderStatus === 'idle' && this.timelineScroll.underfilled(this.scroller)) this.onOlder(false);
  }

  @Builder
  historyStatus() {
    Row() {
      if (this.hasOlder && this.olderStatus === 'loading') {
        LoadingProgress().width(UI_ICON_SIZE_COMPACT).height(UI_ICON_SIZE_COMPACT).color($r('app.color.text_secondary'))
          .accessibilityText($r('app.string.v143_ui_question_loading'))
      } else if (this.hasOlder && this.olderStatus === 'failed') {
        UiActionButton({ label: this.labels.retry, compact: true, onAction: (): void => this.onOlder(true) })
      }
    }.width('100%').height(UI_TOUCH_TARGET_MIN).justifyContent(FlexAlign.Center)
  }

  private messagesChanged(): void {
    if (this.timelineScroll.update(this.messageIds(), this.scroller, (): void => this.trackRows())) this.onNewMessages();
  }

  private reportViewport(): void {
    const atEnd = this.scroller.isAtEnd();
    this.timelineScroll.viewport(atEnd);
    this.onViewport(this.timelineScroll.readIds(this.visible, atEnd), atEnd);
    this.fillHistory();
  }
  @Prop labels: ChatStrings = new ChatStrings();
  canLock: (message: ChatMessage) => boolean = (): boolean => false;
  toggleLock: (message: ChatMessage) => void = (): void => {};
  canRename: (message: ChatMessage) => boolean = (): boolean => false;
  onRename: (message: ChatMessage) => void = (): void => {};
  onTopic: (message: ChatMessage) => void = (_m: ChatMessage): void => {};
  onMention: (message: ChatMessage) => void = (_m: ChatMessage): void => {};
  onMedia: (id: string, save?: boolean) => void = (_id: string): void => {};
  onDetails: (id: string, emoji: string) => void = (): void => {};
  onReact: (message: ChatMessage, reaction: ChatReaction) => void = (_m: ChatMessage, _r: ChatReaction): void => {};
  private replies(root: string): ChatMessage[] {
    return this.threadReplies.filter((message: ChatMessage): boolean => message.threadRootId === root && !message.deleted && message.origin !== 'system');
  }

  private threadAvatars(root: string): TeammateRosterEntry[] {
    const people = this.replies(root).sort((a: ChatMessage, b: ChatMessage): number => compareChatSequence(b.seq, a.seq))
      .map((message: ChatMessage): ThreadResponder => ({ id: message.authorId, name: this.author(message) }));
    return latestThreadResponders(people).map((person: ThreadResponder): TeammateRosterEntry => this.authorAvatar(person.id, person.name));
  }

  private threadUnread(root: string): boolean {
    const read = this.threadReads.find((row: ChatRead): boolean => row.thread_key === root);
    return this.replies(root).some((message: ChatMessage): boolean => message.origin !== 'import' && message.authorId !== this.viewerId &&
      compareChatSequence(message.seq, read?.read_seq ?? '0') > 0);
  }

  private isOwn(message: ChatMessage): boolean { return !!this.viewerId && this.viewerId === message.authorId; }

  private avatar(message: ChatMessage): TeammateRosterEntry {
    return this.authorAvatar(message.authorId, this.author(message));
  }

  private authorAvatar(id: string, name: string): TeammateRosterEntry {
    const member = this.members.find((row: ChatMember): boolean => row.id === id && row.state === 'joined');
    return member ? cloudMemberAvatar(member, name) : groupAvatarEntry(id, name, '');
  }

  private previous(message: ChatMessage): ChatMessage | undefined {
    return this.messages[(this.rowPositions.get(message.id) ?? 0) - 1];
  }

  private startsDay(message: ChatMessage): boolean {
    const previous = this.previous(message);
    return !!previous && !chatSameDay(Date.parse(message.createdAt), Date.parse(previous.createdAt));
  }

  private rowGap(message: ChatMessage): number {
    if (!this.previous(message)) return 0;
    return this.continued(message) ? UI_SPACE_INLINE : UI_SPACE_SECTION;
  }

  private continued(message: ChatMessage): boolean {
    const previous = this.previous(message);
    if (!previous || message.id === this.firstUnreadId || message.origin === 'system' || previous.origin === 'system' ||
      previous.replyCount || previous.reactions?.length || message.content.some((block: ChatBlock): boolean => block.namespace === 'cindy.quote')) return false;
    const at = Date.parse(message.createdAt), before = Date.parse(previous.createdAt);
    if (this.isOwn(message)) return this.isOwn(previous) && Math.floor(at / 60_000) === Math.floor(before / 60_000);
    return chatContinuesAuthor(previous.authorId, message.authorId, before, at);
  }

  private time(message: ChatMessage): string {
    return message.createdAt ? new Intl.DateTimeFormat(this.locale, { hour: '2-digit', minute: '2-digit' }).format(new Date(message.createdAt)) : '';
  }

  private copy(text: string): void {
    void pasteboard.getSystemPasteboard().setData(pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text));
  }

  @Builder
  authorMenu(message: ChatMessage) {
    Menu() {
      MenuItem({ content: '@' + this.author(message) }).onClick((): void => this.onMention(message))
      MenuItem({ content: $r('app.string.v132_source_copy_id') }).onClick((): void => this.copy(this.author(message)))
    }
  }

  private ownReaction(message: ChatMessage, emoji: string): ChatReaction {
    return this.liveReactions(message.id).find((reaction: ChatReaction): boolean => reaction.emoji === emoji) ?? { emoji: emoji, count: 0, me: false };
  }

  @Builder
  quickReactionMenu(message: ChatMessage) {
    Row() {
      ForEach(this.quickReactions, (emoji: string) => {
        UiActionButton({ label: emoji, compact: true,
          onAction: (): void => this.onReact(message, this.ownReaction(message, emoji)) })
      }, (emoji: string): string => emoji)
      UiIconButton({ glyph: $r('sys.symbol.plus'), label: chatActionStrings(this.locale).react,
        onAction: (): void => this.onAddReaction(message) })
    }
  }

  @Builder
  messageMenu(message: ChatMessage) {
    Menu() {
      if (this.interactive && this.canReact && !message.deleted) {
        MenuItem(this.quickReactionMenu(message))
      }
      if (this.interactive && !message.deleted) { MenuItem({ content: chatActionStrings(this.locale).quote }).onClick((): void => this.onQuote(message)) }
      if (this.allowTopics) {
        MenuItem({ content: this.labels.topic }).onClick((): void => this.onTopic(message))
      }
      MenuItem({ content: $r('app.string.g1_copy_message') }).onClick((): void => this.copy(chatMessageText(message)))
      MenuItem({ content: $r('app.string.g1_select_text') }).onClick((): void => { this.onSelectText(chatMessageText(message)); })
      if (this.canRename(message)) {
        MenuItem({ content: $r('app.string.g2_rename_topic') }).onClick((): void => this.onRename(message))
      }
      if (this.canLock(message)) {
        MenuItem({ content: message.locked ? $r('app.string.link162_unlockTopic') : $r('app.string.link162_lockTopic') })
          .onClick((): void => this.toggleLock(message))
      }
      if (this.canDelete(message)) {
        MenuItem({ content: $r('app.string.g1_delete_message') }).contentFontColor($r('app.color.danger'))
          .onClick((): void => this.onDelete(message))
      }
    }
  }

  private imageBlocks(message: ChatMessage): ChatBlock[] {
    return message.content.filter((block: ChatBlock): boolean => this.isImage(block));
  }

  private isImage(block: ChatBlock): boolean {
    return this.interactive && block.type === 'media' && !!block.mediaId && attachmentPreviewKind(block.caption ?? '') === 'image';
  }

  private imageAttachment(block: ChatBlock): ChatHostAttachment {
    return { id: block.mediaId ?? '', name: block.caption ?? '', category: 'image', mimeType: 'image/*',
      size: 0, reference: block.mediaId ?? '', state: '', annotated: false };
  }

  private fileAttachment(block: ChatBlock): ChatHostAttachment {
    return { id: block.mediaId ?? '', name: block.caption ?? '', category: 'file', mimeType: '',
      size: 0, reference: block.mediaId ?? '', state: '', annotated: false };
  }

  @Builder
  imageStrip(message: ChatMessage) {
    Scroll() {
      Row({ space: UI_SPACE_TIGHT }) {
        ForEach(this.imageBlocks(message), (block: ChatBlock, index: number) => {
          ChatHostAttachmentRow({ attachment: this.imageAttachment(block), deviceId: this.roomId, locale: this.locale,
            singleImage: this.imageBlocks(message).length === 1, tile: this.imageBlocks(message).length === 1 ? GROUP_IMAGE_TILE_SINGLE : this.wideTimeline ? GROUP_IMAGE_TILE_WIDE : GROUP_IMAGE_TILE_NARROW,
            foreground: this.foreground, queue: this.thumbnailQueue,
            onOpen: (): void => this.onGallery(this.imageBlocks(message).map((item: ChatBlock): string => item.mediaId ?? ''), index) })
        }, (block: ChatBlock): string => block.mediaId ?? '')
      }
    }.scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off)
      .onGestureRecognizerJudgeBegin(DrawerGesture.imageStripGesture)
  }

  @Builder
  quoteCard(block: ChatBlock) {
    Text(String(block.data?.['authorName'] ?? '') + ': ' + String(block.data?.['excerpt'] ?? block.fallback ?? ''))
      .fontSize(UI_FONT_CAPTION).fontColor($r('app.color.text_secondary')).maxLines(1)
      .textOverflow({ overflow: TextOverflow.Ellipsis }).padding({ left: UI_SPACE_INLINE })
      .constraintSize({ maxWidth: GROUP_QUOTE_MAX_WIDTH })
      .border({ width: { left: GROUP_QUOTE_STRIPE }, color: $r('app.color.border') })
      .onClick((): void => {
        const id = block.data?.['messageId'];
        if (typeof id === 'string') this.locateQuote(id);
      })
  }

  @State private quoteHighlight: string = '';
  private quoteTimer: number = -1;

  aboutToDisappear(): void { clearTimeout(this.quoteTimer); }

  private locateQuote(id: string): void {
    const index = this.messages.findIndex((message: ChatMessage): boolean => message.id === id);
    if (index < 0) return;
    this.timelineScroll.release();
    this.scroller.scrollToIndex(index, false, ScrollAlign.CENTER);
    this.highlight(id);
  }

  private highlight(id: string): void {
    clearTimeout(this.quoteTimer);
    uiAnimateState(this.getUIContext(), (): void => { this.quoteHighlight = id; });
    this.quoteTimer = setTimeout((): void => {
      uiAnimateState(this.getUIContext(), (): void => { this.quoteHighlight = ''; });
    }, 1360);
  }

  private bodyWidth(message: ChatMessage): number {
    const row = (this.timelineWidth || this.paneWidth) - 2 * UI_SPACE_PAGE;
    const bubble = this.isOwn(message) ? row * 0.82 : row - GROUP_AVATAR_SIZE - GROUP_AUTHOR_GAP;
    return Math.max(0, bubble - 2 * UI_SPACE_GROUP);
  }

  private liveReactions(messageId: string): ChatReaction[] {
    return this.messages.find((message: ChatMessage): boolean => message.id === messageId)?.reactions ?? [];
  }

  private hasBubble(message: ChatMessage): boolean {
    return message.deleted || !!chatBodyText(message) || !!chatTopicTitle(message) ||
      message.content.some((block: ChatBlock): boolean => block.namespace === 'cindy.quote' || (block.type === 'media' && !!block.mediaId));
  }

  private systemText(message: ChatMessage): string {
    const change = chatModeNotice(message);
    if (!change) return chatMessageText(message);
    const context = this.getUIContext().getHostContext();
    const key = change.chatMode === 'topic' ? 'group169_mode_topic' : 'group169_mode_standard';
    const name = change.actorName || this.author(message).trim();
    return name ? harmonyV12String(context, key + '_by', name) : harmonyV12String(context, key);
  }

  private rowKey(message: ChatMessage): string {
    return JSON.stringify([message.id, message.seq, message.authorId, message.author, message.createdAt,
      message.locked, message.deleted, message.threadRootId, message.content, message.replyCount, message.origin,
      message.mentions, message.mentionAudience, this.memberRevision, this.canLock(message), message.title, this.canRename(message), this.author(message),
      this.viewerId, this.canReact, this.preference, this.mode, this.locale,
      this.firstUnreadId === message.id]);
  }

  private entryIndex(): number {
    if (this.readingPosition) return this.readingPosition.atEnd ? -1 : this.messageIds().indexOf(this.readingPosition.id);
    return chatEntryIndex(this.messageIds(), this.targetMessage, this.firstUnreadId, this.hasEarlier);
  }

  build() {
    List({ scroller: this.scroller, initialIndex: this.entryIndex() < 0 ? this.messages.length - 1 : this.entryIndex() }) {
      LazyForEach(this.rows, (message: ChatMessage) => {
        ListItem() {
          Column({ space: UI_SPACE_INLINE }) {
          if (this.historySlot && !this.previous(message)) { this.historyStatus() }
          if (this.startsDay(message)) {
            Text(localDateLabel(Date.parse(message.createdAt))).fontSize(UI_FONT_CAPTION)
              .fontColor($r('app.color.text_tertiary')).width('100%').textAlign(TextAlign.Center)
          }
          if (message.id === this.firstUnreadId) {
            Row({ space: UI_SPACE_INLINE }) {
              Divider().layoutWeight(1).color(brandOverlay(GROUP_UNREAD_LINE_OPACITY))
              Text($r('app.string.g1_new_messages')).fontSize(UI_FONT_CAPTION).fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.accent'))
              Divider().layoutWeight(1).color(brandOverlay(GROUP_UNREAD_LINE_OPACITY))
            }.width('100%')
          }
          if (message.origin === 'system' || message.author.kind === 'system') {
            Text(this.systemText(message)).fontSize(UI_FONT_CAPTION).fontColor($r('app.color.text_tertiary'))
              .width('100%').textAlign(TextAlign.Center)
          } else {
          Row({ space: GROUP_AUTHOR_GAP }) {
            if (!this.isOwn(message)) {
              if (this.continued(message)) { Blank().width(GROUP_AVATAR_SIZE) }
              else {
                TeammateAvatar({ teammate: this.avatar(message), diameter: GROUP_AVATAR_SIZE })
                  .bindMenu(this.authorMenu(message))
                  .gesture(LongPressGesture({ repeat: false }).onAction((): void => this.onMention(message)))
              }
            }
            Column({ space: UI_SPACE_INLINE }) {
              if (!this.continued(message)) {
                Row({ space: UI_SPACE_INLINE }) {
                  if (!this.isOwn(message)) { Text(this.author(message)).fontSize(UI_FONT_SECONDARY).maxLines(1) }
                  Text(this.time(message)).fontSize(UI_FONT_CAPTION)
                }.height(GROUP_AVATAR_SIZE).alignItems(VerticalAlign.Center).foregroundColor($r('app.color.text_tertiary'))
              }
              if (this.processTarget(message) !== null) {
                ChatProcessLine({ diagramsActive: this.diagramsActive, memory: this.processMemory(message.id),
                  onDisclosure: (): void => this.timelineScroll.release(), duration: chatProcess(message, this.roomId)?.durationMs ?? -1,
                  foreground: this.foreground, onPublicImage: this.onPublicImage,
                  target: (): ChatOwnedTaskTarget | null => this.processTarget(message) })
              }
              if (this.hasBubble(message)) {
                ChatSwipeReply({ replyEnabled: this.interactive && !message.deleted, onReply: (): void => this.onQuote(message) }) {
                  Column({ space: UI_SPACE_INLINE }) {
                    if (!message.deleted) {
                      ForEach(message.content.filter((block: ChatBlock): boolean => block.namespace === 'cindy.quote'),
                        (block: ChatBlock) => { this.quoteCard(block) })
                    }
                    if (!message.deleted && chatTopicTitle(message)) {
                      Text(chatTopicTitle(message)).fontSize(readingFont(UI_FONT_BODY, this.readingSize)).fontWeight(FontWeight.Bold)
                        .fontColor(this.colorsFor(message)?.foreground ?? $r('app.color.text_primary'))
                    }
                    if (message.deleted) {
                      Text(this.labels.removed).fontSize(readingFont(UI_FONT_BODY, this.readingSize))
                        .fontColor($r('app.color.text_primary'))
                    } else if (chatBodyText(message)) {
                      ChatMessageBody({ diagramsActive: this.diagramsActive, pluginBlocks: message.content.filter((block: ChatBlock): boolean => block.namespace === 'cindy.plugin'),
                        content: chatBodyText(message), rich: message.author.kind === 'bot',
                        messageKey: JSON.stringify(['cloud-group', this.roomId, message.id]), plain: this.isOwn(message),
                        availableWidth: this.bodyWidth(message), onPublicImage: this.onPublicImage,
                        bodyColor: this.colorsFor(message)?.foreground ?? $r('app.color.text_primary'),
                        canSend: this.richSendEnabled, onDiagram: this.onDiagram,
                        onAttachmentLink: (id: string): void => {
                          if (message.content.some((block: ChatBlock): boolean => block.type === 'media' && block.mediaId === id)) this.onMedia(id);
                        },
                        mentions: (value: string): ChatMentionSegment[] => this.interactive
                          ? chatMentionSegments(value, message, this.members, this.viewerId) : [],
                        onSend: (value: string, id: string): Promise<boolean> => this.onRichSend(message, value, id) })
                    }
                    if (!message.deleted) {
                      if (this.imageBlocks(message).length) { this.imageStrip(message) }
                      ForEach(message.content.filter((block: ChatBlock): boolean => block.type === 'media' && !!block.mediaId && !this.isImage(block)), (block: ChatBlock) => {
                        ChatHostAttachmentRow({ attachment: this.fileAttachment(block), foreground: this.foreground, locale: this.locale,
                          onOpen: (_device: string, reference: string, _name: string, _mime: string, save?: boolean): void => this.onMedia(reference, save) })
                      }, (block: ChatBlock): string => block.mediaId ?? '')
                    }
                  }.alignItems(this.isOwn(message) ? HorizontalAlign.End : HorizontalAlign.Start)
                    .padding(UI_SPACE_GROUP)
                    .backgroundColor(this.isOwn(message) ? this.colorsFor(message)?.background ?? $r('app.color.bg_chip') : $r('app.color.bg_card'))
                    .border({ width: this.isOwn(message) ? 0 : 1, color: $r('app.color.border') })
                    .borderRadius(UI_RADIUS_CONTENT)
                    .bindContextMenu(this.messageMenu(message), ResponseType.LongPress, { preview: MenuPreviewMode.IMAGE })
                    .bindContextMenu(this.messageMenu(message), ResponseType.RightClick)
                }
              }
              ForEach(chatCards(message), (card: ChatCardView) => {
                ChatSwipeReply({ replyEnabled: this.interactive, onReply: (): void => this.onQuote(message) }) {
                  Column({ space: UI_SPACE_TIGHT }) {
                    Text(card.title).fontSize(UI_FONT_BODY).fontColor($r('app.color.text_primary'))
                      .maxLines(card.kind === 'plan' ? undefined : 3).textOverflow({ overflow: TextOverflow.Ellipsis })
                    if (card.summary) { Text(card.summary).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary')) }
                  }.width('100%').alignItems(HorizontalAlign.Start).padding(UI_SPACE_GROUP)
                    .attributeModifier(new UiCardSurface(false, true))
                    .onClick((): void => this.onCard(message))
                    .bindContextMenu(this.messageMenu(message), ResponseType.LongPress, { preview: MenuPreviewMode.IMAGE })
                    .bindContextMenu(this.messageMenu(message), ResponseType.RightClick)
                }
              }, (card: ChatCardView): string => card.key)
              if (message.replyCount && this.allowTopics && !message.deleted) {
                ChatThreadEntry({ count: message.replyCount, avatars: this.threadAvatars(message.id), unread: this.threadUnread(message.id),
                  onOpen: (): void => this.onTopic(message) })
              }
              if (this.liveReactions(message.id).length > 0 && this.interactive) {
                ChatReactionBar({ reactions: this.liveReactions(message.id),
                  onToggle: (reaction: ChatReaction) => { if (this.canReact) this.onReact(message, reaction); },
                  onDetails: (emoji: string) => this.onDetails(message.id, emoji) })
              }
            }.alignItems(this.isOwn(message) ? HorizontalAlign.End : HorizontalAlign.Start)
              .layoutWeight(this.isOwn(message) ? 0 : 1)
              .width(this.isOwn(message) ? '82%' : '100%')
          }.alignItems(VerticalAlign.Top).justifyContent(this.isOwn(message) ? FlexAlign.End : FlexAlign.Start)
            .width('100%').borderRadius(UI_RADIUS_CONTENT)
            .backgroundColor(this.quoteHighlight === message.id ? brandOverlay(SURFACE_SELECTED_OPACITY) : Color.Transparent)

          }
          }.width('100%')
        }.padding({ top: this.rowGap(message),
          left: UI_SPACE_PAGE, right: UI_SPACE_PAGE }).onVisibleAreaChange([0, 0.5, 1], (visible: boolean, ratio: number): void => {
          if (visible && ratio >= 0.5) this.visible.add(message.id); else this.visible.delete(message.id);
          this.reportViewport();
        }).onAreaChange((previous: Area, area: Area): void => {
          this.timelineScroll.rowResized(message.id, Number(previous.height), Number(area.height), this.scroller);
        })
      }, (message: ChatMessage): string => this.rows.key(message.id))
    }.cachedCount(3)
    .onScrollIndex((start: number, end: number): void => {
      this.timelineScroll.layout(start, end, this.entryIndex() < 0, this.scroller, this.readingPosition);
      this.dropHidden();
      this.reportViewport();
    })
    .onDidScroll((): void => this.reportViewport())
    .onScrollStart((): void => { this.historyPulled = false; })
    .onWillScroll((offset: number, _state: ScrollState, source: ScrollSource): void => {
      const user = source === ScrollSource.DRAG || source === ScrollSource.SCROLL_BAR || source === ScrollSource.OTHER_USER_INPUT;
      if (user) {
        if (this.onUserScroll() && this.scroller.isAtEnd()) this.reportViewport();
        this.timelineScroll.userScroll();
      }
      const pulled = user || source === ScrollSource.FLING || source === ScrollSource.SCROLL_BAR_FLING;
      if (pulled && offset < 0) this.pullHistory(offset);
    })
    .parallelGesture(TapGesture().onAction((): void => this.onMessageTap()))
    .onAreaChange((_old: Area, area: Area): void => {
      this.timelineWidth = Number(area.width);
      this.timelineScroll.viewportHeight = Number(area.height);
      this.wideTimeline = this.timelineWidth >= 600;
    })
    .width('100%').height('100%').contentStartOffset(CONVERSATION_LIST_TOP_INSET).clip(false)
  }
}
