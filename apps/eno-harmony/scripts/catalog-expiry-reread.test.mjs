// Tier 1. Staying in a task past the catalog deadline rereads it and keeps the model and permission controls usable.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import test from 'node:test';

const read = path => readFileSync(new URL('../entry/src/main/ets/' + path + '.ets', import.meta.url), 'utf8');
const lease = read('core/tasks/CatalogDisplayLease').replace(/^import .*$/gm, '').replace(/^export /gm, '');
const MINUTE = 60000;
const settle = () => new Promise(resolve => setImmediate(resolve));
const shared = ['clearCapabilityDisplay', 'clearProviderDisplay', 'retireCatalogs', 'markCatalogOffline', 'requestCatalogRefresh', 'catalogTimedOut',
  'retryExpiredCatalog', 'loadProviderModelOptions'];
const kinds = {
  TaskPage: { methods: [...shared, 'resumeMenuUsage', 'loadComposerCapabilities', 'modelEntryLocked', 'runtimeRouteLocked', 'canSwitchSessionAgent'], load: page => page.loadComposerCapabilities() },
  NewSessionPage: { methods: [...shared, 'loadRuntimeDefaults', 'canOpenModelPicker', 'runtimeRequestIsCurrent'], load: page => page.loadRuntimeDefaults('pc', 'codex') },
};

