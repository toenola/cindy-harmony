// Tier 1. Test the actual page run owner with an in-memory VoiceService. The
// service's own tests cover microphone reservation. Here a second pane cannot
// stop it, and a permission/context/result arriving after exit cannot insert.
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { registerHooks, stripTypeScriptTypes } from 'node:module'
import { readFileSync } from 'node:fs'

const root = new URL('../entry/src/main/ets/core/voice/', import.meta.url)
const pageRunUrl = new URL('VoicePageRun.ets', root)
const contractUrl = new URL('VoiceContract.ets', root)
registerHooks({
  resolve(name, context, next) {
    if (context.parentURL === pageRunUrl.href && name === './VoiceContract') {
      return { url: contractUrl.href, shortCircuit: true }
    }
    return next(name, context)
  },
  load(url, context, next) {
    if (url === pageRunUrl.href || url === contractUrl.href) {
      const source = stripTypeScriptTypes(readFileSync(new URL(url), 'utf8'), { mode: 'transform' })
      return { format: 'module', source, shortCircuit: true }
    }
    return next(url, context)
  }
})

const { VoiceDraftRange, VoiceLiveDraft, VoicePageRun } = await import(pageRunUrl)
const { VoicePhase } = await import(contractUrl)

class MemoryVoiceService {
  next = 0
  active = 0
  options = new Map()
  callbacks = new Set()
  events = []
  last = { runId: 0, phase: VoicePhase.Idle }
  start(options) {
    if (this.active) return 0
    this.active = ++this.next
    this.options.set(this.active, options)
    this.emit(this.active, VoicePhase.Preparing)
    return this.active
  }
  stop(id) { this.events.push(['stop', id]) }
  cancel(id) {
    this.events.push(['cancel', id])
    this.active = 0
    this.emit(id, VoicePhase.Cancelled)
  }
  subscribe(callback) {
    this.callbacks.add(callback)
    callback(this.last)
    return () => {
      this.callbacks.delete(callback)
      this.events.push(['unsubscribe'])
    }
  }
  emit(id, phase, partial = '') {
    this.last = { runId: id, phase, partial }
    this.callbacks.forEach(callback => callback(this.last))
  }
}

test('Lead and Worker cannot stop one another; page exit cancels before unsubscribe', () => {
  const service = new MemoryVoiceService()
  const lead = new VoicePageRun()
  const worker = new VoicePageRun()
  const insertions = []
  const start = owner => owner.start(service, 'en', new VoiceDraftRange('', 0, 0).context(),
    { request: async () => true }, () => true, () => {}, text => insertions.push(text))
  assert.equal(start(lead), true)
  assert.equal(start(worker), false)
  worker.stop()
  worker.cancel()
  assert.deepEqual(service.events, [])
  lead.cancel()
  assert.deepEqual(service.events, [['cancel', 1], ['unsubscribe']])
  assert.equal(start(worker), true)
  service.options.get(1).onInsert(1, 'stale')
  worker.stop()
  assert.deepEqual(service.events.at(-1), ['stop', 2])
  service.options.get(2).onInsert(2, 'new draft')
  service.options.get(2).onInsert(2, 'duplicate')
  assert.deepEqual(insertions, ['new draft'])
})

test('context becomes part of the active options, but pending context and results are discarded on scope change', async () => {
  const service = new MemoryVoiceService()
  const owner = new VoicePageRun()
  const range = new VoiceDraftRange('left selected right', 5, 13)
  const context = range.context()
  const insertions = []
  let current = true
  let release
  const contextReady = new Promise(resolve => { release = resolve })
  assert.equal(owner.start(service, 'en', context, { request: async () => true }, () => current,
    () => {}, text => insertions.push(range.insert(text)), () => contextReady), true)
  const options = service.options.get(1)
  const preparing = options.permission.request()
  await Promise.resolve()
  current = false
  assert.equal(owner.active(), true)
  service.emit(1, VoicePhase.Listening)
  assert.equal(owner.active(), false)
  release({ dictionary: ['stale term'], history: [], beforeCursor: '', afterCursor: '' })
  assert.equal(await preparing, false)
  assert.deepEqual(context.dictionary, [])
  options.onInsert(1, 'stale')
  assert.deepEqual(insertions, [])

  current = true
  owner.start(service, 'en', context, { request: async () => true }, () => current,
    () => {}, text => insertions.push(range.insert(text)),
    async () => ({ dictionary: ['Cindy'], history: ['prior'], beforeCursor: '', afterCursor: '' }))
  const next = service.options.get(2)
  assert.equal(await next.permission.request(), true)
  assert.deepEqual(next.context, { dictionary: ['Cindy'], history: ['prior'], beforeCursor: 'left ', afterCursor: ' right' })
  next.onInsert(2, 'Cindy')
  assert.deepEqual(insertions, ['left Cindy right'])
})

