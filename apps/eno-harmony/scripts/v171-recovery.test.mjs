import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import {stripTypeScriptTypes} from 'node:module'
import test from 'node:test'
import * as portable from '../entry/src/main/ets/core/messages/portable/taskPresentation.js'

const read = path => readFileSync(new URL('../entry/src/main/ets/'+path+'.ets',import.meta.url),'utf8')
function build(paths,names,deps={},extra=''){
  const code=paths.map(p=>read('core/'+p)).join('\n')+'\n'+extra
  const source=code.replace(/^import\s[\s\S]*?from ['"][^'"\n]+['"];?\r?\n/gm,'').replace(/^export /gm,'')
  const scope={...portable,recordOrEmpty:x=>x??{},readNum:(o,k,d)=>o[k]??d,readStr:(o,k)=>o[k]??'',WsCallbacks:class {onOpen(){}},ChatHttpError:class extends Error{},installPlatformUrl(){},...deps}
  return Function(...Object.keys(scope),stripTypeScriptTypes(source,{mode:'transform'})+'\nreturn {'+names+'}')(...Object.values(scope))
}
const settle=()=>new Promise(resolve=>setImmediate(resolve))
test('malformed relay preference rows never reach the write path',async()=>{
  const {RelayAccountDirectory}=build(['device-link/RelayAccountDirectory'],'RelayAccountDirectory',{util:{generateRandomUUID:()=>''},editAccountBoard:()=>'{}'})
  const directory=new RelayAccountDirectory(async()=>'',()=>{})
  const key='relay.join.v1', writes=[]
  let rows=[]
  directory.request=async(_,method,body)=>{
    if(method==='POST')writes.push(JSON.parse(body))
    return {statusCode:200,body:JSON.stringify(rows)}
  }
  for(const row of [{key,revision:1},...[undefined,-1,1.5,2**53,'1'].map(revision=>({key,value:null,revision}))]){
    rows=[row]
    await assert.rejects(directory.edit('a','b',''))
  }
  assert.equal(writes.length,0)
  rows=[]
  await directory.edit('a','b','')
  assert.equal(writes[0].expectedRevision,0)
})
test('logout removes unhydrated voice dictionaries for the departing account only',async()=>{
  const keys=new Set(['voice.dictionary.v1.a.host','voice.dictionary.v1.b.host'])
  const {VoiceDictionaryStore}=build(['messages/VoiceDictionaryStore'],'VoiceDictionaryStore',{SecureStore:class{
    async removeKeysWithPrefix(prefix){await settle();for(const key of keys)if(key.startsWith(prefix))keys.delete(key)}
  }})
  const store=new VoiceDictionaryStore()
  const cleared=store.clear('a')
  store.setAccountScope('b')
  await cleared
  assert.deepEqual([...keys],['voice.dictionary.v1.b.host'])
})
test('shared list failure drops stale owned rows and retains guest memberships',async()=>{
  const {SharedTasksStore}=build(['shared-tasks/SharedTasksStore'],'SharedTasksStore',{
    SharedCooldown:class{clear(){}},SharedTaskFault:class extends Error{},sharedTaskFailure:()=> 'failed',parseSharedTaskItem:x=>x})
  const store=new SharedTasksStore({},()=>()=>{})
  store.configure('a','a','A',true)
  const mine={sharedTaskId:'a',ownerAccountId:'a'},other={sharedTaskId:'b',ownerAccountId:'b'}
  store.items=[mine,other]
  store.request=async()=>{throw Error()}
  await store.read(()=>true,false)
  assert.deepEqual(store.owned(),[])
  assert.deepEqual(store.joined(),[other])
  assert.equal(store.issue,'failed')
  store.request=async()=>({sharedTasks:[mine,other]})
  await store.read(()=>true,false)
  assert.deepEqual(store.owned(),[mine])
  store.configure('a','a','A',false)
  assert.deepEqual(store.owned(),[])
})
test('shared guest cooldown survives reopening and clock rollback but ends at ten minutes',async()=>{
  let mono=0,wall=1000,timer,host
  const {AgentNetSharingSocket}=build(['shared-tasks/SharedTaskAgentNet'],'AgentNetSharingSocket',{
    systemDateTime:{getUptime:()=>mono,TimeType:{STARTUP:0}},Date:{now:()=>wall},
    setTimeout:(_,ms)=>{timer=ms;return 1}})
  const deadlines=new Map()
  const socket=()=>new AgentNetSharingSocket({createNative:async()=>host={},bridge:{createAgentNetSharing:async()=>({connect(){}})}},{accountId:'a'},()=>true,deadlines)
  await socket().open()
  host.deferTransport(wall+3600000)
  wall-=50000;mono+=20000
  socket().connect('',{})
  assert.equal(timer,580000)
})
test('chat restart distributes reconnects and short lived ready sockets keep their backoff',async t=>{
  t.mock.method(Math,'random',()=>0)
  let callbacks,delay
  const {ChatSubscription}=build(['chat/ChatSubscription'],'ChatSubscription',{chatId:x=>x,chatCursor:x=>x})
  const store={invalidateRead(){},actorHead:async()=>0,loadConversations:async()=>{},me:{actor:{id:'a'}},page:null}
  const sub=new ChatSubscription(store,'https://chat.test',async()=>'test',()=>true,
    ()=>({setCallbacks:c=>callbacks=c,connect(){},close(){},send(){}}),
    {once:(_,ms)=>{delay=ms},repeat(){},cancelRepeat(){},cancelOnce(){}})
  sub.start();await settle()
  callbacks.onClose(1012,'')
  assert.equal(delay,1000)
  for(const ms of [1000,2000]){
    await sub.connect()
    callbacks.onMessage(JSON.stringify({type:'ready',actorId:'a'}))
    await settle()
    callbacks.onClose(1006,'')
    assert.equal(delay,ms)
  }
})

