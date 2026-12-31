// Tier 1, #14681/#13895/#15361/#15168: production page/store handoff with deferred uploads.
// The minimal failure is leaving the editor before an attachment or the Agent is ready.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import test from 'node:test';
import { beginSessionStart, cancelSessionStart, isInputHeldByHost, trackSessionStart } from '../entry/src/main/ets/core/tasks/homeActions.js';
const root=new URL('../entry/src/main/ets/',import.meta.url);
const source=path=>readFileSync(new URL(path,root),'utf8');
const code=path=>stripTypeScriptTypes(source(path).replace(/^import[\s\S]*?;\n/gm,'').replace(/^export /gm,''));
const gate=()=>{let resolve;const promise=new Promise(r=>{resolve=r;});return {promise,resolve};};
class Ref {url='';originalName='';base64='';mimeType='';}
class FileRef {id='';path='';name='';size=0;}
class Session {id='';workspaceKind='dialogue';agentKind='cc';agentDeviceId='';permissionMode='ask';planModeEnabled=false;}
function setup(){
 const events=[],projections=new Map(),app={auth:{sessionEpoch:1,isLoggedIn:true,getAccessToken:async()=> 'fake'}};
 const retry={candidate:async()=>({name:'photo'}),uploads:0};
 const Attachments=Function('BackgroundUpload','RemoteImageRef','RemoteSerializedAttachment','AppServices','buildImageCandidate','uploadImage',code('core/attachments/NewSessionAttachments.ets')+';return NewSessionAttachments;')({cancel(){}},Ref,FileRef,{instance:app},(...args)=>retry.candidate(...args),async()=>{retry.uploads++;return {url:'oss://retry'};});
 const readStr=(r,k)=>typeof r[k]==='string'?r[k]:'';
 const Store=Function('WorktreeTargetUnavailable','NewSessionAttachmentAccess','RemoteSession','parseSession','DlError','DlChannels','readStr','safeErrorMessage','sessionTopic','setTimeout','clearTimeout','beginSessionStart','cancelSessionStart','isInputHeldByHost','trackSessionStart','liveActivityKey','recordOrEmpty',
  code('core/tasks/NewSessionCreationStore.ets')+';return {NewSessionCreationStore,NewSessionCreationParams};')(
  class extends Error{},class {token=()=>app.auth.getAccessToken();rememberImage=()=>{}},Session,row=>Object.assign(new Session(),row),class extends Error {},{MAKER_CREATE_SESSION:'create',SESSIONS_GET:'get'},readStr,e=>String(e.message??e),id=>id,()=>0,()=>{},beginSessionStart,cancelSessionStart,isInputHeldByHost,trackSessionStart,(device,id)=>device+'\0'+id,value=>value??{});
 const store=new Store.NewSessionCreationStore();
 const queue={updateCreation(){},releaseFinishedCreation(){},creationRecord:()=>undefined,seedOptimisticText:(device,session,text,images,id,replace,files)=>{
   projections.set(id,{text,images,files});events.push(['preview',id,images[0]?.url]);
  },retry:async(device,id,client)=>{events.push(['enqueue',id,client]);},clearLocalFailure(){},
  discardProjection(){},takeDeferred:()=>[],enableDeferredDispatch(){},markLocalFailure(){},
  clearSession(){},discardReserved(){},reserveDocument(){},updateReservedAttachments(){},
 };
 Object.assign(store,{client:{subscribe:async()=>{},unsubscribe:async()=>{},getStatus:()=> 'online'},inputQueue:queue,
  tasksStore:{upsertSession(){},completeLocalCreation(){},removeLocalSession(){},setPendingLocalCreation(){}},
  linkOpener:async()=>{events.push(['link']);}});
 store.invoke=async(task,channel,args)=>{
  events.push([channel,args]);
  if(channel==='create')return {sessionId:task.sessionId};
  if(channel==='get')return {id:task.sessionId,workspaceKind:'dialogue',agentKind:'cc'};
 };
 let running;const actual=store.run.bind(store);store.run=(...args)=>(running=actual(...args));
 Object.assign(app,{client:store.client,newSessionCreations:store,inputQueue:queue,composerDrafts:{clear(){}},localAttachmentPreviews:{remember(){}},incomingComposer:null});
 const params=()=>{const p=new Store.NewSessionCreationParams();p.deviceId='pc';p.session.id='session';p.session.model='m';p.session.providerId='p';p.firstMessageClientId='first';p.firstMessageText='hello';p.createOptions={id:'session'};return p;};
 return {app,store,queue,events,projections,params,Attachments,Store,retry,done:()=>running};
}
function image(g){const image={uri:'file://picked-image',name:'photo',ref:null,status:'uploading',removed:false,uploadRevision:1,creationOwned:false};
 image.uploadTask=g.promise.then(()=>{image.ref={url:'oss://uploaded-photo',originalName:'photo'};image.status='ready';});return image;}
