import { PendingHostReads } from '../chat/ChatResourceStore';
import { CompanionProfileData, companionProfileClient, loadCompanionProfile } from './CompanionProfile';
import { CompanionTopic } from './CompanionTopic';
import { DlClient, DlError, DlInvokeOptions } from '../device-link/DlClient';
import { RemoteSession, readNum, readObj, readStr, recordOrEmpty } from './TaskModels';
import { unwrapInvokeResult } from './TaskStore';
import {
  COMPANION_CREATE_REF_ID, CompanionCreateForm, companionCreatedId, normalizeTeammateName, parseCompanionCreateForm,
} from './CompanionCreate';

export class TeammateRosterEntry {
  hostPin: boolean = false;
  pinnedAt: number = 0;
  cloudActorId: string = "";
  id: string = '';
  deviceId: string = '';
  session: RemoteSession = new RemoteSession();
  name: string = '';
  avatarKind: string = '';
  avatarValue: string = '';
  avatarFallback: string = '';
  preview: string = '';
  running: boolean = false;
  timestamp: number = 0;
  replyAt: number = 0;
  readAt: number = -1;
  mainUnreadCount: number = -1;
  topicUnreadCount: number = 0;

  unreadCount(): number {
    if (this.replyAt <= Math.max(0, this.readAt)) return this.topicUnreadCount;
    return this.topicUnreadCount + (this.mainUnreadCount < 0 || (!this.mainUnreadCount && this.readAt <= 0) ? 1 : this.mainUnreadCount);
  }

  followingSessionRefs: string[] = [];
}

function teammateConversationId(row: Record<string, Object>): string {
  const links = row['links'];
  if (!Array.isArray(links)) return '';
  for (const item of links as Object[]) {
    const link = recordOrEmpty(item);
    const target = readObj(link, 'target');
    if (readStr(link, 'rel') === 'conversation' && readStr(target, 'kind') === 'session') {
      return readStr(target, 'sessionId');
    }
  }
  return '';
}

export function parseTeammateRoster(value: Object | undefined, device: string): TeammateRosterEntry[] {
  const raw = recordOrEmpty(value)['items'];
  if (!Array.isArray(raw)) throw new Error('Invalid teammate roster');
  const result: TeammateRosterEntry[] = [];
  for (const item of raw as Object[]) {
    const row = recordOrEmpty(item);
    const ref = readObj(row, 'ref');
    const id = readStr(ref, 'id');
    if (readStr(ref, 'collectionId') !== 'teammates' || readStr(ref, 'kind') !== 'bot' || !id) continue;
    const sessionId = teammateConversationId(row);
    if (!sessionId) continue;
    const display = readObj(row, 'display');
    const entry = new TeammateRosterEntry();
    entry.id = id;
    entry.deviceId = device;
    entry.session.id = sessionId;
    entry.session.source = 'bot';
    const links = row['links'];
    if (Array.isArray(links)) {
      for (const item of links as Object[]) {
        const link = recordOrEmpty(item);
        const target = readObj(link, 'target');
        const sessionRef = readStr(target, 'sessionId');
        if (readStr(link, 'rel') === 'following' && readStr(target, 'kind') === 'session' && sessionRef) {
          entry.followingSessionRefs.push(sessionRef);
        }
      }
    }
    entry.hostPin = typeof display['pinned'] === 'boolean';
    entry.pinnedAt = display['pinned'] === true ? Math.max(1, readNum(display, 'pinnedAt', 0)) : 0;
    entry.name = readStr(display, 'title') || id;
    entry.session.title = entry.name;
    const avatar = readObj(display, 'avatar');
    entry.avatarKind = readStr(avatar, 'kind');
    entry.avatarValue = readStr(avatar, 'value');
    entry.avatarFallback = readStr(avatar, 'fallbackText') || Array.from(entry.name)[0] || '';
    entry.preview = readStr(display, 'preview') || readStr(display, 'subtitle');
    const phase = readStr(readObj(display, 'teammateActivity'), 'phase');
    entry.running = phase !== 'needs-interaction' && phase !== 'error'
      && (phase === 'running' || Object.keys(readObj(display, 'generation')).length > 0);
    entry.timestamp = readNum(display, 'timestamp', 0);
    const main = readNum(display, 'unreadCount', -1);
    if (Number.isSafeInteger(main) && main >= 0) entry.mainUnreadCount = main;
    const count = readNum(display, 'topicUnreadCount', 0);
    if (Number.isSafeInteger(count) && count > 0) entry.topicUnreadCount = count;
    const topicPreview = readStr(display, 'topicPreview');
    const topicTimestamp = readNum(display, 'topicTimestamp', 0);
    if (topicPreview && topicTimestamp) {
      entry.preview = topicPreview;
      entry.timestamp = topicTimestamp;
    }
    entry.replyAt = readNum(display, 'lastReplyAt', 0);
    entry.readAt = readNum(display, 'lastReadAt', -1);
    result.push(entry);
  }
  return result;
}

