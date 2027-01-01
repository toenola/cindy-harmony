import { ChatJoinRequestPage, chatBotInvitationActor, chatInvitationActor, chatJoinControlEnabled } from './ChatJoinControl';
import { ChatMedia } from './ChatModels';
import { chatSendActivity } from './ChatSendActivity';
import { activeBotGroupSlowmodeSeconds, canLockBotGroupTopic, canRenameChatTopic, chatTopicTitle, computeBotGroupSlowmodeCooldownMs,
  isUnreadGroupMentionForSelf, normalizeBotGroupTopicTitle } from './groupCards';
import { ChatRosterStorage, ChatCachedRoster } from './ChatRosterCache';
import { ChatConversationSummary, ChatSummaryFailure, chatConversationSummary } from './ChatConversationSummary';
import { ChatInviteShares, parseChatInviteReference } from './ChatInvitationStore';
import { ChatHistory } from './ChatHistory';
import { chatQuoteBlock } from './ChatQuote';
import { ChatOlderStatus, chatDisplayName, ChatExecution, executionTopic, chatMessageText, ChatActor, ChatListState, ChatHttpError, ChatDelta, ChatDeltaBatch, ChatMember, ChatRead, ChatMe, ChatRoom, ChatSnapshot, ChatMessage, ChatPending, ChatOutboxStorage, ChatSendBody, ChatRoomPage,
  validChatId, chatId, chatManager, chatError, compareChatSequence, mergeChatMessages, postedChatMessage } from './ChatModels';
import { ChatServerApi, ChatReactor } from './ChatServerApi';

interface ChatPreparedManagement { room: string; suffix: string; method: string; body: Record<string, Object | null>; actor?: string; settled?: boolean }
interface ChatPreparedInvitation { token: string; actor: string }
interface ChatSummaryRead { id: string; head: string }
interface ChatOlderRead { navigation: number; failed: boolean }
/** Account-owned state, not a page-owned network connection. No polling and no blind write replay. */
const FULL_READ_REUSE_MS = 30000;
const SUMMARY_RETRY_DELAYS = [5000, 10000, 20000, 60000];

export class ChatStore {
  private freshRead: boolean = false;
  private lastFullRead: number = 0;

  invalidateRead(): void { this.freshRead = false; }

  private fullRead(): void {
    this.freshRead = true;
    this.lastFullRead = Date.now();
  }

  rooms: ChatRoom[] = [];
  actors: ChatActor[] = [];
  me: ChatMe | null = null;
  page: ChatRoomPage | null = null;
  pending: ChatPending[] = [];
  error: string = '';
  unavailableRoomId: string = '';
  loading: boolean = false;
  private directoryVerified:boolean=false;
  ensureConversations():Promise<void>{return this.directoryVerified?Promise.resolve():this.loadConversations();}
  topicRoots: ChatMessage[] = [];
  topicBefore: string = '';
  private latestReplies: Map<string, ChatMessage> = new Map();
  private topicActivity: Map<string, string> = new Map();
  private topicRevision: number = 0;
  private topicsVisible: boolean = false;
  private activityRevision: number = 0;
  private loadingActivityFor: number = -1;
  activityError: string = '';
  closeTopics(): void { this.topicsVisible = false; this.topicRevision++; this.activityError = ''; }
  private unreadMentions: Set<string> = new Set();
  private locatedTail: string = '';
  private clearPanels(): void {
    this.locatedTail = '';
    this.closeTopics(); this.topicRoots = []; this.topicBefore = ''; this.latestReplies.clear(); this.topicActivity.clear();
    this.mentionMessages = []; this.unreadMentions.clear();
  }
  mentionMessages: ChatMessage[] = [];
  private management: Map<string, ChatPreparedManagement> = new Map();
  private invitations: Map<string, ChatPreparedInvitation> = new Map();
  summaries: ChatConversationSummary[] = [];
  readonly summaryFailures: Map<string, ChatSummaryFailure> = new Map();
  private summaryRequested: Map<string, ChatSummaryRead> = new Map();
  private summaryTask: Promise<void> | null = null;
  private listStates: Map<string, ChatListState> = new Map();
  private listSynced: boolean = false;
  private roster: ChatRosterStorage | null = null;
  private rosterWrites: Promise<void> = Promise.resolve();
  attachRoster(roster: ChatRosterStorage): void { this.roster = roster; }
  private history: ChatHistory | null = null;
  attachHistory(history: ChatHistory): void {
    this.history = history;
    history.setReader((): string => this.me?.actor.id ?? '');
  }
  saveHistory(): Promise<void> { return this.history?.flush() ?? Promise.resolve(); }
  private settling: boolean = false;
  private settleRequested: boolean = false;
  private memberTimer: number = -1;
  private generation: number = 0;
  private navigation: number = 0;
  private mainPage: ChatRoomPage | null = null;
  private olderRead: ChatOlderRead | null = null;
  private listeners: Array<() => void> = [];
  private reads: Map<string, Promise<void>> = new Map();
  private limitedUntil = new Map<string, number>();
  private lastSent = new Map<string, number>();
  private sends: Set<string> = new Set();
  private enqueuing: Set<string> = new Set();
  private writeTail: Promise<void> = Promise.resolve();
  private ownedDrains:Set<()=>Promise<void>>=new Set();
  registerOwnedDrain(drain:()=>Promise<void>):()=>void{if(this.disposed)throw new Error('OWNER_CHANGED');this.ownedDrains.add(drain);return():void=>{this.ownedDrains.delete(drain);};}
  private shutdownTask: Promise<void> | null = null;
  private disposed: boolean = false;
  readonly owner: string;
  private api: ChatServerApi;
  private storage: ChatOutboxStorage;
  private readonly attachmentLabel: () => string;
  private readonly summaryNow: () => number;
  constructor(owner: string, api: ChatServerApi, storage: ChatOutboxStorage,
    attachmentLabel: () => string = (): string => 'Attachment', summaryNow: () => number = Date.now) {
    this.owner = owner; this.api = api; this.storage = storage;
    this.attachmentLabel = attachmentLabel;
    this.summaryNow = summaryNow;
  }
  onChanged(listener: () => void): () => void {
    this.listeners.push(listener);
    return (): void => { this.listeners = this.listeners.filter((l: () => void): boolean => l !== listener); };
  }
  private notify(): void { if (!this.disposed) this.listeners.forEach((l: () => void): void => l()); }
  private current(generation: number): boolean { return !this.disposed && generation === this.generation; }
  /** Composition root must dispose on logout/realm change, before publishing the next identity. */
  dispose(): void {
    if (this.disposed) return;
    this.clearPanels(); clearTimeout(this.memberTimer);
    this.generation++; this.navigation++;
    this.directoryVerified=false;this.rooms = []; this.actors = []; this.summaries = []; this.page = null; this.mainPage = null; this.pending = []; this.me = null;
    this.reads.clear(); this.summaryRequested.clear(); this.summaryFailures.clear(); this.listStates.clear(); this.management.clear(); this.invitations.clear(); this.notify(); this.disposed = true; this.listeners = [];
  }
  /** Await before AuthStore clears credentials so no older durable write survives logout. */
  shutdown(): Promise<void> {
    if (this.shutdownTask) return this.shutdownTask;
    // Publish the task BEFORE dispose notifies listeners; even a reentrant shutdown
    // receives this same promise. Every durable tail settles before any error escapes.
    const task = Promise.resolve().then(async (): Promise<void> => {
      const failures: Error[] = [];
      const drain = (pending: Promise<void>): Promise<void> => pending.catch((e: Object): void => { failures.push(e instanceof Error ? e : new Error('CHAT_SHUTDOWN_FAILED')); });
      const history = this.history;
      const historyDrain = Promise.resolve().then(async (): Promise<void> => { await history?.shutdown(); });
      const children=Array.from(this.ownedDrains).map((child:()=>Promise<void>):Promise<void>=>drain(Promise.resolve().then(child)));
      await Promise.all([drain(historyDrain), drain(this.rosterWrites), drain(this.writeTail), ...children]); this.ownedDrains.clear();
      if (failures.length) throw failures[0];
    });
    this.shutdownTask = task; this.dispose(); return task;
  }
  async restore(): Promise<void> {
    const g = this.generation;
    if (this.roster) {
      const cached = await this.roster.read(this.owner);
      if (!this.current(g)) return;
      if (cached) { this.rooms = cached.rooms; this.actors = cached.actors; this.me = cached.me; this.notify(); }
    }
    const rows = await this.storage.read(this.owner);
    if (!this.current(g)) return;
    this.pending = rows.filter((r: ChatPending): boolean => r.owner === this.owner).map((r: ChatPending): ChatPending => {
      if (r.state === 'sending') r.state = 'unknown'; return r;
    }); this.notify();
  }
  private acceptSummary(snapshot: ChatSnapshot, head?: string): void {
    if (!this.me) return; const summary = chatConversationSummary(snapshot, this.me.actor.id, this.attachmentLabel);
    const listed = this.rooms.find((r: ChatRoom): boolean => r.id === snapshot.room.id);
    summary.head = head ?? listed?.head ?? String(listed?.revision ?? snapshot.room.revision);
    this.summaries = this.summaries.filter((r: ChatConversationSummary): boolean => r.roomId !== summary.roomId).concat([summary]);
    this.summaryFailures.delete(summary.roomId);
  }
  loadSummaries(ids: string[]): Promise<void> {
    const wanted = new Set(ids);
    for (const room of this.rooms) {
      if (!wanted.has(room.id) || room.archived || room.dissolved_at) continue;
      const head = room.head ?? String(room.revision);
      if (this.summaryRequested.get(room.id)?.head !== head) this.summaryRequested.set(room.id, { id: room.id, head });
    }
    if (!this.summaryTask && this.summaryRequested.size) {
      const g = this.generation;
      this.summaryTask = Promise.resolve().then((): Promise<void> => this.drainSummaries(g));
    }
    return this.summaryTask ?? Promise.resolve();
  }

