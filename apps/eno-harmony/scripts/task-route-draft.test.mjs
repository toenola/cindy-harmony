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
    composerDrafts:{read:async()=>text?{text}:null,save(){}},composerAttachmentDrafts:{read:async()=>({images:text?['new']:[],files:[]})}}
  const tray=()=>({items:['old'],hasDeferredFiles:()=>false,hasUploading(){return this.items.includes('uploading')},swapTray(v){this.items=v},restoreReady(v){this.items.push(...v)}})
  const p=page(task,['reloadRouteDraft','canReloadRouteDraft','closeDraftSync','updateDraftSync','setComposerDocument'],{
    AppServices:{instance:app},emptyComposerDocument:()=>({text:''}),composerDocumentProjectedText:d=>d.text,validDraftKey:()=>true,DraftComposerPorts:class{}})
  Object.assign(p,{sessionId:'s',deviceId:'pc',paneAccountEpoch:3,detailMounted:true,paneActive:true,incomingDraftRestored:true,
    incomingDelivery:null,editingQueueClientId:'',editingMessageClientId:'',attachmentDraftOwner:'me',currentAttachmentDraftOwner:()=> 'me',
    imageQueue:tray(),fileQueue:tray(),attachmentDraftHydrated:true,composerDraftGeneration:1,composerInputRevision:1,
    isCurrentPageLifecycle:()=>true,isCreationBlockingRemoteOps:()=>false,voiceRun:{inspectDraft(){}},noteComposerDictation(){},
    input:'old',syncedDraft:{close(){}}})
  await p.reloadRouteDraft()
  assert.equal(p.input,text)
  assert.deepEqual(p.imageQueue.items,text?['new']:[])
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
 const p=page(task,['taskHeaderLeading'],{$r:x=>x})
 Object.assign(p,{routePage:true,taskIconButton:(_g,_t,_e,f)=>{back=f},isEmbedded:()=>true})
 p.taskHeaderLeading()
 assert.equal(typeof back,'function')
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
