// Production state machines, with device-link/storage adapters only. No host or model writes.
import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {stripTypeScriptTypes} from 'node:module';
const root=new URL('../entry/src/main/ets/',import.meta.url), read=p=>readFileSync(new URL(p,root),'utf8');
const strip=p=>read(p).replace(/^import[\s\S]*?;\n/gm,'').replace(/^export /gm,'');
class Memory{data=new Map();async get(k,d){return this.data.get(k)??d;}async set(k,v){this.data.set(k,v);}}
let ids=0;const warnings=[];
const sources=['core/tasks/ModelSpeed.ets','core/tasks/TaskModels.ets','core/shared-tasks/SharedTaskModels.ets',
 'core/shared-tasks/SharedTaskScope.ets','core/tasks/TaskFork.ets','core/tasks/SideChatClose.ets','core/tasks/SideChatStore.ets'].map(strip).join('\n');
const api=Function('util','WorkspacePreferenceStorage','DlInvokeOptions','unwrapInvokeResult','hilog','REQUEST_TIMEOUT_MS',stripTypeScriptTypes(sources)+
 ';return {SideChatStore,SideChatCloseOptions,closeSideChat,deleteUnpromotedSideChat,RemoteSession,canUseSideChats,sideChatMenuAction,sideChatVisibleMessages,sideChatParentSessionId,mergeVisibleSideChats,sideChatErrorKey,sharedTaskGuestPeerKey};')(
 {generateRandomUUID:()=>`child-${++ids}`},Memory,class{},x=>x,{warn:(...v)=>warnings.push(v)},30_000);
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
test('eligibility, menu action and inherited history boundary follow Mobile',()=>{
 const f=fixture();assert.ok(api.canUseSideChats(f.parent,'pc'));assert.equal(api.sideChatMenuAction(f.parent),'create');
 assert.equal(api.sideChatMenuAction(child()),'picker');assert.equal(api.sideChatMenuAction({...f.parent,status:'archived'}),'picker');
 for(const patch of [{source:'bot'},{source:'review'},{pendingLocalCreation:true},{remoteHostId:'ssh'}])assert.equal(api.canUseSideChats({...f.parent,...patch},'pc'),false);
 assert.equal(api.canUseSideChats(f.parent,api.sharedTaskGuestPeerKey('task','member','pc')),false);
 const rows=[{createdAt:'2026-01-01T00:00:00Z'},{createdAt:'2026-01-02T00:00:00Z'}];
 assert.equal(api.sideChatVisibleMessages(f.parent,rows),rows);assert.deepEqual(api.sideChatVisibleMessages(child({createdAt:'2026-01-02T00:00:00Z'}),rows),[rows[1]]);
});
function extract(name){const s=read('pages/TaskPage.ets'),start=s.search(new RegExp('  private (?:async )?'+name+'\\('));assert.notEqual(start,-1);return s.slice(start,s.indexOf('\n  }',start)+4);}
test('actual page blocks all remote session startup until optimistic side chat is confirmed',()=>{
 let session=child({pendingLocalCreation:true}),starts=0;const app={newSessionCreations:{getTask:()=>undefined,getRecoveryPresentation:()=>undefined,shouldBlockSessionSync:()=>false}};
 const Page=Function('AppServices',stripTypeScriptTypes('class Page{'+extract('refreshNewSessionCreation')+'}')+';return Page;')({instance:app});
 const page=Object.assign(new Page(),{sessionId:'c',session:()=>session,v12String:k=>k,startSessionSyncOnce:()=>starts++});
 page.refreshNewSessionCreation();assert.equal(starts,0);assert.equal(page.newSessionCreationStatus,'running');session.sideChatCreationError='failed';
 page.refreshNewSessionCreation();assert.equal(starts,0);assert.equal(page.newSessionCreationStatus,'create-failed');
 session=child();page.refreshNewSessionCreation();assert.equal(starts,1);assert.equal(page.newSessionCreationStatus,'');
});
test('actual active-main menu opens creation directly; archived/child task opens picker',async()=>{
 const Page=Function('canUseSideChats','sideChatMenuAction','AppServices',stripTypeScriptTypes('class Page{'+extract('handleSideChatMenu')+'}')+';return Page;')(api.canUseSideChats,api.sideChatMenuAction,{instance:{client:{getStatus:()=> 'online'}}});
 let creates=0,pickers=0,session=fixture().parent;const page=Object.assign(new Page(),{deviceId:'pc',session:()=>session,sideChatBusy:false,
 createSideChat:async()=>creates++,openSideChatPicker:()=>pickers++});await page.handleSideChatMenu();session={...session,status:'archived'};await page.handleSideChatMenu();session=child();await page.handleSideChatMenu();assert.deepEqual([creates,pickers],[1,2]);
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

test('closing returns to the correct parent even when its route is absent', async () => {
 const Page=Function('recordOrEmpty','readStr',stripTypeScriptTypes('class Page{'
  +extract('navigateToSideChatParent')+'}')+';return Page;')(x=>x??{},(x,k)=>x[k]);
 for (const states of [[],[{index:1,params:{deviceId:'pc',sessionId:'p'}}],
  [{index:1,params:{deviceId:'other',sessionId:'p'}}]]) {
  const calls=[];
  const page=Object.assign(new Page(),{collapseComposerSurface:()=>{},
   getUIContext:()=>({getRouter:()=>({getState:()=>({index:2}),getStateByUrl:()=>states,
    back:i=>calls.push(i),replaceUrl:async r=>calls.push(r)})})});
  await page.navigateToSideChatParent({deviceId:'pc'},'p');
  assert.deepEqual(calls,states[0]?.params.deviceId==='pc'?[1]:
   [{url:'pages/TaskPage',params:{deviceId:'pc',sessionId:'p'}}]);
 }
});

test('confirmed side-chat startup restores and releases deferred input only after readiness', () => {
 let row=child({pendingLocalCreation:true}),calls=[];
 let queued=false;
 const queue={activateSession:()=>{},restoreCreationFollowers:()=>calls.push('restore'),
  shouldDeferNewInput:()=>queued,enableDeferredDispatch:(_device,session)=>calls.push(session.id),
  refresh:async()=>{}};
 const app={auth:{sessionEpoch:1},inputQueue:queue,interactions:{activateSession:()=>{},refreshPending:async()=>{}},
  goals:{refresh:async()=>{}},newSessionCreations:{getTask:()=>undefined,getRecoveryPresentation:()=>undefined,shouldBlockSessionSync:()=>false}};
 const Page=Function('AppServices',stripTypeScriptTypes('class Page{'+extract('refreshNewSessionCreation')
  +extract('startSessionSyncOnce')+extract('shouldDeferComposerSend')+'}')+';return Page;')({instance:app});
 const page=Object.assign(new Page(),{deviceId:'pc',sessionId:'c',paneActive:true,paneAccountEpoch:1,
  session:()=>row,isCreationBlockingRemoteOps:()=>false,loadComposerCapabilities:async()=>{},invokeContextRpc:async()=>{},beginInitialLoad:()=>{}});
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
 assert.equal(api.sideChatParentSessionId(draft,draft.id),f.parent.id);
 await f.store.discard(draft,'pc');
 assert.deepEqual(api.mergeVisibleSideChats(previous,[...f.rows.values()],f.parent.id).map(row=>row.id),['sibling']);
 assert.deepEqual(await f.store.pending(f.parent,'pc'),[]);
});

test('resident Pi plugin detail delegates both child and parent selection to its pane host', async () => {
 const Page=Function(stripTypeScriptTypes('class Page{'+extract('openSideChat')
  +extract('navigateToSideChatParent')+'}')+';return Page;')();
 const selected=[];
 const scope={deviceId:'pc',sessionId:'p'};
 const page=Object.assign(new Page(),{sessionId:'p',presentationScope:()=>scope,
  collapseComposerSurface:()=>{},onSelectSideChat:(device,id)=>selected.push([device,id]),
  getUIContext:()=>{throw Error('resident detail must not route');}});
 await page.openSideChat(child({id:'pi-child',agentKind:'acp',providerId:'plugin:pi'}));
 await page.navigateToSideChatParent({deviceId:'pc'},'p');
 assert.deepEqual(selected,[['pc','pi-child'],['pc','p']]);
});
