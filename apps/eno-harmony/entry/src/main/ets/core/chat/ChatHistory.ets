import { ChatServerApi } from './ChatServerApi';
import { ChatReaction, ChatMember, ChatSnapshot, ChatMessage, ChatRoomPage, ChatHttpError, chatCursor, compareChatSequence, mergeChatMessages, putChatMessage,
  validateChatMessage, ChatDelta, ChatDeltaBatch } from './ChatModels';

const CHAT_HISTORY_LIMIT = 4 * 1024 * 1024;
const CHAT_HISTORY_PAGES = 40;
const CHAT_PAGE_SIZE = 100;
const CHAT_VERIFIED_MS = 30000;
const CHAT_WRITE_DELAY_MS = 2000;
const CHAT_ID_LENGTH = 40;

export interface ChatCachedPage { thread: string; before: string; ids: string[] }
export interface ChatHistoryState {
  version: number; generation: string; snapshot: ChatSnapshot; cursor: string;
  messages: ChatMessage[]; pages: ChatCachedPage[]; metadataDirty: boolean; membersDirty: boolean; stale: string[];
}
export interface ChatHistoryStorage {
  read(owner: string, room: string): Promise<ChatHistoryState | null>;
  write(owner: string, room: string, state: ChatHistoryState | null): Promise<void>;
}
/** Port of maker-shared/chatHistory's durable cursor, bounded catch-up and reset semantics. */
export class ChatHistory {
  private owner: string;
  private api: ChatServerApi;
  private disk: ChatHistoryStorage;
  private current: () => boolean;
  private newId: () => string;
  private now: () => number;
  private reader: () => string = (): string => '';
  private states: Map<string, ChatHistoryState> = new Map();
  private chains: Map<string, Promise<void>> = new Map();
  private revised: Map<string, Map<string, ChatMessage>> = new Map();
  private stale: Map<string, Set<string>> = new Map();
  private verifiedAt: Map<string, number> = new Map();
  private lengths: WeakMap<Object, number> = new WeakMap();
  private unsaved: Map<string, ChatHistoryState> = new Map();
  private writeTimer: number = -1;
  private writing: Promise<void> = Promise.resolve();
  private removals: number = 0;
  private closed: boolean = false;
  constructor(owner: string, api: ChatServerApi, disk: ChatHistoryStorage, current: () => boolean, newId: () => string,
    now: () => number = Date.now) {
    this.owner = owner; this.api = api; this.disk = disk; this.current = current; this.newId = newId; this.now = now;
  }
  setReader(reader: () => string): void { this.reader = reader; }
  private check(): void { if (this.closed || !this.current()) throw new Error('OWNER_CHANGED'); }
  private hydrateReactions(snapshot: ChatSnapshot, cached?: ChatMessage[]): void {
    if (!Array.isArray(snapshot.reactions)) return;
    const groups = new Map<string, ChatReaction[]>();
    for (const row of snapshot.reactions) {
      if (!row || typeof row.message_id !== 'string' || typeof row.emoji !== 'string'
        || !Number.isFinite(row.count) || row.count <= 0) continue;
      const entries = groups.get(row.message_id) ?? [];
      entries.push({ emoji: row.emoji, count: row.count, me: !!row.me });
      groups.set(row.message_id, entries);
    }
    const rows = new Map<string, ChatMessage>();
    cached?.forEach((row: ChatMessage): void => { rows.set(row.id, row); });
    for (const message of snapshot.messages) {
      const current = rows.get(message.id);
      message.reactions = current?.reactions ?? groups.get(message.id) ?? [];
      if (current) current.reactions = message.reactions;
    }
  }

