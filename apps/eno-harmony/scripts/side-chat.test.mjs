// Production state machines, with device-link/storage adapters only. No host or model writes.
import test from 'node:test';
import { normalizeTaskTags } from '../entry/src/main/ets/core/tasks/homeActions.js';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {stripTypeScriptTypes} from 'node:module';
const root=new URL('../entry/src/main/ets/',import.meta.url), read=p=>readFileSync(new URL(p,root),'utf8');
const strip=p=>read(p).replace(/^import[\s\S]*?;\n/gm,'').replace(/^export /gm,'');
class Memory{data=new Map();async get(k,d){return this.data.get(k)??d;}async set(k,v){this.data.set(k,v);}}
let ids=0;const warnings=[];
const sources=['core/tasks/ModelSpeed.ets','core/tasks/TaskModels.ets','core/shared-tasks/SharedTaskModels.ets',
 'core/shared-tasks/SharedTaskScope.ets','core/tasks/TaskFork.ets','core/tasks/SideChatClose.ets','core/tasks/SideChatStore.ets'].map(strip).join('\n');
const api=Function('normalizeTaskTags','util','WorkspacePreferenceStorage','DlInvokeOptions','unwrapInvokeResult','hilog','REQUEST_TIMEOUT_MS',stripTypeScriptTypes(sources)+
 ';return {truncateSideChatQuote,SideChatStore,SideChatCloseOptions,closeSideChat,deleteUnpromotedSideChat,RemoteSession,canUseSideChats,sideChatVisibleMessages,mergeVisibleSideChats,sideChatErrorKey,sharedTaskGuestPeerKey};')(
 normalizeTaskTags,{generateRandomUUID:()=>`child-${++ids}`},Memory,class{},x=>x,{warn:(...v)=>warnings.push(v)},30_000);
