import assert from 'node:assert/strict'
import test from 'node:test'
import { readFileSync, readdirSync } from 'node:fs'
import { stripTypeScriptTypes } from 'node:module'
const dir = new URL('../entry/src/main/ets/pages/', import.meta.url)
const source = readFileSync(new URL('TaskPage.ets', dir),'utf8')
const readingFields = ['questionReadingSection', 'questionLocatePending'].map(name =>
  source.match(new RegExp(`^  (?:@State )?(private ${name}: [^\n]+)$`, 'm'))[1]).join('\n')
const methods = readingFields + '\n' + ['renderAnchorKey','renderItemContainsAnchor','renderItemIndexContainingAnchor','openingListIndex','followResizedTail','armReadingCorrection','restoreWidthAnchor','mountReadingList','readingRect','updateReadingHeight','handleReadingScroll','handleMessageAreaChange','restoreReadingFollow','positionMessagesAfterRefresh','positionOpeningMessages','scrollToBottomOnce','saveReadingPosition','nearReadingEnd','handleListTouch','isCurrentPageLifecycle','holdOrAnchorLatestReply','followLatestSoon','takeOverTailAfterSend','jumpToLatest','closeQuestionReading','splitFullScreenInputKeyboardVisible'].map(name => {
  const i = source.indexOf('  private ' + name + '(')
  assert.notEqual(i,-1)
  return source.slice(i,source.indexOf('\n  }',i)+4)
}).join('\n')
const retention=readFileSync(new URL('../core/messages/MessageRetentionPolicy.ets',dir),'utf8')
const protectedRow=retention.slice(retention.indexOf('export function isProtectedMessageRow'),retention.indexOf('export function hasProtectedMessageRow')).replace('export ','')
const positions = protectedRow+readFileSync(new URL('TaskReadingPosition.ets',dir),'utf8').replace(/^import .*\n/gm,'').replace(/^export /gm,'')
const {Page,RecentTaskReadingPositions,taskReadingTail} = Function('ScrollState','ScrollSource','residentPaneAllowsPositioning','firstVisibleMessageRenderIndex','ScrollAlign','LengthMetrics','setTimeout','TouchType','historyWorkSummary','readStr','readNum',stripTypeScriptTypes(readFileSync(new URL('../components/common/UiSurfaceTokens.ets', dir), 'utf8').match(/const CONVERSATION_LIST_TOP_INSET = [0-9]+;/)[0]+positions+'\nclass Page {'+methods+'}')+';return {Page,RecentTaskReadingPositions,taskReadingTail}')(
  {Idle:0},{SCROLLER:6,SCROLLER_ANIMATION:7},(active,pending)=>active&&!pending,(_header,start)=>start,{START:'start'},{vp:y=>y},fn=>fn(),{Down:'down',Move:'move',Up:'up'},
  row=>row.agentMeta?.historyWork??{},(row,key)=>row[key]??'',(row,key,fallback)=>row[key]??fallback)
const scaffoldSource = readFileSync(new URL('../components/ConversationScaffold.ets',dir),'utf8')
const resizeMethod = scaffoldSource.match(/^  private messageAreaChanged[\s\S]+?^  \}/m)[0]
const makeResizeScaffold = Function(stripTypeScriptTypes(`class Scaffold { ${resizeMethod} }`)+';return () => new Scaffold()')()
function resizeMessageArea(page, area) {
  const scaffold=Object.assign(makeResizeScaffold(),{
    onMessageAreaChange: (oldArea,newArea)=>page.handleMessageAreaChange(oldArea,newArea),
    onFollowLatest: ()=>page.followLatestSoon(),
  })
  scaffold.messageAreaChanged({},area)
}
const scrollState = readFileSync(new URL('TaskScrollState.ets', dir), 'utf8')
const SendTailFollow = Function(stripTypeScriptTypes(scrollState.slice(scrollState.indexOf('export class SendTailFollow')).replace('export ', '')) + ';return SendTailFollow')()
const tailOf = rows => taskReadingTail(rows.map(row=>typeof row==='string'?{id:row,clientId:row}:row))
function page(cache, rows, visit=1) {
  const p=new Page(), moves=[]
  Object.assign(p,{readMessageListMounted:true,tableColumnWidthCache:new Map(),sendTail:new SendTailFollow(),paneActive:true,items:rows,readingPosition:cache.open('account','device','task',visit,'lead'),initialScrollGeneration:1,followScrollGeneration:0,
    sessionOpenResolved:false,initialScrolled:false,followingLatest:true,visibleStartIndex:0,visibleEndIndex:1,
    messageListTopGap:()=>16,renderAnchorKey:row=>row,renderItemIndexContainingAnchor:key=>p.items.indexOf(key),renderListIndex:i=>i,
    bottomSentinelListIndex:()=>p.items.length,attemptAutoLoadEarlier:()=>{},followLatestSoon:()=>moves.push(p.items.at(-1)),listScroller:{getItemRect:()=>({y:-10}),scrollToIndex:i=>moves.push(p.items[i])}})
  Object.defineProperty(p,'readingTail',{configurable:true,get:()=>tailOf(p.items)})
  p.restoreReadingPending=!!p.readingPosition.anchor
  return {p,moves}
}
const history=['old','middle','past-tail']
test('cold disk cache seeks its tail before open resolves, then follows the authoritative window',()=>{
  const {p,moves}=page(new RecentTaskReadingPositions(),history);p.positionMessagesAfterRefresh(false)
  p.items=Array.from({length:100},(_,i)=>'new-'+i);p.positionMessagesAfterRefresh(true)
  assert.deepEqual(moves,['past-tail','new-99'])
})
for(const [label,atEnd,newTail,want] of [['near bottom',true,false,'past-tail'],['actively reopening history',false,false,'past-tail'],['one new arrival while away',false,true,'new']]) {
  test(label,()=>{
    const cache=new RecentTaskReadingPositions();const previous=page(cache,history).p
    Object.assign(previous,{initialScrolled:true,followingLatest:false,historyReviewIntent:true});
    if(atEnd){previous.messageAreaHeight=200;previous.listScroller.getItemRect=()=>({y:220,height:1})}
    previous.saveReadingPosition()
    const {p,moves}=page(cache,newTail?[...history,'new']:history,2)
    p.sessionOpenResolved=true;p.positionMessagesAfterRefresh(false);assert.deepEqual(moves,[want]);assert.equal(p.hasNewMessages,false)
  })
}
test('anchor missing from authoritative window returns to latest; an explicit target takes precedence',()=>{
  const cache=new RecentTaskReadingPositions();cache.open('account','device','task',1,'lead').anchor='missing'
  const {p,moves}=page(cache,history);p.sessionOpenResolved=true;p.positionMessagesAfterRefresh(false);assert.deepEqual(moves,['past-tail'])
  const next=page(cache,history);next.p.readingPosition.target='middle';next.p.focusMessageTarget=()=>next.moves.push('middle');next.p.positionMessagesAfterRefresh(false);assert.deepEqual(next.moves,['middle'])
})

test('a historical bookmark visible in the disk preview disappears in the new authoritative window',()=>{
  const cache=new RecentTaskReadingPositions();cache.open('account','device','task',1,'lead').anchor='old'
  const {p,moves}=page(cache,history);p.positionMessagesAfterRefresh(false)
  p.items=['last-100','latest'];p.sessionOpenResolved=true;p.positionMessagesAfterRefresh(true)
  assert.deepEqual(moves,['old','latest']);assert.equal(p.followingLatest,true)
})


test('panel return preserves the reading anchor when new content is confirmed',()=>{
  const cache=new RecentTaskReadingPositions();const previous=page(cache,history).p
  Object.assign(previous,{initialScrolled:true,followingLatest:false,historyReviewIntent:true});previous.saveReadingPosition()
  const {p,moves}=page(cache,['old','middle']);p.positionMessagesAfterRefresh(false)
  Object.assign(p,{sessionOpenResolved:true,loadFailed:true,items:[...history,'new']});p.positionMessagesAfterRefresh(true)
  assert.deepEqual(moves,['old'])
  p.loadFailed=false;p.positionMessagesAfterRefresh(false)
  assert.deepEqual(moves,['old']);assert.equal(p.followingLatest,false)
})

