// Tier 1. The terminal frame must use a negative sequence and no gzip payload.
// Candidate allocation and cancellation use the production hosted provider.
import assert from 'node:assert/strict'
import test from 'node:test'
import { gzipSync, gunzipSync } from 'node:zlib'
const gzip = async (bytes, decompress) => decompress ? gunzipSync(bytes) : gzipSync(bytes)
import { createHosted, decodeVolcengineMessage } from '../entry/src/main/ets/core/voice/portable/HostedAsrAdapters.js'

function provider(ticket) {
  return createHosted('en', ticket, () => { throw new Error('Unexpected socket') },
    value => new TextEncoder().encode(value), bytes => new TextDecoder().decode(bytes), gzip)
}

test('Volcengine server JSON uses network byte order', async () => {
  provider(() => {})
  const response = await decodeVolcengineMessage(Uint8Array.from([17, 147, 16, 0, 255, 255, 255, 254, 0, 0, 0, 2, 123, 125]))
  assert.equal(response.sequence, -2)
  assert.deepEqual(response.payload, {})
})
test('a shared quota response stops candidate failover', async () => {
  const attempts = []
  const asr = provider(async name => { attempts.push(name); throw new Error('rateLimit') })
  await assert.rejects(asr.start(), /rateLimit/)
  assert.deepEqual(attempts, ['litellm-volcengine-sauc-asr'])
})
test('unavailable providers advance once through the Mobile chain', async () => {
  const attempts = []
  const asr = provider(async name => { attempts.push(name); throw new Error('network') })
  await assert.rejects(asr.start(), /network/)
  assert.deepEqual(attempts, ['litellm-volcengine-sauc-asr', 'litellm-qwen3-asr-flash-realtime', 'litellm-gpt-realtime-whisper'])
})
test('stopping during allocation discards its late ticket', async () => {
  let release
  let attempts = 0
  const asr = provider(() => { attempts++; return new Promise(resolve => { release = resolve }) })
  const start = asr.start()
  await asr.stop()
  release({websocketUrl:'wss://invalid.test', authorizationToken:'fixture'})
  await assert.rejects(start, /stopped/)
  assert.equal(attempts, 1)
})

test('Volcengine handshake, gzip audio, transcript and final packet use the Mobile wire profile', async () => {
  let events
  const sent = [], output = []
  const asr = createHosted('en', async () => ({websocketUrl:'wss://invalid.test',authorizationToken:'fixture'}),
    (_address, headers, callbacks) => {
      assert.equal(headers.Authorization, 'Bearer fixture')
      events = callbacks
      queueMicrotask(callbacks.open)
      return {send(data){sent.push(new Uint8Array(data))},close(){}}
    }, value=>new TextEncoder().encode(value),bytes=>new TextDecoder().decode(bytes), gzip)
  asr.onEvent(event=>output.push(event))
  await asr.start()
  await new Promise(resolve=>setImmediate(resolve))
  const init = JSON.parse(gunzipSync(sent[0].subarray(8)).toString())
  assert.equal(init.request.model_name, 'bigmodel')
  assert.equal(init.audio.rate,16000)
  const pcm = new Int16Array(3200).fill(350)
  asr.appendAudio(pcm.buffer)
  await new Promise(resolve=>setImmediate(resolve))
  assert.deepEqual(gunzipSync(sent[1].subarray(12)), Buffer.from(pcm.buffer))
  const flush = asr.flushAudio()
  // Same final header, negative sequence and gzipped JSON as Mobile's Volc fixture.
  const payload = gzipSync(JSON.stringify({result:{text:'hello',utterances:[{text:'hello',definite:true}]}}))
  const packet = Buffer.alloc(12 + payload.length)
  packet.set([0x11,0x93,0x11,0]);packet.writeInt32BE(-2,4);packet.writeUInt32BE(payload.length,8)
  packet.set(payload,12)
  events.message(Uint8Array.from(packet).buffer)
  await flush
  assert(output.some(e=>e.text==='hello'))
  await asr.stop()
})
