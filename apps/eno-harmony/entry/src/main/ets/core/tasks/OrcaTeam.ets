import { PresenceSnapshot } from '../device-link/DlProtocol';
import { OrcaWorker } from './OrcaCollaboration';
import { workerLabel } from './OrcaWorkerCreation';
import { ORCA_PRESET_ROLES } from './OrcaWorkerFormPresentation';
import { RemoteSession, readBool, readStr, recordOrEmpty } from './TaskModels';

export type OrcaTeamCopy = (key: string, ...args: Array<string | number>) => string;

const TEAM_MEMBER_STATUSES: string[] = ['idle', 'running', 'done', 'error'];
const TEAM_TWO_COLUMN_WIDTH = 600;
const TEAM_LARGE_FONT_SCALE = 1.3;

export class OrcaExecutionDevice {
  deviceId: string = '';
  name: string = '';
  supported: boolean = false;
  supportsModelGroup: boolean = false;
  supportsAgentDevice: boolean = false;
}

export function parseOrcaExecutionDevices(value: Object | undefined): OrcaExecutionDevice[] {
  const rows = recordOrEmpty(value)['devices'];
  if (!Array.isArray(rows)) return [];
  const devices: OrcaExecutionDevice[] = [];
  for (const item of rows as Object[]) {
    const row = recordOrEmpty(item);
    const device = new OrcaExecutionDevice();
    device.deviceId = readStr(row, 'deviceId');
    device.name = readStr(row, 'name');
    device.supported = readBool(row, 'supported', false);
    device.supportsModelGroup = readBool(row, 'supportsModelGroup', false);
    device.supportsAgentDevice = readBool(row, 'supportsAgentDevice', false);
    if (device.deviceId) devices.push(device);
  }
  return devices;
}

export class OrcaTeamGroup {
  deviceId: string = '';
  name: string = '';
  online: boolean = false;
  isLead: boolean = false;
  members: OrcaWorker[] = [];
}

export function orcaTeamMembers(workers: OrcaWorker[]): OrcaWorker[] {
  return workers.filter((worker: OrcaWorker): boolean => TEAM_MEMBER_STATUSES.includes(worker.status));
}

export function orcaTeamGroups(leadDevice: string, members: OrcaWorker[], devices: PresenceSnapshot[]): OrcaTeamGroup[] {
  const ids: string[] = [leadDevice];
  for (const member of members) {
    if (!ids.includes(member.deviceId)) ids.push(member.deviceId);
  }
  return ids.map((id: string): OrcaTeamGroup => {
    const presence = devices.find((device: PresenceSnapshot): boolean => device.deviceId === id);
    const group = new OrcaTeamGroup();
    group.deviceId = id;
    group.isLead = id === leadDevice;
    group.members = members.filter((member: OrcaWorker): boolean => member.deviceId === id);
    group.name = presence?.deviceName
      || (group.members.find((member: OrcaWorker): boolean => member.executionDeviceName.length > 0)?.executionDeviceName ?? '');
    group.online = presence !== undefined ? presence.online
      : group.members.length === 0 || group.members.some((member: OrcaWorker): boolean => member.reachable);
    return group;
  });
}

export function orcaCanAddToGroup(group: OrcaTeamGroup, devices: OrcaExecutionDevice[]): boolean {
  return group.isLead || devices.some((device: OrcaExecutionDevice): boolean =>
    device.supported && device.deviceId === group.deviceId);
}

export function orcaOtherComputers(groups: OrcaTeamGroup[], devices: OrcaExecutionDevice[],
  presences: PresenceSnapshot[]): OrcaExecutionDevice[] {
  return devices.filter((device: OrcaExecutionDevice): boolean => device.supported
    && !presences.some((presence: PresenceSnapshot): boolean => presence.deviceId === device.deviceId && !presence.online)
    && !groups.some((group: OrcaTeamGroup): boolean => group.deviceId === device.deviceId));
}

export function orcaTeamColumns(width: number, fontScale: number): number {
  return width >= TEAM_TWO_COLUMN_WIDTH && fontScale < TEAM_LARGE_FONT_SCALE ? 2 : 1;
}

export function orcaTeamRows(members: OrcaWorker[], columns: number): OrcaWorker[][] {
  const rows: OrcaWorker[][] = [];
  for (let index = 0; index < members.length; index += columns) rows.push(members.slice(index, index + columns));
  return rows;
}

export function orcaListedMember(workers: OrcaWorker[], target: OrcaWorker): OrcaWorker | undefined {
  return workers.find((worker: OrcaWorker): boolean => worker.id === target.id && worker.deviceId === target.deviceId
    && worker.sessionId === target.sessionId);
}

export function orcaWorkerStatusKey(worker: OrcaWorker, needsInteraction: boolean): string {
  if (!worker.reachable) return 'v138_offline';
  if (needsInteraction) return 'v138_needs_interaction';
  if (worker.status === 'running') return 'teammate_activity_running';
  if (worker.status === 'done') return 'v138_done';
  if (worker.status === 'error') return 'v138_error';
  return 'v138_idle';
}

export type OrcaMemberAction = 'update' | 'dispatch' | 'model' | 'idle' | 'archive';

export function orcaMemberActions(isLead: boolean): OrcaMemberAction[] {
  return isLead ? ['update', 'dispatch', 'model', 'idle', 'archive'] : ['update', 'model', 'idle', 'archive'];
}

export function orcaMemberActionEnabled(action: OrcaMemberAction, worker: OrcaWorker, online: boolean): boolean {
  if (action === 'dispatch' || action === 'model') return online && worker.reachable;
  return action !== 'idle' || worker.status !== 'idle';
}

