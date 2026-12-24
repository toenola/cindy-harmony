import assert from 'node:assert/strict'
import { readFileSync, readdirSync, existsSync } from 'node:fs'
import { stripTypeScriptTypes } from 'node:module'
import { test } from 'node:test'

const root = new URL('../entry/src/main/ets/', import.meta.url)
const read = path => readFileSync(new URL(path, root), 'utf8')
function load(paths, scope) {
  const source = paths.map(path => read(path).replace(/^import [\s\S]*?;$/gm, '')).join('\n')
  const names = [...source.matchAll(/^export (?:function|enum|const|class) (\w+)/gm)].map(match => match[1])
  const code = stripTypeScriptTypes(source.replace(/^export /gm, ''), { mode: 'transform' })
  return Function(...Object.keys(scope), code + ';return {' + names.join(',') + '}')(...Object.values(scope))
}

const recordOrEmpty = value => value && typeof value === 'object' && !Array.isArray(value) ? value : {}
const readStr = (value, key) => typeof value?.[key] === 'string' ? value[key] : ''
const readBool = (value, key, fallback) => typeof value?.[key] === 'boolean' ? value[key] : fallback
const readObj = (value, key) => recordOrEmpty(value?.[key])
function run(source, scope, result) {
  return Function(...Object.keys(scope), stripTypeScriptTypes(source, { mode: 'transform' }) + ';return ' + result)(...Object.values(scope))
}
function methods(path, owner, names) {
  const source = read(path)
  const body = source.slice(source.indexOf('struct ' + owner + ' {'))
  return names.map(name => {
    const found = body.match(new RegExp('\\n  (?:private )?((?:async )?' + name + '\\([\\s\\S]*?\\n  \\})\\n'))
    assert.ok(found, name)
    return found[1]
  }).join('\n')
}
const { DlError } = run(read('core/device-link/DlProtocol.ets').match(/export (class DlError[\s\S]*?\n\})/)[1], {}, '{ DlError }')
const unwrapInvokeResult = run(read('core/tasks/TaskStore.ets').match(/export (function unwrapInvokeResult[\s\S]*?\n\})/)[1],
  { readStr }, 'unwrapInvokeResult')
const answer = result => ({ payload: { ok: true, result } })
const refusal = (code, message = 'refused') => ({ payload: { ok: false, error: { code, message } } })
const { usageModelName } = load(['core/usage/UsageHistory.ets'], { readStr, recordOrEmpty })
const api = load(['core/ComposerCatalog.ets', 'core/tasks/OrcaWorkerCreation.ets', 'core/tasks/OrcaCollaboration.ets',
  'core/tasks/OrcaTeam.ets', 'core/tasks/OrcaAssignment.ets', 'core/tasks/OrcaWorkerFormPresentation.ets'], {
  recordOrEmpty, readStr, readBool, readObj, DlError, DlInvokeOptions: class {},
  readNum: (value, key, fallback) => typeof value?.[key] === 'number' ? value[key] : fallback, unwrapInvokeResult })
const layout = load(['components/ComposerModelPillLayout.ets'], { UI_TOUCH_TARGET_MIN: 44 })
const { ComposerTeamPill: Pill } = layout

const row = extra => ({ id: 'w', sessionId: 's', role: 'developer', label: 'developer', status: 'idle',
  session: { workingDir: '/home/app', workspaceKind: 'project', permissionMode: 'auto' }, ...extra })
const remote = (id, deviceId, extra) => row({ id, sessionId: 'shadow-' + id,
  executionDevice: { deviceId, remoteSessionId: 'remote-' + id, deviceName: 'Studio', reachable: true, workingDir: '/srv/app' }, ...extra })
const parse = rows => api.orcaTeamMembers(api.parseOrcaWorkers(rows, 'lead-pc'))
const copy = (key, ...args) => [key.replace('v143_ui_worker_role_', '').replace('v167_team_', ''), ...args].join(' ')

test('only live members count and the Lead computer stays first even when nobody runs on it', () => {
  const members = parse([remote('a', 'studio'), remote('b', 'studio', { status: 'running' }), row({ id: 'old', status: 'archived' })])
  const groups = api.orcaTeamGroups('lead-pc', members, [{ deviceId: 'lead-pc', deviceName: 'Mac', online: true },
    { deviceId: 'studio', deviceName: '', online: false }])
  assert.deepEqual(groups.map(group => [group.name, group.online, group.isLead, group.members.map(member => member.id)]),
    [['Mac', true, true, []], ['Studio', false, false, ['a', 'b']]])
})

test('another computer is offered only when it is supported and not already in the team', () => {
  const groups = api.orcaTeamGroups('lead-pc', parse([remote('a', 'studio')]), [])
  const devices = api.parseOrcaExecutionDevices({ devices: [{ deviceId: 'studio', name: 'Studio', supported: false },
    { deviceId: 'mini', name: 'Mini', supported: true }, { deviceId: 'dated', name: 'Dated', supported: false }] })
  const others = presences => api.orcaOtherComputers(groups, devices, presences).map(device => device.deviceId)
  assert.deepEqual(others([]), ['mini'])
  assert.deepEqual(others([{ deviceId: 'mini', online: true }]), ['mini'])
  assert.deepEqual(others([{ deviceId: 'mini', online: false }]), [])
  assert.deepEqual(groups.map(group => api.orcaCanAddToGroup(group, devices)), [true, false])
})

