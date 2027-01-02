import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { stripTypeScriptTypes } from 'node:module'
import test from 'node:test'

const taskPage = process.env.ASK_SHEET_SOURCE ?? new URL('../entry/src/main/ets/pages/TaskPage.ets', import.meta.url)
const read = name => readFileSync(new URL(`../entry/src/main/ets/${name}.ets`, import.meta.url), 'utf8')
const source = readFileSync(taskPage, 'utf8')
const scrollFile = process.env.ASK_SHEET_SCROLL ?? new URL('../entry/src/main/ets/components/common/PaneSheetScroll.ets', import.meta.url)
const evaluate = (code, scope, result) => Function(...Object.keys(scope), stripTypeScriptTypes(code, { mode: 'transform' }) +
  `\nreturn ${result}`)(...Object.values(scope))
const extent = evaluate(read('components/common/PaneSheetExtent').replaceAll('export ', ''), {},
  '{ rest: paneSheetRestExtent, handle: PANE_SHEET_HANDLE_EXTENT }')
const Connection = evaluate(readFileSync(scrollFile, 'utf8').split('class PaneScrollModifier')[0].replace('export ', ''),
  { ScrollSource: {} }, 'PaneSheetScrollConnection')

const section = (from, to) => source.slice(source.indexOf(from), source.indexOf(to, source.indexOf(from)))
const members = section('  private readonly askSheetInset', '  private askUserSummary')
const drawer = section('  askDrawerContent(', '  @Builder')
const card = section('  askUserCard(', '  /** Plan Review')
const anchored = (text, ...anchors) => anchors.find(anchor => text.includes(anchor))
const handler = (text, anchor, event) => {
  const start = text.indexOf(`.${event}(`, text.indexOf(anchor)) + event.length + 2
  let depth = 1
  let end = start
  for (; depth > 0; end += 1) depth += { '(': 1, ')': -1 }[text[end]] ?? 0
  return text.slice(start, end - 1)
}
const measured = (text, anchor) => {
  const rest = text.slice(text.indexOf(anchor))
  return handler(text, anchor, rest.indexOf('.onSizeChange(') >= 0 &&
    (rest.indexOf('.onAreaChange(') < 0 || rest.indexOf('.onSizeChange(') < rest.indexOf('.onAreaChange(')) ? 'onSizeChange' : 'onAreaChange')
}

const PIXELS = 2.75
const RIMS = 3 / PIXELS
const WIDE = { pane: 720, keyboard: 0, heading: 18, switcher: 34, content: 330, buttons: 52, bar: 28 }

