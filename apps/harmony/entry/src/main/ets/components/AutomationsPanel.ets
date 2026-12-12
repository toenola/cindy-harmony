import { uiConfirm, uiConfirmCopy, uiToast } from './common/UiOverlay';
import { AutomationFormPanel } from './AutomationFormPanel';
import { AutomationWriteStore } from '../core/scheduler/AutomationWriteStore';
import { isHydratedScheduleFresh } from '../core/scheduler/automationPortable';
import { AppServices } from '../core/AppServices';
import { PresenceSnapshot } from '../core/device-link/DlProtocol';
import { readStr, recordOrEmpty, safeErrorMessage } from '../core/tasks/TaskModels';
import { harmonyV12String } from '../core/HarmonyStrings';
import { AutomationReadStore, AutomationSchedule, AutomationRun, AutomationComputer,
  displayAutomationRuns, activeAutomationFailure } from '../core/scheduler/AutomationReadStore';
import { UiListRow } from './common/UiList';
import { UiIconButton, UiActionButton } from './common/UiActions';
import { UiEmptyState } from './common/UiStatus';
import { uiFontSize, uiLineHeight, UI_FONT_TITLE_S, UI_SPACE_PAGE } from './UiKit';

class AutomationDirectoryRow {
  key: string = '';
  busy: boolean = false;
  kind: string = '';
  device: string = '';
  schedule: string = '';
  title: string = '';
  status: string = '';
  nextFireAt: number = 0;
  loading: boolean = false;
  error: string = '';
  online: boolean = false;
}
class AutomationDirectoryData implements IDataSource {
  private rows: AutomationDirectoryRow[] = [];
  private listeners: DataChangeListener[] = [];
  totalCount(): number { return this.rows.length; }
  getData(index: number): AutomationDirectoryRow { return this.rows[index]; }
  registerDataChangeListener(listener: DataChangeListener): void { this.listeners.push(listener); }
  unregisterDataChangeListener(listener: DataChangeListener): void { this.listeners = this.listeners.filter((row: DataChangeListener): boolean => row !== listener); }
  replace(rows: AutomationDirectoryRow[]): void { this.rows = rows; this.listeners.forEach((listener: DataChangeListener): void => listener.onDataReloaded()); }
}