test('two columns need both the width and a normal font size', () => {
  assert.deepEqual([[599, 1], [600, 1], [900, 1.3]].map(args => api.orcaTeamColumns(...args)), [1, 2, 1])
  assert.deepEqual(api.orcaTeamRows([1, 2, 3], 2), [[1, 2], [3]])
})

test('a Worker cannot dispatch and unreachable members keep only safe actions', () => {
  assert.ok(!api.orcaMemberActions(false).includes('dispatch'))
  const [busy] = parse([row({ status: 'running' })])
  const [away] = parse([remote('a', 'studio', { executionDevice: { deviceId: 'studio', remoteSessionId: 'r', reachable: false } })])
  const enabled = (member, online = true) => api.orcaMemberActions(true).filter(action => api.orcaMemberActionEnabled(action, member, online))
  assert.deepEqual(enabled(busy), ['update', 'dispatch', 'model', 'idle', 'archive'])
  assert.deepEqual(enabled(away), ['update', 'archive'])
  assert.deepEqual(enabled(busy, false), ['update', 'idle', 'archive'])
})

test('member names stay distinguishable the way the desktop shows them', () => {
  const members = parse([row({ id: '1' }), row({ id: '2', label: 'developer-2' }), row({ id: '3', label: 'api' }),
    row({ id: '4', role: 'writer', label: 'writer' }), row({ id: '5', role: 'writer', label: 'writer-2' })])
  assert.deepEqual(members.map(member => api.orcaMemberName(member, members, copy)),
    ['developer', 'developer 2', 'developer #api', 'writer #writer', 'writer #writer-2'])
  assert.equal(api.orcaMemberArchiveName(members[4], [members[4]], copy), 'writer #writer-2')
})

test('project text folds worktrees and names the Lead or chat folder', () => {
  const lead = { workingDir: '/tmp/chat', workspaceKind: 'dialogue' }
  const project = (session, extra = {}) => api.orcaMemberProject(parse([row({ session, ...extra })])[0], lead, undefined, copy)
  assert.equal(project({ workingDir: '/home/app/.worktrees/fix', workspaceKind: 'project' }), 'app · fix')
  assert.equal(project({ workingDir: 'C:\\code\\App', workspaceKind: 'project' }, { worktreeBranch: 'feat/x' }), 'App · feat/x')
  assert.equal(project({ workingDir: '/tmp/chat/', workspaceKind: 'dialogue' }), 'follow_lead')
  assert.equal(project({ workingDir: '/tmp/other', workspaceKind: 'dialogue' }), 'dialogue')
})

test('remote permission comes only from a session tied to this Lead', () => {
  const [member] = parse([remote('a', 'studio')])
  const session = { orcaRemoteLeadDeviceId: 'lead-pc', orcaRemoteLeadSessionId: 'lead', permissionMode: 'bypassPermissions' }
  const key = lead => api.orcaMemberPermissionKey(member, api.orcaExecutionSession(member, 'lead-pc', lead, session))
  assert.equal(key('lead'), 'v143_ui_worker_permission_full')
  assert.equal(key('another'), '')
})

const collapsed = (width, extra = {}) => layout.collapsedComposerLayout({ width, fontScale: 1, buttons: 3, fullScreen: true,
  model: true, modelText: 48, modelMax: 176, team: true, teamText: 67, teamCount: 7, ...extra })

test('the collapsed row gives up the team words, then full screen, then the model name, and the team entry last', () => {
  const modes = []
  for (let width = 800; width >= 150; width--) {
    const { team, modelLabel, fullScreen } = collapsed(width)
    const mode = [Pill[team], modelLabel >= 48, modelLabel > 0, fullScreen].join()
    if (mode !== modes.at(-1)) modes.push(mode)
  }
  assert.deepEqual(modes, ['Full,true,true,true', 'Compact,true,true,true', 'Compact,true,true,false', 'Compact,false,true,false',
    'Compact,false,false,true', 'Compact,false,false,false', 'Hidden,false,false,false'])
  assert.deepEqual({ ...collapsed(431) }, { team: Pill.Compact, modelLabel: 67, fullScreen: false })
})

test('the collapsed row never overlaps and is unchanged without a team', () => {
  for (let width = 280; width < 760; width += 4) {
    for (const buttons of [2, 3, 4, 5]) {
      const { team, modelLabel, fullScreen } = collapsed(width, { buttons })
      const pill = team === Pill.Hidden ? 0 : layout.teamPillWidth(team, 67, 7) + 4
      const used = 20 + (buttons + 1 + Number(fullScreen)) * 48 + pill + (modelLabel > 0 ? modelLabel + 13 : 0)
      if (team !== Pill.Hidden) assert.ok(used + 44 <= width, JSON.stringify([width, buttons, used]))
      const alone = collapsed(width, { buttons, team: false })
      assert.deepEqual([alone.team, alone.modelLabel, alone.fullScreen], [Pill.Hidden,
        layout.collapsedModelLabelWidth(width, 1, buttons + 1, 176), layout.collapsedFullScreenVisible(width, buttons + 2)])
    }
  }
})

