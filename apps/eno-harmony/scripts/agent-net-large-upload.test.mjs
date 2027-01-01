import assert from 'node:assert/strict'
import { createHash } from 'node:crypto'
import { readFileSync } from 'node:fs'
import { stripTypeScriptTypes } from 'node:module'
import test from 'node:test'

const source = name => readFileSync(new URL('../entry/src/main/ets/core/' + name, import.meta.url), 'utf8')
const mib = 1024 * 1024
const sha = data => createHash('sha256').update(data).digest('hex')
const compile = (code, env) => Function(...Object.keys(env), stripTypeScriptTypes('function run(){'+code+'}', { mode: 'transform' }) + ';return run()')(...Object.values(env))

function consecutiveBlocks() {
  let count = 0, peak = 0
  return {
    block() {
      if (!count) setTimeout(() => { count = 0 }, 0)
      peak = Math.max(peak, ++count)
    },
    peak: () => peak,
  }
}

test('28 MiB Agent-Net upload keeps the original buffer and the exact media blocks, receipts and digest', async t => {
  const turns = consecutiveBlocks()
  const input = new Uint8Array(28 * mib)
  for (let i = 0; i < input.length; i++) input[i] = (i * 31 + i % 251) & 255
  const digest = sha(input)
  const id = '12345678-1234-1234-1234-123456789abc'
  const header = Buffer.alloc(221, 7)
  const calls = []
  const batches = []
  let read = 0
  const hash = createHash('sha256')
  const engine = {
    async command({ op, size, data }) {
      if (op === 'mediaCreateUpload') return { id: 1, size, encryptedSize: size + 221 + 28 * 16, headerSha256: sha(header), header: header.toString('base64url') }
      if (op === 'mediaEncrypt') {
        turns.block()
        const block = Buffer.from(data, 'base64url')
        assert.equal(block.length, mib)
        assert.ok(block.equals(input.subarray(read, read + mib)))
        read += mib
        hash.update(block)
        return Buffer.concat([block, Buffer.alloc(16, read / mib)]).toString('base64url')
      }
      if (op === 'mediaFinish') return { sha256: hash.digest('hex') }
    },
  }
  const client = {
    directory: async () => [{ certificate: { deviceId: 'peer', transportKey: 'fixture' } }],
    createMedia: async () => ({ id, chunkBytes: 8 * mib }),
    async putMediaChunk(_, offset, body) {
      batches.push([offset, body.length, sha(body)])
      await new Promise(resolve => setTimeout(resolve, 0))
      return { received: offset + body.length }
    },
  }
  const bundle = source('device-link/portable/index.js')
  const method = bundle.slice(bundle.indexOf('async upload(deviceId,'), bundle.indexOf('async download(', bundle.indexOf('async upload(deviceId,')))
  const connection = Function('client', 'engine', 'guard', 'config', 'calls', bundle.slice(0, bundle.lastIndexOf('export {')) + `
    const encode = toBase64Url, decode = fromBase64Url
    toBase64Url = bytes => { calls.push(bytes.length); return encode(bytes) }
    fromBase64Url = text => { calls.push(text.length); return decode(text) }
    return { ${method} }
  `)(client, engine, () => {}, { relayId: id, certificate: { networkId: 'test' } }, calls)
  const socket = source('device-link/AgentNetSocket.ets')
  const upload = compile('return {' + socket.slice(socket.indexOf('async upload(deviceId:'), socket.indexOf('async download(key:')) + '}',
    { base64Url: bytes => { calls.push(bytes.length); return Buffer.from(bytes).toString('base64url') } })
  const send = connection.upload
  connection.upload = (peer, bytes, ...args) => {
    assert.ok(bytes.buffer === input.buffer)
    return send(peer, bytes, ...args)
  }
  await upload.upload.call({ check() {}, connection }, 'peer', input.buffer, 'application/pdf', digest, () => {}, () => {})
  assert.equal(read, input.length)
  assert.equal(sha(input), digest)
  assert.equal(sha(JSON.stringify(batches)), 'f0aa60f1dc31c0b48c705b2a5e8323b32f231b1ce65ec50740dd692da8e2309d')
  assert.ok(Math.max(...calls) < 2 * mib, String(Math.max(...calls)))
  await t.test('at most one encrypted block between event loop turns', () => assert.equal(turns.peak(), 1))
})

