import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { stripTypeScriptTypes } from 'node:module'
import { test } from 'node:test'
import * as portable from '../entry/src/main/ets/core/management/portable.js'

function load(file, scope) {
  const path = new URL('../entry/src/main/ets/core/management/' + file + '.ets', import.meta.url)
  const source = readFileSync(path, 'utf8').replace(/^import [\s\S]*?;$/gm, '')
  const names = [...source.matchAll(/^export (?:function|enum|const|class) (\w+)/gm)].map(match => match[1])
  const code = stripTypeScriptTypes(source.replace(/^export /gm, ''), { mode: 'transform' })
  return Function(...Object.keys(scope), code + ';return {' + names.join(',') + '}')(...Object.values(scope))
}

const directory = load('Directory', { ...portable, DeviceView: class {} })
let preferencesStore
const display = load('PluginDisplayCache', {
  ...directory, preferences: { getPreferences: async () => preferencesStore },
})
async function openDisplay(storage) {
  const cache = new PluginDisplayCache()
  preferencesStore = storage
  await cache.init({})
  return cache
}
const market = load('PluginMarketCache', display)
const view = load('PluginMarketView', portable)
const { PluginWorkspace } = load('PluginWorkspace', { ...directory, ...display, ...market, ...portable, ...view,
  recordOrEmpty: value => value ?? {}, readStr: (value, key) => value[key] ?? '',
})
const { PluginDisplayCache } = display
const { PluginMarketQuery } = market

const acknowledgment = '12345678-1234-4123-8123-123456789abc'
const approval = 'approved:' + acknowledgment
const device = (id, properties = {}) => Object.assign(new directory.ManagedDevice(), {
  deviceId: id, name: id, platform: 'darwin', app: 'cindy', online: true, remoteControlEnabled: true, ...properties,
})
const marketItem = {
  pluginId: 'market/extra', releaseId: 'release-1', ghostId: 'extra', namespace: null, name: 'Extra', version: '1',
  description: null, author: null, installState: 'not-installed', sourceType: 'server', sourceMarketName: null,
  scope: 'public', organizationId: null, icon: null, enabled: null, defaultInstall: false, publishedAt: '',
  category: 'all', manifest: { schemaVersion: 3, id: 'extra', name: 'Extra', version: '1' },
}
const plugin = (version = '1') => ({
  instanceKey: 'demo', namespace: null, manifest: { schemaVersion: 3, id: 'demo', name: 'Demo', version },
  approval: { state: 'approved', revision: acknowledgment }, enabled: true,
})
const snapshot = ghosts => ({
  version: 1, ghosts, settingsPage: true,
  market: { items: [], unavailableReason: null, customSourceNames: [], unavailableCustomSourceNames: [] },
})