const routePage = read('pages/NewSessionPage').match(/  private selectedDraftRoute\([\s\S]*?\n  }/)[0]
const routing = build(['model-routing/ModelRoutingModels'],'parseModelRoutingResult,Page',{readObj:(o,k)=>o[k]??{}},'class Page {\n'+routePage+'\n}')
test('unavailable routes block only the listed fallback and enforce reserves',()=>{
  const result=routing.parseModelRoutingResult({outcome:'unavailable',blockedFallbackProviderIds:['openai']})
  assert.equal(result.blocksFallback('codex','',''),true)
  assert.equal(result.blocksFallback('pi','openai',''),true)
  assert.equal(result.blocksFallback('pi','other',''),false)
  assert.equal(result.blocksFallback('codex','openai','remote'),false)
  assert.equal(routing.parseModelRoutingResult({outcome:'unavailable',trace:[{state:'skipped',why:'limited',reservePercent:10}]}).blocksFallback('pi','other',''),true)
})
test('restored source routes require the same host, engine, provider, model and execution device',()=>{
  const candidate={agentKind:'cc',model:'m',providerId:'p',agentDeviceId:'remote'}
  const row={id:'route',parentId:'parent',candidates:[candidate]}
  const page=Object.assign(new routing.Page(),candidate,{selectedAgentKind:'claude-code',selectedDeviceId:'host',selectedRouteDevice:'host',selectedRouteId:'route',routingSnapshot:{catalog:{routes:[],expandedRoutes:[row]}}})
  assert.equal(page.selectedDraftRoute(),row)
  for(const key of ['selectedAgentKind','selectedDeviceId','model','providerId','agentDeviceId']){
    const before=page[key]
    page[key]='other'
    assert.equal(page.selectedDraftRoute(),undefined)
    page[key]=before
  }
})
test('confirmed ACP model changes expose the actual effort, including an empty value',async()=>{
  const {setPluginSessionModel}=build(['tasks/SessionAgentSwitch'],'setPluginSessionModel')
  for(const effectiveEffort of ['high','']){
    let value
    await setPluginSessionModel(async()=>({effectiveEffort}),'host','id','m','p',async effort=>{value=effort})
    assert.equal(value,effectiveEffort)
  }
})