const {SideChatStore,SideChatCloseOptions,closeSideChat,RemoteSession}=api;
const child=extra=>Object.assign(new RemoteSession(),{id:'c',parentSessionId:'p',status:'active',source:'side-chat'},extra);
function closing(extra={}){
 const options=new SideChatCloseOptions(), calls=[],confirms=[],finishes=[],discards=[];
 options.row=child(extra);options.parentId='p';options.current=()=>true;
 options.readLocal=()=>options.row;options.getSession=async()=>options.row;
 options.confirm=async kind=>{confirms.push(kind);return true;};
 options.invoke=async(c,args)=>{calls.push([c,args]);return {...options.row,status:args[1].status};};
 options.finish=async status=>finishes.push(status);options.discard=async row=>discards.push(row.id);
 return {options,calls,confirms,finishes,discards};
}
test('unpromoted child closes with deleteTarget side-chat, never ordinary task deletion',async()=>{
 const {options,calls,confirms,finishes}=closing();assert.ok(await closeSideChat(options));
 assert.deepEqual(confirms,['unpromoted']);assert.deepEqual(calls,[['local-db:sessions:patch-meta',['c',{status:'deleted',deleteTarget:'side-chat'}]]]);assert.deepEqual(finishes,['deleted']);
});
test('only exact legacy field rejection permits plain delete; timeout and other invalid params never replay',async()=>{
 for(const message of ['[IPC_ERROR] [INVALID_PARAMS] field not allowed in patch-meta: deleteTarget','[IPC_ERROR] [INVOKE_TIMEOUT] lost','[INVALID_PARAMS] wrong child']){
  const {options,calls}=closing();options.invoke=async(c,args)=>{calls.push(args);if(calls.length===1)throw Error(message);};
  if(message.includes('field not allowed')){assert.ok(await closeSideChat(options));assert.deepEqual(calls[1],['c',{status:'deleted'}]);}
  else await assert.rejects(closeSideChat(options));assert.equal(calls.length,message.includes('field not allowed')?2:1);
 }
});
test('promoted child closes with linked archive and a second authoritative read',async()=>{
 const {options,calls,confirms,finishes}=closing({sideChatPromoted:true});let reads=0;options.getSession=async()=>{reads++;return options.row;};
 assert.ok(await closeSideChat(options));assert.deepEqual(confirms,['promoted']);assert.equal(reads,2);
 assert.deepEqual(calls[0][1][1],{status:'archived',archiveSideChatParentId:'p'});assert.deepEqual(finishes,['archived']);
});
test('old host rejecting linked archive never receives an ordinary archive fallback',async()=>{
 const {options,calls,finishes}=closing({sideChatPromoted:true});options.invoke=async(c,args)=>{calls.push(args);throw Error('[IPC_ERROR] [INVALID_PARAMS] field not allowed in patch-meta: archiveSideChatParentId');};
 await assert.rejects(closeSideChat(options));assert.equal(calls.length,1);assert.deepEqual(finishes,[]);
});
test('promotion between selection and read requires new confirmation and archives instead of deleting',async()=>{
 const {options,calls,confirms}=closing();options.getSession=async()=>child({sideChatPromoted:true});
 assert.ok(await closeSideChat(options));assert.deepEqual(confirms,['unpromoted','promoted']);assert.equal(calls[0][1][1].status,'archived');
});
test('promotion racing delete precondition re-reads and switches to linked archive',async()=>{
 const {options,calls,confirms}=closing();let reads=0;options.getSession=async()=>child({sideChatPromoted:++reads>1});
 options.invoke=async(c,args)=>{calls.push(args);if(calls.length===1)throw Error('[IPC_ERROR] [PRECONDITION_FAILED] promoted');};
 assert.ok(await closeSideChat(options));assert.deepEqual(confirms,['unpromoted','promoted']);assert.equal(calls[1][1].archiveSideChatParentId,'p');
});
test('team promotion while confirming archive warns again about workers',async()=>{
 const {options,confirms}=closing({sideChatPromoted:true});let reads=0;options.getSession=async()=>child({sideChatPromoted:true,orcaRole:++reads>1?'lead':''});
 assert.ok(await closeSideChat(options));assert.deepEqual(confirms,['promoted','promoted-running']);
});
test('pending draft discards locally; host confirmation during prompt is re-evaluated before deleting',async()=>{
 const a=closing({pendingLocalCreation:true});assert.ok(await closeSideChat(a.options));assert.deepEqual(a.discards,['c']);assert.equal(a.calls.length,0);
 const b=closing({pendingLocalCreation:true});b.options.readLocal=()=>child();assert.ok(await closeSideChat(b.options));assert.deepEqual(b.discards,[]);assert.equal(b.calls.length,1);
});
test('cancelled confirmation, changed owner or wrong parent never writes',async()=>{
 for(const kind of ['cancel','owner','parent']){
  const {options,calls}=closing();if(kind==='cancel')options.confirm=async()=>false;
  if(kind==='owner')options.current=()=>false;if(kind==='parent')options.getSession=async()=>child({parentSessionId:'other'});
  assert.equal(await closeSideChat(options),false);assert.equal(calls.length,0);
 }
});
test('exact missing session finalizes locally; missing channel error is not a missing session',async()=>{
 for(const message of ['[IPC_ERROR] [NOT_FOUND] Session 不存在','[IPC_ERROR] [NOT_FOUND] No handler']){
  const {options,finishes}=closing();options.getSession=async()=>{throw Error(message);};
  if(message.includes('Session 不存在')){assert.ok(await closeSideChat(options));assert.deepEqual(finishes,['deleted']);}
  else {await assert.rejects(closeSideChat(options));assert.deepEqual(finishes,[]);}
 }
});
const tick=()=>new Promise(r=>setImmediate(r));
function fixture(memory=new Memory(), timeout){
 const rows=new Map(),calls=[],cleared=[];let owner='account/route/epoch',stable='account/route';
 let handler=async(c,args)=>({});
 const client={invoke:async(device,options)=>{options.preSend();calls.push([device,options.channel,options.args]);return handler(options.channel,options.args);}};
 const tasks={findSessionById:(id,device)=>rows.get(device+':'+id),upsertSession:(device,row)=>rows.set(device+':'+row.id,row),removeLocalSession:(device,id)=>rows.delete(device+':'+id)};
 const store=new SideChatStore(client,tasks,()=>owner,()=>stable,async()=>{},async(d,c)=>cleared.push([d,c]),memory,timeout);
 const parent=Object.assign(new RemoteSession(),{id:'p',title:'Main',status:'active',model:'model',agentKind:'codex'});
 return {store,rows,calls,cleared,parent,memory,setHandler:v=>handler=v,setOwner:v=>owner=v,setStable:v=>stable=v};
}
test('new host opens optimistic editor with saved child id before host work finishes',async()=>{
 const f=fixture();let finish;const wait=new Promise(r=>finish=r);f.setHandler(async(c,[request])=>{await wait;return child({id:request.childId,createdAt:'2026-01-01'});});
 const preview=await f.store.create(f.parent,'pc',true);assert.equal(preview.pendingLocalCreation,true);assert.equal(preview.parentSessionId,'p');
 assert.equal(JSON.parse([...f.memory.data.values()][0])[0].id,preview.id);assert.equal(f.rows.get('pc:'+preview.id),preview);
 finish();await tick();assert.equal(f.rows.get('pc:'+preview.id).pendingLocalCreation,false);
});
test('explicit retry reuses the original child id and preserves its editor; no automatic create loop',async()=>{
 const f=fixture();f.setHandler(async()=>{throw Error('[IPC_ERROR] [NO_PRIOR_ASSISTANT]');});
 const preview=await f.store.create(f.parent,'pc',true);await tick();assert.equal(f.calls.length,1);assert.equal(preview.sideChatCreationError,'v142_side_wait_reply');
 f.setHandler(async(c,[request])=>child({id:request.childId}));await f.store.retry(preview,'pc');
 assert.deepEqual(f.calls.map(c=>c[2][0].childId),[preview.id,preview.id]);assert.equal(f.rows.get('pc:'+preview.id).pendingLocalCreation,false);assert.equal(f.cleared.length,0);
});
test('discard fences an in-flight create and deletes its late child without reviving the local draft',async()=>{
 const f=fixture();let finish;const wait=new Promise(r=>finish=r);f.setHandler(async(c,[request])=>{
  if(c==='maker:side-chat:v1'){await wait;return child({id:request.childId});}return {};
 });
 const preview=await f.store.create(f.parent,'pc',true);await tick();await f.store.discard(preview,'pc');assert.equal(f.rows.has('pc:'+preview.id),false);
 finish();await tick();assert.equal(f.rows.has('pc:'+preview.id),false);assert.deepEqual(f.calls[1][2],[preview.id,{status:'deleted',deleteTarget:'side-chat'}]);assert.deepEqual(f.cleared,[['pc',preview.id]]);
});
test('host-confirmed child is not replaced by an error preview when create reply fails',async()=>{
 const f=fixture();f.setHandler(async(c,[request])=>{f.rows.set('pc:'+request.childId,child({id:request.childId}));throw Error('[INVOKE_TIMEOUT]');});
 const preview=await f.store.create(f.parent,'pc',true);await tick();assert.equal(f.rows.get('pc:'+preview.id).pendingLocalCreation,false);
});
test('restoring saved drafts is read-only; retry identities stay separate across accounts and computers',async()=>{
 const f=fixture();f.setHandler(async()=>{throw Error('[DEVICE_OFFLINE]');});const preview=await f.store.create(f.parent,'pc',true);await tick();
 const restarted=fixture(f.memory);restarted.setHandler(async(c)=>{assert.equal(c,'maker:side-chat:list:v1');return [];});
 const restored=await restarted.store.list(restarted.parent,'pc');assert.equal(restored[0].id,preview.id);assert.ok(restored[0].sideChatCreationError);
 assert.deepEqual(await restarted.store.list(restarted.parent,'other-pc'),[]);restarted.setStable('other-account/route');assert.deepEqual(await restarted.store.list(restarted.parent,'pc'),[]);
});
test('old host uses the original positional create call and awaits its canonical task',async()=>{
 const f=fixture();f.setHandler(async(c,args)=>{assert.deepEqual(args,['p']);return child();});const ready=await f.store.create(f.parent,'pc',false);
 assert.equal(ready.id,'c');assert.equal(ready.pendingLocalCreation,false);assert.equal(f.memory.data.size,0);
});
test('late response after account switch never writes the new account task store',async()=>{
 const f=fixture();let finish;const wait=new Promise(r=>finish=r);f.setHandler(async(c,[q])=>{await wait;return child({id:q.childId});});
 const preview=await f.store.create(f.parent,'pc',true);f.rows.clear();f.setOwner('new-account');finish();await tick();assert.equal(f.rows.size,0);
});
test('eligibility and inherited history boundary follow Mobile',()=>{
 const f=fixture();assert.ok(api.canUseSideChats(f.parent,'pc'));
 for(const patch of [{source:'bot'},{source:'review'},{pendingLocalCreation:true},{remoteHostId:'ssh'}])assert.equal(api.canUseSideChats({...f.parent,...patch},'pc'),false);
 assert.equal(api.canUseSideChats(f.parent,api.sharedTaskGuestPeerKey('task','member','pc')),false);
 const rows=[{createdAt:'2026-01-01T00:00:00Z'},{createdAt:'2026-01-02T00:00:00Z'}];
 assert.equal(api.sideChatVisibleMessages(f.parent,rows),rows);assert.deepEqual(api.sideChatVisibleMessages(child({createdAt:'2026-01-02T00:00:00Z'}),rows),[rows[1]]);
});
function extract(name){const s=read('pages/TaskPage.ets'),start=s.search(new RegExp('  (?:private )?(?:async )?'+name+'\\('));assert.notEqual(start,-1);return s.slice(start,s.indexOf('\n  }',start)+4);}
test('actual page blocks all remote session startup until optimistic side chat is confirmed',()=>{
 let session=child({pendingLocalCreation:true}),starts=0;const app={newSessionCreations:{takeOrcaFailure:()=>'',getTask:()=>undefined,getRecoveryPresentation:()=>undefined,shouldBlockSessionSync:()=>false}};
 const Page=Function('AppServices',stripTypeScriptTypes('class Page{'+extract('refreshNewSessionCreation')+'}')+';return Page;')({instance:app});
 const page=Object.assign(new Page(),{sessionId:'c',session:()=>session,v12String:k=>k,startSessionSyncOnce:()=>starts++});
 page.refreshNewSessionCreation();assert.equal(starts,0);assert.equal(page.newSessionCreationStatus,'running');session.sideChatCreationError='failed';
 page.refreshNewSessionCreation();assert.equal(starts,0);assert.equal(page.newSessionCreationStatus,'create-failed');
 session=child();page.refreshNewSessionCreation();assert.equal(starts,1);assert.equal(page.newSessionCreationStatus,'');
});
test('only a finished main task reply with copyable text can start a quoted side chat',()=>{
 const Page=Function('canUseSideChats','richAnswerText',stripTypeScriptTypes('class Page{'+extract('sideChatQuote')+'}')+';return Page;')(api.canUseSideChats,text=>text);
 const parent=fixture().parent;
 const item={kind:'assistant',body:'Reply',isTurnFinalAssistant:true,message:{isStreaming:false}};
 const page=Object.assign(new Page(),{deviceId:'pc',session:()=>parent,onSideList:()=>{},messageActionItem:()=>item});
 assert.equal(page.sideChatQuote(),'Reply');
 for(const patch of [{kind:'user'},{isTurnFinalAssistant:false},{body:'   '},{message:{isStreaming:true}}]){
  page.messageActionItem=()=>({...item,...patch});
  assert.equal(page.sideChatQuote(),'');
 }
 page.messageActionItem=()=>item;
 page.session=()=>child();
 assert.equal(page.sideChatQuote(),'');
 page.session=()=>child({sideChatPromoted:true});
 assert.equal(page.sideChatQuote(),'');
 page.session=()=>parent;
 page.onSideList=undefined;
 assert.equal(page.sideChatQuote(),'');
});
test('offline discovery restores failed drafts locally without invoking any host create',async()=>{
 const f=fixture();f.setHandler(async()=>{throw Error('[DEVICE_OFFLINE]');});const preview=await f.store.create(f.parent,'pc',true);await tick();
 const restarted=fixture(f.memory);restarted.setHandler(async()=>{throw Error('unexpected network');});
 const rows=await restarted.store.pending(restarted.parent,'pc');assert.equal(rows[0].id,preview.id);assert.equal(restarted.calls.length,0);
});
test('discard finishing after an account switch cannot remove the next account task with the same id',async()=>{
 const f=fixture();f.setHandler(async()=>{throw Error('[DEVICE_OFFLINE]');});const preview=await f.store.create(f.parent,'pc',true);await tick();
 f.store.clearLocal=async()=>{f.setOwner('other-account');f.rows.set('pc:'+preview.id,child({id:preview.id,title:'Other account'}));};
 await f.store.discard(preview,'pc');assert.equal(f.rows.get('pc:'+preview.id).title,'Other account');
});
test('account switch during saved-id cleanup cannot restore another old-account pending child',async()=>{
 const f=fixture();f.setHandler(async()=>{throw Error('[DEVICE_OFFLINE]');});
 const a=await f.store.create(f.parent,'pc',true),b=await f.store.create(f.parent,'pc',true);await tick();
 f.setHandler(async(c,args)=>c==='maker:side-chat:list:v1'?[{id:a.id}]:child({id:a.id}));
 const original=f.memory.set.bind(f.memory);f.memory.set=async(k,v)=>{await original(k,v);f.setOwner('other-account');f.rows.clear();};
 await assert.rejects(f.store.list(f.parent,'pc'),/CANCELLED/);assert.equal(f.rows.has('pc:'+b.id),false);
});
test('corrupt saved follow-up identities do not block opening this parent again',async()=>{
 for (const raw of ['{broken','{}','[null,{"id":7,"createdAt":"date"}]']) {
  const f=fixture();f.memory.data.set('cindy.sideChatCreation.v1:'+JSON.stringify(['account/route','pc','p']),raw);
  f.setHandler(async()=>[]);
  assert.deepEqual(await f.store.pending(f.parent,'pc'),[]);
  assert.deepEqual(await f.store.list(f.parent,'pc'),[]);
 }
});

