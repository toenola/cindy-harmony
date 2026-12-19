import { AppServices } from '../AppServices';
import { PresenceSnapshot } from '../device-link/DlProtocol';
import { readStr, readObj, recordOrEmpty, RemoteSession } from './TaskModels';
import { Intent, createOfflineCompleteIntent, normalizeOfflineInboxIntents, resolveOfflineSnoozeIntent,
  projectSessionWithOfflineInboxIntent, evaluateOfflineInboxIntentReplay, isTransientRemoteError,
  isDeviceUnresponsiveRemoteError, isExplicitRemoteNotFoundError, isWorktreeChannelNotAllowedError,
  isTaskBusyArchiveBlockedError } from './homeActions';
import { isUnreadScheduleRun } from '../scheduler/automationPortable';

export function worktreeDecision(value: Object | undefined): string {
  const row = recordOrEmpty(value);
  if (row['hasWorktree'] === false) return '';
  if (row['hasWorktree'] !== true || typeof row['dirty'] !== 'boolean') return 'preflight';
  if (row['state'] === 'dirty' || row['state'] === 'git-operation') return 'dirty';
  if (row['state'] === undefined) return row['dirty'] ? 'dirty' : '';
  return row['state'] === 'clean' && !row['dirty'] ? '' : 'preflight';
}

export function inboxActivityChanged(error: Error): boolean {
  return error.message.includes('[PRECONDITION_FAILED] Inbox activity changed before completion');
}

export class OfflineInboxStore {
  private rows: Intent[] = [];
  private owner: string = '';
  private epoch: number = 0;
  private writes: Promise<void> = Promise.resolve();
  private active: Set<string> = new Set();
  private online: Set<string> = new Set();
  private changed: () => void;
  private rejected: (reason: string, title: string) => void;
  private read: () => void;

