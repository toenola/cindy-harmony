// Tier 1. A model waiting for the next message is shown by its catalog name, not its id.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import test from 'node:test';

const read = path => readFileSync(new URL('../entry/src/main/ets/' + path + '.ets', import.meta.url), 'utf8');
const ets = path => read(path).replace(/^import [\s\S]*?;$/gm, '').replace(/^export /gm, '');
const page = read('pages/TaskPage');
const method = name => {
  const start = page.indexOf('  private ' + name + '(');
  return start < 0 ? '' : page.slice(start, page.indexOf('\n  }\n', start) + 5);
};
const pill = page.match(/modelLabel: (pendingSessionModelLabel\([\s\S]*?\)),\n\s*effortLabel/)[1];
const card = page.match(/Text\((this\.pending(?:ModelLabel\(\)|AgentSwitchIntent\?\.model.*))\)\n/)[1];
const agentId = page.slice(page.indexOf('function modelAgentId('), page.indexOf('\n}', page.indexOf('function modelAgentId(')) + 2);
const code = [ets('core/tasks/ModelSpeed'), read('core/tasks/TaskModels').slice(read('core/tasks/TaskModels').indexOf('// ─── 通用读取'))
  .replace(/^export /gm, ''), ets('core/ComposerCatalog'), ets('core/tasks/RemoteAgentCatalogs'), ets('core/tasks/SessionAgentSwitch'),
  ets('core/tasks/ModelDisplayNameCache'), agentId,
  'class Page {' + ['pendingModelLabel', 'syncRemoteAgentCatalogs', 'recordMemberModelNames', 'nextAgentDeviceId', 'currentAgentDeviceId'].map(method).join('\n')
    + '\npill() { return ' + pill + '; }\ncard() { return ' + card + '; }\n}'].join('\n');

const provider = (agent, id, name) => ({ providers: [{ id: 'anthropic', name: 'Anthropic', connected: true, agents: [agent], models: { [agent]: [{ id, name }] } }] });

function task({ status = 'ready', intent, runtimePending } = {}) {
  const share = { deviceId: 'share:one', name: 'Shared', status, payload: status === 'ready' ? provider('claude-code', 'claude-sonnet-5-6', 'Sonnet 5.6') : undefined };
  const app = { isSharedTaskPeer: () => false, remoteAgentCatalogs: { catalogs: () => [], receivedCatalogs: () => [share] } };
  const { Page, ModelDisplayNameCache, RemoteSession, parseSessionAgentSwitchIntent } = Function('AppServices', 'WorkspacePreferenceStorage',
    'CatalogDisplayLease', 'normalizeTaskTags', 'pluginHistory', 'pluginEngineKey', stripTypeScriptTypes(code, { mode: 'transform' })
    + '\nreturn { Page, ModelDisplayNameCache, RemoteSession, parseSessionAgentSwitchIntent };')(
    { instance: app }, class { get = async () => '[]'; set = async () => {}; }, class {}, rows => rows, () => undefined, () => '');
  app.modelDisplayNames = new ModelDisplayNameCache();
  const session = Object.assign(new RemoteSession(), { id: 's', agentKind: 'codex', model: 'gpt-6-luna', providerId: 'openai', runtimePending });
  const view = Object.assign(new Page(), {
    deviceId: 'pc', session: () => session, currentAgentTab: () => 'codex', currentModelLabel: () => 'GPT-6-Luna', v12String: key => key,
    pendingAgentSwitchIntent: intent ? parseSessionAgentSwitchIntent(intent) : null, remoteAgentCatalogList: [], remoteAgentRevision: 0,
    remoteAgentDevices: [], dispatchWorkers: [], modelNamesRevision: 0, agentLocationMovable: () => true, onWorkerSheetCatalogChanged() {}, modelNameCatalogReady: true,
    modelNameCatalogFailed: false, modelVisibilityOverrides: new Map(), pickerCatalogPayload: provider('claude-code', 'claude-sonnet-5-6', 'Host Sonnet'),
  });
  return { view, app, share };
}
const shared = { targetAgentKind: 'claude-code', model: 'claude-sonnet-5-6', providerId: 'anthropic', agentDeviceId: 'share:one' };

test('switching a task to a shared model names it in the pill and the pending card before sending', () => {
  const { view } = task({ intent: shared });
  view.syncRemoteAgentCatalogs();
  assert.equal(view.pill(), 'v139_model_pending_send · Sonnet 5.6');
  assert.equal(view.card(), 'Sonnet 5.6');
});

test('a reopened task keeps the shared name while the shared catalog is loading again', async () => {
  const { view, app, share } = task({ intent: shared });
  await app.modelDisplayNames.setAccountScope('me');
  view.syncRemoteAgentCatalogs();
  assert.equal(view.card(), 'Sonnet 5.6');
  Object.assign(share, { status: 'loading', payload: undefined });
  view.syncRemoteAgentCatalogs();
  assert.equal(view.card(), 'Sonnet 5.6');
});

test('a pending model of the controlled computer uses that computer\'s own name', () => {
  const { view } = task({ intent: { ...shared, agentDeviceId: undefined } });
  assert.equal(view.card(), 'Host Sonnet');
  assert.equal(view.pill(), 'v139_model_pending_send · Host Sonnet');
});

test('a model the computer queued itself is named in the pending card', () => {
  const { view } = task({ runtimePending: { profile: { agentKind: 'claude-code', model: 'claude-sonnet-5-6', providerId: 'anthropic', effort: '', fastMode: false, fastModeTier: '' } } });
  assert.equal(view.card(), 'Host Sonnet');
  assert.equal(view.pill(), 'GPT-6-Luna');
});

test('a model missing from a loaded catalog still shows its id', () => {
  const { view } = task({ intent: { ...shared, model: 'claude-unlisted' } });
  view.syncRemoteAgentCatalogs();
  assert.equal(view.card(), 'claude-unlisted');
});