async function fixture(t, { storage, scope = 'alice', account = 'alice', devices = [device('one')], handler, readDirectory } = {}) {
  portable.owner(t.name + scope)
  let disk = ''
  storage ??= {
    get: async () => disk,
    put: async (_key, value) => { disk = value },
    delete: async () => { disk = '' }, flush: async () => {},
  }
  let now = 100000
  let current = true
  let online = true
  let foreground = true
  const requests = []
  const installed = new Map(devices.map(row => [row.deviceId, [plugin()]]))
  const capability = { collections: [{ id: 'plugins', actions: [{ id: 'management:snapshot' }] }] }
  const wire = {
    list: async () => readDirectory ? readDirectory(devices) : devices,
    invoke: async (id, channel, [request], opts) => {
      opts?.preSend?.()
      opts?.onRequestWritten?.()
      if (channel.endsWith(':manifest')) {
        requests.push({ id, action: 'manifest' })
        return capability
      }
      const action = request.actionId
      const input = request.input
      requests.push({ id, action, input, resource: request.resourceRef })
      const reply = handler?.(id, action, input)
      if (reply !== undefined) return { result: await reply }
      switch (action) {
        case 'management:snapshot':
          if (input.read === 'capabilities') return { result: { catalogPaging: true } }
          if (input.read === 'catalog') return {
            result: { items: [marketItem], nextCursor: null, unavailableReason: null, counts: { all: 1, public: 1, organization: 0, personal: 0, custom: 0 } },
          }
          return { result: snapshot(installed.get(id)) }
        case 'management:market-detail': return { result: marketItem }
        case 'management:begin':
          if (input.kind === 'disable') installed.set(id, installed.get(id).map(row => ({ ...row, enabled: false })))
          if (input.kind === 'install') installed.get(id).push({
            instanceKey: 'extra', namespace: null, manifest: marketItem.manifest,
            approval: { state: 'approved', revision: acknowledgment }, enabled: true,
          })
          return { result: { operationId: input.operationId, phase: 'succeeded' } }
        default: throw Error(action)
      }
    },
  }
  const cache = await openDisplay(storage)
  const workspace = new PluginWorkspace(cache, wire, scope, account, {
    current: () => current, online: () => online, foreground: () => foreground, uuid: () => 'test-operation',
    changedPlugins: () => {}, cacheFailure: () => { throw Error('Unexpected cache error') },
  }, () => now)
  let stop = workspace.watch(() => {}, key => key)
  t.after(() => { stop(); workspace.dispose() })
  const snapshots = id => requests.filter(call => call.id === id && call.action === 'management:snapshot' && call.input.read === 'installed')
  return {
    workspace, cache, storage, requests, snapshots, installed, disk: () => disk,
    advance: amount => { now += amount }, revoke: () => { current = false },
    close: () => stop(), reopen: () => { stop(); stop = workspace.watch(() => {}, key => key) },
    setOnline: value => { online = value }, setForeground: value => { foreground = value },
  }
}

test('saved cards appear before a delayed snapshot and are read-only until the live reply', async t => {
  const old = await fixture(t)
  await old.workspace.loadDirectory()
  await old.workspace.refresh(['one'], false)
  await old.cache.save()
  assert.equal(JSON.parse(old.disk()).entries[0].installed[0].rows[0].approval, undefined)
  assert.equal(old.disk().includes(acknowledgment), false)
  old.workspace.dispose()

  const reply = Promise.withResolvers()
  const started = Promise.withResolvers()
  const directoryStarted = Promise.withResolvers()
  const directoryReply = Promise.withResolvers()
  const next = await fixture(t, {
    storage: old.storage,
    readDirectory: async devices => {
      directoryStarted.resolve()
      await directoryReply.promise
      return devices
    },
    handler: (_id, action, input) => {
      if (action === 'management:snapshot' && input.read === 'installed') { started.resolve(); return reply.promise }
    },
  })
  const opening = next.workspace.loadDirectory()
  await directoryStarted.promise
  assert.equal(next.workspace.views()[0].rows[0].version, '1')
  assert.equal(next.workspace.liveRow('one', 'demo'), undefined)
  directoryReply.resolve()
  await opening
  const refresh = next.workspace.refresh(['one'], false)
  await started.promise
  assert.equal(next.workspace.views()[0].rows[0].version, '1')
  assert.equal(next.workspace.views()[0].live, false)
  assert.equal(next.workspace.liveRow('one', 'demo'), undefined)
  await assert.rejects(next.workspace.act('one', 'disable', 'demo', approval), /CHANGED/)
  assert.equal(next.requests.some(request => request.action === 'management:begin'), false)
  reply.resolve(snapshot([plugin('2')]))
  await refresh
  assert.equal(next.workspace.views()[0].rows[0].version, '2')
  assert.equal(next.workspace.liveRow('one', 'demo').approval, approval)
})

