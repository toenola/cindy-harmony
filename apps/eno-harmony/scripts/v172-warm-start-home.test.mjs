import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { stripTypeScriptTypes } from 'node:module'
import test from 'node:test'

const read = path => readFileSync(new URL('../entry/src/main/ets/' + path, import.meta.url), 'utf8')
const homeSource = read('pages/TaskListPage.ets')
const appSource = read('core/AppServices.ets')
const abilitySource = read('entryability/EntryAbility.ets')
const plain = text => text.replace(/^import [\s\S]*?;$/gm, '').replace(/^export /gm, '')
const methods = (source, names) => names.map(name => {
  const start = source.search(new RegExp('^  (private )?(async )?' + name + '\\(', 'm'))
  assert.notEqual(start, -1, name)
  return source.slice(start, source.indexOf('\n  }', start) + 4)
}).join('\n')
const between = (source, from, to) => {
  const start = source.indexOf(from)
  assert.notEqual(start, -1, from)
  return source.slice(start + from.length, source.indexOf(to, start + from.length))
}

const invitationClass = 'class AppModuleInvitation {' + between(appSource, 'export class AppModuleInvitation {', '\n}') + '\n}'
const restFrame = 'class PaneRestFrame extends FrameCallback {' + between(homeSource, 'class PaneRestFrame extends FrameCallback {', '\n}') + '\n}'
const paneActive = between(homeSource, '          paneActive: ', ',\n')
const online = between(homeSource, 'AppServices.instance.onStatus((status: string) => {', '\n    }));')
const modelSource = [
  plain(read('core/navigation/SessionDeepLink.ets')), plain(read('core/chat/ChatInviteLink.ets')),
  plain(read('core/notifications/TaskCompletionPushModels.ets')), plain(read('core/shortcuts/QuickAction.ets')),
  plain(read('core/tasks/ResidentTaskPanes.ets')), invitationClass, restFrame,
  'class TaskSplitDetailPresentation { panel = ""; accountEpoch = -1; deviceId = ""; sessionId = "" }',
  'class HomeModuleRequest { kind = ""; deviceId = ""; groupId = ""; invitation = ""; createToken = 0; presentationId = 0; cloudRoomId = "" }',
  'class UsageCardTarget { formId = ""; deviceId = "" }',
  'class Services {' + methods(appSource, ['onDeepLink', 'announceTarget', 'dropPendingTargets', 'acceptQuickAction', 'hasPendingRelayLink',
    'acceptDeepLinkUri', 'acceptModuleInvitation', 'queueGroupPush', 'consumeModuleInvitation', 'peekPendingDeepLink',
    'consumePendingDeepLink', 'hasGiftUri', 'takeGiftUri', 'acceptUsageCard', 'consumeUsageCardTarget',
    'openSharedTask', 'consumeSharedTaskOpen']) + '}',
  'class Ability {' + methods(abilitySource, ['onNewWant', 'openHomeForWant', 'homeOnScreen', 'acceptDeepLinkWant', 'acceptUsageCardWant']) + '}',
  'class Home {' + methods(homeSource, ['onPageShow', 'tryOpenPendingDeepLink', 'tryOpenUsageCard', 'openQuick', 'openUsage', 'openHomeModule',
    'openNewSession', 'openDrawerChats', 'selectGroupDetail', 'setSelectedTask', 'selectedTaskKey', 'rememberSelectedTask', 'paneSelected',
    'showSelectedTask', 'selectSession', 'questionTarget', 'setDrawer', 'listPaneShown', 'helloVisible', 'moduleDevice', 'deviceCanOpen',
    'cancelDeferredHostedGroupRestore', 'cancelBulkSelection', 'beginTarget', 'openTargetTask', 'showTargetTask', 'linkedDevice',
    'initialPresentationForPane']) +
    '\nrendersActive(pane) { return ' + paneActive + ' }\nstatusChanged(status) {' + online + '\n}}',
].join('\n')
const load = Function('AppServices', 'router', 'isIncomingShareWant', 'parseRelayJoinLink', 'bundleManager', 'formInfo', '$r', 'FrameCallback',
  'uiAnimateState', 'nextTaskReadingVisit', 'taskSplitPresentationFor', 'uiToast',
  stripTypeScriptTypes(modelSource) + '\nreturn { Services, Ability, Home, QuickActions, TaskSplitDetailPresentation }')