test('opening happens before slow attachments/runtime, retaining one first-message id after editor leaves',async()=>{
 const t=setup(),upload=gate(),img=image(upload),p=t.params();
 const attachments=new t.Attachments('pc',[img],[]);p.attachments=attachments;
 p.firstMessageImages=attachments.previewImages();p.prepareRuntime=async()=>{t.events.push(['runtime']);};
 t.store.start(p);t.events.push(['open']);
 assert.equal(img.creationOwned,true);assert.equal(t.projections.get('first').images[0].url,img.uri);
 assert.equal(t.events.some(e=>e[0]==='create'),false);
 upload.resolve();await t.done();
 assert.equal(t.events.filter(e=>e[0]==='enqueue').length,1);
 assert.deepEqual([...t.projections.keys()],['first']);
 assert.equal(t.projections.get('first').images[0].url,'oss://uploaded-photo');
 assert.ok(t.events.findIndex(e=>e[0]==='open')<t.events.findIndex(e=>e[0]==='runtime'));
 assert.equal(t.events.find(e=>e[0]==='create')[1][0].deferRuntimeStart,true);
});
test('preparation failure creates nothing and returns the original failed local tray to editing',async()=>{
 const t=setup(),p=t.params(),failed={uri:'file://still-owned',name:'photo',ref:null,status:'failed',removed:false,uploadRevision:1,uploadTask:Promise.resolve()};
 t.app.auth.getAccessToken=async()=>null;
 p.attachments=new t.Attachments('pc',[failed],[]);p.attachments.failureText='upload failed';p.firstMessageImages=p.attachments.previewImages();
 t.store.start(p);await t.done();assert.equal(t.store.getTask('session').status,'create-failed');
 assert.equal(t.events.some(e=>e[0]==='create'),false);
 assert.equal(await t.store.returnToEdit('session'),'edit');
 const draft=t.store.consumeEditDraft();assert.equal(draft.text,'hello');assert.equal(draft.attachments.images[0],failed);
 assert.equal(t.events.some(e=>e[0]==='get'),false);
});
test('a failure after host creation stays on the created task as an unsent first message',async()=>{
 const t=setup(),p=t.params();p.beforeFirstInput=async()=>{throw Error('binding failed');};
 t.store.start(p);await t.done();assert.equal(t.store.getTask('session').status,'enqueue-failed');
 assert.equal(t.events.filter(e=>e[0]==='create').length,1);
 assert.equal(t.events.some(e=>e[0]==='enqueue'),false);
});
test('remote execution and plugin/project creation keep the original startup path',async()=>{
 for(const patch of [{workspaceKind:'project'},{agentDeviceId:'other-pc'},{agentKind:'acp'}]){
  const t=setup(),p=t.params();Object.assign(p.session,patch);t.store.start(p);await t.done();
  assert.equal(t.events.find(e=>e[0]==='create')[1][0].deferRuntimeStart,undefined);
 }
});
test('a host ignoring the advisory defer flag still creates once and receives the first input',async()=>{
 const t=setup(),p=t.params();t.store.start(p);await t.done();
 assert.equal(t.store.getTask('session'),null);assert.equal(t.events.filter(e=>e[0]==='create').length,1);
 assert.equal(t.events.filter(e=>e[0]==='enqueue').length,1);
});
for (const recovered of [false, true]) test(recovered ? 'offline creation keeps restored collaboration while its probe is pending' :
 'the actual send handler navigates without awaiting the old editor catalog',async()=>{
 const t=setup(),upload=gate(),img=image(upload),pageSource=source('pages/NewSessionPage.ets');
 const start=pageSource.indexOf('  private async send()'),method=pageSource.slice(start,pageSource.indexOf('\n  }',start)+4);
 const canStart=pageSource.indexOf('  private canSend('),canSend=pageSource.slice(canStart,pageSource.indexOf('\n  }',canStart)+4);
 const globals={OrcaWorkerEntry:class{},workerCreateArgs:(_,draft)=>['',draft],NewSessionCreationIntent:class{},CreationAttachmentFiles:class{},bindDurableCreation(){},NewSessionAttachments:t.Attachments,NewSessionCreationParams:t.Store.NewSessionCreationParams,
  NewSessionRuntimePreparation:class{validateOrdinary=async()=>{t.events.push(['runtime']);};},
  ModelRoutingContext:class{},AppServices:{instance:t.app},util:{generateRandomUUID:()=> 'session'},
  harmonyV12String:()=> 'preparation failed',serializeComposerDocument:d=>d,emptyComposerDocument:()=>({text:''}),
  NEW_SESSION_COMPOSER_DRAFT_ID:'new',MAX_COMPOSER_IMAGES:20,fastModeWireValue:()=>false};
 const Page=Function(...Object.keys(globals),stripTypeScriptTypes('class Page {'+method+canSend+pageMethod('selectedDraftRouteId')+pageMethod('canQueueOfflineCreation')+'}')+';return Page')(...Object.values(globals));
 t.app.newSessionPreferences={rememberDevice(){}};
 t.app.newSessionWorktreeLedgerKey=()=> 'scope';
 t.app.inputQueue.hasPersistedDocument=()=>true;
 t.app.inputQueue.creationRecord=()=>t.events.some(e=>e[0]==='enqueue') ? {firstAccepted:true} : {item:{clientId:'first'}};
 t.store.createAndEnqueue=async()=>undefined;
 t.Attachments.prototype.copyForCreation=async function(){return this;};
 t.app.inputQueue.createDocumentClientId=()=> 'first';
 const page=Object.assign(new Page(),{inputSession:{advance:()=>1},pageActive:true,input:'hello',incomingRestored:true,selectedDeviceId:'pc',agentDeviceId:'',selectedAgentKind:'claude-code',
  composerImages:[img],fileQueue:{files:[],swapTray(){}},runtimeDefaultsSettled:true,runtimeCatalogReady:true,devices:[],
  selectedDraftRoute:()=>undefined,runtimeLoadGeneration:1,workspaceKind:'dialogue',remoteAgentCatalogList:[],selectedRouteId:'',selectedRouteDevice:'',routingSnapshot:{catalog:null},
  voiceRun:{clearRecovery(){}},runtimeCatalogScope:'scope',newSessionDocument:{text:'hello'},
  incomingDraftMatchesTarget:()=>true,canCreateOnDevice:()=>true,currentRuntimeScope:()=> 'scope',hasPluginTarget:()=>false,
  selectedPickerPlugin:()=>undefined,runtimeRequestIsCurrent:()=>true,hostModelNeedsReselection:()=>false,
  findModelOption:()=>({suspended:false,availability:'available'}),model:'m',currentModelLabel:()=> 'Friendly',
  getUIContext:()=>({getHostContext:()=>null}),buildOptimisticSession:()=>Object.assign(new Session(),{id:'session',model:'m',providerId:'p'}),
  createOptions:()=>({id:'session'}),cancelNewSessionDraftCheckpoint(){},
  onSessionStarted:()=>{t.events.push(['open']);page.pageActive=false;page.runtimeLoadGeneration++;},
 });
 let saved
 if(recovered){
  Object.assign(page,{collabDraft:{initialTask:'review'},collabAllowed:false,composerFiles:[],
   canCreateOnDevice:()=>false,selectedRouteDevice:'pc',selectedRouteId:'r',
   devices:[{deviceId:'pc',remoteControlEnabled:true}],findModelOption:()=>undefined,hasComposerContent:()=>true})
  assert.equal(page.canSend(),true)
  t.app.newSessionCreations={start(params){saved=params.intent}}
 }
 await page.send();assert.ok(t.events.some(e=>e[0]==='open'));
 if(recovered){
  assert.equal(saved.routeId,'r')
  assert.deepEqual(saved.collabDraft,{initialTask:'review'})
  assert.deepEqual(saved.orcaEnable,{initialTask:'review'})
  upload.resolve()
  return
 }
 assert.equal(t.events.some(e=>e[0]==='create'),false);
 upload.resolve();await t.done();assert.equal(t.events.filter(e=>e[0]==='enqueue').length,1);
});

