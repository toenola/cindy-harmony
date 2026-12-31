import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { stripTypeScriptTypes } from 'node:module'

const read = name => readFileSync(new URL('../entry/src/main/ets/' + name + '.ets', import.meta.url), 'utf8')
const timelineSource = read('components/chat/ChatTimeline')
assert.match(timelineSource, /LazyForEach\(this\.rows,/)
const storeSource = read('core/chat/ChatStore')
const methods = (source, names) => names.map(name => {
  const match = source.match(new RegExp('^  (?:private )?(?:async )?' + name + '\\([^\\n]*(?:\\}$|[\\s\\S]*?^  \\})', 'm'))
  assert.ok(match, name)
  return match[0]
}).join('\n')

const SOURCE = { DRAG: 0, FLING: 1, EDGE_EFFECT: 2, OTHER_USER_INPUT: 3, SCROLL_BAR: 4, SCROLL_BAR_FLING: 5, SCROLLER: 6 }
const INSET = 8, SLOT = 52, HEADER = 36, DAY = 22, BODY = 60, VIEWPORT = 600

const Scroll = Function('LengthMetrics', 'ScrollAlign', 'Edge', 'CONVERSATION_LIST_TOP_INSET', 'hasReadableGroupMention',
  stripTypeScriptTypes(read('components/chat/ChatTimelineScroll').replace(/^import .*$/gm, '').replace(/^export /gm, '')) +
  '\nreturn ChatTimelineScroll')({ vp: value => value }, { START: 'start', END: 'end', CENTER: 'center' }, { Bottom: 'bottom' }, INSET, () => true)

const Rows = Function(stripTypeScriptTypes(read('components/chat/ChatTimelineRows').replace(/^import .*$/gm, '').replace(/^export /gm, '')) +
  '\nreturn ChatTimelineRows')()

const presentation = Function(stripTypeScriptTypes(read('core/chat/ChatTimelinePresentation').replace(/^import .*$/gm, '').replace(/^export /gm, '')) +
  '\nreturn { chatEntryIndex, chatContinuesAuthor, chatSameDay }')()

const chain = timelineSource.slice(timelineSource.indexOf('.onScrollIndex('), timelineSource.indexOf('.parallelGesture(TapGesture()'))
const Timeline = Function('ScrollSource', 'ScrollAlign', 'chatEntryIndex', 'chatContinuesAuthor', 'chatSameDay', 'UI_SPACE_INLINE', 'UI_SPACE_SECTION',
  stripTypeScriptTypes('class Timeline {' + methods(timelineSource, ['aboutToAppear', 'trackRows', 'hasOlderChanged', 'pullHistory', 'fillHistory',
    'messagesChanged', 'messageIds', 'reportViewport', 'targetIndex', 'locate', 'jumpLatest', 'previous', 'startsDay', 'rowGap', 'continued', 'isOwn',
    'entryIndex', 'rowKey', 'dropHidden', 'locateQuote']) + '\nbind() { this.list' + chain + '}}') + '\nreturn Timeline')(
  SOURCE, { START: 'start', END: 'end', CENTER: 'center' }, presentation.chatEntryIndex, presentation.chatContinuesAuthor, presentation.chatSameDay, 8, 16)

const Store = Function('mergeChatMessages', stripTypeScriptTypes('class Store {' + methods(storeSource,
  ['olderStatus', 'loadOlder', 'applyClearBoundary', 'timelineMessages', 'coalesce']) + '}') + '\nreturn Store')((old, incoming) => {
  const rows = new Map(old.concat(incoming).map(row => [row.id, row]))
  return Array.from(rows.values()).sort((a, b) => Number(a.seq) - Number(b.seq))
})

const row = seq => ({ id: 'm' + seq, seq: String(seq), authorId: 'author' + Math.floor(seq / 3), origin: 'user', content: [],
  createdAt: new Date(Date.UTC(2026, 0, 1, 12) + seq * 60_000 + Math.floor(seq / 50) * 86_400_000).toISOString() })
const rows = (from, to) => Array.from({ length: to - from + 1 }, (_, index) => row(from + index))
const settle = () => new Promise(resolve => setImmediate(resolve))

function room({ from = 201, to = 300, before = String(from), entry = {} } = {}) {
  const requests = []
  const store = Object.assign(new Store(), { navigation: 1, generation: 1, reads: new Map(), olderRead: null, companionClearTime: 0, settle() {},
    page: { snapshot: { room: { id: 'room' } }, threadRootId: '', messages: rows(from, to), before },
    current: () => true, notify() {},
    history: { page: (_room, thread, cursor) => new Promise((resolve, reject) => requests.push({ thread, cursor,
      succeed: (messages, next) => resolve({ messages, before: next }), fail: () => reject(new Error('HTTP_500')) })) } })
  return { store, requests, ...pane(store, entry) }
}

function pane(store, entry = {}) {
  const handlers = {}
  const view = new Timeline()
  let top = 0, jump, visible = ''
  let heights = [], starts = []
  const resize = () => {
    heights = view.messages.map(rowHeight)
    starts = [INSET]
    for (const value of heights) starts.push(starts.at(-1) + value)
  }
  const grown = new Map()
  const rowHeight = message => grown.get(message.id) ?? (view.historySlot && !view.previous(message) ? SLOT : 0) + (view.startsDay(message) ? DAY : 0) +
    (view.continued(message) || message.origin === 'system' ? 0 : HEADER) + view.rowGap(message) + BODY
  const total = () => starts.at(-1)
  const clamp = value => Math.max(0, Math.min(value, Math.max(0, total() - VIEWPORT)))
  let geometry = []
  const measure = () => { geometry = view.messages.map((message, index) => ({ id: message.id, y: starts[index] - top, height: heights[index] })) }
  const scroller = {
    isAtEnd: () => top >= total() - VIEWPORT,
    currentOffset: () => ({ yOffset: top }),
    getItemRect: index => geometry[index] && geometry[index].y < VIEWPORT && geometry[index].y + geometry[index].height > 0
      ? geometry[index] : { y: 0, height: 0 },
    scrollToIndex: (index, _smooth, align, options) => { jump = { index, align, extra: options?.extraOffset ?? 0 } },
    scrollEdge: () => { jump = { index: view.messages.length - 1, align: 'end', extra: 0 } },
  }
  const layout = () => {
    if (jump) {
      const { index, align, extra } = jump
      jump = undefined
      const own = heights[index]
      top = clamp((align === 'start' ? starts[index] - INSET : align === 'end' ? starts[index] + own - VIEWPORT
        : starts[index] + own / 2 - VIEWPORT / 2) + extra)
    }
    measure()
    const shown = geometry.filter(box => box.y < VIEWPORT && box.y + box.height > 0)
    const range = [geometry.indexOf(shown[0]), geometry.indexOf(shown.at(-1))]
    for (let index = 0; index < nodes.length; index++) {
      if (index < range[0] - 3 || index > range[1] + 3) { nodes[index] = null; continue }
      const message = view.rows.getData(index)
      nodes[index] ??= { id: message.id, key: view.rows.key(message.id) }
      assert.deepEqual([nodes[index].id, nodes[index].key], [view.messages[index].id, view.rowKey(view.messages[index])])
    }
    if (visible === range.join() + view.messages.length) return
    visible = range.join() + view.messages.length
    handlers.onScrollIndex(...range)
    if (jump) layout()
  }
  const nodes = []
  const list = { onDataAdd: index => { nodes.splice(index, 0, null); geometry.splice(index, 0, null) },
    onDataDelete: index => { nodes.splice(index, 1); geometry.splice(index, 1) },
    onDataChange: index => { nodes[index] = null } }
  Object.assign(view, { rows: new Rows(), author: message => message.authorId, canLock: () => false, canRename: () => false,
    scroller, timelineScroll: new Scroll(), visible: new Set(), viewerId: 'me', historyPulled: false, firstUnreadId: '',
    targetMessage: '', messages: store.timelineMessages(), hasOlder: !!store.page.before, olderStatus: store.olderStatus(), hasEarlier: !!store.page.before,
    onOlder: retry => { void store.loadOlder(retry) }, onUserScroll: () => false, onViewport() {}, highlight() {}, onNewMessages() {}, ...entry })
  view.timelineScroll.viewportHeight = VIEWPORT
  view.list = Object.fromEntries(['onScrollIndex', 'onDidScroll', 'onScrollStart', 'onWillScroll'].map(name =>
    [name, handler => { handlers[name] = handler; return view.list }]))
  view.rows.registerDataChangeListener(list)
  view.aboutToAppear()
  view.bind()
  resize()
  const first = view.entryIndex()
  jump = { index: first < 0 ? view.messages.length - 1 : first, align: 'start', extra: 0 }
  layout()
  const render = () => {
    const older = !!store.page.before
    if (older !== view.hasOlder) { view.hasOlder = older; view.hasOlderChanged() }
    view.olderStatus = store.olderStatus()
    view.messages = store.timelineMessages()
    view.messagesChanged()
    resize()
    layout()
  }
  const move = (delta, source) => {
    handlers.onWillScroll(delta, 1, source)
    top = clamp(top + delta)
    layout()
    handlers.onDidScroll()
  }
  return { view, render, layout, move, scroller,
    created: () => nodes.filter(Boolean), node: id => nodes[view.messages.findIndex(message => message.id === id)],
    drag(delta, source = SOURCE.DRAG) {
      handlers.onScrollStart()
      for (let moved = 0; Math.abs(moved) < Math.abs(delta); moved += 40 * Math.sign(delta)) move(40 * Math.sign(delta), source)
    },
    rect: id => geometry.find(item => item.id === id),
    grow: (id, height) => { grown.set(id, height); resize() },
    bottom: id => { const box = geometry.find(item => item.id === id); return box.y + box.height },
    top: () => top, canScroll: () => total() > VIEWPORT }
}

test('pulling up to the top asks for one earlier page, whatever the reader uses to scroll', async () => {
  for (const source of [SOURCE.DRAG, SOURCE.FLING, SOURCE.SCROLL_BAR, SOURCE.OTHER_USER_INPUT]) {
    const chat = room()
    chat.drag(-2000, source)
    assert.equal(chat.requests.length, 0)
    chat.drag(-20000, source)
    assert.deepEqual(chat.requests.map(request => request.cursor), ['201'])
    chat.render()
    chat.drag(-400, source)
    assert.equal(chat.requests.length, 1)
    chat.requests[0].succeed(rows(101, 200), '101')
    await settle()
    chat.render()
    chat.drag(-400, source)
    assert.equal(chat.requests.length, 1, 'a loaded page leaves the reader away from the new top')
    chat.drag(-20000, source)
    assert.deepEqual(chat.requests.map(request => request.cursor), ['201', '101'])
  }
})

test('opening, locating, restoring and scripted scrolling near the top do not ask for history', () => {
  const entries = [{}, { firstUnreadId: 'm202' }, { targetMessage: 'm201' }, { readingPosition: { id: 'm201', y: 8, atEnd: false } }]
  for (const entry of entries) assert.equal(room({ entry }).requests.length, 0)
  const chat = room()
  chat.view.targetMessage = 'm201'
  chat.view.locate()
  chat.layout()
  assert.equal(chat.top() < 160, true)
  chat.move(-20, SOURCE.SCROLLER)
  chat.move(-20, SOURCE.EDGE_EFFECT)
  chat.drag(40)
  assert.equal(chat.requests.length, 0)
  chat.drag(-40)
  assert.equal(chat.requests.length, 1)
})

test('one gesture held at the top does not drain history while a located message stays first', async () => {
  const chat = room()
  chat.store.page.messages.unshift(row(5))
  chat.render()
  chat.drag(-20000)
  for (const [from, to] of [[101, 200], [6, 100]]) {
    const request = chat.requests.at(-1)
    const count = chat.requests.length
    request.succeed(rows(from, to), String(from))
    await settle()
    chat.render()
    chat.move(-40, SOURCE.DRAG)
    assert.equal(chat.requests.length, count)
    chat.drag(-40)
    assert.equal(chat.requests.length, count + 1)
  }
})

test('a page shorter than the screen fills itself until it can scroll or history ends', async () => {
  const chat = room({ from: 299, to: 300, before: '299' })
  assert.equal(chat.requests.length, 1)
  chat.render()
  chat.requests[0].succeed(rows(297, 298), '297')
  await settle()
  chat.render()
  assert.equal(chat.requests.length, 2)
  chat.render()
  chat.requests[1].succeed(rows(197, 296), '197')
  await settle()
  chat.render()
  assert.equal(chat.canScroll(), true)
  assert.equal(chat.scroller.isAtEnd(), true)
  assert.equal(chat.requests.length, 2)

  const short = room({ from: 299, to: 300, before: '299' })
  short.render()
  short.requests[0].succeed([], null)
  await settle()
  short.render()
  assert.equal(short.requests.length, 1)
})

test('a failed page waits for retry and never asks again because of scrolling', async () => {
  const chat = room()
  chat.drag(-20000)
  chat.render()
  assert.equal(chat.view.olderStatus, 'loading')
  chat.requests[0].fail()
  await settle()
  chat.render()
  assert.equal(chat.view.olderStatus, 'failed')
  chat.drag(400)
  chat.drag(-400)
  void chat.store.loadOlder()
  assert.equal(chat.requests.length, 1)
  assert.equal(chat.store.error, undefined)
  const button = timelineSource.match(/UiActionButton\(\{ label: this\.labels\.retry, compact: true, onAction: (\(\): void => [^}]+) \}\)/)[1]
  Function('return function () { (' + stripTypeScriptTypes(button) + ')() }')().call(chat.view)
  chat.render()
  assert.deepEqual([chat.requests.length, chat.view.olderStatus], [2, 'loading'])
  chat.requests[1].succeed(rows(101, 200), '101')
  await settle()
  chat.render()
  assert.deepEqual([chat.view.olderStatus, chat.view.messages[0].id], ['idle', 'm101'])

  const short = room({ from: 299, to: 300, before: '299' })
  short.requests[0].fail()
  await settle()
  short.render()
  short.drag(-40)
  assert.equal(short.requests.length, 1)
})

