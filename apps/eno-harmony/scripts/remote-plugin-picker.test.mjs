// Tier 1. A second computer's plugin must never appear if offline or after the
// picker changes owner. Exercise the production picker store and create payload.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { existsSync, readFileSync } from 'node:fs';
import { registerHooks, stripTypeScriptTypes } from 'node:module';
const root = new URL('../entry/src/main/ets/core/', import.meta.url);
registerHooks({
  resolve(name, context, next) {
    if (name === '@kit.PerformanceAnalysisKit') return { shortCircuit: true, url: 'data:text/javascript,export const hilog={debug(){}}' };
    if (name === '@ohos.url') return { shortCircuit: true, url: 'data:text/javascript,export default {URL}' };
    if (name === './homeActions') return { shortCircuit: true, url: 'data:text/javascript,export class TaskTag{} export const normalizeTaskTags=()=>[]' };
    if (name === '../voice-call/VoiceCallController') return { shortCircuit: true, url: 'data:text/javascript,export class VoiceRecord{} export class VoiceTurn{}' };
    if (context.parentURL?.startsWith(root.href) && name.startsWith('.')) {
      for (const extension of ['.ets', '.js']) {
        const url = new URL(name + extension, context.parentURL);
        if (existsSync(url)) return { shortCircuit: true, url: url.href };
      }
    }
    return next(name, context);
  },
  load(url, context, next) {
    if (url.startsWith(root.href) && url.endsWith('.ets')) {
      return { shortCircuit: true, format: 'module', source: stripTypeScriptTypes(readFileSync(new URL(url),'utf8'), { mode: 'transform' }) };
    }
    return next(url, context);
  },
});
const { PluginEngineStore } = await import(new URL('plugin-engines/PluginEngineStore.ets', root));
const { pluginCreateOptions, pluginEngineKey } = await import(new URL('plugin-engines/PluginEngines.ets', root));
const engine = (id, enabled = true, state = 'available') => ({
  providerId: 'acp-plugin:' + id + ':agy', name: id, remoteUse: { supported: true, enabled }, availability: { state },
});
const peer = (id, online = true) => ({ id, name: id, online });
test('picker only reads online peers and keeps peer engines even when the task computer has none', async () => {
  const calls = [], updates = [];
  const store = new PluginEngineStore(() => 'account', async id => {
    calls.push(id);
    return id === 'host' ? [] :
      [engine('_ns__local__agy'), engine('not-installed'), engine('agy', false), engine('_root__agy', true, 'unavailable')];
  });
  await store.loadPicker('host', [peer('host'), peer('offline', false), peer('B')], () => true, rows => updates.push(rows));
  assert.deepEqual(calls, ['host', 'B']);
  assert.equal(updates.at(-1).length, 4);
  assert.equal(updates.at(-1)[3].availability, 'unavailable');
  assert.equal(updates.at(-1)[0].deviceId, 'B');
  const options = pluginCreateOptions({agentDeviceId:'old',workingDir:'/project'}, updates.at(-1)[0], 'neon', 'B');
  assert.deepEqual(options, {agentKind:'acp',providerId:'acp-plugin:_ns__local__agy:agy',model:'neon',effort:'',fastMode:false,agentDeviceId:'B',workingDir:'/project'});
  assert.equal('agentDeviceId' in pluginCreateOptions(options, updates.at(-1)[0], 'default', ''), false);
});
test('closing or changing account suppresses a late peer result while ready peers are shown', async () => {
  let owner = 'A', release;
  const hold = new Promise(resolve => { release = resolve; });
  const updates = [];
  const store = new PluginEngineStore(() => owner, async id => id === 'slow' ? hold : [engine('agy')]);
  const loading = store.loadPicker('host', [peer('slow'), peer('fast')], () => true, rows => updates.push(rows));
  await new Promise(resolve => setImmediate(resolve));
  assert.deepEqual(updates.at(-1).map(row => row.deviceId), ['', 'fast']);
  owner = 'different';
  release([engine('agy')]);
  await loading;
  assert.deepEqual(updates.at(-1).map(row => row.deviceId), ['', 'fast']);
});