const homeUrl = 'pages/TaskListPage'
const relayUri = 'cindy://app/relay'
const sharedUri = 'https://share.test/task'
const rows = [{ id: 'a', status: 'active' }, { id: 'b', status: 'active' }]
const push = id => ({ parameters: { version: 1, type: 'task_completed', sessionId: id } })
const groupPush = id => ({ parameters: { deepLink: '/companions/groups/' + id + '?deviceId=pc' } })

function setup({ stack = [homeUrl], loggedIn = true, status = 'online', selected = 'a' } = {}) {
  const log = { replaced: [], pushed: [], back: 0, tasks: [], chats: [], modules: [], drafts: [], voice: 0, gifts: [], usage: [] }
  const frames = []
  let visit = 0
  const app = {}
  let services
  const router = {
    getState: () => ({ name: stack.at(-1).split('/').at(-1) }),
    getParams: () => undefined,
    getStateByUrl: url => stack.filter(page => page === url),
    back: () => { log.back++; stack.splice(stack.lastIndexOf(homeUrl) + 1) },
    replaceUrl: ({ url }) => { log.replaced.push(url); stack[stack.length - 1] = url },
    pushUrl: async ({ url, params }) => {
      log.pushed.push(url)
      if (params?.usage) log.usage.push(params.formId)
      await Promise.resolve()
      stack.push(url)
      if (url === 'pages/GiftCardPage') log.gifts.push(services.takeGiftUri())
    },
  }
  const { Services, Ability, Home, QuickActions } = load(app, router, want => want.action === 'share', uri => uri === relayUri,
    {}, { FormParam: { EDIT_FORM_KEY: 'edit', IDENTITY_KEY: 'identity' } }, key => key, class {},
    (_context, apply) => apply(), () => ++visit,
    (snapshot, epoch, device, session) => snapshot?.accountEpoch === epoch && snapshot.deviceId === device && snapshot.sessionId === session ? snapshot : undefined,
    () => {})
  QuickActions.take()
  QuickActions.consumeVoiceDraft()
  const storage = new Map()
  services = app.instance = Object.assign(new Services(), {
    deepLinkListeners: [], pendingRelayLink: '', pendingDeepLink: null, pendingModuleInvitation: null, pendingSharedOpen: null,
    pendingUsageCard: '', giftUri: '', usageCardOwner: 'owner', appInForeground: false, taskAccountTransition: { active: false },
    auth: { isLoggedIn: loggedIn, sessionEpoch: 1, cacheAccountId: 'user' },
    client: { getStatus: () => status, hasScopedPeer: () => true },
    tasks: { deviceList: [{ deviceId: 'pc', online: true, remoteControlEnabled: true }], getSessions: () => rows,
      findSessionById: id => services.tasks.getSessions('pc').find(row => row.id === id),
      getLiveActivity: id => id === 'b' ? { phase: 'needs-interaction' } : undefined, retainedDetailKey: '' },
    taskListPreferences: { rememberView() {}, rememberGroupView() {}, read: () => ({ lastGroupViewed: new Map() }) },
    usageCards: { target: id => id === '123' ? 'pc' : null },
    privateClientStorage: { get: async key => storage.get(key) ?? '' },
    providerShareLinks: { takePresentation: () => false }, acceptProviderShareUri: () => false,
    sharedInvitationKind: text => text === sharedUri ? 'shared' : '', receiveIncomingShare: async () => true,
  })
  const noop = () => {}
  const parkedBefore = []
  const home = Object.assign(new Home(), {
    pageActive: true, residentAccountEpoch: 1, residentPanes: [], residentSessionStatuses: new Map(), expandedAuxByPane: new Map(),
    selectedDeviceId: '', selectedSessionDeviceId: '', selectedSessionId: '', selectedMessageClientId: '', selectedMessageRevision: 0,
    moduleRequest: null, chatDetailRequest: null, chatDetailVisit: 0, selectedGroupKey: '', newSessionDraftOpen: false, newSessionDraftVisit: 0,
    drawerProgress: 0, routeVisit: 0, opening: { clear: noop }, draftHost: { park() { parkedBefore.push(home.newSessionDraftVisit + 1) } }, targetVisit: 0, restingPane: '', visibleTeammates: [],
    giftOpening: false, selectedEntryKeys: [], bulkMode: false, quickOpen: false, devices: services.tasks.deviceList, connectionStatus: status,
    entries: rows.map(session => ({ key: 'pc:' + session.id, deviceId: 'pc', session: { ...session, updatedAt: '2027-01-01' } })),
    updateKeyboardAvoidance: noop, scheduleErrorExpiry: noop, adoptSplitRouteSelection: noop, configureInbox: noop, persistPreferences: noop,
    syncSlowDevices: noop, prefetchPluginIcons: noop, refreshTeammates: noop, refreshProjection: noop, refreshTaskList: async () => true,
    entryVisibleInList: () => true, taskRightStatusKind: () => '', orcaQuestions: () => ({ workerTargets: new Map() }),
    getUIContext: () => ({ postFrameCallback: frame => frames.push(frame), getFocusController: () => ({ clearFocus: noop }) }),
  })
  const count = (name, record) => {
    const run = home[name].bind(home)
    home[name] = (...args) => { run(...args); record(...args) }
  }
  if (selected) { home.setSelectedTask('pc', selected, ''); home.startupPending = false }
  count('setSelectedTask', (_device, session, message) => log.tasks.push(message ? session + '#' + message : session))
  count('openDrawerChats', request => log.chats.push(request.groupId || request.invitation))
  count('openHomeModule', request => log.modules.push(request.kind + (request.invitation ? ':' + request.invitation : '')))
  count('openNewSession', device => { log.drafts.push(device); if (QuickActions.consumeVoiceDraft()) log.voice++ })
  services.onDeepLink(() => home.tryOpenPendingDeepLink())
  const panes = new Map()
  const render = () => {
    for (const pane of home.residentPanes) {
      const view = panes.get(pane.key) ?? { active: false, sheet: '', panel: '', drafts: 0 }
      const active = home.rendersActive(pane)
      if (view.active && !active) { view.sheet = ''; view.drafts++ }
      const snapshot = home.initialPresentationForPane(pane)
      if (active && snapshot && snapshot !== view.adopted) { view.adopted = snapshot; view.panel = snapshot.panel }
      view.active = active
      panes.set(pane.key, view)
    }
  }
  const settle = async () => {
    for (let round = 0; round < 6; round++) {
      await new Promise(resolve => setImmediate(resolve))
      render()
      for (const frame of frames.splice(0)) frame.onFrame(0)
    }
    render()
  }
  const show = () => { services.appInForeground = true; if (stack.at(-1) === homeUrl) home.onPageShow() }
  const ability = new Ability()
  render()
  return { parkedBefore, remounts: () => Array.from({ length: home.newSessionDraftVisit }, (_, index) => index + 1),
    ability, home, services, log, stack, storage, settle, show, QuickActions,
    pane: id => panes.get(JSON.stringify([1, 'pc', id])), setStatus: next => { status = next; home.statusChanged(next) },
    tap: async (want, foreground = false) => {
      ability.onNewWant(want)
      if (!foreground) show()
      await settle()
      if (!foreground) home.tryOpenPendingDeepLink()
      await settle()
    } }
}

