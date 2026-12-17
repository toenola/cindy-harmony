import test from 'node:test'
import assert from 'node:assert/strict'
import { constants, createPrivateKey, generateKeyPairSync, randomBytes, verify } from 'node:crypto'
import { mkdtempSync, readFileSync, rmSync, statSync, writeFileSync } from 'node:fs'
import { registerHooks, stripTypeScriptTypes } from 'node:module'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { once } from 'node:events'
import { bridge, init, openRegistration } from './bridge.mjs'
import { registration } from '../entry/src/main/ets/core/notifications/registration.js'

const source = new URL('../../../packages/', import.meta.url)
const hook = registerHooks({ resolve(name, context, next) {
  if (name === '@cindy/agent-net-protocol') return next(new URL('agent-net-protocol/src/index.ts', source).href)
  if (context.parentURL?.startsWith(source.href) && name.endsWith('.js')) return next(name.slice(0, -3) + '.ts')
  return next(name)
}, load(url, context, next) {
  if (!url.startsWith(source.href) || !url.endsWith('.ts')) return next(url)
  return { format: 'module', shortCircuit: true,
    source: stripTypeScriptTypes(readFileSync(new URL(url), 'utf8'), { mode: 'transform' }) }
} })
const { sealNotification } = await import(new URL('agent-net-relay/src/notification.ts', source))
const { issueCertificate, identityFromSeed, signature, publicBytes } = await import(new URL('agent-net-relay/src/identity.ts', source))
hook.deregister()

const networkId = 'private:example', from = 'computer', to = 'phone'
const root = generateKeyPairSync('ed25519').privateKey
const sender = identityFromSeed(networkId, randomBytes(32).toString('base64url'), from)
const phone = identityFromSeed(networkId, randomBytes(32).toString('base64url'), to)
const certificate = issueCertificate(root, { networkId, subject: 'user', identity: phone, role: 'member' })
const rsa = generateKeyPairSync('rsa', { modulusLength: 2048 })
const token = 'fixture-only-token'
const payload = { title: 'private title', body: 'private body', notificationId: 'abc12345-private-suffix',
  category: 'session-done', deepLink: '/sessions/task?deviceId=computer', collapseId: 'same-task' }

async function fixture(t) {
  const dir = mkdtempSync(join(tmpdir(), 'push-test-'))
  t.after(() => rmSync(dir, { recursive: true }))
  const service = init(dir)
  const config = { bearerFile: join(dir, 'bearer'), privateKeyFile: join(dir, 'bridge.pem'),
    accountFile: join(dir, 'account.json'), category: 'MARKETING', testMessage: true }
  const bearer = readFileSync(config.bearerFile, 'utf8')
  const secret = phone.transportPrivateKey.export({ format: 'jwk' }).d
  const command = input => {
    const { op, text } = JSON.parse(input)
    const value = op === 'random' ? randomBytes(32).toString('base64url') : op === 'sign'
      ? signature(phone.signingPrivateKey, text) : { secret, encryptionKey: phone.transportKey }
    return JSON.stringify({ ok: true, value })
  }
  const record = JSON.parse(registration(command, service, token, networkId, to, 'cn'))
  assert.equal(record.provider, 'bridge')
  assert.equal(record.apnsEnv, null)
  assert.match(record.token, /^[A-Za-z0-9_-]{1,4096}$/)
  const seal = data => ({ networkId, from, to, registration: record,
    ciphertext: sealNotification(publicBytes(root), networkId, sender, { certificate, notificationKey: record.notificationKey }, data) })
  const account = { key_id: 'fixture', sub_account: 'subject', project_id: 'project',
    private_key: rsa.privateKey.export({ format: 'pem', type: 'pkcs8' }) }
  writeFileSync(config.accountFile, JSON.stringify(account), { mode: 0o600 })
  const calls = [], logs = [], replies = []
  const server = bridge(config, async (url, options) => {
    calls.push({ url, ...options, body: JSON.parse(options.body) })
    return replies.shift() ?? Response.json({ code: '80000000' })
  }, line => logs.push(line))
  server.listen(0, '127.0.0.1')
  await once(server, 'listening')
  t.after(() => server.close())
  const url = 'http://127.0.0.1:' + server.address().port
  const post = async (data, auth = bearer) => (await fetch(url + '/notify', {
    method: 'POST', body: JSON.stringify(data), headers: { authorization: 'Bearer ' + auth }
  })).status
  return { post, url, calls, logs, seal, replies, bearer, secret, record, dir, service, config }
}

