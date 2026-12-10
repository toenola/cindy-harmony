import { AppServices } from '../../core/AppServices';
import { ComposerModelOption, parseModelVisibilityOverrides, parseProviderModelOptions, reconcileModelEffort } from '../../core/ComposerCatalog';
import { DlInvokeOptions } from '../../core/device-link/DlClient';
import { CompanionModelGroup, ProfilePanel, ProfileValues } from '../../core/tasks/CompanionProfile';
import { recordOrEmpty, readStr } from '../../core/tasks/TaskModels';
import { unwrapInvokeResult } from '../../core/tasks/TaskStore';
import { UiListRow } from '../common/UiList';
import { ModelPickerListRow } from '../ModelPickerListRow';
import { PluginEngine, PluginEngineModel } from '../../core/plugin-engines/PluginEngines';

@Component
export struct CompanionSettingsModels {
  @Prop deviceId: string = '';
  @Prop panel: ProfilePanel = new ProfilePanel();
  @Prop values: ProfileValues = {};
  @Prop blocked: boolean = false;
  @State private index: number = -1;
  @State private rows: ComposerModelOption[] = [];
  @State private loading: boolean = false;
  @State private failed: boolean = false;
  private generation: number = 0;
  onChange: (values: ProfileValues) => void = () => {};