test('a persisted id for the same source message does not invalidate the bookmark',()=>{
  const cache=new RecentTaskReadingPositions();const position=cache.open('account','device','task',1,'lead')
  position.anchor='old';position.tail=tailOf([{id:'live-1',clientId:'message-1'}])
  const {p,moves}=page(cache,history)
  Object.defineProperty(p,'readingTail',{get:()=>tailOf([{id:'stored-1',clientId:'message-1'}])})
  p.sessionOpenResolved=true;p.positionMessagesAfterRefresh(false)
  assert.deepEqual(moves,['old'])
})

test('a collapsed work endpoint becoming a detailed row does not change the reading position',()=>{
  const cache=new RecentTaskReadingPositions();const position=cache.open('account','device','task',1,'lead')
  position.anchor='old';position.tail=tailOf([{id:'history-work:phase',clientId:'history-work:phase',
    agentMeta:{historyWork:{key:'phase',firstMessageId:'start',lastMessageId:'persisted-tail',messageCount:3}}}])
  const {p,moves}=page(cache,history)
  Object.defineProperty(p,'readingTail',{get:()=>tailOf([{id:'persisted-tail',clientId:'detail-tail'}])})
  p.sessionOpenResolved=true;p.positionMessagesAfterRefresh(false)
  assert.deepEqual(moves,['old'])
})


test('a gesture on the cached view wins over the late opening refresh',()=>{
  const cache=new RecentTaskReadingPositions();const previous=page(cache,history).p
  Object.assign(previous,{initialScrolled:true,followingLatest:false,historyReviewIntent:true});previous.saveReadingPosition()
  const {p,moves}=page(cache,history);p.positionMessagesAfterRefresh(false)
  p.handleListTouch({type:'down',changedTouches:[{displayY:50}]})
  p.handleListTouch({type:'move',changedTouches:[{displayY:70}]})
  Object.assign(p,{sessionOpenResolved:true,items:[...history,'new']});p.positionMessagesAfterRefresh(true)
  p.handleListTouch({type:'up',changedTouches:[{displayY:70}]})
  assert.deepEqual(moves,['old']);assert.equal(p.hasNewMessages,true)
})

test('latest-reply retries skip stale panes and can recover when either geometry read loses its controller', () => {
  const callbacks = []
  const scroll = readFileSync(new URL('TaskScrollState.ets', dir), 'utf8')
  const helpers = scroll.slice(scroll.indexOf('export function replyQuestionIndex')).replaceAll('export ', '')
  const FollowPage = Function('residentPaneAllowsPositioning', 'canFollowLatest', 'ScrollAlign', 'LengthMetrics',
    'setTimeout', 'FOLLOW_LATEST_RETRY_DELAYS',
    stripTypeScriptTypes(helpers + 'class FollowPage {' + methods + '}') + ';return FollowPage')(
    (active, pending) => active && !pending, (following, touching, loading, hasContent) =>
      following && !touching && !loading && hasContent, { START: 'start', END: 'end' },
    { vp: value => value }, callback => callbacks.push(callback), [24, 80, 180])
  const pane = new FollowPage(), moves = []
  let reads = 0, detachOn = 1
  Object.assign(pane, { sendTail: new SendTailFollow(), paneActive: true, paneResumePending: false, pageLifecycleGeneration: 1,
    initialScrollGeneration: 1, followScrollGeneration: 1, followingLatest: true, messageAreaHeight: 400,
    readMessageListMounted: true, items: [
      { type: 'message', kind: 'assistant', key: 'first' }, { type: 'message', kind: 'assistant', key: 'second' },
    ], queueBubbles: [], latestAnchorableReply: () => 0, renderListIndex: i => i, bottomSentinelListIndex: () => 2,
    listScroller: { getItemRect: () => {
      reads += 1
      if (reads === detachOn) throw new Error('Controller not bound to component.')
      return { height: 250 }
    }, scrollToIndex: (_index, _animation, align) => moves.push(align) },
  })
  pane.followLatestSoon()
  callbacks.shift()()
  assert.deepEqual(moves, ['end'])
  assert.equal(pane.anchoredReplyKey, '')
  detachOn = 3
  callbacks.shift()()
  assert.deepEqual(moves, ['end', 'end'])
  assert.equal(pane.anchoredReplyKey, '')
  callbacks.shift()()
  assert.deepEqual(moves, ['end', 'end', 'start'])
  assert.equal(pane.anchoredReplyKey, 'first')
  pane.anchoredReplyKey = ''
  pane.followLatestSoon()
  pane.pageLifecycleGeneration += 1
  const priorReads = reads
  callbacks.splice(0).forEach(callback => callback())
  assert.equal(reads, priorReads)
  assert.deepEqual(moves, ['end', 'end', 'start'])
})

test('an accepted send stays at the tail past the old reply and anchors its own long reply', () => {
  const helpers = scrollState.slice(scrollState.indexOf('export function latestTurnReplyIndex')).replaceAll('export ', '')
  const callbacks = []
  const Pane = Function('residentPaneAllowsPositioning', 'canFollowLatest', 'ScrollAlign', 'LengthMetrics',
    'setTimeout', 'FOLLOW_LATEST_RETRY_DELAYS',
    stripTypeScriptTypes(helpers + 'class Pane {' + methods + '}') + ';return Pane')(
    () => true, () => true, { START: 'start', END: 'end' }, { vp: value => value },
    callback => callbacks.push(callback), [24])
  const user = key => ({ type: 'message', kind: 'user', key, body: 'x'.repeat(100), images: [], files: [], message: { clientId: key } })
  const reply = key => ({ type: 'message', kind: 'assistant', key })
  const moves = [], sendTail = new SendTailFollow()
  const pane = Object.assign(new Pane(), { sendTail, paneActive: true, pageLifecycleGeneration: 1, initialScrollGeneration: 1,
    followScrollGeneration: 1, followingLatest: true, messageAreaHeight: 400, readMessageListMounted: true,
    items: [user('before'), reply('old'), user('sent')], queueBubbles: [], latestAnchorableReply: () => pane.items.findLastIndex(row => row.kind === 'assistant'),
    renderListIndex: i => i, bottomSentinelListIndex: () => pane.items.length,
    listScroller: { getItemRect: () => ({ height: 800 }), scrollToIndex: (index, _animation, align) => moves.push([index, align]) } })
  const follow = () => { pane.followLatestSoon(); callbacks.splice(0).forEach(callback => callback()) }
  sendTail.accepted('sent', 'old')
  follow()
  assert.deepEqual(moves, [[3, 'end']])
  pane.items.push(reply('new'))
  follow()
  assert.equal(sendTail.active, false)
  assert.deepEqual(moves.at(-1), [3, 'start'])
  moves.length = 0
  pane.readingPosition = {}
  pane.items[3].body = 'long reply'
  pane.items[3].orcaCard = null
  pane.takeOverTailAfterSend('sent')
  callbacks.splice(0).forEach(callback => callback())
  assert.equal(sendTail.active, false)
  assert.deepEqual(moves, [[3, 'start']])
  pane.jumpToLatest()
  assert.deepEqual(moves.at(-1), [4, 'end'])
})

test('a recycled question cannot pull a measured long answer to the bottom', () => {
  const scroll = readFileSync(new URL('TaskScrollState.ets', dir), 'utf8')
  const helpers = scroll.slice(scroll.indexOf('export function replyQuestionIndex')).replaceAll('export ', '')
  const Pane = Function('ScrollAlign', 'LengthMetrics', stripTypeScriptTypes(helpers + 'class Pane {' + methods + '}') + ';return Pane')({ START: 'start' }, { vp: n => n })
  for (const body of ['short', 'x'.repeat(100)]) {
    const moves = []
    const pane = Object.assign(new Pane(), { readMessageListMounted: true, messageAreaHeight: 450,
      items: [{ type: 'message', kind: 'user', body, images: [], files: [] }, { type: 'message', kind: 'assistant', key: 'answer' }],
      latestAnchorableReply: () => 1, renderListIndex: i => i, listScroller: {
        getItemRect(i) { if (!i) throw new Error('not laid out'); return { height: 800 } },
        scrollToIndex(i) { moves.push(i) }
      } })
    assert.equal(pane.holdOrAnchorLatestReply(), true)
    assert.deepEqual(moves, [body === 'short' ? 0 : 1])
  }
})

