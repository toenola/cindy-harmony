import { pasteboard } from '@kit.BasicServicesKit';
import { uiConfirm, uiConfirmCopy, uiToast } from './common/UiOverlay';
import { AutomationFormPanel } from './AutomationFormPanel';
import { AutomationWriteStore } from '../core/scheduler/AutomationWriteStore';
import { createInitialAutomationFormState, intervalDuration, isHydratedScheduleFresh, showsExpiredScheduleRetention } from '../core/scheduler/automationPortable';
import { AppServices } from '../core/AppServices';
import { PresenceSnapshot } from '../core/device-link/DlProtocol';
import { readStr, recordOrEmpty, safeErrorMessage } from '../core/tasks/TaskModels';
import { harmonyV12String, localDateLabel } from '../core/HarmonyStrings';
import { AutomationReadStore, AutomationSchedule, AutomationRun, AutomationComputer,
  AUTOMATION_MAX_RUNS, displayAutomationRuns, activeAutomationFailure } from '../core/scheduler/AutomationReadStore';
import { UiCard, UiListGroup, UiListRow } from './common/UiList';
import { UiIconButton, UiActionButton } from './common/UiActions';
import { UiEmptyState } from './common/UiStatus';
import { uiFontSize, uiLineHeight, UI_FONT_TITLE_S, UI_FONT_BODY, UI_FONT_SECONDARY, UI_SPACE_INLINE, UI_SPACE_PAGE } from './UiKit';

