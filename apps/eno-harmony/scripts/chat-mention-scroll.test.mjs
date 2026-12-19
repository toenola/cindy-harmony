// Exercise the timeline callback with unchanged visible indices and no visibility events.
import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { stripTypeScriptTypes } from 'node:module'
const source = name => readFileSync(new URL('../entry/src/main/ets/' + name + '.ets', import.meta.url), 'utf8')
const timeline = source('components/chat/ChatTimeline')
const store = source('core/chat/ChatStore')
const resume = store.slice(store.indexOf('  resumeRoomReading('), store.indexOf('  async markRead('))
const callback = timeline.slice(timeline.indexOf('.onWillScroll('), timeline.indexOf(".width('100%').height('100%').backgroundColor($r('app.color.bg_page'))"))
const Pane = Function('ScrollSource', stripTypeScriptTypes('class Pane { ' + resume + ' bind() { this' + callback + ' } }') + ';return Pane')({ DRAG: 0, SCROLL_BAR: 4, OTHER_USER_INPUT: 3, SCROLLER: 6 })
test('only the first user drag after location rechecks an unchanged bottom viewport', () => {
  const calls = []
  const pane = Object.assign(new Pane(), { locatedTail: '30', visible: new Set(['mention', 'tail']),
    first: 1, end: 2, messages: [{}, {}, {}], onWillScroll(fn) { this.scroll = fn },
    onUserScroll() { return this.resumeRoomReading() }, onViewport(...args) { calls.push(args) } })
  pane.bind()
  pane.scroll(1, 0, 6)
  assert.equal(pane.locatedTail, '30')
  for (let frame = 0; frame < 6; frame++) pane.scroll(1, 0, 0)
  assert.deepEqual(calls, [[['mention', 'tail'], true, 1]])
  pane.locatedTail = '30'; pane.end = 1; pane.scroll(1, 0, 4)
  assert.equal(pane.locatedTail, '')
  assert.equal(calls.length, 1)
})

test('opening a direct chat stops history pagination at the companion clear time', async () => {
  const methods = ['open','openRoomPage','applyClearBoundary','timelineMessages','loadOlder'].map(name => {
    const start = store.search(new RegExp('^  (?:private )?(?:async )?' + name + '\\(', 'm'))
    assert.notEqual(start, -1)
    return store.slice(start, store.indexOf('\n  }', start) + 4)
  }).join('\n')
  const Chat = Function('chatId','mergeChatMessages',stripTypeScriptTypes('class Chat {' + methods + '}') +
    ';return Chat')(() => {}, (a,b) => [...a,...b])
  const snapshot = {room:{id:'room',kind:'direct'}, members:[{id:'bot',kind:'bot',ownerActorId:'me'}]}
  const row = time => ({createdAt:new Date(time).toISOString(), seq:String(time)})
  const boundary = Promise.withResolvers()
  let pages = 0
  const chat = Object.assign(new Chat(), {me:{actor:{id:'me'}}, navigation:0, current:()=>true,
    clearPanels(){}, notify(){}, acceptSummary(){}, coalesce:(_,fn)=>fn(),
    api:{cachedClearBoundary:()=>100,companionClearBoundary: id => {assert.equal(id,'bot');return boundary.promise}},
    history:{page: async () => ({snapshot,before:'older',messages: ++pages === 1 ? [row(102)] : [row(101),row(100)]})}})
  await chat.open('room')
  await chat.loadOlder()
  await chat.loadOlder()
  assert.equal(pages,2)
  assert.deepEqual(chat.timelineMessages().map(m=>m.seq),['102','101'])
  assert.equal(chat.page.before,null)
  boundary.resolve(101)
  await boundary.promise
  assert.deepEqual(chat.timelineMessages().map(m=>m.seq),['102'])
  chat.api.cachedClearBoundary=()=>101
  await chat.open('room')
  assert.deepEqual(chat.timelineMessages(),[])
  assert.equal(chat.page.before,null)
})
