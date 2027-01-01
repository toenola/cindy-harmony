import test from 'node:test'
import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import {stripTypeScriptTypes} from 'node:module'
const read=name=>readFileSync(new URL('../entry/src/main/ets/'+name+'.ets',import.meta.url),'utf8')
const task=read('pages/TaskPage')
function page(src,names,scope={}){
  const body=names.map(n=>src.match(new RegExp('  (?:private )?(?:async )?'+n+'\\([\\s\\S]*?\\n  }'))?.[0]).join('\n')
  return Function(...Object.keys(scope),stripTypeScriptTypes('class Page {'+body+'}')+';return new Page()')(...Object.values(scope))
}
for(const text of ['', 'unsent'])test('return restores only the latest local draft and rebinds typing after '+(text?'editing':'sending'),async()=>{
  let binding,posted=[]
  const app={auth:{sessionEpoch:3},composerDraftOwner:'me',isSharedTaskPeer:()=>false,composerDraftConnection:()=>true,
    composerDraftSync:{owns:b=>binding===b,bind:()=>binding={owner:'me',close(){},updateConnection(){},committedText:v=>posted.push(v)}},
    composerDrafts:{read:async()=>text?{text}:null,save(){}},composerAttachmentDrafts:{read:async()=>({images:text?[{url:'new'}]:[],files:[]})}}
  const tray=()=>({readyImages(){return this.items.filter(x=>x.ref).map(x=>x.ref)},readyFiles(){return this.readyImages()},removeSent(ids){this.items=this.items.filter(x=>!ids.includes(x.localId))},get images(){return this.items},get files(){return this.items},items:[{status:'ready',localId:'old',ref:{url:'old',path:'old'}}],swapTray(v){this.items=v},restoreReady(v){for(const ref of v)if(!this.items.some(x=>x.ref?.url===ref.url))this.items.push({status:"ready",ref})}})
  const p=page(task,['reloadRouteDraft','readyDraftAddresses','canReloadRouteDraft','closeDraftSync','updateDraftSync','setComposerDocument'],{
    AppServices:{instance:app},emptyComposerDocument:()=>({text:''}),composerDocumentProjectedText:d=>d.text,validDraftKey:()=>true,DraftComposerPorts:class{}})
  Object.assign(p,{sessionId:'s',deviceId:'pc',paneAccountEpoch:3,detailMounted:true,paneActive:true,incomingDraftRestored:true,
    incomingDelivery:null,editingQueueClientId:'',editingMessageClientId:'',attachmentDraftOwner:'me',currentAttachmentDraftOwner:()=> 'me',
    imageQueue:tray(),fileQueue:tray(),attachmentDraftHydrated:true,composerDraftGeneration:1,composerInputRevision:1,
    isCurrentPageLifecycle:()=>true,isCreationBlockingRemoteOps:()=>false,voiceRun:{inspectDraft(){}},noteComposerDictation(){},
    input:'old',syncedDraft:{close(){}}})
  await p.reloadRouteDraft()
  assert.equal(p.input,text)
  assert.deepEqual(p.imageQueue.items.map(x=>x.ref.url),text?['new']:[])
  assert.deepEqual(p.fileQueue.items,[])
  p.setComposerDocument({text:'next'})
  assert.deepEqual(posted,['next'])
  p.imageQueue.items.push('uploading')
  await p.reloadRouteDraft()
  assert.equal(p.input,'next')
  assert.equal(p.imageQueue.items.at(-1),'uploading')
  p.syncedDraft=null
  app.composerDrafts.read=async()=>({text:'next'})
  await p.reloadRouteDraft()
  assert.equal(p.imageQueue.items.at(-1),'uploading')
  assert.equal(p.input,'next')
})
test('wide route with its own right pane keeps the back action and exits on archive or deletion',()=>{
 let back
 const order=[]
 const p=page(task,['taskHeaderLeading'],{$r:x=>x})
 Object.assign(p,{routePage:true,taskIconButton:(_g,_t,_e,f)=>{back=f;order.push('back')},isEmbedded:()=>true,
   taskCreationSourceShown:()=>true,taskCreationSourceLink:()=>order.push('source')})
 p.taskHeaderLeading()
 assert.equal(typeof back,'function')
 assert.deepEqual(order,['back','source'])
 assert.equal(task.match(/this.routePage \|\| !this.isEmbedded\(\)/g)?.length,3)
})
test('the newly exposed route owns manual keyboard avoidance before the covering page releases',()=>{
 const source=read('components/common/ManualKeyboardAvoidance').replace(/^import .*$/gm,'').replace('export class','class')
 const Avoid=Function('KeyboardAvoidMode',stripTypeScriptTypes(source)+';return ManualKeyboardAvoidance')({NONE:0,OFFSET:1})
 const modes=[],context={setKeyboardAvoidMode:v=>modes.push(v)},top=new Avoid()
 top.hold(context)
 const shown=page(task.split('struct TaskPage {').at(-1),['onPageShow'])
 Object.assign(shown,{keyboardAvoidance:new Avoid(),getUIContext:()=>context})
 shown.onPageShow()
 top.release(context)
 assert.deepEqual(modes,[0,0])
})
test('opening the workspace waits for the active dictation insert',()=>{
 const p=page(task,['finishWorkspaceVoice'],{VoicePhase:{Listening:1}})
 const steps=[]
 Object.assign(p,{voiceRun:{active:()=>true,stop:()=>steps.push('stop')},voicePhase:1})
 assert.equal(p.finishWorkspaceVoice(()=>steps.push('open')),true)
 assert.deepEqual(steps,['stop'])
 p.afterVoiceInsert()
 assert.deepEqual(steps,['stop','open'])
})
for(const mode of ['switch','sent','mixed','ready'])test('route attachment reconciliation '+mode,async()=>{
 const queue=name=>Function('BackgroundUpload','parseAttachmentOssRef',stripTypeScriptTypes(
   read('core/attachments/'+name).replace(/^import [\s\S]*?;$/gm,'').replace(/^export \{.*$/gm,'').replace(/^export /gm,''),{mode:'transform'})+';return new '+name+'()')({cancel(){}},()=>null)
 const imageQueue=queue('ComposerImageQueue'),fileQueue=queue('ComposerFileQueue')
 const row=(status,address)=>({status,localId:address||status,ref:address?{url:address,path:address,sha256:'',id:''}:null})
 let released=0
 imageQueue.managedFiles.set('annotated',()=>released++)
 const cloud={...row('ready','https://example.org/a'),uri:'annotated'},remote=row('ready','cindy-peer-attach://direct')
 const keep=mode==='ready'?[remote,row('failed')]:[remote,row('failed'),row('local')]
 const pending=mode==='ready'?[]:[row('uploading')]
 imageQueue.images=mode==='mixed'?[cloud]:[...keep,cloud]
 fileQueue.files=mode==='mixed'?pending:[...keep,cloud,...pending]
 const refs=['switch','ready'].includes(mode)?[cloud.ref]:[]
 const app={auth:{sessionEpoch:3},composerDrafts:{read:async()=>null},composerAttachmentDrafts:{read:async()=>({images:refs,files:refs})}}
 const p=page(task,['reloadRouteDraft','readyDraftAddresses','canReloadRouteDraft'],{AppServices:{instance:app},emptyComposerDocument:()=>({})})
 Object.assign(p,{imageQueue,fileQueue,paneAccountEpoch:3,detailMounted:true,paneActive:true,incomingDraftRestored:true,
   incomingDelivery:null,composerDraftGeneration:1,closeDraftSync(){},updateDraftSync(){},setComposerDocument(){},
   isCurrentPageLifecycle:()=>true,isCreationBlockingRemoteOps:()=>false,currentAttachmentDraftOwner:()=>undefined})
 await p.reloadRouteDraft()
 const expected=mode==='mixed'?[]:mode==='sent'?keep:[...keep,cloud]
 assert.deepEqual(imageQueue.images,expected)
 assert.deepEqual(fileQueue.files,[...expected,...pending])
 expected.forEach((original,i)=>assert.equal(imageQueue.images[i],original))
 assert.equal(released,expected.includes(cloud)?0:1)
})
test('new dictation cannot resume a previous disabled voice navigation',()=>{
 const p=page(task,['startComposerVoice'])
 Object.assign(p,{voiceRun:{active:()=>true},afterVoiceInsert:()=>{}})
 p.startComposerVoice()
 assert.equal(p.afterVoiceInsert,undefined)
})
for(const kind of ['images','files'])for(const timing of ['progress','before','during'])test('covered '+kind+' '+timing,async()=>{
 const field=kind==='images'?'url':'path'
 const ready={status:'ready',localId:'A',ref:{[field]:'cindy-oss-attach://m/A'}}
 const next={status:'uploading',localId:'B',ref:null}
 const released=[]
 const rows=key=>({[key]:key===kind?[ready,next]:[],readyImages(){return this.images.filter(x=>x.ref).map(x=>x.ref)},readyFiles(){return this.files.filter(x=>x.ref).map(x=>x.ref)},
   swapTray(v){this[key]=v},removeSent(ids){released.push(...ids);this[key]=this[key].filter(x=>!ids.includes(x.localId))},restoreReady(){}})
 const store={images:[],files:[]}
 const app={auth:{sessionEpoch:3},composerDrafts:{read:async()=>null},composerAttachmentDrafts:{
   save:async(_o,_d,_s,draft,append)=>{for(const k of ['images','files'])store[k]=append?[...store[k],...draft[k]]:draft[k]},
   read:async()=>{if(timing==='during')finish();return {images:[],files:[]}}}}
 const p=page(task,['reloadRouteDraft','canReloadRouteDraft','persistComposerAttachments','coverRouteDraft','readyDraftAddresses'],{AppServices:{instance:app},emptyComposerDocument:()=>({}),ComposerAttachmentDraft:class{}})
 Object.assign(p,{coveredAdded:new Set(),imageQueue:rows('images'),fileQueue:rows('files'),paneAccountEpoch:3,detailMounted:true,paneActive:true,incomingDraftRestored:true,
   editingQueueClientId:'',editingMessageClientId:'',attachmentDraftHydrated:true,incomingDelivery:null,composerDraftGeneration:1,closeDraftSync(){},updateDraftSync(){},setComposerDocument(){},
   isCurrentPageLifecycle:()=>true,isCreationBlockingRemoteOps:()=>false,currentAttachmentDraftOwner:()=>undefined})
 function finish(){next.status='ready';next.ref={[field]:'cindy-oss-attach://m/B'};p.persistComposerAttachments()}
 p.coverRouteDraft?.()
 if(timing==='before'){finish();assert.deepEqual(store[kind],[next.ref]);store[kind]=[]}
 if(timing==='progress'){p.persistComposerAttachments();assert.deepEqual(store[kind],[])}
 await p.reloadRouteDraft()
 assert.deepEqual(released,['A'])
 if(timing!=='progress')assert.deepEqual(store[kind],[next.ref])
 assert.deepEqual((kind==='images'?p.imageQueue:p.fileQueue)[kind],[next])
})

for(const action of ['delete','finishEdit','saveEdit'])test('attachment draft reconciles image and file after '+action,async()=>{
 const writes=[]
 const q=(kind,field)=>({[kind]:[],readyImages(){return this.images.map(i=>i.ref)},readyFiles(){return this.files.map(i=>i.ref)},
  cancelPicking(){},removeSent(ids){this[kind]=this[kind].filter(i=>!ids.includes(i.localId))},swapTray(rows){this[kind]=rows},
  restoreReady(rows){for(const ref of rows)if(!this[kind].some(i=>i.ref[field]===ref[field]))this[kind].push({ref})}})
 const imageQueue=q('images','url'),fileQueue=q('files','path')
 const a={status:'ready',localId:'a',ref:{url:'image',path:'file'}}
 const app={auth:{sessionEpoch:3},inputQueue:{setEditLock:async()=>{}},composerDrafts:{read:async()=>null,latest:()=>null},
  composerAttachmentDrafts:{read:async()=>{
   if(action==='delete'){imageQueue.removeSent(['a']);fileQueue.removeSent(['a']);return {images:[a.ref],files:[a.ref]}}
   return {images:[],files:[]}
  },save:async(o,d,s,tray)=>writes.push(tray)}}
 const p=page(task,['reloadRouteDraft','readyDraftAddresses','canReloadRouteDraft','persistComposerAttachments','cancelQueueEdit','saveQueueEdit'],{serializeComposerDocument:()=>({text:'new'}),
  AppServices:{instance:app},emptyComposerDocument:()=>({}),ComposerAttachmentDraft:class{}})
 Object.assign(p,{deviceId:'d',sessionId:'s',imageQueue,fileQueue,paneAccountEpoch:3,detailMounted:true,paneActive:true,incomingDraftRestored:true,
   incomingDelivery:null,composerDraftGeneration:1,attachmentDraftHydrated:true,editingMessageClientId:'',editingQueueClientId:'',
   closeDraftSync(){},updateDraftSync(){},setComposerDocument(){},isCurrentPageLifecycle:()=>true,isCreationBlockingRemoteOps:()=>false,currentAttachmentDraftOwner:()=>undefined})
 if(action==='delete'){imageQueue.images=[a];fileQueue.files=[a];await p.reloadRouteDraft()}
 else{
  Object.assign(p,{consumeIncomingShare(){},editingQueueClientId:'q',stashedQueueEditImages:[a],stashedQueueEditFiles:[a],borrowedQueueEditIds:new Set(),
    queueEditLockReady:Promise.resolve(),queueEditWrite:Promise.resolve()})
  if(action==='saveEdit'){
   app.inputQueue.updateDocument=async()=>{}
   imageQueue.allSettled=fileQueue.allSettled=()=>true
   Object.assign(p,{queueActionBlocked:()=>false,collapseComposerAfterSend(){}})
   p.saveQueueEdit()
   await new Promise(resolve=>setImmediate(resolve))
  }else p.cancelQueueEdit()
  await p.queueEditUnlock
 }
 assert.deepEqual(imageQueue.images,[])
 assert.deepEqual(fileQueue.files,[])
 if(action==='delete')assert.deepEqual(writes.map(w=>[w.images,w.files]),[[[],[]]])
})