test('persisted cards and remembered targets are isolated by account and installed cards by relay', async t => {
  const original = await fixture(t)
  await original.workspace.loadDirectory()
  await original.workspace.refresh(['one'], false)
  original.workspace.prefer('one')
  await original.cache.save()
  original.revoke()
  assert.deepEqual(original.workspace.views(), [])
  original.workspace.dispose()

  const custom = await fixture(t, { storage: original.storage, scope: 'alice/custom' })
  await custom.workspace.loadDirectory()
  assert.equal(custom.workspace.views()[0].rows, undefined)
  assert.equal(custom.workspace.preferred(), 'one')
  custom.workspace.dispose()
  const other = await fixture(t, { storage: original.storage, scope: 'bob', account: 'bob' })
  await other.workspace.loadDirectory()
  assert.equal(other.workspace.views()[0].rows, undefined)
  assert.equal(other.workspace.preferred(), '')
  await other.cache.clear()
  assert.equal(original.disk(), '')
})

test('recent reads are reused on reopening, manual refresh and a new connection read again', async t => {
  const { workspace, snapshots, advance, reopen } = await fixture(t)
  await workspace.loadDirectory()
  await workspace.refresh(['one'], false)
  assert.equal(snapshots('one').length, 1)
  advance(29999)
  reopen()
  await workspace.loadDirectory()
  await workspace.refresh(['one'], false)
  assert.equal(snapshots('one').length, 1)
  await workspace.refresh(['one'], true)
  assert.equal(snapshots('one').length, 2)
  workspace.linkClosed('one')
  assert.equal(workspace.views()[0].rows[0].name, 'Demo')
  assert.equal(workspace.liveRow('one', 'demo'), undefined)
  await workspace.refresh(['one'], false)
  assert.equal(snapshots('one').length, 3)
  advance(30000)
  reopen()
  assert.equal(workspace.liveRow('one', 'demo'), undefined)
  await workspace.refresh(['one'], false)
  assert.equal(snapshots('one').length, 4)
})

test('two reads can proceed together and the next computer appears even while one is failing', async t => {
  const first = Promise.withResolvers()
  const second = Promise.withResolvers()
  const third = Promise.withResolvers()
  const blocked = new Map([['one', first], ['two', second]])
  const { workspace, snapshots } = await fixture(t, {
    devices: ['one', 'two', 'three'].map(id => device(id)),
    handler: (id, action, input) => {
      if (action !== 'management:snapshot' || input.read !== 'installed') return
      if (id === 'three') third.resolve()
      return blocked.get(id)?.promise
    },
  })
  await workspace.loadDirectory()
  const reading = workspace.refresh(['one', 'two', 'three'], false)
  await Promise.resolve()
  assert.equal(snapshots('three').length, 0)
  second.resolve(snapshot([plugin('2')]))
  await third.promise
  assert.equal(workspace.views()[1].rows[0].version, '2')
  first.reject(Error('INVOKE_TIMEOUT'))
  await reading
  assert.deepEqual(workspace.views().map(row => row.rows?.[0]?.version), [undefined, '2', '1'])
  assert.equal(workspace.views()[0].issue, 'v160_plugin_load')
})

test('same instance keys stay independent and mutations use the computer that owns the card', async t => {
  const { workspace, requests, snapshots } = await fixture(t, { devices: [device('one'), device('two')] })
  await workspace.loadDirectory()
  await workspace.refresh(['one', 'two'], false)
  assert.deepEqual(workspace.views().map(shard => [shard.device.deviceId, shard.rows[0].id]), [['one', 'demo'], ['two', 'demo']])
  await workspace.act('two', 'disable', 'demo', workspace.liveRow('two', 'demo').approval)
  assert.deepEqual(requests.filter(request => request.action === 'management:begin').map(call => [call.id, call.resource.id]), [['two', 'demo']])
  assert.equal(workspace.liveRow('one', 'demo').enabled, true)
  assert.equal(workspace.liveRow('two', 'demo').enabled, false)
  assert.equal(snapshots('one').length, 1)
  assert.equal(snapshots('two').length, 3)
})

