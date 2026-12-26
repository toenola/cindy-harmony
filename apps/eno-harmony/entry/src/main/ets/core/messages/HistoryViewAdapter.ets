/** Host-owned reading projections. Does not change persisted messages or transcripts. */
import { DlClient, DlInvokeOptions } from '../device-link/DlClient';
import { unwrapInvokeResult } from '../tasks/TaskStore';
import { RemoteMessage, parseMessage, readBool, readNum, readObj, readStr, recordOrEmpty } from '../tasks/TaskModels';
import { hasHistoryWorkReference } from './HistoryWorkPresentation';

export const HISTORY_PLACEHOLDER_PREFIX = 'history-work:';

export class HistoryProjectionPage {
  messages: RemoteMessage[] = [];
  nextCursor: string = '';
  hasMore: boolean = false;
}

export class QuestionReadingSection {
  readonly deviceId: string;
  readonly sessionId: string;
  readonly lease: string;
  messages: RemoteMessage[];
  nextCursor: string;
  hasMore: boolean;

  constructor(deviceId: string, sessionId: string, lease: string, page: HistoryProjectionPage) {
    this.deviceId = deviceId;
    this.sessionId = sessionId;
    this.lease = lease;
    this.messages = page.messages;
    this.nextCursor = page.nextCursor;
    this.hasMore = page.hasMore;
  }

  prepend(page: HistoryProjectionPage): void {
    const existing = new Set(this.messages.map((row: RemoteMessage): string => row.id));
    this.messages = page.messages.filter((row: RemoteMessage): boolean => !existing.has(row.id)).concat(this.messages);
    this.nextCursor = page.nextCursor;
    this.hasMore = page.hasMore;
  }

  appendFollowing(page: HistoryProjectionPage): boolean {
    if (page.messages.length === 0) return false;
    const start = this.messages.findIndex((row: RemoteMessage): boolean => row.id === page.messages[0].id);
    if (start < 0) return false;
    const overlap = this.messages.slice(start);
    if (overlap.length >= page.messages.length || !overlap.every((row: RemoteMessage, index: number): boolean =>
      sameProjectedRow(row, page.messages[index]))) return false;
    this.messages = this.messages.slice(0, start).concat(page.messages);
    return true;
  }

  sourceRows(): RemoteMessage[] {
    return this.messages.filter((row: RemoteMessage): boolean => !row.id.startsWith(HISTORY_PLACEHOLDER_PREFIX));
  }
}

function sameProjectedRow(left: RemoteMessage, right: RemoteMessage): boolean {
  if (left.id !== right.id) return false;
  const a = readObj(left.agentMeta, 'historyWork');
  const b = readObj(right.agentMeta, 'historyWork');
  return readStr(a, 'firstMessageId') === readStr(b, 'firstMessageId')
    && readStr(a, 'lastMessageId') === readStr(b, 'lastMessageId')
    && readNum(a, 'messageCount', 0) === readNum(b, 'messageCount', 0)
    && readNum(a, 'toolCount', 0) === readNum(b, 'toolCount', 0);
}

export class QuestionHistoryLocation {
  found: boolean = false;
  section: QuestionReadingSection | null = null;
}

export function projectedHistorySourceId(row: RemoteMessage): string {
  return readStr(readObj(row.agentMeta, 'historyWork'), 'firstMessageId') || row.id;
}

function projectedHistoryBoundary(current: RemoteMessage[], latest: RemoteMessage[]): number {
  if (latest.length === 0) return -1;
  const first = latest[0];
  const source = projectedHistorySourceId(first);
  return current.findIndex((row: RemoteMessage) => row.id === first.id || projectedHistorySourceId(row) === source);
}

/** Mobile retains a prefix only when the new first source has an exact boundary. */
export function projectedHistoryPrefix(current: RemoteMessage[], latest: RemoteMessage[], hasMore: boolean): RemoteMessage[] {
  if (!hasMore) return [];
  const boundary = projectedHistoryBoundary(current, latest);
  return boundary > 0 ? current.slice(0, boundary) : [];
}

