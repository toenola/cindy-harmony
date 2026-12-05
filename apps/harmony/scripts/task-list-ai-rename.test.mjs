// Tier 1, #14680: real home action and generation parser; no model or network calls.
// Minimal failures: wrapped unsupported errors, a late title after a manual edit/account switch,
// and two taps while the first generation is pending.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import test from 'node:test';
const root=new URL('../entry/src/main/ets/',import.meta.url);
const read=p=>readFileSync(new URL(p,root),'utf8');
const strip=p=>read(p).replace(/^import[\s\S]*?;\n/gm,'').replace(/^export /gm,'');
const helpers={readStr:(r,k)=>typeof r[k]==='string'?r[k]:'',readNum:(r,k,d)=>typeof r[k]==='number'?r[k]:d,
  recordOrEmpty:r=>r&&typeof r==='object'&&!Array.isArray(r)?r:{}};
const api=Function(...Object.keys(helpers),stripTypeScriptTypes(strip('core/shared-tasks/SharedTaskModels.ets')+
  strip('core/shared-tasks/SharedTaskScope.ets')+strip('core/tasks/TaskTitleGeneration.ets'))+
  ';return {taskAllowsAiRename,taskTitleFailureKey,generateTaskTitle,taskTitleGenerationCanApply,sharedTaskGuestPeerKey};')(...Object.values(helpers));
