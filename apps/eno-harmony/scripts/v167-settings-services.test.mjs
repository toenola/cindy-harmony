import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { stripTypeScriptTypes } from 'node:module'
import { test } from 'node:test'
import * as portable from '../entry/src/main/ets/core/management/portable.js'

const read = path => readFileSync(new URL('../entry/src/main/ets/core/' + path, import.meta.url), 'utf8')
function load(path, scope) {
  const source = read(path).replace(/^import [\s\S]*?;$/gm, '')
  const names = [...source.matchAll(/^export (?:function|enum|const|class) (\w+)/gm)].map(match => match[1])
  const code = stripTypeScriptTypes(source.replace(/^export /gm, ''), { mode: 'transform' })
  return Function(...Object.keys(scope), code + ';return {' + names.join(',') + '}')(...Object.values(scope))
}
const readObj = (value, key) => value?.[key] ?? {}
const readNum = (value, key, fallback) => typeof value?.[key] === 'number' ? value[key] : fallback
const devices = load('management/DevicePresentation.ets', { ...portable, readObj, readNum })
const plugins = load('management/PluginMarketView.ets', portable)
const row = value => ({ deviceId: 'a', name: 'A', platform: 'darwin', online: true, busy: false,
  remoteControlEnabled: true, lastSeenAt: 0, isSelf: false, app: 'cindy', ...value })
const item = value => ({ pluginId: 'p', ghostId: 'g', releaseId: 'r', name: 'demo', version: '1', description: null, author: null,
  organizationId: null, scope: 'public', publisherKind: 'official', marketCategory: 'development', defaultInstall: false,
  publishedAt: '2026-12-20T00:00:00Z', installState: 'not-installed', enabled: null, sourceType: 'server', sourceMarketName: null,
  icon: null, ...value })

test('devices split by presence and the most recently seen offline device comes first', () => {
  const sections = devices.deviceSections([row({ deviceId: 'old', online: false, lastSeenAt: 1 }), row({ deviceId: 'on' }),
    row({ deviceId: 'new', online: false, lastSeenAt: 2 })])
  assert.deepEqual(sections.online.map(value => value.deviceId), ['on'])
  assert.deepEqual(sections.offline.map(value => value.deviceId), ['new', 'old'])
})

test('a connection shows only the route and latency that were actually read', () => {
  const link = (value, encrypted, snapshot) => {
    const result = devices.deviceLink(row(value), true, encrypted, snapshot)
    return [result.route, result.encrypted, result.latency, result.bars, devices.deviceTone(row(value), result)]
  }
  assert.deepEqual(link({}, true, { path: 'direct', rttMs: 12.4 }), ['direct', true, '12 ms', 4, 'direct'])
  assert.deepEqual(link({ busy: true }, true, { path: 'direct', rttMs: 12.4 }), ['direct', true, '12 ms', 4, 'attention'])
  assert.deepEqual(link({}, true, { path: 'relay', rttMs: 150 }), ['relay', true, '150 ms', 2, 'attention'])
  assert.deepEqual(link({}, true, { path: 'relay', rttMs: null }), ['relay', true, '', 0, 'attention'])
  assert.deepEqual(link({}, true, null), ['pending', false, '', 0, 'neutral'])
  assert.deepEqual(link({}, false, null), ['relay', false, '', 0, 'attention'])
  assert.deepEqual(link({ online: false }, true, { path: 'direct', rttMs: 3 }), ['offline', false, '', 0, 'neutral'])
})

test('signal bars change at the thresholds used on iOS', () => {
  assert.deepEqual([null, 40, 41, 100, 101, 220, 221].map(portable.signalBars), [0, 4, 3, 3, 2, 2, 1])
})

test('systems use product names and never expose the raw platform code', () => {
  const name = platform => devices.deviceSystemName('a', platform, 'cloud', 'unknown')
  assert.deepEqual(['darwin', 'win32', 'linux', 'harmonyos', 'ios', ''].map(name),
    ['macOS', 'Windows', 'Linux', 'HarmonyOS', 'iOS', 'unknown'])
})

test('last seen picks minutes, hours, days and then a date', () => {
  const minute = 60000
  const now = 100 * 24 * 60 * minute
  const seen = age => { const value = devices.deviceSeen(now - age, now); return [value.key.replace('v167_dev_seen_', ''), value.count] }
  assert.deepEqual([0, minute, 5 * minute, 120 * minute, 6 * 1440 * minute, 7 * 1440 * minute].map(seen),
    [['now', 0], ['minutes_one', 1], ['minutes_other', 5], ['hours_other', 2], ['days_other', 6], ['date', 0]])
  assert.equal(devices.deviceSeen(0, now).key, 'v167_dev_seen_unknown')
})