  private async drainSummaries(g: number): Promise<void> {
    try {
      while (this.summaryRequested.size && this.current(g)) {
        const batch = Array.from(this.summaryRequested.values()).slice(0, 4);
        const changed = await Promise.all(batch.map((read: ChatSummaryRead): Promise<boolean> => this.readSummary(read, g)));
        for (const read of batch) {
          if (this.summaryRequested.get(read.id) === read) this.summaryRequested.delete(read.id);
        }
        if (this.current(g) && changed.includes(true)) this.notify();
      }
    } finally {
      this.summaryTask = null;
    }
  }

  private async readSummary(read: ChatSummaryRead, g: number): Promise<boolean> {
    const prior = this.summaries.find((row: ChatConversationSummary): boolean => row.roomId === read.id);
    const failure = this.summaryFailures.get(read.id);
    if (prior?.head === read.head || (failure && this.summaryNow() < failure.retryAt)) return false;
    const current = (): boolean => this.current(g) && this.summaryRequested.get(read.id) === read;
    try {
      const snapshot = await this.api.snapshot(read.id);
      if (!current()) return false;
      this.acceptSummary(snapshot, read.head);
      return true;
    } catch (error) {
      if (!current()) return false;
      const index = Math.min(failure?.attempts ?? 0, SUMMARY_RETRY_DELAYS.length - 1);
      const retryAt = Math.max(this.summaryNow() + SUMMARY_RETRY_DELAYS[index], error instanceof ChatHttpError ? error.retryAt : 0);
      this.summaryFailures.set(read.id, { attempts: index + 1, retryAt });
      return failure === undefined;
    }
  }
  private companionClearTime: number = 0;

  private showCached(page: ChatRoomPage): void {
    const peer = this.companionPeer(page.snapshot);
    this.companionClearTime = peer ? this.api.cachedClearBoundary(peer.id) : 0;
    this.applyClearBoundary(page);
    this.page = page; this.loading = false; this.notify();
  }

  private companionPeer(snapshot: ChatSnapshot): ChatMember | undefined {
    return snapshot.room.kind === 'direct' ? snapshot.members.find((member: ChatMember): boolean =>
      member.kind === 'bot' && !member.assistant && member.ownerActorId === this.me?.actor.id) : undefined;
  }

  private openRoomPage(page: ChatRoomPage, generation: number, nav: number): void {
    const peer = this.companionPeer(page.snapshot);
    this.companionClearTime = peer ? this.api.cachedClearBoundary(peer.id) : 0;
    this.applyClearBoundary(page);
    this.page = page;
    if (this.history) this.acceptSummary(page.snapshot);
    this.syncUnreadMentions();
    if (!peer) return;
    void this.api.companionClearBoundary(peer.id).then((boundary: number): void => {
      if (!this.current(generation) || nav !== this.navigation || !this.page || boundary <= this.companionClearTime) return;
      this.companionClearTime = boundary;
      this.applyClearBoundary(this.page);
      this.notify();
    });
  }

  private applyClearBoundary(page: ChatRoomPage): void {
    if (!this.companionClearTime) return;
    const visible = page.messages.filter((row: ChatMessage): boolean => !(Date.parse(row.createdAt) <= this.companionClearTime));
    if (visible.length < page.messages.length) {
      page.before = null;
      page.messages = visible;
    }
  }

  timelineMessages(): ChatMessage[] {
    return this.page?.messages.slice() ?? [];
  }

