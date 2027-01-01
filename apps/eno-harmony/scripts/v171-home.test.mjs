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
const methods=(file,names)=>names.map(name=>read(file).match(new RegExp('  (?:private )?(?:async )?'+name+'\\([\\s\\S]*?\\n  }'))?.[0]).join('\n')
const page=(file,names,scope={})=>new (build('class Page {'+methods(file,names)+'}','Page',scope).Page)()
test('avatar preview binds the approval to the successfully loaded request',()=>{
 const raw={toolName:'cindy.group.avatar',requestId:'one',input:{preview:'data:image/jpeg;base64,YQ=='}}
 const e=view.permissionEvidence(raw,false,k=>k)
 assert.equal(e.code,'')
 assert.equal(e.avatar,raw.input.preview)
 const card=page('components/PermissionRequestCard',['allowReady'])
 Object.assign(card,{requestId:'one',evidence:e,toolName:raw.toolName})
 assert.equal(card.allowReady(),false)
 card.loadedAvatar='one'
 assert.equal(card.allowReady(),true)
 card.requestId='two'
 assert.equal(card.allowReady(),false)
 assert.equal(view.permissionEvidence({...raw,input:{preview:'https://example.org'}},false,k=>k).avatar,'')
 const {buildPermissionDecision}=build(read('core/interactions/InteractionPresentation'),'buildPermissionDecision',view)
 assert.deepEqual(buildPermissionDecision(raw,'allow-once').updatedInput,{groupAvatarPreview:'one'})
 assert.equal(buildPermissionDecision(raw,'deny').updatedInput,undefined)
})
test('child activity does not replace companion preview',()=>{
 const p=page('pages/TaskListPage',['teammateRunning'])
 Object.assign(p,{teammateStatus:()=> 'running',teammateOwnStatus:()=> 'time'})
 assert.equal(p.teammateRunning({}),false)
})
test('hiding group sessions affects the current filter only, including errors and waiting',()=>{
 const {homeMatches}=build(read('pages/HomeTaskProjection'),'homeMatches')
 const row={session:{companionRole:'group',imChannel:'',source:'bot'}}
 for(const status of ['waiting','error','time']){
  assert.equal(homeMatches(row,['hide:group'],0,'',status),false)
  assert.equal(homeMatches(row,[],0,'',status),true)
  assert.equal(homeMatches(row,['hide:group'],0,'',status,true),true)
 }
})
test('manual schedule start and reversal refresh an unselected list and failed deletion leaves its row',async()=>{
 const calls=[], timers=[]
 const p=page('components/AutomationsPanel',['onScheduleEvent','history','selected'],{AppServices:{instance:{appInForeground:true,invokeOwnedModule:async()=>{throw Error()}}},readStr:(r,k)=>r[k]??'',recordOrEmpty:v=>v,setTimeout:f=>timers.push(f),safeErrorMessage:()=>'',uiToast:(_,v)=>calls.push(v)})
 Object.assign(p,{events:new Map(),eventTimers:new Map(),alive:true,copy:k=>k,getUIContext:()=>null,online:()=>true,store:{computers:[{id:'d'}],runs:[{id:'run'}],loadComputer:id=>calls.push(id)}})
 for(const event of [{type:'fired',lastFiredAt:1},{type:'deferred',revertedFire:{firedAt:1}}]){
  p.onScheduleEvent('d',{...event,scheduleId:'s'})
  assert.equal(timers.length,1)
  timers.shift()()
 }
 assert.deepEqual(calls,['d','d'])
 Object.assign(p.store,{selectedDevice:'d',selectedId:'s'})
 await p.history('delete-run','run')
 assert.equal(calls.length,3)
 assert.equal(p.store.runs[0].id,'run')
})
test('cached snapshot recovers missing reactions and keeps fresher deltas',async()=>{
 const {ChatHistory}=build(read('core/chat/ChatHistory'),'ChatHistory')
 const fresh=[{emoji:'x',count:5,me:false}]
 const rows=[{id:'a'},{id:'b'},{id:'c',reactions:fresh}]
 const state={snapshot:{messages:rows.map(r=>({...r})),reactions:[{message_id:'a',emoji:'👍',count:3,me:true},{message_id:'b',emoji:'a',count:0}]},messages:rows,stale:[]}
 const h=new ChatHistory('o',{}, {read:async()=>state},()=>true,()=> 'id')
 const result=await h.restore('r')
 assert.deepEqual(result.messages.map(r=>r.reactions),[[{emoji:'👍',count:3,me:true}],[],fresh])
})
test('avatar unread count is capped independently of mentions',()=>{
 const p=page('components/companions/HomeGroupBadge',['count'])
 for(const [unread,text] of [[1,'1'],[15,'15'],[100,'99+']]){
  p.unread=unread
  assert.equal(p.count(),text)
 }
})
test('import warning distinguishes an unchecked folder from a missing one',()=>{
 const p=page('components/SessionImportPanel',['folderWarning'],{$r:k=>k})
 assert.equal(p.folderWarning({directoryUnconfirmed:true}),'app.string.v171_folderUnconfirmed')
 assert.equal(p.folderWarning({missingDir:true,directoryUnconfirmed:true}),'app.string.vh_missing')
})
test('standalone channels exclude platforms with connections and other bots',()=>{
 const rows=['Slack','slack','telegram','other'].map((companionChannel,i)=>({id:String(i),status:'active',companionRole:'channel',companionChannel,companionId:i===3?'other':'bot'}))
 const p=page('components/companions/CompanionChannelTasks',['standalone'],{StandaloneChannel:class{sessions=[]},AppServices:{instance:{tasks:{getSessions:()=>rows}}},sessionListActivityAt:()=>''})
 Object.assign(p,{botId:'bot',deviceId:'pc',rows:[{channel:'telegram'}]})
 assert.deepEqual(p.standalone().map(r=>[r.channel,r.sessions.map(s=>s.id)]),[['slack',['0','1']]])
})
test('a missing device clears only after an authoritative directory or a scope change',()=>{
 const p=page('pages/TaskListPage',['reconcileDeviceSelection'],{RelayRoute:{instance:{cacheScope:a=>a}},AppServices:{instance:{auth:{cacheAccountId:'a'},tasks:{removedDevices:new Set()}}}})
 let saves=0
 Object.assign(p,{selectedDeviceId:'d',selectionOwner:'a',persistPreferences:()=>saves++})
 p.reconcileDeviceSelection(undefined)
 p.reconcileDeviceSelection(new Set(['d']))
 assert.equal(p.selectedDeviceId,'d')
 p.reconcileDeviceSelection(new Set())
 assert.equal(p.selectedDeviceId,'')
 assert.equal(saves,1)
 p.selectedDeviceId='d'
 p.selectionOwner='other'
 p.reconcileDeviceSelection(new Set(['d']))
 assert.equal(p.selectedDeviceId,'')
})
test('preview holds an expanded command beside the three most recent steps until closed',()=>{
 const {workPreviewRows}=build(read('core/messages/WorkGroupPresentation'),'workPreviewRows',{projectToolUseActions:()=>[{actionIndex:0,label:'cmd',explorationKind:'other'}]})
 const tools=Array.from({length:6},(_,seq)=>({seq,toolUseId:'id'+seq,toolName:'Bash',hasResult:true}))
 const group={children:[{type:'tool_group',key:'g',tools}],isStreaming:true}
 const ids=keep=>workPreviewRows(group,3,'',row=>keep&&row.tool.seq===1).map(row=>row.tool.seq)
 assert.deepEqual(ids(true),[1,3,4,5])
 assert.deepEqual(ids(false),[3,4,5])
})
test('a refreshed work group animates only new preview steps and honors reduced motion',()=>{
 let reduced=false
 const p=page('pages/TaskPage',['previewTransition'],{accessibility:{isAnimationReduceEnabledSync:()=>reduced},TransitionEffect:{IDENTITY:0},uiRevealTransition:()=>1})
 p.previewKeys=new Map()
 const show=keys=>keys.map(key=>p.previewTransition('g',key,keys))
 assert.deepEqual(show(['a','b','c']),[1,1,1])
 assert.deepEqual(show(['b','c','d']),[0,0,1])
 reduced=true
 assert.deepEqual(show(['c','d','e']),[0,0,0])
})
test('ask body consumes all remaining sheet space after switching questions or shrinking for keyboard',()=>{
 const p=page('pages/TaskPage',['askUserBodyHeight','askUserPanelHeight','askCardChrome','askSwitcherExtent'])
 Object.assign(p,{askSheetHeight:420,askSheetInset:12,askCardInset:16,askCardGap:12,askHeadingHeight:20,askFooterHeights:new Map([['q',52]]),askBodyHeights:new Map([['q',40]]),pendingInteractions:[{}]})
 assert.equal(p.askUserBodyHeight({requestId:'q'}),268)
 p.askSheetHeight=270
 p.pendingInteractions.push({})
 p.askSwitcherHeight=44
 assert.equal(p.askUserBodyHeight({requestId:'q'}),74)
 p.askSheetHeight=130
 assert.equal(p.askUserBodyHeight({requestId:'q'}),1)
})
test('the newest home tap owns navigation and clears on arrival, timeout, cancellation and failure',()=>{
 const frames=[],timers=[],opened=[]
 const ctx={postFrameCallback:f=>frames.push(f)}
 const {HomeOpening}=build(read('pages/HomeOpening'),'HomeOpening',{FrameCallback:class{},setTimeout:(fn,delay)=>{assert.equal(delay,2000);return timers.push(fn)},clearTimeout(){},TouchType:{Down:0,Cancel:3}})
 let active=''
 const state=new HomeOpening(k=>active=k)
 state.touch('a',0)
 assert.equal(active,'a')
 for(const k of ['a','b'])state.open(ctx,k,()=>opened.push(k))
 frames.shift().onFrame(1)
 frames.shift().onFrame(2)
 assert.deepEqual(opened,['b'])
 assert.equal(active,'b')
 frames.shift().onFrame(3)
 assert.equal(active,'')
 state.touch('c',0)
 timers.at(-1)()
 assert.equal(active,'')
 state.touch('d',0)
 state.touch('d',3)
 assert.equal(active,'')
 state.open(ctx,'e',()=>{throw Error('failed')})
 assert.throws(()=>frames.shift().onFrame(4))
 assert.equal(active,'')
})
test('task title, drawer companion and settings text respect the reading size',()=>{
 const {readingFont}=build(read('core/settings/ReadingAppearance'),'readingFont')
 for(const file of ['pages/TaskListPage','components/companions/DrawerCompanionRow','components/common/UiList','pages/SettingsPage']){
  const expr=read(file).match(/\.fontSize\(([^\n]*?UI_FONT_LIST_TITLE(?:, this.readingSize\))?)\)/)[1]
  const font=Function('readingFont','UI_FONT_LIST_TITLE','return '+expr)
  assert.equal(font.call({readingSize:4},readingFont,'18fp'),'22.5fp')
 }
})
const rosterScope={recordOrEmpty:v=>v||{},readObj:(v,k)=>v[k]||{},readStr:(v,k)=>v[k]||'',readNum:(v,k,d)=>v[k]??d,RemoteSession:class{}}
test('companion keeps main read marker separate from topic count and latest preview',()=>{
 const {parseTeammateRoster}=build(read('core/tasks/TeammateRoster'),'parseTeammateRoster',rosterScope)
 const [r]=parseTeammateRoster({items:[{ref:{id:'b',collectionId:'teammates',kind:'bot'},links:[{rel:'conversation',target:{kind:'session',sessionId:'s'}}],display:{topicUnreadCount:2,topicTimestamp:40,topicPreview:'answer',lastReadAt:10,lastReplyAt:20}}]},'d')
 assert.deepEqual([r.unreadCount(),r.preview,r.timestamp,r.readAt],[3,'answer',40,10])
})
test('topic index loads metadata once, pinned then unread, and patches just that session',async()=>{
 const {TeammateRoster}=build(read('core/tasks/TeammateRoster'),'TeammateRoster',rosterScope)
 const r=new TeammateRoster({},async()=>{})
 const ids=['a','b','c'],calls=[]
 r.call=async(d,ch,args)=>{
  calls.push([ch,args])
  if(ch.endsWith('bots:get'))return {dmThreadsSupported:true,canonicalSessionId:'s',sessions:ids.map(id=>({id,role:'thread',status:'active',threadRoot:{rootSessionId:'s',rootClientId:id},unreadCount:id==='b'?1:0}))}
  if(ch.endsWith('get-many'))return ids.map(id=>({id,source:'bot',status:'active',title:id,pinnedAt:id==='c'?'2026-01-01':''}))
  return {id:'c',title:'changed'}
 }
 const rows=await r.topicIndex('d','bot','s')
 assert.deepEqual(rows.map(t=>t.title),['c','b','a'])
 await r.patchTopic('d','c',{title:'changed'})
 assert.deepEqual(calls.slice(1),[['local-db:sessions:get-many',[ids]],['local-db:sessions:patch-meta',['c',{title:'changed'}]]])
})
test('reading a topic uses only its own thread receipt and retains a failed read for replay',async()=>{
 const {TeammateRoster}=build(read('core/tasks/TeammateRoster'),'TeammateRoster',rosterScope)
 const pending=[]
 const r=new TeammateRoster({},async()=>{},{update:async(...args)=>pending.push(args)},()=> 'account')
 r.enterTopic('d',{sessionId:'s',botId:'b'})
 r.invoke=async()=>{throw Error('offline')}
 await r.readTopic('d','s',123)
 assert.deepEqual(pending.at(-1)[4].input,{at:123,threadSessionId:'s'})
 assert.equal(pending.at(-1)[0],'account')
})
const group=await import('../entry/src/main/ets/core/chat/groupCards.js')
const pid='c'+'2'.repeat(24)
test('a shared organization plugin does not expose its name, mismatched detail or a deleted message',()=>{
 const card=group.buildBotGroupPluginCard(pid,'organization','secret')
 assert.equal(JSON.stringify(card).includes('secret'),false)
 assert.equal(group.readBotGroupPluginCard({content:[card],deleted:true}),undefined)
 assert.equal(group.visiblePlugin({scope:'public',id:pid},pid,'organization'),false)
 assert.equal(group.visiblePlugin({scope:'organization',id:pid+'a'},pid,'organization'),false)
 assert.equal(group.visiblePlugin({scope:'organization',id:pid},pid,'organization'),true)
 assert.equal(group.groupPluginPresentation('hello\n'+card.fallback,card,[]).caption,'hello')
})
test('legacy plugin shares respect code fences and only use the configured origin',()=>{
 const base='https://share.cindy.app',url=base+'/s/'+'b'.repeat(32)
 assert.deepEqual(group.groupPluginUrls(url,base),[url])
 assert.deepEqual(group.groupPluginUrls('`'+url+'`\n'+url.replace('cindy','unknown'),base),[])
})
test('hosted group persists plugin-only sends under their original client id',async()=>{
 const r=page('core/chat/ChatResourceStore',['sendDraft','groupData'])
 let stored
 Object.assign(r,{resource:{blocks:[{primitive:'bot-group-chat',data:{supportsPluginCards:true}}]},pending:[],enqueuing:new Set(),adapter:{deviceId:'a'},persist:async()=>{stored=structuredClone(r.pending[0])},notify(){},deliver:async()=>{}})
 const card={type:'card',namespace:'cindy.plugin',schemaRevision:1,data:{pluginId:pid,scope:'public'},fallback:'[plugin]'}
 await r.sendDraft('',[],'original',[],null,'',card)
 assert.deepEqual(stored.input.pluginCard,card)
 assert.equal(stored.input.clientId,'original')
})
test('source width reserves the central title and status within measured header sides',()=>{
 const p=page('pages/TaskPage',['sourceLinkWidth'],{UI_TOUCH_TARGET_MIN:44,UI_SPACE_INLINE:8,UI_SPACE_TIGHT:4,UI_FONT_TITLE_S:'16fp',FontWeight:{Bold:1}})
 Object.assign(p,{sessionTitle:()=>'title',detailTaskTags:[],getUIContext:()=>({px2vp:n=>n,getMeasureUtils:()=>({measureTextSize:()=>({width:p.titleWidth})})})})
 const {TaskHeaderTitleSpace}=build(read('pages/TaskSplitLayout'),'TaskHeaderTitleSpace')
 for(const w of [320,360,390,480,768,1220]){
  p.taskBarWidth=w;p.narrowTaskHeader=w<360
  p.titleWidth=w
  assert.equal(p.sourceLinkWidth(),44)
  p.titleWidth=120
  const size=p.sourceLinkWidth()
  assert.equal(size,w<=390?44:w*0.3)
  const area=new TaskHeaderTitleSpace(w,size+48,92,12)
  for(const title of [Math.min(50,area.width()),area.width()]){
   assert.ok(area.titleX(title)>=size+60-0.01)
   assert.ok(area.titleX(title)+title<=w-104+0.01)
   if(area.statusWidth(title,4,36))assert.ok(area.statusX(title,4)+area.statusWidth(title,4,36)<=w-104+0.01)
  }
 }
})
test('independent task expand icon opens the selected task on its own device',()=>{
 const f=read('pages/TaskPage')
 assert.match(methods('pages/TaskPage',['panelHeaderLeading']),/sys.symbol.arrow_up_left_and_arrow_down_right/)
 const p=page('pages/TaskPage',['openWorkspaceTask','workspaceTarget'])
 let route
 Object.assign(p,{aux:{content:'workspace'},partnerSelection:()=>[{sessionId:'other',deviceId:'remote'}],getUIContext:()=>({getRouter:()=>({pushUrl:async value=>{route=value}})})})
 p.openWorkspaceTask()
 assert.deepEqual(route.params,{sessionId:'other',deviceId:'remote',nestedTask:true})
})
test('main conversation exposes pinned topics directly and includes their unread totals',()=>{
 const p=page('pages/TaskPage',['pinnedTopics','topicUnreadTotal'])
 p.topics=[{sessionId:'a',pinnedAt:'2026-01-01',unreadCount:2},{sessionId:'b',unreadCount:1}]
 p.topicTabs=[{sessionId:'a'},{sessionId:'b'}]
 assert.deepEqual(p.pinnedTopics(),[{sessionId:'a'}])
 assert.equal(p.topicUnreadTotal(),3)
})
test('main unread count and topic counts are summed without counting a read main message',()=>{
 const {parseTeammateRoster}=build(read('core/tasks/TeammateRoster'),'parseTeammateRoster',rosterScope)
 const [r]=parseTeammateRoster({items:[{ref:{id:'b',collectionId:'teammates',kind:'bot'},links:[{rel:'conversation',target:{kind:'session',sessionId:'s'}}],display:{unreadCount:10,topicUnreadCount:2,lastReadAt:10,lastReplyAt:20}}]},'d')
 assert.equal(r.unreadCount(),12)
 r.readAt=20
 assert.equal(r.unreadCount(),2)
})
test('plugin market retries a topic share with the same outbox operation',async()=>{
 const attempts=[],pending=[]
 const store={pending,sharePlugin:async(room,body)=>{pending.push({body});attempts.push([room,body.operationId,body.threadRootId])},retry:async(id)=>{attempts.push(id);pending.pop()}}
 let closed=false
 const s=page('components/chat/ChatPluginSheet',['share'],{AppServices:{instance:{cloudChat:{store},auth:{sessionEpoch:4}}},util:{generateRandomUUID:()=> 'first'},buildBotGroupPluginCard:group.buildBotGroupPluginCard,harmonyV12String:()=> 'plugin',getContext:()=>({})})
 Object.assign(s,{epoch:4,room:{id:'group'},target:{name:'plugin',pluginId:pid,scope:'public'},selected:{id:'topic'},close(){closed=true}})
 await s.share()
 assert.equal(closed,false)
 await s.share()
 assert.equal(closed,true)
 assert.deepEqual(attempts,[['group','first','topic'],'first'])
})
test('concurrent plugin previews share the same account request but separate public and enterprise',async()=>{
 const calls=[]
 const load=async body=>{calls.push(JSON.parse(body).targets.map(t=>t.pluginId));throw Error('offline')}
 await Promise.all([pid,pid,'c'+'3'.repeat(24)].map(id=>group.batchGroupPlugin(1,'public',id,load)).concat(group.batchGroupPlugin(1,'organization',pid,load)))
 assert.deepEqual(calls,[[pid,'c'+'3'.repeat(24)],[pid]])
})
test('all pushed routes and the underlying home use the same page motion',()=>{
 for(const id of ['TaskPage','TaskListPage','DevicePage','SettingsPage','GiftCardPage','PluginPage','TerminalPage','DesktopPage','LoginPage','OnboardingPage','NewSessionPage','ProviderShareInvitationPage']){
  assert.match(methods('pages/'+id,['pageTransition']),/stackPageTransition\(/,id)
 }
})
test('page push and pop move only the top page and honor RTL, replacement and reduced motion',()=>{
 let reduced=false,rtl=false
 const events=[]
 const capture=kind=>o=>({opacity:x=>events.push([kind,o.type,o.duration,x]),slide:x=>events.push([kind,o.type,o.duration,x])})
 const {stackPageTransition}=build(read('components/common/StackPageTransition').replaceAll('@Builder',''),'stackPageTransition',{accessibility:{isAnimationReduceEnabledSync:()=>reduced},i18n:{isRTL:()=>rtl,System:{getSystemLocale:()=>''}},SlideEffect:{Right:'right',Left:'left'},RouteType:{Push:'push',Pop:'pop'},UI_MOTION_LAYOUT_MS:200,SURFACE_REDUCED_MOTION_MS:80,UI_CURVE_MOVE:0,PageTransitionEnter:capture('enter'),PageTransitionExit:capture('exit')})
 for(const direction of ['right','left',0]){
  events.length=0
  stackPageTransition(true)
  assert.deepEqual(events,[['enter','push',reduced?80:200,direction],['exit','pop',reduced?80:200,direction],['exit','push',reduced?80:200,1],['enter','pop',reduced?80:200,1]])
  if(rtl)reduced=true
  rtl=true
 }
 events.length=0
 stackPageTransition(false)
 assert.equal(events.some(e=>e[0]==='enter'&&e[1]==='push'),false)
})
test('page entry only slides for pushed settings, task, login and replay, not replacement or cold start',()=>{
 for(const id of ['SettingsPage','NewSessionPage','TaskPage','LoginPage','OnboardingPage']){
  const pushed=id==='LoginPage'?{addingAccount:true}:id==='OnboardingPage'?{replay:true}:{}
  let route=pushed
  const effects=[]
  const p=page('pages/'+id,['pageTransition','coldSplashHandoff','routeFlag'],{router:{getParams:()=>route},stackPageTransition:yes=>effects.push(yes),PageTransitionEnter:()=>({opacity(){}}),RouteType:{Push:1}})
  p.pageTransition()
  route={replacing:true,coldSplash:true}
  p.pageTransition()
  assert.deepEqual(effects,[true,false],id)
 }
})
test('home group filter recognises a named origin without an id and ignores whitespace',()=>{
 const {parseSession}=build(read('core/tasks/TaskModels'),'parseSession',{...home,readFastEnabled:()=>false,readFastTier:()=>'',pluginHistory:()=>null})
 const {homeMatches}=build(read('pages/HomeTaskProjection'),'homeMatches')
 const visible=raw=>homeMatches({session:parseSession(raw)},['hide:group'],0,'','time')
 assert.equal(visible({createdBySession:{groupName:'group'}}),false)
 assert.equal(visible({createdBySession:{groupId:'  '}}),true)
 assert.equal(visible({source:'bot',companion:{role:'group'}}),false)
 assert.equal(visible({source:'user',companion:{role:'group'}}),true)
})
test('panel title measures the text within the remaining width before clipping',()=>{
 const title=methods('pages/TaskPage',['panelConversationTitle'])
 assert.match(title,/Text\(this.panelTitle\(\)\).layoutWeight\(1\)/)
 assert.match(title,/maxLines\(1\).textOverflow\(\{ overflow: TextOverflow.Ellipsis/)
})
test('hosted assistant links include descendants on the correct computer without hiding partners',()=>{
 const {groupAssistantKeys}=build(read('pages/HomeTaskProjection'),'groupAssistantKeys')
 const entry=(id,parent)=>({key:'d:'+id,deviceId:'d',session:{id,createdBySession:{sessionId:parent}}})
 const rows=[entry('root'),entry('child','root'),entry('other','missing'),entry('partner','root')]
 const keys=groupAssistantKeys(rows,[{id:'g',deviceId:'local',assistantSessions:['d::root']}],new Set(['d:partner']))
 assert.deepEqual([...keys],['d:root','d:child'])
})
test('a guest selection from a stacked management page reveals home through every task layer',()=>{
 const routes=['pages/TaskListPage','pages/TaskPage','pages/TaskPage']
 const p=page('pages/TaskPage',['sharedTaskOpened'],{router:{getState:()=>({name:'TaskPage'}),back:({url})=>routes.splice(routes.indexOf(url)+1)}})
 Object.assign(p,{sessionId:'before',deviceId:'pc',sharedManagementOpen:true})
 p.sharedTaskOpened('pc','after')
 assert.deepEqual(routes,['pages/TaskListPage'])
 assert.equal(p.sharedManagementOpen,false)
 assert.match(read('components/HomeModulePanel'),/this.onGuestOpened\?\.\(access.target.peer, access.target.sessionId\)/)
})
for(const state of ['sent','unknown','never'])test('plugin share keeps its id across disk failure '+state,async()=>{
 const pending=[],attempts=[]
 let sequence=0,closed=false
 const store={pending,sharePlugin:async(room,body,queued)=>{
   attempts.push(body.operationId)
   if(attempts.length>1)return
   if(state!=='never'){queued?.();if(state==='unknown')pending.push({body})}
   throw Error('disk')
 },retry:async id=>{attempts.push(id);pending.pop()}}
 const s=page('components/chat/ChatPluginSheet',['share','backToGroups'],{AppServices:{instance:{cloudChat:{store},auth:{sessionEpoch:4}}},util:{generateRandomUUID:()=>String(++sequence)},buildBotGroupPluginCard:group.buildBotGroupPluginCard,harmonyV12String:()=> 'plugin',getContext:()=>({})})
 Object.assign(s,{epoch:4,room:{id:'group'},target:{name:'plugin',pluginId:pid,scope:'public'},close(){closed=true}})
 await s.share()
 assert.equal(s.operation,'1')
 s.backToGroups()
 assert.equal(s.room.id,'group')
 if(!closed)await s.share()
 assert.equal(closed,true)
 assert.deepEqual(attempts,state==='sent'?['1']:['1','1'])
})
test('plugin picker back clears the topic and restores group selection',()=>{
 const p=page('components/chat/ChatPluginSheet',['backToGroups'])
 Object.assign(p,{room:{id:'g'},selected:{id:'t'},roots:[1],cursor:'more',request:3})
 p.backToGroups()
 assert.equal(p.room,undefined)
 assert.equal(p.selected,undefined)
 assert.equal(p.cursor,'')
})
for(const legacy of [true,false])test('33 topics retain unread rows with metadata support '+!legacy,async()=>{
 const {TeammateRoster}=build(read('core/tasks/TeammateRoster'),'TeammateRoster',rosterScope)
 const r=new TeammateRoster({},async()=>{})
 const calls=[]
 r.call=async(d,ch,[ids])=>{
  if(ch.endsWith('bots:get'))return {dmThreadsSupported:true,canonicalSessionId:'s',sessions:Array.from({length:33},(_,i)=>({id:String(i),role:'thread',status:'active',threadRoot:{rootSessionId:'s',rootClientId:'r'},unreadCount:2}))}
  calls.push(ids.length)
  if(legacy||ids.length>32)throw Error('unsupported')
  return ids.map(id=>({id,source:'bot',status:'active',title:'title'}))
 }
 const result=await r.topicIndex('d','bot','s')
 assert.equal(result.length,33)
 assert.deepEqual(calls,legacy?[32]:[32,1])
 assert.ok(result.every(t=>t.unreadCount===2&&t.title===(legacy?undefined:'title')))
 assert.match(methods('pages/TaskPage',['sessionChoices']),/currentTopic\(\)\?\.title !== undefined/)
})
test('group assistants are excluded from partner none',()=>{
 const {homeMatches}=build(read('pages/HomeTaskProjection'),'homeMatches')
 assert.equal(homeMatches({session:{}},['partner:none'],0,'','time',false,true),false)
})
test('full page retains pending row while in-place selection clears it',()=>{
 const {HomeOpening}=build(read('pages/HomeOpening'),'HomeOpening',{FrameCallback:class{},setTimeout:()=>1,clearTimeout(){},TouchType:{Down:0}})
 const frames=[],ctx={postFrameCallback:f=>frames.push(f)}
 let key=''
 const opening=new HomeOpening(k=>key=k)
 opening.open(ctx,'id',()=>{})
 frames.shift().onFrame()
 opening.cover?.()
 frames.shift().onFrame()
 assert.equal(key,'id')
 opening.clear()
 assert.equal(key,'')
})
test('drawer numbers use tint, avatar numbers use glass, digits stay inside the badge',()=>{
 const src=read('components/companions/HomeGroupBadge')
 assert.match(src,/DRAWER_GLASS_LEVEL/)
 assert.match(src,/maxFontScale\(1\)/)
 assert.match(read('components/companions/CompanionStrip'),/frosted: true/)
})
test('tool refresh keeps preview keys until leaving',()=>{
 assert.doesNotMatch(read('pages/TaskPage'),/if \(!streaming\) this.previewKeys.clear/)
})
test('previous release device selection waits for the current directory',()=>{
 const app={auth:{cacheAccountId:'me'},tasks:{removedDevices:new Set()}}
 const p=page('pages/TaskListPage',['reconcileDeviceSelection'],{RelayRoute:{instance:{cacheScope:v=>v}},AppServices:{instance:app}})
 Object.assign(p,{selectionOwner:'me',selectedDeviceId:'',legacyDeviceId:'old',persistPreferences(){}})
 p.reconcileDeviceSelection()
 assert.equal(p.selectedDeviceId,'')
 p.reconcileDeviceSelection(new Set(['old']))
 assert.equal(p.selectedDeviceId,'old')
 p.legacyDeviceId='other'; p.selectedDeviceId=''
 p.reconcileDeviceSelection(new Set(['old']))
 assert.equal(p.selectedDeviceId,'')
 assert.equal(p.legacyDeviceId,'')
})
for(const unknown of [true,false])test('plugin send through the outbox rejects its final disk write, unknown '+unknown,async()=>{
 const store=page('core/chat/ChatStore',['sharePlugin','enqueueChat','deliver','retry','retryPending','persist'],{
  chatSendActivity:{track:p=>p},ChatHttpError:class extends Error{},chatError:e=>e.message})
 let saved=0,closed=false
 const ids=[]
 Object.assign(store,{owner:'a',me:{},enqueuing:new Set(),pending:[],sends:new Set(),lastSent:new Map(),writeTail:Promise.resolve(),
  api:{snapshot:async()=>({room:{kind:'group'}}),send:async(_,b)=>{ids.push(b.operationId);if(unknown&&ids.length===1)throw Error('network');return {id:'ok'}}},
  storage:{async write(){if(++saved===2)throw Error('disk')}},notify(){},current:()=>true,assertSend(){},bucket:()=>''})
 const s=page('components/chat/ChatPluginSheet',['share'],{AppServices:{instance:{cloudChat:{store},auth:{sessionEpoch:4}}},util:{generateRandomUUID:()=>crypto.randomUUID()},buildBotGroupPluginCard:group.buildBotGroupPluginCard,harmonyV12String:()=> 'plugin',getContext:()=>({})})
 Object.assign(s,{epoch:4,room:{id:'group'},target:{name:'plugin',pluginId:pid,scope:'public'},close(){closed=true}})
 await s.share()
 assert.equal(closed,!unknown)
 if(unknown){assert.equal(store.pending[0].state,'unknown');await s.share()}
 assert.equal(closed,true)
 assert.deepEqual(ids,unknown?[s.operation,s.operation]:[s.operation])
})

test('standalone task fills the gesture strip and only avoids keyboard overlap within its viewport',()=>{
 const task=page('pages/TaskPage',['routeKeyboardInset','handleAreaChange'])
 Object.assign(task,{refreshSafeWindowMetrics(){},openSplitLayoutIfNeeded(){},windowHeight:890,keyboardHeight:310})
 for(const [height,expected] of [[820,280],[850,310],[500,0]]){
  task.handleAreaChange({}, {width:940,height,globalPosition:{y:40}})
  assert.equal(task.routeKeyboardInset(),expected)
 }
 task.keyboardHeight=0
 assert.equal(task.routeKeyboardInset(),0)
 const route=read('pages/TaskPage').split('struct TaskPage {')[1].split('struct PanelBody')[0]
 assert.match(route,/task_detail_surface[\s\S]*expandSafeArea[\s\S]*SafeAreaEdge.BOTTOM[\s\S]*OrcaTaskDetail\(\{/)
 assert.match(route,/paneComposerBottomInset: 0, paneKeyboardInset: this.routeKeyboardInset\(\)/)
})
test('missing session metadata loads once on link open, refreshing the title and controls',async()=>{
 let live=false,row,calls=0
 const app={client:{connectionIdentity:()=>"link"},hasDeviceLink:()=>live,isSharedTaskPeer:()=>false,tasks:{completedSessionLoad:()=>0,loadSession:async(d,s)=>{calls++;return row={id:s,title:'伙伴'}}}}
 const p=page('pages/TaskPage',['loadMissingSession'],{AppServices:{instance:app}})
 Object.assign(p,{session:()=>row,paneActive:true,sessionSyncStarted:true,sessionId:'s',deviceId:'d',pageLifecycleGeneration:1,
   isCurrentPageLifecycle:()=>true,syncSessionTitle(){this.title=row.title},syncComposerContextState(){},loadComposerCapabilities(){this.ready=true}})
 await p.loadMissingSession()
 assert.equal(calls,0)
 live=true
 await Promise.all([p.loadMissingSession(),p.loadMissingSession()])
 assert.deepEqual([calls,p.title,p.ready],[1,'伙伴',true])
 await p.loadMissingSession()
 assert.equal(calls,1)
})
for(const mode of ['failed','race','shared'])test('missing task metadata and composer after '+mode,async()=>{
 let revision=0,calls=0,controls=0,row
 const app={client:{connectionIdentity:()=>'link'},hasDeviceLink:()=>true,isSharedTaskPeer:()=>mode==='shared',
 tasks:{completedSessionLoad:()=>revision,loadSession:async()=>{if(++calls===1){if(mode==='race')revision++;return}return row={title:'ok'}}}}
 const p=page('pages/TaskPage',['loadMissingSession','retryMissingSession'],{AppServices:{instance:app}})
 Object.assign(p,{session:()=>row,paneActive:true,sessionSyncStarted:true,sessionId:'s',deviceId:'d',pageLifecycleGeneration:1,
 isCurrentPageLifecycle:()=>true,syncSessionTitle(){},syncComposerContextState(){},loadComposerCapabilities(){controls++}})
 await p.loadMissingSession()
 if(mode==='failed'){
  assert.equal(p.metadataReadScope,'')
  assert.equal(controls,1)
  revision++
  p.retryMissingSession()
 }
 await new Promise(setImmediate)
 assert.deepEqual([calls,controls],mode==='shared'?[0,1]:[2,2])
})
test('list revision invalidates the first detail and a completed list permits one new read',async()=>{
 const tasks=page('core/tasks/TaskStore',['completedSessionLoad','loadSessionsOnce','loadSession'],{
  DlInvokeOptions:class{},DlChannels:{SESSIONS_GET:'get',SESSIONS_LIST:'list'},invokePhysicalPeerId:x=>x,
  TASK_PAGE_LIMIT:32,unwrapInvokeResult:x=>x,parseSession:x=>x,sortSessionsByUpdatedAt:()=>0})
 let resolveFirst,row,reads=0,controls=0
 const client={connectionIdentity:()=>1,invoke:async(_,opts)=>{
  if(opts.channel==='list')return []
  if(++reads===1)return new Promise(resolve=>resolveFirst=resolve)
  return {id:'s',title:'new'}
 }}
 const app={client,tasks,isSharedTaskPeer:()=>false,hasDeviceLink:()=>true}
 const p=page('pages/TaskPage',['loadMissingSession','retryMissingSession'],{AppServices:{instance:app}})
 Object.assign(p,{session:()=>row,paneActive:true,sessionSyncStarted:true,sessionId:'s',deviceId:'d',pageLifecycleGeneration:1,
 isCurrentPageLifecycle:()=>true,syncSessionTitle(){},syncComposerContextState(){},loadComposerCapabilities(){controls++}})
 Object.assign(tasks,{client,accountOwner:()=>1,devices:new Map(),sessionLoadRevisions:new Map(),completedLoads:new Map(),
 titleReadRevisions:new Map(),pendingTitles:new Map(),sessionsByDevice:new Map(),earlierPages:new Map(),loadedDevices:new Set(),
 pendingActivityByDevice:new Map(),parseSessionList:x=>x,applyPendingActivity(){},syncOrcaLeads(){},refreshActiveSessions(){},
 notify:()=>p.retryMissingSession(),upsertSession:(_,s)=>row=s})
 const first=p.loadMissingSession()
 assert.equal(await tasks.loadSessionsOnce('d'),true)
 resolveFirst({id:'s',title:'stale'})
 await first
 await new Promise(setImmediate)
 tasks.notify()
 assert.deepEqual([reads,controls,row?.title],[2,2,'new'])
})

test('question sheet fits content up to the usable maximum and reveals focused other input after resize',()=>{
 const {paneSheetRestExtent:height}=build(read('components/common/PaneSheetExtent'),'paneSheetRestExtent')
 assert.equal(height(900,0,310,false,true),310)
 assert.equal(height(900,0,710,false,true),710)
 assert.equal(height(900,0,1050,false,true),828)
 assert.equal(height(450,450,710,false,true),450)
 assert.equal(height(900,0,310,false),450)
 const source=read('pages/TaskPage')
 assert.match(source,/fitContent: true,[^}]*minimizedAskId/)
 assert.match(source,/ask_other_placeholder[\s\S]{0,300}onFocus\([\s\S]{0,150}revealAskOther/)
 assert.match(source,/height\(this.askUserBodyHeight\(item\)\)[\s\S]{0,130}onAreaChange\([^\n]*revealAskOther/)
})

test('plugin sharing is a header action for public and organization details only',()=>{
 const panel=read('components/plugin-market/PluginMarketPanel')
 const header=panel.slice(panel.indexOf('SettingsHeader({'),panel.indexOf('Stack({ alignContent: Alignment.Top })',panel.indexOf('SettingsHeader({')))
 assert.match(header,/organization[\s\S]*public[\s\S]*UiIconButton[\s\S]*v12_share[\s\S]*bindContentCover/)
 assert.equal(panel.split('this.shareOpen = true').length,2)
})

test('question changes drop other-answer focus and restore the top without keyboard scrolling',()=>{
 const edges=[]
 const task=page('pages/TaskPage',['selectPendingInteraction','revealAskOther','resetAskScroll'],{Edge:{Top:'top',Bottom:'bottom'}})
 Object.assign(task,{askOtherFocused:true,activeInteractionRequestId:'before',paneKeyboardInset:0,
   askSheetHeight:350,askSheetScroller:{scrollEdge:edge=>edges.push(edge)},syncCallQuestion(){},clearArmedPermission(){}})
 task.revealAskOther()
 assert.deepEqual(edges,[])
 task.paneKeyboardInset=300
 task.revealAskOther()
 task.selectPendingInteraction('after')
 task.revealAskOther()
 assert.deepEqual(edges,['bottom','top'])
 assert.equal(task.askOtherFocused,false)
})

test('draft changes during a render are applied once after the synchronous store notification',async()=>{
 const item={kind:'ask_user_question',requestId:'q',sessionId:'s'}
 let draft={currentIndex:0},reads=0
 let notify
 const interactions={onChanged(fn){notify=fn},saveAskDraft(id,next){draft=next;notify()},getPending:()=>[item],readAskDraft(){reads++;return draft}}
 const task=page('pages/TaskPage',['saveAskDraft','scheduleInteractionSync','syncPendingInteractions','resetAskScroll'],{AppServices:{instance:{interactions}},sortPendingInteractions:v=>v,Edge:{Top:'top'}})
 const edges=[]
 Object.assign(task,{detailMounted:true,askDraftSnapshots:new Map([['q',draft]]),pendingInteractions:[item],activeInteractionRequestId:'q',voiceAskId:'',armedPermissionRequestId:'',askOtherFocused:true,askSheetHeight:350,askSheetScroller:{scrollEdge:v=>edges.push(v)},syncCallQuestion(){}})
 const src=read('pages/TaskPage')
 const start=src.indexOf('this.unsubs.push(AppServices.instance.interactions.onChanged(')
 task.unsubs=[]
 Function('AppServices',stripTypeScriptTypes(src.slice(start,src.indexOf('));',start)+3))).call(task,{instance:{interactions}})
 task.saveAskDraft(item,{currentIndex:1})
 notify()
 assert.equal(task.askDraftSnapshots.get('q').currentIndex,0)
 await Promise.resolve()
 assert.equal(task.askDraftSnapshots.get('q').currentIndex,1)
 assert.equal(reads,1)
 assert.deepEqual(edges,['top'])
})

test('child background reports do not mutate a rendering detail or land in another task',async()=>{
 const source=read('pages/TaskPage')
 const callback=source.slice(source.indexOf('      onBackgroundTasks: (lists:'),source.indexOf('      fullScreenInput: this.aux.content'))
 const detail=page('pages/TaskPage',['scheduleBackgroundTasks'])
 Object.assign(detail,{mounted:true,paneDeviceId:'pc',paneSessionId:'first',backgroundTasks:null})
 const child=Function(stripTypeScriptTypes('const child = {'+callback+'};')+'return child').call(detail)
 const running={running:[{}]}
 child.onBackgroundTasks(running)
 assert.equal(detail.backgroundTasks,null)
 await Promise.resolve()
 assert.equal(detail.backgroundTasks,running)
 child.onBackgroundTasks({running:[]})
 detail.paneSessionId='second'
 await Promise.resolve()
 assert.equal(detail.backgroundTasks,running)
})

test('resident panel reports and teardown wait until home rendering ends and ignore replaced pages',async()=>{
 const source=read('pages/TaskListPage')
 const part=(start,end)=>source.slice(source.indexOf(start),source.indexOf(end,source.indexOf(start)))
 const bindings=part('          registerBack: (handler:', '          // Keep the same snapshot')+
   part('          onAuxPaneChange: (open:', '          onStartupPositioned:')
 const home=page('pages/TaskListPage',['scheduleAuxPaneChange'])
 Object.assign(home,{pageActive:true,residentBackHandlers:new Map(),expandedAuxByPane:new Map(),updateKeyboardAvoidance(){}})
 const child=Function('pane',stripTypeScriptTypes('const child = {'+bindings+'};')+'return child').call(home,{key:'pane'})
 child.registerBack(()=>true)
 child.onAuxPaneChange(true,false)
 assert.equal(home.expandedAuxByPane.has('pane'),false)
 await Promise.resolve()
 assert.equal(home.expandedAuxByPane.get('pane'),false)
 child.onAuxPaneChange(true,true)
 child.registerBack(undefined)
 assert.equal(home.expandedAuxByPane.get('pane'),false)
 child.registerBack(()=>true)
 await Promise.resolve()
 assert.equal(home.expandedAuxByPane.get('pane'),false)
 child.registerBack(undefined)
 await Promise.resolve()
 assert.equal(home.expandedAuxByPane.has('pane'),false)
})

test('drawer keeps verified companion details and leaves the single metadata read to the opened page',async()=>{
 const {parseTeammateRoster}=build(read('core/tasks/TeammateRoster'),'parseTeammateRoster',rosterScope)
 const rows=parseTeammateRoster({items:['a','b'].map(id=>({ref:{id,collectionId:'teammates',kind:'bot'},
  links:[{rel:'conversation',target:{kind:'session',sessionId:id}}],display:{title:id}}))},'pc')
 const tasks=page('core/tasks/TaskStore',['seedTeammateSession','findSessionById','rememberBotSession'])
 const cached={...rows[1].session,agentKind:'codex',permissionMode:'bypassPermissions'}
 const opened=[],reads=[]
 Object.assign(tasks,{devices:new Map([['pc',{remoteControlEnabled:true}]]),sessionsByDevice:new Map(),
  botSessionDetails:new Map([['pc',new Map([['b',cached]])]]),notify(){},loadSession:async(_,id)=>reads.push(id)})
 const app={tasks,auth:{sessionEpoch:1},taskAccountTransition:{active:false},teammateRoster:{expectVisible(){}},openLink:async()=>{}}
 const p=page('pages/TaskListPage',['openTeammate'],{AppServices:{instance:app},hilog:{info(){}},homeTeammateTask:(_,s)=>s})
 Object.assign(p,{pageActive:true,visibleTeammateByKey:new Set(['a','b']),teammateKey:r=>r.id,entrySelected:()=>false,
  teammateAvatarOnline:()=>true,teammateDeviceOnline:()=>true,openSession:s=>opened.push(s),acknowledgeDone(){}})
 for(const row of rows)p.openTeammate(row)
 await new Promise(setImmediate)
 assert.deepEqual(opened,[rows[0].session,cached])
 assert.equal(!!opened[0].agentKind,false)
 assert.equal(!!opened[0].permissionMode,false)
 assert.deepEqual(reads,[])
})

test('a late companion detail cannot undo the permission confirmed while the read was pending',async()=>{
 const tasks=page('core/tasks/TaskStore',['loadSession','rememberBotSession','findSessionById','applyHomePatch','applySessionPatch'],{
  DlInvokeOptions:class{},DlChannels:{SESSIONS_GET:'get'},unwrapInvokeResult:x=>x,parseSession:x=>x,
  ...rosterScope,hilog:{debug(){}}})
 const old={id:'s',source:'bot',permissionMode:'ask',model:'old'}
 const pending=Promise.withResolvers()
 Object.assign(tasks,{client:{invoke:()=>pending.promise},accountOwner:()=>1,devices:new Map(),sessionLoadRevisions:new Map(),
  titleReadRevisions:new Map(),pendingTitles:new Map(),sessionsByDevice:new Map(),botSessionDetails:new Map(),
  getSessions:()=>[],mergeSession:(before,patch)=>({...before,...patch}),notify(){}})
 tasks.rememberBotSession('d',old)
 const read=tasks.loadSession('d','s','bot')
 const p=page('pages/TaskPage',['applyPermissionMode'],{AppServices:{instance:{tasks}}})
 Object.assign(p,{deviceId:'d',session:()=>tasks.findSessionById('s','d'),isCurrentPageLifecycle:()=>true,
  invokeContextRpc:async()=>{},closeContextSheet(){}})
 await p.applyPermissionMode({id:'bypassPermissions'})
 pending.resolve({...old,model:'new'})
 await read
 assert.equal(tasks.findSessionById('s','d').permissionMode,'bypassPermissions')
 assert.equal(tasks.findSessionById('s','d').model,'new')
})