test('a fold or panel return keeps the visit while switching tasks and workers starts at the tail',()=>{
  const cache=new RecentTaskReadingPositions()
  const previous=page(cache,history).p
  Object.assign(previous,{initialScrolled:true,followingLatest:false,historyReviewIntent:true})
  previous.saveReadingPosition()
  const folded=page(cache,[...history,'new'])
  folded.p.sessionOpenResolved=true
  folded.p.positionMessagesAfterRefresh(false)
  assert.deepEqual(folded.moves,['old'])
  assert.equal(folded.p.hasNewMessages,true)
  for(const pane of ['worker','side']){
    cache.open('account','device','a',1,pane).anchor='old'
    assert.equal(cache.open('account','device','a',1,pane).anchor,'old')
    assert.equal(cache.open('account','device','b',1,pane).anchor,'')
    assert.equal(cache.open('account','device','a',1,pane).anchor,'')
  }
  assert.equal(cache.open('account','device','task',2,'lead').anchor,'')
})

test('shared history opens one page, retains local rows and pages without missing or repeating messages',()=>{
  const cache=new RecentTaskReadingPositions()
  const position=cache.open('account','device','task',1,'lead')
  const rows=Array.from({length:245},(_,i)=>({id:String(i)}))
  rows[1].localOnly=true
  rows[3].isStreaming=true
  const visible=()=>position.visible(rows,80,true).map(row=>row.id)
  assert.deepEqual(visible(),['1','3',...rows.slice(-80).map(row=>row.id)])
  rows.push({id:'245'})
  for(const start of [85,5,0]){
    position.revealEarlier(80)
    assert.deepEqual(visible(),rows.filter((r,i)=>i>=start||r.localOnly||r.isStreaming).map(r=>r.id))
  }
  assert.equal(position.hidden,0)
  assert.equal(rows.length,246)
})

test('opening compacts only an exclusive window and retains local rows',()=>{
 const store=readFileSync(new URL('../core/messages/MessageStore.ets',dir),'utf8')
 const methods=['prepareLatestWindow','compactSessionWindowOnLeave'].map(name=>{
  const start=store.search(new RegExp('  (?:private )?'+name+'\\('))
  return store.slice(start,store.indexOf('\n  }',start)+4)
 }).join('\n')
 const trim=retention.slice(retention.indexOf('export function trimMessageWindow')).replace('export ','')
 const Store=Function('HISTORY_PAGE_LIMIT',stripTypeScriptTypes(
  protectedRow+trim+'class Store{'+methods+'}')+';return Store;')(80)
 const rows=Array.from({length:241},(_,i)=>({id:String(i)}))
 rows[1].localOnly=true
 const key=JSON.stringify(['pc','task'])
 const state=Object.assign(new Store(),{cachedDeviceBySession:new Map([['task','pc']]),subscribed:new Map(),
  residentCacheLeases:new Map([[1,key],[2,key]]),messagesBySession:new Map([['task',rows]]),
  pendingStreamingProjectionKeysBySession:new Map(),historyCoverageBySession:new Map(),hasMoreBySession:new Map(),
  projectedHistoryGaps:new Map()})
 state.prepareLatestWindow('pc','task',1)
 assert.equal(state.messagesBySession.get('task'),rows)
 state.residentCacheLeases.delete(2)
 state.prepareLatestWindow('pc','task',1)
 const latest=state.messagesBySession.get('task')
 assert.equal(latest.length,80)
 assert.equal(latest[0],rows[1])
 assert.equal(latest[1].id,'162')
 assert.equal(state.hasMoreBySession.get('task'),true)
 assert.deepEqual([...rows.slice(0,162).filter(row=>!row.localOnly),...latest.slice(1)],rows.filter(row=>!row.localOnly))
})

test('a confirmed short window keeps its first row as arrivals cross the page limit',()=>{
  const cache=new RecentTaskReadingPositions()
  const rows=Array.from({length:150},(_,i)=>({id:String(i),clientId:'c'+i}))
  const position=cache.open('account','device','task',1,'lead')
  assert.equal(position.visible(rows.slice(0,70),80,true).length,70)
  assert.deepEqual(position.visible(rows,80,true),rows)
  const preview=cache.open('account','device','task',2,'lead')
  preview.visible(rows.slice(0,70),80,false)
  assert.deepEqual(preview.visible(rows,80,true),rows.slice(-80))
})

test('paging and live-to-stored replacements preserve the boundary and update its stored cursor',()=>{
  const position=new RecentTaskReadingPositions().open('account','device','task',1,'lead')
  const rows=Array.from({length:245},(_,i)=>({id:'live-'+i,clientId:'c'+i}))
  position.visible(rows,80,true)
  position.revealEarlier(80)
  rows[85]={id:'stored-85',clientId:'c85'}
  assert.equal(position.visible(rows,80,true).length,160)
  assert.equal(position.firstId,'stored-85')
  position.revealEarlier(80)
  assert.equal(position.visible(rows,80,true).length,240)
  rows[5]={id:'stored-5',clientId:'c5'}
  assert.deepEqual(position.visible(rows,80,true),rows.slice(5))
  assert.equal(position.firstId,'stored-5')
})

test('hiding a long answer preserves its opening and partially read offset on resume',()=>{
 for(const [anchored,y] of [[true,16],[false,-340]]){
  const cache=new RecentTaskReadingPositions()
  const previous=page(cache,history).p
  Object.assign(previous,{initialScrolled:true,followingLatest:anchored,anchoredReplyKey:anchored?'reply':'',historyReviewIntent:false})
  previous.listScroller.getItemRect=i=>i===0?{y,height:1300}:{y:0,height:0}
  previous.saveReadingPosition()
  const {p,moves}=page(cache,history)
  p.sessionOpenResolved=true
  p.positionMessagesAfterRefresh(false)
  assert.deepEqual(moves,['old'])
  assert.equal(p.readingPosition.offset,y)
  assert.equal(p.followingLatest,anchored)
 }
})

test('fold handoff saves the viewport without replaying a message target on reselect',()=>{
 const start=source.indexOf('  splitReadingMessage(')
 const Content=Function('firstVisibleMessageRenderIndex',stripTypeScriptTypes('class Content{'+source.slice(start,source.indexOf('\n  }',start)+4)+'}')+';return Content;')(()=>0)
 let saves=0
 const content=Object.assign(new Content(),{paneActive:true,items:[{type:'message',message:{clientId:'old'}}],
  followingLatest:false,readingPosition:{target:''},saveReadingPosition(){saves++}})
 const snapshot={readingVisit:1,sideMessage:content.splitReadingMessage()}
 assert.equal(snapshot.sideMessage,'')
 assert.equal(saves,1)
 content.readingPosition.target='pending'
 assert.equal(content.splitReadingMessage(),'pending')
})

test('pending split targets belong to one visit and are consumed once per pane',()=>{
 const start=source.indexOf('  private takeSplitMessage(')
 const Detail=Function(stripTypeScriptTypes('class Detail{'+source.slice(start,source.indexOf('\n  }',start)+4)+'}')+';return Detail;')()
 for(const [pane,field] of [['lead','leadMessageClientId'],['worker','workerMessageClientId'],['side','sideMessage']]){
  const snapshot={readingVisit:7,workerId:'member',sideId:'member',[field]:'pending'}
  const page=Object.assign(new Detail(),{initialPresentation:snapshot,paneMessageRevision:7})
  const cache=new RecentTaskReadingPositions()
  const initial=cache.open('a','d','s',7,pane)
  initial.begin(page.takeSplitMessage(pane,'member'))
  assert.equal(initial.target,'pending')
  page.paneMessageRevision=0
  assert.equal(page.takeSplitMessage(pane,'member'),'')
  page.paneMessageRevision=7
  const resumed=cache.open('a','d','s',7,pane)
  resumed.begin(page.takeSplitMessage(pane,'member'))
  assert.equal(resumed.target,'pending')
  resumed.target=''
  page.initialPresentation=structuredClone(snapshot)
  resumed.begin(page.takeSplitMessage(pane,'member'))
  assert.equal(resumed.target,'')
  snapshot[field]='stale'
  page.paneMessageRevision=8
  assert.equal(page.takeSplitMessage(pane,'member'),'')
 }
})