const { usesPluginSetModel, setPluginSessionModel } = await import(new URL('tasks/SessionAgentSwitch.ets', root));
test('same ACP provider and device use SET_MODEL on the task host and publish only after acknowledgement', async () => {
  const session = { agentKind:'acp', agentDeviceId:'B', providerId:'acp-plugin:agy:agy' };
  assert.equal(usesPluginSetModel(session,'acp',session.providerId,'B'), true);
  assert.equal(usesPluginSetModel(session,'acp',session.providerId,'C'), false);
  assert.equal(usesPluginSetModel(session,'acp','acp-plugin:other:agy','B'), false);
  let label = 'neon';
  let release;
  const reply = new Promise(resolve => { release = resolve; });
  const pending = setPluginSessionModel(async (...args) => {
    assert.deepEqual(args, ['A','maker:set-model',['s','carbon',session.providerId]]);
    return reply;
  }, 'A','s','carbon',session.providerId,async () => { label = 'carbon'; });
  assert.equal(label,'neon');
  release({effectiveModelId:'carbon'});
  await pending;
  assert.equal(label,'carbon');
});

test('host failure or superseded ACP change leaves the previous displayed model intact', async () => {
  let label = 'neon';
  const commit = async () => { label = 'carbon'; };
  await assert.rejects(setPluginSessionModel(async () => { throw new Error('host rejected'); },
    'A','s','carbon','acp-plugin:agy:agy',commit), /host rejected/);
  await assert.rejects(setPluginSessionModel(async () => ({superseded:true}),
    'A','s','carbon','acp-plugin:agy:agy',commit));
  for (const reply of [{ previousSettingsRetained: true }, { accepted: false }]) {
    await assert.rejects(setPluginSessionModel(async () => reply,
      'A','s','carbon','acp-plugin:agy:agy',commit), /MODEL_ROUTING_SWITCH_REJECTED/);
  }
  assert.equal(label,'neon');
});

// Tier 1. A failed creation on A with an engine on B previously restored as a built-in on A.
// Run the actual stash + restore methods with the page and an in-memory store.
test('return to edit keeps the plugin provider, model and execution computer', () => {
  function method(file, name) {
    const source = readFileSync(new URL(file, root), 'utf8');
    const start = source.indexOf('  private ' + name + '(');
    assert.notEqual(start, -1, name);
    return source.slice(start, source.indexOf('\n  }', start) + 4);
  }
  const storeMethods = ['durableRecord', 'stashTaskForEdit'].map(name => method('tasks/NewSessionCreationStore.ets', name)).join('\n');
  const Store = Function('NewSessionEditDraft', 'pluginEngineKey', stripTypeScriptTypes('class Store {' + storeMethods + '}') + ';return Store')(class {}, pluginEngineKey);
  const store = new Store();
  store.stashTaskForEdit({ deviceId: 'A', session: { agentKind:'acp', providerId:'acp-plugin:pack:engine', model:'m', agentDeviceId:'B' },
    params:{legacyPlanRestore:''}, firstMessageText:'draft', firstMessageImages:[], firstMessageFiles:[] }, '', [], []);
  assert.equal(store.editDraft.agentDeviceId, 'B');
  assert.equal(store.editDraft.pluginEngineKey, 'pack:engine');
  const Page = Function(stripTypeScriptTypes('class Page {' + method('../pages/NewSessionPage.ets','restoreEditTarget') + '}')+';return Page')();
  const page = new Page();
  page.restoreEditTarget(store.editDraft);
  assert.deepEqual([page.pickerPluginDevice,page.pickerPluginExecution,page.pickerPluginProvider,page.pickerPluginModel],
    ['A','B','acp-plugin:pack:engine','m']);
});

