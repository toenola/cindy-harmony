// Unit, session reopen: exercise the page's render-completion and open-position handlers
// with cached and authoritative rows. #14561: one new message while away must retire the old bookmark,
// even when it remains visible in the confirmed window. The old test silently kept the wrong landing row.
import assert from 'node:assert/strict'
import test from 'node:test'
import { readFileSync } from 'node:fs'
import { stripTypeScriptTypes } from 'node:module'
const dir = new URL('../entry/src/main/ets/pages/', import.meta.url)
const source = readFileSync(new URL('TaskPage.ets', dir),'utf8')
const methods = ['positionMessagesAfterRefresh','positionOpeningMessages','scrollToBottomOnce','saveReadingPosition','nearReadingEnd','handleListTouch','isCurrentPageLifecycle','holdOrAnchorLatestReply','followLatestSoon'].map(name => {
  const i = source.indexOf('  private ' + name + '(')
  assert.notEqual(i,-1)
  return source.slice(i,source.indexOf('\n  }',i)+4)
}).join('\n')
const positions = readFileSync(new URL('TaskReadingPosition.ets',dir),'utf8').replace(/^import .*\n/gm,'').replace(/^export /gm,'')
const {Page,RecentTaskReadingPositions,taskReadingTail} = Function('residentPaneAllowsPositioning','firstVisibleMessageRenderIndex','ScrollAlign','LengthMetrics','setTimeout','TouchType','historyWorkSummary','readStr','readNum',stripTypeScriptTypes(positions+'\nclass Page {'+methods+'}')+';return {Page,RecentTaskReadingPositions,taskReadingTail}')(
  (active,pending)=>active&&!pending,(_header,start)=>start,{START:'start'},{vp:y=>y},fn=>fn(),{Down:'down',Move:'move',Up:'up'},
  row=>row.agentMeta?.historyWork??{},(row,key)=>row[key]??'',(row,key,fallback)=>row[key]??fallback)
const scrollState = readFileSync(new URL('TaskScrollState.ets', dir), 'utf8')
const SendTailFollow = Function(stripTypeScriptTypes(scrollState.slice(scrollState.indexOf('export class SendTailFollow')).replace('export ', '')) + ';return SendTailFollow')()
const tailOf = rows => taskReadingTail(rows.map(row=>typeof row==='string'?{id:row,clientId:row}:row))
function page(cache, rows) {
  const p=new Page(), moves=[]
  Object.assign(p,{sendTail:new SendTailFollow(),paneActive:true,items:rows,readingPosition:cache.open('account','device','task'),initialScrollGeneration:1,followScrollGeneration:0,
    sessionOpenResolved:false,initialScrolled:false,followingLatest:true,visibleStartIndex:0,visibleEndIndex:1,
    renderAnchorKey:row=>row,renderItemIndexContainingAnchor:key=>p.items.indexOf(key),renderListIndex:i=>i,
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
for(const [label,atEnd,newTail,want] of [['near bottom',true,false,'past-tail'],['reading history',false,false,'old'],['one new arrival while away',false,true,'new']]) {
  test(label,()=>{
    const cache=new RecentTaskReadingPositions();const previous=page(cache,history).p
    Object.assign(previous,{initialScrolled:true,followingLatest:false,historyReviewIntent:true});
    if(atEnd){previous.messageAreaHeight=200;previous.listScroller.getItemRect=()=>({y:220,height:1})}
    previous.saveReadingPosition()
    const {p,moves}=page(cache,newTail?[...history,'new']:history)
    p.sessionOpenResolved=true;p.positionMessagesAfterRefresh(false);assert.deepEqual(moves,[want]);assert.equal(p.hasNewMessages,false)
  })
}
test('anchor missing from authoritative window returns to latest; an explicit target takes precedence',()=>{
  const cache=new RecentTaskReadingPositions();cache.open('account','device','task').anchor='missing'
  const {p,moves}=page(cache,history);p.sessionOpenResolved=true;p.positionMessagesAfterRefresh(false);assert.deepEqual(moves,['past-tail'])
  const next=page(cache,history);next.p.routeMessageClientId='middle';next.p.focusMessageTarget=()=>next.moves.push('middle');next.p.positionMessagesAfterRefresh(false);assert.deepEqual(next.moves,['middle'])
})

test('a historical bookmark visible in the disk preview disappears in the new authoritative window',()=>{
  const cache=new RecentTaskReadingPositions();cache.open('account','device','task').anchor='old'
  const {p,moves}=page(cache,history);p.positionMessagesAfterRefresh(false)
  p.items=['last-100','latest'];p.sessionOpenResolved=true;p.positionMessagesAfterRefresh(true)
  assert.deepEqual(moves,['old','latest']);assert.equal(p.followingLatest,true)
})


test('cached opening position yields only when the later history is confirmed',()=>{
  const cache=new RecentTaskReadingPositions();const previous=page(cache,history).p
  Object.assign(previous,{initialScrolled:true,followingLatest:false,historyReviewIntent:true});previous.saveReadingPosition()
  const {p,moves}=page(cache,['old','middle']);p.positionMessagesAfterRefresh(false)
  Object.assign(p,{sessionOpenResolved:true,loadFailed:true,items:[...history,'new']});p.positionMessagesAfterRefresh(true)
  assert.deepEqual(moves,['old'])
  p.loadFailed=false;p.positionMessagesAfterRefresh(false)
  assert.deepEqual(moves,['old','new']);assert.equal(p.followingLatest,true)
})

test('a persisted id for the same source message does not invalidate the bookmark',()=>{
  const cache=new RecentTaskReadingPositions();const position=cache.open('account','device','task')
  position.anchor='old';position.tail=tailOf([{id:'live-1',clientId:'message-1'}])
  const {p,moves}=page(cache,history)
  Object.defineProperty(p,'readingTail',{get:()=>tailOf([{id:'stored-1',clientId:'message-1'}])})
  p.sessionOpenResolved=true;p.positionMessagesAfterRefresh(false)
  assert.deepEqual(moves,['old'])
})

test('a collapsed work endpoint becoming a detailed row does not change the reading position',()=>{
  const cache=new RecentTaskReadingPositions();const position=cache.open('account','device','task')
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
  const helpers = scrollState.slice(scrollState.indexOf('export function replyQuestionIndex')).replaceAll('export ', '')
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