test('slow files stay with the same first message and only uploaded references reach dispatch',async()=>{
 const t=setup(),p=t.params(),g=gate(),file={localId:'f',uri:'file://picked-document',name:'report.pdf',ref:null,status:'uploading',uploadRevision:1};
 file.uploadTask=g.promise.then(()=>{file.status='ready';file.ref={id:'remote-f',path:'oss://document',name:file.name};});
 p.attachments=new t.Attachments('pc',[],[file]);p.firstMessageFiles=p.attachments.previewFiles();
 t.store.start(p);assert.equal(t.projections.get('first').files[0].path,file.uri);
 g.resolve();await t.done();assert.equal(t.projections.get('first').files[0].path,'oss://document');
 assert.equal(t.events.filter(e=>e[0]==='enqueue').length,1);
});
test('an owner change during preparation cannot resurrect the task or send its first input',async()=>{
 const t=setup(),p=t.params(),g=gate(),img=image(g);p.attachments=new t.Attachments('pc',[img],[]);p.firstMessageImages=p.attachments.previewImages();
 t.store.start(p);t.store.clearAll(false);assert.equal(img.removed,true);
 g.resolve();await t.done();assert.equal(t.store.getTask('session'),null);
 assert.equal(t.events.some(e=>e[0]==='create'||e[0]==='enqueue'),false);
});
test('returning to edit keeps both the original local tray and later text/attachments',async()=>{
 const t=setup(),p=t.params(),img={uri:'file://failed',name:'photo',ref:null,status:'failed',uploadTask:Promise.resolve()};
 t.app.auth.getAccessToken=async()=>null;
 p.attachments=new t.Attachments('pc',[img],[]);p.firstMessageImages=p.attachments.previewImages();
 t.queue.takeDeferred=()=>[{text:'follow-up',images:[{url:'oss://later'}],files:[]}];
 t.store.start(p);await t.done();await t.store.returnToEdit('session','editor text');
 const draft=t.store.consumeEditDraft();assert.equal(draft.text,'hello\n\nfollow-up\n\neditor text');
 assert.equal(draft.attachments.images[0],img);assert.deepEqual(draft.images,[{url:'oss://later'}]);
});
test('a link failure cannot hand an editor back a tray whose uploads still belong to the old page',async()=>{
 const t=setup(),p=t.params(),g=gate(),img=image(g);p.attachments=new t.Attachments('pc',[img],[]);p.firstMessageImages=p.attachments.previewImages();
 t.store.linkOpener=async()=>{throw Error('offline');};
 t.store.start(p);assert.equal(t.store.getTask('session').status,'running');
 g.resolve();await t.done();assert.equal(t.store.getTask('session').status,'create-failed');
 await t.store.returnToEdit('session');const draft=t.store.consumeEditDraft();
 assert.equal(draft.attachments.images[0].status,'ready');assert.equal(draft.attachments.images[0].ref.url,'oss://uploaded-photo');
});

test('cancelling while a manual image retry is preprocessing prevents its upload',async()=>{
 const t=setup(),g=gate(),img={uri:'file://picked',name:'kept-name',status:'failed',ref:null,uploadTask:Promise.resolve()};
 const attachments=new t.Attachments('pc',[img],[]);attachments.failureText='failed';
 t.app.auth.getAccessToken=async()=>null;
 await assert.rejects(attachments.prepare(()=>true,t.store.attachmentAccess));
 t.app.auth.getAccessToken=async()=> 'fake';
 t.retry.candidate=()=>g.promise;
 let current=true;const retry=attachments.prepare(()=>current,t.store.attachmentAccess);await Promise.resolve();await Promise.resolve();
 current=false;g.resolve({name:'derived'});await retry;assert.equal(t.retry.uploads,0);
});
test('a failed pre-claim creation prepares a new runtime ticket on retry and cancels retained tickets on disposal',async()=>{
 const t=setup(),p=t.params();let prepares=0,cancels=0,ticket=0;
 p.prepareRuntime=async()=>{ticket=++prepares;p.beforeFirstInput=async()=>assert.equal(ticket,2);};
 p.cancelRuntime=()=>{cancels++;ticket=0;};
 t.store.createSessionIdempotent=async()=>{throw Error('offline');};t.store.start(p);await t.done();
 assert.equal(t.store.getTask('session').status,'create-failed');assert.equal(typeof p.prepareRuntime,'function');
 t.store.createSessionIdempotent=async()=>({sessionId:'session'});
 t.store.probeCreatedSessionForRecovery=async()=>({status:'missing'});
 t.store.retry('session');await new Promise(r=>setImmediate(r));await t.done();
 assert.equal(prepares,2);assert.equal(cancels,1);assert.ok(t.events.some(e=>e[0]==='enqueue'));
 const u=setup(),q=u.params();let released=0;q.cancelRuntime=()=>released++;q.prepareRuntime=async()=>{throw Error('offline');};
 u.store.start(q);await u.done();u.store.dismiss('session',true);assert.equal(released,1);
 const v=setup(),r=v.params();r.cancelRuntime=()=>released++;r.prepareRuntime=async()=>{throw Error('offline');};
 v.store.start(r);await v.done();v.store.clearAll(false);assert.equal(released,2);
});
test('first preparation retries already-failed attachments and persists uploaded refs before creation',async()=>{
 const t=setup(),p=t.params(),failed={uri:'file://picked',name:'photo',ref:null,status:'failed',uploadTask:Promise.resolve()};
 p.attachments=new t.Attachments('pc',[failed],[]);p.firstMessageImages=p.attachments.previewImages();
 let disk=JSON.stringify({images:p.firstMessageImages,quotesEncoded:true});
 t.queue.updateReservedAttachments=(device,session,id,images,files)=>{assert.equal(id,'first');disk=JSON.stringify({images,files,quotesEncoded:true});};
 t.store.createSessionIdempotent=async()=>{assert.equal(JSON.parse(disk).images[0].url,'oss://retry');return {sessionId:'session'};};
 t.store.start(p);await t.done();assert.equal(t.retry.uploads,1);
 assert.equal(JSON.parse(disk).images[0].url,'oss://retry');assert.equal(JSON.parse(disk).quotesEncoded,true);
 assert.equal(t.events.filter(e=>e[0]==='enqueue').length,1);
});
test('the actual outbox attachment replacement preserves document metadata and atomically writes remote refs',()=>{
 const source=readFileSync(new URL('core/messages/InputQueueStore.ets',root),'utf8');
 const start=source.indexOf('  updateReservedAttachments('),body=source.slice(start,source.indexOf('\n  }',start)+4);
 const Page=Function('readObj','recordOrEmpty','readStr',stripTypeScriptTypes('class Queue{'+body+'}')+';return Queue;')((r,k)=>r[k]??{},r=>r,(r,k)=>r[k]);
 let disk={clientId:'first',text:'hello',persistedContent:JSON.stringify({text:'hello',quotesEncoded:true,images:[{url:'file://old'}]})};
 const outbox={forSession:()=>[{item:disk,sendStarted:false}],put:(device,session,raw)=>{disk=JSON.parse(JSON.stringify(raw));}};
 const queue=Object.assign(new Page(),{connectionWaitingBySession:new Map(),deferredBySession:new Map(),outbox:()=>outbox,writeQueuedAttachments:(raw,chat,persisted,id,images,files)=>{raw.images=images;persisted.images=images;persisted.files=files;}});
 queue.updateReservedAttachments('pc','session','first',[{url:'oss://ready'}],[]);
 const restored=JSON.parse(disk.persistedContent);assert.equal(restored.images[0].url,'oss://ready');assert.equal(restored.quotesEncoded,true);assert.equal(disk.text,'hello');
});