  async openCompanion(actor: ChatActor): Promise<void> {
    if (this.me?.capabilities?.['companionHome'] !== true || !this.actors.some((a: ChatActor): boolean => a.id === actor.id)) throw new Error('UNSUPPORTED_OPERATION');
    const g = this.generation; const room = await this.api.companionRoom(actor.id, actor.name);
    if (!this.current(g)) return;
    await this.open(room);
  }
  private mergeListState(row: ChatListState): void {
    chatId(row.conversationId); if (typeof row.hidden !== 'boolean' || !Number.isSafeInteger(row.revision) || row.revision < 1) throw new Error('INVALID_CHAT_LIST_STATE');
    if ((this.listStates.get(row.conversationId)?.revision ?? 0) >= row.revision) return;
    this.listStates.set(row.conversationId,row);
    if (row.hidden) {
      this.rooms=this.rooms.filter((r: ChatRoom): boolean => r.id!==row.conversationId);
      this.summaryRequested.delete(row.conversationId);
      this.summaryFailures.delete(row.conversationId);
      if (this.page?.snapshot.room.id===row.conversationId) { this.page=null; this.navigation++; }
    }
  }
  async syncListState(force: boolean = false): Promise<void> {
    if (!this.capability('conversationListStateVersion') || (this.listSynced && !force)) return;
    const g=this.generation; let after='';
    do {
      const rows=await this.api.listStates(after); if (!this.current(g)) return;
      if (!Array.isArray(rows)) throw new Error('INVALID_CHAT_LIST_STATE'); rows.forEach((r: ChatListState): void => this.mergeListState(r));
      const next=rows.length===100 ? rows[rows.length-1].conversationId : '';
      if (next && after && next<=after) throw new Error('INVALID_CHAT_PAGE'); after=next;
    } while(after);
    this.listSynced=true;
  }
  async resetActorScope(): Promise<void> { await this.syncListState(true); await this.loadConversations(false); }
  async setHidden(room: string, hidden: boolean, operationId: string): Promise<void> {
    if (!this.capability('conversationListStateVersion')) throw new Error('UNSUPPORTED_OPERATION'); await this.syncListState(true);
    const g=this.generation; const result=await this.api.hide(room,hidden,this.listStates.get(room)?.revision ?? 0,operationId);
    if (!this.current(g)) return; this.mergeListState(result); this.notify();
  }
  async actorHead(actor: string): Promise<string> { return this.api.actorHead(actor); }
  async actorChanged(changes: ChatDeltaBatch, listVisible: boolean): Promise<void> {
    const room = this.page?.snapshot.room.id;
    const invalid = new Set(changes.changes.filter((c: ChatDelta): boolean => c.type === 'read.changed' || c.type === 'membership.changed').map((c: ChatDelta): string => c.entityId ?? ''));
    if (invalid.size) {
      this.summaries = this.summaries.filter((s: ChatConversationSummary): boolean => !invalid.has(s.roomId));
      invalid.forEach((id: string): void => { this.summaryRequested.delete(id); });
    }
    changes.changes.forEach((c: ChatDelta): void => {
      if (c.type==='conversation.list.changed' && c.data?.conversationId && typeof c.data.hidden==='boolean' && c.data.revision!==undefined) {
        const row: ChatListState={conversationId:c.data.conversationId,hidden:c.data.hidden,revision:c.data.revision}; this.mergeListState(row);
      }
    });
    if (listVisible) await this.loadConversations(changes.changes.some((c: ChatDelta): boolean => c.type.startsWith('actor.')));
    if (room && invalid.has(room)) await this.refresh();
  }
  async loadConversations(refreshIdentity: boolean = true): Promise<void> {
    return this.coalesce('list', async (): Promise<void> => {
      const g = this.generation;
      const me = refreshIdentity || !this.me ? await this.api.me() : this.me;
      if (!this.current(g)) return;
      const actors = refreshIdentity ? await this.api.actors() : this.actors;
      if (!this.current(g)) return;
      const rows: ChatRoom[] = []; let after = '';
      // One page per explicit call; loadMoreConversations advances only on user request.
      const first = await this.api.list(after);
      if (!this.current(g)) return;
      this.me=me; await this.syncListState(); if (!this.current(g)) return;
      rows.push(...first.filter((r: ChatRoom): boolean => this.listStates.get(r.id)?.hidden!==true)); this.me = me; this.actors = actors; this.rooms = rows; this.directoryVerified=true;
      const visibleIds = new Set(rows.filter((room: ChatRoom): boolean => !room.archived && !room.dissolved_at)
        .map((room: ChatRoom): string => room.id));
      this.summaryFailures.forEach((_failure: ChatSummaryFailure, id: string): void => {
        if (!visibleIds.has(id)) this.summaryFailures.delete(id);
      });
      this.summaryRequested.forEach((_read: ChatSummaryRead, id: string): void => {
        if (!visibleIds.has(id)) this.summaryRequested.delete(id);
      });
      this.notify();
      if (!this.current(g)) return;
      void this.loadSummaries(Array.from(visibleIds));
      if (this.roster) {
        const value = this.roster; const snapshot: ChatCachedRoster = { rooms: this.rooms, actors: this.actors, me };
        this.rosterWrites = value.write(this.owner, snapshot); await this.rosterWrites;
      }
    });
  }
  async loadMoreConversations(): Promise<void> {
    if (this.rooms.length === 0 || this.rooms.length % 100 !== 0) return;
    const after = this.rooms[this.rooms.length - 1].id;
    return this.coalesce(`list:${after}`, async (): Promise<void> => {
      const g = this.generation, rows = await this.api.list(after);
      if (!this.current(g)) return;
      const known = new Set(this.rooms.map((r: ChatRoom): string => r.id));
      const added = rows.filter((room: ChatRoom): boolean => !known.has(room.id));
      this.rooms = this.rooms.concat(added); this.notify();
      void this.loadSummaries(added.map((room: ChatRoom): string => room.id));
    });
  }
  closePage():void{this.clearPanels();clearTimeout(this.memberTimer);this.navigation++;this.page=null;this.mainPage=null;this.unavailableRoomId='';this.loading=false;this.notify();}
  async open(room: string, thread: string = '', resume: boolean = false): Promise<void> {
    chatId(room); if (thread) chatId(thread);
    this.clearPanels();
    const nav = ++this.navigation, g = this.generation;
    this.invalidateRead(); this.lastFullRead = 0;
    const main = this.page && !this.page.threadRootId ? this.page : this.mainPage;
    this.mainPage = thread && main?.snapshot.room.id === room ? main : null;
    this.page = null; this.loading = true; this.error = ''; this.unavailableRoomId = ''; this.notify();
    try {
      if (this.history) {
        const resumed = (page: ChatRoomPage): ChatRoomPage | null =>
          resume && main?.snapshot.room.id === room && this.joins(main, page) ? main : null;
        const cached = await this.history.cached(room, thread);
        if (!this.current(g) || nav !== this.navigation) return;
        if (cached) { this.keepLoaded(resumed(cached), cached, this.history); this.showCached(cached); }
        const page = await this.history.page(room, thread, '', true);
        if (!this.current(g) || nav !== this.navigation) return;
        this.keepLoaded(this.page ?? resumed(page), page, this.history);
        this.openRoomPage(page, g, nav); this.fullRead(); this.settle(); return;
      }
      const snapshot = await this.api.snapshot(room);
      if (!this.current(g) || nav !== this.navigation) return;
      const messages = await this.api.messages(room, thread);
      if (!this.current(g) || nav !== this.navigation) return;
      this.fullRead();
      this.openRoomPage({ snapshot, messages: mergeChatMessages([], messages), threadRootId: thread,
        before: messages.length === 100 ? messages[messages.length - 1].seq : null }, g, nav);
    } catch (e) {
      if (this.current(g) && nav === this.navigation) {
        this.noteRoomLoadFailure(room, e);
        if (this.unavailableRoomId === room) this.page = null;
        if (this.history && !(e instanceof ChatHttpError && e.status >= 400 && e.status < 500)) {
          const offline = await this.history.offline(room, thread);
          if (offline && this.current(g) && nav === this.navigation) this.openRoomPage(offline, g, nav);
        }
      }
    }
    finally { if (this.current(g) && nav === this.navigation) { this.loading = false; this.notify(); } }
  }
  /** Push handlers must filter the authorized room, then call this; no timer fallback. */
  async refresh(recent: boolean = false): Promise<void> {
    const page = this.page; if (!page) return;
    this.invalidateRead();
    return this.coalesce(`refresh:${page.snapshot.room.id}:${page.threadRootId}`, async (): Promise<void> => {
      const g = this.generation, nav = this.navigation, room = page.snapshot.room.id;
      try {
        if (this.history) {
          const next = await this.history.page(room, page.threadRootId, '', true, recent);
          if (!this.current(g) || nav !== this.navigation) return;
          this.keepLoaded(this.page, next, this.history);
          this.applyClearBoundary(next); this.page = next; this.fullRead(); this.acceptSummary(next.snapshot); this.error = ''; this.syncUnreadMentions(); this.notify(); this.settle(); return;
        }
        const snapshot = await this.api.snapshot(room);
        if (!this.current(g) || nav !== this.navigation) return;
        const messages = await this.api.messages(room, page.threadRootId);
        if (!this.current(g) || nav !== this.navigation) return;
        this.fullRead(); page.snapshot = snapshot; page.messages = mergeChatMessages(page.messages, messages); this.applyClearBoundary(page); this.error = ''; this.syncUnreadMentions(); this.notify();
      } catch (e) {
        if (!this.current(g) || nav !== this.navigation) return;
        this.noteRoomLoadFailure(room, e);
        if (this.unavailableRoomId === room) { this.page = null; this.navigation++; }
        this.notify(); throw e instanceof Error ? e : new Error(chatError(e));
      }
    });
  }
  private joins(page: ChatRoomPage, next: ChatRoomPage): boolean {
    const loaded = page.messages, latest = next.messages;
    return latest.length > 0 && loaded.length > 0 && compareChatSequence(loaded[loaded.length - 1].seq, latest[0].seq) >= 0;
  }
  private keepLoaded(page: ChatRoomPage | null, next: ChatRoomPage, history: ChatHistory): void {
    if (!page || next.historyGeneration !== page.historyGeneration) return;
    const latest = next.messages, loaded = page.messages, before = page.before;
    const joined = !!before && (this.joins(page, next) || (loaded.length > 0
      && history.reaches(page.snapshot.room.id, page.threadRootId, loaded[loaded.length - 1].seq)));
    const shown = new Set(loaded.map((m: ChatMessage): string => m.id));
    const revised = history.revisions(page.snapshot.room.id).filter((m: ChatMessage): boolean => shown.has(m.id));
    next.messages = mergeChatMessages(mergeChatMessages(loaded, revised), history.messages(page.snapshot.room.id).filter((m: ChatMessage): boolean =>
      (m.threadRootId ?? '') === page.threadRootId && (!joined || !before || compareChatSequence(m.seq, before) >= 0)));
    if (joined || loaded.length > latest.length) next.before = before;
  }
  private async republish(history: ChatHistory, room: string, generation: number, nav: number): Promise<boolean> {
    const thread = this.page?.threadRootId ?? '';
    const next = await history.page(room, thread);
    if (!this.current(generation) || nav !== this.navigation) return false;
    this.keepLoaded(this.page, next, history);
    this.applyClearBoundary(next); this.page = next; this.acceptSummary(next.snapshot); this.notify();
    return true;
  }
  private settle(): void {
    this.settleRequested = true;
    if (this.settling) return;
    this.settling = true;
    void this.settleShown().finally((): void => { this.settling = false; });
  }
  private async settleShown(): Promise<void> {
    while (this.settleRequested) {
      this.settleRequested = false;
      const page = this.page, history = this.history, g = this.generation, nav = this.navigation;
      if (!page || !history || page.verified === false) return;
      const room = page.snapshot.room.id, root = this.threadRoot();
      try {
        if (await history.refreshAggregates(room, root ? page.messages.concat([root]) : page.messages)
          && this.current(g) && nav === this.navigation) await this.republish(history, room, g, nav);
      } catch (_) {}
    }
  }
  private scheduleMembers(history: ChatHistory, room: string): void {
    clearTimeout(this.memberTimer);
    const delay = history.membersDelay(room), g = this.generation, nav = this.navigation;
    if (delay < 0) return;
    this.memberTimer = setTimeout((): void => {
      if (!this.current(g) || nav !== this.navigation) return;
      void history.verifyMembers(room).then(async (): Promise<void> => {
        if (this.current(g) && nav === this.navigation) await this.republish(history, room, g, nav);
      }).catch((): void => {});
    }, delay);
  }
  private noteRoomLoadFailure(room: string, failure: Object): void {
    this.error = chatError(failure);
    if (failure instanceof ChatHttpError && (failure.status === 403 || failure.status === 404 || failure.status === 410)) {
      this.unavailableRoomId = room;
    }
  }

  olderStatus(): ChatOlderStatus {
    if (this.olderRead?.navigation !== this.navigation) return 'idle';
    return this.olderRead.failed ? 'failed' : 'loading';
  }

  async loadOlder(retry: boolean = false): Promise<void> {
    const page = this.page; if (!page?.before || (!retry && this.olderStatus() === 'failed')) return;
    const before = page.before, nav = this.navigation, g = this.generation;
    return this.coalesce(`older:${nav}:${before}`, async (): Promise<void> => {
      const read: ChatOlderRead = { navigation: nav, failed: false };
      this.olderRead = read; this.notify();
      try {
        const loaded = this.history ? await this.history.page(page.snapshot.room.id, page.threadRootId, before) : null;
        const rows = loaded?.messages ?? await this.api.messages(page.snapshot.room.id, page.threadRootId, before);
        const current = this.page;
        if (!this.current(g) || nav !== this.navigation || !current) return;
        if (current.before === before) {
          current.messages = mergeChatMessages(current.messages, rows);
          current.before = loaded ? loaded.before : rows.length === 100 ? rows[rows.length - 1].seq : null;
          this.applyClearBoundary(current); this.settle();
        }
        this.olderRead = null;
      } catch (_) {
        if (!this.current(g) || nav !== this.navigation) return;
        read.failed = true;
      }
      this.notify();
    });
  }
  /** Persist EXACT bytes before sending. onEnqueued transfers the immutable draft
   * snapshot once, before RPC; later unknown-state write failure never undoes it.
   * Retry uses this body even when membership/quote changed. */
  threadRoot(): ChatMessage | undefined {
    const page = this.page;
    if (!page?.threadRootId) return undefined;
    return (this.history?.messages(page.snapshot.room.id) ?? page.snapshot.messages)
      .find((m: ChatMessage): boolean => m.id === page.threadRootId);
  }

  private verifiedSnapshot(): ChatSnapshot | undefined {
    return this.page?.verified === false ? undefined : this.page?.snapshot;
  }

