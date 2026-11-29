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
  './VoiceRefinement': 'export function getVoiceRefiner(){return {warmup:async()=>{},refineResult:(...args)=>globalThis.refineFixture(...args)}}'
}
registerHooks({
  resolve(name, context, next) {
    if (context.parentURL?.startsWith(root.href)) {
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
  service.stop(id)
  await tick()
  assert.equal(latest.refined,'')
  assert.equal(latest.transcript,'Raw. More.')
  assert.deepEqual(inserted,['Raw. More.'])
  resolvePreview=undefined
  const second = await beginPause()
  service.cancel(second)
  resolvePreview()
  await tick()
  assert.equal(latest.phase,'cancelled')
  assert.equal(latest.partial,'Raw.')
})