  private async restore(room: string): Promise<ChatHistoryState | null> {
    const held = this.states.get(room) ?? this.unsaved.get(room);
    if (held) return held;
    const removals = this.removals;
    const state = await this.disk.read(this.owner, room); this.check();
    const raced = this.states.get(room);
    if (raced || !state || removals !== this.removals) return raced ?? null;
    this.hydrateReactions(state.snapshot, state.messages);
    this.states.set(room, state); this.stale.set(room, new Set(state.stale));
    return state;
  }
  private stage(state: ChatHistoryState): ChatHistoryState {
    const source = state.snapshot;
    const snapshot: ChatSnapshot = { room: source.room, members: source.members, messages: source.messages, cursor: source.cursor,
      reactions: source.reactions, reads: source.reads, assistantComputers: source.assistantComputers };
    return { version: state.version, generation: state.generation, snapshot, cursor: state.cursor, messages: state.messages,
      pages: state.pages.map((p: ChatCachedPage): ChatCachedPage => ({ thread: p.thread, before: p.before, ids: p.ids })),
      metadataDirty: state.metadataDirty, membersDirty: state.membersDirty, stale: state.stale };
  }
  private commit(room: string, state: ChatHistoryState): void {
    this.check();
    while (state.pages.length > CHAT_HISTORY_PAGES) this.dropOldestPage(state);
    this.retainPaged(state);
    while (state.pages.length && this.size(state) > CHAT_HISTORY_LIMIT) { this.dropOldestPage(state); this.retainPaged(state); }
    this.states.delete(room); this.states.set(room, state); this.unsaved.set(room, state);
    if (this.writeTimer < 0) this.writeTimer = setTimeout((): void => { void this.flush(); }, CHAT_WRITE_DELAY_MS);
    let held = 0; this.states.forEach((s: ChatHistoryState): void => { held += s.messages.length; });
    for (const entry of this.states.entries()) {
      if (held <= 4000) break;
      if (entry[0] !== room && !this.chains.has(entry[0])) { held -= entry[1].messages.length; this.states.delete(entry[0]); }
    }
  }
  flush(): Promise<void> {
    clearTimeout(this.writeTimer); this.writeTimer = -1;
    const writes: Promise<void>[] = [this.writing];
    this.unsaved.forEach((state: ChatHistoryState, room: string): void => {
      if (this.size(state) > CHAT_HISTORY_LIMIT) return;
      const stale = this.stale.get(room);
      state.stale = state.messages.map((m: ChatMessage): string => m.id).filter((id: string): boolean => stale?.has(id) === true);
      writes.push(this.disk.write(this.owner, room, state).catch((): void => {}));
    });
    this.unsaved.clear();
    this.writing = Promise.all(writes).then((): void => {});
    return this.writing;
  }
  private length(value: Object): number {
    const known = this.lengths.get(value);
    if (known !== undefined) return known;
    const length = JSON.stringify(value).length; this.lengths.set(value, length); return length;
  }
  private size(state: ChatHistoryState): number {
    let size = this.length(state.snapshot.members) + this.length(state.snapshot.room);
    if (state.snapshot.reads) size += JSON.stringify(state.snapshot.reads).length;
    for (const message of state.messages.concat(state.snapshot.messages)) size += this.length(message) + 1;
    for (const page of state.pages) size += (page.ids.length + 2) * CHAT_ID_LENGTH;
    return size;
  }
  private dropOldestPage(state: ChatHistoryState): void {
    let oldest = 0;
    state.pages.forEach((p: ChatCachedPage, index: number): void => {
      const before = state.pages[oldest].before;
      if (p.before && (!before || compareChatSequence(p.before, before) < 0)) oldest = index;
    });
    state.pages.splice(oldest, 1);
  }
  private retainPaged(state: ChatHistoryState): void {
    const ids = new Set(state.snapshot.messages.map((m: ChatMessage): string => m.id));
    state.pages.forEach((p: ChatCachedPage): void => {
      if (p.thread) ids.add(p.thread);
      p.ids.forEach((id: string): void => { ids.add(id); });
    });
    state.messages = state.messages.filter((m: ChatMessage): boolean => ids.has(m.id));
    state.snapshot.cursor = state.cursor;
  }
  private async bootstrap(room: string): Promise<ChatHistoryState> {
    const snapshot = await this.api.snapshot(room); this.check(); this.hydrateReactions(snapshot); this.revised.delete(room); this.stale.set(room, new Set());
    const state: ChatHistoryState = { version: 1, generation: this.newId(), snapshot, cursor: snapshot.cursor,
      messages: snapshot.messages.slice(), pages: [], metadataDirty: false, membersDirty: false, stale: [] };
    this.verifiedAt.set(room, this.now()); this.commit(room, state); return state;
  }
  private async ensure(room: string): Promise<ChatHistoryState> {
    let state = await this.restore(room); if (!state) return this.bootstrap(room);
    try {
      for (let n = 0; n < 20; n++) {
        const batch = await this.api.changes(room, state.cursor); this.check();
        if (batch.hasMore && batch.cursor === state.cursor) throw new Error('CHAT_SYNC_STALLED');
        const next = this.stage(state);
        if (!this.apply(room, next, batch)) return this.bootstrap(room);
        if (next.cursor !== state.cursor) this.commit(room, next);
        state = next;
        if (!batch.hasMore) return this.verify(room, state);
      }
      return this.bootstrap(room);
    } catch (e) {
      if (e instanceof ChatHttpError && ['RESET_REQUIRED', 'CURSOR_AHEAD'].includes(e.code)) return this.bootstrap(room);
      if (e instanceof ChatHttpError && (e.status === 403 || e.status === 404)) await this.clear(room);
      throw e instanceof Error ? e : new Error('CHAT_SYNC_FAILED');
    }
  }
  private async verify(room: string, state: ChatHistoryState): Promise<ChatHistoryState> {
    const snapshot = await this.api.snapshot(room); this.check(); this.hydrateReactions(snapshot);
    if (state.membersDirty && !this.readerUnchanged(state, snapshot)) return this.bootstrap(room);
    const next = this.stage(state);
    next.messages = mergeChatMessages(next.messages, snapshot.messages); next.snapshot = snapshot;
    next.metadataDirty = false; next.membersDirty = false;
    this.verifiedAt.set(room, this.now()); this.commit(room, next); return next;
  }
  private membershipChanged(batch: ChatDeltaBatch): boolean {
    return batch.changes.some((c: ChatDelta): boolean => c.type === 'membership.changed');
  }
  private readerRecord(snapshot: ChatSnapshot): ChatMember | undefined {
    const id = this.reader();
    return snapshot.members.find((m: ChatMember): boolean => m.id === id);
  }
  private onlyPeersChanged(room: string, state: ChatHistoryState, batch: ChatDeltaBatch): boolean {
    return this.readerRecord(state.snapshot)?.state === 'joined' && batch.changes.every((c: ChatDelta): boolean =>
      c.type !== 'membership.changed' || (!!c.entityId && c.entityId !== room && c.entityId !== this.reader()));
  }
  private readerUnchanged(state: ChatHistoryState, fresh: ChatSnapshot): boolean {
    return compareChatSequence(fresh.cursor, state.cursor) >= 0 &&
      JSON.stringify(this.readerRecord(fresh)) === JSON.stringify(this.readerRecord(state.snapshot));
  }
  private apply(room: string, state: ChatHistoryState, batch: ChatDeltaBatch): boolean {
    chatCursor(batch.cursor); if (!Array.isArray(batch.changes)) throw new Error('INVALID_CHAT_DELTA');
    if (compareChatSequence(batch.cursor, state.cursor) <= 0) return true;
    if (this.membershipChanged(batch) && !this.onlyPeersChanged(room, state, batch)) return false;
    const rows = new Map<string, ChatMessage>(), changed: ChatMessage[] = [], added: ChatMessage[] = [];
    state.messages.forEach((m: ChatMessage): void => { rows.set(m.id, m); });
    for (const change of batch.changes) {
      if (!/^(message\.|reaction\.|pin\.)/.test(change.type)) {
        if (change.type === 'membership.changed') state.membersDirty = true;
        else if (!['execution.changed', 'plan.changed', 'work.available'].includes(change.type)) state.metadataDirty = true;
        continue;
      }
      const delta = change.data?.message; if (!delta) return false;
      if (change.type === 'reaction.changed') { this.markStale(room, delta.id); continue; }
      const created = change.type === 'message.created' || change.type === 'message.system.created';
      const previous = rows.get(delta.id);
      let message: ChatMessage;
      if (previous) {
        if ((delta.revision ?? 0) < (previous.revision ?? 0)) continue;
        const merged = JSON.parse(JSON.stringify(previous)) as ChatMessage;
        merged.revision = delta.revision ?? previous.revision; merged.seq = delta.seq ?? previous.seq;
        if (delta.locked !== undefined) merged.locked = delta.locked;
        if (delta.deleted !== undefined) merged.deleted = delta.deleted;
        if (delta.content !== undefined) merged.content = delta.content;
        if (delta.reactions !== undefined) merged.reactions = delta.reactions;
        if (delta.replyCount !== undefined) merged.replyCount = delta.replyCount;
        message = validateChatMessage(merged);
      } else {
        try { message = validateChatMessage(delta); }
        catch (_) {
          if (created) return false;
          this.markStale(room, delta.id); continue;
        }
      }
      putChatMessage(rows, message); changed.push(message);
      if (created) added.push(message); else this.noteRevision(room, message);
      if (message.threadRootId && (created || change.type === 'message.deleted')) this.markStale(room, message.threadRootId);
    }
    if (changed.length) {
      state.messages = mergeChatMessages([], Array.from(rows.values()));
      state.snapshot.messages = mergeChatMessages(state.snapshot.messages, changed).slice(-CHAT_PAGE_SIZE);
    }
    if (added.length) this.extendLatest(state, added);
    state.cursor = batch.cursor; return true;
  }
  private extendLatest(state: ChatHistoryState, added: ChatMessage[]): void {
    state.pages.filter((p: ChatCachedPage): boolean => !p.before).forEach((p: ChatCachedPage): void => {
      const ids = new Set(p.ids);
      added.forEach((m: ChatMessage): void => { if ((m.threadRootId ?? '') === p.thread) ids.add(m.id); });
      if (ids.size === p.ids.length) return;
      const latest = state.messages.filter((m: ChatMessage): boolean => ids.has(m.id)).reverse();
      const extra = latest.length - CHAT_PAGE_SIZE;
      if (extra > 0) {
        const dropped = latest.slice(CHAT_PAGE_SIZE).map((m: ChatMessage): string => m.id);
        if (!state.pages.some((other: ChatCachedPage): boolean => other !== p && other.thread === p.thread
          && dropped.every((id: string): boolean => other.ids.includes(id)))) {
          state.pages.push({ thread: p.thread, before: latest[extra - 1].seq, ids: latest.slice(extra).map((m: ChatMessage): string => m.id) });
        }
      }
      p.ids = latest.slice(0, CHAT_PAGE_SIZE).map((m: ChatMessage): string => m.id);
    });
  }
  reaches(room: string, thread: string, seq: string): boolean {
    const state = this.states.get(room);
    const pages = state?.pages.filter((p: ChatCachedPage): boolean => p.thread === thread && p.ids.length > 0) ?? [];
    const latest = pages.find((p: ChatCachedPage): boolean => !p.before);
    if (!state || !latest) return false;
    const seqs = new Map<string, string>(); state.messages.forEach((m: ChatMessage): void => { seqs.set(m.id, m.seq); });
    const oldest = (p: ChatCachedPage): string => p.ids.map((id: string): string => seqs.get(id) ?? p.before)
      .reduce((a: string, b: string): string => compareChatSequence(b, a) < 0 ? b : a);
    let edge = oldest(latest);
    while (compareChatSequence(seq, edge) < 0) {
      const next = pages.filter((p: ChatCachedPage): boolean => !!p.before && compareChatSequence(p.before, edge) >= 0)
        .map(oldest).find((value: string): boolean => compareChatSequence(value, edge) < 0);
      if (next === undefined) return false;
      edge = next;
    }
    return true;
  }
  private markStale(room: string, id: string): void {
    const ids = this.stale.get(room) ?? new Set<string>();
    ids.add(id); this.stale.set(room, ids);
  }
  private noteRevision(room: string, message: ChatMessage): void {
    const rows = this.revised.get(room) ?? new Map<string, ChatMessage>();
    rows.set(message.id, message); this.revised.set(room, rows);
  }
  async refreshAggregates(room: string, shown: ChatMessage[]): Promise<boolean> {
    let changed = false;
    await this.serial(room, async (): Promise<void> => {
      const state = await this.restore(room), stale = this.stale.get(room);
      const wanted = shown.filter((m: ChatMessage): boolean => stale?.has(m.id) === true);
      if (!state || !stale || !wanted.length) return;
      const fresh: ChatMessage[] = [];
      for (const thread of new Set(wanted.map((m: ChatMessage): string => m.threadRootId ?? ''))) {
        let rest = mergeChatMessages([], wanted.filter((m: ChatMessage): boolean => (m.threadRootId ?? '') === thread)).reverse();
        while (rest.length) {
          const rows = await this.api.messages(room, thread, incrementSequence(rest[0].seq), rest.length > 1 ? CHAT_PAGE_SIZE : 1); this.check();
          const found = new Set(rows.map((m: ChatMessage): string => m.id));
          const last = rows.length ? rows[rows.length - 1].seq : '0';
          const missing = rest.filter((m: ChatMessage): boolean => !found.has(m.id));
          if (missing.length === rest.length || missing.some((m: ChatMessage): boolean => compareChatSequence(m.seq, last) >= 0)) {
            await this.bootstrap(room); changed = true; return;
          }
          rows.forEach((m: ChatMessage): void => { fresh.push(m); });
          rest = missing;
        }
      }
      const next = this.stage(state), requested = new Set(wanted.map((m: ChatMessage): string => m.id));
      next.messages = mergeChatMessages(next.messages, fresh);
      fresh.forEach((m: ChatMessage): void => { stale.delete(m.id); if (requested.has(m.id)) this.noteRevision(room, m); });
      this.commit(room, next); changed = true;
    });
    return changed;
  }
  async page(room: string, thread: string, before: string = '', sync: boolean = false, recent: boolean = false): Promise<ChatRoomPage> {
    let result: ChatRoomPage | null = null;
    await this.serial(room, async (): Promise<void> => {
      const state = sync && !(recent && this.verifiedRecently(room)) ? await this.ensure(room)
        : await this.restore(room) ?? await this.bootstrap(room);
      let next: ChatHistoryState | null = null;
      if (thread && !state.messages.some((m: ChatMessage): boolean => m.id === thread)) {
        const root = await this.api.message(room, thread); this.check();
        next = this.stage(state); next.messages = mergeChatMessages(next.messages, [root]);
      }
      let ids = this.pageIds(state, thread, before);
      if (!ids) {
        const rows = await this.api.messages(room, thread, before); this.check();
        next = next ?? this.stage(state);
        next.messages = mergeChatMessages(next.messages, rows); ids = rows.map((m: ChatMessage): string => m.id);
        next.pages.push({ thread, before, ids }); ids.forEach((id: string): void => { this.stale.get(room)?.delete(id); });
      }
      const held = next?.messages ?? state.messages;
      if (next) this.commit(room, next);
      result = this.view(next ?? state, held, thread, ids, true);
    });
    if (!result) throw new Error('CHAT_NOT_READY'); return result as ChatRoomPage;
  }
  private pageIds(state: ChatHistoryState, thread: string, before: string): string[] | undefined {
    return state.pages.find((p: ChatCachedPage): boolean => p.thread === thread && p.before === before)?.ids;
  }
  private view(state: ChatHistoryState, held: ChatMessage[], thread: string, ids: string[], verified: boolean): ChatRoomPage {
    const shown = new Set(ids);
    const messages = mergeChatMessages([], held.filter((m: ChatMessage): boolean => shown.has(m.id)));
    return { snapshot: state.snapshot, messages, threadRootId: thread,
      before: ids.length >= CHAT_PAGE_SIZE && messages.length ? messages[0].seq : null, verified, historyGeneration: state.generation };
  }
  private verifiedRecently(room: string): boolean {
    const state = this.states.get(room), at = this.verifiedAt.get(room);
    return !!state && at !== undefined && !state.metadataDirty && this.now() - at < CHAT_VERIFIED_MS;
  }
  async receive(room: string, batch: ChatDeltaBatch, subscribedAfter: string): Promise<void> {
    await this.serial(room, async (): Promise<void> => {
      const state = await this.restore(room);
      if (!state || compareChatSequence(subscribedAfter, state.cursor) > 0) { await this.ensure(room); return; }
      const next = this.stage(state);
      if (!this.apply(room, next, batch)) { await this.bootstrap(room); return; }
      if (next.metadataDirty) await this.verify(room, next); else this.commit(room, next);
    });
  }
  membersDelay(room: string): number {
    if (!this.states.get(room)?.membersDirty) return -1;
    return Math.max(0, (this.verifiedAt.get(room) ?? 0) + CHAT_VERIFIED_MS - this.now());
  }
  async verifyMembers(room: string): Promise<void> {
    await this.serial(room, async (): Promise<void> => {
      const state = await this.restore(room);
      if (state?.membersDirty) await this.verify(room, state);
    });
  }
  async cached(room: string, thread: string): Promise<ChatRoomPage | null> {
    const state = await this.restore(room), ids = state ? this.pageIds(state, thread, '') : undefined;
    return state && ids?.length ? this.view(state, state.messages, thread, ids, false) : null;
  }
  /** Caller may display SAME-OWNER cached history as unverified only after a transport error. */
  async offline(room: string, thread: string): Promise<ChatRoomPage | null> {
    const state = await this.restore(room); if (!state) return null;
    const pages = state.pages.filter((p: ChatCachedPage): boolean => p.thread === thread);
    const ids = new Set<string>(); pages.forEach((p: ChatCachedPage): void => { p.ids.forEach((id: string): void => { ids.add(id); }); });
    return { snapshot: state.snapshot, messages: mergeChatMessages([], state.messages.filter((m: ChatMessage): boolean => ids.has(m.id))),
      threadRootId: thread, before: null, verified: false, historyGeneration: state.generation };
  }
  messages(room: string): ChatMessage[] { return this.states.get(room)?.messages.slice() ?? []; }
  revisions(room: string): ChatMessage[] { return Array.from(this.revised.get(room)?.values() ?? []); }
  metadataStale(room: string): boolean { const state = this.states.get(room); return state?.metadataDirty === true || state?.membersDirty === true; }
  cursor(room: string): string { return this.states.get(room)?.cursor ?? '0'; }
  async clear(room: string): Promise<void> {
    this.removals++; this.states.delete(room); this.unsaved.delete(room); this.revised.delete(room); this.stale.delete(room); this.verifiedAt.delete(room);
    await this.disk.write(this.owner, room, null); this.check();
  }
  async shutdown(): Promise<void> {
    this.closed = true;
    await Promise.all(Array.from(this.chains.values()).map((p: Promise<void>): Promise<void> => p.catch((): void => {})));
    await this.flush(); this.states.clear(); this.revised.clear(); this.stale.clear();
  }
  private serial(room: string, run: () => Promise<void>): Promise<void> {
    const task = (this.chains.get(room) ?? Promise.resolve()).catch((): void => {}).then(async (): Promise<void> => { this.check(); await run(); });
    this.chains.set(room, task);
    task.finally((): void => { if (this.chains.get(room) === task) this.chains.delete(room); }).catch((): void => {}); return task;
  }
}

function incrementSequence(value: string): string {
  const digits = chatCursor(value).split(''); let carry = 1;
  for (let i = digits.length - 1; i >= 0 && carry; i--) { const n = Number(digits[i]) + carry; digits[i] = String(n % 10); carry = n > 9 ? 1 : 0; }
  return carry ? `1${digits.join('')}` : digits.join('');
}
