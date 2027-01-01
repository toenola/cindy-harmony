// Fork write safety: execute the production store and actual page action. No host writes.
import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {stripTypeScriptTypes} from 'node:module';
import {normalizeTaskTags} from '../entry/src/main/ets/core/tasks/homeActions.js';
const root=new URL('../entry/src/main/ets/',import.meta.url);
const read=p=>readFileSync(new URL(p,root),'utf8');
const strip=p=>read(p).replace(/^import[\s\S]*?;\n/gm,'').replace(/^export /gm,'');
class Memory { data=new Map(); async get(k,d){return this.data.get(k)??d;} async set(k,v){this.data.set(k,v);} }
let sequence=0;
const code=['core/tasks/ModelSpeed.ets','core/tasks/TaskModels.ets','core/shared-tasks/SharedTaskModels.ets',
 'core/shared-tasks/SharedTaskScope.ets','core/tasks/TaskFork.ets'].map(strip).join('\n');
const api=Function('normalizeTaskTags','util','WorkspacePreferenceStorage',stripTypeScriptTypes(code)+
 ';return {TaskForkStore,latestForkReply,taskAllowsFork,forkErrorCode,forkFailureKey,RemoteSession,sharedTaskGuestPeerKey};')(
 normalizeTaskTags,{generateRandomUUID:()=>`request-${++sequence}`},Memory);
