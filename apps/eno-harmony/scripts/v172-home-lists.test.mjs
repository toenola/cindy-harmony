import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { stripTypeScriptTypes } from 'node:module'
import test from 'node:test'
import * as homeActions from '../entry/src/main/ets/core/tasks/homeActions.js'
import * as automation from '../entry/src/main/ets/core/scheduler/automationPortable.js'

const read = path => readFileSync(new URL('../entry/src/main/ets/' + path + '.ets', import.meta.url), 'utf8')
const clean = source => source.replace(/^import\s[\s\S]*?from ['"][^'"\n]+['"];?\r?\n/gm, '').replace(/^export /gm, '')
const build = (source, deps, output) => Function(...Object.keys(deps),
  stripTypeScriptTypes(source, { mode: 'transform' }) + '\nreturn ' + output)(...Object.values(deps))
const source = read('pages/TaskListPage')
const method = name => source.match(new RegExp('  (?:private )?' + name + '\\([\\s\\S]*?\\n  }'))[0]
const channels = { SESSIONS_LIST: 'list', MAKER_LIST_ACTIVE: 'running', SESSION_ACTIVITY: 'activity', SESSIONS_PATCHED: 'patch' }
const home = build(['core/tasks/ModelSpeed', 'core/tasks/TaskModels', 'core/tasks/TaskOrcaVisibility', 'core/tasks/TaskProjectOrderStore',
  'core/tasks/TeammateRoster', 'core/tasks/EarlierTaskPages', 'core/tasks/ErrorAttention', 'core/tasks/TaskReadState', 'core/tasks/TaskStore', 'pages/TaskListPresentation', 'pages/HomeTaskProjection',
  'core/scheduler/AutomationReadStore'].map(path => clean(read(path))).join('\n'),
{ ...homeActions, ...automation, invokeErrorCode: () => '', compareTeammateDisplay: () => 0, DlChannels: channels, DlInvokeOptions: class {},
  invokePhysicalPeerId: id => id, pendingSessionInterruptionKind: () => '' },
`{ TaskStore, AutomationReadStore, parseSession, TeammateRosterEntry, HomeLists, HomeFilterFacts, HomeRowSnapshot, HomeProjectionSnapshot, TaskListEntry,
  TaskProjectGroup, OrcaQuestionProjection, OrcaQuestionRow, projectOrcaQuestions, projectTaskListEntries, orderedPins, homeMatches, homeTeammateKey,
  homeCreatorDevice, homeFollowers, homePartnerWorkspace, homeTeammates, partnerWorkspaceContains, partnerPanelRows, partnerNeedsAction, partnerHomeTasks,
  resolvePartnerTaskStatus, groupAssistantKeys, InboxSignals, inboxSections, inboxAutoRunWakeAt, snoozeUntil, orcaLeadKey, taskActivityAt, PARTNER_PANEL_ROWS,
  taskVisibleInTaskList, taskEntriesForDeviceScope, taskListCategory, taskDisplayTitle, resolveTaskRightStatus, isTaskListSession, stableTaskKeys,
  sessionProjectDirectory, taskProjectOrderKey, reconcileTaskProjectOrder, compareTaskSessionsForList, compareTaskListLabels,
  keepList, keepSet, keepRows, keepAutomation }`)
const stateNames = new Set([...source.matchAll(/@State (?:@Watch\('\w+'\) )?(?:private )?(\w+)/g)].map(match => match[1]))

const at = minutes => new Date(Date.UTC(2027, 0, 2) - minutes * 60000).toISOString()
const row = (id, extra = {}) => ({ id, title: id, status: 'active', workingDir: '/work/app', createdAt: at(90), userSendAt: at(60),
  lastActivityAt: at(60), updatedAt: at(60), ...extra })
