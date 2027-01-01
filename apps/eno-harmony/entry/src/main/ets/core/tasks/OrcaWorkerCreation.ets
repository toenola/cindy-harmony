import { RemoteSession, recordOrEmpty, readObj, readStr } from './TaskModels';

export class OrcaWorkerModelChoice {
  agent: string = '';
  model: string = '';
  providerId: string = '';
  effort: string = '';
  fast: boolean | string = false;
  modelGroup: string = '';
  agentDeviceId: string | null | undefined = undefined;
}

export class OrcaWorkerDraft {
  role: string = 'developer';
  initialTask: string = '';
  model: OrcaWorkerModelChoice = new OrcaWorkerModelChoice();
  permissionMode: string = '';
  followPermissionDefault: boolean = true;
  fullAccessConfirmed: boolean = false;
  executionDeviceId: string = '';
  workingDir: string = '';
}

export class OrcaWorkerEntry {
  leadSessionId: string = '';
  isLead: boolean = false;
  eligible: boolean = false;
  workspaceKind: string = '';
  workingDir: string = '';
  probeAgent: string = '';
}

export function orcaWorkerEntry(session: RemoteSession, probeAgent: string, teamOnly: boolean = false): OrcaWorkerEntry {
  const entry = new OrcaWorkerEntry();
  entry.leadSessionId = session.id;
  entry.isLead = session.orcaRole === 'lead';
  entry.workspaceKind = session.workspaceKind;
  entry.workingDir = session.remoteHostId ? '' : session.workingDir.trim();
  entry.probeAgent = probeAgent;
  entry.eligible = (entry.isLead || !teamOnly) && session.orcaRole !== 'worker' && !session.orcaRemoteLead
    && (session.workspaceKind === 'dialogue' || (session.workspaceKind === 'project' && !!session.workingDir.trim()));
  return entry;
}

export interface OrcaWorkerFormActions {
  loadRemembered: () => Promise<OrcaWorkerModelChoice | null>;
  submit: (draft: OrcaWorkerDraft) => Promise<string>;
  remember: (draft: OrcaWorkerDraft, fallbackAgent: string) => Promise<void>;
  cancel: () => void;
}

export class OrcaWorkerFormState {
  state: string = 'loading';
  choice: OrcaWorkerModelChoice | null = null;
  source: string = '';
}

export function resolveOrcaWorkerFormModel(catalogReady: boolean, remembered: OrcaWorkerModelChoice | null,
  lead: OrcaWorkerModelChoice | null, catalogDefault: OrcaWorkerModelChoice | null,
  available: (choice: OrcaWorkerModelChoice) => boolean): OrcaWorkerFormState {
  const result = new OrcaWorkerFormState();
  if (!catalogReady) return result;
  if (remembered !== null) {
    result.choice = remembered;
    result.source = 'remembered';
    result.state = available(remembered) ? 'ready' : 'unavailable';
  } else if (lead !== null && available(lead)) {
    result.choice = lead;
    result.source = 'lead';
    result.state = 'ready';
  } else if (catalogDefault !== null && available(catalogDefault)) {
    result.choice = catalogDefault;
    result.source = 'catalog';
    result.state = 'ready';
  } else {
    result.state = 'unavailable';
  }
  return result;
}

export function parseOrcaWorkerRememberedModel(value: Object | undefined): OrcaWorkerModelChoice | null {
  const defaults = readObj(recordOrEmpty(value), 'defaults');
  const engine = readObj(defaults, 'pluginEngine');
  const builtIn = readObj(defaults, 'model');
  const result = new OrcaWorkerModelChoice();
  const plugin = !!readStr(engine, 'providerId') && !!readStr(engine, 'model');
  const record = plugin ? engine : builtIn;
  result.agent = plugin ? 'acp' : readStr(builtIn, 'agent') || readStr(defaults, 'agent');
  result.model = readStr(record, 'model');
  result.providerId = readStr(record, 'providerId');
  result.effort = readStr(record, 'effort');
  result.modelGroup = readStr(record, 'modelGroup') || readStr(defaults, 'modelGroup');
  if (record['agentDeviceId'] === null) result.agentDeviceId = null;
  else if (readStr(record, 'agentDeviceId')) result.agentDeviceId = readStr(record, 'agentDeviceId');
  result.fast = record['fast'] === 'ultrafast' ? 'ultrafast' : record['fast'] === true;
  return result.agent && (result.model || result.modelGroup) ? result : null;
}

