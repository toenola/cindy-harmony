import { ChatReactionSheet } from '../../components/chat/ChatReactions';
import { ChatReactor } from '../../core/chat/ChatServerApi';
import { ComposerInputSession } from '../../core/messages/ComposerInputSession';
import { UiActionButton, UiActionKind, UiIconButton } from '../../components/common/UiActions';
import { uiAccessibleString } from '../../components/common/UiAccessibility';
import { UI_FONT_SECONDARY, UI_RADIUS_CAPSULE, UI_SPACE_GROUP, UI_SPACE_INLINE, UI_SPACE_PAGE, UI_SPACE_TIGHT,
  UI_TOUCH_TARGET_MIN } from '../../components/UiKit';
import { LengthMetrics } from '@kit.ArkUI';
import { slowDuration } from '../../components/chat/ChatSlowmode';
import { harmonyV12String } from '../../core/HarmonyStrings';
import { UiPanelHeading } from '../../components/common/UiNavigation';
import { UiInlineError } from '../../components/common/UiStatus';
import { uiToast } from '../../components/common/UiOverlay';
import { ChatInvitationStore } from '../../core/chat/ChatInvitationStore';
import { ChatInvitePanel } from '../../components/chat/ChatInvitePanel';
import { TeammateRosterEntry } from '../../core/tasks/TeammateRoster';
import { ownedChatTask, ChatOwnedTaskTarget } from '../../core/chat/ChatCards';
import { util } from '@kit.ArkTS';
import { ChatStore } from '../../core/chat/ChatStore';
import { chatDisplayName, ChatActor, ChatMember, ChatMessage, ChatPending, ChatSendBody, ChatReaction, ChatBlock, chatMessageText, chatManager } from '../../core/chat/ChatModels';
import { chatStrings, chatActionStrings, chatErrorText, chatDestructiveText } from '../../core/chat/ChatStrings';
import { ChatAttachmentPickerPort } from '../../core/chat/ChatAttachmentPicker';
import { ChatConversationList } from '../../components/chat/ChatConversationList';
import { ChatTimeline } from '../../components/chat/ChatTimeline';
import { ChatIconButton, ChatTextButton } from '../../components/chat/ChatChrome';
import { ChatDraftBook, ChatDraftContent } from '../../core/chat/ChatDraftHandoff';

/** Embeddable native detail pane. Root owns fold navigation, account lifecycle and media presentation. */
@Component
export struct ChatWorkspace {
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
  @Prop @Watch('foregroundChanged') foreground: boolean = true;
  onBack: () => void = (): void => {};
  onRetryOpen: () => void = (): void => {};
  @Builder noLeading() {}
  @BuilderParam listLeading: () => void = this.noLeading;
  onCompanion: ((actor: ChatActor) => void) | null = null;
  onSettings: (store: ChatStore) => void = (_store: ChatStore): void => {};
  onMedia: (room: string, mediaId: string) => void = (_room: string, _media: string): void => {};
  @State private version: number = 0;
  private inputFocused: boolean = false;
  private restoreInputFocus: boolean = false;
  private inputSession: ComposerInputSession = new ComposerInputSession();
  @State private inputGeneration: number = 0;
  @State private draft: string = '';
  @State private sending: boolean = false;
  @State private picking: boolean = false;
  @State private error: string = '';
  @State private mentions: string[] = [];
  @State private mentionAll: boolean = false;
  @State private quoteId: string = '';
  @State private attachments: ChatBlock[] = [];
  @State @Watch('updateMentionRead') private menu: string = '';
  @State private detailsId: string = '';
  private initialEmoji: string = '';
  @State private reactionId: string = '';
  @State private targetMessage: string = '';
  @State private stoppingTopic: boolean = false;
  private locatingMention: boolean = false;
  private visibleMessages: string[] = [];
  private mentionTimer: number = -1;
  private cancelMentionRead(): void {
    if (this.mentionTimer !== -1) clearTimeout(this.mentionTimer);
    this.mentionTimer = -1;
  }
  private updateMentionRead(): void {
    const store = this.store, id = this.targetMessage;
    if (!this.alive || !this.foreground || this.menu || !store?.mentionUnread(id) || !this.visibleMessages.includes(id)) {
      this.cancelMentionRead();
      return;
    }
    if (this.mentionTimer !== -1) return;
    this.mentionTimer = setTimeout((): void => {
      this.mentionTimer = -1;
      if (this.store === store && this.targetMessage === id) void this.run((): Promise<void> => store.markMentionRead(id));
    }, 800);
  }
  private draftKey: string = '';
  private drafts: ChatDraftBook = new ChatDraftBook();
  private draftRevision: number = 0;
  private quoteRevision: number = 0;
  private mentionRevision: number = 0;
  private positions: Map<string, number> = new Map();
  private readGeneration: number = 0;
  private reading: boolean = false;
  private off: (() => void) | null = null;
  private alive: boolean = false;
  private draftContent(): ChatDraftContent {
    return { text: this.draft, revision: this.draftRevision, attachments: this.attachments.slice(), mentions: this.mentions.slice(),
      mentionAll: this.mentionAll, mentionRevision: this.mentionRevision, quoteId: this.quoteId, quoteRevision: this.quoteRevision };
  }
  private applyDraft(value: ChatDraftContent): void {
    this.draft = value.text; this.draftRevision = value.revision; this.attachments = value.attachments; this.mentions = value.mentions;
    this.mentionAll = value.mentionAll; this.mentionRevision = value.mentionRevision; this.quoteId = value.quoteId; this.quoteRevision = value.quoteRevision;
  }
  private handoff(key: string, sent: ChatDraftContent): void {
    if (this.draftKey === key) this.drafts.write(key, this.draftContent());
    const next = this.drafts.consume(key, sent);
    if (this.draftKey === key) {
      if (this.draftRevision === sent.revision && this.draft === sent.text) {
        this.restoreInputFocus = this.inputFocused;
        this.inputGeneration = this.inputSession.advance();
      }
      this.applyDraft(next);
    }
  }
  private lastMembers?: ChatMember[];
  private memberCount: number = 0;
  private memberLabels: string = '';
  @State private memberRevision: number = 0;