test('a silent host leaves creation pending with an explicit failure and no automatic retry', async () => {
 const f=fixture(new Memory(), 10);
 f.setHandler(async()=>new Promise(()=>{}));
 const preview=await f.store.create(f.parent,'pc',true);
 await new Promise(resolve=>setTimeout(resolve,30));
 assert.equal(f.rows.get('pc:'+preview.id).sideChatCreationError,'v142_side_create_failed');
 assert.equal(f.calls.length,1);
 const {options}=closing();
 options.row=preview;options.readLocal=id=>f.rows.get('pc:'+id);
 options.discard=row=>f.store.discard(row,'pc');
 assert.equal(await closeSideChat(options),true);
 assert.deepEqual(await fixture(f.memory).store.pending(f.parent,'pc'),[]);
});

test('an interrupted close can restore a cached pending draft and close it again', async () => {
 const f=fixture();
 f.setHandler(async()=>{throw Error('[DEVICE_OFFLINE]');});
 const preview=await f.store.create(f.parent,'pc',true);await tick();
 const restarted=fixture(f.memory);
 restarted.rows.set('pc:'+preview.id,child({id:preview.id,pendingLocalCreation:true}));
 const [restored]=await restarted.store.pending(restarted.parent,'pc');
 assert.equal(restored.sideChatCreationError,'v142_side_create_failed');
 const {options}=closing();
 options.row=restored;options.readLocal=id=>restarted.rows.get('pc:'+id);
 options.discard=row=>restarted.store.discard(row,'pc');
 assert.equal(await closeSideChat(options),true);
 assert.equal(restarted.calls.length,0);
 assert.deepEqual(await fixture(f.memory).store.pending(f.parent,'pc'),[]);
});

test('new side chat stores the truncated quote on the child before opening its pane',async()=>{
 const calls=[];
 const app={sideChats:{create:async()=>child()},composerDrafts:{save:(id,draft,device)=>calls.push([id,draft,device])}};
 const Page=Function('AppServices','canUseSideChats','truncateSideChatQuote',stripTypeScriptTypes(strip('core/messages/ComposerDocument.ets')+
  'class Page{'+extract('createSideChat')+'}')+';return Page;')({instance:app},api.canUseSideChats,api.truncateSideChatQuote);
 const page=Object.assign(new Page(),{deviceId:'pc',session:()=>fixture().parent,presentationScope:()=>({deviceId:'pc'}),
  isCurrentPresentationScope:()=>true,collapseComposerSurface:()=>{},onShowSide:id=>calls.push(id)});
 assert.equal(api.truncateSideChatQuote('a'.repeat(4000)),'a'.repeat(4000));
 await page.createSideChat('a'.repeat(4001));
 assert.equal(calls[0][0],'c');
 assert.equal(calls[0][1].nodes.length,1);
 assert.equal(calls[0][1].nodes[0].type,'quote');
 assert.equal(calls[0][1].nodes[0].text,'a'.repeat(4000)+'…');
 assert.equal(calls[0][2],'pc');
 assert.equal(calls[1],'c');
 await page.createSideChat();
 assert.deepEqual(calls.slice(2),['c']);
});

test('confirmed side-chat startup restores and releases deferred input only after readiness', () => {
 let row=child({pendingLocalCreation:true}),calls=[];
 let queued=false;
 const queue={activateSession:()=>{},restoreCreationFollowers:()=>calls.push('restore'),
  shouldDeferNewInput:()=>queued,enableDeferredDispatch:(_device,session)=>calls.push(session.id),
  refreshThenPumpConnection:async()=>{}};
 const app={auth:{sessionEpoch:1},inputQueue:queue,interactions:{activateSession:()=>{},refreshPending:async()=>{}},
  goals:{refresh:async()=>{}},newSessionCreations:{takeOrcaFailure:()=>'',getTask:()=>undefined,getRecoveryPresentation:()=>undefined,shouldBlockSessionSync:()=>false}};
 const Page=Function('AppServices',stripTypeScriptTypes('class Page{'+extract('refreshNewSessionCreation')
  +extract('startSessionSyncOnce')+extract('shouldDeferComposerSend')+'}')+';return Page;')({instance:app});
 const page=Object.assign(new Page(),{deviceId:'pc',sessionId:'c',paneActive:true,paneAccountEpoch:1,
  session:()=>row,isCreationBlockingRemoteOps:()=>false,loadComposerCapabilities:async()=>{},loadTurnChanges(){},invokeContextRpc:async()=>{},beginInitialLoad:()=>{}});
 page.refreshNewSessionCreation();assert.deepEqual(calls,[]);
 assert.equal(page.shouldDeferComposerSend(),true);
 queued=true;
 row=child();page.refreshNewSessionCreation();page.refreshNewSessionCreation();
 assert.deepEqual(calls,['restore','c']);
});