  canLock(message: ChatMessage, snapshot: ChatSnapshot | undefined = this.verifiedSnapshot()): boolean {
    if (!snapshot || snapshot.room.kind !== 'group' || snapshot.room.archived || snapshot.room.dissolved_at) return false;
    const self = snapshot.members.find((m: ChatMember): boolean => m.id === this.me?.actor.id && m.state === 'joined');
    return canLockBotGroupTopic({ supportsTopicLock: this.capability('groupTopicLock'), chatMode: snapshot.room.chat_mode,
      viewerRole: self?.role, threadRootId: message.threadRootId, messageAuthorKind: message.author.kind,
      messageOrigin: message.origin, deleted: message.deleted, locked: message.locked });
  }

  canRename(message: ChatMessage, snapshot: ChatSnapshot | undefined = this.verifiedSnapshot()): boolean {
    const id = this.me?.actor.id;
    if (!snapshot || !id || snapshot.room.kind !== 'group' || snapshot.room.archived || snapshot.room.dissolved_at) return false;
    const self = snapshot.members.find((m: ChatMember): boolean => m.id === id && m.state === 'joined');
    return canRenameChatTopic(message, { supported: this.capability('groupTopicRename'), chatMode: snapshot.room.chat_mode, id, role: self?.role });
  }

  topicPost(): boolean { return this.page?.snapshot.room.chat_mode === 'topic' && !this.page.threadRootId; }

  interval(): number {
    const page = this.page;
    if (!page || page.snapshot.room.kind !== 'group') return 0;
    const self = page.snapshot.members.find((m: ChatMember): boolean => m.id === this.me?.actor.id);
    const room = page.snapshot.room;
    return activeBotGroupSlowmodeSeconds({ supportsSlowmode: this.capability('groupSlowmode'), chatMode: room.chat_mode,
      threadRootId: page.threadRootId, slowmodeSeconds: room.slowmode_seconds, topicPostSlowmodeSeconds: room.topic_post_slowmode_seconds,
      viewerRole: self?.role, viewerActorKind: self?.kind });
  }

  private bucket(room: string, thread: string): string {
    return room + (!thread && this.page?.snapshot.room.chat_mode === 'topic' ? ':post' : ':message');
  }

  cooldownDeadline(): number {
    const page = this.page;
    const interval = this.interval();
    if (!page || !interval) return 0;
    const key = this.bucket(page.snapshot.room.id, page.threadRootId);
    let sent = this.lastSent.get(key) ?? 0;
    for (const m of (this.history?.messages(page.snapshot.room.id) ?? page.snapshot.messages).concat(page.messages)) {
      if (m.authorId !== this.me?.actor.id || m.deleted || m.origin === 'system' ||
        (page.snapshot.room.chat_mode === 'topic' && !!m.threadRootId === this.topicPost())) continue;
      sent = Math.max(sent, Date.parse(m.createdAt));
    }
    const now = Date.now();
    return now + computeBotGroupSlowmodeCooldownMs({ intervalSeconds: interval, lastSentAt: sent,
      serverRetryAt: this.limitedUntil.get(key) ?? 0, now });
  }

  send(body: ChatSendBody, quoteId: string = '', onEnqueued: (() => void) | null = null): Promise<void> {
    return chatSendActivity.track(this.sendDraft(body, quoteId, onEnqueued));
  }
  private async sendDraft(body: ChatSendBody, quoteId: string = '', onEnqueued: (() => void) | null = null): Promise<void> {
    const page = this.page; if (!page || !this.me) throw new Error('CHAT_NOT_READY');
    if (!body.operationId || (!body.content.length) || this.pending.length >= 100) throw new Error('INVALID_CHAT_SEND');
    if ((body.threadRootId ?? '') !== page.threadRootId) throw new Error('CHAT_TARGET_CHANGED');
    if (this.threadRoot()?.locked) throw new Error('TOPIC_LOCKED');
    if (this.cooldownDeadline() > Date.now()) throw new Error('SLOWMODE_LIMITED');
    if (this.pending.some((p: ChatPending): boolean => p.body.operationId === body.operationId)) throw new Error('CHAT_OPERATION_EXISTS');
    const g = this.generation, nav = this.navigation, room = page.snapshot.room.id;
    const snapshot = await this.api.snapshot(room);
    if (!this.current(g) || nav !== this.navigation) throw new Error('OWNER_CHANGED');
    this.assertSend(snapshot);
    if (body.mentionAudience && (!this.capability('groupMentionAudiences') || snapshot.room.kind === 'direct')) throw new Error('UNSUPPORTED_OPERATION');
    if (body.mentionAudience && !chatManager(snapshot, this.me.actor.id) && snapshot.room.allow_member_mention_all !== true) throw new Error('ROLE_REQUIRED');
    body.mentions.forEach((id: string): void => {
      if (!snapshot.members.some((m: ChatMember): boolean => m.id === chatId(id) && m.state === 'joined')) throw new Error('MEMBER_UNAVAILABLE');
    });
    const exact = JSON.parse(JSON.stringify(body)) as ChatSendBody;
    exact.replyToId = undefined;
    if (quoteId) {
      const source = await this.api.message(room, chatId(quoteId));
      if (!this.current(g) || nav !== this.navigation) throw new Error('OWNER_CHANGED');
      const topic = page.threadRootId ? source.threadRootId ?? source.id : source.threadRootId ?? '';
      if (source.id !== quoteId || topic !== page.threadRootId) throw new Error('QUOTE_UNAVAILABLE');
      if (page.threadRootId) exact.replyToId = source.id;
      exact.content.unshift(chatQuoteBlock(source));
    }
    if (this.capability('independentReplies') && snapshot.room.kind !== 'direct') exact.independentReplies = true;
    await this.enqueueChat(room, exact, g, onEnqueued);
  }

  async sharePlugin(room: string, body: ChatSendBody, onEnqueued: () => void): Promise<void> {
    if (!this.me || this.pending.length >= 100) throw new Error('CHAT_NOT_READY');
    const g = this.generation;
    const snapshot = await this.api.snapshot(room);
    if (!this.current(g) || snapshot.room.kind !== 'group') throw new Error('CHAT_TARGET_CHANGED');
    this.assertSend(snapshot);
    if (this.pending.some((p: ChatPending): boolean => p.body.operationId === body.operationId)) throw new Error('CHAT_OPERATION_EXISTS');
    await chatSendActivity.track(this.enqueueChat(room, body, g, onEnqueued));
  }

  private async enqueueChat(room: string, exact: ChatSendBody, g: number, onEnqueued: (() => void) | null): Promise<void> {
    const pending: ChatPending = { owner: this.owner, roomId: room, body: exact, state: 'queued', error: '' };
    this.enqueuing.add(exact.operationId); this.pending.push(pending); this.notify();
    try { await this.persist(); }
    catch (e) { this.pending = this.pending.filter((p: ChatPending): boolean => p !== pending); this.notify(); throw e instanceof Error ? e : new Error(chatError(e)); }
    finally { this.enqueuing.delete(exact.operationId); }
    onEnqueued?.();
    if (this.current(g)) await this.deliver(pending);
  }
  retry(operationId: string): Promise<void> {
    return chatSendActivity.track(this.retryPending(operationId));
  }
  private async retryPending(operationId: string): Promise<void> {
    const item = this.pending.find((p: ChatPending): boolean => p.body.operationId === operationId);
    if (!item || item.owner !== this.owner) throw new Error('OUTBOX_NOT_FOUND');
    if (this.enqueuing.has(operationId)) throw new Error('CHAT_SEND_IN_PROGRESS');
    await this.persist(); await this.deliver(item);
  }
  async discard(operationId: string): Promise<void> {
    if (this.sends.has(operationId) || this.enqueuing.has(operationId)) throw new Error('CHAT_SEND_IN_PROGRESS');
    this.pending = this.pending.filter((p: ChatPending): boolean => p.body.operationId !== operationId); this.notify();
    await this.persist();
  }
  private async deliver(item: ChatPending): Promise<void> {
    if (this.sends.has(item.body.operationId) || this.disposed) return;
    const bucket = this.bucket(item.roomId, item.body.threadRootId ?? '');
    const g = this.generation;
    let accepted = false;
    this.sends.add(item.body.operationId); item.state = 'sending'; this.notify();
    try {
      const receipt = await this.api.send(item.roomId, item.body);
      if (!this.current(g)) return;
      accepted = true;
      this.lastSent.set(bucket, Date.now());
      if (this.me && this.page?.snapshot.room.id === item.roomId && this.page.threadRootId === (item.body.threadRootId ?? '') &&
        !this.page.messages.some((m: ChatMessage): boolean => m.id === receipt.id)) {
        const posted = postedChatMessage(receipt, item.body, this.me.actor);
        if (posted) this.page.messages = mergeChatMessages(this.page.messages, [posted]);
      }
      this.pending = this.pending.filter((p: ChatPending): boolean => p !== item);
      await this.persist();
    } catch (e) {
      if (!this.current(g)) return;
      if (accepted) { this.error = 'OUTBOX_NOT_SAVED'; throw e instanceof Error ? e : new Error(chatError(e)); }
      // Transport failure is unknown; never auto retry on reconnect or rebuild operationId.
      if (e instanceof ChatHttpError && e.code === 'SLOWMODE_LIMITED') {
        const key = e.slowmodeScope ? item.roomId + (e.slowmodeScope === 'topic_post' ? ':post' : ':message') : bucket;
        this.limitedUntil.set(key, Math.max(e.retryAt, this.limitedUntil.get(key) ?? 0));
      }
      item.error = chatError(e); item.state = /^HTTP_4(?!08)/.test(item.error) ? 'failed' : 'unknown';
      await this.persist();
    } finally { this.sends.delete(item.body.operationId); if (this.current(g)) this.notify(); }
  }
  resumeRoomReading(): boolean {
    if (!this.locatedTail) return false;
    this.locatedTail = '';
    return true;
  }
  async markRead(visibleIds: string[], atEnd: boolean, foreground: boolean): Promise<void> {
    const page = this.page; if (!page || page.verified === false || !foreground || !atEnd || !page.snapshot.reads) return;
    const key = page.threadRootId || 'main';
    const prior = page.snapshot.reads.find((r: ChatRead): boolean => r.thread_key === key);
    let seq = prior?.read_seq ?? '0';
    page.messages.forEach((m: ChatMessage): void => {
      if (visibleIds.includes(m.id) && (m.threadRootId ?? '') === page.threadRootId && compareChatSequence(m.seq, seq) > 0) seq = m.seq;
    });
    if (compareChatSequence(seq, prior?.read_seq ?? '0') <= 0) return;
    const g = this.generation, nav = this.navigation;
    if (this.locatedTail) {
      if (compareChatSequence(seq, this.locatedTail) <= 0) return;
      this.locatedTail = '';
    }
    const result = await this.api.read(page.snapshot.room.id, seq, page.threadRootId) as Record<string, Object>;
    if (!this.current(g) || nav !== this.navigation) return;
    const accepted = result['readSeq'] as string;
    if (compareChatSequence(accepted, prior?.read_seq ?? '0') > 0) {
      if (prior) prior.read_seq = accepted; else page.snapshot.reads.push({ thread_key: key, read_seq: accepted });
      this.acceptSummary(page.snapshot); this.notify();
    }
  }
  async reactors(message: string, emoji: string, current: () => boolean): Promise<ChatReactor[]> {
    const page = this.page;
    if (!page) return [];
    const room = page.snapshot.room.id, nav = this.navigation, generation = this.generation;
    const recent = this.freshRead || Date.now() - this.lastFullRead < FULL_READ_REUSE_MS;
    const members = recent && page.verified !== false && !this.history?.metadataStale(room) ? page.snapshot.members : [];
    return this.api.reactors(room, message, emoji, members,
      (): boolean => this.current(generation) && nav === this.navigation && current());
  }

