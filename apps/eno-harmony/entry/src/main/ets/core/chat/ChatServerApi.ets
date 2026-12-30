import { CHAT_JOIN_NOTE_LIMIT, CHAT_JOIN_REQUEST_PAGE_LIMIT, ChatJoinReceipt, ChatJoinRequestPage, chatJoinControlEnabled } from './ChatJoinControl';
import { validGroupAddress } from './ChatInviteLink';
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { util } from '@kit.ArkTS';
import { chatGroupMemberName } from './groupCards';
import { ChatMember, ChatThreadPage, ChatExecution, ChatActor, ChatHttpError, ChatMe, ChatRoom, ChatSnapshot, ChatMessage, ChatRequest, ChatSendBody, ChatSendReceipt, ChatMedia, chatId, chatCursor, validateChatMessage, chatError, ChatDeltaBatch, ChatMentionsPage, ChatListState } from './ChatModels';

export interface ChatReactor { id: string; name: string }
interface ChatReactionRow { actor_id: string }
export const CHAT_REACTORS_LIMIT = 100;

export class ChatServerApi {
  private rosterRequests: Map<string, Promise<ChatMember[]>> = new Map();
  private request: ChatRequest;
  private joinControlCapability: boolean | undefined;
  constructor(request: ChatRequest) { this.request = request;}
  async listStates(after: string = ''): Promise<ChatListState[]> {
    return await this.request(`/v1/conversation-list-state?limit=100${after ? `&after=${chatId(after)}` : ''}`, 'GET') as ChatListState[];
  }
  async hide(room: string, hidden: boolean, expectedRevision: number, operationId: string): Promise<ChatListState> {
    const body: Record<string, Object> = {}; body['operationId']=operationId; body['hidden']=hidden; body['expectedRevision']=expectedRevision;
    return await this.request(`${this.room(room)}/list-state`, 'POST', body) as ChatListState;
  }
  async actorHead(actor: string): Promise<string> {
    try { const response = await this.request(`/v1/changes?scope=actor:${chatId(actor)}&after=0&limit=1`, 'GET') as Record<string, Object>; return chatCursor(response['head'] as string); }
    catch (e) { if (e instanceof ChatHttpError && e.code === 'RESET_REQUIRED') return '0'; throw e instanceof Error ? e : new Error('CHAT_UNAVAILABLE'); }
  }
  async allMessages(room: string, before: string = ''): Promise<ChatMessage[]> {
    const rows = await this.request(`${this.room(room)}/messages?all=true&limit=100${before ? `&before=${chatCursor(before)}` : ''}`, 'GET') as ChatMessage[];
    if (!Array.isArray(rows)) throw new Error('INVALID_CHAT_PAGE'); rows.forEach((m: ChatMessage): void => { validateChatMessage(m); }); return rows;
  }
  async topics(room: string, before: string): Promise<ChatThreadPage> {
    const suffix = before ? '&before=' + chatCursor(before) : '';
    const page = await this.request(this.room(room) + '/threads?limit=20&scope=all' + suffix, 'GET') as ChatThreadPage;
    if (!Array.isArray(page.threads)) throw new Error('INVALID_CHAT_RESPONSE');
    for (const row of page.threads) {
      if (row.root) validateChatMessage(row.root);
      if (row.latestReply) validateChatMessage(row.latestReply);
    }
    return page;
  }
  async executions(room: string): Promise<ChatExecution[]> {
    const rows = await this.request(this.room(room) + '/executions', 'GET') as ChatExecution[];
    if (!Array.isArray(rows)) throw new Error('INVALID_CHAT_RESPONSE');
    return rows;
  }
  async stopExecution(room: string, id: string, epoch: number, operation: string): Promise<void> {
    const body: Record<string, Object> = { 'operationId': operation + ':execution:' + chatId(id), 'action': 'stop' };
    await this.request(this.room(room) + '/executions/' + id + '/control?runEpoch=' + epoch, 'POST', body);
  }
  async readMention(room: string, id: string): Promise<void> {
    const body: Record<string, Object> = { 'operationId': 'mention:' + chatId(id), 'messageIds': [id] };
    await this.request(this.room(room) + '/mentions/read', 'POST', body);
  }
  async readMentions(room: string, ids: string[], operationId: string): Promise<void> {
    const body: Record<string, Object> = { 'operationId': operationId, 'messageIds': ids.map(chatId) };
    await this.request(this.room(room) + '/mentions/read', 'POST', body);
  }
  async mentions(room: string, before: string = '', history: boolean = false, scoped: boolean = true): Promise<ChatMentionsPage> {
    const scope = scoped ? (history ? '&scope=personal-history' : '&scope=personal-unread') : '';
    return await this.request(`${this.room(room)}/mentions?limit=100${scope}${before ? `&before=${chatCursor(before)}` : ''}`, 'GET') as ChatMentionsPage;
  }
  async changes(room: string, after: string): Promise<ChatDeltaBatch> {
    return await this.request(`/v1/changes?scope=conversation:${chatId(room)}&after=${chatCursor(after)}&limit=100`, 'GET') as ChatDeltaBatch;
  }
  async me(): Promise<ChatMe> {
    const me = await this.request('/v1/me', 'GET') as ChatMe;
    if (!me.actor || me.actor.kind !== 'human') throw new Error('INVALID_CHAT_IDENTITY');
    chatId(me.actor.id);
    this.joinControlCapability = chatJoinControlEnabled(me.capabilities?.['groupJoinControl']);
    return me;
  }
  async joinControlAvailable(): Promise<boolean> {
    if (this.joinControlCapability === undefined) await this.me();
    return this.joinControlCapability === true;
  }
  private clearTimes: Map<string, number> = new Map();

