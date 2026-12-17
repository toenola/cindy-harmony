// Tier 1. Undo can arrive after a queued history write or an account switch.
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { stripTypeScriptTypes } from 'node:module'
import test from 'node:test'
const source = readFileSync(new URL('../entry/src/main/ets/core/voice/VoiceHistoryStore.ets',import.meta.url),'utf8')
const js = stripTypeScriptTypes(source.replace(/^import .*;$/gm,'').replace(/^export /gm,''))
const Store = Function('normalizeVoiceHistory',js+'\nreturn VoiceHistoryStore')(entries=>[...new Set(entries)])
test('replaceLatest respects owner and host, and serializes with pending writes', async () => {
  const history = new Store()
  const active = ()=>true
  await history.record('owner','A','first',active)
  const write = history.record('owner','A','refined',active)
  await history.replaceLatest('owner','A','refined','raw',active)
  await write
  await history.replaceLatest('owner','B','raw','wrong host',active)
  await history.replaceLatest('other','A','raw','wrong owner',active)
  await history.replaceLatest('owner','A','raw','stale',()=>false)
  assert.deepEqual(history.read('owner','A'),['raw','first'])
})