  async react(message: string, emoji: string, present: boolean, operationId: string, onAccepted: () => void = () => {}): Promise<void> {
    const page = this.page; if (!page) return;
    const g = this.generation, nav = this.navigation;
    await this.api.react(page.snapshot.room.id, message, emoji, present, operationId);
    if (this.current(g)) onAccepted();
    if (!this.current(g) || nav !== this.navigation) return;
    const saved = await this.api.message(page.snapshot.room.id, message);
    if (!this.current(g) || nav !== this.navigation) return;
    const shown = this.page;
    if (!shown || Date.parse(saved.createdAt) <= this.companionClearTime) return;
    shown.messages = mergeChatMessages(shown.messages, [saved]); this.notify();
  }
  /** Managers are reselected from a NEW authorized snapshot before each write. */
  canDeleteMessage(message: ChatMessage, snapshot: ChatSnapshot | undefined = this.verifiedSnapshot()): boolean {
    const self = this.me?.actor.id;
    if (!snapshot || !self || message.deleted || message.origin === 'system' || message.author.kind === 'system' ||
      snapshot.room.kind !== 'group' || snapshot.room.archived || snapshot.room.dissolved_at || !this.capability('groupMessageDelete')) return false;
    const role = snapshot.members.find((member: ChatMember): boolean => member.id === self && member.state === 'joined')?.role;
    const authorRole = snapshot.members.find((member: ChatMember): boolean => member.id === message.authorId)?.role;
    return message.authorId === self || role === 'owner' || (role === 'admin' &&
      (message.author.kind === 'bot' || message.author.kind === 'integration' ||
        (authorRole !== 'owner' && authorRole !== 'admin')));
  }

  supportsJoinControl(snapshot: ChatSnapshot | undefined = this.page?.snapshot): boolean {
    return snapshot?.room.kind === 'group' && chatJoinControlEnabled(this.me?.capabilities?.['groupJoinControl']);
  }

  canInviteMembers(): boolean {
    const snapshot = this.verifiedSnapshot(), self = this.me?.actor.id;
    if (!snapshot || !self) return false;
    if (!this.supportsJoinControl(snapshot)) return !!this.groupPublicAddress() || !!chatManager(snapshot, self) || snapshot.room.allow_member_invites === true;
    return !!this.groupPublicAddress() || !!chatInvitationActor(snapshot, self, true, false);
  }

  canAddBots(): boolean {
    const snapshot = this.verifiedSnapshot(), self = this.me?.actor.id;
    return !!snapshot && !!self && (!this.supportsJoinControl(snapshot) || !!chatBotInvitationActor(snapshot, self, true));
  }

  async listJoinRequests(): Promise<ChatJoinRequestPage> {
    const page = this.page, self = this.me?.actor.id;
    if (!page || !self || !this.supportsJoinControl()) throw new Error('UNSUPPORTED_OPERATION');
    const room = page.snapshot.room.id, generation = this.generation, navigation = this.navigation;
    const snapshot = await this.api.snapshot(room);
    if (!this.current(generation) || navigation !== this.navigation) throw new Error('OWNER_CHANGED');
    const manager = chatManager(snapshot, self);
    if (!manager || snapshot.room.archived || snapshot.room.dissolved_at) throw new Error('ROLE_REQUIRED');
    const requests = await this.api.joinRequests(room, manager.id);
    if (!this.current(generation) || navigation !== this.navigation) throw new Error('OWNER_CHANGED');
    return requests;
  }

