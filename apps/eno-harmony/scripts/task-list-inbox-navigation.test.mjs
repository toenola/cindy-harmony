import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { stripTypeScriptTypes } from 'node:module'
import test from 'node:test'
import * as homeActions from '../entry/src/main/ets/core/tasks/homeActions.js'

const source = readFileSync(new URL('../entry/src/main/ets/pages/TaskListPage.ets', import.meta.url), 'utf8')
const handlers = ['switchHomeMode', 'listPaneShown', 'setDrawer', 'onBackPress', 'activeListEntries', 'flatGroup',
  'projectFullyExpanded', 'visibleProjectEntries', 'dialogueEntries', 'helloVisible'].map(name => {
  const start = source.search(new RegExp('^  (?:private )?' + name + '\\(', 'm'))
  assert.notEqual(start, -1, name)
  return source.slice(start, source.indexOf('\n  }', start) + 4)
}).join('\n')
const Page = Function('uiAnimateState', 'taskListCategory', 'TaskProjectGroup', stripTypeScriptTypes(
  source.match(/const PROJECT_INLINE_LIMIT = \d+;/)[0] + 'class Page { opening={clear(){}};' + handlers + '}') + ';return Page')(
  (_, apply) => apply(), session => session.category, class {})

test('inbox and drawer preserve the current search and expanded groups while the detail stays selected', () => {
  const page = Object.assign(new Page(), {
    inboxMode: false, searchQuery: 'draft', expandedProjectKeys: ['home:dialogues'], moduleRequest: null,
    closeScopeMenu() {}, splitLayoutEnabled: () => true, selectedTaskKey: () => 'peer:session',
    configureInbox() {}, persistPreferences() {}, getUIContext() {}
  })
  page.setDrawer(true)
  page.switchHomeMode(true)
  assert.equal(page.inboxMode, true)
  page.setDrawer(false)
  page.setDrawer(true)
  page.switchHomeMode(false)
  assert.equal(page.inboxMode, false)
  assert.equal(page.searchQuery, 'draft')
  assert.deepEqual(page.expandedProjectKeys, ['home:dialogues'])
  assert.equal(page.modeSelectionKey, 'peer:session')
})

test('back dismisses a manually opened drawer, reopens from Hello, then yields to the system', () => {
  const page = Object.assign(new Page(), { draftHost: {}, moduleRequest: null, chatDetailRequest: null, selectedTaskKey: () => '', getUIContext() {} })
  assert.equal(page.helloVisible(), true)
  page.setDrawer(true)
  assert.deepEqual([page.onBackPress(), page.listPaneShown()], [true, false])
  assert.deepEqual([page.onBackPress(), page.listPaneShown()], [true, true])
  assert.equal(page.onBackPress(), false)
})

test('automation and dialogue precede projects and expand independently after three entries', () => {
  const lists = {}
  const rows = ['dialogues','automations'].flatMap(category => Array.from({length:4}, () => ({ session: {category} })))
  const page = Object.assign(new Page(), { homeLists: () => lists, regularEntries: () => rows, isTeammateConversation: () => false,
    expandedProjectKeys: [], showInbox: () => false, pinnedEntries: () => [],
    taskFolderProjection: () => ({ groups: [{ entries: ['project'] }], ungrouped: [] }) })
  assert.deepEqual(page.activeListEntries(), [...rows.slice(4), ...rows.slice(0,4), 'project'])
  const group = page.flatGroup('automations')
  const chats = page.flatGroup('dialogues')
  assert.equal(page.visibleProjectEntries(group, group.key).length, 3)
  page.expandedProjectKeys.push(group.key)
  assert.equal(page.visibleProjectEntries(group, group.key).length, 4)
  assert.equal(page.visibleProjectEntries(chats, chats.key).length, 3)
})

test('flat sections and expansion buttons receive one live Builder binding', () => {
  for (const name of ['flatSection', 'projectExpansionButton']) {
    const signature = new RegExp(String.raw`@Builder\s+${name}\(\$\$:\s*\w+\)`, 'u')
    assert.ok(signature.test(source), name + ' must take one $$ parameter')
    const call = new RegExp(String.raw`\bthis\.${name}\s*\(\s*(.*)`, 'gu')
    const args = [...source.matchAll(call)].map(match => match[1])
    assert.equal(args.length, 2, name)
    for (const argument of args) assert.match(argument, /^\{[^{}]*\}\)/u, name)
  }
})

test('drawer caps narrow widths, reserves both system edges and yields to horizontal content', () => {
  const common = name => readFileSync(new URL('../entry/src/main/ets/components/common/' + name + '.ets', import.meta.url), 'utf8')
  const tokens = common('UiSurfaceTokens').match(/^export const DRAWER_(?:EDGE|WIDTH|NARROW_WINDOW|NARROW_RATIO|FLING|MAX_WIDTH|SCRIM_MIN|RAIL_INSIDE|RAIL_OUTSIDE) = .*$/gm).join('\n')
  let right = false
  const {drawerWidth, drawerSettlesOpen, DrawerGesture} = Function('HitTestMode','TouchType','GestureControl','GestureJudgeResult','AppStorage','DRAWER_RIGHT_KEY', stripTypeScriptTypes(
    (tokens + '\n' + common('TaskDrawer')).replace(/^import .*$/gm, '').replace(/^export /gm, '')) +
    ';return {drawerWidth,drawerSettlesOpen,DrawerGesture}')({Default:0},{Down:1, Up:2, Cancel:3},{GestureType:{PAN_GESTURE:'pan'}},{CONTINUE:'keep',REJECT:'yield'}, {get: () => right}, 'cindyDrawerRight')
  const down={type:1,touches:[{id:7}],changedTouches:[{id:7}]}
  const pane = common('UiPaneSheet').split('  private pane()')[1];
  const touchCallback = pane.match(/\.onTouch\((.*)\)\n    \.onDisAppear/)[1];
  const touchPane = Function('DrawerGesture', 'return ' + stripTypeScriptTypes(touchCallback))(DrawerGesture);
  DrawerGesture.begin(down)
  touchPane(down)
  assert.equal(DrawerGesture.accepts(160,820),false)
  touchPane({...down,type:2})
  assert.equal(DrawerGesture.accepts(160,820),true)
  DrawerGesture.begin(down)
  touchPane(down)
  assert.equal(DrawerGesture.accepts(160,820),false)
  DrawerGesture.begin({...down,touches:[{id:12}],changedTouches:[{id:12}]})
  assert.equal(DrawerGesture.accepts(160,820),true)
  const judge=(offsetX,atStart,type='pan',builtIn=true,atEnd=false)=>DrawerGesture.imageStripGesture({offsetX},{
    isBuiltIn:()=>builtIn,getType:()=>type,getEventTargetInfo:()=>({isBegin:()=>atStart,isEnd:()=>atEnd})})
  assert.equal(judge(42,true),'yield')
  assert.equal(judge(42,false),'keep')
  assert.equal(judge(-42,true),'keep')
  assert.equal(judge(0,true),'keep')
  assert.equal(judge(42,true,'longPress'),'keep')
  assert.equal(judge(42,true,'tap',false),'keep')
  right = true
  assert.equal(judge(-42,false,'pan',true,true),'yield')
  assert.equal(judge(-42,true),'keep')
  assert.equal(judge(42,false,'pan',true,true),'keep')
  assert.deepEqual([320, 360, 379, 380, 940].map(drawerWidth), [272, 306, 320, 320, 320])
  assert.deepEqual([1, 150, 359].map(x => DrawerGesture.accepts(x,360)), [false,true,false])
  for (const end of [2,3]) {
    DrawerGesture.reserve({type:1,changedTouches:[{id:7}]})
    assert.equal(DrawerGesture.accepts(150,360), false)
    DrawerGesture.reserve({type:end,changedTouches:[{id:7}]})
    assert.equal(DrawerGesture.accepts(150,360), true)
  }
  assert.deepEqual([[0.2,0],[0.7,0],[0.2,900],[0.7,-900]].map(args => drawerSettlesOpen(...args)), [false,true,true,false])
})

