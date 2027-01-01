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
