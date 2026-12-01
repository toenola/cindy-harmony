// Tier 1. Inspect the bytes dispatched by both production operations without using a real account.
import assert from 'node:assert/strict'
import { createHash } from 'node:crypto'
import { readFileSync } from 'node:fs'
import { stripTypeScriptTypes } from 'node:module'
import test from 'node:test'
import * as segments from '../entry/src/main/ets/core/voice/portable/pauseRefinement.js'
import { joinRefinedSegments } from '../entry/src/main/ets/core/voice/portable/pauseRefinement.js'
import { buildFuzzyUserDictionaryMatches } from '../entry/src/main/ets/core/voice/portable/dictionaryFuzzyMatch.js'

const root = new URL('../entry/src/main/ets/core/voice/', import.meta.url)
const source = name => readFileSync(new URL(name + '.ets', root), 'utf8')
const regionUrls = ['https://voice.cindy.com.cn', 'https://voice.cindy.app']
const digest = text => createHash('sha256').update(text, 'utf8').digest('hex')
const golden = '4c2b6865d0c987ea8165f652eb9f38786a8a6ebe463deb4dba9ec6f171c262d3'
const js = stripTypeScriptTypes([source('VoiceContract'), source('VoiceRefinerPrompt'), source('VoiceRefinement')]
  .join('\n').replace(/^import .*;$/gm, '').replaceAll('export ', ''), { mode: 'transform' })
const Refiner = Function('joinRefinedSegments','buildFuzzyUserDictionaryMatches','voiceDiagnostic','VoiceDiagnosticEvent',
  js + '\nreturn HarmonyVoiceRefiner')(joinRefinedSegments,buildFuzzyUserDictionaryMatches,()=>{}, {})