test('discard removes the parent list receipt instead of retaining the old optimistic row', async () => {
 const f=fixture();
 f.setHandler(async()=>{throw Error('[DEVICE_OFFLINE]');});
 const draft=await f.store.create(f.parent,'pc',true);await tick();
 const sibling=child({id:'sibling'});
 f.rows.set('pc:sibling',sibling);
 const previous=api.mergeVisibleSideChats([sibling],[...f.rows.values()],f.parent.id);
 assert.equal(previous.length,2);
 await f.store.discard(draft,'pc');
 assert.deepEqual(api.mergeVisibleSideChats(previous,[...f.rows.values()],f.parent.id).map(row=>row.id),['sibling']);
 assert.deepEqual(await f.store.pending(f.parent,'pc'),[]);
});

test('side chat numbering follows host order, then saved pending order without duplicates',()=>{
 const rows=[child({id:'z'}),child({id:'archived',status:'archived'}),child({id:'a'}),child({id:'other',parentSessionId:'other'}),
  child({id:'gone',status:'deleted'}),child({id:'b',pendingLocalCreation:true}),child({id:'c',pendingLocalCreation:true})];
 const tabs=api.mergeVisibleSideChats(rows,rows.slice().reverse(),'p');
 assert.deepEqual(tabs.map(row=>row.id),['z','a','b','c']);
});

test('the pane keeps each selection across content switches, restores split before dismissing, and closes to the main task',()=>{
 const Page=Function('AppServices',stripTypeScriptTypes(strip('pages/TaskAuxPaneState.ets')+
  'class Page{aux=new TaskAuxPaneState();'+['showSideChat','sideClosed','openWorkers','workerVisible','setAux','returnToLead','layoutChanged','leadVisible'].map(extract).join('')+
  '}')+';return Page;')({instance:{}});
 const events=[];
 const page=Object.assign(new Page(),{role:'lead',allowSideBySide:true,sideIds:['one','two'],sideId:'one',
  selected:[{id:'worker'}],getUIContext:()=>({getFocusController:()=>({clearFocus:()=>{}})}),
  onAuxPaneChange:(open,expanded)=>events.push([open,expanded]),syncSideActivity:()=>{},
  closeCollaborationWorkerSheet:()=>{},syncVisibleWorkerSelection:()=>{}});
 page.openWorkers();
 page.showSideChat('two');
 assert.equal(page.aux.content,'side');
 page.openWorkers();
 assert.equal(page.aux.content,'workers');
 assert.equal(page.selected[0].id,'worker');
 page.showSideChat('');
 assert.equal(page.sideId,'two');
 page.showSideChat('');
 assert.equal(page.aux.content,'');
 page.showSideChat('');
 page.setAux(new page.aux.constructor('side',true));
 assert.equal(page.returnToLead(),true);
 assert.equal(page.aux.content,'side');
 assert.equal(page.returnToLead(),true);
 assert.equal(page.returnToLead(),false);
 assert.deepEqual(events.slice(-3),[[true,true],[true,false],[false,false]]);
 page.showSideChat('');
 page.setAux(new page.aux.constructor('side',true));
 page.allowSideBySide=false;
 page.layoutChanged();
 assert.equal(page.leadVisible(),false);
 assert.equal(page.aux.expanded,false);
 page.allowSideBySide=true;
 page.layoutChanged();
 assert.equal(page.leadVisible(),true);
 assert.equal(page.aux.content,'side');
 assert.equal(page.sideId,'two');
 page.sideClosed('two');
 assert.deepEqual(page.sideIds,['one']);
 assert.equal(page.aux.content,'');
});

test('divider commits a shared width and resolves each overrun only on release',()=>{
 const methods=['leadPaneWidth','resetDivider','commitWidth','dragDivider'].map(extract).join('\n');
 const Pane=Function(stripTypeScriptTypes(strip('components/common/SplitHandleInteraction.ets')+
  strip('pages/TaskSplitLayout.ets')+'class Pane{'+methods+'}')+';return Pane;')();
 const events=[];
 const pane=Object.assign(new Pane(),{shown:true,widthVp:1000,
  leadPaneFraction:0.5,dividerPreviewWidth:-1,onClose:()=>events.push('close'),onExpand:()=>events.push('expand')});
 for(const offset of [50,-500,500]){
  pane.dividerDragging=true;
  pane.dividerStartWidth=pane.leadPaneWidth();
  const before=events.length;
  pane.dragDivider(offset,false);
  assert.equal(events.length,before);
  pane.dragDivider(offset,true);
  assert.equal(pane.leadPaneWidth(),550);
 }
 assert.deepEqual(events,['expand','close']);
 pane.shown=false;
 pane.commitWidth(400);
 assert.equal(pane.leadPaneWidth(),550);
});

test('an offline side list keeps confirmed children together with pending drafts', async () => {
 const parent = fixture().parent;
 const rows = [child({ id: 'confirmed', parentSessionId: parent.id })];
 const app = { tasks: { getSessions: () => rows }, sideChats: {
  list: async () => { throw new Error('offline'); },
  pending: async () => rows.push(child({ id: 'local', parentSessionId: parent.id, pendingLocalCreation: true }))
 }};
 const Page = Function('AppServices','canUseSideChats',stripTypeScriptTypes('class Page{'+extract('loadSideChats')+
  '}')+';return Page;')({instance:app},api.canUseSideChats);
 const seen = [];
 const page = Object.assign(new Page(), { session:()=>parent, deviceId:'pc', sideChatIds:[],
  sideChatLoadGeneration:0, presentationScope:()=>({deviceId:'pc'}), isCurrentPresentationScope:()=>true,
  onSideList:list=>seen.push(list.map(row=>row.id)) });
 await page.loadSideChats();
 assert.deepEqual(seen, [['confirmed'], ['confirmed','local']]);
});

test('a late list reply preserves a newly opened child and cannot restore a closed tab',async()=>{
 let finish;
 const pending=new Promise(resolve=>finish=resolve);
 const app={sideChats:{list:()=>pending},tasks:{getSessions:()=>[],findSessionById:id=>child({id})}};
 const Page=Function('AppServices','canUseSideChats',stripTypeScriptTypes('class Page{'+extract('loadSideChats')+
  '}')+';return Page;')({instance:app},api.canUseSideChats);
 let ids;
 const page=Object.assign(new Page(),{session:()=>fixture().parent,deviceId:'pc',sideChatIds:['closed','first'],
  sideChatLoadGeneration:0,presentationScope:()=>({deviceId:'pc'}),isCurrentPresentationScope:()=>true,
  onSideList:rows=>{ids=rows.map(row=>row.id);}});
 const load=page.loadSideChats();
 page.sideChatIds=['first','new'];
 finish([child({id:'closed'}),child({id:'first'})]);
 await load;
 assert.deepEqual(ids,['first','new']);
});

test('archiving the last visible side chat removes its tab and collapses the open pane',()=>{
 const app={tasks:{findSessionById:()=>child({status:'archived'})}};
 const Page=Function('AppServices',stripTypeScriptTypes(strip('pages/TaskAuxPaneState.ets')+
  'class Page{'+extract('syncSideMembership')+extract('setAux')+'}')+';return Page;')({instance:app});
 const events=[];
 const page=Object.assign(new Page(),{paneSessionId:'p',paneDeviceId:'pc',sideIds:['c'],sideId:'c',
  aux:{content:'side',expanded:true},closeCollaborationWorkerSheet:()=>{},
  getUIContext:()=>({getFocusController:()=>({clearFocus:()=>{}})}),
  onAuxPaneChange:(open,expanded)=>events.push([open,expanded])});
 page.syncSideMembership();
 assert.deepEqual(page.sideIds,[]);
 assert.equal(page.sideId,'');
 assert.deepEqual(events,[[false,false]]);
});