test('composer retains owned PCM and replay does not extend its expiry', t => {
  const service = new MemoryVoiceService()
  const page = new VoicePageRun()
  let now = 100, visible
  t.mock.method(Date, 'now', () => now)
  const ui = {changed: (retry, undo) => { visible = [retry, undo] }}
  page.start(service, 'en', {}, {}, () => true, () => {}, () => {}, undefined, ui)
  const pcm = new Int16Array(1920).fill(600)
  service.options.get(1).onFrame(pcm.buffer)
  pcm.fill(0)
  function fail(id) {
    service.active = 0
    service.callbacks.forEach(fn => fn({runId:id, phase:'error', failure:'network', transcript:''}))
  }
  fail(1)
  assert.deepEqual(visible, [true,false])
  now += 500000
  assert.equal(page.retryFailed(), true)
  assert.equal(new Int16Array(service.options.get(2).replay[0])[0],600)
  fail(2)
  now += 100001
  assert.equal(page.retryFailed(),false)
  assert.deepEqual(visible,[false,false])
})

test('undo restores only an unchanged insertion and matching history', () => {
  const page = new VoicePageRun()
  const service = new MemoryVoiceService()
  let draft = 'abc Fixed.'
  let history
  const ui = {changed(){}, draft:()=>draft, restore:text=>{draft=text}, replaceHistory:(...args)=>{history=args}}
  page.start(service,'en',{}, {},()=>true,()=>{},()=>{},undefined,ui)
  page.offerUndo(draft,4,'raw','Fixed.',()=>true)
  assert.equal(page.undoRefinement(),true)
  assert.equal(draft,'abc raw')
  assert.deepEqual(history,['Fixed.','raw'])
  page.offerUndo(draft,4,'different','raw',()=>true)
  page.inspectDraft('edited')
  assert.equal(page.undoRefinement(),false)
  page.cancel()
})

function captureFixture(loadContext) {
  const page = new VoicePageRun(), service = new MemoryVoiceService()
  const ui = {changed(){},draft:()=>'abc',restore(){},replaceHistory(){}}
  const start = recovery => page.start(service,'en',{}, {request:async()=>true},
    ()=>true,()=>{},()=>{},loadContext,recovery)
  start(ui)
  function finish(failure, transcript = '', phase = 'error') {
    service.active = 0
    service.callbacks.forEach(fn => fn({runId:service.next,phase,failure,transcript}))
  }
  return {page, service, start, finish, ui}
}

test('silent, cancelled, permission/capture failures and landed text cannot be replayed', () => {
  for (const [level, failure, transcript, phase] of [[0,'empty','','error'],[1000,'network','','cancelled'],
    [1000,'capture','','error'],[1000,'permission','','error'],[1000,'network','landed','error']]) {
    const {page, service, finish} = captureFixture()
    service.options.get(1).onFrame(new Int16Array(2000).fill(level).buffer)
    finish(failure, transcript, phase)
    assert.equal(page.retryFailed(),false)
  }
})

test('replay preserves capped PCM, reloads context, and survives busy reservation', async () => {
  const {page, service, finish, start, ui} = captureFixture(async()=>({dictionary:['Cindy'],history:['earlier']}))
  const frame = service.options.get(1).onFrame
  frame(new ArrayBuffer(0))
  frame(new ArrayBuffer(1))
  frame(new Uint8Array(9600002).fill(2).buffer)
  finish('network')
  service.active = 999
  assert.equal(start(ui),false)
  assert.equal(page.retryFailed(),false)
  service.active = 0
  assert.equal(page.retryFailed(),true)
  const options = service.options.get(2)
  assert.equal(options.replay.length,1)
  assert.equal(options.replay[0].byteLength,9600000)
  await options.permission.request()
  assert.deepEqual(options.context.history,['earlier'])
  assert.deepEqual(options.context.dictionary,['Cindy'])
  finish('network')
  assert.equal(start(undefined),true) // Ask User shares the page reservation, without recovery.
  assert.equal(page.retryFailed(),false)
  assert.equal(service.options.get(3).onFrame,undefined)
  page.cancel()
})

