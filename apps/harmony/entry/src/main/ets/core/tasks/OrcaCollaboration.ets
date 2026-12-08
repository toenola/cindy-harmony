import { DlClient, DlInvokeOptions } from '../device-link/DlClient';
import { readObj, readStr, recordOrEmpty } from './TaskModels';
import { OrcaWorkerDraft, OrcaWorkerEntry, parseOrcaWorkerRememberedModel, OrcaWorkerModelChoice, workerCreateArgs, workerRememberArgs } from './OrcaWorkerCreation';
import { unwrapInvokeResult } from './TaskStore';

export class OrcaWorker {
  id: string = '';
  deviceId: string = '';
  sessionId: string = '';
  leadSideSessionId: string = '';
  name: string = '';
  displayName: string = '';
  agentKind: string = '';
  providerId: string = '';
  model: string = '';
  status: string = '';
  reachable: boolean = true;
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
    worker.name = label && label !== role ? role + ' #' + label : role;
    worker.displayName = label && label !== role ? label : role;
    worker.agentKind = readStr(session, 'agentKind');
    worker.providerId = readStr(session, 'providerId');
    worker.model = [readStr(session, 'agentKind'), readStr(session, 'model'), readStr(execution, 'deviceName')]
      .filter((part: string) => part.length > 0).join(' · ');
    worker.status = readStr(row, 'status');
    workers.push(worker);
    seen.add(id);
  }
  return workers;
}

export class OrcaCollaboration {
  private readonly listeners: Set<(device: string, lead: string) => void> = new Set();
  private readonly reads: Map<string, Promise<OrcaWorker[]>> = new Map();
  private readonly selections: Map<string, OrcaWorker> = new Map();

  private readonly client: DlClient;
  private readonly openLink: (device: string) => Promise<void>;
  private generation: number = 0;
  private creating: Set<string> = new Set();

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

  async createWorker(device: string, entry: OrcaWorkerEntry, draft: OrcaWorkerDraft, labels: string[],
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
    const args = workerCreateArgs(entry, draft, labels);
    const needsModelGroup = !!draft.model.modelGroup;
    const needsAgentDevice = draft.model.agentDeviceId !== undefined;
    const channel = entry.isLead ? 'maker:worker:create' : 'maker:session:enable-orca';
    this.creating.add(key);
    try {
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
      const result = recordOrEmpty(await this.invoke(device, channel, args, 15000, active));
      if (!active()) throw new Error('ORCA_CREATE_SCOPE_CHANGED');
      return readStr(result, 'workerSessionId');
    } finally {
      this.creating.delete(key);
    }
  }

  private readonly canWrite: (device: string) => boolean;

  constructor(client: DlClient, openLink: (device: string) => Promise<void>,
    canWrite: (device: string) => boolean = (): boolean => false) {
    this.client = client;
    this.openLink = openLink;
    this.canWrite = canWrite;
  }

  onChanged(listener: (device: string, lead: string) => void): () => void {
    this.listeners.add(listener);
    return () => { this.listeners.delete(listener); };
  }

  changed(device: string, value: Object | undefined): void {
    const lead = readStr(recordOrEmpty(value), 'leadSessionId');
    if (lead) this.listeners.forEach((listener: (device: string, lead: string) => void) => listener(device, lead));
  }

  clear(): void {
    this.generation += 1;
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
    const key = JSON.stringify([epoch, device, lead]);
    const current = this.reads.get(key);
    if (current) return current;
    const read = this.readWorkers(device, lead);
    this.reads.set(key, read);
    return read.finally(() => {
      if (this.reads.get(key) === read) this.reads.delete(key);
    });
  }

  private async readWorkers(device: string, lead: string): Promise<OrcaWorker[]> {
    return parseOrcaWorkers(await this.invoke(device, 'local-db:orca-workflows:list-workers-by-lead', [lead]), device);
  }

  private async invoke(device: string, channel: string, args: Object[], timeout: number = 15000, current: () => boolean = (): boolean => true): Promise<Object | undefined> {
    const generation = this.generation;
    await this.openLink(device);
    if (generation !== this.generation || !current()) throw new Error('账号已切换');
    const opts = new DlInvokeOptions();
    opts.channel = channel;
    opts.args = args;
    opts.timeoutMs = timeout;
    opts.preSend = (): void => { if (generation !== this.generation || !current()) throw new Error('账号已切换'); };
    return unwrapInvokeResult(await this.client.invoke(device, opts));
  }
}