class AutomationDirectoryRow {
  children: AutomationDirectoryRow[] = [];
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
  @State private expandedText: string[] = [];
  @State private editing: boolean = false;
  @State private saving: boolean = false;
  private owner: string = '';
  private editSchedule: AutomationSchedule | null = null;
  private formDirty?: () => boolean;
  private confirmingDiscard: boolean = false;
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
      if (this.editing) { void this.closeForm(); return true; }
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
        row.key = JSON.stringify([computer.id, schedule.id, row.online, row.busy, row.title, row.status, row.nextFireAt]); header.children.push(row);
      }
      if (!schedules.length && !computer.loading && !computer.error && computer.online) {
        const empty = new AutomationDirectoryRow(); empty.kind = 'empty'; empty.key = computer.id + ':empty'; header.children.push(empty);
      }
      header.key += JSON.stringify(header.children.map((child: AutomationDirectoryRow) => child.key));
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
    const list = (type === 'fired' && typeof event['lastFiredAt'] === 'number')
      || (type === 'deferred' && typeof recordOrEmpty(event['revertedFire'])['firedAt'] === 'number')
      || !['fired', 'completed', 'failed', 'deferred', 'skipped', 'session-bound'].includes(type);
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
  private async closeForm(): Promise<void> {
    if (this.saving || this.confirmingDiscard) return;
    if (!this.formDirty?.()) { this.editing = false; return; }
    const owner = this.owner, form = this.formDirty;
    this.confirmingDiscard = true;
    try {
      const discard = await uiConfirm(this.getUIContext(), uiConfirmCopy($r('app.string.v166_automation_unsaved_title'),
        $r('app.string.v166_automation_unsaved_body'), $r('app.string.v166_automation_discard'),
        $r('app.string.v166_automation_keep_editing'), true));
      if (discard && this.alive && owner === this.owner && this.formDirty === form) this.editing = false;
    } finally { this.confirmingDiscard = false; }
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
    } catch (err) {
      if (action === 'delete-run' && this.alive && scope === this.owner && this.selected(device, id)) {
        uiToast(this.getUIContext(), safeErrorMessage(err) || this.copy('write_error'));
      }
    }
  }
  private openRun(run: AutomationRun): void {
    if (run.canMarkRead) void this.history('mark-run-read', run.id);
    this.onOpenTask(this.store.selectedDevice, run.sessionId);
  }
  private actionable(): boolean {
    return this.online(this.store.selectedDevice) && !this.writes.busy(this.store.selectedDevice, this.store.selectedId);
  }
  private async copyValue(value: string): Promise<void> {
    try {
      await pasteboard.getSystemPasteboard().setData(pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, value));
      uiToast(this.getUIContext(), harmonyV12String(getContext(this), 'task_detail_copied'));
    } catch {
      uiToast(this.getUIContext(), harmonyV12String(getContext(this), 'v142_share_copy_failed'));
    }
  }

  @Builder
  private field(label: string, value: string, path: boolean = false, raw: string = '') {
    Row({ space: UI_SPACE_INLINE }) {
      Text(label).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary')).constraintSize({ maxWidth: '40%' })
      Column({ space: UI_SPACE_INLINE }) {
        Text(value).fontSize(UI_FONT_BODY).fontColor($r('app.color.text_primary')).textAlign(TextAlign.End)
          .maxLines(path ? 1 : 3).textOverflow({ overflow: TextOverflow.Ellipsis }).ellipsisMode(path ? EllipsisMode.CENTER : EllipsisMode.END)
        if (raw) {
          Text(raw).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary')).textAlign(TextAlign.End)
        }
      }.layoutWeight(1).alignItems(HorizontalAlign.End)
    }.width('100%').constraintSize({ minHeight: 44 }).padding({ top: UI_SPACE_INLINE, bottom: UI_SPACE_INLINE })
      .onClick(() => { void this.copyValue(raw || value); })
  }

  @Builder
  private longContent(key: string, value: string) {
    UiListGroup({ heading: this.copy(key), outlined: true }) {
      Column({ space: UI_SPACE_INLINE }) {
        Text(value).fontSize(UI_FONT_BODY).fontColor($r('app.color.text_primary')).copyOption(CopyOptions.LocalDevice)
          .maxLines(this.expandedText.includes(key) ? undefined : 4).textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
        if (value.trim().length > 120 || value.trim().split('\n').length > 4) {
          Button(this.expandedText.includes(key) ? $r('app.string.companion_collapse_channels') : $r('app.string.companion_expand_channels'))
            .buttonStyle(ButtonStyleMode.TEXTUAL).onClick(() => {
              this.expandedText = this.expandedText.includes(key) ? this.expandedText.filter((v: string) => v !== key) : this.expandedText.concat([key]);
            })
        }
      }.padding(UI_SPACE_PAGE).width('100%').alignItems(HorizontalAlign.Start)
    }
  }

  @Builder
  private scheduleInfo() {
    UiCard({ outlined: true }) {
      this.field(this.copy('next_run'), this.date(this.view().detail?.nextFireAt ?? 0))
      this.field(this.copy('timing'), this.timing(), false, this.view().detail?.manual ? '' : this.view().detail?.cronExpr ?? '')
      if ((this.view().detail?.expireAt ?? 0) > 0) {
        this.field(this.copy('expires'), this.date(this.view().detail?.expireAt ?? 0))
      }
      if (showsExpiredScheduleRetention(this.view().detail!.raw)) {
        Text($r('app.string.v166_automation_expired_retention')).fontSize(UI_FONT_SECONDARY)
          .fontColor($r('app.color.text_secondary')).width('100%')
      }
    }
    UiCard({ outlined: true }) {
      this.field(this.copy('engine'), [this.view().detail?.agentKind ?? '', this.view().detail?.model ?? ''].filter((text: string): boolean => text.length > 0).join(' · '))
      if (this.view().detail?.workingDir) { this.field(this.copy('folder'), this.view().detail?.workingDir ?? '', true) }
    }
    UiCard({ outlined: true, inset: 0 }) {
      if (this.view().detail?.targetSessionId) {
        UiListRow({ label: this.copy('bound_task'), showChevron: true,
          onRowClick: (): void => this.onOpenTask(this.store.selectedDevice, this.store.detail?.targetSessionId ?? '') })
      }
      if (this.view().detail?.status === 'active' || this.view().detail?.status === 'paused') {
        UiListRow({ label: $r('app.string.v160_plugin_enable'), switchValue: this.view().detail?.status === 'active',
          rowEnabled: this.actionable() && !this.view().detailLoading,
          onRowClick: () => { void this.change(this.store.selectedDevice, this.store.selectedId, this.store.detail?.status === 'active' ? 'pause' : 'resume'); } })
      }
      if (!this.view().detail?.projectManaged) {
        UiListRow({ label: this.copy('edit'), rowEnabled: this.actionable() && !this.view().detailLoading,
          onRowClick: () => { void this.edit(); } })
      }
    }
    if (this.view().detail?.prompt) {
      this.longContent(this.view().detail?.executionMode === 'script' ? 'script_task' : 'prompt', this.view().detail?.prompt ?? '')
    }
    if (this.view().detail?.hook) { this.longContent('precheck', this.view().detail?.hook ?? '') }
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
  private date(value: number): string { return value > 0 ? localDateLabel(value, true) : this.copy('not_scheduled'); }
  private intervalText(intervalMs: number): string {
    const duration = intervalDuration(intervalMs);
    return this.copy('every').replace('{duration}', this.copy('every_' + duration.unit).replace('{n}', String(duration.count)));
  }
  private timing(): string {
    const schedule = this.view().detail;
    if (schedule === null) return '';
    const cadence = createInitialAutomationFormState(schedule.raw).cadence;
    const timing = schedule.manual ? this.copy(schedule.webhook ? 'webhook' : 'manual')
      : !schedule.recurring ? this.copy('once')
      : schedule.intervalMs > 0 ? this.intervalText(schedule.intervalMs)
      : schedule.cronExpr && (cadence.preset === 'daily' || cadence.preset === 'weekdays')
        ? this.copy(cadence.preset) + ' ' + cadence.clock : this.copy(schedule.cronExpr ? 'custom' : 'recurring');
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
    if (run.failureKind === 'precheck') {
      const details = [this.copy('precheck_failed')];
      if (run.checkScript) details.push(run.checkScript);
      if (run.checkCode && !run.diagnosis) details.push(run.checkCode);
      if (!run.diagnosis && run.checkFailures > 1) details.push(this.copy('check_streak').replace('{n}', String(run.checkFailures)));
      if (details.length > 1) return details.join(' · ');
    }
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
        if (!row.online) { Text(this.copy('offline')).fontSize(uiFontSize(13)).fontColor($r('app.color.text_secondary')).width('100%') }
        else if (row.error) {
          this.readError(this.copy(row.error), (): void => { void this.store.loadComputer(row.device); })
        } else if (row.loading) { Text(this.copy('loading')).fontSize(uiFontSize(13)).fontColor($r('app.color.text_secondary')).width('100%') }
      }.width('100%').padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE, top: 16, bottom: 8 })
    } else if (row.kind === 'schedule') {
      Row() {
        Column() {
          UiListRow({ label: row.title, value: row.status === 'active' || row.status === 'paused' ? undefined : this.copy(row.status), detail: this.copy('next_run') + ' · ' + this.date(row.nextFireAt),
            onRowClick: (): void => { this.expandedText = []; this.store.openDetail(row.device, row.schedule); } })
        }.layoutWeight(1)
        if (row.status === 'active' || row.status === 'paused') {
          Toggle({ type: ToggleType.Switch, isOn: row.status === 'active' }).enabled(row.online && !row.busy)
            .onChange((on: boolean): void => { if (on !== (row.status === 'active')) void this.change(row.device, row.schedule, on ? 'resume' : 'pause'); })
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
          UiCard({ outlined: true }) {
            Text(this.name()).fontSize(UI_FONT_TITLE_S).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary'))
            Row({ space: UI_SPACE_INLINE }) {
              Text(this.deviceName()).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary')).layoutWeight(1)
              if (this.view().detail) {
                Circle().width(UI_SPACE_INLINE).height(UI_SPACE_INLINE)
                  .fill(this.view().detail?.status === 'active' ? $r('app.color.success') : $r('app.color.text_secondary'))
                Text(this.copy(this.view().detail?.status ?? '')).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_primary'))
              }
            }.width('100%').margin({ top: UI_SPACE_INLINE })
          }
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
            this.scheduleInfo()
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
      }, (run: AutomationRun) => JSON.stringify([this.online(this.view().selectedDevice), this.view().selectedDevice, run.unread, run.sessionId, run.firedAt, run.id, run.status, run.errorMsg, run.resultText,
        run.checkScript, run.checkCode, run.checkFailures, run.diagnosis, run.missingPlugin, run.failureKind]))
      ListItem() {
        Column() {
          if (this.view().runsLoading) { Text(this.copy('loading')).fontSize(uiFontSize(13)).fontColor($r('app.color.text_secondary')) }
          else if (!this.view().runs.length && !this.view().runsError) { Text(this.copy('no_runs')).fontSize(uiFontSize(13)).fontColor($r('app.color.text_secondary')) }
          if (this.view().hasMore) {
            UiActionButton({ label: this.copy('more'), actionEnabled: !this.view().runsLoading, onAction: (): void => { void this.store.loadRuns(true); } })
          } else if (this.view().runs.length >= AUTOMATION_MAX_RUNS) {
            Text($r('app.string.v166_automation_runs_capped', String(this.view().runs.length)))
              .fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
          }
        }.width('100%')
      }
      if (this.view().detail) {
        ListItem() {
          UiCard({ outlined: true, inset: 0 }) {
            UiListRow({ label: this.copy('delete'), destructive: true, rowEnabled: this.actionable() && !this.view().detailLoading,
              onRowClick: () => { void this.change(this.store.selectedDevice, this.store.selectedId, 'delete'); } })
          }
        }
      }
    }.width('100%').layoutWeight(1).padding(UI_SPACE_PAGE)
  }
  build() {
    Column() {
      Row({ space: 8 }) {
        UiIconButton({ glyph: $r('sys.symbol.chevron_left'), label: this.copy('back'), onAction: (): void => {
          if (this.editing) { void this.closeForm(); return; }
          if (this.store.selectedId) this.store.closeDetail(); else this.onClose();
        } })
        Text(this.editing ? this.copy(this.editSchedule ? 'edit' : 'create') : this.view().selectedId ? this.name() : this.copy('plans')).fontSize(UI_FONT_TITLE_S).fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary')).layoutWeight(1).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        if (!this.editing && !this.view().selectedId) {
          UiIconButton({ glyph: $r('sys.symbol.plus'), label: this.copy('create'),
            actionEnabled: this.view().computers.some((row: AutomationComputer): boolean => row.online),
            onAction: (): void => { this.editSchedule = null; this.editing = true; } })
        } else if (!this.editing && this.view().detail) {
          Button(this.copy('run-now')).buttonStyle(ButtonStyleMode.TEXTUAL).enabled(this.actionable() && !this.view().detailLoading)
            .onClick(() => { void this.change(this.store.selectedDevice, this.store.selectedId, 'run-now'); })
        }
      }.width('100%').constraintSize({ minHeight: 56 }).padding({ left: 4, right: UI_SPACE_PAGE })
      if (this.editing) {
        AutomationFormPanel({ computers: this.view().computers.filter((row: AutomationComputer): boolean => row.online),
          original: this.editSchedule, initialDevice: this.store.selectedDevice || this.computerFilter,
          saving: $saving, registerDirty: (check: (() => boolean) | undefined): void => { this.formDirty = check; },
          saved: (device: string): void => {
            this.saving = false; this.editing = false; void this.store.loadComputer(device, true);
            if (this.store.selectedId) void this.store.loadDetail(true);
          } })
      } else if (this.view().selectedId) { this.detailView() }
      else {
        Row({ space: UI_SPACE_INLINE }) {
          Select(this.deviceOptions()).value(this.computerFilter ? this.view().computers.find((row: AutomationComputer): boolean => row.id === this.computerFilter)?.name ?? this.copy('all_computers') : this.copy('all_computers'))
            .onSelect((index: number): void => { this.computerFilter = index === 0 ? '' : this.store.computers[index - 1].id; this.rebuildDirectory(); }).constraintSize({ maxWidth: '55%' })
          Select(this.statusOptions()).value(this.copy(this.statusFilter || 'all_states'))
            .onSelect((index: number): void => { this.statusFilter = ['', 'active', 'paused', 'expired'][index]; this.rebuildDirectory(); })
        }.width('100%').padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE })
        if (!this.view().computers.length) { UiEmptyState({ heading: this.copy('no_computers'), message: this.copy('no_computers_detail') }) }
        List() {
          LazyForEach(this.data, (row: AutomationDirectoryRow) => {
            ListItem() {
              UiListGroup({ heading: row.title, outlined: true }) {
                if (!row.online || row.loading || row.error) { this.directoryRow(row) }
                if (row.children.length) {
                  List() {
                    ForEach(row.children, (child: AutomationDirectoryRow) => {
                      if (child.kind === 'schedule') {
                        ListItem() { this.directoryRow(child) }.swipeAction({ end: { builder: () => { this.swipe(child) } } })
                      } else {
                        ListItem() { this.directoryRow(child) }
                      }
                    }, (child: AutomationDirectoryRow): string => child.key)
                  }.width('100%').enableScrollInteraction(false)
                }
              }
            }
          }, (row: AutomationDirectoryRow) => row.key)
        }.width('100%').layoutWeight(1).cachedCount(4).padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE })
      }
    }.width('100%').height('100%').backgroundColor($r('app.color.bg_page'))
  }
}
