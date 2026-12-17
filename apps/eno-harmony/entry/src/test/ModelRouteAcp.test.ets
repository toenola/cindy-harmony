import { describe, expect, it } from '@ohos/hypium';
import { normalizePluginEngines, PluginEngine } from '../main/ets/core/plugin-engines/PluginEngines';
import { PluginEngineStore } from '../main/ets/core/plugin-engines/PluginEngineStore';
import { routedAcpEngine, routedAcpExecutionDevice, routedAcpPermission, routedCreationRuntime } from '../main/ets/core/model-routing/ModelRoutingCreation';
import { ModelRoutingPort, ModelRoutingStore } from '../main/ets/core/model-routing/ModelRoutingStore';
import { ModelRoute } from '../main/ets/core/model-routing/ModelRoutingModels';
import { sendSessionAgentIntent, parseSessionAgentSwitchIntent, sessionAgentSwitchIntentApplied, sessionSendNeedsModelReselection } from '../main/ets/core/tasks/SessionAgentSwitch';
import { RemoteSession } from '../main/ets/core/tasks/TaskModels';

class AcpOfferPort implements ModelRoutingPort {
  isOwner(_device: string): boolean { return true; }
  async invoke(_device: string, channel: string, _args: Object[]): Promise<Object | undefined> {
    if (channel !== 'model-groups:switch-offer') return undefined;
    return JSON.parse('{"selection":{"type":"route","id":"group"},"groupName":"Group","agentKind":"acp","providerId":"acp-plugin:test:engine","model":"same","agentDeviceId":"B"}') as Object;
  }
}

// Unit: injected catalogs and routing port, no network. The observable regressions
// were missing picker rows, wrong execution sources and discarded host intents.
export default function modelRouteAcpTests(): void {
  describe('ModelRouteAcp', () => {
    it('does not spend picker slots or usage requests on subaccounts', 0, async () => {
      const rows: Object[] = [];
      for (let i = 0; i < 32; i++) {
        rows.push(JSON.parse('{"name":"Sub","providerId":"acp-plugin:test:account' + i + '","accountProviderOf":"parent"}') as Object);
      }
      rows.push(JSON.parse('{"name":"Sub","providerId":"acp-plugin:test:engine~sub"}') as Object);
      rows.push(JSON.parse('{"name":"Engine","providerId":"acp-plugin:test:engine"}') as Object);
      expect(normalizePluginEngines(rows).map((item: PluginEngine): string => item.providerId).join()).assertEqual('acp-plugin:test:engine');
      let reads = 0;
      const store = new PluginEngineStore((): string => 'owner', async (): Promise<Object | undefined> => { reads++; return undefined; });
      expect(await store.readUsage('B', 'acp-plugin:test:engine~sub')).assertNull();
      expect(reads).assertEqual(0);
    });
    it('preserves the remote offer and requires the exact target catalog and safe default', 0, async () => {
      const store = new ModelRoutingStore(new AcpOfferPort()); store.setScope('owner', 1);
      const state = await store.refreshSession('host', 'task', true);
      const route = state.offer?.route ?? new ModelRoute();
      expect(route.agentKind).assertEqual('acp');
      expect(route.agentDeviceId).assertEqual('B');
      const rows = normalizePluginEngines(JSON.parse('[{"name":"Engine","providerId":"acp-plugin:test:engine","availability":{"state":"available"},"remoteUse":{"supported":true,"enabled":true},"permissionModes":[{"id":"acceptEdits"},{"id":"auto"},{"id":"bypassPermissions"}],"defaultPermissionMode":"auto","models":[{"id":"same","efforts":["high"]}]}]') as Object);
      expect(routedAcpExecutionDevice('host', 'host')).assertEqual('');
      expect(routedAcpExecutionDevice(route.agentDeviceId, 'host')).assertEqual('B');
      expect((): string => routedAcpExecutionDevice('share:x', 'host')).assertThrowError('MODEL_ROUTING_ENGINE_UNSUPPORTED');
      expect((): PluginEngine => routedAcpEngine(route, [], true)).assertThrowError('MODEL_ROUTING_ENGINE_UNSUPPORTED');
      const engine = routedAcpEngine(route, rows, true);
      expect(routedAcpPermission(engine, 'ask', false)).assertEqual('auto');
      route.effort = 'high';
      const caps: Record<string, Object> = {};
      expect(routedCreationRuntime(route, caps, undefined, 'ask', false, engine).effort).assertEqual('high');
      engine.defaultPermissionMode = 'bypassPermissions';
      expect(routedAcpPermission(engine, 'ask', false)).assertEqual('acceptEdits');
      engine.remoteEnabled = false;
      expect((): PluginEngine => routedAcpEngine(route, rows, true)).assertThrowError('MODEL_ROUTING_ENGINE_UNSUPPORTED');
      engine.permissionModes = ['bypassPermissions'];
      expect((): string => routedAcpPermission(engine, 'ask', false))
        .assertThrowError('MODEL_ROUTING_ACP_CAPABILITIES_UNAVAILABLE');
    });
    it('preserves the authoritative ACP intent and validates capabilities before switching', 0, () => {
      const raw = JSON.parse('{"targetAgentKind":"acp","model":"same","providerId":"acp-plugin:test:engine","agentDeviceId":null}') as Object;
      const intent = parseSessionAgentSwitchIntent(raw);
      if (!intent) throw new Error('ACP intent disappeared');
      const session = new RemoteSession(); session.agentKind = 'acp'; session.model = 'same'; session.providerId = intent.providerId;
      expect(sessionAgentSwitchIntentApplied(session, intent)).assertTrue();
      const visibility = new Map<string, boolean>();
      visibility.set('acp:' + intent.providerId + ':same', false);
      expect(sessionSendNeedsModelReselection(visibility, session, null)).assertTrue();
      let sent = 0;
      const send = async (): Promise<Object | undefined> => { sent++; return undefined; };
      const engine = new PluginEngine();
      engine.providerId = intent.providerId; engine.availability = 'available';
      engine.permissionModes = ['plan', 'bypassPermissions'];
      expect(() => sendSessionAgentIntent(send, 'host', 'task', 'acp', 'same',
        intent.providerId, '', false, null)).assertThrowError('MODEL_ROUTING_ACP_CAPABILITIES_UNAVAILABLE');
      expect(() => sendSessionAgentIntent(send, 'host', 'task', 'acp', 'same',
        intent.providerId, '', false, null, engine)).assertThrowError('MODEL_ROUTING_ACP_CAPABILITIES_UNAVAILABLE');
      expect(sent).assertEqual(0);
    });
  });
}