const partner = (id, main) => Object.assign(new home.TeammateRosterEntry(), { id, deviceId: 'pc', session: home.parseSession({ id: main }) })
const fixture = async (initial, options = {}) => {
  const counts = { folders: 0, pins: 0, visible: 0, writes: [] }
  const shared = new Map()
  let schedules = options.schedules ?? []
  let rows = initial
  const pending = new Map(), running = new Set()
  const tasks = new home.TaskStore()
  const device = { deviceId: 'pc', deviceName: 'Desk', online: true, remoteControlEnabled: true, lastSeenAt: 1 }
  tasks.devices.set('pc', device)
  tasks.client = { connectionIdentity: () => 'c', invoke: async (_, options) => ({ payload: { ok: true, result: options.channel === 'list' ? structuredClone(rows) : [] } }) }
  const interactions = { getPending: id => pending.get(id) ?? [], hasKnownPending: id => pending.has(id) }
  const app = { tasks, interactions, messages: { isSessionRunning: id => running.has(id) },
    auth: { cacheAccountId: 'me', sessionEpoch: 1, isLoggedIn: true }, client: { getStatus: () => 'online' }, appInForeground: true,
    taskAccountTransition: { active: false }, isSharedTaskPeer: () => false, isDeviceSlow: () => false, homeGroupCacheScope: '',
    taskListPreferences: { read: () => ({ lastGroupViewed: new Map() }) }, teammateDisplay: () => undefined, cloudChat: {},
    taskProjectAliases: { resolve: () => '', notificationsMuted: () => false } }
  const Page = build('class Page {' + ['sessionSignals', 'projectionSnapshot', 'refreshProjection', 'homeLists', 'deviceScopedEntries', 'scopedEntries',
    'filterVisibleEntries', 'entryVisibleInList', 'orcaQuestions', 'entryMatchesSearch', 'pinnedEntries', 'regularEntries', 'projectGroups',
    'projectGroupsFrom', 'taskFolderProjection', 'sortTaskFolders', 'dialogueEntries', 'activeListEntries', 'flatGroup', 'taskRightStatusKind',
    'currentHomeFilters', 'creator', 'homeFilterFacts', 'matchesHome', 'projectOrderGroups', 'syncSlowDevices', 'showInbox',
    'isTeammateConversation', 'resetDisplayOrder', 'configureInbox', 'updateFollowUps', 'updatePartnerTasks', 'updatePartnerClaims', 'scheduleInboxWake',
    'inboxSignals', 'inboxGroups', 'doneKeys', 'partnerTaskStatusKind', 'teammateAvatarOnlineForDevice', 'teammateKey', 'reconcileTeammateDevices',
    'reconcileGroupDirectory', 'groupHosts', 'updateTeammateProjection', 'syncEarlierTasks', 'deviceCanOpen', 'prefetchPluginIcons', 'pruneResidentPanes',
    'collapseProjectGroupsOnce', 'ensureWideSelection', 'selectedTaskKey', 'reconcileTaskSearchProjectKeys'].map(method).join('\n')
    + '\nwatchTasks() {' + source.match(/ {4}this\.unsubs\.push\(AppServices\.instance\.tasks\.onChanged[\s\S]*?\n {4}}\)\);/)[0] + '}}', {
    ...home, AppServices: { instance: app }, pendingSessionInterruptionKind: () => '', homeCloudRows: rows => rows, conversationPins: { time: () => 0 },
    hilog: { debug() {} }, AppConfig: { locale: 'en' }, isPluginEngineSession: () => false,
    AppStorage: { get: key => shared.get(key), setOrCreate: (key, value) => { shared.set(key, value); counts.writes.push(key) } },
    projectTaskListEntries: (...args) => { counts.folders++; return home.projectTaskListEntries(...args) },
    orderedPins: (...args) => { counts.pins++; return home.orderedPins(...args) },
    taskVisibleInTaskList: (...args) => { counts.visible++; return home.taskVisibleInTaskList(...args) },
  }, 'Page')
  const noop = () => {}
  const page = new Proxy(Object.assign(new Page(), { unsubs: [], devices: [], entries: [], selectedDeviceId: '', searchQuery: '', searchOpen: false, inboxMode: false,
    taskFilters: [], inboxFilters: [], now: Date.UTC(2027, 0, 2), visibleTeammates: [], partnerIdentifiedTasks: new Set(), partnerClaimedTasks: new Set(),
    groupTasks: new Set(), teammateSessionKeys: new Set(), pinOrder: [], pinnedSort: 'manual', sortMode: 'recency', displayProjectKeys: [], displayEntryKeys: [],
    displayOrderScope: '', projectBadgeRevision: 0, follows: new Set(), inboxAutomation: new Map(), hostedGroups: [], acknowledgedDone: [], taskSearchResults: [],
    slowDevices: [], connectionStatus: 'online', networkUnavailable: false, homeListCache: new home.HomeLists(), manual: undefined,
    offlineInbox: { project: (_, session) => session }, displayDeviceName: (_, name) => name, displayedProjectOrderMode: () => page.manual ? 'custom' : 'activity',
    displayedProjectOrderKeys: () => page.manual, projectOrderVisibleKeys: groups => groups.map(group => group.key), taskSearchActive: () => false,
    scheduleErrorExpiry: noop, pageActive: true, teammateRoster: [], teammateCacheRevision: -1, teammateDevicesKey: '', visibleTeammateKeys: [],
    teammateDirectoryKnown: false, rosterEligible: new Set(['pc']), groupCacheScope: '', groupOnlineDevices: [], groupOfflineDevices: [],
    groupVisibilitySignature: '', groupDirectory: { reconcile: noop }, refreshGroupMap: noop, earlierTasks: [], inboxLoaded: false, inboxWakeTimer: -1,
    partnerDone: [], partnerAlerts: [], partnerTaskGroups: new Map(), partnerTasks: new Map(), teammateCompact: false, pluginIconTargets: '[]',
    resetPluginIconOwner: noop, residentPanes: [], taskSearchProjectKeys: [], savedOpenProjectKeys: [], selectedSessionDeviceId: '', selectedSessionId: '' }), {
    set(target, name, value) {
      if (stateNames.has(name) && target[name] !== value) counts.writes.push(name)
      target[name] = value
      return true
    },
  })
  page.offlineInbox.configure = noop
  page.inboxSchedules = new home.AutomationReadStore(async (_, channel) => structuredClone(channel === 'maker:schedule:list' ? schedules : { runs: [] }),
    () => page.updateFollowUps(), true)
  for (const name of ['syncResidentAccount', 'reconcileDeviceSelection', 'syncPinOwner', 'tryOpenPendingDeepLink']) page[name] = noop
  page.inboxMode = options.inbox === true
  page.now = options.now ?? page.now
  page.watchTasks()
  const load = async next => { if (next) rows = next; assert.equal(await tasks.loadSessions('pc'), true); await new Promise(setImmediate) }
  await load()
  if (options.roster) { page.teammateRoster = options.roster; page.updateTeammateProjection(true) }
  const written = async act => { counts.writes.length = 0; await act(); await new Promise(setImmediate); return counts.writes.slice() }
  const schedule = async next => { schedules = next; await page.inboxSchedules.loadComputer('pc', true) }
  const ids = list => list.map(entry => entry.session.id)
  return { page, tasks, counts, shared, pending, running, load, ids, written, schedule, push: payload => tasks.handleSessionsPush('pc', 'activity', payload) }
}

