// Tier 1. The terminal frame must use a negative sequence and no gzip payload.
// Candidate allocation and cancellation use the production hosted provider.
import assert from 'node:assert/strict'
import test from 'node:test'
import { gzipSync, gunzipSync } from 'node:zlib'
const gzip = async (bytes, decompress) => decompress ? gunzipSync(bytes) : gzipSync(bytes)
import { createHosted, MobileRealtimeAsrProvider, decodeVolcengineMessage, buildSessionUpdateMessage } from '../entry/src/main/ets/core/voice/portable/HostedAsrAdapters.js'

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
    }, value=>new TextEncoder().encode(value),bytes=>new TextDecoder().decode(bytes), gzip, () => ({dictionary:['Cindy'],history:[]}))
  asr.onEvent(event=>output.push(event))
  await asr.start()
  await new Promise(resolve=>setImmediate(resolve))
  const init = JSON.parse(gunzipSync(sent[0].subarray(8)).toString())
  assert.equal(init.request.model_name, 'bigmodel')
  assert.deepEqual(JSON.parse(init.request.corpus.context).hotwords,[{word:'Cindy'}])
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

test('reconnecting resends every packet after the last confirmed sentence and nothing before it', async () => {
  const sockets = [], output = []
  const asr = createHosted('zh-CN', async () => ({websocketUrl:'wss://invalid.test',authorizationToken:'fixture'}),
    (_address, _headers, callbacks) => {
      const sent = []
      sockets.push({ sent, callbacks })
      queueMicrotask(callbacks.open)
      return {send(data){sent.push(new Uint8Array(data))},close(){}}
    }, value=>new TextEncoder().encode(value),bytes=>new TextDecoder().decode(bytes), gzip)
  const settle = async () => { for (let i=0;i<20;i++) await new Promise(resolve=>setImmediate(resolve)) }
  const reply = (socket, text, utterances) => {
    const payload = gzipSync(JSON.stringify({result:{text,utterances}}))
    const packet = Buffer.alloc(12 + payload.length)
    packet.set([0x11,0x91,0x11,0]);packet.writeInt32BE(2,4);packet.writeUInt32BE(payload.length,8)
    packet.set(payload,12)
    socket.callbacks.message(Uint8Array.from(packet).buffer)
  }
  const audio = socket => socket.sent.slice(1).map(bytes => gunzipSync(bytes.subarray(12)).readInt16LE(0))
  asr.onEvent(event=>output.push(event))
  await asr.start()
  for (let value=1;value<=10;value++) asr.appendAudio(new Int16Array(3200).fill(value).buffer)
  await settle()
  const first = {text:'第一句。',definite:true,end_time:800}
  for (const tail of ['第','第二','第二句']) {
    reply(sockets[0], '第一句。'+tail, [first,{text:tail,definite:false,end_time:2000}])
    await settle()
  }
  await asr.recover()
  asr.appendAudio(new Int16Array(3200).fill(11).buffer)
  await settle()
  assert.deepEqual(audio(sockets[1]), [5,6,7,8,9,10,11])
  reply(sockets[1], '第二句。', [{text:'第二句。',definite:true,end_time:600}])
  await settle()
  assert.equal(output.at(-1).text, '第一句。第二句。')
  await asr.recover()
  await settle()
  assert.deepEqual(audio(sockets[2]), [8,9,10,11])
  await asr.stop()
})

test('Qwen receives corpus text and realtime whisper omits the unsupported prompt', () => {
  const hints = {hotwords:['Cindy'], recentContext:['prior term']}
  const qwen = buildSessionUpdateMessage('qwen3-asr-flash-realtime','en',16000,'qwen-asr-server-vad',hints)
  assert.match(qwen.session.input_audio_transcription.corpus.text,/Cindy/)
  assert.match(qwen.session.input_audio_transcription.corpus.text,/prior term/)
  const whisper = buildSessionUpdateMessage('gpt-realtime-whisper','en',16000,'openai-transcription-manual',hints)
  assert.equal(Object.hasOwn(whisper.session.audio.input.transcription,'prompt'),false)
})

test('OpenAI prompt rejection retries once on the same websocket before readiness', async () => {
  const sent = [], events = []
  let socket
  class Socket {
    readyState = 1
    constructor() { socket = this; queueMicrotask(() => this.onopen()) }
    send(data) { sent.push(JSON.parse(data)) }
    close() {}
    receive(data) { this.onmessage({data:JSON.stringify(data)}) }
  }
  const provider = new MobileRealtimeAsrProvider({
    credential:{asr:{auth:'api-key',mode:'realtime-websocket',protocolProfile:'openai-transcription-manual',model:'gpt-4o-transcribe'}},
    getHints:()=>({hotwords:['Cindy'],recentContext:[]}),websocketFactory:Socket,
    connectionProvider:async()=>({websocketUrl:'wss://invalid.test',authorizationToken:'fixture'})})
  provider.onEvent(event=>events.push(event.type))
  const ready = provider.start()
  await new Promise(resolve=>setImmediate(resolve))
  assert.equal(sent[0].session.audio.input.transcription.prompt,'Cindy')
  const rejected = {type:'error',error:{param:'session.audio.input.transcription.prompt',message:'unsupported prompt'}}
  socket.receive(rejected)
  assert.equal(sent.length,2)
  assert.equal(Object.hasOwn(sent[1].session.audio.input.transcription,'prompt'),false)
  assert.deepEqual(events,[])
  socket.receive(rejected)
  assert.equal(sent.length,2)
  assert.deepEqual(events,['error'])
  socket.receive({type:'session.updated'})
  await ready
  await provider.stop()
})
