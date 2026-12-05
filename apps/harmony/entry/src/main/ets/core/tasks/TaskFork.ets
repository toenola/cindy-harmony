import { util } from '@kit.ArkTS';
import { common } from '@kit.AbilityKit';
import { RemoteSession, parseSession, readStr, readNum, recordOrEmpty } from './TaskModels';
import { WorkspacePreferenceStorage } from './NewSessionPreferenceStore';
import { parseSharedTaskPeerKey } from '../shared-tasks/SharedTaskScope';

export type ForkInvoke = (channel: string, args: Object[]) => Promise<Object | undefined>;
export class TaskForkRequest {
  version: number = 1;
  action: string = 'create';
  requestId: string = '';
  sourceSessionId: string = '';
  messageClientId: string = '';
}
export class TaskForkResult {
  state: string = 'unknown';
  session: RemoteSession | undefined = undefined;
}
export function forkErrorCode(error: Object): string {
  const field = readStr(recordOrEmpty(error), 'code');
  const text = error instanceof Error ? error.message.replace(/^(?:\[IPC_ERROR\]\s*)+/, '') : '';
  return (field && field !== 'IPC_ERROR' && field !== 'UNKNOWN' ? field
    : /^\[([A-Z_]+)\]/.exec(text)?.[1] ?? '').replace(/^DEVICE_LINK_/, '');
}
export function forkTransportFailure(error: Object): boolean {
  const code = forkErrorCode(error);
  return !code || code === 'UNKNOWN' || ['INVOKE_TIMEOUT', 'TIMEOUT', 'REQUEST_TIMEOUT', 'NOT_CONNECTED',
    'LINK_CLOSED', 'LINK_NOT_OPEN', 'PEER_RESET', 'BACKPRESSURE', 'DEVICE_OFFLINE', 'DEVICE_UNRESPONSIVE',
    'NETWORK_UNAVAILABLE', 'NETWORK_ERROR', 'REMOTE_RESULT_UNKNOWN', 'REMOTE_TIMEOUT'].includes(code);
}
export function forgetForkRequest(action: string, error: Object): boolean {
  const code = forkErrorCode(error);
  if (action === 'status') return code === 'NOT_FOUND';
  return ['NOT_FOUND', 'INVALID_PARAMS', 'PRECONDITION_FAILED', 'UNSUPPORTED_CAPABILITY', 'SOURCE_NEVER_RAN',
    'NO_PRIOR_ASSISTANT', 'FORK_UNSUPPORTED_HISTORY', 'CODEX_FORK_STATE_UNAVAILABLE'].includes(code)
    || code.startsWith('REMOTE_AGENT_');
}
export function taskAllowsFork(session: RemoteSession | undefined, device: string): boolean {
  return session !== undefined && session.status === 'active' && !session.remoteHostId
    && !session.pendingLocalCreation
    && !['bot', 'review', 'plugin-page', 'group-chat'].includes(session.source)
    && (session.source !== 'side-chat' || session.sideChatPromoted)
    && parseSharedTaskPeerKey(device) === null;
}
export function forkFailureKey(error: Object): string {
  const code = forkErrorCode(error);
  if (['NO_PRIOR_ASSISTANT', 'SOURCE_NEVER_RAN'].includes(code)) return 'v142_fork_no_reply';
  if (['FORK_UNSUPPORTED_HISTORY', 'CODEX_FORK_STATE_UNAVAILABLE'].includes(code)) return 'v142_fork_history_unavailable';
  if (['UNSUPPORTED_CAPABILITY', 'CHANNEL_NOT_ALLOWED', 'INVALID_PARAMS'].includes(code)) return 'v142_fork_unsupported';
  if (code === 'FORK_RECEIPT_UNAVAILABLE') return 'v142_fork_pending';
  return 'v142_fork_failed';
}

/** Same bounded newest-first search as Mobile sessionListFork; never use the running turn. */
export async function latestForkReply(sessionId: string, device: string, invoke: ForkInvoke,
  assertCurrent: () => void): Promise<string> {
  const session = parseSession(recordOrEmpty(await invoke('local-db:sessions:get', [sessionId])));
  assertCurrent();
  if (session.id !== sessionId || !taskAllowsFork(session, device)) throw new Error('[FORK_UNSUPPORTED_HISTORY]');
  const beforeTs = session.activeTurnStartedAt > session.lastTurnEndedAt
    ? (session.lastTurnEndedAt ? session.lastTurnEndedAt + 1 : session.activeTurnStartedAt) : 0;
  const clearedAt = session.clearedAt ? Date.parse(session.clearedAt) : -Infinity;
  let before = '';
  for (let page = 0; page < 3; page++) {
    const options: Record<string, Object> = {}; options['limit'] = 100;
    if (before) options['before'] = before;
    else if (beforeTs) options['beforeTs'] = beforeTs;
    const result = await invoke('local-db:messages:list', [sessionId, options]);
    assertCurrent();
    const rows = (result as Object[]).map((raw: Object): Record<string, Object> => recordOrEmpty(raw));
    rows.sort((left: Record<string, Object>, right: Record<string, Object>): number => {
      const timeOrder = readStr(right, 'createdAt').localeCompare(readStr(left, 'createdAt'));
      if (timeOrder !== 0) return timeOrder;
      return typeof right['rowid'] === 'number' && typeof left['rowid'] === 'number'
        ? (right['rowid'] as number) - (left['rowid'] as number) : 0;
    });
    for (const row of rows) {
      const time = Date.parse(readStr(row, 'createdAt'));
      if (readStr(row, 'sessionId') === sessionId && readStr(row, 'role') === 'assistant' && readStr(row, 'clientId').trim()
        && (row['rewindAt'] === undefined || row['rewindAt'] === null) && time > clearedAt && (!beforeTs || time < beforeTs)) return readStr(row, 'clientId').trim();
    }
    const trimmed = rows.some((row: Record<string, Object>): boolean => recordOrEmpty(row['agentMeta'])['remoteRowsTrimmed'] === true);
    const oldest = rows.length > 0 ? rows[rows.length - 1] : undefined;
    if ((rows.length < 100 && !trimmed) || oldest === undefined || !readStr(oldest, 'id') || readStr(oldest, 'id') === before
      || Date.parse(readStr(oldest, 'createdAt')) <= clearedAt) break;
    before = readStr(oldest, 'id');
  }
  throw new Error('[NO_PRIOR_ASSISTANT]');
}