test('one refresh computes every home list once however often it is read', async () => {
  const { page, counts } = await fixture([row('pin', { pinnedAt: at(5) }), row('work'), row('chat', { workspaceKind: 'dialogue' }), row('auto', { source: 'scheduler' })])
  page.refreshProjection()
  Object.assign(counts, { folders: 0, pins: 0, visible: 0 })
  for (let i = 0; i < 20; i++) {
    page.pinnedEntries('projects'); page.flatGroup('automations'); page.flatGroup('dialogues')
    page.taskFolderProjection('projects'); page.projectGroups(); page.activeListEntries()
  }
  assert.deepEqual([counts.folders, counts.pins, counts.visible], [1, 1, 4])
  assert.equal(page.flatGroup('dialogues'), page.flatGroup('dialogues'))
  page.inboxMode = true
  page.inboxGroups = () => [{ rows: page.entries }]
  const pins = page.pinnedEntries('projects').length
  assert.equal(page.activeListEntries().length, pins + 4)
  assert.equal(page.pinnedEntries('projects').length, pins)
})

test('reloading identical sessions keeps the page state, and every real change replaces it', async () => {
  const { page, tasks, counts, load, push, ids } = await fixture([row('a'), row('b')])
  const state = () => [page.entries, page.devices, page.displayProjectKeys, page.slowDevices]
  const changes = async act => {
    const before = page.entries
    await act()
    return page.entries !== before
  }
  const before = state()
  await load()
  await load()
  state().forEach((value, index) => assert.equal(value, before[index]))

  assert.equal(await changes(() => load([row('a', { title: 'Renamed' }), row('b')])), true)
  assert.equal(page.entries.find(entry => entry.key === 'pc:a').session.title, 'Renamed')
  assert.equal(await changes(() => push({ sessionId: 'a', phase: 'running' })), true)
  assert.equal(page.taskRightStatusKind(page.entries[0]), 'running')
  assert.equal(await changes(() => push({ sessionId: 'a', phase: 'running', compactDetail: 'Reading' })), true)
  assert.equal(await changes(() => tasks.setPendingLocalCreation('pc', 'b', true)), true)
  assert.equal(await changes(() => tasks.notify()), true)
  tasks.setPendingLocalCreation('pc', 'b', false)
  assert.equal(await changes(() => tasks.notify()), false)
  assert.equal(await changes(() => { page.now += 60000; tasks.notify() }), true)
  assert.equal(await changes(() => { page.connectionStatus = 'offline'; tasks.notify() }), true)
  assert.equal(await changes(() => tasks.devices.set('pc', { ...page.devices[0], online: false }) && tasks.notify()), true)
  assert.equal(await changes(() => load([row('b'), row('a', { title: 'Renamed', status: 'archived' })])), true)
  assert.deepEqual(ids(page.scopedEntries()), ['b'])
})