  cachedClearBoundary(actorId: string): number {
    return this.clearTimes.get(actorId) ?? 0;
  }

  async companionClearBoundary(actorId: string): Promise<number> {
    const key = 'companion.session-clear.v1';
    const rows = await this.request('/v1/preferences?key=' + key, 'GET', undefined, chatId(actorId))
      .catch((): Object[] => []);
    const previous = this.cachedClearBoundary(actorId);
    if (!Array.isArray(rows)) return previous;
    const row = (rows as Record<string, Object>[]).find((entry: Record<string, Object>): boolean => entry['key'] === key);
    const value = row?.['value'] as Record<string, Object> | undefined;
    const ms = value?.['clearedAtMs'];
    if (typeof ms !== 'number' || !Number.isSafeInteger(ms) || ms <= previous) return previous;
    this.clearTimes.set(actorId, ms);
    return ms;
  }

  async companionRoom(actorId: string, name: string): Promise<string> {
    const body: Record<string, Object> = {}; body['kind'] = 'direct'; body['name'] = name.trim().slice(0, 160) || '伙伴';
    body['participants'] = [chatId(actorId)]; body['sourceId'] = actorId; body['operationId'] = `companion-room:${actorId}`;
    let room: Record<string, Object>;
    try { room = await this.request('/v1/conversations', 'POST', body) as Record<string, Object>; }
    catch (e) {
      if (!(e instanceof ChatHttpError) || e.status !== 409 || e.code !== 'OPERATION_CONFLICT') throw e instanceof Error ? e : new Error(chatError(e));
      const digest = cryptoFramework.createMd('SHA256');
      await digest.update({ data: new util.TextEncoder().encodeInto(body['name'] as string) });
      const bytes = (await digest.digest()).data;
      const hex = Array.from(bytes).map((b: number): string => b.toString(16).padStart(2, '0')).join('');
      body['operationId'] = `companion-room:${actorId}:${hex.slice(0, 12)}`;
      room = await this.request('/v1/conversations', 'POST', body) as Record<string, Object>;
    }
    return chatId(room['id'] as string);
  }
  async moveHome(actor: ChatActor, target: string): Promise<void> {
    const body: Record<string, Object> = {};
    body['expectedHomeDeviceId'] = actor.homeDeviceId!;
    body['homeDeviceId'] = target;
    const response = await this.request('/v1/actors/' + chatId(actor.id), 'PATCH', body) as ChatActor;
    if (response?.homeDeviceId !== target) throw new Error('HOME_CONFLICT');
  }
  async actors(): Promise<ChatActor[]> {
    const rows = await this.request('/v1/actors', 'GET') as ChatActor[];
    if (!Array.isArray(rows)) throw new Error('INVALID_CHAT_ACTORS');
    return rows.filter((r: ChatActor): boolean => !r.disabled && r.kind === 'bot');
  }
  async list(after: string = ''): Promise<ChatRoom[]> {
    const rows = await this.request(`/v1/conversations?limit=100${after ? `&after=${chatId(after)}` : ''}`, 'GET') as ChatRoom[];
    if (!Array.isArray(rows)) throw new Error('INVALID_CHAT_PAGE'); return rows;
  }
  async snapshot(room: string): Promise<ChatSnapshot> {
    const value = await this.request(`${this.room(room)}/snapshot`, 'GET') as ChatSnapshot;
    if (!value.room || value.room.id !== room || !Array.isArray(value.members) || !Array.isArray(value.messages)) throw new Error('INVALID_CHAT_SNAPSHOT');
    chatCursor(value.cursor); return value;
  }
  async messages(room: string, thread: string = '', before: string = '', limit: number = 100): Promise<ChatMessage[]> {
    const rows = await this.request(`${this.room(room)}/messages?limit=${limit}${thread ? `&threadRootId=${chatId(thread)}` : ''}${before ? `&before=${chatCursor(before)}` : ''}`, 'GET') as ChatMessage[];
    if (!Array.isArray(rows)) throw new Error('INVALID_CHAT_PAGE');
    rows.forEach((m: ChatMessage): void => { validateChatMessage(m); }); return rows;
  }
  async message(room: string, id: string): Promise<ChatMessage> {
    return validateChatMessage(await this.request(`${this.room(room)}/messages/${chatId(id)}`, 'GET') as ChatMessage);
  }
  async send(room: string, body: ChatSendBody): Promise<ChatSendReceipt> {
    const receipt = await this.request(`${this.room(room)}/messages`, 'POST', body) as ChatSendReceipt;
    chatId(receipt?.id); return receipt;
  }
  async read(room: string, seq: string, thread: string): Promise<Object> {
    const body: Record<string, Object> = {}; body['operationId'] = `read-${thread || 'main'}:${chatCursor(seq)}`; body['readSeq'] = chatCursor(seq);
    if (thread) body['threadRootId'] = chatId(thread);
    return this.request(`${this.room(room)}/read`, 'POST', body);
  }
  private async reactorRoster(room: string): Promise<ChatMember[]> {
    const pending = this.rosterRequests.get(room);
    if (pending) return pending;
    const request = this.request(this.room(room) + '/members', 'GET') as Promise<ChatMember[]>;
    this.rosterRequests.set(room, request);
    try {
      return await request;
    } finally {
      this.rosterRequests.delete(room);
    }
  }

