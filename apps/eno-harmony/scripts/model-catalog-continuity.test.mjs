// Tier 1, #14296: exercise the task page's actual read handler. A timeout used to
// remove all three lists. Freeze both clocks to test the original Host deadline.
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { stripTypeScriptTypes } from 'node:module'
import test from 'node:test'

const root = new URL('../entry/src/main/ets/', import.meta.url)
const leaseSource = readFileSync(new URL('core/tasks/CatalogDisplayLease.ets', root), 'utf8')
const pageSource = readFileSync(new URL('pages/TaskPage.ets', root), 'utf8')
const methods = ['startSessionSyncOnce','loadMissingSession','retryMissingSession','effectivePermissionMode','loadComposerCapabilities', 'clearCapabilityDisplay', 'clearProviderDisplay', 'retireCatalogs', 'markCatalogOffline', 'catalogTimedOut'].map(name => {
  const start = pageSource.search(new RegExp('  private (?:async )?' + name + '\\('))
  assert.notEqual(start, -1, name)
  return pageSource.slice(start, pageSource.indexOf('\n  }', start) + 4)
}).join('\n')

function setup() {
  let now = 0
  const clock = { now: () => now }
  const app = {pluginEngines:{updateBound(){}},moduleScope:'route1/link1', catalogOwnerScope:'route1',auth:{sessionEpoch:1}};
  const code = stripTypeScriptTypes(leaseSource.replace(/^import .*$/gm, '').replace(/^export /gm, '') + '\nclass Page {' + methods + '}')
  const { Page, CatalogDisplayLease, CatalogReadTime } = Function('Date','systemDateTime','setTimeout','clearTimeout','AppServices','isPluginEngineSession','parseChoiceOptions','parseModelOptions','readBool','providerCatalogUnavailable',
    code + '\nreturn {Page,CatalogDisplayLease,CatalogReadTime}')(clock, { TimeType: {STARTUP: 1}, getUptime: clock.now }, () => 1, () => {},
    {instance:app}, () => false, rows => rows, rows => rows, (raw,key) => raw[key] === true, () => false)
  const page = new Page()
  const lease = new CatalogDisplayLease()
  const display = {permissionModes:['ask'],effortLevels:['high'],availableModels:['m']}
  let response = display
  Object.assign(page, {capabilityLease:lease,providerLease:new CatalogDisplayLease(),catalogRefresh:{reset(){}},
    modelCapabilityReads:new Map(),composerCapabilitiesGeneration:0,deviceId:'A',session:()=>({}),agentKindForCapability:()=> 'codex',
    invokeContextRpc:async()=>{if(response instanceof Error) throw response;return response}, currentAgentTab:()=> 'codex',
    // Independent fork/side-chat reads do not share this fixture's catalogue response.
    loadForkCapability:async()=>{},loadSideChats:async()=>{},
    loadProviderModelOptions:async()=>{},loadPendingAgentSwitchIntent:async()=>{},refreshRemoteAgentCatalogs(){},
    capabilityHasNativePlan:()=>false,capabilityHasLegacyPlan:()=>false,syncComposerContextState(){}})
  return {page,lease,CatalogReadTime,display,app,at:t=>{now=t},reply:value=>{response=value}}
}

test('short read failure keeps the three lists until the original host expiry', async () => {
  const t=setup();t.reply({...t.display,providerContinuity:{stale:false,remainingMs:40}})
  await t.page.loadComposerCapabilities();t.at(30);t.reply(Error('timeout'));await t.page.loadComposerCapabilities()
  assert.deepEqual([t.page.modelOptions,t.page.effortOptions,t.page.permissionOptions],[['m'],['high'],['ask']]);t.at(41)
  assert.equal(t.lease.retain(),false);assert.deepEqual([t.page.modelOptions,t.page.effortOptions,t.page.permissionOptions],[[],[],[]])
})

test('explicit revocation immediately retires a remembered display; an offline legacy read cannot renew 30 minutes', async () => {
  const t=setup();await t.page.loadComposerCapabilities();t.at(100);t.reply(Error('[ACCESS_REVOKED] removed'));await t.page.loadComposerCapabilities()
  assert.deepEqual(t.page.modelOptions,[]);t.reply(t.display);await t.page.loadComposerCapabilities();t.at(1200000);t.reply(Error('offline'));await t.page.loadComposerCapabilities()
  assert.deepEqual(t.page.modelOptions,['m']);t.at(1800101);assert.equal(t.lease.retain(),false);assert.deepEqual(t.page.modelOptions,[])
})