const code = ['ModelSpeed', 'ErrorAttention', 'TaskModels', 'EarlierTaskPages', 'TaskStore'].map(name =>
    readFileSync(new URL('../entry/src/main/ets/core/tasks/' + name + '.ets', import.meta.url), 'utf8')
      .replace(/^import\s[\s\S]*?from ['"][^'"\n]+['"];?\r?\n/gm, '').replace(/^export /gm, '')).join('\n')
const Tasks = Function('DlChannels', 'DlInvokeOptions', 'invokePhysicalPeerId', ...Object.keys(homeActions), stripTypeScriptTypes(code) + ';return TaskStore')(
  {SESSION_ACTIVITY:'activity', SESSIONS_LIST:'list'}, class {}, id => id, ...Object.values(homeActions))

test('refreshing the recent page keeps the selected older search hit and its message until selection changes', async () => {
  const methods = ['openTaskSearchResult','entryForKey','ensureWideSelection','setSelectedTask','selectedTaskKey','helloVisible'].map(name => {
    const start = source.indexOf('  private ' + name + '(')
    assert.notEqual(start, -1)
    return source.slice(start, source.indexOf('\n  }', start) + 4)
  }).join('\n')
  for (const status of ['active', 'archived']) {
    const tasks = new Tasks()
    const recent = Array.from({length:200}, (_,i)=>({id:i ? 'row'+i : 'recent',status:'active',updatedAt:'2026'}))
    tasks.client = {connectionIdentity:()=>1,invoke:async()=>({payload:{ok:true,result:recent}})}
    tasks.refreshActiveSessions = async () => {}
    const app = {tasks,auth:{},consumePendingDeepLink(){},taskListPreferences:{rememberView(){}},taskAccountTransition:{active:false},client:{hasScopedPeer:()=>false}}
    const Home = Function('AppServices','nextTaskReadingVisit','partnerWorkspaceContains','taskSearchResultInScope',
      stripTypeScriptTypes('class Home {' + methods + '}') + ';return Home')({instance:app},()=>1,()=>false, (deviceId, _session, origins) => origins.some(origin => origin.deviceId === deviceId))
    const page = Object.assign(new Home(), {devices:[],moduleRequest:null,teammateSessionKeys:new Set(),
      taskSearchOrigins: () => [{deviceId:'pc'}],
      closeUsage(){},rememberSelectedTask(){},persistPreferences(){},showSelectedTask(){},activeListEntries:()=>[]})
    page.openTaskSearchResult({deviceId:'pc',session:{id:'old',status,updatedAt:'2022'},contentMessageClientId:'hit'})
    const refresh = async () => {
      assert.equal(await tasks.loadSessions('pc'), true)
      page.entries = tasks.getSessions('pc').map(session=>({session,key:'pc:'+session.id,deviceId:'pc'}))
      page.ensureWideSelection()
    }
    await refresh()
    assert.deepEqual([page.selectedTaskKey(), page.selectedMessageClientId, page.helloVisible()], ['pc:old','hit',false])
    page.setSelectedTask('pc','recent','')
    await refresh()
    assert.deepEqual(tasks.getSessions('pc').map(row=>row.id),recent.map(row=>row.id))
    assert.equal(page.selectedTaskKey(),'pc:recent')
  }
})

test('opening a search result or a task link from the new task page shows that task', () => {
  const methods = ['openTaskSearchResult','tryOpenPendingDeepLink','linkedDevice','openTargetTask','showTargetTask','setSelectedTask','selectedTaskKey','paneSelected'].map(name => {
    const start = source.indexOf('  private ' + name + '(')
    assert.notEqual(start, -1, name)
    return source.slice(start, source.indexOf('\n  }', start) + 4)
  }).join('\n')
  const open = () => {
    let link = null
    const sessions = [{id:'task',status:'active'}]
    const app = {auth:{},taskListPreferences:{rememberView(){}},taskAccountTransition:{active:false},usageCardOwner:'',
      tasks:{deviceList:[{deviceId:'pc'}],getSessions:id=>id==='pc'?sessions:[],upsertSession(){}},
      providerShareLinks:{takePresentation:()=>false},hasGiftUri:()=>false,consumeSharedTaskOpen:()=>null,
      consumeModuleInvitation:()=>null,hasPendingRelayLink:()=>false,
      peekPendingDeepLink:()=>link,consumePendingDeepLink:()=>{ link = null }}
    const Home = Function('AppServices','nextTaskReadingVisit','taskSearchResultInScope','residentTaskPaneKey',
      stripTypeScriptTypes('class Home {' + methods + '}') + ';return Home')({instance:app},()=>1,
      (deviceId, _session, origins) => origins.some(origin => origin.deviceId === deviceId),(...key)=>JSON.stringify(key))
    const page = Object.assign(new Home(), {pageActive:true,devices:[],selectedDeviceId:'',moduleRequest:null,chatDetailRequest:null,
      selectedSessionDeviceId:'',selectedSessionId:'',newSessionDraftOpen:true,taskSearchOrigins:()=>[{deviceId:'pc'}],
      tryOpenUsageCard(){},rememberSelectedTask(){},persistPreferences(){},showSelectedTask(){},
      beginTarget(){},restingPane:'',residentAccountEpoch:1,expandedAuxByPane:new Map(),visibleTeammates:[]})
    return { page, search: deviceId => page.openTaskSearchResult({deviceId,session:sessions[0],contentMessageClientId:'hit'}),
      follow: (sessionId, deviceId = sessionId === 'elsewhere' ? 'laptop' : 'pc') => { link = {deviceId,sessionId,messageClientId:'hit'}; page.tryOpenPendingDeepLink() } }
  }
  const state = page => [page.newSessionDraftOpen, page.selectedTaskKey(), page.paneSelected({deviceId:'pc',sessionId:'task'})]
  for (const [act, valid, invalid] of [['search','pc','other'],['follow','task','elsewhere']]) {
    const view = open()
    view[act](invalid)
    assert.deepEqual(state(view.page), [true, '', false], act)
    view[act](valid)
    assert.deepEqual(state(view.page), [false, 'pc:task', true], act)
  }
  const unlisted = open()
  unlisted.follow('older')
  assert.deepEqual(state(unlisted.page), [false, 'pc:older', false])
})