function askSheet(shape, pending = 1, appear = 'after sizes') {
  const View = evaluate(`class View { ${members}
    handlers(item, scroll) { return {
      appear: ${drawer.includes('.onAppear(') ? handler(drawer, 'askDrawerContent(', 'onAppear') : '() => {}'},
      disappear: ${handler(drawer, 'askDrawerContent(', 'onDisAppear')},
      switcher: ${measured(drawer, 'pendingInteractionSwitcher()')},
      drawer: ${measured(drawer, "height('100%').padding(this.askSheetInset)")},
      heading: ${measured(card, anchored(card, 'this.askCardHeading(item)', 'ask_question_page'))},
      content: ${measured(card, anchored(card, 'this.askCardBody(item)', 'justifyContent(FlexAlign.Start)'))},
      footer: ${measured(card, anchored(card, 'this.askCardFooter(item)', 'this.askUserPrimaryButton(item)'))} } } }`,
    { Edge: {}, Scroller: class {}, GLASS_RIM_WIDTH: read('components/common/UiSurfaceTokens').match(/GLASS_RIM_WIDTH = '(.*)'/)[1] }, 'View')
  const view = new View()
  const state = { shape: { ...shape }, pending, contentExtent: 0, sizes: {}, mounted: false }
  const seed = source.match(/^  (?:@State )?private ask(?:Sheet|Heading|Switcher|Footer|Content)Heights?: .*;$/gm).join('\n').replaceAll('@State ', '')
  Object.assign(view, evaluate(`class Seed { ${seed} }`, {}, 'new Seed()'), { interactionViewportHeight: shape.pane, paneKeyboardInset: 0,
    getUIContext: () => ({ px2vp: value => value / PIXELS }) })
  const scroller = { contentSize: () => ({ height: state.sizes.content ?? 0 }) }
  const connect = () => new Connection((content, viewport, _preview, chrome) => {
    state.contentExtent = Math.max(0, content + (chrome ?? Math.max(0, state.sizes.drawer - viewport)))
  }, () => 0, () => false, () => {})
  let scroll = connect()

  const layout = () => {
    const { pane, keyboard, heading, switcher, content, buttons, bar } = state.shape
    const inset = keyboard > 0 ? 0 : bar
    const sheet = extent.rest(pane, keyboard, state.contentExtent + extent.handle + inset, false, state.contentExtent > 0)
    const next = { sheet, drawer: sheet - extent.handle - inset - 1 / PIXELS, switcher: state.pending > 1 ? switcher : 0, heading, content }
    const room = Math.max(0, next.drawer - 24 - next.switcher) - 2 / PIXELS - 32 - 24 - heading
    next.footer = buttons
    next.body = Math.max(0, room - buttons)
    next.visibleFooter = Math.min(buttons, Math.max(0, room))
    return next
  }
  const settle = () => {
    for (let frame = 1; frame <= 12; frame += 1) {
      view.pendingInteractions = Array.from({ length: state.pending }, () => ({ requestId: 'q' }))
      view.activeInteractionIndex = () => 0
      const before = state.sizes
      const next = layout()
      const mounting = !state.mounted
      state.sizes = next
      state.mounted = true
      if (!mounting && Object.keys(next).every(key => next[key] === before[key])) return { ...next, frames: frame - 1 }
      const handlers = view.handlers({ requestId: 'q' }, scroll)
      if (mounting && appear === 'before sizes') handlers.appear()
      for (const key of ['drawer', 'switcher', 'heading', 'content', 'footer']) {
        if (next[key] !== (before[key] ?? 0)) handlers[key]({ height: before[key] ?? 0 }, { height: next[key] })
      }
      if (next.body !== before.body) scroll.resized(scroller, next.body)
      if (mounting && appear === 'after sizes') handlers.appear()
    }
    assert.fail('the sheet height never settles: ' + JSON.stringify(state.sizes))
  }
  const change = values => { Object.assign(state.shape, values); return settle() }
  const reopen = (count = state.pending) => {
    const closing = view.handlers({ requestId: 'q' }, scroll)
    Object.assign(state, { pending: count, contentExtent: 0, sizes: {}, mounted: false })
    scroll = connect()
    const opened = settle()
    closing.disappear()
    return opened
  }
  return { settle, change, reopen, answered: () => { state.pending = 1; return settle() } }
}

const fits = (result, shape, switcher = 0) => {
  const needed = extent.handle + shape.bar + 24 + switcher + 32 + 24 + shape.heading + shape.content + shape.buttons + RIMS
  assert.equal(result.visibleFooter, shape.buttons)
  assert.ok(result.body >= shape.content - 1e-6, `the question is cut by ${shape.content - result.body}vp`)
  assert.ok(result.sheet >= needed - 1e-6 && result.sheet < needed + 1, `${result.sheet}vp for ${needed}vp`)
}
const height = result => ({ sheet: result.sheet, body: result.body })

test('the question sheet opens at the height of its content with every button visible', () => {
  fits(askSheet(WIDE).settle(), WIDE)
  const long = askSheet({ ...WIDE, content: 1400 }).settle()
  assert.equal(long.sheet, Math.floor(WIDE.pane * 0.92))
  assert.equal(long.visibleFooter, WIDE.buttons)
  assert.ok(long.body > 0 && long.body < 1400)
})