export class TeammateRoster {
  private client: DlClient;
  private openLink: (device: string) => Promise<void>;
  private revision: number = 0;
  private pending: Map<string, Promise<TeammateRosterEntry[]>> = new Map();
  private listeners: Set<(device: string) => void> = new Set();
  private snapshotListeners: Set<(device: string) => void> = new Set();
  private entriesByDevice: Map<string, TeammateRosterEntry[]> = new Map();
  private visibleTargets: Map<string, TeammateRosterEntry> = new Map();
  private topics = new Map<string, CompanionTopic>();
  private localReadAt: Map<string, number> = new Map();

  private receipts?: PendingHostReads;
  private owner: () => string;

  constructor(client: DlClient, openLink: (device: string) => Promise<void>, receipts?: PendingHostReads,
    owner: () => string = (): string => '') {
    this.receipts = receipts;
    this.owner = owner;
    this.client = client;
    this.openLink = openLink;
  }

  clear(): void {
    this.revision += 1;
    this.pending.clear();
    this.entriesByDevice.clear();
    this.visibleTargets.clear();
    this.localReadAt.clear();
    this.topics.clear();
  }

  onChanged(listener: (device: string) => void): () => void {
    this.listeners.add(listener);
    return () => { this.listeners.delete(listener); };
  }

  onSnapshotChanged(listener: (device: string) => void): () => void {
    this.snapshotListeners.add(listener);
    return () => { this.snapshotListeners.delete(listener); };
  }

  changed(device: string, value: Object | undefined): void {
    if (readStr(recordOrEmpty(value), 'collectionId') !== 'teammates') return;
    this.listeners.forEach((listener: (device: string) => void) => listener(device));
  }

  list(device: string): Promise<TeammateRosterEntry[]> {
    const pending = this.pending.get(device);
    if (pending) return pending;
    const request = this.read(device);
    this.pending.set(device, request);
    return request.finally(() => {
      if (this.pending.get(device) === request) this.pending.delete(device);
    });
  }

  private async read(device: string): Promise<TeammateRosterEntry[]> {
    const revision = this.revision;
    const request = this.request();
    request['limit'] = 200;
    const rows = parseTeammateRoster(await this.invoke(device, 'maker:remote-resources:list', request), device);
    if (revision !== this.revision) return [];
    for (const row of rows) {
      const local = this.localReadAt.get(JSON.stringify([device, row.id]));
      if (local !== undefined) row.readAt = Math.max(row.readAt, local);
    }
    this.entriesByDevice.set(device, rows);
    this.snapshotListeners.forEach((listener: (device: string) => void) => listener(device));
    return rows;
  }

  findConversation(device: string, session: string): TeammateRosterEntry | undefined {
    return this.entriesByDevice.get(device)?.find((row: TeammateRosterEntry) => row.session.id === session);
  }

  async settings(row: TeammateRosterEntry, locale: string, resourceId: string = row.id): Promise<CompanionProfileData> {
    return loadCompanionProfile((device: string, channel: string, request: Record<string, Object>): Promise<Object | undefined> =>
      this.invoke(device, channel, request), row.deviceId, this.resourceRef(resourceId), locale);
  }