const partnerPresentation=read('pages/TaskPage.ets').match(/class FolderTarget [\s\S]*?class PartnerPresentation extends TaskSplitDetailPresentation [\s\S]*?\n}/)[0];

test('outer screen handoff restores the selected side chat and back first restores the split',()=>{
 const scope=strip('pages/TaskScrollState.ets');
 const guard=scope.slice(scope.indexOf('function taskSplitPresentationFor('),scope.indexOf('type WorkerPaneIntentChange'));
 const methods=['captureSplitPresentation','restoreSplitPresentation','partnerKind','workerVisible','sideBySide','leadVisible',
  'setAux','returnToLead','layoutChanged'].map(extract).join('\n');
 const make=Function('AppServices',stripTypeScriptTypes(strip('components/common/SplitHandleInteraction.ets')+
  strip('pages/TaskSplitLayout.ets')+strip('pages/TaskAuxPaneState.ets')+partnerPresentation+guard+'class Detail{'+methods+'}')+
  ';return {Detail, handoffTaskSplitRouteSelection,consumeTaskSplitRouteSelection};')({instance:{auth:{sessionEpoch:7}}});
 const base={mounted:true,paneActive:true,paneDeviceId:'pc',paneSessionId:'p',epoch:7,selected:[],leadPaneFraction:0.5,
  closeCollaborationWorkerSheet:()=>{},getUIContext:()=>({getFocusController:()=>({clearFocus:()=>{}})}),
  syncSideActivity:()=>{},syncVisibleWorkerSelection:()=>{}};
 const phone=Object.assign(new make.Detail(),base,{allowSideBySide:false,sideIds:['one','two'],sideId:'two',
  sideContent:{splitReadingMessage:()=>'anchor'},aux:{content:'side',expanded:false}});
 const token=make.handoffTaskSplitRouteSelection('pc','p','',phone.captureSplitPresentation(),true);
 const snapshot=make.consumeTaskSplitRouteSelection(token).presentation;
 const events=[];
 const wide=Object.assign(new make.Detail(),base,{allowSideBySide:true,aux:{content:'',expanded:false},
  initialPresentation:structuredClone(snapshot),onAuxPaneChange:(open,expanded)=>events.push([open,expanded])});
 wide.restoreSplitPresentation();
 assert.deepEqual(events,[[true,false]]);
 assert.deepEqual(wide.sideIds,['one','two']);
 assert.equal(wide.sideId,'two');
 assert.equal(wide.restoredPresentation.sideMessage,'anchor');
 assert.equal(wide.sideBySide(),true);
 wide.setAux(new wide.aux.constructor('side',true));
 assert.equal(wide.sideBySide(),false);
 assert.equal(wide.leadVisible(),false);
 assert.equal(wide.returnToLead(),true);
 assert.equal(wide.sideBySide(),true);
 assert.equal(wide.returnToLead(),true);
 assert.equal(wide.aux.content,'');
});

test('collaboration icon activity follows live and completed worker updates on the current device',()=>{
 const store=strip('core/tasks/TaskStore.ets');
 const methods=['noteOrcaTeamActivity','orcaRunningLeadKeys','isOrcaLeadRunning'].map(name=>{
  const i=store.indexOf('  '+name+'(');
  return store.slice(i,store.indexOf('\n  }',i)+4);
 }).join('\n');
 const keys=store.slice(store.indexOf('function liveActivityKeyPrefix('),store.indexOf('function liveActivityKeySuffix('));
 const Store=Function('isTaskListSession',stripTypeScriptTypes(keys+'class Store{'+methods+'}')+';return Store;')(()=>true);
 const tasks=Object.assign(new Store(),{orcaTeamActivity:new Map(),orcaWorkerActivityHosts:new Set(),
  findSessionById:()=>({id:'lead',status:'active',orcaRole:'lead'}),getLiveActivity:()=>null});
 const Detail=Function('AppServices',stripTypeScriptTypes('class Detail{'+extract('syncWorkerActivity')+'}')+
  ';return Detail;')({instance:{tasks,auth:{sessionEpoch:3}}});
 const detail=Object.assign(new Detail(),{epoch:3,paneDeviceId:'pc',paneSessionId:'lead',workers:[],workersNeedingInteraction:[]});
 tasks.notify=()=>detail.syncWorkerActivity();
 tasks.noteOrcaTeamActivity('other','lead',true);
 assert.equal(detail.workerRunning,false);
 tasks.noteOrcaTeamActivity('pc','lead',true);
 assert.equal(detail.workerRunning,true);
 tasks.noteOrcaTeamActivity('pc','lead',false);
 assert.equal(detail.workerRunning,false);
});

function partnerDetail(){
 const events=[],bindings=new Map();
 const roster={
  topicIndex:async()=>[{sessionId:'first'},{sessionId:'second'}],
  verifyTopic:async(device,topic)=>events.push(['verify',device,topic.sessionId]),
  enterTopic:(device,topic)=>{bindings.set(topic.sessionId,topic);events.push(['enter',device,topic.sessionId])},
  topic:(_,id)=>bindings.get(id),
  leaveTopic:(device,id)=>{bindings.delete(id);events.push(['leave',device,id])},
 };
 const app={auth:{sessionEpoch:1},teammateRoster:roster,tasks:{
  getLiveActivity:id=>id==='second'?{phase:'running'}:null,
  findSessionById:id=>({title:id}),
 }};
 const methods=['captureSplitPresentation','restoreSplitPresentation','workerVisible','leadVisible','partnerKind','partnerAvailable','collaborationRows','syncPartnerScope','workspaceChanged',
  'setTopics','activationChanged','applyWorkerPaneIntentChange','scheduleBackgroundTasks','taskChanged','partnerTabs','partnerSelection','selectPartner','setAux','restorePartner','returnToLead'].map(extract).join('\n');
 const detail=read('pages/TaskPage.ets').split('export struct OrcaTaskDetail')[1];
 const disappear=detail.match(/  aboutToDisappear\(\): void \{[\s\S]*?\n  }/)[0];
 const scroll=strip('pages/TaskScrollState.ets');
 const guard=scroll.slice(scroll.indexOf('function taskSplitPresentationFor('),scroll.indexOf('async function flushStableSplitDrafts'));
 const Detail=Function('AppServices','uiToast',stripTypeScriptTypes(strip('components/common/SplitHandleInteraction.ets')+
  strip('pages/TaskSplitLayout.ets')+partnerPresentation+guard+strip('pages/TaskAuxPaneState.ets')+
  strip('core/messages/SessionBackgroundTasks.ets')+'class PartnerPanelRow{} class Detail{aux=new TaskAuxPaneState();'+disappear+methods+'}')+';return Detail;')(
   {instance:app},(_,key)=>events.push(key));
 const page=Object.assign(new Detail(),{paneDeviceId:'pc',paneSessionId:'main',mounted:true,paneActive:true,
  epoch:1,selected:[],sideIds:[],syncSideActivity:()=>{},topicTabCache:new Map(),
  updateRole:()=>true,partnerRequest:0,partnerOwner:'',topicBot:'',topics:[],partnerRows:[],workspaceKey:'',topicId:'',
  label:key=>key,closeCollaborationWorkerSheet:()=>{},getUIContext:()=>({getFocusController:()=>({clearFocus:()=>{}})})});
 return {page,events,roster,bindings,tasks:app.tasks};
}

test('partner icons require matching rows',async()=>{
 const {page}=partnerDetail();
 page.partnerRows=[{owner:'other',sessionId:'s',deviceId:'mac'}];
 assert.equal(page.partnerAvailable('topics'),false);
 await page.syncPartnerScope('mine','bot');
 assert.equal(page.partnerAvailable('topics'),true);
 assert.equal(page.partnerAvailable('workspace'),false);
 page.partnerRows.push({owner:'mine',sessionId:'s',deviceId:'mac'});
 assert.equal(page.partnerAvailable('workspace'),true);
 await page.syncPartnerScope('mine','');
 assert.equal(page.partnerAvailable('topics'),false);
});

