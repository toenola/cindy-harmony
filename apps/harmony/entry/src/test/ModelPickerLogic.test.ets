import { normalizePluginUsage } from '../main/ets/core/plugin-engines/PluginEngines';
import { selectSessionAntigravityQuota } from '../main/ets/core/plugin-engines/PluginQuotaSelection';
import { describe, expect, it } from '@ohos/hypium';
import { ComposerModelOption, orderEffortsForDisplay, parseProviderModelOptions } from '../main/ets/core/ComposerCatalog';
import { ModelPickerQuota, modelQuotaKey, presentModelQuota, projectModelQuota } from '../main/ets/core/messages/ModelPickerQuota';
import { ModelRoute, ModelRouteRow, ModelRoutingCatalog } from '../main/ets/core/model-routing/ModelRoutingModels';
import { projectModelRouteQuota } from '../main/ets/core/model-routing/ModelRouteQuota';
import { pickerComputerSources } from '../main/ets/core/model-routing/ModelPickerPresentation';
import { OrcaWorkerDraft, OrcaWorkerEntry, OrcaWorkerModelChoice, resolveOrcaWorkerFormModel,
  workerCreateArgs } from '../main/ets/core/tasks/OrcaWorkerCreation';
import { recordOrEmpty } from '../main/ets/core/tasks/TaskModels';

function claude(): ComposerModelOption {
  const row = new ComposerModelOption();
  row.id = 'claude-sonnet';
  row.label = 'Sonnet';
  row.providerId = 'anthropic';
  row.subscription = true;
  return row;
}

class QuotaWindowFixture {
  utilization: number = 0;
  resetsAt: number = 0;
}

class ClaudeQuotaFixture {
  fiveHour: QuotaWindowFixture = new QuotaWindowFixture();
  sevenDay: QuotaWindowFixture = new QuotaWindowFixture();
}

class QuotaUsageFixture {
  claude: ClaudeQuotaFixture = new ClaudeQuotaFixture();
}

class QuotaAccountFixture {
  id: string = '';
  plan: string = '';
  usage: QuotaUsageFixture = new QuotaUsageFixture();
}

function account(id: string, plan: string, cycleUsed: number, shortUsed: number): Record<string, Object> {
  const fixture = new QuotaAccountFixture();
  fixture.id = id;
  fixture.plan = plan;
  fixture.usage.claude.fiveHour.utilization = shortUsed;
  fixture.usage.claude.fiveHour.resetsAt = 6000;
  fixture.usage.claude.sevenDay.utilization = cycleUsed;
  fixture.usage.claude.sevenDay.resetsAt = 46000;
  return recordOrEmpty(JSON.parse(JSON.stringify(fixture)) as Object);
}

