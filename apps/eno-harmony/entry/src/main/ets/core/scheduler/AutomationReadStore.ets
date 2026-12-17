import { isUnreadScheduleRun } from './automationPortable';
import { invokeErrorCode } from '../device-link/InvokeError';
import { readStr, readNum, readObj, recordOrEmpty } from '../tasks/TaskModels';
import { PresenceSnapshot } from '../device-link/DlProtocol';

export function automationMillis(value: Object | undefined): number {
  if (typeof value === 'number') return Number.isFinite(value) ? value : 0;
  if (typeof value !== 'string') return 0;
  const parsed = Date.parse(value);
  return Number.isFinite(parsed) ? parsed : 0;
}
export class AutomationSchedule {
  raw: Record<string, Object> = {};
  projectManaged: boolean = false;
  id: string = '';
  name: string = '';
  status: string = 'active';
  prompt: string = '';
  cronExpr: string = '';
  timezone: string = '';
  intervalMs: number = 0;
  manual: boolean = false;
  recurring: boolean = true;
  webhook: boolean = false;
  nextFireAt: number = 0;
  lastFiredAt: number = 0;
  updatedAt: number = 0;
  expireAt: number = 0;
  targetSessionId: string = '';
  workingDir: string = '';
  agentKind: string = '';
  model: string = '';
  executionMode: string = '';
  hook: string = '';
  summaryOnly: boolean = false;
}
export function parseAutomationSchedules(value: Object | undefined): AutomationSchedule[] {
  if (!Array.isArray(value)) return [];
  const result: AutomationSchedule[] = [];
  for (const raw of value as Object[]) {
    const row = recordOrEmpty(raw);
    const id = readStr(row, 'id');
    if (!id) continue;
    const schedule = new AutomationSchedule();
    schedule.raw = row;
    schedule.projectManaged = row['source'] === 'project';
    schedule.id = id; schedule.name = readStr(row, 'name') || id;
    const status = readStr(row, 'status');
    schedule.status = status === 'paused' || status === 'expired' ? status : 'active';
    schedule.prompt = readStr(row, 'prompt'); schedule.cronExpr = readStr(row, 'cronExpr');
    schedule.timezone = readStr(row, 'timezone'); schedule.intervalMs = readNum(row, 'intervalMs', 0);
    schedule.manual = row['manual'] === true; schedule.recurring = row['recurring'] !== false;
    schedule.webhook = row['webhookTrigger'] !== undefined && row['webhookTrigger'] !== null;
    schedule.nextFireAt = automationMillis(row['nextFireAt']); schedule.lastFiredAt = automationMillis(row['lastFiredAt']);
    schedule.updatedAt = automationMillis(row['updatedAt']); schedule.expireAt = automationMillis(row['expireAt']);
    schedule.targetSessionId = readStr(row, 'targetSessionId'); schedule.workingDir = readStr(row, 'workingDir');
    schedule.agentKind = readStr(row, 'agentKind'); schedule.model = readStr(row, 'model');
    schedule.executionMode = readStr(row, 'executionMode'); schedule.hook = readStr(recordOrEmpty(row['preRunHook']), 'command');
    schedule.summaryOnly = row['summaryOnly'] === true;
    result.push(schedule);
  }
  return result.sort((a: AutomationSchedule, b: AutomationSchedule): number =>
    (a.status === 'paused' ? 1 : 0) - (b.status === 'paused' ? 1 : 0)
    || b.lastFiredAt - a.lastFiredAt || b.updatedAt - a.updatedAt);
}
export class AutomationRun {
  unread: boolean = false;
  canDelete: boolean = false;
  canMarkRead: boolean = false;
  id: string = '';
  scheduleId: string = '';
  sessionId: string = '';
  status: string = 'running';
  firedAt: number = 0;
  finishedAt: number = 0;
  errorMsg: string = '';
  resultText: string = '';
  failureKind: string = '';
  checkScript: string = '';
  checkCode: string = '';
  checkFailures: number = 0;
  failureRecovered: boolean = false;
  checkSucceeded: boolean = false;
  missingPlugin: string = '';
  diagnosis: string = '';
  costAttribution: string = '';
  hasHook: boolean = false;
  mergedPrFollowEnded: boolean = false;
}
const PR_MERGED_FOLLOW_END_PREFIX = 'PR merged; follow-up ended: ';
const ALL_PRS_MERGED_FOLLOW_END_PREFIX = 'All followed PRs merged; follow-up ended: ';
function isMergedPrFollowEndedRun(run: AutomationRun, hook: Record<string, Object>): boolean {
  if (run.status !== 'skipped') return false;
  if (run.hasHook && !(readObj(hook, 'automationHost')['hostOnly'] === true && hook['decision'] === 'run')) return false;
  return run.resultText.startsWith(PR_MERGED_FOLLOW_END_PREFIX) || run.resultText.startsWith(ALL_PRS_MERGED_FOLLOW_END_PREFIX);
}
export function parseAutomationRuns(value: Object | undefined): AutomationRun[] {
  if (!Array.isArray(value)) return [];
  const result: AutomationRun[] = [];
  for (const raw of value as Object[]) {
    const row = recordOrEmpty(raw);
    const id = readStr(row, 'id'), scheduleId = readStr(row, 'scheduleId');
    if (!id || !scheduleId) continue;
    const run = new AutomationRun();
    run.id = id; run.scheduleId = scheduleId; run.sessionId = readStr(row, 'sessionId');
    const status = readStr(row, 'status');
    run.status = ['running', 'success', 'failed', 'aborted', 'interrupted', 'skipped'].includes(status) ? status : 'failed';
    run.firedAt = automationMillis(row['firedAt']); run.finishedAt = automationMillis(row['finishedAt']);
    const legacy = id.startsWith('legacy-session:');
    run.unread = isUnreadScheduleRun(row) && run.firedAt > 0 && run.firedAt <= Date.now();
    run.canDelete = !legacy && status !== 'running';
    run.canMarkRead = !legacy && run.unread;
    run.errorMsg = readStr(row, 'errorMsg'); run.resultText = readStr(row, 'resultText');
    const hook = recordOrEmpty(row['preRunHookResult']);
    if (!run.errorMsg) run.errorMsg = readStr(hook, 'stderr');
    run.hasHook = row['preRunHookResult'] !== undefined && row['preRunHookResult'] !== null;
    run.costAttribution = readStr(row, 'costAttribution');
    run.failureKind = readStr(row, 'failureKind') || (hook['decision'] === 'block'
      ? /rate limit/i.test(readStr(hook, 'stderr')) ? 'rate-limit' : 'precheck'
      : row['preRunBlocked'] === true || run.errorMsg.startsWith('pre-run hook') ? 'precheck' : 'execution');
    const context = recordOrEmpty(row['precheckContext'] ?? hook['precheckContext']);
    const script = readStr(context, 'script'), code = readStr(context, 'code');
    const failures = context['failures'];
    if (/^[\p{L}\p{N}_. -]{1,128}$/u.test(script)) run.checkScript = script;
    if (/^(?:HTTP [45]\d{2}|exit -?\d{1,10}|[a-zA-Z_]{2,32})$/.test(code)) run.checkCode = code;
    if (typeof failures === 'number' && Number.isSafeInteger(failures) && failures > 0) run.checkFailures = failures;
    run.failureRecovered = row['failureRecovered'] === true; run.checkSucceeded = hook['checkSucceeded'] === true;
    run.missingPlugin = readStr(recordOrEmpty(row['missingPlugin'] ?? hook['missingPlugin']), 'name');
    run.diagnosis = readStr(recordOrEmpty(row['prCheckDiagnosis'] ?? hook['prCheckDiagnosis']), 'kind');
    run.mergedPrFollowEnded = isMergedPrFollowEndedRun(run, hook);
    result.push(run);
  }
  return result.sort((a: AutomationRun, b: AutomationRun): number => b.firedAt - a.firedAt || b.id.localeCompare(a.id));
}
export function displayAutomationRuns(runs: AutomationRun[]): AutomationRun[] {
  const seen = new Set<string>();
  return runs.filter((run: AutomationRun): boolean => {
    if (!run.sessionId) return true;
    if (seen.has(run.sessionId)) return false;
    seen.add(run.sessionId); return true;
  });
}
export function activeAutomationFailure(runs: AutomationRun[]): AutomationRun | undefined {
  return runs.find((run: AutomationRun): boolean => {
    if (!['failed', 'interrupted'].includes(run.status) || run.failureRecovered) return false;
    const recoverByCheck = run.failureKind !== 'execution' || (run.status === 'interrupted'
      && run.errorMsg === 'app restarted' && !run.sessionId && !run.hasHook && run.costAttribution === 'unavailable');
    return !runs.some((other: AutomationRun): boolean => other.scheduleId === run.scheduleId
      && (other.firedAt > run.firedAt || (other.firedAt === run.firedAt && other.id > run.id))
      && (other.status === 'success' || (recoverByCheck && ((other.checkSucceeded
        && ['success', 'failed', 'skipped'].includes(other.status)) || other.mergedPrFollowEnded))));
  });
}
export function automationError(error: Error): string {
  const effective = invokeErrorCode(error);
  if (effective === 'CHANNEL_NOT_ALLOWED' || effective === 'UNSUPPORTED_CAPABILITY') return 'needs_update';
  if (['DEVICE_OFFLINE', 'NOT_CONNECTED', 'LINK_NOT_OPEN', 'DEVICE_UNRESPONSIVE', 'INVOKE_TIMEOUT'].includes(effective)) return 'unavailable';
  return 'read_failed';
}
export class AutomationComputer {
  id: string = '';
  name: string = '';
  online: boolean = false;
  loading: boolean = false;
  loaded: boolean = false;
  error: string = '';
  schedules: AutomationSchedule[] = [];
}
export type AutomationInvoke = (device: string, channel: string, args: Object[]) => Promise<Object | undefined>;
export class AutomationReadStore {
  computers: AutomationComputer[] = [];
  selectedDevice: string = '';
  selectedId: string = '';
  detail: AutomationSchedule | null = null;
  detailLoading: boolean = false;
  detailError: string = '';
  runs: AutomationRun[] = [];
  runsLoading: boolean = false;
  runsError: string = '';
  runsLimit: number = 15;
  hasMore: boolean = false;
  private scope: string = '';
  private visible: boolean = false;
  private generation: number = 0;
  private selectionGeneration: number = 0;
  private loads: Set<string> = new Set();
  private pending: Set<string> = new Set();
  private pendingDetail: boolean = false;
  private pendingRuns: boolean = false;
  private invoke: AutomationInvoke;
  private changed: () => void;
  constructor(invoke: AutomationInvoke, changed: () => void) { this.invoke = invoke; this.changed = changed; }
  configure(scope: string, visible: boolean, devices: PresenceSnapshot[]): void {
    if (scope !== this.scope) {
      this.generation++; this.scope = scope; this.computers = []; this.loads.clear(); this.pending.clear(); this.closeDetail();
    }
    const activating = visible && !this.visible;
    if (this.visible && !visible) {
      this.generation++; this.loads.clear(); this.pending.clear();
      this.detailLoading = false; this.runsLoading = false; this.pendingDetail = false; this.pendingRuns = false;
      this.computers.forEach((row: AutomationComputer): void => { row.loading = false; });
    }
    this.visible = visible;
    const previous = this.computers;
    this.computers = devices.filter((device: PresenceSnapshot): boolean => device.remoteControlEnabled
      && !['ios', 'android', 'harmony', 'harmonyos'].includes(device.platform))
      .map((device: PresenceSnapshot): AutomationComputer => {
        const computer = previous.find((entry: AutomationComputer): boolean => entry.id === device.deviceId) ?? new AutomationComputer();
        const becameOnline = !computer.online && device.online;
        computer.id = device.deviceId; computer.name = device.deviceName || device.selfName || device.deviceId;
        computer.online = device.online;
        if (activating || becameOnline) computer.loaded = false;
        return computer;
      });
    this.changed();
    if (!this.visible || !this.scope) return;
    for (const computer of this.computers) {
      if (computer.online && !computer.loaded) void this.loadComputer(computer.id);
    }
    if (this.selectedId && !this.computers.some((row: AutomationComputer): boolean => row.id === this.selectedDevice)) this.closeDetail();
    if (activating && this.selectedId) { void this.loadDetail(); void this.loadRuns(); }
  }
  async loadComputer(device: string, event: boolean = false): Promise<void> {
    if (!this.visible || !this.scope) return;
    if (this.loads.has(device)) { if (event) this.pending.add(device); return; }
    const computer = this.computers.find((entry: AutomationComputer): boolean => entry.id === device);
    if (!computer?.online) return;
    const generation = this.generation;
    this.loads.add(device); computer.loading = true; computer.error = ''; this.changed();
    try {
      const options: Record<string, Object> = {}; options['summaryOnly'] = true;
      // Device-link Object[] excludes null in ArkTS; preserve the wire's explicit null filter.
      const args = JSON.parse(JSON.stringify([null, options])) as Object[];
      const result = await this.invoke(device, 'maker:schedule:list', args);
      if (!this.current(generation, device)) return;
      computer.schedules = parseAutomationSchedules(result); computer.loaded = true;
    } catch (error) {
      if (this.current(generation, device)) { computer.error = automationError(error as Error); computer.loaded = true; }
    } finally {
      if (generation === this.generation) {
        this.loads.delete(device); computer.loading = false; this.changed();
        if (this.pending.delete(device)) void this.loadComputer(device);
      }
    }
  }
  openDetail(device: string, id: string): void {
    this.closeDetail(); this.selectedDevice = device; this.selectedId = id;
    void this.loadDetail(); void this.loadRuns();
  }
  closeDetail(): void {
    this.selectionGeneration++; this.selectedDevice = ''; this.selectedId = ''; this.detail = null;
    this.runs = []; this.detailError = ''; this.runsError = ''; this.detailLoading = false;
    this.pendingDetail = false; this.pendingRuns = false;
    this.runsLoading = false; this.runsLimit = 15; this.hasMore = false; this.changed();
  }
  async loadDetail(event: boolean = false): Promise<void> {
    if (!this.selectedId || !this.visible) return;
    if (this.detailLoading) { if (event) this.pendingDetail = true; return; }
    const generation = this.generation, selection = this.selectionGeneration;
    const device = this.selectedDevice, id = this.selectedId;
    this.detailLoading = true; this.detailError = ''; this.changed();
    try {
      const raw = await this.invoke(device, 'maker:schedule:get', [id]);
      if (!this.currentSelection(generation, selection)) return;
      const parsed = parseAutomationSchedules(raw ? [raw] : []);
      this.detail = parsed[0] ?? null;
      if (this.detail === null) this.detailError = 'not_found';
    } catch (error) { if (this.currentSelection(generation, selection)) this.detailError = automationError(error as Error); }
    finally { if (this.currentSelection(generation, selection)) { this.detailLoading = false; this.changed();
      if (this.pendingDetail) { this.pendingDetail = false; void this.loadDetail(); }
    } }
  }
  async loadRuns(more: boolean = false, event: boolean = false): Promise<void> {
    if (!this.selectedId || !this.visible) return;
    if (this.runsLoading) { if (event) this.pendingRuns = true; return; }
    const generation = this.generation, selection = this.selectionGeneration;
    const device = this.selectedDevice, id = this.selectedId;
    const limit = more ? Math.min(this.runsLimit + 25, 100) : this.runsLimit;
    this.runsLoading = true; this.runsError = ''; this.changed();
    try {
      const raw = await this.invoke(device, 'maker:schedule:list-runs', [id, limit]);
      if (!this.currentSelection(generation, selection)) return;
      this.runs = parseAutomationRuns(raw); this.runsLimit = limit;
      this.hasMore = this.runs.length >= limit && limit < 100;
    } catch (error) { if (this.currentSelection(generation, selection)) this.runsError = automationError(error as Error); }
    finally { if (this.currentSelection(generation, selection)) { this.runsLoading = false; this.changed();
      if (this.pendingRuns) { this.pendingRuns = false; void this.loadRuns(); }
    } }
  }
  private current(generation: number, device: string): boolean {
    return generation === this.generation && this.visible && this.computers.some((row: AutomationComputer): boolean => row.id === device);
  }
  private currentSelection(generation: number, selection: number): boolean {
    return this.current(generation, this.selectedDevice) && selection === this.selectionGeneration;
  }
}
