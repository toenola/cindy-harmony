import { chatSendActivity } from '../main/ets/core/chat/ChatSendActivity';
import { externalChatInvite } from '../main/ets/core/chat/ChatInviteLink';
import { ChatHomeAccountIdentity, captureChatHomeAccount } from '../main/ets/core/chat/ChatHomeAccount';
import { ChatDraftBook, ChatDraftText, emptyChatDraft, consumeChatDraftText } from '../main/ets/core/chat/ChatDraftHandoff';
import { ChatHostThumbnailQueue, ChatHostAttachment } from '../main/ets/core/chat/ChatHostMedia';
import { ChatResourceStore, ChatHostPersistence, ChatHostPending } from '../main/ets/core/chat/ChatResourceStore';
import { ChatHostDirectory } from '../main/ets/core/chat/ChatHostDirectory';
import { ChatResourceAdapter, ChatResourceRef, ChatResourceAction, ChatResource, ChatResourceBlock } from '../main/ets/core/chat/ChatResourceAdapter';
import { createOfficialChatInviteShares, ChatInviteServiceScope } from '../main/ets/core/chat/ChatInviteShares';
import { ChatCloudAuth, ChatCloudHttp, createAuthenticatedCloudRequest } from '../main/ets/core/chat/ChatAuthenticatedRequest';
import { ChatSubscription, ChatSubscriptionClock } from '../main/ets/core/chat/ChatSubscription';
import { HttpMethod, HttpResponseData } from '../main/ets/network/HarmonyHttp';
import { WsAdapter, WsCallbacks, WsMessage } from '../main/ets/network/WsAdapter';
import { ChatHistory, ChatHistoryState, ChatHistoryStorage } from '../main/ets/core/chat/ChatHistory';
import { ChatInvitationStore, ChatInviteShares, ChatInvitationPreview, parseChatInviteReference } from '../main/ets/core/chat/ChatInvitationStore';
import { describe, expect, it } from '@ohos/hypium';
import { ChatStore } from '../main/ets/core/chat/ChatStore';
import { homeGroups } from '../main/ets/core/chat/HomeGroupRows';
import { ChatServerApi } from '../main/ets/core/chat/ChatServerApi';
import { chatContinuesAuthor, chatInsertMention, chatMentionQuery, groupReplyDirection, groupReplyDrag,
  groupImageRatio, latestThreadResponders } from '../main/ets/core/chat/ChatTimelinePresentation';
import { ChatTimelineRows } from '../main/ets/components/chat/ChatTimelineRows';
import { quickGroupReactions } from '../main/ets/core/chat/ChatRecentReactions';
import { ChatActor, ChatDelta, ChatMe, ChatHttpError, ChatDeltaBatch, ChatPending, ChatOutboxStorage, ChatSnapshot, ChatMessage, ChatSendBody, compareChatSequence } from '../main/ets/core/chat/ChatModels';