test('three deferred large documents and their retries use one upload at a time', async () => {
  const code = source('attachments/NewSessionAttachments.ets').replace(/^import .*$/gm, '').replace(/^export /gm, '')
  let current = 0, peak = 0
  const sent = []
  const Batch = compile(code + '\nreturn NewSessionAttachments', {
    DRAFT_FILE_LIMIT: 20 * mib,
    RelayRoute: { instance: { agentNet: true } },
    async uploadDocument(uri) {
      peak = Math.max(peak, ++current)
      await new Promise(resolve => setImmediate(resolve))
      sent.push(uri)
      current--
      return { path: uri }
    },
  })
  for (const status of ['local', 'failed']) {
    const files = ['a', 'b', 'c'].map(uri => ({ uri, size: 28 * mib, status }))
    await new Batch('peer', [], files).prepare(() => true, { token: async () => 'token' })
  }
  assert.deepEqual(sent, ['a', 'b', 'c', 'a', 'b', 'c'])
  assert.equal(peak, 1)
})

test('large files selected before draft sync wait for the previous transfer and skip removed files', async () => {
  const code = source('attachments/ComposerFileQueue.ets').replace(/^import [\s\S]*?;$/gm, '').replace(/^export \{.*$/gm, '').replace(/^export /gm, '')
  const sent = []
  const Queue = compile(code + '\nreturn ComposerFileQueue', {
    DRAFT_FILE_LIMIT: 20 * mib,
    AppServices: { instance: { auth: { sessionEpoch: 1, getAccessToken: async () => 'token' } } },
    RelayRoute: { instance: { generation: 1, agentNet: true } },
    UploadActivity: class { progress() {} finish() {} },
    isUploadRevisionCurrent: (actual, expected, removed, present) => actual === expected && !removed && present,
    async uploadDocument(uri) {
      sent.push(uri)
      await new Promise(resolve => setImmediate(resolve))
      return { path: uri, size: 28 * mib }
    },
  })
  const queue = new Queue()
  for (const uri of ['a', 'b', 'c']) {
    const row = { uri, size: 28 * mib, uploadRevision: 0 }
    queue.files.push(row)
    queue.startUpload(row)
  }
  await new Promise(resolve => setImmediate(resolve))
  queue.files[1].removed = true
  await Promise.all(queue.files.map(file => file.uploadTask))
  assert.deepEqual(sent, ['a', 'c'])
})

test('guest upload yields between reads without changing the digest', async () => {
  const sourceText = source('shared-tasks/SharedTaskMedia.ets')
  const input = Buffer.alloc(3 * mib, 29)
  const turns = consecutiveBlocks()
  const media = compile('return {' + sourceText.slice(sourceText.indexOf('async upload(target:'), sourceText.indexOf('  private officialKey(')) + '}', {
    MAX_ATTACHMENT_BYTES: 30 * mib,
    fileIo: { statSync: () => ({ isFile: () => true, size: input.length }) },
    readFileBytes: async () => input.buffer, sha256Hex: async data => sha(new Uint8Array(data)),
    base64Url: bytes => Buffer.from(bytes).toString('base64url'),
    recordOrEmpty: value => value, readStr: (value, key) => value[key], readNum: (value, key) => value[key],
    AttachmentOssRef: class {},
  })
  const agentNetMedia = {
    async upload(size, type, read) {
      const hash = createHash('sha256')
      for (let offset = 0; offset < size; offset += mib) {
        const data = await read(offset, mib)
        turns.block()
        hash.update(Buffer.from(data, 'base64url'))
      }
      return JSON.stringify({ key: 'key', size, sha256: hash.digest('hex') })
    },
  }
  const ref = await media.upload.call({ options: { scope: () => 'guest' }, guest: () => ({ agentNetMedia }),
    active: 0, attachmentCodec: { encode: value => value } }, { transport: 'agent-net' }, 'local', 'name', 'application/pdf')
  assert.equal(ref.sha256, sha(input))
  assert.equal(turns.peak(), 1)
})

test('text HTTP responses use only the encoded view and empty downloads skip the native encoder', async t => {
  const socket = source('device-link/AgentNetSocket.ets')
  const methods = socket.slice(socket.indexOf('  binaryRequest('), socket.indexOf('  attachmentRoute('))
  const Host = compile('return class Host {' + methods + '}', {
    http: { HttpDataType: { ARRAY_BUFFER: 1 }, createHttp: () => ({
      destroy() {}, request(url, options, callback) { callback(null, { result: 'ok', responseCode: 200, header: {} }) },
    }) },
    util: {
      TextEncoder: class { encodeInto() { return Uint8Array.of(1, 111, 107, 2).subarray(1, 3) } },
      Base64Helper: class { encodeToString() { throw new Error('empty input') } },
    },
  })
  const host = new Host()
  host.check = () => {}
  host.config = { baseUrl: 'https://relay.test' }
  await t.test('offset and length', async () => {
    const response = await host.binaryRequest(host.config.baseUrl + '/api/agent-net/info', 'GET', '{}', '')
    assert.equal(Buffer.from(response.body).toString(), 'ok')
  })
  await t.test('zero bytes', async () => assert.equal(await host.mediaBase64(new Uint8Array()), ''))
})