test('the message being read stays put through the spinner, a new tail, more dragging and the loaded page', async () => {
  for (const next of ['101', null]) {
    const chat = room()
    chat.drag(-20000)
    const settled = chat.bottom('m202')
    chat.render()
    assert.equal(chat.bottom('m202'), settled)
    chat.drag(80)
    const reading = ['m201', 'm202', 'm203'].map(chat.bottom)
    chat.store.page = { ...chat.store.page, messages: chat.store.page.messages.concat(rows(301, 302)) }
    chat.render()
    assert.deepEqual(['m201', 'm202', 'm203'].map(chat.bottom), reading)
    chat.requests[0].succeed(rows(101, 200), next)
    await settle()
    chat.render()
    assert.equal(chat.view.messages.length, 202)
    assert.deepEqual(['m201', 'm202', 'm203'].map(chat.bottom), reading)
  }
  const system = messages => messages.map(message => ({ ...message, origin: 'system' }))
  for (const above of [rows(101, 200), system(rows(101, 200))]) {
    const chat = room()
    chat.store.page.messages.splice(0, 2, ...system(rows(201, 202)))
    chat.render()
    chat.drag(-20000)
    const reading = ['m201', 'm202', 'm203'].map(chat.bottom)
    chat.requests[0].succeed(above, '101')
    await settle()
    chat.render()
    assert.deepEqual(['m201', 'm202', 'm203'].map(chat.bottom), reading)
  }
  const failed = room()
  failed.drag(-20000)
  failed.render()
  const reading = failed.bottom('m202')
  failed.requests[0].fail()
  await settle()
  failed.render()
  assert.equal(failed.bottom('m202'), reading)
  const ended = room()
  ended.drag(-20000)
  ended.render()
  ended.requests[0].succeed([], null)
  await settle()
  ended.render()
  assert.equal(ended.bottom('m202'), reading)
})

