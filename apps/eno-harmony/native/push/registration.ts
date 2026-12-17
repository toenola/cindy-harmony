import { x25519 } from '@noble/curves/ed25519'
import { gcm } from '@noble/ciphers/aes'
import { sha256 } from '@noble/hashes/sha256'
import { hkdf } from '@noble/hashes/hkdf'
import { concatBytes } from '@noble/hashes/utils'
import { encodeBase64Url, decodeBase64Url, utf8Bytes } from '../../../../packages/device-link/src/selfHostedRelayAuth'
import { notificationKeyPayload } from '../../../../packages/agent-net-protocol/src/index'

export function registration(command: (input: string) => string, service: string, token: string, networkId: string,
  deviceId: string, appVariant: string): string {
  const run = (op: string, text?: string) => {
    const reply = JSON.parse(command(JSON.stringify({ op, text })))
    if (!reply.ok) throw Error(reply.code)
    return reply.value
  }
  const { secret, encryptionKey } = run('notificationKey')
  const binding = { v: 2 as const, networkId, deviceId, encryptionKey }
  const signature = run('sign', notificationKeyPayload(binding))
  const ephemeral = decodeBase64Url(run('random'))!
  const nonce = decodeBase64Url(run('random'))!.subarray(0, 12)
  const header = concatBytes(Uint8Array.of(1), x25519.getPublicKey(ephemeral), nonce)
  const shared = x25519.getSharedSecret(ephemeral, decodeBase64Url(service)!)
  const key = hkdf(sha256, shared, nonce, utf8Bytes('cindy-harmony/push-registration/1'), 32)
  const encrypted = gcm(key, nonce, header).encrypt(utf8Bytes(JSON.stringify({ token, secret })))
  return JSON.stringify({ token: encodeBase64Url(concatBytes(header, encrypted)), provider: 'bridge',
    appVariant, apnsEnv: null, notificationKey: { ...binding, signature } })
}
