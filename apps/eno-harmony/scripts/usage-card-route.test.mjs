import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { stripTypeScriptTypes } from 'node:module'
import test from 'node:test'

function method(path, name) {
  const source = readFileSync(new URL('../entry/src/main/ets/' + path + '.ets', import.meta.url), 'utf8')
  const start = source.indexOf('  ' + name + '(')
  assert.notEqual(start, -1)
  return source.slice(start, source.indexOf(String.fromCharCode(10) + '  }', start) + 4)
}
const body = ['acceptUsageCard', 'consumeUsageCardTarget'].map(name => method('core/AppServices', name)).join(String.fromCharCode(10))
const Service = Function('UsageCardTarget', stripTypeScriptTypes('class Service {' + body + '}') + ';return Service')(class {})
const Store = Function(stripTypeScriptTypes('class Store {' + method('core/usage-card/UsageCardStore', 'target') + '}') + ';return Store')()
const route = method('entryability/EntryAbility', 'private acceptUsageCardWant')
const open = method('pages/TaskListPage', 'private tryOpenUsageCard')
for (const warm of [false, true]) for (const key of ['usageCardId', 'ohos.extra.param.key.form_identity', 'ohos.extra.param.key.edit_form_id', 'formId']) {
  test((warm ? 'warm ' : 'cold ') + key + ' reaches only the destination usage panel', () => {
    const service = Object.assign(new Service(), { deepLinkListeners: [], usageCardOwner: 'owner',
      usageCards: Object.assign(new Store(), { read: () => ({ owner: 'owner', instances: [
        { formId: '123', owner: 'owner', deviceId: '' }, { formId: '456', owner: 'other', deviceId: '' }
      ] }) }) })
    const Page = Function('AppServices', 'QuickActions', 'formInfo', stripTypeScriptTypes('class Page {' + route + String.fromCharCode(10) + open + '}') + ';return Page')(
      { instance: service }, { accept: () => false }, { FormParam: { IDENTITY_KEY: 'ohos.extra.param.key.form_identity', EDIT_FORM_KEY: 'ohos.extra.param.key.edit_form_id' } })
    const calls = []
    const old = Object.assign(new Page(), { openUsage() { calls.push('old') } })
    if (warm) service.deepLinkListeners.push(() => old.tryOpenUsageCard())
    const parameters = { [key]: '123' }
    if (key === 'usageCardId') parameters['ohos.extra.param.key.form_identity'] = 123
    assert.equal(old.acceptUsageCardWant({ parameters }), true)
    const dest = Object.assign(new Page(), { openUsage(formId) { calls.push(formId) } })
    dest.tryOpenUsageCard(); dest.tryOpenUsageCard()
    assert.deepEqual(calls, ['123'])
    assert.equal(dest.selectedDeviceId, undefined)
    assert.equal(old.acceptUsageCardWant({ parameters: { [key]: 'unknown' } }), true)
    dest.tryOpenUsageCard()
    assert.equal(old.acceptUsageCardWant({ parameters: { [key]: '456' } }), true)
    dest.tryOpenUsageCard()
    assert.equal(old.acceptUsageCardWant({ parameters: { [key]: 123 } }), false)
    service.usageCardOwner = 'other'
    assert.equal(old.acceptUsageCardWant({ parameters: { [key]: '123' } }), true)
    dest.tryOpenUsageCard()
    assert.deepEqual(calls, ['123'])
  })
}

test('a refresh keeps shown reset times until the new ones are ready and publishes the finished result', async () => {
  const old = { snapshot: { id: 'old', days: [{ date: '2026-12-15' }] } }
  const half = { snapshot: { id: 'new', days: [{ date: '2026-12-16' }] } }
  const seen = [], published = []
  let panel
  const read = async (_client, _devices, _preferred, _current, onState) => {
    onState('a', half, false); seen.push(panel.snapshot.id)
    onState('b', half, false); seen.push(panel.computerStates.has('b'))
    onState('a', half, true); seen.push(panel.snapshot.id)
  }
  const Panel = Function('AppServices', 'RelayRoute', 'readAllComputersUsage', 'buildAllComputersUsageView', 'usageAccountRows',
    stripTypeScriptTypes('class Panel {' + ['private async refresh', 'private applyComputerStates'].map(name =>
      method('components/UsageDashboardPanel', name)).join('\n') + '}') + ';return Panel')(
    { instance: { auth: { sessionEpoch: 1 }, client: {}, tasks: { usageDevices: [] } } }, { instance: { generation: 1 } }, read,
    (_computers, states) => ({ tokenSnapshot: states.get('a').snapshot, tokenDeviceName: 'A' }), () => [])
  panel = Object.assign(new Panel(), { mounted: true, active: true, request: false, generation: 1, computers: [], pickedDay: 0,
    snapshot: old.snapshot, computerStates: new Map([['a', old]]), syncIdentity() {}, syncComputers() {}, rebuildUsage() {},
    currentCandidateKey: () => 'a', publishCards: results => published.push([...results.keys()].sort()) })
  await panel.refresh()
  assert.deepEqual(seen, ['old', true, 'new'])
  assert.deepEqual(published, [['a', 'b']])
  assert.equal(panel.pickedDay, -1)
  assert.equal(panel.issue, '')
})

test('the five-hour reset is a local 24-hour clock, blank when unknown and waiting once expired', () => {
  const source = readFileSync(new URL('../entry/src/main/ets/usageformextension/UsageCardViews.ets', import.meta.url), 'utf8')
  const pick = name => { const at = source.indexOf('function ' + name + '('); return source.slice(at, source.indexOf('\n}', at) + 2) }
  const clock = Function('$r', stripTypeScriptTypes(pick('cardClock') + '\n' + pick('cardResetClock')) + ';return cardResetClock')((key, time) => time ? key + ' ' + time : key)
  const at = new Date(2026, 11, 22, 14, 35).getTime(), early = new Date(2026, 11, 23, 0, 5).getTime()
  assert.equal(clock(at, at - 1), 'app.string.v167_reset_at 14:35')
  assert.equal(clock(early, at), 'app.string.v167_reset_at 00:05')
  assert.equal(clock(0, at), '')
  assert.equal(clock(at, at), 'app.string.card_reset_wait')
})

test('pending and rejected card sync leave the overview usable and only current success refreshes settings', async () => {
  const service = {}
  const warnings = []
  const Panel = Function('AppServices', 'hilog', stripTypeScriptTypes('class Panel {' +
    method('components/UsageDashboardPanel', 'private publishCards') + '}') + ';return Panel')(
    { instance: service }, { warn: () => warnings.push(true) })
  const panel = Object.assign(new Panel(), { cardRevision: 0, issue: '' })
  const results = new Map([['pc', {}]])
  let finish, current = true
  service.syncUsageCards = () => new Promise(resolve => { finish = resolve })
  assert.equal(panel.publishCards(results, 1, 0, () => current), undefined)
  current = false
  finish()
  await Promise.resolve()
  assert.equal(panel.cardRevision, 0)
  service.syncUsageCards = async () => { throw Error('write failed') }
  panel.publishCards(results, 1, 0, () => true)
  await new Promise(resolve => setImmediate(resolve))
  assert.equal(warnings.length, 1)
  assert.equal(panel.issue, '')
  assert.equal(panel.cardRevision, 0)
  service.syncUsageCards = async () => {}
  panel.publishCards(results, 1, 0, () => true)
  await Promise.resolve()
  assert.equal(panel.cardRevision, 1)
})
