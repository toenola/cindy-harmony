// Tier 1. Exercise the real service with an in-memory microphone, ASR and refiner.
// A delayed permission or provider event must never insert into a newer draft.
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { registerHooks, stripTypeScriptTypes } from 'node:module'
import { readFileSync } from 'node:fs'

const root = new URL('../entry/src/main/ets/core/voice/', import.meta.url)
const modules = {
  '@kit.PerformanceAnalysisKit': 'export const hilog={info(){}}',
  '@kit.ArkTS': 'export const util={}',
  './VoiceCapture': 'export class VoiceCapture {async start(frame){globalThis.captureFrame=frame} async close(){}}',
  './VoiceSessionClient': 'export class VoiceSessionClient {limit=1;sessionId="fixture";sameAccount(){return true}close(){}}',
  './VoiceGzip': 'export function voiceGzip(){}',
  './VoiceWsClient': 'export class VoiceWsClient {}',
  './portable/HostedAsrAdapters': 'export function createHosted(){return globalThis.fixtureAsr()}',
  './VoiceRefinement': 'export function getVoiceRefiner(){return {remaining:()=>2,warmup:async()=>{},refineResult:(...args)=>globalThis.refineFixture(...args)}}'
}
registerHooks({
  resolve(name, context, next) {
    if (context.parentURL?.startsWith(root.href)) {
      if (name === './portable/AdaptiveVoicedDetector') return {url:new URL('portable/AdaptiveVoicedDetector.js',root).href,shortCircuit:true}
      if (name === './portable/pauseRefinement') return {url:new URL('portable/pauseRefinement.js',root).href,shortCircuit:true}
      if (name === './VoicePauseRefinement') return {url:new URL('VoicePauseRefinement.ets',root).href,shortCircuit:true}
      if (name === './VoiceContract') return { url: new URL('VoiceContract.ets', root).href, shortCircuit: true }
      if (Object.hasOwn(modules, name)) return { url: 'data:text/javascript,' + encodeURIComponent(modules[name]), shortCircuit: true }
    }
    return next(name, context)
  },
  load(url, context, next) {
    if (url.startsWith(root.href) && url.endsWith('.ets')) {
      const source = stripTypeScriptTypes(readFileSync(new URL(url), 'utf8')
        .replace('getVoiceRefiner, HarmonyVoiceRefiner, VoiceRefinementResult','getVoiceRefiner')
        .replace("import { VoiceRefineRequest }", "import type { VoiceRefineRequest }"), { mode: 'transform' })
      return { format: 'module', source, shortCircuit: true }
    }
    return next(url, context)
  }
})
const { VoiceInputService } = await import(new URL('VoiceInputService.ets', root))
const tick = () => new Promise(resolve => setImmediate(resolve))

test('one owner, cancelled permission, late transcript and successful final insertion', async () => {
  globalThis.refineFixture = async () => ({text:"refined",refined:true,fallback:false})
  let receive
  globalThis.fixtureAsr = () => ({start:async()=>{},stop:async()=>{},
    onEvent(listener){receive=listener},flushAudio:async()=>receive({type:'stable', text:'raw'})})
  const service = new VoiceInputService()
  const phases = [], inserted = []
  service.subscribe(s => phases.push(s.phase))
  let grant
  const options = { language:'en',context:{},permission:{request:()=>new Promise(resolve=>{grant=resolve})},
    onInsert:(id,text)=>inserted.push([id,text]) }
  const cancelled = service.start(options)
  assert.equal(service.start(options),0)
  service.stop(cancelled)
  grant(true)
  await tick()
  assert.equal(phases.at(-1),'cancelled')
  const active = service.start({...options, permission:{request:async()=>true}})
  await tick()
  service.stop(cancelled)
  assert.equal(phases.at(-1),'listening')
  service.stop(active)
  await tick()
  assert.deepEqual(phases.slice(-5),['stopping','transcribing','transcribing','refining','done'])
  receive({type:'stable',text:'late'})
  assert.equal(phases.at(-1),'done')
  assert.deepEqual(inserted,[[active,'refined']])
})