test('a button row measured while squeezed does not decide the next height', () => {
  for (const squeezed of [1, 8, 30]) {
    const sheet = askSheet(WIDE)
    sheet.settle()
    sheet.change({ buttons: squeezed })
    fits(sheet.change({ buttons: WIDE.buttons }), WIDE)
  }
})

test('a pane too low for the card still measures the question and settles', () => {
  const low = { ...WIDE, pane: 300 }
  const result = askSheet(low, 2).settle()
  assert.equal(result.visibleFooter, low.buttons)
  assert.ok(result.body > 0)
  assert.equal(result.sheet, Math.floor(low.pane * 0.92))
})

test('answering one of two questions drops the height of the switcher', () => {
  const sheet = askSheet(WIDE, 2)
  fits(sheet.settle(), WIDE, WIDE.switcher)
  fits(sheet.answered(), WIDE)
})

for (const order of ['before sizes', 'after sizes']) {
  test(`the same question has one height however it is opened when onAppear runs ${order}`, () => {
    const sheet = askSheet(WIDE, 2, order)
    const first = height(sheet.settle())
    fits({ ...sheet.settle() }, WIDE, WIDE.switcher)
    assert.deepEqual(height(sheet.reopen()), first)
    sheet.change({ content: WIDE.content - 22 })
    assert.deepEqual(height(sheet.change({ content: WIDE.content })), first)
    fits(sheet.reopen(1), WIDE)
    assert.deepEqual(height(sheet.reopen(2)), first)
  })

  test(`a source link that arrives late is added to the height when onAppear runs ${order}`, () => {
    const sheet = askSheet(WIDE, 2, order)
    sheet.settle()
    const linked = { ...WIDE, content: WIDE.content + 56 }
    const late = sheet.change({ content: linked.content })
    fits(late, linked, WIDE.switcher)
    assert.deepEqual(height(sheet.reopen()), height(late))
  })
}

test('the edge lines of the sheet and the card are part of the height', () => {
  const result = askSheet({ ...WIDE, heading: 18, content: 306 }, 2).settle()
  assert.ok(result.body >= 306, `the other-answer row loses ${306 - result.body}vp`)
})

test('wrapped buttons stay whole and give the space back when they fit on one row', () => {
  const sheet = askSheet(WIDE)
  sheet.settle()
  fits(sheet.change({ buttons: 104 }), { ...WIDE, buttons: 104 })
  fits(sheet.change({ buttons: 52 }), WIDE)
})

test('the keyboard takes height from the question and never from the buttons', () => {
  const sheet = askSheet({ ...WIDE, content: 500 })
  const before = sheet.settle()
  const raised = sheet.change({ pane: 420, keyboard: 300 })
  assert.equal(raised.sheet, 420)
  assert.equal(raised.visibleFooter, WIDE.buttons)
  assert.ok(raised.body > 0 && raised.body < before.body)
  assert.deepEqual({ ...sheet.change({ pane: 720, keyboard: 0 }), frames: 0 }, { ...before, frames: 0 })
  assert.match(card, /onAreaChange\(\(old: Area, area: Area\) => \{ if \(old\.height !== area\.height\) this\.revealAskOther\(\); \}\)/)
})

const method = name => source.match(new RegExp('  (?:private )?' + name + '\\([\\s\\S]*?\\n  }'))?.[0] ?? ''
const drop = (text, name) => text.match(new RegExp(`\\(\\) => this\\.${name}\\(item[^)]*\\)`))[0]