test('history that becomes available while the first message is on screen does not push it down', () => {
  const chat = room({ from: 201, to: 299, before: null })
  chat.drag(-20000)
  chat.drag(80)
  const reading = chat.bottom('m202')
  chat.store.page = { ...chat.store.page, messages: chat.store.page.messages.concat([row(300)]), before: '201' }
  chat.render()
  assert.equal(chat.bottom('m202'), reading)
  assert.equal(chat.requests.length, 0)
})

test('leaving a conversation drops its request, spinner and failure', async () => {
  for (const finish of [request => request.succeed(rows(101, 200), '101'), request => request.fail()]) {
    const chat = room()
    chat.drag(-20000)
    assert.equal(chat.store.olderStatus(), 'loading')
    const left = chat.store.page
    chat.store.navigation++
    chat.store.page = { ...left, messages: rows(201, 300), before: '201' }
    const next = pane(chat.store)
    assert.equal(next.view.olderStatus, 'idle')
    finish(chat.requests[0])
    await settle()
    next.render()
    assert.deepEqual([next.view.olderStatus, next.view.messages.length, chat.store.page.before], ['idle', 100, '201'])
    next.drag(-20000)
    assert.equal(chat.requests.length, 2)
  }
  const failed = room()
  failed.drag(-20000)
  failed.requests[0].fail()
  await settle()
  assert.equal(failed.store.olderStatus(), 'failed')
  failed.store.navigation++
  assert.equal(failed.store.olderStatus(), 'idle')
})

