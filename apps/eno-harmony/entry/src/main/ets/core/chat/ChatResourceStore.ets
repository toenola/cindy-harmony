import { ChatBlock } from './ChatModels';
import { ChatModeNotice } from './ChatCards';
import { CHAT_JOIN_REQUEST_PAGE_LIMIT, ChatJoinRequestPage, HostedJoinAction, hostedJoinControlAvailable } from './ChatJoinControl';
import { DlError } from '../device-link/DlProtocol';
import { ThreadResponder } from './ChatTimelinePresentation';
import { chatSendActivity } from './ChatSendActivity';
import { activeBotGroupSlowmodeSeconds, computeBotGroupSlowmodeCooldownMs, normalizeBotGroupTopicTitle } from './groupCards';
import { HostCard } from './HostCards';
import { RemoteSerializedAttachment } from '../attachments/AttachmentModels';
import { parseAttachmentOssRef } from '../attachments/AttachmentOssRef';
import { ChatResourceAdapter, ChatResource, ChatResourceAction, ChatResourceBlock } from './ChatResourceAdapter';
import { SecureStore } from '../storage/SecureStore';
import { chatError, compareChatSequence } from './ChatModels';
import { readStr, recordOrEmpty } from '../tasks/TaskModels';
import { ChatHostAttachment, chatHostAttachments } from './ChatHostMedia';

