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
const body = ['acceptUsageCard', 'consumeUsageCardTarget', 'private dropPendingTargets', 'acceptQuickAction'].map(name => method('core/AppServices', name)).join(String.fromCharCode(10))
const Service = Function('UsageCardTarget', 'QuickActions', 'quickRequest', stripTypeScriptTypes('class Service {' + body + '}') + ';return Service')(class {}, { take() {} }, () => undefined)
const Store = Function(stripTypeScriptTypes('class Store {' + method('core/usage-card/UsageCardStore', 'target') + '}') + ';return Store')()
const route = method('entryability/EntryAbility', 'private acceptUsageCardWant')
const open = method('pages/TaskListPage', 'private tryOpenUsageCard')
for (const warm of [false, true]) for (const key of ['usageCardId', 'ohos.extra.param.key.form_identity', 'ohos.extra.param.key.edit_form_id', 'formId']) {
  test((warm ? 'warm ' : 'cold ') + key + ' reaches only the destination usage panel', () => {
    const service = Object.assign(new Service(), { deepLinkListeners: [], usageCardOwner: 'owner',
      usageCards: Object.assign(new Store(), { read: () => ({ owner: 'owner', instances: [
        { formId: '123', owner: 'owner', deviceId: '' }, { formId: '456', owner: 'other', deviceId: '' }
      ] }) }) })
    const Page = Function('AppServices', 'formInfo', stripTypeScriptTypes('class Page {' + route + String.fromCharCode(10) + open + '}') + ';return Page')(
      { instance: service }, { FormParam: { IDENTITY_KEY: 'ohos.extra.param.key.form_identity', EDIT_FORM_KEY: 'ohos.extra.param.key.edit_form_id' } })
    const calls = []
    const old = Object.assign(new Page(), { beginTarget() {}, openUsage() { calls.push('old') } })
    if (warm) service.deepLinkListeners.push(() => old.tryOpenUsageCard())
    const parameters = { [key]: '123' }
    if (key === 'usageCardId') parameters['ohos.extra.param.key.form_identity'] = 123
    assert.equal(old.acceptUsageCardWant({ parameters }), true)
    const dest = Object.assign(new Page(), { beginTarget() {}, openUsage(formId) { calls.push(formId) } })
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

function usagePanel(read, names, state) {
  const Panel = Function('AppServices', 'RelayRoute', 'readAllComputersUsage', 'buildAllComputersUsageView', 'usageAccountRows',
    'UsageHistoryRequest', 'usageHistoryDates', 'buildUsageHistory', 'usageHistoryAgents', 'usageHistoryModels',
    stripTypeScriptTypes('class Panel {' + names.map(name => method('components/UsageDashboardPanel', name)).join('\n') + '}') + ';return Panel')(
    { instance: { auth: { sessionEpoch: 1 }, client: {}, tasks: { usageDevices: [] } } }, { instance: { generation: 1 } }, read,
    (_computers, states) => ({ ids: [...states.keys()] }), () => [], class {}, () => ['2026-12-20', '2026-12-21'],
    reads => ({ total: [...reads.values()].flatMap(rows => rows ?? []).reduce((sum, row) => sum + row.tokens, 0) }), () => [], () => [])
  return Object.assign(new Panel(), { mounted: true, active: true, request: false, generation: 1, computers: [],
    computerStates: new Map(), historyReads: new Map(), historySettled: false, selectedDay: '', syncIdentity() {}, syncComputers() {},
    currentCandidateKey: () => 'a', publishCards() {}, applyHistory() {} }, state)
}

test('a refresh keeps shown reset times until the new ones are ready and publishes cards before history arrives', async () => {
  const old = { snapshot: { id: 'old' } }, half = { snapshot: { id: 'new' } }
  const seen = [], order = []
  let panel
  const read = async (_client, _devices, _preferred, _current, onState, _open, history) => {
    onState('a', half, false); seen.push(panel.computerStates.get('a').snapshot.id)
    onState('b', half, false); seen.push(panel.computerStates.has('b'))
    onState('a', half, true); seen.push(panel.computerStates.get('a').snapshot.id)
    history.onQuotaRead()
    order.push('history')
  }
  panel = usagePanel(read, ['private async refresh', 'private applyComputerStates', 'private finishHistory'], {
    computerStates: new Map([['a', old]]), publishCards: results => order.push([...results.keys()].sort().join()) })
  await panel.refresh()
  assert.deepEqual(seen, ['old', true, 'new'])
  assert.deepEqual(order, ['a,b', 'history'])
  assert.equal(panel.issue, '')
})

test('history keeps old totals while refreshing, then names every unread computer and drops an expired day', async () => {
  const rows = tokens => [{ tokens }]
  const seen = []
  let panel
  const read = async (_client, _devices, _preferred, _current, _onState, _open, history) => {
    seen.push(history.sinceDay, panel.history?.total)
    history.onRows('a', rows(5)); seen.push(panel.history.total, panel.historyUnread.length)
    history.onRows('b', null); seen.push(panel.history.total, panel.historyUnread.map(row => row.id).join())
  }
  panel = usagePanel(read, ['private async refresh', 'private applyComputerStates', 'private finishHistory',
    'private applyHistory', 'private selectDay'], { computers: ['a', 'b', 'c'].map(id => ({ id })), selectedDay: '2026-12-19',
    historyReads: new Map([['a', rows(1)], ['b', rows(10)], ['c', rows(100)]]) })
  delete panel.applyHistory
  panel.applyHistory()
  await panel.refresh()
  assert.deepEqual(seen, ['2026-12-20', 111, 115, 0, 105, 'b'])
  assert.equal(panel.history.total, 5)
  assert.deepEqual(panel.historyUnread.map(row => row.id), ['b', 'c'])
  assert.equal(panel.selectedDay, '')
  assert.equal(panel.historyReady, true)
})

test('computer reads keep quota and history independent, and background reads skip history', async () => {
  const source = readFileSync(new URL('../entry/src/main/ets/core/usage/AllComputersUsage.ets', import.meta.url), 'utf8')
  const code = source.slice(source.indexOf('export async function readAllComputersUsage(')).replace('export ', '')
  const calls = []
  const read = Function('isUsageComputer', 'readComputerUsage', 'usageResetProviders', 'readComputerResets', 'readComputerHistory',
    'USAGE_ALL_COMPUTERS_CONCURRENCY', stripTypeScriptTypes(code) + ';return readAllComputersUsage')(
    () => true, async (_client, device) => device.deviceId === 'quota-fails' ? null : { snapshot: {} }, () => [], async () => {},
    async (_client, id, since) => { calls.push('rows:' + id + since); return id === 'rows-fail' ? null : [id] }, 4)
  const devices = ['good', 'quota-fails', 'rows-fail', 'closed'].map(deviceId => ({ deviceId, online: true }))
    .concat({ deviceId: 'offline', online: false })
  const quotas = [], history = new Map()
  let finished = 0
  const open = async id => { if (id === 'closed') throw Error('closed') }
  await read({}, devices, '', () => true, id => quotas.push(id), open,
    { sinceDay: '@day', onQuotaRead: () => finished++, onRows: (id, rows) => history.set(id, rows) })
  assert.deepEqual(quotas.sort(), ['good', 'rows-fail'])
  assert.deepEqual(Object.fromEntries(history), { good: ['good'], 'quota-fails': ['quota-fails'], 'rows-fail': null, closed: null })
  assert.equal(finished, 1)
  assert.deepEqual(calls.sort(), ['rows:good@day', 'rows:quota-fails@day', 'rows:rows-fail@day'])
  calls.length = 0
  await read({}, devices, '', () => true, () => {}, open)
  assert.deepEqual(calls, [])
  let current = true
  await read({}, devices.slice(0, 1), '', () => current, () => { current = false }, open,
    { sinceDay: '@day', onQuotaRead() {}, onRows: () => assert.fail('late history was kept') })
  assert.deepEqual(calls, [])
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
