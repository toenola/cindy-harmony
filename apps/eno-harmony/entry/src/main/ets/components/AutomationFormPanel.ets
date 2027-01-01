import { PluginSpeedPicker } from './PluginSpeedPicker';
import { convergeFastMode } from '../core/messages/portable/taskPresentation';
import { AppServices } from '../core/AppServices';
import { harmonyV12String } from '../core/HarmonyStrings';
import { automationWritePayload } from '../core/scheduler/AutomationWriteStore';
import { readTaskDetail } from '../core/tasks/TaskDetails';
import { readStr } from '../core/tasks/TaskModels';
import { AutomationComputer, AutomationSchedule } from '../core/scheduler/AutomationReadStore';
import { ALL_INTERVAL_OPTION_MINUTES, buildValidatedAutomationWriteInput, createInitialAutomationFormState,
  FormRequest, FormState, isAutomationFormDirty } from '../core/scheduler/automationPortable';
import { ComposerModelOption, parseModelVisibilityOverrides, parseProviderModelOptions } from '../core/ComposerCatalog';
import { RemoteAgentDevice, remoteAgentLocationSupported, remoteAgentModelOptions, selectRemoteAgentDevices } from '../core/tasks/RemoteAgentCatalogs';
import { PluginEngine, pluginPickerModels } from '../core/plugin-engines/PluginEngines';
import { PluginPickerPeer } from '../core/plugin-engines/PluginEngineStore';
import { UiActionButton } from './common/UiActions';
import { uiFontSize, UI_SPACE_PAGE } from './UiKit';

const PRESETS: string[] = ['daily', 'weekdays', 'interval', 'manual', 'custom'];
const ZONES: string[] = ['Asia/Shanghai', 'Asia/Hong_Kong', 'Asia/Taipei', 'Asia/Tokyo', 'Asia/Seoul',
  'Asia/Singapore', 'UTC', 'Europe/London', 'Europe/Berlin', 'America/New_York', 'America/Los_Angeles'];

@Component
export struct AutomationFormPanel {
  @Prop computers: AutomationComputer[] = [];
  original: AutomationSchedule | null = null;
  initialDevice: string = '';
  @Link saving: boolean;
  saved: (device: string) => void = () => {};
  registerDirty: (check: (() => boolean) | undefined) => void = () => {};
  @State private device: string = '';
  @State private errorText: string = '';
  @State private preset: string = '';
  @State private workspace: string = '';
  @State private speed: boolean | string = false;
  @State private modelName: string = '';
  @State private models: ComposerModelOption[] = [];
  private form: FormState = createInitialAutomationFormState();
  private touched: boolean = false;
  private generation: number = 0;
  private off: () => void = () => {};
  private peers: RemoteAgentDevice[] = [];
  private catalog: Object | undefined = undefined;
  private engines: PluginEngine[] = [];

  private copy(key: string): string {
    return harmonyV12String(this.getUIContext().getHostContext(), 'v142_automation_' + key);
  }
  aboutToAppear(): void {
    this.form = createInitialAutomationFormState(this.original?.raw);
    const initial = this.original ? createInitialAutomationFormState(this.original.raw) : null;
    this.touched = false;
    this.registerDirty((): boolean => isAutomationFormDirty(initial, this.form.draft, this.form.cadence, this.touched));
    this.preset = this.form.cadence.preset;
    this.workspace = readStr(this.form.draft, 'workspaceKind');
    this.modelName = readStr(this.form.draft, 'model');
    this.speed = this.form.draft['fastMode'] === 'ultrafast' ? 'ultrafast' : this.form.draft['fastMode'] === true;
    this.device = this.original || this.computers.some((row: AutomationComputer): boolean => row.id === this.initialDevice)
      ? this.initialDevice : this.computers[0]?.id ?? '';
    this.off = AppServices.instance.remoteAgentCatalogs.onChanged((): void => this.collect());
    void this.loadModels();
  }
  aboutToDisappear(): void { this.generation++; this.off(); this.registerDirty(undefined); }

