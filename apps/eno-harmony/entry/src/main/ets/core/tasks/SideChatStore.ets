import { common } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { REQUEST_TIMEOUT_MS } from '../device-link/DlProtocol';
import { DlClient, DlInvokeOptions } from '../device-link/DlClient';
import { RemoteSession, RemoteMessage, parseSession, readStr, recordOrEmpty } from './TaskModels';
import { TaskStore, unwrapInvokeResult } from './TaskStore';
import { WorkspacePreferenceStorage } from './NewSessionPreferenceStore';
import { forkErrorCode } from './TaskFork';
import { deleteUnpromotedSideChat, sideChatMatches } from './SideChatClose';
import { parseSharedTaskPeerKey } from '../shared-tasks/SharedTaskScope';

const QUOTE_MAX_CHARS = 4000;

export function truncateSideChatQuote(text: string): string {
  return text.length > QUOTE_MAX_CHARS ? text.slice(0, QUOTE_MAX_CHARS) + '…' : text;
}

export function canUseSideChats(session: RemoteSession | undefined, device: string): boolean {
  return session !== undefined && !session.remoteHostId && !['bot', 'review'].includes(session.source)
    && !session.pendingLocalCreation && parseSharedTaskPeerKey(device) === null;
}
export function mergeVisibleSideChats(listed: RemoteSession[], cached: RemoteSession[], parentId: string): RemoteSession[] {
  const rows = new Map<string, RemoteSession>();
  for (const row of listed) {
    if (row.source === 'side-chat' && row.parentSessionId === parentId && !row.pendingLocalCreation) rows.set(row.id, row);
  }
  for (const row of listed) {
    if (!row.pendingLocalCreation) continue;
    const current = cached.find((item: RemoteSession): boolean => item.id === row.id);
    if (current?.source === 'side-chat' && current.parentSessionId === parentId) rows.set(row.id, current);
  }
  for (const row of cached) {
    if (row.source === 'side-chat' && row.parentSessionId === parentId && (row.pendingLocalCreation || rows.has(row.id))) {
      rows.set(row.id, row);
    }
  }
  return Array.from(rows.values()).filter((row: RemoteSession): boolean => row.status === 'active');
}

export function sideChatErrorKey(error: Object): string {
  const code = forkErrorCode(error);
  if (['CHANNEL_NOT_ALLOWED', 'UNSUPPORTED_CAPABILITY'].includes(code)) return 'v142_side_unsupported';
  if (code === 'NO_PRIOR_ASSISTANT') return 'v142_side_wait_reply';
  return 'v142_side_create_failed';
}
export function sideChatVisibleMessages(session: RemoteSession | undefined, rows: RemoteMessage[]): RemoteMessage[] {
  if (session === undefined || (session.source !== 'side-chat' && !session.sideChatPromoted)) return rows;
  const boundary = Date.parse(session.createdAt);
  return rows.filter((row: RemoteMessage): boolean => Date.parse(row.createdAt) >= boundary);
}
class SavedSideChat { id: string = ''; createdAt: string = ''; }
function sideChatPreview(parent: RemoteSession, saved: SavedSideChat): RemoteSession {
  const child = new RemoteSession();
  child.id = saved.id; child.createdAt = saved.createdAt; child.updatedAt = saved.createdAt;
  child.parentSessionId = parent.id; child.source = 'side-chat'; child.status = 'active';
  child.title = parent.title; child.userId = parent.userId; child.agentKind = parent.agentKind;
  child.model = parent.model; child.providerId = parent.providerId; child.permissionMode = parent.permissionMode;
  child.effort = parent.effort; child.fastMode = parent.fastMode; child.workspaceKind = parent.workspaceKind;
  child.workingDir = parent.workingDir; child.agentDeviceId = parent.agentDeviceId; child.extraDirs = parent.extraDirs;
  child.pendingLocalCreation = true;
  return child;
}