test('switch saves debounced drafts and logout clears only the departing account across route scopes',async()=>{
  const map=new Map()
  class SecureStore {
    async get(k,d){return map.get(k)??d}
    async set(k,v){map.set(k,v)}
    async remove(k){map.delete(k)}
    async removeKeysWithPrefix(prefix){for(const k of map.keys())if(k.startsWith(prefix))map.delete(k)}
  }
  const {ComposerDraftStore,ComposerDraftSync}=build(['messages/ComposerDraftStore','messages/ComposerDraftSync'],'ComposerDraftStore,ComposerDraftSync',
    {SecureStore,composerDocumentToStorage:JSON.stringify,parseStoredComposerDocument:JSON.parse})
  const sync=new ComposerDraftSync()
  const rows=[]
  for(const id of ['a','ab']){
    const drafts=new ComposerDraftStore().forOwner(id)
    const document={nodes:[id],incomingShareBatchIds:[]}
    drafts.save('task',document,'host')
    const owner=JSON.stringify([id,'route'])
    const binding=sync.bind(owner,'host','task',()=>true,{paused:()=>false,composing:()=>false,text:()=>'',applyText(){}})
    binding.committedText(id)
    await Promise.all([drafts.flushAll(),sync.flushOwner(id)])
    assert.equal(JSON.parse(map.get(binding.storageKey)).text,id)
    assert.deepEqual(await new ComposerDraftStore().forOwner(id).read('task','host'),document)
    rows.push({drafts,binding})
  }
  await rows[0].drafts.clearOwner()
  await sync.clearOwner('a')
  assert.equal(map.has(rows[0].binding.storageKey),false)
  assert.equal(await new ComposerDraftStore().forOwner('a').read('task','host'),null)
  assert.equal(map.has(rows[1].binding.storageKey),true)
  assert.deepEqual((await new ComposerDraftStore().forOwner('ab').read('task','host')).nodes,['ab'])
})

test('host group reads survive leaving the group and only replay the latest receipt for its owner',async()=>{
  const map=new Map(),calls=[]
  const disk={get:async(k,d)=>map.get(k)??d,set:async(k,v)=>map.set(k,v),remove:async k=>map.delete(k)}
  const {ChatResourceStore,PendingHostReads}=build(['chat/ChatResourceStore'],'ChatResourceStore,PendingHostReads',{DlError:Error})
  const reads=new PendingHostReads(disk)
  const adapter={deviceId:'pc',act:async()=>{throw new Error('HOST_NOT_READY')},dispose(){}}
  const host=new ChatResourceStore('owner','group',adapter,{},reads)
  host.resource={blocks:[{primitive:'bot-group-chat',data:{supportsReadReceipts:true}}]}
  host.messages=[1,2].map(sequence=>({id:String(sequence),sequence}))
  for(const id of ['1','2','1'])await assert.rejects(host.markRead([id],true,true))
  await host.shutdown()
  const restored=new PendingHostReads(disk)
  const send=async(group,input)=>{calls.push([group,input])}
  await restored.replay('other','pc',send)
  await restored.replay('owner','other',send)
  assert.equal(calls.length,0)
  await restored.replay('owner','pc',send)
  await restored.replay('owner','pc',send)
  assert.deepEqual(calls,[['group',{messageId:'2'}]])
  assert.equal(map.size,0)
})