// Use the production tunnel decoder: Desktop wraps the business code in an IPC_ERROR envelope.
test('real IPC_ERROR envelopes evict only explicit catalogue access errors', async () => {
  const source = readFileSync(new URL('core/tasks/TaskStore.ets',root),'utf8');
  const start = source.indexOf('export function unwrapInvokeResult(');
  const decoder = source.slice(start,source.indexOf('\n}',start)+2).replace('export ', '');
  const unwrap = Function('readStr',stripTypeScriptTypes(decoder)+';return unwrapInvokeResult')((r,k)=>r[k]);
  for (const [message,evict] of [['[REMOTE_AGENT_PROVIDER_NOT_ALLOWED] denied',true],
    ['[REMOTE_AGENT_SHARE_UNAVAILABLE] denied',true],['REMOTE_DISABLED',true],
    ['[DEVICE_OFFLINE] previous error [ACCESS_REVOKED]',false],['[NOT_REVOKED] transient',false]]) {
    const t=setup();await t.page.loadComposerCapabilities();
    t.page.invokeContextRpc = async () => unwrap({v:1,kind:'invoke-result',payload:{ok:false,error:{code:'IPC_ERROR',message}}});
    await t.page.loadComposerCapabilities();assert.deepEqual(t.page.modelOptions,evict ? [] : ['m'],message);
  }
});

// The target may be absent or already online with remote control disabled when the form first opens.
// Drive both readiness gates, including a peer announcement before the local socket reconnects.
test('a newly creatable target rereads once after both the peer and socket are ready', async () => {
  const source = readFileSync(new URL('pages/NewSessionPage.ets',root),'utf8');
  const names = ['syncCatalogPresence','requestCatalogRefresh','canCreateOnDevice','markCatalogOffline','invalidatePluginVerification'];
  const body = names.map(name=>{
    const i=source.indexOf('  private '+name+'(');
    assert.notEqual(i,-1,name);return source.slice(i,source.indexOf('\n  }',i)+4);
  }).join('\n');
  let status = 'connecting', queued;
  const AppServices = {instance:{client:{getStatus:()=>status}}};
  const Page = Function('AppServices',stripTypeScriptTypes('class Page {'+body+'}')+';return Page')(AppServices);
  for (const initial of [[],[{deviceId:'A',online:true,remoteControlEnabled:false}]]) {
    let reads = 0;
    status = 'connecting'; queued = undefined;
    const page = Object.assign(new Page(),{pageActive:true,devices:initial,selectedDeviceId:'A',selectedAgentKind:'codex',
      capabilityLease:{retain(){}},providerLease:{retain(){}},catalogRefresh:{reset(){},request(fn){queued=fn}},
      loadRuntimeDefaults:async()=>{reads++}});
    page.syncCatalogPresence();
    page.devices=[{deviceId:'A',online:true,remoteControlEnabled:true}];page.syncCatalogPresence();
    await queued();assert.equal(reads,0);assert.equal(page.catalogWasOffline,true);
    status='online';if(page.catalogWasOffline)page.requestCatalogRefresh();await queued();
    assert.equal(reads,1);assert.equal(page.catalogWasOffline,false);
  }
});

// A link reconnect keeps the same authority, whereas an account/relay change cannot reuse its data.
test('capability flags survive a reconnect but are retired on a relay switch', async () => {
  const t=setup();
  t.reply({...t.display, supportsRemoteModelWindowRebuild:true, supportsOrcaAgentRelocation:true,
    supportsOrcaRemoteWorkerAgentRelocation:true});
  await t.page.loadComposerCapabilities();
  const flags=()=>[t.page.remoteModelWindowRebuildSupported,t.page.orcaRelocationSupported,t.page.remoteWorkerRelocationSupported];
  t.app.moduleScope='route1/link2';t.reply(Error('offline'));await t.page.loadComposerCapabilities();
  assert.deepEqual(flags(),[true,true,true]);
  t.app.moduleScope='route2/link3';t.app.catalogOwnerScope='route2';await t.page.loadComposerCapabilities();
  assert.deepEqual(flags(),[false,false,false]);assert.deepEqual(t.page.permissionOptions,[]);
});