  private sync(): void {
    const page = this.store?.page;
    const members = page?.snapshot.members;
    const count = members?.length ?? 0;
    if (members !== this.lastMembers || count !== this.memberCount) {
      this.lastMembers = members;
      this.memberCount = count;
      const labels = JSON.stringify(members?.map((member: ChatMember) =>
        [member.id, member.name, member.nickname, member.kind, member.ownerActorId, member.state, member.assistant]) ?? []);
      if (labels !== this.memberLabels) { this.memberLabels = labels; this.memberRevision++; }
    }
    const next = page ? JSON.stringify([this.store?.owner, page.snapshot.room.id, page.threadRootId]) : '';
    if (next !== this.draftKey) {
      if (this.draftKey) this.drafts.write(this.draftKey, this.draftContent());
      this.readGeneration++; this.reading = false;
      this.draftKey = next; this.applyDraft(this.drafts.read(next));
      this.cancelMentionRead(); this.visibleMessages = [];
      this.menu = ''; this.reactionId = ''; this.detailsId = ''; this.targetMessage = '';
      if (!this.store?.me) { this.drafts.clear(); this.positions.clear(); }
    }
    this.syncCooldown();
    this.version++;
  }
  aboutToAppear(): void { this.alive = true; this.off = this.store?.onChanged((): void => this.sync()) ?? null; this.sync(); }
  aboutToDisappear(): void { clearTimeout(this.cooldownTimer); this.readGeneration++; this.reading = false; this.cancelMentionRead(); this.alive = false; this.off?.(); this.off = null; }
  private async run(action: () => Promise<void>): Promise<void> {
    try { await action(); this.error = ''; } catch (e) { this.error = e instanceof Error ? e.message : 'CHAT_UNAVAILABLE'; }
  }
  private async pick(images: boolean): Promise<void> {
    const picker = this.attachmentPicker, page = this.store?.page; if (!picker || !page || this.picking) return;
    const key = this.draftKey; this.picking = true;
    await this.run(async (): Promise<void> => {
      await picker.pick(page.snapshot.room.id, images, 20 - this.attachments.length, (block: ChatBlock): void => {
        if (key === this.draftKey) this.attachments = this.attachments.concat([block]);
        else { const draft = this.drafts.read(key); draft.attachments.push(block); this.drafts.write(key, draft); }
      });
    }); this.picking = false;
  }
  private copy(key: string): string {
    return harmonyV12String(this.getUIContext().getHostContext(), key);
  }
  private errorText(code: string): string {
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
      this.cancelMentionRead(); this.targetMessage = '';
      const target = await store.locate(message, (): boolean => this.alive && this.foreground && this.store === store && this.menu === 'mentions');
      if (target && this.alive && this.store === store) {
        this.targetMessage = target;
        this.menu = '';
        this.updateMentionRead();
      }
    } finally { this.locatingMention = false; }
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