test('online slow computers use a retry notice that clears after recovery and never overrides offline',()=>{
  const {homeConnectionNotice}=build(['device-link/HomeConnectionPresentation'],'homeConnectionNotice')
  assert.equal(homeConnectionNotice('online',false,'a','pc',false,true).kind,'slow')
  assert.equal(homeConnectionNotice('online',false,'a','pc',true,true).kind,'computer-offline')
  assert.equal(homeConnectionNotice('online',false,'a','pc',false,false).kind,'silent')
  assert.equal(homeConnectionNotice('online',true,'a','pc',false,true).kind,'silent')
})
test('a projected history gap preserves prior rows and disappears on overlap without duplicate messages',()=>{
  const methods=read('core/messages/MessageStore').match(/  (?:private )?(?:getMessagesWithStreaming|stitchProjectedHistory)\([\s\S]*?\n  }/g)
  const {Store}=build([],'Store',{RemoteMessage:class {},messageIdentity:m=>m.id,projectedHistoryNeedsBridge:()=>false,projectedHistoryPrefix:prior=>prior},
    'class Store {\n'+methods.join('\n')+'\n}')
  const prior=[{id:'before'},{id:'shared'}],latest=[{id:'shared'},{id:'latest'}]
  const store=Object.assign(new Store(),{sessionReadAllowed:()=>true,touchSessionCache(){},streamingBySession:new Map(),
    messagesBySession:new Map([['id',latest]]),projectedHistoryGaps:new Map([['id',{prior,bridging:true}]]),historyViews:{replaceCursor(){}}})
  const visible=store.getMessagesWithStreaming('id','pc')
  assert.deepEqual(visible.map(m=>m.systemCardType||m.id),['before','history-gap','shared','latest'])
  store.stitchProjectedHistory('pc','id',{items:latest,hasMore:false})
  store.messagesBySession.set('id',[prior[0],...latest])
  assert.deepEqual(store.getMessagesWithStreaming('id','pc').map(m=>m.id),['before','shared','latest'])
})

test('a restored creation must stop before ordinary validation when its account is blocked',async()=>{
  let ordinary=0,cancelled=0
  class Unavailable extends Error {}
  const {bindDurableCreation}=build(['tasks/NewSessionCreationBindings'],'bindDurableCreation',{
    NewSessionRuntimePreparation:class{async validateOrdinary(){ordinary++}},
    NewSessionModelUnavailable:Unavailable,CreationAttachmentFiles:class{},ModelRoutingContext:class{},
    buildModelRoutingNote:()=>null,modelRoutingReason:()=>'',harmonyV12String:(_,key)=>key})
  const params={session:{id:'task',model:'m',providerId:'p',agentKind:'pi'},intent:{routeId:'r'},deviceId:'pc',firstMessageImages:[]}
  const result=routing.parseModelRoutingResult({outcome:'unavailable',blockedFallbackProviderIds:['p']})
  bindDurableCreation(params,{}, {auth:{sessionEpoch:1},newSessionWorktreeLedgerKey:()=>'',modelRouting:{
    prepare:async()=>({result}),routeFor:()=>null,cancel:()=>{cancelled++}}})
  await assert.rejects(params.prepareRuntime(()=>true),Unavailable)
  assert.equal(ordinary,0)
  assert.equal(cancelled,1)
  params.intent.createAttempted=true
  await params.prepareRuntime(()=>true)
  assert.equal(ordinary,0)
})

test('only a completed signed-out restore discards both generations of unscoped drafts',async()=>{
  const keys=new Set(['composer.document.v1.old','composer.document.v2.old','composer.owner.other'])
  const boot=read('pages/Index').match(/  private async bootstrap\([\s\S]*?\n  }/)[0]
  let result=Promise.withResolvers(),claims=0
  const app={init:async()=>{},auth:{restoreSession:()=>result.promise},accountClientsReady:async()=>{},usageCardOwner:'',
    restoreTaskListSnapshot(){},client:{start(){}},landingPage(){}}
  const {Page,ComposerDraftStore}=build(['messages/ComposerDraftStore'],'Page,ComposerDraftStore',{
    AppServices:{instance:app},coldStartup:{finish(){},handOff(){}},getContext(){},harmonyV12String:()=>'',router:{replaceUrl(){}},
    SecureStore:class{async removeKeysWithPrefix(prefix){for(const key of keys)if(key.startsWith(prefix))keys.delete(key)}
      async moveKeysToScope(){claims++}}},'class Page {\n'+boot+'\n}')
  app.composerDrafts=new ComposerDraftStore()
  const page=Object.assign(new Page(),{bootError:''})
  const pending=page.bootstrap()
  await settle()
  assert.equal(keys.size,3)
  result.reject(Error('read failed'))
  await pending
  assert.equal(keys.size,3)
  result=Promise.withResolvers()
  result.resolve(true)
  await page.bootstrap()
  assert.equal(keys.size,3)
  app.usageCardOwner='account'
  await page.bootstrap()
  assert.equal(claims,1)
  keys.add(app.composerDrafts.forOwner('').prefix+'composer.document.v2.old')
  app.usageCardOwner=''
  result=Promise.withResolvers()
  result.resolve(false)
  await page.bootstrap()
  assert.deepEqual([...keys],['composer.owner.other'])
})