test('partner tabs start at the first row and keep independent selections across devices and pane toggles',async()=>{
 const {page,events}=partnerDetail();
 await page.syncPartnerScope('mine','bot');
 page.partnerRows=['pc','mac'].map(deviceId=>({owner:'mine',deviceId,sessionId:'same'}));
 await page.selectPartner('topics');
 assert.equal(page.partnerSelection()[0].sessionId,'first');
 assert.deepEqual(events,[['verify','pc','first'],['enter','pc','first']]);
 await page.selectPartner('topics',page.topicTabs[1]);
 await page.selectPartner('workspace');
 assert.equal(page.partnerSelection()[0].deviceId,'pc');
 await page.selectPartner('workspace',page.partnerRows[1]);
 await page.selectPartner('topics');
 assert.equal(page.partnerSelection()[0].sessionId,'second');
 await page.selectPartner('topics');
 assert.equal(page.aux.content,'');
 await page.selectPartner('workspace');
 assert.equal(page.partnerSelection()[0].deviceId,'mac');
 page.partnerRows=[];
 page.workspaceChanged();
 assert.equal(page.aux.content,'');
});

test('a rejected or superseded topic check never enters the other conversation',async()=>{
 const {page,events,roster}=partnerDetail();
 await page.syncPartnerScope('mine','bot');
 await page.selectPartner('topics');
 events.length=0;
 roster.verifyTopic=async()=>{throw Error('unavailable')};
 await page.selectPartner('topics',page.topicTabs[1]);
 assert.equal(page.partnerSelection()[0].sessionId,'first');
 assert.deepEqual(events,['link162_openFailed']);
 const check=Promise.withResolvers();
 roster.verifyTopic=()=>check.promise;
 const action=page.selectPartner('topics',page.topicTabs[1]);
 page.returnToLead();
 check.resolve();
 await action;
 assert.equal(page.aux.content,'');
 assert.deepEqual(events,['link162_openFailed',['leave','pc','first']]);
});

test('outer screen handoff rechecks the selected topic and remembers the other workspace device',async()=>{
 const {page}=partnerDetail();
 await page.syncPartnerScope('mine','bot');
 page.partnerRows=['pc','mac'].map(deviceId=>({owner:'mine',deviceId,sessionId:'same'}));
 await page.selectPartner('workspace',page.partnerRows[1]);
 await page.selectPartner('topics');
 await page.selectPartner('topics',page.topicTabs[1]);
 const wide=partnerDetail();
 wide.page.allowSideBySide=true;
 wide.page.partnerRows=page.partnerRows;
 wide.page.initialPresentation=structuredClone(page.captureSplitPresentation());
 const visibility=[];
 wide.page.onAuxPaneChange=open=>visibility.push(open);
 wide.page.restoreSplitPresentation();
 assert.deepEqual(visibility,[true]);
 await wide.page.syncPartnerScope('mine','bot');
 await new Promise(resolve=>setImmediate(resolve));
 assert.deepEqual(visibility,[true]);
 assert.deepEqual(wide.events,[['verify','pc','second'],['enter','pc','second']]);
 assert.equal(wide.page.partnerSelection()[0].sessionId,'second');
 assert.equal(wide.page.leadVisible(),true);
 await wide.page.selectPartner('workspace');
 assert.equal(wide.page.partnerSelection()[0].deviceId,'mac');
});

test('topic bindings follow successful tab changes, pane dismissal, task changes and teardown',async()=>{
 const {page,events,bindings}=partnerDetail();
 await page.syncPartnerScope('mine','bot');
 await page.selectPartner('topics');
 await page.selectPartner('topics',page.topicTabs[1]);
 assert.deepEqual(events.slice(-3),[['verify','pc','second'],['leave','pc','first'],['enter','pc','second']]);
 page.partnerRows=[{owner:'mine',deviceId:'mac',sessionId:'work'}];
 await page.selectPartner('workspace');
 assert.equal(bindings.size,0);
 await page.selectPartner('topics');
 await page.selectPartner('topics');
 assert.equal(bindings.size,0);
 await page.selectPartner('topics');
 page.paneActive=false;
 page.activationChanged();
 assert.equal(bindings.size,0);
 page.paneActive=true;
 page.activationChanged();
 await new Promise(resolve=>setImmediate(resolve));
 assert.deepEqual([...bindings.keys()],['second']);
 page.paneDeviceId='new';
 page.taskChanged();
 assert.deepEqual(events.at(-1),['leave','pc','second']);
 await page.syncPartnerScope('new','bot');
 await page.selectPartner('topics');
 page.aboutToDisappear();
 assert.deepEqual(events.at(-1),['leave','new','first']);
 assert.equal(bindings.size,0);
});

test('topic headers use the batch of active titles without individual retries',async()=>{
 const {page,tasks,roster}=partnerDetail();
 const reads=[];
 tasks.loadSession=async(_,id)=>reads.push(id);
 roster.topicIndex=async()=>[{sessionId:'first',title:'cached'},{sessionId:'second'}];
 await page.syncPartnerScope('mine','bot');
 await page.selectPartner('topics');
 page.returnToLead();
 await page.selectPartner('topics');
 assert.deepEqual(page.topicTabs.map(tab=>tab.title),['cached','g2_topic']);
 assert.deepEqual(reads,[]);
});

const panels=Function(stripTypeScriptTypes(strip('pages/TaskAuxPaneState.ets'))+
 ';return {defaultTaskPanel,panelExtraLabel,confirmComposerExit};')();

test('panel choice follows all seven priorities and skips remembered content that disappeared',()=>{
 const choice={previous:'folder',available:['workers','side','folder'],team:'workers',
  teamRunning:true,sideRunning:true,backgroundRunning:true};
 const pick=()=>panels.defaultTaskPanel(choice);
 assert.equal(pick(),'folder');
 choice.previous='topics';
 assert.equal(pick(),'workers');
 choice.teamRunning=false;
 assert.equal(pick(),'side');
 choice.sideRunning=false;
 assert.equal(pick(),'background');
 choice.backgroundRunning=false;
 assert.equal(pick(),'workers');
 choice.previous='';
 choice.team='workspace';
 choice.available=['workspace','side','topics'];
 assert.equal(pick(),'workspace');
 choice.available=['side','topics'];
 assert.equal(pick(),'side');
 choice.previous='side';
 choice.available=['topics'];
 assert.equal(pick(),'topics');
 choice.available=['folder'];
 assert.equal(pick(),'features');
});

test('only a user leaving full-screen input with a draft needs confirmation',()=>{
 const confirm=panels.confirmComposerExit;
 for(const next of ['', 'workers','folder','side','background','workspace','topics']){
  assert.equal(confirm('composer',next,true),true);
  assert.equal(confirm('composer',next,false),false);
 }
 assert.equal(confirm('composer','composer',true),false);
 assert.equal(confirm('folder','composer',true),false);
});

test('panel header counts only other sessions',()=>{
 assert.deepEqual([0,1,2,14].map(panels.panelExtraLabel),['','','+1','+13']);
});

