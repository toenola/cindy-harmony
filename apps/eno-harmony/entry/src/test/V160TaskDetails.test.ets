import { CallbackRequest, callbackValue } from '../main/ets/core/plugin-view/PluginOAuth';
import { contextOptions } from '../main/ets/core/tasks/TaskDetails';
import { RemoteSessionRuntimeProfile } from '../main/ets/core/tasks/TaskModels';
import { PluginEngine, PluginEngineModel, searchedPluginModels } from '../main/ets/core/plugin-engines/PluginEngines';
import { dispatchSnapshot, memberChange, OrcaMemberIdentity } from '../main/ets/core/tasks/OrcaAssignment';
import { RemoteMessage, RemoteSession, parseMessage } from '../main/ets/core/tasks/TaskModels';
import { PiChild, piActions } from '../main/ets/core/messages/SubagentConversation';
import { BranchPreference, pushedWorktreeToggle, restoreVariant, checkoutState, runCheckout } from '../main/ets/core/tasks/WorktreeActions';
import { prepareMobileQueuedSessionReferences, buildMobileSessionMessageDeepLink } from '../main/ets/core/messages/portable/sessionReferences';
import { describe, expect, it } from '@ohos/hypium';
import { contextDetails, costDetails, resultCards, turnPrice } from '../main/ets/core/tasks/portable/details';
import { ModelRouteRow, ModelRoutingCatalog } from '../main/ets/core/model-routing/ModelRoutingModels';
import { ModelRoutingSnapshot } from '../main/ets/core/model-routing/ModelRoutingStore';
import { searchedRoutes } from '../main/ets/core/model-routing/ModelPickerSearch';

function detailKey(key: string): string { return key; }