for(const from of ['token','ready']) for(const ms of [0,23000]) test('chat '+from+' honors 429 delay '+ms,async t=>{
  let delay,callbacks
  t.mock.method(Math,'random',()=>0)
  class ChatHttpError extends Error {status=429;retryAt=ms?ms+1000:0}
  const fail=async()=>{throw new ChatHttpError()}
  const {ChatSubscription}=build(['chat/ChatSubscription'],'ChatSubscription',{ChatHttpError,Date:{now:()=>1000},chatId:x=>x})
  const store={invalidateRead(){},actorHead:fail,page:null}
  const sub=new ChatSubscription(store,'https://chat.test',from==='token'?fail:async()=>'ok',()=>true,
    ()=>({setCallbacks:c=>callbacks=c,connect(){},close(){}}),{once:(_,ms)=>{delay=ms},repeat(){},cancelRepeat(){},cancelOnce(){}})
  sub.start()
  await settle()
  if(from==='ready'){callbacks.onMessage(JSON.stringify({type:'ready',actorId:'a'}));await settle()}
  assert.equal(delay,ms||5000)
})

test('offline creation persists its selected route and ignores a confirmed mismatch',()=>{
  const page=read('pages/NewSessionPage')
  const routeMethods=page.match(/  private selectedDraftRoute(?:Id)?\([\s\S]*?\n  }/g)
  const selected=page.match(/    const selectedRoute = this.selectedDraftRoute[\s\S]*?\n    }/)[0]
  const intent=page.match(/intent.routeId = selectedRoute;/)[0]
  const {Page}=build([],'Page',{ModelRoutingContext:class{fastMode=false},fastModeWireValue:v=>v},'class Page {\n'+routeMethods.join('\n')+'\ncreate(intent){const readyImages=[];'+selected+intent+'intent.routeFastMode=routeContext.fastMode;}}')
  const view=Object.assign(new Page(),{selectedRouteDevice:'host',selectedDeviceId:'host',selectedRouteId:'r',
    routingSnapshot:{catalog:{routes:[{id:'r'}],expandedRoutes:[]}}})
  const value={}
  view.create(value)
  assert.equal(value.routeId,'r')
  view.fastMode=true
  view.routingSnapshot.catalog={routes:[],expandedRoutes:[{id:'r'}]}
  view.create(value)
  assert.equal(value.routeFastMode,true)
  view.routingSnapshot.catalog=null
  view.create(value)
  assert.equal(value.routeFastMode,true)
  assert.equal(value.routeId,'r')
  view.routingSnapshot.catalog={routes:[],expandedRoutes:[]}
  view.create(value)
  assert.equal(value.routeId,'')
})