test('a partner main chat outside the task list still refreshes the page when its activity changes', async () => {
  const { page, load, push } = await fixture([row('a')])
  page.teammateRoster = [partner('eno', 'main')]
  page.updateTeammateProjection(true)
  await load()
  const before = page.entries
  await load()
  assert.equal(page.entries, before)
  push({ sessionId: 'main', phase: 'running' })
  await new Promise(setImmediate)
  assert.notEqual(page.entries, before)
})

test('pending questions, filters, search, pins, order and archive reach the shared lists', async () => {
  const origin = { sessionId: 'x' }
  const { page, pending, running, load, ids } = await fixture([row('a', { createdBySession: origin }), row('b', { workingDir: '/work/lib' }),
    row('p1', { pinnedAt: at(5), lastActivityAt: at(10) }), row('p2', { pinnedAt: at(9) })])
  const regular = () => ids(page.regularEntries()).sort()
  const pins = () => ids(page.pinnedEntries('projects'))
  assert.deepEqual([regular(), pins()], [['a', 'b'], ['p1', 'p2']])
  page.taskFilters = ['hide:created']
  assert.deepEqual(regular(), ['b'])
  pending.set('a', [{ kind: 'ask_user_question' }])
  page.refreshProjection()
  assert.deepEqual(regular(), ['a', 'b'])
  assert.equal(page.taskRightStatusKind(page.entries.find(entry => entry.key === 'pc:a')), 'waiting')
  pending.delete('a')
  page.refreshProjection()
  assert.deepEqual(regular(), ['b'])
  page.taskFilters = []
  assert.deepEqual(regular(), ['a', 'b'])
  page.searchQuery = 'p2'
  assert.deepEqual([regular(), pins()], [[], ['p2']])
  page.searchQuery = ''
  assert.deepEqual([regular(), pins()], [['a', 'b'], ['p1', 'p2']])
  page.pinOrder = ['p2', 'p1'].map(id => 'pc:' + id + '\u0000' + at(id === 'p2' ? 9 : 5))
  assert.deepEqual(pins(), ['p2', 'p1'])
  page.partnerClaimedTasks = new Set(['pc:b'])
  assert.deepEqual(regular(), ['a'])
  page.partnerClaimedTasks = new Set()
  assert.deepEqual(regular(), ['a', 'b'])
  page.selectedDeviceId = 'other'
  assert.deepEqual([regular(), pins()], [[], []])
  page.selectedDeviceId = ''
  assert.deepEqual([regular(), pins()], [['a', 'b'], ['p2', 'p1']])
  page.pinnedSort = 'activity'
  assert.deepEqual(pins(), ['p1', 'p2'])
  const folders = page.projectGroups().map(group => group.key)
  for (const order of [folders, folders.slice().reverse()]) {
    page.manual = order
    assert.deepEqual(page.projectGroups().map(group => group.key), order)
  }
  running.add('b')
  page.refreshProjection()
  assert.equal(page.taskRightStatusKind(page.entries.find(entry => entry.key === 'pc:b')), 'running')
  await load([row('a'), row('b', { status: 'archived' }), row('p1'), row('p2', { pinnedAt: at(9) })])
  assert.deepEqual([regular(), pins()], [['a', 'p1'], ['p2']])
})

