import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { stripTypeScriptTypes } from 'node:module'
import test from 'node:test'
import * as homeActions from '../entry/src/main/ets/core/tasks/homeActions.js'
import { applyScheduleDesktopNotificationCapability, autoRunHoldUntil, buildValidatedAutomationWriteInput, createInitialAutomationFormState,
  intervalDuration } from '../entry/src/main/ets/core/scheduler/automationPortable.js'

const read = path => readFileSync(new URL('../entry/src/main/ets/' + path + '.ets', import.meta.url), 'utf8')
const clean = source => source.replace(/^import\s[\s\S]*?from ['"][^'"\n]+['"];?\r?\n/gm, '').replace(/^export /gm, '')
const build = (paths, deps, output) => Function(...Object.keys(deps),
  stripTypeScriptTypes(paths.map(path => clean(read(path))).join('\n')) + '\nreturn ' + output)(...Object.values(deps))
const channels = { SESSION_ACTIVITY: 'activity', SESSIONS_PATCHED: 'patch', MAKER_LIST_ACTIVE: 'active' }
const { TaskStore, parseSession, inboxGroup, inboxActivity, inboxSections, InboxSignals, liveActivityKey } = build(
  ['core/tasks/ModelSpeed', 'core/tasks/ErrorAttention', 'core/tasks/TaskModels', 'core/tasks/TaskOrcaVisibility',
    'core/tasks/TaskReadState', 'core/tasks/TaskStore', 'pages/HomeTaskProjection'],
  { ...homeActions, autoRunHoldUntil, DlChannels: channels, DlInvokeOptions: class {},
    taskVisibleInTaskList: () => true, taskActivityAt: session => session.lastActivityAt || session.userSendAt || session.updatedAt },
  '{ TaskStore, parseSession, inboxGroup, inboxActivity, inboxSections, InboxSignals, liveActivityKey }')

const key = liveActivityKey('pc', 'task')
function setup(row = {}) {
  const tasks = new TaskStore()
  const session = parseSession({ id: 'task', status: 'active', updatedAt: '2026-01-01T00:00:00Z',
    userSendAt: '2026-01-01T00:00:00Z', lastActivityAt: '2026-01-01T00:00:00Z', ...row })
  tasks.sessionsByDevice.set('pc', [session])
  let rows = []
  tasks.attach({ connectionIdentity: () => 1, invoke: async () => ({ payload: { ok: true, result: { format: 'active-sessions-v2', sessions: rows } } }) })
  return {
    tasks,
    starting: () => tasks.isSessionStarting('task', 'pc'),
    activity: payload => tasks.handleSessionsPush('pc', 'activity', { sessionId: 'task', ...payload }),
    patch: value => tasks.handleSessionsPush('pc', 'patch', { sessionId: 'task', patch: value }),
    snapshot: async next => { rows = next; await tasks.refreshActiveSessions('pc') },
  }
}
const send = (result = {}, isHeld = homeActions.isInputHeldByHost) =>
  homeActions.trackSessionStart(key, 'message', async () => result, isHeld)

test('a sent message counts as starting until the host reports the turn', async t => {
  t.mock.timers.enable({ apis: ['setTimeout'] })
  for (const finish of ['running', 'needs-interaction']) {
    const app = setup()
    await send()
    assert.equal(app.starting(), true)
    app.activity({ phase: 'completed', attention: false, completionToken: 'previous' })
    assert.equal(app.starting(), true)
    app.activity({ phase: finish })
    assert.equal(app.starting(), false)
  }
  const listed = setup()
  await send()
  await listed.snapshot([{ sessionId: 'task', isTurnRunning: false }])
  assert.equal(listed.starting(), true)
  await listed.snapshot([{ sessionId: 'task', isTurnRunning: true, activityPhase: 'running' }])
  assert.equal(listed.starting(), false)

  const quick = setup()
  await send()
  quick.patch({ userSendAt: '2026-01-02T00:00:00Z' })
  assert.equal(quick.starting(), true)
  quick.patch({ lastTurnEndedAt: Date.parse('2026-01-02T00:00:09Z') })
  assert.equal(quick.starting(), false)
})

