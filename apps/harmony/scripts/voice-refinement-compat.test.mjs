// Tier 1. Inspect the bytes dispatched by both production operations without using a real account.
import assert from 'node:assert/strict'
import { createHash } from 'node:crypto'
import { readFileSync } from 'node:fs'
import { stripTypeScriptTypes } from 'node:module'
import test from 'node:test'

const root = new URL('../entry/src/main/ets/core/voice/', import.meta.url)
const source = name => readFileSync(new URL(name + '.ets', root), 'utf8')
const regionUrls = ['https://voice.cindy.com.cn', 'https://voice.cindy.app']
const digest = text => createHash('sha256').update(text, 'utf8').digest('hex')
const golden = '4c2b6865d0c987ea8165f652eb9f38786a8a6ebe463deb4dba9ec6f171c262d3'
const js = stripTypeScriptTypes([source('VoiceContract'), source('VoiceRefinerPrompt'), source('VoiceRefinement')]
  .join('\n').replace(/^import .*;$/gm, '').replaceAll('export ', ''), { mode: 'transform' })
const Refiner = Function(js + '\nreturn HarmonyVoiceRefiner')()

for (const baseUrl of regionUrls) {
  test(baseUrl + ' sends the v20 system and envelope on both endpoints', async () => {
    const calls = []
    const refiner = new Refiner({ async post(url, token, body) {
      calls.push({ url, body: JSON.parse(body) })
      return { statusCode: 200, body: '{"text":"测试。"}' }
    } })
    const input = { baseUrl, sessionId: 'fixture', language: 'zh', transcript: '测试',
      context: { dictionary: [], history: [] }, requestLimit: 2,
      accessToken: async () => 'fixture', isCurrent: () => true }
    await refiner.warmup(input)
    await refiner.refine(input)
    assert.deepEqual(calls.map(call => call.url), ['refine-warmup', 'refine?provider=auto']
      .map(path => baseUrl + '/api/voice/sessions/fixture/' + path))
    for (const [index, { body }] of calls.entries()) {
      const [system, user] = body.messages
      assert.equal(system.role, 'system')
      assert.equal(digest(system.content), golden)
      assert.notEqual(digest(system.content.replace('。', '！')), golden)
      const payload = JSON.parse(user.content)
      assert.equal(payload.schemaName, 'dictation_refinement')
      assert.equal(payload.input.promptVersion, 'dictation-refinement.zh.v20')
      assert.equal(payload.input.dictationText, index ? '测试' : '')
    }
    assert.equal(calls[0].body.prompt_cache_key, calls[1].body.prompt_cache_key)
  })
}