test('activation and a new visit in either order retire the old target and use the first-opening rule once',()=>{
 const handlers=['onReadingVisitChanged','onPaneActiveChanged'].map(name=>{
  const i=source.indexOf('  private '+name+'(')
  return source.slice(i,source.indexOf('\n  }',i)+4)
 }).join('\n')
 const Content=Function('Page','AppServices',stripTypeScriptTypes('class Content extends Page{'+handlers+'}')+';return Content;')(
  Page,{instance:{isSharedTaskPeer:()=>false}})
 for(const activateFirst of [true,false]){
  const cache=new RecentTaskReadingPositions()
  const {p,moves}=page(cache,history)
  Object.setPrototypeOf(p,Content.prototype)
  Object.assign(p,{paneActive:false,detailMounted:true,initialLoadResolved:true,paneMessageRevision:1,
   paneMessageClientId:'',messageFocusGeneration:7,messageFocusLoadStarted:true,
   refreshCall(){},syncCallQuestion(){},loadBackgroundTasks(){},syncArchiveSelection(){},refreshNewSessionCreation(){},
   restoreComposerDraft(){},refreshItems(){this.positionMessagesAfterRefresh(false)},
   openReadingPosition(target){this.readingPosition=cache.open('account','device','task',this.paneMessageRevision,'lead')
    this.readingPosition.begin(target)
    this.restoreReadingPending=!!this.readingPosition.anchor}})
  p.readingPosition.anchor='old'
  p.readingPosition.target='old'
  const activate=()=>{p.paneActive=true;p.onPaneActiveChanged()}
  const select=()=>{p.paneMessageRevision=2;p.onReadingVisitChanged()}
  if(activateFirst){activate();select()}else{select();activate()}
  assert.deepEqual(moves,['past-tail'])
  assert.equal(p.messageFocusGeneration,8)
  assert.equal(p.messageFocusLoadStarted,false)
  p.paneResumePending=false
  p.sessionOpenResolved=true
  p.refreshItems()
  p.refreshItems()
  assert.deepEqual(moves,['past-tail'])
 }
})

test('projection stitching skips synthetic compact cards and preserves the server cursor without a real prefix',()=>{
 const store=readFileSync(new URL('../core/messages/MessageStore.ets',dir),'utf8')
 const adapter=readFileSync(new URL('../core/messages/HistoryViewAdapter.ets',dir),'utf8')
 const fn=(s,name)=>{const i=s.indexOf('function '+name+'(');return s.slice(i,s.indexOf('\n}',i)+2)}
 const method=store.indexOf('  private stitchProjectedHistory(')
 const projection=store.includes('function projectedPrefixCursor(')?fn(store,'projectedPrefixCursor'):''
 const Store=Function('readStr','readObj',stripTypeScriptTypes("const HISTORY_PLACEHOLDER_PREFIX='history-work:',OPTIMISTIC_ASK_ID_PREFIX='harmony-optimistic-ask:';"+
  fn(store,'isSyntheticMessageId')+fn(adapter,'projectedHistorySourceId')+fn(adapter,'projectedHistoryBoundary')+
  fn(adapter,'projectedHistoryPrefix')+fn(adapter,'projectedHistoryNeedsBridge')+projection+'class Store{'+
  store.slice(method,store.indexOf('\n  }',method)+4)+'}')+';return Store;')((obj,k)=>obj?.[k]??'',(obj,k)=>obj?.[k]??{})
 for(const [extra,want] of [[[],'7'],[[{id:'3'}],'3'],[[{id:'history-work:q',agentMeta:{historyWork:{firstMessageId:'2'}}}],'2']]){
  const prior=[{id:'harmony-system-compact:abc'},...extra,{id:'7'}]
  const s=Object.assign(new Store(),{projectedHistoryGaps:new Map([['task',{prior,hasMore:true}]]),historyViews:{replaceCursor(){}}})
  const result={items:[{id:'7'}],hasMore:true,projectionCursor:'7'}
  s.stitchProjectedHistory('pc','task',result)
  assert.equal(result.projectionCursor,want)
 }
})

test('a short confirmed first page hides older bridge rows until requested',()=>{
 const pos=new RecentTaskReadingPositions().open('a','d','s',1,'lead')
 const rows=Array.from({length:200},(_,i)=>({id:String(i),clientId:'c'+i}))
 pos.visible(rows.slice(-40),80,true)
 assert.deepEqual(pos.visible(rows,80,true),rows.slice(-40))
 pos.revealEarlier(80)
 assert.deepEqual(pos.visible(rows,80,true),rows.slice(-120))
})

test('an old page resolving or failing cannot change the next visit',async()=>{
 const start=source.indexOf('  private loadOlder(')
 const run=Function('AppServices','residentPaneAllowsPositioning','oldestMessageCursor','HISTORY_PAGE_LIMIT','firstVisibleMessageRenderIndex',
  stripTypeScriptTypes('class Content{'+source.slice(start,source.indexOf('\n  }',start)+4)+'}')+';return Content;')
 for(const failed of [false,true]){
  let resolvePage,rejectPage
  const request=new Promise((resolve,reject)=>{resolvePage=resolve;rejectPage=reject})
  const Content=run({instance:{messages:{getMessages:()=>history,loadOlder:()=>request}}},()=>true,()=>1,80,()=>-1)
  const cache=new RecentTaskReadingPositions()
  let renders=0
  const p=Object.assign(new Content(),{hasOlderMessages:true,sendTail:new SendTailFollow(),readingPosition:cache.open('a','d','s',1,'lead'),
   isCurrentPageLifecycle:()=>true,items:history,refreshItems(){renders++},attemptAutoLoadEarlier(){}})
  p.loadOlder()
  p.readingPosition=cache.open('a','d','s',2,'lead')
  p.loadingOlder=true
  if(failed)rejectPage(new Error('old'));else resolvePage(0)
  await new Promise(resolve=>setImmediate(resolve))
  assert.deepEqual([renders,p.loadingOlder],[0,true])
 }
})

test('a new long reply while away at the bottom uses normal opening placement',()=>{
 const cache=new RecentTaskReadingPositions()
 const p=page(cache,history).p
 Object.assign(p,{initialScrolled:true,followingLatest:true})
 p.saveReadingPosition()
 const resumed=page(cache,[...history,'long'])
 resumed.p.jumpToLatest=()=>resumed.moves.push('forced-end')
 resumed.p.sessionOpenResolved=true
 resumed.p.positionMessagesAfterRefresh(true)
 assert.deepEqual(resumed.moves,['long'])
})

for(const cached of [false,true]){
 test('a new turn leaves the reader at long reply A after '+(cached?'cached then confirmed':'confirmed')+' restore',()=>{
  const cache=new RecentTaskReadingPositions()
  const previous=page(cache,history).p
  Object.assign(previous,{initialScrolled:true,followingLatest:true,anchoredReplyKey:'A'})
  previous.saveReadingPosition()
  const {p,moves}=page(cache,history)
  p.latestAnchorableReply=()=>p.items.length-1
  if(cached) p.positionMessagesAfterRefresh(false)
  p.items=[...history,'question B','reply B']
  p.sessionOpenResolved=true
  p.positionMessagesAfterRefresh(true)
  assert.equal(p.followingLatest,false)
  p.positionMessagesAfterRefresh(false)
  assert.deepEqual(moves,['old'])
  assert.equal(p.anchoredReplyKey,'')
  assert.equal(p.hasNewMessages,true)
 })
}

test('component structs declare no accessors because ArkTS drops them from the compiled page',()=>{
 const root=new URL('../entry/src/main/ets/',import.meta.url)
 const found=[]
 for(const name of readdirSync(root,{recursive:true}).filter(name=>name.endsWith('.ets'))){
  const text=readFileSync(new URL(name,root),'utf8')
  for(const [struct] of text.matchAll(/^(?:export )?(?:default )?struct [\s\S]*?^}/gm)){
   for(const [accessor] of struct.matchAll(/^  (?:private |public )?(?:get|set) \w+\(/gm))found.push(name+accessor)
  }
 }
 assert.deepEqual(found,[])
})

