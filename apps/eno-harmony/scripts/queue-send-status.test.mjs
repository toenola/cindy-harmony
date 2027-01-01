import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { stripTypeScriptTypes } from 'node:module'
import test from 'node:test'
import * as homeActions from '../entry/src/main/ets/core/tasks/homeActions.js'

const read = name => readFileSync(new URL('../entry/src/main/ets/' + name + '.ets', import.meta.url), 'utf8')
const clean = source => source.replace(/^import\s[\s\S]*?from ['"][^'"\n]+['"];?\r?\n/gm, '')
  .replace(/^export\s+\{[^\n]+\}\s+from [^\n]+\n/gm, '').replace(/^export /gm, '')
const methods = (path, names) => names.map(name => {
  const source = read(path)
  const start = source.search(new RegExp('^  (?:private )?(?:async )?' + name + '\\(', 'm'))
  assert.notEqual(start, -1, name)
  return source.slice(start, source.indexOf('\n  }', start) + 4)
}).join('\n')
const wiring = read('core/AppServices').match(/this\.messages\.onSessionRunStarted = [\s\S]*?;\n/)[0]
const app = { instance: {} }
const timers = []
const scope = {
  setTimeout: (run, delay) => timers.push(setTimeout(run, delay)) - 1, clearTimeout: id => clearTimeout(timers[id]),
  AppServices: app,
  hilog: { info() {}, warn() {} }, DOMAIN: 0, TAG: '',
  AppConfig: { locale: 'zh' },
  AppAppearance: { instance: { replyStyle: () => '' } },
  NewSessionAttachmentAccess: class {},
  ...homeActions,
  invokePhysicalPeerId: peer => peer, liveActivityKey: (...parts) => parts.join(),
  isSafeUnsentDlError: () => false, unwrapInvokeResult: envelope => envelope.payload.result,
  hasPendingModelRecovery: () => false, isAgentContextOverflow: () => false,
  agentErrorGuidance: () => '', isRemoteBusyMessage: () => false,
}
const { InputQueueStore, SerializedComposerDocument, RemoteSession, Messages, Page, wire } = Function(...Object.keys(scope),
  stripTypeScriptTypes(['core/device-link/DlProtocol', 'core/tasks/ModelSpeed', 'core/tasks/ErrorAttention',
    'core/tasks/TaskModels', 'core/messages/RemoteReadRetries', 'core/messages/PersistentInputOutbox',
    'core/messages/InputDeliveryProjection', 'core/messages/UsageLimitWait', 'core/messages/InputLanguage',
    'core/messages/ComposerDocument', 'core/messages/InputQueueStore'].map(path => clean(read(path))).join('\n')
    + '\nclass DlInvokeOptions {}\n'
    + clean(read('core/messages/MessageStore').match(/export function buildPersistedUserContent[\s\S]*?\n}/)[0])
    + '\nclass SessionGenerationStatus {}\nconst resetGenerationMetricsForNewTurn = value => value\n'
    + 'class Messages {\n' + methods('core/messages/MessageStore', ['markSessionRunning', 'handleSessionActivity']) + '\n}\n'
    + 'class Page {\n' + methods('pages/TaskPage', ['stopLocalSendReveal', 'syncLocalSendReveal', 'localSendStatusHidden',
      'refreshQueueState', 'pendingQueueStatusText', 'isCreateFailureBubble']) + '\n}\n'
    + 'function wire() {' + wiring + '}',
  { mode: 'transform' })
  + '\nreturn { InputQueueStore, SerializedComposerDocument, RemoteSession, Messages, Page, wire }')(...Object.values(scope))

const settle = async () => { for (let i = 0; i < 20; i++) await Promise.resolve() }
const remoteRow = clientId => ({ clientId, text: clientId, persistedContent: clientId, model: 'm', workingDir: '/w',
  createOpts: {}, chatMessage: { role: 'user', createdAt: '2026-12-31T00:00:00Z' } })

