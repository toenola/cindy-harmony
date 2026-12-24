import { AutomationInvoke, AutomationSchedule } from './AutomationReadStore';
import { applyScheduleDesktopNotificationCapability, collectGeneratedSessionIds } from './automationPortable';
import { invokeErrorCode } from '../device-link/InvokeError';
import { readObj, readStr, recordOrEmpty } from '../tasks/TaskModels';

type ScheduleCapabilityProbe = (agent: string, timeoutMs: number, current: () => boolean) => Promise<Object | undefined>;

const PROBE_FATAL_CODES: string[] = ['DEVICE_OFFLINE', 'NOT_CONNECTED', 'TRANSPORT_CLOSED', 'SOCKET_CLOSED',
  'PEER_RESET', 'ACCESS_REVOKED', 'REMOTE_DISABLED', 'LINK_NOT_OPEN', 'PERMISSION_DENIED'];

export async function automationWritePayload(payload: Record<string, Object>, probe: ScheduleCapabilityProbe,
  current: () => boolean): Promise<Record<string, Object>> {
  if (readObj(payload, 'notify')['desktop'] !== true || !current()) return payload;
  const builtins = ['claude-code', 'codex', 'pi'];
  const modelAgent = readStr(payload, 'modelAgentKind');
  const scheduleAgent = readStr(payload, 'agentKind');
  const modelKind = modelAgent === 'cc' ? 'claude-code' : modelAgent;
  const agentKind = scheduleAgent === 'cc' ? 'claude-code' : scheduleAgent;
  const preferred = builtins.includes(modelKind) ? modelKind : agentKind;
  const candidates = builtins.includes(preferred)
    ? [preferred].concat(builtins.filter((agent: string): boolean => agent !== preferred)) : builtins;
  let expired = false;
  let timer = -1;
  const end = Date.now() + 5000;
  const active = (): boolean => current() && !expired && Date.now() < end;
  const deadline = new Promise<Object | undefined>((resolve): void => {
    timer = setTimeout((): void => { expired = true; resolve(undefined); }, 5000);
  });
  try {
    for (const agent of candidates) {
      if (!active()) break;
      try {
        const result = await Promise.race([probe(agent, Math.min(4000, end - Date.now()), active), deadline]);
        if (!active()) break;
        const support = recordOrEmpty(result)['supportsScheduleDesktopNotification'];
        return applyScheduleDesktopNotificationCapability(payload, typeof support === 'boolean' ? support : undefined);
      } catch (err) {
        if (!active()) break;
        const error = err as Error;
        if (PROBE_FATAL_CODES.includes(invokeErrorCode(error))) throw error;
        if (!/Agent '[^']+' is not registered/i.test(error.message)) break;
      }
    }
    return payload;
  } finally { clearTimeout(timer); }
}

export type AutomationConfirm = (running: number, generated: number) => Promise<boolean>;

export class AutomationWriteStore {
  private pending: Set<string> = new Set();
  private invoke: AutomationInvoke;
  constructor(invoke: AutomationInvoke) { this.invoke = invoke; }

  busy(device: string, id: string): boolean { return this.pending.has(JSON.stringify([device, id])); }

  private async inflight(device: string, id: string): Promise<number> {
    try { return await this.invoke(device, 'maker:schedule:get-inflight-count', [id]) as number; }
    catch { return 0; }
  }

  private async generated(device: string, schedule: AutomationSchedule): Promise<number> {
    try {
      const runs = await this.invoke(device, 'maker:schedule:list-runs', [schedule.id, 10000]) as Object[];
      return collectGeneratedSessionIds(runs, [], schedule.targetSessionId).length;
    } catch { return 0; }
  }

  async change(device: string, schedule: AutomationSchedule, action: string,
    confirm: AutomationConfirm, current: () => boolean): Promise<boolean> {
    const id = schedule.id;
    const key = JSON.stringify([device, id]);
    if (this.pending.has(key) || !current()) return false;
    this.pending.add(key);
    try {
      if (action === 'pause' || action === 'delete') {
        const counts = await Promise.all([this.inflight(device, id),
          action === 'delete' ? this.generated(device, schedule) : Promise.resolve(0)]);
        if (!current()) return false;
        if ((action === 'delete' || counts[0] > 0) && !await confirm(counts[0], counts[1])) return false;
        if (!current()) return false;
      }
      const projectId = readStr(schedule.raw, 'projectConfigId');
      if (action === 'delete' && schedule.projectManaged && schedule.workingDir && projectId) {
        const target: Record<string, Object> = { 'workingDir': schedule.workingDir, 'id': projectId };
        await this.invoke(device, 'maker:project-automation:remove-schedule', [target]);
      } else {
        await this.invoke(device, 'maker:schedule:' + action, [id]);
      }
      return true;
    } finally { this.pending.delete(key); }
  }
}
