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