const pageSource=read('pages/TaskListPage.ets');
const methods=['titleHostIdentity','canGenerateListTitle','generateListTitle'].map(name=>{
  const start=pageSource.search(new RegExp('  private (?:async )?'+name+'\\('));assert.notEqual(start,-1);
  return pageSource.slice(start,pageSource.indexOf('\n  }',start)+4);
}).join('\n');
const storeSource=read('core/tasks/TaskStore.ets'),start=storeSource.indexOf('export function unwrapInvokeResult(');
const unwrap=Function('readStr',stripTypeScriptTypes(storeSource.slice(start,storeSource.indexOf('\n}',start)+2).replace('export ',''))+';return unwrapInvokeResult;')(helpers.readStr);
function setup(){
 let resolve;const reply=new Promise(r=>{resolve=r;});
 let session={id:'s',title:'Original',status:'active',source:'',orcaRole:'',pendingLocalCreation:false};
 let epoch='connection-1';const requests=[],patches=[],notices=[];
 const app={moduleScope:'owner/route',auth:{sessionEpoch:1},openLink:async()=>{},
  tasks:{getSessions:()=>[session]},client:{connectionIdentity:()=>epoch,invoke:async(device,opts)=>{
   opts.preSend();requests.push({device,channel:opts.channel,args:opts.args});return reply;
  }}};
 const globals={AppServices:{instance:app},...api,DlInvokeOptions:class{},SessionMetaPatch:class{},unwrapInvokeResult:unwrap,
  uiToast:(_,message)=>notices.push(message)};
 const Page=Function(...Object.keys(globals),stripTypeScriptTypes('class Page {'+methods+'}')+';return Page')(...Object.values(globals));
 const page=Object.assign(new Page(),{devices:[{deviceId:'pc',online:true,remoteControlEnabled:true}],connectionStatus:'online',
  sessionActionBusy:false,pageActive:true,pageLifecycleGeneration:1,titleUnsupportedHosts:new Map(),
  v12String:k=>k,getUIContext:()=>({}),applySessionPatch:async(entry,patch)=>{patches.push({device:entry.deviceId,id:entry.session.id,title:patch.title});session={...session,title:patch.title};return true;}});
 const entry={key:'pc/s',deviceId:'pc',session};
 return {app,page,entry,requests,patches,notices,resolve,edit:patch=>{session={...session,...patch};},epoch:value=>{epoch=value;}};
}
const ok=title=>({payload:{ok:true,result:{title}}});
test('the home action generates on the owning computer then writes the trimmed title',async()=>{
 const t=setup(),run=t.page.generateListTitle(t.entry);await Promise.resolve();
 assert.equal(t.page.titleGeneratingKey,'pc/s');t.resolve(ok('  A useful title  '));await run;
 assert.deepEqual(t.requests,[{device:'pc',channel:'maker:regenerate-title',args:[{sessionId:'s'}]}]);
 assert.deepEqual(t.patches,[{device:'pc',id:'s',title:'A useful title'}]);assert.equal(t.page.sessionActionBusy,false);
});
test('concurrent taps send only one generation request',async()=>{
 const t=setup(),first=t.page.generateListTitle(t.entry);await t.page.generateListTitle(t.entry);
 t.resolve(ok('New'));await first;assert.equal(t.requests.length,1);assert.equal(t.patches.length,1);
});
for(const change of ['title','status','account','leave']){
 test('a late title is ignored after '+change+' changes',async()=>{
  const t=setup(),run=t.page.generateListTitle(t.entry);await Promise.resolve();
  if(change==='title')t.edit({title:'Manually renamed'});
  if(change==='status')t.edit({status:'archived'});
  if(change==='account')t.app.auth.sessionEpoch++;
  if(change==='leave'){t.page.pageActive=false;t.page.pageLifecycleGeneration++;}
  t.resolve(ok('Late AI title'));await run;assert.equal(t.patches.length,0);
 });
}
test('ordinary activity/list snapshot updates do not discard a still-current generated title',async()=>{
 const t=setup(),run=t.page.generateListTitle(t.entry);await Promise.resolve();t.edit({preview:'new activity'});
 t.resolve(ok('New'));await run;assert.equal(t.patches.length,1);
});
test('an unsupported host hides AI rename for that connection and is reconsidered after reconnect',async()=>{
 const t=setup(),run=t.page.generateListTitle(t.entry);await Promise.resolve();
 t.resolve({payload:{ok:false,error:{code:'IPC_ERROR',message:'[CHANNEL_NOT_ALLOWED] not allowed'}}});await run;
 assert.equal(t.page.canGenerateListTitle(t.entry),false);assert.equal(t.notices[0],'v142_ai_title_unsupported');
 t.epoch('connection-2');assert.equal(t.page.canGenerateListTitle(t.entry),true);
});
test('no-material and unsupported-provider failures do not rename or mark the whole host unsupported',async()=>{
 for(const code of ['TITLE_NO_MATERIAL','TITLE_PROVIDER_UNSUPPORTED']){
  const t=setup(),run=t.page.generateListTitle(t.entry);await Promise.resolve();
  t.resolve({payload:{ok:false,error:{code:'IPC_ERROR',message:`[${code}] rejected`}}});await run;
  assert.equal(t.patches.length,0);assert.equal(t.page.titleUnsupportedHosts.size,0);
  assert.match(t.notices[0],/no_material|provider_unsupported/);
 }
});
test('shared guests, bot-managed/worker/pending/deleted tasks and offline hosts have no AI action',()=>{
 for(const patch of [{source:'bot'},{orcaRole:'worker'},{pendingLocalCreation:true},{status:'deleted'}]){
  const t=setup();Object.assign(t.entry.session,patch);assert.equal(t.page.canGenerateListTitle(t.entry),false);
 }
 const t=setup();assert.equal(api.taskAllowsAiRename(t.entry.session,api.sharedTaskGuestPeerKey('shared','member','pc')),false);
 t.page.devices[0].online=false;assert.equal(t.page.canGenerateListTitle(t.entry),false);
});
test('error classification strips IPC shells and matches exact known codes only',()=>{
 assert.equal(api.taskTitleFailureKey(Error('[IPC_ERROR] [DEVICE_LINK_NOT_CONNECTED] offline')),'v142_ai_title_offline');
 assert.equal(api.taskTitleFailureKey(Error('[OTHER_INVOKE_TIMEOUT] unrelated')),'task_detail_ai_title_failed');
});
test('generation clips to the title limit and rejects missing output without a write',async()=>{
 assert.equal((await api.generateTaskTitle('s',async()=>({title:'x'.repeat(180)}))).length,128);
 await assert.rejects(api.generateTaskTitle('s',async()=>({title:null})),/TITLE_NO_MATERIAL/);
});

test('a peer going offline during generation gets an offline failure without a rename',async()=>{
 const t=setup(),run=t.page.generateListTitle(t.entry);await Promise.resolve();t.page.devices[0].online=false;
 t.resolve({payload:{ok:false,error:{code:'IPC_ERROR',message:'[DEVICE_OFFLINE] disconnected'}}});await run;
 assert.deepEqual(t.notices,['v142_ai_title_offline']);assert.equal(t.patches.length,0);
});