const {TaskForkStore,latestForkReply,taskAllowsFork,RemoteSession}=api;
const current=()=>{};
const complete={state:'complete',session:{id:'child',status:'active',_count:{messages:3}}};
function fixture(){const memory=new Memory();return {memory,store:new TaskForkStore(memory)};}
const run=(s,invoke,check=current,owner='owner')=>s.run(owner,'pc','source','anchor',invoke,check);
const requests=[];
test('selected reply persists a status receipt before one create, then returns actual child',async()=>{
 const {memory,store}=fixture();
 const result=await run(store,async(channel,[request])=>{
  assert.equal(channel,'maker:fork');assert.equal(request.action,'create');
  assert.deepEqual(JSON.parse([...memory.data.values()][0]),{...request,action:'status'});
  assert.equal(request.sourceSessionId,'source');assert.equal(request.messageClientId,'anchor');return complete;
 });assert.equal(result.session.id,'child');assert.equal(result.state,'complete');assert.deepEqual([...memory.data.values()],['']);
});
test('lost create reply reads status once; pending survives restart and never creates twice',async()=>{
 const {memory,store}=fixture();const attempts=[];
 await run(store,async(c,[q])=>{attempts.push({...q});if(q.action==='create')throw Error('[IPC_ERROR] [DEVICE_LINK_INVOKE_TIMEOUT] lost');return {state:'pending'};});
 const restarted=new TaskForkStore(memory);
 const child=await run(restarted,async(c,[q])=>{attempts.push({...q});return complete;});
 assert.equal(child.session.id,'child');assert.deepEqual(attempts.map(q=>q.action),['create','status','status']);
 assert.equal(new Set(attempts.map(q=>q.requestId)).size,1);
});
test('both transport replies lost: unknown remains queryable, no automatic retry loop',async()=>{
 const {memory,store}=fixture();let count=0;
 const result=await run(store,async()=>{count++;throw Error('[IPC_ERROR] [NETWORK_ERROR] lost');});
 assert.equal(count,2);assert.equal(result.state,'unknown');assert.equal(JSON.parse([...memory.data.values()][0]).action,'status');
});
test('business rejection never polls; only definite refusal releases the request',async()=>{
 for(const code of ['FORK_UNSUPPORTED_HISTORY','PERMISSION_DENIED']){
  const {memory,store}=fixture();let count=0;
  await assert.rejects(run(store,async()=>{count++;throw Error(`[IPC_ERROR] [${code}] refusal`);}));
  assert.equal(count,1);assert.equal([...memory.data.values()][0]==='',code==='FORK_UNSUPPORTED_HISTORY');
 }
});
test('failed and not-sent receipts release the request for an explicit new attempt',async()=>{
 for(const state of ['failed','not-sent']){
  const {store}=fixture();const ids=[];
  await run(store,async(c,[q])=>{ids.push(q.requestId);return {state};});
  await run(store,async(c,[q])=>{ids.push(q.requestId);return complete;});assert.notEqual(ids[0],ids[1]);
 }
});
test('denied status and corrupt receipt retain ownership and never send create',async()=>{
 const {memory,store}=fixture();await run(store,async()=>({state:'pending'}));let count=0;
 await assert.rejects(run(store,async(c,[q])=>{count++;assert.equal(q.action,'status');throw Error('[PERMISSION_DENIED]');}));
 assert.equal(count,1);memory.data.set([...memory.data.keys()][0],'{broken');
 await assert.rejects(run(store,async()=>{count++;return complete;}),/FORK_RECEIPT_UNAVAILABLE/);assert.equal(count,1);
});
test('same anchor prevents simultaneous writes, while a new owner never adopts its receipt',async()=>{
 const {store}=fixture();let release;const wait=new Promise(r=>release=r);let count=0;
 const first=run(store,async()=>{count++;await wait;return {state:'pending'};});
 await new Promise(r=>setImmediate(r));assert.equal((await run(store,async()=>{count++;return complete;})).state,'busy');
 release();await first;await run(store,async(c,[q])=>{assert.equal(q.action,'create');return complete;},current,'other-owner');assert.equal(count,1);
});
test('page/account invalidation before persistence or send makes no remote write',async()=>{
 const {store}=fixture();let count=0;
 await assert.rejects(run(store,async()=>{count++;return complete;},()=>{throw Error('changed');}),/changed/);assert.equal(count,0);
});
test('capability gate hides known unsupported hosts; transport failures remain errors',async()=>{
 const {store}=fixture();assert.equal(await store.supported(async(c,[q])=>{assert.equal(q.action,'capabilities');return {forkRequestVersion:1};}),true);
 assert.equal(await store.supported(async()=>({})),false);
 assert.equal(await store.supported(async()=>{throw Error('[IPC_ERROR] [CHANNEL_NOT_ALLOWED]');}),false);
 await assert.rejects(store.supported(async()=>{throw Error('[DEVICE_OFFLINE]');}));
});
test('eligibility excludes shared guest, uncreated, archived and host-managed sessions; promoted side chat allowed',()=>{
 const s=Object.assign(new RemoteSession(),{id:'s',status:'active',messageCount:3});assert.ok(taskAllowsFork(s,'pc'));
 for(const patch of [{pendingLocalCreation:true},{status:'archived'},{remoteHostId:'ssh'},{source:'bot'},{source:'side-chat'}]){
  assert.equal(taskAllowsFork(Object.assign(new RemoteSession(),s,patch),'pc'),false);
 }
 assert.ok(taskAllowsFork(Object.assign(new RemoteSession(),s,{source:'side-chat',sideChatPromoted:true}),'pc'));
 assert.equal(taskAllowsFork(s,api.sharedTaskGuestPeerKey('task','member','pc')),false);
});
const source={id:'source',status:'active',_count:{messages:10}};
const row=(id,time,extra={})=>({id,clientId:id,sessionId:'source',role:'assistant',createdAt:new Date(time).toISOString(),...extra});
test('list chooses completed history, rejecting current turn, rewound and cleared rows',async()=>{
 const calls=[];const anchor=await latestForkReply('source','pc',async(c,args)=>{
  calls.push([c,args]);if(c.endsWith('sessions:get'))return {...source,activeTurnStartedAt:5000,lastTurnEndedAt:3000,clearedAt:new Date(1000).toISOString()};
  return [row('current',6000),row('rewound',3000,{rewindAt:3500}),row('prior',2000),row('cleared',500)];
 },current);assert.equal(anchor,'prior');assert.equal(calls[1][1][1].beforeTs,3001);
});
test('list preserves wire order for timestamp ties and searches at most three pages',async()=>{
 const same=[row('wire-first',2000),row('alphabetically-first',2000)];
 assert.equal(await latestForkReply('source','pc',async c=>c.endsWith('sessions:get')?source:same,current),'wire-first');
 let pages=0;await assert.rejects(latestForkReply('source','pc',async c=>{
  if(c.endsWith('sessions:get'))return source;pages++;return Array.from({length:100},(_,i)=>row(`p${pages}-${i}`,10000-pages*1000-i,{role:'user'}));
 },current),/NO_PRIOR_ASSISTANT/);assert.equal(pages,3);
});
test('list status recovery uses saved anchor even if a newer answer now exists',async()=>{
 const {memory,store}=fixture();const calls=[];
 const invoke=async(c,[q])=>{calls.push(c);if(c.endsWith('sessions:get'))return source;if(c.endsWith('messages:list'))return [row('old',2000)];return {state:'pending'};};
 await store.runLatest('owner','pc','source',invoke,current);calls.length=0;
 const result=await new TaskForkStore(memory).runLatest('owner','pc','source',async(c,[q])=>{
  calls.push(c);assert.equal(q.messageClientId,'old');assert.equal(q.action,'status');return complete;
 },current);assert.equal(result.session.id,'child');assert.deepEqual(calls,['maker:fork']);
});
function extract(name){const s=read('pages/TaskPage.ets');const start=s.search(new RegExp('  private (?:async )?'+name+'\\('));return s.slice(start,s.indexOf('\n  }',start)+4);}
test('actual reply action upserts and opens confirmed child on its owning computer; late completion stays off new page',async()=>{
 for(const late of [false,true]){
  const changes=[],routes=[],notices=[];let active=true;
  const app={taskForks:{run:async(owner,device,session,anchor)=>{assert.deepEqual([owner,device,session,anchor],['o','pc','s','a']);if(late)active=false;return {state:'complete',session:{id:'child'}};}},tasks:{upsertSession:(...v)=>changes.push(v)}};
  const Page=Function('AppServices','uiToast','forkFailureKey','RelayRoute',stripTypeScriptTypes('class Page{'+extract('doFork')+'}')+';return Page;')({instance:app},(_,v)=>notices.push(v),api.forkFailureKey,{instance:{cacheScope:id=>id}});
  const page=Object.assign(new Page(),{isCurrentPresentationScope:()=>active,invokeContextRpc:async()=>{},v12String:k=>k,getUIContext:()=>({getRouter:()=>({pushUrl:async p=>routes.push(p)})})});
  await page.doFork('a',{accountId:'o',deviceId:'pc',sessionId:'s'});
  assert.equal(changes.length,late?0:1);assert.equal(routes.length,late?0:1);if(!late)assert.deepEqual(routes[0].params,{nestedTask:true,deviceId:'pc',sessionId:'child'});
 }
});
test('short pages trimmed by relay still search older history using the oldest persisted id',async()=>{
 let pages=0;const anchor=await latestForkReply('source','pc',async(c,args)=>{
  if(c.endsWith('sessions:get'))return source;
  pages++;if(pages===1)return [row('boundary',3000,{role:'user',agentMeta:{remoteRowsTrimmed:true}})];
  assert.equal(args[1].before,'boundary');return [row('answer',2000)];
 },current);assert.equal(anchor,'answer');assert.equal(pages,2);
});
test('list terminal failure releases the saved anchor so a later explicit branch uses the new completed reply',async()=>{
 const {memory,store}=fixture();let anchor='old';const anchors=[];
 const invoke=async(c,[q])=>{
  if(c.endsWith('sessions:get'))return source;if(c.endsWith('messages:list'))return [row(anchor,2000)];
  anchors.push(q.messageClientId);throw Error('[IPC_ERROR] [FORK_UNSUPPORTED_HISTORY]');
 };
 await assert.rejects(store.runLatest('owner','pc','source',invoke,current));anchor='new';
 await assert.rejects(store.runLatest('owner','pc','source',invoke,current));assert.deepEqual(anchors,['old','new']);
});
test('an incomplete complete receipt is retained, so a later attempt queries instead of writing again',async()=>{
 const {memory,store}=fixture();await assert.rejects(run(store,async()=>({state:'complete'})),/FORK_RECEIPT_UNAVAILABLE/);
 assert.equal(JSON.parse([...memory.data.values()][0]).action,'status');
 await run(store,async(c,[q])=>{assert.equal(q.action,'status');return complete;});
});
test('actual confirmation locks before awaiting anchor resolution; leaving the page cannot lock the next task',async()=>{
 let resolve,confirms=0,forks=0;
 const wait=new Promise(r=>resolve=r);
 const Page=Function('uiConfirm','uiConfirmCopy',stripTypeScriptTypes('class Page{'+extract('confirmFork')+'}')+';return Page;')(
  async()=>{confirms++;return true;},()=>({}));
 const page=Object.assign(new Page(),{pageLifecycleGeneration:1,forkBusyGeneration:-1,currentPresentationItem:item=>item,
  canFork:()=>page.forkBusyGeneration!==page.pageLifecycleGeneration,
  presentationScope:()=>({lifecycleGeneration:page.pageLifecycleGeneration}),
  resolveClientId:()=>wait,isCurrentPresentationScope:s=>s.lifecycleGeneration===page.pageLifecycleGeneration,
  getUIContext:()=>({}),v12String:k=>k,doFork:async()=>{forks++;}});
 const first=page.confirmFork({});await page.confirmFork({});assert.equal(page.forkBusyGeneration,1);
 page.pageLifecycleGeneration=2;assert.ok(page.canFork());resolve('anchor');await first;
 assert.equal(confirms,0);assert.equal(forks,0);
});
test('detail capability is loaded before the first assistant reply, and the real action gate excludes streaming replies',async()=>{
 const methods=['forkHostIdentity','loadForkCapability','canFork'].map(extract).join('\n');
 const app={moduleScope:'o',client:{connectionIdentity:()=>1},isSharedTaskPeer:()=>false,openLink:async()=>{},
  taskForks:{supported:async()=>true}};
 const Page=Function('AppServices','taskAllowsFork',stripTypeScriptTypes('class Page{'+methods+'}')+';return Page;')({instance:app},taskAllowsFork);
 const session=Object.assign(new RemoteSession(),{status:'active',messageCount:0});
 const page=Object.assign(new Page(),{deviceId:'pc',pageLifecycleGeneration:1,forkBusyGeneration:-1,
  presentationScope:()=>({}),isCurrentPresentationScope:()=>true,session:()=>session,invokeContextRpc:async()=>{},
  hasMessageActions:item=>item.isTurnFinalAssistant,isFirstUserMessage:()=>false});
 await page.loadForkCapability();assert.equal(page.forkSupported,true);
 const item={kind:'assistant',isTurnFinalAssistant:true,message:{clientId:'a',isStreaming:false}};
 assert.ok(page.canFork(item));item.message.isStreaming=true;assert.equal(page.canFork(item),false);
});