test('install requires a rechecked detail and invalidates only its computer’s market cache', async t => {
  const { workspace, requests } = await fixture(t, { devices: [device('one'), device('two')] })
  await workspace.loadDirectory()
  await workspace.refresh(['one', 'two'], false)
  const query = new PluginMarketQuery('one', 'all', '', 'all')
  const other = new PluginMarketQuery('two', 'all', '', 'all')
  const { items } = await workspace.catalog(query, false, false)
  await workspace.catalog(other, false, false)
  await workspace.counts(query, false)
  const key = query.detailKey(items[0])
  await assert.rejects(workspace.act('one', 'install', key, ''), /CHANGED/)
  assert.equal(requests.some(request => request.action === 'management:begin'), false)
  await workspace.select(query, items[0])
  await workspace.select(query, items[0])
  assert.equal(requests.filter(request => request.action === 'management:market-detail').length, 1)
  assert.equal(workspace.validatedDetail('one', key), true)
  await workspace.act('one', 'install', key, '')
  assert.equal(workspace.views()[0].rows.some(row => row.id === 'extra'), true)
  assert.equal(workspace.market.list(query), undefined)
  assert.equal(workspace.market.count(query), null)
  assert.equal(workspace.market.detail(key), undefined)
  assert.equal(workspace.market.list(other).items.length, 1)
})

test('a pending confirmation is attributed to its computer and can be cancelled while another computer stays usable', async t => {
  const prompt = {
    requestId: 'test-consent', initiator: 'user', origin: 'market',
    facts: { kind: 'install', ghostId: 'extra', name: 'Extra', version: '1', permissions: [] },
  }
  const { workspace, requests, reopen } = await fixture(t, {
    devices: [device('one'), device('two')],
    handler: (_id, action, input) => {
      if (action === 'management:begin' || action === 'management:operation') {
        return { operationId: input.operationId, phase: 'confirmation', consent: prompt }
      }
      if (action === 'management:cancel') return { operationId: input.operationId, phase: 'cancelled' }
    },
  })
  await workspace.loadDirectory()
  await workspace.refresh(['one', 'two'], false)
  const query = new PluginMarketQuery('two', 'all', '', 'all')
  const item = (await workspace.catalog(query, false, false)).items[0]
  await workspace.select(query, item)
  await workspace.act('two', 'install', query.detailKey(item), '')
  assert.equal(workspace.views()[0].operation, undefined)
  assert.equal(workspace.views()[1].operation.outcome, 'confirmation')
  assert.equal(workspace.liveRow('one', 'demo').approval, approval)
  reopen()
  assert.equal(workspace.views()[1].operation.outcome, 'unknown')
  const resumed = Promise.withResolvers()
  const stopResume = workspace.watch(() => {
    if (workspace.views()[1]?.operation?.outcome === 'confirmation') resumed.resolve()
  }, key => key)
  t.after(stopResume)
  await workspace.refresh(['one', 'two'], false)
  await resumed.promise
  const target = workspace.views()[1]
  assert.equal(target.operation.outcome, 'confirmation')
  workspace.showConsent('two', target.operation.consent)
  assert.equal(workspace.views()[1].operation.cancel, true)
  await workspace.act('two', 'cancel', '', '')
  assert.equal(workspace.views()[1].operation.outcome, 'cancelled')
  assert.deepEqual(requests.filter(request => request.action === 'management:cancel').map(call => call.id), ['two'])
})

