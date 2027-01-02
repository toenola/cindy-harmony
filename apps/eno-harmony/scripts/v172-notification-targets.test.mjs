import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { stripTypeScriptTypes } from 'node:module'
import test from 'node:test'
import * as homeActions from '../entry/src/main/ets/core/tasks/homeActions.js'

const read = path => readFileSync(new URL('../entry/src/main/ets/' + path + '.ets', import.meta.url), 'utf8')
const clean = source => source.replace(/^import\s[\s\S]*?from ['"][^'"\n]+['"];?\r?\n/gm, '').replace(/^export /gm, '')
const build = (source, deps, output) => Function(...Object.keys(deps),
  stripTypeScriptTypes(source, { mode: 'transform' }) + '\nreturn ' + output)(...Object.values(deps))
const methods = (path, names) => names.map(name => {
  const found = read(path).match(new RegExp('^  (?:private )?(?:async )?' + name + '\\([\\s\\S]*?\\n  }', 'm'))
  assert.ok(found, name)
  return found[0]
}).join('\n')

const core = build(['core/device-link/InvokeError', 'core/device-link/DlProtocol', 'core/tasks/ModelSpeed', 'core/tasks/TaskModels', 'core/tasks/TaskOrcaVisibility', 'core/tasks/TaskProjectOrderStore',
  'core/tasks/TeammateRoster', 'core/tasks/EarlierTaskPages', 'core/tasks/ErrorAttention', 'core/tasks/TaskReadState', 'core/tasks/TaskStore',
  'core/tasks/ResidentTaskPanes', 'pages/TaskListPresentation', 'pages/HomeTaskProjection', 'core/navigation/SessionDeepLink',
  'core/notifications/TaskCompletionPushModels'].map(path => clean(read(path))).join('\n'),
{ ...homeActions, DlInvokeOptions: class {}, compareTeammateDisplay: () => 0, invokePhysicalPeerId: id => id, pendingSessionInterruptionKind: () => '',
  hilog: { info() {}, debug() {} } },
`{ TaskStore, TeammateRoster, DlError, parseSession, TaskListEntry, homeTeammateKey, homeTeammateTask, invokeErrorCode, partnerWorkspaceContains, rememberResidentTaskPane,
  residentTaskPaneKey, parseSessionDeepLink, taskCompletedPushDataFromWant, taskSessionDeepLink }`)

const notification = (session, query = '', device = 'pc') => ({ deepLink: '/sessions/' + session + '?deviceId=' + device + query })
const teammate = (session, bot = 'eno') => notification(session, '&resourceCollectionId=teammates&resourceId=' + bot + '&resourceKind=bot')
const topic = (session, root = 'main', message = 'root-message') => notification(session, '&resourceCollectionId=teammates&resourceId=eno&resourceKind=bot'
  + '&resourceThreadRootSessionId=' + root + '&resourceThreadRootClientId=' + message)
const settle = async () => { for (let round = 0; round < 12; round++) await new Promise(setImmediate) }
const computer = (deviceId, online = true) => ({ deviceId, name: deviceId, platform: 'darwin', online, remoteControlKnown: true, remoteControlEnabled: true, lastSeenAt: 1 })