  async saveSettings(row: TeammateRosterEntry, profile: CompanionProfileData, locale: string, actionId: string,
    input: Record<string, Object>, preSend: () => void): Promise<Object[]> {
    const request: Record<string, Object> = {};
    request['client'] = companionProfileClient(locale);
    request['collectionId'] = 'teammates';
    request['resourceRef'] = profile.ref;
    request['actionId'] = actionId;
    request['input'] = input;
    const receipt = recordOrEmpty(await this.invoke(row.deviceId, 'maker:remote-resources:invoke', request, preSend));
    if (!Array.isArray(receipt['effects'])) throw new Error('[REMOTE_RESULT_UNKNOWN]');
    this.changed(row.deviceId, request);
    return receipt['effects'] as Object[];
  }

  /** 已读到的该电脑伙伴名（规范化后），用于提交前的重名提示；电脑端仍会拒绝列表外的重名。 */
  takenNames(device: string): string[] {
    return (this.entriesByDevice.get(device) ?? []).map((row: TeammateRosterEntry) => normalizeTeammateName(row.name));
  }

  /** 读取电脑端的新建伙伴表单（Mobile loadCompanionProfile(ref=teammates/bot/create)）。 */
  async createForm(device: string, locale: string): Promise<CompanionCreateForm> {
    const request = this.request(true, false);
    (request['client'] as Record<string, Object>)['locale'] = locale;
    request['ref'] = this.resourceRef(COMPANION_CREATE_REF_ID);
    return parseCompanionCreateForm(await this.invoke(device, 'maker:remote-resources:get', request), locale);
  }

  /**
   * 提交新建伙伴；返回电脑端确认的伙伴 id。requestId 由调用方保管：结果未确认时重试必须复用，
   * 电脑端按「同一控制端 + requestId」找回同一个伙伴。成功后按 changed 推送同样的路径刷新列表。
   */
  async create(device: string, locale: string, actionId: string, name: string, avatar: string,
    requestId: string): Promise<string> {
    const request = this.request(true);
    (request['client'] as Record<string, Object>)['locale'] = locale;
    const input: Record<string, Object> = {};
    input['name'] = name;
    input['avatarImageBase64'] = avatar;
    input['requestId'] = requestId;
    request['resourceRef'] = this.resourceRef(COMPANION_CREATE_REF_ID);
    request['actionId'] = actionId;
    request['input'] = input;
    const id = companionCreatedId(await this.invoke(device, 'maker:remote-resources:invoke', request));
    if (!id) throw new Error('Creation receipt missing');
    const change: Record<string, Object> = {};
    change['collectionId'] = 'teammates';
    this.changed(device, change);
    return id;
  }

  expectVisible(row: TeammateRosterEntry): void {
    this.visibleTargets.clear();
    this.visibleTargets.set(JSON.stringify([row.deviceId, row.session.id]), row);
  }

  noteVisible(device: string, session: string): void {
    const key = JSON.stringify([device, session]);
    const row = this.visibleTargets.get(key);
    if (row === undefined) return;
    this.visibleTargets.delete(key);
    void this.markRead(row).catch(() => {});
  }

  topic(device: string, session: string): CompanionTopic | undefined {
    return this.topics.get(JSON.stringify([device, session]));
  }

  async topicIndex(device: string, bot: string, canonical: string): Promise<CompanionTopic[] | undefined> {
    const revision = this.revision;
    await this.openLink(device);
    const topics = await this.readTopics(device, bot, canonical, revision);
    if (!topics?.length) return topics;
    const ids = topics.map((t: CompanionTopic): string => t.sessionId).sort();
    const data: Object[] = [];
    try {
      for (let start = 0; start < ids.length; start += 32) {
        const batch = await this.call(device, 'local-db:sessions:get-many', [ids.slice(start, start + 32)], revision);
        for (const value of batch as Object[]) data.push(value);
      }
    } catch (error) {
      if (this.revision !== revision) throw error as Error;
      return topics;
    }
    const byId = new Map<string, CompanionTopic>();
    topics.forEach((t: CompanionTopic): void => { byId.set(t.sessionId, t); });
    for (const value of data) {
      const row = recordOrEmpty(value);
      const topic = byId.get(readStr(row, 'id'));
      if (!topic || row['source'] !== 'bot' || row['status'] !== 'active') continue;
      topic.title = readStr(row, 'title');
      topic.pinnedAt = readStr(row, 'pinnedAt');
    }
    return topics.sort((a: CompanionTopic, b: CompanionTopic): number =>
      (Date.parse(b.pinnedAt ?? '') || 0) - (Date.parse(a.pinnedAt ?? '') || 0) ||
      Number(!!b.unreadCount) - Number(!!a.unreadCount) || (b.lastMessageAt ?? 0) - (a.lastMessageAt ?? 0));
  }

