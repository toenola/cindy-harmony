import { RenderToolMediaItem } from '../main/ets/core/messages/MessageRender';
import { RenderMediaPayload } from '../main/ets/core/messages/MessagePayload';
import { RemoteImageRef } from '../main/ets/core/attachments/AttachmentModels';
import { messageListItemPresentationState } from '../main/ets/pages/TaskScrollState';
import { describe, expect, it } from '@ohos/hypium';
import { MessageStore } from '../main/ets/core/messages/MessageStore';
import { CONTINUE_AFTER_REMOTE_RUN_ENDED_PROMPT, isContinuationText } from '../main/ets/core/messages/SessionTailPresentation';
import { SafetyRetry, isProviderSafetyRefusalError } from '../main/ets/core/messages/portable/safety';
import { errorDeadline, reconcileErrorDeadline } from '../main/ets/core/tasks/ErrorAttention';
import { NewSessionWorktreeInvoke, sparseProfiles } from '../main/ets/core/tasks/NewSessionWorktree';
import { readNewSessionCreationIntent } from '../main/ets/core/tasks/NewSessionCreationIntent';
import { ComposerModelOption } from '../main/ets/core/ComposerCatalog';
import { findPluginEngine, normalizePluginEngines, pluginEngineKey, remotePluginRows } from '../main/ets/core/plugin-engines/PluginEngines';
import { pickerEngines } from '../main/ets/core/plugin-engines/HostPluginPicker';
import { unpackMobileViewPackage, assertMobileViewPackage, extractPayloadToolCardIds, parseGhostCardSessionLink } from '../main/ets/core/plugin-view/view';
import { PluginEngineStore } from '../main/ets/core/plugin-engines/PluginEngineStore';
import { agentNetRejectionNoticeShown } from '../main/ets/core/device-link/AgentNetRejectionPresentation';