test('a wide panel starts with equal panes and can reveal the list only when all three fit',()=>{
 const layout=Function(stripTypeScriptTypes(strip('components/common/SplitHandleInteraction.ets')+
  strip('pages/TaskSplitLayout.ets'))+';return taskPaneLayout;')();
 const input={safeHeight:665,safeWidth:940,detailOpen:true,auxOpen:true};
 const initial=layout(input);
 assert.deepEqual([initial.listWidth,initial.detailWidth,initial.auxWidth],[0,470,470]);
 const three=layout({...input,auxListShown:true});
 assert.deepEqual([three.listWidth,three.detailWidth,three.auxWidth],[300,320,320]);
 for(const safeWidth of [665,899]){
  const two=layout({...input,safeWidth,auxListShown:true});
  assert.equal(two.listWidth,0);
  assert.equal(two.canToggleAuxList,false);
 }
 assert.equal(layout({...input,auxOpen:false}).listWidth,400);
 assert.equal(layout({...input,auxOpen:false,listCollapsed:true}).listWidth,0);
});

test('folder survives switching directly to full-screen input and closing, scoped by task and device',()=>{
 const source=strip('core/messages/SessionBackgroundTasks.ets')+strip('pages/TaskAuxPaneState.ets')+'class Detail{aux=new TaskAuxPaneState();backgroundTasks=new BackgroundTaskLists();'+
  ['setAux','returnToLead','togglePanel'].map(extract).join('\n')+'}';
 const Detail=Function(stripTypeScriptTypes(source)+';return Detail;')();
 const page=Object.assign(new Detail(),{epoch:7,paneDeviceId:'pc',paneSessionId:'first',
  workers:[],sideIds:[],closeCollaborationWorkerSheet:()=>{},
  getUIContext:()=>({getFocusController:()=>({clearFocus:()=>{}})}),
  panelEntries:()=>[{kind:'folder',open:()=>page.setAux(new page.aux.constructor('folder'))}]});
 page.setAux(new page.aux.constructor('folder'));
 page.setAux(new page.aux.constructor('composer'));
 page.returnToLead();
 page.togglePanel();
 assert.equal(page.aux.content,'folder');
 page.returnToLead();
 page.paneSessionId='second';
 page.togglePanel();
 assert.equal(page.aux.content,'features');
 page.togglePanel();
 page.paneSessionId='first';
 page.paneDeviceId='mac';
 page.togglePanel();
 assert.equal(page.aux.content,'features');
 page.togglePanel();
 page.paneDeviceId='pc';
 page.togglePanel();
 assert.equal(page.aux.content,'folder');
 page.returnToLead();
 page.paneSessionId='loading';
 page.workerRunning=true;
 page.backgroundTasks.running.push({});
 page.panelEntries=()=>['workers','background'].map(kind=>({kind,open:()=>page.setAux(new page.aux.constructor(kind))}));
 page.togglePanel();
 assert.equal(page.aux.content,'workers');
 page.returnToLead();
 page.paneSessionId='restarted';
 page.workerRunning=false;
 page.togglePanel();
 assert.equal(page.aux.content,'background');
});

test('moving the editor waits for voice insertion and cancellation keeps the full-screen draft',async()=>{
 const answers=[false,true];
 const prompts=[];
 const Content=Function('uiConfirm','uiConfirmCopy','$r','VoicePhase',stripTypeScriptTypes(
  strip('pages/TaskAuxPaneState.ets')+'class Content{'+extract('prepareComposerMove')+'}')+';return Content;')(
   async (_ctx,copy)=>{prompts.push(copy);return answers.shift()},(...args)=>args,key=>key,{Listening:'listening'});
 let stopped=0, moved=0, recording=true;
 const content=Object.assign(new Content(),{presentationScope:()=>({}),isCurrentPresentationScope:()=>true,
  voicePhase:'listening',voiceRun:{active:()=>recording,stop:()=>stopped++},hasComposerContent:()=>!recording,
  getUIContext:()=>({})});
 content.prepareComposerMove('composer','folder',()=>moved++);
 assert.equal(stopped,1);
 assert.equal(prompts.length,0);
 recording=false;
 content.afterVoiceInsert();
 await Promise.resolve();
 assert.equal(prompts.length,1);
 assert.equal(moved,0);
 content.prepareComposerMove('composer','',()=>moved++);
 await Promise.resolve();
 assert.equal(moved,1);
 assert.equal(content.focusFullScreenInput,false);
});

test('a user can open the editor from the single-screen feature list while the lead is hidden',()=>{
 const Content=Function(stripTypeScriptTypes(strip('pages/TaskAuxPaneState.ets')+
  'class Content{'+extract('prepareComposerMove')+'}')+';return Content;')();
 const content=Object.assign(new Content(),{paneActive:false,presentationScope:()=>({}),
  voiceRun:{active:()=>false},hasComposerContent:()=>true});
 let opened=false;
 content.prepareComposerMove('features','composer',()=>{opened=true});
 assert.equal(opened,true);
 assert.equal(content.focusFullScreenInput,true);
});

test('switching editors preserves the IME preview once and prefers a native commit',async()=>{
 const Content=Function('setTimeout',stripTypeScriptTypes(strip('pages/TaskAuxPaneState.ets')+
  'class Content{'+extract('prepareComposerMove')+'}')+';return Content;')(queueMicrotask);
 const change=read('components/ConversationComposer.ets').split('.onChange((value: string, preview?: PreviewText) => {')[1].split('\n            })')[0];
 const previewChange=Function('value','preview','generation',change);
 for(const committed of [false,true]){
  const content=Object.assign(new Content(),{presentationScope:()=>({}),isCurrentPresentationScope:()=>true,
   voiceRun:{active:()=>false},hasComposerContent:()=>true,composerInputRevision:1,input:'A旧文字B',
   acceptsInput:()=>true,interruptVoiceForEdit(){},onComposingChange(_,preview){this.composerPreview=preview},applyComposerTextChange(value){this.input=value;this.composerInputRevision++},
   splitInputController:{stopEditing(){if(committed)content.applyComposerTextChange('A词B')}}});
  previewChange.call(content,'AB',{offset:1,value:'字'},1);
  const result=await new Promise(resolve=>content.prepareComposerMove('','composer',()=>resolve(content.input)));
  assert.equal(result,committed?'A词B':'A字B');
  assert.equal(content.composerInputRevision,2);
 }
});

function listMethod(name){
 const list=read('pages/TaskListPage.ets');
 const start=list.indexOf('  private '+name+'(');
 return list.slice(start,list.indexOf('\n  }',start)+4);
}

test('folded details and panels avoid the keyboard until returning to list search',()=>{
 const methods=['paneLayout','handleSplitLayoutChange','toggleListPane','listPaneShown','setDrawer','manualKeyboardAvoidance',
  'updateKeyboardAvoidance','detailKeyboardInset','splitKeyboardInset','newSessionKeyboardInset','drawerKeyboardInset'].map(listMethod).join('\n');
 const Page=Function('uiAnimateState','KeyboardAvoidMode','residentTaskPaneKey',stripTypeScriptTypes(strip('components/common/SplitHandleInteraction.ets')+
  strip('pages/TaskSplitLayout.ets')+strip('components/common/ManualKeyboardAvoidance.ets')+
  'class Page{'+methods+'}Page.Avoidance=ManualKeyboardAvoidance;')+';return Page;')((_,apply)=>apply(),{NONE:'none',OFFSET:'offset'},()=>1);
 let mode;
 const page=Object.assign(new Page(),{opening:{clear(){}},viewportWidth:390,viewportOriginX:0,windowMetrics:{safeHeight:750},
  foregroundLeftInset:()=>0,foregroundRightInset:()=>0,wideLayout:true,selectedTaskKey:()=>'task',
  moduleRequest:null,expandedAuxByPane:new Map(),ensureWideSelection(){},drawerProgress:0,
  getUIContext:()=>({setKeyboardAvoidMode:value=>{mode=value}}),observeKeyboardHeight:()=>{},
  keyboardAvoidance:new Page.Avoidance(),
  isListSearchInputActive:()=>page.listSearchFocused,foregroundKeyboardInset:()=>page.keyboardHeight});
 page.handleSplitLayoutChange(true);
 page.keyboardHeight=310;
 assert.deepEqual([mode,page.detailKeyboardInset()],['none',310]);
 for(const expanded of [false,true]){
  page.expandedAuxByPane.set(1,expanded);
  page.updateKeyboardAvoidance();
  assert.deepEqual([mode,page.detailKeyboardInset()],['none',310]);
 }
 page.toggleListPane();
 page.listSearchFocused=true;
 assert.deepEqual([mode,page.drawerKeyboardInset(),page.detailKeyboardInset(),page.newSessionKeyboardInset()],['none',310,0,0]);
});