const upstream = readFileSync(new URL('../../../packages/voice-input-core/src/DictationRefiner.ts', import.meta.url), 'utf8')
const prompt = upstream.match(/export const DEFAULT_DICTATION_REFINER_SYSTEM_PROMPT: string = \`([^\`]*)\`\.trim\(\);/)
assert.ok(prompt, 'Update the upstream prompt reader if the declaration changes')
const upstreamSystem = prompt[1].trim()
const version = upstream.match(/export const DEFAULT_DICTATION_REFINER_PROMPT_VERSION = '([^']+)';/)[1]

for (const baseUrl of regionUrls) {
  test(baseUrl + ' sends the v20 system and envelope on both endpoints', async () => {
    const calls = []
    const refiner = new Refiner({ async post(url, token, body) {
      calls.push({ url, body: JSON.parse(body) })
      return { statusCode: 200, body: JSON.stringify({ choices: [{ message: { content: JSON.stringify({ text: "测试。" }) } }] }) }
    } })
    const input = { baseUrl, sessionId: 'fixture', language: 'zh', transcript: '测试',
      context: { dictionary: [], history: [] }, requestLimit: 2,
      accessToken: async () => 'fixture', isCurrent: () => true }
    await refiner.warmup(input)
    assert.equal(await refiner.refine(input), '测试。')
    assert.deepEqual(calls.map(call => call.url), ['refine-warmup', 'refine?provider=auto']
      .map(path => baseUrl + '/api/voice/sessions/fixture/' + path))
    for (const [index, { body }] of calls.entries()) {
      const [system, user] = body.messages
      assert.equal(system.role, 'system')
      assert.equal(user.role, 'user')
      assert.equal(system.content, upstreamSystem)
      if (index === 0) {
        assert.deepEqual(Object.keys(body).sort(), ['messages', 'prompt_cache_key'])
      } else {
        assert.equal(body.model, 'auto')
        assert.equal(body.stream, true)
        assert.deepEqual(body.response_format, { type: 'json_object' })
        assert.deepEqual(body.stream_options, { include_usage: true })
      }
      assert.equal(digest(system.content), golden)
      assert.notEqual(digest(system.content.replace('。', '！')), golden)
      const payload = JSON.parse(user.content)
      assert.equal(payload.schemaName, 'dictation_refinement')
      assert.equal(payload.input.promptVersion, version)
      assert.equal(payload.input.dictationText, index ? '测试' : '')
    }
    assert.equal(calls[0].body.prompt_cache_key, calls[1].body.prompt_cache_key)
  })
}

test('request includes a tone-insensitive exact pinyin hint and excludes loose collisions', async () => {
  const payloads = []
  const refiner = new Refiner({async post(url, token, body) {
    payloads.push(JSON.parse(JSON.parse(body).messages[1].content).input)
    return { statusCode:200, body:'{}' }
  }})
  for (const transcript of ['先连上新洞看看','我们看下星通的数据']) {
    await refiner.refine({baseUrl:regionUrls[0],sessionId:transcript,language:'zh',transcript,
      context:{dictionary:['心动'],history:[]},requestLimit:2,accessToken:async()=>'fixture',isCurrent:()=>true})
  }
  assert.match(payloads[0].userDictionaryMatches,/心动/)
  assert.equal(payloads[1].userDictionaryMatches,undefined)
})

// Exercise the production pause coordinator, budget and prompt builder; only HTTP is simulated.
function compileFixture(name, result, dependencies) {
  const js = stripTypeScriptTypes(source(name).replace(/^import .*;$/gm, '').replaceAll('export ', ''), {mode:'transform'})
  return Function(...Object.keys(dependencies), js + '\nreturn ' + result)(...Object.values(dependencies))
}
const Pause = compileFixture('VoicePauseRefinement', 'VoicePauseRefinement', segments)
const input = { baseUrl:regionUrls[0], sessionId:'pause', language:'zh', transcript:'',
  context:{dictionary:[],history:[]}, accessToken:async()=>'fixture', isCurrent:()=>true, requestLimit:3 }
const ok = text => ({ statusCode:200, body:JSON.stringify({choices:[{message:{content:JSON.stringify({text})}}]}) })

test('short final waits for a pending preview, normalizes whitespace and preserves the prefix on 429', async () => {
  let release
  const calls = []
  const refiner = new Refiner({async post(url, token, body) {
    const payload = JSON.parse(JSON.parse(body).messages[1].content).input
    calls.push(payload)
    if (calls.length === 1) return new Promise(resolve => { release = () => resolve(ok('First sentence.')) })
    return {statusCode:429, body:''}
  }})
  const pause = new Pause(refiner)
  pause.noteTranscript('first   sentence', 1)
  pause.tick(2100,input,()=>{})
  await Promise.resolve()
  const final = pause.finalize({...input,transcript:'first\nsentence second sentence'})
  assert.equal(calls.length,1)
  release()
  const result = await final
  assert.deepEqual(calls.map(p=>p.dictationText),['first sentence','second sentence'])
  assert.equal(calls[1].context.selectionBefore,'First sentence.')
  assert.deepEqual(result,{text:'First sentence. second sentence',refined:true,fallback:false})
  assert.equal(refiner.remaining(input),0)
})

test('first chunk 429 blocks all later requests; invalid sessions have no remaining budget', async () => {
  let posts = 0
  const refiner = new Refiner({async post() {posts++;return {statusCode:429,body:''}}})
  const raw = '甲。'.repeat(720)
  assert.equal(refiner.remaining({...input, sessionId:''}),0)
  assert.equal(refiner.remaining({...input, isCurrent:()=>false}),0)
  assert.deepEqual(await new Pause(refiner).finalize({...input,transcript:raw}),{text:raw,refined:false,fallback:true})
  assert.equal(posts,1)
})

test('limit one reserves the sole request for final refinement', async () => {
  let posts = 0
  const refiner = new Refiner({async post() {posts++;return ok('最终。')}})
  const request = {...input,requestLimit:1,transcript:'最终'}
  const pause = new Pause(refiner)
  pause.noteTranscript(request.transcript,1)
  pause.tick(2100,request,()=>assert.fail('preview while budget reserved'))
  await Promise.resolve()
  assert.equal(posts,0)
  assert.equal((await pause.finalize(request)).text,'最终。')
  assert.equal(posts,1)
  assert.equal(refiner.remaining(request),0)
})

test('alias-free dictionary entry beyond the prompt cutoff reaches the fuzzy matches', async () => {
  const entries = [{text:'甲'.repeat(4100),frequency:1,aliases:[]},{text:'心动',frequency:88,aliases:[]}]
  const services = {moduleScope:'scope',usageCardOwner:'',isSharedTaskPeer:()=>false,
    tasks:{deviceList:[{deviceId:'fixture',remoteControlEnabled:true}]},
    voiceDictionary:{hydrate:async()=>{},snapshot:()=>({entries})}}
  const loadContext = compileFixture('VoiceDictionaryContext','loadVoiceContext',{
    AppServices:{instance:services},buildVoiceDictionaryEntryViews:([snapshot])=>snapshot.entries,
    getVoiceHistoryStore:()=>({read:()=>[]})})
  const context = await loadContext('fixture','','',()=>true)
  assert.deepEqual(context.dictionaryAliasHints[1],{term:'心动',frequency:88,aliases:[]})
  let payload
  const refiner = new Refiner({async post(url,token,body) {
    payload = JSON.parse(JSON.parse(body).messages[1].content).input
    return ok('先连上心动看看')
  }})
  await refiner.refine({...input,context,transcript:'先连上新洞看看'})
  assert.ok(!payload.context.userDictionary.includes('心动'))
  assert.match(payload.userDictionaryMatches,/心动/)
})
