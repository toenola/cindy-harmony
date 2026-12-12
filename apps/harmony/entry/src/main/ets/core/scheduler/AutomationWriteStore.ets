import { AutomationInvoke, AutomationSchedule } from './AutomationReadStore';
import { collectGeneratedSessionIds } from './automationPortable';
import { readStr } from '../tasks/TaskModels';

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