test('large text keeps the model as an icon without holding back the team words', () => {
  assert.deepEqual({ ...collapsed(700, { fontScale: 1.3 }) }, { team: Pill.Full, modelLabel: 0, fullScreen: true })
  assert.equal(layout.expandedTeamPill(336, 5, 90, 72, 7), Pill.Compact)
  assert.equal(layout.expandedTeamPill(700, 5, 90, 72, 7), Pill.Full)
})

test('member models show the catalog name first, then the known family name, then the raw id', () => {
  const state = computer()
  const model = id => row({ id, sessionId: id, session: { agentKind: 'codex', providerId: 'p', model: id, effort: '' } })
  state.rows = [model('house'), model('gpt-6.2-sol'), model('gpt-6.1-terra'), model('odd_model')]
  const payload = { providers: [{ id: 'p', name: 'P', connected: true, agents: ['codex'],
    models: { codex: [{ id: 'house', name: 'House Model' }, { id: 'odd_model', name: 'odd_model' }] } }] }
  const workers = api.parseOrcaWorkers(state.rows, 'lead-pc')
  state.services.modelDisplayNames = { read: () => '' }
  const panel = openPanel(state, { modelNames: workers.map(worker =>
    api.orcaCatalogModelName(payload, worker.agentKind, worker.providerId, worker.modelId)) })
  assert.deepEqual(panel.members.map(member => panel.modelText(member)), ['House Model', 'GPT-6.2 Sol', 'GPT-6.1 Terra', 'odd_model'])
})

const lead = () => ({ id: 'lead', title: 'Lead', orcaRole: 'lead', orcaLeadSessionId: '', workspaceKind: 'project',
  workingDir: '/home/app', agentKind: 'codex' })

function computer() {
  const state = { sent: [], tasks: [], creates: [], patches: [], rows: [], replies: [], claims: new Map(), session: lead(), toasts: [],
    asked: [], agree: true, remembered: 0,
    deviceList: [], status: [], onSend: () => {}, link: async () => {} }
  const handle = (channel, args) => {
    if (channel === 'maker:get-capabilities') return answer({ supportsOrcaWorkerPermissionMode: true })
    if (channel === 'maker:plugins:get-state') return answer({ effectiveEnabled: true })
    if (channel === 'local-db:orca-workflows:list-workers-by-lead') return answer(state.rows)
    const reply = state.replies.shift() ?? 'accept'
    if (channel === 'maker:worker:dispatch-ui-assignment') {
      const key = JSON.stringify([args[1], args[3]])
      if (!state.claims.has(key)) {
        state.claims.set(key, typeof reply === 'object' ? reply : answer({ ok: true }))
        if (typeof reply !== 'object') state.tasks.push(args[2])
      }
      return reply === 'lost' ? reply : state.claims.get(key)
    }
    if (channel === 'maker:worker-roles:apply') { state.remembered++; return answer({}) }
    if (channel === 'maker:worker:create') state.creates.push(args[0].label)
    if (channel === 'maker:worker:update') state.patches.push(args[0])
    return typeof reply === 'object' || reply === 'lost' ? reply : answer({ workerSessionId: 'made' })
  }
  const client = { connectionIdentity: () => 'link', invoke: async (_device, options) => {
    options.preSend?.()
    state.sent.push(options.channel)
    state.onSend(options.channel)
    const reply = handle(options.channel, options.args)
    await state.hold?.(options.channel)
    if (reply === 'lost') throw new DlError('INVOKE_TIMEOUT', 'invoke timeout', true)
    if (reply instanceof Error) throw reply
    return reply
  } }
  state.services = { auth: { sessionEpoch: 1 }, orca: new api.OrcaCollaboration(client, () => state.link(), () => true),
    tasks: { findSessionById: id => id === state.session.id ? state.session : undefined, onChanged: () => () => {},
      getLiveActivity: () => undefined, loadSession: async () => {}, get deviceList() { return state.deviceList } },
    messages: { getMessages: () => [], hasMore: () => false }, isSharedTaskPeer: () => false,
    onStatus: listener => { state.status.push(listener); return () => {} } }
  return state
}

function component(path, owner, state, extra = {}) {
  const source = read(path)
  const start = source.indexOf('struct ' + owner + ' {') + ('struct ' + owner + ' {').length
  const body = source.slice(start, source.indexOf('\n  @Builder', start)).replace(/@\w+(?:\([^)]*\))?(?= )/g, '')
  const scope = { ...api, AppServices: { instance: state.services }, harmonyV12String: (_context, key) => key,
    safeErrorMessage: error => error.message, uiToast: (_context, text) => state.toasts.push(text), readTaskDetail: async () => ({}),
    uiConfirm: async (_context, text) => { state.asked.push(text); return state.agree },
    uiConfirmCopy: (title, message) => ({ title, message }), usageModelName, RemoteSession: class {}, UI_COLOR_MODE_STORAGE_KEY: '', ...extra }
  const view = new (run('class View {' + body + '}', scope, 'View'))()
  view.getUIContext = () => ({ getHostContext: () => ({}), getFocusController: () => ({ clearFocus: () => {} }) })
  return view
}

