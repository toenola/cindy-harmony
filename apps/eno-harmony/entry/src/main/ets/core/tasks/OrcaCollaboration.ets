import { DlClient, DlInvokeOptions } from '../device-link/DlClient';
import { DlError } from '../device-link/DlProtocol';
import { orcaKeyPrefix, OrcaPendingMember, OrcaUnconfirmed } from './OrcaAssignment';
import { readObj, readStr, recordOrEmpty } from './TaskModels';
import { OrcaWorkerDraft, OrcaWorkerEntry, parseOrcaWorkerRememberedModel, OrcaWorkerModelChoice, workerCreateArgs, workerLabel, workerRememberArgs } from './OrcaWorkerCreation';
import { unwrapInvokeResult } from './TaskStore';

export class OrcaWorker {
  role: string = '';
  label: string = '';
  id: string = '';
  deviceId: string = '';
  sessionId: string = '';
  leadSideSessionId: string = '';
  name: string = '';
  displayName: string = '';
  agentKind: string = '';
  providerId: string = '';
  model: string = '';
  modelId: string = '';
  modelRouteName: string = '';
  effort: string = '';
  executionDeviceName: string = '';
  status: string = '';
  reachable: boolean = true;
  remote: boolean = false;
  botName: string = '';
  permissionMode: string = '';
  workspaceKind: string = '';
  workingDir: string = '';
  projectDir: string = '';
  worktreeBranch: string = '';
}

export function parseOrcaWorkers(value: Object | undefined, leadDevice: string): OrcaWorker[] {
  if (!Array.isArray(value)) throw new Error('Invalid Worker list');
  const rows = value as Object[];
  const workers: OrcaWorker[] = [];
  const seen = new Set<string>();
  for (const item of rows) {
    const row = recordOrEmpty(item);
    const id = readStr(row, 'id');
    const sessionId = readStr(row, 'sessionId');
    if (!id || !sessionId || seen.has(id)) continue;
    const session = readObj(row, 'session');
    const execution = readObj(row, 'executionDevice');
    const remoteDevice = readStr(execution, 'deviceId');
    const remoteSession = readStr(execution, 'remoteSessionId');
    if (row['executionDevice'] && (!remoteDevice || !remoteSession)) continue;
    const worker = new OrcaWorker();
    worker.id = id;
    worker.deviceId = remoteDevice || leadDevice;
    worker.sessionId = remoteSession || sessionId;
    worker.leadSideSessionId = sessionId;
    worker.reachable = execution['reachable'] !== false;
    const label = readStr(row, 'label');
    const role = readStr(row, 'role') || 'developer';
    worker.role = role;
    worker.label = label;
    worker.name = label && label !== role ? role + ' #' + label : role;
    worker.displayName = label && label !== role ? label : role;
    const identity = readObj(row, 'modelIdentity');
    const activeAgent = readStr(identity, 'agentKind');
    const model = ['claude-code', 'codex', 'pi', 'acp'].includes(activeAgent)
      && typeof identity['model'] === 'string'
      && (identity['effort'] === null || typeof identity['effort'] === 'string') ? identity : session;
    worker.agentKind = readStr(model, 'agentKind');
    worker.providerId = readStr(model, 'providerId');
    worker.modelId = readStr(model, 'model').trim();
    worker.modelRouteName = readStr(model, 'modelGroupRouteName').trim();
    worker.effort = readStr(model, 'effort').trim();
    worker.executionDeviceName = readStr(execution, 'deviceName');
    worker.model = [worker.modelRouteName, worker.modelId, worker.effort, worker.executionDeviceName]
      .filter((part: string) => part.length > 0).join(' · ');
    worker.status = readStr(row, 'status');
    worker.remote = remoteDevice.length > 0;
    worker.botName = readStr(readObj(row, 'bot'), 'name').trim();
    worker.permissionMode = worker.remote ? '' : readStr(session, 'permissionMode');
    worker.workspaceKind = worker.remote ? '' : readStr(session, 'workspaceKind');
    worker.workingDir = readStr(worker.remote ? execution : session, 'workingDir');
    worker.projectDir = worker.remote ? '' : readStr(session, 'projectDir');
    worker.worktreeBranch = readStr(row, 'worktreeBranch');
    workers.push(worker);
    seen.add(id);
  }
  return workers;
}