const midnight = Date.UTC(2027, 0, 2)
const later = seconds => new Date(midnight + seconds * 1000).toISOString()
const timed = (target, nextFireAt) => ({ id: 'daily', name: 'Daily', status: 'active', targetSessionId: target, nextFireAt })
const section = (page, id) => page.inboxGroups().find(group => group.rows.some(entry => entry.session.id === id))?.id
const clock = t => t.mock.timers.enable({ apis: ['setTimeout', 'Date'], now: midnight })

for (const inbox of [false, true]) {
  test('reloading identical tasks writes no page state in the ' + (inbox ? 'inbox' : 'task list'), async t => {
    clock(t)
    const { page, pending, load, written, schedule } = await fixture([row('a'), row('ask', { createdBySession: { sessionId: 'x', botId: 'eno' } }), row('made', { createdBySession: { sessionId: 'main' } }),
      row('later', { snoozedUntil: later(3600), snoozedAt: at(1) }), row('auto')],
    { inbox, now: midnight, roster: [partner('eno', 'main')], schedules: [timed('auto', midnight + 3600000)] })
    pending.set('ask', [{ kind: 'ask_user_question' }])
    page.refreshProjection()
    assert.deepEqual([page.partnerAlerts.length, page.follows.has('pc:auto'), page.inboxAutomation.size], [1, inbox, Number(inbox)])
    t.mock.timers.setTime(midnight + 20000)
    assert.deepEqual(await written(() => load()), [])
    assert.deepEqual(await written(() => load()), [])
    if (inbox) assert.deepEqual(await written(() => schedule([timed('auto', midnight + 3600000)])), [])
    assert.equal(page.now, midnight)
  })
}

test('a partner task that needs an answer or wakes up changes the partner list', async () => {
  const snoozed = { createdBySession: { sessionId: 'x', botId: 'eno' }, snoozedUntil: later(30), snoozedAt: at(1) }
  const { page, pending, shared, push, ids, written } = await fixture([row('busy', { createdBySession: { sessionId: 'x', botId: 'eno' } }), row('idle', { createdBySession: { sessionId: 'x', botId: 'eno' }, lastActivityAt: at(70) }),
    row('later', snoozed)], { roster: [partner('eno', 'main')] })
  const owner = home.homeTeammateKey(page.visibleTeammates[0])
  const listed = () => ids(page.partnerTasks.get(owner))
  assert.deepEqual([listed(), page.partnerAlerts], [['busy', 'idle'], []])
  push({ sessionId: 'idle', phase: 'needs-interaction', interactionKind: 'ask_user_question' })
  pending.set('idle', [{ kind: 'ask_user_question' }])
  page.refreshProjection()
  assert.deepEqual([listed(), page.partnerAlerts], [['idle', 'busy'], [owner]])
  assert.equal(shared.get(home.PARTNER_PANEL_ROWS).find(item => item.sessionId === 'idle').status, 'waiting')
  pending.delete('idle')
  push({ sessionId: 'idle', phase: 'completed', attention: true, completionToken: 'done' })
  assert.deepEqual([page.partnerAlerts, page.partnerDone], [[], [owner]])
  assert.equal(listed().includes('later'), false)
  page.now += 60000
  assert.deepEqual(await written(() => page.updatePartnerTasks()), ['partnerTasks'])
  assert.equal(listed().includes('later'), true)
})