function openPanel(state, options = {}) {
  const panel = component('components/task/OrcaTeamSheet.ets', 'OrcaTeamSheet', state)
  Object.assign(panel, { device: 'lead-pc', session: state.session, workers: api.parseOrcaWorkers(state.rows, 'lead-pc') }, options)
  panel.aboutToAppear()
  return panel
}
const update = (panel, state) => { panel.workers = api.parseOrcaWorkers(state.rows, 'lead-pc'); panel.syncMembers() }
const settle = () => new Promise(resolve => setImmediate(resolve))
async function dispatch(panel, text) {
  panel.act('dispatch', 'w')
  panel.assignment = text
  await panel.apply('dispatch', panel.member('w'))
}

test('repeating work whose reply was lost asks first, and sends it only when the user agrees', async () => {
  const state = computer()
  state.rows = [row()]
  state.replies = ['lost']
  const first = openPanel(state)
  await dispatch(first, 'review')
  assert.equal(first.notice, 'v160_task_unknown')
  first.aboutToDisappear()
  const second = openPanel(state)
  state.agree = false
  await dispatch(second, 'review')
  assert.deepEqual([second.mode, second.assignment, state.tasks, state.asked.map(text => text.title)],
    ['dispatch', 'review', ['review'], ['v167_team_dispatch_again_title']])
  state.agree = true
  await second.apply('dispatch', second.member('w'))
  assert.equal(second.mode, 'list')
  assert.deepEqual(state.tasks, ['review', 'review'])
  await dispatch(second, 'review')
  assert.deepEqual([state.tasks.length, state.asked.length, state.claims.size], [3, 2, 3])
})

test('choosing to send again keeps the earlier unknown result until that send succeeds', async () => {
  const state = computer()
  state.rows = [row()]
  state.replies = ['lost', refusal('BUSY'), 'lost']
  const panel = openPanel(state)
  for (let i = 0; i < 4; i++) await dispatch(panel, 'review')
  assert.deepEqual([panel.mode, state.asked.length], ['list', 3])
  await dispatch(panel, 'review')
  assert.equal(state.asked.length, 3)
})

test('sending again does not settle a request that is still waiting', async () => {
  const state = computer()
  state.rows = [row()]
  state.replies = ['lost']
  let release
  const held = new Promise(resolve => { release = resolve })
  let requests = 0
  state.hold = channel => channel.endsWith('dispatch-ui-assignment') && ++requests === 1 ? held : undefined
  const waiting = dispatch(openPanel(state), 'review')
  await settle()
  await dispatch(openPanel(state), 'review')
  release()
  await waiting
  await dispatch(openPanel(state), 'review')
  assert.deepEqual([requests, state.asked.length], [3, 2])
})

test('a late reply to the first request settles only that request', async () => {
  for (const [late, asked] of [['accept', 2], [refusal('BUSY'), 2]]) {
    const state = computer()
    state.rows = [row()]
    state.replies = [late, 'lost']
    let release
    const held = new Promise(resolve => { release = resolve })
    let requests = 0
    state.hold = channel => channel.endsWith('dispatch-ui-assignment') && ++requests === 1 ? held : undefined
    const first = openPanel(state)
    const waiting = dispatch(first, 'review')
    await settle()
    first.aboutToDisappear()
    const second = openPanel(state)
    await dispatch(second, 'review')
    assert.equal(second.notice, 'v160_task_unknown')
    release()
    await waiting
    assert.equal(state.services.orca.unconfirmed.assignments.size, 1)
    state.agree = false
    await dispatch(openPanel(state), 'review')
    assert.deepEqual([state.asked.length, requests], [asked, 2])
  }
})

test('work is still unconfirmed while the first request is waiting or after its panel closed', async () => {
  const state = computer()
  state.rows = [row()]
  state.replies = ['lost']
  const first = openPanel(state)
  let waiting = false
  state.onSend = channel => {
    if (!channel.endsWith('dispatch-ui-assignment')) return
    waiting = state.services.orca.assignmentUnconfirmed('lead-pc', 'lead', 1, first.member('w'), 'review')
    first.aboutToDisappear()
  }
  await dispatch(first, 'review')
  state.onSend = () => {}
  await dispatch(openPanel(state), 'other')
  assert.deepEqual([waiting, state.asked.length], [true, 0])
  await dispatch(openPanel(state), 'review')
  assert.equal(state.asked.length, 1)
})