test('a failed, held, stopped, withdrawn or expired send stops counting as starting', async t => {
  t.mock.timers.enable({ apis: ['setTimeout'] })
  const app = setup()
  await assert.rejects(homeActions.trackSessionStart(key, 'message', async () => { throw new Error('[INVALID_PARAMS] no') }, () => false))
  assert.equal(app.starting(), false)
  await send({ queuePaused: true })
  assert.equal(app.starting(), false)
  await send()
  homeActions.cancelSessionStart(key, 'another message')
  assert.equal(app.starting(), true)
  homeActions.cancelSessionStart(key, 'message')
  assert.equal(app.starting(), false)
  await send()
  homeActions.cancelSessionStart(key)
  assert.equal(app.starting(), false)
  await send()
  let notices = 0
  app.tasks.onChanged(() => { notices++ })
  t.mock.timers.tick(120_000)
  assert.equal(app.starting(), false)
  assert.equal(notices, 1)
  app.activity({ phase: 'running' })
  await send()
  assert.equal(app.starting(), false)
})

test('losing the computer drops the starting mark but keeps the group until fresh facts arrive', async t => {
  t.mock.timers.enable({ apis: ['setTimeout'] })
  for (const release of ['activity', 'snapshot']) {
    const app = setup()
    const presence = online => app.tasks.handlePresence({ deviceId: 'pc', deviceName: 'PC', selfName: '', platform: 'darwin',
      online, remoteControlKnown: true, remoteControlEnabled: true })
    presence(true)
    await send()
    presence(false)
    assert.deepEqual([app.starting(), app.tasks.wasStartingBeforeOffline('task', 'pc')], [false, true])
    presence(true)
    if (release === 'activity') app.activity({ phase: 'idle' })
    else await app.snapshot([])
    assert.equal(app.tasks.wasStartingBeforeOffline('task', 'pc'), false)
  }
})

test('running snapshots preserve live details and can start a task without a push', async () => {
  const app = setup()
  const running = [{ sessionId: 'task', isTurnRunning: true, activityPhase: 'running' }]
  await app.snapshot(running)
  assert.equal(app.tasks.getLiveActivity('task', 'pc').phase, 'running')
  app.activity({ phase: 'running', compactDetail: 'Reading' })
  await app.snapshot(running)
  assert.equal(app.tasks.getLiveActivity('task', 'pc').compactDetail, 'Reading')
})

test('an automatic run moves to working and returns to its original pending position', () => {
  const now = Date.parse('2026-01-01T12:00:00Z')
  const entry = (id, hour) => ({ key: id, session: parseSession({ id, status: 'active', inboxHandledAt: null,
    lastActivityAt: '2026-01-01T' + hour + ':00:00Z', updatedAt: '2026-01-01T11:59:00Z' }) })
  const task = entry('task', '08')
  const entries = [task, entry('newer', '09'), entry('older', '07')]
  const signals = Object.assign(new InboxSignals(), { policy: 'silent', automation: { autoRuns: [{ nextFireAt: now + 86400000 }] } })
  const groups = status => {
    signals.status = status
    return inboxSections(entries, now, row => row === task ? signals : new InboxSignals())
      .slice(0, 2).map(section => section.rows.map(row => row.key))
  }
  const pending = [['newer', 'task', 'older'], []]
  assert.deepEqual(groups('time'), pending)
  assert.deepEqual(groups('running'), [['newer', 'older'], ['task']])
  assert.deepEqual(groups('done'), pending)
  assert.deepEqual(groups('waiting'), pending)
  assert.deepEqual(groups('error'), pending)
  assert.equal(inboxActivity(task.session), '2026-01-01T08:00:00Z')
  assert.equal(inboxActivity(parseSession({ createdAt: 'created', lastActivityAt: null, updatedAt: 'updated' })), 'created')
  assert.equal(inboxActivity(parseSession({ createdAt: 'created', updatedAt: 'updated' })), 'updated')
})

