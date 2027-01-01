import test from 'node:test'
import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import {stripTypeScriptTypes} from 'node:module'
import * as view from '../entry/src/main/ets/core/messages/portable/taskPresentation.js'
import * as home from '../entry/src/main/ets/core/tasks/homeActions.js'
const read=name=>readFileSync(new URL('../entry/src/main/ets/'+name+'.ets',import.meta.url),'utf8')
function build(source,names,scope={}){
  return Function(...Object.keys(scope),stripTypeScriptTypes(source.replace(/^import [\s\S]*?from ['"][^'"]+['"];?$/gm,'').replace(/^export /gm,''),{mode:'transform'})+'\nreturn {'+names+'}')(...Object.values(scope))
}
test('permission evidence shows review reasoning unless automatic review was unavailable',()=>{
  const metadata={autoReviewReason:'review this'}
  const review=()=>view.permissionEvidence({metadata,toolName:'exec',input:{command:'ls'}},false,()=> 'reason {{reason}}')
  assert.equal(review().reason,'reason review this')
  metadata.autoReviewUnavailable=true
  assert.equal(review().reason,'')
})
test('only a current interrupted question counts as waiting on home',()=>{
  const row={status:'active',activeTurnStartedAt:100,interruptedTurnStartedAt:100,interruptedAwaitingAnswerAt:100}
  assert.equal(home.pendingSessionInterruptionKind(row),'awaiting-answer')
  assert.equal(home.pendingSessionInterruptionKind({...row,lastTurnEndedAt:100}),null)
  assert.equal(home.pendingSessionInterruptionKind({...row,activeTurnStartedAt:101}),null)
})
const msg=(id,role,agentMeta={},text=id)=>({key:id,type:'message',kind:role,body:text,message:{id,sessionId:'s',clientId:id,role,agentMeta,content:{text}}})
test('a turn summary follows the final reply and precedes the next turn, preserving file paths for opening',()=>{
  const summary=view.turnSummary({id:'change',sessionId:'s',anchorClientId:'a',fileCount:1,files:[{path:'src/main.ts'}],additions:3,deletions:1},'s')
  const result=view.projectTaskTurns([msg('a','user'),msg('r','assistant'),msg('b','user')],[summary],false,[],[])
  assert.deepEqual(result.map(i=>i.key),['a','r','turnchanges-change','b'])
  assert.deepEqual(result[2].summary.paths,['src/main.ts'])
  assert.equal(view.turnSummary({...summary,sessionId:'other'},'s'),null)
})
test('silent collaboration folds and reveals a focused reply, leaving regular turns visible',()=>{
  const items=[msg('a','user',{origin:{kind:'session'},turnSilenced:true}),msg('r','assistant'),msg('b','user')]
  const project=(open=[],focus=[])=>view.projectTaskTurns(items,[],true,open,focus)
  const folded=project()
  assert.deepEqual(folded.map(i=>i.type),['silent_turns','message'])
  assert.deepEqual(project(folded[0].turnIds).map(i=>i.key),[folded[0].key,'a','r','b'])
  assert.deepEqual(project([],['r']).map(i=>i.key),[folded[0].key,'a','r','b'])
  assert.deepEqual(view.projectTaskTurns(items,[],false,[],[]),items)
})
test('pending question with unloaded source resolves around its original anchor',async()=>{
  const anchor={persistId:'ask',requestId:'id',questions:[],hasUnloadedOlderHistory:true}
  const target=view.askSource([msg('later','assistant').message],anchor,true)
  assert.equal(target.resolveAroundAnchor,true)
  const result=await view.resolveMobileAskQuestionSourceTarget({sessionId:'s',anchorClientId:target.clientId,clearedAtMs:null,
    isCurrent:()=>true,around:async(_,id,opts)=>{assert.equal(id,'ask');assert.equal(opts.radius,20)
      return [msg('source','assistant').message,msg('ask','ask_user').message]}})
  assert.equal(result,'source')
})
test('opening overflowing steps holds the title, collapsing resumes only inside 24vp',()=>{
  assert.equal(view.disclosureFollows(true,300,800,750),false)
  assert.equal(view.disclosureFollows(true,0,600,750),true)
  assert.equal(view.disclosureFollows(false,23,800,750),true)
  assert.equal(view.disclosureFollows(false,24,800,750),false)
})