function setup(t) {
  t.mock.timers.enable({ apis: ['setTimeout', 'Date'], now: 1_000_000 })
  const files = new Map()
  const queue = new InputQueueStore({ mkdir() {}, list: () => [], readText: path => files.get(path),
    writeAtomic: (_temp, path, data) => files.set(path, data), unlink: path => files.delete(path) }, '/outbox')
  queue.setAccountScope('account')
  const session = Object.assign(new RemoteSession(), { id: 'session' })
  const host = { rows: [], reads: 0, sent: [], hold: undefined }
  queue.attach({
    getStatus: () => 'online', connectionIdentity: () => 'link',
    async invoke(_device, options) {
      options.preSend?.()
      if (options.channel === 'maker:input:enqueue') {
        host.sent.push(options.args[1].clientId)
        await host.hold
        return { payload: { ok: true, result: { sessionId: 'session', pendingQueue: [options.args[1]] } } }
      }
      assert.equal(options.channel, 'maker:input:get-projection')
      host.reads++
      return { payload: { ok: true, result: { sessionId: 'session', pendingQueue: host.rows } } }
    },
  })
  const messages = Object.assign(new Messages(), { runningBySession: new Map(), runStartedAtBySession: new Map(),
    generationStatusBySession: new Map(), makerTurnRunningBySession: new Map(), terminalErrorsBySession: new Map(),
    subscribed: new Map([['session', 'pc']]), acceptDeviceScopedSessionEvent: () => true, consumePendingTextDeltaNotification() {},
    bumpRunningStateRevision() {}, finishStreamingProjection() {}, notifyRunningStateChanged() {}, notify() {},
    finalizeSessionStreaming(id) { this.markSessionRunning(id, false) } })
  app.instance = { inputQueue: queue, messages, pluginEngines: { find: () => undefined } }
  const page = openPage()
  queue.activateSession('pc', 'session')
  const push = rows => queue.handleProjectionPush({ sessionId: 'session', pendingQueue: rows }, 'pc')
  const activity = phase => messages.handleSessionActivity({ sessionId: 'session', phase }, 'pc')
  t.after(() => { page.stopLocalSendReveal(); queue.clearAll() })
  return { queue, session, host, messages, page, push, activity }
}

function openPage() {
  const page = Object.assign(new Page(), { deviceId: 'pc', sessionId: 'session', paneActive: true, queueBubbles: [], restoredIds: [],
    localSendRevealTimer: -1, localSendHiddenIds: [], sendTail: { active: false }, selectedQueueClientId: '',
    newSessionCreationClientId: '', newSessionCreationStatus: '', session: () => undefined, syncCloudStall() {},
    reconcileMessageEdit() {}, composerEngineProvider: () => '', piContextReselectionError: () => false, syncSafetyRetry() {},
    v12String: name => name })
  app.instance.inputQueue.onChanged(() => page.refreshQueueState())
  page.refreshQueueState()
  return page
}

const visible = page => page.queueBubbles.filter(item => !page.localSendStatusHidden(item))
  .map(item => page.pendingQueueStatusText(item))

test('a message sent here stays without a queue status for 600 ms and then shows it only while still queued', async t => {
  const { queue, session, page, push } = setup(t)
  wire.call(app.instance)
  assert.equal(await queue.enqueueText('pc', session, 'hello', [], 'mine'), 'mine')
  push([remoteRow('mine')])
  assert.equal(page.queueBubbles[0].phase, 'queued')
  assert.deepEqual(visible(page), [])
  t.mock.timers.tick(599)
  assert.deepEqual(visible(page), [])
  t.mock.timers.tick(1)
  assert.deepEqual(visible(page), ['vh_queued'])
})

test('a message taken by the computer within 600 ms never shows a queue status', async t => {
  const { queue, session, page, push } = setup(t)
  const seen = []
  queue.onChanged(() => seen.push(...visible(page)))
  await queue.enqueueText('pc', session, 'hello', [], 'mine')
  push([remoteRow('mine')])
  t.mock.timers.tick(300)
  push([])
  t.mock.timers.tick(1000)
  assert.deepEqual([seen, visible(page), page.localSendRevealTimer], [[], [], -1])
})

test('the 600 ms start at the reservation and are not restarted by the enqueue that follows', async t => {
  const { queue, session, host, page } = setup(t)
  host.hold = new Promise(() => {})
  const document = Object.assign(new SerializedComposerDocument(), { text: 'hello' })
  queue.reserveDocument('pc', session, document, [], [], 'mine')
  t.mock.timers.tick(400)
  void queue.enqueueDocument('pc', session, document, [], [], 'mine')
  assert.deepEqual([page.queueBubbles[0].phase, visible(page)], ['sending', []])
  t.mock.timers.tick(200)
  assert.deepEqual(visible(page), ['正在发送…'])
})