export const ORCA_WORKER_START_TIMEOUT_MS = 120000;
const ORCA_DISPATCH_TIMEOUT_MS = 65000;

class OrcaRejection extends Error {}

function orcaReplyLost(error: Object): boolean {
  if (error instanceof DlError) return error.inFlight;
  return error instanceof OrcaRejection && error.message.includes('DELIVERY_UNKNOWN');
}

function orcaCreationRepeated(error: Object): boolean {
  return error instanceof OrcaRejection && /DUPLICATE_LABEL|WORKER_CREATION_IN_PROGRESS/.test(error.message);
}

export class OrcaCreatedEarlier extends Error {
  readonly workers: OrcaWorker[];
  readonly members: OrcaWorker[];
  readonly submitted: boolean;

  constructor(workers: OrcaWorker[], members: OrcaWorker[], submitted: boolean) {
    super('ORCA_CREATED_EARLIER');
    this.workers = workers;
    this.members = members;
    this.submitted = submitted;
  }
}

class OrcaActivitySeed {
  scope: string = '';
  leads: Set<string> = new Set();
}

export class OrcaCollaboration {
  private readonly listeners: Set<(device: string, lead: string) => void> = new Set();
  private readonly reads: Map<string, Promise<OrcaWorker[]>> = new Map();
  private readonly selections: Map<string, OrcaWorker> = new Map();
  private readonly activitySeeds: Map<string, OrcaActivitySeed> = new Map();
  private readonly activityRefreshes: Map<string, Promise<void>> = new Map();
  private readonly activityQueued: Set<string> = new Set();

  private readonly client: DlClient;
  private readonly openLink: (device: string) => Promise<void>;
  private generation: number = 0;
  private creating: Set<string> = new Set();
  private unconfirmed: OrcaUnconfirmed = new OrcaUnconfirmed();
  private unconfirmedEpoch: number = -1;

  private pendingResults(epoch: number): OrcaUnconfirmed {
    if (epoch !== this.unconfirmedEpoch) this.forgetUnconfirmed();
    this.unconfirmedEpoch = epoch;
    return this.unconfirmed;
  }

  forgetUnconfirmed(): void {
    this.unconfirmed = new OrcaUnconfirmed();
  }

  teamEnded(device: string, lead: string): void {
    this.unconfirmed.endTeam(device, lead, false);
  }

  settleCreations(device: string, lead: string, epoch: number, shown: OrcaWorker[]): OrcaWorker[] {
    const pending = this.pendingResults(epoch);
    const found: OrcaWorker[] = [];
    pending.creationsOf(device, lead).forEach((key: string): void => {
      const member = pending.creations.get(key);
      const worker = shown.find((row: OrcaWorker): boolean => row.displayName === member?.name && row.deviceId === member?.device);
      if (worker === undefined) return;
      pending.creations.delete(key);
      found.push(worker);
    });
    return found;
  }

  async readRememberedWorker(device: string, current: () => boolean): Promise<OrcaWorkerModelChoice | null> {
    const generation = this.generation;
    const active = (): boolean => generation === this.generation && current() && this.canWrite(device);
    const raw = await this.invoke(device, 'maker:worker-roles:get', [], 15000, active);
    if (!active()) throw new Error('ORCA_CREATE_SCOPE_CHANGED');
    return parseOrcaWorkerRememberedModel(raw);
  }

  async readWorkerPermission(device: string, current: () => boolean): Promise<Object | undefined> {
    const generation = this.generation;
    const active = (): boolean => generation === this.generation && current() && this.canWrite(device);
    const result = await this.invoke(device, 'maker:worker-permission-preference', [], 15000, active);
    if (!active()) throw new Error('ORCA_CREATE_SCOPE_CHANGED');
    return result;
  }

  async rememberCreatedWorker(device: string, draft: OrcaWorkerDraft, fallbackAgent: string,
    current: () => boolean): Promise<void> {
    const generation = this.generation;
    const active = (): boolean => generation === this.generation && current() && this.canWrite(device);
    const args = workerRememberArgs(draft, fallbackAgent);
    if (args.length === 0) return;
    await this.invoke(device, 'maker:worker-roles:apply', args, 15000, active);
    if (!active()) throw new Error('ORCA_CREATE_SCOPE_CHANGED');
  }