  private collect(): void {
    const choices: ComposerModelOption[] = [];
    const remote = AppServices.instance.remoteAgentCatalogs.catalogs(this.peers);
    for (const agent of ['claude-code', 'codex', 'pi']) {
      const rows = parseProviderModelOptions(this.catalog, agent, parseModelVisibilityOverrides(this.catalog), undefined)
        .concat(remoteAgentModelOptions(remote, agent, undefined, null));
      for (const row of rows) {
        if (row.suspended || row.availability !== 'available') continue;
        row.pickerHarness = agent; choices.push(row);
      }
    }
    for (const engine of this.engines) {
      if (engine.hidden || engine.availability !== 'available') continue;
      for (const model of pluginPickerModels(engine, '')) {
        const choice = new ComposerModelOption();
        choice.pickerHarness = 'acp'; choice.providerId = engine.providerId; choice.providerName = engine.name;
        choice.pluginSpeeds = model.speeds;
        choice.id = model.id; choice.label = model.label; choice.agentDeviceName = engine.deviceName;
        choice.agentDeviceId = engine.deviceId === this.device ? '' : engine.deviceId;
        choices.push(choice);
      }
    }
    this.models = choices;
    this.syncSpeed();
  }
  private async loadModels(): Promise<void> {
    const app = AppServices.instance, epoch = ++this.generation, scope = app.moduleScope;
    const current = (): boolean => epoch === this.generation && scope === app.moduleScope;
    this.models = []; this.catalog = undefined; this.peers = []; this.engines = [];
    if (this.form.draft['executionMode'] === 'script' || !this.device) return;
    const peers = this.computers.map((row: AutomationComputer): PluginPickerPeer => {
      const peer = new PluginPickerPeer(); peer.id = row.id; peer.name = row.name; peer.online = row.online; return peer;
    });
    void app.pluginEngines.loadPicker(this.device, peers, current, (rows: PluginEngine[]): void => {
      if (current()) { this.engines = rows; this.collect(); }
    });
    try {
      const request: Record<string, Object> = { 'capabilities': ['provider-logo-kinds-v2'] };
      const payload = await app.invokeOwnedModule(this.device, 'maker:provider:list', [request], undefined, current);
      if (!current()) return;
      this.catalog = payload;
      if (remoteAgentLocationSupported(payload)) {
        this.peers = selectRemoteAgentDevices(app.tasks.deviceList, this.device,
          [readStr(this.form.draft, 'modelAgentDeviceId')], this.copy('computer'));
        app.remoteAgentCatalogs.refresh(this.peers);
      }
      this.collect();
    } catch (err) { if (current()) this.errorText = (err as Error).message; }
  }
  private pluginModel(): ComposerModelOption | undefined {
    const draft = this.form.draft;
    return this.models.find((row: ComposerModelOption): boolean => row.pickerHarness === 'acp' && row.id === draft['model']
      && row.providerId === draft['providerId'] && row.agentDeviceId === readStr(draft, 'modelAgentDeviceId'));
  }

  private syncSpeed(): void {
    const model = this.pluginModel();
    if (!model) return;
    this.speed = convergeFastMode(model.pluginSpeeds, this.speed);
    this.form.draft['fastMode'] = this.speed;
  }

  private pluginSpeeds(): string[] {
    return this.pluginModel()?.pluginSpeeds ?? [];
  }

