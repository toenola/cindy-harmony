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
    const dest = Object.assign(new Page(), { openUsage() { calls.push(this.activeUsageCardId) } })
    dest.tryOpenUsageCard(); dest.tryOpenUsageCard()
    assert.deepEqual(calls, ['123'])
    assert.equal(dest.selectedDeviceId, '')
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

test('direct computer switch resets detail, day and plugin state even for matching dates', () => {
  const body = ['selectScope', 'applyComputerStates', 'clearPluginQuota'].map(name =>
    method('components/UsageDashboardPanel', 'private ' + name)).join('\n')
  const Panel = Function('AppServices', 'RelayRoute', 'buildAllComputersUsageView', 'USAGE_ALL_SCOPE',
    stripTypeScriptTypes('class Panel {' + body + '}') + ';return Panel')(
    { instance: { auth: { sessionEpoch: 1 }, appInForeground: false } }, { instance: { generation: 1 } },
    () => ({ tokenSnapshot: null }), 'all')
  const panel = Object.assign(new Panel(), {
    currentScope() { return this.selectedScope }, rebuildUsage() {}, selectedScope: 'a', computers: [],
    computerStates: new Map(['a', 'b'].map(id => [id, { snapshot: { days: [{ date: '2026-12-15' }], id } }])),
    pluginReadGeneration: 1, pluginDeviceId: 'a', pluginQuotaRows: [{}], snapshot: { days: [{ date: '2026-12-15' }] },
    issue: 'unavailable', pickedDay: 0, expandedQuota: 'local', modelKey: 'm', quotaResetPopupId: 'local', quotaWarningId: 'local'
  })
  panel.selectScope('b')
  assert.equal(panel.snapshot.id, 'b')
  assert.equal(panel.pickedDay, -1)
  assert.equal(panel.issue, '')
  assert.equal(panel.pluginReadGeneration, 2)
  assert.deepEqual(panel.pluginQuotaRows, [])
  assert.equal(panel.expandedQuota + panel.modelKey + panel.quotaResetPopupId + panel.quotaWarningId, '')
  panel.selectScope('a')
  assert.equal(panel.snapshot.id, 'a')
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

test('single-computer quota grid replaces the whole captured snapshot on switch and refresh', () => {
  const card = method('components/UsageDashboardPanel', 'quotaCard')
  const start = card.indexOf('ForEach([this.data()]')
  assert.notEqual(start, -1, 'the grid needs an observed outer key, before the by-value builder call')
  const grid = card.slice(start, card.indexOf('ForEach(this.pluginQuotaRows', start)).trim()
  let lastKey, mounted, mounts = 0
  const render = Function('ForEach', stripTypeScriptTypes(grid))
  const panel = {
    currentScope() { return this.scope }, data() { return this.snapshot }, accounts(owner) { return owner.sources },
    quotaGrid(rows, owner, prefix) { mounted = { rows, owner, prefix }; mounts++ }
  }
  function draw(scope, values, generatedAtMs = 1) {
    panel.scope = scope
    panel.snapshot = { generatedAtMs, updatedAtMs: 1, sources: values.map((value, id) => ({ kind: 'subscription', id, value })) }
    render.call(panel, (items, build, key) => {
      const next = key(items[0])
      if (lastKey !== next) build(items[0])
      lastKey = next
    })
    assert.deepEqual(mounted.rows.map(row => row.value), values)
    assert.equal(mounted.prefix, scope + ':')
  }
  draw('C', [76]); draw('A', [76, 88, 81, 76]); draw('B', [51, 42, 33, 24])
  draw('B', [52, 42, 33, 24], 2)
  assert.equal(mounted.owner, panel.snapshot)
  draw('B', [52, 42, 33, 24], 2); draw('C', [76])
  assert.equal(mounts, 5)
})