test('mounted reading anchor keeps its measured origin and scales only across widths',()=>{
  for(const [width,height,want] of [[460,1000,0],[540,750,-100]]){
    const cache=new RecentTaskReadingPositions()
    const {p}=page(cache,history)
    Object.assign(p,{messageAreaWidth:460,initialScrolled:true,followingLatest:false})
    p.listScroller.getItemRect=i=>i===0?{y:-400,height:1000}:{y:0,height:0}
    p.saveReadingPosition()
    const {p:q,moves}=page(cache,history)
    q.messageAreaWidth=width
    q.listScroller.getItemRect=()=>({y:-400,height})
    let delta=0
    q.listScroller.scrollBy=(_,y)=>{delta+=y}
    q.positionMessagesAfterRefresh(false,history)
    assert.deepEqual(moves,[])
    assert.equal(delta,want)
  }
})

test('confirmed page repositions a cached long reply if its index or latest turn changed',()=>{
  const cached=[{key:'old'},{key:'A'}]
  for(const items of [[cached[1]],[...cached,{key:'B'},{key:'C'}],cached]){
    const {p,moves}=page(new RecentTaskReadingPositions(),items)
    Object.assign(p,{initialScrolled:true,sessionOpenResolved:true,anchoredReplyKey:'A',latestAnchorableReply:()=>items.length-1})
    p.positionMessagesAfterRefresh(items.length>2,cached)
    assert.deepEqual(moves,items===cached?[]:[items.at(-1)])
  }
})

test('unmounted or unbound list restores the saved inline offset exactly once on appearance',()=>{
  for(const mounted of [false,true]){
    const {p,moves}=page(new RecentTaskReadingPositions(),history)
    Object.assign(p.readingPosition,{anchor:'old',offset:-800})
    Object.assign(p,{restoreReadingPending:true,readMessageListMounted:mounted})
    p.listScroller.getItemRect=()=>{assert.ok(mounted);throw Object.assign(new Error(),{code:100004})}
    p.positionOpeningMessages()
    assert.deepEqual(moves,[])
    p.listScroller.getItemRect=()=>({y:-100,height:1500})
    p.listScroller.scrollBy=(_,y)=>moves.push(y)
    p.mountReadingList()
    p.mountReadingList()
    assert.deepEqual(moves,[700])
  }
})

test('same-width reply growth changes the scaling baseline and only user scrolling abandons it',()=>{
  const {p,moves}=page(new RecentTaskReadingPositions(),history)
  Object.assign(p,{followingLatest:false,messageAreaWidth:500,messageAreaHeight:600})
  Object.assign(p.readingPosition,{anchor:'old',offset:-800,rowHeight:1500,width:500})
  const rect={height:3000,y:-800}
  p.listScroller.getItemRect=()=>rect
  p.listScroller.scrollBy=(_,delta)=>moves.push(delta)
  p.updateReadingHeight()
  rect.height=3300
  resizeMessageArea(p,{width:460,height:600})
  p.handleReadingScroll(1,6)
  rect.height=3600
  resizeMessageArea(p,{width:420,height:600})
  p.handleReadingScroll(2,1)
  resizeMessageArea(p,{width:380,height:600})
  assert.deepEqual(moves,[80,160])
})

test('keyboard dismissal rechecks anchored replies and width changes preserve bottom intent',()=>{
  const {p,moves}=page(new RecentTaskReadingPositions(),[{key:'answer'}])
  Object.assign(p,{initialScrolled:true,anchoredReplyKey:'answer',messageAreaWidth:500,messageAreaHeight:600,latestAnchorableReply:()=>0})
  resizeMessageArea(p,{width:500,height:350})
  assert.equal(p.anchoredReplyKey,'answer')
  assert.equal(moves.length,0)
  resizeMessageArea(p,{width:450,height:600})
  assert.equal(moves.length,1)
  resizeMessageArea(p,{width:400,height:600})
  assert.equal(p.explicitReplyBottomKey,'answer')
  assert.equal(moves.length,2)
})

test('scrolling before reconnect cancels both pending restoration and opening scroll',()=>{
  const {p,moves}=page(new RecentTaskReadingPositions(),history)
  p.readingPosition.anchor='old'
  Object.assign(p,{restoreReadingPending:true,paneResumePending:true,initialScrollSettling:true,
    pendingReadingRestore:()=>moves.push('restore'),scrollToBottomOnce:()=>moves.push('bottom')})
  p.handleReadingScroll(1,0)
  p.mountReadingList()
  p.paneResumePending=false
  p.sessionOpenResolved=true
  p.positionMessagesAfterRefresh(false,history)
  assert.equal(p.initialScrolled,true)
  assert.equal(p.initialScrollSettling,false)
  assert.deepEqual(moves,[])
})

test('first width measurement does not force a bottom landing',()=>{
  const {p,moves}=page(new RecentTaskReadingPositions(),[{key:'answer'}])
  Object.assign(p,{initialScrolled:true,messageAreaWidth:0,latestAnchorableReply:()=>0,explicitReplyBottomKey:''})
  resizeMessageArea(p,{width:450,height:600})
  assert.equal(p.explicitReplyBottomKey,'')
  assert.equal(moves.length,1)
})

test('streaming reply follows after resizing and anchors once taller than the viewport',()=>{
  const helpers=scrollState.slice(scrollState.indexOf('export function replyQuestionIndex')).replaceAll('export ','')
  const Pane=Function('ScrollAlign','LengthMetrics',stripTypeScriptTypes(positions+helpers+'class Pane {'+methods+'}')+';return Pane')({START:'start'},{vp:n=>n})
  const moves=[]
  let height=120
  const p=Object.assign(new Pane(),{paneActive:true,initialScrolled:true,followingLatest:true,sessionStreaming:true,
    readMessageListMounted:true,messageAreaWidth:500,messageAreaHeight:400,tableColumnWidthCache:new Map(),
    items:[{type:'message',kind:'assistant',key:'answer'}],latestAnchorableReply:()=>0,renderListIndex:i=>i,
    listScroller:{getItemRect:()=>({height}),scrollToIndex:(_,__,align)=>moves.push(align)},
    followLatestSoon(){if(!this.holdOrAnchorLatestReply()) moves.push('end')}})
  resizeMessageArea(p,{width:420,height:400})
  height=800
  p.followLatestSoon()
  assert.deepEqual(moves,['end','start'])
})

test('successive width animations exclude intervening same-width growth from the offset',()=>{
  const {p}=page(new RecentTaskReadingPositions(),history)
  Object.assign(p,{followingLatest:false,messageAreaWidth:500,messageAreaHeight:600})
  Object.assign(p.readingPosition,{anchor:'old',offset:-800,rowHeight:1500,width:500})
  const rect={height:1500,y:-800}
  p.listScroller.getItemRect=()=>rect
  p.listScroller.scrollBy=(_,delta)=>{rect.y-=delta}
  for(let i=1;i<=100;i++){
    rect.height=1500+i*3
    resizeMessageArea(p,{width:500-i,height:600})
  }
  rect.height=3600
  p.updateReadingHeight()
  for(let i=1;i<=100;i++){
    rect.height=3600-i*4
    resizeMessageArea(p,{width:400+i,height:600})
  }
  assert.ok(Math.abs(rect.y+960*3200/3600)<1e-9)
})

test('rotation does not mark an in-flight anchor as explicit bottom',()=>{
  const {p}=page(new RecentTaskReadingPositions(),[{key:'reply'}])
  Object.assign(p,{initialScrolled:true,anchoredReplyKey:'reply',messageAreaWidth:470,messageAreaHeight:348,
    latestAnchorableReply:()=>0,explicitReplyBottomKey:'',followLatestSoon(){this.followScrollScheduled=true}})
  resizeMessageArea(p,{width:470,height:623})
  resizeMessageArea(p,{width:332,height:623})
  assert.equal(p.explicitReplyBottomKey,'')
  assert.equal(p.followScrollScheduled,true)
})

test('a recycled width anchor is revealed before applying the proportional offset',()=>{
  const {p,moves}=page(new RecentTaskReadingPositions(),history)
  Object.assign(p.readingPosition,{anchor:'old',width:470,offset:-700,rowHeight:950})
  p.listScroller.getItemRect=()=>({height:0,y:0})
  p.restoreWidthAnchor(540)
  assert.deepEqual(moves,['old'])
  assert.equal(p.widthAnchorPending,true)
  p.listScroller.getItemRect=()=>({height:855,y:24})
  p.listScroller.scrollBy=(_,delta)=>moves.push(delta)
  p.restoreWidthAnchor(540,false)
  assert.deepEqual(moves,['old',654])
})

