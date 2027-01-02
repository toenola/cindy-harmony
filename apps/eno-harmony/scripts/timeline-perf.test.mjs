// Unit: replay production push, projection and typing paths against deterministic fixtures.
// TIMELINE_PERF_BASELINE=244c703525 reads the prior versions and emits the same operation counts.
import assert from 'node:assert/strict'
import { execFileSync } from 'node:child_process'
import { readFileSync } from 'node:fs'
import { stripTypeScriptTypes } from 'node:module'
import test from 'node:test'
import * as homeActions from '../entry/src/main/ets/core/tasks/homeActions.js'

const baseline = process.env.TIMELINE_PERF_BASELINE
const root = new URL('../entry/src/main/ets/', import.meta.url)
const baselineApp = baseline && execFileSync('git', ['ls-tree', '--full-tree', '--name-only', baseline, 'apps/eno-harmony'],
  { encoding: 'utf8' }).trim() || 'apps/harmony'
const read = file => baseline
  ? execFileSync('git', ['show', baseline + ':' + baselineApp + '/entry/src/main/ets/' + file], { encoding: 'utf8' })
  : readFileSync(new URL(file, root), 'utf8')
const clean = source => source.replace(/^import\s[\s\S]*?from ['"][^'"\n]+['"];?\r?\n/gm, '').replace(/^export /gm, '')
const method = (source, name) => {
  const start = source.search(new RegExp('^  (?:private )?' + name + '[(]', 'm'))
  assert.notEqual(start, -1, name)
  return source.slice(start, source.indexOf('\n  }', start) + 4)
}
const evaluate = (code, output, deps = {}) => Function(...Object.keys(deps),
  stripTypeScriptTypes(code) + '\nreturn ' + output)(...Object.values(deps))
const task = read('core/tasks/TaskStore.ets')
const page = read('pages/TaskPage.ets')
const list = read('pages/TaskListPage.ets')
const store = read('core/messages/MessageStore.ets')

// One already-visible task, 100 identical pushes and 20 phase-only changes. Only a changed
// preview belongs in the writer. Runtime and usage patches still reach details, but need no list sort.
test('task pushes avoid duplicate notifications, snapshot work and unchanged-key sorts', () => {
  const { TaskStore, parseSession } = evaluate(clean(read('core/tasks/ModelSpeed.ets')) + '\n' + clean(read('core/tasks/TaskModels.ets')) + '\n' + clean(task),
    '{TaskStore, parseSession}', { ...homeActions, DlChannels: { SESSION_ACTIVITY: 'activity', SESSIONS_PATCHED: 'patch' } })
  const tasks = new TaskStore()
  const rows = Array.from({ length: 500 }, (_, i) => parseSession({ id: 'task-' + i, updatedAt: String(999 - i) }))
  tasks.sessionsByDevice.set('host', rows)
  let sort = 0, notices = 0, snapshots = 0
  const savedSort = rows.sort
  rows.sort = fn => { sort++; return savedSort.call(rows, fn) }
  tasks.onChanged((snapshotChanged = true) => { notices++; if (snapshotChanged) snapshots++ })
  const push = (phase, compactDetail) => tasks.handleSessionsPush('host', 'activity', { sessionId: 'task-0', phase, compactDetail })
  for (let i = 0; i < 100; i++) push('running', 'Reading')
  const phaseCycles = 20
  for (let i = 0; i < phaseCycles; i++) push(i % 2 ? 'running' : 'needs-interaction', 'Reading')
  push('running', 'Done reading')
  const activity = { notices, snapshots }
  for (let i = 0; i < 100; i++) tasks.handleSessionsPush('host', 'patch', { sessionId: 'task-0', patch: { contextTokens: i } })
  const unchangedSorts = sort
  tasks.handleSessionsPush('host', 'patch', { sessionId: 'task-499', patch: { updatedAt: '9999', title: 'Moved' } })
  assert.equal(rows[0].id, 'task-499')
  assert.equal(tasks.getSessions('host').find(x => x.id === 'task-0').contextTokens, 99)
  assert.equal(tasks.getSessions('host').find(x => x.id === 'task-0').preview, 'Done reading')
  if (!baseline) assert.deepEqual({ ...activity, unchangedSorts }, { notices: 22, snapshots: 2, unchangedSorts: 0 })
  console.log(JSON.stringify({ test: 'task-push', ...activity, unchangedSorts }))
})

// Distinct visible task rows from four devices share the same localized name per device.
test('home projection resolves each device name once without dropping visible tasks', () => {
  const devices = Array.from({ length: 4 }, (_, i) => ({ deviceId: 'd' + i, deviceName: 'Desk ' + i, remoteControlEnabled: true }))
  const rows = Array.from({ length: 250 }, (_, i) => ({ id: String(i), status: 'active', orcaRole: '' }))
  const Page = evaluate('class Page {' + method(list, 'refreshProjection') + method(list, 'syncSlowDevices') + '}', 'Page', {
    AppServices: { instance: { auth: {}, taskAccountTransition: {}, tasks: { isOrcaLeadRunning: () => false, orcaRunningLeadKeys: () => new Set(), deviceList: devices, getSessions: () => rows } } },
    TaskListEntry: class {}, stableTaskKeys: keys => keys,
  })
  const noop = () => {}
  const p = Object.assign(new Page(), { reconcileDeviceSelection: noop, syncEarlierTasks: noop, sortMode: 'default', offlineInbox: { project: (_, row) => row }, configureInbox: noop, syncPinOwner: noop, syncResidentAccount: noop, reconcileTeammateDevices: noop,
    resetDisplayOrder: noop, updateTeammateProjection: noop, prefetchPluginIcons: noop, projectGroupsFrom: () => [], projectOrderGroups: () => [], projectionSnapshot: noop, slowDevices: [],
    pruneResidentPanes: noop, reconcileTaskSearchProjectKeys: noop, collapseProjectGroupsOnce: noop,
    ensureWideSelection: noop, tryOpenPendingDeepLink: noop, taskSearchActive: () => false })
  let names = 0
  p.displayDeviceName = (_, name) => { names++; return name }
  p.refreshProjection()
  assert.equal(p.entries.length, 1000)
  assert.equal(p.entries[999].deviceName, 'Desk 3')
  if (!baseline) assert.equal(names, 4)
  console.log(JSON.stringify({ test: 'home-projection', names }))
})