export interface ChatHostQuote { messageId: string; authorName: string; excerpt: string }
export interface ChatHostMention { all?: boolean; allBots?: boolean; botIds?: string[] }
export interface ChatHostMessage {
  pluginCard?: ChatBlock;
  quote?: ChatHostQuote;
  mentions?: ChatHostMention;
  chatModeChange?: ChatModeNotice;
  card?: HostCard;
  id: string; sequence: number; serverSequence?: string; authorName: string; authorBotId: string;
  locked?: boolean; canLock?: boolean; title?: string; canRename?: boolean; isSelf?: boolean; kind?: string; replyCount?: number;
  authorKind: string; content: string; deleted: boolean; createdAt: number; threadRootId: string;
  attachments: ChatHostAttachment[];
  responders?: ThreadResponder[]; threadUnread?: boolean; threadUnreadCount?: number;
}
export interface ChatHostPending {
  owner: string; deviceId: string; groupId: string; clientId: string;
  input: Record<string, Object>; state: string; error: string;
}
export interface ChatHostPersistence {
  read(owner: string, device: string, group: string): Promise<ChatHostPending[]>;
  write(owner: string, device: string, group: string, rows: ChatHostPending[]): Promise<void>;
}
export class ChatHostOutbox implements ChatHostPersistence {
  private store: SecureStore;
  constructor(store: SecureStore) { this.store = store;}
  async read(owner: string, device: string, group: string): Promise<ChatHostPending[]> {
    const rows = JSON.parse(await this.store.get(this.key(owner, device, group), '[]')) as ChatHostPending[];
    if (!Array.isArray(rows) || rows.length > 100) throw new Error('INVALID_CHAT_OUTBOX');
    return rows.filter((r: ChatHostPending): boolean => r.owner === owner && r.deviceId === device && r.groupId === group);
  }
  async write(owner: string, device: string, group: string, rows: ChatHostPending[]): Promise<void> {
    const value = JSON.stringify(rows);
    if (rows.length > 100 || value.length > 1024 * 1024) throw new Error('CHAT_OUTBOX_FULL');
    if (!rows.length) await this.store.remove(this.key(owner, device, group)); else await this.store.set(this.key(owner, device, group), value);
  }
  private key(owner: string, device: string, group: string): string { return `chat.host-outbox.v1:${encodeURIComponent(JSON.stringify([owner, device, group]))}`; }
}
/** Resource identity remains (owner,device,group). Its sequence is NOT a cloud-room cursor. */
export function chatHostMessages(resource: ChatResource): ChatHostMessage[] {
  const data = resource.blocks.find((b: ChatResourceBlock): boolean => b.primitive === 'bot-group-chat')?.data;
  const rows = data?.['messages']; if (!Array.isArray(rows)) throw new Error('INVALID_GROUP_RESOURCE');
  const result: ChatHostMessage[] = [];
  (rows as Object[]).forEach((raw: Object): void => {
    if (!raw || typeof raw !== 'object') return;
    const r = raw as Record<string, Object>;
    if (typeof r['id'] !== 'string' || typeof r['content'] !== 'string' || typeof r['sequence'] !== 'number'
      || !Number.isFinite(r['sequence'] as number) || typeof r['createdAt'] !== 'number'
      || !['message', 'round-end', 'notice', 'plan', 'plan-end'].includes(r['kind'] as string)
      || !['user', 'bot', 'system'].includes(r['authorKind'] as string)) return;
    const preview = r['threadPreview'] as Record<string, Object> | undefined;
    const responders = preview?.['responders'] ?? preview?.['replies'];
    const unread = r['threadUnread'] as Record<string, Object> | undefined;
    result.push({ responders: Array.isArray(responders) ? (responders as Record<string, Object>[]).slice(0, 3)
        .map((reply: Record<string, Object>): ThreadResponder => ({ id: String(reply['authorBotId'] ?? reply['id'] ?? ''), name: String(reply['authorName'] ?? '') })) : [],
      threadUnread: Number(unread?.['count'] ?? 0) > 0, threadUnreadCount: Number(unread?.['count'] ?? 0), id: (r['id'] as string).slice(0, 256), sequence: r['sequence'] as number,
      isSelf: r['authorKind'] === 'user' && r['isSelf'] !== false, kind: r['kind'] as string,
      pluginCard: r['deleted'] === true ? undefined : r['pluginCard'] as ChatBlock | undefined,
      quote: r['deleted'] === true ? undefined : r['quote'] as ChatHostQuote | undefined,
      mentions: r['mentions'] as ChatHostMention | undefined,
      chatModeChange: r['deleted'] === true ? undefined : r['chatModeChange'] as ChatModeNotice | undefined,
      replyCount: typeof r['replyCount'] === 'number' ? r['replyCount'] as number : 0,
      card: r['deleted'] === true ? undefined : raw as HostCard,
      serverSequence: typeof r['serverSequence'] === 'string' ? r['serverSequence'] as string : undefined,
      locked: r['locked'] === true, canLock: r['canLock'] === true && data?.['supportsTopicLock'] === true
        && data?.['supportsTopicLockManagement'] === true && !data?.['archived'] && !data?.['dissolvedAt'],
      title: r['threadRootId'] || r['deleted'] === true ? '' : normalizeBotGroupTopicTitle(r['title'] as string) ?? '',
      canRename: r['canRenameTopic'] === true && data?.['supportsTopicRename'] === true
        && data?.['supportsTopicRenameManagement'] === true && !data?.['archived'] && !data?.['dissolvedAt'],
      authorName: typeof r['authorName'] === 'string' ? (r['authorName'] as string).slice(0, 512) : '',
      authorBotId: typeof r['authorBotId'] === 'string' ? r['authorBotId'] as string : '', authorKind: r['authorKind'] as string,
      content: (r['content'] as string).slice(0, 200000), deleted: r['deleted'] === true, createdAt: r['createdAt'] as number,
      threadRootId: typeof r['threadRootId'] === 'string' ? r['threadRootId'] as string : '',
      attachments: r['deleted'] === true ? [] : chatHostAttachments(r['attachments']) });
  }); return result;
}
class HostRead {
  group: string = '';
  order: number = 0;
  input: Record<string, Object> = {};
}