  async patchTopic(device: string, session: string, patch: Record<string, Object | null>): Promise<void> {
    const revision = this.revision;
    await this.openLink(device);
    await this.call(device, 'local-db:sessions:patch-meta', [session, patch], revision);
    const change: Record<string, Object> = { 'collectionId': 'teammates' };
    this.changed(device, change);
  }

  private async readTopics(device: string, bot: string, canonical: string, revision: number): Promise<CompanionTopic[] | undefined> {
    const profile = recordOrEmpty(await this.call(device, 'local-db:bots:get', [bot], revision));
    if (profile['dmThreadsSupported'] !== true || (canonical && profile['canonicalSessionId'] !== canonical)) return undefined;
    const topics: CompanionTopic[] = [];
    for (const raw of (profile['sessions'] as Object[]) ?? []) {
      const session = recordOrEmpty(raw);
      const root = readObj(session, 'threadRoot');
      if (session['role'] !== 'thread' || session['status'] !== 'active' || !root['rootSessionId'] || !root['rootClientId']) continue;
      topics.push({ botId: bot, sessionId: readStr(session, 'id'), rootSessionId: readStr(root, 'rootSessionId'),
        rootClientId: readStr(root, 'rootClientId'), unreadCount: readNum(session, 'unreadCount', 0),
        lastMessageAt: readNum(session, 'lastMessageAt', 0) });
    }
    return topics;
  }

  async verifyTopic(device: string, topic: CompanionTopic): Promise<void> {
    const revision = this.revision;
    const request = this.request(false, false);
    request['ref'] = this.resourceRef(topic.botId);
    const resource = recordOrEmpty(await this.call(device, 'maker:remote-resources:get', [request], revision));
    const ref = readObj(resource, 'ref');
    if (ref['collectionId'] !== 'teammates' || ref['kind'] !== 'bot' || ref['id'] !== topic.botId) {
      throw new DlError('PRECONDITION_FAILED', 'Resource identity changed', false);
    }
    for (const item of (resource['blocks'] as Object[]) ?? []) {
      const block = recordOrEmpty(item);
      if (block['id'] !== 'invitation' || block['primitive'] !== 'status') continue;
      const stage = readStr(readObj(block, 'data'), 'stage');
      if (stage && stage !== 'ready') throw new DlError(stage === 'failed' ? 'PRECONDITION_FAILED' : 'DEVICE_LINK_BUSY',
        'Resource unavailable', false);
    }
    const topics = await this.readTopics(device, topic.botId, '', revision);
    if (!topics?.some((row: CompanionTopic): boolean => row.sessionId === topic.sessionId &&
      row.rootClientId === topic.rootClientId && row.rootSessionId === topic.rootSessionId)) {
      throw new DlError('PRECONDITION_FAILED', 'Resource conversation changed', false);
    }
    const session = recordOrEmpty(await this.call(device, 'local-db:sessions:get', [topic.sessionId], revision));
    if (session['id'] !== topic.sessionId || session['source'] !== 'bot' || session['status'] !== 'active') {
      throw new DlError('PRECONDITION_FAILED', 'Resource conversation unavailable', false);
    }
  }

  enterTopic(device: string, topic: CompanionTopic): void {
    this.topics.set(JSON.stringify([device, topic.sessionId]), topic);
  }

  leaveTopic(device: string, session: string): void {
    this.topics.delete(JSON.stringify([device, session]));
  }

  async pin(row: TeammateRosterEntry, pinned: boolean): Promise<void> {
    const request = this.request();
    const input: Record<string, Object> = { 'pinned': pinned };
    request['resourceRef'] = this.resourceRef(row.id);
    request['actionId'] = 'pin';
    request['input'] = input;
    const reply = recordOrEmpty(await this.invoke(row.deviceId, 'maker:remote-resources:invoke', request));
    row.pinnedAt = pinned ? readNum(reply, 'pinnedAt', Date.now()) : 0;
    this.changed(row.deviceId, request);
  }