  async createWorker(device: string, entry: OrcaWorkerEntry, draft: OrcaWorkerDraft, epoch: number,
    current: () => boolean): Promise<string> {
    const generation = this.generation;
    const active = (): boolean => generation === this.generation && current() && this.canWrite(device);
    if (!active() || !entry.eligible || !entry.leadSessionId || !entry.probeAgent || !draft.model.agent) {
      throw new Error('ORCA_CREATE_UNAVAILABLE');
    }
    if (!draft.followPermissionDefault && draft.permissionMode === 'bypassPermissions' && !draft.fullAccessConfirmed) {
      throw new Error('ORCA_FULL_ACCESS_CONFIRMATION_REQUIRED');
    }
    const dir = draft.workingDir.trim();
    if (draft.executionDeviceId && dir && !/^(?:\/|[a-z]:[\\/]|\\\\)/i.test(dir)) {
      throw new Error('ORCA_EXECUTION_DIRECTORY_NOT_ABSOLUTE');
    }
    const key = JSON.stringify([generation, device, entry.leadSessionId]);
    if (this.creating.has(key)) throw new Error('ORCA_CREATE_IN_PROGRESS');
    const role = draft.role.trim() || 'developer';
    const lead = entry.leadSessionId;
    const results = this.pendingResults(epoch);
    const creations = results.creations;
    const host = draft.executionDeviceId || device;
    const target = JSON.stringify([device, lead, role, host]);
    const needsModelGroup = !!draft.model.modelGroup;
    const needsAgentDevice = draft.model.agentDeviceId !== undefined;
    const channel = entry.isLead ? 'maker:worker:create' : 'maker:session:enable-orca';
    this.creating.add(key);
    try {
      const rows = entry.isLead ? await this.list(device, entry.leadSessionId, epoch) : [];
      if (!active()) throw new Error('ORCA_CREATE_SCOPE_CHANGED');
      const earlier = this.settleCreations(device, lead, epoch, rows);
      if (earlier.length > 0) throw new OrcaCreatedEarlier(earlier, rows, false);
      const pending = creations.get(target);
      const label = pending?.name ?? workerLabel(role, rows.map((row: OrcaWorker): string => row.displayName)
        .concat(results.creationsOf(device, lead).map((key: string): string => creations.get(key)?.name ?? '')));
      const args = workerCreateArgs(entry, draft, [], label);
      const capability = recordOrEmpty(await this.invoke(device, 'maker:get-capabilities', [entry.probeAgent], 15000, active));
      if (capability['supportsOrcaWorkerPermissionMode'] !== true
        || (needsModelGroup && capability['supportsOrcaWorkerModelGroup'] !== true)
        || (needsAgentDevice && capability['supportsOrcaWorkerAgentDevice'] !== true)) {
        throw new Error('ORCA_CREATE_UNSUPPORTED');
      }
      if (!entry.isLead) {
        const policy = recordOrEmpty(await this.invoke(device, 'maker:plugins:get-state',
          ['collab', entry.workingDir, entry.workspaceKind], 15000, active));
        if (entry.workspaceKind === 'dialogue' && policy['collabWorkspaceKind'] !== 'dialogue') {
          throw new Error('ORCA_CREATE_UNSUPPORTED');
        }
        if (policy['effectiveEnabled'] !== true) throw new Error('ORCA_COLLAB_DISABLED');
      }
      let result: Record<string, Object> = {};
      const member = new OrcaPendingMember(label, host, entry.isLead);
      const settle = (): void => { if (creations.get(target) === member) creations.delete(target); };
      const retained = creations.has(target);
      creations.set(target, member);
      try {
        result = recordOrEmpty(await this.invoke(device, channel, args, ORCA_WORKER_START_TIMEOUT_MS, active));
      } catch (error) {
        const lost = orcaReplyLost(error as Error);
        if (!lost && !(pending !== undefined && orcaCreationRepeated(error as Error))) {
          if (!retained) settle();
          throw error as Error;
        }
        const latest = active() ? await this.readWorkers(device, lead).catch((): OrcaWorker[] => []) : [];
        const found = latest.find((row: OrcaWorker): boolean => row.displayName === label && row.deviceId === host);
        if (found === undefined || creations.get(target) !== member) throw new Error('v160_task_unknown');
        settle();
        if (pending !== undefined) throw new OrcaCreatedEarlier([found], latest, lost);
        result['workerSessionId'] = found.leadSideSessionId;
      }
      settle();
      if (!active()) throw new Error('ORCA_CREATE_SCOPE_CHANGED');
      return readStr(result, 'workerSessionId');
    } finally {
      this.creating.delete(key);
    }
  }