async function setup({ directory = [computer('pc')], known = directory, listed = ['current', 'other'], status = 'online', main = 'main' } = {}) {
  const log = { opened: [], toasts: [], calls: [], refreshes: 0 }
  const host = { sessions: new Map(), main, topics: [{ id: 'topic', role: 'thread', status: 'active',
    threadRoot: { rootSessionId: 'main', rootClientId: 'root-message' } }], online: status === 'online' }
  const record = (id, extra = {}) => host.sessions.set(id, { id, title: 'Title ' + id, status: 'active', source: 'desktop', updatedAt: '2027-01-01T00:00:00Z', ...extra })
  for (const id of ['current', 'other', 'older', 'worker']) record(id)
  for (const id of ['main', 'new-main', 'topic']) record(id, { source: 'bot', ...(id === 'topic' ? { companionRole: 'thread' } : {}) })
  const client = {
    getStatus: () => host.online ? 'online' : 'connecting', hasScopedPeer: () => false, connectionIdentity: () => 'link',
    invoke: async (device, { channel, args }) => {
      log.calls.push(channel)
      if (!host.online) throw new core.DlError('OFFLINE', 'offline')
      await new Promise(setImmediate)
      const reply = result => ({ payload: { ok: true, result } })
      if (channel === 'local-db:sessions:get') {
        if (!host.sessions.has(args[0])) throw new Error('[NOT_FOUND] Session 不存在')
        return reply(structuredClone(host.sessions.get(args[0])))
      }
      if (channel === 'local-db:bots:get') return reply({ dmThreadsSupported: true, canonicalSessionId: host.main, sessions: host.topics })
      const ref = { collectionId: 'teammates', kind: 'bot', id: 'eno' }
      if (channel === 'maker:remote-resources:get') return reply({ ref, blocks: [] })
      if (channel === 'maker:remote-resources:list') return reply({ items: [{ ref, display: { title: 'Eno', lastReplyAt: 20, lastReadAt: 10, avatar: { kind: 'emoji', value: '🦊' } },
        links: [{ rel: 'conversation', target: { kind: 'session', sessionId: host.main } }] }] })
      return reply({})
    },
  }
  const tasks = new core.TaskStore()
  tasks.client = client
  const roster = new core.TeammateRoster(client, async () => {})
  const app = { tasks, client, teammateRoster: roster, usageCardOwner: 'me', appInForeground: true, taskAccountTransition: { active: false },
    auth: { sessionEpoch: 1, cacheAccountId: 'me', isLoggedIn: true }, messages: { historySyncedForRead: () => false }, deepLinkListeners: [], pendingDeepLink: null,
    taskListPreferences: { rememberView() {}, read: () => ({ lastViewed: new Map() }) }, teammateDisplay: () => undefined,
    providerShareLinks: { takePresentation: () => false }, hasPendingRelayLink: () => false, hasGiftUri: () => false,
    consumeSharedTaskOpen: () => null, consumeModuleInvitation: () => null, acceptProviderShareUri: () => false, acceptModuleInvitation: () => false, consumeUsageCardTarget: () => null }
  const Services = build('class Services {' + methods('core/AppServices', ['acceptDeepLinkUri', 'announceTarget', 'dropPendingTargets', 'peekPendingDeepLink', 'consumePendingDeepLink', 'onDeepLink']) + '}',
    { parseSessionDeepLink: core.parseSessionDeepLink, parseRelayJoinLink: () => null, externalChatInvite: () => false, QuickActions: { take() {} } }, 'Services')
  Object.setPrototypeOf(app, Services.prototype)
  let revision = 0
  const Home = build('class Home {' + methods('pages/TaskListPage', ['tryOpenPendingDeepLink', 'linkedDevice', 'followLinkedTeammate', 'bindLinkedTopic', 'tryOpenUsageCard', 'beginTarget',
    'openTargetTask', 'showTargetTask', 'setSelectedTask', 'selectedTaskKey', 'rememberSelectedTask', 'paneSelected', 'entrySelected', 'entryForKey', 'selectSession',
    'showSelectedTask', 'openSession', 'openTeammate', 'ensureWideSelection', 'scheduleTeammateRead', 'drainTeammateReads', 'readTeammates', 'teammateDeviceOnline',
    'openNewSession', 'openHomeModule', 'openDrawerChats', 'cancelDeferredHostedGroupRestore', 'helloVisible']) + '}', {
    ...core, AppServices: { instance: app }, QuickActions: { take: () => undefined }, nextTaskReadingVisit: () => ++revision, hilog: { info() {} },
    HomeModuleRequest: class {}, PaneRestFrame: class { constructor(run) { this.run = run } }, setTimeout: run => { setImmediate(run); return 1 }, uiAnimateState: (_context, apply) => apply(),
    uiToast: (_context, text) => log.toasts.push(text), $r: name => name,
  }, 'Home')
  const noop = () => {}
  const home = Object.assign(new Home(), {
    pageActive: true, connectionStatus: status, residentAccountEpoch: 1, residentPanes: [], residentSessionStatuses: new Map(), expandedAuxByPane: new Map(), residentBackHandlers: new Map(),
    selectedDeviceId: '', selectedSessionDeviceId: '', selectedSessionId: '', selectedMessageClientId: '', selectedMessageRevision: 0, moduleRequest: null, chatDetailRequest: null,
    selectedGroupKey: '', newSessionDraftOpen: false, newSessionDraftVisit: 0, draftHost: {}, targetVisit: 0, restingPane: '', bulkMode: false, entries: [], chatDetailVisit: 0,
    routeSelectionKey: '', linkSelectionKey: '', modeSelectionKey: '', searchSelectionKey: '', partnerTaskGroups: new Map(), teammateSessionKeys: new Set(), visibleTeammates: [], visibleTeammateByKey: new Map(),
    rosterTimers: new Map(), rosterQueue: new Set(), rosterReadInFlight: new Map(), pageLifecycleGeneration: 1, cancelBulkSelection: noop, setDrawer: noop, updateKeyboardAvoidance: noop,
    persistPreferences: noop, openPendingTeammate: () => false, acknowledgeDone: noop, questionTarget: entry => entry, listPaneShown: () => false, v12String: key => key,
    teammateKey: core.homeTeammateKey, getUIContext: () => ({ postFrameCallback: frame => setImmediate(() => frame.run()) }),
    mergeTeammateRoster: (_device, rows) => {
      home.visibleTeammates = rows
      home.visibleTeammateByKey = new Map(rows.map(row => [core.homeTeammateKey(row), row]))
      home.teammateSessionKeys = new Set(rows.map(row => row.deviceId + ':' + row.session.id))
    },
    refreshTaskList: async () => { log.refreshes++; tasks.mergeServerDevices(directory, true); return true },
  })
  const refresh = () => {
    home.entries = tasks.deviceList.flatMap(({ deviceId }) => tasks.getSessions(deviceId)
      .map(session => Object.assign(new core.TaskListEntry(), { key: deviceId + ':' + session.id, deviceId, session })))
    home.ensureWideSelection()
    home.tryOpenPendingDeepLink()
  }
  const select = home.setSelectedTask
  home.setSelectedTask = function (device, session, message, ...rest) {
    select.call(this, device, session, message, ...rest)
    log.opened.push(session ? device + ':' + session + (message ? '#' + message : '') : '')
  }
  tasks.mergeServerDevices(known, true)
  for (const id of listed) tasks.upsertSession('pc', core.parseSession(host.sessions.get(id)))
  refresh()
  home.setSelectedTask('pc', 'current', '')
  log.opened.length = 0
  tasks.onChanged(refresh)
  app.onDeepLink(() => home.tryOpenPendingDeepLink())
  const receive = parameters => app.acceptDeepLinkUri(core.taskSessionDeepLink(core.taskCompletedPushDataFromWant({ parameters })))
  return { app, home, host, log, tasks, roster, record, refresh, receive,
    tap: async parameters => { receive(parameters); await settle() },
    loadDetail: async id => { const session = await tasks.loadSession('pc', id); await settle(); return session },
    online: async () => { host.online = true; home.connectionStatus = 'online'; home.scheduleTeammateRead('pc'); home.tryOpenPendingDeepLink(); await settle() } }
}