function askCard(questions, store) {
  const drafts = new Map()
  const sent = []
  let waiting = Object.entries(questions).map(([requestId, items]) => ({
    kind: 'ask_user_question', requestId, sessionId: 's', deviceId: 'd', retainedDraft: false, raw: { questions: items } }))
  const interactions = store ?? {
    getPending: () => waiting, readAskDraft: id => drafts.has(id) ? structuredClone(drafts.get(id)) : null,
    saveAskDraft: (id, draft) => { drafts.set(id, structuredClone(draft)); page.syncPendingInteractions() },
  }
  class AskUserDraft { answers = new Map(); skippedKeys = []; currentIndex = 0; selectedLabels = []; customInput = ''; showCustomInput = false }
  const names = ['syncPendingInteractions', 'activeInteractionIndex', 'activeAskItems', 'askItemKey', 'askRetained', 'selectPendingInteraction',
    'resetAskScroll', 'askQuestions', 'askQuestionCount', 'askDraft', 'mutableAskDraft', 'saveAskDraft', 'askCurrentIndex', 'currentAskQuestion',
    'askQuestion', 'askWithdrawn', 'askMultiSelect', 'askOptionRows', 'askOptions', 'askCustomInput', 'canSupplementAsk', 'toggleAskSelection',
    'updateAskCustomInput', 'answerFromAskDraft', 'recordCurrentAskAnswer', 'askKeyAt', 'restoreAskControls', 'askMultiSelectAt', 'askOptionsAt',
    'moveAskQuestion', 'askIsLast', 'submitAskQuestion', 'skipAskQuestion', 'askDecisionFromDraft', 'askEditorText', 'editAskText']
  const scope = { AppServices: { instance: { interactions } }, AskUserDraft, Edge: { Top: 'top' },
    sortPendingInteractions: items => items.slice(), voiceIsRecording: () => false, voiceIsProcessing: () => false,
    askOptionPresentations: question => question.options.map(label => ({ label })), askAnswerKey: question => question.question,
    canSupplementSingleAsk: () => false, encodeSingleAskAnswer: (label, custom) => custom || label,
    restoreSingleAskSelection: (answer, _question, options) => options.includes(answer)
      ? { selectedLabels: [answer], customInput: '' } : { selectedLabels: [], customInput: answer } }
  const page = evaluate(`class Page { ${names.map(method).join('\n')}
    handlers(item) { return { submit: ${drop(method('askUserPrimaryButton'), 'submitAskQuestion')}, skip: ${drop(card, 'skipAskQuestion')},
      back: ${drop(card, 'moveAskQuestion')}, type: ${card.match(/\(value: string\) => this\.editAskText\(item, value\)/)[0]},
      choose: (opt) => this.toggleAskSelection(item, opt) } } }`, scope, 'new Page()')
  Object.assign(page, { deviceId: 'd', sessionId: 's', pendingInteractions: [], askDraftSnapshots: new Map(), issueDraftSnapshots: new Map(),
    activeInteractionRequestId: '', voiceAskId: '', askSheetHeight: 0, syncCallQuestion() {}, clearArmedPermission() {},
    cancelPageVoice() {}, onAskAnswerEdited() {}, setAskValidationError() {}, validateAskAnswer: () => true,
    getUIContext: () => ({ getFocusController: () => ({ clearFocus() {} }) }),
    submitProtectedAskQuestion: (item, draft) => sent.push([item.requestId, Object.fromEntries(draft.answers), 'protected']),
    resolveInteraction: (item, decision) => sent.push([item.requestId, decision.answers]) })
  page.syncPendingInteractions()
  const parts = ['Heading', 'Body', 'Footer'].map(name => {
    const loop = card.match(new RegExp(`ForEach\\((.+?), \\(item: PendingInteraction\\) => \\{\\s+this\\.askCard${name}\\(item\\)\\s+\\}, (.+)\\)\\n`))
    if (loop === null) return { items: [page.pendingInteractions[page.activeInteractionIndex()]], render() {} }
    const { list, key } = evaluate(`const row = { list() { return ${loop[1]} }, key() { return ${loop[2]} } }`, {}, 'row')
    const part = { items: [], keys: [], render() {
      const next = list.call(page)
      const keys = next.map(key.call(page))
      part.items = next.map((item, index) => part.keys.includes(keys[index]) ? part.items[part.keys.indexOf(keys[index])] : item)
      part.keys = keys
    } }
    part.render()
    return part
  })
  const act = (name, value) => { page.handlers(parts[name === 'type' || name === 'choose' ? 1 : 2].items[0])[name](value); parts.forEach(part => part.render()) }
  return { act, sent, page, drafts,
    shown: () => parts.map(part => page.askQuestion(part.items[0])),
    select: id => { page.selectPendingInteraction(id); parts.forEach(part => part.render()) },
    sync: () => { page.syncPendingInteractions(); parts.forEach(part => part.render()) },
    update: change => { waiting = change(waiting); page.syncPendingInteractions(); parts.forEach(part => part.render()) } }
}
const ONE = [{ question: 'first', options: ['a', 'b'] }]
const TWO = [{ question: 'second', options: ['c', 'd'] }]
const all = text => [text, text, text]