test('a collapsed automation opens the awaiting run, ignoring stale interruptions',()=>{
  const source=read('pages/TaskListPage')
  const methods=source.match(/  private (?:taskRightStatusKind|collapsedAutomationEntries)\([\s\S]*?\n  }/g)
  const {Page}=build('class Page {orcaQuestions(){return {pendingCounts:new Map()}}\n'+methods.join('\n')+'\n}','Page',
    {...home,AppServices:{instance:{tasks:{isSessionStarting:()=>false,getLiveActivity:()=>null},interactions:{getPending:()=>[]},messages:{isSessionRunning:()=>false}}},
      resolveTaskRightStatus:(_,__,count)=>count?'waiting':'time'})
  const row=at=>({deviceId:'host',session:{status:'active',id:String(at),activeTurnStartedAt:100,interruptedTurnStartedAt:100,interruptedAwaitingAnswerAt:at}})
  const page=new Page()
  const entries=[row(99),row(100)]
  assert.equal(page.taskRightStatusKind(entries[1]),'waiting')
  assert.deepEqual(page.collapsedAutomationEntries(entries),[entries[1]])
})

const {TaskTurns}=build(read('core/messages/TaskTurns'),'TaskTurns',{...view,RenderItem:class{},readStr:(row,key)=>row[key]})
test('a new host snapshot supersedes previous updates but not updates during this read',async()=>{
  const turns=new TaskTurns()
  const rows=[msg('a','user')]
  const file=n=>({sessionId:'s',id:'i',anchorClientId:'a',fileCount:1,files:[{path:'a'}],additions:n,deletions:0})
  const get=()=>turns.project(rows,false,false,'')[1]?.summary.additions
  turns.enter('host',0)
  assert.equal(turns.receive('s',{sessionId:'other',summary:file(2)}),false)
  await turns.load('s',async(channel,args)=>{
    assert.equal(channel,'git-review:remote-op')
    assert.deepEqual(args,[{op:'turn-list',payload:{sessionId:'s'}}])
    turns.receive('s',{sessionId:'s',summary:file(2)})
    return {ok:true,result:[file(1)]}
  },()=>{})
  assert.equal(get(),2)
  await turns.load('s',async()=>({ok:true,result:[file(3)]}),()=>{})
  assert.equal(get(),3)
  await turns.load('s',async()=>{turns.enter('other',0);return {ok:true,result:[file(4)]}},()=>{})
  assert.equal(get(),undefined)
})
test('step disclosure preserves the title and cancels stale scroll work after user movement',()=>{
  const methods=read('pages/TaskPage').match(/  private (?:holdDisclosure|disclosureId)\([\s\S]*?\n  }/g)
  const timers=[]
  const {Page}=build('class Page {\n'+methods.join('\n')+'\n}','Page',{...view,UI_MOTION_FAST:150,setTimeout:fn=>timers.push(fn)})
  let y=160
  const context={getComponentUtils:()=>({getRectangleById:()=>({size:{height:40},windowOffset:{y}})}),px2vp:px=>px/2}
  const page=Object.assign(new Page(),{getUIContext:()=>context,sendTail:{review(){}},followScrollGeneration:1,paneActive:true,
    readingPosition:{target:''},followingLatest:true,messageAreaHeight:500,bottomSentinelListIndex:()=>4,
    currentReadingScroller:()=>({scrollBy:(_,delta)=>{y-=delta*2}}),readingRect:()=>({y:680,height:10}),listScroller:{currentOffset:()=>({yOffset:100})}})
  page.holdDisclosure('row',true)
  y=60
  timers.splice(0).forEach(fn=>fn())
  assert.equal(y,160)
  assert.equal(page.followingLatest,false)
  page.holdDisclosure('row',false)
  y=80
  page.followScrollGeneration++
  timers.splice(0).forEach(fn=>fn())
  assert.equal(y,80)
})
test('unread silent turns arriving after the cached window open once and stay collapsed on manual close',()=>{
  const turns=new TaskTurns()
  turns.enter('host',100)
  const rows=[msg('before','user')]
  turns.project(rows,true,true,'')
  rows.push(msg('a','user',{origin:{kind:'session'},turnSilenced:true}),msg('r','assistant'),msg('b','user'))
  rows[2].message.createdAt=new Date(200).toISOString()
  const fold=()=>turns.project(rows,true,true,'').find(row=>row.type==='silent_turns')
  assert.equal(fold().open,true)
  turns.toggle(fold().turnIds,false)
  assert.equal(fold().open,false)
})
const quiet=()=>msg('q','user',{origin:{kind:'session'},turnSilenced:true})
test('a hidden scheduled trigger ends the preceding silent turn',()=>{
  const trigger=msg('schedule','user')
  trigger.message.isSyntheticTrigger=true
  assert.deepEqual(view.projectTaskTurns([quiet(),msg('r','assistant'),trigger,msg('real','assistant')],[],true,[],[]).map(row=>row.type),['silent_turns','message'])
})
for(const field of ['explicitDelivery','sourceGroup','modelMismatch','botAuthorization','hasOpenQuestion','errorReason','actionRequired','rawError','cardIds','turnEndCardIds','orcaDispatch','running','failed'])test('silent projection preserves '+field,()=>{
  const q=quiet(),r=msg('r','assistant')
  const items=[q,r]
  if(field==='hasOpenQuestion')q.hasOpenQuestion=true
  else if(field==='orcaDispatch')r.orcaDispatch=[{sessionId:'other',workerRef:false}]
  else if(field==='running'||field==='failed')items.splice(1,0,{key:'g',type:'work_group',children:[{type:'agent_task',update:{status:field}}]})
  else if(field.endsWith('Ids'))r[field]=['card']
  else if(['errorReason','actionRequired','rawError'].includes(field))r[field]='error'
  else r.message.agentMeta[field]={groupId:'g',selected:'a',actual:'b',snapshot:{kind:'plugin_setup'}}
  if(field==='explicitDelivery')r.message.agentMeta[field]=true
  assert.equal(view.projectTaskTurns(items,[],true,[],[])[0].type,'message')
})
test('completion keeps a visible turn open until leaving the task',()=>{
  const turns=new TaskTurns()
  const rows=[quiet(),msg('r','assistant')]
  turns.enter('session',-1)
  rows[1].message.isStreaming=true
  assert.equal(turns.project(rows,true,true,'')[0].type,'message')
  rows[1].message.isStreaming=false
  assert.equal(turns.project(rows,true,true,'')[0].type,'message')
  turns.enter('session',-1)
  assert.equal(turns.project(rows,true,true,'')[0].type,'silent_turns')
})

