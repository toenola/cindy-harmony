// Tier 1. A shared model keeps its name, and a new pick shows at once, while the shared catalog comes and goes.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import test from 'node:test';

const read = path => readFileSync(new URL('../entry/src/main/ets/' + path + '.ets', import.meta.url), 'utf8');
const ets = path => read(path).replace(/^import [\s\S]*?;$/gm, '').replace(/^export /gm, '');
const page = read('pages/TaskPage');
const method = name => {
  const start = page.search(new RegExp('^  private (?:async )?' + name + '\\(', 'm'));
  return start < 0 ? '' : page.slice(start, page.indexOf('\n  }\n', start) + 5);
};
const pill = page.match(/modelLabel: (pendingSessionModelLabel\([\s\S]*?\)),\n\s*effortLabel/)[1];
const card = page.match(/Text\((this\.pendingModelLabel\(\))\)\n/)[1];
const empty = page.match(/Text\((this\.contextRpcBusy.*'v160_task_no_models'\))\)\n/)[1];
const watchNames = page.match(/this\.unsubs\.push\(AppServices\.instance\.modelDisplayNames\.onRestored\(.*\n/)?.[0] ?? '';
const agentId = page.slice(page.indexOf('function modelAgentId('), page.indexOf('\n}', page.indexOf('function modelAgentId(')) + 2);
const { isTransientRemoteError } = await import('data:text/javascript,' + encodeURIComponent(
  readFileSync(new URL('../entry/src/main/ets/core/tasks/homeActions.js', import.meta.url), 'utf8')));
const models = read('core/tasks/TaskModels');
const store = read('core/tasks/TaskStore');
const unwrapAt = store.indexOf('export function unwrapInvokeResult(');
const methods = ['syncComposerContextState', 'effectivePermissionMode', 'agentKindForCapability', 'composerEngineKind', 'effectiveEffort', 'currentModelOption', 'currentModelLabel', 'pendingModelLabel', 'syncRemoteAgentCatalogs', 'recordMemberModelNames', 'refreshRemoteAgentCatalogs',
  'receivedCatalogEntryKey', 'nextAgentDeviceId', 'currentAgentDeviceId', 'loadPendingAgentSwitchIntent', 'loadProviderModelOptions',
  'clearProviderDisplay', 'selectComposerModel', 'optionAgentDeviceId', 'effectiveModelId', 'effectiveProviderId', 'shownShareCatalog',
  'retryShownShare', 'selectPickerSource'];
const code = [ets('core/tasks/ModelSpeed'), models.slice(models.indexOf('// ─── 通用读取')).replace(/^export /gm, ''),
  ets('core/ComposerCatalog'), ets('core/tasks/CatalogDisplayLease'), ets('core/plugin-engines/PluginEngines'),
  store.slice(unwrapAt, store.indexOf('\n}', unwrapAt) + 2).replace('export ', ''), ets('core/tasks/RemoteAgentCatalogs'),
  ets('core/tasks/SessionAgentSwitch'), ets('core/tasks/ModelDisplayNameCache'), ets('core/model-routing/ModelPickerPresentation'),
  ets('core/model-routing/ModelSourceRail'), agentId,
  'class Page {' + methods.map(method).join('\n') + '\npill() { return ' + pill + '; }\ncard() { return ' + card + '; }\nempty() { return '
    + empty + '; }\nwatchNames() { ' + watchNames + ' }\n}'].join('\n');

const MINUTE = 60000;
const settle = () => new Promise(resolve => setImmediate(resolve));
const provider = (agent, models) => ({ providers: [{ id: agent === 'codex' ? 'openai' : 'anthropic', name: 'P', connected: true,
  remoteInvocationEnabled: true, agents: [agent], models: { [agent]: models.map(([id, name]) => ({ id, name })) } }] });
const claude = [['claude-sonnet-5-6', 'Sonnet 5.6'], ['claude-opus-5-5', 'Opus 5.5']];
const catalog = (remainingMs = 10 * MINUTE) => ({ ...provider('claude-code', claude), providerContinuity: { stale: false, remainingMs } });
const share = (value, more = {}) => ({ shareId: 'one', agentDeviceId: 'share:one', providerId: 'anthropic', providerLabel: 'Anthropic',
  owner: { displayName: 'Ann' }, status: 'active', hostOnline: true, catalog: value, ...more });

function phone(disk = new Map()) {
  let now = 1000000, timers = [];
  const calls = [], toasts = [], replies = {
    'maker:provider-share:received-catalogs': () => ({ ready: true, shares: [share(catalog())] }),
    'maker:provider:list': () => provider('codex', [['gpt-6-luna', 'GPT-6-Luna']]),
    'maker:get-session-agent-switch-intent': () => null,
    'maker:model-catalog:read': () => ({ ok: true }),
  };
  const answer = async (channel, args) => {
    calls.push([channel, ...args]);
    const value = await replies[channel]?.(...args);
    if (value instanceof Error) throw value;
    return value;
  };
  const app = {
    isSharedTaskPeer: () => false, tasks: { deviceList: [] }, client: { getStatus: () => 'online', hasScopedPeer: () => false },
    pluginEngines: { updateBound() {} }, moduleScope: 'm', catalogOwnerScope: 'c',
  };
  const clock = class { static now() { return now; } };
  const globals = {
    AppServices: { instance: app }, Date: clock, systemDateTime: { TimeType: { STARTUP: 1 }, getUptime: () => now },
    setTimeout: (run, ms) => { const id = timers.length + 1; timers.push({ id, run, at: now + ms }); return id; },
    clearTimeout: id => { timers = timers.filter(timer => timer.id !== id); },
    WorkspacePreferenceStorage: class { get = async (key, fallback) => disk.get(key) ?? fallback; set = async (key, value) => { disk.set(key, value); }; },
    normalizeTaskTags: rows => rows, pluginHistory: () => undefined, isTransientRemoteError, DlInvokeOptions: class {},
    uiToast: (_, text) => toasts.push(text), pendingInteractionsBlockRemoteComposer: () => false, uiFontSize: size => size,
    orcaCatalogModelName: () => '',
  };
  const api = Function(...Object.keys(globals), stripTypeScriptTypes(code, { mode: 'transform' })
    + '\nreturn { Page, ModelDisplayNameCache, RemoteAgentCatalogStore, RemoteSession, CatalogDisplayLease, remoteAgentModelOptions, addReceivedShareTiles };')(...Object.values(globals));
  app.modelDisplayNames = new api.ModelDisplayNameCache();
  app.remoteAgentCatalogs = new api.RemoteAgentCatalogStore();
  app.remoteAgentCatalogs.attach({ invoke: async (_host, options) => ({ payload: { ok: true, result: await answer(options.channel, options.args) } }) }, async () => {}, () => 'me');
  const session = Object.assign(new api.RemoteSession(), { id: 's', agentKind: 'claude-code', model: 'claude-sonnet-5-6', providerId: 'anthropic', agentDeviceId: 'share:one' });
  const view = Object.assign(new api.Page(), {
    deviceId: 'pc', sessionId: 's', session: () => session, currentAgentTab: () => 'claude-code', composerAgentKind: () => 'claude-code',
    v12String: key => key, taskCopy: key => key, pendingAgentSwitchIntent: null, remoteAgentCatalogList: [],
    remoteAgentRevision: 0, remoteAgentDevices: [], pageLifecycleGeneration: 1, initialReceivedCatalogKey: '', agentSwitchReadGeneration: 0,
    agentSwitchWriteGeneration: 0, providerCatalogGeneration: 0, providerLease: new api.CatalogDisplayLease(), modelVisibilityOverrides: new Map(),
    modelNameCatalogReady: false, modelNameCatalogFailed: false, providerModelOptions: [], providerModelAgent: '', pickerModelSearch: '',
    pickerSourceFilter: '', pickerRetriedShare: '', modelAgentTab: 'claude-code', pendingInteractions: [], sessionAgentSwitchSupported: true,
    remoteModelWindowRebuildSupported: true, contextRpcBusy: false, routingSession: { binding: null }, safetyRetry: { capture: () => null, cancel() {} },
    modelPickerScroller: { scrollTo() {} }, composerModelPopupOpen: false,
    agentLocationMovable: () => true, canSwitchSessionAgent: () => true, onWorkerSheetCatalogChanged() {}, refreshModelQuotas: async () => {},
    isCurrentPageLifecycle: () => true, currentModelSelectionHint: () => undefined, invokeContextRpc: answer, runtimeRouteLocked: () => false,
    isCreationBlockingRemoteOps: () => false, syncSafetyRetry() {}, cancelRoutingSelection() {}, finishSafetySwitch() {}, getUIContext: () => ({}),
    modelOptionIsCurrent: () => false, visibleFastModeCapability: () => false, modelEffortForRow: () => '', modelFastForRow: () => false,
    modelFastTierForRow: () => '', modelRuntimeKey: () => 'key', returnToComposerAfterModelSheet() {}, invokeFailureText: error => String(error),
    retireCatalogs() {}, dispatchWorkers: [], modelNamesRevision: 0, unsubs: [], catalogExpired: false,
  });
  const render = () => { view.pill(); view.card(); };
  view.watchNames();
  view.visibleModelOptions = () => api.remoteAgentModelOptions(view.remoteAgentCatalogList, 'claude-code', undefined, null);
  app.remoteAgentCatalogs.onChanged(() => { view.syncRemoteAgentCatalogs(); render(); });
  return { view, app, session, calls, toasts, replies, disk, api,
    async open() { await app.modelDisplayNames.setAccountScope('me'); view.refreshRemoteAgentCatalogs(false); await settle(); render(); },
    async pass(ms) {
      now += ms;
      const due = timers.filter(timer => timer.at <= now);
      timers = timers.filter(timer => timer.at > now);
      due.forEach(timer => timer.run());
      await settle();
    },
    async pend(intent) { replies['maker:get-session-agent-switch-intent'] = () => intent; await view.loadPendingAgentSwitchIntent(); render(); },
    async readHost(agent) { await view.loadProviderModelOptions(agent); render(); },
    option: id => api.remoteAgentModelOptions(view.remoteAgentCatalogList, 'claude-code', undefined, null).find(row => row.id === id),
    count: channel => calls.filter(call => call[0] === channel).length,
  };
}
const opus = { targetAgentKind: 'claude-code', model: 'claude-opus-5-5', providerId: 'anthropic', agentDeviceId: 'share:one' };
const luna = { targetAgentKind: 'codex', model: 'gpt-6-luna', providerId: 'openai', agentDeviceId: null };

test('the current and the pending shared models keep their names after the shared catalog expires', async () => {
  const t = phone();
  await t.open();
  assert.equal(t.view.pill(), 'Sonnet 5.6');
  await t.pend(opus);
  await t.pass(11 * MINUTE);
  assert.equal(t.view.remoteAgentCatalogList[0].payload, undefined);
  assert.equal(t.view.currentModelLabel(), 'Sonnet 5.6');
  assert.equal(t.view.pill(), 'v139_model_pending_send · Opus 5.5');
  assert.equal(t.view.card(), 'Opus 5.5');
});

test('a shared model staged from another engine keeps its name after the catalog expires', async () => {
  const t = phone();
  Object.assign(t.session, { agentKind: 'codex', model: 'gpt-6-luna', providerId: 'openai', agentDeviceId: '' });
  t.view.currentAgentTab = () => 'codex';
  t.view.composerModelPopupOpen = true;
  await t.app.modelDisplayNames.setAccountScope('me');
  t.view.refreshRemoteAgentCatalogs(true);
  await settle();
  await t.pend(opus);
  await t.pass(11 * MINUTE);
  assert.equal(t.view.card(), 'Opus 5.5');
});

test('a cold start names shared models while the computer has not returned their catalog', async () => {
  const before = phone();
  await before.open();
  await before.pend(opus);
  await settle();
  for (const reply of [() => new Promise(() => {}), () => new Error('[INVOKE_TIMEOUT] timed out'), () => ({ ready: true, shares: [share(null)] }),
    () => ({ ready: true, shares: [share(null, { hostOnline: false })] }), () => ({ ready: false, shares: [] })]) {
    const t = phone(before.disk);
    t.replies['maker:provider-share:received-catalogs'] = reply;
    await t.open();
    assert.equal(t.view.currentModelLabel(), 'Sonnet 5.6', String(reply));
    await t.pend(opus);
    assert.equal(t.view.card(), 'Opus 5.5', String(reply));
  }
});

test('a cold start names the controlled computer\'s pending model unless its catalog read is refused', async () => {
  const before = phone();
  await before.open();
  await before.pend(luna);
  await before.readHost('claude-code');
  assert.equal(before.view.card(), 'GPT-6-Luna');
  await settle();
  for (const [message, name] of [['[DEVICE_LINK_TIMEOUT] late', 'GPT-6-Luna'], ['[CHANNEL_NOT_ALLOWED] no', 'gpt-6-luna']]) {
    const t = phone(before.disk);
    t.replies['maker:provider:list'] = () => new Error(message);
    await t.open();
    await t.pend(luna);
    await t.readHost('claude-code');
    assert.equal(t.view.card(), name, message);
  }
});

test('a large catalog of the controlled computer does not push out the name of the shared model in use', async () => {
  const before = phone();
  await before.open();
  const many = Array.from({ length: 150 }, (_, index) => ['model-' + index, 'Model ' + index]);
  before.replies['maker:provider:list'] = () => provider('claude-code', many);
  await before.readHost('claude-code');
  await settle();
  const t = phone(before.disk);
  t.replies['maker:provider-share:received-catalogs'] = () => new Error('[INVOKE_TIMEOUT] timed out');
  await t.open();
  assert.equal(t.view.currentModelLabel(), 'Sonnet 5.6');
});

test('the model in use outlives two hundred newer names', async () => {
  const names = new (phone().api.ModelDisplayNameCache)();
  await names.setAccountScope('me');
  for (let index = 0; index < 200; index++) {
    names.display('pc', 'anthropic', 'claude-code', 'claude-opus-5-6', 'Opus 5.6', false);
    names.display('pc', 'p', 'codex', 'model-' + index, 'Model ' + index, false);
  }
  assert.equal(names.display('pc', 'anthropic', 'claude-code', 'claude-opus-5-6', '', true), 'Opus 5.6');
});

test('an open task redraws its model name once the saved names are back', async () => {
  const before = phone();
  await before.open();
  await settle();
  const t = phone(before.disk);
  t.replies['maker:provider-share:received-catalogs'] = () => new Promise(() => {});
  t.view.refreshRemoteAgentCatalogs(false);
  assert.equal(t.view.currentModelLabel(), 'claude-sonnet-5-6');
  await t.app.modelDisplayNames.setAccountScope('me');
  assert.equal(t.view.modelNamesRevision, 1);
  assert.equal(t.view.currentModelLabel(), 'Sonnet 5.6');
});

test('a shared model reads its catalog again after a reconnect, once per connection', async () => {
  const t = phone();
  t.replies['maker:provider-share:received-catalogs'] = () => new Error('[INVOKE_TIMEOUT] timed out');
  await t.open();
  t.view.refreshRemoteAgentCatalogs(false);
  await settle();
  assert.equal(t.count('maker:provider-share:received-catalogs'), 1);
  t.replies['maker:provider-share:received-catalogs'] = () => ({ ready: true, shares: [share(catalog())] });
  t.app.moduleScope = 'reconnected';
  t.app.remoteAgentCatalogs.resetConnection();
  t.view.refreshRemoteAgentCatalogs(false);
  await settle();
  t.view.refreshRemoteAgentCatalogs(false);
  await settle();
  assert.equal(t.count('maker:provider-share:received-catalogs'), 2);
  assert.equal(t.view.currentModelLabel(), 'Sonnet 5.6');
});

test('a read that returns the share without its catalog keeps the models until their own deadline', async () => {
  const t = phone();
  await t.open();
  t.replies['maker:provider-share:received-catalogs'] = () => ({ ready: true, shares: [share(null)] });
  await t.pass(MINUTE);
  await t.app.remoteAgentCatalogs.refreshReceived('pc');
  assert.equal(t.view.remoteAgentCatalogList[0].status, 'ready');
  assert.equal(t.option('claude-opus-5-5').label, 'Opus 5.5');
  await t.pass(10 * MINUTE);
  assert.equal(t.view.remoteAgentCatalogList[0].status, 'error');
});

test('a loaded catalog without the model, a paused, removed or refused share show the id', async () => {
  const other = { ...provider('claude-code', [['claude-haiku-5-5', 'Haiku 5.5']]), providerContinuity: { stale: false, remainingMs: MINUTE } };
  const denied = { providers: [], providerContinuity: { stale: true, remainingMs: 0 } };
  for (const shares of [[share(other)], [share(null, { status: 'paused' })], [], [share(denied)]]) {
    const t = phone();
    await t.open();
    await t.pend(opus);
    t.replies['maker:provider-share:received-catalogs'] = () => ({ ready: true, shares });
    await t.app.remoteAgentCatalogs.refreshReceived('pc', true);
    assert.equal(t.view.currentModelLabel(), 'claude-sonnet-5-6', JSON.stringify(shares));
    assert.equal(t.view.card(), 'claude-opus-5-5', JSON.stringify(shares));
  }
  const t = phone();
  t.session.model = 'vendor/unlisted';
  await t.open();
  assert.equal(t.view.currentModelLabel(), 'unlisted');
});

test('picking another model of the same share replaces the pending model at once', async () => {
  const t = phone();
  await t.open();
  await t.pend(luna);
  await t.readHost('claude-code');
  assert.equal(t.view.pill(), 'v139_model_pending_send · GPT-6-Luna');
  t.replies['maker:set-model'] = () => {
    t.replies['maker:get-session-agent-switch-intent'] = () => ({ ...opus, agentDeviceId: undefined, sameAgentSelection: true });
    return { deferred: true, superseded: false, pendingUntilSend: true };
  };
  t.view.modelAgentTab = 'claude-code';
  await t.view.selectComposerModel(t.option('claude-opus-5-5'), false, true);
  if (t.count('maker:set-model') === 0) assert.fail(JSON.stringify([t.calls, t.toasts]));
  assert.equal(t.view.pill(), 'v139_model_pending_send · Opus 5.5');
  assert.deepEqual(t.toasts, []);
});

test('a model held back by a running turn still says when it applies', async () => {
  const t = phone();
  await t.open();
  t.replies['maker:set-model'] = () => ({ deferred: true, superseded: false, generation: 1 });
  await t.view.selectComposerModel(t.option('claude-opus-5-5'));
  assert.deepEqual(t.toasts, ['将在当前运行结束后切换模型']);
});

test('an expired share in the open picker rereads once, shows loading, then its models or the empty text', async () => {
  for (const recovers of [true, false]) {
    const t = phone();
    await t.open();
    Object.assign(t.view, { composerModelPopupOpen: true, pickerSourceFilter: JSON.stringify(['share:one', 'anthropic', '']) });
    let release;
    t.replies['maker:model-catalog:read'] = () => new Promise(resolve => { release = resolve; });
    t.replies['maker:provider-share:received-catalogs'] = () => ({ ready: true, shares: [share(recovers ? catalog() : null)] });
    await t.pass(11 * MINUTE);
    assert.equal(t.view.empty(), 'v160_task_models_loading');
    assert.deepEqual(t.calls.at(-1), ['maker:model-catalog:read', { op: 'retry-share-directory', agentDeviceId: 'share:one' }]);
    release({ ok: true });
    await settle();
    assert.equal(t.view.empty(), 'v160_task_no_models');
    assert.equal(t.option('claude-opus-5-5')?.label, recovers ? 'Opus 5.5' : undefined);
    t.view.syncRemoteAgentCatalogs();
    t.view.selectPickerSource(t.view.pickerSourceFilter);
    await settle();
    assert.equal(t.count('maker:model-catalog:read'), 1);
    if (!recovers) {
      await t.pass(10000);
      t.view.selectPickerSource(t.view.pickerSourceFilter);
      await settle();
      assert.equal(t.count('maker:model-catalog:read'), 2);
    }
  }
});

test('a closed picker, an offline share and a paused share are not reread', async () => {
  for (const [open, more] of [[false, {}], [true, { hostOnline: false }], [true, { status: 'paused' }]]) {
    const t = phone();
    t.replies['maker:provider-share:received-catalogs'] = () => ({ ready: true, shares: [share(null, more)] });
    Object.assign(t.view, { composerModelPopupOpen: open, pickerSourceFilter: JSON.stringify(['share:one', 'anthropic', '']) });
    await t.open();
    assert.equal(t.count('maker:model-catalog:read'), 0);
    assert.equal(t.view.empty(), 'v160_task_no_models');
  }
});

test('a share without its catalog keeps its provider mark in the source rail', async () => {
  const t = phone();
  t.replies['maker:provider-share:received-catalogs'] = () => ({ ready: true, shares: [share(null)] });
  await t.open();
  assert.equal(t.api.addReceivedShareTiles([], t.view.remoteAgentCatalogList, '', '')[0].mark, 'claude');
});

test('only existing remote Claude and user-added Pi sources warn about unverified windows',()=>{
  const {api}=phone()
  for(const agent of ['claude-code','codex','pi'])for(const source of ['user','builtin'])for(const host of ['','host','other']){
    const payload=provider(agent,[['m','Model']])
    payload.providers[0].source=source
    const [row]=api.remoteAgentModelOptions([{deviceId:'host',payload}],agent,undefined,null,host)
    assert.equal(row.piContextUnverified,agent==='pi'?source==='user':agent==='claude-code'&&host==='other',[agent,source,host].join('/'))
  }
})

test('restored composer refreshes its symbol and model on late task metadata without focusing the input', () => {
  const { view, session } = phone();
  const symbol = Function('$r', stripTypeScriptTypes(ets('components/ConversationComposer')
    .match(/function composerPermissionSymbol[\s\S]*?\n}/)[0]) + ';return composerPermissionSymbol;')(key => key);
  const model = 'claude-opus-5-6';
  Object.assign(session, { model, permissionMode: '', providerId: 'old', agentDeviceId: '' });
  view.visibleModelOptions = function () { return this.providerModelOptions; };
  const observed = new Set([...page.matchAll(/@State (?:private )?(\w+):/g)].map(match => match[1]));
  const deps = new Map();
  const editor = new Proxy(view, { get(target, key, receiver) {
    const value = Reflect.get(target, key, receiver);
    if (observed.has(key)) deps.set(key, value);
    return value;
  } });
  const render = () => [symbol(editor.effectivePermissionMode()), editor.pill(), editor.composerEngineKind(),
    editor.effectiveEffort(session), editor.planModeEnabled];
  view.syncComposerContextState();
  let visible = render();
  const refresh = () => {
    view.syncComposerContextState();
    if (![...deps].some(([k, value]) => view[k] !== value)) return false;
    visible = render();
    return true;
  };
  assert.deepEqual(visible.slice(0, 2), ['sys.symbol.checkmark_shield', model]);
  view.providerModelOptions = [{ id: model, label: 'Opus 5.6', agentDeviceId: '', providerId: 'anthropic' }];
  assert.equal(refresh(), true);
  Object.assign(session, { permissionMode: 'ask', providerId: 'anthropic' });
  refresh();
  assert.deepEqual(visible.slice(0, 2), ['sys.symbol.hand_raised_fingers_spread', 'Opus 5.6']);
  session.messageCount++;
  assert.equal(refresh(), false);
  session.permissionMode = 'bypassPermissions';
  refresh();
  assert.equal(visible[0], 'sys.symbol.lock_open');
  session.orcaRole = 'lead';
  assert.equal(refresh(), true);
  Object.assign(session, { agentKind: 'codex', effort: 'high', planModeEnabled: true });
  refresh();
  assert.deepEqual(visible.slice(2), ['codex', 'high', true]);
});