test('choosing another question shows it and answers only that one', () => {
  const ask = askCard({ one: ONE, two: TWO })
  ask.select('two')
  assert.deepEqual(ask.shown(), all('second'))
  ask.act('choose', 'd')
  ask.act('submit')
  assert.deepEqual(ask.sent, [['two', { second: 'd' }]])
  ask.select('one')
  assert.deepEqual(ask.shown(), all('first'))
  ask.act('type', 'my own')
  ask.act('submit')
  assert.deepEqual(ask.sent[1], ['one', { first: 'my own' }])
})

test('answering one question leaves the other one on the card', () => {
  const ask = askCard({ one: ONE, two: TWO })
  ask.act('choose', 'a')
  ask.act('submit')
  ask.update(items => items.filter(item => item.requestId !== 'one'))
  assert.deepEqual(ask.shown(), all('second'))
  ask.act('skip')
  assert.deepEqual(ask.sent, [['one', { first: 'a' }], ['two', { second: '' }]])
})

test('steps inside one request keep each answer with its own question', () => {
  const ask = askCard({ zero: TWO, many: [...ONE, { question: 'third', options: ['e', 'f'] }] })
  ask.select('many')
  ask.act('choose', 'b')
  ask.act('submit')
  assert.deepEqual(ask.shown(), all('third'))
  ask.act('back')
  assert.deepEqual(ask.shown(), all('first'))
  assert.deepEqual(ask.drafts.get('many').selectedLabels, ['b'])
  ask.act('submit')
  ask.act('choose', 'f')
  ask.act('submit')
  assert.deepEqual(ask.sent, [['many', { first: 'b', third: 'f' }]])
})

test('a request kept for a late answer is sent along the protected path without rebuilding the input', () => {
  const ask = askCard({ one: ONE })
  const key = ask.page.askItemKey(ask.page.pendingInteractions[0])
  ask.update(items => items.map(item => ({ ...item, retainedDraft: true })))
  assert.equal(ask.page.askItemKey(ask.page.pendingInteractions[0]), key)
  ask.act('type', 'late')
  ask.act('submit')
  assert.deepEqual(ask.sent, [['one', { first: 'late' }, 'protected']])
  ask.update(items => items.map(item => ({ ...item, raw: { ...item.raw, withdrawalReason: 'gone' } })))
  assert.notEqual(ask.page.askItemKey(ask.page.pendingInteractions[0]), key)
})

test('the collapsed question bar sits on shared glass and its selected number is not solid blue', () => {
  const after = section('  taskAfterMessages() {', '  @Builder')
  const bar = after.slice(after.indexOf("=== 'ask_user_question'"), after.indexOf("=== 'permission'"))
  assert.match(bar, /pendingInteractionSwitcher\(\)[\s\S]*ask_waiting_label[\s\S]*attributeModifier\(new FloatingGlassList\(\)\)/)
  const switcher = section('  pendingInteractionSwitcher() {', '  private ')
  assert.doesNotMatch(switcher, /chat_cta|accent/)
  assert.match(switcher, /activeInteractionRequestId\s+\? \$r\('app\.color\.bg_chip'\) : Color\.Transparent/)
  assert.match(switcher, /accessibilitySelected\(item\.requestId === this\.activeInteractionRequestId\)/)
})