test('only rows around the screen exist, and the ones being read survive older pages and new messages', async () => {
  const chat = room()
  chat.drag(-20000)
  chat.render()
  const reading = chat.node('m202')
  assert.ok(reading)
  chat.requests[0].succeed(rows(101, 200), '101')
  await settle()
  chat.render()
  chat.store.page = { ...chat.store.page, messages: chat.store.page.messages.concat([row(301)]) }
  chat.render()
  assert.equal(chat.view.messages.length, 201)
  assert.equal(chat.node('m202'), reading)
  assert.ok(chat.created().length < 20)
  const first = chat.node('m203')
  chat.store.page.messages[102] = { ...chat.store.page.messages[102], deleted: true }
  chat.render()
  assert.notEqual(chat.node('m203'), first)
  assert.equal(chat.node('m202'), reading)
})

test('opening, locating and returning land exactly on rows that did not exist before', () => {
  const latest = room()
  assert.equal(latest.bottom('m300'), VIEWPORT)
  const unread = room({ entry: { firstUnreadId: 'm230' } })
  assert.equal(unread.node('m230').id, 'm230')
  assert.equal(unread.rect('m230').y, INSET)
  const returned = room({ entry: { readingPosition: { id: 'm240', y: -25, atEnd: false } } })
  assert.equal(returned.rect('m240').y, -25)
  const target = room()
  for (const [id, locate] of [['m210', () => { target.view.targetMessage = 'm210'; target.view.locate() }], ['m260', () => target.view.locateQuote('m260')]]) {
    assert.equal(target.node(id), null)
    locate()
    target.layout()
    const box = target.rect(id)
    assert.equal(box.y + box.height / 2, VIEWPORT / 2)
  }
  target.view.jumpLatest()
  target.layout()
  assert.equal(target.bottom('m300'), VIEWPORT)
})