// Unit tier. Exercise the production Store/API boundary, no timers, disk or sockets.
// Rule basis: bot-group-chat.md §2 unread / §10 Chat Server; credentials-and-local-storage account isolation.
// Runtime budget: no real I/O or waits; execution timing awaits lead-owned serial Hvigor.
// Gaps: account-disposal late responses, exact-body unknown receipt retry, large read cursors,
// and role changes between presentation and mutation. Minimal fixture: one room and one actor.
const ROOM = '00000000-0000-4000-8000-000000000001';
const SELF = '00000000-0000-4000-8000-000000000002';
const MESSAGE = '00000000-0000-4000-8000-000000000003';
class ChatTestHomeIdentity implements ChatHomeAccountIdentity {
  value:string='old-account'; version:number=1; logged:boolean=true;
  account():string{return this.value;} epoch():number{return this.version;} signedIn():boolean{return this.logged;}
}
class ChatTestHostDisk implements ChatHostPersistence {
  async read(_owner: string, _device: string, _group: string): Promise<ChatHostPending[]> { return []; }
  async write(_owner: string, _device: string, _group: string, _rows: ChatHostPending[]): Promise<void> {}
}
class ChatFailingHostDisk extends ChatTestHostDisk {
  writes: number = 0; failAt: number = 0;
  beforeWrite: (count: number) => void = (_count: number): void => {};
  async write(_owner: string, _device: string, _group: string, _rows: ChatHostPending[]): Promise<void> {
    this.writes++; this.beforeWrite(this.writes); if (this.writes === this.failAt) throw new Error('DISK_WRITE_FAILED');
  }
}
interface ChatTestMediaCall { device: string; reference: string; thumbnail: boolean }
interface ChatHttpCall { url: string; method: string; body: string; headers: Record<string,string>; privateEndpoint: boolean; timeout: number }
class ChatServiceAuth implements ChatCloudAuth {
  refreshes: number=0;
  async getAccessToken(): Promise<string|null> { return 'old-token'; }
  async forceRefreshToken(): Promise<string|null> { this.refreshes++; return 'fresh-token'; }
}
class ChatServiceHttp implements ChatCloudHttp {
  calls: ChatHttpCall[]=[]; responses: HttpResponseData[]=[];
  beforeResponse: () => void=(): void => {};
  async requestJson(address: string, method: HttpMethod, headers: Record<string,string>, body?: string, timeout?: number, privateEndpoint?: boolean): Promise<HttpResponseData> {
    this.calls.push({url:address,method,headers:JSON.parse(JSON.stringify(headers)) as Record<string,string>,body:body??'',privateEndpoint:privateEndpoint??false,timeout:timeout??0});
    this.beforeResponse(); const result=this.responses.shift(); if(!result) throw new Error('UNEXPECTED_HTTP'); return result;
  }
}
class ChatTestClock implements ChatSubscriptionClock {
  id: number=0; repeats: Map<number,()=>void>=new Map(); onceTasks: Map<number,()=>void>=new Map();
  once(run:()=>void,_ms:number):number { const id=++this.id; this.onceTasks.set(id,run); return id; }
  repeat(run:()=>void,ms:number):number { expect(ms).assertEqual(30000); const id=++this.id; this.repeats.set(id,run); return id; }
  cancelOnce(id:number):void {this.onceTasks.delete(id);}
  cancelRepeat(id:number):void {this.repeats.delete(id);}
  tick():void {this.repeats.forEach((run:()=>void):void=>run());}
}
class ChatTestFrame implements WsMessage {
  private frame: string;
  constructor(frame:string){this.frame=frame;}
  toString():string{return this.frame;}
}
class ChatTestSocket implements WsAdapter {
  callbacks: WsCallbacks=new WsCallbacks(); sent:Record<string,Object>[]=[];
  setCallbacks(callbacks:WsCallbacks):void {this.callbacks=callbacks;}
  connect(_address:string,_headers:Record<string,string>):void {this.callbacks.onOpen();}
  send(frame:string):boolean {this.sent.push(JSON.parse(frame) as Record<string,Object>);return true;}
  close(_code?:number,_reason?:string):void {}
  terminate():void {}
  receive(frame:Record<string,Object>):void {this.callbacks.onMessage(new ChatTestFrame(JSON.stringify(frame)));}
}
async function chatMicrotasks():Promise<void>{for(let i=0;i<80;i++)await Promise.resolve();}
class ChatMemoryStorage implements ChatOutboxStorage {
  rows: ChatPending[] = [];
  async read(_owner: string): Promise<ChatPending[]> { return this.rows; }
  async write(_owner: string, rows: ChatPending[]): Promise<void> { this.rows = JSON.parse(JSON.stringify(rows)) as ChatPending[]; }
}
class ChatFailingOutbox extends ChatMemoryStorage {
  writes: number = 0; failAt: number = 0;
  async write(owner: string, rows: ChatPending[]): Promise<void> {
    this.writes++; if (this.writes === this.failAt) throw new Error('DISK_WRITE_FAILED'); await super.write(owner, rows);
  }
}
function hostSendFixture(disk: ChatHostPersistence, send: (input: Record<string, Object>) => Promise<Object | undefined>): ChatResourceStore {
  const data: Record<string, Object> = {}; data['messages'] = []; data['supportsAttachments'] = true;
  const ref: ChatResourceRef = { collectionId: 'bot-groups', kind: 'bot-group', id: ROOM };
  const block: ChatResourceBlock = { primitive: 'bot-group-chat', data }, action: ChatResourceAction = { id: 'send' };
  const resource: ChatResource = { ref, blocks: [block], actions: [action] };
  const adapter = new ChatResourceAdapter(async (_device: string, channel: string, args: Object[]): Promise<Object | undefined> => {
    if (channel.endsWith(':get')) return resource;
    const request = args[0] as Record<string, Object>; return send(request['input'] as Record<string, Object>);
  }, 'actual-host');
  return new ChatResourceStore('account', ROOM, adapter, disk);
}
function cloudSendFixture(disk: ChatOutboxStorage, send: (body: Object | undefined) => Promise<Object>): ChatStore {
  return new ChatStore('account', new ChatServerApi(async (path: string, method: string, body?: Object): Promise<Object> => {
    if (path === '/v1/me') return identity(); if (path === '/v1/actors') return [];
    if (path.endsWith('/snapshot')) return snapshot();
    if (method === 'POST' && path.endsWith('/messages')) return send(body); return [];
  }), disk);
}
class ChatDeferredOutbox implements ChatOutboxStorage {
  started: Promise<void>;
  private onStart: () => void = (): void => {};
  finish: () => void = (): void => {};
  constructor() { this.started = new Promise<void>((resolve) => { this.onStart = resolve; }); }
  async read(_owner: string): Promise<ChatPending[]> { return []; }
  write(_owner: string, _rows: ChatPending[]): Promise<void> {
    this.onStart(); return new Promise<void>((resolve) => { this.finish = resolve; });
  }
}
class FailingChatHistory extends ChatHistory { async shutdown(): Promise<void> { throw new Error('HISTORY_SHUTDOWN_FAILED'); } }
class ChatMemoryHistory implements ChatHistoryStorage {
  states: Map<string, ChatHistoryState> = new Map(); fail: boolean = false; writes: number = 0;
  largest(): number { return Math.max(...Array.from(this.states.values()).map((value: ChatHistoryState): number => JSON.stringify(value).length)); }
  async read(owner: string, room: string): Promise<ChatHistoryState | null> { return this.states.get(`${owner}:${room}`) ?? null; }
  async write(owner: string, room: string, state: ChatHistoryState | null): Promise<void> {
    if (this.fail) throw new Error('DISK_FULL');
    this.writes++;
    if (!state) this.states.delete(`${owner}:${room}`); else this.states.set(`${owner}:${room}`, JSON.parse(JSON.stringify(state)) as ChatHistoryState);
  }
}
function chatMessageRevision(row: ChatMessage): string { return ':' + String(row.revision ?? 0); }
class ChatRowListener implements DataChangeListener {
  private seen: string[];
  constructor(seen: string[]) { this.seen = seen; }
  onDataReloaded(): void { this.seen.push('reload'); }
  onDataAdded(index: number): void { this.onDataAdd(index); }
  onDataAdd(index: number): void { this.seen.push('add ' + index); }
  onDataMoved(from: number, to: number): void { this.onDataMove(from, to); }
  onDataMove(from: number, to: number): void { this.seen.push('move ' + from + ' ' + to); }
  onDataDeleted(index: number): void { this.onDataDelete(index); }
  onDataDelete(index: number): void { this.seen.push('delete ' + index); }
  onDataChanged(index: number): void { this.onDataChange(index); }
  onDataChange(index: number): void { this.seen.push('change ' + index); }
  onDatasetChange(_operations: DataOperation[]): void { this.seen.push('dataset'); }
}
class ChatHistoryServer {
  disk: ChatMemoryHistory = new ChatMemoryHistory(); now: number = 0; requests: string[] = []; hold: Promise<void> | null = null; broken: string = '';
  cursor: string = '350'; member: number = 1; state: string = 'joined'; peers: string = 'joined';
  batches: ChatDeltaBatch[] = []; pages: number = 0; snapshots: number = 0; failing: number = 0; generations: number = 0;
  private rows: ChatMessage[] = [350, 250, 150].map((newest: number): ChatMessage[] => historyRows(newest))
    .reduce((all: ChatMessage[], part: ChatMessage[]): ChatMessage[] => all.concat(part), []);
  deepen(newest: number, text: string): void {
    this.rows = []; this.cursor = String(newest);
    for (let seq = newest; seq > 0; seq -= 100) this.rows = this.rows.concat(historyRows(seq));
    this.rows.forEach((row: ChatMessage): void => { row.content = [{ type: 'text', text }]; });
  }
  revise(seq: number, type: string): ChatDeltaBatch {
    const row = JSON.parse(JSON.stringify(this.rows.find((item: ChatMessage): boolean => item.seq === String(seq)))) as ChatMessage;
    row.revision = 2; row.deleted = type === 'message.deleted'; row.content = [{ type: 'text', text: 'edited' }];
    this.cursor = String(Number(this.cursor) + 1);
    return { cursor: this.cursor, changes: [{ type, entityId: row.id, data: { message: row } }] };
  }
  react(seq: number, count: number): ChatDelta {
    const row = this.rows.find((item: ChatMessage): boolean => item.seq === String(seq))!;
    row.reactions = [{ emoji: '👍', count, me: false }];
    const bare = message(); bare.id = row.id; bare.seq = row.seq;
    return { type: 'reaction.changed', entityId: row.id, data: { message: bare } };
  }
  busyNight(changes: number, roots: number[]): void {
    const all: ChatDelta[] = [];
    for (let i = 0; i < changes; i++) {
      if (i % 3 === 0) all.push(this.react(roots[i % roots.length], i));
      else if (i % 3 === 1) all.push(this.reply(historyRows(roots[i % roots.length])[0].id, 1000 + i).changes[0]);
      else all.push({ type: 'membership.changed', entityId: MESSAGE });
    }
    this.batches = [];
    for (let i = 0; i < all.length; i += 100) this.batches.push({ cursor: String(2000 + i), changes: all.slice(i, i + 100) });
    this.cursor = this.batches[this.batches.length - 1].cursor;
  }
  thread: string = '';
  add(row: ChatMessage): void { row.threadRootId = this.thread || null; this.rows.unshift(row); }
  replyTo(thread: string): void {
    this.thread = thread; if (!thread) return;
    this.rows.forEach((row: ChatMessage): void => { row.threadRootId = thread; });
    const root = message(); root.id = thread; root.seq = '10'; this.rows.push(root);
  }
  said(from: number, to: number = from): ChatDeltaBatch[] {
    const batches: ChatDeltaBatch[] = [];
    for (let seq = from; seq <= to; seq++) {
      const row = historyRows(seq)[0]; this.add(row); this.cursor = String(seq);
      const change: ChatDelta = { type: 'message.created', entityId: row.id, data: { message: row } };
      if ((seq - from) % 100 === 0) batches.push({ cursor: this.cursor, changes: [change] });
      else { batches[batches.length - 1].cursor = this.cursor; batches[batches.length - 1].changes.push(change); }
    }
    return batches;
  }
  reply(root: string, seq: number): ChatDeltaBatch {
    const row = historyRows(seq)[0]; row.threadRootId = root; this.rows.unshift(row); this.cursor = String(seq);
    this.rows.forEach((item: ChatMessage): void => { if (item.id === root) item.replyCount = (item.replyCount ?? 0) + 1; });
    return { cursor: this.cursor, changes: [{ type: 'message.created', entityId: row.id, data: { message: row } }] };
  }
  async respond(path: string): Promise<Object> {
    this.requests.push(path);
    if (this.hold) await this.hold;
    if (this.broken && path.includes(this.broken)) throw new Error('NETWORK_TIMEOUT');
    if (path.endsWith('/snapshot')) {
      this.snapshots++;
      if (this.failing > 0) { this.failing--; throw new ChatHttpError(500); }
      const value = snapshot(); value.cursor = this.cursor; value.messages = this.rows.slice(0, 100).map((row: ChatMessage): ChatMessage => {
        const bare = JSON.parse(JSON.stringify(row)) as ChatMessage; bare.reactions = undefined; bare.replyCount = undefined; return bare;
      });
      value.members[0].accessRevision = this.member; value.members[0].state = this.state;
      value.members.push({ id: MESSAGE, kind: 'human', name: 'peer', state: this.peers, ownerActorId: MESSAGE, role: 'member' });
      return value;
    }
    if (path.includes('/changes?')) {
      const after = path.split('after=')[1].split('&')[0];
      const next = this.batches.filter((batch: ChatDeltaBatch): boolean => compareChatSequence(batch.cursor, after) > 0);
      const empty: ChatDeltaBatch = { cursor: after, changes: [] };
      if (!next.length) return empty;
      const batch: ChatDeltaBatch = { cursor: next[0].cursor, changes: next[0].changes, hasMore: next.length > 1 };
      return batch;
    }
    if (!path.includes('/messages?')) {
      const known = this.rows.find((row: ChatMessage): boolean => path.endsWith('/messages/' + row.id));
      if (!known) { const root = message(); root.seq = '10'; return root; }
      const single = JSON.parse(JSON.stringify(known)) as ChatMessage; single.replyCount = undefined;
      return single;
    }
    const limit = Number(path.split('limit=')[1].split('&')[0]);
    if (limit === 100) this.pages++;
    const thread = path.includes('threadRootId=') ? path.split('threadRootId=')[1].split('&')[0] : '';
    const before = path.includes('before=') ? path.split('before=')[1] : '9999';
    return this.rows.filter((row: ChatMessage): boolean => (row.threadRootId ?? '') === thread && compareChatSequence(row.seq, before) < 0).slice(0, limit);
  }
  async open(older: number = 2): Promise<ChatStore> {
    const api = new ChatServerApi((path: string, _method: string): Promise<Object> => this.respond(path));
    const store = new ChatStore('account', api, new ChatMemoryStorage());
    store.me = identity();
    store.attachHistory(new ChatHistory('account', api, this.disk, (): boolean => true, (): string => String(++this.generations), (): number => this.now));
    await store.open(ROOM, this.thread);
    for (let page = 0; page < older; page++) await store.loadOlder();
    return store;
  }
  membership(entity: string): ChatDeltaBatch {
    const joined = historyRows(351)[0], said = historyRows(352)[0]; joined.origin = 'system';
    this.add(joined); this.add(said); this.cursor = '353';
    return { cursor: '353', changes: [{ type: 'membership.changed', entityId: entity },
      { type: 'message.system.created', entityId: joined.id, data: { message: joined } },
      { type: 'message.created', entityId: said.id, data: { message: said } }] };
  }
}
class TestInviteShares implements ChatInviteShares {
  publicLink(address: string): string { return 'https://share.example/g/' + address; }
  async resolve(_id: string): Promise<string> { return 'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA'; }
  async create(_group: string, _token: string, _actor: string): Promise<string> { return ''; }
}
class FailingShareCleanup extends TestInviteShares { async revoked(_shareId:string):Promise<void>{throw new Error('SHARE_PAGE_UNAVAILABLE');} }
function invitePreview(): ChatInvitationPreview { return { groupId: ROOM, name: 'group', inviterName: 'friend', joined: false }; }
function identity(): ChatMe { return { actor: { id: SELF, kind: 'human', externalId: '', name: 'self' } }; }
function snapshot(role: string = 'owner'): ChatSnapshot {
  return { room: { id: ROOM, name: 'group', kind: 'group', archived: false, revision: 1, created_at: '', updated_at: '' },
    members: [{ id: SELF, kind: 'human', name: 'self', state: 'joined', ownerActorId: SELF, role }],
    messages: [], cursor: '0', reads: [{ thread_key: 'main', read_seq: '0' }] };
}
function message(): ChatMessage {
  return { id: MESSAGE, seq: '90071992547409930001', authorId: SELF, author: { name: 'self', kind: 'human' },
    createdAt: '', deleted: false, threadRootId: null, content: [{ type: 'text', text: 'hello' }] };
}
function historyRows(newest: number): ChatMessage[] {
  const rows: ChatMessage[] = [];
  for (let seq = newest; seq > newest - 100; seq--) {
    const row = message();
    row.id = `00000000-0000-4000-8000-${String(seq + 1000).padStart(12, '0')}`; row.seq = String(seq);
    rows.push(row);
  }
  return rows;
}
function whenChatChanges(store: ChatStore, ready: () => boolean): Promise<void> {
  if (ready()) return Promise.resolve();
  return new Promise<void>((resolve) => {
    const off = store.onChanged((): void => {
      if (ready()) { off(); resolve(); }
    });
  });
}
export default function chatStoreTests(): void {
  describe('ChatStore', () => {
    it('sharesOneMemberRequestForConcurrentReactionTabs', 0, async () => {
      let requests = 0;
      const api = new ChatServerApi(async (path: string): Promise<Object> => {
        if (path.endsWith('/members')) {
          requests++;
          return snapshot().members;
        }
        const row: Record<string, string> = { 'actor_id': SELF };
        return [row];
      });
      const first = api.reactors(ROOM, MESSAGE, '👍', [], () => true);
      const second = api.reactors(ROOM, MESSAGE, '❤️', [], () => true);
      expect((await first)[0].id).assertEqual(SELF);
      expect((await second)[0].id).assertEqual(SELF);
      expect(requests).assertEqual(1);
    });

    it('loadsDistinctReactorsAndOnlyFetchesMissingMembersWhileOpen', 0, async () => {
      const paths: string[] = [];
      const api = new ChatServerApi(async (path: string): Promise<Object> => {
        paths.push(path);
        if (path.endsWith('/members')) return snapshot().members;
        const row: Record<string, string> = { 'actor_id': SELF };
        return [row, row];
      });
      const rows = await api.reactors(ROOM, MESSAGE, '👍', snapshot().members, () => true);
      expect(rows.length).assertEqual(1);
      expect(rows[0].name).assertEqual('self');
      expect(paths[0]).assertEqual(`/v1/conversations/${ROOM}/messages/${MESSAGE}/reactions?emoji=%F0%9F%91%8D&limit=100`);
      expect(paths.length).assertEqual(1);
      await api.reactors(ROOM, MESSAGE, '👍', [], () => false);
      expect(paths.length).assertEqual(2);
      await api.reactors(ROOM, MESSAGE, '👍', [], () => true);
      expect(paths[3]).assertEqual(`/v1/conversations/${ROOM}/members`);
    });

    it('a locked root outside the latest snapshot stays with the cached reply page', 0, async () => {
      const root = message();
      root.locked = true;
      let reads = 0;
      const api = new ChatServerApi(async (path: string): Promise<Object> => {
        if (path.endsWith('/snapshot')) return snapshot();
        if (path.endsWith('/messages/' + MESSAGE)) { reads++; return root; }
        return [];
      });
      const disk = new ChatMemoryHistory();
      const history = new ChatHistory('owner', api, disk, () => true, () => 'generation');
      const page = await history.page(ROOM, MESSAGE);
      expect(page.messages.length).assertEqual(0);
      expect(history.messages(ROOM)[0].locked).assertTrue();
      await history.page(ROOM, MESSAGE);
      expect(reads).assertEqual(1);
      await history.shutdown();
    });
    it('topic cooldown separates new posts from replies and exempts managers', 0, () => {
      const store = cloudSendFixture(new ChatMemoryStorage(), async (): Promise<Object> => message());
      store.me = identity();
      store.me.capabilities = { 'groupSlowmode': 1, 'groupTopicLock': 1 };
      const room = snapshot('member');
      room.room.chat_mode = 'topic';
      room.room.topic_post_slowmode_seconds = 300;
      room.room.slowmode_seconds = 10;
      const root = message();
      root.createdAt = new Date().toISOString();
      room.messages = [root];
      store.page = { snapshot: room, messages: [root], before: null, threadRootId: '' };
      expect(store.interval()).assertEqual(300);
      expect(store.cooldownDeadline() > Date.now()).assertTrue();
      expect(store.canLock(root)).assertFalse();
      store.page.threadRootId = MESSAGE;
      expect(store.interval()).assertEqual(10);
      expect(store.cooldownDeadline() <= Date.now()).assertTrue();
      room.members[0].role = 'admin';
      expect(store.interval()).assertEqual(0);
      expect(store.canLock(root)).assertTrue();
      root.locked = true;
      expect(store.threadRoot()?.locked).assertTrue();
      store.dispose();
    });
    it('host send holds background activity only through its pending write and receipt', 0, async () => {
      let release: () => void = (): void => {};
      const wait = new Promise<void>((resolve) => { release = resolve; });
      const store = hostSendFixture(new ChatTestHostDisk(), async (): Promise<Object> => { await wait; return true; });
      await store.refresh();
      const work = store.send('message', [], 'send-id');
      expect(chatSendActivity.pending()).assertTrue();
      release();
      await work;
      expect(chatSendActivity.pending()).assertFalse();
      await store.shutdown();
    });
    it('keeps_latest_topic_reply_while_execution_changes_to_terminal_state', 0, async () => {
      const root = message(), latest = message(); latest.id = SELF; latest.threadRootId = root.id;
      latest.content = [{ type: 'text', text: 'latest' }];
      let status = 'running';
      const api = new ChatServerApi(async (path: string, method: string): Promise<Object> => {
        if (path.endsWith('/snapshot')) return snapshot();
        if (path.includes('/threads?')) return JSON.parse('{"threads":[{"root":' + JSON.stringify(root)
          + ',"latestReply":' + JSON.stringify(latest) + ',"replyCount":1}],"hasMore":false}') as Object;
        if (path.endsWith('/executions')) return JSON.parse('[{"bot_id":"' + SELF + '","status":"' + status
          + '","target_thread_root_id":"' + MESSAGE + '"}]') as Object;
        return [];
      });
      const store = new ChatStore('account', api, new ChatMemoryStorage()); store.me = identity();
      store.me.capabilities = { 'groupThreadIndex': 1, 'groupSingleSpeaker': 1 };
      await store.open(ROOM); await store.loadTopics();
      await whenChatChanges(store, (): boolean => store.topicText(root, 'running').includes('running'));
      expect(store.topicText(store.topicRoots[0], 'running').includes('running')).assertTrue();
      status = 'failed'; await store.receive({ cursor: '2', changes: [{ type: 'execution.changed' }] }, '1');
      await whenChatChanges(store, (): boolean => !store.topicText(root, 'running').includes('running'));
      expect(store.topicText(root, 'running').includes('running')).assertFalse();
      expect(store.topicText(root, 'running').includes('latest')).assertTrue();
    });
    it('keeps_topic_activity_and_delivers_messages_while_status_is_pending_or_failed', 0, async () => {
      const root = message(); let phase = 0;
      const running = JSON.parse('[{"bot_id":"' + SELF + '","status":"running","target_thread_root_id":"' + MESSAGE + '"}]') as Object;
      let rejectRead: (error: Error) => void = (): void => {};
      let resolveLate: (rows: Object) => void = (): void => {};
      const api = new ChatServerApi(async (path: string): Promise<Object> => {
        if (path.endsWith('/snapshot')) return snapshot();
        if (path.includes('/threads?')) return JSON.parse('{"threads":[{"root":' + JSON.stringify(root) + ',"replyCount":1}]}') as Object;
        if (path.endsWith('/executions')) {
          if (phase === 0) return running;
          return new Promise<Object>((resolve, reject) => { resolveLate = resolve; rejectRead = reject; });
        }
        return phase ? [root] : [];
      });
      const store = new ChatStore('account', api, new ChatMemoryStorage()); store.me = identity();
      store.me.capabilities = { 'groupThreadIndex': 1, 'groupSingleSpeaker': 1 };
      await store.open(ROOM); await store.loadTopics();
      const active = (): boolean => store.topicText(root, 'running').includes('running');
      await whenChatChanges(store, active);
      phase = 1;
      await store.receive({ cursor: '2', changes: [{ type: 'execution.changed' }, { type: 'message.created' }] }, '1');
      expect(store.page?.messages[0].id).assertEqual(MESSAGE); expect(active()).assertTrue();
      rejectRead(new Error('HTTP_503'));
      await whenChatChanges(store, (): boolean => store.activityError === 'HTTP_503');
      expect(active()).assertTrue();
      await store.receive({ cursor: '3', changes: [{ type: 'execution.changed' }] }, '2');
      await store.open(ROOM, SELF);
      resolveLate(running);
      await store.refresh();
      expect(active()).assertFalse(); expect(store.activityError).assertEqual('');
    });
    it('locates_the_result_message_in_its_thread_without_using_the_source_card_id', 0, async () => {
      const result = message(); result.threadRootId = SELF;
      const paths: string[] = [];
      const api = new ChatServerApi(async (path: string): Promise<Object> => {
        paths.push(path);
        if (path.endsWith('/snapshot')) return snapshot();
        if (path.endsWith('/messages/' + MESSAGE)) return result;
        if (path.includes('/mentions?')) return { 'messages': [result], 'hasMore': false } as Record<string, Object>;
        return [];
      });
      const store = new ChatStore('account', api, new ChatMemoryStorage()); store.me = identity();
      store.me.capabilities = { 'personalMask': 1 };
      await store.open(ROOM); await store.loadMentions();
      expect(await store.locate(store.mentionMessages[0])).assertEqual(MESSAGE);
      expect(store.page?.threadRootId).assertEqual(SELF); expect(store.page?.messages[0].id).assertEqual(MESSAGE);
      expect(paths.some((path: string): boolean => path.includes('scope=') || path.endsWith('/read'))).assertFalse();
      await store.markMentionRead(MESSAGE);
      expect(paths[paths.length - 1].endsWith('/mentions/read')).assertTrue();
    });
    it('reads_only_the_selected_personal_mention_without_advancing_room_cursor', 0, async () => {
      const first = message(), second = message(); second.id = SELF; second.seq = '20';
      const writes: string[] = [];
      const api = new ChatServerApi(async (path: string, method: string, body?: Object): Promise<Object> => {
        if (method === 'POST') { writes.push(path + JSON.stringify(body)); return body ?? true; }
        if (path.endsWith('/snapshot')) return snapshot();
        if (path.includes('/mentions?')) return { 'messages': [first, second], 'hasMore': false } as Record<string, Object>;
        if (path.endsWith('/messages/' + MESSAGE)) return first;
        return [];
      });
      const store = new ChatStore('account', api, new ChatMemoryStorage()); store.me = identity();
      store.me.capabilities = { 'personalMask': 1, 'personalMentionHistory': 1 };
      await store.open(ROOM); await store.loadMentions();
      await store.locate(first, (): boolean => false); expect(writes.length).assertEqual(0);
      expect(await store.locate(first)).assertEqual(MESSAGE);
      expect(writes.length).assertEqual(0);
      await store.markMentionRead(MESSAGE); expect(writes.length).assertEqual(1);
      expect(writes[0].includes('/mentions/read')).assertTrue(); expect(writes[0].includes(SELF)).assertFalse();
      expect(store.mentionUnread(SELF)).assertTrue(); expect(store.mentionUnread(MESSAGE)).assertFalse();
      await store.markRead([MESSAGE], true, true); expect(writes.length).assertEqual(1);
      const tail = message(); tail.id = ROOM; tail.seq = '90071992547409930002'; store.page?.messages.push(tail);
      await store.markRead([ROOM], true, true); expect(writes.length).assertEqual(2);
      expect(store.mentionUnread(SELF)).assertTrue();
    });
    it('batches unread personal mentions without marking the group timeline read', 0, async () => {
      const first = message(), second = message(); second.id = SELF; second.seq = '20';
      const writes: string[] = [];
      const api = new ChatServerApi(async (path: string, method: string, body?: Object): Promise<Object> => {
        if (method === 'POST') { writes.push(path + JSON.stringify(body)); return true; }
        if (path.endsWith('/snapshot')) return snapshot();
        if (path.includes('/mentions?')) return { 'messages': [first, second], 'hasMore': false } as Record<string, Object>;
        return [];
      });
      const store = new ChatStore('account', api, new ChatMemoryStorage()); store.me = identity();
      store.me.capabilities = { 'personalMask': 1 };
      await store.open(ROOM); await store.loadMentions();
      expect(store.unreadMentionCount()).assertEqual(2);
      await store.markLoadedMentionsRead('mark-all');
      expect(writes.length).assertEqual(1);
      expect(writes[0].includes('/mentions/read')).assertTrue();
      expect(writes[0].includes(MESSAGE) && writes[0].includes(SELF)).assertTrue();
      expect(store.unreadMentionCount()).assertEqual(0);
    });
    it('splits author groups at midnight and at the iOS grouping window', 0, () => {
      const at = new Date(2026, 11, 20, 12, 0).getTime();
      const midnight = new Date(2026, 11, 21).getTime();
      expect(chatContinuesAuthor('a', 'a', at, at + 299_999)).assertTrue();
      expect(chatContinuesAuthor('a', 'a', at, at + 300_000)).assertFalse();
      expect(chatContinuesAuthor('a', 'b', at, at)).assertFalse();
      expect(chatContinuesAuthor('a', 'a', midnight - 1, midnight)).assertFalse();
    });
    it('keeps diagonal scrolls and rightward drawer motion outside reply gestures', 0, () => {
      expect(groupReplyDirection(-9, 0, 10)).assertFalse();
      expect(groupReplyDirection(-55, 45, 10)).assertFalse();
      expect(groupReplyDirection(80, 0, 10)).assertFalse();
      expect(groupReplyDirection(-52, 12, 10)).assertTrue();
      expect(groupReplyDrag(-51, 52, 80)).assertEqual(51);
      expect(groupReplyDrag(-52, 52, 80)).assertEqual(52);
      expect(groupReplyDrag(-400, 52, 80)).assertEqual(80);
    });
    it('uses the three latest distinct thread respondents in display order', 0, () => {
      expect(latestThreadResponders([{ id: 'a', name: 'A' }, { id: 'b', name: 'B' }, { id: 'a', name: 'A' },
        { id: 'c', name: 'C' }, { id: 'd', name: 'D' }]).map((row): string => row.id).join(',')).assertEqual('c,b,a');
    });
    it('keeps the natural portrait and landscape ratio with a placeholder for unknown dimensions', 0, () => {
      expect(groupImageRatio(900, 450)).assertEqual(2);
      expect(groupImageRatio(450, 900)).assertEqual(0.5);
      expect(groupImageRatio(0, 0)).assertEqual(1);
    });
    it('puts recent reactions first and fills the six slots from iOS defaults without duplicates', 0, () => {
      expect(quickGroupReactions(['🚀', '👍', '🚀']).join(',')).assertEqual('🚀,👍,❤️,😂,🎉,👀');
    });
    it('replaces an active mention prefix while preserving typed text and ignoring emails', 0, () => {
      expect(chatMentionQuery('你好 @小')).assertEqual('小');
      expect(chatInsertMention('你好 @小', '@小林')).assertEqual('你好 @小林 ');
      expect(chatMentionQuery('name@example')).assertUndefined();
      expect(chatInsertMention('你好', '@小林')).assertEqual('你好 @小林 ');
    });
    it('resumes_room_read_only_for_a_new_tail_after_personal_location', 0, async () => {
      const first = message(); first.seq = '1'; let reads = 0;
      const api = new ChatServerApi(async (path: string): Promise<Object> => {
        if (path.endsWith('/snapshot')) return snapshot();
        if (path.endsWith('/messages/' + MESSAGE)) return first;
        if (path.includes('/messages?')) return [];
        if (path.endsWith('/read')) reads++;
        return { 'readSeq': '2' } as Record<string, Object>;
      });
      const store = new ChatStore('account', api, new ChatMemoryStorage()); store.me = identity();
      await store.open(ROOM); expect(await store.locate(first)).assertEqual(MESSAGE);
      await store.markRead([MESSAGE], true, true); expect(reads).assertEqual(0);
      const next = message(); next.id = SELF; next.seq = '2'; store.page?.messages.push(next);
      await store.markRead([MESSAGE, SELF], true, true); expect(reads).assertEqual(1);
      const existing = message(); existing.id = ROOM; existing.seq = '3'; store.page?.messages.push(existing);
      await store.locate(first); await store.markRead([ROOM], true, true); expect(reads).assertEqual(1);
      store.resumeRoomReading(); await store.markRead([ROOM], true, true); expect(reads).assertEqual(2);
    });
    it('posts_exact_thread_quote_without_implicit_bot_mention', 0, async () => {
      const source = message(); source.threadRootId = SELF; source.authorId = ROOM; source.author.kind = 'bot';
      const group = snapshot(); group.members.push({ id: ROOM, kind: 'bot', name: 'helper', state: 'joined', ownerActorId: SELF, role: 'member' });
      const sent: ChatSendBody[] = [];
      const api = new ChatServerApi(async (path: string, method: string, body?: Object): Promise<Object> => {
        if (path.endsWith('/snapshot')) return group;
        if (path.endsWith('/messages/' + MESSAGE)) return source;
        if (method === 'POST') { sent.push(body as ChatSendBody); return source; }
        return [];
      });
      const store = new ChatStore('account', api, new ChatMemoryStorage()); store.me = identity(); await store.open(ROOM, SELF);
      await store.send({ operationId: 'quoted', threadRootId: SELF, content: [{ type: 'text', text: 'ok' }], mentions: [] }, MESSAGE);
      expect(sent[0].replyToId).assertEqual(MESSAGE); expect(sent[0].threadRootId).assertEqual(SELF);
      expect(sent[0].mentions.length).assertEqual(0); expect(sent[0].content[0].namespace).assertEqual('cindy.quote');
      source.threadRootId = null;
      await store.open(ROOM, MESSAGE);
      await store.send({ operationId: 'root', threadRootId: MESSAGE, content: [{ type: 'text', text: 'ok' }], mentions: [] }, MESSAGE);
      expect(sent[1].replyToId).assertEqual(MESSAGE);
    });
    it('isolates_topic_stop_from_other_threads_plans_unknown_sources_and_page_changes', 0, async () => {
      const group = snapshot(); group.members.push({ id: ROOM, kind: 'bot', name: 'helper', state: 'joined', ownerActorId: SELF, role: 'member' });
      const writes: string[] = []; let switched = false;
      const api = new ChatServerApi(async (path: string, method: string): Promise<Object> => {
        if (path.endsWith('/snapshot')) return group;
        if (path.endsWith('/executions')) return JSON.parse('[{"id":"' + ROOM + '","bot_id":"' + ROOM + '","status":"running","target_thread_root_id":"' + ROOM + '","epoch":1},'
          + '{"id":"' + SELF + '","bot_id":"' + ROOM + '","status":"running","target_thread_root_id":"' + SELF + '","plan_id":"plan","epoch":1},'
          + '{"id":"' + SELF + '","bot_id":"' + ROOM + '","status":"running","source_message_id":"' + SELF + '","epoch":1},'
          + '{"id":"' + MESSAGE + '","bot_id":"' + ROOM + '","status":"queued","source_message_id":"' + MESSAGE + '","epoch":3}]') as Object;
        if (path.endsWith('/messages/' + SELF)) throw new ChatHttpError(403);
        if (path.endsWith('/messages/' + MESSAGE)) { const source = message(); source.threadRootId = SELF; return source; }
        if (method === 'POST') writes.push(path);
        return [];
      });
      const store = new ChatStore('account', api, new ChatMemoryStorage()); store.me = identity();
      store.me.capabilities = { 'groupSingleSpeaker': 1 }; await store.open(ROOM, SELF);
      await store.stopTopic('stop', (): boolean => !switched);
      expect(writes.length).assertEqual(1); expect(writes[0].endsWith(MESSAGE + '/control?runEpoch=4')).assertTrue();
      const cached = message(); cached.threadRootId = SELF; group.messages = [cached];
      group.members[1].ownerActorId = MESSAGE;
      let failure = '';
      try { await store.stopTopic('foreign', (): boolean => true); } catch (error) { failure = (error as Error).message; }
      expect(failure).assertEqual('ROLE_REQUIRED');
      group.members[1].ownerActorId = SELF; let checks = 0;
      await store.stopTopic('left', (): boolean => { switched = ++checks > 3; return !switched; });
      expect(writes.length).assertEqual(1);
    });
    it('continues_execution_races_but_stops_on_permission_loss', 0, async () => {
      const group = snapshot(); group.members.push({ id: ROOM, kind: 'bot', name: 'bot', state: 'joined', ownerActorId: SELF, role: 'member' });
      for (const scenario of ['401', '403', '404', '409', 'running', 'missing', 'revoked']) {
        const status = Number(scenario) || 403;
        group.room.archived = false;
        let reads = 0, writes = 0;
        const api = new ChatServerApi(async (path: string, method: string): Promise<Object> => {
          if (path.endsWith('/snapshot')) return group;
          if (path.endsWith('/executions')) {
            reads++;
            if (reads > 1 && scenario === 'missing') return [];
            return [ROOM, MESSAGE].map((id: string): Record<string, Object> => ({ 'id': id, 'bot_id': ROOM,
              'target_thread_root_id': SELF, 'epoch': 1, 'status': reads > 1 && scenario !== 'running' ? 'cancelled' : 'running' } as Record<string, Object>));
          }
          if (method === 'POST' && ++writes === 1) {
            if (scenario === 'revoked') {
              const closed = snapshot(); closed.room.archived = true;
              store.page = { snapshot: closed, threadRootId: SELF, before: null, messages: [] };
            }
            throw new ChatHttpError(status);
          }
          return [];
        });
        const store = new ChatStore('account', api, new ChatMemoryStorage()); store.me = identity();
        store.me.capabilities = { 'groupSingleSpeaker': 1 }; await store.open(ROOM, SELF);
        let failure = '';
        try { await store.stopTopic('stop', (): boolean => true); } catch (error) { failure = (error as Error).message; }
        expect(failure).assertEqual(status === 401 ? 'HTTP_401' : scenario === 'revoked' ? 'GROUP_CLOSED'
          : scenario === 'missing' || scenario === 'running' ? 'HTTP_403' : '');
        expect(writes).assertEqual(status === 401 || scenario === 'revoked' ? 1 : 2); expect(reads).assertEqual(writes);
      }
    });
    it('discard_late_history_after_dispose', 0, async () => {
      let resolveSnapshot: (value: Object) => void = (_v: Object): void => {};
      const api = new ChatServerApi((_path: string, _method: string): Promise<Object> => new Promise<Object>((resolve) => { resolveSnapshot = resolve; }));
      const store = new ChatStore('account:realm:epoch', api, new ChatMemoryStorage());
      const opening = store.open(ROOM); store.dispose(); resolveSnapshot(snapshot()); await opening;
      expect(store.page === null).assertTrue(); expect(store.rooms.length).assertEqual(0);
    });
    it('persist_before_post_and_retry_exact_unknown_body', 0, async () => {
      const disk = new ChatMemoryStorage(); let calls = 0; const sent: string[] = [];
      const api = new ChatServerApi(async (path: string, method: string, body?: Object): Promise<Object> => {
        if (path === '/v1/me') return identity();
        if (path === '/v1/actors') return [];
        if (path.endsWith('/snapshot')) return snapshot();
        if (method === 'POST' && path.endsWith('/messages')) {
          expect(disk.rows.length).assertEqual(1); sent.push(JSON.stringify(body)); calls++;
          if (calls === 1) throw new Error('NETWORK_TIMEOUT'); return message();
        }
        return [];
      });
      const store = new ChatStore('account', api, disk);
      await store.loadConversations(); await store.open(ROOM);
      const body: ChatSendBody = { operationId: 'stable-id', mentions: [], content: [{ type: 'text', text: 'hello' }] };
      await store.send(body); expect(store.pending[0].state).assertEqual('unknown');
      body.content[0].text = 'changed draft'; await store.retry('stable-id');
      expect(sent[0]).assertEqual(sent[1]); expect(store.pending.length).assertEqual(0);
    });
    it('a_compact_receipt_settles_a_message_whose_first_response_was_lost_and_shows_it_once', 0, async () => {
      const disk = new ChatMemoryStorage(), sent: string[] = [];
      const receipt: Record<string, Object> = {}; receipt['id'] = MESSAGE; receipt['seq'] = '7'; receipt['revision'] = 1;
      const store = cloudSendFixture(disk, async (body: Object | undefined): Promise<Object> => {
        sent.push(JSON.stringify(body)); if (sent.length === 1) throw new Error('NETWORK_TIMEOUT'); return receipt;
      });
      await store.loadConversations(); await store.open(ROOM);
      await store.send({ operationId: 'lost', mentions: [], content: [{ type: 'text', text: 'hello' }] });
      expect(store.pending[0].state).assertEqual('unknown');
      await store.retry('lost');
      expect(sent[0]).assertEqual(sent[1]); expect(store.pending.length).assertEqual(0); expect(disk.rows.length).assertEqual(0);
      const shown = store.page!.messages;
      expect(shown.length).assertEqual(1); expect(shown[0].seq).assertEqual('7'); expect(shown[0].authorId).assertEqual(SELF);
      expect(shown[0].content[0].text).assertEqual('hello');
      const pushed = message(); pushed.seq = '7'; pushed.replyCount = 2; store.page!.messages = [pushed];
      await store.send({ operationId: 'pushed-first', mentions: [], content: [{ type: 'text', text: 'draft' }] });
      expect(store.pending.length).assertEqual(0); expect(store.page?.messages.length).assertEqual(1);
      expect(store.page?.messages[0].replyCount).assertEqual(2);
    });
    it('an_undelivered_message_can_be_removed_and_stays_removed_after_restart', 0, async () => {
      const disk = new ChatMemoryStorage(); let sends = 0;
      const store = cloudSendFixture(disk, async (_body: Object | undefined): Promise<Object> => { sends++; throw new Error('NETWORK_TIMEOUT'); });
      await store.loadConversations(); await store.open(ROOM);
      await store.send({ operationId: 'stuck', mentions: [], content: [{ type: 'text', text: 'hello' }] });
      expect(disk.rows.length).assertEqual(1);
      await store.discard('stuck');
      expect(store.pending.length).assertEqual(0); expect(sends).assertEqual(1);
      const restarted = cloudSendFixture(disk, async (_body: Object | undefined): Promise<Object> => message());
      await restarted.restore(); expect(restarted.pending.length).assertEqual(0);
    });
    it('manager_role_revoked_before_update_prevents_write', 0, async () => {
      let role = 'owner', writes = 0;
      const api = new ChatServerApi(async (path: string, method: string): Promise<Object> => {
        if (path === '/v1/me') return identity();
        if (path.endsWith('/snapshot')) return snapshot(role);
        if (method !== 'GET') writes++; return [];
      });
      const store = new ChatStore('account', api, new ChatMemoryStorage());
      await store.loadConversations(); await store.open(ROOM); role = 'member';
      let refused = false;
      try { const input: Record<string, Object> = {}; input['name'] = 'new name'; await store.manage('update', input, 'update-id'); } catch (_) { refused = true; }
      expect(refused).assertTrue(); expect(writes).assertEqual(0);
    });
    it('read_visible_main_only_without_rounding_large_sequence', 0, async () => {
      let readSeq = '';
      const api = new ChatServerApi(async (path: string, method: string, body?: Object): Promise<Object> => {
        if (path.endsWith('/snapshot')) return snapshot();
        if (method === 'POST') { readSeq = (body as Record<string, Object>)['readSeq'] as string; const receipt: Record<string, Object> = {}; receipt['readSeq'] = readSeq; return receipt; }
        return [message()];
      });
      const store = new ChatStore('account', api, new ChatMemoryStorage()); await store.open(ROOM);
      await store.markRead([MESSAGE], true, false); expect(readSeq).assertEqual('');
      await store.markRead([MESSAGE], true, true); expect(readSeq).assertEqual('90071992547409930001');
      expect(compareChatSequence(readSeq, '90071992547409930000') > 0).assertTrue();
    });
    it('one_request_for_concurrent_same_history_page', 0, async () => {
      let reads = 0;
      const api = new ChatServerApi(async (path: string, _method: string): Promise<Object> => {
        if (path.endsWith('/snapshot')) return snapshot(); reads++;
        if (path.includes('before=')) return [];
        const rows: ChatMessage[] = [];
        for (let i = 0; i < 100; i++) { const row = message(); row.id = `00000000-0000-4000-8000-${String(i + 100).padStart(12, '0')}`; row.seq = String(100 - i); rows.push(row); }
        return rows;
      });
      const store = new ChatStore('account', api, new ChatMemoryStorage()); await store.open(ROOM);
      await Promise.all([store.loadOlder(), store.loadOlder()]); expect(reads).assertEqual(2);
    });
    it('failed_earlier_page_keeps_the_room_error_clear_and_reads_again_only_on_retry', 0, async () => {
      let reads = 0;
      let broken = true;
      const api = new ChatServerApi(async (path: string, _method: string): Promise<Object> => {
        if (path.endsWith('/snapshot')) return snapshot();
        if (!path.includes('before=')) return historyRows(200);
        reads++;
        if (broken) throw new ChatHttpError(500);
        return historyRows(100);
      });
      const store = new ChatStore('account', api, new ChatMemoryStorage()); await store.open(ROOM);
      await store.loadOlder(); await store.loadOlder();
      expect(store.olderStatus()).assertEqual('failed'); expect(store.error).assertEqual(''); expect(reads).assertEqual(1);
      broken = false;
      const retry = store.loadOlder(true); expect(store.olderStatus()).assertEqual('loading'); await retry;
      expect(store.olderStatus()).assertEqual('idle'); expect(reads).assertEqual(2);
      expect(store.page?.messages.length).assertEqual(200); expect(store.page?.before).assertEqual('1');
    });
    it('earlier_page_survives_a_live_refresh_and_never_reaches_a_reopened_room', 0, async () => {
      let release: () => void = (): void => {};
      const api = new ChatServerApi(async (path: string, _method: string): Promise<Object> => {
        if (path.endsWith('/snapshot')) return snapshot();
        if (!path.includes('before=')) return historyRows(200);
        await new Promise<void>((resolve: () => void): void => { release = resolve; });
        return historyRows(100);
      });
      const store = new ChatStore('account', api, new ChatMemoryStorage()); await store.open(ROOM);
      const opened = store.page;
      const loading = store.loadOlder();
      store.page = { snapshot: opened!.snapshot, messages: historyRows(200).concat([historyRows(201)[0]]), before: opened!.before, threadRootId: '' };
      release(); await loading;
      expect(store.page?.before).assertEqual('1');
      expect(store.page?.messages[0].seq).assertEqual('1');
      expect(store.page?.messages[store.page.messages.length - 1].seq).assertEqual('201');
      await store.open(ROOM);
      const abandoned = store.loadOlder(); const releaseOld = release;
      await store.open(ROOM); expect(store.olderStatus()).assertEqual('idle');
      releaseOld(); await abandoned;
      expect(store.olderStatus()).assertEqual('idle'); expect(store.page?.messages.length).assertEqual(100);
      expect(store.page?.before).assertEqual('101');
    });
    it('a_peer_leaving_keeps_loaded_history_and_applies_the_same_batch_from_push_and_catch_up', 0, async () => {
      for (const push of [true, false]) {
        const server = new ChatHistoryServer(), store = await server.open();
        const pages = server.pages, snapshots = server.snapshots;
        server.peers = 'left';
        const batch = server.membership(MESSAGE);
        server.now = 30000;
        if (push) {
          await store.receive(batch, '350');
          expect(store.page?.messages.length).assertEqual(302);
          await whenChatChanges(store, (): boolean => store.page?.snapshot.members[1].state === 'left');
        }
        else { server.batches = [batch]; await store.refresh(); }
        expect(store.page?.messages.length).assertEqual(302); expect(store.page?.messages[0].seq).assertEqual('51');
        expect(store.page?.messages[301].seq).assertEqual('352'); expect(store.page?.before).assertEqual('51');
        expect(store.page?.snapshot.members[1].state).assertEqual('left');
        expect(server.generations).assertEqual(1); expect(server.pages).assertEqual(pages); expect(server.snapshots).assertEqual(snapshots + 1);
        await store.open(ROOM);
        expect(store.page?.messages.slice(-2).map((row: ChatMessage): string => row.seq).join()).assertEqual('351,352');
        expect(server.pages).assertEqual(pages);
      }
    });
    it('membership_that_may_change_what_the_reader_can_see_still_resets_history', 0, async () => {
      for (const push of [true, false]) {
        for (const reason of ['self', 'room', 'empty', 'record', 'state', 'stale']) {
          const server = new ChatHistoryServer(), store = await server.open();
          const batch = server.membership(reason === 'self' ? SELF : reason === 'room' ? ROOM : reason === 'empty' ? '' : MESSAGE);
          if (reason === 'record') server.member = 2;
          if (reason === 'state') server.state = 'left';
          if (reason === 'stale') server.cursor = '352';
          server.now = 30000;
          if (push) {
            await store.receive(batch, '350');
            await whenChatChanges(store, (): boolean => store.page?.historyGeneration === '2');
          } else { server.batches = [batch]; await store.refresh(); }
          expect(server.generations).assertEqual(2); expect(store.page?.messages.length).assertEqual(100);
        }
      }
    });
    it('peer_membership_without_a_joined_reader_or_a_verifying_snapshot_is_not_trusted', 0, async () => {
      const left = new ChatHistoryServer(); left.state = 'left';
      const former = await left.open(); await former.receive(left.membership(MESSAGE), '350');
      expect(left.generations).assertEqual(2);
      const pushed = new ChatHistoryServer(), pushedStore = await pushed.open();
      await pushedStore.receive(pushed.membership(MESSAGE), '350');
      pushed.member = 2; await pushedStore.refresh();
      expect(pushed.generations).assertEqual(2); expect(pushedStore.page?.messages.length).assertEqual(100);
      const caught = new ChatHistoryServer(), caughtStore = await caught.open(); caught.failing = 1;
      caught.batches = [caught.membership(MESSAGE)];
      let rejected = false; try { await caughtStore.refresh(); } catch (_) { rejected = true; }
      expect(rejected).assertTrue(); expect(caughtStore.page?.messages.length).assertEqual(300);
      await caughtStore.refresh();
      expect(caught.generations).assertEqual(1); expect(caughtStore.page?.messages.length).assertEqual(302);
    });
    it('a_new_message_after_reentry_adds_only_itself_and_the_next_pull_shows_the_previous_page', 0, async () => {
      for (const thread of ['', MESSAGE]) {
        for (const push of [true, false]) {
          const server = new ChatHistoryServer(); server.replyTo(thread);
          const store = await server.open();
          await store.open(ROOM, thread);
          const pages = server.pages, batches = server.said(351);
          if (push) await store.receive(batches[0], '350');
          else { server.batches = batches; await store.refresh(); }
          expect(store.page?.messages.length).assertEqual(101); expect(store.page?.messages[0].seq).assertEqual('251');
          expect(store.page?.messages[100].seq).assertEqual('351'); expect(store.page?.before).assertEqual('251');
          await store.loadOlder();
          expect(store.page?.messages.length).assertEqual(201); expect(store.page?.messages[0].seq).assertEqual('151');
          expect(server.pages).assertEqual(pages);
        }
      }
    });
    it('a_new_message_keeps_every_loaded_page_until_history_ends', 0, async () => {
      for (const thread of ['', MESSAGE]) {
        for (const older of [2, 3]) {
          const server = new ChatHistoryServer(); server.replyTo(thread);
          const store = await server.open(older);
          await store.receive(server.said(351)[0], '350');
          server.batches = server.said(352); await store.refresh();
          expect(store.page?.messages.length).assertEqual(302); expect(store.page?.messages[0].seq).assertEqual('51');
          expect(store.page?.before ?? '').assertEqual(older === 2 ? '51' : '');
        }
      }
    });
    it('a_full_room_cache_keeps_paging_receiving_and_refreshing_without_touching_what_is_on_screen', 0, async () => {
      const server = new ChatHistoryServer(), saved = server.disk;
      server.deepen(1000, 'x'.repeat(8000));
      const store = await server.open(9);
      expect(store.olderStatus()).assertEqual('idle');
      expect(store.page?.messages.length).assertEqual(1000); expect(store.page?.before).assertEqual('1');
      await store.receive(server.said(1001)[0], '1000');
      server.batches = server.said(1002); await store.refresh();
      expect(store.page?.messages.length).assertEqual(1002); expect(store.page?.messages[0].seq).assertEqual('1');
      expect(store.page?.before).assertEqual('1');
      await store.receive(server.revise(5, 'message.updated'), '1002');
      expect(store.page?.messages[4].content[0].text).assertEqual('edited');
      server.batches = [server.revise(6, 'message.deleted')]; await store.refresh();
      expect(store.page?.messages[5].deleted).assertTrue(); expect(store.page?.messages.length).assertEqual(1002);
      await store.saveHistory();
      expect(saved.largest() > 3 * 1024 * 1024).assertTrue(); expect(saved.largest() <= 4 * 1024 * 1024).assertTrue(); expect(server.generations).assertEqual(1);
      server.batches = []; await store.shutdown();
      const pages = server.pages, restarted = await server.open(0);
      expect(server.pages).assertEqual(pages); expect(server.generations).assertEqual(1);
      while (restarted.page?.before && restarted.page.before !== '1') await restarted.loadOlder();
      expect(server.pages > pages).assertTrue(); expect(restarted.olderStatus()).assertEqual('idle');
      expect(restarted.page?.messages.length).assertEqual(1002);
    });
    it('timeline_rows_report_only_what_changed_so_untouched_rows_keep_their_state', 0, () => {
      const rows = new ChatTimelineRows(), seen: string[] = [];
      const key = (row: ChatMessage): string => row.id + chatMessageRevision(row);
      const base = historyRows(103).slice(0, 3).reverse();
      rows.replace(base, key);
      const listener = new ChatRowListener(seen); rows.registerDataChangeListener(listener);
      const edited = JSON.parse(JSON.stringify(base[1])) as ChatMessage; edited.revision = 2;
      const older = historyRows(100).slice(0, 2).reverse(), next = historyRows(104)[0];
      rows.replace(older.concat([base[0], edited, next]), key);
      expect(seen.join()).assertEqual('delete 2,add 0,add 1,change 3,add 4');
      expect(rows.totalCount()).assertEqual(5); expect(rows.getData(3).revision).assertEqual(2);
      const reacted = JSON.parse(JSON.stringify(edited)) as ChatMessage; reacted.reactions = [{ emoji: '👍', count: 1, me: false }];
      seen.length = 0; rows.replace(older.concat([base[0], reacted, next]), key);
      expect(seen.length).assertEqual(0); expect(rows.getData(3).reactions?.length).assertEqual(1);
      rows.unregisterDataChangeListener(listener); rows.replace([], key);
      expect(seen.length).assertEqual(0); expect(rows.totalCount()).assertEqual(0);
    });
    it('a_page_loaded_while_a_refresh_and_a_push_overlap_is_not_lost', 0, async () => {
      const server = new ChatHistoryServer(), store = await server.open(0);
      const refreshing = store.refresh(), receiving = store.receive(server.membership(MESSAGE), '350');
      await refreshing;
      await Promise.all([receiving, store.loadOlder()]);
      expect(store.page?.messages.length).assertEqual(202); expect(store.page?.before).assertEqual('151');
    });
    it('cached_rows_that_do_not_connect_stay_out_of_the_main_group_and_topics', 0, async () => {
      for (const thread of ['', MESSAGE]) {
        const server = new ChatHistoryServer(); server.replyTo(thread);
        const store = await server.open(0);
        store.page!.before = '120'; await store.loadOlder();
        await store.open(ROOM, MESSAGE); await store.open(ROOM, thread);
        expect(store.cachedMessages().some((row: ChatMessage): boolean => row.seq === '119')).assertTrue();
        await store.receive(server.said(351)[0], '350');
        expect(store.page?.messages.length).assertEqual(101); expect(store.page?.messages[0].seq).assertEqual('251');
      }
    });
    it('a_disconnected_latest_page_keeps_its_own_paging_start_so_the_gap_can_be_filled', 0, async () => {
      const server = new ChatHistoryServer(), store = await server.open(0);
      store.page!.messages = historyRows(150).reverse(); store.page!.before = '51'; await store.refresh();
      expect(store.page?.before).assertEqual('251');
      await store.loadOlder();
      expect(store.page?.messages.length).assertEqual(300); expect(store.page?.messages[0].seq).assertEqual('51');
    });
    it('a_long_catch_up_joins_what_was_loaded_and_the_next_pull_goes_straight_to_older_messages', 0, async () => {
      const server = new ChatHistoryServer(), store = await server.open(0), pages = server.pages;
      server.batches = server.said(351, 650); await store.refresh();
      expect(store.page?.messages.length).assertEqual(400); expect(store.page?.messages[0].seq).assertEqual('251');
      expect(store.page?.before).assertEqual('251'); expect(server.pages).assertEqual(pages);
      await store.loadOlder();
      expect(store.page?.messages.length).assertEqual(500); expect(store.page?.messages[0].seq).assertEqual('151');
      expect(store.page?.messages.map((row: ChatMessage): string => row.seq).join())
        .assertEqual(Array.from(new Array<number>(500), (_: number, index: number): number => index + 151).join());
    });
    it('catching_up_asks_once_per_batch_and_reads_reactions_and_reply_counts_by_what_is_shown', 0, async () => {
      const roots = [260, 280, 300, 320, 340], counts: number[] = [];
      for (const changes of [300, 1500]) {
        const first = new ChatHistoryServer(), opened = await first.open(0); await opened.shutdown();
        const server = new ChatHistoryServer(); server.disk = first.disk; server.busyNight(changes, roots);
        const store = await server.open(0), opening = server.requests.length;
        expect(opening).assertEqual(changes / 100 + 1);
        const shown = (seq: number): ChatMessage => store.page!.messages.find((row: ChatMessage): boolean => row.seq === String(seq))!;
        await whenChatChanges(store, (): boolean => (shown(260).replyCount ?? 0) > 0);
        for (const seq of roots) {
          expect(shown(seq).replyCount).assertEqual(changes / 15); expect((shown(seq).reactions![0].count) >= changes - 15).assertTrue();
        }
        counts.push(server.requests.length - opening);
        await store.refresh();
        expect(shown(260).reactions?.length).assertEqual(1); expect(shown(260).replyCount).assertEqual(changes / 15);
        expect(server.requests.filter((path: string): boolean => path.includes('/messages')).length).assertEqual(1);
      }
      expect(counts.join()).assertEqual('1,1');
    });
    it('a_cached_group_is_shown_before_the_sync_and_stays_read_only_until_it_is_verified', 0, async () => {
      const server = new ChatHistoryServer(), first = await server.open(0); await first.shutdown();
      let release: () => void = (): void => {};
      server.batches = server.said(351, 352); server.requests = [];
      server.hold = new Promise<void>((resolve: () => void): void => { release = resolve; });
      const api = new ChatServerApi((path: string, _method: string): Promise<Object> => server.respond(path));
      const store = new ChatStore('account', api, new ChatMemoryStorage()); store.me = identity(); store.me.capabilities = { 'groupMessageDelete': 1 };
      store.attachHistory(new ChatHistory('account', api, server.disk, (): boolean => true, (): string => 'next'));
      const opening = store.open(ROOM);
      await whenChatChanges(store, (): boolean => store.page !== null);
      const last = store.page!.messages[99];
      expect(last.seq).assertEqual('350'); expect(store.page?.verified).assertFalse(); expect(store.loading).assertFalse();
      expect(store.canDeleteMessage(last)).assertFalse(); expect(store.canInviteMembers()).assertFalse();
      await store.markRead([last.id], true, true);
      server.hold = null; release(); await opening;
      expect(server.requests.map((path: string): string => path.split('?')[0].split('/').pop() ?? '').join()).assertEqual('changes,snapshot');
      expect(store.page?.messages.length).assertEqual(102); expect(store.page?.messages[101].seq).assertEqual('352');
      expect(store.page?.verified).assertTrue(); expect(store.canDeleteMessage(last)).assertTrue();
      expect(store.page?.historyGeneration).assertEqual('1');
    });
    it('losing_access_while_the_cached_group_is_shown_clears_it_and_reports_the_group_unavailable', 0, async () => {
      const server = new ChatHistoryServer(), first = await server.open(0); await first.shutdown();
      const api = new ChatServerApi(async (_path: string, _method: string): Promise<Object> => { throw new ChatHttpError(403); });
      const store = new ChatStore('account', api, new ChatMemoryStorage()); store.me = identity();
      store.attachHistory(new ChatHistory('account', api, server.disk, (): boolean => true, (): string => 'next'));
      let shown = false; store.onChanged((): void => { shown = shown || store.page !== null; });
      await store.open(ROOM);
      expect(shown).assertTrue(); expect(store.page === null).assertTrue(); expect(store.unavailableRoomId).assertEqual(ROOM);
      expect(server.disk.states.size).assertEqual(0);
    });
    it('a_sync_that_breaks_half_way_continues_from_the_last_batch_instead_of_starting_over', 0, async () => {
      const server = new ChatHistoryServer(), store = await server.open(0);
      server.batches = server.said(351, 550); server.requests = []; server.broken = 'after=450';
      let rejected = false; try { await store.refresh(); } catch (_) { rejected = true; }
      expect(rejected).assertTrue(); server.broken = ''; server.requests = [];
      await store.refresh();
      expect(server.requests[0].includes('after=450')).assertTrue(); expect(server.requests.length).assertEqual(2);
      expect(store.page?.messages.length).assertEqual(300); expect(store.page?.messages[299].seq).assertEqual('550');
    });
    it('peers_joining_in_a_row_show_their_messages_at_once_and_share_one_member_read', 0, async () => {
      const server = new ChatHistoryServer(), store = await server.open(0), snapshots = server.snapshots;
      for (let i = 0; i < 20; i++) {
        const said = server.said(351 + i)[0]; said.changes.push({ type: 'membership.changed', entityId: MESSAGE });
        await store.receive(said, String(350 + i));
        expect(store.page?.messages.length).assertEqual(101 + i);
      }
      expect(server.snapshots).assertEqual(snapshots);
      server.now = 30000; server.peers = 'left';
      const last = server.said(371)[0]; last.changes.push({ type: 'membership.changed', entityId: MESSAGE });
      await store.receive(last, '370');
      await whenChatChanges(store, (): boolean => store.page?.snapshot.members[1].state === 'left');
      expect(server.snapshots).assertEqual(snapshots + 1); expect(server.generations).assertEqual(1);
    });
    it('marks_that_were_not_read_before_leaving_are_read_after_a_restart', 0, async () => {
      const server = new ChatHistoryServer(), store = await server.open(0); server.broken = '/messages';
      const change = server.react(300, 4); server.cursor = '351';
      await store.receive({ cursor: '351', changes: [change] }, '350'); await store.shutdown();
      server.broken = ''; server.requests = [];
      const next = await server.open(0);
      await whenChatChanges(next, (): boolean => next.page?.messages.find((row: ChatMessage): boolean => row.seq === '300')?.reactions?.[0].count === 4);
      expect(server.requests.filter((path: string): boolean => path.includes('/messages')).length).assertEqual(1);
    });
    it('pulling_in_a_cached_older_page_reads_its_marked_messages_once_and_nothing_when_none_are_marked', 0, async () => {
      for (const marked of [true, false]) {
        const server = new ChatHistoryServer(), store = await server.open(1);
        if (marked) {
          server.broken = '/messages'; server.cursor = '351';
          await store.receive({ cursor: '351', changes: [server.react(200, 4)] }, '350');
        }
        await store.shutdown(); server.broken = '';
        const next = await server.open(0); server.requests = [];
        const count = (): number => next.page?.messages.find((row: ChatMessage): boolean => row.seq === '200')?.reactions?.[0]?.count ?? 0;
        await next.loadOlder();
        expect(next.page?.messages.length).assertEqual(200);
        if (marked) await whenChatChanges(next, (): boolean => count() === 4);
        await next.shutdown();
        expect(server.requests.length).assertEqual(marked ? 1 : 0);
      }
    });
    it('a_burst_of_messages_is_written_once_and_leaving_the_app_saves_it', 0, async () => {
      const server = new ChatHistoryServer(), store = await server.open(0); await store.saveHistory();
      const writes = server.disk.writes;
      for (const batch of server.said(351, 390)) await store.receive(batch, '350');
      await store.receive(server.said(391)[0], '390'); await store.receive(server.said(392)[0], '391');
      expect(server.disk.writes).assertEqual(writes);
      await store.saveHistory();
      expect(server.disk.writes).assertEqual(writes + 1);
      expect(Array.from(server.disk.states.values())[0].cursor).assertEqual('392');
    });
    it('returning_from_a_topic_keeps_the_loaded_pages_with_new_messages_and_edits_even_after_the_cache_dropped_them', 0, async () => {
      const server = new ChatHistoryServer(); server.deepen(1000, 'x'.repeat(8000));
      const store = await server.open(8);
      const reading = store.page!.messages[5].id, before = store.page?.before;
      expect(store.page?.messages.length).assertEqual(900);
      await store.open(ROOM, historyRows(1000)[0].id);
      await store.receive(server.revise(106, 'message.updated'), '1000');
      for (const batch of server.said(1002, 1041)) await store.receive(batch, '1001');
      const pages = server.pages;
      await store.open(ROOM, '', true);
      expect(server.pages).assertEqual(pages); expect(store.page?.messages.length).assertEqual(940);
      expect(store.page?.messages[5].id).assertEqual(reading); expect(store.page?.messages[5].revision).assertEqual(2);
      expect(store.page?.messages[939].seq).assertEqual('1041'); expect(store.page?.before).assertEqual(before);
      await store.open(ROOM);
      expect(store.page?.messages.length).assertEqual(100);
    });
    it('an_early_topic_keeps_its_reply_count_after_a_visit_and_counts_replies_that_arrived_meanwhile', 0, async () => {
      const server = new ChatHistoryServer();
      server.deepen(1000, 'x'.repeat(8000));
      const root = historyRows(106)[0].id;
      server.reply(root, 1001);
      const store = await server.open(8);
      const count = (): number | undefined => store.page?.messages.find((row: ChatMessage): boolean => row.id === root)?.replyCount;
      expect(count()).assertEqual(1);
      await store.open(ROOM, root); await store.open(ROOM, '', true);
      expect(count()).assertEqual(1);
      await store.open(ROOM, root); await store.receive(server.reply(root, 1002), '1001'); await store.open(ROOM, '', true);
      await whenChatChanges(store, (): boolean => count() === 2);
      expect(count()).assertEqual(2);
    });
    it('returning_from_a_topic_shows_only_the_latest_page_after_a_gap_a_reset_or_another_visit', 0, async () => {
      const root = historyRows(350)[0].id;
      const gap = new ChatHistoryServer(), gapStore = await gap.open();
      await gapStore.open(ROOM, root);
      gap.batches = gap.said(351, 500);
      await gapStore.refresh(); await gapStore.open(ROOM, '', true);
      expect(gapStore.page?.messages.length).assertEqual(100); expect(gapStore.page?.before).assertEqual('401');
      const reset = new ChatHistoryServer(), resetStore = await reset.open();
      await resetStore.open(ROOM, root);
      await resetStore.receive(reset.membership(SELF), '350');
      expect(reset.generations).assertEqual(2);
      await resetStore.open(ROOM, '', true);
      expect(resetStore.page?.messages.length).assertEqual(100); expect(resetStore.page?.messages[99].seq).assertEqual('352');
      const left = new ChatHistoryServer(), leftStore = await left.open();
      await leftStore.open(ROOM, root); leftStore.closePage();
      await leftStore.open(ROOM, root); await leftStore.open(ROOM, '', true);
      expect(leftStore.page?.messages.length).assertEqual(100);
    });
    // Unit, bot-group-invite-public-link §群公开地址. Legacy fixtures only exercised tokens.
    // One /g/ URL must preview on Chat Server, retain a stable explicit join, and never resolve a share.
    it('external_and_pasted_public_addresses_preview_then_confirm_on_own_chat_server', 0, async () => {
      const paths: string[] = [];
      const bodies: string[] = [];
      let joined = false;
      const api = new ChatServerApi(async (path: string, method: string, body?: Object): Promise<Object> => {
        paths.push(method + ' ' + path); bodies.push(JSON.stringify(body));
        if (path.endsWith('/preview')) {
          const preview: ChatInvitationPreview = { groupId: ROOM, name: 'Garden', joined };
          return preview;
        }
        const receipt: Record<string, Object> = {}; receipt['groupId'] = ROOM;
        return receipt;
      });
      const invite = new ChatInvitationStore('owner', api, new TestInviteShares(), (): string => 'join-garden', (): boolean => true);
      const url = 'https://untrusted.example/g/garden';
      for (const source of [url, 'cindycn://public-group/garden', 'cindydev://public-group/garden']) {
        expect(externalChatInvite(source)).assertEqual('cindy://public-group/garden');
      }
      await invite.read(externalChatInvite(url));
      expect(paths.join()).assertEqual('POST /v1/public-addresses/preview');
      expect(bodies[0]).assertEqual('{"address":"garden"}');
      expect(invite.preview?.publicAddress).assertEqual('garden');
      await invite.accept(); expect(invite.joinedRoom).assertEqual(ROOM);
      expect(paths[1]).assertEqual('POST /v1/public-addresses/join');
      expect(bodies[1]).assertEqual('{"address":"garden","operationId":"join-garden"}');
      joined = true;
      await invite.read('邀请 ' + url); await invite.accept();
      expect(invite.joinedRoom).assertEqual(ROOM); expect(paths.length).assertEqual(3);
    });
    it('unavailable_unsupported_and_malformed_addresses_never_offer_a_join', 0, async () => {
      let failure = new ChatHttpError(410, 0, 'ADDRESS_UNAVAILABLE');
      let calls = 0;
      const api = new ChatServerApi(async (_path: string, _method: string): Promise<Object> => { calls++; throw failure; });
      const invite = new ChatInvitationStore('owner', api, new TestInviteShares(), (): string => 'unused-id', (): boolean => true);
      const url = 'https://share.example/g/garden';
      await invite.read(url); await invite.accept(); expect(invite.error).assertEqual('ADDRESS_UNAVAILABLE');
      failure = new ChatHttpError(404);
      await invite.read(url); await invite.accept(); expect(invite.error).assertEqual('PUBLIC_ADDRESS_UNSUPPORTED');
      for (const invalid of [url + '?x', url + '#x', url + '/two', url + ' ' + url, 'http://example.com/g/garden',
        'https://user@example.com/g/garden', 'cindy://public-group/a-', 'cindy://public-group/Garden']) {
        await invite.read(externalChatInvite(invalid)); await invite.accept();
        expect(invite.error).assertEqual('INVALID_INVITATION_LINK');
      }
      expect(calls).assertEqual(2); expect(invite.joinedRoom).assertEqual('');
    });
    it('joined_member_shares_group_address_without_creating_or_revoking_a_personal_link', 0, async () => {
      let posts = 0;
      const api = new ChatServerApi(async (path: string, method: string): Promise<Object> => {
        if (method === 'POST') posts++;
        if (path === '/v1/me') return identity();
        if (path.endsWith('/snapshot')) {
          const snap = snapshot('member'); snap.room.public_address = 'garden'; return snap;
        }
        return [];
      });
      const store = new ChatStore('owner', api, new ChatMemoryStorage());
      await store.loadConversations(); await store.open(ROOM);
      const http = new ChatServiceHttp();
      const scope: ChatInviteServiceScope = { region: 'cn', realm: 'cn', current: (): boolean => true };
      const shares = createOfficialChatInviteShares(new ChatServiceAuth(), scope, http);
      const link = await store.inviteLink(shares, 'share-garden');
      expect(link).assertEqual('https://share.cindy.com.cn/g/garden');
      let error = '';
      try { await store.revokeInvite(shares, link, 'revoke-garden'); } catch (e) { if (e instanceof Error) error = e.message; }
      expect(error).assertEqual('INVALID_INPUT'); expect(posts).assertEqual(0); expect(http.calls.length).assertEqual(0);
    });
    it('invite_preview_never_joins_and_uncertain_retry_keeps_operation_id', 0, async () => {
      const operations: string[] = []; let joins = 0, ids = 0;
      const api = new ChatServerApi(async (path: string, _method: string, body?: Object): Promise<Object> => {
        if (path.endsWith('/preview')) return invitePreview();
        operations.push((body as Record<string, Object>)['operationId'] as string); joins++;
        if (joins === 1) throw new Error('NETWORK_TIMEOUT'); const receipt: Record<string, Object> = {}; receipt['groupId'] = ROOM; return receipt;
      });
      const shares = new TestInviteShares();
      const invite = new ChatInvitationStore('account', api, shares, (): string => `join-${++ids}`, (): boolean => true);
      await invite.read('AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA'); expect(joins).assertEqual(0);
      await invite.accept(); expect(invite.phase).assertEqual('uncertain');
      await invite.accept(); expect(invite.joinedRoom).assertEqual(ROOM); expect(operations[0]).assertEqual(operations[1]);
    });
    // Unit, v1.4.1 review #3. The manual panel subscribes to this stream. Editing during
    // a pending read must restore input and prevent a late preview from enabling a join.
    it('manual_invite_notifies_reading_preview_and_reset_and_ignores_superseded_read', 0, async () => {
      let finish: (preview: ChatInvitationPreview) => void = (_preview: ChatInvitationPreview): void => {};
      const api = new ChatServerApi(async (_path: string, _method: string): Promise<Object> =>
        new Promise<ChatInvitationPreview>((resolve) => { finish = resolve; }));
      const invite = new ChatInvitationStore('account', api, new TestInviteShares(), (): string => 'unused-id', (): boolean => true);
      const phases: string[] = [];
      const stop = invite.onChanged((): void => { phases.push(invite.phase); });
      const link = 'https://example.test/g/garden';
      const first = invite.read(link);
      finish(invitePreview()); await first;
      expect(invite.preview?.name).assertEqual('group');
      invite.resetInput();
      const next = invite.read(link);
      invite.resetInput(); finish(invitePreview()); await next;
      expect(phases.join(',')).assertEqual('reading,preview,input,reading,input');
      expect(invite.preview === null).assertTrue();
      stop();
    });
    it('invite_account_revocation_drops_late_join_receipt', 0, async () => {
      let finish: (value: Object) => void = (_value: Object): void => {};
      const api = new ChatServerApi(async (path: string, _method: string): Promise<Object> => {
        if (path.endsWith('/preview')) return invitePreview();
        return new Promise<Object>((resolve) => { finish = resolve; });
      });
      const invite = new ChatInvitationStore('account', api, new TestInviteShares(), (): string => 'join-id', (): boolean => true);
      await invite.read('AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA');
      const joining = invite.accept(); invite.dispose(); const receipt: Record<string, Object> = {}; receipt['groupId'] = ROOM; finish(receipt); await joining;
      expect(invite.joinedRoom).assertEqual(''); expect(invite.preview === null).assertTrue();
    });
    it('durable_delta_updates_loaded_old_message_and_retains_tombstone_offline', 0, async () => {
      const disk = new ChatMemoryHistory();
      const api = new ChatServerApi(async (path: string, _method: string): Promise<Object> => {
        if (path.endsWith('/snapshot')) { const snap = snapshot(); snap.messages = [message()]; snap.cursor = '10'; return snap; }
        return [message()];
      });
      const history = new ChatHistory('account', api, disk, (): boolean => true, (): string => 'generation');
      await history.page(ROOM, '', '', true);
      const edited = message(); edited.content = [{ type: 'text', text: 'edited' }]; edited.revision = 2;
      const edit: ChatDeltaBatch = { cursor: '11', changes: [{ type: 'message.updated', data: { message: edited } }] };
      await history.receive(ROOM, edit, '10'); expect((await history.page(ROOM, '')).messages[0].content[0].text).assertEqual('edited');
      const deleted = message(); deleted.deleted = true; deleted.revision = 3;
      const tombstone: ChatDeltaBatch = { cursor: '12', changes: [{ type: 'message.deleted', data: { message: deleted } }] };
      await history.receive(ROOM, tombstone, '11'); await history.shutdown();
      const restarted = new ChatHistory('account', api, disk, (): boolean => true, (): string => 'next');
      expect((await restarted.offline(ROOM, ''))?.messages[0].deleted).assertTrue();
      const otherAccount = new ChatHistory('other', api, disk, (): boolean => true, (): string => 'next');
      expect(await otherAccount.offline(ROOM, '') === null).assertTrue();
    });
    it('a_failed_cache_write_keeps_the_previous_file_whole_and_does_not_block_messages', 0, async () => {
      const disk = new ChatMemoryHistory();
      const api = new ChatServerApi(async (path: string, _method: string): Promise<Object> => {
        if (path.endsWith('/snapshot')) { const snap = snapshot(); snap.messages = [message()]; snap.cursor = '10'; return snap; } return [message()];
      });
      const history = new ChatHistory('account', api, disk, (): boolean => true, (): string => 'generation'); await history.page(ROOM, '', '', true); await history.flush();
      disk.fail = true; const edited = message(); edited.revision = 2;
      const batch: ChatDeltaBatch = { cursor: '11', changes: [{ type: 'message.updated', data: { message: edited } }] };
      await history.receive(ROOM, batch, '10'); await history.flush();
      expect(history.cursor(ROOM)).assertEqual('11'); expect(Array.from(disk.states.values())[0].cursor).assertEqual('10');
    });
    it('explicit_lost_membership_purges_durable_room_before_offline_read', 0, async () => {
      const disk = new ChatMemoryHistory(); let revoked = false;
      const api = new ChatServerApi(async (path: string, _method: string): Promise<Object> => {
        if (revoked) throw new ChatHttpError(403);
        if (path.endsWith('/snapshot')) { const snap = snapshot(); snap.messages = [message()]; snap.cursor = '10'; return snap; } return [message()];
      });
      const history = new ChatHistory('account', api, disk, (): boolean => true, (): string => 'generation'); await history.page(ROOM, '', '', true); revoked = true;
      try { await history.page(ROOM, '', '', true); } catch (_) {}
      expect(await history.offline(ROOM, '') === null).assertTrue();
    });
    it('shutdown_drains_outbox_despite_history_error_and_is_reentrant_idempotent', 0, async () => {
      const disk = new ChatDeferredOutbox();
      const api = new ChatServerApi(async (path: string, _method: string): Promise<Object> => {
        if (path === '/v1/me') return identity(); if (path.endsWith('/snapshot')) return snapshot(); return [];
      });
      const store = new ChatStore('account', api, disk); await store.loadConversations(); await store.open(ROOM);
      store.attachHistory(new FailingChatHistory('account',api,new ChatMemoryHistory(),(): boolean => true,(): string => 'generation'));
      const body: ChatSendBody = { operationId:'shutdown-send', content:[{type:'text',text:'hello'}],mentions:[] };
      const sending = store.send(body); await disk.started;
      let reentrant: Promise<void> | null = null; store.onChanged((): void => { reentrant=store.shutdown(); });
      const shutdown=store.shutdown(); expect(shutdown===store.shutdown()).assertTrue(); expect(shutdown===reentrant).assertTrue();
      let settled=false; const observed=shutdown.catch((): void => { settled=true; });
      await Promise.resolve(); await Promise.resolve(); expect(settled).assertFalse();
      disk.finish(); await sending; await observed; expect(settled).assertTrue();
    });
    it('advertises join control only to Chat Server and keeps it after refreshing auth', 0, async () => {
      const auth = new ChatServiceAuth(), http = new ChatServiceHttp();
      const current = (): boolean => true;
      const chat = createAuthenticatedCloudRequest(auth, 'https://chat.example.test', '/v1/', current, http);
      const share = createAuthenticatedCloudRequest(auth, 'https://share.example.test', '/api/', current, http);
      http.responses = [{ statusCode: 401, body: '' },
        { statusCode: 409, body: '{"error":{"code":"ORG_MEMBERSHIP_REQUIRED"}}' }, { statusCode: 200, body: '{}' }];
      let code = '';
      try { await chat('/v1/conversations/' + ROOM + '/join-requests/' + MESSAGE + '/decide', 'POST', undefined, SELF); }
      catch (error) { if (error instanceof ChatHttpError) code = error.code; }
      await share('/api/shares', 'POST');
      expect(code).assertEqual('ORG_MEMBERSHIP_REQUIRED');
      expect(http.calls.length).assertEqual(3);
      expect(http.calls[0].headers['X-Chat-Join-Control']).assertEqual('1');
      expect(http.calls[1].headers['X-Chat-Join-Control']).assertEqual('1');
      expect(http.calls[1].headers['X-Chat-Actor']).assertEqual(SELF);
      expect(http.calls[2].headers['X-Chat-Join-Control'] === undefined).assertTrue();
    });
    it('official_share_factory_uses_build_origin_realm_refresh_and_public_resolution_without_token',0,async()=>{
      const auth=new ChatServiceAuth(), http=new ChatServiceHttp(), shareId='BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB';
      const scope:ChatInviteServiceScope={region:'cn',realm:'global',current:():boolean=>true};
      const service=createOfficialChatInviteShares(auth,scope,http);
      const receipt:Record<string,Object>={};receipt['schemaVersion']=1;receipt['kind']='chat-invite';receipt['includeAttribution']=true;receipt['shareId']=shareId;receipt['url']=`https://share.cindy.com.cn/chat-invite/${shareId}`;
      http.responses=[{statusCode:401,body:''},{statusCode:200,body:JSON.stringify(receipt)},{statusCode:200,body:'{"token":"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"}'}];
      expect(await service.create(ROOM,'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA',SELF)).assertEqual(receipt['url'] as string);
      expect(auth.refreshes).assertEqual(1);expect(http.calls[0].headers['Authorization']).assertEqual('Bearer old-token');expect(http.calls[1].headers['Authorization']).assertEqual('Bearer fresh-token');
      expect((JSON.parse(http.calls[1].body) as Record<string,Object>)['authRealm']).assertEqual('global');
      expect(http.calls[1].url).assertEqual('https://share.cindy.com.cn/api/shares');expect(http.calls[1].privateEndpoint).assertTrue();expect(http.calls[1].timeout).assertEqual(20000);
      const parsed=parseChatInviteReference(`https://untrusted.example/chat-invite/${shareId}`);await service.resolve(parsed.shareId);
      expect(http.calls[2].url).assertEqual(`https://share.cindy.com.cn/api/chat-invites/${shareId}/token`);
      expect(Object.keys(http.calls[2].headers).length).assertEqual(0);
    });
    it('share_factory_rejects_account_change_before_exposing_invitation_receipt',0,async()=>{
      const http=new ChatServiceHttp();let current=true;
      const scope:ChatInviteServiceScope={region:'global',realm:'global',current:():boolean=>current};
      const service=createOfficialChatInviteShares(new ChatServiceAuth(),scope,http);
      http.responses=[{statusCode:200,body:'{}'}];http.beforeResponse=():void=>{current=false;};
      let rejected=false;try{await service.create(ROOM,'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA',SELF);}catch(_){rejected=true;}
      expect(rejected).assertTrue();expect(http.calls.length).assertEqual(1);
    });
    it('list_only_socket_subscribes_actor_and_stops_head_reads_when_list_hidden',0,async()=>{
      let listReads=0;
      const api=new ChatServerApi(async(path:string,_method:string):Promise<Object>=>{
        if(path.includes('/changes?')){const result:Record<string,Object>={};result['head']='10';return result;}
        if(path==='/v1/me')return identity();if(path.startsWith('/v1/conversations?'))listReads++;return [];
      });
      const store=new ChatStore('account',api,new ChatMemoryStorage()),clock=new ChatTestClock(),socket=new ChatTestSocket();
      const subscription=new ChatSubscription(store,'https://chat.cindy.app',async():Promise<string|null>=>'token',():boolean=>true,():WsAdapter=>socket,clock);
      subscription.setListVisible(true);subscription.start();await chatMicrotasks();
      const ready:Record<string,Object>={};ready['type']='ready';ready['actorId']=SELF;socket.receive(ready);await chatMicrotasks();
      expect(store.page===null).assertTrue();expect(socket.sent.some((f:Record<string,Object>):boolean=>f['type']==='subscribe'&&f['scope']===`actor:${SELF}`)).assertTrue();
      const before=listReads;
      const hints:ChatDelta[]=[{type:'work.available'}],hintFrame:Record<string,Object>={};hintFrame['type']='changes';hintFrame['scope']=`actor:${SELF}`;hintFrame['cursor']='11';hintFrame['changes']=hints;socket.receive(hintFrame);await chatMicrotasks();expect(listReads).assertEqual(before);
      clock.tick();await chatMicrotasks();expect(listReads).assertEqual(before+1);
      subscription.setListVisible(false);clock.tick();await chatMicrotasks();expect(listReads).assertEqual(before+1);subscription.stop();expect(clock.repeats.size).assertEqual(0);
    });
    it('actor_read_event_refreshes_group_unread_even_without_room_head_change',0,async()=>{
      let alreadyRead=false;
      const incoming=message();incoming.authorId='00000000-0000-4000-8000-000000000004';
      const api=new ChatServerApi(async(path:string,_method:string):Promise<Object>=>{
        if(path==='/v1/me')return identity();
        if(path.startsWith('/v1/conversations?'))return [snapshot().room];
        if(path.endsWith('/snapshot')){const value=snapshot();value.messages=[incoming];if(alreadyRead)value.reads=[{thread_key:'main',read_seq:incoming.seq}];return value;}return [];
      });
      const store=new ChatStore('account',api,new ChatMemoryStorage());await store.loadConversations();await store.loadSummaries([]);expect(store.summaries[0].unread).assertEqual(1);
      alreadyRead=true;const batch:ChatDeltaBatch={cursor:'12',changes:[{type:'read.changed',entityId:ROOM}]};await store.actorChanged(batch,true);await store.loadSummaries([]);expect(store.summaries[0].unread).assertEqual(0);
    });
    it('projects the latest visible main chat message as plain text after a summary read recovers', 0, async () => {
      const group = snapshot();
      const bot = '00000000-0000-4000-8000-000000000004';
      group.members.push({ id: bot, kind: 'bot', name: 'assistant', state: 'joined', ownerActorId: SELF, role: 'member', assistant: true });
      const main = message();
      main.content = [{ type: 'text', text: '## **Ready**\n\n- [Review](https://example.org) `build` ![image](https://example.org/a.png)' }];
      const reply = message();
      reply.id = ROOM;
      reply.seq = '90071992547409930002';
      reply.threadRootId = main.id;
      reply.content = [{ type: 'text', text: 'Newer topic reply' }];
      const notice = message();
      notice.id = bot;
      notice.seq = '90071992547409930003';
      notice.authorId = bot;
      notice.author = { name: 'assistant', kind: 'bot' };
      notice.origin = 'bot';
      notice.content = [{ type: 'card', namespace: 'cindy.group-assistant', schemaRevision: 1, fallback: 'Private notice',
        data: { 'type': 'executor_unavailable', 'requesterId': ROOM, 'reason': 'offline' } }];
      group.messages = [reply, main, notice];
      let failed = true;
      const api = new ChatServerApi(async (path: string, _method: string): Promise<Object> => {
        if (path === '/v1/me') return identity();
        if (path.startsWith('/v1/conversations?')) return [group.room];
        if (path.endsWith('/snapshot')) {
          if (failed) throw new Error('SOURCE_OFFLINE');
          return group;
        }
        return [];
      });
      let now = 0;
      const store = new ChatStore('account', api, new ChatMemoryStorage(), (): string => 'Attachment', (): number => now);
      await store.loadConversations();
      await store.loadSummaries([]);
      expect(homeGroups([], store.rooms, store.summaries, '', store.summaryFailures)[0].previewUnavailable).assertTrue();
      failed = false;
      now += 5000;
      await store.loadSummaries([ROOM]);
      const row = homeGroups([], store.rooms, store.summaries, '', store.summaryFailures)[0];
      expect(row.preview).assertEqual('self: Ready Review build image');
      expect(row.previewUnavailable).assertFalse();
      expect(row.unread).assertEqual(0);
    });
    it('loads the twenty-first group on the same page in batches of four and reuses the matching heads', 0, async () => {
      const snapshots = new Map<string, ChatSnapshot>();
      for (let index = 0; index < 21; index++) {
        const value = snapshot();
        value.room.id = '00000000-0000-4000-8000-' + String(index + 10).padStart(12, '0');
        snapshots.set(value.room.id, value);
      }
      const rooms = Array.from(snapshots.values()).map((value: ChatSnapshot) => value.room);
      let inFlight = 0;
      let maximum = 0;
      let reads = 0;
      const api = new ChatServerApi(async (path: string, _method: string): Promise<Object> => {
        if (path === '/v1/me') return identity();
        if (path.startsWith('/v1/conversations?')) return rooms;
        if (path.endsWith('/snapshot')) {
          reads++;
          maximum = Math.max(maximum, ++inFlight);
          await Promise.resolve();
          inFlight--;
          return snapshots.get(path.split('/')[3])!;
        }
        return [];
      });
      const store = new ChatStore('account', api, new ChatMemoryStorage());
      await store.loadConversations();
      await store.loadSummaries([]);
      expect(store.summaries.some(summary => summary.roomId === rooms[20].id)).assertTrue();
      expect(maximum).assertEqual(4);
      await store.loadConversations();
      await store.loadSummaries([]);
      expect(reads).assertEqual(21);
    });
    it('uses attachment captions and localized defaults only when the group message has no text', 0, async () => {
      const group = snapshot();
      const latest = message();
      latest.content = [{ type: 'media', mediaId: ROOM, caption: ' example.png ' }, { type: 'media', mediaId: SELF }];
      group.messages = [latest];
      const api = new ChatServerApi(async (path: string, _method: string): Promise<Object> => {
        if (path === '/v1/me') return identity();
        if (path.startsWith('/v1/conversations?')) return [group.room];
        if (path.endsWith('/snapshot')) return group;
        return [];
      });
      const store = new ChatStore('account', api, new ChatMemoryStorage(), (): string => '附件');
      await store.loadConversations();
      await store.loadSummaries([]);
      expect(store.summaries[0].text).assertEqual('self: example.png, 附件');
      latest.content.unshift({ type: 'text', text: '**Review**' });
      group.room.revision++;
      await store.loadSummaries([ROOM]);
      expect(store.summaries[0].text).assertEqual('self: Review');
    });
    it('refreshes the list while a summary is blocked and rereads the latest head', 0, async () => {
      const old = snapshot();
      old.room.head = '1';
      const current = snapshot();
      current.room.head = '2';
      current.room.name = 'Renamed';
      current.messages = [message()];
      let listed = old.room;
      let started = (): void => {};
      const firstRead = new Promise<void>((resolve) => { started = resolve; });
      let release = (_snapshot: ChatSnapshot): void => {};
      const oldResponse = new Promise<ChatSnapshot>((resolve) => { release = resolve; });
      let reads = 0;
      let lists = 0;
      const api = new ChatServerApi(async (path: string, _method: string): Promise<Object> => {
        if (path === '/v1/me') return identity();
        if (path.startsWith('/v1/conversations?')) { lists++; return [listed]; }
        if (path.endsWith('/snapshot')) {
          reads++;
          if (reads === 1) { started(); return oldResponse; }
          return current;
        }
        return [];
      });
      const store = new ChatStore('account', api, new ChatMemoryStorage());
      let firstListReturned = false;
      const firstList = store.loadConversations().then((): void => { firstListReturned = true; });
      await firstRead;
      await chatMicrotasks();
      expect(firstListReturned).assertTrue();
      await firstList;
      listed = current.room;
      await store.loadConversations();
      expect(lists).assertEqual(2);
      expect(store.rooms[0].name).assertEqual('Renamed');
      expect(reads).assertEqual(1);
      let publishedOldSummary = false;
      store.onChanged((): void => {
        if (store.summaries.some(summary => !summary.text)) publishedOldSummary = true;
      });
      release(old);
      await store.loadSummaries([]);
      expect(publishedOldSummary).assertFalse();
      expect(reads).assertEqual(2);
      expect(store.summaries[0].head).assertEqual('2');
      expect(store.summaries[0].text).assertEqual('self: hello');
    });
    it('paces failing summaries per room and honors Retry-After on existing triggers', 0, async () => {
      const group = snapshot();
      let now = 1000;
      let reads = 0;
      const api = new ChatServerApi(async (path: string, _method: string): Promise<Object> => {
        if (path === '/v1/me') return identity();
        if (path.startsWith('/v1/conversations?')) return [group.room];
        if (path.endsWith('/snapshot')) {
          reads++;
          if (reads === 1) throw new ChatHttpError(429, 8000);
          if (reads === 2) throw new Error('SOURCE_OFFLINE');
          return group;
        }
        return [];
      });
      const store = new ChatStore('account', api, new ChatMemoryStorage(), (): string => 'Attachment', (): number => now);
      await store.loadConversations();
      await store.loadSummaries([]);
      now = 7999;
      await store.loadConversations();
      await store.loadSummaries([ROOM]);
      expect(reads).assertEqual(1);
      now = 8000;
      await store.loadSummaries([ROOM]);
      expect(reads).assertEqual(2);
      now = 17999;
      await store.loadSummaries([ROOM]);
      expect(reads).assertEqual(2);
      now = 18000;
      await store.loadSummaries([ROOM]);
      expect(reads).assertEqual(3);
      expect(store.summaryFailures.has(ROOM)).assertFalse();
    });
    it('authoritative_invite_revocation_survives_public_share_cleanup_failure',0,async()=>{
      let posts=0,actor='';
      const api=new ChatServerApi(async(path:string,method:string,_body?:Object,asActor?:string):Promise<Object>=>{
        if(path==='/v1/me')return identity();if(path.endsWith('/snapshot'))return snapshot();
        if(method==='POST'&&path.endsWith('/invite-links/revoke')){posts++;actor=asActor??'';const result:Record<string,Object>={};result['revoked']=true;return result;}return [];
      });
      const store=new ChatStore('account',api,new ChatMemoryStorage());await store.loadConversations();await store.open(ROOM);
      await store.revokeInvite(new FailingShareCleanup(),'https://share.cindy.app/chat-invite/BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB','revoke-id');
      expect(posts).assertEqual(1);expect(actor).assertEqual(SELF);
    });
    it('actor_scope_event_refreshes_companion_directory_without_open_detail',0,async()=>{
      let updated=false;
      const companion:ChatActor={id:MESSAGE,kind:'bot',externalId:'owned-bot',name:'Companion',homeDeviceId:'real-home'};
      const api=new ChatServerApi(async(path:string,_method:string):Promise<Object>=>{
        if(path.includes('/changes?')){const result:Record<string,Object>={};result['head']='10';return result;}
        if(path==='/v1/me')return identity();if(path==='/v1/actors')return updated?[companion]:[];return [];
      });
      const store=new ChatStore('account',api,new ChatMemoryStorage()),clock=new ChatTestClock(),socket=new ChatTestSocket();
      const subscription=new ChatSubscription(store,'https://chat.cindy.app',async():Promise<string|null>=>'token',():boolean=>true,():WsAdapter=>socket,clock);
      subscription.setListVisible(true);subscription.start();await chatMicrotasks();const ready:Record<string,Object>={};ready['type']='ready';ready['actorId']=SELF;socket.receive(ready);await chatMicrotasks();
      expect(store.actors.length).assertEqual(0);updated=true;
      const changes:ChatDelta[]=[{type:'actor.updated',entityId:MESSAGE}],frame:Record<string,Object>={};frame['type']='changes';frame['scope']=`actor:${SELF}`;frame['cursor']='11';frame['changes']=changes;
      socket.receive(frame);await chatMicrotasks();expect(store.page===null).assertTrue();expect(store.actors[0].id).assertEqual(MESSAGE);
      expect(socket.sent.some((f:Record<string,Object>):boolean=>f['type']==='ack'&&f['scope']===`actor:${SELF}`&&f['cursor']==='11')).assertTrue();subscription.stop();
    });
    it('canonical_invite_links_parse_without_platform_url_runtime_and_reject_authority_ambiguity',0,()=>{
      const share='BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB';
      const accepted:string[]=[`https://share.cindy.com.cn/chat-invite/${share}`,`邀请 https://untrusted.example/chat-invite/${share}.`,`http://localhost:8080/chat-invite/${share}`,`http://[::1]/chat-invite/${share}`];
      accepted.forEach((input:string):void=>{expect(parseChatInviteReference(input).shareId).assertEqual(share);});
      const rejected:string[]=[`https://user:password@share.cindy.app/chat-invite/${share}`,`https://share.cindy.app/chat-invite/${share}?token=x`,`https://share.cindy.app/chat-invite/${share}#x`,`http://untrusted.example/chat-invite/${share}`,`https://share.cindy.app:70000/chat-invite/${share}`,`https://a.example/chat-invite/${share} https://b.example/chat-invite/${share}`];
      rejected.forEach((input:string):void=>{let failed=false;try{parseChatInviteReference(input);}catch(_){failed=true;}expect(failed).assertTrue();});
    });
    it('cloud_shutdown_waits_registered_host_write_drain_before_credential_cleanup',0,async()=>{
      const api=new ChatServerApi(async(_path:string,_method:string):Promise<Object>=>[]),store=new ChatStore('account',api,new ChatMemoryStorage());
      let finish:()=>void=():void=>{};const child=new Promise<void>((resolve)=>{finish=resolve;});
      store.registerOwnedDrain(():Promise<void>=>child);let settled=false;
      const closing=store.shutdown().then(():void=>{settled=true;});await Promise.resolve();await Promise.resolve();expect(settled).assertFalse();finish();await closing;expect(settled).assertTrue();
    });
    it('host_group_directory_preserves_real_channel_and_rechecks_create_capability',0,async()=>{
      let disabled=false,writes=0;const devices:string[]=[];
      const adapter=new ChatResourceAdapter(async(device:string,channel:string,_args:Object[]):Promise<Object|undefined>=>{
        devices.push(device);const output:Record<string,Object>={};
        if(channel.endsWith(':manifest')){
          const action:ChatResourceAction={id:'create',disabled};const collection:Record<string,Object>={};collection['id']='bot-groups';collection['resourceKind']='bot-group';collection['actions']=[action];output['collections']=[collection];return output;
        }
        if(channel.endsWith(':list')){
          const ref:ChatResourceRef={collectionId:'bot-groups',kind:'bot-group',id:ROOM},display:Record<string,Object>={},row:Record<string,Object>={};display['title']='Host group';row['ref']=ref;row['display']=display;row['revision']='1';output['collectionId']='bot-groups';output['items']=[row];return output;
        }
        writes++;return output;
      },'real-computer');
      const directory=new ChatHostDirectory(adapter,'zh-CN',():boolean=>true);await directory.refresh();expect(directory.items[0].title).assertEqual('Host group');expect(directory.canCreate).assertTrue();
      disabled=true;let refused=false;try{await adapter.create('New group',[]);}catch(_){refused=true;}
      expect(refused).assertTrue();expect(writes).assertEqual(0);expect(devices.every((id:string):boolean=>id==='real-computer')).assertTrue();directory.dispose();
    });
    it('home_scope_captures_account_epoch_even_if_root_mutable_predicate_becomes_true_again',0,()=>{
      const identity=new ChatTestHomeIdentity(),current=captureChatHomeAccount(identity,():boolean=>true);
      expect(current()).assertTrue();identity.value='new-account';identity.version=2;expect(current()).assertFalse();
      identity.value='old-account';identity.version=3;expect(current()).assertFalse();
    });
    // Production refresh -> visible attachment rows: previous parser discarded the
    // only content of these messages. bot-group-chat.md §3.1 requires sent order,
    // pending placeholders and no inferred task/workdir access. Unit, no I/O/waits;
    // existing cloud media tests never exercise the original host resource payload.
    it('host_attachment_only_refresh_preserves_order_states_and_opaque_media_context',0,async()=>{
      const imageRef='cindy-media://item?sessionId=lane-1&workdir=%2Fwork%2Fa%20b&remoteHostId=ssh-host';
      const fileRef='xdt-file://open?path=%2Fwork%2Freport.pdf&sessionId=lane-1&workdir=%2Fwork&remoteHostId=ssh-host';
      const image:Record<string,Object>={};image['id']='image';image['name']='Photo';image['category']='image';image['mimeType']='image/png';image['url']=imageRef;image['size']=100;
      const file:Record<string,Object>={};file['id']='file';file['name']='Report.pdf';file['category']='pdf';file['mimeType']='application/pdf';file['url']=fileRef;
      const pending:Record<string,Object>={};pending['id']='pending';pending['name']='';pending['category']='file';pending['state']='loading';
      const unavailable:Record<string,Object>={};unavailable['id']='unavailable';unavailable['name']='Unavailable';unavailable['state']='unavailable';
      const unsafe:Record<string,Object>={};unsafe['id']='unsafe';unsafe['name']='Unsupported';unsafe['url']='file:///private/secret';
      const row:Record<string,Object>={};row['id']=MESSAGE;row['content']='';row['sequence']=1;row['createdAt']=100;row['kind']='message';row['authorKind']='user';row['authorName']='Person';row['attachments']=[image,file,pending,unavailable,unsafe];
      const deleted=JSON.parse(JSON.stringify(row)) as Record<string,Object>;deleted['id']='deleted-message';deleted['deleted']=true;deleted['sequence']=2;
      const data:Record<string,Object>={};data['messages']=[row,deleted];const block:ChatResourceBlock={primitive:'bot-group-chat',data};
      const ref:ChatResourceRef={collectionId:'bot-groups',kind:'bot-group',id:ROOM};const resource:ChatResource={ref,blocks:[block]};
      const devices:string[]=[];
      const adapter=new ChatResourceAdapter(async(device:string,_channel:string,_args:Object[]):Promise<Object|undefined>=>{devices.push(device);return resource;},'real-host');
      const store=new ChatResourceStore('owner',ROOM,adapter,new ChatTestHostDisk());await store.refresh();
      expect(store.messages.length).assertEqual(2);expect(store.messages[0].content).assertEqual('');
      const items=store.messages[0].attachments;expect(items.map((a:ChatHostAttachment):string=>a.id).join(',')).assertEqual('image,file,pending,unavailable,unsafe');
      expect(items[0].reference).assertEqual(imageRef);expect(items[1].reference).assertEqual(fileRef);
      expect(items[2].state).assertEqual('loading');expect(items[2].name).assertEqual('');expect(items[3].state).assertEqual('unavailable');
      expect(items[4].reference).assertEqual('');expect(store.messages[1].attachments.length).assertEqual(0);
      expect(devices[0]).assertEqual('real-host');await store.shutdown();
    });
    // Production queue: one visible picture duplicated across rows must not cause
    // duplicate desktop uploads; thumbnail bytes must never satisfy original reads.
    // Minimal concurrency fixture: two active keys and one queued key. Unit, fake I/O.
    it('host_media_queue_coalesces_bounds_transfers_and_separates_thumbnail_from_original',0,async()=>{
      const calls:ChatTestMediaCall[]=[],finish:Array<(value:string)=>void>=[];
      const queue=new ChatHostThumbnailQueue((device:string,reference:string,thumbnail:boolean):Promise<string>=>{
        calls.push({device,reference,thumbnail});return new Promise<string>((resolve)=>{finish.push(resolve);});
      },():boolean=>true,():number=>1000);
      const first=queue.request('real-host','cindy-media://photo',true),duplicate=queue.request('real-host','cindy-media://photo',true);
      const original=queue.request('real-host','cindy-media://photo',false),next=queue.request('real-host','cindy-media://next',true);
      expect(calls.length).assertEqual(2);finish[0]('https://owned/thumb');
      expect(await first).assertEqual('https://owned/thumb');expect(await duplicate).assertEqual('https://owned/thumb');
      expect(calls.length).assertEqual(3);expect(calls[1].thumbnail).assertFalse();expect(calls[2].reference).assertEqual('cindy-media://next');
      finish[1]('https://owned/original');finish[2]('https://owned/next');
      expect(await original).assertEqual('https://owned/original');await next;
      expect(await queue.request('real-host','cindy-media://photo',true)).assertEqual('https://owned/thumb');expect(calls.length).assertEqual(3);queue.release();
    });
    // A fast scroll/account change while native transfers wait must neither start
    // queued invisible work nor publish a former owner's URL. Unit, manual promises.
    it('host_media_queue_discards_hidden_queue_and_late_account_results',0,async()=>{
      let current=true,wanted=true;const finish:Array<(value:string)=>void>=[];let calls=0;
      const queue=new ChatHostThumbnailQueue((_device:string,_reference:string,_thumbnail:boolean):Promise<string>=>{
        calls++;return new Promise<string>((resolve)=>{finish.push(resolve);});
      },():boolean=>current);
      const first=queue.request('host','cindy-media://one',true).then(():boolean=>false,():boolean=>true);
      const second=queue.request('host','cindy-media://two',true).then(():boolean=>false,():boolean=>true);
      const hidden=queue.request('host','cindy-media://hidden',true,():boolean=>wanted).then(():boolean=>false,():boolean=>true);
      wanted=false;current=false;finish[0]('https://former-account/one');
      expect(await first).assertTrue();expect(await hidden).assertTrue();expect(calls).assertEqual(2);
      queue.release();expect(await second).assertTrue();finish[1]('https://former-account/two');
    });
    // User retry must escape both passive failure cooldown and a cached URL rejected
    // by native Image decoding; passive scrolling must not bypass the cooldown.
    // Production queue, one address, no clock/network waits (unit).
    it('host_media_explicit_retry_invalidates_failed_and_decoding_failed_cached_url',0,async()=>{
      let calls=0,broken=true;
      const queue=new ChatHostThumbnailQueue(async(_device:string,_reference:string,_thumbnail:boolean):Promise<string>=>{
        calls++;if(broken)throw new Error('MEDIA_UNAVAILABLE');return 'https://owned/retry-'+calls;
      },():boolean=>true,():number=>1000);
      expect(await queue.request('host','cindy-media://one',true).then(():boolean=>false,():boolean=>true)).assertTrue();
      expect(await queue.request('host','cindy-media://one',true).then(():boolean=>false,():boolean=>true)).assertTrue();expect(calls).assertEqual(1);
      broken=false;expect(await queue.retry('host','cindy-media://one',true)).assertEqual('https://owned/retry-2');
      expect(await queue.request('host','cindy-media://one',true)).assertEqual('https://owned/retry-2');
      expect(await queue.retry('host','cindy-media://one',true)).assertEqual('https://owned/retry-3');expect(calls).assertEqual(3);
      queue.release();expect(await queue.request('host','cindy-media://one',true).then(():boolean=>false,():boolean=>true)).assertTrue();expect(calls).assertEqual(3);
    });
    // Home replaces its temporary-object lease on background. A quick foreground
    // resume must not re-publish deleted old URLs or let old finalizers remove a new
    // same-key job. Unit: one reference, manually settled native promises.
    it('host_media_background_reset_fences_inflight_and_keeps_new_same_key_request',0,async()=>{
      const finish:Array<(value:string)=>void>=[];let calls=0;
      const queue=new ChatHostThumbnailQueue((_device:string,_reference:string,_thumbnail:boolean):Promise<string>=>{
        calls++;return new Promise<string>((resolve)=>{finish.push(resolve);});
      },():boolean=>true);
      const old=queue.request('host','cindy-media://one',true).then(():boolean=>false,():boolean=>true);
      queue.reset();const fresh=queue.request('host','cindy-media://one',true);finish[0]('https://deleted-old-lease/one');expect(await old).assertTrue();
      const same=queue.request('host','cindy-media://one',true);expect(calls).assertEqual(2);
      finish[1]('https://new-lease/one');expect(await fresh).assertEqual('https://new-lease/one');expect(await same).assertEqual('https://new-lease/one');
      queue.reset();const afterReset=queue.request('host','cindy-media://one',true);expect(calls).assertEqual(3);finish[2]('https://another-lease/one');
      expect(await afterReset).assertEqual('https://another-lease/one');queue.release();
    });
    // Production draft book used by the native workspace. Regression: text-only
    // equality/page-object checks erased new files or restored a sent away-thread
    // draft as a fresh UUID intent. Minimal two keys/two files; unit, no I/O.
    it('draft_handoff_consumes_exact_away_snapshot_and_preserves_new_edits',0,()=>{
      const book=new ChatDraftBook(),sent=emptyChatDraft();sent.text='A';sent.revision=1;
      sent.attachments=[{type:'media',mediaId:'old-file'}];sent.mentions=[SELF];sent.mentionAll=true;sent.quoteId=MESSAGE;
      book.write('account/main',sent);
      const edited=book.read('account/main');edited.text='B';edited.revision=2;edited.attachments.push({type:'media',mediaId:'new-file'});
      edited.mentions=['new-mention'];edited.mentionAll=false;edited.mentionRevision=1;edited.quoteId='new-quote';edited.quoteRevision=1;
      book.write('account/main',edited);const other=emptyChatDraft();other.text='other thread';book.write('account/thread',other);
      const next=book.consume('account/main',sent);
      expect(next.text).assertEqual('B');expect(next.attachments.length).assertEqual(1);expect(next.attachments[0].mediaId).assertEqual('new-file');
      expect(next.quoteId).assertEqual('new-quote');expect(next.mentions[0]).assertEqual('new-mention');expect(book.read('account/thread').text).assertEqual('other thread');
      book.write('unchanged',sent);const cleared=book.consume('unchanged',sent);expect(cleared.text).assertEqual('');expect(cleared.attachments.length).assertEqual(0);expect(cleared.mentions.length).assertEqual(0);expect(cleared.quoteId).assertEqual('');
      const retyped:ChatDraftText={text:'A',revision:2};expect(consumeChatDraftText(retyped,sent).text).assertEqual('A');
    });
    // Original host send + real durable ownership callback. A timeout followed by
    // unknown-state write failure previously left a fresh-send composer with a
    // second clientId. New text entered during first persistence must remain.
    it('host_unknown_write_failure_hands_off_once_and_retry_keeps_original_id_body',0,async()=>{
      const disk=new ChatFailingHostDisk();disk.failAt=2;
      const sent:ChatDraftText={text:'A',revision:1};let draft:ChatDraftText={text:'A',revision:1},handoffs=0;
      disk.beforeWrite=(count:number):void=>{if(count===1)draft={text:'B',revision:2};};
      const bodies:string[]=[];
      const store=hostSendFixture(disk,async(input:Record<string,Object>):Promise<Object|undefined>=>{
        bodies.push(JSON.stringify(input));if(bodies.length===1)throw new Error('NETWORK_TIMEOUT');return undefined;
      });await store.refresh();let failed=false;
      try{await store.send(sent.text,[],'original-client-id',[],():void=>{handoffs++;draft=consumeChatDraftText(draft,sent);});}catch(_){failed=true;}
      expect(failed).assertTrue();expect(handoffs).assertEqual(1);expect(draft.text).assertEqual('B');expect(store.pending[0].clientId).assertEqual('original-client-id');expect(store.pending[0].state).assertEqual('unknown');
      await store.retry('original-client-id');expect(bodies.length).assertEqual(2);expect(bodies[0]).assertEqual(bodies[1]);expect(store.pending.length).assertEqual(0);expect(handoffs).assertEqual(1);await store.shutdown();
    });
    // Cloud send transfers ownership before waiting for the network. Switching to
    // another real Store thread during the request cannot restore an old draft;
    // a failed unknown-state write still leaves exactly the original pending ID.
    it('cloud_unknown_write_failure_consumes_old_thread_draft_before_rpc_and_preserves_new_thread',0,async()=>{
      const disk=new ChatFailingOutbox();disk.failAt=2;const book=new ChatDraftBook(),sent=emptyChatDraft();sent.text='A';sent.revision=1;book.write('main',sent);
      let rejectSend:(error:Error)=>void=(_error:Error):void=>{},started:()=>void=():void=>{};const start=new Promise<void>((resolve)=>{started=resolve;});const bodies:string[]=[];
      const store=cloudSendFixture(disk,(body:Object|undefined):Promise<Object>=>{
        bodies.push(JSON.stringify(body));if(bodies.length===1){started();return new Promise<Object>((_resolve,reject)=>{rejectSend=reject;});}return Promise.resolve(message());
      });await store.loadConversations();await store.open(ROOM);
      const body:ChatSendBody={operationId:'original-operation',content:[{type:'text',text:'A'}],mentions:[]};let handoffs=0;
      const sending=store.send(body,'',():void=>{handoffs++;book.consume('main',sent);}).then(():boolean=>false,():boolean=>true);
      await start;expect(book.read('main').text).assertEqual('');await store.open(ROOM,MESSAGE);
      const other=emptyChatDraft();other.text='new thread';book.write('thread',other);rejectSend(new Error('NETWORK_TIMEOUT'));
      expect(await sending).assertTrue();expect(book.read('main').text).assertEqual('');expect(book.read('thread').text).assertEqual('new thread');expect(handoffs).assertEqual(1);
      expect(store.pending[0].body.operationId).assertEqual('original-operation');expect(store.pending[0].state).assertEqual('unknown');
      await store.retry('original-operation');expect(bodies[0]).assertEqual(bodies[1]);expect(store.pending.length).assertEqual(0);await store.shutdown();
    });
    it('persisted_send_hands_off_even_when_the_store_closed_during_the_write',0,async()=>{
      let calls=0,handoffs=0;const cloudDisk=new ChatDeferredOutbox();
      const cloud=cloudSendFixture(cloudDisk,async():Promise<Object>=>{calls++;return message();});await cloud.loadConversations();await cloud.open(ROOM);
      const body:ChatSendBody={operationId:'closed-while-writing',content:[{type:'text',text:'A'}],mentions:[]};
      const sending=cloud.send(body,'',():void=>{handoffs++;});await cloudDisk.started;const closing=cloud.shutdown();
      expect(handoffs).assertEqual(0);cloudDisk.finish();await sending;await closing;expect(handoffs).assertEqual(1);
      const hostDisk=new ChatFailingHostDisk();const host=hostSendFixture(hostDisk,async():Promise<Object|undefined>=>{calls++;return undefined;});await host.refresh();
      hostDisk.beforeWrite=():void=>{void host.shutdown();};
      await host.send('A',[],'closed-host',[],():void=>{handoffs++;});await host.shutdown();expect(handoffs).assertEqual(2);expect(calls).assertEqual(0);
    });
    // Both real Stores: a failed first write dispatches nothing, never consumes a
    // draft, and cannot leave a phantom retry row alongside a later new intent.
    it('initial_outbox_failure_does_not_handoff_or_leave_retryable_host_or_cloud_intent',0,async()=>{
      let calls=0,handoffs=0;const cloudDisk=new ChatFailingOutbox();cloudDisk.failAt=1;
      const cloud=cloudSendFixture(cloudDisk,async():Promise<Object>=>{calls++;return message();});await cloud.loadConversations();await cloud.open(ROOM);
      const body:ChatSendBody={operationId:'not-dispatched',content:[{type:'text',text:'A'}],mentions:[]};
      let cloudFailed=false;try{await cloud.send(body,'',():void=>{handoffs++;});}catch(_){cloudFailed=true;}
      const hostDisk=new ChatFailingHostDisk();hostDisk.failAt=1;const host=hostSendFixture(hostDisk,async():Promise<Object|undefined>=>{calls++;return undefined;});await host.refresh();
      let hostFailed=false;try{await host.send('A',[],'not-dispatched',[],():void=>{handoffs++;});}catch(_){hostFailed=true;}
      expect(cloudFailed&&hostFailed).assertTrue();expect(calls).assertEqual(0);expect(handoffs).assertEqual(0);expect(cloud.pending.length).assertEqual(0);expect(host.pending.length).assertEqual(0);
      let drainFailed=false;try{await cloud.shutdown();}catch(_){drainFailed=true;}expect(drainFailed).assertTrue();await host.shutdown();
    });
    // A confirmed server response is not made unknown/replayed when removing its
    // durable row fails. Draft ownership was already handed off, once per intent.
    it('accepted_host_and_cloud_receipts_do_not_become_unknown_after_cleanup_write_failure',0,async()=>{
      let calls=0,handoffs=0;const cloudDisk=new ChatFailingOutbox();cloudDisk.failAt=2;
      const cloud=cloudSendFixture(cloudDisk,async():Promise<Object>=>{calls++;return message();});await cloud.loadConversations();await cloud.open(ROOM);
      const body:ChatSendBody={operationId:'accepted',content:[{type:'text',text:'A'}],mentions:[]};
      try{await cloud.send(body,'',():void=>{handoffs++;});}catch(_){}
      const hostDisk=new ChatFailingHostDisk();hostDisk.failAt=2;const host=hostSendFixture(hostDisk,async():Promise<Object|undefined>=>{calls++;return undefined;});await host.refresh();
      try{await host.send('A',[],'accepted',[],():void=>{handoffs++;});}catch(_){}
      expect(cloud.pending.length).assertEqual(0);expect(host.pending.length).assertEqual(0);expect(cloud.error).assertEqual('OUTBOX_NOT_SAVED');expect(host.error).assertEqual('OUTBOX_NOT_SAVED');
      let refusals=0;try{await cloud.retry('accepted');}catch(_){refusals++;}try{await host.retry('accepted');}catch(_){refusals++;}
      expect(refusals).assertEqual(2);expect(calls).assertEqual(2);expect(handoffs).assertEqual(2);
      let drainFailed=false;try{await cloud.shutdown();}catch(_){drainFailed=true;}expect(drainFailed).assertTrue();await host.shutdown();
    });
  });
}