for(const count of [1,40]) test('tool start signals add no phantom steps for '+count+' saved commands',()=>{
  const source=read('core/messages/MessageStore')
  const methods=source.match(/  (?:private )?(?:handleMakerEvent|ensureStreaming|materializeStreamingProjection)\([\s\S]*?\n  }/g)
  const {Store,projectWorkRhythm}=build(['messages/WorkRhythmPresentation'],'Store,projectWorkRhythm',{
    readObj:(o,k)=>o[k]??{},hasTurnContinuation:()=>false,sortMessagesAsc:()=>0,copyToolPresentationHints(){},
    RemoteMessage:class{},StreamingToolRow:class{},StreamingMessage:class{tools=[];text=''},sanitizeInternalOutput:v=>v,summarizeText:v=>v},
    'class Store {\n'+methods.join('\n')+'\n}')
  const rows=new Map(),stream=new Map([['s',{tools:[],text:'before',persistId:'intro'}]])
  let running
  const store=Object.assign(new Store(),{acceptDeviceScopedSessionEvent:()=>true,hostTurns:{observe:()=>''},generationStatusBySession:new Map(),
    bumpRunningStateRevision(){},makerTurnRunningBySession:new Map(),markSessionRunning:(_,value)=>running=value,applyLivePlanToolUse(){},
    consumePendingTextDeltaNotification(){},notify(){},streamingBySession:stream,messagesBySession:rows,
    setSessionMessages:(s,list)=>rows.set(s,list),rememberPendingStreamingProjection(){}})
  for(let i=0;i<count;i++){
    store.handleMakerEvent('s',{type:'tool_use',data:{toolUseId:'signal'+i,toolName:'exec',input:null}})
    rows.get('s').push({role:'tool_use',toolUseId:'saved'+i,content:{input:{cmd:'pwd'}}})
  }
  if(stream.has('s'))store.materializeStreamingProjection('s',stream.get('s'))
  assert.equal(running,true)
  assert.equal(rows.get('s')[0].content,'before')
  const steps=rows.get('s').filter(m=>m.role==='tool_use')
  assert.equal(projectWorkRhythm({children:[{type:'work_group'}]},()=>steps.map(()=>({kind:"tool",level:1,status:"running"}))).totalSteps,count)
  store.handleMakerEvent('s',{type:'tool_use',data:{toolUseId:'full',toolName:'exec',input:{cmd:'pwd'}}})
  assert.equal(stream.get('s').tools[0].input.cmd,'pwd')
})

test('a failed draft claim does not prevent opening a signed-in task list',async()=>{
  const boot=read('pages/Index').match(/  private async bootstrap\([\s\S]*?\n  }/)[0]
  const routes=[]
  const app={init(){},auth:{restoreSession:async()=>true},usageCardOwner:'old',composerDrafts:{async claimExisting(){throw Error('disk')}},
    accountClientsReady(){},restoreTaskListSnapshot(){},client:{start(){}},landingPage:()=> 'home'}
  const {Page}=build([],'Page',{AppServices:{instance:app},getContext(){},coldStartup:{finish(){}},harmonyV12String:()=> 'failed',
    router:{replaceUrl:({url})=>routes.push(url)}},'class Page {\n'+boot+'\n}')
  await Object.assign(new Page(),{bootError:''}).bootstrap()
  assert.deepEqual(routes,['home'])
})

test('logout cleanup failure after signout opens login without a misleading toast',async()=>{
  const logout=read('pages/SettingsPage').match(/  private logout\([\s\S]*?\n  }/)[0]
  const events=[]
  const {Page}=build([],'Page',{AppServices:{instance:{auth:{isLoggedIn:false,async logout(){throw Error('disk')}}}},
    uiToast:(_,text)=>events.push(text),router:{clear(){},replaceUrl:({url})=>events.push(url)}},'class Page {getUIContext(){}\n'+logout+'\n}')
  new Page().logout()
  await settle()
  assert.deepEqual(events,['pages/LoginPage'])
})

test('a missing workdir only changes queued and paused labels',()=>{
  const status=read('pages/TaskPage').match(/  private pendingQueueStatusText\([\s\S]*?\n  }/)[0]
  const {Page}=build([],'Page',{},'class Page {v12String(key){return key}\n'+status+'\n}')
  assert.deepEqual(['failed','editing','queued','paused'].map(phase=>new Page().pendingQueueStatusText({clientId:'a',phase,workdirMissing:true})),
    ['发送失败','正在编辑','v171_workdirMissingStatus','v171_workdirMissingStatus'])
})

