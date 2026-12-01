// Unit, session reopen: exercise the page's render-completion and open-position handlers
// with cached and authoritative rows. The old initial RPC gate left a cold cache at row zero.
import assert from 'node:assert/strict'
import test from 'node:test'
import { readFileSync } from 'node:fs'
import { stripTypeScriptTypes } from 'node:module'
const dir = new URL('../entry/src/main/ets/pages/', import.meta.url)
const source = readFileSync(new URL('TaskPage.ets', dir),'utf8')
const methods = ['positionMessagesAfterRefresh','positionOpeningMessages','scrollToBottomOnce','saveReadingPosition','nearReadingEnd'].map(name => {
  const i = source.indexOf('  private ' + name + '(')
  assert.notEqual(i,-1)
  return source.slice(i,source.indexOf('\n  }',i)+4)
}).join('\n')
const positions = readFileSync(new URL('TaskReadingPosition.ets',dir),'utf8').replace(/^export /gm,'')
const {Page,RecentTaskReadingPositions} = Function('residentPaneAllowsPositioning','firstVisibleMessageRenderIndex','ScrollAlign','LengthMetrics','setTimeout',stripTypeScriptTypes(positions+'\nclass Page {'+methods+'}')+';return {Page,RecentTaskReadingPositions}')((active,pending)=>active&&!pending,(_header,start)=>start,{START:'start'},{vp:y=>y},fn=>fn())
function page(cache, rows) {
  const p=new Page(), moves=[]
  Object.assign(p,{paneActive:true,items:rows,readingPosition:cache.open('account','device','task'),initialScrollGeneration:1,followScrollGeneration:0,
    sessionOpenResolved:false,initialScrolled:false,followingLatest:true,visibleStartIndex:0,visibleEndIndex:1,
    renderAnchorKey:row=>row,renderTailToken:items=>items.at(-1),renderItemIndexContainingAnchor:key=>p.items.indexOf(key),renderListIndex:i=>i,
    bottomSentinelListIndex:()=>p.items.length,followLatestSoon:()=>moves.push(p.items.at(-1)),listScroller:{getItemRect:()=>({y:-10}),scrollToIndex:i=>moves.push(p.items[i])}})
  p.restoreReadingPending=!!p.readingPosition.anchor
  return {p,moves}
}
const history=['old','middle','past-tail']
test('cold disk cache seeks its tail before open resolves, then follows the authoritative window',()=>{
  const {p,moves}=page(new RecentTaskReadingPositions(),history);p.positionMessagesAfterRefresh(false)
  p.items=Array.from({length:100},(_,i)=>'new-'+i);p.positionMessagesAfterRefresh(true)
  assert.deepEqual(moves,['past-tail','new-99'])
})
for(const [label,atEnd,newTail,want] of [['near bottom',true,false,'past-tail'],['reading history',false,false,'old'],['new arrivals while away',false,true,'old']]) {
  test(label,()=>{
    const cache=new RecentTaskReadingPositions();const previous=page(cache,history).p
    Object.assign(previous,{initialScrolled:true,followingLatest:atEnd,historyReviewIntent:!atEnd});previous.saveReadingPosition()
    const {p,moves}=page(cache,newTail?[...history,...Array.from({length:100},(_,i)=>'new-'+i)]:history)
    p.sessionOpenResolved=true;p.positionMessagesAfterRefresh(false);assert.deepEqual(moves,[want]);assert.equal(p.hasNewMessages,newTail)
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