function remoteModelPage() {
 let now = 0;
 const page = source('pages/NewSessionPage.ets');
 const methods = ['canOpenModelPicker', 'remotePickerOpen', 'refreshRemoteAgentCatalogs', 'modelChoicesLoading',
  'modelChoicesEmpty', 'visibleModelOptions', 'createOptions', 'stopRemoteDiscovery'].map(name => {
  const start = page.search(new RegExp('  private (?:async )?' + name + '\\('));
  return page.slice(start, page.indexOf('\n  }', start) + 4);
 }).join('\n').replace(/  private /g, '  ');
 const app = { client: { getStatus: () => 'online' }, tasks: { deviceList: [] }, moduleScope: 'account',
  isSharedTaskPeer: id => id.startsWith('scoped:') };
 const readStr = (row, key) => typeof row?.[key] === 'string' ? row[key] : '';
 const catalog = code('core/tasks/RemoteAgentCatalogs.ets');
 const { Page, Store, modelOptions } = Function('AppServices', 'harmonyV12String', 'hasPickerRoutes',
  'fastModeWireValue', 'recordOrEmpty', 'readStr', 'deviceDisplayName', 'DlInvokeOptions', 'ProviderListOptions',
  'providerCatalogUnavailable', 'unwrapInvokeResult', 'readBool', 'parseProviderModelOptions',
  'parseModelVisibilityOverrides', 'CatalogDisplayLease', 'CatalogReadTime', 'catalogAccessDenied', 'Date', 'pluginEngineKey', 'isTransientRemoteError',
  catalog + stripTypeScriptTypes('class Page {' + methods + '}') +
  ';return {Page, Store: RemoteAgentCatalogStore, modelOptions: remoteAgentModelOptions}')(
  { instance: app }, () => '', snapshot => !!snapshot.catalog?.routes.length, () => false,
  row => row && typeof row === 'object' ? row : {}, readStr, (_, name) => name, class {}, class {},
  error => error.includes('CHANNEL_NOT_ALLOWED'), envelope => envelope.result,
  (row, key, fallback) => row[key] ?? fallback,
  (payload, harness) => payload.providers.flatMap(provider => (provider.models[harness] ?? [])
   .map(model => ({ id: model.id, providerId: provider.id }))), () => new Map(),
  class { accept(raw) { return raw.providerContinuity?.remainingMs !== 0; } clear() {} },
  class {}, () => false, { now: () => now }, () => '', () => false);
 const discovery = gate(), calls = [], refreshed = [];
 let shareReply = { ready: true, shares: [] };
 const store = new Store();
 store.attach({ invoke: async (device, request) => {
  calls.push([device, request.channel, request.args]);
  if (request.channel === 'maker:provider-share:received-catalogs') {
   if (shareReply instanceof Error) throw shareReply;
   return { result: shareReply };
  }
  return { result: await discovery.promise };
 } }, async () => {}, () => app.moduleScope);
 store.refresh = devices => refreshed.push(devices.map(row => row.deviceId));
 app.remoteAgentCatalogs = store;
 app.tasks.deviceList = ['home', 'work', 'out-of-scope', 'share:someone', 'scoped:pc', 'offline']
  .map(deviceId => ({ deviceId, deviceName: deviceId, online: deviceId !== 'offline', remoteControlEnabled: true }));
 const view = Object.assign(new Page(), {
  pageActive: true, composerModelPopupOpen: true, selectedDeviceId: 'home', selectedAgentKind: 'codex',
  runtimeDefaultsSettled: true, runtimeCatalogReady: true, remoteAgentLocationSupported: false,
  remoteDiscoveryGeneration: 0, remoteDiscovery: 'idle', routingSnapshot: { status: 'unsupported' },
  providerModelAgent: 'codex', providerModelOptions: [], remoteAgentCatalogList: [], remoteAgentDevices: [],
  remoteModelOptions() { return this.remoteAgentCatalogList.flatMap(catalog => catalog.models ??
   modelOptions([catalog], this.selectedAgentKind, undefined, null)); },
  syncRemoteAgentCatalogs() { this.remoteAgentCatalogList = store.catalogs(this.remoteAgentDevices ?? []).concat(
   store.receivedCatalogs(this.selectedDeviceId, true, this.agentDeviceId ? [this.agentDeviceId] : [],
    owner => 'Shared by ' + owner, (label, index) => label + ' (' + index + ')', label => label + ' offline', 'Unavailable')); },
  pickerAllOptions() { return this.visibleModelOptions(); }, pickerPluginEngines: () => [],
  canCreateOnDevice: () => true, getUIContext: () => ({ getHostContext() {} }),
  workspaceKind: 'project', workingDir: '/project', agentDeviceId: '', model: '', providerId: '', effort: ''
 });
 store.onChanged(() => view.syncRemoteAgentCatalogs());
 return { view, store, calls, refreshed, discovery, advance(ms) { now += ms; }, shareReply(value) { shareReply = value; } };
}