  async manage(type: string, input: Record<string, Object | null>, operationId: string): Promise<Object> {
    const page = this.page, me = this.me; if (!page || !me || !operationId) throw new Error('CHAT_NOT_READY');
    const g = this.generation, nav = this.navigation, room = page.snapshot.room.id;
    const snapshot = await this.api.snapshot(room);
    if (!this.current(g) || nav !== this.navigation) throw new Error('OWNER_CHANGED');
    const manager = chatManager(snapshot, me.actor.id);
    const self = snapshot.members.find((m: ChatMember): boolean => m.id === me.actor.id && m.state === 'joined');
    let suffix = '', method = 'POST', actor: string | undefined = undefined;
    const body: Record<string, Object | null> = {}; body['operationId'] = operationId;
    if (snapshot.room.dissolved_at || (snapshot.room.archived && type !== 'restore' && type !== 'leave' && type !== 'dissolve')) {
      throw new Error('GROUP_CLOSED');
    }
    const targetMember = snapshot.members.find((m: ChatMember): boolean => m.id === input['actorId']);
    const ownedBot = targetMember?.kind === 'bot' && targetMember.ownerActorId === me.actor.id && !targetMember.assistant;
    if (type === 'invite') {
      const inviter = chatInvitationActor(snapshot, me.actor.id, this.supportsJoinControl(snapshot), this.capability('groupMemberInvites'));
      if (!inviter) throw new Error('ROLE_REQUIRED');
      suffix = '/invite-links'; actor = inviter.id;
    } else if (type === 'member' && ((input['action'] === 'invite' && this.actors.some((a: ChatActor): boolean => a.id === input['actorId'])) || (input['action'] === 'remove' && ownedBot))) {
      suffix = '/members'; body['actorId'] = chatId(input['actorId'] as string);
      if (input['action'] === 'remove') {
        if (!self) throw new Error('ROLE_REQUIRED');
        body['action'] = 'leave'; actor = targetMember?.id;
      } else {
        const supportsJoinControl = this.supportsJoinControl(snapshot);
        const inviter = chatBotInvitationActor(snapshot, me.actor.id, supportsJoinControl);
        if (!inviter) throw new Error('ROLE_REQUIRED');
        body['action'] = 'invite';
        if (supportsJoinControl) actor = inviter.id;
      }
    } else if (type === 'botAccess') {
      if (!self || !ownedBot || !Number.isSafeInteger(input['expectedRevision'])) throw new Error('ROLE_REQUIRED');
      suffix = '/bot-access'; body['actorId'] = chatId(input['actorId'] as string); body['access'] = input['access']; body['expectedRevision'] = input['expectedRevision'];
    } else if (type === 'nickname' || type === 'avatar') {
      if (!self || snapshot.room.archived || snapshot.room.dissolved_at) throw new Error('ROLE_REQUIRED');
      if (type === 'avatar' && !this.capability('groupMemberAvatar')) throw new Error('UNSUPPORTED_OPERATION');
      suffix = '/nickname'; body['actorId'] = self.id; body[type] = input[type];
    } else if (type === 'notifications') {
      if (!self || !this.capability('groupNotificationSettings')) throw new Error('UNSUPPORTED_OPERATION');
      suffix = '/read'; body['readSeq'] = '0'; body['notificationMode'] = input['mode'];
    } else if (type === 'assistantDevice') {
      suffix = '/assistant-device'; body['deviceId'] = input['deviceId'];
    } else if (type === 'deleteMessage') {
      const id = chatId(input['messageId'] as string);
      const target = page.messages.find((message: ChatMessage): boolean => message.id === id);
      if (!self || !target || !this.canDeleteMessage(target, snapshot)) throw new Error('ROLE_REQUIRED');
      suffix = '/messages/' + id;
      method = 'DELETE';
    } else if (type === 'renameTopic') {
      const id = chatId(input['messageId'] as string);
      const root = page.messages.find((m: ChatMessage): boolean => m.id === id) ?? this.threadRoot();
      if (!root || root.id !== id || !this.canRename(root, snapshot)) throw new Error('TOPIC_RENAME_FORBIDDEN');
      const title = normalizeBotGroupTopicTitle(input['title'] as string);
      if (!title) throw new Error('TOPIC_TITLE_REQUIRED');
      suffix = '/messages/' + id + '/title';
      method = 'PATCH';
      body['title'] = title;
      if (root.authorId !== me.actor.id) actor = manager?.id;
    } else if (type === 'leave') {
      if (!self) throw new Error('ROLE_REQUIRED');
      suffix = '/members'; body['actorId'] = self.id; body['action'] = 'leave';
      const transfer = input['transferToActorId'] as string | undefined;
      if (transfer) {
        if (snapshot.room.kind !== 'group') throw new Error('GROUP_REQUIRED');
        const targetId = chatId(transfer);
        const owners = snapshot.members.filter((m: ChatMember): boolean => m.state === 'joined' && m.role === 'owner');
        const owner = owners.find((m: ChatMember): boolean => m.id === self.id || m.ownerActorId === self.id);
        if (owner && !owners.some((m: ChatMember): boolean => m.id !== self.id && m.ownerActorId !== self.id)) {
          const recipient = snapshot.members.find((m: ChatMember): boolean => m.id === targetId && m.state === 'joined');
          if (!recipient) throw new Error('MEMBER_NOT_FOUND');
          if (recipient.kind !== 'human') throw new Error('HUMAN_OWNER_REQUIRED');
          if (this.capability('groupOwnerTransferLeave') && self.role === 'owner') {
            body['transferOwnerTo'] = targetId;
          } else {
            const transferBody: Record<string, Object> = { 'operationId': operationId + ':transfer', 'actorId': targetId };
            await this.api.manage(room, '/transfer', 'POST', transferBody, owner.id);
            if (!this.current(g) || nav !== this.navigation) throw new Error('OWNER_CHANGED');
          }
        }
      }
    } else {
      if (!manager) throw new Error('ROLE_REQUIRED');
      actor = manager.id;
      if (type === 'lockTopic') {
        const id = chatId(input['messageId'] as string);
        const root = page.messages.find((m: ChatMessage): boolean => m.id === id) ?? this.threadRoot();
        if (!root || root.id !== id || !this.canLock(root, snapshot)) throw new Error('ROLE_REQUIRED');
        suffix = '/messages/' + id + '/lock';
        method = 'PATCH';
        body['locked'] = input['locked'];
      } else if (type === 'decideJoinRequest') {
        if (!this.supportsJoinControl(snapshot)) throw new Error('UNSUPPORTED_OPERATION');
        suffix = '/join-requests/' + chatId(input['requestId'] as string) + '/decide';
        body['decision'] = input['decision'];
      } else if (type === 'update' || type === 'archive' || type === 'restore') {
        method = 'PATCH';
        body['expectedRevision'] = type === 'update' ? input['expectedRevision'] ?? snapshot.room.revision : snapshot.room.revision;
        if (type !== 'update') body['archived'] = type === 'archive';
        else {
          for (const field of ['slowmodeSeconds', 'topicPostSlowmodeSeconds']) {
            if (input[field] === undefined) continue;
            if (!this.capability('groupSlowmode')) throw new Error('UNSUPPORTED_OPERATION');
            body[field] = input[field];
          }
          const gatedFields: Record<string, string> = {
            'chatMode': 'groupTopicMode', 'topicPostPermission': 'groupTopicMode',
            'botReplyInThread': 'groupBotReplyInThread', 'assistant': 'groupAssistant'
          };
          Object.keys(gatedFields).forEach((key: string): void => {
            if (input[key] === undefined) return;
            if (!this.capability(gatedFields[key])) throw new Error('UNSUPPORTED_OPERATION');
            body[key] = input[key];
          });
          ['name', 'topic', 'description', 'responseMode', 'speakingMode', 'allowMentionAllBots']
            .forEach((key: string): void => { if (input[key] !== undefined) body[key] = input[key]; });
          if (input['avatar'] !== undefined) {
            if (!this.capability('groupAvatar')) throw new Error('UNSUPPORTED_OPERATION');
            body['avatar'] = input['avatar'];
          }
          for (const field of ['joinScope', 'joinVerification', 'memberInvitePermission', 'botInvitePermission', 'disablePublicAddress']) {
            if (input[field] === undefined) continue;
            if (!this.supportsJoinControl(snapshot)) throw new Error('UNSUPPORTED_OPERATION');
            body[field] = input[field];
          }
          if (input['allowMemberInvites'] !== undefined && !this.supportsJoinControl(snapshot) && this.capability('groupMemberInvites')) body['allowMemberInvites'] = input['allowMemberInvites'];
          if (input['allowMemberMentionAll'] !== undefined && this.capability('groupMemberMentionAll')) body['allowMemberMentionAll'] = input['allowMemberMentionAll'];
        }
      } else if (type === 'member') {
        suffix = '/members'; body['actorId'] = chatId(input['actorId'] as string); body['action'] = input['action'];
        if (input['role'] !== undefined) body['role'] = input['role'];
      } else if (type === 'transfer') { suffix = '/transfer'; body['actorId'] = chatId(input['actorId'] as string); }
      else if (type === 'botAccess') {
        suffix = '/bot-access'; body['actorId'] = chatId(input['actorId'] as string);
        body['access'] = input['access']; body['expectedRevision'] = input['expectedRevision'];
      } else if (type === 'dissolve') {
        if (!this.capability('groupLifecycleVersion') || manager.role !== 'owner') throw new Error('UNSUPPORTED_OPERATION');
        suffix = '/dissolve'; body['expectedRevision'] = snapshot.room.revision;
        if (this.capability('groupDissolveHide')) body['hideFromList'] = true;
      } else if (type === 'invite') { suffix = '/invite-links'; }
      else throw new Error('UNSUPPORTED_OPERATION');
    }
    let prepared = this.management.get(operationId);
    if (!prepared) {
      prepared = { room, suffix, method, body: JSON.parse(JSON.stringify(body)) as Record<string, Object | null>, actor };
      if (this.management.size >= 100) {
        const evict = Array.from(this.management.keys()).find((id: string): boolean => this.management.get(id)?.settled === true);
        if (evict) this.management.delete(evict); else throw new Error('CHAT_OPERATION_LIMIT');
      } this.management.set(operationId, prepared);
    }
    if (prepared.room !== room || prepared.suffix !== suffix || prepared.actor !== actor) throw new Error('CHAT_OPERATION_CHANGED');
    let result: Object;
    try {
      result = await this.api.manage(room, prepared.suffix, prepared.method, prepared.body, prepared.actor);
    } catch (error) {
      if (type !== 'leave' || !input['transferToActorId'] || prepared.body['transferOwnerTo'] !== undefined ||
        (error instanceof ChatHttpError && error.status >= 400 && error.status < 500)) throw error as Error;
      if (!this.current(g) || nav !== this.navigation) throw new Error('OWNER_CHANGED');
      result = await this.api.manage(room, prepared.suffix, prepared.method, prepared.body, prepared.actor);
    }
    prepared.settled = true;
    const leaving = type === 'leave' || type === 'dissolve';
    if (!this.current(g) || (!leaving && nav !== this.navigation)) throw new Error('OWNER_CHANGED');
    if (type === 'leave') {
      if (this.page?.snapshot.room.id === room) { this.page = null; this.navigation++; this.notify(); }
    }
    else if (type === 'dissolve') {
      const listState = (result as Record<string, Object>)?.['listState'] as ChatListState | undefined;
      if (listState?.conversationId === room) {
        try { this.mergeListState(listState); } catch (_error) {}
      }
      if (this.listStates.get(room)?.hidden !== true && this.capability('conversationListStateVersion')) {
        await this.setHidden(room, true, operationId + ':hide').catch((): void => {});
      }
      if (!this.current(g)) return result;
      if (this.listStates.get(room)?.hidden !== true) {
        this.rooms = this.rooms.filter((row: ChatRoom): boolean => row.id !== room);
        if (this.page?.snapshot.room.id === room) { this.page = null; this.navigation++; }
      }
      this.notify();
    }
    else if (type === 'lockTopic' || type === 'renameTopic' || type === 'deleteMessage' || input['slowmodeSeconds'] !== undefined || input['topicPostSlowmodeSeconds'] !== undefined) {
      await this.refresh();
    } else await this.refresh().catch((): void => {});
    return result;
  }
  async revokeInvite(shares: ChatInviteShares, link: string, operationId: string): Promise<void> {
    const page=this.page,me=this.me; if(!page||!me) throw new Error('CHAT_NOT_READY');
    const g=this.generation,nav=this.navigation,room=page.snapshot.room.id,ref=parseChatInviteReference(link);
    if (ref.address) throw new Error('INVALID_INPUT');
    const token=ref.token || await shares.resolve(ref.shareId);
    if(!this.current(g)||nav!==this.navigation) throw new Error('OWNER_CHANGED');
    const snapshot=await this.api.snapshot(room);
    if(!this.current(g)||nav!==this.navigation) throw new Error('OWNER_CHANGED');
    const manager=chatManager(snapshot,me.actor.id), self=snapshot.members.find((m:ChatMember):boolean=>m.id===me.actor.id&&m.state==='joined');
    if((!manager&&!self)||snapshot.room.archived||snapshot.room.dissolved_at) throw new Error('ROLE_REQUIRED');
    await this.api.revokeInvite(room,token,manager?.id??self?.id??'',operationId);
    if(!this.current(g)||nav!==this.navigation) throw new Error('OWNER_CHANGED');
    // Chat Server revocation is authoritative. Public share-page cleanup cannot undo it.
    if(ref.shareId&&shares.revoked) await shares.revoked(ref.shareId).catch(():void=>{});
    if(!this.current(g)||nav!==this.navigation) throw new Error('OWNER_CHANGED');
    this.invitations.forEach((value:ChatPreparedInvitation,id:string):void=>{if(value.token===token)this.invitations.delete(id);});
  }
  groupPublicAddress(): string {
    const snapshot = this.page?.snapshot;
    if (!snapshot || !this.me || this.page?.verified === false) return '';
    const room = snapshot.room;
    if (room.kind !== 'group' || room.archived || room.dissolved_at || !room.public_address) return '';
    if (!snapshot.members.some((member: ChatMember): boolean => member.id === this.me?.actor.id && member.state === 'joined')) return '';
    return room.public_address;
  }
  async inviteLink(shares: ChatInviteShares, operationId: string): Promise<string> {
    const page = this.page; if (!page) throw new Error('CHAT_NOT_READY');
    const g = this.generation, room = page.snapshot.room.id;
    const address = this.groupPublicAddress();
    if (address) return shares.publicLink(address);
    let invitation = this.invitations.get(operationId);
    if (!invitation) {
      const input: Record<string, Object> = {};
      const result = await this.manage('invite', input, operationId) as Record<string, Object>;
      if (!this.current(g)) throw new Error('OWNER_CHANGED');
      const token = result['token']; if (typeof token !== 'string' || !/^[A-Za-z0-9_-]{43}$/.test(token)) throw new Error('INVALID_CHAT_RESPONSE');
      const actor = this.management.get(operationId)?.actor; if (!actor) throw new Error('INVALID_CHAT_IDENTITY');
      invitation = { token, actor }; this.invitations.set(operationId, invitation);
    }
    const link = await shares.create(room, invitation.token, invitation.actor);
    if (!this.current(g)) throw new Error('OWNER_CHANGED'); return link;
  }
  async receive(batch: ChatDeltaBatch, subscribedAfter: string): Promise<void> {
    const page = this.page, history = this.history; if (!page) return;
    if (this.topicsVisible && batch.changes.some((delta: ChatDelta): boolean => delta.type === 'execution.changed')) {
      this.refreshActivity(page.snapshot.room.id);
    }
    if (!history) { await this.refresh(); return; }
    const g = this.generation, nav = this.navigation, room = page.snapshot.room.id;
    await history.receive(room, batch, subscribedAfter);
    if (!this.current(g) || nav !== this.navigation) return;
    if (this.topicsVisible) {
      for (const message of history.messages(room)) this.noteLatestReply(message);
    }
    if (!await this.republish(history, room, g, nav)) return;
    this.settle(); this.scheduleMembers(history, room);
    const self = this.me?.actor.id ?? '';
    if (batch.changes.some((delta: ChatDelta): boolean => !!delta.data?.message && isUnreadGroupMentionForSelf(delta.data.message, self))) {
      this.syncUnreadMentions();
    }
  }
  unreadTopics(): ChatMessage[] {
    const reads = this.page?.snapshot.reads ?? [];
    const self = this.me?.actor.id;
    return this.topicRoots.filter((root: ChatMessage): boolean => {
      if (!this.topicRelevant(root)) return false;
      const latest = this.latestReplies.get(root.id);
      const read = reads.find((row: ChatRead): boolean => row.thread_key === root.id);
      return !!latest && !latest.deleted && latest.authorId !== self && !read?.muted &&
        compareChatSequence(latest.seq, read?.read_seq ?? '0') > 0;
    });
  }

