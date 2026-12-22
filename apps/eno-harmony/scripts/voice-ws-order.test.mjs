// Tier 1. The hosted recogniser rejects a recording when packet 914 arrives before 913.
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { registerHooks, stripTypeScriptTypes } from 'node:module'
import { readFileSync } from 'node:fs'

const file = new URL('../entry/src/main/ets/core/voice/VoiceWsClient.ets', import.meta.url)
const modules = {
  '@kit.NetworkKit': 'export const webSocket={createWebSocket:()=>globalThis.socketFixture}',
  '@kit.BasicServicesKit': 'export {}',
  './VoiceDiagnostics': 'export function voiceSocketDiagnostic(){}',
  './portable/HostedAsrAdapters': 'export {}'
}
registerHooks({
  resolve(name, context, next) {
    if (context.parentURL === file.href && Object.hasOwn(modules, name)) {
      return { url: 'data:text/javascript,' + encodeURIComponent(modules[name]), shortCircuit: true }
    }
    return next(name, context)
  },
  load(url, context, next) {
    if (url !== file.href) return next(url, context)
    const source = stripTypeScriptTypes(readFileSync(file, 'utf8')
      .replace('import { BusinessError }', 'import type { BusinessError }')
      .replace('import { NativeSocket, SocketEvents }', 'import type { NativeSocket, SocketEvents }'), { mode: 'transform' })
    return { format: 'module', source, shortCircuit: true }
  }
})
const { VoiceWsClient } = await import(file)
const tick = () => new Promise(resolve => setImmediate(resolve))

test('packets reach the system socket one at a time and stop after close', async () => {
  const started = [], gates = []
  let errors = 0
  globalThis.socketFixture = {
    on(){}, async connect(){}, async close(){},
    send(data){ started.push(data); const gate = Promise.withResolvers(); gates.push(gate); return gate.promise }
  }
  const client = new VoiceWsClient('', {}, { open(){}, message(){}, close(){}, error(){ errors++ } })
  for (const packet of ['1','2','3','4']) client.send(packet)
  await tick()
  assert.deepEqual(started, ['1'])
  gates[0].resolve(true)
  await tick()
  assert.deepEqual(started, ['1','2'])
  gates[1].reject(new Error('send'))
  await tick()
  assert.equal(errors, 1)
  client.close()
  gates[2].resolve(true)
  await tick()
  assert.deepEqual(started, ['1','2','3'])
})
