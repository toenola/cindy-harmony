import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import {stripTypeScriptTypes} from 'node:module'
import test from 'node:test'
import * as portable from '../entry/src/main/ets/core/messages/portable/taskPresentation.js'

const read = path => readFileSync(new URL('../entry/src/main/ets/'+path+'.ets',import.meta.url),'utf8')
function build(paths,names,deps={},extra=''){
  const code=paths.map(p=>read('core/'+p)).join('\n')+'\n'+extra
  const source=code.replace(/^import\s[\s\S]*?from ['"][^'"\n]+['"];?\r?\n/gm,'').replace(/^export /gm,'')
  const scope={...portable,recordOrEmpty:x=>x??{},readNum:(o,k,d)=>o[k]??d,readStr:(o,k)=>o[k]??'',WsCallbacks:class {onOpen(){}},installPlatformUrl(){},...deps}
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
  store.setAccountScope('a')
  const cleared=store.clear()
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
})