test('a queued message from another device or from before this launch shows its status at once', t => {
  const { page, push } = setup(t)
  push([remoteRow('other')])
  assert.deepEqual([visible(page), page.localSendRevealTimer], [['vh_queued'], -1])
})

test('failed, unsent and editing messages are never hidden by the send delay', async t => {
  const { queue, session, page, push } = setup(t)
  await queue.enqueueText('pc', session, 'hello', [], 'mine')
  push([remoteRow('mine')])
  const [item] = page.queueBubbles
  for (const phase of ['sending', 'waiting', 'connection-waiting', 'previous-waiting', 'queued', 'paused']) {
    assert.equal(page.localSendStatusHidden({ ...item, phase }), true, phase)
  }
  for (const phase of ['failed', 'unsent', 'editing']) assert.equal(page.localSendStatusHidden({ ...item, phase }), false, phase)
  Object.assign(page, { newSessionCreationClientId: 'mine', newSessionCreationStatus: 'create-failed' })
  assert.equal(page.localSendStatusHidden(item), false)
})

test('hiding the page clears the reveal timer and later queue changes do not start it again', async t => {
  const { queue, session, page, push } = setup(t)
  await queue.enqueueText('pc', session, 'hello', [], 'mine')
  push([remoteRow('mine')])
  assert.notEqual(page.localSendRevealTimer, -1)
  page.paneActive = false
  page.syncLocalSendReveal()
  assert.deepEqual(visible(page), ['vh_queued'])
  let fired = 0
  const reveal = page.syncLocalSendReveal
  page.syncLocalSendReveal = function () { fired++; return reveal.call(this) }
  t.mock.timers.tick(1000)
  assert.equal(fired, 0)
  push([remoteRow('mine')])
  assert.equal(page.localSendRevealTimer, -1)
})

test('a run starting with queued messages reads the queue once and an empty answer removes the status', async t => {
  const { host, page, push, activity } = setup(t)
  wire.call(app.instance)
  push([remoteRow('mine')])
  assert.deepEqual(visible(page), ['vh_queued'])
  activity('running'); activity('running'); activity('needs-interaction'); activity('running')
  await settle()
  assert.deepEqual([host.reads, visible(page)], [1, []])
  activity('running')
  await settle()
  assert.equal(host.reads, 1)
})

test('messages still queued on the computer keep their status and the next run reads again', async t => {
  const { host, page, push, activity } = setup(t)
  wire.call(app.instance)
  host.rows = [remoteRow('mine')]
  push(host.rows)
  activity('running')
  await settle()
  assert.deepEqual([host.reads, visible(page)], [1, ['vh_queued']])
  activity('running'); await settle()
  activity('needs-interaction'); await settle()
  assert.equal(host.reads, 1)
  activity('completed'); activity('running')
  await settle()
  assert.deepEqual([host.reads, visible(page)], [2, ['vh_queued']])
})

test('a run starting with an empty queue or in a conversation that is not open reads nothing', async t => {
  const { queue, host, push, activity } = setup(t)
  wire.call(app.instance)
  activity('running')
  await settle()
  assert.equal(host.reads, 0)
  activity('completed')
  push([remoteRow('mine')])
  queue.deactivateSession('pc', 'session')
  activity('running')
  await settle()
  assert.equal(host.reads, 0)
})

test('live policy refusal suppresses retry and continuation even with a retained draft', t => {
  const {queue,page}=setup(t)
  queue.handleProjectionPush({sessionId:'session',pendingQueue:[],error:'Blocked',errorReason:'acp-policy-refusal',
    errorRetryText:'original'},'pc')
  assert.equal(page.queueProjectionError,'Blocked')
  assert.equal(page.queueErrorRetryText,'')
  queue.handleProjectionPush({sessionId:'session',pendingQueue:[],error:'Blocked',errorReason:'acp-policy-refusal',
    errorCanContinue:true},'pc')
  assert.equal(page.queueCanContinueError,false)
})