  aboutToDisappear(): void { this.generation++; }
  private chain(): Record<string, Object>[] {
    try {
      const rows = JSON.parse(readStr(this.values, 'modelChain')) as Object;
      if (!Array.isArray(rows) || rows.length > 5) return [];
      return (rows as Object[]).map((value: Object): Record<string, Object> => recordOrEmpty(value));
    } catch (_) { return []; }
  }
  private following(): boolean { return this.values['followsDefault'] === true; }
  private change(follow: boolean, routes?: Record<string, Object>[]): void {
    const next: ProfileValues = {};
    for (const key of Object.keys(this.values)) next[key] = this.values[key];
    next['followsDefault'] = follow;
    if (routes !== undefined) next['modelChain'] = JSON.stringify(routes);
    this.onChange(next);
  }
  private async pick(index: number): Promise<void> {
    if (this.blocked || !this.panel.acceptsModelSelection || this.loading) return;
    this.index = index;
    const generation = ++this.generation;
    this.loading = true; this.failed = false;
    const app = AppServices.instance, epoch = app.auth.sessionEpoch, device = this.deviceId;
    const current = (): boolean => generation === this.generation && epoch === app.auth.sessionEpoch && device === this.deviceId;
    try {
      await app.openLink(device);
      if (!current()) return;
      const options = new DlInvokeOptions(); options.channel = 'maker:provider:list';
      options.preSend = (): void => { if (!current()) throw new Error('Companion selection changed'); };
      const raw = unwrapInvokeResult(await app.client.invoke(device, options));
      const rows: ComposerModelOption[] = [];
      const visibility = parseModelVisibilityOverrides(raw);
      for (const agent of ['claude-code', 'codex', 'pi']) rows.push(...parseProviderModelOptions(raw, agent, visibility, undefined));
      if (!current()) return;
      const engines = await app.pluginEngines.load(device);
      for (const engine of engines) {
        if (engine.availability === 'unavailable') continue;
        for (const model of engine.models) {
          const row = new ComposerModelOption(); row.id = model.id; row.label = model.label; row.efforts = model.efforts;
          row.providerId = engine.providerId; row.providerName = engine.name; row.pickerHarness = 'acp'; rows.push(row);
        }
      }
      if (current()) this.rows = rows;
    } catch (_) { if (current()) this.failed = true; }
    finally { if (current()) this.loading = false; }
  }
  private select(route: Record<string, Object>): void {
    const chain = this.chain();
    if (this.index < 0 || this.index > chain.length || this.index >= 5 || this.blocked) return;
    if (chain.some((existing: Record<string, Object>, index: number): boolean => index !== this.index
      && ['harness', 'model', 'providerId', 'agentDeviceId', 'modelGroup'].every((key: string): boolean => existing[key] === route[key]))) return;
    chain[this.index] = route; this.change(false, chain); this.index = -1;
  }
  private selectModel(row: ComposerModelOption): void {
    const previous = this.chain()[this.index];
    const route: Record<string, Object> = {};
    route['harness'] = row.pickerHarness === 'claude-code' ? 'claude' : row.pickerHarness;
    route['model'] = row.id; route['providerId'] = row.providerId;
    route['effort'] = reconcileModelEffort(row, readStr(previous, 'effort'));
    route['fastMode'] = row.supportsFastMode && previous?.['fastMode'] === true;
    this.select(route);
  }
  private selectGroup(group: CompanionModelGroup): void {
    const fallback = group.fallback;
    if (fallback === undefined) return;
    const route: Record<string, Object> = {};
    route['harness'] = fallback.agentKind === 'cc' ? 'claude' : fallback.agentKind;
    route['model'] = fallback.model;
    route['providerId'] = fallback.agentDeviceId ? 'model-route:' + JSON.stringify([fallback.agentDeviceId, fallback.providerId]) : fallback.providerId;
    if (fallback.agentDeviceId) route['agentDeviceId'] = fallback.agentDeviceId;
    route['effort'] = group.effort; route['fastMode'] = false; route['modelGroup'] = group.id;
    this.select(route);
  }
  private routeTitle(row: Record<string, Object>): string {
    return this.panel.modelGroups.find((group: CompanionModelGroup): boolean => group.id === row['modelGroup'])?.name || readStr(row, 'model');
  }
  build() {
    Column() {
      if (this.index < 0) {
        Row() {
          Text($r('app.string.v138_follow_model')).fontColor($r('app.color.text_primary')).layoutWeight(1)
          Toggle({ type: ToggleType.Switch, isOn: this.following() }).enabled(!this.blocked)
            .onChange((value: boolean) => { if (value !== this.following()) this.change(value); })
        }.width('100%').padding(12)
        ForEach(this.chain(), (item: Record<string, Object>, index: number) => {
          UiListRow({ label: this.routeTitle(item), detail: readStr(item, 'effort') || undefined, showChevron: true,
            rowEnabled: !this.blocked && !this.following() && this.panel.acceptsModelSelection, onRowClick: () => { void this.pick(index); } })
          if (index > 0 && !this.following()) {
            UiListRow({ label: $r('app.string.companion_settings_remove_model'), destructive: true, rowEnabled: !this.blocked && this.panel.acceptsModelSelection,
              onRowClick: () => { const routes = this.chain(); routes.splice(index, 1); this.change(false, routes); } })
          }
        }, (item: Record<string, Object>, index: number) => String(index) + ':' + JSON.stringify(item))
        if (!this.following() && this.chain().length < 5 && this.panel.acceptsModelSelection) {
          UiListRow({ label: this.chain().length === 0 ? $r('app.string.companion_settings_pick_model') : $r('app.string.companion_settings_add_model'),
            showChevron: true, rowEnabled: !this.blocked, onRowClick: () => { void this.pick(this.chain().length); } })
        }
        if (!this.panel.acceptsModelSelection) Text($r('app.string.companion_settings_upgrade')).fontColor($r('app.color.text_secondary')).padding(12)
      } else {
        UiListRow({ label: $r('app.string.companion_settings_back'), onRowClick: () => {
          this.generation++; this.index = -1; this.loading = false;
        } })
        if (this.loading) LoadingProgress().width(24).height(24)
        if (this.failed) UiListRow({ label: $r('app.string.v138_load_failed'), value: $r('app.string.v138_workers_retry'),
          rowEnabled: !this.blocked, onRowClick: () => { void this.pick(this.index); } })
        ForEach(this.panel.modelGroups, (group: CompanionModelGroup) => {
          UiListRow({ label: group.name, detail: group.note || undefined, rowEnabled: !this.blocked && group.fallback !== undefined,
            onRowClick: () => this.selectGroup(group) })
        }, (group: CompanionModelGroup) => group.id)
        ForEach(this.rows, (item: ComposerModelOption) => {
          ModelPickerListRow({ modelName: item.label, providerName: item.providerName, harness: item.pickerHarness, showConfigure: false,
            available: !this.loading && !this.blocked && !item.suspended && item.availability !== 'requires_payment', onPick: () => this.selectModel(item) })
        }, (item: ComposerModelOption) => JSON.stringify([item.pickerHarness, item.providerId, item.id]))
      }
    }.width('100%')
  }
}