test('a task computer without local models opens discovery and creates with the chosen remote source', async () => {
 const { view, store, calls, refreshed, discovery } = remoteModelPage();
 assert.equal(view.canOpenModelPicker(), true);
 assert.equal(view.modelChoicesEmpty(), false);
 const reading = view.refreshRemoteAgentCatalogs();
 assert.equal(view.modelChoicesLoading(), true);
 assert.equal(view.modelChoicesEmpty(), false);
 discovery.resolve({ status: 'complete', locations: ['work', 'share:someone', 'scoped:pc', 'offline']
  .map(agentDeviceId => ({ agentDeviceId })) });
 await reading;
 assert.deepEqual(calls.map(([host, channel]) => [host, channel]).sort(),
  [['home', 'maker:model-catalog:read'], ['home', 'maker:provider-share:received-catalogs']]);
 assert.deepEqual(calls.find(([, channel]) => channel === 'maker:model-catalog:read')[2], [{ op: 'locations' }]);
 assert.deepEqual(calls.find(([, channel]) => channel.endsWith('received-catalogs'))[2][0].capabilities, ['provider-logo-kinds-v2']);
 assert.deepEqual(refreshed, [['work']]);
 assert.equal(view.modelChoicesLoading(), true);
 store.catalogs = () => [{ status: 'ready', models: [{ id: 'remote', providerId: 'p', agentDeviceId: 'work' }] }];
 view.syncRemoteAgentCatalogs();
 assert.equal(view.modelChoicesEmpty(), false);
 const [model] = view.visibleModelOptions();
 Object.assign(view, { model: model.id, providerId: model.providerId, agentDeviceId: model.agentDeviceId });
 const creation = setup();
 const params = creation.params();
 params.deviceId = view.selectedDeviceId;
 params.createOptions = view.createOptions(params.session.id);
 creation.store.start(params);
 await creation.done();
 const call = creation.events.find(([channel]) => channel === 'create');
 assert.equal(call[1][0].agentDeviceId, 'work');
 assert.equal(call[1][0].providerId, 'p');
 assert.equal(call[1][0].model, 'remote');
});

test('empty local and remote directories show the prompt only after the remote read settles', async () => {
 const { view, discovery } = remoteModelPage();
 const reading = view.refreshRemoteAgentCatalogs();
 assert.equal(view.modelChoicesEmpty(), false);
 discovery.resolve({ status: 'complete', locations: [] });
 await reading;
 assert.equal(view.modelChoicesEmpty(), true);
});

test('a computer lacking locations support retains its local picker and skips remote reads', async () => {
 const { view, store, refreshed, calls } = remoteModelPage();
 store.attach({ invoke: async (device, request) => {
  calls.push([device, request.channel]);
  throw new Error('CHANNEL_NOT_ALLOWED');
 } }, async () => {}, () => 'account');
 view.providerModelOptions = [{ id: 'local', providerId: 'p' }];
 await view.refreshRemoteAgentCatalogs();
 await view.refreshRemoteAgentCatalogs();
 assert.deepEqual(calls.map(([host, channel]) => [host, channel]).sort(),
  [['home', 'maker:model-catalog:read'], ['home', 'maker:provider-share:received-catalogs']]);
 assert.deepEqual(refreshed, [[], []]);
 assert.equal(view.modelChoicesEmpty(), false);
 assert.deepEqual(view.visibleModelOptions().map(row => row.id), ['local']);
});

function receivedShare(status = 'active', catalog) {
 return { shareId: 'one', agentDeviceId: 'share:one', providerId: 'p', providerLabel: 'Provider',
  status, hostOnline: true, owner: { displayName: 'Amy' }, catalog: catalog ?? {
   providers: [{ id: 'p', remoteInvocationEnabled: true, models: { codex: [{ id: 'received' }] } }]
  } };
}

test('the received share is grouped under its owner and the actual creation request keeps its share id', async () => {
 const t = remoteModelPage();
 t.shareReply({ shares: [receivedShare()] });
 t.discovery.resolve({ status: 'complete', locations: [] });
 await t.view.refreshRemoteAgentCatalogs();
 assert.equal(t.view.remoteAgentCatalogList[0].name, 'Shared by Amy');
 const [model] = t.view.visibleModelOptions();
 assert.equal(model.id, 'received');
 Object.assign(t.view, { model: model.id, providerId: model.providerId, agentDeviceId: model.agentDeviceId });
 const creation = setup();
 const params = creation.params();
 params.createOptions = t.view.createOptions(params.session.id);
 creation.store.start(params);
 await creation.done();
 assert.equal(creation.events.find(([channel]) => channel === 'create')[1][0].agentDeviceId, 'share:one');
});

test('a received catalog change retires selectable models for paused, denied and revoked shares', async () => {
 const t = remoteModelPage();
 t.shareReply({ shares: [receivedShare()] });
 t.discovery.resolve({ status: 'complete', locations: [] });
 await t.view.refreshRemoteAgentCatalogs();
 assert.equal(t.view.visibleModelOptions().length, 1);
 t.view.agentDeviceId = 'share:one';
 for (const shares of [[receivedShare('paused')], [receivedShare('active', {
  providers: [], providerContinuity: { stale: true, remainingMs: 0 }
 })], []]) {
  t.store.invalidateReceived('home');
  assert.deepEqual(t.view.visibleModelOptions(), []);
  t.shareReply({ shares });
  await t.view.refreshRemoteAgentCatalogs();
  assert.deepEqual(t.view.visibleModelOptions(), []);
 }
 assert.equal(t.view.remoteAgentCatalogList[0].name, 'Unavailable');
});

test('older task computers without received catalogs preserve the ordinary picker', async () => {
 const t = remoteModelPage();
 t.shareReply(new Error('CHANNEL_NOT_ALLOWED'));
 t.discovery.resolve({ status: 'complete', locations: [] });
 t.view.providerModelOptions = [{ id: 'local' }];
 await t.view.refreshRemoteAgentCatalogs();
 assert.equal(t.view.remoteDiscovery, 'ready');
 assert.deepEqual(t.view.visibleModelOptions(), [{ id: 'local' }]);
 assert.equal(t.store.receivedSupported('home'), false);
});

test('degraded location discovery keeps its usable sources and caches the partial result', async () => {
 const t = remoteModelPage();
 t.discovery.resolve({ status: 'degraded', locations: [{ agentDeviceId: 'work' }] });
 await t.view.refreshRemoteAgentCatalogs();
 await t.view.refreshRemoteAgentCatalogs();
 assert.deepEqual(t.refreshed, [['work'], ['work']]);
 assert.equal(t.calls.filter(([, channel]) => channel === 'maker:model-catalog:read').length, 1);
 assert.equal(t.view.remoteDiscovery, 'partial');
 assert.equal(t.view.modelChoicesEmpty(), false);
});