function phone(kind) {
  const source = read('pages/' + kind);
  const method = name => {
    const start = source.search(new RegExp('^  private (?:async )?' + name + '\\(', 'm'));
    return start < 0 ? '' : source.slice(start, source.indexOf('\n  }\n', start) + 5);
  };
  const prop = name => source.match(new RegExp('\\n        ' + name + ': ([\\s\\S]*?),\\n        [a-zA-Z]+:'))?.[1] ?? 'false';
  const foreground = source.match(/if \(channel === 'app-foreground'(?: && payload === true\) this\.retryExpiredCatalog\(\);|\) \{[\s\S]*?\n      \}\n)/)?.[0] ?? '';
  let now = 1000000, timers = [], serial = 0, reply = () => stamp({});
  const reads = [];
  const stamp = value => ({ ...value, providerContinuity: { stale: false, remainingMs: 30 * MINUTE } });
  const answers = {
    'maker:get-capabilities': () => stamp({ permissionModes: ['ask'], effortLevels: ['high'], availableModels: ['m'], supportsSessionAgentSwitch: true }),
    'maker:provider:list': () => stamp({ providers: [] }), 'maker:get-new-maker-defaults': () => ({}),
  };
  const answer = async channel => {
    reads.push(channel);
    const value = await answers[channel]();
    if (value instanceof Error) throw value;
    return value;
  };
  let status = 'online';
  const app = {
    moduleScope: 'm', catalogOwnerScope: 'c', appInForeground: true, auth: { cacheAccountId: 'me' }, isSharedTaskPeer: () => false, openLink: async () => {},
    client: { getStatus: () => status, hasScopedPeer: () => false, invoke: async (_device, options) => answer(options.channel) },
    pluginEngines: { updateBound() {} }, remoteAgentCatalogs: { hasReceivedCatalogs: () => false }, modelDisplayNames: { record() {} },
    privateClientStorage: { get: async () => '', set: async () => {}, remove: async () => {} },
  };
  const globals = {
    AppServices: { instance: app }, Date: class { static now() { return now; } }, systemDateTime: { TimeType: { STARTUP: 1 }, getUptime: () => now },
    setTimeout: (run, ms) => { timers.push({ id: ++serial, run, at: now + ms }); return serial; },
    clearTimeout: id => { timers = timers.filter(timer => timer.id !== id); },
    isPluginEngineSession: () => false, parseChoiceOptions: rows => rows, parseModelOptions: rows => rows, readBool: (raw, key) => raw[key] === true,
    providerCatalogUnavailable: () => false, isTransientRemoteError: () => true, parseModelVisibilityOverrides: () => new Map(),
    parseProviderModelOptions: () => [{ id: 'm' }], hasProviderCatalog: value => Array.isArray(value?.providers), remoteAgentLocationSupported: () => true,
    ProviderListOptions: class {}, DlInvokeOptions: class {}, unwrapInvokeResult: value => value, isOrcaAgentSession: () => false,
    supportsSessionAgentSwitch: (_session, supported) => supported, runtimeRouteNeedsRemoteCatalog: () => true, runtimeDefaultsScope: () => 'scope',
    RelayRoute: { instance: { cacheScope: () => 'me' } }, readNewSessionRuntimeDefaults: async read => { await read(); return null; },
    pickNewSessionRuntime: () => ({ model: 'm', providerId: 'p', effort: 'high', fastMode: false, fastModeTier: '' }), hasPickerRoutes: () => false,
    harmonyV12String: (_context, key) => key, hilog: { warn() {} }, reconcileModelEffort: (_model, effort) => effort,
  };
  const { Page, CatalogDisplayLease, CatalogRefreshGate } = Function(...Object.keys(globals), stripTypeScriptTypes(lease + '\nclass Page {'
    + kinds[kind].methods.map(method).join('\n') + '\ncontrols() { return { ready: ' + prop('toolbarReady') + ', permission: ' + prop('hasPermissionOptions')
    + ', model: ' + prop('hasModelOptions') + ', locked: ' + prop('runtimeRouteLocked') + ' }; }\npush(channel, payload) { ' + foreground + ' }\n}', { mode: 'transform' })
    + '\nreturn { Page, CatalogDisplayLease, CatalogRefreshGate };')(...Object.values(globals));
  const page = Object.assign(new Page(), {
    capabilityLease: new CatalogDisplayLease(), providerLease: new CatalogDisplayLease(), catalogRefresh: new CatalogRefreshGate(), catalogExpired: false,
    catalogWasOffline: false, permissionOptions: [], modelOptions: [], effortOptions: [], providerModelOptions: [], providerModelAgent: '',
    modelVisibilityOverrides: new Map(), composerModelPopupOpen: false, contextSheetOpen: false, deviceId: 'pc', sessionId: 's', selectedDeviceId: 'pc',
    selectedAgentKind: 'codex', getUIContext: () => ({ getHostContext() {} }), syncTaskRead() {}, resetRemoteDiscovery() {}, invalidatePluginVerification() {},
    composerCapabilitiesGeneration: 0, providerCatalogGeneration: 0, pluginPickerGeneration: 0, modelCapabilityReads: new Map(), detailMounted: true, paneActive: true,
    deviceDisabled: false, receivedCatalogPushKey: '', session: () => ({ agentKind: 'codex', source: '' }), agentKindForCapability: () => 'codex',
    invokeContextRpc: answer, currentAgentTab: () => 'codex', loadForkCapability: async () => {}, loadSideChats: async () => {}, loadPendingAgentSwitchIntent: async () => {},
    refreshRemoteAgentCatalogs() {}, capabilityHasNativePlan: () => false, capabilityHasLegacyPlan: () => false, syncComposerContextState() {},
    currentAgentDeviceId: () => null, currentModelSelectionHint: () => undefined, onWorkerSheetCatalogChanged() {}, isCurrentPageLifecycle: () => true,
    agentLocationMovable() { return this.sessionAgentSwitchSupported; }, visibleModelOptions() { return this.providerModelOptions; }, currentModelLabel: () => 'M',
    pageActive: true, runtimeLoadGeneration: 0, providerReadGeneration: 0, remoteDiscoveryGeneration: 0, runtimeCatalogScope: 'scope', canCreateOnDevice: () => true,
    verifyRecoveredPlugin: async () => {}, currentRuntimeScope: () => 'scope', runtimeChoices: { read: () => null }, applyPendingEditRuntime() {},
    parseRuntimeChoices: rows => rows, parseProviderModelOptions: () => [{ id: 'm' }], latestSessionForAgent: () => undefined, hasPluginTarget: () => false,
    findModelOption: () => undefined, choiceExists: (rows, id) => rows.includes(id), hostModelNeedsReselection: () => false, routingSnapshot: {},
  });
  return { page, reads, answers, app, stamp, offline: () => { status = 'offline'; },
    async pass(ms) {
      const end = now + ms;
      for (;;) {
        const next = timers.filter(timer => timer.at <= end).sort((a, b) => a.at - b.at)[0];
        if (!next) break;
        timers = timers.filter(timer => timer !== next);
        now = Math.max(now, next.at);
        next.run();
        await settle();
      }
      now = end;
      await settle();
    },
    count: channel => reads.filter(row => row === channel).length };
}
const usable = { ready: true, permission: true, model: true, locked: false };

