// Tier 1. Exercise the real service with an in-memory microphone, ASR and refiner.
// A delayed permission or provider event must never insert into a newer draft.
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { registerHooks, stripTypeScriptTypes } from 'node:module'
import { readFileSync } from 'node:fs'

const root = new URL('../entry/src/main/ets/core/voice/', import.meta.url)
const modules = {
  '@kit.CoreSpeechKit': 'export const speechRecognizer={createEngine:async options=>globalThis.localFixture(options)}',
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
      if (name === './LocalSpeech' || name === '../voice-call/VoiceAudioOwner') return {url:new URL(name + '.ets',root).href,shortCircuit:true}
      if (name === './VoiceContract') return { url: new URL('VoiceContract.ets', root).href, shortCircuit: true }
      if (Object.hasOwn(modules, name)) return { url: 'data:text/javascript,' + encodeURIComponent(modules[name]), shortCircuit: true }
    }
    return next(name, context)
  },
  load(url, context, next) {
    if (url.startsWith(new URL('../',root).href) && url.endsWith('.ets')) {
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

test('pause refinement only affects final text and a cancelled run preserves raw ASR', async t => {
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
  assert.equal(latest.partial,'Raw.')
  receive({type:'partial',text:'Raw. More.'})
  assert.equal(latest.partial,'Raw. More.')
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
  session.noteTranscript('这个第一句。', 100)
  session.tick(2200, request)
  await tick()
  const raw = '这个第一句。然后继续'
  session.noteTranscript(raw, 2300)
  session.tick(4500, request)
  await tick()
  assert.deepEqual(calls, ['这个第一句。', '然后继续'])
  assert.equal((await session.finalize({ ...request, transcript: raw })).text, '这是第一句话。然后继续。')
})

for (const scenario of ['offline', 'online', 'disconnect', 'timeout', 'cancel']) {
  test('Chinese single capture ' + scenario + ' uses 640-byte frames and releases local recognition', async t => {
    if (scenario === 'timeout') t.mock.timers.enable({apis:['setTimeout']})
    let listener, cloud, released = 0, preview
    const chunks = [], inserted = []
    globalThis.localFixture = options => {
      assert.equal(options.online,1)
      assert.equal(options.extraParams.recognizerMode,'long')
      return {
        setListener(value){listener=value},
        startListening({sessionId}){listener.onStart(sessionId,'')},
        writeAudio(sessionId, bytes){
          chunks.push(bytes)
          listener.onResult(sessionId,{result:'本地',isFinal:false,isLast:false})
        },
        finish(sessionId){listener.onComplete(sessionId,'')},
        shutdown(){released++}
      }
    }
    globalThis.fixtureAsr = () => ({
      async start(){if(scenario==='offline')throw new Error('network')},
      async stop(){},appendAudio(){},onEvent(fn){cloud=fn},
      async flushAudio(){
        if (scenario==='timeout') return new Promise(()=>{})
        cloud({type:'stable', text:'云端'})
      }
    })
    globalThis.refineFixture = async input => ({text:input.transcript,refined:false,fallback:true})
    const service = new VoiceInputService()
    service.subscribe(value=>{preview=value.partial})
    const id = service.start({language:'zh-Hans',context:{},permission:{request:async()=>true},
      onInsert:(_,text)=>inserted.push(text)})
    await tick()
    globalThis.captureFrame(new Uint8Array(318).fill(1).buffer)
    globalThis.captureFrame(new Uint8Array(324).fill(2).buffer)
    assert.equal(preview,'本地')
    assert.equal(chunks[0].length,640)
    assert.equal(chunks[0][317],1)
    assert.equal(chunks[0][318],2)
    if (scenario==='disconnect') cloud({type:'disconnected'})
    if (scenario==='cancel') service.cancel(id)
    else service.stop(id)
    await tick()
    if (scenario==='timeout') {
      t.mock.timers.tick(4000)
      await tick()
    }
    assert.deepEqual(inserted,scenario==='cancel'?[]:[scenario==='online'?'云端':'本地'])
    assert.equal(released,1)
  })
}

for (const scenario of ['both failed','cloud partial','rate limit']) {
  test('hybrid ASR handles ' + scenario, async () => {
    let local, cloud, state, starts = 0
    const inserted = []
    globalThis.localFixture = () => ({
      setListener(value){local=value},
      startListening({sessionId}){local.onStart(sessionId,'')},
      finish(sessionId){local.onComplete(sessionId,'')},
      shutdown(){}
    })
    globalThis.fixtureAsr = () => ({
      async start(){starts++}, async stop(){}, onEvent(fn){cloud=fn},
      async flushAudio(){throw new Error('network')}
    })
    const service = new VoiceInputService()
    if (scenario==='rate limit') service.waitUntil=Date.now()+60000
    service.subscribe(value=>{state=value})
    const id=service.start({language:'zh-CN',context:{},permission:{request:async()=>true},
      onInsert:(_,text)=>inserted.push(text)})
    await tick()
    if (scenario==='cloud partial') {
      cloud({type:'partial',text:'已有文字'})
      service.stop(id)
      await tick()
      assert.deepEqual(inserted,['已有文字'])
    } else {
      if (scenario==='both failed') cloud({type:'disconnected'})
      local.onError('',1,'')
      assert.equal(state.phase,'error')
      assert.equal(state.failure,scenario==='rate limit'?'rateLimit':'network')
      assert.equal(starts,scenario==='rate limit'?0:1)
    }
  })
}

test('stopping before the local engine starts still inserts its text while rate limited', async () => {
  let local, session
  const inserted = []
  globalThis.localFixture = () => ({
    setListener(value){local=value},
    startListening({sessionId}){session=sessionId},
    finish(sessionId){local.onResult(sessionId,{result:'本地',isFinal:true,isLast:true})},
    shutdown(){}
  })
  globalThis.fixtureAsr = () => ({async start(){}, async stop(){}, onEvent(){}, async flushAudio(){}})
  const service = new VoiceInputService()
  service.waitUntil = Date.now() + 60000
  const id = service.start({language:'zh-CN',context:{},permission:{request:async()=>true},
    onInsert:(_,text)=>inserted.push(text)})
  await tick()
  service.stop(id)
  await tick()
  local.onStart(session,'')
  await tick()
  assert.deepEqual(inserted,['本地'])
})

for (const recovered of [true, false]) {
  test('Chinese recording waits for one recovery and finishes with ' + (recovered ? 'cloud' : 'local'), async () => {
    let local, cloud, attempts = 0, flushes = 0
    const gate = Promise.withResolvers()
    const inserted = []
    globalThis.localFixture = () => ({
      setListener(value){local=value},
      startListening({sessionId}){local.onStart(sessionId,'')},
      writeAudio(sessionId){local.onResult(sessionId,{result:'本地',isFinal:false,isLast:false})},
      finish(sessionId){local.onComplete(sessionId,'')},
      shutdown(){}
    })
    globalThis.fixtureAsr = () => ({
      async start(){}, async stop(){}, appendAudio(){}, onEvent(fn){cloud=fn},
      recover(){attempts++;return gate.promise},
      async flushAudio(){flushes++;cloud({type:'stable',text:'云端'})}
    })
    globalThis.refineFixture = async input => ({text:input.transcript,refined:false,fallback:true})
    const service = new VoiceInputService()
    const id=service.start({language:'zh-CN',context:{},permission:{request:async()=>true},
      onInsert:(_,text)=>inserted.push(text)})
    await tick()
    if (recovered) local.onError('',1,'')
    cloud({type:'disconnected'})
    cloud({type:'error'})
    globalThis.captureFrame(new Uint8Array(640).fill(2).buffer)
    service.stop(id)
    await tick()
    assert.equal(attempts,1)
    assert.equal(flushes,0)
    assert.deepEqual(inserted,[])
    if (recovered) gate.resolve()
    else gate.reject(new Error('network'))
    await tick()
    assert.equal(flushes,recovered?1:0)
    assert.deepEqual(inserted,[recovered?'云端':'本地'])
  })
}

test('a long Chinese recording survives every later disconnect once recognition resumes', async () => {
  let local, cloud, attempts = 0
  const phases = [], inserted = []
  globalThis.localFixture = () => ({
    setListener(value){local=value},
    startListening({sessionId}){local.onStart(sessionId,'')},
    writeAudio(){}, finish(){}, shutdown(){}
  })
  globalThis.fixtureAsr = () => ({
    async start(){}, async stop(){}, appendAudio(){}, onEvent(fn){cloud=fn},
    async recover(){attempts++},
    async flushAudio(){cloud({type:'stable',text:'一二三四'})}
  })
  globalThis.refineFixture = async input => ({text:input.transcript,refined:false,fallback:true})
  const service = new VoiceInputService()
  service.subscribe(state => phases.push(state.phase))
  const id=service.start({language:'zh-CN',context:{},permission:{request:async()=>true},
    onInsert:(_,text)=>inserted.push(text)})
  await tick()
  local.onError('',1002200003,'')
  for (const text of ['一','一二','一二三']) {
    cloud({type:'disconnected'})
    await tick()
    cloud({type:'partial',text})
  }
  assert.equal(attempts,3)
  assert.equal(phases.at(-1),'listening')
  service.stop(id)
  await tick()
  assert.deepEqual(inserted,['一二三四'])
})

test('unavailable Chinese engine permits repeated cloud recovery beyond three seconds', async t => {
  t.mock.timers.enable({apis:['setTimeout']})
  let cloud, attempts = 0
  const inserted = []
  globalThis.localFixture = () => { throw new Error('missing local model') }
  globalThis.fixtureAsr = () => ({
    async start(){}, async stop(){}, onEvent(fn){cloud=fn},
    recover(){attempts++;return new Promise(resolve=>setTimeout(resolve,3500))},
    async flushAudio(){cloud({type:'stable',text:'恢复后'})}
  })
  globalThis.refineFixture = async input => ({text:input.transcript,refined:false,fallback:true})
  const service = new VoiceInputService()
  const id=service.start({language:'zh-CN',context:{},permission:{request:async()=>true},
    onInsert:(_,text)=>inserted.push(text)})
  await tick()
  for (const type of ['disconnected','error']) {
    cloud({type})
    t.mock.timers.tick(3500)
    await tick()
  }
  service.stop(id)
  await tick()
  assert.equal(attempts,2)
  assert.deepEqual(inserted,['恢复后'])
})

test('traditional Chinese locales never start the simplified Chinese recognizer', async () => {
  let localStarts = 0
  globalThis.localFixture = () => { localStarts++;throw new Error('unexpected local engine') }
  globalThis.fixtureAsr = () => ({async start(){},async stop(){},onEvent(){}})
  const service = new VoiceInputService()
  for (const language of ['zh-Hant','zh-Hant-TW','zh-TW','zh-HK','zh-MO']) {
    const id=service.start({language,context:{},permission:{request:async()=>true},onInsert(){}})
    await tick()
    service.cancel(id)
  }
  assert.equal(localStarts,0)
})