test('location read failure backs off until invalidated', async () => {
 const t = remoteModelPage();
 let reads = 0;
 t.store.attach({ invoke: async () => {
  reads++;
  throw new Error('timeout');
 } }, async () => {}, () => 'account');
 assert.equal(await t.store.readLocations('home'), null);
 assert.equal(await t.store.readLocations('home'), null);
 assert.equal(reads, 1);
 t.store.invalidateLocations('home');
 await t.store.readLocations('home');
 assert.equal(reads, 2);
});

test('an invalidated location read is retried without presenting an error', async () => {
 const t = remoteModelPage();
 const reading = t.view.refreshRemoteAgentCatalogs();
 await Promise.resolve();
 t.store.invalidateLocations('home');
 assert.equal(t.view.remoteDiscovery, 'loading');
 t.discovery.resolve({ status: 'complete', locations: [] });
 await reading;
 assert.equal(t.view.remoteDiscovery, 'ready');
 assert.equal(t.calls.filter(([, channel]) => channel === 'maker:model-catalog:read').length, 2);
});

test('closing the picker while reading locations retires its loading state', async () => {
 const t = remoteModelPage();
 const reading = t.view.refreshRemoteAgentCatalogs();
 t.view.composerModelPopupOpen = false;
 t.discovery.resolve({ status: 'complete', locations: [] });
 await reading;
 assert.equal(t.view.modelChoicesLoading(), false);
 assert.equal(t.view.remoteDiscovery, 'idle');
});

test('offline send with draft content reaches the send handler for feedback', () => {
 const page = source('pages/NewSessionPage.ets');
 const methods = ['canSend', 'submitComposer'].map(name => {
  const start = page.indexOf('  private ' + name + '(');
  return page.slice(start, page.indexOf('\n  }', start) + 4);
 }).join('\n');
 const Page = Function('MAX_COMPOSER_IMAGES', 'AppServices',
  stripTypeScriptTypes('class Page {' + methods + '}') + ';return Page')(20, { instance: { client: { getStatus: () => 'offline' } } });
 let sends = 0;
 const view = Object.assign(new Page(), { selectedDeviceId: 'home', incomingRestored: true, composerImages: [], composerFiles: [],
  incomingDraftMatchesTarget: () => true, canCreateOnDevice: () => false, hasComposerContent: () => true, send: () => sends++ });
 view.submitComposer();
 assert.equal(sends, 1);
});

test('failed location reads and backoff retain the existing selected remote model without a location cache', async () => {
 const t = remoteModelPage();
 let locations = 0;
 t.store.attach({ invoke: async (_, request) => {
  if (request.channel.endsWith('received-catalogs')) return { result: { shares: [] } };
  locations++;
  throw new Error('timeout');
 } }, async () => {}, () => 'account');
 t.view.remoteAgentDevices = [{ deviceId: 'work', canOpen: true }];
 t.store.catalogs = devices => devices.map(device => ({
  deviceId: device.deviceId, status: 'ready', models: [{ id: 'remote', providerId: 'p', agentDeviceId: device.deviceId }]
 }));
 Object.assign(t.view, { model: 'remote', providerId: 'p', agentDeviceId: 'work' });
 for (const expected of [1, 1]) {
  await t.view.refreshRemoteAgentCatalogs();
  assert.deepEqual(t.view.visibleModelOptions().map(row => row.id), ['remote']);
  assert.equal(t.view.createOptions().agentDeviceId, 'work');
  assert.equal(t.view.modelChoicesEmpty(), false);
  assert.equal(locations, expected);
 }
});

test('locations use the iOS cache window and progressive retry delays, reset by a successful read', async () => {
 const t = remoteModelPage();
 let reads = 0;
 let failing = false;
 t.store.attach({ invoke: async () => {
  reads++;
  if (failing) throw new Error('timeout');
  return { result: { status: 'degraded', locations: [{ agentDeviceId: 'work' }] } };
 } }, async () => {}, () => 'account');
 await t.store.readLocations('home');
 t.advance(14999);
 await t.store.readLocations('home');
 assert.equal(reads, 1);
 t.advance(1);
 failing = true;
 for (const delay of [5000, 10000, 20000, 60000, 60000]) {
  const retained = await t.store.readLocations('home');
  assert.deepEqual([...retained.devices], ['work']);
  assert.equal(retained.complete, false);
  const attempt = reads;
  t.advance(delay - 1);
  await t.store.readLocations('home');
  assert.equal(reads, attempt);
  t.advance(1);
 }
 assert.equal(reads, 6);
 failing = false;
 await t.store.readLocations('home');
 assert.equal(reads, 7);
 t.advance(15000);
 failing = true;
 await t.store.readLocations('home');
 t.advance(5000);
 await t.store.readLocations('home');
 assert.equal(reads, 9);
});

test('a reachable standby keeps the share selectable and projection labels stay separate', async () => {
 const t = remoteModelPage();
 t.shareReply({ shares: [{ ...receivedShare(), hostOnline: false, standbyOnline: true }] });
 await t.store.refreshReceived('home');
 const projection = label => t.store.receivedCatalogs('home', true, [], () => label, name => name, name => name + ' offline', 'Unavailable')[0];
 const first = projection('Amy');
 assert.equal(projection('Shared by Amy').offline, false);
 assert.equal(first.name, 'Amy');
 t.view.syncRemoteAgentCatalogs();
 assert.equal(t.view.visibleModelOptions().length, 1);
 assert.equal(t.view.visibleModelOptions()[0].suspended, undefined);
});

test('invalidating the received read retries once in the same open picker', async () => {
 const t = remoteModelPage();
 const old = gate();
 const started = gate();
 let reads = 0;
 t.view.remoteAgentLocationSupported = true;
 t.store.attach({ invoke: async () => {
  reads++;
  if (reads === 1) {
   started.resolve();
   return old.promise;
  }
  return { result: { shares: [receivedShare()] } };
 } }, async () => {}, () => 'account');
 const reading = t.view.refreshRemoteAgentCatalogs();
 await started.promise;
 t.store.invalidateReceived('home');
 old.resolve({ result: { shares: [] } });
 await reading;
 assert.equal(reads, 2);
 assert.equal(t.view.remoteDiscovery, 'ready');
 assert.equal(t.view.visibleModelOptions()[0].agentDeviceId, 'share:one');
});