  private toggleLock(message: ChatMessage): void {
    const input: Record<string, Object | null> = { 'messageId': message.id, 'locked': !message.locked };
    this.run(async (): Promise<void> => { await this.store?.manage('lockTopic', input, util.generateRandomUUID()); });
  }

  private memberName(id: string, name: string): string {
    const page = this.store?.page;
    return page ? chatDisplayName(page.snapshot, id, name) : name;
  }
  private async send(): Promise<void> {
    const store = this.store, page = store?.page;
    if (!store || !page || this.sending || this.picking || (!this.draft.trim() && !this.attachments.length)) return;
    this.sending = true; const sent = this.draftContent(), key = this.draftKey, text = sent.text;
    this.drafts.write(key, sent);
    const content: ChatBlock[] = text ? [{ type: 'text', text }] : [];
    const body: ChatSendBody = { operationId: util.generateRandomUUID(), content: content.concat(sent.attachments), mentions: sent.mentions.filter((id: string): boolean => {
      const member = page.snapshot.members.find((item: ChatMember): boolean => item.id === id);
      return member !== undefined && text.includes('@' + this.memberName(id, member.name));
    }) };
    if (page.threadRootId) body.threadRootId = page.threadRootId;
    if (sent.mentionAll) body.mentionAudience = 'humans';
    await this.run(async (): Promise<void> => {
      await store.send(body, sent.quoteId, (): void => { if (this.alive && this.store === store) this.handoff(key, sent); });
    }); this.sending = false;
  }
  private refreshNow(): void {
    this.run(async (): Promise<void> => { if (this.store?.page) await this.store.refresh(); else await this.store?.loadConversations(); });
  }
  private async viewport(ids: string[], atEnd: boolean, first: number): Promise<void> {
    this.visibleMessages = ids;
    this.updateMentionRead();
    if (this.draftKey) this.positions.set(this.draftKey, first);
    if (this.targetMessage && !ids.includes(this.targetMessage) && atEnd) this.targetMessage = '';
    if (this.locatingMention || this.menu === 'mentions' || this.reading || !this.foreground || !atEnd) return;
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

  @Builder
  attachmentChip(name: string, remove: () => void) {
    Row() {
      Text(name).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_primary')).maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis }).constraintSize({ maxWidth: 200 }).padding({ left: UI_SPACE_GROUP })
      UiIconButton({ glyph: $r('sys.symbol.xmark'), label: uiAccessibleString(this.getUIContext(), $r('app.string.vh_remove')) + ' ' + name,
        onAction: remove })
    }.constraintSize({ minHeight: UI_TOUCH_TARGET_MIN }).backgroundColor($r('app.color.bg_chip')).borderRadius(UI_RADIUS_CAPSULE)
  }

  private detailsReactions(_version: number): ChatReaction[] {
    const message = this.store?.page?.messages.find((item: ChatMessage) => item.id === this.detailsId);
    return message?.deleted ? [] : message?.reactions ?? [];
  }

  private toggleReaction(id: string, reaction: ChatReaction): void {
    this.run(async (): Promise<void> => {
      await this.store?.react(id, reaction.emoji, !reaction.me, util.generateRandomUUID());
    });
  }

  private showConversationList(): boolean {
    return !this.conversationOnly && !this.store?.page;
  }

  @Builder
  workspaceContent() {
    Column({ space: UI_SPACE_INLINE }) {
      if (this.version >= 0 && this.store?.page) {
        // Conversation header: one row, icon actions on the right.
        Row() {
          ChatIconButton({ symbol: $r('sys.symbol.chevron_left'), label: chatStrings(this.locale).back, onTap: this.onBack })
          Column() { UiPanelHeading({ heading: this.store.page.snapshot.room.name }) }.layoutWeight(1)
          ChatIconButton({ symbol: $r('sys.symbol.arrow_clockwise'), label: chatStrings(this.locale).refresh, onTap: (): void => { this.refreshNow(); } })
          if (this.store.page.snapshot.room.kind === 'group') {
            ChatIconButton({ symbol: $r('sys.symbol.gearshape'), label: chatStrings(this.locale).settings, onTap: (): void => { if (this.store) this.onSettings(this.store); } })

          }
        }.width('100%').alignItems(VerticalAlign.Center)
        if (this.store.page.snapshot.room.kind === 'group') {
          Flex({ wrap: FlexWrap.Wrap }) {
            ChatTextButton({ label: chatActionStrings(this.locale).topics, onTap: (): void => { this.menu = this.menu === 'topics' ? '' : 'topics'; if (!this.menu) { this.store?.closeTopics(); return; } this.run(async (): Promise<void> => { await this.store?.loadTopics(); }); } })
            if (this.store.capability('personalMask')) {
              ChatTextButton({ label: chatActionStrings(this.locale).mentions, onTap: (): void => { this.store?.closeTopics(); this.menu = this.menu === 'mentions' ? '' : 'mentions'; if (!this.menu) return; this.run(async (): Promise<void> => { await this.store?.loadMentions(); }); } })
            }
          }.width('100%').padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE })
        }

      } else if (this.showConversationList()) {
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
          onAction: this.conversationOnly && !this.store?.page && !this.store?.loading ? this.onRetryOpen : undefined })
      }
      if (this.version >= 0 && this.store?.loading) { LoadingProgress().width(32).height(32) }
      if (this.version >= 0 && this.store?.page) {
        if (this.store.page.verified === false) { Text(chatActionStrings(this.locale).offline).fontColor($r('app.color.warn')) }
        if (this.menu === 'topics' && this.store.activityError) {
          UiInlineError({ message: this.errorText(this.store.activityError) })
        }
        if (this.menu === 'topics' || this.menu === 'mentions') {
          List() {
            ForEach(this.menu === 'topics' ? this.store.topicRoots : this.store.mentionMessages, (m: ChatMessage) => {
              ListItem() {
                ChatTextButton({ label: this.panelText(m), onTap: (): void => {
                  this.run(async (): Promise<void> => {
                    if (this.menu === 'topics') await this.store?.open(this.store.page?.snapshot.room.id ?? '', m.id);
                    else return this.selectMention(m);
                    this.menu = '';
                  });
                } })
              }
            }, (m: ChatMessage): string => m.id + ':' + this.panelText(m))
            if (this.menu === 'topics' && this.store.topicBefore) {
              ListItem() {
                Row() {
                  UiActionButton({ label: chatStrings(this.locale).older, compact: true,
                    onAction: (): void => { this.run(async (): Promise<void> => { await this.store?.loadTopics(true); }); } })
                }.width('100%').justifyContent(FlexAlign.Center)
              }
            }
          }.constraintSize({ maxHeight: 220 }).width('100%')
        }
        if (this.store.page.threadRootId) {
          if (this.store.capability('groupSingleSpeaker') && this.store.page.verified !== false) {
            ChatTextButton({ label: this.copy('v161_stop_topic'), enable: !this.stoppingTopic,
              onTap: (): void => { this.run(async (): Promise<void> => this.stopTopic()); } })
          }
          UiActionButton({ label: chatStrings(this.locale).main, onAction: (): void => {
            const id = this.store?.page?.snapshot.room.id; if (id) this.run(async (): Promise<void> => { await this.store?.open(id); });
          } })
        }
        if (this.store.page.before) {
          UiActionButton({ label: chatStrings(this.locale).older, compact: true,
            onAction: (): void => { this.run(async (): Promise<void> => { await this.store?.loadOlder(); }); } })
        }
        ChatTimeline({ members: this.store.page.snapshot.members, memberRevision: this.memberRevision,
          canReact: !this.store.page.snapshot.room.archived && !this.store.threadRoot()?.locked,
          author: (m: ChatMessage): string => this.memberName(m.authorId, m.author.name), viewerId: this.store.me?.actor.id ?? '', messages: this.store.timelineMessages(), labels: chatStrings(this.locale), locale: this.locale,
          interactive: this.store.page.snapshot.room.kind !== 'direct', allowTopics: this.store.page.snapshot.room.kind === 'group', initialIndex: this.positions.get(this.draftKey) ?? 0, targetMessage: this.targetMessage,
          onCard: (message: ChatMessage): void => {
            const page = this.store?.page; if (!page || !this.store?.me) return;
            for (let i = 0; i < message.content.length; i++) {
              const target = ownedChatTask(message, message.content[i], page.snapshot, this.store.actors, this.store.me.actor.id, this.canControlDevice);
              if (target) { this.onOwnedTask(target); return; }
            }
          },
          onUserScroll: (): boolean => this.store?.resumeRoomReading() ?? false,
          onViewport: (ids: string[], atEnd: boolean, first: number): void => { this.viewport(ids, atEnd, first); },
          onQuote: (message: ChatMessage): void => { this.quoteRevision++; this.quoteId = message.id; },
          onAddReaction: (message: ChatMessage): void => { this.reactionId = message.id; },
          canLock: (message: ChatMessage): boolean => this.store?.canLock(message) === true,
          toggleLock: (message: ChatMessage): void => this.toggleLock(message),
          onTopic: (message: ChatMessage): void => { const id = this.store?.page?.snapshot.room.id; if (id) this.run(async (): Promise<void> => { await this.store?.open(id, message.threadRootId || message.id); }); },
          onMention: (message: ChatMessage): void => { this.mentionRevision++; this.draftRevision++; if (!this.mentions.includes(message.authorId)) this.mentions = this.mentions.concat([message.authorId]); this.draft += `@${this.memberName(message.authorId, message.author.name)} `; },
          onMedia: (id: string): void => { const room = this.store?.page?.snapshot.room.id; if (room) this.onMedia(room, id); },
          onDetails: (id: string, emoji: string): void => { this.initialEmoji = emoji; this.detailsId = id; },
          onReact: (message: ChatMessage, reaction: ChatReaction): void => this.toggleReaction(message.id, reaction),
        }).layoutWeight(1)
        if (this.store.threadRoot()?.locked) {
          Text($r('app.string.link162_topicLocked')).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
          if (this.store.canLock(this.store.threadRoot()!)) {
            UiActionButton({ label: $r('app.string.link162_unlockTopic'), onAction: () => this.toggleLock(this.store!.threadRoot()!) })
          }
        } else if (this.store.page.snapshot.room.kind !== 'direct') {
        if (this.store.interval()) {
          Text(harmonyV12String(getContext(this), this.store.topicPost() ?
            (this.remaining ? 'link162_slowmodeTopicCooldown' : 'link162_slowmodeTopicActive') :
            (this.remaining ? 'link162_slowmodeCooldown' : 'link162_slowmodeActive'),
            slowDuration(getContext(this), this.remaining || this.store.interval()))).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
        }
        if (this.reactionId) {
          Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center }) {
            ForEach(['👍', '❤️', '🎉', '👀', '✅', '🙏'], (emoji: string) => { UiActionButton({ label: emoji, compact: true, onAction: (): void => { const id = this.reactionId; this.run(async (): Promise<void> => { await this.store?.react(id, emoji, true, util.generateRandomUUID()); }); this.reactionId = ''; } }) }, (emoji: string): string => emoji)
            UiActionButton({ label: chatActionStrings(this.locale).cancel, compact: true, onAction: (): void => { this.reactionId = ''; } })
          }.width('100%')
        }
        if (this.quoteId) {
          Row({ space: UI_SPACE_INLINE }) {
            Text(`${chatActionStrings(this.locale).quote}: ${this.store.page.messages.find((m: ChatMessage): boolean => m.id === this.quoteId)?.author.name ?? ''}`)
              .fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary')).layoutWeight(1).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            UiIconButton({ glyph: $r('sys.symbol.xmark'), label: chatActionStrings(this.locale).cancel, onAction: (): void => { this.quoteRevision++; this.quoteId = ''; } })
          }.width('100%')
        }
        if (this.menu === 'members') {
          Scroll() { Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(this.store.page.snapshot.members.filter((m: ChatMember): boolean => m.state === 'joined'), (m: ChatMember) => { UiActionButton({ label: `@${this.memberName(m.id, m.name)}`, compact: true, onAction: (): void => { this.mentionRevision++; this.draftRevision++; if (!this.mentions.includes(m.id)) this.mentions = this.mentions.concat([m.id]); this.draft += `@${this.memberName(m.id, m.name)} `; this.menu = ''; } }) }, (m: ChatMember): string => m.id)
            if (this.store.capability('groupMentionAudiences') && this.store.page.snapshot.room.kind === 'group' && (this.store.page.snapshot.room.allow_member_mention_all || chatManager(this.store.page.snapshot, this.store.me?.actor.id ?? ''))) {
              UiActionButton({ label: chatActionStrings(this.locale).mentionAll, compact: true, onAction: (): void => { this.mentionRevision++; this.draftRevision++; this.mentionAll = true; this.draft += `${chatActionStrings(this.locale).mentionAll} `; this.menu = ''; } })
            }
          } }.constraintSize({ maxHeight: 160 })
        }
        Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center, space: { main: LengthMetrics.vp(UI_SPACE_TIGHT), cross: LengthMetrics.vp(UI_SPACE_TIGHT) } }) {
          ForEach(this.attachments, (block: ChatBlock) => { this.attachmentChip(block.caption ?? '', (): void => { this.attachments = this.attachments.filter((b: ChatBlock): boolean => b.mediaId !== block.mediaId); }) }, (block: ChatBlock): string => block.mediaId ?? '')
          if (this.attachmentPicker) {
            UiIconButton({ glyph: $r('sys.symbol.picture'), label: chatActionStrings(this.locale).photos, actionEnabled: !this.picking && this.attachments.length < 20, onAction: (): void => { this.pick(true); } })
            UiIconButton({ glyph: $r('sys.symbol.doc'), label: chatActionStrings(this.locale).files, actionEnabled: !this.picking && this.attachments.length < 20, onAction: (): void => { this.pick(false); } })
          }
          UiIconButton({ glyph: $r('sys.symbol.at'), label: chatActionStrings(this.locale).members, onAction: (): void => { this.menu = this.menu === 'members' ? '' : 'members'; } })
        }.width('100%')
        ForEach(this.store.pending.filter((p: ChatPending): boolean => p.roomId === this.store?.page?.snapshot.room.id), (p: ChatPending) => {
          Row({ space: UI_SPACE_INLINE }) {
            Text(p.state === 'unknown' ? chatStrings(this.locale).unknown : chatErrorText(this.locale, p.state)).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary')).layoutWeight(1)
            if (!this.remaining && p.state !== 'sending') {
              UiActionButton({ label: chatStrings(this.locale).retry, compact: true, onAction: (): void => { this.run(async (): Promise<void> => { await this.store?.retry(p.body.operationId); }); } })
            }
          }.width('100%').constraintSize({ minHeight: UI_TOUCH_TARGET_MIN })
        }, (p: ChatPending): string => p.body.operationId)
        Row({ space: UI_SPACE_INLINE }) {
          ForEach([this.inputGeneration], (generation: number) => {
            TextInput({ text: this.draft, placeholder: chatStrings(this.locale).message }).layoutWeight(1).fontColor($r('app.color.text_primary'))
              .id('ChatWorkspace-input')
              .onFocus((): void => { this.inputFocused = true; })
              .onBlur((): void => { if (this.inputSession.accepts(generation)) this.inputFocused = false; })
              .onAppear((): void => {
                if (!this.restoreInputFocus) return;
                this.restoreInputFocus = false;
                focusControl.requestFocus('ChatWorkspace-input');
              })
              .onChange((value: string): void => { if (!this.inputSession.accepts(generation)) return; this.draftRevision++; this.draft = value; })
          }, (generation: number): string => String(generation))
          UiActionButton({ label: chatStrings(this.locale).send, kind: UiActionKind.Primary,
            actionEnabled: !this.remaining && !this.sending && !this.picking && (!!this.draft.trim() || !!this.attachments.length),
            onAction: (): void => { this.send(); } })
        }.width('100%')
        }
      } else if (this.showConversationList()) {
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
    }.width('100%').height('100%').padding(this.version >= 0 && !!this.store?.page ? UI_SPACE_GROUP : 0).backgroundColor(Color.Transparent)
  }

  build() {
    Stack() {
      this.workspaceContent()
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