test('opening pins cached and confirmed replies through late layout until a touch or a new turn',()=>{
  const helpers=scrollState.slice(scrollState.indexOf('export function replyQuestionIndex')).replaceAll('export ','')
  const Pane=Function('residentPaneAllowsPositioning','canFollowLatest','ScrollAlign','LengthMetrics','setTimeout','FOLLOW_LATEST_RETRY_DELAYS','TouchType',
    stripTypeScriptTypes(positions+helpers+'class Pane {'+methods+'}')+';return Pane')(
    ()=>true,()=>true,{START:'start',END:'end'},{vp:n=>n},fn=>fn(),[0],{Down:'down'})
  const moves=[]
  const reply=key=>({type:'message',kind:'assistant',key})
  const p=Object.assign(new Pane(),{openingAtBottom:true,listUntouched:true,readingPosition:{},sendTail:new SendTailFollow(),
    paneActive:true,readMessageListMounted:true,items:[reply('cache')],pageLifecycleGeneration:1,
    followScrollGeneration:1,initialScrollGeneration:1,messageAreaHeight:400,latestAnchorableReply:()=>0,
    renderListIndex:i=>i,bottomSentinelListIndex:()=>1,listScroller:{getItemRect:()=>({height:1200}),
    scrollToIndex:(index,_,align)=>moves.push([index,align])}})
  assert.equal(p.openingListIndex(),1)
  p.positionOpeningMessages()
  assert.deepEqual(moves,[[1,'end']])
  p.items=[reply('confirmed')]
  p.sessionOpenResolved=true
  p.positionMessagesAfterRefresh(true,[])
  assert.equal(p.explicitReplyBottomKey,'confirmed')
  p.followResizedTail()
  assert.deepEqual(moves,[[1,'end'],[1,'end'],[1,'end']])
  p.handleListTouch({type:'down',changedTouches:[{displayY:0}]})
  p.listTouchActive=false
  p.followResizedTail()
  assert.equal(moves.length,3)
  p.items=[reply('next')]
  p.positionMessagesAfterRefresh(true,[])
  assert.deepEqual(moves.at(-1),[0,'start'])
})

test('a hidden pane consumes missed store changes on activation without reopening the task', () => {
  const handlers = ['scheduleItemsRefresh', 'onPaneActiveChanged'].map(name => {
    const start = source.indexOf('  private ' + name + '(')
    return source.slice(start, source.indexOf('\n  }', start) + 4)
  }).join('\n')
  const Pane = Function('AppServices', stripTypeScriptTypes('class Pane {' + handlers + '}') + ';return Pane')(
    { instance: { isSharedTaskPeer: () => false } })
  const rows = ['first']
  const pane = Object.assign(new Pane(), {
    detailMounted: true, paneActive: false, initialLoadResolved: true,
    items: rows.slice(), readingPosition: { anchor: 'first', fresh: false },
    refreshCall() {}, syncCallQuestion() {}, loadBackgroundTasks() {}, syncArchiveSelection() {},
    refreshNewSessionCreation() {}, restoreComposerDraft() {}, refreshItems() { this.items = rows.slice() },
  })
  rows.push('missed')
  pane.scheduleItemsRefresh()
  assert.deepEqual(pane.items, ['first'])
  pane.paneActive = true
  pane.onPaneActiveChanged()
  assert.deepEqual(pane.items, rows)
  assert.equal(pane.restoreReadingPending, true)
})

test('the message viewport follows the keyboard once even when the editor moves to the other pane',()=>{
  const body=source.slice(0,source.indexOf('  private currentUsageRoute('))
  const padding=Function('return '+body.slice(body.lastIndexOf('.padding(')+9,body.lastIndexOf(')')))
  const tailGap = Function('UI_SPACE_PAGE',
    'return function(){ return ' + source.match(/\.margin\(\{ top: (this\.splitFullScreenInputKeyboardVisible\(\)[^}\n]+) \}\)/)[1] + ' }')(16)
  for(const [splitConversationPane, fullScreenInput, typingGap] of [
    [true, true, 0], [true, false, 16], [false, true, 16],
  ]) {
    const {p,moves}=page(new RecentTaskReadingPositions(),history)
    Object.assign(p,{splitConversationPane,fullScreenInput,initialScrolled:true,messageAreaWidth:450,messageAreaHeight:620})
    const resize=keyboard=>{
      p.paneKeyboardInset=keyboard
      resizeMessageArea(p,{width:450,height:620-padding.call(p).bottom})
      return [p.messageAreaHeight, tailGap.call(p)]
    }
    assert.deepEqual([resize(310),resize(0)],[[310,typingGap],[620,16]])
    assert.deepEqual(moves,['past-tail','past-tail'])
    p.followingLatest=false
    resize(310)
    assert.equal(moves.length,2)
  }
})

test('the reading pane keeps real dock content and the inactive status takes no space', () => {
  const body = source.slice(source.indexOf('  taskPageBody()'))
  assert.match(body, /dockVisible: !this\.shareSelectionActive && !this\.deviceDisabled && !pendingInteractionsBlockRemoteComposer/);
  const dockStart = body.indexOf('  taskDockAccessories()')
  const dock = body.slice(dockStart, body.indexOf('  taskFilePreview()', dockStart))
  for (const component of ['TurnStatusBar', 'PromptRecommendationPanel', 'TaskArchiveUndoNotice']) {
    assert.ok(dock.includes(component + '('))
  }
  assert.doesNotMatch(dock, /splitFullScreenInputKeyboardVisible/)
  const composer = source.slice(source.indexOf('  composerBar()'), source.indexOf('  composerImageViewer()'))
  assert.match(composer, /if \(!this\.fullScreenInput\) \{ this\.sessionEditor\(false\) \}/)
  const status = readFileSync(new URL('../components/TurnStatusBar.ets', dir), 'utf8')
  const height = Function('UI_TOUCH_TARGET_MIN',
    'return function(){ return ' + status.match(/minHeight: (this\.visible[^}\n]+) \}/)[1] + ' }')(44)
  assert.equal(height.call({ visible: false }), 0)
  assert.equal(height.call({ visible: true }), 44)
})

test('wide single-pane transcript and composer share edges above the former width limits', () => {
  const methods = ['usesWideSinglePaneInsets', 'messageHorizontalPadding', 'messageFrameMaxWidth',
    'composerFrameMaxWidth', 'composerHorizontalPadding', 'composerAccessoryMaxWidth'].map(name => {
    const start = source.indexOf('  private ' + name + '(')
    return source.slice(start, source.indexOf('\n  }', start) + 4)
  }).join('\n')
  const layout = readFileSync(new URL('TaskSplitLayout.ets', dir), 'utf8')
  const start = layout.indexOf('export function isWideSingleTaskPane(')
  const helper = layout.slice(start, layout.indexOf('\n}', start) + 2).replace('export ', '')
  const tokens = readFileSync(new URL('../components/UiKit.ets', dir), 'utf8')
  const surfaceTokens = readFileSync(new URL('../components/common/UiSurfaceTokens.ets', dir), 'utf8')
  const constant = (file, name) => file.match(new RegExp('const ' + name + ' = \\d+;'))[0]
  const declarations = [
    constant(layout, 'WIDE_TASK_LAYOUT_MIN_WIDTH'),
    constant(tokens, 'UI_SPACE_PAGE'), constant(tokens, 'UI_SPACE_GROUP'), constant(tokens, 'CHAT_COMPOSER_MAX_WIDTH'),
    constant(surfaceTokens, 'CHAT_SINGLE_PANE_MAX_WIDTH'),
    constant(source, 'MESSAGE_LIST_HORIZONTAL_PADDING'), constant(surfaceTokens, 'CHAT_SPLIT_STREAM_MAX_WIDTH'),
    constant(source, 'CHAT_SPLIT_INSET_MAX_WIDTH'),
  ]
  const Pane = Function(stripTypeScriptTypes(declarations.join('\n') + '\n' + helper + '\nclass Pane {' + methods + '}') + ';return Pane')()
  const pane = new Pane()
  for (const [width, split, expectedMessageWidth, expectedComposerWidth] of [
    [390, false, 346, 366],
    [680, true, 636, 656],
    [1105, true, 896, 876],
    [1105, false, 1073, 1073],
    [1280, false, 1248, 1248],
    [1500, false, 1248, 1248],
  ]) {
    pane.splitConversationPane = split
    pane.messageAreaWidth = Math.min(width, pane.messageFrameMaxWidth())
    assert.equal(pane.messageAreaWidth - 2 * pane.messageHorizontalPadding(), expectedMessageWidth)
    assert.equal(Math.min(width, pane.composerFrameMaxWidth()) - 2 * pane.composerHorizontalPadding(false), expectedComposerWidth)
  }
  assert.equal(pane.composerAccessoryMaxWidth(), 1248)
  assert.equal(pane.composerHorizontalPadding(true), 12)
})