test('work the computer could not confirm goes out again under a new number', async () => {
  const state = computer()
  state.rows = [row()]
  state.replies = [refusal('INTERNAL', '[DELIVERY_UNKNOWN] pending')]
  const panel = openPanel(state)
  await dispatch(panel, 'test')
  assert.equal(panel.notice, 'v160_task_unknown')
  await panel.apply('dispatch', panel.member('w'))
  assert.deepEqual([panel.mode, state.tasks, state.asked.length, state.claims.size], ['list', ['test'], 1, 2])
})

test('refused, unsent and finished work leaves nothing to confirm', async () => {
  const state = computer()
  state.rows = [row()]
  state.replies = [refusal('BUSY')]
  const panel = openPanel(state)
  await dispatch(panel, 'review')
  assert.equal(panel.notice, 'v160_action_failed')
  state.link = async () => { throw new DlError('INVOKE_TIMEOUT', 'link-open timeout', true) }
  await panel.apply('dispatch', panel.member('w'))
  assert.equal(panel.notice, 'v160_action_failed')
  state.link = async () => {}
  await panel.apply('dispatch', panel.member('w'))
  assert.deepEqual([state.tasks, state.asked], [['review'], []])
  assert.equal(state.services.orca.unconfirmed.assignments.size, 0)
})

test('assignment numbers never repeat while the recent history moves', () => {
  const history = count => Array.from({ length: count }, (_, i) => ({ role: 'user', createdAt: new Date((i + 1) * 2000).toISOString() }))
  const seen = []
  for (let i = 0; i < 300; i++) {
    seen.push(api.dispatchSnapshot(history(9 + Math.floor(i / 100)), {}, true, seen.at(-1) ?? -1, 100000 + i, i * 7919))
  }
  assert.equal(new Set(seen).size, seen.length)
  assert.ok(seen.every(Number.isInteger))
  assert.ok(seen[0] > 2000 && seen[0] <= 4000 && seen[299] > 6000)
})

function taskPage(state) {
  const source = 'class Page {' + methods('pages/TaskPage.ets', 'TaskPageContent', ['session', 'teamAvailable', 'syncTeam', 'openTeam', 'closeTeam',
    'fullScreenInputChanged',
    'addTeamMember', 'settleShownCreations', 'v12String', 'workerEntry', 'submitWorker', 'workerSheetBinding']) + '}'
  const scope = { ...api, AppServices: { instance: state.services }, RelayRoute: { instance: { generation: 0 } },
    WorkerSheetBinding: class {}, TeamAddTarget: class {}, harmonyV12String: (_context, ...args) => copy(...args), uiToast: (_context, text) => state.toasts.push(text) }
  return Object.assign(new (run(source, scope, 'Page'))(), { deviceId: 'lead-pc', sessionId: 'lead', pageLifecycleGeneration: 1,
    paneActive: true, dispatchWorkers: [], workerLeadChoice: () => null, workerCreateOptions: () => [],
    getUIContext: () => ({ getHostContext: () => ({}) }) })
}
function draft(role = 'developer', task = '') {
  const value = Object.assign(new api.OrcaWorkerDraft(), { role, initialTask: task })
  Object.assign(value.model, { agent: 'codex', model: 'm' })
  return value
}
function openForm(binding, state) {
  const source = 'class Form {' + methods('components/task/WorkerCreateSheet.ets', 'WorkerCreateSheet',
    ['text', 'confirmFullAccess', 'create']) + '}'
  const form = new (run(source, { ...api, harmonyV12String: (_context, ...args) => copy(...args),
    uiToast: (_context, text) => state.toasts.push(text) }, 'Form'))()
  let created = 0
  Object.assign(form, { alive: true, isLead: true, execution: '', initialTask: '', permissionMode: 'default',
    getUIContext: () => ({ getHostContext: () => ({}) }), addedNotice: binding.addedNotice, submit: binding.submit, remember: binding.remember,
    onCreated: () => { created++ }, choice: draft().model, role: 'developer', submitReady: () => true })
  return Object.assign(form, { created: () => created })
}
function addForm(page, state) {
  page.dispatchWorkers = api.parseOrcaWorkers(state.rows, 'lead-pc')
  page.addTeamMember('', '')
  return page.workerSheetBinding(() => {}, undefined, page.teamAddTarget)
}

test('adding a member never reopens a team that ended on the computer', async () => {
  const state = computer()
  const page = taskPage(state)
  page.teamOpen = true
  const binding = addForm(page, state)
  state.onSend = channel => { if (channel === 'maker:get-capabilities') state.session = { ...lead(), orcaRole: '' } }
  await assert.rejects(binding.submit(draft()))
  await assert.rejects(binding.submit(draft()))
  assert.deepEqual(state.sent.filter(channel => /worker:create|enable-orca/.test(channel)), [])
  assert.equal(api.orcaWorkerEntry(state.session, 'codex', true).eligible, false)
  page.syncTeam()
  assert.deepEqual([page.teamOpen, page.workerCreateOpen, page.teamAddTarget, state.toasts], [false, false, undefined, ['ended']])
  await page.workerSheetBinding(() => {}).submit(draft())
  assert.equal(state.sent.at(-1), 'maker:session:enable-orca')
})