export default function v160TaskDetailsTests(): void {
  describe('V160TaskDetails', () => {
    it('accepts only the current callback path and state before expiry', 0, () => {
      const request = new CallbackRequest();
      request.callbackUrl = 'http://127.0.0.1:55000/callback';
      request.state = 'valid-state';
      request.expiresAt = 10;
      const line = 'GET /callback?state=valid-state&code=hello%2Bworld HTTP/1.1';
      expect(callbackValue(request, line, 9)?.['code']).assertEqual('hello+world');
      expect(callbackValue(request, line, 10) === undefined).assertTrue();
      expect(callbackValue(request, line.replace('valid-state', 'other'), 9) === undefined).assertTrue();
      expect(callbackValue(request, line.replace('/callback', '/different'), 9) === undefined).assertTrue();
      expect(callbackValue(request, line.replace('code=', 'state=other&code='), 9) === undefined).assertTrue();
      request.state = '';
      expect(callbackValue(request, line.replace('valid-state', ''), 9) === undefined).assertTrue();
    });

    it('keeps effective context and ultrafast mode together', 0, () => {
      const session = new RemoteSession();
      session.model = 'old';
      const effective = new RemoteSessionRuntimeProfile();
      effective.model = 'current';
      effective.agentKind = 'codex';
      effective.fastModeTier = 'ultrafast';
      session.runtimeEffective = effective;
      const args = contextOptions(session);
      expect(args['model']).assertEqual('current');
      expect(args['fastMode']).assertEqual('ultrafast');
    });

    it('filters plugin models unless the engine itself matched', 0, () => {
      const engine = new PluginEngine();
      engine.name = 'vendor';
      engine.defaultModelAllowed = false;
      const first = new PluginEngineModel();
      first.id = 'alpha';
      const second = new PluginEngineModel();
      second.id = 'beta';
      engine.models = [first, second];
      expect(searchedPluginModels(engine, '', 'ALPHA').length).assertEqual(1);
      expect(searchedPluginModels(engine, '', 'vendor').length).assertEqual(2);
    });

    it('handles empty and unnamed cost rows', 0, () => {
      expect(costDetails([], detailKey).length).assertEqual(0);
      expect(costDetails(JSON.parse('[{"model":"","category":"conversation","money":{"amount":0,"currency":"USD","kind":"actual-cost"}}]'), detailKey)[1].label)
        .assertEqual('v160_detail_unnamed');
    });

    it('keeps spoken turns in history but omits empty calls', 0, () => {
      const data: Record<string, Object> = JSON.parse('{"role":"system","agentMeta":{"voiceCall":{"turns":[{"text":"你好"}],"handoffs":[]}}}');
      expect(parseMessage(data).voiceCall?.turns[0].text).assertEqual('你好');
      data['agentMeta'] = JSON.parse('{"voiceCall":{"endedAt":100,"turns":[],"handoffs":[]}}');
      expect(parseMessage(data).voiceCall === undefined).assertTrue();
    });

    it('keeps assignment snapshots distinct and before the recent history boundary', 0, () => {
      const rows: RemoteMessage[] = [];
      for (let i = 1; i <= 9; i++) {
        const row = new RemoteMessage();
        row.role = 'user';
        row.createdAt = new Date(i * 2000).toISOString();
        rows.push(row);
      }
      const first = dispatchSnapshot(rows, new RemoteSession(), true, -1, 20000, 1);
      const next = dispatchSnapshot(rows, new RemoteSession(), true, first, 20000, 1);
      expect(first > 2000 && first <= 4000 && next === first + 1).assertTrue();
    });

    it('submits only changed nonempty member fields', 0, () => {
      const old = new OrcaMemberIdentity('developer', 'old');
      expect(JSON.stringify(memberChange(new OrcaMemberIdentity(' ', ' Tester '), old, old).patch)).assertEqual('{"label":"tester"}');
      const dev = new OrcaMemberIdentity('developer', 'dev');
      expect(Object.keys(memberChange(new OrcaMemberIdentity('developer', 'DEV'), dev, dev).patch).length).assertEqual(0);
    });

    it('does not steer a child with output or control a completed child', 0, () => {
      const run: Record<string, Object> = JSON.parse('{"provider":"pi","status":"running","capabilities":{"steer":true,"stop":true,"resume":true}}');
      const child = new PiChild();
      child.status = 'running';
      child.output = 'done';
      expect(piActions(run, child, true).join(',')).assertEqual('follow_up,stop');
      child.status = 'completed';
      expect(piActions(run, child, true).length).assertEqual(0);
      run['status'] = 'completed';
      expect(piActions(run, child, false).length).assertEqual(0);
      expect(piActions(run, child, true).join(',')).assertEqual('resume');
    });

    it('isolates branch changes by repository and revision', 0, () => {
      const pref = new BranchPreference();
      expect(pref.accept('a', JSON.parse('{"baseRepo":"a","revision":2,"sourceBranch":"main"}'))).assertTrue();
      expect(pref.accept('a', JSON.parse('{"baseRepo":"b","revision":3,"sourceBranch":"other"}'))).assertFalse();
      expect(pref.accept('a', JSON.parse('{"baseRepo":"a","revision":1,"sourceBranch":"old"}'))).assertFalse();
      expect(pref.branch).assertEqual('main');
      expect(pushedWorktreeToggle(JSON.parse('{"codex":{"worktreeEnabled":false}}'))).assertFalse();
    });

    it('shows remaining changes and suppresses automatic restoration in progress', 0, () => {
      expect(restoreVariant(JSON.parse('{"worktreePath":"a","state":"present","hasSnapshot":true}'))).assertEqual('pending');
      expect(restoreVariant(JSON.parse('{"worktreePath":"a","state":"restorable","autoRestoreFailed":false}'))).assertEqual('');
      expect(restoreVariant(JSON.parse('{"worktreePath":"a","state":"restorable","autoRestoreFailed":true}'))).assertEqual('missing');
    });

    it('keeps occupied branches blocked even with local edits', 0, () => {
      const state = checkoutState(JSON.parse('{"status":{"files":["a"],"blocked":"occupied"}}'), 'b');
      expect(state.branch).assertEqual('');
      expect(state.blocked.length > 0).assertTrue();
    });

    it('queries pending checkout without submitting the switch twice', 0, async () => {
      const actions: string[] = [];
      const state = checkoutState(JSON.parse('{"status":{"current":"main","files":["a"],"fingerprint":"f"}}'), 'b');
      const result = await runCheckout(async (channel: string, args: Object[]): Promise<Object> => {
        const arg = args[0] as Record<string, Object>;
        actions.push(arg['action'] as string);
        if (actions.length === 1) return JSON.parse('{"pending":true,"operationId":"pending-id"}');
        expect(arg['operationId']).assertEqual('pending-id');
        return JSON.parse('{"receipt":{"id":"receipt","to":"b"}}');
      }, 'repo', 'switch', state, 'stash', () => true);
      expect(actions.join(',')).assertEqual('switch,result');
      expect(result.receipt).assertEqual('receipt');
    });

    it('fetches the referenced anchor from its own computer once', 0, async () => {
      const link = buildMobileSessionMessageDeepLink('s', 'm', { deviceId: 'source' });
      const raw: Record<string, Object> = { 'text': link + ' ' + link };
      const calls: string[] = [];
      const result = await prepareMobileQueuedSessionReferences(raw, async (device: string, channel: string): Promise<Object> => {
        calls.push(device);
        if (channel === 'maker:input:session-reference-capability') return JSON.parse('{"supported":true,"version":1}');
        if (channel === 'local-db:sessions:get') return JSON.parse('{"id":"s"}');
        return JSON.parse('[{"sessionId":"s","role":"user","clientId":"m","content":"hello"}]');
      }, () => undefined, 'target');
      expect(calls.join(',')).assertEqual('target,source,source');
      expect(JSON.stringify(result['trustedSessionReferenceContexts']).includes('hello')).assertTrue();
    });
    it('preserves a plain cross-device link without fetching messages', 0, async () => {
      const raw: Record<string, Object> = { 'text': 'cindy://session/task?device=other' };
      const result = await prepareMobileQueuedSessionReferences(raw, async (): Promise<Object> => {
        throw new Error('unexpected fetch');
      }, () => undefined, 'target');
      expect(JSON.stringify(result['sessionRefDevices'])).assertEqual('{"task":"other"}');
    });
    it('searches expanded routes without changing the original catalog', 0, () => {
      const snapshot = new ModelRoutingSnapshot();
      const catalog = new ModelRoutingCatalog();
      const row = new ModelRouteRow();
      row.parentName = 'Claude';
      catalog.expandedRoutes = [row];
      snapshot.catalog = catalog;
      expect(searchedRoutes(snapshot, ' CLAUDE ').catalog?.expandedRoutes.length).assertEqual(1);
      expect(searchedRoutes(snapshot, 'other').catalog?.expandedRoutes.length).assertEqual(0);
      expect(searchedRoutes(snapshot, '').catalog?.expandedRoutes.length).assertEqual(1);
    });
    it('uses raw context capacity and fractional percentages', 0, () => {
      expect(contextDetails(JSON.parse('{"totalTokens":3,"rawMaxTokens":20,"maxTokens":10,"percent":0.15}'), detailKey).detail)
        .assertEqual('3 / 20 tokens · 15%');
    });
    it('prefers the user turn price and retains explicit zero cost rows', 0, () => {
      expect(turnPrice(JSON.parse('{"turnCostUsd":4,"userTurnCostUsd":0.002,"userTurnCostIsEstimate":true}'), detailKey))
        .assertEqual('v160_detail_value $0.002');
      expect(costDetails(JSON.parse('[{"model":"m","category":"conversation","money":{"amount":0,"currency":"USD","kind":"actual-cost"}}]'), detailKey)[1].value)
        .assertEqual('$0.00');
    });
    it('deduplicates companion results by delegation and run', 0, () => {
      const card = '{"v":1,"role":"delegation-result","delegationId":"d","fromBotId":"f","fromBotName":"F","toBotId":null,"toBotName":"T","objective":"go","parentSessionId":"p","childSessionId":"s","result":{"runSequence":1,"status":"completed","text":"ok","artifacts":[]}}';
      expect(resultCards(JSON.parse('[' + card + ',' + card + ',{}]')).length).assertEqual(1);
    });
  });
}
