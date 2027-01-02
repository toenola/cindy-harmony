import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { stripTypeScriptTypes } from 'node:module'
import test from 'node:test'
import * as homeActions from '../entry/src/main/ets/core/tasks/homeActions.js'
import { autoRunHoldUntil } from '../entry/src/main/ets/core/scheduler/automationPortable.js'

const read = path => readFileSync(new URL('../entry/src/main/ets/' + path + '.ets', import.meta.url), 'utf8')
const clean = source => source.replace(/^import\s[\s\S]*?from ['"][^'"\n]+['"];?\r?\n/gm, '').replace(/^export /gm, '')
const build = (source, deps, output) => Function(...Object.keys(deps),
  stripTypeScriptTypes(source, { mode: 'transform' }) + '\nreturn ' + output)(...Object.values(deps))
const sources = paths => paths.map(path => clean(read(path))).join('\n')
const method = (source, name) => source.match(new RegExp('  (?:private )?(?:async )?' + name + '\\([\\s\\S]*?\\n  }'))[0]
const component = (path, names, deps = {}) =>
  build('class View {' + names.map(name => method(read(path), name)).join('\n') + '}', deps, 'new View()')
const home = build(sources(['core/tasks/ModelSpeed', 'core/tasks/TaskModels', 'core/tasks/TaskOrcaVisibility',
  'core/tasks/TaskProjectOrderStore', 'core/tasks/TeammateRoster', 'pages/TaskListPresentation', 'pages/HomeTaskProjection']),
{ ...homeActions, autoRunHoldUntil, compareTeammateDisplay: () => 0 },
'{ parseSession, TaskListEntry, TeammateRosterEntry, homePartnerWorkspace, partnerWorkspaceContains, homeTeammateKey, partnerHomeTasks, partnerHomeRows, InboxSignals, homeTitleOnly, taskPreviewText, HomeLists, keepList, keepRows, keepSet }')
const { CompanionTopicReader } = build(sources(['core/tasks/ModelSpeed', 'core/tasks/TaskModels', 'core/tasks/CompanionThreads',
  'core/tasks/CompanionTopicReader']), { ...homeActions, invokeErrorCode: error => error.code ?? '' }, '{ CompanionTopicReader }')

const now = Date.UTC(2027, 0, 2)
const at = minutes => new Date(now - minutes * 60000).toISOString()
const task = (id, extra = {}, device = 'pc') => Object.assign(new home.TaskListEntry(), { key: device + ':' + id, deviceId: device,
  session: home.parseSession({ id, status: 'active', updatedAt: at(60), userSendAt: at(60), lastActivityAt: at(60), ...extra }) })
const partner = (id, main, device = 'pc') => Object.assign(new home.TeammateRosterEntry(), { id, deviceId: device,
  session: home.parseSession({ id: main }) })
const settle = async () => { for (let i = 0; i < 20; i++) await Promise.resolve() }

test('a session created from a partner main chat belongs to that partner even without a bot id', () => {
  const eno = partner('eno', 'main'), other = partner('other', 'other-main', 'laptop')
  const created = (id, origin) => task(id, { createdBySession: origin })
  const groups = home.homePartnerWorkspace([
    created('same', { sessionId: 'main' }),
    created('qualified', { sessionId: 'laptop::other-main' }),
    created('elsewhere', { sessionId: 'other-main', deviceId: 'laptop' }),
    created('group', { sessionId: 'main', groupId: 'g' }),
    created('ordinary', { sessionId: 'plain' }),
    task('unrelated'), task('main'),
  ], [eno, other])
  assert.deepEqual(groups.get(home.homeTeammateKey(eno)).map(row => row.session.id), ['same'])
  assert.deepEqual(groups.get(home.homeTeammateKey(other)).map(row => row.session.id), ['qualified', 'elsewhere'])
  assert.equal(groups.size, 2)
})