export default function modelPickerLogicTests(): void {
  describe('modelPickerLogic', (): void => {
    it('displays descending standard efforts low first without replacing the catalogue order', 0, (): void => {
      const efforts = ['xhigh', 'high', 'medium', 'low'];
      expect(orderEffortsForDisplay(efforts).join(',')).assertEqual('low,medium,high,xhigh');
      expect(efforts[0]).assertEqual('xhigh');
      expect(orderEffortsForDisplay(['high', 'custom', 'low']).join(',')).assertEqual('high,custom,low');
    });

    it('flags only custom Pi models without a verified or overridden context window', 0, (): void => {
      const raw = JSON.parse('{"providers":[{"id":"custom","source":"user","connected":true,"agents":["pi"],"models":{"pi":[{"id":"unknown","contextWindow":100000},{"id":"verified","contextWindowVerified":true},{"id":"override","contextWindowOverride":8000}]}}]}') as Object;
      const rows = parseProviderModelOptions(raw, 'pi', new Map<string, boolean>(), undefined);
      expect(rows.find((row: ComposerModelOption): boolean => row.id === 'unknown')?.piContextUnverified).assertTrue();
      expect(rows.find((row: ComposerModelOption): boolean => row.id === 'verified')?.piContextUnverified).assertFalse();
      expect(rows.find((row: ComposerModelOption): boolean => row.id === 'override')?.piContextUnverified).assertFalse();
    });

    it('does not show a lone exhausted legacy Claude and GPT window for Gemini', 0, (): void => {
      const raw = JSON.parse('{"updatedAt":1000,"windows":[{"label":"Claude and GPT models · weekly","remainingPercent":0}]}') as Object;
      const windows = normalizePluginUsage(raw)?.windows ?? [];
      expect(windows.length).assertEqual(1);
      const provider = 'acp-plugin:_root__agy:agy';
      expect(selectSessionAntigravityQuota(windows, provider, 'gemini-3-pro', 'Gemini 3 Pro').length).assertEqual(0);
      expect(selectSessionAntigravityQuota(windows, provider, 'claude-opus', 'Claude Opus')[0].remainingPercent).assertEqual(0);
    });

    it('uses explicit Antigravity model ids while retaining shared quota windows', 0, (): void => {
      const raw = JSON.parse('{"updatedAt":1000,"windows":[{"label":"First · weekly","remainingPercent":80,"models":["opaque"]},{"label":"Other · 5h","remainingPercent":0,"models":["other"]},{"label":"daily","remainingPercent":90}]}') as Object;
      const windows = normalizePluginUsage(raw)?.windows ?? [];
      const selected = selectSessionAntigravityQuota(windows, 'acp-plugin:agy:agy', 'opaque', 'Gemini');
      expect(selected.length).assertEqual(2);
      expect(selected[0].remainingPercent).assertEqual(80);
      expect(selected[1].remainingPercent).assertEqual(90);
    });

    it('weights healthy cycle balances and only projects a recovery line when every member is blocked', 0, (): void => {
      const row = claude();
      const data = new ModelPickerQuota();
      data.key = modelQuotaKey('host', row);
      data.accounts = [account('a', 'Pro', 0, 90), account('b', 'Max 5x', 100, 0)];
      let view = presentModelQuota(projectModelQuota(row, 'host', [data], 1000));
      expect(Math.round(view.usableNowPct ?? -1)).assertEqual(17);
      expect(view.recoveryTargetPct === null).assertTrue();
      data.accounts = [account('a', 'Pro', 0, 100), account('b', 'Max 5x', 50, 100)];
      view = presentModelQuota(projectModelQuota(row, 'host', [data], 1000));
      expect(view.usableNowPct).assertEqual(0);
      expect(view.shortThrottled).assertTrue();
      expect(view.resetsAtMs).assertEqual(6000000);
      expect(Math.round(view.recoveryTargetPct ?? -1)).assertEqual(58);
    });

    it('deduplicates a measured account reached through multiple smart-model candidates', 0, (): void => {
      const row = claude();
      const home = new ModelPickerQuota();
      home.key = modelQuotaKey('host', row);
      const remoteRow = claude();
      remoteRow.agentDeviceId = 'other';
      const remote = new ModelPickerQuota();
      remote.key = modelQuotaKey('host', remoteRow);
      const duplicate = account('a', 'Pro', 0, 0);
      duplicate['accountKey'] = 'same-account';
      home.accounts = [duplicate, account('b', 'Max 5x', 100, 0)];
      remote.accounts = [duplicate];
      const main = new ModelRoute();
      main.providerId = row.providerId;
      main.model = row.id;
      const peer = new ModelRoute();
      peer.providerId = row.providerId;
      peer.model = row.id;
      peer.agentDeviceId = 'other';
      const route = new ModelRouteRow();
      route.candidates = [main, peer];
      const view = presentModelQuota(projectModelRouteQuota(route, new ModelRoutingCatalog(), 'host', [home, remote], 1000));
      expect(Math.round(view.usableNowPct ?? -1)).assertEqual(17);
    });

    it('does not show unread accounts as exhausted', 0, (): void => {
      const summary = projectModelQuota(claude(), 'host', [], 1000);
      expect(presentModelQuota(summary, true).state).assertEqual('loading');
      expect(presentModelQuota(summary).state).assertEqual('unavailable');
      expect(presentModelQuota(summary).usableNowPct === null).assertTrue();
    });

    it('keeps same provider on different computers as distinct sources', 0, (): void => {
      const local = claude();
      const remote = claude();
      remote.agentDeviceId = 'remote';
      remote.agentDeviceName = 'Studio';
      const groups = pickerComputerSources([remote, local], 'host', 'Host', 'sonnet');
      expect(groups[0].deviceId).assertEqual('host');
      expect(groups[1].deviceId).assertEqual('remote');
      expect(groups[0].sources[0].key === groups[1].sources[0].key).assertFalse();
    });

    it('preserves a stale explicit Worker model rather than replacing it with the current Lead', 0, (): void => {
      const remembered = new OrcaWorkerModelChoice();
      remembered.agent = 'acp';
      const lead = new OrcaWorkerModelChoice();
      lead.agent = 'codex';
      lead.agentDeviceId = 'agent-device';
      const available = (choice: OrcaWorkerModelChoice): boolean => choice.agent === 'codex';
      expect(resolveOrcaWorkerFormModel(false, remembered, lead, null, available).state).assertEqual('loading');
      expect(resolveOrcaWorkerFormModel(true, remembered, lead, null, available).state).assertEqual('unavailable');
      const inherited = resolveOrcaWorkerFormModel(true, null, lead, null, available);
      expect(inherited.source).assertEqual('lead');
      expect(inherited.choice?.agentDeviceId).assertEqual('agent-device');
    });

    it('writes the initial task and Agent under the matching Worker channel contract', 0, (): void => {
      const entry = new OrcaWorkerEntry();
      entry.leadSessionId = 'lead';
      const draft = new OrcaWorkerDraft();
      draft.model.agent = 'acp';
      draft.model.agentDeviceId = null;
      draft.initialTask = 'Review results';
      let args = workerCreateArgs(entry, draft, []);
      let wire = recordOrEmpty(args[1]);
      expect(wire['workerAgent']).assertEqual('acp');
      expect(wire['delegateTask']).assertEqual('Review results');
      expect(wire['agentDeviceId'] === null).assertTrue();
      entry.isLead = true;
      args = workerCreateArgs(entry, draft, ['developer']);
      wire = recordOrEmpty(args[0]);
      expect(wire['leadSessionId']).assertEqual('lead');
      expect(wire['label']).assertEqual('developer-2');
      expect(wire['initialTask']).assertEqual('Review results');
    });
  });
}