  async readTopic(device: string, session: string, at: number): Promise<void> {
    const topic = this.topic(device, session);
    if (!topic || !(at > 0)) return;
    const main = this.entriesByDevice.get(device)?.find((row: TeammateRosterEntry): boolean => row.id === topic.botId);
    if (main && main.readAt < 0) return;
    const key = JSON.stringify([device, topic.botId, session]);
    if ((this.localReadAt.get(key) ?? 0) >= at) return;
    this.localReadAt.set(key, at);
    const request = this.request();
    request['resourceRef'] = this.resourceRef(topic.botId);
    request['actionId'] = 'read';
    const input: Record<string, Object> = { 'at': at, 'threadSessionId': session };
    request['input'] = input;
    await this.writeRead(device, key, at, request);
  }

  private async writeRead(device: string, key: string, at: number, request: Record<string, Object>): Promise<void> {
    const owner = this.owner();
    const revision = this.revision;
    if (owner) await this.receipts?.update(owner, device, key, at, request);
    if (revision !== this.revision || owner !== this.owner()) return;
    try {
      await this.invoke(device, 'maker:remote-resources:invoke', request);
    } catch (error) {
      if (!owner || !this.receipts) throw error as Error;
      return;
    }
    if (owner) await this.receipts?.update(owner, device, key, at);
  }

  async replayReads(device: string): Promise<void> {
    const owner = this.owner();
    if (!owner) return;
    await this.receipts?.replay(owner, device, (_key: string, request: Record<string, Object>): Promise<Object | undefined> =>
      this.invoke(device, 'maker:remote-resources:invoke', request, (): void => {
        if (this.owner() !== owner) throw new Error('OWNER_CHANGED');
      }));
  }

  async markRead(row: TeammateRosterEntry): Promise<void> {
    if (row.replyAt <= 0 || row.replyAt <= row.readAt) return;
    const request = this.request();
    const input: Record<string, Object> = {};
    input['at'] = Math.floor(row.replyAt);
    request['resourceRef'] = this.resourceRef(row.id);
    request['actionId'] = 'read';
    request['input'] = input;
    if (row.readAt >= 0) {
      await this.writeRead(row.deviceId, JSON.stringify([row.deviceId, row.id, '']), row.replyAt, request);
    }
    const key = JSON.stringify([row.deviceId, row.id]);
    this.localReadAt.set(key, Math.max(this.localReadAt.get(key) ?? 0, row.replyAt));
    const change: Record<string, Object> = {};
    change['collectionId'] = 'teammates';
    this.changed(row.deviceId, change);
  }

  private resourceRef(id: string): Record<string, Object> {
    const ref: Record<string, Object> = {};
    ref['collectionId'] = 'teammates';
    ref['kind'] = 'bot';
    ref['id'] = id;
    return ref;
  }

  private request(settings: boolean = false, includeCollection: boolean = true): Record<string, Object> {
    const request: Record<string, Object> = {};
    const client: Record<string, Object> = {};
    client['protocolVersion'] = 1;
    client['primitives'] = settings ? ['status', 'session-link', 'form'] : ['status', 'session-link', 'session-controls'];
    request['client'] = client;
    if (includeCollection) request['collectionId'] = 'teammates';
    return request;
  }

  private async invoke(device: string, channel: string, request: Record<string, Object>,
    preSend?: () => void): Promise<Object | undefined> {
    const revision = this.revision;
    await this.openLink(device);
    return await this.call(device, channel, [request], revision, preSend);
  }

  private async call(device: string, channel: string, args: Object[], revision: number,
    preSend?: () => void): Promise<Object | undefined> {
    const options = new DlInvokeOptions();
    options.channel = channel;
    options.args = args;
    options.timeoutMs = 10000;
    options.preSend = (): void => {
      if (this.revision !== revision) throw new Error('账号已切换');
      preSend?.();
    };
    const result = unwrapInvokeResult(await this.client.invoke(device, options));
    if (this.revision !== revision) throw new Error('账号已切换');
    return result;
  }
}