test('opens the fixed Harmony PushRegistration test vector', () => {
  const key = createPrivateKey({ format: 'der', type: 'pkcs8', key: Buffer.concat([
    Buffer.from('302e020100300506032b656e04220420', 'hex'), Buffer.alloc(32, 2)
  ]) })
  const envelope = 'AS_lfaNHzWJDFSjarF-7KQcw__aEr8TPwu2QmV9Yyzt0AAAAAAAAAAAAAAAA_GIIhauqHMSNxEs5H8RGB1eQO4JS8mJ0mDBT-QrNpMmzddq60c4JGMPTR4q9uo21_9QQiihzZaTM6YfiNQ'
  assert.deepEqual(openRegistration(envelope, key), { token: 'fixture', secret: 'fixture-secret' })
})

test('init preserves private files and health never sends', async t => {
  const f = await fixture(t)
  assert.equal(init(f.dir), f.service)
  assert.equal(readFileSync(f.config.bearerFile, 'utf8'), f.bearer)
  for (const path of [f.config.bearerFile, f.config.privateKeyFile]) assert.equal(statSync(path).mode & 0o777, 0o600)
  assert.equal((await fetch(f.url + '/health')).status, 204)
  assert.equal(f.calls.length, 0)
})

test('auth before parsing, bounded body and APNs bypass without decryption', async t => {
  const f = await fixture(t)
  assert.equal(await f.post({}, 'wrong'), 401)
  assert.equal(await f.post('x'.repeat(16385)), 413)
  assert.equal(await f.post({ registration: { provider: 'apns' } }), 204)
  assert.equal(f.calls.length, 0)
  assert.deepEqual(f.logs, [])
})

test('Harmony registration and relay seal interoperate, JWT and click payload match Push Kit v3', async t => {
  const f = await fixture(t)
  const msg = f.seal(payload)
  assert.deepEqual(await Promise.all([f.post(msg), f.post(msg)]), [204, 204])
  assert.equal(await f.post(f.seal(payload)), 204)
  assert.equal(f.calls.length, 1)
  const call = f.calls[0]
  assert.equal(call.url, 'https://push-api.cloud.huawei.com/v3/project/messages:send')
  assert.equal(call.headers['push-type'], '0')
  const [header, claims, sig] = call.headers.Authorization.slice(7).split('.')
  const decode = str => JSON.parse(Buffer.from(str, 'base64url'))
  assert.deepEqual(decode(header), { alg: 'PS256', typ: 'JWT', kid: 'fixture' })
  const jwt = decode(claims)
  assert.equal(jwt.iss, 'subject')
  assert.equal(jwt.aud, 'https://oauth-login.cloud.huawei.com/oauth2/v3/token')
  assert.equal(jwt.exp - jwt.iat, 3600)
  assert.ok(verify('sha256', Buffer.from(header + '.' + claims), { key: rsa.publicKey,
    padding: constants.RSA_PKCS1_PSS_PADDING, saltLength: 32 }, Buffer.from(sig, 'base64url')))
  const alert = call.body.payload.notification
  assert.equal(alert.title, payload.title)
  assert.equal(alert.body, payload.body)
  assert.equal(alert.category, 'MARKETING')
  assert.deepEqual(call.body.target.token, [token])
  assert.equal(call.body.pushOptions.testMessage, true)
  assert.deepEqual(alert.clickAction, { actionType: 0, data: { deepLink: payload.deepLink, collapseId: payload.collapseId } })
  assert.equal(await f.post(f.seal({ ...payload, notificationId: 'second' })), 204)
  assert.ok(Number.isInteger(alert.notifyId))
  assert.equal(alert.notifyId, f.calls[1].body.payload.notification.notifyId)
  assert.equal(f.calls[1].headers.Authorization, call.headers.Authorization)
  for (const value of [token, f.bearer, f.secret, f.record.token, payload.title, payload.body, payload.notificationId, from, to])
    assert.ok(!f.logs.join('').includes(value))
})

test('tampering, wrong recipient and expired envelopes fail before contacting Huawei', async t => {
  const f = await fixture(t)
  const msg = f.seal(payload)
  const alter = text => (text.startsWith('A') ? 'B' : 'A') + text.slice(1)
  assert.equal(await f.post({ ...msg, registration: { ...f.record, token: alter(f.record.token) } }), 502)
  assert.equal(await f.post({ ...msg, ciphertext: msg.ciphertext.slice(0, 80) + alter(msg.ciphertext.slice(80)) }), 502)
  assert.equal(await f.post({ ...msg, to: 'other' }), 502)
  t.mock.method(Date, 'now', () => new Date().getTime() + 300001)
  assert.equal(await f.post(msg), 502)
  assert.equal(f.calls.length, 0)
})

test('business and HTTP failures do not consume the notification ID', async t => {
  const f = await fixture(t)
  const msg = f.seal(payload)
  f.replies.push(Response.json({ code: '80100000' }), Response.json({ code: '80000000' }, { status: 503 }))
  assert.equal(await f.post(msg), 502)
  assert.equal(await f.post(msg), 502)
  assert.equal(await f.post(msg), 204)
  assert.equal(f.calls.length, 3)
  assert.equal(JSON.parse(f.logs[0]).code, '80100000')
})