export default function v152FeatureTests(): void {
  describe('V152Features', () => {
    it('invalidates a stable tool group media key as later outputs arrive', 0, () => {
      const item = new RenderToolMediaItem();
      item.type = 'tool_media';
      item.key = 'media-group';
      item.cardIds.push('first');
      const first = messageListItemPresentationState(item);
      item.cardIds.push('next');
      const cards = messageListItemPresentationState(item);
      item.images.push(new RemoteImageRef());
      const images = messageListItemPresentationState(item);
      item.media.push(new RenderMediaPayload());
      expect(new Set<string>([first, cards, images, messageListItemPresentationState(item)]).size).assertEqual(4);
    });
    it('never synthesizes a remote host route and preserves usage in the picker', 0, () => {
      const engines = normalizePluginEngines(JSON.parse('[{"name":"Gem","providerId":"acp-plugin:g:a","reportsUsage":true,'
        + '"hostModelRouting":{"protocols":["google-generative-ai"]},"availability":{"state":"available"}}]') as Object);
      engines[0].remoteEnabled = true;
      const rows = remotePluginRows(engines, 'other', 'B');
      expect(rows[0].reportsUsage).assertTrue();
      expect(findPluginEngine(rows, 'acp-plugin:g:a@api') === undefined).assertTrue();
      expect(findPluginEngine(engines, 'acp-plugin:g:a@api', true) === undefined).assertTrue();
    });
    it('rejects package traversal and preserves explicit computer links', 0, () => {
      const hash = 'a'.repeat(64);
      const descriptor = JSON.parse('{"entry":"../escape.html","ticket":"' + 'a'.repeat(36)
        + '","size":256,"format":"tar+gzip","sha256":"' + hash + '","installSha256":"' + hash + '"}') as Object;
      let rejected = false;
      try { assertMobileViewPackage(descriptor); } catch (_) { rejected = true; }
      expect(rejected).assertTrue();
      expect(parseGhostCardSessionLink('cindy://session/s?device=desk-b')?.deviceId).assertEqual('desk-b');
      expect(parseGhostCardSessionLink('cindy://session/s?device=local') === null).assertTrue();
      expect(extractPayloadToolCardIds('{"xdt_card_id":"abc","xdt_anchor_card_id":"abc"}').length).assertEqual(1);
    });
    it('unpacks a verified archive and rejects altered bytes before presentation', 0, async () => {
      const archive = new Uint8Array([31,139,8,0,0,0,0,0,2,255,237,211,49,14,130,48,24,134,225,30,197,19,96,209,22,22,244,46,152,54,177,138,37,41,173,232,237,173,44,38,236,98,12,239,179,124,205,191,116,122,157,55,246,81,156,227,173,19,95,35,179,74,169,105,179,249,74,89,234,207,123,186,215,245,190,18,27,41,22,144,134,216,134,252,165,88,167,198,184,251,177,191,54,219,247,10,172,205,41,121,211,217,226,50,136,31,246,191,43,231,253,107,165,233,127,9,163,243,166,31,139,96,91,243,60,196,144,44,73,0,0,0,0,0,0,0,0,0,0,0,0,252,149,23,85,111,63,30,0,40,0,0]);
      const descriptor = JSON.parse('{"entry":"index.html","size":152,"sha256":"'
        + '5bb97beaefb21efa19a815e5f2fbcc68878267452d8b86e0342d21b3a58c4a97' + '"}') as Object;
      const contents = await unpackMobileViewPackage(descriptor, [archive.slice(0, 40), archive.slice(40)]);
      expect(contents.html).assertEqual('<div>ok</div>');
      expect(contents.files.has('bundle.js')).assertTrue();
      expect(contents.files.has('index.html')).assertFalse();
      archive[32] ^= 1;
      let rejected = false;
      try { await unpackMobileViewPackage(descriptor, [archive]); } catch (_) { rejected = true; }
      expect(rejected).assertTrue();
    });
    it('routes only allowed local Gemini sources and retains hybrid accounts', 0, () => {
      const engines = normalizePluginEngines(JSON.parse('[{"name":"Gem","providerId":"acp-plugin:g:a",'
        + '"hostModelRouting":{"protocols":["google-generative-ai"],"providers":["api"]},"availability":{"state":"available"}},'
        + '{"name":"hybrid","providerId":"acp-plugin:g:b","accounts":{},"hostModelRoutingDeclared":true}]') as Object);
      const model = new ComposerModelOption();
      model.id = 'gemini'; model.wireModelId = 'gemini-wire'; model.providerId = 'api';
      model.pickerOutboundApi = 'google-generative-ai';
      expect(pickerEngines(engines, [model]).length).assertEqual(1);
      model.hostProxyAllowed = true;
      const rows = pickerEngines(engines, [model]);
      expect(rows.length).assertEqual(2);
      expect(rows[0].models[0].id).assertEqual('gemini-wire');
      expect(pluginEngineKey(rows[0].providerId)).assertEqual('g:a');
      expect(findPluginEngine(engines, rows[0].providerId)?.providerId).assertEqual('acp-plugin:g:a@api');
      expect(pickerEngines(remotePluginRows(engines, 'b', 'B'), [model]).length).assertEqual(1);
      model.providerId = 'other';
      expect(pickerEngines(engines, [model]).length).assertEqual(1);
      model.providerId = 'api'; model.pickerOutboundApi = 'openai-chat';
      expect(pickerEngines(engines, [model]).length).assertEqual(1);
    });
    it('keeps the sparse profile across a durable creation retry', 0, async () => {
      const invoke: NewSessionWorktreeInvoke = async (channel, args): Promise<Object> => {
        expect(channel).assertEqual('worktree:list-sparse-profiles');
        expect(JSON.stringify(args)).assertEqual('[{"baseRepo":"/repo"}]');
        return JSON.parse('{"profiles":[{"id":"docs","pathCount":3}],"defaultProfile":"docs"}') as Object;
      };
      const rows = await sparseProfiles(invoke, '/repo');
      expect(rows[0].recommended).assertTrue();
      const intent = readNewSessionCreationIntent('{"session":{"id":"s"},"createOptions":{"id":"s"},'
        + '"worktree":{"sessionId":"s","recoveryKey":"key","baseRepo":"/repo","sparseProfile":"docs"}}','s');
      expect(intent?.worktree?.sparseProfile).assertEqual('docs');
    });
    it('rejects stale plugin catalogue replies after reconnect', 0, async () => {
      let owner = 'a';
      let release: (data: Object) => void = () => {};
      const gate = new Promise<Object>((resolve) => { release = resolve; });
      const store = new PluginEngineStore((): string => owner, async (): Promise<Object> =>
        owner === 'a' ? gate : JSON.parse('[{"providerId":"acp-plugin:g:a","name":"new"}]') as Object);
      const old = store.load('desk');
      owner = 'b';
      await store.load('desk');
      release(JSON.parse('[]') as Object);
      await old;
      expect(store.listCached('desk')[0].name).assertEqual('new');
      expect(agentNetRejectionNoticeShown('DEVICE_REENROLLMENT_REQUIRES_APPROVAL')).assertTrue();
      expect(agentNetRejectionNoticeShown('NETWORK_ERROR')).assertFalse();
    });
    it('consumes safety retry once and rejects a changed refusal', 0, () => {
      const retry = new SafetyRetry();
      expect(isProviderSafetyRefusalError('blocked', 'provider-safety-refusal')).assertTrue();
      expect(isProviderSafetyRefusalError('network unavailable', '')).assertFalse();
      retry.sync('s','google/gemini','live','a','p','c','r','',false);
      retry.arm();
      const first = retry.capture();
      expect(retry.accept(first,'gemini','')).assertEqual('');
      retry.arm();
      const second = retry.capture();
      retry.sync('s','gemini','tail','','p','','','',true);
      expect(retry.accept(second,'other','route')).assertEqual('tail');
      expect(retry.accept(second,'other','route')).assertEqual('');
      retry.arm();
      const third = retry.capture();
      retry.sync('s','other','tail','','q','','','',false);
      expect(retry.accept(third,'third','')).assertEqual('');
    });
    it('recognizes both remote prompts with checkpoint but not similar prose', 0, () => {
      const legacy = CONTINUE_AFTER_REMOTE_RUN_ENDED_PROMPT.split(' If the interruption')[0];
      expect(isContinuationText(legacy)).assertTrue();
      expect(isContinuationText(CONTINUE_AFTER_REMOTE_RUN_ENDED_PROMPT + '\n\n[CINDY_RECOVERY_CHECKPOINT v1]\n{}')).assertTrue();
      expect(isContinuationText(legacy + ' please')).assertFalse();
    });
    it('preserves a multi-part stream on final replay and replaces only on snapshot', 0, () => {
      const store = new MessageStore();
      const send = (data: string): void => {
        store.handleMakerEvent('s', JSON.parse('{"type":"text","data":' + data + '}') as Object, 'p');
      };
      send('{"text":"one"}'); send('{"text":"two","isFinal":false}');
      expect(store.getMessagesWithStreaming('s')[0].isStreaming).assertTrue();
      send('{"text":"two","isFinal":true}');
      expect(store.getStreaming('s')?.text).assertEqual('onetwo');
      expect(store.getMessagesWithStreaming('s')[0].isStreaming).assertFalse();
      send('{"text":"onetwothree","isFinal":true}');
      expect(store.getStreaming('s')?.text).assertEqual('onetwothree');
      send('{"text":"new","isFullText":true,"isFinal":false}');
      send('{"text":"cut","isFullText":true,"isFinal":true,"__deviceLinkTruncated":true}');
      expect(store.getStreaming('s')?.text).assertEqual('new');
      send('{"text":"done","isFullText":true,"isFinal":true}');
      expect(store.getStreaming('s')?.text).assertEqual('done');
    });
    it('keeps legacy deadlines through repeats and reconciles a subsequent turn', 0, () => {
      const first = errorDeadline(0, 0, undefined, 100);
      const duplicate = errorDeadline(0, 0, first, 500);
      expect(duplicate.expiresAt).assertEqual(14400100);
      expect(reconcileErrorDeadline(duplicate, 300, 400).expiresAt).assertEqual(14400500);
      expect(errorDeadline(200, 100, undefined, 900).expiresAt).assertEqual(14400200);
      expect(errorDeadline(1000, 0, undefined, 900).expiresAt).assertEqual(14400900);
    });
  });
}