/** Host receipts own deduplication. A lost write is followed by at most one status read. */
export class TaskForkStore {
  private storage: WorkspacePreferenceStorage;
  private active: Set<string> = new Set();
  constructor(storage: WorkspacePreferenceStorage = new WorkspacePreferenceStorage()) { this.storage = storage; }
  async init(context: common.Context): Promise<void> { await this.storage.init(context); }

  async supported(invoke: ForkInvoke): Promise<boolean> {
    const request: Record<string, Object> = {}; request['action'] = 'capabilities';
    try {
      return readNum(recordOrEmpty(await invoke('maker:fork', [request])), 'forkRequestVersion', 0) === 1;
    } catch (error) {
      if (['INVALID_PARAMS', 'UNSUPPORTED_CAPABILITY', 'CHANNEL_NOT_ALLOWED'].includes(forkErrorCode(error))) return false;
      throw error as Error;
    }
  }

  async runLatest(owner: string, device: string, session: string, invoke: ForkInvoke,
    assertCurrent: () => void): Promise<TaskForkResult> {
    const key = 'cindy.list-fork-anchor.v1:' + JSON.stringify([owner, device, session]);
    if (this.active.has(key)) { const busy = new TaskForkResult(); busy.state = 'busy'; return busy; }
    this.active.add(key);
    try {
      let anchor = await this.storage.get(key, '');
      assertCurrent();
      if (!anchor) {
        anchor = await latestForkReply(session, device, invoke, assertCurrent);
        await this.storage.set(key, anchor);
        assertCurrent();
      }
      const result = await this.run(owner, device, session, anchor, invoke, assertCurrent);
      if (['complete', 'failed', 'not-sent'].includes(result.state)) await this.storage.set(key, '');
      return result;
    } catch (error) {
      if (forgetForkRequest('create', error)) await this.storage.set(key, '');
      throw error as Error;
    } finally { this.active.delete(key); }
  }

  async run(owner: string, device: string, session: string, anchor: string,
    invoke: ForkInvoke, assertCurrent: () => void): Promise<TaskForkResult> {
    const key = 'cindy.fork-request.v1:' + JSON.stringify([owner, device, session, anchor]);
    const result = new TaskForkResult();
    if (this.active.has(key)) { result.state = 'busy'; return result; }
    this.active.add(key);
    try {
      const raw = await this.storage.get(key, '');
      assertCurrent();
      let request = new TaskForkRequest();
      if (raw) {
        let saved: Record<string, Object>;
        try { saved = recordOrEmpty(JSON.parse(raw) as Object); }
        catch (error) { throw new Error('[FORK_RECEIPT_UNAVAILABLE]'); }
        if (saved['version'] !== 1 || saved['action'] !== 'status' || saved['sourceSessionId'] !== session
          || saved['messageClientId'] !== anchor || !readStr(saved, 'requestId')) throw new Error('[FORK_RECEIPT_UNAVAILABLE]');
        request.action = 'status'; request.requestId = readStr(saved, 'requestId');
      } else request.requestId = util.generateRandomUUID();
      request.sourceSessionId = session; request.messageClientId = anchor;
      // Persist status before crossing the write boundary, including process restarts.
      const pending = new TaskForkRequest();
      pending.action = 'status'; pending.requestId = request.requestId;
      pending.sourceSessionId = session; pending.messageClientId = anchor;
      await this.storage.set(key, JSON.stringify(pending));
      assertCurrent();
      let receipt: Record<string, Object>;
      try {
        try { receipt = recordOrEmpty(await invoke('maker:fork', [request])); }
        catch (error) {
          if (request.action !== 'create' || !forkTransportFailure(error)) throw error as Error;
          try { receipt = recordOrEmpty(await invoke('maker:fork', [pending])); }
          catch (lookupError) {
            if (!forkTransportFailure(lookupError)) throw lookupError as Error;
            return result;
          }
        }
      } catch (error) {
        if (forgetForkRequest(request.action, error)) await this.storage.set(key, '');
        throw error as Error;
      }
      assertCurrent();
      result.state = readStr(receipt, 'state');
      if (result.state === 'complete') {
        result.session = parseSession(recordOrEmpty(receipt['session']));
        if (!result.session.id) throw new Error('[FORK_RECEIPT_UNAVAILABLE]');
        await this.storage.set(key, '');
      } else if (result.state === 'failed' || result.state === 'not-sent') await this.storage.set(key, '');
      return result;
    } finally { this.active.delete(key); }
  }
}