test('a member that turns out to be added stops the next submission without remembering it', async () => {
  const state = computer()
  const page = taskPage(state)
  state.replies = ['lost']
  const form = openForm(addForm(page, state), state)
  form.initialTask = 'old'
  await form.create()
  assert.equal(form.errorText, 'v160_task_unknown')
  state.rows = [row()]
  form.initialTask = 'new'
  form.role = 'tester'
  await form.create()
  assert.deepEqual([form.errorText, form.submitNotice, form.created(), state.remembered, state.creates],
    ['', 'add_earlier developer', 0, 0, ['developer']])
  assert.equal(state.services.orca.unconfirmed.creations.size, 0)
  form.role = 'developer'
  await form.create()
  await settle()
  assert.deepEqual([form.submitNotice, form.created(), state.remembered, state.creates], ['', 1, 1, ['developer', 'developer-2']])
})

test('reopening the form says the earlier member was added and then adds normally', async () => {
  const state = computer()
  const page = taskPage(state)
  state.replies = ['lost']
  await assert.rejects(addForm(page, state).submit(draft()), { message: 'v160_task_unknown' })
  assert.equal(addForm(page, state).addedNotice, '')
  state.rows = [row()]
  const reopened = addForm(page, state)
  assert.equal(reopened.addedNotice, 'add_before developer')
  assert.equal(await reopened.submit(draft()), 'made')
  assert.deepEqual(state.creates, ['developer', 'developer-2'])
  assert.equal(addForm(page, state).addedNotice, '')
})

test('a create that cannot be confirmed is retried only under its original name', async () => {
  const state = computer()
  const page = taskPage(state)
  state.replies = ['lost', refusal('WORKER_CREATION_IN_PROGRESS'), 'accept']
  await assert.rejects(addForm(page, state).submit(draft()), { message: 'v160_task_unknown' })
  await assert.rejects(addForm(page, state).submit(draft()), { message: 'v160_task_unknown' })
  await addForm(page, state).submit(draft())
  assert.deepEqual(state.creates, ['developer', 'developer', 'developer'])
  state.rows = [row()]
  state.replies = ['lost']
  state.onSend = channel => { if (channel === 'maker:worker:create') state.rows = [row(), row({ id: 'x', sessionId: 'x', label: 'developer-2' })] }
  assert.equal(await addForm(page, state).submit(draft()), 'x')
})

test('a member that appears during a retry is reported instead of counted as this submission', async () => {
  for (const [reply, notice] of [[refusal('DUPLICATE_LABEL'), 'add_earlier developer'], ['lost', 'add_unclear developer']]) {
    const state = computer()
    state.replies = ['lost', reply]
    const form = openForm(addForm(taskPage(state), state), state)
    await form.create()
    state.onSend = channel => { if (channel === 'maker:worker:create') state.rows = [row()] }
    await form.create()
    assert.deepEqual([form.submitNotice, form.created(), state.remembered], [notice, 0, 0])
    assert.equal(state.services.orca.unconfirmed.creations.size, 0)
  }
})

test('a create that never left the phone or was refused can be sent again', async () => {
  const state = computer()
  const page = taskPage(state)
  state.replies = [new DlError('NOT_CONNECTED', 'wait online timeout'), refusal('INVALID_PARAMS')]
  await assert.rejects(addForm(page, state).submit(draft()), { message: 'wait online timeout' })
  await assert.rejects(addForm(page, state).submit(draft()), /INVALID_PARAMS/)
  assert.equal(await addForm(page, state).submit(draft()), 'made')
})

test('unconfirmed results stay with their account, computer and task and survive a dropped connection', async () => {
  const state = computer()
  state.rows = [row()]
  const [worker] = parse(state.rows)
  const { orca } = state.services
  const known = (device, session, epoch) => orca.assignmentUnconfirmed(device, session, epoch, worker, 'review')
  state.replies = ['lost']
  await assert.rejects(orca.dispatch('a', 'lead', 1, worker, 'review', () => 5, () => true))
  orca.clearActivity()
  orca.clear()
  assert.deepEqual([known('a', 'lead', 1), known('b', 'lead', 1), known('a', 'other', 1)], [true, false, false])
  assert.deepEqual([known('a', 'lead', 2), known('a', 'lead', 1)], [false, false])
})

test('leaving the account or ending the team drops its unconfirmed results', async () => {
  const left = state => { const { assignments, creations, lastSnapshots } = state.services.orca.unconfirmed
    return [assignments.size, creations.size, lastSnapshots.size] }
  const pending = async () => {
    const state = computer()
    const page = taskPage(state)
    state.rows = [row()]
    state.replies = ['lost', 'lost']
    await dispatch(openPanel(state), 'review')
    await assert.rejects(addForm(page, state).submit(draft()))
    assert.deepEqual(left(state), [1, 1, 1])
    return [state, page]
  }
  const [signedOut] = await pending()
  signedOut.services.orca.forgetUnconfirmed()
  assert.deepEqual(left(signedOut), [0, 0, 0])
  const [ended] = await pending()
  await openPanel(ended).apply('end', new api.OrcaWorker())
  assert.deepEqual(left(ended), [0, 0, 0])
  const [elsewhere, page] = await pending()
  elsewhere.session = { ...lead(), orcaRole: '' }
  page.syncTeam()
  assert.deepEqual(left(elsewhere), [0, 0, 0])
  elsewhere.rows = []
  elsewhere.replies = ['lost']
  await assert.rejects(page.workerSheetBinding(() => {}).submit(draft()), { message: 'v160_task_unknown' })
  page.syncTeam()
  assert.deepEqual(left(elsewhere), [0, 1, 0])
  const app = read('core/AppServices.ets')
  assert.equal(app.match(/this\.orca\.clear\(\);\n\s+this\.orca\.forgetUnconfirmed\(\);/g).length, 2)
})