/** Only child identities are persisted here; existing composer storage owns draft text and attachments. */
export class SideChatStore {
  private client: DlClient;
  private tasks: TaskStore;
  private scope: () => string;
  private storageOwner: () => string;
  private openLink: (device: string) => Promise<void>;
  private clearLocal: (device: string, child: string) => Promise<void>;
  private storage: WorkspacePreferenceStorage;
  private running: Set<string> = new Set();
  private discarded: Set<string> = new Set();
  private creationTimeoutMs: number;
  private writes: Promise<void> = Promise.resolve();
  constructor(client: DlClient, tasks: TaskStore, scope: () => string, storageOwner: () => string,
    openLink: (device: string) => Promise<void>, clearLocal: (device: string, child: string) => Promise<void>,
    storage: WorkspacePreferenceStorage = new WorkspacePreferenceStorage(),
    creationTimeoutMs: number = REQUEST_TIMEOUT_MS) {
    this.client = client; this.tasks = tasks; this.scope = scope; this.storageOwner = storageOwner;
    this.openLink = openLink; this.clearLocal = clearLocal; this.storage = storage; this.creationTimeoutMs = creationTimeoutMs;
  }
  async init(context: common.Context): Promise<void> { await this.storage.init(context); }
  private key(device: string, parent: string): string {
    return 'cindy.sideChatCreation.v1:' + JSON.stringify([this.storageOwner(), device, parent]);
  }
  private async saved(key: string): Promise<SavedSideChat[]> {
    const raw = await this.storage.get(key, '');
    if (!raw) return [];
    try {
      const rows = JSON.parse(raw) as Object;
      if (!Array.isArray(rows)) return [];
      return (rows as SavedSideChat[]).filter((row: SavedSideChat): boolean =>
        row !== null && typeof row.id === 'string' && typeof row.createdAt === 'string');
    } catch (error) { return []; }
  }
  private update(key: string, child: SavedSideChat, add: boolean): Promise<void> {
    const change = async (): Promise<void> => {
      const before = await this.saved(key);
      const rows = before.filter((row: SavedSideChat): boolean => row.id !== child.id);
      if (add) rows.push(child);
      await this.storage.set(key, JSON.stringify(rows));
    };
    const next = this.writes.then(change, change); this.writes = next; return next;
  }
  private async invoke(device: string, channel: string, args: Object[], owner: string): Promise<Object | undefined> {
    const options = new DlInvokeOptions(); options.channel = channel; options.args = args;
    let expired = false;
    const preSend = (): void => {
      if (expired || owner !== this.scope()) throw new Error('[CANCELLED]');
    };
    options.preSend = preSend;
    const call = async (): Promise<Object | undefined> => {
      await this.openLink(device); preSend();
      return unwrapInvokeResult(await this.client.invoke(device, options));
    };
    if (channel !== 'maker:side-chat:v1') return call();
    let timer = -1;
    const deadline = new Promise<Object | undefined>((_resolve, reject) => {
      timer = setTimeout(() => {
        expired = true;
        reject(new Error('[INVOKE_TIMEOUT]'));
      }, this.creationTimeoutMs);
    });
    try { return await Promise.race([call(), deadline]); }
    finally { clearTimeout(timer); }
  }
  async create(parent: RemoteSession, device: string, supportsChildId: boolean): Promise<RemoteSession> {
    const owner = this.scope();
    if (!supportsChildId) {
      const row = parseSession(recordOrEmpty(await this.invoke(device, 'maker:side-chat:v1', [parent.id], owner)));
      if (owner !== this.scope()) throw new Error('[CANCELLED]');
      this.tasks.upsertSession(device, row); return row;
    }
    const saved = new SavedSideChat(); saved.id = util.generateRandomUUID(); saved.createdAt = new Date().toISOString();
    const child = sideChatPreview(parent, saved);
    const key = this.key(device, parent.id);
    await this.update(key, saved, true);
    if (owner !== this.scope()) throw new Error('[CANCELLED]');
    this.tasks.upsertSession(device, child);
    void this.run(child, device, key, owner);
    return child;
  }
  async retry(child: RemoteSession, device: string): Promise<void> {
    if (!child.pendingLocalCreation || !child.sideChatCreationError) return;
    await this.run(child, device, this.key(device, child.parentSessionId), this.scope());
  }
  private async run(child: RemoteSession, device: string, key: string, owner: string): Promise<void> {
    const operation = JSON.stringify([owner, device, child.id]);
    if (this.running.has(operation)) return;
    this.running.add(operation);
    child.sideChatCreationError = '';
    this.tasks.upsertSession(device, child);
    try {
      const request: Record<string, Object> = {}; request['parentSessionId'] = child.parentSessionId; request['childId'] = child.id;
      const ready = parseSession(recordOrEmpty(await this.invoke(device, 'maker:side-chat:v1', [request], owner)));
      if (owner !== this.scope()) return;
      if (!sideChatMatches(ready, child.id, child.parentSessionId) || ready.source !== 'side-chat') throw new Error('[SIDE_CHAT_IDENTITY_MISMATCH]');
      if (this.discarded.has(operation)) {
        await deleteUnpromotedSideChat(child.id, (channel: string, args: Object[]) => this.invoke(device, channel, args, owner));
      } else this.tasks.upsertSession(device, ready);
      const saved = new SavedSideChat(); saved.id = child.id;
      await this.update(key, saved, false);
    } catch (error) {
      if (owner !== this.scope()) return;
      if (this.discarded.has(operation)) {
        hilog.warn(0x0000, 'CindySideChat', 'discarded follow-up cleanup failed: %{public}s', forkErrorCode(error));
      } else {
        const mirrored = this.tasks.findSessionById(child.id, device);
        if (mirrored === undefined || mirrored.pendingLocalCreation) {
          child.sideChatCreationError = sideChatErrorKey(error); this.tasks.upsertSession(device, child);
        } else hilog.warn(0x0000, 'CindySideChat', 'follow-up confirmed; receipt cleanup failed: %{public}s', forkErrorCode(error));
      }
    } finally { this.running.delete(operation); this.discarded.delete(operation); }
  }
  async discard(child: RemoteSession, device: string): Promise<void> {
    const owner = this.scope(), operation = JSON.stringify([owner, device, child.id]);
    if (this.running.has(operation)) this.discarded.add(operation);
    const saved = new SavedSideChat(); saved.id = child.id;
    await this.update(this.key(device, child.parentSessionId), saved, false);
    if (owner !== this.scope()) return;
    await this.clearLocal(device, child.id);
    if (owner !== this.scope()) return;
    this.tasks.removeLocalSession(device, child.id);
  }
  async clearEditor(device: string, child: string): Promise<void> { await this.clearLocal(device, child); }
  async forget(device: string, parent: string, id: string): Promise<void> {
    const saved = new SavedSideChat(); saved.id = id;
    await this.update(this.key(device, parent), saved, false);
  }
  private restoredPreview(parent: RemoteSession, device: string, saved: SavedSideChat, owner: string): RemoteSession {
    const row = this.tasks.findSessionById(saved.id, device) ?? sideChatPreview(parent, saved);
    if (row.pendingLocalCreation && !row.sideChatCreationError
      && !this.running.has(JSON.stringify([owner, device, row.id]))) {
      row.sideChatCreationError = 'v142_side_create_failed';
    }
    return row;
  }
  async pending(parent: RemoteSession, device: string): Promise<RemoteSession[]> {
    const owner = this.scope();
    await this.writes;
    const saved = await this.saved(this.key(device, parent.id));
    if (owner !== this.scope()) throw new Error('[CANCELLED]');
    return saved.map((identity: SavedSideChat): RemoteSession => {
      const row = this.restoredPreview(parent, device, identity, owner);
      this.tasks.upsertSession(device, row); return row;
    });
  }
  async list(parent: RemoteSession, device: string): Promise<RemoteSession[]> {
    const owner = this.scope(), key = this.key(device, parent.id);
    const ids = await this.invoke(device, 'maker:side-chat:list:v1', [parent.id], owner) as Object[];
    const children = await Promise.all(ids.map(async (raw: Object): Promise<RemoteSession> =>
      parseSession(recordOrEmpty(await this.invoke(device, 'local-db:sessions:get', [readStr(recordOrEmpty(raw), 'id')], owner)))));
    if (owner !== this.scope()) throw new Error('[CANCELLED]');
    await this.writes;
    const saved = await this.saved(key);
    if (owner !== this.scope()) throw new Error('[CANCELLED]');
    for (const child of children) this.tasks.upsertSession(device, child);
    for (const pending of saved) {
      if (owner !== this.scope()) throw new Error('[CANCELLED]');
      if (children.some((child: RemoteSession): boolean => child.id === pending.id)) { await this.update(key, pending, false); continue; }
      const child = this.restoredPreview(parent, device, pending, owner);
      children.push(child); this.tasks.upsertSession(device, child);
    }
    return children.filter((row: RemoteSession): boolean => sideChatMatches(row, row.id, parent.id)
      && (row.status === 'active' || row.status === 'archived'));
  }
}