test('invalid ranges, empty refinement and the six-second deadline suppress undo', t => {
  let now = 1000
  t.mock.method(Date,'now',()=>now)
  const {page} = captureFixture()
  for (const [start,refined] of [[0,''],[NaN,'abc'],[0.5,'abc'],[-1,'abc'],[2,'abc']]) {
    page.offerUndo('abc',start,'raw',refined,()=>true)
    assert.equal(page.undoRefinement(),false)
  }
  page.offerUndo('abc',0,'raw','abc',()=>true)
  now += 6000
  assert.equal(page.undoRefinement(),false)
  page.cancel()
})

test('an immediate replay failure can offer the next retry before start returns', () => {
  const {page, service, finish} = captureFixture()
  service.options.get(1).onFrame(new Int16Array(1920).fill(800).buffer)
  finish('empty')
  service.subscribe = listener => {
    service.active = 0
    listener({runId:service.next,phase:'error',failure:'recognition',transcript:''})
    return () => {}
  }
  assert.equal(page.retryFailed(),true)
  assert.equal(page.retryFailed(),true)
  assert.equal(service.next,3)
  page.cancel()
})

// Tier 1. A prior draft alone must never be submitted. The page's normal composer
// entry gets the complete draft once, only after this run's successful final insertion.
for (const [phase, transcript, requested, expected] of [
  [VoicePhase.Done, 'polished', true, ['before polished after']],
  [VoicePhase.Done, '  ', true, []], [VoicePhase.Error, '', true, []],
  [VoicePhase.Done, 'inserted', false, []], [VoicePhase.Cancelled, '', true, []]
]) {
  test('release dispatch: ' + [phase, transcript, requested].join('/'), () => {
    const service = new MemoryVoiceService()
    const owner = new VoicePageRun()
    const range = new VoiceDraftRange('before after', 7, 7)
    let draft = 'before after'
    const sent = []
    owner.start(service, 'en', range.context(), { request: async () => true }, () => true,
      (_, send) => { if (send) sent.push(draft) }, text => { draft = range.insert(text) })
    owner.stop(requested)
    service.options.get(1).onInsert(1, transcript)
    service.options.get(1).onInsert(1, transcript)
    assert.deepEqual(sent, [])
    service.emit(1, phase)
    service.emit(1, phase)
    assert.deepEqual(sent, expected)
  })
}

for (const cause of ['background', 'task change', 'recognition failure', 'permission failure']) {
  test('keeps displayed raw words in the originating draft after ' + cause, () => {
    const service = new MemoryVoiceService()
    const run = new VoicePageRun()
    let current = true, scope = 'old', display
    const drafts = new Map([['old', 'left selected right'], ['new', 'other draft']])
    const commits = []
    const range = new VoiceDraftRange(drafts.get('old'), 5, 13)
    const live = new VoiceLiveDraft(range, drafts.get('old'), () => drafts.get('old'),
      () => scope === 'old', preview => { display = preview }, text => { drafts.set('old', text); commits.push(text) })
    assert.equal(run.start(service, 'en', range.context(), { request: async () => true },
      () => current, () => {}, text => commits.push(range.insert(text)), undefined, undefined, live), true)
    service.emit(1, VoicePhase.Listening, 'preliminary')
    service.emit(1, VoicePhase.Listening, 'raw words')
    assert.deepEqual([display.text, display.caret], ['left raw words right', 14])
    assert.deepEqual(commits, [])
    if (cause.endsWith('failure')) service.emit(1, VoicePhase.Error)
    else {
      current = false
      run.cancel()
      scope = 'new'
    }
    service.options.get(1).onInsert(1, 'late final')
    service.emit(1, VoicePhase.Done)
    assert.deepEqual(commits, ['left raw words right'])
    assert.equal(drafts.get('new'), 'other draft')
    assert.equal(display, undefined)
    assert.equal(run.active(), false)
  })
}

