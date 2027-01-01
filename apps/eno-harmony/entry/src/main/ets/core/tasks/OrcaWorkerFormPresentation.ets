import { ComposerModelOption, ModelSelectionHint, composerModelKey, parseProviderModelOptions } from '../ComposerCatalog';
import { recordOrEmpty, readBool, readStr } from './TaskModels';
import { OrcaWorkerModelChoice } from './OrcaWorkerCreation';

export const ORCA_PRESET_ROLES: string[] = ['reviewer', 'developer', 'tester'];
export const ORCA_STARTER_TASK_ROLES: string[] = ['reviewer', 'tester'];
export const ORCA_ROLE_NAME_MAX_LENGTH = 32;
export const ORCA_PERMISSION_DEFAULT = 'default';

export class OrcaWorkerPermissionDefault {
  defaultMode: string = '';
  canSkipFullAccessConfirmation: boolean = false;
}

export function parseOrcaWorkerPermissionDefault(value: Object | undefined): OrcaWorkerPermissionDefault {
  const raw = recordOrEmpty(value);
  const result = new OrcaWorkerPermissionDefault();
  const mode = readStr(raw, 'defaultMode');
  if (mode === 'auto' || mode === 'bypassPermissions') result.defaultMode = mode;
  result.canSkipFullAccessConfirmation = readBool(raw, 'canSkipFullAccessConfirmation', false);
  return result;
}

export function orcaWorkerOptionKey(option: ComposerModelOption): string {
  return composerModelKey(option) + ':' + option.pickerHarness;
}

export function orcaWorkerOptionAvailable(option: ComposerModelOption): boolean {
  return !option.suspended && option.availability !== 'requires_payment';
}

export function orcaWorkerChoiceFromOption(option: ComposerModelOption): OrcaWorkerModelChoice {
  const choice = new OrcaWorkerModelChoice();
  choice.agent = option.pickerHarness;
  choice.model = option.id;
  choice.providerId = option.providerId;
  choice.effort = option.defaultEffort || (option.efforts.length > 0 ? option.efforts[0] : '');
  choice.fast = option.pluginSpeeds?.[0] === 'ultrafast' ? 'ultrafast' : option.pluginSpeeds?.[0] === 'fast';
  choice.agentDeviceId = option.agentDeviceId ? option.agentDeviceId : undefined;
  return choice;
}

export function orcaWorkerWithEffort(source: OrcaWorkerModelChoice, effort: string): OrcaWorkerModelChoice {
  const choice = new OrcaWorkerModelChoice();
  choice.agent = source.agent;
  choice.model = source.model;
  choice.providerId = source.providerId;
  choice.effort = effort;
  choice.fast = source.fast;
  choice.modelGroup = source.modelGroup;
  choice.agentDeviceId = source.agentDeviceId;
  return choice;
}

function sameAgent(left: string, right: string): boolean {
  const normalize = (value: string): string => value === 'cc' ? 'claude-code' : value;
  return normalize(left) === normalize(right);
}

export function orcaWorkerHostModelOptions(payload: Object | undefined, agent: string,
  visibility: Map<string, boolean>, lead: OrcaWorkerModelChoice | null): ComposerModelOption[] {
  let hint: ModelSelectionHint | undefined = undefined;
  if (lead !== null && lead.model && !lead.agentDeviceId && sameAgent(agent, lead.agent)) {
    hint = { model: lead.model, providerId: lead.providerId };
  }
  return parseProviderModelOptions(payload, agent, visibility, hint, false);
}

export function orcaCatalogModelName(payload: Object | undefined, agent: string, provider: string, model: string): string {
  if (!model) return '';
  const hint: ModelSelectionHint = { model: model, providerId: provider };
  const options = parseProviderModelOptions(payload, agent === 'cc' ? 'claude-code' : agent, new Map<string, boolean>(), hint, true)
    .filter((option: ComposerModelOption): boolean => option.id === model && option.label !== model);
  const own = options.find((option: ComposerModelOption): boolean => option.providerId === provider);
  return (own ?? options[0])?.label ?? '';
}

export function orcaWorkerOptionForChoice(options: ComposerModelOption[],
  choice: OrcaWorkerModelChoice | null): ComposerModelOption | undefined {
  if (choice === null || !choice.model) return undefined;
  return options.find((option: ComposerModelOption): boolean => option.id === choice.model
    && sameAgent(option.pickerHarness, choice.agent)
    && (!choice.providerId || option.providerId === choice.providerId)
    && (option.agentDeviceId || '') === (choice.agentDeviceId || ''));
}

export function orcaWorkerCatalogDefault(options: ComposerModelOption[], agent: string): OrcaWorkerModelChoice | null {
  const usable = options.filter((option: ComposerModelOption): boolean => orcaWorkerOptionAvailable(option)
    && !option.agentDeviceId);
  const preferred = usable.find((option: ComposerModelOption): boolean =>
    sameAgent(option.pickerHarness, agent) && option.newSessionDefaultAgents.some((value: string): boolean =>
      sameAgent(value, agent)));
  const fallback = preferred ?? usable.find((option: ComposerModelOption): boolean => sameAgent(option.pickerHarness, agent))
    ?? usable[0];
  return fallback === undefined ? null : orcaWorkerChoiceFromOption(fallback);
}

export function orcaWorkerRoleStarterTask(role: string, task: (role: string) => string): string {
  return ORCA_STARTER_TASK_ROLES.indexOf(role) >= 0 ? task(role) : '';
}

export function orcaWorkerSubmittable(role: string, option: ComposerModelOption | undefined, submitting: boolean): boolean {
  return !submitting && role.trim().length > 0 && role.trim().length <= ORCA_ROLE_NAME_MAX_LENGTH
    && option !== undefined && orcaWorkerOptionAvailable(option);
}

export function orcaWorkerPermissionKeys(defaultMode: string): string[] {
  const keys: string[] = [];
  if (defaultMode) keys.push(ORCA_PERMISSION_DEFAULT);
  keys.push('auto');
  keys.push('bypassPermissions');
  return keys;
}

export function orcaWorkerErrorString(message: string, isLead: boolean): string {
  if (message === 'ORCA_CREATE_SCOPE_CHANGED') return '';
  if (message === 'ORCA_CREATE_UNSUPPORTED') return 'v143_ui_worker_unsupported';
  if (message === 'ORCA_COLLAB_DISABLED') return 'v143_ui_worker_collab_disabled';
  if (message === 'ORCA_CREATE_IN_PROGRESS') return 'v143_ui_worker_in_progress';
  if (message === 'v160_task_unknown') return message;
  return isLead ? 'v143_ui_worker_create_failed' : 'v143_ui_worker_start_failed';
}