  private readonly canWrite: (device: string) => boolean;
  private readonly onTeamRunning: (device: string, lead: string, running: boolean) => void;

  constructor(client: DlClient, openLink: (device: string) => Promise<void>,
    canWrite: (device: string) => boolean = (): boolean => false,
    onTeamRunning: (device: string, lead: string, running: boolean) => void = () => {}) {
    this.client = client;
    this.openLink = openLink;
    this.canWrite = canWrite;
    this.onTeamRunning = onTeamRunning;
  }

  onChanged(listener: (device: string, lead: string) => void): () => void {
    this.listeners.add(listener);
    return () => { this.listeners.delete(listener); };
  }

  changed(device: string, value: Object | undefined): void {
    const lead = readStr(recordOrEmpty(value), 'leadSessionId');
    if (lead) this.listeners.forEach((listener: (device: string, lead: string) => void) => listener(device, lead));
  }

  seedActivity(device: string, leads: string[], epoch: number): void {
    const scope = this.client.connectionIdentity(device);
    const owner = JSON.stringify([epoch, scope]);
    let seed = this.activitySeeds.get(device);
    if (!seed || seed.scope !== owner) {
      seed = new OrcaActivitySeed();
      seed.scope = owner;
      this.activitySeeds.set(device, seed);
    }
    const current = seed;
    const pending = leads.filter((lead: string): boolean => !current.leads.has(lead));
    pending.forEach((lead: string): void => { current.leads.add(lead); });
    let next = 0;
    const load = async (): Promise<void> => {
      while (next < pending.length && this.activitySeeds.get(device) === current
        && this.client.connectionIdentity(device) === scope && this.canWrite(device)) {
        await this.list(device, pending[next++], epoch).catch((): OrcaWorker[] => []);
      }
    };
    if (pending.length > 0) { void load(); void load(); }
  }

  refreshActivity(device: string, lead: string, epoch: number): void {
    const scope = this.client.connectionIdentity(device);
    const key = JSON.stringify([epoch, device, scope, lead]);
    if (this.activityRefreshes.has(key)) { this.activityQueued.add(key); return; }
    const existing = this.reads.has(key);
    const run = (async (): Promise<void> => {
      if (existing) await this.list(device, lead, epoch).catch((): OrcaWorker[] => []);
      if (scope !== this.client.connectionIdentity(device) || !this.canWrite(device)) return;
      await this.list(device, lead, epoch).catch((): OrcaWorker[] => []);
    })();
    this.activityRefreshes.set(key, run);
    void run.finally((): void => {
      if (this.activityRefreshes.get(key) !== run) return;
      this.activityRefreshes.delete(key);
      if (this.activityQueued.delete(key) && scope === this.client.connectionIdentity(device)) {
        this.refreshActivity(device, lead, epoch);
      }
    });
  }

  clearActivity(): void {
    this.activitySeeds.clear();
    this.activityRefreshes.clear();
    this.activityQueued.clear();
  }

  clear(): void {
    this.generation += 1;
    this.clearActivity();
    this.reads.clear();
    this.selections.clear();
  }

  selection(device: string, lead: string): OrcaWorker | undefined {
    return this.selections.get(JSON.stringify([device, lead]));
  }

  select(device: string, lead: string, worker: OrcaWorker | undefined): void {
    const key = JSON.stringify([device, lead]);
    this.selections.delete(key);
    if (worker) this.selections.set(key, worker);
    if (this.selections.size > 16) {
      const oldest = this.selections.keys().next();
      if (!oldest.done) this.selections.delete(oldest.value);
    }
  }

  list(device: string, lead: string, epoch: number): Promise<OrcaWorker[]> {
    const scope = this.client.connectionIdentity(device);
    const key = JSON.stringify([epoch, device, scope, lead]);
    const current = this.reads.get(key);
    if (current) return current;
    const generation = this.generation;
    const read = this.readWorkers(device, lead).then((workers: OrcaWorker[]): OrcaWorker[] => {
      if (generation === this.generation && scope === this.client.connectionIdentity(device) && this.canWrite(device)) {
        this.onTeamRunning(device, lead, workers.some((worker: OrcaWorker): boolean => worker.reachable && worker.status === 'running'));
      }
      return workers;
    });
    this.reads.set(key, read);
    return read.finally(() => {
      if (this.reads.get(key) === read) this.reads.delete(key);
    });
  }