test('failed updates retain cards and queries keep their own market counts', async t => {
  let fail = false
  const { workspace, snapshots, requests } = await fixture(t, {
    handler: (_id, action, input) => {
      if (fail && action === 'management:snapshot' && input.read === 'installed') throw Error('INVOKE_TIMEOUT')
      if (input.query?.counts) return {
        items: [], nextCursor: null, unavailableReason: null,
        counts: { all: input.query.query ? 2 : 9, public: input.query.query ? 2 : 9, organization: 0, personal: 0, custom: 0 },
      }
    },
  })
  await workspace.loadDirectory()
  await workspace.refresh(['one'], false)
  const all = new PluginMarketQuery('one', 'all', '', 'all')
  const matching = new PluginMarketQuery('one', 'all', 'extra', 'all')
  await workspace.counts(all, false)
  await workspace.counts(matching, false)
  await workspace.counts(matching, false)
  assert.equal(workspace.market.count(all).all, 9)
  assert.equal(workspace.market.count(matching).all, 2)
  assert.equal(requests.filter(request => request.input?.query?.counts).length, 2)
  fail = true
  await workspace.refresh(['one'], true)
  assert.equal(snapshots('one').length, 2)
  assert.equal(workspace.views()[0].rows[0].name, 'Demo')
  assert.equal(workspace.views()[0].issue, 'v160_plugin_load')
  assert.equal(workspace.liveRow('one', 'demo'), undefined)
})

test('保存显示内容超出上限时先去掉最大的图标，插件信息和其他图标保留', async () => {
  let disk = ''
  const storage = { get: async () => disk, put: async (_key, value) => { disk = value }, delete: async () => { disk = '' }, flush: async () => {} }
  const cache = await openDisplay(storage)
  const row = (id, icon) => ({ id, name: id, version: '1', description: '', author: '', iconDataUrl: icon,
    enabled: true, builtin: false, ui: false })
  cache.directory('alice', [device('one'), device('two')])
  cache.update('alice', 'one', [row('small', 's'.repeat(40000)), row('large', 'l'.repeat(300000))])
  cache.update('alice', 'two', [row('middle', 'm'.repeat(220000))])
  await cache.save()

  const restored = await openDisplay(storage)
  const shown = restored.snapshot('alice')
  assert.deepEqual(shown.rows('one').map(face => [face.id, face.iconDataUrl.length]), [['small', 40000], ['large', 0]])
  assert.deepEqual(shown.rows('two').map(face => [face.id, face.iconDataUrl.length]), [['middle', 220000]])
})

test('浏览器授权回跳期间使用最近一次实时授权，重新读取后识别授权变化', async t => {
  const { workspace, close, reopen, advance, installed } = await fixture(t)
  await workspace.loadDirectory()
  assert.equal(workspace.settingsValid('one', 'demo', approval), false)
  await workspace.refresh(['one'], false)
  close()
  advance(30000)
  await workspace.linkClosed('one')
  assert.equal(workspace.settingsValid('one', 'demo', approval), true)
  reopen()
  assert.equal(workspace.liveRow('one', 'demo'), undefined)
  assert.equal(workspace.settingsValid('one', 'demo', approval), true)
  installed.set('one', [{ ...plugin(), approval: { state: 'legacy-unapproved' } }])
  await workspace.refresh(['one'], true)
  assert.equal(workspace.settingsValid('one', 'demo', approval), false)
})

test('离线打开后，联网补读设备目录和已安装快照', async t => {
  let connected = false
  let directoryReads = 0
  const { workspace, snapshots, setOnline } = await fixture(t, {
    readDirectory: devices => {
      directoryReads += 1
      if (!connected) throw Error('offline')
      return devices
    },
  })
  setOnline(false)
  await workspace.loadDirectory()
  await workspace.refresh([], false, true)
  assert.equal(workspace.directoryFailed, true)
  assert.equal(workspace.hasDirectory(), false)
  connected = true
  setOnline(true)
  await workspace.linkOnline()
  assert.equal(directoryReads, 2)
  assert.equal(workspace.directoryFailed, false)
  assert.equal(snapshots('one').length, 1)
  assert.equal(workspace.liveRow('one', 'demo').name, 'Demo')
})