test('inbox completion accepts desktop echoes and stops for newer turns at remote boundaries', async () => {
  const store = readFileSync(new URL('../entry/src/main/ets/core/tasks/OfflineInboxStore.ets', import.meta.url), 'utf8')
  const start = store.indexOf('  async markRead(')
  const method = store.slice(start, store.indexOf('\n  }', start) + 4)
  for (const conflict of ['patch', 'index', 'clear', 'waiting', 'error', 'replacement', 'delete', 'none']) {
    const calls = []
    const tasks = new Tasks()
    const push = (phase, completionToken = '', attention = true, turnInboxPolicy = '') =>
      tasks.handleSessionsPush('device', 'activity', {sessionId:'task', phase, completionToken, attention, turnInboxPolicy})
    push('completed', 'old')
    const epoch = tasks.incomingEpoch('device', 'task')
    tasks.clearReadAttention = () => calls.push('local')
    const app = {
      tasks,
      async invokeOwnedModule(device, channel, args) {
        calls.push(channel)
        if (channel === 'local-db:sessions:patch-meta') {
          if (conflict === 'patch') throw new Error('[PRECONDITION_FAILED] Inbox activity changed before completion')
          assert.equal(args[1].inboxHandled, 'original')
          return { inboxHandledAt: 'original' }
        }
        if (channel === 'maker:schedule:list-sidebar-index-runs') {
          if (conflict === 'index') { push('running'); push('idle') }
          return { runs: [] }
        }
        assert.deepEqual(args, ['task', 'explicit', 'old'])
        if (conflict === 'clear') push('completed', 'new')
        if (conflict === 'error') push('error')
        if (conflict === 'waiting') push('needs-interaction')
        if (conflict === 'replacement') push('completed', 'old', false, 'always')
        if (conflict === 'delete') { push('completed', 'old', false); push('completed', 'old', false) }
      }
    }
    const Store = Function('AppServices', 'recordOrEmpty', 'readStr', 'isWorktreeChannelNotAllowedError',
      stripTypeScriptTypes('class Store {' + method + '}') + ';return Store')({ instance: app }, v => v, (row, key) => row[key], () => false)
    const instance = Object.assign(new Store(), { read: () => calls.push('read') })
    const result = instance.markRead('device', 'task', { inboxHandledAt: '', lastActivityAt: 'original' }, () => true, epoch)
    if (['replacement', 'delete', 'none'].includes(conflict)) await result
    else await assert.rejects(result, /Inbox activity changed/)
    const expected = ['local-db:sessions:patch-meta', 'maker:schedule:list-sidebar-index-runs',
      'notification:clear-session-attention', 'local', 'read']
    assert.deepEqual(calls, expected.slice(0, { patch: 1, index: 2, clear: 3, waiting: 3, error: 3, replacement: 5, delete: 5, none: 5 }[conflict]))
  }
})

function homeStartup() {
  const read = file => readFileSync(new URL('../entry/src/main/ets/' + file + '.ets', import.meta.url), 'utf8')
  const prefCode = read('core/tasks/TaskListPreferenceStore').replace(/^import .*$/gm,'').replace(/^export /gm,'')
  const {Store, serialize, parse} = Function('SecureStore','setTimeout', stripTypeScriptTypes(prefCode) +
    ';return {Store:TaskListPreferenceStore, serialize:serializeTaskListPreferences, parse:parseTaskListPreferences}')(class {},()=>-1)
  const prefs = new Store()
  const app = {consumePendingDeepLink(){},teammateDisplay:()=>undefined,hasDeviceLink:()=>true,taskListSnapshotReady:Promise.resolve(),auth:{cacheAccountId:'user',sessionEpoch:3},taskAccountTransition:{active:false},taskListPreferences:prefs,
    client:{getStatus:()=> 'online',hasScopedPeer:()=>false,connectionIdentity:()=>1},appInForeground:true,
    tasks:{get deviceList(){return page.devices},directoryRevision:0,completedSessionLoad:()=>0,
      confirmedComputerOnline:id=>page.devices.some(row=>row.deviceId===id&&row.online&&row.remoteControlEnabled&&row.live),findSessionById:(id,device)=>page.entries.find(row=>row.key===device+':'+id)?.session,loadSession:async()=>undefined,
      unreadHeld:()=>false,getLiveActivity:()=>({phase:'completed',attention:true})},messages:{historySyncedForRead:()=>true}}
  const extract = (src, name) => {
    const start = src.search(new RegExp('  private (?:async )?' + name + '\\('))
    assert.notEqual(start,-1,name)
    return src.slice(start,src.indexOf('\n  }',start)+4)
  }
  const methods = ['restoreLastView','showRestoredGroup','selectedTaskKey','setSelectedTask','entryForKey','ensureWideSelection',
    'confirmRestoredView','helloVisible','openNewSession','openUsage','openSettings','openHomeModule',
    'openProjectSettings','cancelDeferredHostedGroupRestore'].map(name=>extract(source,name))
  const Home = Function('AppServices','nextTaskReadingVisit','partnerWorkspaceContains','router','HomeModuleRequest','uiAnimateState',stripTypeScriptTypes('class Home {' +
    methods.join('\n')+extract(read('pages/TaskPage'),'syncTaskRead')+'}')+';return Home')({instance:app},()=>1,()=>false,{pushUrl:route=>{app.route=route}},class HomeModuleRequest {},(_context,apply)=>apply())
  const page = Object.assign(new Home(), {chatDetailVisit:0,chatDetailRequest:null,draftHost:{},pageActive:true,startupPending:true,taskRestoreRevision:0,selectedSessionDeviceId:'',selectedSessionId:'',
    devices:[{deviceId:'B',remoteControlEnabled:true,online:true}],moduleRequest:null,teammateSessionKeys:new Set(),
    entries:['first','last'].map(id=>({key:'B:'+id,session:{id,status:'active'}})),refreshTaskList:async()=>true,
    updateKeyboardAvoidance(){},rememberSelectedTask(){},setDrawer(){},getUIContext(){}})
  return {app,page,prefs,roundTrip:()=>{prefs.current=parse(serialize(prefs.read()))},read}
}

test('startup waits for the first list and restores only this account’s last viewed task without reading it', async () => {
  const {page,prefs,app,roundTrip}=homeStartup()
  prefs.rememberView('user','B','last')
  prefs.rememberView('another','B','first')
  roundTrip()
  const opening=page.restoreLastView()
  assert.equal(page.helloVisible(),false)
  await opening
  assert.equal(page.selectedTaskKey(),'B:last')
  const reads=[]
  app.markTaskRead=(device,id)=>reads.push([device,id])
  Object.assign(page,{deviceId:'B',sessionId:'last',paneAccountEpoch:3,detailMounted:true,sessionOpenResolved:true,
    readMessageListMounted:true,questionReadingSection:null,items:[{}],isCurrentPageLifecycle:()=>true,
    taskReadDwell:{update(ready,connection,activity,read){if(ready && activity)read()}}})
  page.syncTaskRead()
  assert.deepEqual(reads,[])
  page.confirmRestoredView()
  page.syncTaskRead()
  assert.deepEqual(reads,[['B','last']])
})

test('missing, removed and archived targets leave Hello stable across later refreshes', async () => {
  for (const state of ['none','removed','deleted','archived']) {
    const {page,prefs}=homeStartup()
    if(state!=='none') prefs.rememberView('user','B','last')
    if(state==='removed') page.devices=[]
    if(state==='deleted') page.entries.pop()
    if(state==='archived') page.entries[1].session.status='archived'
    await page.restoreLastView()
    assert.equal(page.helloVisible(),true,state)
    page.input='typing';page.pickerOpen=true
    page.entries.push({key:'B:last',session:{id:'last',status:'active'}})
    page.ensureWideSelection()
    await page.restoreLastView()
    assert.equal(page.helloVisible(),true,state)
    assert.equal(page.selectedTaskKey(),'')
  }
})

test('Hello to new draft follows the drawer computer and a late restoration cannot take it over', async () => {
  const {page,prefs,read,app}=homeStartup()
  prefs.rememberView('user','B','last')
  const opening=page.restoreLastView()
  page.selectedDeviceId='B'
  page.openNewSession()
  await opening
  const draft=read('pages/NewSessionPage')
  const start=draft.indexOf('    this.routeDeviceId = this.paneDeviceId')
  const resolve=Function('params','readStr',stripTypeScriptTypes(draft.slice(start,draft.indexOf('    const editDraft',start))))
  const form={paneDeviceId:page.newSessionDraftDeviceId}
  resolve.call(form,{},()=> 'A')
  assert.equal(form.routeDeviceId,'B')
  assert.equal(page.selectedTaskKey(),'')
  page.openUsage()
  assert.deepEqual(app.route,{url:'pages/SettingsPage',params:{usage:true,formId:''}})
  assert.equal(page.newSessionDraftOpen,true)
  form.paneDeviceId=''
  resolve.call(form,{},()=> 'A')
  assert.equal(form.routeDeviceId,'')
  delete form.paneDeviceId
  resolve.call(form,{},()=> 'A')
  assert.equal(form.routeDeviceId,'A')
})


