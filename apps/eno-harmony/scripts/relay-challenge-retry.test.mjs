// Tier 1 (in-memory relay, ~1 s). Production entry: LegacyRelaySocket.connect/send against the desktop's real
// RelayFrameAuthenticator; only OS kits, the socket, HTTP and the native engine are replaced.
// Gap: right after joining, a desktop that has not yet loaded the phone's certificate drops the first relay-auth
// request and refreshes; Harmony sent one request and failed the link after 10 s, unlike the shared client.
// Minimal failure: one dropped challenge must still link within the 10 s window, and timers must stop afterwards,
// including when the first reply arrives synchronously.
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { registerHooks, stripTypeScriptTypes } from 'node:module'
import { readFileSync } from 'node:fs'
import { createHash, createPrivateKey, createPublicKey, randomBytes, randomUUID, sign, verify } from 'node:crypto'

const ets = new URL('../entry/src/main/ets/', import.meta.url)
const shared = new URL('../../../packages/device-link/src/', import.meta.url)
const fixture = globalThis.relayFixture = { warnings: [], sent: [], deliver: () => {}, engine: async () => ({ close() {} }), certs: [] }
fixture.kits = {
  hilog: { info() {}, warn: (...args) => fixture.warnings.push(args.slice(3).join(' ')) },
  util: {
    generateRandomUUID: randomUUID,
    TextEncoder: class { encodeInto(text) { return new Uint8Array(Buffer.from(text)) } },
    Base64Helper: class { decodeSync(text) { return new Uint8Array(Buffer.from(text, 'base64')) } },
  },
  cryptoFramework: {
    createRandom: () => ({ generateRandomSync: size => ({ data: new Uint8Array(randomBytes(size)) }) }),
    createMd: () => { const hash = createHash('sha256'); return { updateSync: ({ data }) => hash.update(data), digestSync: () => ({ data: new Uint8Array(hash.digest()) }) } },
    createAsyKeyGenerator: () => ({ convertKeySync: (pub, pri) => ({
      pubKey: pub && createPublicKey({ key: Buffer.from(pub.data), format: 'der', type: 'spki' }),
      priKey: pri && createPrivateKey({ key: Buffer.from(pri.data), format: 'der', type: 'pkcs8' }),
    }) }),
    createSign: () => { let key; return { initSync: k => { key = k }, signSync: ({ data }) => ({ data: new Uint8Array(sign(null, Buffer.from(data), key)) }) } },
    createVerify: () => { let key; return { initSync: k => { key = k }, verifySync: ({ data }, { data: signature }) => verify(null, Buffer.from(data), key, Buffer.from(signature)) } },
  },
}
const stubs = {
  '../voice-call/VoiceCallController': 'export class VoiceRecord {} export class VoiceTurn {}',
  './homeActions': 'export class TaskTag {} export const normalizeTaskTags=()=>[]',
  '../plugin-view/view': 'export const pluginHistory=()=>[]',
  '@kit.PerformanceAnalysisKit': 'export const hilog=globalThis.relayFixture.kits.hilog',
  '@kit.ArkTS': 'export const util=globalThis.relayFixture.kits.util',
  '@kit.CryptoArchitectureKit': 'export const cryptoFramework=globalThis.relayFixture.kits.cryptoFramework',
  '../../network/HarmonyWsAdapter': `export class HarmonyWsAdapter {
    setCallbacks(cb){this.cb=cb}
    connect(){globalThis.relayFixture.socket=this;queueMicrotask(()=>this.cb.onOpen())}
    send(data){globalThis.relayFixture.sent.push(JSON.parse(data));globalThis.relayFixture.deliver(data);return true}
    close(){} terminate(){} }`,
  '../../network/HarmonyHttp': `export class HarmonyHttp {
    async requestJson(){return {statusCode:200,body:JSON.stringify({certs:globalThis.relayFixture.certs})}} }`,
  './AgentNetEngine': 'export class AgentNetEngineOptions {} export class AgentNetEngine { static create(){return globalThis.relayFixture.engine()} }',
  './LegacyRelayPairing': 'export class LegacyRelayMembership {}',
  // Interface-only names have no runtime export once types are stripped.
  '../../network/WsAdapter': 'export class WsCallbacks {onOpen(){} onMessage(){} onClose(){} onError(){}} export const WsAdapter=0, WsMessage=0',
  // Certificate signatures are checked by the Rust engine; this test covers the frame handshake, not certificates.
  './AgentNetPairing': 'export const base64Url=b=>Buffer.from(b).toString("base64url"); export const engineCall=()=>true',
}
registerHooks({
  resolve(name, context, next) {
    if (context.parentURL?.startsWith(ets.href)) {
      if (Object.hasOwn(stubs, name)) return { url: 'data:text/javascript,' + encodeURIComponent(stubs[name]), shortCircuit: true }
      if (name.startsWith('.')) return { url: new URL(name + '.ets', context.parentURL).href, shortCircuit: true }
    }
    return next(name, context)
  },
  load(url, context, next) {
    if (url.startsWith(ets.href) || url.startsWith(shared.href)) {
      return { format: 'module', source: stripTypeScriptTypes(readFileSync(new URL(url), 'utf8'), { mode: 'transform' }), shortCircuit: true }
    }
    return next(url, context)
  },
})
const { LegacyRelaySocket } = await import(new URL('core/device-link/LegacyRelaySocket.ets', ets))
const { DlError } = await import(new URL('core/device-link/DlProtocol.ets', ets))
const { RelayFrameAuthenticator, createRelaySigningKey, issueRelayDeviceCert } = await import(new URL('selfHostedRelayAuth.ts', shared))
const { nodeRelayAuthCrypto: crypto } = await import(new URL('nodeRelayCrypto.ts', shared))

