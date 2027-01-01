import { describe, expect, it } from '@ohos/hypium';
import { ComposerModelGroup, ComposerModelOption } from '../main/ets/core/ComposerCatalog';
import { ModelQuotaPresentation } from '../main/ets/core/messages/ModelQuotaPool';
import { WorkRhythmBeat, WorkRhythmCounts } from '../main/ets/core/messages/WorkRhythmPresentation';
import { WORK_RHYTHM_BEAT_GAP, WorkRhythmCountView, WORK_RHYTHM_CLUSTER_GAP, decodeWorkRhythm, encodeWorkRhythm, workRhythmBeatHeight,
  workRhythmCountViews } from '../main/ets/core/messages/WorkRhythmEncoding';
import { ComposerPillChoice, composerPillChoices, pillSpeedFromRow, rowSpeedFromPill } from '../main/ets/core/model-routing/ComposerPillChoices';
import { PickerPillPresentation, pickerComputerSources, pickerSourceKey } from '../main/ets/core/model-routing/ModelPickerPresentation';
import { modelQuotaBarLayout, modelQuotaLevel } from '../main/ets/core/model-routing/ModelQuotaBarLayout';
import { MODEL_SOURCE_ALL, MODEL_SOURCE_FAVORITES, MODEL_SOURCE_SMART, ModelSourceRailLabels, ModelSourceTile, filterGroupsBySource,
  filterPluginsBySource, modelSourceTiles, pluginSourceKey, sourceShowsRoutes } from '../main/ets/core/model-routing/ModelSourceRail';
import { GEMINI_ENGINE_ICON, PluginEngine, normalizePluginEngines, remotePluginRows } from '../main/ets/core/plugin-engines/PluginEngines';
import { OrcaWorkerModelChoice } from '../main/ets/core/tasks/OrcaWorkerCreation';
import { ORCA_PERMISSION_DEFAULT, orcaWorkerCatalogDefault, orcaWorkerChoiceFromOption, orcaWorkerErrorString,
  orcaWorkerHostModelOptions, orcaWorkerOptionAvailable, orcaWorkerOptionForChoice, orcaWorkerPermissionKeys, orcaWorkerRoleStarterTask,
  orcaWorkerSubmittable, parseOrcaWorkerPermissionDefault } from '../main/ets/core/tasks/OrcaWorkerFormPresentation';

function option(id: string, harness: string, providerId: string, agentDeviceId: string = ''): ComposerModelOption {
  const row = new ComposerModelOption();
  row.id = id;
  row.label = id;
  row.pickerHarness = harness;
  row.providerId = providerId;
  row.providerName = providerId;
  row.agentDeviceId = agentDeviceId;
  row.agentDeviceName = agentDeviceId ? 'Studio' : '';
  row.efforts = ['low', 'high'];
  row.defaultEffort = 'high';
  return row;
}

function group(key: string, rows: ComposerModelOption[]): ComposerModelGroup {
  const value = new ComposerModelGroup();
  value.key = key;
  value.name = key;
  value.options = rows;
  return value;
}

function quota(state: string, now: number | null, cycle: number | null): ModelQuotaPresentation {
  const value = new ModelQuotaPresentation();
  value.state = state;
  value.usableNowPct = now;
  value.cycleRemainingPct = cycle;
  return value;
}

function engine(providerId: string, deviceId: string): PluginEngine {
  const value = new PluginEngine();
  value.providerId = providerId;
  value.deviceId = deviceId;
  value.name = 'agy';
  value.availability = 'available';
  return value;
}

function labels(): ModelSourceRailLabels {
  const value = new ModelSourceRailLabels();
  value.all = 'All';
  value.favorites = 'Favorites';
  value.smart = 'Smart';
  return value;
}