test('stopped startup opens the cached task as soon as the snapshot arrives without a connection', async () => {
  const {page,app,prefs}=homeStartup()
  prefs.rememberView('user','B','last')
  const devices=page.devices, entries=page.entries
  page.devices=[]
  page.entries=[]
  app.client.getStatus=()=> 'stopped'
  const snapshot=Promise.withResolvers()
  app.taskListSnapshotReady=snapshot.promise
  const opening=page.restoreLastView()
  await new Promise(setImmediate)
  assert.equal(page.helloVisible(),false)
  page.devices=devices
  page.entries=entries
  snapshot.resolve()
  await opening
  assert.equal(page.selectedTaskKey(),'B:last')
  page.entries=[]
  page.ensureWideSelection()
  assert.equal(page.selectedTaskKey(),'B:last')
  assert.deepEqual(prefs.read().lastViewed.get('user'),['B','last'])
})

test('a full authoritative list drops a missing selected task and a confirmed archive replaces the active row', async () => {
  for(const result of [[],[{id:'last',status:'archived',updatedAt:'2026'}]]) {
    const {page,app,prefs}=homeStartup()
    const tasks=app.tasks=new Tasks()
    Object.defineProperty(tasks,"deviceList",{get:()=>page.devices})
    tasks.onSessionUnavailable=()=>prefs.rememberView('user','','')
    tasks.upsertSession('B',{id:'last',status:'active',updatedAt:'2025'})
    tasks.client={connectionIdentity:()=>1,invoke:async()=>({payload:{ok:true,result}})}
    tasks.refreshActiveSessions=async()=>{}
    prefs.rememberView('user','B','last')
    await page.restoreLastView()
    assert.equal(page.selectedTaskKey(),'B:last')
    assert.equal(await tasks.loadSessions('B'),true)
    page.entries=tasks.getSessions('B').map(session=>({session,key:'B:'+session.id}))
    page.ensureWideSelection()
    assert.equal(page.helloVisible(),true)
  }
})

test('a retiring Hello composer cannot unregister its replacement or lose its device attachments', async () => {
  const {read}=homeStartup()
  const src=read('pages/NewSessionPage')
  const host=src.slice(src.indexOf('class DraftComposerHost'),src.indexOf('@Component\nexport struct NewSessionPageContent'))
  const methods=src.slice(src.indexOf('  private parkDraftAttachments('),src.indexOf('  private disposeUnsentAttachments('))
  const tray=read('core/attachments/NewSessionAttachments')
  const {Host,Editor}=Function(stripTypeScriptTypes(tray.slice(tray.indexOf('class NewSessionAttachments {'),tray.indexOf('  transferIds('))+'}\n'+host+'class Editor {'+methods+'}')+';return {Host:DraftComposerHost,Editor}')()
  const composerHost=new Host()
  const editor=device=>Object.assign(new Editor(),{composerHost,selectedDeviceId:device,composerImages:[],fileQueue:{files:[],swapTray(files){this.files=files}}})
  const hello=editor('A'), draft=editor('B')
  hello.composerImages=[{localId:'photo'}]
  hello.fileQueue.files=[{localId:'document'}]
  const exit=composerHost.register(()=>false,()=>hello.parkDraftAttachments())
  composerHost.park()
  const leave=composerHost.register(()=>true,()=>draft.parkDraftAttachments())
  exit()
  assert.equal(composerHost.back(),true)
  draft.takeDraftAttachments('B')
  assert.deepEqual(draft.composerImages,[])
  const returned=editor('A')
  let canceled=false
  composerHost.trays.set('B',{cancel(){canceled=true}})
  draft.composerImages=[{localId:'replacement'}]
  draft.parkDraftAttachments()
  assert.equal(canceled,true)
  const uploading=hello.composerImages[0]
  uploading.status='uploading'
  const upload=Promise.withResolvers()
  uploading.uploadTask=upload.promise
  const file=hello.fileQueue.files[0]
  file.status='uploading'
  file.uploadTask=upload.promise
  const pending=editor('A')
  pending.pendingEditDraft={}
  pending.takeDraftAttachments('A')
  assert.deepEqual(pending.composerImages,[])
  assert.equal(composerHost.trays.has('A'),true)
  let percent=0
  returned.pageActive=true
  returned.syncComposerImages=()=>{percent=returned.composerImages[0].uploadPercent}
  returned.takeDraftAttachments('A')
  uploading.uploadPercent=53
  uploading.onTransferredProgress()
  assert.equal(percent,53)
  upload.reject(new Error('offline'))
  await new Promise(setImmediate)
  assert.equal(uploading.onTransferredProgress,undefined)
  assert.equal(file.onTransferredProgress,undefined)
  assert.deepEqual(returned.composerImages,hello.composerImages)
  assert.deepEqual(returned.fileQueue.files,hello.fileQueue.files)
  leave()
  assert.equal(composerHost.back,undefined)
})


test('only a confirmed missing or deleted detail clears the matching account history', async () => {
  for (const code of ['NOT_FOUND','deleted','TIMEOUT','switch']) {
    const {read,prefs,app,page}=homeStartup()
    const services=read('core/AppServices')
    const bind=services.slice(services.indexOf('    this.tasks.accountOwner ='),services.indexOf('    this.tasks.flushArchivedSnapshot ='))
    const tasks=app.tasks=new Tasks()
    Object.defineProperty(tasks,"deviceList",{get:()=>page.devices})
    Function(stripTypeScriptTypes(bind)).call(app)
    prefs.rememberView('user','B','last')
    prefs.rememberView('another','B','last')
    tasks.client={invoke:async()=>{
      if(code==='switch') app.auth.cacheAccountId='another'
      return {payload:code==='deleted' ? {ok:true,result:{id:'last',status:code}} : {ok:false,error:{code:code==='switch'?'NOT_FOUND':code}}}
    }}
    await page.restoreLastView()
    assert.equal(page.helloVisible(),true)
    assert.equal(prefs.read().lastViewed.has('user'),code==='TIMEOUT'||code==='switch')
    assert.deepEqual(prefs.read().lastViewed.get('another'),['B','last'])
  }
})


test('a slow refresh never blocks the cached task and an archive returns it to Hello', async () => {
  const {page,prefs}=homeStartup()
  prefs.rememberView('user','B','last')
  const network=Promise.withResolvers()
  page.refreshTaskList=()=>network.promise
  const opening=page.restoreLastView()
  await new Promise(setImmediate)
  assert.equal(page.selectedTaskKey(),'B:last')
  assert.equal(page.passiveRestore,true)
  page.entries[1].session.status='archived'
  network.resolve(true)
  await opening
  assert.equal(page.helloVisible(),true)
})

test('a rejected snapshot leaves Hello editable during a delayed refresh', async () => {
  const {page,prefs,app}=homeStartup()
  prefs.rememberView('user','B','last')
  const cached=page.entries.pop()
  app.taskListSnapshotReady=Promise.reject(new Error('unavailable'))
  const network=Promise.withResolvers()
  page.refreshTaskList=()=>network.promise
  const opening=page.restoreLastView()
  await new Promise(setImmediate)
  assert.equal(page.helloVisible(),true)
  page.helloTouched=true
  page.entries.push(cached)
  network.resolve(true)
  await opening
  assert.equal(page.helloVisible(),true)
})