  async manage(device: string, lead: string, worker: OrcaWorker, action: string, patch: Record<string, Object>,
    current: () => boolean): Promise<void> {
    const active = (): boolean => current() && this.canWrite(device);
    const request: Record<string, Object> = { 'leadSessionId': lead, 'workerId': worker.id };
    if (action === 'update') {
      for (const key of Object.keys(patch)) request[key] = patch[key];
    }
    try {
      if (action === 'end') await this.invoke(device, 'maker:session:disable-orca', [lead], 15000, active);
      else if (action === 'dispatch') await this.invoke(device, 'maker:worker:dispatch-ui-assignment',
        [lead, worker.leadSideSessionId, patch['task'], patch['snapshot'], false], ORCA_DISPATCH_TIMEOUT_MS, active);
      else await this.invoke(device, 'maker:worker:' + action, [request], 15000, active);
    } catch (error) {
      if (!orcaReplyLost(error as Error)) throw error as Error;
      if (active() && (action === 'idle' || action === 'archive')) {
        const rows = await this.readWorkers(device, lead);
        const found = rows.find((row: OrcaWorker): boolean => row.id === worker.id);
        if (action === 'idle' ? found?.status !== 'idle' : !!found) throw new Error('v160_task_unknown');
      } else throw new Error('v160_task_unknown');
    }
    if (action === 'end') this.unconfirmed.endTeam(device, lead, true);
    if (active()) this.changed(device, request);
  }

  assignmentUnconfirmed(device: string, lead: string, epoch: number, worker: OrcaWorker, task: string): boolean {
    return this.pendingResults(epoch).assignmentsOf(device, lead, worker.leadSideSessionId, task).length > 0;
  }

  async dispatch(device: string, lead: string, epoch: number, worker: OrcaWorker, task: string,
    create: (previous: number) => number, current: () => boolean): Promise<void> {
    const pending = this.pendingResults(epoch);
    const accepted = pending.assignmentsOf(device, lead, worker.leadSideSessionId, task)
      .filter((key: string): boolean => pending.assignments.get(key) === true);
    const team = orcaKeyPrefix([device, lead]);
    const snapshot = create(pending.lastSnapshots.get(team) ?? -1);
    pending.lastSnapshots.set(team, snapshot);
    const key = orcaKeyPrefix([device, lead, worker.leadSideSessionId, task]) + String(snapshot);
    pending.assignments.set(key, false);
    const patch: Record<string, Object> = {};
    patch['task'] = task;
    patch['snapshot'] = snapshot;
    try {
      await this.manage(device, lead, worker, 'dispatch', patch, current);
    } catch (error) {
      if ((error as Error).message !== 'v160_task_unknown') pending.assignments.delete(key);
      else if (pending.assignments.has(key)) pending.assignments.set(key, true);
      throw error as Error;
    }
    accepted.concat(key).forEach((settled: string): void => { pending.assignments.delete(settled); });
  }

  private async readWorkers(device: string, lead: string): Promise<OrcaWorker[]> {
    return parseOrcaWorkers(await this.invoke(device, 'local-db:orca-workflows:list-workers-by-lead', [lead]), device);
  }

  private async invoke(device: string, channel: string, args: Object[], timeout: number = 15000, current: () => boolean = (): boolean => true): Promise<Object | undefined> {
    const generation = this.generation;
    try {
      await this.openLink(device);
    } catch (error) {
      throw error instanceof DlError ? new DlError(error.code, error.message) : error as Error;
    }
    if (generation !== this.generation || !current()) throw new Error('账号已切换');
    const opts = new DlInvokeOptions();
    opts.channel = channel;
    opts.args = args;
    opts.timeoutMs = timeout;
    opts.preSend = (): void => { if (generation !== this.generation || !current()) throw new Error('账号已切换'); };
    const reply = await this.client.invoke(device, opts);
    try {
      return unwrapInvokeResult(reply);
    } catch (error) {
      throw new OrcaRejection((error as Error).message);
    }
  }
}