  private choose(row?: ComposerModelOption): void {
    const draft = this.form.draft;
    this.modelName = row ? this.modelLabel(row) : '';
    draft['agentKind'] = row?.pickerHarness ?? (draft['agentKind'] === 'acp' ? 'claude-code' : draft['agentKind']);
    draft['model'] = row?.id ?? ''; draft['providerId'] = row?.providerId ?? '';
    this.speed = convergeFastMode(row?.pluginSpeeds ?? [], false);
    draft['effort'] = ''; draft['fastMode'] = this.speed;
    if (row?.agentDeviceId || draft['modelAgentDeviceId'] !== undefined) draft['modelAgentDeviceId'] = row?.agentDeviceId ?? '';
    const patch: Record<string, Object | undefined> = draft;
    patch['modelGroup'] = undefined;
    patch['modelAgentKind'] = row && (row.agentDeviceId || draft['targetSessionId'] || draft['modelAgentKind']) ? row.pickerHarness : undefined;
  }
  private modelLabel(row: ComposerModelOption): string {
    return [row.agentDeviceName, row.providerName, row.pickerHarness, row.label || row.id].filter((v: string): boolean => !!v).join(' · ');
  }
  private async save(): Promise<void> {
    if (this.saving) return;
    this.syncSpeed();
    const input: FormRequest = { draft: this.form.draft, cadence: this.form.cadence,
      cadenceTouched: this.touched, invalidClockMessage: this.copy('clock_error'), initialSchedule: this.original?.raw };
    const result = buildValidatedAutomationWriteInput(input);
    if (!result.ok) { this.errorText = result.message; return; }
    this.saving = true; this.errorText = '';
    const app = AppServices.instance, epoch = this.generation, scope = app.moduleScope, device = this.device;
    const current = (): boolean => epoch === this.generation && scope === app.moduleScope;
    try {
      const id = this.original?.id;
      const payload = await automationWritePayload(result.payload,
        (agent: string, timeoutMs: number, active: () => boolean): Promise<Object | undefined> =>
          readTaskDetail(device, 'maker:get-capabilities', [agent], active, timeoutMs, false), current);
      if (!current()) return;
      await app.invokeOwnedModule(device, id ? 'maker:schedule:update' : 'maker:schedule:create',
        id ? [id, payload] : [payload], undefined, current);
      if (current()) this.saved(device);
    } catch (err) { if (current()) this.errorText = (err as Error).message || this.copy('write_error'); }
    finally { if (epoch === this.generation) this.saving = false; }
  }
  private options(values: string[]): SelectOption[] {
    return values.map((value: string): SelectOption => { const option: SelectOption = { value: value }; return option; });
  }
  private zones(): string[] {
    const tz = readStr(this.form.draft, 'timezone');
    return tz && !ZONES.includes(tz) ? ZONES.concat([tz]) : ZONES;
  }
  private intervals(): string[] {
    const values = ALL_INTERVAL_OPTION_MINUTES.slice(), current = Number(this.form.cadence.intervalMinutes);
    if (current > 0 && !values.includes(current)) values.push(current);
    return values.sort((a: number, b: number): number => a - b).map((v: number): string => v + ' min');
  }
  @Builder
  private titleLine(key: string) {
    Text(this.copy(key)).fontSize(uiFontSize(14)).fontColor($r('app.color.text_secondary'))
  }
  @Builder
  private flag(field: string, key: string) {
    Row() {
      this.titleLine(key)
      Blank()
      Toggle({ type: ToggleType.Switch, isOn: this.form.draft[field] === true })
        .onChange((on: boolean): void => { if (on !== (this.form.draft[field] === true)) this.form.draft[field] = on; })
    }.width('100%')
  }
  build() {
    Scroll() {
      Column({ space: 12 }) {
        this.titleLine('computer')
        Select(this.options(this.computers.map((row: AutomationComputer): string => row.name)))
          .value(this.computers.find((row: AutomationComputer): boolean => row.id === this.device)?.name ?? this.copy('offline'))
          .enabled(!this.original).onSelect((index: number): void => {
            if (this.device === this.computers[index].id) return;
            this.device = this.computers[index].id; this.choose(); this.errorText = ''; void this.loadModels();
          })
        TextInput({ text: readStr(this.form.draft, 'name'), placeholder: this.copy('name') }).maxLength(120)
          .onChange((value: string): void => { this.form.draft['name'] = value; })
        TextArea({ text: readStr(this.form.draft, 'prompt'), placeholder: this.copy('prompt') }).constraintSize({ minHeight: 100 })
          .onChange((value: string): void => { this.form.draft['prompt'] = value; })
        this.titleLine('timing')
        Select(this.options(PRESETS.map((key: string): string => this.copy(key)))).value(this.copy(this.preset))
          .onSelect((i: number): void => {
            if (this.preset === PRESETS[i]) return;
            this.preset = PRESETS[i]; this.form.cadence.preset = this.preset; this.touched = true;
            if (this.preset === 'interval' && !this.form.cadence.intervalMinutes) this.form.cadence.intervalMinutes = '15';
          })
        if (this.preset === 'daily' || this.preset === 'weekdays') {
          TextInput({ text: this.form.cadence.clock, placeholder: '09:00' })
            .onChange((value: string): void => { if (this.form.cadence.clock !== value) { this.form.cadence.clock = value; this.touched = true; } })
        } else if (this.preset === 'custom') {
          TextInput({ text: this.form.cadence.cronExpr, placeholder: '0 9 * * *' })
            .onChange((value: string): void => { if (this.form.cadence.cronExpr !== value) { this.form.cadence.cronExpr = value; this.touched = true; } })
        } else if (this.preset === 'interval') {
          Select(this.options(this.intervals())).value((this.form.cadence.intervalMinutes || '15') + ' min')
            .onSelect((i: number): void => {
              const value = this.intervals()[i].split(' ')[0];
              if (value === (this.form.cadence.intervalMinutes || '15')) return;
              this.form.cadence.intervalMinutes = value;
              this.touched = true;
            })
        }
        if (this.preset !== 'interval' && this.preset !== 'manual') {
          this.titleLine('timezone')
          Select(this.options(this.zones())).value(readStr(this.form.draft, 'timezone'))
            .onSelect((i: number): void => {
              const value = this.zones()[i];
              if (value !== this.form.draft['timezone']) this.form.draft['timezone'] = value;
            })
        }
        Select(this.options([this.copy('dialogue'), this.copy('project')])).value(this.copy(this.workspace))
          .onSelect((i: number): void => {
            const value = i ? 'project' : 'dialogue';
            if (value === this.workspace) return;
            this.workspace = value;
            this.form.draft['workspaceKind'] = value;
          })
        if (this.workspace === 'project') {
          TextInput({ text: readStr(this.form.draft, 'workingDir'), placeholder: this.copy('folder') })
            .onChange((value: string): void => { this.form.draft['workingDir'] = value; })
        }
        if (this.form.draft['executionMode'] !== 'script') {
          this.titleLine('engine')
          Select(this.options([this.copy('default_model')].concat(this.models.map((row: ComposerModelOption): string => this.modelLabel(row)))))
            .value(this.modelName || this.copy('default_model')).onSelect((i: number): void => {
              const row = i === 0 ? undefined : this.models[i - 1];
              const draft = this.form.draft;
              if (!row && !this.modelName) return;
              if (row && row.id === draft['model'] && row.pickerHarness === (draft['modelAgentKind'] || draft['agentKind']) &&
                (row.providerId ?? '') === readStr(draft, 'providerId') &&
                (row.agentDeviceId ?? '') === readStr(draft, 'modelAgentDeviceId')) return;
              this.choose(row);
            })
          if (this.pluginSpeeds().length) {
            PluginSpeedPicker({ speeds: this.pluginSpeeds(), value: this.speed, actionEnabled: !this.saving,
              onPick: (speed: boolean | string): void => { this.speed = speed; this.form.draft['fastMode'] = speed; } })
          }
        }
        this.flag('persistentSession', 'persistent')
        this.flag('silentWhenIdle', 'silent')
        if (this.errorText) { Text(this.errorText).fontColor($r('app.color.danger')) }
        UiActionButton({ label: this.copy('save'), actionEnabled: !this.saving &&
          this.computers.some((row: AutomationComputer): boolean => row.id === this.device),
          onAction: (): void => { void this.save(); } })
      }.width('100%').alignItems(HorizontalAlign.Start).padding(UI_SPACE_PAGE).enabled(!this.saving)
    }.width('100%').layoutWeight(1)
  }
}