const opened = log => ({ tasks: log.tasks, chats: log.chats, modules: log.modules, drafts: log.drafts, pushed: log.pushed })
const nothing = { tasks: [], chats: [], modules: [], drafts: [], pushed: [] }
const quick = (action, form) => ({ parameters: { quickAction: action, ...(form ? { quickForm: form } : {}) } })
const configured = destination => view => view.storage.set('quick-card-' + JSON.stringify(['owner', '7']), JSON.stringify({ destination, device: '', buddy: '' }))

for (const [name, want, expected, prepare] of [
  ['a finished task notification', push('b'), { tasks: ['b'] }],
  ['a session link to a message', { uri: 'cindy://session/b?deviceId=pc&message=m1' }, { tasks: ['b#m1'] }],
  ['a group notification', groupPush('g1'), { chats: ['g1'] }],
  ['a group chat invitation', { uri: 'cindy://public-group/cindy' }, { chats: ['cindy://public-group/cindy'] }],
  ['a shared task invitation', { uri: sharedUri }, { modules: ['shared:' + sharedUri] }],
  ['a gift link', { uri: 'cindy://gift/abc' }, { pushed: ['pages/GiftCardPage'] }],
  ['a usage card', { parameters: { usageCardId: '123' } }, { pushed: ['pages/SettingsPage'] }],
  ['the new task shortcut', quick('new'), { drafts: ['pc'] }],
  ['the voice shortcut', quick('voice'), { drafts: ['pc'] }],
  ['a card set to pending', quick('open', '7'), { tasks: ['b'] }, configured('pending')],
  ['a card set to desktop', quick('open', '7'), { pushed: ['pages/DesktopPage'] }, configured('desktop')],
  ['a card set to usage', quick('open', '7'), { pushed: ['pages/SettingsPage'] }, configured('usage')],
  ['a card set to automations', quick('open', '7'), { modules: ['automations'] }, configured('automations')],
]) {
  for (const foreground of [false, true]) test(name + ' opens once on the existing home ' + (foreground ? 'already in front' : 'coming back from the background'), async () => {
    const view = setup()
    prepare?.(view)
    view.home.drawerProgress = 1
    await view.tap(want, foreground)
    assert.deepEqual(view.log.replaced, [])
    assert.deepEqual(opened(view.log), { ...nothing, ...expected })
    assert.equal(view.home.drawerProgress, 0)
    assert.equal(view.log.voice, name.includes('voice') ? 1 : 0)
    if (name.includes('gift')) assert.deepEqual(view.log.gifts, ['cindy://gift/abc'])
    if (name === 'a usage card') assert.deepEqual(view.log.usage, ['123'])
  })
}