  async reactors(room: string, message: string, emoji: string, members: ChatMember[],
    current: () => boolean): Promise<ChatReactor[]> {
    const path = `${this.room(room)}/messages/${chatId(message)}/reactions?emoji=${encodeURIComponent(emoji)}&limit=${CHAT_REACTORS_LIMIT}`;
    const rows = await this.request(path, 'GET') as ChatReactionRow[];
    if (!current()) return [];
    const ids = new Set<string>();
    for (const row of rows) {
      if (typeof row?.actor_id === 'string' && row.actor_id) ids.add(row.actor_id);
    }
    const byId = new Map<string, ChatMember>();
    for (const member of members) byId.set(member.id, member);
    const actors = Array.from(ids);
    if (actors.some((id: string) => !byId.has(id))) {
      members = await this.reactorRoster(room);
      for (const member of members) byId.set(member.id, member);
    }
    return actors.map((id: string): ChatReactor => {
      const member = byId.get(id);
      return { id, name: member ? chatGroupMemberName(member, members) : '' };
    });
  }

  async react(room: string, message: string, emoji: string, present: boolean, operationId: string): Promise<void> {
    const body: Record<string, Object> = {}; body['operationId'] = operationId; body['emoji'] = emoji; body['present'] = present;
    await this.request(`${this.room(room)}/messages/${chatId(message)}/reactions`, 'POST', body);
  }
  async manage(room: string, suffix: string, method: string, body: Object, actor?: string): Promise<Object> {
    return this.request(`${this.room(room)}${suffix}`, method, body, actor ? chatId(actor) : undefined);
  }
  async previewPublicAddress(address: string): Promise<Object> {
    if (!validGroupAddress(address)) throw new Error('INVALID_INVITATION_LINK');
    const body: Record<string, Object> = {};
    body['address'] = address;
    return this.request('/v1/public-addresses/preview', 'POST', body);
  }
  async joinPublicAddress(address: string, operationId: string): Promise<ChatJoinReceipt> {
    if (!validGroupAddress(address)) throw new Error('INVALID_INVITATION_LINK');
    const body: Record<string, Object> = {};
    body['address'] = address;
    body['operationId'] = operationId;
    return this.joinReceipt('/v1/public-addresses/join', body);
  }
  async previewInvite(token: string): Promise<Object> {
    this.checkToken(token); const body: Record<string, Object> = {}; body['token'] = token; return this.request('/v1/invite-links/preview', 'POST', body);
  }
  async revokeInvite(room: string, token: string, actor: string, operationId: string): Promise<void> {
    this.checkToken(token); const body:Record<string,Object>={}; body['token']=token;body['operationId']=operationId;
    const result=await this.request(`${this.room(room)}/invite-links/revoke`,'POST',body,chatId(actor)) as Record<string,Object>;
    if(result['revoked']!==true) throw new Error('INVALID_CHAT_RESPONSE');
  }
  async join(token: string, operationId: string): Promise<ChatJoinReceipt> {
    this.checkToken(token);
    const body: Record<string, Object> = {}; body['token'] = token; body['operationId'] = operationId;
    return this.joinReceipt('/v1/invite-links/accept', body);
  }
  async requestJoin(target: string, publicAddress: boolean, operationId: string, note: string): Promise<ChatJoinReceipt> {
    if (publicAddress) {
      if (!validGroupAddress(target)) throw new Error('INVALID_INVITATION_LINK');
    } else this.checkToken(target);
    const body: Record<string, Object> = { 'operationId': operationId };
    body[publicAddress ? 'address' : 'token'] = target;
    const normalized = Array.from(note.trim()).slice(0, CHAT_JOIN_NOTE_LIMIT).join('');
    if (normalized) body['note'] = normalized;
    return this.joinReceipt(publicAddress ? '/v1/public-addresses/request' : '/v1/invite-links/request', body);
  }
  private async joinReceipt(path: string, body: Record<string, Object>): Promise<ChatJoinReceipt> {
    const result = await this.request(path, 'POST', body) as ChatJoinReceipt;
    chatId(result.groupId);
    return result;
  }
  async withdrawJoinRequest(room: string, operationId: string): Promise<void> {
    const body: Record<string, Object> = { 'operationId': operationId };
    await this.request(this.room(room) + '/join-requests/mine', 'DELETE', body);
  }
  async joinRequests(room: string, manager: string): Promise<ChatJoinRequestPage> {
    const page = await this.request(this.room(room) + '/join-requests?status=pending&limit=' + CHAT_JOIN_REQUEST_PAGE_LIMIT,
      'GET', undefined, chatId(manager)) as ChatJoinRequestPage;
    if (!Array.isArray(page.requests)) throw new Error('INVALID_CHAT_RESPONSE');
    return page;
  }
  async media(room: string, id: string): Promise<ChatMedia> {
    const value = await this.request(`${this.room(room)}/media/${chatId(id)}`, 'GET') as ChatMedia;
    if (!/^https:\/\//i.test(value.url) || /^https:\/\/[^/]*@/.test(value.url)
      || !Number.isSafeInteger(Number(value.size)) || Number(value.size) < 0) throw new Error('INVALID_CHAT_MEDIA');
    return value;
  }
  private checkToken(token: string): void { if (!/^[A-Za-z0-9_-]{43}$/.test(token)) throw new Error('INVALID_INVITATION_LINK'); }
  private room(id: string): string { return `/v1/conversations/${chatId(id)}`; }
}