test('a main chat session leaves its original place only while the partner list shows it', () => {
  const eno = partner('eno', 'main')
  const later = { snoozedUntil: new Date(now + 60000).toISOString() }
  const origin = { createdBySession: { sessionId: 'main' } }, tagged = { createdBySession: { sessionId: 'main', botId: 'eno' } }
  const entries = [task('made', origin), task('made-later', { ...origin, ...later }), task('made-archived', { ...origin, status: 'archived' }),
    task('tagged', tagged), task('tagged-later', { ...tagged, ...later }), task('plain')]
  const page = component('pages/TaskListPage', ['updatePartnerTasks', 'updatePartnerClaims', 'homeLists', 'deviceScopedEntries',
    'taskSearchResultsForCategory'], { ...home, isTaskListSession: () => true, partnerPanelRows: () => [], partnerNeedsAction: () => false,
    AppStorage: { get() {}, setOrCreate() {} }, PARTNER_PANEL_ROWS: '', partnerWorkspaceContains: home.partnerWorkspaceContains, groupAssistantKeys: () => new Set(),
    taskEntriesForDeviceScope: rows => rows, taskSearchResultInScope: () => true, isSearchableTaskSession: () => true })
  Object.assign(page, { homeListCache: new home.HomeLists(), entries, visibleTeammates: [eno], now, teammateCompact: false,
    partnerDone: [], partnerAlerts: [], partnerIdentifiedTasks: new Set(), groupTasks: new Set(), partnerTaskGroups: new Map(), partnerTasks: new Map(),
    partnerClaimedTasks: new Set(), doneKeys: () => [], taskRightStatusKind: () => 'time',
    inboxSignals: () => new home.InboxSignals(), taskSearchOrigins: () => [], taskSearchStatusFilter: 'all', matchesHome: () => true,
    taskSearchResults: entries.map(row => ({ deviceId: row.deviceId, session: row.session })) })
  const original = () => page.deviceScopedEntries().map(row => row.session.id)
  const listed = () => [...page.partnerTasks.values()].flat().map(row => row.session.id).sort()
  const searched = () => page.taskSearchResultsForCategory('projects').map(row => row.session.id)
  page.updatePartnerTasks()
  assert.deepEqual(listed(), ['made', 'tagged'])
  assert.deepEqual(original(), ['made-later', 'made-archived', 'plain'])
  const all = ['made', 'made-later', 'made-archived', 'tagged', 'tagged-later', 'plain']
  assert.deepEqual(searched(), all)
  page.matchesHome = () => false
  assert.deepEqual(searched(), ['made', 'made-later', 'tagged', 'tagged-later'])
  page.matchesHome = () => true
  page.teammateCompact = true
  page.updatePartnerClaims()
  assert.deepEqual(original(), ['made', 'made-later', 'made-archived', 'plain'])
  page.updatePartnerTasks()
  assert.deepEqual(original(), ['made', 'made-later', 'made-archived', 'plain'])
  assert.deepEqual(searched(), all)
  page.teammateCompact = false
  page.updatePartnerClaims()
  assert.deepEqual(original(), ['made-later', 'made-archived', 'plain'])
  assert.match(read('pages/TaskListPage'), /@State @Watch\('updatePartnerClaims'\) private teammateCompact/)
  assert.match(read('pages/TaskListPage'), /@State private partnerClaimedTasks/)
})

test('partner sessions keep pending and working rows in attention order', () => {
  const status = { ask: 'waiting', broken: 'error', busy: 'running', read: 'done' }
  const rows = [task('old', { lastActivityAt: at(90) }), task('fresh', { lastActivityAt: at(5) }),
    task('read', { lastActivityAt: at(80) }), task('busy', { lastActivityAt: at(1) }), task('broken', { lastActivityAt: at(50) }),
    task('ask', { lastActivityAt: at(40) }), task('later', { snoozedUntil: new Date(now + 60000).toISOString() }),
    task('gone', { status: 'archived' }),
    task('channel', { source: 'bot', companion: { id: 'eno', role: 'channel' }, pinnedAt: at(3), lastActivityAt: at(70) }),
    task('quiet', { source: 'bot', companion: { id: 'eno', role: 'channel' } })]
  const signals = row => Object.assign(new home.InboxSignals(), { status: status[row.session.id] ?? 'time' })
  const order = time => home.partnerHomeTasks(rows, signals, time).map(row => row.session.id)
  assert.deepEqual(order(now), ['ask', 'broken', 'busy', 'read', 'fresh', 'channel', 'old'])
  assert.equal(order(now + 120000).includes('later'), true)
})