const landed = (view, key, message = '') => {
  assert.equal(view.home.selectedTaskKey(), key)
  assert.equal(view.home.selectedMessageClientId, message)
  assert.equal(view.app.peekPendingDeepLink(), null)
}

for (const [name, want, key, message = ''] of [
  ['a listed task', notification('other'), 'pc:other'],
  ['a listed task at a message', notification('other', '&message=m1'), 'pc:other', 'm1'],
  ['a task outside the loaded list', notification('older'), 'pc:older'],
  ['an unlisted task at a message', notification('older', '&message=m1'), 'pc:older', 'm1'],
  ['a collaboration worker', notification('worker'), 'pc:worker'],
  ['a teammate main chat', teammate('main'), 'pc:main'],
  ['a teammate topic', topic('topic'), 'pc:topic'],
]) test(name + ' opens once from its notification and stays open through later refreshes', async () => {
  const view = await setup()
  await view.tap(want)
  landed(view, key, message)
  await view.loadDetail(want.deepLink.match(/sessions\/([^?]+)/)[1])
  view.refresh()
  landed(view, key, message)
  assert.deepEqual(view.log.opened, [key + (message ? '#' + message : '')])
  assert.deepEqual(view.log.toasts, [])
})

test('a teammate chat opened from a notification has the name and avatar from the teammate list', async () => {
  const view = await setup()
  await view.tap(teammate('main'))
  const row = view.roster.findConversation('pc', 'main')
  assert.deepEqual([row.name, row.avatarValue], ['Eno', '🦊'])
  view.home.setSelectedTask('pc', 'current', '')
  await view.tap(teammate('main'))
  assert.equal(view.tasks.findSessionById('main', 'pc').title, 'Eno')
  assert.equal(view.roster.topic('pc', 'main'), undefined)
})