@Component
export struct AutomationsPanel {
  registerBack: (handler: (() => boolean) | undefined) => void = () => {};
  onClose: () => void = () => {};
  onOpenTask: (device: string, session: string) => void = () => {};
  @State private revision: number = 0;
  @State private computerFilter: string = '';
  @State private statusFilter: string = '';
  @State private editing: boolean = false;
  @State private saving: boolean = false;
  private owner: string = '';
  private editSchedule: AutomationSchedule | null = null;
  private writes: AutomationWriteStore = new AutomationWriteStore(
    (device: string, channel: string, args: Object[]): Promise<Object | undefined> =>
      AppServices.instance.invokeOwnedModule(device, channel, args));
  private data: AutomationDirectoryData = new AutomationDirectoryData();
  private alive: boolean = false;
  private off: Array<() => void> = [];
  private eventTimers: Map<string, number> = new Map();
  private events: Map<string, string> = new Map();
  private skipped: Map<string, string> = new Map();
  private store: AutomationReadStore = new AutomationReadStore(
    (device: string, channel: string, args: Object[]): Promise<Object | undefined> =>
      AppServices.instance.invokeOwnedModule(device, channel, args),
    (): void => { if (this.alive) { this.revision++; this.rebuildDirectory(); } });
  private copy(key: string): string { return harmonyV12String(this.getUIContext().getHostContext(), 'v142_automation_' + key.replace('-', '_')); }
  private view(): AutomationReadStore { this.revision; return this.store; }
  aboutToAppear(): void {
    this.alive = true;
    this.registerBack((): boolean => {
      if (this.editing) { if (!this.saving) this.editing = false; return true; }
      if (!this.store.selectedId) return false;
      this.store.closeDetail(); return true;
    });
    const services = AppServices.instance;
    this.off.push(services.tasks.onChanged((): void => this.configure()));
    this.off.push(services.auth.onChanged((): void => { this.clearEvents(); this.configure(); }));
    this.off.push(services.onStatus((): void => this.configure()));
    this.off.push(services.onModulePush((device: string, channel: string, payload: Object | undefined): void => {
      if (channel === 'app-foreground') { this.clearEvents(); this.configure(); }
      if (channel === 'maker:schedule:event') this.onScheduleEvent(device, payload);
    }));
    this.configure();
  }
  aboutToDisappear(): void {
    this.alive = false; this.registerBack(undefined); this.clearEvents();
    this.off.forEach((off: () => void): void => off()); this.off = [];
    this.store.configure('', false, []);
  }
  private configure(): void {
    if (!this.alive) return;
    const services = AppServices.instance;
    if (this.owner !== services.moduleScope) {
      this.owner = services.moduleScope; this.editing = false; this.saving = false;
    }
    const devices = services.tasks.deviceList.map((row: PresenceSnapshot): PresenceSnapshot => {
      const target = new PresenceSnapshot(); target.deviceId = row.deviceId;
      target.deviceName = row.deviceName; target.selfName = row.selfName; target.platform = row.platform;
      target.remoteControlEnabled = row.remoteControlEnabled;
      target.online = row.online && services.client.getStatus() === 'online';
      return target;
    });
    this.store.configure(services.moduleScope, services.appInForeground, devices);
  }
  private rebuildDirectory(): void {
    if (this.computerFilter && !this.store.computers.some((row: AutomationComputer): boolean => row.id === this.computerFilter)) this.computerFilter = '';
    const rows: AutomationDirectoryRow[] = [];
    for (const computer of this.store.computers) {
      if (this.computerFilter && computer.id !== this.computerFilter) continue;
      const header = new AutomationDirectoryRow();
      header.kind = 'computer'; header.device = computer.id; header.title = computer.name;
      header.online = computer.online; header.loading = computer.loading; header.error = computer.error;
      header.key = JSON.stringify([computer.id, header.title, header.online, header.loading, header.error]); rows.push(header);
      const schedules = computer.schedules.filter((schedule: AutomationSchedule): boolean => !this.statusFilter || schedule.status === this.statusFilter);
      for (const schedule of schedules) {
        const row = new AutomationDirectoryRow(); row.kind = 'schedule'; row.device = computer.id;
        row.schedule = schedule.id; row.title = schedule.name; row.status = schedule.status;
        row.nextFireAt = schedule.nextFireAt;
        row.online = computer.online; row.busy = this.writes.busy(row.device, row.schedule);
        row.key = JSON.stringify([computer.id, schedule.id, row.online, row.busy, row.title, row.status, row.nextFireAt]); rows.push(row);
      }
      if (!schedules.length && !computer.loading && !computer.error && computer.online) {
        const empty = new AutomationDirectoryRow(); empty.kind = 'empty'; empty.key = computer.id + ':empty'; rows.push(empty);
      }
    }
    this.data.replace(rows);
  }
  private clearEvents(): void {
    this.eventTimers.forEach((timer: number): void => clearTimeout(timer));
    this.eventTimers.clear(); this.events.clear(); this.skipped.clear();
  }
  private onScheduleEvent(device: string, payload: Object | undefined): void {
    if (!this.alive || !AppServices.instance.appInForeground || !this.store.computers.some((row: AutomationComputer): boolean => row.id === device)) return;
    const event = recordOrEmpty(payload), type = readStr(event, 'type');
    if (['runtime-state', 'silenced', 'notified'].includes(type)) return;
    if (type === 'read' || type === 'all-read') {
      if (this.store.selectedDevice === device) void this.store.loadRuns(false, true);
      return;
    }
    const scheduleId = readStr(event, 'scheduleId');
    const skipKey = JSON.stringify([device, scheduleId]);
    if (type === 'skipped' && readStr(event, 'sessionId') === ''
      && typeof event['nextFireAt'] === 'number' && typeof event['lastFinishedAt'] === 'number') {
      const computer = this.store.computers.find((row: AutomationComputer): boolean => row.id === device);
      const schedule = computer?.schedules.find((row: AutomationSchedule): boolean => row.id === scheduleId);
      if (schedule !== undefined) schedule.nextFireAt = event['nextFireAt'] as number;
      if (this.store.selectedDevice === device && this.store.selectedId === scheduleId && this.store.detail !== null) {
        this.store.detail.nextFireAt = event['nextFireAt'] as number;
      }
      this.skipped.set(skipKey, readStr(event, 'runId')); this.revision++; this.rebuildDirectory();
      if (!(event['preRunCheckSucceeded'] === true && this.store.selectedDevice === device
        && this.store.selectedId === scheduleId && this.failure() !== undefined)) return;
    }
    if (type === 'changed' && readStr(event, 'skippedRunId') && this.skipped.get(skipKey) === readStr(event, 'skippedRunId')) return;
    const list = !['fired', 'completed', 'failed', 'deferred', 'skipped', 'session-bound'].includes(type);
    if (!list && (this.store.selectedDevice !== device || this.store.selectedId !== scheduleId)) return;
    this.events.set(device, list ? 'list' : this.events.get(device) || 'detail');
    if (this.eventTimers.has(device)) return;
    this.eventTimers.set(device, setTimeout((): void => {
      this.eventTimers.delete(device);
      const intent = this.events.get(device); this.events.delete(device);
      if (!this.alive || !AppServices.instance.appInForeground) return;
      if (intent === 'list') void this.store.loadComputer(device, true);
      if (this.store.selectedDevice === device) { void this.store.loadDetail(true); void this.store.loadRuns(false, true); }
    }, 1200));
  }
  private online(device: string): boolean {
    return this.view().computers.some((row: AutomationComputer): boolean => row.id === device && row.online);
  }
  private selected(device: string, id: string): boolean {
    return this.store.selectedDevice === device && this.store.selectedId === id;
  }
  private summary(device: string, id: string): AutomationSchedule | undefined {
    return this.store.computers.find((row: AutomationComputer): boolean => row.id === device)
      ?.schedules.find((row: AutomationSchedule): boolean => row.id === id);
  }
  private async edit(): Promise<void> {
    const device = this.store.selectedDevice, id = this.store.selectedId, scope = this.owner;
    const summary = this.summary(device, id);
    if (!summary || !this.store.detail || !isHydratedScheduleFresh(summary.raw, this.store.detail.raw)) {
      await this.store.loadDetail();
    }
    if (!this.alive || this.owner !== scope || !this.selected(device, id)) return;
    const latest = this.summary(device, id), detail = this.store.detail;
    if (!detail || detail.summaryOnly || (latest && !isHydratedScheduleFresh(latest.raw, detail.raw))) {
      uiToast(this.getUIContext(), this.copy('stale')); return;
    }
    if (detail.projectManaged) return;
    this.editSchedule = detail; this.editing = true;
  }
  private async change(device: string, id: string, action: string): Promise<void> {
    const scope = this.owner;
    const current = (): boolean => this.alive && scope === this.owner && this.online(device);
    const schedule = this.selected(device, id) ? this.store.detail : this.summary(device, id);
    if (!schedule || this.writes.busy(device, id)) return;
    const deleting = action === 'delete';
    const request = this.writes.change(device, schedule, action, (running: number, generated: number): Promise<boolean> => {
      const message = (deleting ? this.copy('generated').replace('{n}', String(generated)) : this.copy('stop_future')) +
        (running ? ' ' + this.copy('stop_now').replace('{n}', String(running)) : '');
      return uiConfirm(this.getUIContext(), uiConfirmCopy(schedule.name, message, this.copy(action), this.copy('cancel'), true));
    }, current);
    this.revision++; this.rebuildDirectory();
    try {
      if (!await request || !current()) return;
      void this.store.loadComputer(device, true);
      if (this.selected(device, id)) {
        if (deleting) this.store.closeDetail();
        else {
          void this.store.loadDetail(true);
          if (action === 'run-now') void this.store.loadRuns(false, true);
        }
      }
    } catch (err) {
      if (current()) uiToast(this.getUIContext(), safeErrorMessage(err) || this.copy('write_error'));
    } finally {
      if (this.alive) { this.revision++; this.rebuildDirectory(); }
    }
  }
  private async history(action: string, target: string): Promise<void> {
    const device = this.store.selectedDevice, id = this.store.selectedId, scope = this.owner;
    if (!this.online(device)) return;
    try {
      await AppServices.instance.invokeOwnedModule(device, 'maker:schedule:' + action, [target]);
      if (this.alive && scope === this.owner && this.selected(device, id)) void this.store.loadRuns(false, true);
    } catch { return; }
  }
  private openRun(run: AutomationRun): void {
    if (run.canMarkRead) void this.history('mark-run-read', run.id);
    this.onOpenTask(this.store.selectedDevice, run.sessionId);
  }
  private actionable(): boolean {
    return this.online(this.store.selectedDevice) && !this.writes.busy(this.store.selectedDevice, this.store.selectedId);
  }
  @Builder
  private controls() {
    Flex({ wrap: FlexWrap.Wrap }) {
      ForEach(['run-now', this.view().detail?.status === 'paused' ? 'resume' : 'pause', 'edit', 'delete'], (action: string) => {
        if ((action !== 'edit' || !this.view().detail?.projectManaged) &&
          (action !== 'pause' || this.view().detail?.status !== 'expired')) {
          UiActionButton({ label: this.copy(action), actionEnabled: this.actionable() && !this.view().detailLoading,
            onAction: (): void => {
              if (action === 'edit') void this.edit();
              else void this.change(this.store.selectedDevice, this.store.selectedId, action);
            } })
        }
      }, (action: string) => action + String(this.actionable()) + String(this.view().detailLoading) +
        String(this.view().detail?.projectManaged) + this.view().detail?.status)
    }.width('100%')
  }
  @Builder
  private swipe(row: AutomationDirectoryRow) {
    Row() {
      ForEach(['run-now', 'delete'], (action: string) => {
        UiActionButton({ label: this.copy(action), actionEnabled: row.online && !row.busy,
          onAction: (): void => { void this.change(row.device, row.schedule, action); } })
      })
    }
  }
  private deviceOptions(): SelectOption[] {
    const options: SelectOption[] = [{ value: this.copy('all_computers') }];
    for (const device of this.view().computers) { const option: SelectOption = { value: device.name }; options.push(option); }
    return options;
  }
  private statusOptions(): SelectOption[] {
    const options: SelectOption[] = [];
    for (const key of ['all_states', 'active', 'paused', 'expired']) { const option: SelectOption = { value: this.copy(key) }; options.push(option); }
    return options;
  }
  private date(value: number): string { return value > 0 ? new Date(value).toLocaleString() : this.copy('not_scheduled'); }
  private timing(): string {
    const schedule = this.view().detail;
    if (schedule === null) return '';
    const timing = schedule.manual ? this.copy(schedule.webhook ? 'webhook' : 'manual')
      : schedule.intervalMs > 0 ? this.copy('interval') + ` ${schedule.intervalMs / 1000} s`
      : !schedule.recurring ? this.copy('once')
      : schedule.cronExpr ? 'cron ' + schedule.cronExpr : this.copy('recurring');
    return schedule.timezone ? timing + ' · ' + schedule.timezone : timing;
  }
  private name(): string {
    return this.view().detail?.name || this.view().computers.find((row: AutomationComputer): boolean => row.id === this.store.selectedDevice)
      ?.schedules.find((row: AutomationSchedule): boolean => row.id === this.store.selectedId)?.name || this.copy('details');
  }
  private deviceName(): string { return this.view().computers.find((row: AutomationComputer): boolean => row.id === this.store.selectedDevice)?.name ?? ''; }
  private failure(): AutomationRun | undefined { return activeAutomationFailure(this.view().runs); }
  private reason(run: AutomationRun): string {
    if (run.missingPlugin) return this.copy('missing_plugin') + ' · ' + run.missingPlugin;
    if (run.errorMsg) return run.errorMsg;
    return this.copy(run.failureKind === 'precheck' ? 'precheck_failed' : run.failureKind === 'rate-limit' ? 'rate_limited' : 'execution_failed');
  }
  @Builder
  private readError(message: string, retry: () => void) {
    Row({ space: 12 }) {
      Text(message).fontSize(uiFontSize(13)).fontColor($r('app.color.text_secondary')).layoutWeight(1)
      UiActionButton({ label: this.copy('retry'), onAction: retry })
    }.width('100%').constraintSize({ minHeight: 44 })
  }
  @Builder
  private prose(text: string) {
    Text(text).fontSize(uiFontSize(14)).lineHeight(uiLineHeight(21)).fontColor($r('app.color.text_primary'))
      .copyOption(CopyOptions.LocalDevice).width('100%')
  }
  @Builder
  private directoryRow(row: AutomationDirectoryRow) {
    if (row.kind === 'computer') {
      Column({ space: 4 }) {
        Text(row.title).fontSize(uiFontSize(16)).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary')).width('100%')
        if (!row.online) { Text(this.copy('offline')).fontSize(uiFontSize(13)).fontColor($r('app.color.text_secondary')).width('100%') }
        else if (row.error) {
          this.readError(this.copy(row.error), (): void => { void this.store.loadComputer(row.device); })
        } else if (row.loading) { Text(this.copy('loading')).fontSize(uiFontSize(13)).fontColor($r('app.color.text_secondary')).width('100%') }
      }.width('100%').padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE, top: 16, bottom: 8 })
    } else if (row.kind === 'schedule') {
      Row() {
        Column() {
          UiListRow({ label: row.title, value: this.copy(row.status), detail: this.copy('next_run') + ' · ' + this.date(row.nextFireAt),
        showChevron: true, onRowClick: (): void => this.store.openDetail(row.device, row.schedule) })
        }.layoutWeight(1)
        if (row.status !== 'expired') {
          Toggle({ type: ToggleType.Switch, isOn: row.status === 'active' }).enabled(row.online && !row.busy)
            .onChange((on: boolean): void => { void this.change(row.device, row.schedule, on ? 'resume' : 'pause'); })
        }
      }.width('100%').padding({ right: UI_SPACE_PAGE })
    } else {
      Text(this.copy('empty')).fontSize(uiFontSize(13)).fontColor($r('app.color.text_secondary')).width('100%').padding(UI_SPACE_PAGE)
    }
  }
  @Builder
  private runRow(run: AutomationRun) {
    Column({ space: 6 }) {
      UiListRow({ label: (run.unread ? '● ' : '') + this.copy(run.status), detail: this.date(run.firedAt), showChevron: run.sessionId.length > 0,
        onRowClick: run.sessionId ? (): void => this.openRun(run) : undefined })
      if (run.errorMsg || ['failed', 'interrupted'].includes(run.status)) { this.prose(this.reason(run)) }
      if (run.resultText) { this.prose(run.resultText) }
    }.width('100%')
  }
  @Builder
  private deleteRunAction(run: AutomationRun) {
    UiActionButton({ label: this.copy('delete_run'), onAction: (): void => { void this.history('delete-run', run.id); } })
  }
  @Builder
  private detailView() {
    List({ space: 12 }) {
      ListItem() {
        Column({ space: 12 }) {
          Text(this.deviceName()).fontSize(uiFontSize(13)).fontColor($r('app.color.text_secondary')).width('100%')
          if (this.failure() !== undefined) {
            Text(this.copy('failure_reason')).fontSize(uiFontSize(16)).fontWeight(FontWeight.Medium).fontColor($r('app.color.danger')).width('100%')
            ForEach([this.reason(this.failure() as AutomationRun)], (text: string) => { this.prose(text) }, (text: string) => text)
          }
          if (this.view().detailError) {
            this.readError(this.copy(this.view().detailError), (): void => { void this.store.loadDetail(); })
          } else if (this.view().detailLoading && this.view().detail === null) {
            Text(this.copy('loading')).fontSize(uiFontSize(13)).fontColor($r('app.color.text_secondary'))
          }
          if (this.view().detail !== null) {
            this.controls()
            UiListRow({ label: this.copy('status'), value: this.copy(this.view().detail?.status ?? 'active') })
            UiListRow({ label: this.copy('next_run'), value: this.date(this.view().detail?.nextFireAt ?? 0) })
            UiListRow({ label: this.copy('timing'), detail: this.timing() })
            if ((this.view().detail?.expireAt ?? 0) > 0) { UiListRow({ label: this.copy('expires'), value: this.date(this.view().detail?.expireAt ?? 0) }) }
            UiListRow({ label: this.copy('engine'), detail: [this.view().detail?.agentKind ?? '', this.view().detail?.model ?? ''].filter((text: string): boolean => text.length > 0).join(' · ') })
            if (this.view().detail?.workingDir) { UiListRow({ label: this.copy('folder'), detail: this.view().detail?.workingDir }) }
            if (this.view().detail?.targetSessionId) {
              UiListRow({ label: this.copy('bound_task'), showChevron: true,
                onRowClick: (): void => this.onOpenTask(this.store.selectedDevice, this.store.detail?.targetSessionId ?? '') })
            }
            Text(this.copy(this.view().detail?.executionMode === 'script' ? 'script_task' : 'prompt')).fontSize(uiFontSize(16)).fontColor($r('app.color.text_secondary')).width('100%')
            ForEach(this.view().detail?.prompt ? [this.view().detail?.prompt ?? ''] : [], (text: string) => { this.prose(text) }, (text: string) => text)
            if (this.view().detail?.hook) {
              Text(this.copy('precheck')).fontSize(uiFontSize(16)).fontColor($r('app.color.text_secondary')).width('100%')
              ForEach([this.view().detail?.hook ?? ''], (text: string) => { this.prose(text) }, (text: string) => text)
            }
          }
          Text(this.copy('runs')).fontSize(uiFontSize(16)).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary')).width('100%')
          if (this.online(this.view().selectedDevice) && this.view().runs.some((row: AutomationRun): boolean => row.unread)) {
            UiActionButton({ label: this.copy('mark_all'), onAction: (): void => {
              void this.history('mark-schedule-runs-read', this.store.selectedId);
            } })
          }
          if (this.view().runsError) {
            this.readError(this.copy(this.view().runsError), (): void => { void this.store.loadRuns(); })
          }
        }.width('100%').alignItems(HorizontalAlign.Start)
      }
      ForEach(displayAutomationRuns(this.view().runs), (run: AutomationRun) => {
        if (run.canDelete && this.online(this.view().selectedDevice)) {
          ListItem() { this.runRow(run) }.swipeAction({ end: this.deleteRunAction(run) })
        } else {
          ListItem() { this.runRow(run) }
        }
      }, (run: AutomationRun) => JSON.stringify([this.online(this.view().selectedDevice), this.view().selectedDevice, run.unread, run.sessionId, run.firedAt, run.id, run.status, run.errorMsg, run.resultText]))
      ListItem() {
        Column() {
          if (this.view().runsLoading) { Text(this.copy('loading')).fontSize(uiFontSize(13)).fontColor($r('app.color.text_secondary')) }
          else if (!this.view().runs.length && !this.view().runsError) { Text(this.copy('no_runs')).fontSize(uiFontSize(13)).fontColor($r('app.color.text_secondary')) }
          if (this.view().hasMore) {
            UiActionButton({ label: this.copy('more'), actionEnabled: !this.view().runsLoading, onAction: (): void => { void this.store.loadRuns(true); } })
          }
        }.width('100%')
      }
    }.width('100%').layoutWeight(1).padding(UI_SPACE_PAGE)
  }
  build() {
    Column() {
      Row({ space: 8 }) {
        UiIconButton({ glyph: $r('sys.symbol.chevron_left'), label: this.copy('back'), onAction: (): void => {
          if (this.editing) { if (!this.saving) this.editing = false; return; }
          if (this.store.selectedId) this.store.closeDetail(); else this.onClose();
        } })
        Text(this.editing ? this.copy(this.editSchedule ? 'edit' : 'create') : this.view().selectedId ? this.name() : this.copy('plans')).fontSize(UI_FONT_TITLE_S).fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary')).layoutWeight(1).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        if (!this.editing && !this.view().selectedId) {
          UiActionButton({ label: this.copy('create'), actionEnabled: this.view().computers.some((row: AutomationComputer): boolean => row.online),
            onAction: (): void => { this.editSchedule = null; this.editing = true; } })
        }
      }.width('100%').constraintSize({ minHeight: 56 }).padding({ left: 4, right: UI_SPACE_PAGE })
      if (this.editing) {
        AutomationFormPanel({ computers: this.view().computers.filter((row: AutomationComputer): boolean => row.online),
          original: this.editSchedule, initialDevice: this.store.selectedDevice || this.computerFilter,
          saving: $saving, saved: (device: string): void => {
            this.editing = false; void this.store.loadComputer(device, true);
            if (this.store.selectedId) void this.store.loadDetail(true);
          } })
      } else if (this.view().selectedId) { this.detailView() }
      else {
        Row() {
          Select(this.deviceOptions()).value(this.computerFilter ? this.view().computers.find((row: AutomationComputer): boolean => row.id === this.computerFilter)?.name ?? this.copy('all_computers') : this.copy('all_computers'))
            .onSelect((index: number): void => { this.computerFilter = index === 0 ? '' : this.store.computers[index - 1].id; this.rebuildDirectory(); }).layoutWeight(1)
          Select(this.statusOptions()).value(this.copy(this.statusFilter || 'all_states'))
            .onSelect((index: number): void => { this.statusFilter = ['', 'active', 'paused', 'expired'][index]; this.rebuildDirectory(); })
        }.width('100%').padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE })
        if (!this.view().computers.length) { UiEmptyState({ heading: this.copy('no_computers'), message: this.copy('no_computers_detail') }) }
        List() {
          LazyForEach(this.data, (row: AutomationDirectoryRow) => {
            if (row.kind === 'schedule') {
              ListItem() { this.directoryRow(row) }.swipeAction({ end: { builder: () => { this.swipe(row) } } })
            } else {
              ListItem() { this.directoryRow(row) }
            }
          }, (row: AutomationDirectoryRow) => row.key)
        }.width('100%').layoutWeight(1).cachedCount(4)
      }
    }.width('100%').height('100%').backgroundColor($r('app.color.bg_page'))
  }
}