export function workerLabel(role: string, existing: string[]): string {
  const base = role.toLowerCase().replace(/[^a-z0-9_-]+/g, '-').replace(/^[-_]+|[-_]+$/g, '').slice(0, 24) || 'worker';
  const occupied = new Set<string>(existing.map((label: string): string => label.toLowerCase()));
  if (!occupied.has(base)) return base;
  for (let index = 2; index < 1000; index += 1) {
    const candidate = base + '-' + index.toString();
    if (!occupied.has(candidate)) return candidate;
  }
  throw new Error('DUPLICATE_LABEL');
}

function choiceForm(local: boolean): Record<string, Object> {
  return local ? recordOrEmpty(JSON.parse('{"agentDeviceId":null}') as Object) : {};
}

export function workerCreateArgs(entry: OrcaWorkerEntry, draft: OrcaWorkerDraft, labels: string[], label: string = ''): Object[] {
  const form = choiceForm(draft.model.agentDeviceId === null);
  const choice = draft.model;
  form['role'] = draft.role.trim() || 'developer';
  form['label'] = label || workerLabel(draft.role.trim() || 'developer', labels);
  form[entry.isLead ? 'agent' : 'workerAgent'] = choice.agent;
  if (choice.model && !(choice.modelGroup && choice.effort && !draft.executionDeviceId)) {
    form['model'] = choice.model;
    form['fast'] = choice.fast;
    if (choice.providerId) form['providerId'] = choice.providerId;
  }
  if (choice.modelGroup) form['modelGroup'] = choice.modelGroup;
  if (choice.effort) form['effort'] = choice.effort;
  if (choice.agentDeviceId !== null && choice.agentDeviceId !== undefined) form['agentDeviceId'] = choice.agentDeviceId;
  if (draft.followPermissionDefault) form['followsWorkerPermissionDefault'] = true;
  else form['workerPermissionMode'] = draft.permissionMode;
  if (draft.executionDeviceId) {
    form['executionDeviceId'] = draft.executionDeviceId;
    if (draft.workingDir.trim()) form['workingDir'] = draft.workingDir.trim();
  }
  if (draft.initialTask.trim()) form[entry.isLead ? 'initialTask' : 'delegateTask'] = draft.initialTask.trim();
  if (!entry.isLead) return [entry.leadSessionId, form];
  form['leadSessionId'] = entry.leadSessionId;
  return [form];
}

export function workerRememberArgs(draft: OrcaWorkerDraft, fallbackAgent: string): Object[] {
  const worker = draft.model;
  if (draft.executionDeviceId || !worker.agent || (!worker.model && !worker.modelGroup)) return [];
  const role = draft.role.trim() || 'developer';
  const mutation: Record<string, Object> = {};
  mutation['kind'] = 'remember';
  mutation['role'] = role;
  if (!draft.followPermissionDefault) mutation['permission'] = draft.permissionMode;
  const choice = recordOrEmpty(JSON.parse('{"route":null,"pluginEngine":null,"modelGroup":null}') as Object);
  choice['agent'] = worker.agent === 'acp' ? fallbackAgent : worker.agent;
  const model = choiceForm(worker.agentDeviceId === undefined || worker.agentDeviceId === null);
  if (worker.agentDeviceId) model['agentDeviceId'] = worker.agentDeviceId;
  if (worker.model) model['model'] = worker.model;
  if (worker.providerId) model['providerId'] = worker.providerId;
  if (worker.effort) model['effort'] = worker.effort;
  if (worker.modelGroup) model['modelGroup'] = worker.modelGroup;
  if (worker.agent === 'acp' && worker.model && worker.providerId) {
    model['fast'] = worker.fast;
    mutation['pluginEngine'] = model;
    choice['pluginEngine'] = model;
  } else if (worker.modelGroup && !worker.model) {
    mutation['modelGroup'] = worker.modelGroup;
    choice['modelGroup'] = worker.modelGroup;
  } else if (worker.agent !== 'acp' && worker.model) {
    model['agent'] = worker.agent;
    model['effort'] = worker.effort;
    model['fast'] = worker.fast;
    if (!worker.providerId) {
      const emptyProvider = recordOrEmpty(JSON.parse('{"providerId":null}') as Object);
      model['providerId'] = emptyProvider['providerId'];
    }
    mutation['model'] = model;
    choice['route'] = model;
    if (!worker.agentDeviceId) {
      const slot: Record<string, Object> = {};
      slot['model'] = worker.model;
      slot['effort'] = worker.effort;
      slot['fast'] = worker.fast;
      slot['providerId'] = model['providerId'];
      choice['agentModel'] = slot;
    }
  } else return [];
  mutation['choice'] = choice;
  return [mutation];
}