  constructor(changed: () => void, rejected: (reason: string, title: string) => void, read: () => void) {
    this.changed = changed; this.rejected = rejected; this.read = read;
  }
  find(device: string, id: string): Intent | undefined {
    return this.rows.find((row: Intent): boolean => row.deviceId === device && row.sessionId === id);
  }
  project(device: string, session: RemoteSession): RemoteSession {
    const row = this.find(device, session.id);
    if (!row) return session;
    const projected = projectSessionWithOfflineInboxIntent(session, row);
    const copy = JSON.parse(JSON.stringify(session)) as RemoteSession;
    copy.status = readStr(projected, 'status'); copy.pinnedAt = readStr(projected, 'pinnedAt');
    copy.snoozedAt = readStr(projected, 'snoozedAt'); copy.snoozedUntil = readStr(projected, 'snoozedUntil');
    copy.archivedAt = readStr(projected, 'archivedAt');
    return copy;
  }
  configure(owner: string, connected: boolean, devices: PresenceSnapshot[]): void {
    if (owner !== this.owner) {
      this.owner = owner; this.rows = []; this.active.clear(); this.online.clear();
      const epoch = ++this.epoch;
      if (owner) {
        this.writes = this.writes.then(async (): Promise<void> => {
          const json = await AppServices.instance.privateClientStorage.get('inbox.v1.' + owner, '[]');
          if (epoch !== this.epoch) return;
          this.rows = normalizeOfflineInboxIntents(JSON.parse(json) as Object[]);
          this.changed(); this.online.forEach((device: string): void => this.replay(device));
        }).catch((): void => { if (epoch === this.epoch) this.rejected('failed', ''); });
      }
    }
    const next = new Set<string>();
    if (connected && owner) {
      for (const device of devices) if (device.online && device.remoteControlEnabled) next.add(device.deviceId);
    }
    const previous = this.online;
    this.online = next;
    next.forEach((device: string): void => { if (!previous.has(device)) this.replay(device); });
  }
  private update(device: string, id: string, item: Intent | null, expected?: Intent): Promise<void> {
    const epoch = this.epoch, owner = this.owner;
    const write = this.writes.then(async (): Promise<void> => {
      if (epoch !== this.epoch || !owner || (expected && this.find(device, id) !== expected)) return;
      const rows = this.rows.filter((row: Intent): boolean => row.deviceId !== device || row.sessionId !== id);
      if (item) rows.unshift(item);
      const next = rows.slice(0, 200);
      await AppServices.instance.privateClientStorage.set('inbox.v1.' + owner, JSON.stringify(next));
      if (epoch !== this.epoch) return;
      this.rows = next; this.changed();
      if (item) this.replay(device);
    });
    this.writes = write.catch((): void => {});
    return write;
  }
  queue(device: string, session: RemoteSession, action: string, until: string | null): Promise<void> {
    const intent = action === 'undo' ? null : action === 'complete' ? createOfflineCompleteIntent(device, session.id, session)
      : resolveOfflineSnoozeIntent(device, session.id, session, until);
    return this.update(device, session.id, intent);
  }
  private async binding(device: string, id: string, current: () => boolean): Promise<boolean> {
    try {
      const raw = await AppServices.instance.invokeOwnedModule(device, 'maker:schedule:list',
        JSON.parse('[null,{"sessionBindings":true}]') as Object[], undefined, current);
      const list = Array.isArray(raw) ? raw : recordOrEmpty(raw)['schedules'];
      if (!Array.isArray(list)) throw new Error('preflight');
      return (list as Object[]).some((item: Object): boolean => {
        const row = recordOrEmpty(item);
        return row['status'] === 'active' && row['targetSessionId'] === id;
      });
    } catch (error) { if (isWorktreeChannelNotAllowedError(error as Error)) return false; throw error as Error; }
  }
  async snooze(device: string, id: string, until: string | null, current: () => boolean): Promise<void> {
    const app = AppServices.instance;
    const patch: Record<string, Object | null> = { 'snoozedUntil': until };
    const updated = recordOrEmpty(await app.invokeOwnedModule(device, 'local-db:sessions:patch-meta', [id, patch], undefined, current));
    if ((updated['snoozedUntil'] ?? null) !== until) throw new Error('snoozeFailed');
    const fields: Record<string, Object> = { 'snoozedUntil': readStr(updated, 'snoozedUntil'), 'snoozedAt': readStr(updated, 'snoozedAt') };
    if (current()) app.tasks.applyHomePatch(device, id, fields);
  }
  async markRead(device: string, id: string, session: Object, current: () => boolean, sameTurn: () => boolean): Promise<void> {
    const app = AppServices.instance, raw = recordOrEmpty(session);
    const activity = app.tasks.getLiveActivity(id, device);
    const token = activity?.phase === 'completed' ? activity.completionToken : '';
    const check = (): boolean => {
      if (!current()) return false;
      if (!sameTurn()) throw new Error('[PRECONDITION_FAILED] Inbox activity changed before completion');
      return true;
    };
    if (!check()) return;
    if (raw['inboxHandledAt'] !== undefined) {
      const request: Record<string, Object | null> = { 'inboxHandled': readStr(raw, 'lastActivityAt') || readStr(raw, 'userSendAt') || null };
      const result = recordOrEmpty(await app.invokeOwnedModule(device, 'local-db:sessions:patch-meta', [id, request], undefined, check));
      if (typeof result['inboxHandledAt'] !== 'string') throw new Error('failed');
      const fields: Record<string, Object> = { 'inboxHandledAt': result['inboxHandledAt'] };
      if (check()) app.tasks.applyHomePatch(device, id, fields);
    }
    if (!check()) return;
    const request: Record<string, Object> = { 'compact': true };
    try {
      const index = recordOrEmpty(await app.invokeOwnedModule(device, 'maker:schedule:list-sidebar-index-runs', [request], undefined, check));
      if (Array.isArray(index['runs'])) {
        for (const item of index['runs'] as Object[]) {
          const run = recordOrEmpty(item);
          if (run['sessionId'] === id && isUnreadScheduleRun(run)) {
            await app.invokeOwnedModule(device, 'maker:schedule:mark-run-read', [run['runId']], undefined, check);
          }
        }
      }
    } catch (err) { if (!isWorktreeChannelNotAllowedError(err as Error)) throw err as Error; }
    if (!check()) return;
    try {
      await app.invokeOwnedModule(device, 'notification:clear-session-attention',
        token ? [id, 'explicit', token] : [id, 'explicit'], undefined, check);
    } catch (err) { if (!isWorktreeChannelNotAllowedError(err as Error)) throw err as Error; }
    if (!check()) return;
    app.tasks.clearReadAttention(device, id);
    if (current()) this.read();
  }
  async leadBound(device: string, id: string, current: () => boolean): Promise<boolean> {
    try { return await this.binding(device, id, current); } catch { return false; }
  }
  private async apply(row: Intent, current: () => boolean): Promise<string> {
    const app = AppServices.instance, device = row.deviceId, id = row.sessionId;
    const invoke = (channel: string, args: Object[]): Promise<Object | undefined> =>
      app.invokeOwnedModule(device, channel, args, undefined, current);
    const activity = app.tasks.getLiveActivity(id, device);
    const fresh = recordOrEmpty(await invoke('local-db:sessions:get', [id]));
    if (!current()) return '';
    const decision = evaluateOfflineInboxIntentReplay(row, typeof fresh['id'] === 'string' ? fresh : null,
      { isRunning: app.messages.isSessionRunning(id, device) || app.tasks.getLiveActivity(id, device)?.phase === 'running' });
    if (decision.action === 'drop') return '';
    if (decision.action === 'reject') return decision.reason === 'preflight-unknown' ? 'preflight' : decision.reason.replace('-', '_');
    if (decision.action === 'apply-snooze') {
      await this.snooze(device, id, row.snoozedUntil ?? null, current); return '';
    }
    if (fresh['pinnedAt'] != null || await this.binding(device, id, current)) {
      await this.markRead(device, id, fresh, current, () => activity === app.tasks.getLiveActivity(id, device)); return '';
    }
    const request: Record<string, Object> = { 'action': 'state', 'sessionId': id };
    try {
      const state = recordOrEmpty(await invoke('maker:shared-task', [request]));
      if (readObj(state, 'detail')['status'] === 'active') return 'attached';
    } catch (err) { if (!isWorktreeChannelNotAllowedError(err as Error)) throw err as Error; }
    const reason = worktreeDecision(await invoke('worktree:removal-preview', [id]));
    if (reason) return reason === 'dirty' ? 'dirtyTree' : reason;
    const patch: Record<string, Object> = { 'status': 'archived' };
    const result = recordOrEmpty(await invoke('local-db:sessions:patch-meta', [id, patch]));
    patch['status'] = readStr(result, 'status') || 'archived'; patch['archivedAt'] = readStr(result, 'archivedAt');
    patch['snoozedAt'] = ''; patch['snoozedUntil'] = ''; patch['pinnedAt'] = readStr(result, 'pinnedAt');
    if (current()) app.tasks.applyHomePatch(device, id, patch);
    return '';
  }
  private replay(device: string): void {
    if (this.active.has(device) || !this.online.has(device)) return;
    const epoch = this.epoch;
    this.active.add(device);
    void this.drain(device, epoch).finally((): void => { if (epoch === this.epoch) this.active.delete(device); });
  }
  private async drain(device: string, epoch: number): Promise<void> {
    const visited = new Set<Intent>();
    while (epoch === this.epoch && this.online.has(device)) {
      const row = this.rows.find((item: Intent): boolean => item.deviceId === device && !visited.has(item));
      if (!row) return;
      visited.add(row);
      const current = (): boolean => epoch === this.epoch && this.online.has(device) && this.find(device, row.sessionId) === row;
      let reason = '';
      try { reason = await this.apply(row, current); }
      catch (err) {
        const error = err as Error;
        if (isTransientRemoteError(error) || isDeviceUnresponsiveRemoteError(error)
          || /TIMEOUT|NOT_CONNECTED|DEVICE_OFFLINE|LINK_NOT_OPEN|DbClient not ready/i.test(error.message)) continue;
        if (inboxActivityChanged(error)) reason = 'new_activity';
        else if (!isExplicitRemoteNotFoundError(error)) reason = row.kind === 'snooze' ? 'snoozeFailed'
          : isTaskBusyArchiveBlockedError(error) ? 'running' : 'preflight';
      }
      if (!current()) continue;
      try { await this.update(device, row.sessionId, null, row); }
      catch { reason = 'failed'; }
      if (reason === 'new_activity' && epoch === this.epoch) void AppServices.instance.tasks.loadSessions(device);
      if (reason && epoch === this.epoch) this.rejected(reason, row.sessionTitle ?? '');
    }
  }
}