test('switching computers clears the old model prompt as the next default is restored', async () => {
  const source = readFileSync(new URL('pages/NewSessionPage.ets', root), 'utf8')
  const methods = ['resetRemoteDiscovery', 'resetRuntimeDefaults', 'loadRuntimeDefaults'].map(name => {
    const start = source.search(new RegExp('  private (?:async )?' + name + '\\('))
    assert.notEqual(start, -1)
    return source.slice(start, source.indexOf('\n  }', start) + 4)
  }).join('\n')
  const deps = {
    readNewPermission: async () => '', startingPermission: (_, __, previous) => previous,
    AppServices: {instance: {auth: {}, privateClientStorage: {get: async () => JSON.stringify({model:'DeepSeek V4.1 Flash 1017'})}}},
    harmonyV12String: (_, key) => key, RelayRoute: {instance: {cacheScope() {}}},
    runtimeDefaultsScope: (_, device) => device, hostDraftRuntimeFromDefaults: value => value
  }
  const Page = Function(...Object.keys(deps), stripTypeScriptTypes('class Page {' + methods + '}') + ';return Page')(...Object.values(deps))
  const page = Object.assign(new Page(), {
    runtimeLoadGeneration: 1, remoteDiscoveryGeneration: 0, remoteAgentRevision: 0,
    runtimeCatalogScope: 'eno-home', error: 'v132_model_required',
    capabilityLease: {begin() {}}, providerLease: {clear() {}}, runtimeChoices: {read: () => null},
    canCreateOnDevice: () => false, runtimeRequestIsCurrent: () => true,
    hasPluginTarget: () => false, getUIContext: () => ({ getHostContext() {} })
  })
  await page.loadRuntimeDefaults('fino', 'codex')
  assert.equal(page.model, 'DeepSeek V4.1 Flash 1017')
  assert.equal(page.error, '')
  for (const reason of ['v132_model_reselection_required','v131_catalog_retry','v132_defaults_loading']) {
    page.error = reason
    page.resetRuntimeDefaults()
    assert.equal(page.error, '')
  }
  page.error = 'incoming_share_failed'
  await page.loadRuntimeDefaults('eno-home', 'codex')
  assert.equal(page.error, 'incoming_share_failed')
})

test('task share catalogs read once on uncached entry, then only for an open picker or pending move', () => {
  const source = readFileSync(new URL('pages/TaskPage.ets', root), 'utf8')
  const methods = ['receivedCatalogEntryKey', 'refreshRemoteAgentCatalogs'].map(name => {
    const start = source.indexOf('  private ' + name + '(')
    return source.slice(start, source.indexOf('\n  }', start) + 4)
  }).join('\n')
  const hosts = []
  let cached = false
  const store = { cachedDeviceIds: () => [], refresh() {}, hasReceivedCatalogs: () => cached,
    refreshReceived(host) { hosts.push(host) } }
  const app = { remoteAgentCatalogs: store, client: { getStatus: () => 'online' }, tasks: { deviceList: [] },
    isSharedTaskPeer: () => false }
  const Page = Function('AppServices', 'selectRemoteAgentDevices',
    stripTypeScriptTypes('class Page {' + methods + '}') + ';return Page')({ instance: app }, () => [])
  let next = 'share:current'
  const page = Object.assign(new Page(), { deviceId: 'home', sessionId: 'first', pageLifecycleGeneration: 1, initialReceivedCatalogKey: '',
    currentAgentDeviceId: () => 'share:current',
    nextAgentDeviceId: () => next, agentLocationMovable: () => true, canSwitchSessionAgent: () => true,
    v12String: () => '', syncRemoteAgentCatalogs() {} })
  page.refreshRemoteAgentCatalogs(false)
  page.refreshRemoteAgentCatalogs(false)
  assert.deepEqual(hosts, ['home'])
  page.pageLifecycleGeneration++
  cached = true
  page.refreshRemoteAgentCatalogs(false)
  cached = false
  page.refreshRemoteAgentCatalogs(false)
  assert.deepEqual(hosts, ['home'])
  page.sessionId = 'second'
  page.refreshRemoteAgentCatalogs(false)
  page.deviceId = 'work'
  page.refreshRemoteAgentCatalogs(false)
  page.refreshRemoteAgentCatalogs(true)
  next = 'share:pending'
  page.refreshRemoteAgentCatalogs(false)
  assert.deepEqual(hosts, ['home', 'home', 'work', 'work', 'work'])
})