test('安装准备时离开，回来时当前电脑可重新读取和操作', async t => {
  let details = 0
  const entered = Promise.withResolvers()
  const detail = Promise.withResolvers()
  const { workspace, snapshots, requests, close, reopen } = await fixture(t, {
    handler: (_id, action) => {
      if (action === 'management:market-detail' && ++details === 2) {
        entered.resolve()
        return detail.promise
      }
    },
  })
  await workspace.loadDirectory()
  await workspace.refresh(['one'], false, true)
  const query = new PluginMarketQuery('one', 'all', '', 'all')
  const item = (await workspace.catalog(query, false, false)).items[0]
  await workspace.select(query, item)
  const installing = workspace.act('one', 'install', query.detailKey(item), '')
  await entered.promise
  close()
  detail.resolve(marketItem)
  await installing
  reopen()
  await workspace.refresh(['one'], false)
  assert.equal(snapshots('one').length, 2)
  assert.equal(requests.some(request => request.action === 'management:begin'), false)
  assert.equal(workspace.liveRow('one', 'demo').name, 'Demo')
})

test('撤销授权或关闭远控后不重读，传输超时只补读那台电脑一次', async t => {
  const { workspace, snapshots } = await fixture(t, { devices: [device('one'), device('two')] })
  await workspace.loadDirectory()
  await workspace.refresh(['one', 'two'], false, true)
  await workspace.linkClosed('one', 'revoked')
  await workspace.linkClosed('one', 'toggle-off')
  assert.equal(snapshots('one').length, 1)
  assert.equal(workspace.liveRow('one', 'demo'), undefined)
  await workspace.linkClosed('one', 'transport-timeout')
  assert.equal(snapshots('one').length, 2)
  assert.equal(snapshots('two').length, 1)
})

test('离线使用缓存打开所有电脑，重连后补读新目录中的电脑', async t => {
  const old = await fixture(t)
  await old.workspace.loadDirectory()
  await old.workspace.refresh(['one'], false)
  await old.cache.save()
  old.workspace.dispose()

  let online = false
  const { workspace, snapshots, setOnline } = await fixture(t, {
    storage: old.storage, devices: [device('one'), device('two')],
    readDirectory: devices => {
      if (!online) throw Error('offline')
      return devices
    },
  })
  setOnline(false)
  await workspace.loadDirectory()
  const cachedDevices = workspace.views().map(entry => entry.device.deviceId)
  assert.deepEqual(cachedDevices, ['one'])
  await workspace.refresh(cachedDevices, false, true, true)
  online = true
  setOnline(true)
  await workspace.linkOnline()
  assert.deepEqual(workspace.views().map(entry => entry.rows?.[0]?.name), ['Demo', 'Demo'])
  assert.equal(snapshots('one').length, 1)
  assert.equal(snapshots('two').length, 1)
  await workspace.linkClosed('two', 'transport-timeout')
  assert.equal(snapshots('two').length, 2)
})

test('市场目标在短暂离线时保持固定，重新选目标才采用在线优先级', async t => {
  const { workspace } = await fixture(t, { devices: [device('one'), device('two')] })
  await workspace.loadDirectory()
  const pinned = workspace.marketTarget('', '', '')
  assert.equal(pinned, 'one')
  workspace.presence(device('one', { online: false }))
  assert.equal(workspace.marketTarget('', '', pinned), 'one')
  assert.equal(workspace.marketTarget('', '', ''), 'two')
  assert.equal(workspace.marketTarget('', 'two', pinned), 'two')
})

test('有待确认操作时继续读市场和详情，手动刷新查询操作且不能再次安装', async t => {
  const prompt = { requestId: 'test-consent', initiator: 'user', origin: 'market',
    facts: { kind: 'install', ghostId: 'extra', name: 'Extra', version: '1', permissions: [] } }
  const { workspace, requests, snapshots } = await fixture(t, {
    handler: (_id, action, input) => {
      if (action === 'management:begin' || action === 'management:operation') {
        return { operationId: input.operationId, phase: 'confirmation', consent: prompt }
      }
    },
  })
  await workspace.loadDirectory()
  await workspace.refresh(['one'], false)
  const query = new PluginMarketQuery('one', 'all', '', 'all')
  const item = (await workspace.catalog(query, false, false)).items[0]
  const key = query.detailKey(item)
  await workspace.select(query, item)
  await workspace.act('one', 'install', key, '')
  const reads = snapshots('one').length
  const otherSearch = new PluginMarketQuery('one', 'all', 'extra', 'all')
  assert.equal((await workspace.catalog(otherSearch, false, true)).items.length, 1)
  assert.equal((await workspace.select(otherSearch, item)).item.name, 'Extra')
  await assert.rejects(workspace.act('one', 'install', otherSearch.detailKey(item), ''), /CHANGED/)
  await workspace.refresh(['one'], true)
  assert.equal(requests.filter(request => request.action === 'management:operation').length, 1)
  assert.equal(snapshots('one').length, reads)
})