export default function v143VisualsTests(): void {
  describe('v143Visuals', () => {
    it('encodes rhythm clusters and decodes them with cluster gaps, failures and capped heights', 0, () => {
      const encoded = encodeWorkRhythm([[new WorkRhythmBeat(1, false), new WorkRhythmBeat(2, false)],
        [new WorkRhythmBeat(3, true), new WorkRhythmBeat(4, false)]]);
      expect(encoded).assertEqual('12|3e4');
      const beats = decodeWorkRhythm(encoded);
      expect(beats.length).assertEqual(4);
      expect(beats[0].gapBefore).assertEqual(0);
      expect(beats[1].gapBefore).assertEqual(WORK_RHYTHM_BEAT_GAP);
      expect(beats[2].gapBefore).assertEqual(WORK_RHYTHM_CLUSTER_GAP);
      expect(beats[2].error).assertTrue();
      expect(beats[3].error).assertFalse();
      expect(workRhythmBeatHeight(1)).assertEqual(2);
      expect(workRhythmBeatHeight(4)).assertEqual(13);
      expect(decodeWorkRhythm('').length).assertEqual(0);
    });

    it('lists only nonzero rhythm categories and marks failures as errors', 0, () => {
      const counts = new WorkRhythmCounts();
      counts.looking = 3;
      counts.editing = 1;
      const views = workRhythmCountViews(counts, 2, ['T', 'L', 'A', 'E', 'F']);
      expect(views.map((view: WorkRhythmCountView): string => view.label).join(',')).assertEqual('L 3,E 1,F 2');
      expect(views[2].error).assertTrue();
      expect(views[2].level).assertEqual(3);
    });

    it('lays out the quota bar from the current, cycle and recovery layers', 0, () => {
      expect(modelQuotaBarLayout(quota('unavailable', 50, null), 32).visible).assertFalse();
      expect(modelQuotaBarLayout(quota('ready', null, null), 32).visible).assertFalse();
      const loading = modelQuotaBarLayout(quota('loading', null, null), 32);
      expect(loading.visible).assertTrue();
      expect(loading.nowWidth).assertEqual(0);
      const ready = modelQuotaBarLayout(quota('ready', 25, 75), 32);
      expect(ready.nowWidth).assertEqual(8);
      expect(ready.showCycle).assertTrue();
      expect(ready.cycleWidth).assertEqual(24);
      expect(ready.level).assertEqual('warn');
      expect(modelQuotaBarLayout(quota('ready', 50, 50.5), 32).showCycle).assertFalse();
      const throttled = quota('ready', 5, 80);
      throttled.shortThrottled = true;
      throttled.recoveryTargetPct = 40;
      const recovery = modelQuotaBarLayout(throttled, 40);
      expect(recovery.showRecovery).assertTrue();
      expect(recovery.recoveryWidth).assertEqual(16);
      expect(recovery.showCycle).assertFalse();
      expect(recovery.level).assertEqual('crit');
      expect(modelQuotaLevel(31)).assertEqual('normal');
    });

    it('orders source tiles with pinned entries first and the host computer before other computers', 0, () => {
      const rows = [option('remote-model', 'codex', 'openai', 'pc-2'), option('local-model', 'codex', 'openai')];
      const tiles = modelSourceTiles(pickerComputerSources(rows, 'host', 'Mac'), [engine('acp:agy', 'pc-2')],
        'host', 'Mac', true, false, labels());
      expect(tiles.map((tile: ModelSourceTile): string => tile.kind).join(',')).assertEqual('all,favorites,provider,provider,plugin');
      expect(tiles[2].remote).assertFalse();
      expect(tiles[2].startsComputer).assertFalse();
      expect(tiles[3].remote).assertTrue();
      expect(tiles[3].startsComputer).assertTrue();
      expect(tiles[4].startsComputer).assertFalse();
    });

    it('shows Google Gemini with its built-in mark and other plugins with their own icon', 0, () => {
      const engines = normalizePluginEngines(JSON.parse('[{"name":"Google Gemini","providerId":"acp-plugin:agy:agy",'
        + '"harnessBrand":"antigravity","iconDataUrl":"data:image/svg+xml;charset=utf-8,%3Csvg%3E"},'
        + '{"name":"Other","providerId":"acp-plugin:other:one","iconDataUrl":"data:image/png;base64,AA=="}]') as Object);
      const tiles = modelSourceTiles([], remotePluginRows(engines, 'pc-2', 'Studio'), 'host', 'Mac', false, false, labels());
      expect(tiles[1].mark).assertEqual('gemini');
      expect(tiles[1].iconUrl).assertEqual('');
      expect(tiles[1].remote).assertTrue();
      expect(remotePluginRows(engines, 'pc-2', 'Studio')[0].iconDataUrl).assertEqual(GEMINI_ENGINE_ICON);
      expect(tiles[2].mark).assertEqual('');
      expect(tiles[2].iconUrl).assertEqual('data:image/png;base64,AA==');
    });

    it('filters model groups and plugin engines by the selected source', 0, () => {
      const local = option('local-model', 'codex', 'openai');
      const remote = option('remote-model', 'codex', 'openai', 'pc-2');
      const groups = [group(MODEL_SOURCE_FAVORITES, [local]), group('openai', [local, remote])];
      expect(filterGroupsBySource(groups, MODEL_SOURCE_ALL, 'host').length).assertEqual(2);
      expect(filterGroupsBySource(groups, MODEL_SOURCE_SMART, 'host').length).assertEqual(0);
      expect(filterGroupsBySource(groups, MODEL_SOURCE_FAVORITES, 'host')[0].key).assertEqual(MODEL_SOURCE_FAVORITES);
      const remoteOnly = filterGroupsBySource(groups, pickerSourceKey(remote, 'host'), 'host');
      expect(remoteOnly.length).assertEqual(1);
      expect(remoteOnly[0].options.map((row: ComposerModelOption): string => row.id).join(',')).assertEqual('remote-model');
      const plugin = engine('acp:agy', '');
      expect(filterPluginsBySource([plugin], pluginSourceKey(plugin, 'host'), 'host').length).assertEqual(1);
      expect(filterPluginsBySource([plugin], pickerSourceKey(local, 'host'), 'host').length).assertEqual(0);
      expect(sourceShowsRoutes(MODEL_SOURCE_SMART)).assertTrue();
      expect(sourceShowsRoutes(MODEL_SOURCE_FAVORITES)).assertFalse();
    });

    it('offers pill effort and speed choices only when there is more than one of each', 0, () => {
      const pill = new PickerPillPresentation();
      pill.efforts = ['low', 'high'];
      pill.effort = 'high';
      pill.speeds = ['normal', 'fast'];
      pill.speed = 'normal';
      const choices = composerPillChoices(pill, ['normal'], (id: string): string => id, (id: string): string => id);
      expect(choices.map((choice: ComposerPillChoice): string => choice.group + ':' + choice.id + (choice.selected ? '*' : '')).join(','))
        .assertEqual('effort:low,effort:high*');
      expect(composerPillChoices(pill, ['normal', 'fast'], (id: string): string => id, (id: string): string => id).length)
        .assertEqual(4);
      expect(pillSpeedFromRow('standard')).assertEqual('normal');
      expect(rowSpeedFromPill('normal')).assertEqual('standard');
      expect(rowSpeedFromPill('fast')).assertEqual('fast');
    });

    it('keeps the Lead model in the Worker catalog without reopening unrelated hidden routes', 0, () => {
      const payload = JSON.parse('{"modelVisibilityOverrides":{},"providers":[' +
        '{"id":"anthropic","connected":true,"agents":["claude-code"],"models":{"claude-code":[' +
        '{"id":"opus","name":"Opus 5.5","defaultEnabled":false},{"id":"other","defaultEnabled":false}] }},' +
        '{"id":"other-provider","connected":true,"agents":["claude-code"],"models":{"claude-code":[' +
        '{"id":"opus","defaultEnabled":false}]}}]}') as Object;
      const visibility = new Map<string, boolean>();
      const lead = new OrcaWorkerModelChoice();
      lead.agent = 'cc';
      lead.model = 'opus';
      lead.providerId = 'anthropic';
      expect(orcaWorkerHostModelOptions(payload, 'claude-code', visibility, null).length).assertEqual(0);
      const options = orcaWorkerHostModelOptions(payload, 'claude-code', visibility, lead);
      expect(options.length).assertEqual(1);
      expect(orcaWorkerOptionForChoice(options, lead)?.label).assertEqual('Opus 5.5');
      lead.agentDeviceId = 'another-device';
      expect(orcaWorkerHostModelOptions(payload, 'claude-code', visibility, lead).length).assertEqual(0);
    });

    it('does not treat Lead selection as continued-session authorization for a disabled Worker model', 0, () => {
      const payload = JSON.parse('{"modelVisibilityOverrides":{},"providers":[{"id":"anthropic","connected":true,' +
        '"agents":["claude-code"],"models":{"claude-code":[{"id":"opus","disabled":true}]}}]}') as Object;
      const lead = new OrcaWorkerModelChoice();
      lead.agent = 'claude-code';
      lead.model = 'opus';
      lead.providerId = 'anthropic';
      expect(orcaWorkerHostModelOptions(payload, 'claude-code', new Map<string, boolean>(), lead).length).assertEqual(0);
    });

    it('builds the Worker form defaults, availability and error copy', 0, () => {
      const permission = parseOrcaWorkerPermissionDefault(JSON.parse('{"defaultMode":"bypassPermissions","canSkipFullAccessConfirmation":true}') as Object);
      expect(permission.defaultMode).assertEqual('bypassPermissions');
      expect(permission.canSkipFullAccessConfirmation).assertTrue();
      expect(parseOrcaWorkerPermissionDefault(JSON.parse('{"defaultMode":"plan"}') as Object).defaultMode).assertEqual('');
      expect(orcaWorkerPermissionKeys('auto').join(',')).assertEqual(ORCA_PERMISSION_DEFAULT + ',auto,bypassPermissions');
      expect(orcaWorkerPermissionKeys('').join(',')).assertEqual('auto,bypassPermissions');
      const paid = option('paid', 'codex', 'openai');
      paid.availability = 'requires_payment';
      const plugin = option('agy', 'acp', 'acp-plugin:agy:agy');
      plugin.pluginSpeeds = ['ultrafast'];
      const preferred = option('preferred', 'claude-code', 'anthropic');
      preferred.newSessionDefaultAgents = ['claude-code'];
      const remote = option('remote', 'claude-code', 'anthropic', 'pc-2');
      expect(orcaWorkerOptionAvailable(paid)).assertFalse();
      expect(orcaWorkerOptionAvailable(plugin)).assertTrue();
      expect(orcaWorkerChoiceFromOption(plugin).fast).assertEqual('ultrafast');
      plugin.suspended = true;
      expect(orcaWorkerOptionAvailable(plugin)).assertFalse();
      const fallback = orcaWorkerCatalogDefault([paid, remote, option('other', 'claude-code', 'anthropic'), preferred], 'cc');
      expect(fallback?.model).assertEqual('preferred');
      expect(fallback?.effort).assertEqual('high');
      const choice = orcaWorkerChoiceFromOption(remote);
      expect(choice.agentDeviceId).assertEqual('pc-2');
      expect(orcaWorkerChoiceFromOption(preferred).agentDeviceId).assertUndefined();
      expect(orcaWorkerOptionForChoice([preferred, remote], choice)?.id).assertEqual('remote');
      const remembered = new OrcaWorkerModelChoice();
      remembered.agent = 'claude-code';
      remembered.model = 'remote';
      remembered.agentDeviceId = null;
      expect(orcaWorkerOptionForChoice([preferred, remote], remembered)).assertUndefined();
      expect(orcaWorkerSubmittable('reviewer', preferred, false)).assertTrue();
      expect(orcaWorkerSubmittable('  ', preferred, false)).assertFalse();
      expect(orcaWorkerSubmittable('reviewer', preferred, true)).assertFalse();
      expect(orcaWorkerSubmittable('reviewer', paid, false)).assertFalse();
      expect(orcaWorkerSubmittable('x'.repeat(33), preferred, false)).assertFalse();
      expect(orcaWorkerRoleStarterTask('tester', (role: string): string => 'task:' + role)).assertEqual('task:tester');
      expect(orcaWorkerRoleStarterTask('developer', (role: string): string => 'task:' + role)).assertEqual('');
      expect(orcaWorkerErrorString('ORCA_CREATE_UNSUPPORTED', true)).assertEqual('v143_ui_worker_unsupported');
      expect(orcaWorkerErrorString('ORCA_CREATE_SCOPE_CHANGED', true)).assertEqual('');
      expect(orcaWorkerErrorString('boom', true)).assertEqual('v143_ui_worker_create_failed');
      expect(orcaWorkerErrorString('boom', false)).assertEqual('v143_ui_worker_start_failed');
    });
  });
}