async function linkThroughDesktop(knowsPhone) {
  const relayId = randomUUID(), owner = createRelaySigningKey(crypto), phoneKey = createRelaySigningKey(crypto)
  const cert = (deviceId, publicKey, role) => issueRelayDeviceCert(crypto, owner.seed, { relayId, deviceId, publicKey, role, issuedAt: Date.now() })
  const desktopCert = cert('desktop', owner.publicKey, 'owner'), phoneCert = cert('phone', phoneKey.publicKey, 'member')
  fixture.certs = [desktopCert, phoneCert]
  let dropped = 0
  const desktop = new RelayFrameAuthenticator({ crypto, relayId, deviceId: 'desktop', seed: owner.seed, ownerPublicKey: owner.publicKey,
    // The real desktop refreshes after an unknown signer; the current frame stays rejected.
    onUnknownSigner: () => { dropped++; desktop.setCertificates([desktopCert, phoneCert]) } })
  desktop.setCertificates(knowsPhone ? [desktopCert, phoneCert] : [desktopCert])
  let phone
  const reply = (kind, id, payload) => {
    const frame = { v: 1, kind, id, dst: 'phone', payload }
    frame.auth = desktop.sign(frame)
    phone.socket.cb.onMessage({ toString: () => JSON.stringify({ ...frame, src: 'desktop' }) })
  }
  fixture.deliver = data => {
    const frame = { ...JSON.parse(data), src: 'phone' }
    if (frame.dst !== 'desktop' || desktop.verify(frame) !== 'ok') return
    if (frame.payload?.channel === 'device-link:relay-auth') reply('push', randomUUID(), { channel: 'device-link:relay-auth', payload: { type: 'response' } })
    else if (frame.kind === 'invoke') reply('invoke-result', frame.id, { ok: true, result: 'linked' })
  }
  const membership = { baseUrl: 'https://relay.test', relayId, deviceId: 'phone', name: 'relay', seed: phoneKey.seed,
    credential: randomBytes(32).toString('base64url'), ownerPublicKey: owner.publicKey }
  phone = new LegacyRelaySocket(membership, () => {})
  let opened, answered
  const open = new Promise(resolve => { opened = resolve }), result = new Promise(resolve => { answered = resolve })
  phone.setCallbacks({ onOpen: opened, onClose() {}, onError: error => assert.fail(error.message),
    onMessage: message => { const frame = JSON.parse(message.toString()); if (frame.id === 'link') answered(frame) } })
  phone.connect('', {})
  await open
  const started = Date.now()
  phone.send(JSON.stringify({ v: 1, kind: 'invoke', id: 'link', dst: 'desktop', payload: { channel: 'echo', args: [] } }))
  const frame = await Promise.race([result, new Promise((_, reject) => setTimeout(() => reject(new Error('no link within 9 s')), 9000))])
  assert.equal(frame.payload.result, 'linked')
  assert.equal(dropped, knowsPhone ? 0 : 1)
  assert(Date.now() - started < 10000)
  const challenges = () => fixture.sent.filter(sent => sent.payload?.channel === 'device-link:relay-auth').length
  const after = challenges()
  assert(after >= (knowsPhone ? 1 : 2))
  await new Promise(resolve => setTimeout(resolve, 1500))
  assert.equal(challenges(), after, 'probing stops once the peer answered')
  phone.close()
}