test('received catalog failures use progressive backoff and invalidation reopens reading', async () => {
 const t = remoteModelPage();
 let reads = 0;
 t.store.attach({ invoke: async () => {
  reads++;
  throw new Error('timeout');
 } }, async () => {}, () => 'account');
 for (const delay of [5000, 10000, 20000, 60000]) {
  assert.equal(await t.store.refreshReceived('home'), false);
  const attempt = reads;
  t.advance(delay - 1);
  assert.equal(await t.store.refreshReceived('home'), false);
  assert.equal(reads, attempt);
  t.advance(1);
 }
 assert.equal(reads, 4);
 await t.store.refreshReceived('home');
 t.store.invalidateReceived('home');
 await t.store.refreshReceived('home');
 assert.equal(reads, 6);
});

test('first location failure restores only the selected physical source when the page list is empty', async () => {
 const t = remoteModelPage();
 t.store.attach({ invoke: async (_, request) => {
  if (request.channel.endsWith('received-catalogs')) return { result: { shares: [] } };
  throw new Error('timeout');
 } }, async () => {}, () => 'account');
 t.view.agentDeviceId = 'work';
 await t.view.refreshRemoteAgentCatalogs();
 assert.deepEqual(t.refreshed, [['work']]);
 assert.equal(t.view.remoteDiscovery, 'partial');
});

test('standalone new session back dismisses the picker before leaving and drawer navigation still opens the list',()=>{
  const page=source('pages/NewSessionPage.ets');
  const start=page.indexOf('  private dismissActiveComposerPicker(');
  const dismiss=page.slice(start,page.indexOf('\n  }',start)+4);
  const action=page.indexOf('this.onOpenList ??');
  const button=page.slice(action,page.indexOf('}) })',action)+2);
  const events=[];
  const Page=Function('router',stripTypeScriptTypes('class Page {'+dismiss+' button(){return '+button+'}}')+';return Page')({back:()=>events.push('back')});
  const editor=Object.assign(new Page(),{workspacePopupOpen:true,localPickerTitle(){return this.workspacePopupOpen?'project':''},
    getUIContext:()=>({getFocusController:()=>({clearFocus(){}})}),composerPickerOpen:()=>false});
  editor.button()();
  assert.equal(editor.workspacePopupOpen,false);
  assert.deepEqual(events,[]);
  editor.button()();
  editor.onOpenList=()=>events.push('list');
  editor.button()();
  assert.deepEqual(events,['back','list']);
});