test('an accepted shared task opens once on the existing home', async () => {
  const view = setup()
  view.services.openSharedTask({ peer: 'guest', sessionId: 'shared', guest: true })
  view.show()
  await view.settle()
  assert.deepEqual(opened(view.log), { ...nothing, tasks: ['shared'] })
})

test('configuring or calling from a card shows the sheet of the tapped card', async () => {
  const view = setup()
  for (const [action, form, calling] of [['configure', '7', false], ['call', '8', true]]) {
    await view.tap(quick(action, form))
    assert.deepEqual([view.home.quickOpen, view.home.quickCall], [true, calling])
    assert.equal(view.home.quickKey, 'quick-card-' + JSON.stringify(['owner', form]))
  }
  assert.deepEqual(view.log.replaced, [])
  assert.match(homeSource, /ForEach\(\[this\.quickKey \+ this\.quickCall\]/)
})

test('a group notification that arrives before the connection is back opens as soon as it is online', async () => {
  const view = setup({ status: 'connecting' })
  await view.tap(groupPush('g1'))
  assert.deepEqual(view.log.chats, [])
  view.setStatus('online')
  await view.settle()
  view.setStatus('online')
  assert.deepEqual(view.log.chats, ['g1'])
  assert.deepEqual(view.log.replaced, [])
})

test('the last of two taps wins even when the earlier target was still waiting', async () => {
  for (const [first, second, expected, status] of [
    [push('a'), push('b'), { tasks: ['b'] }],
    [push('b'), push('a'), { tasks: ['b', 'a'] }],
    [{ uri: 'cindy://session/a?message=m1' }, { uri: 'cindy://session/a?message=m2' }, { tasks: ['a#m2'] }],
    [push('a'), { uri: 'cindy://public-group/cindy' }, { chats: ['cindy://public-group/cindy'] }],
    [groupPush('g1'), push('b'), { tasks: ['b'] }, 'connecting'],
    [push('later'), groupPush('g1'), { chats: ['g1'] }],
    [quick('open', '7'), push('a'), { tasks: ['a'] }],
    [quick('configure', '7'), push('a'), { tasks: ['a'] }],
  ]) {
    const view = setup({ status: status ?? 'online' })
    configured('pending')(view)
    view.ability.onNewWant(first)
    await view.tap(second)
    view.setStatus('online')
    view.services.tasks.getSessions = () => rows.concat([{ id: 'later', status: 'active' }])
    view.home.tryOpenPendingDeepLink()
    await view.settle()
    assert.deepEqual(opened(view.log), { ...nothing, ...expected })
    assert.deepEqual(view.log.replaced, [])
    assert.equal(view.home.quickOpen, false)
  }
})

const overlays = { quickOpen: true, cloudHistoryOpen: true, prSheetOpen: true, timeSheetOpen: true, taskSearchFilterOpen: true,
  homeOptionsOpen: true, projectFolderOpen: true, scopeMenuOpen: true, sortMenuOpen: true, bulkMoreOpen: true, bulkMode: true,
  taskMenuKey: 'pc:a', projectFolderMenuKey: 'project', selectedEntryKeys: ['pc:a'] }

test('every target closes the home panels that would cover it', async () => {
  for (const want of [push('b'), push('a'), groupPush('g1'), { uri: sharedUri }, { uri: 'cindy://gift/abc' }, { parameters: { usageCardId: '123' } },
    quick('new'), quick('open', '7')]) {
    const view = setup()
    Object.assign(view.home, overlays)
    await view.tap(want)
    for (const [key, value] of Object.entries(overlays)) {
      assert.deepEqual(view.home[key], Array.isArray(value) ? [] : typeof value === 'string' ? '' : false, key)
    }
  }
})

test('a target that cannot open yet leaves the current panels alone', async () => {
  const view = setup()
  Object.assign(view.home, overlays)
  await view.tap(push('missing'))
  for (const [key, value] of Object.entries(overlays)) assert.deepEqual(view.home[key], value, key)
  assert.deepEqual(opened(view.log), nothing)
})

test('the task already on screen closes its own sheet and side panel, keeps its draft and opens once', async () => {
  const view = setup()
  const pane = view.pane('a')
  Object.assign(pane, { sheet: 'attachments', panel: 'folder' })
  view.home.expandedAuxByPane.set(JSON.stringify([1, 'pc', 'a']), false)
  await view.tap({ uri: 'cindy://session/a?message=m1' })
  assert.deepEqual([pane.sheet, pane.panel, pane.drafts, pane.active], ['', '', 1, true])
  assert.deepEqual(view.log.tasks, ['a#m1'])
  assert.equal(view.home.selectedMessageClientId, 'm1')
})

test('a page opened over the current task first closes the sheet of that task', async () => {
  for (const want of [{ uri: 'cindy://gift/abc' }, { parameters: { usageCardId: '123' } }]) {
    const view = setup()
    view.pane('a').sheet = 'attachments'
    await view.tap(want)
    assert.deepEqual([view.pane('a').sheet, view.pane('a').active], ['', true])
    assert.deepEqual(view.log.tasks, [])
  }
})

test('the current task is shown again when a module, group or new task covers it', async () => {
  for (const cover of [{ moduleRequest: { kind: 'automations' } }, { chatDetailRequest: { kind: 'chat' } }, { newSessionDraftOpen: true }]) {
    const view = setup()
    Object.assign(view.home, cover)
    await view.tap(push('a'))
    assert.deepEqual([view.home.moduleRequest, view.home.chatDetailRequest, view.home.newSessionDraftOpen], [null, null, false])
    assert.equal(view.pane('a').active, true)
    assert.deepEqual(view.log.tasks, ['a'])
  }
})

test('a new task or voice shortcut on an open draft hands its attachments to a fresh draft page', async () => {
  for (const action of ['new', 'voice']) {
    const view = setup()
    view.home.newSessionDraftOpen = true
    await view.tap(quick(action))
    assert.equal(view.home.newSessionDraftOpen, true)
    assert.deepEqual(view.parkedBefore, view.remounts())
  }
})

test('a page opened over a draft or the welcome page remounts the composer so its sheet cannot stay on top', async () => {
  for (const open of [true, false]) {
    const view = setup({ selected: '' })
    view.home.newSessionDraftOpen = open
    await view.tap({ parameters: { usageCardId: '123' } })
    assert.equal(view.home.newSessionDraftOpen, open)
    assert.deepEqual(view.remounts(), [1])
    assert.deepEqual(view.parkedBefore, [1])
  }
  assert.equal(homeSource.match(/ForEach\(\[this\.newSessionDraftVisit\], \(\) => \{\n\s+this\.draftContent\(/g).length, 2)
})

test('an invitation replaces a module that is already open with a fresh panel', async () => {
  const view = setup()
  await view.tap({ uri: sharedUri })
  const visit = view.home.moduleRequest.presentationId
  await view.tap({ uri: sharedUri })
  assert.equal(view.home.moduleRequest.presentationId > visit, true)
  assert.equal(view.home.moduleRequest.invitation, sharedUri)
  assert.match(homeSource, /ForEach\(this\.moduleRequest \? \[this\.moduleRequest\] : \[\]/)
})

test('account switching, sign-in, relay links and other pages keep their previous route', async () => {
  for (const [options, want, prepare, expected] of [
    [{}, push('b'), view => { view.services.taskAccountTransition.active = true }, { replaced: [homeUrl], back: 0 }],
    [{}, { parameters: { usageCardId: '123' } }, view => { view.services.taskAccountTransition.active = true }, { replaced: [homeUrl], back: 0 }],
    [{ loggedIn: false }, push('b'), undefined, { replaced: ['pages/LoginPage'], back: 0 }],
    [{ loggedIn: false }, quick('new'), undefined, { replaced: ['pages/LoginPage'], back: 0 }],
    [{}, { uri: relayUri }, undefined, { replaced: ['pages/SettingsPage'], back: 0 }],
    [{}, push('b'), view => { view.services.pendingRelayLink = relayUri }, { replaced: ['pages/SettingsPage'], back: 0 }],
    [{}, { parameters: { usageCardId: '123' } }, view => { view.services.pendingRelayLink = relayUri }, { replaced: [homeUrl], back: 0 }],
    [{ stack: [homeUrl, 'pages/TerminalPage'] }, push('b'), undefined, { replaced: [], back: 1 }],
    [{ stack: [homeUrl, 'pages/SettingsPage'] }, quick('new'), undefined, { replaced: [], back: 1 }],
    [{ stack: [homeUrl, 'pages/FileBrowserPage'] }, groupPush('g1'), undefined, { replaced: [], back: 1 }],
    [{ stack: ['pages/SettingsPage'] }, { parameters: { usageCardId: '123' } }, undefined, { replaced: [homeUrl], back: 0 }],
  ]) {
    const view = setup(options)
    prepare?.(view)
    view.ability.onNewWant(want)
    assert.deepEqual({ replaced: view.log.replaced, back: view.log.back }, expected)
  }
})