test('a create still waiting when its team ends leaves no record for the next team', async () => {
  const state = computer()
  const page = taskPage(state)
  state.replies = ['lost']
  let release
  const held = new Promise(resolve => { release = resolve })
  state.hold = channel => channel === 'maker:worker:create' ? held : undefined
  const form = openForm(addForm(page, state), state)
  const waiting = form.create()
  await settle()
  state.session = { ...lead(), orcaRole: '' }
  page.syncTeam()
  state.session = lead()
  state.rows = [row()]
  release()
  await waiting
  assert.deepEqual([form.created(), state.remembered, state.services.orca.unconfirmed.creations.size], [0, 0, 0])
  assert.equal(addForm(page, state).addedNotice, '')
})

test('editing sends only what the user changed and stops when the computer changed the same field', async () => {
  const state = computer()
  state.rows = [row({ label: 'api' })]
  const panel = openPanel(state)
  panel.act('update', 'w')
  panel.role = 'tester'
  state.rows = [row({ label: 'server' })]
  update(panel, state)
  assert.equal(panel.label, 'server')
  await panel.apply('update', panel.member('w'))
  assert.deepEqual(state.patches, [{ leadSessionId: 'lead', workerId: 'w', role: 'tester' }])
  panel.act('update', 'w')
  panel.label = 'mine'
  assert.ok(panel.formReady())
  state.rows = [row({ label: 'theirs' })]
  update(panel, state)
  assert.deepEqual([panel.label, panel.identityConflict(), panel.formReady()], ['mine', true, false])
  panel.label = 'theirs'
  assert.deepEqual([panel.identityConflict(), panel.formReady()], [false, false])
})

test('opening a member checks the shared list and never falls back to another member', () => {
  const state = computer()
  const source = 'class Detail {' + methods('pages/TaskPage.ets', 'OrcaTaskDetail', ['teamWorkerListed', 'openTeamWorker', 'openDispatchedWorker', 'selectWorker',
    'reconcileWorkerSelection', 'syncVisibleWorkerSelection', 'workerVisible', 'workerKey', 'showPendingWorkerModel']) + '}'
  const Detail = run(source, { ...api, AppServices: { instance: state.services }, uiToast: (_context, text) => state.toasts.push(text),
    TaskAuxPaneState: class { constructor(content) { this.content = content } } }, 'Detail')
  let refreshed = 0
  const detail = Object.assign(new Detail(), { role: 'lead', paneDeviceId: 'lead-pc', paneSessionId: 'lead', selected: [], pendingWorkerId: '',
    aux: { content: '' }, label: key => key, refreshWorkers: async () => { refreshed++ },
    getUIContext: () => ({ getFocusController: () => ({ clearFocus: () => {} }) }) })
  detail.setAux = next => { detail.aux = next; detail.syncVisibleWorkerSelection() }
  const members = parse([row({ id: 'a', sessionId: 'a', status: 'running' }), row({ id: 'b', sessionId: 'b' })])
  detail.workers = [members[0]]
  assert.equal(detail.openTeamWorker(members[1], false), false)
  assert.deepEqual([detail.aux.content, detail.selected, refreshed, state.toasts], ['', [], 1, ['v160_task_removed']])
  detail.workers = members
  assert.equal(detail.openTeamWorker({ ...members[1], sessionId: 'replaced' }, false), false)
  assert.equal(detail.openTeamWorker(members[1], false), true)
  assert.deepEqual([detail.aux.content, detail.selected.map(worker => worker.id)], ['workers', ['b']])
  let accept
  detail.aux = { content: 'composer' }
  detail.paneActive = true
  detail.leadContent = { prepareComposerMove: (_from, _to, apply) => { accept = apply } }
  assert.equal(detail.openTeamWorker(members[0], true), true)
  assert.deepEqual([detail.aux.content, detail.selected.map(worker => worker.id), detail.pendingModelWorker || ''], ['composer', ['b'], ''])
  accept()
  assert.deepEqual([detail.aux.content, detail.selected.map(worker => worker.id), detail.pendingModelWorker],
    ['workers', ['a'], detail.workerKey('lead-pc', 'a')])
  for (const model of [false, true]) {
    Object.assign(detail, { aux: { content: 'composer' }, workers: members, selected: [members[1]], pendingModelWorker: '' })
    state.toasts.length = 0
    const reads = refreshed
    assert.equal(detail.openTeamWorker(members[0], model), true)
    detail.workers = [members[1]]
    accept()
    assert.deepEqual([detail.aux.content, detail.selected.map(worker => worker.id), detail.pendingModelWorker, refreshed - reads, state.toasts],
      ['composer', ['b'], '', 1, ['v160_task_removed']])
  }
})