// Tier 1. Exercise each actual page's voice observer and normal submit guard with
// a memory microphone and send spy. A real message would leave the emulator.
for (const pageName of ['NewSessionPage', 'TaskPage']) {
  test(pageName + ' submits the inserted draft once through send(), and retains it when disabled', () => {
    const pageSource = readFileSync(new URL('../../pages/' + pageName + '.ets', pageRunUrl), 'utf8')
    const names = ['startComposerVoice', 'submitComposer', 'cancelPageVoice']
    if (pageName === 'TaskPage') names.push('noteComposerDictation', 'editingComposerMessage')
    const methods = names.map(name => {
      const start = pageSource.indexOf('  private ' + name + '(')
      assert.notEqual(start, -1)
      return pageSource.slice(start, pageSource.indexOf('\n  }', start) + 4)
    })
    for (const allowed of [true, false]) {
      let service = new MemoryVoiceService()
      const dependencies = {
        AppServices: { instance: { appInForeground: true, auth: { isLoggedIn: true },
          voiceInputPreferences: { canUseVoice: () => true } } },
        getVoiceInputService: () => service, VoiceDraftRange, VoiceLiveDraft, VoicePhase,
        i18n: { System: { getSystemLanguage: () => 'en' } }, VoiceLearningInsertion: class {},
        VoiceRecoveryCallbacks: class {}, VoiceFeedbackTiming: class {}, VoiceMicrophonePermission: class {}, recordVoiceHistory: async () => {}
      }
      const Page = Function(...Object.keys(dependencies), stripTypeScriptTypes('class Page {' + methods.join('\n') + '}')
        + '\nreturn Page')(...Object.values(dependencies))
      const page = new Page()
      const sent = []
      Object.assign(page, {
        voiceRun: new VoicePageRun(), paneActive: true, pageActive: true, voicePageVisible: true, input: 'draft', composerImages: [], composerFiles: [],
        presentationScope: () => ({}), isCurrentPresentationScope: () => true, getUIContext: () => ({getHostContext: () => ({})}),
        voiceLearningCurrent: () => true, projectVoiceState() {}, expandComposerForEditing() {},
        applyNewSessionInput(text) { this.input = text }, applyComposerTextChange(text) { this.input = text },
        composerEnabledForInput: () => true, canSend: () => allowed, send() { sent.push(this.input) }
      })
      page.startComposerVoice()
      service.emit(1, VoicePhase.Listening, 'raw')
      assert.equal(page.voicePreview.text, 'draft raw')
      assert.equal(page.input, 'draft')
      page.voiceRun.stop(true)
      service.emit(1, VoicePhase.Refining, 'raw')
      page.voiceRun.stop(true)
      service.options.get(1).onInsert(1, 'final')
      assert.deepEqual(sent, [])
      service.emit(1, VoicePhase.Done)
      service.emit(1, VoicePhase.Done)
      assert.equal(page.input, 'draft final')
      assert.equal(page.voiceDictation, true)
      assert.deepEqual(sent, allowed ? ['draft final'] : [])
      service = new MemoryVoiceService()
      const uploading = Object.assign(new Page(), page, { voiceRun: new VoicePageRun(), input: 'left right',
        voiceStartText: 'left right', voiceSelectionStart: 5, voiceSelectionEnd: 5,
        composerImages: [{localId:'image'}], composerFiles: [{localId:'file'}] })
      uploading.startComposerVoice()
      uploading.voiceRun.stop()
      uploading.composerImages = [{localId:'image', progress: 0.8}]
      uploading.composerFiles = [{localId:'file', status: 'ready'}]
      service.options.get(1).onInsert(1, 'final')
      assert.equal(uploading.input, 'left final right')
      service = new MemoryVoiceService()
      const edited = Object.assign(new Page(), page, { voiceRun: new VoicePageRun(), input: 'before' })
      edited.startComposerVoice()
      service.emit(1, VoicePhase.Listening, 'raw')
      edited.cancelPageVoice(false)
      edited.input = 'new draft'
      service.options.get(1).onInsert(1, 'polished')
      service.emit(1, VoicePhase.Done)
      assert.equal(edited.input, 'new draft')
      assert.equal(edited.voicePreview, undefined)
      const polishing = Object.assign(new Page(), page, { voiceRun: new VoicePageRun(), input: 'base' })
      service = new MemoryVoiceService()
      polishing.startComposerVoice()
      polishing.voiceRun.stop(true)
      service.emit(1, VoicePhase.Refining, 'raw')
      polishing.input = 'edited during polishing'
      service.options.get(1).onInsert(1, 'polished')
      service.emit(1, VoicePhase.Done)
      assert.equal(polishing.input, 'edited during polishing')
      assert.deepEqual(sent, allowed ? ['draft final'] : [])
      if (pageName === 'TaskPage' && allowed) {
        for (const phase of [VoicePhase.Done, VoicePhase.Error, VoicePhase.Cancelled, 'user-cancel']) {
          service = new MemoryVoiceService()
          const task = Object.assign(new Page(), page, { voiceRun: new VoicePageRun() })
          task.startComposerVoice()
          let moves = 0
          task.afterVoiceInsert = () => moves++
          if (phase === 'user-cancel') task.cancelPageVoice()
          else {
            task.voiceRun.stop()
            service.emit(1, phase)
            service.emit(1, phase)
          }
          assert.equal(moves, phase === 'user-cancel' ? 0 : 1)
        }
      }
    }
  })
}