/** Time detects a possible gap, never authorizes stitching. Same-time rows can have different rowids. */
export function projectedHistoryNeedsBridge(prior: RemoteMessage[], latest: RemoteMessage[], hasMore: boolean): boolean {
  return hasMore && prior.length > 0 && latest.length > 0
    && projectedHistoryBoundary(prior, latest) < 0
    && Date.parse(latest[0].createdAt) >= Date.parse(prior[0].createdAt);
}

export function historyViewUnavailable(message: string): boolean {
  return /CHANNEL_NOT_ALLOWED|UNSUPPORTED_CAPABILITY|not registered|No handler/i.test(message);
}

export function parseHistoryProjection(value: Object | undefined, sessionId: string): HistoryProjectionPage {
  const root = recordOrEmpty(value);
  if (root['version'] !== 1 || !Array.isArray(root['items'])) throw new Error('Invalid history view');
  const page = new HistoryProjectionPage();
  page.nextCursor = readStr(root, 'nextCursor');
  page.hasMore = readBool(root, 'hasMore', false);
  appendProjectionItems(root['items'], sessionId, page.messages);
  if (page.hasMore && page.nextCursor.length === 0) throw new Error('History cursor did not advance');
  return page;
}

function appendProjectionItems(value: Object, sessionId: string, rows: RemoteMessage[], depth: number = 0,
  parents: Object[] = []): void {
  if (!Array.isArray(value) || depth > 32) throw new Error('Invalid history items');
  for (const raw of value as Object[]) {
    const item = recordOrEmpty(raw);
    if (item['type'] === 'messages' && Array.isArray(item['messages'])) {
      const messages = (item['messages'] as Object[]).map((message: Object): RemoteMessage => parseMessage(recordOrEmpty(message)));
      const deferred = readObj(item, 'deferred');
      if (readStr(deferred, 'key')) {
        const anchor = readStr(deferred, 'anchorClientId') || readStr(item, 'key');
        const owner = messages.find((message: RemoteMessage) => message.clientId === anchor || message.id === anchor) ?? messages[0];
        if (owner !== undefined) {
          owner.agentMeta['historyWork'] = deferred;
          owner.agentMeta['historyWorkDeferred'] = true;
        }
      }
      for (const message of messages) {
        if (parents.length > 0) message.agentMeta['historyWorkParents'] = parents;
        rows.push(message);
      }
    } else if (item['type'] === 'work') {
      const summary = readObj(item, 'summary');
      if (Array.isArray(item['children'])) {
        const ancestors = readStr(summary, 'key') ? parents.concat([summary]) : parents;
        appendProjectionItems(item['children'], sessionId, rows, depth + 1, ancestors);
        continue;
      }
      const key = readStr(summary, 'key');
      if (!key) throw new Error('Invalid history work summary');
      const row = new RemoteMessage();
      row.id = HISTORY_PLACEHOLDER_PREFIX + key;
      row.clientId = row.id;
      row.sessionId = sessionId;
      row.role = 'thinking';
      const start = readNum(summary, 'startedAtMs', 0);
      row.createdAt = new Date(Number.isFinite(start) ? start : 0).toISOString();
      const content: Record<string, Object> = {};
      content['text'] = '';
      content['durationMs'] = Math.max(0, readNum(summary, 'endedAtMs', start) - start);
      row.content = content;
      row.agentMeta['historyWork'] = summary;
      row.agentMeta['historyWorkPatchable'] = depth === 0;
      if (parents.length > 0) row.agentMeta['historyWorkParents'] = parents;
      if (readStr(summary, 'parentToolUseId')) row.agentMeta['parentUuid'] = readStr(summary, 'parentToolUseId');
      rows.push(row);
    } else throw new Error('Unsupported history item');
  }
}

function validateHistoryReference(summary: Record<string, Object>): void {
  if (!hasHistoryWorkReference(summary)) {
    throw new Error('Invalid history work reference');
  }
}

export class HistoryViewAdapter {
  private cursors: Map<string, string> = new Map();
  private generations: Map<string, number> = new Map();
  private pending: Map<string, Promise<HistoryProjectionPage>> = new Map();
  private disabled: Set<string> = new Set();
  private connectionIds: Map<string, string> = new Map();
  private intents: Map<string, Map<string, Record<string, Object>>> = new Map();
  private intentWrites: Map<string, Promise<void>> = new Map();
  private intentEpoch: number = 0;
  private key(deviceId: string, sessionId: string): string { return JSON.stringify([deviceId, sessionId]); }