test('a desktop that drops the first challenge still links within the handshake window', () => linkThroughDesktop(false))

// The fake desktop answers synchronously inside send(), before send() itself returns.
test('a desktop that answers the first challenge at once leaves no probe running', () => linkThroughDesktop(true))

test('a relay handshake flush rejects only unsent frames and preserves send guard errors', () => {
  const relay = new LegacyRelaySocket({ deviceId: 'phone', relayId: 'relay' }, () => {})
  const replied = [], sent = []
  relay.setCallbacks({ onMessage: message => replied.push(JSON.parse(message.toString())) })
  relay.signRaw = () => 'fixture-signature'
  relay.socket.send = text => {
    const frame = JSON.parse(text)
    if (frame.id === 'closed') return false
    if (frame.kind === 'invoke') sent.push(frame.id)
    return true
  }
  const frame = id => JSON.stringify({ v: 1, kind: 'invoke', id, dst: 'desktop', payload: { channel: 'echo', args: [] } })
  const cancelled = new DlError('CANCELLED', 'input scope changed')
  let guardCalls = 0
  const guard = () => { guardCalls++; throw cancelled }
  try {
    assert.equal(relay.send(frame('cancelled'), guard), true)
    assert.equal(relay.send(frame('closed')), true)
    assert.equal(relay.send(frame('next')), true)
    assert.equal(guardCalls, 0)
    assert.deepEqual(sent, [])

    relay.peers.set('desktop', { ready: true, boot: 'desktop-boot' })
    relay.deliver({ src: 'desktop', kind: 'push', id: 'response', payload: { channel: 'device-link:relay-auth', payload: { type: 'response' } } }, '')
    assert.equal(guardCalls, 1)
    assert.deepEqual(replied.map(row => [row.kind, row.id, row.payload.code]), [
      ['relay-error', 'cancelled', 'CANCELLED'],
      ['relay-error', 'closed', 'NOT_CONNECTED'],
    ])
    assert.deepEqual(sent, ['next'])
    assert.throws(() => relay.send(frame('direct'), guard), error => error === cancelled)
  } finally {
    relay.close()
  }
})

test('an open failure logs only its type and code, then reports the relay as unavailable', async () => {
  for (const [error, code] of [[new Error('AGENT_NET_NATIVE_EXPORTS_UNAVAILABLE'), 'AGENT_NET_NATIVE_EXPORTS_UNAVAILABLE'],
    [new Error('dlopen failed /data/storage/secret-token-value'), 'undefined']]) {
    fixture.warnings.length = 0
    fixture.engine = async () => { throw error }
    const socket = new LegacyRelaySocket({ relayId: randomUUID(), deviceId: 'phone', seed: '', baseUrl: 'https://relay.test', credential: 'c', ownerPublicKey: '' }, () => {})
    const reported = new Promise(resolve => socket.setCallbacks({ onOpen() {}, onClose() {}, onMessage() {}, onError: resolve }))
    socket.connect('', {})
    assert.equal((await reported).message, 'RELAY_AUTHENTICATION_UNAVAILABLE')
    assert.deepEqual(fixture.warnings, ['Error ' + code])
  }
})
