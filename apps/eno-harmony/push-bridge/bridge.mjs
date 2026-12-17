import { constants, createDecipheriv, createHash, createPrivateKey, createPublicKey, diffieHellman,
  generateKeyPairSync, hkdfSync, randomBytes, sign, timingSafeEqual } from 'node:crypto'
import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs'
import { createServer } from 'node:http'
import { join } from 'node:path'

const read = file => readFileSync(file, 'utf8')
const encode = value => Buffer.from(JSON.stringify(value)).toString('base64url')
const hash = value => createHash('sha256').update(value).digest()
const purpose = 'cindy-harmony/push-registration/1'
const notification = 'cindy-agent-net/notification/2'

export function init(directory) {
  mkdirSync(directory, { recursive: true, mode: 0o700 })
  const bearer = join(directory, 'bearer')
  const key = join(directory, 'bridge.pem')
  const options = { mode: 0o600, flag: 'wx' }
  if (!existsSync(bearer)) writeFileSync(bearer, randomBytes(32).toString('base64url'), options)
  if (!existsSync(key)) writeFileSync(key, generateKeyPairSync('x25519').privateKey.export({ format: 'pem', type: 'pkcs8' }), options)
  return createPublicKey(read(key)).export({ format: 'jwk' }).x
}

function open(packet, privateKey, version, label) {
  const bytes = Buffer.from(packet, 'base64url')
  if (bytes[0] !== version) throw new Error('VERSION')
  const publicKey = createPublicKey({ format: 'jwk', key: {
    kty: 'OKP', crv: 'X25519', x: bytes.subarray(1, 33).toString('base64url')
  } })
  const nonce = bytes.subarray(33, 45)
  const key = hkdfSync('sha256', diffieHellman({ privateKey, publicKey }), nonce, label, 32)
  const decipher = createDecipheriv('aes-256-gcm', key, nonce)
  decipher.setAAD(bytes.subarray(0, 45))
  decipher.setAuthTag(bytes.subarray(-16))
  return Buffer.concat([decipher.update(bytes.subarray(45, -16)), decipher.final()])
}

export function openRegistration(packet, privateKey) {
  return JSON.parse(open(packet, privateKey, 1, purpose))
}

export function decrypt(input, privateKey, now) {
  const { token, secret } = openRegistration(input.registration.token, privateKey)
  const phone = createPrivateKey({ type: 'pkcs8', format: 'der', key: Buffer.concat([
    Buffer.from('302e020100300506032b656e04220420', 'hex'), Buffer.from(secret, 'base64url')
  ]) })
  const [domain, version, network, from, to, id, issued, until, payload] =
    JSON.parse(open(input.ciphertext, phone, 4, notification).subarray(0, -64))
  if (domain !== notification || version !== 2 || network !== input.networkId || from !== input.from || to !== input.to
    || !Number.isSafeInteger(issued) || !Number.isSafeInteger(until) || issued > now + 30000
    || until <= now || until <= issued || until - issued > 300000 || typeof id !== 'string' || !id) throw new Error('INVALID')
  return { token, id: payload.notificationId ?? id, until, payload }
}

function huawei(account, config, request) {
  let jwt, expires = 0
  const key = createPrivateKey(account.private_key)
  return async ({ token, payload }) => {
    const now = Math.floor(Date.now() / 1000)
    if (expires <= now + 60) {
      const header = encode({ alg: 'PS256', typ: 'JWT', kid: account.key_id })
      const claims = encode({ iss: account.sub_account, aud: 'https://oauth-login.cloud.huawei.com/oauth2/v3/token',
        iat: now, exp: now + 3600 })
      const text = header + '.' + claims
      const sig = sign('sha256', Buffer.from(text), { key, padding: constants.RSA_PKCS1_PSS_PADDING, saltLength: 32 })
      jwt = text + '.' + sig.toString('base64url')
      expires = now + 3600
    }
    const { title, body, deepLink, collapseId } = payload
    const alert = { category: config.category, title, body,
      clickAction: { actionType: 0, data: { deepLink, collapseId } } }
    if (collapseId) alert.notifyId = hash(collapseId).readUInt32BE() & 0x7fffffff
    const response = await request('https://push-api.cloud.huawei.com/v3/' + account.project_id + '/messages:send', {
      method: 'POST', redirect: 'error', signal: AbortSignal.timeout(10000),
      headers: { Authorization: 'Bearer ' + jwt, 'Content-Type': 'application/json', 'push-type': '0' },
      body: JSON.stringify({ payload: { notification: alert }, target: { token: [token] },
        pushOptions: { testMessage: config.testMessage } })
    })
    const { code } = await response.json()
    return { success: response.ok && code === '80000000', code: /^\d{8}$/.test(code) ? code : undefined }
  }
}

export function bridge(config, request = fetch, log = console.log) {
  const expected = hash('Bearer ' + read(config.bearerFile).trim())
  const privateKey = createPrivateKey(read(config.privateKeyFile))
  const send = huawei(JSON.parse(read(config.accountFile)), config, request)
  const deliveries = new Map()
  return createServer(async (req, res) => {
    const finish = status => res.writeHead(status).end()
    if (req.method === 'GET' && req.url === '/health') return finish(204)
    if (req.method !== 'POST' || req.url !== '/notify') return finish(404)
    if (!timingSafeEqual(hash(req.headers.authorization ?? ''), expected)) return finish(401)
    let id, code
    try {
      const chunks = []
      let size = 0
      for await (const chunk of req) {
        size += chunk.length
        if (size > 16384) return finish(413)
        chunks.push(chunk)
      }
      const input = JSON.parse(Buffer.concat(chunks))
      if (input.registration.provider !== 'bridge') return finish(204)
      const now = Date.now()
      const message = decrypt(input, privateKey, now)
      id = message.id.slice(0, 8)
      const key = JSON.stringify([input.networkId, input.to, message.id])
      for (const [k, item] of deliveries) if (item.until <= now) deliveries.delete(k)
      let item = deliveries.get(key)
      if (!item) {
        item = { until: message.until, result: send(message) }
        deliveries.set(key, item)
      }
      try {
        const result = await item.result
        code = result.code
        if (!result.success) throw new Error('REJECTED')
      } catch (error) {
        deliveries.delete(key)
        throw error
      }
      log(JSON.stringify({ time: new Date().toISOString(), result: 'sent', code, id }))
      finish(204)
    } catch {
      log(JSON.stringify({ time: new Date().toISOString(), result: 'failed', code, id }))
      finish(502)
    }
  })
}

function startupFailed() {
  console.error(JSON.stringify({ time: new Date().toISOString(), result: 'startup-failed' }))
  process.exitCode = 1
}

if (import.meta.main) {
  try {
    const [, , arg, directory] = process.argv
    if (arg === 'init') console.log(init(directory))
    else {
      const config = JSON.parse(read(arg))
      bridge(config).on('error', startupFailed).listen({ port: config.port, host: '127.0.0.1' })
    }
  } catch {
    startupFailed()
  }
}