test('partners open by default, preview three sessions and put topics last', () => {
  const tasks = new Map([['a', ['1', '2', '3', '4'].map(id => task(id))]])
  const shape = (collapsed, full) => home.partnerHomeRows(['a', 'b', 'offline'], tasks, collapsed, full, ['a', 'b'])
    .map(row => row.kind === 'task' ? row.entry.session.id : row.kind + ':' + row.owner)
  assert.deepEqual(shape([], []), ['partner:a', '1', '2', '3', 'more:a', 'topics:a', 'partner:b', 'topics:b', 'partner:offline'])
  assert.deepEqual(shape([], ['a']).slice(1, 6), ['1', '2', '3', '4', 'more:a'])
  assert.deepEqual(shape(['a'], []), ['partner:a', 'partner:b', 'topics:b', 'partner:offline'])
})

function view(disk, owner) {
  const storage = { get: async (key, fallback) => disk.get(key) ?? fallback, set: async (key, value) => { disk.set(key, value) } }
  const page = component('pages/TaskListPage', ['restoreCompanionView', 'saveCompanionView', 'togglePartner', 'toggleGroups',
    'partnerExpandable'], { AppServices: { instance: { privateClientStorage: storage } },
    HOME_COMPANION_VIEW_KEY: 'home.companions.', uiAnimateState: (_context, change) => change() })
  Object.assign(page, { companionViewRevision: 0, teammatePreferenceOwner: owner, getUIContext: () => null,
    partnerTasks: new Map(), visibleTeammateByKey: new Map([['a', {}]]), threadsAvailable: () => true, topicRevision: 0,
    topicReader: { clear() {}, topics: () => undefined } })
  page.restoreCompanionView(owner)
  return page
}

test('a collapsed partner and open groups are remembered per account', async () => {
  const disk = new Map()
  const first = view(disk, 'me')
  await settle()
  assert.deepEqual([first.collapsedPartners, first.groupsOpen], [[], false])
  first.togglePartner('a')
  first.toggleGroups()
  await settle()
  const again = view(disk, 'me'), stranger = view(disk, 'someone')
  await settle()
  assert.deepEqual([again.collapsedPartners, again.groupsOpen], [['a'], true])
  assert.deepEqual([stranger.collapsedPartners, stranger.groupsOpen], [[], false])
  again.togglePartner('a')
  await settle()
  const last = view(disk, 'me')
  await settle()
  assert.deepEqual([last.collapsedPartners, last.groupsOpen], [[], true])
})

test('the expand arrow appears only when a partner has something to show', () => {
  const page = view(new Map(), 'me')
  const topics = (rows, state = 'loaded') => { page.topicReader.topics = () => ({ rows: () => rows, state }) }
  assert.equal(page.partnerExpandable('a'), false)
  page.collapsedPartners = ['a']
  assert.equal(page.partnerExpandable('a'), true)
  topics([])
  assert.equal(page.partnerExpandable('a'), false)
  topics([], 'failed')
  assert.equal(page.partnerExpandable('a'), true)
  topics([{}])
  assert.equal(page.partnerExpandable('a'), true)
  page.threadsAvailable = () => false
  assert.equal(page.partnerExpandable('a'), false)
  page.partnerTasks.set('a', [task('1')])
  assert.equal(page.partnerExpandable('a'), true)
})

