// Unit: the production sheet projection must distinguish terminal outcomes,
// and must not offer a retry for a share code already cleared by enrollment.
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { stripTypeScriptTypes } from 'node:module'
import { test } from 'node:test'

const file = new URL('../entry/src/main/ets/core/device-link/RelayJoinPresentation.ets', import.meta.url)
const source = stripTypeScriptTypes(readFileSync(file, 'utf8'))
const { relayJoinView, relayJoinErrorKey, relayJoinCanRetry } = await import('data:text/javascript,' + encodeURIComponent(source))

test('the sheet progresses from explicit-entry state to waiting and completion', () => {
  assert.equal(relayJoinView(false, false, false), 'ready')
  assert.equal(relayJoinView(true, false, false), 'waiting')
  assert.equal(relayJoinView(false, true, false), 'joined')
  assert.equal(relayJoinView(false, false, true), 'failed')
})

test('rejection and timeout are not overwritten by generic errors', () => {
  for (const row of [
    ['RELAY_REJECTED', true, 'relay_rejected'],
    ['AGENT_NET_REJECTED', false, 'relay_rejected'],
    ['AGENT_NET_EXPIRED', true, 'relay_sheet_timeout'],
    ['RELAY_EXPIRED', false, 'relay_expired'],
    ['RELAY_OWNER_UNAVAILABLE', true, 'relay_owner_unavailable'],
    ['RELAY_PAIRING_FAILED', false, 'relay_join_failed'],
  ]) assert.equal(relayJoinErrorKey(row[0], row[1]), row[2])
})

test('retry is available with a new invitation source, never with an already cleared link', () => {
  assert.equal(relayJoinCanRetry(true, ''), true)
  assert.equal(relayJoinCanRetry(false, 'cindy://fake-test-link'), true)
  assert.equal(relayJoinCanRetry(false, ''), false)
})