for (const [kind, { load }] of Object.entries(kinds)) {
  test(kind + ' rereads the expired catalogs once and keeps its controls while waiting', async () => {
    const t = phone(kind);
    await load(t.page);
    await settle();
    assert.deepEqual(t.page.controls(), usable);
    const slow = Promise.withResolvers();
    const capabilities = t.answers['maker:get-capabilities'];
    t.answers['maker:get-capabilities'] = () => slow.promise;
    await t.pass(31 * MINUTE);
    assert.deepEqual([t.count('maker:get-capabilities'), t.page.permissionOptions], [2, []]);
    assert.deepEqual(t.page.controls(), usable);
    slow.resolve(capabilities());
    await t.pass(1000);
    assert.deepEqual([t.count('maker:get-capabilities'), t.count('maker:provider:list')], [2, 2]);
    assert.deepEqual([t.page.permissionOptions, t.page.providerModelOptions, t.page.catalogExpired], [['ask'], [{ id: 'm' }], false]);
    assert.deepEqual(t.page.controls(), usable);
  });

  test(kind + ' does not repeat a failed reread until the app returns or a picker is opened', async () => {
    const t = phone(kind);
    await load(t.page);
    t.answers['maker:get-capabilities'] = t.answers['maker:provider:list'] = () => new Error('timeout');
    await t.pass(31 * MINUTE);
    assert.equal(t.count('maker:get-capabilities'), 2);
    assert.deepEqual(t.page.controls(), usable);
    await t.pass(3 * 60 * MINUTE);
    assert.equal(t.count('maker:get-capabilities'), 2);
    t.page.push('app-foreground', true);
    await t.pass(1000);
    assert.equal(t.count('maker:get-capabilities'), 3);
    t.page.retryExpiredCatalog();
    t.page.retryExpiredCatalog();
    await t.pass(1000);
    assert.equal(t.count('maker:get-capabilities'), 4);
  });

  test(kind + ' waits for the foreground or the connection before rereading', async () => {
    const hidden = phone(kind);
    await load(hidden.page);
    hidden.app.appInForeground = false;
    await hidden.pass(31 * MINUTE);
    assert.equal(hidden.count('maker:get-capabilities'), 1);
    hidden.app.appInForeground = true;
    hidden.page.push('app-foreground', true);
    await hidden.pass(1000);
    assert.equal(hidden.count('maker:get-capabilities'), 2);
    assert.equal(hidden.page.catalogExpired, false);

    const offline = phone(kind);
    await load(offline.page);
    offline.offline();
    offline.page.markCatalogOffline();
    await offline.pass(31 * MINUTE);
    assert.equal(offline.count('maker:get-capabilities'), 1);
  });

  test(kind + ' does not reread or keep controls after access is withdrawn', async () => {
    const t = phone(kind);
    await load(t.page);
    t.page.retireCatalogs();
    await t.pass(31 * MINUTE);
    assert.equal(t.count('maker:get-capabilities'), 1);
    assert.equal(t.page.controls().permission, false);
  });

  test(kind + ' does not loop on a host that has no trust time left', async () => {
    const t = phone(kind);
    await load(t.page);
    for (const channel of ['maker:get-capabilities', 'maker:provider:list']) {
      const answer = t.answers[channel];
      t.answers[channel] = () => ({ ...answer(), providerContinuity: { stale: true, remainingMs: 0 } });
    }
    await t.pass(3 * 60 * MINUTE);
    assert.equal(t.count('maker:get-capabilities'), 2);
  });
}