const storeFile = process.env.ASK_STORE_SOURCE ?? new URL('../entry/src/main/ets/core/interactions/InteractionStore.ets', import.meta.url)
const withdrawnText = read('core/interactions/AskUserQuestions').match(/export function withdrawnAskDraftText[\s\S]*?\n}/)[0].replace('export ', '')

async function asyncAsk() {
  const Store = evaluate(withdrawnText + readFileSync(storeFile, 'utf8').replace(/^import .*$/gm, '').replaceAll('export ', ''), {
    RemoteReadRetries: class { cancel() {} }, DlInvokeOptions: class {}, unwrapInvokeResult: value => value,
    readStr: (row, key) => typeof row[key] === 'string' ? row[key] : '', readObj: (row, key) => row[key] ?? {}, safeErrorMessage: String,
  }, 'InteractionStore')
  const store = new Store()
  const request = (requestId, questions) => ({ request: { kind: 'ask_user_question', requestId, delivery: 'async', questions } })
  let remote = [request('one', ONE), request('two', TWO)]
  store.attach({ connectionIdentity: () => 'link', invoke: async () => structuredClone(remote) })
  await store.refreshPending('d', 's')
  const ask = askCard({}, store)
  store.onChanged(() => ask.sync())
  return { ...ask, store, ids: () => ask.page.pendingInteractions.map(item => item.requestId),
    selected: () => ask.page.activeInteractionIndex(),
    refresh: async () => store.refreshPending('d', 's'),
    gone: async (requestId, extra = {}) => {
      remote = remote.filter(row => row.request.requestId !== requestId)
      store.handleInteractionDismissed({ sessionId: 's', requestId, ...extra }, 'd')
    } }
}
const steady = (ask, text) => {
  assert.deepEqual(ask.ids(), ['one', 'two'])
  assert.equal(ask.selected(), 1)
  assert.deepEqual(ask.shown(), all(text))
}

test('typing, choosing and clearing an answer keep the question numbers, also after the list is read again', async () => {
  const ask = await asyncAsk()
  ask.select('two')
  for (const [name, value] of [['type', 'mine'], ['type', ''], ['choose', 'd'], ['choose', 'c']]) {
    ask.act(name, value)
    steady(ask, 'second')
    await ask.refresh()
    steady(ask, 'second')
  }
  assert.equal(ask.page.askRetained(ask.page.pendingInteractions[1]), true)
  ask.select('one')
  assert.deepEqual(ask.shown(), all('first'))
  ask.act('choose', 'a')
  assert.deepEqual(ask.ids(), ['one', 'two'])
  assert.equal(ask.selected(), 0)
})

test('a withdrawn question keeps its draft in front of the questions still waiting', async () => {
  const ask = await asyncAsk()
  ask.select('two')
  ask.act('type', 'mine')
  await ask.gone('two', { reason: 'question_withdrawn', withdrawalReason: 'gone' })
  await ask.refresh()
  assert.deepEqual(ask.ids(), ['two', 'one'])
  assert.deepEqual(ask.shown(), all('second'))
  const item = ask.page.pendingInteractions[0]
  assert.equal(ask.page.askWithdrawn(item), true)
  assert.equal(ask.page.askCustomInput(item), 'mine')
})

test('finishing either question leaves the other one with its own draft', async () => {
  for (const [done, left, text] of [['two', 'one', 'first'], ['one', 'two', 'second']]) {
    const ask = await asyncAsk()
    ask.select(left)
    ask.act('type', 'kept')
    ask.select(done)
    ask.act('type', 'sent')
    ask.act('submit')
    assert.equal(ask.sent[0][0], done)
    ask.store.finishProtectedQuestion('d', 's', done)
    await ask.gone(done)
    assert.deepEqual(ask.ids(), [left])
    assert.deepEqual(ask.shown(), all(text))
    assert.equal(ask.page.askCustomInput(ask.page.pendingInteractions[0]), 'kept')
  }
})