function roleName(role: string, copy: OrcaTeamCopy): string {
  return ORCA_PRESET_ROLES.includes(role) ? copy('v143_ui_worker_role_' + role) : role;
}

function labelSerial(role: string, label: string): string {
  const prefix = workerLabel(role, []) + '-';
  const serial = label.startsWith(prefix) ? label.slice(prefix.length) : '';
  return /^\d+$/.test(serial) ? serial : '';
}

function customLabel(worker: OrcaWorker): string {
  if (!worker.label || !ORCA_PRESET_ROLES.includes(worker.role)) return '';
  return worker.label === workerLabel(worker.role, []) || labelSerial(worker.role, worker.label) ? '' : worker.label;
}

function baseName(worker: OrcaWorker, copy: OrcaTeamCopy): string {
  if (worker.botName) return worker.botName;
  if (!ORCA_PRESET_ROLES.includes(worker.role)) return worker.role;
  const serial = labelSerial(worker.role, worker.label);
  return serial ? roleName(worker.role, copy) + ' ' + serial : roleName(worker.role, copy);
}

function labelledName(worker: OrcaWorker, copy: OrcaTeamCopy): string {
  const custom = customLabel(worker);
  return custom ? baseName(worker, copy) + ' #' + custom : baseName(worker, copy);
}

export function orcaMemberName(worker: OrcaWorker, members: OrcaWorker[], copy: OrcaTeamCopy): string {
  const name = labelledName(worker, copy);
  const namesakes = members.filter((other: OrcaWorker): boolean => other.id !== worker.id && labelledName(other, copy) === name);
  const label = customLabel(worker) || (namesakes.length > 0 ? worker.label : '');
  const role = worker.botName && namesakes.length > 0
    && (!label || namesakes.some((other: OrcaWorker): boolean => other.label === label)) ? roleName(worker.role, copy) : '';
  return baseName(worker, copy) + (label ? ' #' + label : '') + (role ? ' · ' + role : '');
}

export function orcaMemberNames(workers: OrcaWorker[], members: OrcaWorker[], copy: OrcaTeamCopy): string {
  return workers.map((worker: OrcaWorker): string => orcaMemberName(worker, members, copy)).join(' · ');
}

export function orcaMemberArchiveName(worker: OrcaWorker, members: OrcaWorker[], copy: OrcaTeamCopy): string {
  const name = orcaMemberName(worker, members, copy);
  const generic = !worker.botName && ORCA_PRESET_ROLES.includes(worker.role);
  return generic || !worker.label || worker.label === worker.role || name.includes('#' + worker.label)
    ? name : name + ' #' + worker.label;
}

export function orcaMemberRole(worker: OrcaWorker, copy: OrcaTeamCopy): string {
  return roleName(worker.role, copy);
}

function directoryKey(path: string): string {
  const trimmed = path.trim();
  const windows = /^[A-Za-z]:[\\/]|^\\\\/.test(trimmed);
  const normalized = (windows ? trimmed.replace(/\\/g, '/').toLowerCase() : trimmed);
  return normalized.length > 1 ? normalized.replace(/\/+$/, '') : normalized;
}

const WORKTREE_CHECKOUT = /^(.*?)[\\/](?:\.cindy-worktrees|\.xdt-worktrees|\.worktrees|\.claude[\\/]worktrees)[\\/]([^\\/]+)/;

function folderName(path: string): string {
  const parts = path.split(/[\\/]/).filter((part: string): boolean => part.length > 0);
  return parts.length > 0 ? parts[parts.length - 1] : '';
}

export function orcaExecutionSession(worker: OrcaWorker, leadDevice: string, leadId: string,
  session: RemoteSession | undefined): RemoteSession | undefined {
  return worker.remote && session !== undefined && session.orcaRemoteLeadDeviceId === leadDevice
    && session.orcaRemoteLeadSessionId === leadId ? session : undefined;
}

export function orcaMemberProject(worker: OrcaWorker, lead: RemoteSession | undefined,
  execution: RemoteSession | undefined, copy: OrcaTeamCopy): string {
  const leadDir = directoryKey(lead?.workingDir ?? '');
  const memberDir = worker.remote ? '' : directoryKey(worker.workingDir);
  if (!worker.remote && lead?.workspaceKind === 'dialogue' && leadDir && memberDir === leadDir) {
    return copy('v167_team_follow_lead');
  }
  if (execution?.workspaceKind === 'dialogue' || (worker.workspaceKind === 'dialogue'
    && (!leadDir || !memberDir || (memberDir !== leadDir && !memberDir.startsWith(leadDir + '/'))))) {
    return copy('v167_team_dialogue');
  }
  const directory = worker.workingDir || (execution?.workingDir ?? '');
  const project = execution?.projectDir || worker.projectDir || directory;
  const name = folderName(WORKTREE_CHECKOUT.exec(project)?.[1] ?? project);
  const branch = worker.worktreeBranch || (WORKTREE_CHECKOUT.exec(directory)?.[2] ?? '');
  return [name, branch].filter((part: string): boolean => part.length > 0).join(' · ');
}

export function orcaMemberPermissionKey(worker: OrcaWorker, execution: RemoteSession | undefined): string {
  const mode = worker.remote ? execution?.permissionMode ?? '' : worker.permissionMode;
  if (mode === 'auto') return 'v143_ui_worker_permission_auto';
  return mode === 'bypassPermissions' ? 'v143_ui_worker_permission_full' : '';
}

const TEAM_EFFORT_LEVELS: string[] = ['off', 'minimal', 'low', 'medium', 'high', 'xhigh', 'max', 'ultra', 'persistent'];

export function orcaEffortLabel(effort: string, copy: OrcaTeamCopy): string {
  return TEAM_EFFORT_LEVELS.includes(effort) ? copy('v167_effort_' + effort) : effort;
}