// Real send-to-listener path. Three panes are mounted; only A receives 50 text batches.
test('text batches refresh only their own panes and structural notifications still reach every pane', () => {
  let timer
  const Store = evaluate('class Store {' + ['onChanged','notify','scheduleTextDeltaNotification'].map(name => method(store, name)).join('\n') + '}', 'Store',
    { setTimeout: cb => { timer = cb; return 1 }, TEXT_DELTA_BATCH_INTERVAL_MS: 32 })
  const s = Object.assign(new Store(), { listeners: [], pendingTextDeltaNotificationSessions: new Set(), textDeltaNotificationTimer: -1 })
  const start = page.indexOf('    this.unsubs.push(AppServices.instance.messages.onChanged(')
  assert.ok(start >= 0)
  const subscribe = page.slice(start, page.indexOf('\n    this.refreshItems();', start))
  const Pane = evaluate('class Pane { attach() {\n' + subscribe + '\n}}', 'Pane', { AppServices: { instance: { messages: s } } })
  const counts = [0, 0, 0]
  for (const [i, sessionId] of ['A','B','C'].entries()) Object.assign(new Pane(), { sessionId, unsubs: [], loadBackgroundTasks: () => {}, scheduleItemsRefresh: () => counts[i]++ }).attach()
  for (let i = 0; i < 50; i++) { s.scheduleTextDeltaNotification('A'); timer() }
  if (!baseline) assert.deepEqual(counts, [50,0,0])
  const textOnly = counts.slice()
  s.scheduleTextDeltaNotification('B'); s.scheduleTextDeltaNotification('C'); timer()
  s.notify()
  if (!baseline) assert.deepEqual(counts, [51,2,2])
  console.log(JSON.stringify({ test:'text-batches', textOnly }))
})

// One typed suffix after 8,000 UTF-16 units. Count character inspections and confirm long-paste semantics.
test('ordinary typing finds its changed range once and keeps oversized pasted text structured', () => {
  const { Page, textComposerDocument, composerDocumentProjectedText } = evaluate(clean(read('core/messages/ComposerDocument.ets')) + '\nclass Page {' +
    method(page, 'applyComposerTextChange') + '}', '{ Page, textComposerDocument, composerDocumentProjectedText }')
  const prefix = 'a'.repeat(8000)
  const p = Object.assign(new Page(), { composerDocument: textComposerDocument(prefix),
    setComposerDocument(doc) { this.composerDocument = doc }, updateComposerPalette() {} })
  const original = String.prototype.charCodeAt
  let inspections = 0
  String.prototype.charCodeAt = function(index) { inspections++; return original.call(this, index) }
  try { p.applyComposerTextChange(prefix + 'x') } finally { String.prototype.charCodeAt = original }
  assert.equal(composerDocumentProjectedText(p.composerDocument), prefix + 'x')
  p.applyComposerTextChange(prefix + 'x' + 'z'.repeat(4000))
  assert.equal(p.composerDocument.nodes.at(-1).type, 'pasted-text')
  if (!baseline) assert.equal(inspections, 16001)
  console.log(JSON.stringify({ test: 'typing', inspections }))
})

test('editing inside a long paste changes only the edited part', () => {
  const { reconcileComposerProjectedText: edit, emptyComposerDocument, composerDocumentProjectedText: shown } = evaluate(
    clean(read('core/messages/ComposerDocument.ets')),
    '{ reconcileComposerProjectedText, emptyComposerDocument, composerDocumentProjectedText }')
  const lines = Array.from({ length: 30 }, (_, index) => `line ${index}`)
  const pasted = edit(edit(emptyComposerDocument(), 'ask: ', true), 'ask: ' + lines.join('\n'), true)
  assert.deepEqual(pasted.nodes.map(node => node.type), ['text', 'pasted-text'])

  const check = (from, next, types) => {
    const result = edit(from, next, true)
    assert.equal(shown(result), next)
    assert.deepEqual(result.nodes.map(node => node.type), types)
    return result
  }
  const full = shown(pasted)
  check(pasted, full.slice(0, -1), ['text', 'pasted-text'])
  check(pasted, full.replace('line 12', 'line 12!'), ['text', 'pasted-text'])
  const shorter = check(pasted, full.replace('line 3\nline 4\n', ''), ['text', 'pasted-text'])
  assert.match(shorter.nodes[1].display, /28/)
  check(pasted, full.slice(3), ['text', 'pasted-text'])
  check(pasted, 'as' + full.slice(8), ['text', 'pasted-text'])
  check(pasted, 'ask: ' + lines.slice(0, 5).join('\n'), ['text'])
  check(pasted, 'ask: ', ['text'])
})