function pageMethod(name){
 const page=source('pages/NewSessionPage.ets'),start=page.search(new RegExp('^  private (async )?'+name+'\\(','m'));
 assert.notEqual(start,-1,name);
 return page.slice(start,page.indexOf('\n  }',start)+4);
}
function remoteCreationPage(t,localCatalog){
 const Cache=Function('WorkspacePreferenceStorage',code('core/tasks/ModelDisplayNameCache.ets')+';return ModelDisplayNameCache;')(class{});
 const names=new Cache({get:async()=>'[]',set:async()=>{}});
 const Preparation=Function('DlInvokeOptions','ProviderListOptions','unwrapInvokeResult','hasProviderCatalog','parseModelVisibilityOverrides','parseProviderModelOptions','NewSessionModelUnavailable',
  code('core/tasks/NewSessionRuntimePreparation.ets')+';return NewSessionRuntimePreparation;')(class{},class{},row=>row,()=>true,()=>undefined,rows=>rows,class extends Error{});
 t.app.client={getStatus:()=> 'online',invoke:async device=>{t.events.push(['catalog',device]);return localCatalog;}};
 t.app.pluginEngines={};t.app.modelDisplayNames=names;
 t.app.newSessionPreferences={rememberDevice(){}};t.app.newSessionWorktreeLedgerKey=()=> 'scope';
 Object.assign(t.queue,{createDocumentClientId:()=> 'first',hasPersistedDocument:()=>true,
  creationRecord:()=>t.events.some(e=>e[0]==='enqueue')?{firstAccepted:true}:{item:{clientId:'first'}}});
 t.store.createAndEnqueue=async()=>undefined;
 t.Attachments.prototype.copyForCreation=async function(){return this;};
 const globals={OrcaWorkerEntry:class{},NewSessionCreationIntent:class{},CreationAttachmentFiles:class{},bindDurableCreation(){},
  NewSessionAttachments:t.Attachments,NewSessionCreationParams:t.Store.NewSessionCreationParams,NewSessionRuntimePreparation:Preparation,
  RemoteSession:Session,ModelRoutingContext:class{},AppServices:{instance:t.app},util:{generateRandomUUID:()=> 'session'},
  harmonyV12String:(_,key)=>key,serializeComposerDocument:d=>d,emptyComposerDocument:()=>({text:''}),deriveOptimisticSessionTitle:text=>text,
  NEW_SESSION_COMPOSER_DRAFT_ID:'new',MAX_COMPOSER_IMAGES:20,fastModeWireValue:()=>false};
 const catalogs=source('core/tasks/RemoteAgentCatalogs.ets'),pendingAt=catalogs.indexOf('function remoteCatalogNamePending(');
 const Page=Function(...Object.keys(globals),stripTypeScriptTypes(catalogs.slice(pendingAt,catalogs.indexOf('\n}',pendingAt)+2)+'\nclass Page {'+['send','selectedDraftRouteId','createOptions','buildOptimisticSession','applyPendingEditRuntime','currentModelLabel'].map(pageMethod).join('\n')+'}')+';return Page;')(...Object.values(globals));
 const open=()=>Object.assign(new Page(),{inputSession:{advance:()=>1},pageActive:true,input:'hello',incomingRestored:true,selectedDeviceId:'eno-home',
  agentDeviceId:'',selectedAgentKind:'claude-code',model:'',providerId:'',effort:'',permissionMode:'auto',workingDir:'',fastMode:false,fastModeTier:'',
  composerImages:[],fileQueue:{files:[],swapTray(){}},runtimeDefaultsSettled:true,runtimeCatalogReady:true,devices:[],runtimeLoadGeneration:1,
  workspaceKind:'dialogue',remoteAgentCatalogList:[],selectedRouteId:'',selectedRouteDevice:'',routingSnapshot:{catalog:null},
  voiceRun:{clearRecovery(){}},runtimeCatalogScope:'scope',newSessionDocument:{text:'hello'},incomingDelivery:null,
  incomingDraftMatchesTarget:()=>true,canCreateOnDevice:()=>true,currentRuntimeScope:()=> 'scope',hasPluginTarget:()=>false,
  selectedPickerPlugin:()=>undefined,runtimeRequestIsCurrent:()=>true,hostModelNeedsReselection:()=>false,selectedDraftRoute:()=>undefined,
  findModelOption:()=>undefined,editDraftAgentKind:kind=>kind,getUIContext:()=>({getHostContext:()=>({})}),cancelNewSessionDraftCheckpoint(){},onSessionStarted(){}});
 return {names,open};
}
const remoteHaiku={id:'claude-haiku-5-5',label:'Haiku 5.5',providerId:'anthropic',agentDeviceId:'eno-work'};
async function sendRemoteModel(t,option=remoteHaiku){
 const pages=remoteCreationPage(t,[{id:'local-model',providerId:'local'}]);
 await pages.names.setAccountScope('account');
 pages.names.record(option.agentDeviceId,option.providerId,'claude-code',option.id,option.label);
 const page=Object.assign(pages.open(),{agentDeviceId:option.agentDeviceId,model:option.id,providerId:option.providerId,findModelOption:()=>option});
 await page.send();await t.done();
 return pages;
}
test('an ordinary model from another computer is created there without consulting the local model list',async()=>{
 const t=setup();
 await sendRemoteModel(t);
 assert.equal(t.store.getTask('session')?.error??'','');
 const create=t.events.filter(e=>e[0]==='create');
 assert.equal(create.length,1);
 assert.equal(create[0][1][0].agentDeviceId,'eno-work');
 assert.equal(create[0][1][0].deferRuntimeStart,undefined);
 assert.equal(t.events.filter(e=>e[0]==='enqueue').length,1);
});
test('returning a failed remote-model task to the editor keeps its computer and model name',async()=>{
 const t=setup();
 t.store.linkOpener=async()=>{throw Error('offline');};
 const pages=await sendRemoteModel(t);
 assert.equal(t.store.getTask('session').status,'create-failed');
 assert.equal(await t.store.returnToEdit('session'),'edit');
 const editor=pages.open();
 editor.pendingEditDraft=t.store.consumeEditDraft();
 editor.applyPendingEditRuntime('eno-home','claude-code',true);
 assert.equal(editor.agentDeviceId,'eno-work');
 assert.equal(editor.currentModelLabel(),'Haiku 5.5');
 editor.remoteAgentCatalogList=[{deviceId:'eno-work',status:'error',recoverable:true}];
 assert.equal(editor.currentModelLabel(),'Haiku 5.5');
 editor.remoteAgentCatalogList=[{deviceId:'eno-work',status:'error',recoverable:false}];
 assert.equal(editor.currentModelLabel(),'claude-haiku-5-5');
});
for(const [name,agentDeviceId] of [['a model shared by someone else','share:one'],['a model on a computer this phone cannot reach','eno-work']]){
 test(name+' starts creation as soon as the task computer is ready',async()=>{
  const t=setup();
  t.store.targetReady=device=>device==='eno-home';
  await sendRemoteModel(t,{...remoteHaiku,agentDeviceId});
  assert.equal(t.store.getTask('session'),null);
  const create=t.events.filter(e=>e[0]==='create');
  assert.equal(create.length,1);
  assert.equal(create[0][1][0].agentDeviceId,agentDeviceId);
  assert.deepEqual(t.events.filter(e=>e[0]==='catalog'),[['catalog','eno-home']]);
  assert.equal(t.events.filter(e=>e[0]==='enqueue').length,1);
 });
}
test('an unavailable execution computer reported by the task computer fails the creation instead of waiting',async()=>{
 const t=setup(),invoke=t.store.invoke;
 t.store.targetReady=device=>device==='eno-home';
 t.store.invoke=async(task,channel,args)=>{
  if(channel==='create')throw Error('DEVICE_OFFLINE');
  return invoke(task,channel,args);
 };
 await sendRemoteModel(t);
 assert.equal(t.store.getTask('session').status,'create-failed');
 assert.match(t.store.getTask('session').error,/DEVICE_OFFLINE/);
});
test('a plugin engine on another computer still waits for that computer',async()=>{
 const t=setup(),p=t.params(),online=new Set(['pc']);
 t.store.targetReady=device=>online.has(device);
 t.store.createAndEnqueue=async()=>undefined;
 t.queue.creationRecord=()=>t.events.some(e=>e[0]==='enqueue')?{firstAccepted:true}:{item:{clientId:'first'}};
 p.intent={};
 Object.assign(p.session,{agentKind:'acp',agentDeviceId:'eno-work'});
 t.store.start(p);
 assert.equal(t.store.getTask('session').status,'waiting-connection');
 assert.deepEqual(t.events.filter(e=>e[0]==='create'),[]);
 online.add('eno-work');
 t.store.onCreationTargetReady('eno-work');
 await new Promise(resolve=>setImmediate(resolve));
 await t.done();
 assert.equal(t.events.filter(e=>e[0]==='create').length,1);
});
test('a returned draft with a shared model becomes selectable again without opening the picker',async()=>{
 const t=remoteModelPage();
 t.shareReply({shares:[receivedShare()]});
 Object.assign(t.view,{composerModelPopupOpen:false,agentDeviceId:'share:one'});
 await t.view.refreshRemoteAgentCatalogs();
 await new Promise(resolve=>setImmediate(resolve));
 assert.deepEqual(t.view.visibleModelOptions().map(row=>row.agentDeviceId),['share:one']);
 assert.deepEqual(t.calls.map(([device,channel])=>[device,channel]),[['home','maker:provider-share:received-catalogs']]);
 assert.deepEqual(t.refreshed,[]);
});
test('capabilities of a shared model are read from the task computer',async()=>{
 const page=source('pages/TaskPage.ets'),start=page.indexOf('  private modelCapabilitiesOn(');
 const Page=Function('AppServices','RelayRoute',stripTypeScriptTypes('class Page {'+page.slice(start,page.indexOf('\n  }',start)+4)+'}')+';return Page;')(
  {instance:{auth:{sessionEpoch:1}}},{instance:{generation:1}});
 const asked=[],view=Object.assign(new Page(),{deviceId:'eno-home',modelCapabilityReads:new Map(),
  invokeContextRpc:async(_channel,_args,device)=>{asked.push(device??'eno-home');return {};}});
 await view.modelCapabilitiesOn('codex','share:one');
 await view.modelCapabilitiesOn('codex','eno-work');
 assert.deepEqual(asked,['eno-home','eno-work']);
});