test('first online event restores a cache miss only before Hello interaction or another visit', async () => {
  for (const change of ['none','input','visit']) {
    const {app,page,prefs}=homeStartup()
    prefs.rememberView('user','B','last')
    const missing=page.entries.pop()
    app.client.getStatus=()=> 'connecting'
    let reads=0
    app.tasks.loadSession=async()=>{reads++;return missing.session}
    await page.restoreLastView()
    assert.equal(page.helloVisible(),true)
    if (change==='input') page.helloTouched=true
    if (change==='visit') page.setSelectedTask('B','first','')
    app.client.getStatus=()=> 'online'
    await page.restoreOnOnline()
    assert.equal(page.restoreOnOnline,undefined)
    assert.equal(reads,change==='none'?1:0)
    assert.equal(page.selectedTaskKey(),change==='visit'?'B:first':change==='none'?'B:last':'')
  }
})

function splashHarness(read) {
  const phases=[]
  const timers=new Map()
  const gateCode=read('components/common/StartupSplash').split('@Component')[0].replace(/^import .*$/gm,'').replace(/^export /gm,'')
  const tokens=read('components/common/UiSurfaceTokens').match(/const UI_MOTION_\w+_MS = \d+;/g).join('\n')
  const gate=Function('AppStorage','setTimeout','clearTimeout',stripTypeScriptTypes(tokens+gateCode)+';return coldStartup')(
    {setOrCreate:(_key,value)=>phases.push(value)},(fn,ms)=>{timers.set(ms,fn);return ms},id=>timers.delete(id))
  return {gate,phases,timers}
}

test('cold splash covers offline cached history until layout and the bottom sentinel, then fades only once',async()=>{
  const {page,app,prefs,read}=homeStartup()
  const {gate,phases,timers}=splashHarness(read)
  gate.start()
  app.client.getStatus=()=> 'stopped'
  prefs.rememberView('user','B','last')
  await page.restoreLastView()
  assert.equal(page.passiveRestore,true)
  const method=read('pages/TaskPage').match(/  private reportStartupPosition\(\)[\s\S]*?\n  }/)[0]
  const Detail=Function(stripTypeScriptTypes('class Detail {'+method+'}')+';return Detail')()
  const view=Object.assign(new Detail(),{onStartupPositioned:()=>gate.release(),paneActive:true,messageAreaHeight:0,
    items:['cached'],queueBubbles:[],visibleEndIndex:0,bottomSentinelListIndex:()=>1})
  view.reportStartupPosition()
  view.messageAreaHeight=600
  view.reportStartupPosition()
  assert.deepEqual(phases,['waiting'])
  view.visibleEndIndex=1
  view.reportStartupPosition()
  assert.deepEqual(phases,['waiting','fading'])
  assert.deepEqual([...timers.keys()],[220])
  timers.get(220)()
  gate.start()
  assert.deepEqual(phases,['waiting','fading','done'])
})

test('cold splash releases on Hello layout without a saved visit or an online connection',async()=>{
  const {page,app,read}=homeStartup()
  const {gate,phases}=splashHarness(read)
  gate.start()
  app.client.getStatus=()=> 'stopped'
  const layout=source.slice(source.indexOf('  draftContent(')).match(/\.onAreaChange\(\(_old: Area, area: Area\) => \{([\s\S]*?)\n      }\)/)[1]
  const render=Function('coldStartup','area',layout).bind(page,gate)
  render({height:500})
  await page.restoreLastView()
  render({height:0})
  assert.deepEqual(phases,['waiting'])
  render({height:500})
  assert.deepEqual(phases,['waiting','fading'])
})

test('a failed accessibility lookup still starts the splash deadline and failed startup can retry',async()=>{
  const {read}=homeStartup()
  const {gate,timers}=splashHarness(read)
  const indexSource=read('pages/Index')
  const methods=indexSource.slice(indexSource.indexOf('  aboutToAppear()'),indexSource.indexOf('  pageTransition()'))
  let resolveInit
  let fail=true
  const routes=[]
  const Index=Function('accessibility','coldStartup','AppServices','getContext','harmonyV12String','router',
    stripTypeScriptTypes('class Index {'+methods+'}')+';return Index')(
    {isAnimationReduceEnabledSync(){throw Error('unavailable')}},gate,
    {instance:{init(){return fail? Promise.reject(Error('startup')):new Promise(resolve=>{resolveInit=resolve})},auth:{restoreSession:async()=>false},composerDrafts:{clearExisting(){}},accountClientsReady(){}}},
    ()=>null,()=> 'Failed',{replaceUrl:route=>routes.push(route)})
  const page=Object.assign(new Index(),{phase:'waiting',bootError:''})
  page.aboutToAppear()
  assert.ok(timers.has(2000))
  await new Promise(setImmediate)
  assert.equal(page.bootError,'Failed')
  fail=false
  page.phase='done'
  const retry=page.bootstrap()
  assert.equal(page.retrying,true)
  assert.equal(page.onBackPress(),true)
  resolveInit()
  await retry
  assert.equal(page.retrying,false)
  assert.deepEqual(routes,[{url:'pages/LoginPage',params:{coldSplash:false}}])
})

test('a newly created session absent from the last snapshot restores on first connection',async()=>{
  const {app,page,prefs}=homeStartup()
  prefs.rememberView('user','B','last')
  const missing=page.entries.pop()
  app.client.getStatus=()=> 'connecting'
  await page.restoreLastView()
  page.entries.push(missing)
  await page.restoreOnOnline()
  assert.equal(page.selectedTaskKey(),'B:last')
  assert.deepEqual(prefs.read().lastViewed.get('user'),['B','last'])
})

test('inbox and ordinary grouped rows fit a 44vp menu in 52vp and expand for large text',()=>{
  const kit=readFileSync(new URL('../entry/src/main/ets/components/UiKit.ets',import.meta.url),'utf8')
  const tokens=kit.match(/^export const (UI_SPACE_TIGHT|UI_SPACE_INLINE|UI_TOUCH_TARGET_MIN) = .*$/gm).join('\n').replaceAll('export ','')
  const row=source.slice(source.indexOf('  sessionRow(entry:'))
  const layout=row.slice(row.indexOf(".width('auto')"),row.indexOf('.backgroundColor(this.entrySelected'))
  const measure=Function('entry','inGroup','taskPreviewText','LIST_INSET','GLASS_RIM_WIDTH','$r','DRAWER_ROW_MARGIN',tokens+'\nreturn this'+layout)
  const view={homeCompact:()=>false,width(){return this},constraintSize({minHeight}){this.min=minHeight;return this},
    padding({top,bottom}){this.paddingHeight=top+bottom;return this},
    margin({top=0,bottom=0}){this.height=Math.max(this.min,this.content+this.paddingHeight)+top+bottom;return this},
    border({width}){return [this.height,width]}}
  const pinnedCard=source.match(/  private isPinnedCard[\s\S]*?\n  }/)[0]
  view.isPinnedCard=Function(stripTypeScriptTypes('class Page {'+pinnedCard+'}')+';return new Page().isPinnedCard')()
  for(const [inbox,group] of [[true,false],[false,false],[false,true]]) {
    view.showInbox=()=>inbox
    for(const [preview,content,expected] of [['',44,52],['preview',44,72],['',62,70]]) {
      view.content=content
      assert.deepEqual(measure.call(view,{session:{preview}},group,text=>text,0,'1px',String,6),[expected,0])
    }
  }
  view.pinnedView='card'
  view.content=44
  for (const inbox of [false,true]) {
    view.showInbox=()=>inbox
    assert.deepEqual(measure.call(view,{session:{preview:'',pinnedAt:'today'}},false,text=>text,0,'1px',String),
      inbox?[52,0]:[60,'1px'])
  }
})

test('only a complete device directory can invalidate the restored computer',async()=>{
  for(const complete of [false,true]) {
    const {app,page,prefs}=homeStartup()
    prefs.rememberView('user','B','last')
    page.refreshTaskList=async()=>{
      page.devices=[]
      if(complete) app.tasks.directoryRevision++
      return true
    }
    await page.restoreLastView()
    assert.equal(page.selectedTaskKey(),complete?'':'B:last')
    assert.equal(prefs.read().lastViewed.has('user'),!complete)
  }
})