  cursor(deviceId: string, sessionId: string): string {
    return this.cursors.get(this.key(deviceId, sessionId)) ?? '';
  }

  replaceCursor(deviceId: string, sessionId: string, cursor: string): void {
    this.cursors.set(this.key(deviceId, sessionId), cursor);
  }

  async release(client: DlClient, deviceId: string, sessionId: string, workKey: string = ''): Promise<void> {
    const key = this.key(deviceId, sessionId);
    const intents = this.intents.get(key);
    if (intents === undefined) return;
    if (workKey) intents.delete(workKey); else intents.clear();
    const connection = client.connectionIdentity(deviceId);
    const epoch = this.intentEpoch;
    const previous = this.intentWrites.get(key) ?? Promise.resolve();
    const write = previous.catch(() => {}).then(async (): Promise<void> => {
      if (connection !== client.connectionIdentity(deviceId) || epoch !== this.intentEpoch) return;
      const refs: Object[] = [];
      (this.intents.get(key) ?? new Map<string, Record<string, Object>>())
        .forEach((ref: Record<string, Object>) => refs.push(ref));
      await this.invoke(client, deviceId, 'local-db:messages:view-intent', [sessionId, refs]);
    });
    this.intentWrites.set(key, write);
    try { await write; }
    finally { if (this.intentWrites.get(key) === write) this.intentWrites.delete(key); }
  }

  available(client: DlClient, deviceId: string, sessionId: string): boolean {
    const key = this.key(deviceId, sessionId);
    const connection = client.connectionIdentity(deviceId);
    if (this.connectionIds.get(key) !== connection) {
      this.reset(deviceId, sessionId);
      this.connectionIds.set(key, connection);
    }
    return client.supportsHistoryView(deviceId) && !this.disabled.has(this.key(deviceId, sessionId));
  }

  reset(deviceId: string, sessionId: string): void {
    const key = this.key(deviceId, sessionId);
    this.generations.set(key, (this.generations.get(key) ?? 0) + 1);
    this.cursors.delete(key);
    this.disabled.delete(key);
    this.intents.delete(key);
  }

  clear(): void {
    this.intentEpoch += 1;
    this.generations.forEach((generation: number, key: string) => this.generations.set(key, generation + 1));
    this.cursors.clear();
    this.disabled.clear();
    this.pending.clear();
    this.intents.clear();
    this.connectionIds.clear();
    this.intentWrites.clear();
  }

  async page(client: DlClient, deviceId: string, sessionId: string, older: boolean, identity: string, isCurrent: () => boolean): Promise<HistoryProjectionPage> {
    const key = this.key(deviceId, sessionId);
    const generation = this.generations.get(key) ?? 0;
    this.generations.set(key, generation);
    const before = older ? this.cursors.get(key) ?? '' : '';
    const requestKey = JSON.stringify([key, generation, identity, before]);
    const existing = this.pending.get(requestKey);
    if (existing !== undefined) return existing;
    const operation = this.readPage(client, deviceId, sessionId, before, generation, older, isCurrent);
    this.pending.set(requestKey, operation);
    try { return await operation; }
    finally { if (this.pending.get(requestKey) === operation) this.pending.delete(requestKey); }
  }

  async detachedPage(client: DlClient, deviceId: string, sessionId: string, before: string,
    isCurrent: () => boolean): Promise<HistoryProjectionPage | null> {
    if (!isCurrent()) return null;
    const options: Record<string, Object> = { 'before': before, 'lazyDetails': true, 'workLines': true };
    const page = parseHistoryProjection(
      await this.invoke(client, deviceId, 'local-db:messages:view', [sessionId, options]), sessionId);
    if (!isCurrent()) return null;
    if (page.hasMore && page.nextCursor === before) throw new Error('History cursor did not advance');
    return page;
  }