test('collapsed automation without waiting tasks has no row including the empty placeholder',()=>{
  const source=read('pages/TaskListPage')
  const methods=source.match(/  private collapsedAutomationEntries\([\s\S]*?\n  }/g)
  const {Page}=build('class Page {taskRightStatusKind(){return "time"}\n'+methods.join('\n')+'\n}','Page')
  assert.equal(new Page().collapsedAutomationEntries([{}]),undefined)
})
test('live interaction collapses restored questions until the user selects otherwise',()=>{
  const source=read('components/RestoredQuestionsBar')
  const methods=source.match(/  private (?:syncLive|toggleBar|changed|select)\([\s\S]*?\n  }/g)
  const {Bar}=build('class Bar {load(){}\n'+methods.join('\n')+'\n}','Bar')
  const bar=Object.assign(new Bar(),{live:true,ids:['a','b','c'],selected:'b',generation:1})
  bar.syncLive()
  assert.equal(bar.collapsed,true)
  bar.toggleBar()
  bar.syncLive()
  assert.equal(bar.collapsed,false)
  bar.changed()
  bar.ids=['a','c']
  bar.changed()
  assert.equal(bar.selected,'c')
})
for(const wake_kind of ['created','resumed'])test('task dispatch receipt '+wake_kind,()=>{
  const tool={toolName:'send_to_session',inputRaw:'{}',resultText:JSON.stringify({ok:true,target_session_id:'target',wake_kind})}
  const group={type:'work_group',key:'work',children:[{type:'tool_group',tools:[tool]}]}
  const result=view.projectTaskTurns([quiet(),group,msg('r','assistant')],[],true,[],[])
  if(wake_kind==='created')assert.equal(result[0].type,'message')
  else assert.deepEqual(result[0].taskIds,['target'])
})