test('authenticated cold startup hands off between opaque pages before the home splash fades', async () => {
  const {read} = homeStartup()
  const {gate, phases} = splashHarness(read)
  gate.start()
  const index = read('pages/Index')
  const bootstrap = index.slice(index.indexOf('  private async bootstrap'), index.indexOf('  onBackPress'))
  const exit = index.slice(index.indexOf('  pageTransition()'), index.indexOf('  build()'))
  const enter = source.slice(source.indexOf('  private coldSplashHandoff()'), source.indexOf('  @StorageProp', source.indexOf('  private coldSplashHandoff()')))
  const transitions = []
  const capture = direction => options => ({ opacity: value => transitions.push([direction, options, value]) })
  let params
  const router = { replaceUrl(route) { assert.equal(route.url, 'pages/TaskListPage'); params = route.params }, getParams: () => params }
  const services = { instance: { init() {}, auth: { restoreSession: async () => true }, accountClientsReady() {},
    restoreTaskListSnapshot() {}, landingPage: async () => 'pages/TaskListPage', client: { start() {} } } }
  const factory = stripTypeScriptTypes('class Index {' + bootstrap + exit + '} class Home {' + enter + '}')
  const { boot, home } = Function('stackPageTransition','getContext', 'coldStartup', 'AppServices', 'router', 'PageTransitionExit', 'PageTransitionEnter', 'RouteType',
    factory + ';return {boot: Object.assign(new Index(), { bootError: "" }), home: new Home()}')(
    push=>assert.equal(push,false),() => null, gate, services, router, capture('exit'), capture('enter'), { Push:'push' })
  home.pageTransition()
  assert.deepEqual(transitions, [])
  await boot.bootstrap()
  boot.pageTransition()
  home.pageTransition()
  assert.deepEqual(transitions, [['exit', {type:'push', duration:0}, 1], ['enter', {type:'push', duration:0}, 1]])
  assert.deepEqual(phases, ['waiting'])
  gate.release()
  assert.deepEqual(phases, ['waiting','fading'])
})

test('cold startup restores the last group into the detail area without selecting a task', async () => {
  const {app,page,prefs,roundTrip}=homeStartup()
  prefs.rememberView('user','B','first')
  prefs.rememberGroupView('another','B','other-room')
  prefs.rememberGroupView('user','','cloud-room')
  roundTrip()
  await page.restoreLastView()
  assert.equal(page.chatDetailRequest.cloudRoomId,'cloud-room')
  assert.equal(page.chatDetailRequest.passiveGroupRestore,true)
  assert.equal(page.selectedSessionId,'')
  page.setSelectedTask('B','first','')
  assert.equal(page.chatDetailRequest,null)
  assert.equal(prefs.read().lastGroupViewed.has('user'),false)
  assert.deepEqual(prefs.read().lastGroupViewed.get('another'),['B','other-room'])
})

test('an offline hosted group takes priority over an older task and waits for live presence', async () => {
  const {app,page,prefs,roundTrip}=homeStartup()
  prefs.rememberView('user','B','last')
  prefs.rememberGroupView('user','B','hosted-room')
  page.devices[0].online=false
  app.client.getStatus=()=> 'connecting'
  roundTrip()
  await page.restoreLastView()
  assert.equal(page.chatDetailRequest,null)
  assert.equal(page.helloVisible(),true)
  assert.equal(page.restoreOnOnline,undefined)
  assert.deepEqual(prefs.read().lastGroupViewed.get('user'),['B','hosted-room'])

  app.client.getStatus=()=> 'online'
  page.restoreHostedGroupWhenOnline()
  assert.equal(page.helloVisible(),true)
  page.devices[0].online=true
  page.restoreHostedGroupWhenOnline()
  assert.equal(page.helloVisible(),true)
  const original=prefs.read().lastGroupViewed.get('user')
  roundTrip()
  assert.notEqual(prefs.read().lastGroupViewed.get('user'),original)
  page.devices[0].live=true
  page.restoreHostedGroupWhenOnline()
  assert.equal(page.chatDetailRequest.groupId,'hosted-room')
  assert.equal(page.chatDetailRequest.passiveGroupRestore,true)
  assert.equal(page.selectedSessionId,'')
  assert.equal(page.restoreHostedGroupWhenOnline,undefined)
})

test('a deferred hosted group does not interrupt an active Hello draft', async () => {
  const {page,prefs}=homeStartup()
  prefs.rememberGroupView('user','B','hosted-room')
  await page.restoreLastView()
  page.helloTouched=true
  page.devices[0].live=true
  page.restoreHostedGroupWhenOnline()
  assert.equal(page.helloVisible(),true)
  assert.equal(page.restoreHostedGroupWhenOnline,undefined)
  assert.deepEqual(prefs.read().lastGroupViewed.get('user'),['B','hosted-room'])
})

test('opening and closing a module cancels the pending hosted group restore', async () => {
  const modules=[
    page=>page.openProjectSettings({deviceId:'B',title:'Project',entries:[],workingDir:'/project'}),
    page=>page.openUsage(),
    page=>page.openSettings(),
  ]
  for (const open of modules) {
    const {page,prefs}=homeStartup()
    prefs.rememberGroupView('user','B','hosted-room')
    await page.restoreLastView()
    assert.equal(typeof page.restoreHostedGroupWhenOnline,'function')
    open(page)
    page.moduleRequest=null
    page.devices[0].live=true
    page.restoreHostedGroupWhenOnline?.()
    assert.equal(page.restoreHostedGroupWhenOnline,undefined)
    assert.equal(page.helloVisible(),true)
    assert.deepEqual(prefs.read().lastGroupViewed.get('user'),['B','hosted-room'])
  }
})

test('a changed account or group cancels the deferred restore', async () => {
  for (const change of [
    (_app,prefs)=>prefs.rememberGroupView('user','B','another-room'),
    app=>{app.auth.cacheAccountId='another'},
  ]) {
    const {app,page,prefs}=homeStartup()
    prefs.rememberGroupView('user','B','hosted-room')
    await page.restoreLastView()
    change(app,prefs)
    page.devices[0].live=true
    page.restoreHostedGroupWhenOnline()
    assert.equal(page.helloVisible(),true)
    assert.equal(page.restoreHostedGroupWhenOnline,undefined)
  }
})

test('closing the group detail clears its restore marker and leaves the last task intact', () => {
  const {app,page,prefs,read}=homeStartup()
  const code=read('pages/TaskListPage')
  const close=code.match(/  private readonly closeChatDetail:[\s\S]+?\n  };/)[0]
  const select=code.match(/  private selectGroupDetail\([\s\S]+?\n  }/)[0]
  const Detail=Function('AppServices',stripTypeScriptTypes(`class Detail { ${close}\n${select} }`)+';return Detail')({instance:app})
  const detail=Object.assign(new Detail(),{
    chatDetailRequest:{restoreDrawer:true},
    updateKeyboardAvoidance(){},
    setDrawer(open){page.drawerOpen=open},
  })
  prefs.rememberView('user','B','first')
  detail.selectGroupDetail('','cloud-room')
  detail.closeChatDetail()
  assert.equal(detail.chatDetailRequest,null)
  assert.equal(detail.selectedGroupKey,'')
  assert.equal(page.drawerOpen,true)
  assert.equal(prefs.read().lastGroupViewed.has('user'),false)
  assert.deepEqual(prefs.read().lastViewed.get('user'),['B','first'])
})

