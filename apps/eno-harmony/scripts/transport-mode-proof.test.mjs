// Unit: Harmony's link-open transport-mode proof must be byte-identical to Mobile / packages
// (agent-net-protocol transportModePayload, agent-net-relay verifyTransportModeProof): a computer with
// Agent-Net on silently drops link-opens from directory devices whose proof does not verify.
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { stripTypeScriptTypes } from 'node:module'
import { test } from 'node:test'
import { generateKeyPairSync, sign, verify } from 'node:crypto'

const file = new URL('../entry/src/main/ets/core/device-link/TransportModeProof.ets', import.meta.url)
const source = stripTypeScriptTypes(readFileSync(file, 'utf8'))
const { transportModePayload, transportModeProof } = await import('data:text/javascript,' + encodeURIComponent(source))

// packages/agent-net-protocol/src/index.ts transportModePayload, verbatim.
const shared = (p) => JSON.stringify(['cindy-agent-net/transport-mode/2', p.v, p.deviceId, p.to, p.requestId, p.enabled, p.at])

test('payload matches the shared transport-mode payload for both statements', () => {
  for (const enabled of [true, false]) {
    const plain = { v: 2, deviceId: '63e45235-5f05-48b3-8cda-c0f4755317d7', to: 'b2664d88', requestId: 'r-1', enabled, at: 1796560912534 }
    assert.equal(transportModePayload(plain.deviceId, plain.to, plain.requestId, enabled, plain.at), shared(plain))
  }
})

test('proof has exactly the seven fields the desktop accepts and verifies against the signing key', () => {
  const { privateKey, publicKey } = generateKeyPairSync('ed25519')
  const proof = transportModeProof('dev', 'peer', 'req', false, Date.now(),
    (payload) => sign(null, Buffer.from(payload), privateKey).toString('base64url'))
  assert.deepEqual(Object.keys(proof), ['v', 'deviceId', 'to', 'requestId', 'enabled', 'at', 'signature'])
  assert.equal(proof.v, 2)
  assert.equal(proof.enabled, false)
  assert.ok(Number.isSafeInteger(proof.at))
  assert.ok(verify(null, Buffer.from(shared(proof)), publicKey, Buffer.from(proof.signature, 'base64url')))
})