test('recovered ACP cannot use yesterday\'s catalogue after a failed read or remote-use revocation', async () => {
  let rows = [engine('pack')];
  const store = new PluginEngineStore(() => 'account', async () => { if (!rows) throw Error('offline'); return rows; });
  assert.equal(await store.verifyRecovered('B', 'acp-plugin:pack:agy', 'default', true), true);
  rows = undefined;
  assert.equal(await store.verifyRecovered('B', 'acp-plugin:pack:agy', 'default', true), false);
  rows = [engine('pack', false)];
  assert.equal(await store.verifyRecovered('B', 'acp-plugin:pack:agy', 'default', true), false);
  assert.equal(await store.verifyRecovered('B', 'acp-plugin:pack:agy', 'removed-model', false), false);
});

test('fresh verification fences a pre-disconnect catalogue even when it completes last', async () => {
  const pending = [];
  const store = new PluginEngineStore(() => 'owner', async () => new Promise(resolve => pending.push(resolve)));
  const stale = store.load('B');
  const fresh = store.verifyRecovered('B','acp-plugin:pack:agy','default',true);
  assert.equal(pending.length, 2);
  pending[1]([]);
  assert.equal(await fresh, false);
  pending[0]([engine('pack')]);
  await stale;
  assert.deepEqual(store.listCached('B'), []);
});

test('B loses access during recovery: an old verification cannot arm A, and reconnect verifies B again', async () => {
  const source=readFileSync(new URL('../pages/NewSessionPage.ets',root),'utf8');
  const names=['syncCatalogPresence','canCreateOnDevice','verifyRecoveredPlugin','invalidatePluginVerification'];
  const body=names.map(name=>{
    const i=source.search(new RegExp('  private (?:async )?'+name+'\\('));
    assert.notEqual(i,-1,name);return source.slice(i,source.indexOf('\n  }',i)+4);
  }).join('\n');
  const reads=[];
  const modes={providerId:'acp-plugin:pack:agy',permissionModes:['ask'],defaultPermissionMode:'ask',models:[{id:'m',label:'Actual model',efforts:['low']}]};
  const app={moduleScope:'account/route/link',client:{getStatus:()=> 'online'},pluginEngines:{
    verifyRecovered:(device)=>new Promise(resolve=>reads.push({device,resolve})),find:()=>modes}};
  const {pluginPickerModels}=await import(new URL('plugin-engines/PluginEngines.ets',root));
  const {routedAcpPermission}=await import(new URL('model-routing/ModelRoutingCreation.ets',root));
  const Page=Function('AppServices','pluginEngineKey','pluginPickerModels','routedAcpPermission',stripTypeScriptTypes('class Page {'+body+'}')+';return Page')({instance:app},pluginEngineKey,pluginPickerModels,routedAcpPermission);
  const a={deviceId:'A',online:true,remoteControlEnabled:true},b={...a,deviceId:'B'};
  const page=Object.assign(new Page(),{pageActive:true,catalogPeerOnline:true,pluginPeerReady:true,devices:[a,b],
    pluginVerificationGeneration:0,selectedDeviceId:'A',pickerPluginExecution:'B',pickerPluginModel:'m',
    recoveredPluginDraft:{deviceId:'A',pluginEngineKey:'pack:agy',providerId:'acp-plugin:pack:agy',model:'m',permissionMode:'default',effort:'high'}});
  const old=page.verifyRecoveredPlugin();b.online=false;page.syncCatalogPresence();b.online=true;page.syncCatalogPresence();
  assert.deepEqual(reads.map(r=>r.device),['B','B']);reads[0].resolve(true);await old;assert.equal(page.recoveredPluginVerified,false);
  reads[1].resolve(false);await new Promise(resolve=>setImmediate(resolve));assert.equal(page.recoveredPluginVerified,false);
  const authorized=page.verifyRecoveredPlugin();reads[2].resolve(true);await authorized;
  assert.equal(page.recoveredPluginVerified,true);assert.equal(page.pickerPluginModelLabel,'Actual model');
  assert.equal(page.permissionMode,'ask');assert.equal(page.effort,'');
});