test('a delayed unavailable result cannot dismiss a restored group after transcript interaction', () => {
  const {read}=homeStartup()
  const source=read('pages/TaskListPage')
  const methods=['groupRestorePending','confirmGroupRestore','unavailableGroupRestore']
    .map(name=>source.match(new RegExp('  private '+name+'\\([\\s\\S]+?\\n  }'))[0])
  const create=Function('uiAnimateState',stripTypeScriptTypes(`class Detail { ${methods.join('\n')} }`)+';return new Detail()')
  const events=[]
  const detail=Object.assign(create((_context,apply)=>apply()),{
    chatDetailRequest:{passiveGroupRestore:true,presentationId:2},
    observedChatDetailVisit:0, selectGroupDetail(){events.push('clear')}, updateKeyboardAvoidance(){}, getUIContext(){},
  })
  detail.unavailableGroupRestore(1)
  assert.ok(detail.chatDetailRequest)
  detail.confirmGroupRestore(2)
  detail.unavailableGroupRestore(2)
  assert.ok(detail.chatDetailRequest)
  assert.deepEqual(events,[])
  detail.chatDetailRequest={passiveGroupRestore:true,presentationId:3}
  detail.unavailableGroupRestore(3)
  assert.equal(detail.chatDetailRequest,null)
  assert.deepEqual(events,['clear'])
})

const drawerResizeFixture = () => {
  const common = name => readFileSync(new URL('../entry/src/main/ets/components/common/' + name + '.ets', import.meta.url), 'utf8')
  const strip = text => text.replace(/^import [\s\S]*?from .*$/gm, '').replace(/^export /gm, '')
  const tokens = common('UiSurfaceTokens').match(/^export const DRAWER_\w+ = [\d.]+;$/gm).join('\n')
  const methods = ['listPaneWidth', 'beginDrawerResize', 'dragDrawerResize', 'cancelDrawerResize', 'saveDrawerWidth', 'setDrawer',
    'handleAreaChange'].map(name => {
    const start = source.indexOf('  private ' + name + '(')
    assert.notEqual(start, -1, name)
    return source.slice(start, source.indexOf('\n  }', start) + 4)
  }).join('\n')
  const saved = []
  let page
  const services = { instance: { readingAppearance: { setDrawerWidth: async width => { saved.push(width); page.drawerPreferredWidth = width } } } }
  const api = Function('AppServices', 'uiAnimateState', 'AppStorage', 'DRAWER_RIGHT_KEY', stripTypeScriptTypes(strip(tokens) + '\n' +
    strip(common('TaskDrawer')) + 'class Page {' + methods + '}') +
    ';return {Page,drawerMinWidth,drawerMaxWidth,drawerWidth,drawerRailStart,drawerRailOverScrim,DRAWER_SCRIM_MIN}')(
    services, (_, apply) => apply(), { get: () => false }, 'cindyDrawerRight')
  page = Object.assign(new api.Page(), { viewportWidth: 800, viewportHeight: 900, viewportOriginX: 0, viewportOriginY: 0,
    drawerRight: false, drawerPreferredWidth: 0, drawerResizing: false, drawerProgress: 1,
    foregroundWidth() { return this.viewportWidth }, getUIContext() {}, splitLayoutEnabled: () => false,
    refreshSafeWindowMetrics() {}, handleSplitLayoutChange() {} })
  const resizeWindow = width => page.handleAreaChange({}, { width, height: 900, globalPosition: { x: 0, y: 0 } })
  return { ...api, page, saved, resizeWindow }
}

test('drawer width stays between its default and a limit that keeps the scrim tappable', () => {
  const { drawerMinWidth, drawerMaxWidth, drawerWidth, drawerRailStart, drawerRailOverScrim, DRAWER_SCRIM_MIN } = drawerResizeFixture()
  assert.deepEqual([320, 360, 390, 800].map(drawerMinWidth), [272, 306, 320, 320])
  assert.deepEqual([320, 360, 390, 600, 604, 800].map(drawerMaxWidth), [276, 316, 346, 556, 560, 560])
  assert.deepEqual([0, 100, 380, 900].map(value => drawerWidth(800, value)), [320, 320, 380, 560])
  for (let width = 300; width <= 1200; width++) assert.ok(width - drawerMaxWidth(width) >= DRAWER_SCRIM_MIN, String(width))
  assert.deepEqual([drawerRailStart(800, 320, false), drawerRailStart(800, 320, true)], [312, 464])
  assert.deepEqual([[4, false], [20, false], [4, true], [20, true]].map(args => drawerRailOverScrim(...args)), [false, true, true, false])
})

test('dragging follows the finger on either side, saves once on release and never moves the drawer progress', () => {
  for (const right of [false, true]) {
    const { page, saved } = drawerResizeFixture()
    const outward = right ? -1 : 1
    page.drawerRight = right
    page.beginDrawerResize()
    page.dragDrawerResize(outward * 40, false)
    assert.equal(page.listPaneWidth(), 360)
    page.dragDrawerResize(outward * 500, false)
    assert.equal(page.listPaneWidth(), 560)
    page.dragDrawerResize(outward * -500, false)
    assert.equal(page.listPaneWidth(), 320)
    assert.deepEqual(saved, [])
    page.dragDrawerResize(outward * 60, true)
    assert.deepEqual(saved, [380])
    assert.equal(page.listPaneWidth(), 380)
    assert.equal(page.drawerProgress, 1)
    page.dragDrawerResize(outward * 90, false)
    assert.equal(page.listPaneWidth(), 380)
  }
})

test('a cancelled, closed or interrupted drag returns to the width before it without saving', () => {
  const { page, saved, resizeWindow } = drawerResizeFixture()
  page.drawerPreferredWidth = 400
  const interruptions = [() => page.cancelDrawerResize(), () => page.setDrawer(false), () => resizeWindow(900)]
  for (const interrupt of interruptions) {
    page.beginDrawerResize()
    page.dragDrawerResize(-50, false)
    assert.equal(page.listPaneWidth(), 350)
    interrupt()
    assert.equal(page.listPaneWidth(), 400)
    page.dragDrawerResize(-50, true)
    assert.equal(page.listPaneWidth(), 400)
  }
  assert.deepEqual(saved, [])
})

test('folding or rotating only limits the shown width and keeps the remembered one', () => {
  const { page, saved, resizeWindow } = drawerResizeFixture()
  page.drawerPreferredWidth = 410
  resizeWindow(360)
  assert.equal(page.listPaneWidth(), 316)
  page.beginDrawerResize()
  page.dragDrawerResize(80, true)
  assert.equal(page.listPaneWidth(), 316)
  assert.deepEqual(saved, [])
  resizeWindow(800)
  assert.equal(page.listPaneWidth(), 410)
  assert.equal(page.drawerPreferredWidth, 410)
})

test('the collapsed in-progress summary names only project tasks and prefers the project alias', () => {
  const start = source.indexOf('  private workingProjects(')
  const method = source.slice(start, source.indexOf('\n  }', start) + 4)
  const sessionProjectDirectory = session => session.projectDir || session.workingDir
  const aliases = { '/code/alpha': 'Launch' }
  const Home = Function('AppServices', 'sessionProjectDirectory', 'taskProjectName', stripTypeScriptTypes('class Home {' + method + '}') + ';return Home')(
    { instance: { taskProjectAliases: { resolve: (_device, [session]) => aliases[sessionProjectDirectory(session)] ?? '' } } },
    sessionProjectDirectory, path => path.split('/').at(-1))
  const row = (workspaceKind, workingDir, projectDir = '', extra = {}) =>
    ({ deviceId: 'pc', session: { workspaceKind, workingDir, projectDir, ...extra } })
  const summary = (...rows) => new Home().workingProjects({ rows })
  const chat = row('dialogue', '/chats/01f13309-8f6b-43c1-9d1e-000000000000')
  assert.equal(summary(chat, row('project', '')), '')
  assert.equal(summary(chat, row('project', '/code/beta'), row('project', '/worktrees/x', '/code/beta')), 'beta')
  assert.equal(summary(row('project', '/code/alpha'), row('project', '/code/beta', '', { source: 'scheduler' })), 'Launch · beta')
  assert.equal(summary(...['a', 'b', 'c', 'd'].map(name => row('project', '/code/' + name))), 'a · b · c…')
})