test('pause preview preserves raw ASR on final fallback and ignores a late cancelled preview', async t => {
  let now = 10000, receive, resolvePreview, latest
  t.mock.method(Date, 'now', () => now)
  globalThis.fixtureAsr = () => ({start:async()=>{},stop:async()=>{},appendAudio(){},
    onEvent(listener){receive=listener},flushAudio:async()=>{}})
  const context = {dictionaryAliasHints:['fixture']}
  globalThis.refineFixture = async (input, final=true) => {
    assert.equal(input.context,context)
    if (final) return {text:input.transcript, refined:false, fallback:true}
    return new Promise(resolve => { resolvePreview = () => resolve({text:'Preview',refined:true,fallback:false}) })
  }
  const service = new VoiceInputService()
  service.subscribe(s=>{latest=s})
  const inserted = []
  const options = {language:'en',context,permission:{request:async()=>true},onInsert:(_,text)=>inserted.push(text)}
  async function beginPause() {
    const id = service.start(options)
    await tick()
    receive({type:'partial',text:'Raw.'})
    now += 2100
    globalThis.captureFrame(new Int16Array(100).fill(512).buffer)
    assert.equal(resolvePreview,undefined)
    now += 2100
    globalThis.captureFrame(new ArrayBuffer(200))
    return id
  }
  const id = await beginPause()
  resolvePreview()
  await tick()
  assert.equal(latest.partial,'Preview')
  receive({type:'partial',text:'Raw. More.'})
  assert.equal(latest.partial,'Preview More.')
  service.stop(id)
  await tick()
  assert.equal(latest.refined,'Preview More.')
  assert.equal(latest.transcript,'Raw. More.')
  assert.deepEqual(inserted,['Preview More.'])
  resolvePreview=undefined
  const second = await beginPause()
  service.cancel(second)
  resolvePreview()
  await tick()
  assert.equal(latest.phase,'cancelled')
  assert.equal(latest.partial,'Raw.')
})

test('retained audio bypasses microphone and replays in 200 ms packets before insertion', async () => {
  let listener
  const packets = [], inserted = []
  globalThis.fixtureAsr = () => ({start:async()=>{}, stop:async()=>{},
    onEvent(fn){listener=fn}, appendAudio(bytes){packets.push(bytes.byteLength)},
    flushAudio:async()=>listener({type:'stable',text:'recognized'})})
  globalThis.refineFixture = async input => ({text:input.transcript,refined:false,fallback:true})
  globalThis.captureFrame = undefined
  const service = new VoiceInputService()
  service.start({language:'en',context:{},permission:{request:async()=>true},
    replay:[new ArrayBuffer(4800),new ArrayBuffer(4800)],onInsert:(_,text)=>inserted.push(text)})
  await tick()
  assert.equal(globalThis.captureFrame,undefined)
  assert.deepEqual(packets,[6400,3200])
  assert.deepEqual(inserted,['recognized'])
})

test('disconnect during replay stops later packets and never inserts', async () => {
  let listener, packets = 0, state
  globalThis.fixtureAsr = () => ({start:async()=>{}, stop:async()=>{},
    onEvent(fn){listener=fn},appendAudio(){packets++;listener({type:'disconnected'})},
    flushAudio(){throw Error('must not flush after disconnect')}})
  const service = new VoiceInputService()
  service.subscribe(s=>{state=s})
  service.start({language:'en',context:{},permission:{request:async()=>true},
    replay:[new ArrayBuffer(20000)],onInsert(){assert.fail('unexpected insertion')}})
  await tick()
  assert.equal(packets,1)
  assert.equal(state.failure,'network')
  assert.equal(state.phase,'error')
})

test('long dictation preserves an unrefined suffix and finalizes only the last chunk', async () => {
  const { VoicePauseRefinement } = await import(new URL('VoicePauseRefinement.ets',root))
  const requests = []
  const session = new VoicePauseRefinement({remaining:()=>2,async refineResult(request, final) {
    requests.push([request.transcript,final,request.precedingRefinedText])
    const changed = requests.length === 1
    return {text:changed ? '首段。' : request.transcript,refined:changed,fallback:!changed}
  }})
  const first = '甲'.repeat(530)+'。'
  const tail = '乙'.repeat(480)+'。'
  const rawTail = '丙'.repeat(360)
  const result = await session.finalize({transcript:first+tail+rawTail,sessionId:'test',isCurrent:()=>true})
  assert.deepEqual(requests,[[first,false,''],[tail,true,'首段。']])
  assert.equal(result.text,'首段。'+tail+rawTail)
  assert.equal(result.refined,true)
})

test('two quiet pauses refine only new words and remove a model echo at the join', async () => {
  const { VoicePauseRefinement } = await import(new URL('VoicePauseRefinement.ets', root))
  const calls = []
  const session = new VoicePauseRefinement({
    remaining: () => 2,
    async refineResult(input) {
      calls.push(input.transcript)
      return { text: calls.length === 1 ? '这是第一句话。' : '第一句话。然后继续。', refined: true, fallback: false }
    }
  })
  const request = { sessionId: 'pauses', isCurrent: () => true }
  const previews = []
  session.noteTranscript('这个第一句。', 100)
  session.tick(2200, request, value => previews.push(value))
  await tick()
  const raw = '这个第一句。然后继续'
  session.noteTranscript(raw, 2300)
  session.tick(4500, request, value => previews.push(value))
  await tick()
  assert.deepEqual(calls, ['这个第一句。', '然后继续'])
  assert.deepEqual(previews, ['这是第一句话。', '这是第一句话。然后继续。'])
  assert.equal((await session.finalize({ ...request, transcript: raw })).text, previews[1])
})