  topicRelevant(root: ChatMessage): boolean {
    const self = this.me?.actor.id ?? '';
    const latest = this.latestReplies.get(root.id);
    return root.authorId === self || root.mentions?.includes(self) === true || latest?.authorId === self ||
      latest?.mentions?.includes(self) === true || this.page?.snapshot.reads?.some((row: ChatRead): boolean =>
        row.thread_key === root.id && row.following === true) === true;
  }

  topicText(root: ChatMessage, running: string): string {
    const latest = this.latestReplies.get(root.id);
    const parts: string[] = [];
    const snapshot = this.page?.snapshot;
    const author = (message: ChatMessage): string => snapshot ?
      chatDisplayName(snapshot, message.authorId, message.author.name) : message.author.name;
    const activity = this.topicActivity.get(root.id);
    if (activity) parts.push(activity + ' · ' + running);
    if (latest && !latest.deleted && chatMessageText(latest)) parts.push(author(latest) + ': ' + chatMessageText(latest).slice(0, 100));
    parts.push(author(root) + ': ' + (chatTopicTitle(root) || chatMessageText(root).slice(0, 100)));
    return parts.join(' · ');
  }
  private noteLatestReply(message: ChatMessage): void {
    const thread = message.threadRootId;
    if (!thread) return;
    const latest = this.latestReplies.get(thread);
    if (latest && (compareChatSequence(message.seq, latest.seq) < 0
      || (message.id === latest.id && (message.revision ?? 0) < (latest.revision ?? 0)))) return;
    if (message.deleted) {
      if (latest?.id === message.id) this.latestReplies.delete(thread);
    } else this.latestReplies.set(thread, message);
  }
  private refreshActivity(room: string): void {
    if (!this.capability('groupSingleSpeaker')) return;
    const revision = this.topicRevision;
    this.activityRevision++;
    if (this.loadingActivityFor === revision) return;
    this.loadingActivityFor = revision;
    void this.loadActivity(room, revision);
  }
  private async loadActivity(room: string, revision: number): Promise<void> {
    while (revision === this.topicRevision) {
      const observed = this.activityRevision;
      try {
        const rows = await this.api.executions(room);
        if (revision !== this.topicRevision) return;
        if (observed !== this.activityRevision) continue;
        const page = this.page;
        if (!page || page.snapshot.room.id !== room) return;
        const sources = new Map<string, ChatMessage>();
        for (const message of this.cachedMessages().concat(page.messages)) sources.set(message.id, message);
        const next = new Map<string, string>();
        for (const row of rows) {
          const key = executionTopic(row, page.snapshot.room, sources.get(row.source_message_id));
          const bot = page.snapshot.members.find((member: ChatMember): boolean => member.id === row.bot_id);
          if (key && bot) next.set(key, bot.name);
        }
        this.topicActivity = next;
        this.activityError = '';
      } catch (error) {
        if (revision !== this.topicRevision) return;
        if (observed !== this.activityRevision) continue;
        this.activityError = chatError(error as Error);
      }
      this.loadingActivityFor = -1;
      this.notify();
      return;
    }
  }
  async stopTopic(operation: string, active: () => boolean): Promise<void> {
    const page = this.page, self = this.me?.actor.id;
    if (!page?.threadRootId || !self || page.verified === false || !this.capability('groupSingleSpeaker')) throw new Error('UNSUPPORTED_OPERATION');
    const room = page.snapshot.room.id, nav = this.navigation, g = this.generation;
    const valid = (): boolean => {
      const current = this.page;
      if (!active() || !this.current(g) || nav !== this.navigation || this.me?.actor.id !== self
        || !current || current.snapshot.room.id !== room || current.threadRootId !== page.threadRootId
        || current.verified === false || !this.capability('groupSingleSpeaker')) return false;
      this.assertSend(current.snapshot);
      return true;
    };
    if (!valid()) return;
    const snapshot = await this.api.snapshot(room);
    if (!valid() || snapshot.room.id !== room) return;
    this.assertSend(snapshot);
    const rows = await this.api.executions(room);
    if (!valid()) return;
    const sources = new Map<string, ChatMessage>();
    for (const message of this.cachedMessages().concat(page.messages, snapshot.messages)) sources.set(message.id, message);
    const races = new Map<string, ChatHttpError>();
    let foreign = false;
    let unresolved: ChatHttpError | null = null;
    const seen = new Set<string>();
    for (const row of rows) {
      if (row.plan_id || !['queued', 'running', 'needs_input'].includes(row.status) || seen.has(row.id)) continue;
      const bot = snapshot.members.find((m: ChatMember): boolean => m.id === row.bot_id && m.kind === 'bot' && m.state === 'joined');
      if (!bot || (bot.assistant === true ? row.requester_id !== self : bot.ownerActorId !== self)) {
        if (executionTopic(row, snapshot.room, sources.get(row.source_message_id)) === page.threadRootId) foreign = true;
        continue;
      }
      if (!Number.isSafeInteger(row.epoch) || row.epoch < 0 || row.epoch >= Number.MAX_SAFE_INTEGER) continue;
      let source = sources.get(row.source_message_id);
      if (row.target_thread_root_id === undefined && row.threadRootId === undefined && !source) {
        if (!validChatId(row.source_message_id)) continue;
        try { source = await this.api.message(room, row.source_message_id); }
        catch (error) {
          if (!valid()) return;
          if (!(error instanceof ChatHttpError)) throw error as Error;
          if (error.status === 403 || error.status === 404) continue;
          if (error.status < 500) throw error;
          unresolved = error;
          continue;
        }
        if (!valid()) return;
        sources.set(source.id, source);
      }
      if (executionTopic(row, snapshot.room, source) !== page.threadRootId) continue;
      seen.add(row.id);
      try {
        await this.api.stopExecution(room, row.id, row.status === 'queued' ? row.epoch + 1 : row.epoch, operation);
      } catch (error) {
        if (!(error instanceof ChatHttpError) || ![403, 404, 409].includes(error.status)) throw error as Error;
        races.set(row.id, error);
      }
      if (!valid()) return;
    }
    if (races.size) {
      const latest = await this.api.executions(room);
      if (!valid()) return;
      for (const id of races.keys()) {
        if (!latest.some((row: ChatExecution): boolean => row.id === id && ['succeeded', 'failed', 'cancelled', 'stopping'].includes(row.status))) throw races.get(id) as ChatHttpError;
      }
    }
    if (unresolved) throw unresolved;
    if (!seen.size) throw new Error(foreign ? 'ROLE_REQUIRED' : 'NOTHING_TO_STOP');
    if (this.topicsVisible) this.refreshActivity(room);
  }
  async loadTopics(more: boolean = false): Promise<void> {
    const page = this.page; if (!page || page.snapshot.room.kind !== 'group') return;
    const g = this.generation, nav = this.navigation, room = page.snapshot.room.id;
    this.topicsVisible = true;
    const revision = ++this.topicRevision;
    if (this.capability('groupThreadIndex')) {
      const result = await this.api.topics(room, more ? this.topicBefore : '');
      if (!this.current(g) || nav !== this.navigation || revision !== this.topicRevision) return;
      const entries = more ? this.topicRoots.slice() : [];
      if (!more) this.latestReplies.clear();
      for (const row of result.threads) {
        const root = row.root;
        if (!root || root.deleted || root.threadRootId || entries.some((item: ChatMessage): boolean => item.id === root.id)) continue;
        root.replyCount = row.replyCount; entries.push(root);
        if (row.latestReply?.threadRootId === root.id) this.noteLatestReply(row.latestReply);
      }
      this.topicRoots = entries; this.topicBefore = result.hasMore ? result.nextBefore ?? '' : ''; this.notify();
      this.refreshActivity(room);
      return;
    }
    const rows = await this.api.allMessages(room, more ? this.topicBefore : '');
    if (!this.current(g) || nav !== this.navigation) return;
    const known = mergeChatMessages(more ? this.topicRoots : [], this.cachedMessages().concat(rows));
    const rootIds = new Set<string>(); known.forEach((m: ChatMessage): void => { if (m.threadRootId) rootIds.add(m.threadRootId); if (m.replyCount) rootIds.add(m.id); });
    const roots = known.filter((m: ChatMessage): boolean => rootIds.has(m.id) && !m.threadRootId && !m.deleted);
    const missing = Array.from(rootIds).filter((id: string): boolean => !roots.some((m: ChatMessage): boolean => m.id === id)).slice(0, 40);
    for (let i = 0; i < missing.length; i += 4) {
      const found = await Promise.all(missing.slice(i, i + 4).map(async (id: string): Promise<ChatMessage | null> => {
        try { return await this.api.message(room, id); }
        catch (error) {
          if (error instanceof ChatHttpError && (error.status === 403 || error.status === 404)) return null;
          throw error as Error;
        }
      }));
      if (!this.current(g) || nav !== this.navigation) return;
      found.forEach((m: ChatMessage | null): void => { if (m && !m.deleted && !m.threadRootId) roots.push(m); });
    }
    if (revision !== this.topicRevision) return;
    if (!more) this.latestReplies.clear();
    for (const message of known) this.noteLatestReply(message);
    this.topicRoots = mergeChatMessages([], roots).reverse(); this.topicBefore = rows.length === 100 ? rows[rows.length - 1].seq : ''; this.notify();
    this.refreshActivity(room);
  }
  async loadMentions(before: string = ''): Promise<void> {
    const page = this.page; if (!page) return;
    if (!this.capability('personalMask')) throw new Error('UNSUPPORTED_OPERATION');
    const g = this.generation, nav = this.navigation;
    const history = this.capability('personalMentionHistory');
    const room = page.snapshot.room.id;
    const unreadPage = this.api.mentions(room, before, false, history);
    const pages = await Promise.all([unreadPage, history ? this.api.mentions(room, before, true) : unreadPage]);
    const unread = pages[0], result = pages[1];
    if (!this.current(g) || nav !== this.navigation) return;
    if (!before) this.unreadMentions.clear();
    for (const message of unread.messages) this.unreadMentions.add(message.id);
    this.mentionMessages = mergeChatMessages(before ? this.mentionMessages : [], result.messages).reverse(); this.notify();
  }
  async attachmentSource(room: string, id: string): Promise<ChatMedia> {
    return await this.api.media(room, id);
  }
  async imageSource(room: string, id: string): Promise<string> {
    const media = await this.attachmentSource(room, id);
    if (!media.type.startsWith('image/')) throw new Error('ATTACHMENT_UNAVAILABLE');
    return media.url;
  }

