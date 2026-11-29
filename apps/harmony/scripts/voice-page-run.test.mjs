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

const { VoiceDraftRange, VoicePageRun } = await import(pageRunUrl)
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
  emit(id, phase) {
    this.last = { runId: id, phase }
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