function retryHostRead(error: Object): boolean {
  const code = error instanceof DlError && error.code ? error.code : error instanceof Error ? error.message : '';
  return /^(?:\[)?(?:NOT_CONNECTED|DEVICE_OFFLINE|LINK_NOT_OPEN|INVOKE_TIMEOUT|DEVICE_UNRESPONSIVE|SEND_FAILED|BACKPRESSURE|SERVICE_ERROR|CHAT_UNAVAILABLE|HOST_NOT_READY)\b/.test(code);
}

export class PendingHostReads {
  private disk: SecureStore;
  private writes: Promise<void> = Promise.resolve();
  private active: Set<string> = new Set();

  private prefix: string;
  private limit: number;

  constructor(disk: SecureStore, prefix: string = 'chat.host.read.', limit: number = 128) {
    this.disk = disk;
    this.prefix = prefix;
    this.limit = limit;
  }

  private key(owner: string, device: string): string {
    return this.prefix + encodeURIComponent(JSON.stringify([owner, device]));
  }

  update(owner: string, device: string, group: string, order: number, input?: Record<string, Object>): Promise<void> {
    const key = this.key(owner, device);
    const write = this.writes.catch((): void => {}).then(async (): Promise<void> => {
      const rows = JSON.parse(await this.disk.get(key, '[]')) as HostRead[];
      const previous = rows.find((row: HostRead): boolean => row.group === group);
      if (previous && previous.order > order) return;
      if (!input && !previous) return;
      const next = rows.filter((row: HostRead): boolean => row.group !== group);
      if (input) next.push({ group, order, input });
      if (next.length) await this.disk.set(key, JSON.stringify(next.slice(-this.limit)));
      else await this.disk.remove(key);
    });
    this.writes = write;
    return write;
  }

  async replay(owner: string, device: string,
    send: (group: string, input: Record<string, Object>) => Promise<Object | undefined>): Promise<void> {
    const key = this.key(owner, device);
    if (this.active.has(key)) return;
    this.active.add(key);
    try {
      await this.writes;
      const rows = JSON.parse(await this.disk.get(key, '[]')) as HostRead[];
      for (const row of rows) {
        try {
          await send(row.group, row.input);
        } catch (error) {
          if (retryHostRead(error) || (error instanceof Error && error.message === 'OWNER_CHANGED')) continue;
        }
        await this.update(owner, device, row.group, row.order);
      }
    } finally { this.active.delete(key); }
  }
}

export class ChatResourceStore {
  resource: ChatResource | null = null;
  messages: ChatHostMessage[] = [];
  pending: ChatHostPending[] = [];
  error: string = '';
  resourceUnavailable: boolean = false;
  loading: boolean = false;
  mentions: Record<string, Object>[] = [];
  private readMentionIds: Set<string> = new Set();
  private mentionTask: Promise<void> | null = null;
  private mentionsChanged: boolean = false;
  private lastRead: string = '';
  private shutdownTask:Promise<void>|null=null;
  private disposed: boolean = false;
  private listeners: Array<() => void> = [];
  private loadingTask: Promise<void> | null = null;
  private sending: Set<string> = new Set();
  private enqueuing: Set<string> = new Set();
  private writeTail: Promise<void> = Promise.resolve();
  readonly owner: string;
  readonly groupId: string;
  readonly adapter: ChatResourceAdapter;
  private disk: ChatHostPersistence;
  private reads?: PendingHostReads;
  constructor(owner: string, groupId: string, adapter: ChatResourceAdapter, disk: ChatHostPersistence, reads?: PendingHostReads) { this.reads = reads; this.owner = owner; this.groupId = groupId; this.adapter = adapter; this.disk = disk;}
  onChanged(fn: () => void): () => void {
    this.listeners.push(fn); return (): void => { this.listeners = this.listeners.filter((l: () => void): boolean => l !== fn); };
  }
  groupData(): Record<string, Object> | undefined {
    return this.resource?.blocks.find((block: ChatResourceBlock): boolean => block.primitive === 'bot-group-chat')?.data;
  }

  interval(): number {
    const data = this.groupData();
    if (data?.['supportsSlowmode'] !== true) return 0;
    const members = data['members'] as Record<string, Object>[];
    const self = members?.find((m: Record<string, Object>): boolean => m['isSelf'] === true);
    return activeBotGroupSlowmodeSeconds({ supportsSlowmode: true, chatMode: data['chatMode'] as string, threadRootId: '',
      slowmodeSeconds: data['slowmodeSeconds'] as number, topicPostSlowmodeSeconds: data['topicPostSlowmodeSeconds'] as number,
      viewerRole: self?.['role'] as string, viewerActorKind: self?.['actorKind'] as string });
  }

  cooldownDeadline(): number {
    const interval = this.interval();
    if (!interval) return 0;
    const data = this.groupData()!;
    let last = 0;
    for (const row of data['messages'] as Record<string, Object>[]) {
      if (row['kind'] !== 'message' || row['deleted'] || !row['isSelf'] || (data['chatMode'] === 'topic' && row['threadRootId'])) continue;
      last = Math.max(last, row['createdAt'] as number);
    }
    const now = Date.now();
    return now + computeBotGroupSlowmodeCooldownMs({ intervalSeconds: interval, lastSentAt: last, serverRetryAt: 0, now });
  }

  isActive(): boolean { return !this.disposed; }
  private notify(): void { if (!this.disposed) this.listeners.forEach((fn: () => void): void => fn()); }
  async restore(): Promise<void> {
    const rows = await this.disk.read(this.owner, this.adapter.deviceId, this.groupId); if (this.disposed) return;
    this.pending = rows.map((r: ChatHostPending): ChatHostPending => { if (r.state === 'sending') r.state = 'unknown'; return r; }); this.notify();
  }
  refresh(): Promise<void> {
    if (this.loadingTask) return this.loadingTask;
    const task = this.load().finally((): void => { if (this.loadingTask === task) this.loadingTask = null; });
    this.loadingTask = task; return task;
  }
  private refreshRevision: number = 0;

  disconnect(): void {
    this.refreshRevision++;
    this.loadingTask = null;
    this.loading = false;
    this.error = 'SOURCE_OFFLINE';
    this.notify();
  }

  private async load(): Promise<void> {
    if (this.disposed) return;
    const revision = this.refreshRevision;
    this.resourceUnavailable = false;
    this.loading = true; this.notify();
    try {
      const resource = await this.adapter.get(this.groupId); if (this.disposed || revision !== this.refreshRevision) return;
      const messages = chatHostMessages(resource); this.resource = resource; this.messages = messages; this.error = '';
      if (this.canReadMentions()) void this.refreshMentions().catch((): void => {});
      else this.mentions = [];
    } catch (e) {
      if (!this.disposed && revision === this.refreshRevision) {
        this.error = chatError(e);
        this.resourceUnavailable = e instanceof DlError ? e.code === 'NOT_FOUND' || e.code === 'FORBIDDEN'
          : this.error.startsWith('[NOT_FOUND] ') || this.error.startsWith('[FORBIDDEN] ');
        if (this.resourceUnavailable) { this.resource = null; this.messages = []; this.mentions = []; }
      }
    }
    finally { if (!this.disposed && revision === this.refreshRevision) { this.loading = false; this.notify(); } }
  }
  /** Exact original Mobile resource send body, persisted with its clientId before
   * invoking. onEnqueued transfers only that snapshot, independently of RPC result. */
  send(text: string, botIds: string[], clientId: string, attachments: RemoteSerializedAttachment[] = [], onEnqueued: (() => void) | null = null, quoteId: string = '', pluginCard?: ChatBlock): Promise<void> {
    return chatSendActivity.track(this.sendDraft(text, botIds, clientId, attachments, onEnqueued, quoteId, pluginCard));
  }
  private async sendDraft(text: string, botIds: string[], clientId: string, attachments: RemoteSerializedAttachment[], onEnqueued: (() => void) | null, quoteId: string, pluginCard?: ChatBlock): Promise<void> {
    if (!this.resource || !clientId || (!text.trim() && !attachments.length && !pluginCard) || this.pending.length >= 100 || this.disposed) throw new Error('CHAT_NOT_READY');
    if (this.pending.some((p: ChatHostPending): boolean => p.clientId === clientId)) throw new Error('CHAT_OPERATION_EXISTS');
    if (attachments.length) {
      const data = this.resource.blocks.find((b: ChatResourceBlock): boolean => b.primitive === 'bot-group-chat')?.data;
      if (data?.['supportsAttachments'] !== true) throw new Error('UNSUPPORTED_OPERATION');
      if (attachments.length > 20 || attachments.some((a: RemoteSerializedAttachment): boolean => !parseAttachmentOssRef(a.path))) throw new Error('INVALID_ATTACHMENT');
    }
    const mentions: Record<string, Object> = {}; mentions['all'] = false; mentions['botIds'] = botIds.slice();
    const input: Record<string, Object> = {}; input['text'] = text; input['clientId'] = clientId; input['mentions'] = mentions; if (attachments.length) input['attachments'] = attachments;
    if (pluginCard) {
      if (this.groupData()?.['supportsPluginCards'] !== true) throw new Error('UNSUPPORTED_OPERATION');
      input['pluginCard'] = pluginCard;
    }
    if (quoteId) input['quote'] = { 'messageId': quoteId } as Record<string, Object>;
    const row: ChatHostPending = { owner: this.owner, deviceId: this.adapter.deviceId, groupId: this.groupId, clientId,
      input: JSON.parse(JSON.stringify(input)) as Record<string, Object>, state: 'queued', error: '' };
    this.enqueuing.add(clientId); this.pending.push(row);
    try { await this.persist(); }
    catch (e) { this.pending = this.pending.filter((p: ChatHostPending): boolean => p !== row); this.notify(); throw e instanceof Error ? e : new Error(chatError(e)); }
    finally { this.enqueuing.delete(clientId); }
    onEnqueued?.();
    if (!this.disposed) await this.deliver(row);
  }
  retry(clientId: string): Promise<void> {
    return chatSendActivity.track(this.retryPending(clientId));
  }
  private async retryPending(clientId: string): Promise<void> {
    const row = this.pending.find((p: ChatHostPending): boolean => p.clientId === clientId);
    if (!row || this.disposed) throw new Error('OUTBOX_NOT_FOUND');
    if (this.enqueuing.has(clientId)) throw new Error('CHAT_SEND_IN_PROGRESS');
    await this.persist(); await this.deliver(row);
  }
  private async deliver(row: ChatHostPending): Promise<void> {
    if (this.sending.has(row.clientId) || this.disposed || !this.resource) return;
    let accepted = false;
    this.sending.add(row.clientId); row.state = 'sending'; this.notify();
    try {
      await this.adapter.act(this.resource, 'send', row.input); if (this.disposed) return;
      accepted = true;
      this.pending = this.pending.filter((p: ChatHostPending): boolean => p !== row); await this.persist(); await this.refresh();
    } catch (e) {
      if (accepted && !this.disposed) { this.error = 'OUTBOX_NOT_SAVED'; throw e instanceof Error ? e : new Error(chatError(e)); }
      if (!this.disposed) { row.state = 'unknown'; row.error = chatError(e); await this.persist(); }
    } finally { this.sending.delete(row.clientId); this.notify(); }
  }
  async listJoinRequests(): Promise<ChatJoinRequestPage> {
    const response = await this.joinControl('list-join-requests', { 'limit': CHAT_JOIN_REQUEST_PAGE_LIMIT });
    const page = (response as Record<string, Object> | undefined)?.['result'] as ChatJoinRequestPage | undefined;
    if (!page || !Array.isArray(page.requests)) throw new Error('INVALID_CHAT_RESPONSE');
    return page;
  }
  async joinControl(action: HostedJoinAction, input: Record<string, Object>): Promise<Object | undefined> {
    const resource = this.resource, group = this.groupData();
    if (!resource || this.disposed || !hostedJoinControlAvailable(group)) throw new Error('UNSUPPORTED_OPERATION');
    if (group?.['supportsSettingsManagement'] === true) input['expectedRevision'] = group['revision'];
    const result = await this.adapter.joinControl(resource, action, input);
    if (this.disposed) throw new Error('OWNER_CHANGED');
    if (action !== 'list-join-requests') await this.refresh();
    return result;
  }
  async perform(action:string,input:Record<string,Object>):Promise<void>{
    const resource=this.resource;if(!resource||this.disposed)throw new Error('CHAT_NOT_READY');
    try {
      await this.adapter.act(resource, action, input);
    } catch (error) {
      if (!this.disposed) await this.refresh().catch((): void => {});
      throw error as Error;
    }
    if (!this.disposed) await this.refresh();
  }
  canReadMentions(): boolean {
    const data = this.groupData();
    return data?.['serverBacked'] === true && data['conversationKind'] !== 'direct' && data['supportsPersonalMask'] === true &&
      this.resource?.actions?.some((action: ChatResourceAction): boolean => action.id === 'mask-mentions' && action.disabled === true) !== true;
  }
  refreshMentions(): Promise<void> {
    if (this.mentionTask) { this.mentionsChanged = true; return this.mentionTask; }
    const task = this.loadMentions().finally((): void => {
      this.mentionTask = null;
      if (!this.mentionsChanged) return;
      this.mentionsChanged = false;
      void this.refreshMentions().catch((): void => {});
    });
    this.mentionTask = task;
    return task;
  }
  private async loadMentions(): Promise<void> {
    const resource = this.resource;
    if (!resource || this.disposed) return;
    const rows: Record<string, Object>[] = [];
    let before = '';
    do {
      const page = recordOrEmpty(recordOrEmpty(await this.adapter.readMentions(resource, before))['result']);
      if (this.disposed) return;
      const mentions = page['mentions'] as Record<string, Object>[] | undefined;
      if (!Array.isArray(mentions)) throw new Error('INVALID_CHAT_RESPONSE');
      rows.push(...mentions);
      const next = page['hasMore'] === true && mentions.length ? readStr(mentions[mentions.length - 1], 'sequence') : '';
      if (before && next && compareChatSequence(next, before) >= 0) throw new Error('INVALID_CHAT_RESPONSE');
      before = next;
    } while (before);
    this.mentions = rows.filter((row: Record<string, Object>): boolean => !this.readMentionIds.has(readStr(row, 'messageId')));
    this.notify();
  }
  async markMentionRead(id: string): Promise<void> {
    const resource = this.resource;
    if (!resource || this.disposed) return;
    await this.adapter.markMentionRead(resource, id);
    if (this.disposed) return;
    this.readMentionIds.add(id);
    this.mentions = this.mentions.filter((row: Record<string, Object>): boolean => readStr(row, 'messageId') !== id);
    this.notify();
  }
  async markRead(visible: string[], atEnd: boolean, foreground: boolean): Promise<void> {
    const resource = this.resource; if (!resource || !foreground || !atEnd || this.disposed) return;
    const data = resource.blocks.find((b: ChatResourceBlock): boolean => b.primitive === 'bot-group-chat')?.data;
    const shown = this.messages.filter((m: ChatHostMessage): boolean => !m.threadRootId && visible.includes(m.id));
    const last = shown.sort((a: ChatHostMessage, b: ChatHostMessage): number => b.sequence - a.sequence)[0]; if (!last) return;
    if (this.lastRead===last.id) return; this.lastRead=last.id;
    const input: Record<string, Object> = {};
    let order = last.sequence;
    if (data?.['supportsReadReceipts'] === true) input['messageId'] = last.id;
    else if (data?.['supportsLocalReadSync'] === true) {
      order = shown.reduce((at: number, row: ChatHostMessage): number => Math.max(at, row.createdAt), 0);
      input['at'] = order;
    } else return;
    try {
      await this.adapter.act(resource, 'read', input);
    } catch (e) {
      if (this.lastRead === last.id) this.lastRead = '';
      if (retryHostRead(e)) await this.reads?.update(this.owner, this.adapter.deviceId, this.groupId, order, input);
      throw e instanceof Error ? e : new Error('CHAT_READ_FAILED');
    }
    await this.reads?.update(this.owner, this.adapter.deviceId, this.groupId, order);
  }
  shutdown(): Promise<void> {
    if(this.shutdownTask)return this.shutdownTask;
    const task=Promise.resolve().then(async():Promise<void>=>{await this.writeTail.catch(():void=>{});});this.shutdownTask=task;
    this.adapter.dispose();this.resource=null;this.messages=[];this.pending=[];this.notify();this.disposed=true;this.listeners=[];return task;
  }
  private persist(): Promise<void> {
    const rows = JSON.parse(JSON.stringify(this.pending)) as ChatHostPending[];
    const task = this.writeTail.catch((): void => {}).then((): Promise<void> => this.disk.write(this.owner, this.adapter.deviceId, this.groupId, rows));
    this.writeTail = task; return task;
  }
}