test('插件变化仅使相关电脑过期，前台合并读取，隐藏时等待重新进入', async t => {
  t.mock.timers.enable({ apis: ['setTimeout'] })
  const { workspace, snapshots, close, reopen } = await fixture(t, { devices: [device('one'), device('two')] })
  await workspace.loadDirectory()
  await workspace.refresh(['one', 'two'], false, true)
  const query = new PluginMarketQuery('one', 'all', '', 'all')
  const other = new PluginMarketQuery('two', 'all', '', 'all')
  await workspace.catalog(query, false, false)
  await workspace.catalog(other, false, false)
  const refreshed = Promise.withResolvers()
  const watch = workspace.watch((_changed, expired) => {
    if (expired === 'one') refreshed.resolve()
  }, key => key)
  t.after(watch)
  workspace.resourceChanged('two', { collectionId: 'bot-groups' })
  workspace.resourceChanged('one', { collectionId: 'plugins' })
  workspace.resourceChanged('one', { collectionId: 'plugins' })
  assert.equal(workspace.market.freshList(query, 100000), false)
  assert.equal(workspace.market.freshList(other, 100000), true)
  assert.equal(snapshots('one').length, 1)
  t.mock.timers.tick(150)
  await refreshed.promise
  assert.equal(snapshots('one').length, 2)
  assert.equal(snapshots('two').length, 1)
  watch()
  close()
  workspace.resourceChanged('two', { collectionId: 'plugins' })
  t.mock.timers.tick(150)
  assert.equal(snapshots('two').length, 1)
  assert.equal(workspace.market.freshList(other, 100000), false)
  reopen()
  await workspace.refresh(['one', 'two'], false, true)
  assert.equal(snapshots('one').length, 2)
  assert.equal(snapshots('two').length, 2)
})

test('安装失败后旧详情不能再提交，列表也需要重新核对', async t => {
  const { workspace, requests } = await fixture(t, {
    handler: (_id, action, input) => {
      if (action === 'management:begin') return { operationId: input.operationId, phase: 'failed', errorCode: 'PLUGIN_CHANGED' }
    },
  })
  await workspace.loadDirectory()
  await workspace.refresh(['one'], false)
  const query = new PluginMarketQuery('one', 'all', '', 'all')
  const item = (await workspace.catalog(query, false, false)).items[0]
  const key = query.detailKey(item)
  await workspace.select(query, item)
  await workspace.act('one', 'install', key, '')
  assert.equal(workspace.validatedDetail('one', key), false)
  assert.equal(workspace.market.freshList(query, 100000), false)
  await assert.rejects(workspace.act('one', 'install', key, ''), /CHANGED/)
  await workspace.select(query, item)
  assert.equal(requests.filter(request => request.action === 'management:market-detail').length, 3)
})

test('目录和多台电脑的快照在整轮读取结束后合并写一次', async t => {
  let disk = ''
  let writes = 0
  const storage = { get: async () => disk, put: async (_key, value) => { writes += 1; disk = value }, flush: async () => {} }
  const { workspace } = await fixture(t, { storage, devices: [device('one'), device('two'), device('three')] })
  await workspace.loadDirectory()
  await workspace.refresh(['one', 'two', 'three'], false)
  assert.equal(writes, 1)
  assert.equal(JSON.parse(disk).entries[0].installed.length, 3)
})