  private async readPage(client: DlClient, deviceId: string, sessionId: string, before: string,
    generation: number, older: boolean, isCurrent: () => boolean): Promise<HistoryProjectionPage> {
    const key = this.key(deviceId, sessionId);
    const connection = client.connectionIdentity(deviceId);
    const options: Record<string, Object> = {};
    if (before) options['before'] = before;
    options['lazyDetails'] = true;
    options['workLines'] = true;
    try {
      const page = parseHistoryProjection(await this.invoke(client, deviceId, 'local-db:messages:view', [sessionId, options]), sessionId);
      if (!isCurrent() || (this.generations.get(key) ?? 0) !== generation
        || connection !== client.connectionIdentity(deviceId)) throw new Error('History read superseded');
      if (older && page.hasMore && page.nextCursor === before) throw new Error('History cursor did not advance');
      if (older || !this.cursors.has(key)) this.cursors.set(key, page.nextCursor);
      return page;
    } catch (e) {
      if (e instanceof Error && historyViewUnavailable(e.message)
        && isCurrent() && (this.generations.get(key) ?? 0) === generation
        && connection === client.connectionIdentity(deviceId)) this.disabled.add(key);
      if (e instanceof Error) {
        throw e;
      } else {
        throw new Error('History read failed');
      }
    }
  }

  async retain(client: DlClient, deviceId: string, sessionId: string,
    summary: Record<string, Object>, isCurrent: () => boolean): Promise<void> {
    if (!isCurrent()) return;
    validateHistoryReference(summary);
    const key = this.key(deviceId, sessionId);
    const intents = this.intents.get(key) ?? new Map<string, Record<string, Object>>();
    intents.set(readStr(summary, 'key'), summary);
    this.intents.set(key, intents);
    const previous = this.intentWrites.get(key) ?? Promise.resolve();
    const write = previous.catch(() => {}).then(async (): Promise<void> => {
      if (!isCurrent()) return;
      const refs: Object[] = [];
      intents.forEach((ref: Record<string, Object>) => refs.push(ref));
      await this.invoke(client, deviceId, 'local-db:messages:view-intent', [sessionId, refs]);
    });
    this.intentWrites.set(key, write);
    try { await write; }
    catch (error) {
      if (error instanceof Error) {
        if (!historyViewUnavailable(error.message)) throw error;
      } else {
        throw new Error('History intent failed');
      }
    }
    finally { if (this.intentWrites.get(key) === write) this.intentWrites.delete(key); }
  }

  async details(client: DlClient, deviceId: string, sessionId: string,
    summary: Record<string, Object>, isCurrent: () => boolean, onPage: (rows: RemoteMessage[]) => void,
    retain: boolean = true): Promise<void> {
    if (!isCurrent()) return;
    validateHistoryReference(summary);
    const key = this.key(deviceId, sessionId);
    const generation = this.generations.get(key) ?? 0;
    const connection = client.connectionIdentity(deviceId);
    const current = (): boolean => isCurrent() && generation === (this.generations.get(key) ?? 0)
      && connection === client.connectionIdentity(deviceId);
    if (retain) await this.retain(client, deviceId, sessionId, summary, current);
    let after = '';
    const seen = new Set<string>();
    while (current()) {
      const options: Record<string, Object> = {};
      if (after) options['after'] = after;
      const root = recordOrEmpty(await this.invoke(client, deviceId, 'local-db:messages:work-details', [sessionId, summary, options]));
      if (!current()) return;
      if (root['version'] !== 1 || !Array.isArray(root['messages'])) throw new Error('Invalid history details');
      const rows: RemoteMessage[] = [];
      for (const raw of root['messages'] as Object[]) rows.push(parseMessage(recordOrEmpty(raw)));
      onPage(rows);
      if (!readBool(root, 'hasMore', false)) return;
      after = readStr(root, 'nextCursor');
      if (!after || seen.has(after)) throw new Error('History detail cursor did not advance');
      seen.add(after);
    }
  }

  private async invoke(client: DlClient, deviceId: string, channel: string, args: Object[]): Promise<Object | undefined> {
    const options = new DlInvokeOptions(); options.channel = channel; options.args = args;
    return unwrapInvokeResult(await client.invoke(deviceId, options));
  }
}