test('snoozed and automation tasks leave their inbox group on time without a minute tick', async t => {
  clock(t)
  const { page, load, schedule, written } = await fixture([row('later', { snoozedUntil: later(30), snoozedAt: at(1) }), row('auto'),
    row('made', { createdBySession: { sessionId: 'main' }, snoozedUntil: later(30), snoozedAt: at(1) })],
  { inbox: true, now: midnight, roster: [partner('eno', 'main')] })
  await schedule([timed('auto', midnight - 20000)])
  await load([row('later', { snoozedUntil: later(30), snoozedAt: at(1) }), row('auto', { lastActivityAt: later(-25), inboxHandledAt: at(60) }),
    row('made', { createdBySession: { sessionId: 'main' }, snoozedUntil: later(30), snoozedAt: at(1) })])
  assert.deepEqual([section(page, 'later'), section(page, 'auto'), section(page, 'made')], ['snoozed', 'working', 'snoozed'])
  t.mock.timers.tick(29000)
  assert.deepEqual([page.now, section(page, 'later')], [midnight, 'snoozed'])
  t.mock.timers.tick(1000)
  assert.deepEqual([page.now, section(page, 'later'), section(page, 'auto'), section(page, 'made')], [midnight + 30000, 'pending', 'working', undefined])
  assert.equal(page.partnerClaimedTasks.has('pc:made'), true)
  t.mock.timers.tick(10000)
  assert.deepEqual([page.now, section(page, 'auto')], [midnight + 40000, 'pending'])
  t.mock.timers.setTime(midnight + 60000)
  await load([row('late', { snoozedUntil: later(50), snoozedAt: at(1) })])
  assert.deepEqual([page.now, section(page, 'late')], [midnight + 60000, 'pending'])
})

test('changing what an automation follows updates the inbox', async t => {
  clock(t)
  const { page, schedule, written } = await fixture([row('a'), row('b')], { inbox: true, now: midnight, schedules: [timed('a', midnight + 3600000)] })
  assert.deepEqual([[...page.follows], [...page.inboxAutomation.keys()]], [['pc:a'], ['pc:a']])
  assert.deepEqual((await written(() => schedule([timed('b', midnight + 3600000)]))).sort(), ['follows', 'inboxAutomation'])
  assert.deepEqual([[...page.follows], [...page.inboxAutomation.keys()]], [['pc:b'], ['pc:b']])
  assert.deepEqual(await written(() => schedule([timed('b', midnight + 7200000)])), ['inboxAutomation'])
  assert.equal(page.inboxAutomation.get('pc:b').autoRuns[0].nextFireAt, midnight + 7200000)
  assert.deepEqual((await written(() => schedule([]))).sort(), ['follows', 'inboxAutomation'])
})

test('a worker question stays reachable when its lead turns out to be a partner main chat', async () => {
  const { page } = await fixture([row('lead', { orcaRole: 'lead' }),
    row('worker', { orcaRole: 'worker', orcaHasPendingQuestion: true, orcaRemoteLead: { leadDeviceId: 'pc', leadSessionId: 'lead' } })])
  assert.equal(page.orcaQuestions().visibleWorkers.has('pc:worker'), false)
  page.teammateRoster = [partner('eno', 'lead')]
  page.updateTeammateProjection(true)
  assert.equal(page.orcaQuestions().visibleWorkers.has('pc:worker'), true)
})