test('silent runs keep unhandled deliveries pending and finish handled worktree tasks', () => {
  const at = '2026-01-02T00:00:00Z'
  const group = row => inboxGroup(parseSession({ id: 'task', status: 'active', lastActivityAt: at, lastTurnInboxPolicy: 'silent',
    userSendAt: '2026-01-01T00:00:00Z', ...row }), Object.assign(new InboxSignals(), { policy: 'silent' }), Date.parse(at))
  assert.equal(group({ inboxHandledAt: null }), 'pending')
  assert.equal(group({ inboxHandledAt: at }), '')
  assert.equal(group({ inboxHandledAt: at, worktreePath: '/repo/tree' }), 'archived')
  assert.equal(group({ inboxHandledAt: at, worktreePath: '/repo/tree', pinnedAt: at }), 'archived')
})

const { automationWritePayload } = build(['core/tasks/ModelSpeed', 'core/tasks/TaskModels', 'core/scheduler/AutomationWriteStore'],
  { ...homeActions, applyScheduleDesktopNotificationCapability }, '{ automationWritePayload }')

test('switching an automation back to follow clears the saved model on the wire', async () => {
  const initialSchedule = { id: 'a', name: 'A', prompt: 'p', status: 'active', timezone: 'UTC', cronExpr: '0 9 * * *', recurring: true,
    agentKind: 'codex', model: 'gpt', providerId: 'openai', effort: 'high', workspaceKind: 'dialogue' }
  const { draft, cadence } = createInitialAutomationFormState(initialSchedule)
  Object.assign(draft, { model: '', providerId: '', effort: '', modelGroup: undefined })
  const result = buildValidatedAutomationWriteInput({ draft, cadence, cadenceTouched: false, invalidClockMessage: '', initialSchedule })
  assert.equal(result.ok, true)
  const payload = await automationWritePayload({ ...result.payload, notify: { desktop: true } },
    async () => ({ supportsScheduleDesktopNotification: false }), () => true)
  assert.equal(payload.notify.desktop, false)
  assert.deepEqual([payload.model, payload.providerId, payload.effort], [null, null, null])
})

test('intervals use the largest whole unit and every language has its text', () => {
  const units = [86_400_000, 7_200_000, 900_000, 90_000, 45_000].map(intervalDuration)
  assert.deepEqual(units, [{ unit: 'days', count: 1 }, { unit: 'hours', count: 2 }, { unit: 'minutes', count: 15 },
    { unit: 'minutes', count: 1.5 }, { unit: 'seconds', count: 45 }])
  for (const language of ['base', 'de', 'en_US', 'es', 'fr', 'id', 'ja', 'ko', 'lzh_Hans', 'lzh_Hant', 'pt_BR', 'pt_PT', 'zh_TW']) {
    const rows = JSON.parse(readFileSync(new URL('../entry/src/main/resources/' + language + '/element/string.json', import.meta.url), 'utf8')).string
    const text = name => rows.filter(row => row.name === 'v142_automation_every' + name).map(row => row.value)
    assert.match(text('').join(), /\{duration\}/, language)
    for (const unit of ['days', 'hours', 'minutes', 'seconds']) assert.match(text('_' + unit).join(), /^\{n\}/, language + unit)
  }
})

test('changing only plugin speed keeps the schedule and sends the selected tier', async () => {
  const initialSchedule = { id:'a', name:'A', prompt:'p', status:'active', timezone:'UTC', cronExpr:'7 11 * * 1,4',
    recurring:true, agentKind:'acp', model:'m', providerId:'acp-plugin:demo:demo', workspaceKind:'dialogue' }
  const {draft,cadence}=createInitialAutomationFormState(initialSchedule)
  const source=readFileSync(new URL('../entry/src/main/ets/components/AutomationFormPanel.ets', import.meta.url),'utf8')
  const handler=source.match(/onPick: \(speed: boolean \| string\): void => \{([^}]+)\}/)[1]
  const panel={form:{draft},touched:false}
  Function('speed',handler).call(panel,'ultrafast')
  assert.equal(panel.touched,false)
  const result=buildValidatedAutomationWriteInput({draft,cadence,cadenceTouched:panel.touched,invalidClockMessage:'',initialSchedule})
  assert.equal(result.ok,true)
  const payload=await automationWritePayload(result.payload,async()=>({supportsScheduleDesktopNotification:true}),()=>true)
  assert.equal(payload.fastMode,'ultrafast')
  assert.equal(payload.cronExpr,initialSchedule.cronExpr)
})