test('a notification for a replaced main chat moves on to the current one unless the user has left', async () => {
  for (const [leave, key] of [[() => {}, 'pc:new-main'], [home => home.setSelectedTask('pc', 'other', ''), 'pc:other'],
    [home => home.openNewSession('pc'), 'pc:main'], [home => home.openHomeModule({ kind: 'automations' }), 'pc:main'],
    [home => home.openDrawerChats({ kind: 'chat' }), 'pc:main']]) {
    const view = await setup({ main: 'new-main' })
    view.receive(teammate('main'))
    assert.equal(view.home.selectedTaskKey(), 'pc:main')
    leave(view.home)
    await settle()
    landed(view, key)
  }
})

test('a newer main chat is not replaced by the older one still cached in the teammate list', async () => {
  const view = await setup()
  await view.tap(teammate('main'))
  view.host.main = 'new-main'
  await view.tap(teammate('new-main'))
  landed(view, 'pc:new-main')
  assert.deepEqual(view.log.opened, ['pc:main', 'pc:new-main'])
})

test('a teammate chat opened from a notification is marked read only once its messages are shown', async () => {
  for (const synced of [true, false]) {
    const view = await setup()
    view.app.messages.historySyncedForRead = () => synced
    await view.tap(teammate('main'))
    const reads = () => view.log.calls.filter(channel => channel === 'maker:remote-resources:invoke').length
    assert.equal(reads(), synced ? 1 : 0)
    view.roster.noteVisible('pc', 'main')
    await settle()
    assert.equal(reads(), 1)
  }
})

test('a topic keeps its binding, and one that no longer matches opens as an ordinary task', async () => {
  const view = await setup()
  await view.tap(topic('topic'))
  assert.deepEqual(view.roster.topic('pc', 'topic'), { botId: 'eno', sessionId: 'topic', rootSessionId: 'main', rootClientId: 'root-message' })
  const stale = await setup()
  await stale.tap(topic('topic', 'main', 'another-message'))
  landed(stale, 'pc:topic')
  assert.equal(stale.roster.topic('pc', 'topic'), undefined)
  const offline = await setup({ status: 'connecting' })
  await offline.tap(topic('topic'))
  landed(offline, 'pc:topic')
  assert.equal(offline.roster.topic('pc', 'topic').rootClientId, 'root-message')
})

test('an offline computer shows its task at once and does not open it again when it returns', async () => {
  for (const want of [notification('older'), teammate('main')]) {
    const view = await setup({ directory: [computer('pc', false)], status: 'connecting' })
    await view.tap(want)
    const key = 'pc:' + want.deepLink.match(/sessions\/([^?]+)/)[1]
    landed(view, key)
    view.home.setSelectedTask('pc', 'other', '')
    view.log.opened.length = 0
    view.tasks.mergeServerDevices([computer('pc')], true)
    await view.online()
    landed(view, 'pc:other')
    assert.deepEqual(view.log.opened, [])
  }
})

test('a computer that is not known yet opens its task once as soon as the directory lists it', async () => {
  const directory = [computer('pc'), computer('laptop')]
  const view = await setup({ directory, known: [computer('pc')], status: 'connecting' })
  await view.tap(notification('remote', '', 'laptop'))
  view.refresh()
  assert.deepEqual([view.log.opened, view.log.toasts], [[], []])
  view.tasks.mergeServerDevices(directory, true)
  await view.online()
  view.refresh()
  landed(view, 'laptop:remote')
  assert.deepEqual(view.log.opened, ['laptop:remote'])
  const online = await setup({ directory, known: [computer('pc')] })
  await online.tap(notification('remote', '', 'laptop'))
  landed(online, 'laptop:remote')
  assert.equal(online.log.refreshes, 1)
})

