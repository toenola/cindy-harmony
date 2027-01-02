import test from 'node:test'
import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import {stripTypeScriptTypes} from 'node:module'
const read=name=>readFileSync(new URL('../entry/src/main/ets/'+name+'.ets',import.meta.url),'utf8')
function build(source,names,scope={}){
  return Function(...Object.keys(scope),stripTypeScriptTypes(source.replace(/^import [\s\S]*?from ['"][^'"]+['"];?$/gm,'').replace(/^export /gm,''),{mode:'transform'})+'\nreturn {'+names+'}')(...Object.values(scope))
}
const methods=(file,names)=>names.map(name=>read(file).match(new RegExp('  (?:private )?(?:async )?'+name+'\\([\\s\\S]*?\\n  }'))?.[0]).join('\n')
const page=(file,names,scope={})=>new (build('class Page {'+methods(file,names)+'}','Page',scope).Page)()
test('new task applies this task then explicit default then previous, without upgrading on fallback',()=>{
 const {startingPermission:p}=build(read('core/settings/NewTaskPermission'),'startingPermission')
 const all=['auto','bypassPermissions','ask']
 assert.equal(p('ask','bypassPermissions','auto',all),'ask')
 assert.equal(p('','auto','bypassPermissions',all),'auto')
 assert.equal(p('','','bypassPermissions',all),'bypassPermissions')
 assert.equal(p('','unreadable','bypassPermissions',all),'auto')
 assert.equal(p('','auto','auto',['bypassPermissions','default']),'default')
 assert.equal(p('','auto','auto',['bypassPermissions']),'ask')
 assert.equal(p('','bypassPermissions','auto',[],''),'ask')
 assert.equal(p('','bypassPermissions','auto',[]),'bypassPermissions')
 assert.equal(p('','bypassPermissions','auto',['auto','ask']),'ask')
})
test('browser authorization expires within 25s and releasing it preserves a concurrent send',()=>{
 let now=100, timers=[]
 const {AuthorizationWindow}=build(read('core/plugin-view/AuthorizationWindow'),'AuthorizationWindow',{backgroundTaskManager:{requestSuspendDelay:()=>({requestId:9,actualDelayTime:40000}),cancelSuspendDelay(){}},backgroundSendBudget:n=>Math.min(25000,n),Date:{now:()=>now},setTimeout:(fn,ms)=>timers.push({fn,ms}),clearTimeout:()=>{}})
 let releases=0
 const w=new AuthorizationWindow(()=>releases++)
 const close=w.begin(90000)
 assert.equal(timers.length,0)
 now=150
 assert.equal(w.background(1400),25150)
 assert.equal(timers[0].ms,25000)
 assert.equal(w.deadline,25150)
 w.sendFinished()
 assert.equal(releases,0)
 close();close()
 assert.equal(releases,1)
 w.begin(220)
 w.background(1000)
 assert.equal(timers[1].ms,70)
 timers[1].fn()
 assert.equal(releases,1)
 w.sendFinished()
 assert.equal(releases,2)
})
test('plugin capabilities report only the computer supplied reconnect notice',async()=>{
 const source=readFileSync('native/management/settings.ts','utf8')
 const {pluginCapabilities}=build(source.slice(source.indexOf('export async function pluginCapabilities'),source.indexOf('export class SettingsHost')),'pluginCapabilities')
 for(const accountReconnect of ['here','source',undefined]){
 const res=await pluginCapabilities(async()=>({blocks:[{id:'capabilities',data:{usage:{accountReconnect,setup:{expired:['x']}}}}]}),'x')
 assert.equal(res.accountReconnect,accountReconnect)
 }
})
const readStr=(o,k)=>o[k]??''
const readObj=(o,k)=>o[k]??{}
const readNum=(o,k,d)=>o[k]??d
function voice(){
 const {VoiceCallController}=build(read('core/voice-call/VoiceCallController'),'VoiceCallController',{readStr,readObj,readNum,util:{generateRandomUUID:()=>'call',Base64Helper:class{decodeSync(){return new Uint8Array([1,2])}}},VoiceAudioOwner:build(read('core/voice-call/VoiceAudioOwner'),'VoiceAudioOwner').VoiceAudioOwner,ReplySegment:build(read('core/voice-call/ReplyReadAloud'),'ReplySegment').ReplySegment,$r:x=>x})
 const requests=[]
 const devices={requestPermission:async()=>true,schedule:()=>0,cancel(){},audio:(_,interrupt)=>({start:async()=>{},interrupt(){},onInterrupt:interrupt,close(){},play:async()=>{}})}
 const controller=new VoiceCallController(async(_,request)=>{requests.push(request);return {modelName:'local',serverModel:' actual '}},devices)
 controller.heartbeat=()=>{}
 return {controller,requests}
}
test('voice start, server model push, reconnect and disconnect change the displayed name',async()=>{
 const {controller:c}=voice()
 await c.start({deviceId:'d'},null)
 try{
 assert.equal(c.state.model,'actual')
 c.receive('d',{callId:'call',event:{type:'realtime-model',serverModel:'new'}})
 assert.equal(c.state.model,'new')
 c.receive('d',{callId:'call',event:{type:'realtime-reconnecting'}})
 assert.equal(c.state.model,'local')
 c.disconnected('d')
 assert.equal(c.state.model,'')
 }finally{await c.end()}
})
test('preview is exclusive, interrupted by background and cancelled remotely before audio arrives',async()=>{
 const {controller:c,requests}=voice()
 await c.preview('d',{voice:'one'},'sample')
 assert.equal(requests[0].op,'preview-voice')
 c.background()
 assert.equal(requests[1].op,'end')
 assert.equal(c.state.phase,'idle')
 await c.start({deviceId:'d'},null)
 await c.preview('d',{voice:'two'},'sample')
 assert.equal(requests.filter(r=>r.op==='preview-voice').length,1)
 await c.end()
})
import {voiceSettings} from '../entry/src/main/ets/core/voice-call/voiceSettings.js'
test('speech draft waits for a voice, failed save restores confirmed selection and late catalog stays closed',async()=>{
 const confirmed={globalMode:'speech',models:[],voicePreview:true,speechModels:[{providerId:'p',providerName:'P',id:'m',name:'M',protocolLocked:false,voices:[]}],globalSpeechSelection:{mode:'speech',providerId:'p',modelId:'m',protocol:'openai',voice:'old'}}
 let ended=0,complete,reads=0
 const app={moduleScope:'user',voicePreview:{end(){ended++}}}
 const p=page('components/VoiceSettingsGroup',['savePatch','update','current','close','stopPreview','leaveEmptySubpage','currentVoice','choose'],{voiceSettings,readStr,$r:x=>x,AppServices:{instance:app},readTaskDetail:async(d,channel,[request])=>{
  reads++
  if(request.op==='get-voices')return new Promise(resolve=>complete=resolve)
  throw Error('save')
 }})
 Object.assign(p,{page:'main',device:'d',owner:'user',confirmed,settings:voiceSettings(confirmed),generation:1,picker:0,previewTicket:0})
 p.savePatch({speechSelection:{...confirmed.globalSpeechSelection,voice:''}})
 assert.equal(p.incomplete,true)
 assert.equal(reads,0)
 p.savePatch({speechSelection:{...confirmed.globalSpeechSelection,voice:'new'}})
 await new Promise(setImmediate)
 assert.equal(p.currentVoice(),'old')
 assert.equal(p.failure,'app.string.v171_voice_saveFailed')
 const choosing=p.choose()
 p.close()
 complete({voices:[{id:'late'}]})
 await choosing
 assert.deepEqual(p.choices,[])
 assert.equal(ended,1)
})
test('voice settings lists go back to the voice page, and only the voice list closes in the background',()=>{
 let ended=0
 const app={moduleScope:'user',voicePreview:{end(){ended++}}}
 const p=page('components/VoiceSettingsGroup',['closeSubpage','selectHost','close','stopPreview','leaveEmptySubpage','subpageFilled'],{$r:x=>x,AppServices:{instance:app}})
 const reads=[]
 Object.assign(p,{page:'main',device:'a',owner:'user',picker:0,previewTicket:0,generation:0,computers:[{deviceId:'a'},{deviceId:'b'}],update:request=>reads.push(request.op)})
 assert.equal(p.closeSubpage(),false)
 for(const name of ['hosts','models','protocols']){
  p.page=name
  p.close()
  assert.equal(p.page,name)
  assert.equal(p.closeSubpage(),true)
  assert.equal(p.page,'main')
 }
 p.page='voices'
 p.close()
 assert.equal(p.page,'main')
 p.page='voices'
 ended=0
 assert.equal(p.closeSubpage(),true)
 assert.deepEqual([p.page,ended],['main',1])
 p.page='models'
 p.selectHost('b')
 assert.deepEqual([p.page,p.device,reads],['main','b',['get-settings']])
 p.page='hosts'
 p.selectHost('a')
 assert.deepEqual([p.page,p.device],['hosts','a'])
 p.computers=[]
 p.selectHost('')
 assert.equal(p.page,'main')
})
test('picking in a voice list stays there, moves the check after saving and reports a failed save in place',async()=>{
 const raw=voice=>({globalMode:'speech',models:[],voicePreview:true,speechModels:['m','n'].map(id=>({providerId:'p',providerName:'P',id,name:id,protocol:'openai',protocolLocked:false,defaultVoice:'old',voices:[{id:'old',name:'old'}]})),
  globalSpeechSelection:{mode:'speech',providerId:'p',modelId:'m',protocol:'openai',voice:'old',...voice}})
 let ended=0,reply
 const toasts=[]
 const p=page('components/VoiceSettingsGroup',['savePatch','update','current','stopPreview','leaveEmptySubpage','subpageFilled','closeSubpage','close','currentVoice','withVoice','pick','shownVoices'],
  {voiceSettings,readStr,$r:x=>x,uiToast:(_,text)=>toasts.push(text),AppServices:{instance:{moduleScope:'user',voicePreview:{end(){ended++}}}},readTaskDetail:()=>new Promise((resolve,reject)=>reply={resolve,reject})})
 const settings=voiceSettings(raw())
 Object.assign(p,{getUIContext:()=>({}),device:'d',owner:'user',confirmed:raw(),settings,generation:1,picker:0,previewTicket:0,page:'models',choices:[{id:'old',title:'Old'}]})
 const selected=()=>p.settings.models.filter(model=>model.selected).map(model=>model.name)
 p.savePatch(p.settings.models.find(model=>model.name==='n').patch)
 assert.deepEqual([p.page,p.saving],['models',true])
 reply.resolve(raw({modelId:'n'}))
 await new Promise(setImmediate)
 assert.deepEqual([p.page,p.saving,selected()],['models',false,['n']])
 p.page='voices'
 p.pick('mine')
 assert.deepEqual([p.page,ended],['voices',1])
 reply.resolve(raw({modelId:'n',voice:'mine'}))
 await new Promise(setImmediate)
 assert.deepEqual([p.page,p.currentVoice(),p.shownVoices().map(choice=>choice.id)],['voices','mine',['mine','old']])
 p.pick('old')
 reply.reject(Error('offline'))
 await new Promise(setImmediate)
 assert.deepEqual([p.page,p.saving,p.currentVoice(),p.failure,toasts],['voices',false,'mine','app.string.v171_voice_saveFailed',['app.string.v171_voice_saveFailed']])
 ended=0
 assert.equal(p.closeSubpage(),true)
 assert.deepEqual([p.page,ended],['main',1])
})
test('authorization retry reopens the same settings only for the original account',async()=>{
 const app={moduleScope:'new',catalogOwnerScope:'account'}
 const p=page('components/PluginSettingsSheet',['retryStep'],{AppServices:{instance:app}})
 const calls=[]
 Object.assign(p,{busy:false,active:true,valid:()=>true,current:()=>true,accountScope:'account',original:true,retryAuthorization:true,load:async()=>calls.push('load'),openPage:async()=>{calls.push('open');p.url='settings'}})
 await p.retryStep()
 assert.equal(p.retryAuthorization,false)
 assert.equal(p.owner,'new')
 app.catalogOwnerScope='another'
 await p.retryStep()
 assert.deepEqual(calls,['load','open'])
})
test('incoming call interrupts the preview and releases playback',async()=>{
 const {controller:c,requests}=voice()
 await c.preview('d',{voice:'one'},'sample')
 c.active.audio.onInterrupt()
 assert.equal(requests.at(-1).op,'end')
 assert.equal(c.state.phase,'idle')
})
test('preview consumes only its audio and normal completion does not cancel twice',async()=>{
 const {controller:c,requests}=voice()
 await c.preview('d',{voice:'one'},'sample')
 try{
 const event={type:'realtime-audio-chunk',itemId:'call',sampleRate:24000,seq:0,pcmBase64:'AA==',done:true}
 c.receive('d',{callId:'other',event})
 assert.equal(c.state.phase,'reading')
 c.receive('d',{callId:'call',event})
 await new Promise(setImmediate)
 assert.equal(c.state.phase,'idle')
 assert.deepEqual(requests.map(x=>x.op),['preview-voice'])
 }finally{await c.end()}
})
test('switching accounts on the same page clears full access and the former default',()=>{
 const app={catalogOwnerScope:'first'}
 const p=page('pages/NewSessionPage',['syncCatalogOwner'],{AppServices:{instance:app}})
 Object.assign(p,{catalogOwner:'first',pickedPermission:'bypassPermissions',permissionSetting:'bypassPermissions',retireCatalogs(){}})
 p.syncCatalogOwner()
 assert.equal(p.pickedPermission,'bypassPermissions')
 app.catalogOwnerScope='second'
 p.syncCatalogOwner()
 assert.deepEqual([p.pickedPermission,p.permissionSetting],['',''])
})
test('authorization has an independent suspend grant bounded by system time and released on every exit',()=>{
 for(const action of ['close','foreground','expiry','system']){
 let timer,expire,delay,released=0
 const cancelled=[]
 const backgroundTaskManager={requestSuspendDelay(_,f){expire=f;return {requestId:7,actualDelayTime:4800}},cancelSuspendDelay(id){cancelled.push(id)}}
 const {AuthorizationWindow}=build(read('core/plugin-view/AuthorizationWindow'),'AuthorizationWindow',{backgroundTaskManager,backgroundSendBudget:n=>Math.min(n,25000),Date:{now:()=>100},setTimeout:(fn,ms)=>{timer=fn;delay=ms;return 1},clearTimeout(){}})
 const w=new AuthorizationWindow(()=>released++)
 const close=w.begin(90000)
 assert.equal(w.background(8000),8000)
 assert.equal(delay,4800)
 if(action==='close')close()
 if(action==='expiry')timer()
 if(action==='system')expire()
 if(action==='foreground')w.foreground()
 assert.deepEqual(cancelled,[7])
 assert.equal(released,0)
 }
})
test('voice ids are typed in a settings card and card messages have inset',()=>{
 assert.match(read('components/VoiceSettingsGroup'),/SettingsCustomRow\(\) \{\s*TextInput\(/)
 assert.match(read('components/VoiceSettingsGroup'),/SettingsTextRow\(\{[^\n]*v171_voice_defaultNone/)
 assert.match(read('components/plugin-market/PluginDetailView'),/SettingsCustomRow\(\) \{\s*Column\([^\n]*\) \{\s*this\.note\(this\.copy\('v171_reconnect_'/)
})
for(const transition of ['relay','restore'])test('same account reloads default permission on '+transition,async()=>{
 const {startingPermission}=build(read('core/settings/NewTaskPermission'),'startingPermission')
 const app={catalogOwnerScope:'a:1',auth:{cacheAccountId:'a'}}
 let reads=0
 const p=page('pages/NewSessionPage',['syncCatalogOwner','loadRuntimeDefaults'],{
  AppServices:{instance:app},RelayRoute:{instance:{cacheScope:x=>x}},runtimeDefaultsScope:(a,d)=>a+d,
  startingPermission,readNewPermission:async()=>{reads++;return 'auto'}})
 Object.assign(p,{catalogOwner:'a:1',runtimeCatalogScope:'apc',runtimeLoadGeneration:1,
  permissionSetting:'auto',permissionMode:'bypassPermissions',pickedPermission:'',retireCatalogs(){},resetRuntimeDefaults(){},
  canCreateOnDevice:()=>false,runtimeRequestIsCurrent:()=>true,hasPluginTarget:()=>false,
  capabilityLease:{begin(){},retain(){return true}},providerLease:{clear(){}},runtimeChoices:{read:()=>({})}})
 if(transition==='restore'){
  app.catalogOwnerScope='pending'
  p.syncCatalogOwner()
 }
 app.catalogOwnerScope='a:2'
 p.syncCatalogOwner()
 await p.loadRuntimeDefaults('pc','codex')
 assert.deepEqual([reads,p.permissionSetting,p.permissionMode],[1,'auto','auto'])
})