test('table refusal warns without rejecting punctuation or spaces',()=>{
  const table={kind:'table',id:'a',props:{columns:[{key:'金额(元)'},{key:'完成率%'},{key:'my field'}]}}
  assert.equal(view.rejectedRichColumns(table),false)
  table.props.columns.push({key:'a.b'})
  assert.equal(view.rejectedRichColumns(table),true)
})
test('inline formula keeps source separate from readable text',()=>{
  const raw='\\displaystyle \\frac{1}{2}'
  assert.doesNotMatch(view.latexToUnicodeApproximation(raw),/displaystyle|frac/)
})
test('search keeps the card when the matching tool changes',()=>{
  const {reconcileMessageSearchIndex:pick}=build(read('core/messages/MessageSearch'),'reconcileMessageSearchIndex')
  const rows=[{sourceKey:'new',itemKey:'other'},{sourceKey:'changed',itemKey:'card'}]
  assert.equal(pick(rows,0,'gone','card'),1)
  assert.equal(pick(rows,1,'gone','gone'),0)
})
test('question index honors explicit media kind',()=>{
  const {indexedQuestion}=build(read('core/messages/QuestionNavigation'),'indexedQuestion',{recordOrEmpty:x=>x??{},readStr:(r,k)=>r[k]??''})
  const row={isOwn:true,id:'q',preview:'',sender:{},attachmentsOnly:2}
  assert.equal(indexedQuestion({...row,attachmentKind:'image'}).attachmentKind,'image')
  assert.equal(indexedQuestion({...row,isAnswer:true,attachmentKind:'file'}).attachmentKind,'file')
  assert.equal(indexedQuestion({...row,isAnswer:true}).attachmentKind,'image')
})
test('placeholder names cannot become collaboration targets',()=>{
  const {isUnknownDevicePlaceholder:unknown}=build(read('core/tasks/DeviceDisplayName'),'isUnknownDevicePlaceholder')
  assert.ok(unknown('Anderer Computer (2)')&&unknown('別のコンピューター'))
})
test('plugin publication checks email count separately and checks serialized byte size',()=>{
  const {publishAudience}=build(read('core/interactions/PluginPublish'),'publishAudience',view)
  const emails=Array.from({length:5000},(_,i)=>({group:'emails',id:i+'@x.org'}))
  assert.equal(publishAudience(false,emails)?.emails.length,5000)
  assert.equal(publishAudience(false,[...emails,{group:'emails',id:'x@y.org'}]),null)
  assert.equal(publishAudience(false,emails.slice(0,501).map(e=>({...e,group:'membershipIds'}))),null)
  assert.equal(publishAudience(false,emails.map(e=>({...e,id:'x'.repeat(108)+e.id}))),null)
})
test('plugin speeds preserve explicitly supported ultrafast only',()=>{
  const {pluginCreateOptions}=build(read('core/plugin-engines/PluginEngines'),'pluginCreateOptions',view)
  const engine={providerId:'acp-plugin:a:b',models:[{id:'m',speeds:['standard','ultrafast']}]}
  assert.equal(pluginCreateOptions({},engine,'m','','ultrafast').fastMode,'ultrafast')
  assert.equal(pluginCreateOptions({},engine,'m','',true).fastMode,false)
})
test('persistent and ultra describe different delegation behavior',()=>{
  const label=k=>k
  assert.match(view.effortDescription(label,'codex',['ultra','persistent'],'ultra'),/ultra/)
  assert.match(view.effortDescription(label,'codex',['ultra','persistent'],'persistent'),/persistent/)
  assert.equal(view.effortDescription(label,'codex',['high'],'high'),'')
})
test('work fold shows the newest four distinct command images',()=>{
  const images=[1,2,3,4,5,5].map(i=>({url:'xdt-image://'+i,source:'command',kind:'image'}))
  assert.deepEqual(view.foldImageUrls([], [{images}]),images.slice(1,5).map(i=>i.url))
  assert.deepEqual(view.foldImageUrls([{type:'tool_group',tools:[{resultText:JSON.stringify({cindy_process_media:images})}]}]),images.slice(1,5).map(i=>i.url))
})
test('card gallery groups consecutive images without repeating outside media',()=>{
  const blocks=Array.from({length:5},(_,i)=>({id:String(i),data:{url:'xdt-image://'+i}}))
  for(const length of [2,3,4,5]){
    const group=view.pluginImageGroups(blocks.slice(0,length),[])[0]
    assert.equal(group.columns,[2,4].includes(length)?2:3)
    assert.equal(group.urls.length,length)
  }
  assert.equal(view.pluginImageGroups(blocks,['xdt-image://0'])[0].urls.length,4)
})
test('quota default model selects the tightest window like mobile',()=>{
  const windows=[{label:'Claude · weekly',remainingPercent:50,models:['claude']},{label:'Gemini · weekly',remainingPercent:60,models:['gemini']}]
  assert.deepEqual(view.sessionPluginWindows(windows,'acp-plugin:agy:agy','default',''),[windows[0]])
})
test('worker report appearance survives reopening the store',async()=>{
  const values=new Map(),app=new Map()
  const store={get:(k,v)=>values.get(k)??v,put:(k,v)=>values.set(k,v),flush(){}}
  const {ReadingAppearance,WORKER_REPORTS_KEY}=build(read('core/settings/ReadingAppearance'),'ReadingAppearance,WORKER_REPORTS_KEY',{preferences:{getPreferences:()=>store},AppStorage:{setOrCreate:(k,v)=>app.set(k,v)}})
  const appearance=new ReadingAppearance()
  await appearance.init({})
  await appearance.setOneLineReports(true)
  app.clear()
  await new ReadingAppearance().init({})
  assert.equal(app.get(WORKER_REPORTS_KEY),true)
})
test('usage refresh on foreground requires the menu to still be open and the same account',()=>{
  const methods=read('pages/TaskPage').match(/  private resumeMenuUsage\([\s\S]*?\n  }/g)
  const {Page}=build('class Page {isTeammateConversation(){return false}'+methods.join('')+'}','Page',{AppServices:{instance:{auth:{sessionEpoch:1}}}})
  let calls=0
  const page=Object.assign(new Page(),{paneActive:true,paneAccountEpoch:1,loadAccountUsage(){calls++}})
  page.resumeMenuUsage()
  page.sessionActionOpen=true
  page.resumeMenuUsage()
  page.paneAccountEpoch=2
  page.resumeMenuUsage()
  assert.equal(calls,1)
})
test('cached unsilenced trigger does not keep the synchronized silent turn open',()=>{
  const turns=new TaskTurns()
  turns.enter('host',-1)
  const trigger=quiet()
  trigger.message.agentMeta.turnSilenced=false
  turns.project([trigger,msg('r','assistant')],true,true,'',false)
  assert.equal(turns.project([quiet(),msg('r','assistant')],true,true,'',true)[0].type,'silent_turns')
})
test('routed plugin favorites stay with their own provider and current device',()=>{
  const {pluginFavorites}=build(read('core/model-routing/ModelSourceRail'),'pluginFavorites')
  const engine={providerId:'acp-plugin:a:b@byok-A',deviceId:'',hostAccount:'a'}
  const rows=[{uid:'x',providerId:engine.providerId,modelId:'m',fast:'ultrafast'}]
  assert.deepEqual(pluginFavorites(engine,rows,'m'),rows)
  assert.deepEqual(pluginFavorites({...engine,deviceId:'peer'},rows,'m'),[])
  assert.deepEqual(pluginFavorites({...engine,providerId:'acp-plugin:a:b@byok-B'},rows,'m'),[])
})
test('ACP text estimates localize the missing usage and distinguish an absent cache receipt from zero',async()=>{
  const {contextDetails}=await import('../entry/src/main/ets/core/tasks/portable/details.js')
  const context=contextDetails({apiUsage:{cacheUsageUnavailable:true},textEstimate:{method:'text-heuristic',scope:'acp-host',items:[]}},k=>k)
  assert.match(context.detail,/v171_engineUsageUnavailable/)
  assert.ok(context.rows.some(r=>r.value==='v171_acpNote'))
  assert.ok(context.rows.some(r=>r.label==='Cache read'&&r.value==='—'))
})
test('the workspace header opens only the currently selected task, including on another computer',async()=>{
  const src=read('pages/TaskPage')
  const methods=['partnerSelection','workspaceTarget','openWorkspaceTask'].map(name=>src.match(new RegExp('  private '+name+'\\([\\s\\S]*?\\n  }'))?.[0]).join('\n')
  const {Page}=build('class Page {'+methods+'}','Page')
  const opened=[]
  const tabs=[{deviceId:'a',sessionId:'first'},{deviceId:'b',sessionId:'second'}]
  const page=Object.assign(new Page(),{aux:{content:'workspace'},partnerTabs:()=>tabs,getUIContext:()=>({getRouter:()=>({pushUrl:async x=>opened.push(x)})})})
  for(const target of tabs){
    page.workspaceKey=JSON.stringify([target.deviceId,target.sessionId])
    assert.deepEqual(page.workspaceTarget(),target)
    page.openWorkspaceTask()
    assert.deepEqual(opened.at(-1),{url:'pages/TaskPage',params:{...target,nestedTask:true}})
  }
  for(const content of ['workers','side','topics','folder']){
    page.aux.content=content
    assert.equal(page.workspaceTarget(),undefined)
  }
  tabs.length=0
  page.aux.content='workspace'
  assert.equal(page.workspaceTarget(),undefined)
})
test('image marking starts fully expanded while file previews retain their default height',()=>{
  const source=read('components/ConversationComposer')
  const methods=source.slice(source.indexOf('  private markingOverlay('),source.indexOf('  markingEditor()')).replace(/@Builder/g,'')
  const sheets=[]
  const {Composer}=build('class Composer {'+methods+'}','Composer',{UiWindowPaneSheet:props=>sheets.push(props)})
  const composer=new Composer()
  composer.markingOverlay({})
  composer.draftFileOverlay({})
  assert.equal(sheets[0].initiallyExpanded,true)
  assert.equal(sheets[1].initiallyExpanded??false,false)
})
test('nested tasks keep their route across folding and pop one layer while list entries still hand off',()=>{
  const src=read('pages/TaskPage').split('struct TaskPage {').at(-1)
  const methods=['aboutToAppear','openSplitLayoutIfNeeded','onBackPress'].map(name=>src.match(new RegExp('  (?:private )?'+name+'\\([\\s\\S]*?\\n  }'))?.[0]).join('\n')
  let params, handoffs=0
  const {Page}=build('class Page {'+methods+'}','Page',{router:{getParams:()=>params},recordOrEmpty:x=>x,readStr:(x,k)=>x[k]??'',isWideTaskLayout:w=>w>=600})
  const open=(sessionId,nestedTask,width)=>{
    params={deviceId:'pc',sessionId,nestedTask}
    const p=Object.assign(new Page(),{keyboardAvoidance:{hold(){}},getUIContext(){},observeKeyboardHeight(){},splitDetail:{},splitNavigationAttempt:0,
      safeWindowSize(){return {width:this.viewportWidth,height:800}},returnToSplitHome(){handoffs++},cancelSplitNavigation(){}})
    p.aboutToAppear()
    p.resize=w=>{p.viewportWidth=w;p.openSplitLayoutIfNeeded()}
    p.resize(width)
    return p
  }
  const parent={selected:'child',scroll:52,draft:'editing'}
  const stack=[parent,open('child',true,840),open('grandchild',true,840)]
  for(const route of stack.slice(1)){route.resize(360);route.resize(840)}
  assert.equal(handoffs,0)
  for(const session of ['grandchild','child']){
    assert.equal(stack.at(-1).routeSession,session)
    if(!stack.at(-1).onBackPress())stack.pop()
  }
  assert.deepEqual(stack,[{selected:'child',scroll:52,draft:'editing'}])
  const fromList=open('list',undefined,360)
  assert.equal(handoffs,0)
  fromList.resize(840)
  assert.equal(handoffs,1)
})