test('the live turn capsules fit the status frame and let all metrics wrap', () => {
  const bar = readFileSync(new URL('../components/TurnStatusBar.ets', dir), 'utf8')
  const build = bar.slice(bar.indexOf('  build()'))
  assert.match(build, /Flex\(\{ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.SpaceBetween/)
  assert.match(build, /Text\(sessionActivityMetrics[\s\S]*?\.wordBreak\(WordBreak.BREAK_WORD\)\s*\.constraintSize\(\{ maxWidth: '100%' \}\)/)
  assert.doesNotMatch(build, /\.layoutWeight\(/)
})

test('new work inserted above a running task card keeps the queued message clear of the activity bar',()=>{
  const start=source.indexOf('  private renderTailToken(')
  const token=Function(stripTypeScriptTypes('class Pane {'+source.slice(start,source.indexOf('\n  }',start)+4)+'}')+';return new Pane()')()
  token.agentTaskStatus=()=>'running'
  const text={type:'message',key:'text',body:'step',images:[],orcaDispatch:''}
  const work=children=>({type:'work_group',key:'work',isStreaming:true,children})
  const thinking=body=>({type:'thinking',key:'thinking',body})
  const card={type:'agent_task',key:'task-update-run',tool:null,update:{workflowProgress:[]}}
  const steps=[[text,card],[text,work([thinking('a')]),card],[text,work([thinking('ab')]),card],[text,work([thinking('ab')]),card]]
  const {p,moves}=page(new RecentTaskReadingPositions(),steps[0])
  Object.assign(p,{initialScrolled:true,sessionOpenResolved:true,followingLatest:true,queueBubbles:[{}]})
  const follows=steps.slice(1).map((next,index)=>{
    const before=moves.length
    p.items=next
    p.positionMessagesAfterRefresh(token.renderTailToken(steps[index])!==token.renderTailToken(next),steps[index])
    return moves.length-before
  })
  assert.deepEqual(follows,[1,1,0])
})

for(const mode of ['short','long','stream','new','anchored','history']) test('route return preserves measured position through layout and storage: '+mode,()=>{
 const helpers=scrollState.slice(scrollState.indexOf('export function replyQuestionIndex')).replaceAll('export ','')
 const Pane=Function('residentPaneAllowsPositioning','canFollowLatest','ScrollAlign','LengthMetrics','setTimeout','FOLLOW_LATEST_RETRY_DELAYS','firstVisibleMessageRenderIndex','taskReadingTailAdvanced',
  stripTypeScriptTypes(positions+helpers+'class Pane {'+methods+'}')+';return Pane')(
  (active,pending)=>active&&!pending,()=>true,{START:'start',END:'end'},{vp:n=>n},fn=>fn(),[0],(_,start)=>start,
  Function(stripTypeScriptTypes(positions)+';return taskReadingTailAdvanced')())
 const middle=['anchored','history'].includes(mode)
 const moves=[]
 const reply=(key,clientId)=>({type:'message',kind:'assistant',key,message:{id:key,clientId}})
 const p=Object.assign(new Pane(),{readingPosition:new RecentTaskReadingPositions().open('u','d','s',1,'lead'),sendTail:new SendTailFollow(),
  paneActive:true,readMessageListMounted:true,items:[reply('live','live')],pageLifecycleGeneration:1,initialScrolled:true,
  visibleEndIndex:middle?0:1,visibleStartIndex:0,followingLatest:mode!=='history',anchoredReplyKey:['anchored','long'].includes(mode)?'live':'',
  followScrollGeneration:1,initialScrollGeneration:1,messageAreaHeight:400,latestAnchorableReply:()=>0,
  renderAnchorKey:r=>r.key,renderItemIndexContainingAnchor:key=>p.items.findIndex(x=>x.key===key),
  renderListIndex:i=>i,bottomSentinelListIndex:()=>1,listScroller:{getItemRect:i=>i?{height:0,y:0}:{height:mode==='short'?90:1200,y:-20},
   scrollBy:(_,dy)=>moves.push(dy),scrollToIndex:(index,_,align)=>moves.push(align)}})
 p.readingTail=tailOf(p.items.map(r=>r.message))
 p.saveReadingPosition()
 assert.equal(p.readingPosition.atBottom,!middle)
 if(mode==='long'){
  p.visibleEndIndex=0
  p.paneActive=false
  p.saveReadingPosition()
  assert.equal(p.readingPosition.atBottom,true)
 }
 p.paneActive=true
 p.initialScrolled=false
 p.sessionOpenResolved=true
 p.restoreReadingPending=!!p.readingPosition.anchor
 if(mode==='new')p.items=[reply('new','new')]
 p.readingTail=tailOf(p.items.map(r=>r.message))
 p.positionOpeningMessages()
 if(mode==='stream'){
  const previous=p.items
  p.items=[reply('stored','live')]
  p.readingTail=tailOf(p.items.map(r=>r.message))
  p.positionMessagesAfterRefresh(true,previous)
 }
 if(middle){assert.equal(p.readingPosition.anchor,'live');assert.deepEqual(moves,[])}
 else assert.equal(moves.at(-1),mode==='new'?'start':'end')
})

for(const retain of [true,false]) for(const advanced of [true,false]){
 test('mid-reply bookmark survives persistence, retained='+retain+', new turn='+advanced,()=>{
  const cache=new RecentTaskReadingPositions()
  const row=(id,clientId)=>({type:'message',kind:'assistant',key:id,message:{id,clientId}})
  const live=page(cache,[row('c','c')])
  const before=live.p
  delete before.renderAnchorKey
  delete before.renderItemIndexContainingAnchor
  Object.defineProperty(before,'readingTail',{configurable:true,value:tailOf(before.items.map(r=>r.message))})
  Object.assign(before,{initialScrolled:true,followingLatest:false,historyReviewIntent:true,visibleEndIndex:0,messageAreaWidth:400,messageAreaHeight:500})
  before.listScroller.getItemRect=i=>i?{height:0,y:0}:{height:1500,y:-550}
  before.saveReadingPosition()
  assert.equal(before.readingPosition.anchor,'item:c')
  const rows=[row('db1','c')]
  if(advanced)rows.push(row('db2','other'))
  const {p,moves}=retain?live:page(cache,rows)
  delete p.renderAnchorKey
  delete p.renderItemIndexContainingAnchor
  Object.defineProperty(p,'readingTail',{value:tailOf(rows.map(r=>r.message))})
  Object.assign(p,{items:rows,initialScrolled:false,restoreReadingPending:true,sessionOpenResolved:true,messageAreaWidth:400})
  p.listScroller.getItemRect=()=>({y:0,height:1600})
  p.listScroller.scrollBy=(_,dy)=>moves.push(dy)
  p.positionMessagesAfterRefresh(true,[])
  assert.deepEqual(moves,[550])
  assert.equal(p.followingLatest,false)
  assert.equal(p.hasNewMessages,advanced)
  assert.equal(p.renderItemContainsAnchor(row('db3',''),'item:'),false)
 })
}

for(const open of [false,true])test('silent group restores the '+(open?'expanded child offset':'collapsed header at top'),()=>{
 const child={type:'message',key:'stored',message:{clientId:'live'}}
 const fold={type:'silent_turns',key:'fold',children:[child],turnIds:['one'],open}
 const cache=new RecentTaskReadingPositions()
 Object.assign(cache.open('account','device','task',1,'lead'),{anchor:'item:live',offset:-650,width:360,rowHeight:1400})
 const {p,moves}=page(cache,open?[fold,child]:[fold])
 Object.defineProperty(p,'readingTail',{value:tailOf([{id:'stored',clientId:'live'}])})
 delete p.renderItemIndexContainingAnchor
 delete p.renderAnchorKey
 Object.assign(p,{sessionOpenResolved:true,messageAreaWidth:360})
 p.listScroller.getItemRect=i=>({y:30,height:i?1400:44})
 p.listScroller.scrollBy=(_,dy)=>moves.push(dy)
 p.positionOpeningMessages()
 assert.deepEqual(moves,[open?680:30])
 fold.open=!open
 assert.equal(p.renderItemContainsAnchor(fold,'item:live'),open)
})

test('return to a still mounted scrolled route leaves the native list untouched',()=>{
 const body=source.match(/^  private onPaneActiveChanged\([\s\S]*?^  }/m)[0]
 const activate=Function('AppServices',stripTypeScriptTypes('class Pane {'+body+'}')+';return Pane.prototype.onPaneActiveChanged')({instance:{isSharedTaskPeer:()=>false}})
 const {p,moves}=page(new RecentTaskReadingPositions(),history)
 Object.assign(p,{routePage:true,detailMounted:true,initialScrolled:true,initialLoadResolved:true,sessionOpenResolved:true,
   followingLatest:false,messageAreaWidth:390,retainedListWidth:390,historyReviewIntent:true,
   refreshCall(){},syncCallQuestion(){},loadBackgroundTasks(){},syncArchiveSelection(){},restoreComposerDraft(){},
   refreshItems(){this.paneResumePending=false;this.positionMessagesAfterRefresh(false,this.items)},refreshNewSessionCreation(){}})
 Object.assign(p.readingPosition,{fresh:false,anchor:'middle',offset:-320,width:390})
 p.listScroller.getItemRect=()=>({height:710,y:50})
 p.listScroller.scrollBy=(_,dy)=>moves.push(dy)
 p.listScroller.scrollEdge=()=>moves.push('edge')
 activate.call(p)
 p.positionMessagesAfterRefresh(true,p.items)
 assert.deepEqual(moves,[])
 assert.equal(p.hasNewMessages,true)
})
for(const touched of [true,false])test('estimated opening corrects once after layout unless touched='+touched,()=>{
 const {p,moves}=page(new RecentTaskReadingPositions(),history)
 Object.assign(p,{sessionOpenResolved:true,restoreReadingPending:true,followingLatest:false,messageAreaWidth:400})
 Object.assign(p.readingPosition,{anchor:'middle',offset:-260,width:400,rowHeight:800})
 p.listScroller.getItemRect=()=>({height:0,y:0})
 p.listScroller.scrollBy=(_,dy)=>moves.push(dy)
 p.positionOpeningMessages()
 if(touched)p.handleListTouch({type:'down',changedTouches:[{displayY:100}]})
 p.listScroller.getItemRect=()=>({height:800,y:-140})
 p.pendingReadingCorrection?.()
 p.pendingReadingCorrection?.()
 assert.deepEqual(moves,touched?['middle']:['middle',120])
})
test('folded width anchor replaces estimated height with measured height once',()=>{
 const {p,moves}=page(new RecentTaskReadingPositions(),history)
 Object.assign(p.readingPosition,{anchor:'old',width:470,offset:-700,rowHeight:1000})
 p.messageAreaWidth=540
 p.listScroller.getItemRect=()=>({height:500,y:0})
 p.listScroller.scrollBy=(_,dy)=>moves.push(dy)
 p.restoreWidthAnchor(540)
 p.listScroller.getItemRect=()=>({height:800,y:-350})
 p.pendingReadingCorrection?.()
 p.pendingReadingCorrection?.()
 assert.deepEqual(moves,[350,210])
})

function historyHeaderPage(){
 const extractMethod=name=>source.match(new RegExp('^  private '+name+'\\([\\s\\S]*?^  }','m'))[0]
 const pageMethods=['syncMessageCount','refreshItems','renderListIndex','bottomSentinelListIndex','messageListTopGap','currentReadingListIndex']
   .map(extractMethod).join('\n')
 const data=readFileSync(new URL('TaskMessageList.ets',dir),'utf8').replace(/^import .*$/gm,'').replace(/^export /gm,'')
 const bottom=scrollState.match(/export function messageListBottomIndex[\s\S]*?^}/m)[0].replace('export ','')
 const rows=Array.from({length:90},(_,i)=>({id:String(i),clientId:'c'+i,role:'user',createdAt:'2025-01-01'}))
 const session={source:'task',createdAt:'2025-01-02'}
 const messages={more:false,hasMore:()=>messages.more,getMessages:()=>rows,getMessagesWithStreaming:()=>rows,
   isSessionStreaming:()=>false,getTaskUpdates:()=>[],isMakerTurnRunning:()=>false}
 const app={messages,inputQueue:{getProjection:()=>({pendingQueue:[]}),setDeliveredClientIds(){},mergeSettlingMessages:(_d,_s,m)=>m},
   companionReplyTargetPreference:{enabled:false},isSharedTaskPeer:()=>false}
 const deps={AppServices:{instance:app},HISTORY_PAGE_LIMIT:54,taskReadingTail,sideChatVisibleMessages:(_s,r)=>r,
   appendAutoResumePendingMessage:r=>r,buildRenderItems:r=>r.map(message=>({key:message.id,type:'message',message})),withoutActiveErrorRow:r=>r}
 const {Content,RenderItemDataSource}=Function(...Object.keys(deps),stripTypeScriptTypes(data+'\n'+bottom+'\nclass Content{'+pageMethods+'}')+
   ';return {Content,RenderItemDataSource}')(...Object.values(deps))
 const p=Object.assign(new Content(),{paneActive:true,questionReadingSection:null,sessionOpenResolved:true,items:[],
   readingPosition:new RecentTaskReadingPositions().open('a','d','s',1,'lead'),session:()=>session,queueBubbles:[],
   messageDataSource:new RenderItemDataSource(),taskTurns:{project:r=>r},subagentDetailKey:'',renderItemNodeKey:item=>item.key,
   renderTailToken:()=>'',isTeammateConversation:()=>false,hasQueueStateBanner:()=>false,tailPresentation:()=>null})
 for(const name of ['syncArchiveSelection','syncInitialHistoryState','syncAskFollowUpIndex','syncSafetyRetry','syncGenerationStatus',
   'syncWorkClock','reconcileCollapsedTodoCards','updateReadingHeight','reconcileMessageEdit','reconcileShareSelection',
   'backfillIncompleteTaskPlan','reconcileSearchSelection','ensureVisibleImages','positionMessagesAfterRefresh','syncTaskRead'])p[name]=()=>{}
 return {p,session,messages}
}

test('an idle task keeps its history header through refresh, directory notification and return',()=>{
 const {p}=historyHeaderPage()
 const layout=()=>[p.hasOlderMessages,p.renderListIndex(0),p.bottomSentinelListIndex(),p.messageDataSource.totalCount()]
 p.refreshItems()
 assert.equal(p.readingPosition.hidden,36)
 assert.deepEqual(layout(),[true,1,55,54])
 for(const active of [false,true]){
   p.paneActive=active
   p.syncMessageCount()
   assert.deepEqual(layout(),[true,1,55,54])
   p.paneActive=true
   p.refreshItems()
   assert.deepEqual(layout(),[true,1,55,54])
 }
})

test('exhausting earlier history and crossing the side chat boundary keep the same list slot',()=>{
 const {p,session,messages}=historyHeaderPage()
 p.refreshItems()
 messages.more=true
 session.source='side-chat'
 p.syncMessageCount()
 assert.equal(p.hasOlderMessages,true)
 p.readingPosition.revealEarlier(54)
 p.refreshItems()
 assert.equal(p.hasOlderMessages,false)
 assert.deepEqual([p.renderListIndex(0),p.bottomSentinelListIndex(),p.messageListTopGap(p.items[0])],[1,91,16])
 session.source='task'
 p.syncMessageCount()
 assert.equal(p.hasOlderMessages,true)
 messages.more=false
 p.syncMessageCount()
 assert.equal(p.hasOlderMessages,false)
 assert.equal(p.bottomSentinelListIndex(),91)
 assert.equal(p.currentReadingListIndex(12),13)
 p.questionReadingSection={}
 p.questionReadingHasOlder=false
 assert.equal(p.currentReadingListIndex(12),12)
 p.questionReadingHasOlder=true
 assert.equal(p.currentReadingListIndex(12),13)
})