const thread = (root, id, replied = 1) => ({ sessionId: id, rootSessionId: root, rootClientId: 'c', replyCount: 1, lastReplyAt: replied })
function topicHost(reply) {
  const calls = []
  let open = 0, peak = 0
  const reader = new CompanionTopicReader(async (device, channel, [arg]) => {
    const name = channel.endsWith('sessions:get') ? arg : 'list:' + arg.botId
    calls.push(name)
    peak = Math.max(peak, ++open)
    try { return await reply(name) } finally { open-- }
  }, () => {})
  const want = (key, refreshKey = '1', limit = 3) =>
    reader.want({ key, deviceId: 'pc', botId: key, rootSessionId: key + '-main', refreshKey, limit })
  return { reader, want, calls, peak: () => peak, take: () => calls.splice(0) }
}
const replies = name => name.startsWith('list:') ? [thread(name.slice(5) + '-main', name.slice(5) + '-topic')]
  : { id: name, source: 'bot', status: 'active', title: name }

test('topics are read one at a time and only again after a change', async () => {
  const host = topicHost(replies)
  host.want('a')
  host.want('b')
  await settle()
  assert.deepEqual(host.take(), ['list:a', 'a-topic', 'list:b', 'b-topic'])
  assert.equal(host.peak(), 1)
  host.reader.drop('a')
  host.want('a')
  host.want('b')
  await settle()
  assert.deepEqual(host.take(), [])
  host.want('b', '2')
  await settle()
  assert.deepEqual(host.take(), ['list:b'])
  host.reader.refresh()
  await settle()
  assert.deepEqual(host.take().sort(), ['a-topic', 'b-topic', 'list:a', 'list:b'])
  assert.equal(host.peak(), 1)
})

test('closing the drawer stops the waiting topic reads', async () => {
  const gate = Promise.withResolvers()
  const host = topicHost(async name => { if (name === 'list:a') await gate.promise; return replies(name) })
  host.want('a')
  host.want('b')
  host.reader.drop('a')
  host.reader.drop('b')
  gate.resolve()
  await settle()
  assert.deepEqual(host.take(), ['list:a'])
})

test('a failed topic read waits for a retry or the next opening', async () => {
  let broken = true
  const host = topicHost(name => { if (broken) throw new Error('offline'); return replies(name) })
  host.want('a')
  await settle()
  host.want('a')
  await settle()
  assert.deepEqual(host.take(), ['list:a'])
  assert.equal(host.reader.topics('a').state, 'failed')
  broken = false
  host.reader.retry('a')
  await settle()
  assert.deepEqual(host.take(), ['list:a', 'a-topic'])
  assert.deepEqual([host.reader.topics('a').state, host.reader.topics('a').rows().length], ['loaded', 1])
  broken = true
  host.want('a', '2')
  await settle()
  assert.deepEqual([host.reader.topics('a').state, host.reader.topics('a').rows().length], ['failed', 1])
  host.reader.drop('a')
  broken = false
  host.take()
  host.want('a', '2')
  await settle()
  assert.deepEqual(host.take(), ['list:a'])
})

test('a desktop without topic support looks like a partner without topics', async () => {
  const host = topicHost(() => { throw Object.assign(new Error('no'), { code: 'CHANNEL_NOT_ALLOWED' }) })
  host.want('a')
  await settle()
  const page = view(new Map(), 'me')
  page.topicReader = host.reader
  assert.equal(page.partnerExpandable('a'), false)
  page.collapsedPartners = ['a']
  assert.equal(page.partnerExpandable('a'), false)
  const list = component('components/companions/CompanionThreadList', ['rows', 'readState'])
  Object.assign(list, { topicKey: 'a', readRevision: 0, hasTasks: false, reader: host.reader })
  assert.deepEqual([list.rows(), list.readState()], [[], 'loaded'])
  host.reader.drop('a')
  host.want('a')
  await settle()
  assert.deepEqual(host.take(), ['list:a'])
})

test('a read that fails after the drawer closed runs again on the next opening', async () => {
  const gate = Promise.withResolvers()
  const host = topicHost(async name => { await gate.promise; return replies(name) })
  host.want('a')
  host.reader.drop('a')
  gate.reject(new Error('offline'))
  await settle()
  host.take()
  host.want('a')
  await settle()
  assert.deepEqual(host.take(), ['list:a'])
})

