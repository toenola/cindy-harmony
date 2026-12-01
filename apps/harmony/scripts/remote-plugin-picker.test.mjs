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
    if (context.parentURL?.startsWith(root.href) && name.startsWith('.')) {
      const url = new URL(name + '.ets', context.parentURL);
      if (existsSync(url)) return { shortCircuit: true, url: url.href };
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
const { pluginCreateOptions } = await import(new URL('plugin-engines/PluginEngines.ets', root));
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