test('a computer missing from a fresh directory is reported once and never opens later', async () => {
  const view = await setup()
  await view.tap(notification('remote', '', 'removed'))
  landed(view, 'pc:current')
  assert.deepEqual(view.log.toasts, ['app.string.v160_device_missing'])
  view.tasks.mergeServerDevices([computer('pc'), computer('removed')], true)
  await settle()
  landed(view, 'pc:current')
  assert.equal(view.log.toasts.length, 1)
})

test('a deleted task keeps its own page instead of returning to the previous task', async () => {
  for (const remove of [view => view.host.sessions.delete('older'), view => view.record('older', { status: 'deleted' })]) {
    const view = await setup()
    remove(view)
    await view.tap(notification('older'))
    assert.equal(await view.loadDetail('older'), undefined)
    view.refresh()
    landed(view, 'pc:older')
    assert.deepEqual(view.log.opened, ['pc:older'])
  }
})

test('an opened task that later joins the list closes normally when it is archived', async () => {
  const view = await setup()
  await view.tap(notification('older'))
  await view.loadDetail('older')
  landed(view, 'pc:older')
  view.tasks.upsertSession('pc', core.parseSession({ id: 'older', status: 'archived' }))
  assert.equal(view.home.selectedTaskKey(), '')
})

test('whatever the user opens while a notification is waiting wins', async () => {
  const entry = { key: 'pc:other', deviceId: 'pc', session: { id: 'other', status: 'active' } }
  for (const [name, act, key] of [
    ['task', home => home.openSession(entry), 'pc:other'],
    ['draft', home => home.openNewSession('pc'), 'pc:current'],
    ['module', home => home.openHomeModule({ kind: 'automations' }), 'pc:current'],
    ['groups', home => home.openDrawerChats({ kind: 'chat' }), 'pc:current'],
  ]) {
    const view = await setup({ status: 'connecting' })
    await view.tap(notification('remote', '', 'laptop'))
    assert.notEqual(view.app.peekPendingDeepLink(), null, name)
    act(view.home)
    view.tasks.mergeServerDevices([computer('pc'), computer('laptop')], true)
    await view.online()
    assert.equal(view.home.selectedTaskKey(), key, name)
    assert.equal(view.app.peekPendingDeepLink(), null, name)
  }
})

test('the last of two notifications wins', async () => {
  const waiting = notification('remote', '', 'laptop')
  for (const [first, second, key] of [
    [notification('older'), notification('worker'), 'pc:worker'], [teammate('main'), notification('older'), 'pc:older'],
    [notification('older'), teammate('main'), 'pc:main'], [topic('topic'), teammate('main'), 'pc:main'],
    [waiting, notification('older'), 'pc:older'], [waiting, notification('other'), 'pc:other'],
  ]) {
    const view = await setup({ status: first === waiting ? 'connecting' : 'online' })
    view.receive(first)
    await view.tap(second)
    view.tasks.mergeServerDevices([computer('pc'), computer('laptop')], true)
    await view.online()
    landed(view, key)
  }
})

test('an older notification that only names the task still opens it when a list or teammate has it', async () => {
  const view = await setup()
  await view.tap({ version: 1, type: 'task_completed', sessionId: 'other' })
  landed(view, 'pc:other')
})

test('partial teammate details in a link are ignored', () => {
  const parse = query => core.parseSessionDeepLink('cindy://session/s?deviceId=pc' + query)
  const fields = intent => [intent.botId, intent.threadRootSessionId, intent.threadRootClientId]
  const bot = '&resourceCollectionId=teammates&resourceKind=bot&resourceId=eno'
  assert.deepEqual(fields(parse(bot)), ['eno', '', ''])
  assert.deepEqual(fields(parse(bot + '&resourceThreadRootSessionId=r&resourceThreadRootClientId=c')), ['eno', 'r', 'c'])
  assert.deepEqual(fields(parse(bot + '&resourceThreadRootSessionId=r')), ['eno', '', ''])
  assert.deepEqual(fields(parse(bot + '&resourceThreadRootClientId=c')), ['eno', '', ''])
  assert.deepEqual(fields(parse('&resourceKind=bot&resourceId=eno')), ['', '', ''])
  assert.deepEqual(fields(parse('&resourceThreadRootSessionId=r&resourceThreadRootClientId=c')), ['', '', ''])
})