  private syncUnreadMentions(): void {
    const page = this.page;
    if (!page || page.snapshot.room.kind !== 'group' || !this.capability('personalMask')) return;
    const room = page.snapshot.room.id, g = this.generation, nav = this.navigation;
    void this.coalesce(`mentions:${room}:${nav}`, async (): Promise<void> => {
      const unread = await this.api.mentions(room, '', false, this.capability('personalMentionHistory'));
      if (!this.current(g) || nav !== this.navigation) return;
      this.unreadMentions = new Set(unread.messages.map((message: ChatMessage): string => message.id));
      this.mentionMessages = mergeChatMessages(this.mentionMessages, unread.messages).reverse();
      this.notify();
    }).catch((): void => {});
  }

  unreadMentionCount(): number { return this.unreadMentions.size; }
  async markLoadedMentionsRead(operationId: string): Promise<void> {
    const page = this.page, nav = this.navigation, ids = Array.from(this.unreadMentions);
    if (!page || !ids.length || !this.capability('personalMask')) return;
    await this.api.readMentions(page.snapshot.room.id, ids, operationId);
    if (nav !== this.navigation) return;
    for (const id of ids) this.unreadMentions.delete(id);
    this.notify();
  }

  mentionUnread(id: string): boolean { return this.unreadMentions.has(id); }
  async markMentionRead(id: string): Promise<void> {
    const page = this.page;
    if (!page || !this.mentionUnread(id) || !this.capability('personalMask')
      || !page.messages.some((m: ChatMessage): boolean => m.id === id && !m.deleted)) return;
    const nav = this.navigation;
    await this.api.readMention(page.snapshot.room.id, id);
    if (nav !== this.navigation) return;
    this.unreadMentions.delete(id);
    this.notify();
  }
  async locate(message: ChatMessage, active: () => boolean = (): boolean => true): Promise<string> {
    const room = this.page?.snapshot.room.id;
    if (!room || !active()) return '';
    const nav = this.navigation, unread = this.mentionUnread(message.id);
    let fresh: ChatMessage;
    try { fresh = await this.api.message(room, message.id); }
    catch (error) {
      if (error instanceof ChatHttpError && error.status === 404) throw new Error('MESSAGE_UNAVAILABLE');
      throw error as Error;
    }
    if (!active() || nav !== this.navigation) return '';
    if (fresh.deleted || fresh.id !== message.id || (fresh.threadRootId ?? '') !== (message.threadRootId ?? '')) {
      throw new Error('MESSAGE_UNAVAILABLE');
    }
    const thread = fresh.threadRootId ?? '';
    if (this.page?.threadRootId !== thread) {
      await this.open(room, thread);
      if (this.navigation !== nav + 1) return '';
    }
    if (!this.page || this.page.snapshot.room.id !== room || this.page.threadRootId !== thread) return '';
    if (Date.parse(fresh.createdAt) <= this.companionClearTime) throw new Error('MESSAGE_UNAVAILABLE');
    this.page.messages = mergeChatMessages(this.page.messages, [fresh]);
    if (unread) this.unreadMentions.add(message.id);
    this.locatedTail = this.page.messages[this.page.messages.length - 1].seq;
    this.notify();
    return fresh.id;
  }
  threadReplySamples(): ChatMessage[] {
    return mergeChatMessages(this.cachedMessages(), Array.from(this.latestReplies.values()))
      .filter((message: ChatMessage): boolean => !!message.threadRootId);
  }

  cachedMessages(): ChatMessage[] { return this.page && this.history ? this.history.messages(this.page.snapshot.room.id) : this.page?.snapshot.messages ?? []; }
  capability(key: string): boolean { return this.me?.capabilities?.[key] === 1; }
  private assertSend(snapshot: ChatSnapshot): void {
    if (snapshot.room.kind === 'direct') throw new Error('COMPANION_READ_ONLY');
    if (snapshot.room.archived || snapshot.room.dissolved_at) throw new Error('GROUP_CLOSED');
    if (!snapshot.members.some((m: ChatMember): boolean => m.id === this.me?.actor.id && m.state === 'joined')) throw new Error('ROLE_REQUIRED');
  }
  private persist(): Promise<void> {
    const snapshot = JSON.parse(JSON.stringify(this.pending)) as ChatPending[];
    const next = this.writeTail.catch((): void => {}).then((): Promise<void> => this.storage.write(this.owner, snapshot));
    this.writeTail = next; return next;
  }
  private coalesce(key: string, run: () => Promise<void>): Promise<void> {
    const old = this.reads.get(key); if (old) return old;
    const task = run().finally((): void => { if (this.reads.get(key) === task) this.reads.delete(key); });
    this.reads.set(key, task); return task;
  }
}