test('archived topics and account changes leave no rows behind', async () => {
  const gate = Promise.withResolvers()
  const host = topicHost(name => name.startsWith('list:') ? replies(name) : { id: name, source: 'bot', status: 'archived' })
  host.want('a')
  await settle()
  assert.equal(host.reader.topics('a').rows().length, 0)
  const late = topicHost(async name => { await gate.promise; return replies(name) })
  late.want('a')
  late.reader.clear()
  gate.resolve()
  await settle()
  assert.equal(late.reader.topics('a'), undefined)
})

test('the topic list asks only while the open drawer shows it and hides its error behind sessions', () => {
  const calls = []
  const list = component('components/companions/CompanionThreadList', ['request', 'rows', 'readState'],
    { CompanionTopicTarget: class {} })
  Object.assign(list, { topicKey: 'a', refreshKey: '1', shown: 3, readRevision: 0, hasTasks: false, active: false,
    reader: { want: target => calls.push(['want', target.key, target.refreshKey]), drop: key => calls.push(['drop', key]),
      topics: () => ({ state: 'failed', rows: () => [] }) } })
  list.request()
  list.active = true
  list.request()
  assert.deepEqual(calls, [['drop', 'a'], ['want', 'a', '1']])
  assert.equal(list.readState(), 'failed')
  list.hasTasks = true
  assert.equal(list.readState(), '')
  const page = read('pages/TaskListPage')
  assert.match(method(page, 'partnerTopicList'), /active: this\.drawerProgress === 1/)
  assert.doesNotMatch(read('components/companions/CompanionThreadList'), /g2_resource_empty/)
})

test('a group row previews its last message unless the current home view hides previews', () => {
  const page = component('pages/TaskListPage', ['groupPreview'], { homeTitleOnly: home.homeTitleOnly, taskPreviewText: home.taskPreviewText })
  let filters = []
  Object.assign(page, { currentHomeFilters: () => filters, showInbox: () => false, pinnedView: 'text' })
  assert.equal(page.groupPreview({ preview: 'Ada:\n Ready' }), 'Ada: Ready')
  assert.equal(page.groupPreview({}), '')
  filters = ['info:text']
  assert.equal(page.groupPreview({ preview: 'Ready' }), '')
})

test('home titles use the full width and the trailing controls share one layout', () => {
  const page = read('pages/TaskListPage')
  const row = page.slice(page.indexOf('  sessionRow(entry:'), page.indexOf('  private connected(entry'))
  for (const source of [row, method(page, 'drawerGroupRow'), read('components/companions/DrawerCompanionRow')]) {
    assert.equal(source.match(/WordBreak\.BREAK_ALL/g).length, source.match(/TextOverflow\.Ellipsis/g).length)
  }
  assert.match(method(read('components/companions/CompanionThreadList'), 'topicRow'), /WordBreak\.BREAK_ALL/)
  for (const header of ['teammateSectionHeader', 'groupSectionHeader']) assert.match(method(page, header), /this\.drawerHeaderTail\(/)
  assert.match(method(page, 'drawerGroupRow'), /bindMenu\(this\.taskMenuKey === \$\$\.row\.key\(\), this\.groupPinMenu/)
})

test('the group header stays a plain count while collapsed and each group row carries its own unread count', () => {
  const page = read('pages/TaskListPage')
  const header = method(page, 'groupSectionHeader')
  assert.doesNotMatch(header, /Badge|unread|mentioned/)
  assert.match(method(page, 'groupSection'), /if \(this\.groupsOpen\)/)
  assert.match(method(page, 'drawerGroupRow'), /HomeGroupBadge\(\{ group: \$\$\.row \}\)/)
  assert.doesNotMatch(read('components/companions/CompanionStrip'), /HomeGroupRow/)
  assert.doesNotMatch(method(page, 'teammateAddMenu'), /onCreateGroup|onJoinGroup/)
})