test('the market uses the selected computer, then the remembered online computer, then the first online computer', () => {
  const asleep = row({ deviceId: 'asleep', online: false })
  const locked = row({ deviceId: 'locked', remoteControlEnabled: false })
  const ready = row({ deviceId: 'ready' })
  const other = row({ deviceId: 'other' })
  const pick = (rows, installed = '', chosen = '', remembered = '') => plugins.pluginMarketTarget(rows, installed, chosen, remembered)
  assert.equal(pick([asleep, locked, ready]), 'locked')
  assert.equal(pick([asleep, ready, other], '', '', 'other'), 'other')
  assert.equal(pick([asleep, ready, other], '', '', 'asleep'), 'ready')
  assert.equal(pick([asleep, ready, other], 'asleep', 'other'), 'asleep')
  assert.equal(pick([asleep, ready, other], '', 'other'), 'other')
  assert.equal(pick([asleep], '', '', 'gone'), 'asleep')
  assert.equal(pick([]), '')
})

test('a missing market count stays blank instead of showing zero', () => {
  const counts = { all: 9, public: 7, organization: 0, personal: 0, custom: 2 }
  assert.equal(plugins.marketFilterLabel('Market', null, 'all'), 'Market')
  assert.equal(plugins.marketFilterLabel('Market', counts, 'all'), 'Market 9')
  assert.equal(plugins.marketFilterLabel('Official', counts, 'official'), 'Official')
  assert.equal(plugins.marketFilterLabel('Organization', counts, 'organization'), 'Organization 0')
})

test('searching spans every source and categories apply only where they are shown', () => {
  const items = [item({ category: 'development' }), item({ category: 'creative' })]
  assert.equal(plugins.marketFilter(4, ' '), 'custom')
  assert.equal(plugins.marketFilter(4, 'demo'), 'all')
  assert.equal(plugins.marketCategory('official', 'creative'), 'creative')
  assert.equal(plugins.marketCategory('custom', 'creative'), 'all')
  assert.deepEqual(plugins.marketItemsInCategory(items, 'creative'), [items[1]])
  assert.equal(plugins.marketItemsInCategory(items, 'all').length, 2)
})

test('market rows separate install, update, conflict and unverifiable sources', () => {
  const state = value => plugins.marketItemState(item(value))
  assert.equal(state({}), 'install')
  assert.equal(state({ installState: 'update-available' }), 'update')
  assert.equal(state({ installState: 'installed' }), 'installed')
  assert.equal(state({ sourceType: 'git' }), 'unverified')
  assert.equal(state({ sourceType: 'git', installState: 'conflict' }), 'conflict')
})

test('published dates count calendar days and stop being relative after a month', () => {
  const now = new Date(2026, 11, 22, 9).getTime()
  const days = (...date) => plugins.publishedDaysAgo(new Date(...date).toISOString(), now)
  assert.deepEqual([days(2026, 11, 22, 1), days(2026, 11, 21, 23), days(2026, 11, 18, 12), days(2026, 9, 1)], [0, 1, 4, -1])
  assert.equal(plugins.publishedDaysAgo('now', now), -1)
})


test('an item carried through the expanded list still passes the detail check, and a changed release does not', async () => {
  const detail = item({ manifest: { schemaVersion: 3, id: 'g', name: 'demo', version: '1',
    tools: [{ name: 'search', description: 'Find' }] } })
  const session = portable.pluginSession('select', async (_id, _channel, _args, options) => {
    options?.preSend?.()
    return { result: detail }
  }, () => true, () => 'id', () => {}, key => key)
  const listed = { ...item(), category: 'development' }
  const selected = await session.select(JSON.parse(JSON.stringify(listed)))
  assert.deepEqual(selected.tools, [{ name: 'search', description: 'Find' }])
  assert.equal(selected.item.category, 'development')
  assert.equal(selected.unverified, false)
  await assert.rejects(session.select({ ...listed, releaseId: 'other' }), /PLUGIN_INSTALL_CHANGED/)
  session.dispose()
})

test('a category without matches keeps reading pages until one contributes', async () => {
  const pages = [
    { items: [item({ pluginId: 'a' })], nextCursor: 'two' },
    { items: [item({ pluginId: 'b', marketCategory: 'creative' })], nextCursor: 'three' },
    { items: [item({ pluginId: 'c' })], nextCursor: null },
  ]
  const snapshot = { version: 1, ghosts: [], market: { items: [], unavailableReason: null, customSourceNames: [], unavailableCustomSourceNames: [] } }
  const cursors = []
  const session = portable.pluginSession('chain', async (_id, _channel, args, options) => {
    options?.preSend?.()
    const text = JSON.stringify(args)
    if (!text.includes('"actionId"')) return { collections: [{ id: 'plugins', actions: [{ id: 'management:snapshot' }] }] }
    if (text.includes('"capabilities"')) return { result: { catalogPaging: true } }
    if (!text.includes('"catalog"')) return { result: snapshot }
    cursors.push(text.match(/"cursor":(null|"[^"]*")/)?.[1])
    return { result: { unavailableReason: null, ...pages.shift() } }
  }, () => true, () => 'id', () => {}, key => key)
  await session.refresh()
  const page = await session.catalog('all', '', '', 'creative')
  assert.deepEqual(page.items.map(value => value.pluginId), ['a', 'b'])
  assert.equal(page.cursor, 'three')
  assert.equal(cursors.length, 2)
  session.dispose()
})