for (const latest of ['pending','answered']) test('history keeps answered cards when the phone has '+latest,()=>{
  const source=read('core/messages/MessageStore')
  const methods=source.match(/  private (?:mergeHistoryRows|mergeWithoutDuplicates)\([\s\S]*?\n  }/g)
  const helpers=source.match(/function (?:messageIdentity|askContentRecord)\([\s\S]*?\n}/g)
  const {Store}=build([],'Store',{sortMessagesAsc:()=>0,mergeToolMessageHints(){},mergeAgentTaskTerminalStatus(){}},
    helpers.join('\n')+'\nclass Store {\n'+methods.join('\n')+'\n}')
  const row=status=>({id:'question',role:'ask_user',content:{requestId:'id',status},agentTaskStatus:''})
  const rows=new Map([['s',[row(latest)]]])
  const store=Object.assign(new Store(),{messagesBySession:rows,setSessionMessages:(id,value)=>rows.set(id,value)})
  store.mergeHistoryRows('s',[row(latest==='pending'?'answered':'pending')])
  assert.deepEqual(rows.get('s'),[row('answered')])
})

test('guest host backoff slows automatic reconnects, opens manually and resets on success',async()=>{
  let now=0,fail=true,attempts=0
  const {ActualAgentNetSharing}=build(['shared-tasks/SharedTaskAgentNet'],'ActualAgentNetSharing',{
    systemDateTime:{getUptime:()=>now,TimeType:{STARTUP:0}},
    createSharedTaskGuestClient:async(_detail,_member,ports)=>({...ports,onClosed(){}})})
  const route={resourceId:'r',hostDeviceId:'h',server:'https://local',memberId:'m'}
  const ports={scope:()=>'',accountId:()=>'a',createNative:async()=>({destroy(){}}),
    bridge:{createAgentNetSharing:async()=>({connect(){attempts++;if(fail)throw new Error('AGENT_NET_SHARING_HOST_UNAVAILABLE')},close(){}})}}
  const agent=Object.assign(new ActualAgentNetSharing(ports),{load:async()=>{},ports,config:()=>route,current:()=>true,
    routes:[route],deadlines:new Map(),guests:new Set()})
  const open=()=>agent.open({sharedTaskId:'r',hostDeviceId:'h'})
  const connect=async guest=>{
    const ws=guest.createWs()
    ws.setCallbacks({onOpen(){},onError(){},onClose(){}})
    ws.connect('',{})
    await settle()
  }
  const first=await open()
  const methods=read('core/device-link/DlClient').match(/  (?:private )?(?:connectNow|scheduleReconnect)\([\s\S]*?\n  }/g)
  const delays=[]
  const {Client}=build([],'Client',{hilog:{info(){}},DOMAIN:0,TAG:'',setTimeout:(_,ms)=>delays.push(ms)},
    'class Client {setStatus(){} ownerConnectionAttemptFailed(){return false}\n'+methods.join('\n')+'\n}')
  const client=Object.assign(new Client(),{opts:first,stability:{getCongestionStreak:()=>0,nextReconnectDelayMs:()=>500}})
  for(const seconds of [15,60,120,300,900,1800,3600,3600]){
    await connect(first)
    client.reconnectTimer=-1
    client.scheduleReconnect('sharing-unavailable')
    client.connectNow('wait-until-online')
    assert.equal(delays.at(-1),seconds*1000)
    now+=seconds*1000
  }
  assert.equal(delays.length,8)
  fail=false
  await connect(first)
  assert.equal(first.reconnectWaitMs(),0)
  fail=true
  await connect(first)
  assert.equal(first.reconnectWaitMs(),15000)
  const manual=await open()
  assert.equal(manual.reconnectWaitMs(),0)
  fail=false
  await connect(manual)
  assert.equal(attempts,11)
  fail=true
  await connect(manual)
  assert.equal(manual.reconnectWaitMs(),15000)
})
test('a replacement binding loads edits made inside the storage debounce',async()=>{
 const {ComposerDraftSync}=build(['messages/ComposerDraftSync'],'ComposerDraftSync',{SecureStore:class{async get(){return ''}async set(){}}})
 const sync=new ComposerDraftSync()
 const ports={paused:()=>false,composing:()=>false,text:()=>'',applyText(){}}
 const first=sync.bind('owner','pc','task',()=>true,ports)
 await first.loaded
 first.committedText('last letters')
 const second=sync.bind('owner','pc','task',()=>true,ports)
 await second.loaded
 assert.equal(second.state.text,'last letters')
 first.close();second.close()
})