test('the bottom follows new messages and a last message that keeps growing', () => {
  const chat = room()
  chat.store.page = { ...chat.store.page, messages: chat.store.page.messages.concat(rows(301, 303)) }
  chat.render()
  assert.equal(chat.bottom('m303'), VIEWPORT)
  chat.view.timelineScroll.rowResized('m303', 0, 60, chat.scroller)
  for (const [previous, height] of [[60, 200], [0, 420]]) {
    chat.grow('m303', height)
    chat.view.timelineScroll.rowResized('m303', previous, height, chat.scroller)
    chat.layout()
    assert.equal(chat.bottom('m303'), VIEWPORT)
  }
  chat.drag(-400)
  const reading = chat.bottom('m302')
  chat.grow('m303', 600)
  chat.view.timelineScroll.rowResized('m303', 420, 600, chat.scroller)
  chat.layout()
  assert.equal(chat.bottom('m302'), reading)
})

test('rows recycled without a visibility event are no longer reported as read', () => {
  const reports = []
  const chat = room({ entry: { onViewport: ids => reports.push(ids) } })
  for (const id of ['m298', 'm299', 'm300']) chat.view.visible.add(id)
  chat.view.targetMessage = 'm230'
  chat.view.locate()
  chat.layout()
  assert.deepEqual(reports.at(-1), [])
  chat.view.visible.add('m230')
  chat.drag(40)
  assert.deepEqual(reports.at(-1), ['m230'])
  chat.view.messages = chat.view.messages.filter(message => message.id !== 'm230')
  chat.store.page.messages = chat.view.messages
  chat.render()
  chat.drag(400)
  assert.deepEqual(reports.at(-1), [])
})