test('pushed share invalidations coalesce and refresh only the foreground session that received them', async () => {
  const source = readFileSync(new URL('pages/TaskPage.ets', root), 'utf8')
  const methods = ['receivedCatalogEntryKey', 'requestCatalogRefresh'].map(name => {
    const start = source.indexOf('  private ' + name + '(')
    return source.slice(start, source.indexOf('\n  }', start) + 4)
  }).join('\n')
  let timer, reads = 0
  const app = { appInForeground: true, client: { getStatus: () => 'online' },
    remoteAgentCatalogs: { hasReceivedCatalogs: () => false, refreshReceived() { reads++ } },
    isSharedTaskPeer: () => false }
  const gate = leaseSource.slice(leaseSource.indexOf('export class CatalogRefreshGate')).replace('export class', 'class')
  const { Page, CatalogRefreshGate } = Function('AppServices', 'setTimeout',
    stripTypeScriptTypes(gate + '\nclass Page {' + methods + '}') + ';return {Page, CatalogRefreshGate}')(
    { instance: app }, (fn, ms) => { assert.equal(ms, 50); assert.equal(timer, undefined); timer = fn; return 1 })
  const page = Object.assign(new Page(), { deviceId: 'home', sessionId: 'one', pageLifecycleGeneration: 1,
    catalogRefresh: new CatalogRefreshGate(), detailMounted: true, paneActive: true,
    currentAgentDeviceId: () => 'share:current', loadComposerCapabilities: async () => {} })
  const flush = async () => {
    const pending = timer
    timer = undefined
    pending()
    await Promise.resolve()
    await Promise.resolve()
  }
  page.requestCatalogRefresh()
  page.requestCatalogRefresh(true)
  page.requestCatalogRefresh(true)
  assert.equal(reads, 0)
  await flush()
  assert.equal(reads, 1)
  page.requestCatalogRefresh(true)
  page.sessionId = 'two'
  await flush()
  assert.equal(reads, 1)
  page.requestCatalogRefresh(true)
  app.appInForeground = false
  await flush()
  assert.equal(reads, 1)
})

for(const mode of ['roster','cached','leave','offline','failed','race','reconnect','provider','permission'])test('companion controls use verified session metadata: '+mode,async()=>{
 const {app,page:p,display}=setup()
 const full={id:'s',source:'bot',agentKind:'claude-code',model:'m',permissionMode:'bypassPermissions'}
 let revision=0,link='link'
 const cached=['cached','reconnect','provider','permission'].includes(mode)
 let row=cached?{...full,permissionMode:'ask',model:'old',providerId:mode==='provider'?'old':''}:{id:'s',source:'bot',agentKind:'',permissionMode:''}
 let linked=mode!=='offline'
 const pending=Promise.withResolvers(),reads=[],kinds=[]
 Object.assign(app,{client:{connectionIdentity:()=>link},isSharedTaskPeer:()=>false,hasDeviceLink:()=>linked,
  inputQueue:{activateSession(){},refreshThenPumpConnection(){}},goals:{refresh(){}},interactions:{activateSession(){},refreshPending(){}},
  tasks:{completedSessionLoad:()=>revision,async loadSession(...args){
   reads.push(args)
   await pending.promise
   if(mode==='failed'||(mode==='race'&&reads.length===1)){revision++;return}
   return row={...full,providerId:'',model:mode==='permission'?'old':'m'}
  }}})
 Object.assign(p,{session:()=>row,sessionId:'s',paneActive:true,paneAccountEpoch:1,pageLifecycleGeneration:1,
  beginInitialLoad(){},loadTurnChanges(){},syncSessionTitle(){},isCurrentPageLifecycle:g=>p.pageLifecycleGeneration===g,
  agentKindForCapability:s=>s.agentKind,invokeContextRpc:async(_,args)=>{kinds.push(args[0]);return args[0]?{...display,supportsSessionAgentSwitch:true}:undefined}})
 p.startSessionSyncOnce()
 if(mode==='offline'){assert.deepEqual(reads,[]);linked=true}
 if(!cached){
  assert.deepEqual(kinds,[])
  assert.equal(p.effectivePermissionMode(),'')
  void p.loadMissingSession()
  if(mode==='leave'){p.pageLifecycleGeneration++;p.paneActive=false}
 }
 pending.resolve()
 await new Promise(setImmediate)
 p.retryMissingSession()
 await new Promise(setImmediate)
 revision++
 p.retryMissingSession()
 if(mode==='reconnect')link='new'
 await p.loadMissingSession()
 assert.equal(reads.length,['failed','race','reconnect'].includes(mode)?2:1)
 if(mode==='leave'||mode==='failed')return assert.deepEqual(kinds,[])
 assert.deepEqual(kinds,mode==='provider'?['claude-code','claude-code']:['claude-code'])
 assert.equal(row.model,mode==='permission'?'old':'m')
 assert.deepEqual([p.composerToolbarReady,p.effectivePermissionMode(),p.permissionOptions,p.modelOptions,p.sessionAgentSwitchSupported],
  [true,'bypassPermissions',['ask'],['m'],true])
})