test('the panel shows the page list for a Lead and rereads its own list for a Worker after reconnecting', async () => {
  const state = computer()
  state.rows = [row()]
  let reloads = 0
  const panel = openPanel(state, { onReload: () => { reloads++ } })
  assert.equal(reloads, 1)
  state.rows = [row(), row({ id: 'n', sessionId: 'n', label: 'developer-2' })]
  update(panel, state)
  assert.deepEqual(panel.members.map(member => member.id), ['w', 'n'])
  await settle()
  assert.ok(!state.sent.includes('local-db:orca-workflows:list-workers-by-lead'))
  state.session = { ...lead(), id: 's', orcaRole: 'worker', orcaLeadSessionId: 'lead' }
  state.status = []
  const own = openPanel(state, { workers: [] })
  await settle()
  state.rows = [row({ status: 'running' })]
  state.status.forEach(listener => listener('online'))
  await settle()
  assert.deepEqual(own.members.map(member => [member.id, member.status]), [['w', 'running']])
})

test('a member on a computer that went offline cannot receive work', () => {
  const state = computer()
  state.rows = [remote('a', 'studio')]
  state.deviceList = [{ deviceId: 'studio', deviceName: 'Studio', online: true }]
  const panel = openPanel(state)
  panel.act('dispatch', 'a')
  panel.assignment = 'review'
  assert.ok(panel.formReady())
  state.deviceList = [{ deviceId: 'studio', deviceName: 'Studio', online: false }]
  assert.ok(!panel.formReady())
})

test('the team panel opened from full screen input stays there and closes with it', () => {
  const state = computer()
  const page = taskPage(state)
  page.fullScreenInput = true
  page.openTeam(true)
  page.addTeamMember('', '')
  assert.deepEqual([page.teamOpen, page.teamInEditor, page.workerCreateOpen], [true, true, true])
  page.fullScreenInput = false
  page.fullScreenInputChanged()
  assert.deepEqual([page.teamOpen, page.teamInEditor, page.workerCreateOpen], [false, false, false])
  page.openTeam()
  page.fullScreenInputChanged()
  assert.deepEqual([page.teamOpen, page.teamInEditor], [true, false])
})

test('every language carries the same team strings and placeholders', () => {
  const resources = new URL('../entry/src/main/resources/', import.meta.url)
  const table = locale => Object.fromEntries(JSON.parse(readFileSync(new URL(locale + '/element/string.json', resources), 'utf8')).string
    .filter(item => /^v167_(team|effort)_/.test(item.name))
    .map(item => [item.name, [...new Set(item.value.match(/%\d\$[sd]/g) ?? [])].sort()]))
  const base = table('base')
  const locales = readdirSync(resources).filter(name => existsSync(new URL(name + '/element/string.json', resources)))
  assert.equal(locales.length, 13)
  for (const locale of locales) assert.deepEqual(table(locale), base, locale)
  const used = ['components/task/OrcaTeamSheet.ets', 'components/task/WorkerCreateSheet.ets', 'core/tasks/OrcaTeam.ets',
    'components/ConversationComposer.ets', 'pages/TaskPage.ets'].flatMap(path => read(path).match(/v167_team_\w+/g) ?? [])
  assert.deepEqual([...new Set(used)].sort(), Object.keys(base).filter(name => name.startsWith('v167_team_')).sort())
})

test('a long model label leaves room for the chevron in both composer layouts', () => {
  const { Composer } = run('class Composer {' + methods('components/ConversationComposer.ets',
    'ConversationComposer', ['collapsedLayout', 'modelPillWidth', 'modelLabelLimit']) + '}', {
    ComposerCollapsedSpace: layout.ComposerCollapsedSpace, collapsedComposerLayout: layout.collapsedComposerLayout,
    composerModelLabelLimit: layout.composerModelLabelLimit, uiScaledMaxWidth: normal => normal,
    getSystemFontSizeScale: () => 1,
  }, '{ Composer }')
  const composer = Object.assign(new Composer(), {
    composerContentWidth: 514, toolbarReady: true, teamCount: -1,
    hasModelChip: () => true, collapsedAdjacentButtons: () => 3,
  })
  const chrome = layout.COMPOSER_MODEL_LEFT_PADDING + layout.COMPOSER_MODEL_ICON_WIDTH +
    layout.COMPOSER_MODEL_PILL_GAP * 2 + layout.COMPOSER_MODEL_CHEVRON_WIDTH + layout.COMPOSER_MODEL_SINGLE_RIGHT_PADDING
  assert.equal(composer.modelLabelLimit() + chrome, composer.modelPillWidth())
  assert.equal(composer.collapsedLayout().modelLabel + chrome, composer.modelPillWidth())
})