test('cold start restores a cached companion without waiting for the computer',async()=>{
  const {page,prefs}=homeStartup()
  prefs.rememberView('user','B','bot')
  page.devices[0].online=false
  page.teammateSessionKeys.add('B:bot')
  await page.restoreLastView()
  assert.equal(page.selectedTaskKey(),'B:bot')
})

test('a late computer restores missing companion metadata once unless the user left Hello',async()=>{
  for(const left of [false,true]){
    const {page,prefs,app}=homeStartup()
    prefs.rememberView('user','B','bot')
    page.devices[0].online=false
    let reads=0
    app.tasks.loadSession=async()=>{reads++;return {status:'active',id:'bot'}}
    await page.restoreLastView()
    assert.equal(reads,0)
    page.helloTouched=left
    page.devices[0].online=true
    await Promise.all([page.restoreTaskWhenReady?.(),page.restoreTaskWhenReady?.()])
    assert.equal(reads,left?0:1)
    assert.equal(page.selectedTaskKey(),left?'':'B:bot')
  }
})

test('cold start uses the account roster snapshot even before the drawer has rendered',async()=>{
  const {page,prefs,app}=homeStartup()
  prefs.rememberView('user','B','bot')
  app.teammateDisplay=()=>({read:()=>[{deviceId:'B',session:{id:'bot'}}]})
  app.client.getStatus=()=> 'connecting'
  await page.restoreLastView()
  assert.equal(page.selectedTaskKey(),'B:bot')
})

test('a connected relay waits for the device link and a confirmed missing session ends restoration',async()=>{
  const {page,prefs,app}=homeStartup()
  prefs.rememberView('user','B','bot')
  let linked=false,reads=0
  app.hasDeviceLink=()=>linked
  app.tasks.loadSession=async(d,id,source,missing)=>{reads++;missing()}
  await page.restoreLastView()
  assert.equal(reads,0)
  linked=true
  await page.restoreTaskWhenReady()
  assert.equal(reads,1)
  assert.equal(page.restoreTaskWhenReady,undefined)
  assert.equal(prefs.read().lastViewed.has('user'),false)
})

test('a relay switch resets directory revision without deleting the pending last visit',async()=>{
  const {page,prefs,app}=homeStartup()
  prefs.rememberView('user','B','bot')
  app.tasks.directoryRevision=8
  page.devices[0].online=false
  await page.restoreLastView()
  page.devices=[]
  app.tasks.directoryRevision=0
  await page.restoreTaskWhenReady()
  assert.deepEqual(prefs.read().lastViewed.get('user'),['B','bot'])
})

test('opening settings or usage cancels task restoration waiting on either transport',async()=>{
  for(const connecting of [false,true])for(const open of ['openSettings','openUsage']){
    const {page,prefs,app}=homeStartup()
    prefs.rememberView('user','B','bot')
    page.devices[0].online=false
    if(connecting)app.client.getStatus=()=> 'connecting'
    await page.restoreLastView()
    page[open]()
    page.moduleRequest=null
    assert.equal(page.restoreTaskWhenReady,undefined)
    assert.equal(page.restoreOnOnline,undefined)
  }
})

test('closing settings before an in-flight metadata read resolves does not switch the underlying page',async()=>{
  const {page,prefs,app}=homeStartup()
  prefs.rememberView('user','B','bot')
  const metadata=Promise.withResolvers()
  app.tasks.loadSession=()=>metadata.promise
  const opening=page.restoreLastView()
  await new Promise(setImmediate)
  page.openSettings()
  page.moduleRequest=null
  metadata.resolve({status:'active',id:'bot'})
  await opening
  assert.equal(page.selectedTaskKey(),'')
  assert.equal(page.helloVisible(),true)
})

test('abnormal launch clears only this account’s task, companion and group history but keeps notification targets', async () => {
  for (const kind of ['group','companion','task']) {
    const {app,page,prefs,read,roundTrip}=homeStartup()
    prefs.rememberView('other','C','untouched')
    prefs.rememberGroupView('other','C','untouchedRoom')
    prefs.rememberView('user','B','last')
    if (kind==='group') prefs.rememberGroupView('user','','room')
    if (kind==='companion') page.teammateSessionKeys.add('B:last')
    app.skipLastViewRestore=true
    await page.restoreLastView()
    assert.equal(page.selectedTaskKey(),'')
    assert.equal(page.chatDetailRequest,null)
    assert.equal(page.helloVisible(),true)
    assert.equal(app.skipLastViewRestore,false)
    roundTrip()
    page.startupPending=true
    await page.restoreLastView()
    assert.equal(page.helloVisible(),true)
    assert.deepEqual(prefs.read().lastViewed.get('other'),['C','untouched'])
    assert.deepEqual(prefs.read().lastGroupViewed.get('other'),['C','untouchedRoom'])
    const code=read('pages/TaskListPage')
    const open=['tryOpenPendingDeepLink','linkedDevice','openTargetTask','showTargetTask'].map(name=>{
      const start=code.indexOf('  private '+name+'(')
      return code.slice(start,code.indexOf('\n  }',start)+4)
    }).join('\n')
    const Home=Function('AppServices','residentTaskPaneKey',stripTypeScriptTypes('class Home {'+open+'}')+';return Home')({instance:app},(...key)=>JSON.stringify(key))
    Object.assign(app,{skipLastViewRestore:true,providerShareLinks:{takePresentation:()=>false},hasGiftUri:()=>false,
      consumeSharedTaskOpen:()=>null,consumeModuleInvitation:()=>null,hasPendingRelayLink:()=>false,
      peekPendingDeepLink:()=>({deviceId:'B',sessionId:'first',messageClientId:'target'}),consumePendingDeepLink(){}})
    app.tasks.getSessions=()=>page.entries.map(row=>row.session)
    Object.assign(page,{tryOpenUsageCard(){},showSelectedTask(){},persistPreferences(){},selectedDeviceId:'',beginTarget(){},restingPane:'',residentAccountEpoch:1,
      expandedAuxByPane:new Map(),visibleTeammates:[],linkedDevice:Home.prototype.linkedDevice,openTargetTask:Home.prototype.openTargetTask,showTargetTask:Home.prototype.showTargetTask})
    Home.prototype.tryOpenPendingDeepLink.call(page)
    assert.equal(page.selectedTaskKey(),'B:first')
  }
})

test('only crashes and freezes block automatic last view restore', () => {
  const {read}=homeStartup()
  const ability=read('entryability/EntryAbility')
  const body=ability.slice(ability.indexOf('  onCreate('),ability.indexOf('    BackgroundUpload.context'))
  const LastExitReason={UNKNOWN:0,ABILITY_NOT_RESPONDING:1,NORMAL:2,CPP_CRASH:3,JS_ERROR:4,APP_FREEZE:5,PERFORMANCE_CONTROL:6,RESOURCE_CONTROL:7,UPGRADE:8,USER_REQUEST:9,SIGNAL:10}
  const app={}
  const launch=Function('AbilityConstant','AppServices',stripTypeScriptTypes('class Entry {'+body+'}}')+';return new Entry()')({LastExitReason},{instance:app})
  for(const lastExitReason of Object.values(LastExitReason)) {
    launch.onCreate({}, {lastExitReason})
    assert.equal(app.skipLastViewRestore,[1,3,4,5].includes(lastExitReason))
  }
})