test('retained task and panel navigation use the same theme foreground as the active task',()=>{
 const barStyle = read('components/ConversationNavigation.ets').match(/  private barStyle\(\)[\s\S]*?\n  }/)[0];
 const Page=Function('statusBarForeground',stripTypeScriptTypes('class Page{'+barStyle+
  extract('panelSystemBarStyle')+listMethod('listSystemBarStyle')+'}')+';return Page;')(mode=>mode===1?'light':'dark');
 const page=new Page();
 for(const mode of [0,1]){
  page.colorMode=mode;
  page.systemBarColorMode=mode;
  page.paneActive=true;
  const visible=page.barStyle();
  page.paneActive=false;
  assert.equal(visible.statusBarContentColor,mode===1?'light':'dark');
  assert.deepEqual(page.barStyle(),visible);
  assert.deepEqual(page.panelSystemBarStyle(),visible);
  assert.deepEqual(page.listSystemBarStyle(),visible);
 }
});

test('unfolding retains all tasks or follows a scoped computer after cold and warm starts',()=>{
 const source=read('pages/TaskListPage.ets');
 const start=source.indexOf('  aboutToAppear(): void {');
 const init=source.slice(start,source.indexOf('    this.connectionStatus =',start))+'}';
 const methods=['hydratePreferences','adoptSplitRouteSelection','setSelectedTask'].map(listMethod).join('\n');
 const prefs={manualProjectOrder:[],openProjectKeys:[],fullyExpandedProjectKeys:[],searchQuery:''};
 const deps={RelayRoute:{instance:{cacheScope:()=>undefined}},nextTaskReadingVisit:()=>1,AppServices:{instance:{auth:{sessionEpoch:1},taskAccountTransition:{active:false},
  taskListPreferences:{read:()=>prefs,rememberView(){}},tasks:{getSessions:()=>[]}}},router:{getParams:()=>({})},
  readStr:()=>'',TASK_SPLIT_HANDOFF_PARAM:'handoff',scopedHomeFilters:()=>[],taskSplitPresentationFor:()=>undefined,
  consumeTaskSplitRouteSelection:()=>({deviceId:'target',sessionId:'task',messageClientId:'message'})};
 const Page=Function(...Object.keys(deps),stripTypeScriptTypes('class Page{'+init+methods+'}')+';return Page;')(...Object.values(deps));
 for(const scope of ['', 'previous']){
  prefs.selectedDeviceId=scope;
  const page=Object.assign(new Page(),{resetDisplayOrder(){},syncPinOwner(){},syncResidentAccount(){},
   closeUsage(){},rememberSelectedTask(){},selectedTaskKey:()=> 'task',splitLayoutEnabled:()=>true,updateKeyboardAvoidance(){}});
  page.aboutToAppear();
  const verify=()=>assert.deepEqual([page.selectedDeviceId,page.selectedSessionDeviceId,page.selectedSessionId,
   page.selectedMessageClientId],[scope?'target':'','target','task','message']);
  verify();
  page.selectedDeviceId=scope;
  page.adoptSplitRouteSelection();
  verify();
 }
});

test('unfolding leaves the full window for the detail and any restored panel',()=>{
 const methods=['adoptSplitRouteSelection','paneLayout','setSelectedTask'].map(listMethod).join('\n');
 let token;
 const deps={AppServices:{instance:{auth:{sessionEpoch:1},taskAccountTransition:{active:false},taskListPreferences:{rememberView(){}},tasks:{getSessions:()=>[]}}},
  router:{getParams:()=>({})},readStr:()=>token,residentTaskPaneKey:()=>1,
  taskSplitPresentationFor:snapshot=>snapshot};
 const {Page,handoffTaskSplitRouteSelection}=Function(...Object.keys(deps),stripTypeScriptTypes(strip('components/common/SplitHandleInteraction.ets')+
  strip('pages/TaskSplitLayout.ets')+'class Page{'+methods+'}')+';return {Page,handoffTaskSplitRouteSelection};')(...Object.values(deps));
 const page=Object.assign(new Page(),{viewportWidth:940,viewportOriginX:0,windowMetrics:{safeHeight:665},
  foregroundLeftInset:()=>0,foregroundRightInset:()=>0,wideLayout:true,selectedTaskKey:()=>'task',
  selectedDeviceId:'',expandedAuxByPane:new Map(),syncResidentAccount(){},closeUsage(){},rememberSelectedTask(){},
  splitLayoutEnabled:()=>true,updateKeyboardAvoidance(){}});
 for(const panel of ['composer','folder','background','side','workers']){
  for(const kind of [panel,'']){
   token=handoffTaskSplitRouteSelection('pc','task','',{panel:kind,workerExpanded:false},true);
   page.adoptSplitRouteSelection();
   const layout=page.paneLayout();
   assert.equal(layout.canToggleAuxList,!!kind,panel);
   assert.equal(layout.listWidth,0);
   assert.equal(layout.foregroundWidth,940);
  }
 }
});

test('side menu and selected title use the same ordinal regardless of the host name',()=>{
 const methods=['panelSessions','activeSessionKey','panelTitle'].map(extract).join('\n')
 const Detail=Function('PanelEntry','$r',stripTypeScriptTypes('class Detail{'+methods+'}')+';return Detail;')(
  class {constructor(kind,title){Object.assign(this,{kind,title})}},key=>key)
 const page=Object.assign(new Detail(),{aux:{content:'side'},sideId:'b',sideIds:['b'],workerVisible:()=>false,
  label:(key,n)=>key==='v142_side_title'?'侧边追问':'追问 '+n})
 assert.equal(page.panelTitle(),'侧边追问')
 page.sideIds=['a','b']
 assert.deepEqual(page.panelSessions().map(row=>row.title),['追问 1','追问 2'])
 assert.equal(page.panelTitle(),'追问 2')
})

test('keyboard overlap follows panel top and excludes the part below the two-pane viewport',()=>{
 const Page=Function(stripTypeScriptTypes('class Page{'+['updateKeyboardHeight','foregroundKeyboardInset'].map(listMethod).join('\n')+'}')+';return Page')()
 const page=Object.assign(new Page(),{getUIContext:()=>({px2vp:px=>px/2}),windowMetrics:{windowHeight:800,windowWidth:800},
  viewportOriginY:32,foregroundY:()=>0,foregroundHeight:()=>740})
 for(const [height,top,expected] of [[620,980,282],[620,1040,252],[0,920,312],[620,0,0]]) {
  page.updateKeyboardHeight({left:0,width:1600,height:top?1600-top:0,top},height)
  assert.equal(page.foregroundKeyboardInset(),expected)
 }
 page.foregroundHeight=()=>768
 page.updateKeyboardHeight({left:0,width:1600,height:620,top:980},620)
 assert.equal(page.foregroundKeyboardInset(),310)
 for(const rect of [{left:0,width:1200,top:1600,height:620},{left:1600,width:300,top:980,height:620},
   {left:0,width:1200,top:-620,height:620}]) {
  page.updateKeyboardHeight(rect,620)
  assert.equal(page.foregroundKeyboardInset(),0)
 }
})
