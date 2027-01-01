import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { stripTypeScriptTypes } from 'node:module'
import test from 'node:test'
import { isRestoredQuestionAlreadyAnswered, projectionContainsInput } from '../entry/src/main/ets/core/messages/portable/taskPresentation.js'
import * as homeActions from '../entry/src/main/ets/core/tasks/homeActions.js'

const root = new URL('../entry/src/main/ets/', import.meta.url)
const read = name => readFileSync(new URL(name + '.ets', root), 'utf8')
const clean = source => source.replace(/^import\s[\s\S]*?from ['"][^'"\n]+['"];?\r?\n/gm, '')
  .replace(/^export\s+\{[^\n]+\}\s+from [^\n]+\n/gm, '').replace(/^export /gm, '')
const methods = (path, names) => names.map(name => {
  const source = read(path)
  const start = source.search(new RegExp('^  (?:private )?(?:async )?' + name + '\\(', 'm'))
  assert.notEqual(start, -1, name)
  return source.slice(start, source.indexOf('\n  }', start) + 4)
}).join('\n')
const extract = (path, name, end) => {
  const source = read(path)
  const start = source.indexOf(name)
  assert.notEqual(start, -1, name)
  const stop = source.indexOf(end, start)
  assert.notEqual(stop, -1, end)
  return source.slice(start, stop)
}
const paths = ['core/device-link/DlProtocol', 'core/tasks/ModelSpeed', 'core/tasks/ErrorAttention',
  'core/tasks/TaskModels', 'core/tasks/TaskStore']
const build = (source, dependencies, exports) => Function(...Object.keys(dependencies),
  stripTypeScriptTypes(source, { mode: 'transform' }) + '\nreturn {' + exports + '}')(...Object.values(dependencies))
const clientPath = 'core/device-link/DlClient'
const appPath = 'core/AppServices'
const { DlError, TaskStore, RemoteSession, PresenceClient, PresenceApp, InputQueueStore, QueueEditLease, SuspendedQueueEdit, SerializedComposerDocument } = build(
  paths.concat(['core/device-link/ReadPresence', 'core/shared-tasks/SharedCooldown', 'core/tasks/TaskReadState',
    'core/messages/RemoteReadRetries', 'core/messages/PersistentInputOutbox', 'core/messages/InputDeliveryProjection',
    'core/messages/UsageLimitWait', 'core/messages/InputLanguage', 'core/messages/ComposerDocument', 'core/messages/InputQueueStore'])
    .map(path => clean(read(path))).join('\n') + '\n' +
  clean(extract('core/messages/MessageStore', 'export function buildPersistedUserContent', '\n}')) + '\n}\n' +
  clean(extract(clientPath, 'export class DlInvokeOptions', '/** openLink')) +
  clean(extract(clientPath, 'export class DlEvents', 'export class DlClientOptions')) +
  clean(extract(clientPath, 'export function isSafeUnsentDlError', '/**')) +
  clean(extract('core/device-link/InvokeScheduler', 'export function invokePhysicalPeerId', '\n}')) + '\n}\n' +
  extract(clientPath, 'const SESSION_READS', 'const READ_BUFFER_BYTES') +
  extract(clientPath, 'class LinkOpenRetry', 'export class DlClient') +
  extract(clientPath, 'class InvokePayloadForSend', '\n}') + '\n}\n' +
  'class PresenceClient {\n' +
  methods(clientPath, ['linkScope','canStartUpload','openLink','resendOpening','closeLink','invalidatePeer','handleFrame', 'handleRelayError', 'handleInvokeResult', 'requestEnvelope', 'sendEnvelope',
    'nextId', 'nextSeq', 'clearTimer', 'takePending', 'handlePresence', 'payloadObj', 'readStr', 'readBool', 'readNum']) + '\n}\n' +
  'class PresenceApp {\n' + methods(appPath, ['onLocalNetworkChanged', 'buildEvents', 'loadDevicesOnce', 'createSharedTasks']) + '\n}',
  {
    ...homeActions, isRestoredQuestionAlreadyAnswered, projectionContainsInput,
    delay:ms=>new Promise(resolve=>setTimeout(resolve,ms)),
    isControllerCoalescibleListingChannel: () => false,
    hilog: { info() {}, warn() {} },
    DOMAIN: 0,
    TAG: '',
    RelayRoute: { instance: { custom: true, async prepare() {}, assertGeneration() {}, authorization: token => token } },
    NewSessionAttachmentAccess: class {},
    AppConfig: { locale: 'en' },
    AppAppearance: { instance: { replyStyle: () => '' } },
    SharedTaskRuntime: class {
      constructor(ports) { this.store = ports }
      scope() { return '' }
      current() { return true }
    },
  }, 'DlError, TaskStore, RemoteSession, PresenceClient, PresenceApp, InputQueueStore, QueueEditLease, SuspendedQueueEdit, SerializedComposerDocument')

function setup(inputQueue) {
  const tasks = new TaskStore()
  const revoked = []
  const app = Object.assign(new PresenceApp(), {
    isDeviceSlow:()=>false, tasks, inputQueue: inputQueue ?? { pauseDevice() {}, invalidateDevice() {}, resyncDevice() {}, reconcileDeviceSnapshot() {} },
    linkGeneration: 1, queuePresence: new Map(), sharedRemoteControl: new Map(),
    auth: { sessionEpoch: 1, isLoggedIn: true, async ensureDeviceId() { return 'phone' } },
    pendingTaskReads: new Map(), newSessionCreations: { onCreationTargetReady() {} },
    pluginEngines: { invalidate() {} }, remoteAgentCatalogs: { markStale() {} },
    invalidateUsageDevice() {}, replayHostReads() {}, recoverPeerReads() {}, syncSessionSubscriptions() {},
    revokeCatalogAccess(peer) { revoked.push(peer) },
    sharedContext: {}, messages: { forgetScopedSession() {} },
    interactions: { invalidateSession() {} }, modulePushListeners: [],
  })
  const client = Object.assign(new PresenceClient(), {
    opts: {
      events: app.buildEvents(),
      remoteControlDecisionFor: deviceId => tasks.remoteControlDecisionFor(deviceId),
    },
    pending: new Map(), peerEpochs:new Map(),
    resendOpening() {},
    getStatus: () => 'online',
  })
  app.client = client
  const presence = (deviceId, online, remoteControlEnabled, deviceName = deviceId) =>
    client.handlePresence({ payload: { deviceId, deviceName, platform: 'darwin', online, remoteControlEnabled } })
  const directory = async (deviceId, online, remoteControlEnabled) => {
    app.http = { requestJson: async () => ({ statusCode: 200, body: JSON.stringify([
      { deviceId, name: deviceId, platform: 'darwin', online, remoteControlEnabled },
    ]) }) }
    assert.equal(await app.loadDevicesOnce(), true)
  }
  app.isSharedTaskPeer = deviceId => deviceId.length > 128
  const { TaskPage } = build('class TaskPage {\n' +
    methods('pages/TaskPage', ['syncDeviceAccess', 'headerNotice', 'composerEnabledForInput', 'canSend']) + '\n}',
    { AppServices: { instance: app }, pendingInteractionsBlockRemoteComposer: () => false }, 'TaskPage')
  const page = Object.assign(new TaskPage(), {
    deviceId: 'a', v12String: key => key, incomingDraftRestored: true, pendingInteractions: [],
    incomingDocumentReady: () => true, composerNeedsModelReselection: () => false,
    imageQueue: { hasFailed: () => false }, fileQueue: { hasFailed: () => false },
    session: () => tasks.findSessionById('a-session', 'a'), teammateLocationText: () => '',
  })
  const status = deviceId => {
    const row = tasks.deviceList.find(row => row.deviceId === deviceId)
    return [row.online, row.remoteControlKnown, row.remoteControlEnabled]
  }
  const seed = deviceId => tasks.upsertSession(deviceId, Object.assign(new RemoteSession(), {
    id: deviceId + '-session', title: deviceId + ' title', status: 'active',
  }))
  const title = deviceId => tasks.findSessionById(deviceId + '-session', deviceId)?.title
  return { app, tasks, client, page, presence, directory, status, seed, title, revoked }
}

test.afterEach(() => homeActions.setSessionStartingSink({ mark() {}, clear() {} }))

test('offline presence preserves the open task and leaves the second computer available', async () => {
  const { app, tasks, client, page, presence, status, seed, title, revoked } = setup()
  for (const peer of ['a', 'b']) {
    presence(peer, true, true)
    seed(peer)
  }
  app.localNetworkUnavailable = true
  page.syncDeviceAccess()
  assert.equal(page.headerNotice(), '')
  assert.equal(page.composerEnabledForInput(), true)
  assert.equal(title('a'), 'a title')
  app.localNetworkUnavailable = false
  const opening = { offline: false, disabled: false }
  client.pending.set('link', { deviceId: 'a', opening })
  presence('a', false, false)
  assert.equal(title('a'), 'a title')
  assert.deepEqual(revoked, [])
  assert.deepEqual(status('a'), [false, true, true])
  assert.equal(tasks.confirmedComputerOffline('a'), true)
  let writes = 0
  tasks.attach({ async invoke() { writes++; return { payload: { ok: true } } } })
  assert.equal((await tasks.patchSessionOutcome('a', 'a-session', { title: 'changed' })).code, 'DEVICE_OFFLINE')
  assert.equal(writes, 0)
  page.syncDeviceAccess()
  assert.equal(page.headerNotice(), 'v160_device_offline')
  assert.equal(page.composerEnabledForInput(), true)
  assert.equal(page.canSend(true), true)
  assert.deepEqual(opening, { offline: true, disabled: false })
  assert.equal(title('b'), 'b title')
  assert.equal(tasks.confirmedComputerOnline('b'), true)
  presence('a', true, true)
  assert.equal(tasks.confirmedComputerOnline('a'), true)
  page.syncDeviceAccess()
  assert.equal(page.headerNotice(), '')
  assert.equal(title('a'), 'a title')
})

test('relay reconnect keeps the composer and send action available without a computer offline notice', () => {
  const { client, page, presence, seed } = setup()
  presence('a', true, true)
  seed('a')
  client.getStatus = () => 'connecting'
  page.syncDeviceAccess()
  assert.equal(page.composerEnabledForInput(), true)
  assert.equal(page.canSend(true), true)
  assert.equal(page.remoteControlsUnavailable, true)
  assert.equal(page.headerNotice(), '')
})

test('restoring the phone network does not show an old computer offline verdict on the task header', () => {
  const { app, page, presence, seed } = setup()
  app.modulePushListeners.push((_device, channel) => {
    if (channel === 'app-network-unavailable') page.syncDeviceAccess()
  })
  presence('a', true, true)
  seed('a')
  app.onLocalNetworkChanged(true)
  presence('a', false, false)
  page.syncDeviceAccess()
  assert.equal(page.headerNotice(), '')
  app.onLocalNetworkChanged(false)
  assert.equal(page.headerNotice(), '')
  presence('a', true, true)
  page.syncDeviceAccess()
  assert.equal(page.headerNotice(), '')
  presence('a', false, false)
  page.syncDeviceAccess()
  assert.equal(page.headerNotice(), 'v160_device_offline')
})

test('the sidebar project label needs confirmed computer presence on an available phone network', () => {
  const { app, tasks, presence } = setup()
  const { Home } = build(['core/tasks/DeviceDisplayName', 'core/tasks/ProjectMachineIdentity'].map(path => clean(read(path)))
    .join('\n') + '\nclass Home {\n' + methods('pages/TaskListPage', ['projectMachineLabel']) + '\n}', {
    AppServices: { instance: app }, harmonyV12String: (_context, key) => key === 'v131_offline' ? 'Offline' : key,
  }, 'Home')
  const home = Object.assign(new Home(), {
    selectedDeviceId: '', connectionStatus: 'online', networkUnavailable: false,
    getUIContext: () => ({ getHostContext: () => ({}) }), v12String: key => key,
  })
  Object.defineProperty(home, 'devices', { get: () => tasks.deviceList })
  app.modulePushListeners.push((_device, channel, payload) => {
    if (channel === 'app-network-unavailable') home.networkUnavailable = payload
  })
  const label = () => home.projectMachineLabel({ deviceId: 'a' })
  presence('a', true, true, 'Mac')
  assert.equal(label(), 'Mac')
  presence('a', false, false, 'Mac')
  assert.equal(label(), 'Mac · Offline')
  app.onLocalNetworkChanged(true)
  assert.equal(label(), 'Mac')
  app.onLocalNetworkChanged(false)
  assert.equal(label(), 'Mac')
  presence('a', false, false, 'Mac')
  assert.equal(label(), 'Mac · Offline')
})

test('explicit remote-control denial clears sessions and survives an offline frame until re-enabled', () => {
  const { client, page, presence, status, seed, title, revoked } = setup()
  presence('a', true, true)
  seed('a')
  presence('a', true, false)
  assert.equal(title('a'), undefined)
  assert.deepEqual(revoked, ['a'])
  const opening = { offline: false, disabled: false }
  client.pending.set('link', { deviceId: 'a', opening })
  presence('a', false, true)
  assert.deepEqual(status('a'), [false, true, false])
  assert.equal(opening.disabled, true)
  page.syncDeviceAccess()
  assert.equal(page.deviceDisabled, true)
  assert.equal(page.composerEnabledForInput(), false)
  assert.equal(page.canSend(true), false)
  presence('a', true, true)
  assert.deepEqual(status('a'), [true, true, true])
  assert.equal(opening.disabled, false)
})

test('first offline presence and directory entries have unknown remote-control permission', async () => {
  const { page, tasks, presence, directory, status } = setup()
  presence('a', false, false)
  await directory('b', false, false)
  page.syncDeviceAccess()
  assert.equal(page.deviceDisabled, false)
  assert.equal(page.headerNotice(), '')
  assert.equal(page.composerEnabledForInput(), true)
  for (const peer of ['a', 'b']) {
    assert.deepEqual(status(peer), [false, false, false])
    assert.equal(tasks.confirmedComputerOnline(peer), false)
  }
})

test('stale offline directory rows cannot override online presence or clear a known denial', async () => {
  const { presence, directory, status, seed, title, revoked } = setup()
  presence('a', true, true)
  seed('a')
  await directory('a', false, false)
  assert.deepEqual(status('a'), [true, true, true])
  assert.deepEqual(revoked, [])
  assert.equal(title('a'), 'a title')
  presence('a', false, false)
  await directory('a', false, false)
  assert.deepEqual(status('a'), [false, true, true])
  assert.equal(title('a'), 'a title')
  await directory('a', true, false)
  assert.equal(title('a'), undefined)
  await directory('a', false, true)
  assert.deepEqual(status('a'), [true, true, false])
})

test('presence and directory pauses preserve queued input and recovery sends its client ID once', async () => {
  const files = new Map()
  const queue = new InputQueueStore({
    mkdir() {},
    list: () => [],
    readText: path => files.get(path),
    writeAtomic: (_temp, path, data) => files.set(path, data),
    unlink: path => files.delete(path),
  }, '/test-outbox')
  queue.setAccountScope('account')
  const { app, tasks, presence, directory, seed } = setup(queue)
  const sends = []
  queue.attach({
    getStatus: () => 'online',
    connectionIdentity: () => 'owner-link',
    async invoke(device, options) {
      assert.equal(device, 'a')
      options.preSend?.()
      if (options.channel === 'maker:input:enqueue') sends.push(options.args[1])
      else assert.equal(options.channel, 'maker:input:get-projection')
      const pendingQueue = sends.map(({ clientId, text, persistedContent }) => ({ clientId, text, persistedContent }))
      return { payload: { ok: true, result: { sessionId: 'a-session', pendingQueue } } }
    },
  })
  const recoveries = []
  const resyncDevice = queue.resyncDevice.bind(queue)
  queue.resyncDevice = device => {
    const recovery = resyncDevice(device)
    recoveries.push(recovery)
    return recovery
  }
  try {
    presence('a', true, true)
    seed('a')
    presence('a', false, false)
    assert.equal(await queue.enqueueText('a', tasks.findSessionById('a-session', 'a'), 'draft', [], 'once'), 'once')
    assert.equal(queue.getBubbles('a-session', 'a')[0]?.phase, 'connection-waiting')
    await directory('a', false, false)
    assert.equal(await queue.refresh('a', 'a-session'), false)
    assert.equal(queue.hasBackgroundSend(), true)
    assert.deepEqual(sends, [])

    const session = tasks.findSessionById('a-session', 'a')
    await queue.enqueueText('a', session, 'discard this', [], 'cancel')
    const removal = queue.describePendingDeletion('a', 'a-session', 'cancel')
    assert.equal(removal?.effect, 'local')
    assert.equal(await queue.confirmPendingDeletion(removal, () => true), 'submitted')
    const lease = new QueueEditLease('edit')
    await queue.setEditLock('a', 'a-session', 'once', true, lease)
    const edited = Object.assign(new SerializedComposerDocument(), { text: 'edited while offline' })
    await queue.updateDocument('a', 'a-session', 'once', edited, [], [])
    assert.equal(queue.getBubbles('a-session', 'a')[0]?.text, 'edited while offline')
    presence('a', true, true)
    presence('a', true, true)
    await Promise.all(recoveries)
    assert.deepEqual(sends, [])
    await queue.setEditLock('a', 'a-session', 'once', false, lease)
    await app.loadDevicesOnce()
    await Promise.all(recoveries)
    assert.deepEqual(sends.map(row => [row.clientId, row.text]), [['once', 'edited while offline']])
    assert.equal(queue.hasBackgroundSend(), false)
  } finally {
    queue.clearAll()
  }
})

test('closing a revoked shared scope clears its task while keeping the owner task', async () => {
  const queue = new InputQueueStore()
  const { app, presence, seed, title } = setup(queue)
  const peer = JSON.stringify(['share', 'guest', 'membership', 'a']).padEnd(129, '~')
  const closed = []
  app.modulePushListeners.push((device, event, reason) => closed.push([device, event, reason]))
  presence('a', true, true)
  seed('a')
  seed(peer)
  const shared = await app.createSharedTasks(1)
  shared.closed({ peer, sessionId: peer + '-session' })
  assert.equal(title(peer), undefined)
  assert.equal(title('a'), 'a title')
  assert.deepEqual(closed, [[peer, 'link-closed', 'ACCESS_REVOKED']])
})

async function reviewedQueue(deliveryStatus, files = new Map()) {
  const queue = new InputQueueStore({
    mkdir() {}, list: () => [...files.keys()].map(path=>path.split('/').pop()), readText: path => files.get(path),
    writeAtomic: (_temp, path, data) => files.set(path, data), unlink: path => files.delete(path),
  }, '/outbox-review')
  queue.setAccountScope('account')
  const { tasks, presence, seed } = setup(queue)
  const writes = []
  const sentText = []
  const sendTimes = []
  let reads = 0
  let pendingQueue = []
  let nextSend
  const sent = []
  const historyReads = []
  let history = {error:{code:'IPC_ERROR',message:'[NOT_FOUND] Message 不存在'}}
  let snapshot = {}
  let projectionGate
  let projectAccepted = true
  let connecting
  let enqueueRefusal = ''
  let removeReply
  const removals = []
  queue.attach({
    getStatus: () => 'online',
    connectionIdentity: () => 'owner-link',
    async invoke(_peer, options) {
      if (options.channel === 'maker:input:stop') return {payload:{ok:true,result:{sessionId:'a-session',pendingQueue}}}
      if (connecting && options.channel === 'maker:input:enqueue') {
        connecting.started.resolve()
        await connecting.done.promise
      }
      options.preSend?.()
      if (options.channel === 'maker:input:get-projection') {
        reads++
        if (projectionGate) await projectionGate
        if (deliveryStatus) {
          const deliveryReceipts = deliveryStatus==='omitted' ? [] : (options.args[1]?.deliveryClientIds ?? []).map(clientId => ({ clientId, state: typeof deliveryStatus === 'function' ? deliveryStatus(clientId) : deliveryStatus }))
          return { payload: { ok: true, result: { sessionId: 'a-session', pendingQueue, inputDeliveryVersion: 1, deliveryReceipts } } }
        }
      } else if (options.channel === 'local-db:messages:around-client-id') {
        historyReads.push(options.args[1])
        const reply=await history
        return {payload:reply.error?{ok:false,error:reply.error}:{ok:true,result:reply}}
      } else if (options.channel === 'maker:input:remove') {
        removals.push(options.args[1])
        pendingQueue = pendingQueue.filter(row => row.clientId !== options.args[1])
        if (removeReply) return removeReply
      } else {
        assert.equal(options.channel, 'maker:input:enqueue')
        writes.push(options.args[1].clientId)
        sendTimes.push(options.args[2].sendAtMs)
        if (nextSend) await nextSend
        sent.push(options.args[1].clientId)
        sentText.push(options.args[1].text)
        if (enqueueRefusal === options.args[1].clientId) {
          return { payload: { ok: false, error: { code: 'INVALID_PARAMS', message: 'attachment rejected' } } }
        }
        if (projectAccepted) pendingQueue = pendingQueue.concat(options.args[1])
      }
      return { payload: { ok: true, result: { sessionId: 'a-session', pendingQueue, ...snapshot } } }
    },
  })
  presence('a', true, true)
  seed('a')
  const session = tasks.findSessionById('a-session', 'a')
  const recoveries = []
  const resync = queue.resyncDevice.bind(queue)
  queue.resyncDevice = device => {
    const work = resync(device)
    recoveries.push(work)
    return work
  }
  return {
    waitLink:gate=>{connecting=gate}, sent, sentText, historyReads, setSnapshot:value=>{snapshot=value}, setHistory:rows=>{history=rows}, holdRead:p=>{projectionGate=p},
    queue, session, writes, sendTimes, files, removals, reads: () => reads,
    refuseEnqueue: id => { enqueueRefusal = id },
    replyToRemove: reply => { removeReply = reply },
    setProjection: rows => { pendingQueue = rows },
    holdNextSend: promise => { nextSend = promise },
    omitAcceptedFromProjection: () => { projectAccepted = false },
    offline: () => presence('a', false, false),
    revoke: () => presence('a', true, false),
    async recover() {
      presence('a', true, true)
      await Promise.all(recoveries)
    },
  }
}

function uploadFixture() {
  const pending = Promise.withResolvers()
  return {
    finish: pending.resolve,
    fail: () => pending.reject(new Error('upload failed')),
    batch: {
      claim() {}, cancel() {}, previewImages: () => [], previewFiles: () => [],
      transferIds: () => [],
      async prepare(current) {
        await pending.promise
        assert.equal(current(), true, 'the upload still owns its local outbox entry')
      },
    },
  }
}

test('pausing retains both the host queue and an in-flight optimistic message', async () => {
  const run = await reviewedQueue()
  const send = Promise.withResolvers()
  try {
    run.setProjection([{ clientId: 'host', text: 'queued', persistedContent: '{"text":"queued"}',
      model: '', workingDir: '', createOpts: {}, chatMessage: { role: 'user' } }])
    assert.equal(await run.queue.refresh('a', 'a-session'), true)
    run.holdNextSend(send.promise)
    const sending = run.queue.enqueueText('a', run.session, 'pending', [], 'pending')
    assert.deepEqual(run.writes, ['pending'])
    run.offline()
    const bubbles = () => run.queue.getBubbles('a-session', 'a')
    assert.deepEqual(bubbles().map(row => [row.clientId, row.phase, row.errorText]),
      [['host', 'queued', ''], ['pending', 'sending', '']])
    send.resolve()
    await sending
    await run.recover()
    assert.deepEqual(bubbles().map(row => row.clientId), ['host', 'pending'])
    assert.deepEqual(run.writes, ['pending'])
    run.offline()
    const upload = uploadFixture()
    run.queue.adoptUploads('a', run.session, new SerializedComposerDocument(), 'revoked-upload', upload.batch)
    await run.queue.enqueueText('a', run.session, 'revoked queued', [], 'revoked-text')
    run.revoke()
    assert.deepEqual(bubbles(), [])
    upload.finish()
    await new Promise(resolve => setImmediate(resolve))
    await run.recover()
    assert.deepEqual(run.writes, ['pending'])
  } finally {
    send.resolve()
    run.queue.clearAll()
  }
})

test('an attachment adopted offline waits for connection and is sent once', async () => {
  const run = await reviewedQueue()
  const upload = uploadFixture()
  try {
    run.offline()
    run.queue.adoptUploads('a', run.session, new SerializedComposerDocument(), 'attachment', upload.batch)
    assert.equal(run.queue.getBubbles('a-session', 'a')[0]?.phase, 'connection-waiting')
    assert.deepEqual(run.writes, [])
    upload.finish()
    await new Promise(resolve => setImmediate(resolve))
    await run.recover()
    assert.deepEqual(run.writes, ['attachment'])
  } finally {
    upload.finish()
    run.queue.clearAll()
  }
})

test('an upload interrupted by computer presence keeps its place ahead of a later text message', async () => {
  const run = await reviewedQueue()
  const upload = uploadFixture()
  try {
    run.queue.adoptUploads('a', run.session, new SerializedComposerDocument(), 'first', upload.batch)
    run.offline()
    await run.queue.enqueueText('a', run.session, 'next', [], 'second')
    await run.recover()
    assert.deepEqual(run.writes, [])
    upload.finish()
    await new Promise(resolve => setImmediate(resolve))
    assert.deepEqual(run.writes, ['first', 'second'])
  } finally {
    upload.finish()
    run.queue.clearAll()
  }
})

test('opening a task during a pause registers one projection refresh on recovery', async () => {
  const run = await reviewedQueue()
  try {
    run.offline()
    run.queue.activateSession('a', 'a-session')
    assert.equal(run.reads(), 0)
    await run.recover()
    assert.equal(run.reads(), 1)
  } finally {
    run.queue.clearAll()
  }
})

test('online upload and its follower show distinct progress, then both wait for reconnection and send once', async () => {
  const run = await reviewedQueue()
  const upload = uploadFixture()
  const phases = () => run.queue.getBubbles('a-session', 'a').map(row => row.phase)
  try {
    run.queue.adoptUploads('a', run.session, new SerializedComposerDocument(), 'upload', upload.batch)
    await run.queue.enqueueText('a', run.session, 'following', [], 'text')
    assert.deepEqual(phases(), ['sending', 'previous-waiting'])
    assert.deepEqual(run.writes, [])
    run.offline()
    assert.deepEqual(phases(), ['connection-waiting', 'connection-waiting'])
    upload.finish()
    await new Promise(resolve => setImmediate(resolve))
    await run.recover()
    assert.deepEqual(run.writes, ['upload', 'text'])
    assert.ok(run.sendTimes.every(time => Number.isFinite(time) && time > 0))
    assert.equal(run.files.size, 0)
  } finally {
    upload.finish()
    run.queue.clearAll()
  }
})

test('a failed upload holds later messages until the failed message is removed', async () => {
  const run = await reviewedQueue()
  const upload = uploadFixture()
  upload.batch.discardUploads = async () => {}
  try {
    run.queue.adoptUploads('a', run.session, new SerializedComposerDocument(), 'upload', upload.batch)
    await run.queue.enqueueText('a', run.session, 'following', [], 'text')
    upload.fail()
    await new Promise(resolve => setImmediate(resolve))
    assert.deepEqual(run.queue.getBubbles('a-session', 'a').map(row => row.phase), ['failed', 'previous-waiting'])
    assert.deepEqual(run.writes, [])
    const intent = run.queue.describePendingDeletion('a', 'a-session', 'upload')
    assert.equal(intent?.effect, 'local')
    assert.equal(await run.queue.confirmPendingDeletion(intent, () => true), 'submitted')
    await new Promise(resolve => setImmediate(resolve))
    assert.deepEqual(run.writes, ['text'])
  } finally {
    upload.finish()
    run.queue.clearAll()
  }
})

test('ordinary online attachment sends with its reserved client ID and clears the outbox after success', async () => {
  const run = await reviewedQueue()
  const upload = uploadFixture()
  run.omitAcceptedFromProjection()
  try {
    run.queue.adoptUploads('a', run.session, new SerializedComposerDocument(), 'attachment', upload.batch)
    const started = Date.now()
    upload.finish()
    await new Promise(resolve => setImmediate(resolve))
    assert.deepEqual(run.writes, ['attachment'])
    assert.ok(run.sendTimes[0] >= started && run.sendTimes[0] <= Date.now())
    assert.equal(run.files.size, 0)
    assert.equal(run.queue.hasBackgroundSend(), false)
  } finally {
    upload.finish()
    run.queue.clearAll()
  }
})

for (const outcome of ['accepted', 'not found', 'reply lost']) {
  test('removing a refused attachment releases its follower once after ' + outcome, async () => {
    const run = await reviewedQueue()
    const upload = uploadFixture()
    try {
      run.refuseEnqueue('upload')
      run.queue.adoptUploads('a', run.session, new SerializedComposerDocument(), 'upload', upload.batch)
      await run.queue.enqueueText('a', run.session, 'following', [], 'text')
      upload.finish()
      await new Promise(resolve => setImmediate(resolve))
      assert.deepEqual(run.writes, ['upload'])
      const intent = run.queue.describePendingDeletion('a', 'a-session', 'upload')
      assert.equal(intent?.effect, 'host')
      const reads = run.reads()
      if (outcome === 'not found') {
        run.replyToRemove({ payload: { ok: false, error: { code: 'NOT_FOUND', message: 'already removed' } } })
      } else if (outcome === 'reply lost') {
        run.replyToRemove({ payload: { ok: false, error: { code: 'INVOKE_TIMEOUT', message: 'reply lost' } } })
      }
      assert.equal(await run.queue.confirmPendingDeletion(intent, () => true), 'submitted')
      await new Promise(resolve => setImmediate(resolve))
      assert.deepEqual(run.removals, ['upload'])
      assert.deepEqual(run.writes, ['upload', 'text'])
      assert.equal(run.reads() - reads, outcome === 'reply lost' ? 1 : 0)
    } finally {
      upload.finish()
      run.queue.clearAll()
    }
  })
}

for (const succeeds of [true, false]) {
  test('reconnect retries the interrupted head upload once when the retry ' + (succeeds ? 'succeeds' : 'fails'), async () => {
    const run = await reviewedQueue()
    const upload = uploadFixture()
    const first = upload.batch.prepare
    let attempts = 0
    upload.batch.restoreTransferIds = () => {}
    upload.batch.prepare = async current => {
      if (++attempts === 1) return first(current)
      assert.equal(current(), true)
      if (!succeeds) throw new Error('upload failed again')
    }
    try {
      run.queue.adoptUploads('a', run.session, new SerializedComposerDocument(), 'upload', upload.batch)
      run.offline()
      await run.queue.enqueueText('a', run.session, 'following', [], 'text')
      upload.fail()
      await new Promise(resolve => setImmediate(resolve))
      assert.equal(run.queue.getBubbles('a-session', 'a')[0]?.phase, 'failed')
      assert.deepEqual(run.writes, [])
      await run.recover()
      await run.recover()
      assert.equal(attempts, 2)
      assert.deepEqual(run.writes, succeeds ? ['upload', 'text'] : [])
      if (!succeeds) assert.equal(run.queue.getBubbles('a-session', 'a')[0]?.phase, 'failed')
    } finally {
      upload.finish()
      run.queue.clearAll()
    }
  })
}

test('the offline queue delete action is enabled only for a locally owned failed upload', async () => {
  const run = await reviewedQueue()
  const upload = uploadFixture()
  upload.batch.discardUploads = async () => {}
  const action = read('pages/TaskPage').match(
    /label: this\.v12String\(item\.deliveryUnconfirmed \? 'v171_deliveryDelete' : 'v143_ui_delete_message'\)[^\n]*\n\s*actionEnabled: (.*),\n\s*action: \(\) => void this\.confirmPendingDelete\(item\)/)
  assert.ok(action)
  const source = methods('pages/TaskPage', ['confirmPendingDelete'])
  const permission = read('pages/TaskPage').match(/  private canDeletePendingInput\([\s\S]*?\n  }/)?.[0] ?? ''
  const { Page } = build('class Page {\n' + source + permission + '\ncanDelete(item) { return ' +
    action[1] + ' }\n}', {
    AppServices: { instance: { inputQueue: run.queue } },
    uiConfirm: async () => true, uiConfirmCopy: () => ({}),
  }, 'Page')
  const page = Object.assign(new Page(), {
    deviceId: 'a', sessionId: 'a-session', remoteControlsUnavailable: true,
    queueActionBlocked: () => false, ownsSharedInput: () => true,
    isCurrentPageLifecycle: () => true, getUIContext() {}, v12String: key => key,
  })
  try {
    await run.queue.enqueueText('a', run.session, 'accepted by host', [], 'remote')
    run.queue.adoptUploads('a', run.session, new SerializedComposerDocument(), 'local', upload.batch)
    run.offline()
    upload.fail()
    await new Promise(resolve => setImmediate(resolve))
    const rows = run.queue.getBubbles('a-session', 'a')
    const local = rows.find(row => row.clientId === 'local')
    const remote = rows.find(row => row.clientId === 'remote')
    assert.equal(local.phase, 'failed')
    assert.equal(page.canDelete(remote), false)
    assert.equal(page.canDelete(local), true)
    await page.confirmPendingDelete(local)
    assert.deepEqual(run.queue.getBubbles('a-session', 'a').map(row => row.clientId), ['remote'])
    assert.deepEqual(run.removals, [])
  } finally {
    upload.finish()
    run.queue.clearAll()
  }
})

function relayRequest(sharedTaskTransport = '') {
  let id
  const client = Object.assign(new PresenceClient(), {
    opts: { sharedTaskTransport }, status: 'online', requestSeq: 0, pending: new Map(),
    ws: { send(text) { id = JSON.parse(text).id; return true } },
  })
  const result = client.requestEnvelope('invoke', 'a', 'maker:input:enqueue', [], 30000)
  const receive = (kind, src, payload) => client.handleFrame(JSON.stringify({ v: 1, id, kind, src, payload }))
  return {
    result,
    id, receive,
    lost: (code, count, src) => receive('relay-error', src, { code, message: code, dst: 'a', neverWritten: count === null ? undefined : count === 0 ? {} : { [id]: count } }),
    unreachable: src => receive('relay-error', src, { code: 'PEER_UNREACHABLE', dst: 'a' }),
    answer: () => receive('invoke-result', 'a', { ok: true, result: 'accepted' }),
  }
}

test('an unreachable relay keeps the queued message locally until the host confirms it was not received', async t => {
  const run = await reviewedQueue('unknown')
  t.after(() => run.queue.clearAll())
  const request = relayRequest()
  run.holdNextSend(request.result)
  const send = run.queue.enqueueText('a', run.session, 'draft', [], 'local')
  request.unreachable()
  assert.equal(await send, 'local')
  assert.equal(run.queue.getBubbles('a-session', 'a')[0]?.phase, 'connection-waiting')
  assert.equal(run.queue.hasBackgroundSend(), true)
  run.offline()
  run.holdNextSend(undefined)
  await run.recover()
  assert.deepEqual(run.writes, ['local', 'local'])
  assert.equal(run.queue.hasBackgroundSend(), false)
})

test('peer-sourced unreachable frames cannot settle the pending request', async () => {
  const request = relayRequest()
  request.unreachable('a')
  request.answer()
  assert.equal((await request.result).payload.result, 'accepted')
})

test('shared tasks distinguish a connection failure from a confirmed offline host', async () => {
  const { sharedTaskFailure, Panel } = build(
    ['core/tasks/TaskModels', 'core/shared-tasks/SharedCooldown', 'core/shared-tasks/SharedTaskModels']
      .map(path => clean(read(path))).join('\n') +
    '\nclass Panel {\n' + methods('components/shared-tasks/SharedTasksPanel', ['transportIssue']) + '\n}',
    { $r: key => key.slice('app.string.'.length) }, 'sharedTaskFailure, Panel')
  const panel = Object.assign(new Panel(), { labels: { issue: () => 'failed' } })
  const request = relayRequest()
  request.unreachable()
  panel.issue = await request.result.catch(sharedTaskFailure)
  const resource = panel.transportIssue()
  const strings = JSON.parse(readFileSync(new URL('../resources/base/element/string.json', root), 'utf8')).string
  assert.equal(strings.find(item => item.name === resource)?.value, '无法连接共享服务或房主电脑，请检查网络后重试')
  panel.issue = sharedTaskFailure({ code: 'DEVICE_OFFLINE' })
  assert.equal(panel.transportIssue(), 'v151_shared_host_offline')
})

for (const code of ['DEVICE_OFFLINE', 'PEER_UNREACHABLE']) {
  test(code + ' parks an unwritten guest enqueue and resumes the original id', async t => {
    const run = await reviewedQueue('unknown')
    t.after(() => run.queue.clearAll())
    const request = relayRequest('agent-net')
    run.holdNextSend(request.result)
    const send = run.queue.enqueueText('a', run.session, 'draft', [], 'guest')
    request.lost(code, 1)
    await send
    assert.equal(run.queue.getBubbles('a-session', 'a')[0]?.phase, 'connection-waiting')
    run.offline()
    run.holdNextSend(undefined)
    await run.recover()
    assert.deepEqual(run.writes, ['guest', 'guest'])
  })
  test(code + ' does not trust empty, missing or mismatched guest counts', async () => {
    for (const count of [0, null, 2]) {
      const request = relayRequest('agent-net')
      request.lost(code, count)
      await assert.rejects(request.result, { code: 'NOT_CONNECTED', inFlight: true })
    }
  })
}
test('a guest cannot forge local proof of non-delivery', async () => {
  const request = relayRequest('agent-net')
  request.lost('DEVICE_OFFLINE', 1, 'a')
  await assert.rejects(request.result, { code: 'NOT_CONNECTED', inFlight: true })
})

for (const code of ['DEVICE_OFFLINE','PEER_UNREACHABLE']) {
  test(code + ' reconciles uncertain guest delivery before any further write', async t => {
    const run = await reviewedQueue()
    t.after(() => run.queue.clearAll())
    const request = relayRequest('agent-net')
    run.holdNextSend(request.result)
    const send = run.queue.enqueueText('a', run.session, 'draft', [], 'guest')
    request.lost(code, 0)
    await assert.rejects(send)
    assert.equal(run.queue.getBubbles('a-session', 'a')[0].errorText, '')
    assert.ok(run.reads() > 0)
    run.offline()
    run.holdNextSend(undefined)
    await run.recover()
    assert.deepEqual(run.writes, ['guest'])
  })
}
test('a forwarded scoped relay cannot provide a local socket write count', async () => {
  const request = relayRequest('official-scoped')
  request.lost('DEVICE_OFFLINE', 1)
  await assert.rejects(request.result, { code: 'NOT_CONNECTED', inFlight: true })
})

test('the guest socket cannot attest non-delivery once any bytes reach the channel', async () => {
  const source = readFileSync(new URL('core/shared-tasks/portable/sharing.js',root),'utf8')
  const {AgentNetSocket} = await import('data:text/javascript;base64,'+
    Buffer.from(source+'\nexport { AgentNetSocket }').toString('base64'))
  for (const mode of ['none','partial','complete']) {
    const request = relayRequest('agent-net')
    const frame = {v:1,kind:'invoke',id:request.id,dst:'a',sharedTask:{sharedTaskId:'task',target:{role:'host'}}}
    const delegation = {kind:'shared-task',resourceId:'task',scope:{memberId:'member'},hostDeviceId:'a',guestDeviceId:'guest',issuerCertificate:{}}
    const socket = Object.assign(Object.create(AgentNetSocket.prototype), {
      ownDelegation:delegation,options:{client:{delegation}},writtenRequests:new Set(),sentRequests:new Map(),
      peers:new Map(),pendingBytes:0,deliver:env=>request.receive(env.kind,env.src,env.payload),
    })
    let written = 0
    const peer = {deviceId:'a',channel:{send(bytes){
      written = mode === 'partial' ? 1 : bytes.length
      if (mode === 'partial') throw new Error('channel lost')
    }}}
    if (mode === 'partial') assert.throws(()=>socket.write(peer,frame),/channel lost/)
    if (mode === 'complete') socket.write(peer,frame)
    socket.reject(frame,'DEVICE_OFFLINE')
    assert.equal(written > 0,mode !== 'none')
    await assert.rejects(request.result,{inFlight:mode !== 'none'})
  }
})

test('a guest resends once with the original id after a delivery-aware host reports a miss', async t => {
  const run = await reviewedQueue('unknown')
  t.after(() => run.queue.clearAll())
  await run.queue.refresh('a', 'a-session')
  const request = relayRequest('agent-net')
  run.holdNextSend(request.result)
  const send = run.queue.enqueueText('a', run.session, 'draft', [], 'guest')
  request.lost('DEVICE_OFFLINE', 0)
  await assert.rejects(send)
  run.offline()
  run.holdNextSend(undefined)
  await run.recover()
  await run.queue.resyncDevice('a')
  assert.deepEqual(run.writes, ['guest', 'guest'])
})

test('an attachment rejection from the account computer keeps the failure reason', async t => {
  const run = await reviewedQueue()
  t.after(() => run.queue.clearAll())
  run.refuseEnqueue('attachment')
  await assert.rejects(run.queue.enqueueText('a', run.session, 'draft', [], 'attachment'))
  const bubble = run.queue.getBubbles('a-session', 'a')[0]
  assert.equal(bubble.phase, 'failed')
  assert.equal(bubble.errorText, '[INVALID_PARAMS] attachment rejected')
})

test('legacy relay offline text becomes a code internally and leaves a failed guest bubble without raw text', async t => {
  const run = await reviewedQueue()
  t.after(() => run.queue.clearAll())
  const request = relayRequest('agent-net')
  run.holdNextSend(request.result)
  const send = run.queue.enqueueText('a', run.session, 'draft', [], 'guest')
  request.receive('relay-error', undefined, { code:'DEVICE_OFFLINE', dst:'a', message:'target device is offline' })
  await assert.rejects(send, { message:'DEVICE_OFFLINE' })
  const bubble = run.queue.getBubbles('a-session', 'a')[0]
  assert.equal(bubble.phase, 'failed')
  assert.equal(bubble.errorText, '')
})

function waitingLink() {
  const gate = Promise.withResolvers()
  const sent = []
  const client = Object.assign(new PresenceClient(), {
    status:'connecting', peerEpochs:new Map(),peerCapabilities:new Map(),lifecycleEpoch:1,
    pending:new Map(),invokeScheduler:{cancel(){}},requestSeq:0,scopedPort:()=>undefined,
    waitUntilOnline:()=>gate.promise,backgroundAt:-1,sendHoldUntil:0,
    opts:{remoteControlDecisionFor:()=>true, transportAttestation:()=>undefined},
    ws:{send(text,check){check?.();sent.push(JSON.parse(text));return true}}
  })
  return {client,sent,online(){client.status='online';gate.resolve(true)}}
}
for (const reason of ['closed','disabled','account']) {
  test('a waiting link does not open after '+reason,async()=>{
    const {client,sent,online}=waitingLink()
    const opening=client.openLink('a',{},25)
    if(reason==='closed')client.closeLink('a','user')
    if(reason==='disabled')client.opts.remoteControlDecisionFor=()=>false
    if(reason==='account')client.lifecycleEpoch++
    online()
    await assert.rejects(opening)
    assert.equal(sent.filter(frame=>frame.kind==='link-open').length,0)
  })
}
test('a brief background pause holds the original link until foreground and blocks later revoked retries',async()=>{
  const {client,sent,online}=waitingLink()
  const opening=client.openLink('a',{},1000)
  client.backgroundAt=Date.now()
  online()
  await new Promise(resolve=>setImmediate(resolve))
  const before=sent.length
  client.backgroundAt=-1
  await new Promise(resolve=>setTimeout(resolve,220))
  const request=[...client.pending.values()][0]
  request.opening.lastSent=0
  client.opts.remoteControlDecisionFor=()=>false
  client.resendOpening(request.opening,false)
  client.closeLink('a','user')
  await assert.rejects(opening)
  assert.equal(before,0)
  assert.equal(sent.filter(frame=>frame.kind==='link-open').length,1)
})

function queuedRow(row) {
  return {persistedContent:JSON.stringify({text:row.text}),model:'',workingDir:'',createOpts:{},chatMessage:{role:'user'},...row}
}
test('a dispatched item behind a held row remains visible until history arrives', async t=>{
  const run=await reviewedQueue()
  await run.queue.refresh("a","a-session")
  t.after(()=>run.queue.clearAll())
  const head={clientId:'hold',text:'held',held:true}
  const push=pendingQueue=>run.queue.handleProjectionPush({sessionId:'a-session',queueHoldPerMessage:true,pendingQueue:pendingQueue.map(queuedRow)},'a')
  push([head,{clientId:'sent',text:'sent'}])
  push([head])
  assert.deepEqual(run.queue.getBubbles('a-session','a').map(row=>row.phase),['settling','queued'])
})
test('a missing workdir blocks the first unheld item only', async t=>{
  const run=await reviewedQueue()
  await run.queue.refresh("a","a-session")
  t.after(()=>run.queue.clearAll())
  run.queue.handleProjectionPush({sessionId:'a-session',queueHoldPerMessage:true,error:'WORKDIR_MISSING: /work',
    recovery:{kind:'queue-head',clientId:'b'},pendingQueue:[{clientId:'a',text:'held',held:true},{clientId:'b',text:'blocked'},{clientId:'c',text:'later'}].map(queuedRow)},'a')
  const rows=run.queue.getBubbles('a-session','a')
  const item=rows[1]
  const handler=read('pages/TaskPage').match(/\.onClick\(\(\) => \{\n      if \(!this\.isCreationBlockingRemoteOps\(\)[\s\S]*?\n    }\)/)[0]
  const page={isCreationBlockingRemoteOps:()=>false}
  Function('item','return '+handler.slice(9,-1)).call(page,item)()
  assert.equal(page.selectedQueueClientId,'b')
  assert.deepEqual(rows.map(row=>row.workdirMissing),[false,true,false])
  const intent=run.queue.describePendingDeletion('a','a-session','b')
  assert.equal(await run.queue.confirmPendingDeletion(intent,()=>true),'submitted')
  assert.deepEqual(run.removals,['b'])
})

function editingQueue(files, owner, writes, loseAck=false) {
  const queue = new InputQueueStore({
    mkdir(){},list:()=>[...files.keys()].map(name=>name.split('/').pop()),readText:path=>files.get(path),
    writeAtomic:(_,path,data)=>files.set(path,data),unlink:path=>files.delete(path)
  },'/locks')
  queue.attach({getStatus:()=> 'online',connectionIdentity:()=>owner,invoke:async(device,opts)=>{
    const [sessionId,client,locked,{editLockId}]=opts.args
    writes.push([device,client,locked,editLockId,files.size])
    if(locked && loseAck){
      const request=relayRequest()
      request.unreachable()
      return request.result
    }
    return {payload:{ok:true,result:{sessionId,editLockId}}}
  }})
  queue.setAccountScope(owner)
  return queue
}
test('edit ownership is saved before opening and released only by its account and computer after restart',async()=>{
  const files=new Map(),writes=[]
  const queue=editingQueue(files,'account',writes)
  await queue.setEditLock('host','task','item',true,new QueueEditLease('lease'))
  await editingQueue(files,'other',writes).resyncDevice('host')
  const restored=editingQueue(files,'account',writes)
  await restored.resyncDevice('other')
  await restored.resyncDevice('host')
  await editingQueue(files,'account',writes).resyncDevice('host')
  assert.deepEqual(writes,[['host','item',true,'lease',1],['host','item',false,'lease',1]])
  assert.equal(files.size,0)
})
test('losing the lock acknowledgement still permits compensating unlock',async()=>{
  const files=new Map(),writes=[]
  const queue=editingQueue(files,'account',writes,true)
  const lease=new QueueEditLease('lost')
  await assert.rejects(queue.setEditLock('host','task','item',true,lease))
  await editingQueue(files,'account',writes).resyncDevice('host')
  assert.deepEqual(writes.map(row=>row[2]),[true,false])
  assert.equal(files.size,0)
})

test('leaving a task suspends queue text and attachments while preserving the lease and original draft',async t=>{
  const inputQueue=new InputQueueStore()
  const app={inputQueue,auth:{sessionEpoch:1},composerDrafts:{latest:()=>undefined}}
  const pagePath='pages/TaskPage'
  const page=read(pagePath)
  const onChange=page.slice(page.indexOf('    this.unsubs.push(AppServices.instance.inputQueue.onChanged'),page.indexOf('    }));',page.indexOf('    this.unsubs.push(AppServices.instance.inputQueue.onChanged'))+8)
  const extra=page.match(/  private cancelMissingQueueEdit\([\s\S]*?\n  }/)?.[0]??''
  const {Page}=build('class Page {\n'+extra+'\nwatch(){'+onChange+'}\n'+methods(pagePath,['suspendQueueEdit','resumeQueueEdit','queueItem','cancelQueueEdit'])+'\n}',
    {AppServices:{instance:app},emptyComposerDocument:()=>({}),QueueEditLease,SuspendedQueueEdit},'Page')
  const tray=value=>({value,images:[],files:[],cancelPicking(){},removeSent(){},swapTray(next){const old=this.value;this.value=next;return old}})
  const make=()=>Object.assign(new Page(),{paneAccountEpoch:1,deviceId:'pc',sessionId:'task',editingQueueClientId:'',
    composerDocument:'original',imageQueue:tray(['old']),fileQueue:tray([]),queueEditRevision:1,borrowedQueueEditIds:new Set(),
    queueEditWrite:Promise.resolve(),unsubs:[],refreshQueueState(){},reconcilingDeliveredClientIds:true,consumeIncomingShare(){},setComposerDocument(doc){this.composerDocument=doc},expandComposerForEditing(){}})
  const view=Object.assign(make(),{editingQueueClientId:'item',composerDocument:'changed',queueLease:new QueueEditLease('lease'),
    queueEditLockReady:Promise.resolve(),queueEditWrite:Promise.resolve(),stashedComposerDocument:'original',stashedQueueEditImages:['old'],
    stashedQueueEditFiles:[],imageQueue:tray(['added']),fileQueue:tray(['file'])})
  view.suspendQueueEdit()
  assert.equal(view.composerDocument,'original')
  const other=Object.assign(make(),{deviceId:'other'})
  other.resumeQueueEdit()
  assert.equal(other.editingQueueClientId,'')
  const back=make()
  back.resumeQueueEdit()
  assert.equal(back.composerDocument,'changed')
  assert.equal(back.queueLease.editLockId,'lease')
  assert.deepEqual(back.imageQueue.value,['added'])
  assert.deepEqual(back.fileQueue.value,['file'])
  back.suspendQueueEdit()
  const push=pendingQueue=>inputQueue.handleProjectionPush({sessionId:'task',pendingQueue},'pc')
  const item=queuedRow({clientId:'item',text:'original'})
  const unlocks=[]
  inputQueue.setEditLock=async(...args)=>unlocks.push(args.slice(0,4))
  t.after(()=>inputQueue.clearAll())
  push([item])
  inputQueue.dropProjection('task')
  const gone=make()
  gone.detailMounted=true
  gone.watch()
  gone.resumeQueueEdit()
  await gone.queueEditUnlock
  assert.equal(gone.composerDocument,'changed')
  assert.deepEqual(gone.fileQueue.value,['file'])
  assert.deepEqual(unlocks,[])
  push([item])
  assert.equal(gone.editingQueueClientId,'item')
  assert.equal(inputQueue.hasHostQueue('task','other'),false)
  push([])
  push([])
  await Promise.resolve()
  await gone.queueEditUnlock
  assert.deepEqual(unlocks,[['pc','task','item',false]])
  assert.equal(gone.editingQueueClientId,'')
  assert.equal(gone.composerDocument,'original')
  const editing=Object.assign(make(),{editingQueueClientId:'another',stashedComposerDocument:'already sent',stashedQueueEditImages:[],stashedQueueEditFiles:[],queueEditLockReady:Promise.resolve()})
  app.composerDrafts={latest:()=>null}
  editing.cancelQueueEdit()
  await editing.queueEditUnlock
  assert.deepEqual(editing.composerDocument,{})
  inputQueue.clearAll()
  const switched=make()
  switched.resumeQueueEdit()
  assert.equal(switched.editingQueueClientId,'')
})

const deliveryBubble = (run,id='local') => run.queue.getBubbles('a-session','a').find(row=>row.clientId===id)
async function interruptedDelivery(t, version, offlineFirst=true) {
  const run=await reviewedQueue(version)
  t.after(()=>run.queue.clearAll())
  const request=relayRequest()
  run.holdNextSend(request.result)
  const send=run.queue.enqueueText('a',run.session,'draft',[],'local')
  if(offlineFirst) run.offline()
  request.unreachable()
  await send
  if(!offlineFirst) run.offline()
  run.holdNextSend(undefined)
  assert.deepEqual(run.sent,[])
  return run
}
for(const version of ['unknown',undefined]){
  const name=version?'receipt':'legacy'
  for(const offlineFirst of [true,false]) test(name+' host, offline '+(offlineFirst?'before':'after')+' send failure',async t=>{
    const run=await interruptedDelivery(t,version,offlineFirst)
    assert.equal(deliveryBubble(run)?.phase,'connection-waiting')
    await run.recover()
    await run.queue.resyncDevice('a')
    assert.deepEqual(run.sent,version?['local']:[])
    assert.equal(deliveryBubble(run)?.phase,version?'queued':'failed')
    if(!version){
      assert.equal(deliveryBubble(run).deliveryUnconfirmed,true)
      assert.equal(deliveryBubble(run).deliveryCheckAndRetry,true)
      assert.equal(deliveryBubble(run).deliveryRetryAllowed,false)
      assert.ok(run.historyReads.includes('local'))
      assert.equal(await run.queue.retryDeliveryWithCheck('a','a-session','local'),true)
      assert.deepEqual(run.sent,['local'])
      assert.equal(deliveryBubble(run)?.phase,'queued')
    }
  })
  test(name+' host disconnects during reconciliation',async t=>{
    const run=await interruptedDelivery(t,version,false)
    const gate=Promise.withResolvers()
    run.holdRead(gate.promise)
    const recovering=run.recover()
    await new Promise(resolve=>setImmediate(resolve))
    run.offline()
    gate.resolve()
    await recovering
    assert.deepEqual(run.sent,[])
    assert.equal(deliveryBubble(run)?.phase,'connection-waiting')
    await run.recover()
    assert.deepEqual(run.sent,version?['local']:[])
    assert.equal(deliveryBubble(run)?.phase,version?'queued':'failed')
  })
  test(name+' host recovers a parked send after restart',async t=>{
    const first=await interruptedDelivery(t,version,false)
    const run=await reviewedQueue(version,first.files)
    t.after(()=>run.queue.clearAll())
    run.queue.getBubbles('a-session','a')
    run.queue.activateSession('a','a-session')
    await run.queue.resyncDevice('a')
    assert.deepEqual(run.sent,version?['local']:[])
    assert.equal(deliveryBubble(run)?.phase,version?'queued':'failed')
    if(!version) assert.equal(deliveryBubble(run).deliveryUnconfirmed,true)
  })
}
test('a legacy history miss releases followers and permits local deletion',async t=>{
  const run=await interruptedDelivery(t,undefined,false)
  await run.queue.enqueueText('a',run.session,'next',[],'next')
  await run.recover()
  assert.deepEqual(run.sent,['next'])
  assert.equal(deliveryBubble(run)?.phase,'failed')
  const intent=run.queue.describePendingDeletion('a','a-session','local')
  assert.equal(intent.effect,'local')
  await run.queue.confirmPendingDeletion(intent,()=>true)
  assert.equal(deliveryBubble(run),undefined)
  assert.deepEqual(run.sent,['next'])
})
test('legacy history finds the original before retry and never sends a duplicate',async t=>{
  const run=await interruptedDelivery(t,undefined,false)
  await run.recover()
  run.setHistory([{sessionId:'a-session',role:'user',clientId:'local'}])
  await run.queue.retryDeliveryWithCheck('a','a-session','local')
  assert.deepEqual(run.sent,[])
  assert.equal(deliveryBubble(run),undefined)
})

test('legacy history interrupted by another disconnect cannot release or retry the item',async t=>{
  const run=await interruptedDelivery(t,undefined,false)
  const gate=Promise.withResolvers()
  run.setHistory(gate.promise)
  const work=run.recover()
  await new Promise(resolve=>setImmediate(resolve))
  run.offline()
  gate.resolve({error:{code:'IPC_ERROR',message:'[NOT_FOUND] Message 不存在'}})
  await work
  assert.deepEqual(run.sent,[])
  assert.equal(deliveryBubble(run)?.phase,'connection-waiting')
  await run.recover()
  assert.equal(deliveryBubble(run)?.deliveryUnconfirmed,true)
  assert.deepEqual(run.sent,[])
})
test('a legacy history timeout is not a miss and cannot authorize retry',async t=>{
  const run=await interruptedDelivery(t,undefined,false)
  await run.recover()
  run.setHistory(Promise.reject(new Error('invoke timeout')))
  assert.equal(await run.queue.retryDeliveryWithCheck('a','a-session','local'),false)
  assert.deepEqual(run.sent,[])
  assert.equal(deliveryBubble(run)?.deliveryUnconfirmed,true)
})
test('a legacy queue that acquired the item after the history miss prevents retry',async t=>{
  const run=await interruptedDelivery(t,undefined,false)
  await run.recover()
  const row=JSON.parse([...run.files.values()][0]).item
  run.setProjection([row])
  assert.equal(await run.queue.retryDeliveryWithCheck('a','a-session','local'),false)
  assert.deepEqual(run.sent,[])
  assert.equal(deliveryBubble(run)?.phase,'queued')
})
test('an offline notification cannot turn an ambiguous legacy write into a confirmed send',async t=>{
  const run=await reviewedQueue()
  t.after(()=>run.queue.clearAll())
  const request=relayRequest('agent-net')
  run.holdNextSend(request.result)
  const send=run.queue.enqueueText('a',run.session,'draft',[],'local')
  run.offline()
  request.lost('DEVICE_OFFLINE',0)
  await send
  run.holdNextSend(undefined)
  await run.recover()
  assert.deepEqual(run.writes,['local'])
  assert.equal(deliveryBubble(run)?.phase,'failed')
})

test('a dispatched legacy message cannot be retried while its history is still missing',async t=>{
  const run=await interruptedDelivery(t,undefined,false)
  await run.recover()
  run.setSnapshot({queueSnapshot:{dispatchClientId:'local'}})
  assert.equal(await run.queue.retryDeliveryWithCheck('a','a-session','local'),false)
  assert.deepEqual(run.sent,[])
  assert.equal(deliveryBubble(run)?.deliveryUnconfirmed,true)
})
test('a history miss stays manual after reopening even when the new connection supports receipts',async t=>{
  const run=await interruptedDelivery(t,undefined,false)
  await run.recover()
  const next=await reviewedQueue('unknown',run.files)
  t.after(()=>next.queue.clearAll())
  next.queue.activateSession('a','a-session')
  await next.queue.resyncDevice('a')
  assert.deepEqual(next.sent,[])
  assert.equal(deliveryBubble(next)?.deliveryUnconfirmed,true)
  assert.equal(deliveryBubble(next)?.deliveryRetryAllowed,false)
})

test('a receipt capable host omitting the requested receipt never authorizes replay',async t=>{
  const run=await interruptedDelivery(t,'omitted')
  await run.recover()
  assert.deepEqual(run.sent,[])
  assert.equal(deliveryBubble(run)?.phase,'connection-waiting')
})
test('a host without direct history lookup can show an unconfirmed bubble but a partial view never authorizes replay',async t=>{
  const run=await interruptedDelivery(t,undefined)
  let reads=0
  run.queue.refreshSettlingHistory=async()=>{reads++;return true}
  run.setHistory(Promise.reject(new Error('[CHANNEL_NOT_ALLOWED] unsupported')))
  await run.recover()
  assert.equal(reads,1)
  assert.deepEqual(run.sent,[])
  assert.equal(deliveryBubble(run)?.deliveryUnconfirmed,true)
  run.setHistory(Promise.reject(new Error('[CHANNEL_NOT_ALLOWED] unsupported')))
  assert.equal(await run.queue.retryDeliveryWithCheck('a','a-session','local'),false)
  assert.deepEqual(run.sent,[])
})

for(const save of [true,false])test('legacy recovery after '+(save?'saving':'cancelling')+' a connection-waiting edit stays manual',async t=>{
  const run=await interruptedDelivery(t,undefined)
  const lease=new QueueEditLease('edit')
  await run.queue.setEditLock('a','a-session','local',true,lease)
  await run.recover()
  assert.deepEqual(run.sent,[])
  if(save){
    const doc=Object.assign(new SerializedComposerDocument(),{text:'edited'})
    await run.queue.updateDocument('a','a-session','local',doc,[],[])
  }
  await run.queue.setEditLock('a','a-session','local',false,lease)
  await new Promise(resolve=>setImmediate(resolve))
  assert.deepEqual(run.sent,[])
  assert.equal(deliveryBubble(run)?.deliveryUnconfirmed,true)
  assert.equal(deliveryBubble(run)?.text,save?'edited':'draft')
})

for(const code of ['IPC_ERROR','NOT_FOUND']) for(const subject of ['Message','Session']){
  test('legacy lookup '+code+' '+subject+' missing only releases a proven missing message',async t=>{
    const run=await interruptedDelivery(t,undefined)
    run.setHistory({error:{code,message:'[NOT_FOUND] '+subject+' 不存在'}})
    await run.recover()
    assert.deepEqual(run.sent,[])
    assert.equal(deliveryBubble(run)?.phase,subject==='Message'?'failed':'connection-waiting')
    if(subject==='Message'){
      assert.equal(await run.queue.retryDeliveryWithCheck('a','a-session','local'),true)
      assert.deepEqual(run.sent,['local'])
    }
  })
}
for(const ids of [['a','b'],['a','b','c']])test('a late send failure preserves creation order for '+ids.length+' messages',async t=>{
  const run=await reviewedQueue('unknown')
  t.after(()=>run.queue.clearAll())
  const requests=ids.map(()=>relayRequest())
  const pending=[]
  for(const [i,id] of ids.entries()){
    if(ids.length===2&&i===1)run.offline()
    run.holdNextSend(requests[i].result)
    pending.push(run.queue.enqueueText('a',run.session,id,[],id))
  }
  if(ids.length===3)run.offline()
  else requests[1].answer()
  for(const index of ids.length===3?[2,0,1]:[0]){
    requests[index].unreachable()
    await pending[index]
  }
  await Promise.all(pending)
  run.holdNextSend(undefined)
  await run.recover()
  assert.deepEqual(run.sent,ids)
})
for(const offlineFirst of [true,false])test('a legacy manual retry never written, offline first '+offlineFirst,async t=>{
  const run=await interruptedDelivery(t,undefined)
  await run.recover()
  assert.equal(deliveryBubble(run)?.deliveryUnconfirmed,true)
  const retry=relayRequest()
  run.holdNextSend(retry.result)
  const sending=run.queue.retryDeliveryWithCheck('a','a-session','local').catch(()=>false)
  await new Promise(resolve=>setImmediate(resolve))
  assert.deepEqual(run.writes,['local','local'])
  if(offlineFirst)run.offline()
  retry.unreachable()
  await sending
  if(!offlineFirst)run.offline()
  run.holdNextSend(undefined)
  assert.equal(deliveryBubble(run)?.deliveryUnconfirmed,true)
  assert.equal(run.queue.describePendingDeletion('a','a-session','local')?.effect,'local')
  await run.recover()
  assert.deepEqual(run.sent,[])
  assert.equal(deliveryBubble(run)?.deliveryUnconfirmed,true)
  assert.equal(await run.queue.retryDeliveryWithCheck('a','a-session','local'),true)
  assert.deepEqual(run.sent,['local'])
})

for(const mode of ['receipt','legacy','retry','delete'])test('offline before link accepts enqueue '+mode,async t=>{
  const run=mode==='retry'?await interruptedDelivery(t,undefined):await reviewedQueue(mode==='receipt'?'unknown':undefined)
  t.after(()=>run.queue.clearAll())
  if(mode==='retry')await run.recover()
  const gate={started:Promise.withResolvers(),done:Promise.withResolvers()}
  run.waitLink(gate)
  const count=run.writes.length
  const send=mode==='retry'?run.queue.retryDeliveryWithCheck('a','a-session','local').catch(()=>false):
    run.queue.enqueueText('a',run.session,'draft',[],'local')
  await gate.started.promise
  run.offline()
  gate.done.resolve()
  await send
  assert.equal(run.writes.length,count)
  assert.equal(deliveryBubble(run)?.phase,mode==='retry'?'failed':'connection-waiting')
  if(mode==='delete'||mode==='retry'){
    const removal=run.queue.describePendingDeletion('a','a-session','local')
    assert.equal(removal.effect,'local')
    if(mode==='delete')await run.queue.confirmPendingDeletion(removal,()=>true)
  }
  await run.recover()
  assert.deepEqual(run.sent,mode==='receipt'?['local']:[])
  assert.equal(deliveryBubble(run)?.phase,mode==='receipt'?'queued':mode==='delete'?undefined:'failed')
})

test('restored projections preserve missing fields, clear explicit empty batches and skip without sending',async t=>{
  const run=await reviewedQueue()
  t.after(()=>run.queue.clearAll())
  const state=()=>run.queue.getProjection('a-session','a')
  const push=data=>run.queue.handleProjectionPush({sessionId:'a-session',pendingQueue:[],...data},'a')
  push({restoredQuestionClientIds:['q'],restoredQuestionBatch:'batch'})
  push({})
  assert.deepEqual(state().restoredQuestionClientIds,['q'])
  assert.equal(state().restoredQuestionBatch,'batch')
  push({restoredQuestionClientIds:[]})
  assert.deepEqual(state().restoredQuestionClientIds,[])
  push({restoredQuestionClientIds:['q'],restoredQuestionBatch:'batch'})
  const ops=[]
  run.queue.invoke=async(_,channel,args)=>{ops.push([channel,...args]);return true}
  await run.queue.dismissRestored('a','a-session','batch')
  assert.deepEqual(ops,[['agent-island:completion-action','a-session','dismiss-restored-questions','batch']])
  assert.deepEqual(state().restoredQuestionClientIds,[])
})
for(const mode of ['sent','stale','steer','pause']) test('restored question submission '+mode+' rechecks and never sends twice',async t=>{
  const run=await reviewedQueue()
  t.after(()=>run.queue.clearAll())
  const snapshot={sessionId:'a-session',pendingQueue:[],restoredQuestionClientIds:['q'],queuePaused:mode==='pause'}
  run.queue.handleProjectionPush(snapshot,'a')
  const writes=[]
  run.queue.invoke=async(_,channel,args)=>{
    if(channel==='maker:input:get-projection')return mode==='stale'?{...snapshot,restoredQuestionClientIds:[]}:snapshot
    writes.push([channel,...args])
    if(mode==='steer')return true
    return {...snapshot,restoredQuestionClientIds:[]}
  }
  const submit=()=>run.queue.answerRestored('a',run.session,'q','reply','visible','late',mode==='steer')
  await Promise.all([submit(),submit()])
  run.queue.handleProjectionPush(snapshot,'a')
  assert.deepEqual(run.queue.getProjection('a-session','a').restoredQuestionClientIds,[])
  await submit()
  assert.deepEqual(writes.map(w=>w[0]),mode==='stale'?[]:mode==='steer'?['maker:input:steer']:mode==='pause'?['maker:input:enqueue','maker:input:resume']:['maker:input:enqueue'])
  if(writes.length){
    assert.equal(writes[0][2].text,'late')
    assert.equal(writes[0][2].chatMessage.content,'visible')
    assert.equal(writes[0][2].createOpts.planMode,false)
    assert.equal(writes[0][3].restoredQuestion,true)
  }
})
for(const mode of ['unwritten','unknown','stale','resume'])test('restored answer retains the draft until confirmed '+mode,async t=>{
  const run=await reviewedQueue()
  t.after(()=>run.queue.clearAll())
  const snapshot={sessionId:'a-session',pendingQueue:[],restoredQuestionClientIds:['q'],queuePaused:mode==='resume'}
  run.queue.handleProjectionPush(snapshot,'a')
  const writes=[]
  let reads=0
  run.queue.invoke=async(_,channel,args)=>{
    if(channel==='maker:input:get-projection'){reads++;return snapshot}
    if(channel==='maker:input:resume')throw Error('timeout')
    if(channel==='maker:input:steer'){
      run.queue.handleProjectionPush({...snapshot,restoredQuestionClientIds:[]},'a')
      return false
    }
    writes.push(args[1].clientId)
    if(writes.length===1 && mode==='unknown')throw Error('timeout')
    if(writes.length===1 && mode==='unwritten')throw new DlError('NOT_CONNECTED','offline',false)
    return {...snapshot,restoredQuestionClientIds:[]}
  }
  const submit=()=>run.queue.answerRestored('a',run.session,'q','reply','visible','late',mode==='stale')
  assert.equal(await submit(),{unwritten:'refused',unknown:'unconfirmed',stale:'stale',resume:'sent'}[mode])
  if(mode==='unknown'||mode==='unwritten'){
    assert.deepEqual(writes,['reply'])
    assert.deepEqual(run.queue.getProjection('a-session','a').restoredQuestionClientIds,['q'])
    assert.equal(await submit(),'sent')
    assert.equal(reads,2)
    assert.deepEqual(writes,['reply','reply'])
  }
  assert.deepEqual(run.queue.getProjection('a-session','a').restoredQuestionClientIds,[])
})

for(const version of ['unknown',undefined])for(const action of ['stop','flash'])test('online recovery after link '+action+' '+(version?'receipt':'legacy'),async t=>{
  const run=await reviewedQueue(version)
  t.after(()=>run.queue.clearAll())
  const gate={started:Promise.withResolvers(),done:Promise.withResolvers()}
  run.waitLink(gate)
  const first=run.queue.enqueueText('a',run.session,'draft',[],'local')
  await gate.started.promise
  if(action==='stop')await run.queue.stop('a','a-session')
  else {run.offline();await run.recover()}
  gate.done.resolve()
  await first
  run.waitLink(undefined)
  await run.queue.enqueueText('a',run.session,'another',[],'second')
  await new Promise(resolve=>setImmediate(resolve))
  assert.deepEqual(run.writes,version?['local','second']:['second'])
  assert.deepEqual(run.sent,run.writes)
  assert.equal(deliveryBubble(run,'second')?.phase,'queued')
  assert.equal(deliveryBubble(run)?.phase,version?'queued':'failed')
  if(!version)assert.equal(deliveryBubble(run)?.deliveryUnconfirmed,true)
})

function paneStores() {
  const {MessageStore,InteractionStore,parseMessage,parseHistoryProjection}=build(['core/tasks/ModelSpeed','core/tasks/TaskModels','core/messages/RemoteReadRetries',
    'core/messages/HistoryWindowCoverage','core/messages/HistoryWorkPresentation','core/messages/HistoryViewAdapter','core/messages/ToolPresentationHints','core/messages/MessageRetentionPolicy','core/messages/GenerationStatus','core/interactions/InteractionStore','core/messages/MessageStore'].map(path=>clean(read(path))).join('\n'),{
    SnapshotReadPool:class {},HostTurnTracker:class {},DlInvokeOptions:class {},unwrapInvokeResult:env=>env.payload.result,
    sessionTopic:id=>'session:'+id,hilog:{info(){},debug(){},warn(){}},invokePhysicalPeerId:x=>x,
  },'MessageStore,InteractionStore,parseMessage,parseHistoryProjection')
  const messages=new MessageStore({async flush(){}})
  const queue=new InputQueueStore(),interactions=new InteractionStore()
  const calls=[]
  let listening=false
  Object.assign(messages,{parseTestRow:parseMessage,parseTestProjection:parseHistoryProjection,client:{connectionIdentity:()=>'link',
    async subscribe(){calls.push('subscribe');listening=true},
    async unsubscribe(){calls.push('unsubscribe');listening=false},getStatus:()=> 'online'},
    hydrateCachedMessagesIfEmpty(){},persistSessionMessages(){},loadInitial:async()=>true,scheduleHistoryHeal(){},
    refreshSessionRunningState(){},healSessionHistory:async()=>{},historySyncedForRead:()=>true,
    compactSessionWindowOnLeave(){calls.push('compact')},evictInactiveSessionCaches(){calls.push('evict')}})
  const sessionId='task',device='pc'
  const open=async owner=>{
    queue.activateSession(device,sessionId,owner)
    interactions.activateSession(device,sessionId,owner)
    await messages.openSession(device,sessionId,owner)
  }
  const close=async owner=>{
    queue.deactivateSession(device,sessionId,owner)
    interactions.deactivateSession(device,sessionId,owner)
    await messages.closeSession(sessionId,device,owner)
  }
  const push=()=>{
    if(!listening)return
    messages.handleSessionPush(device,'local-db:messages:created',{sessionId,message:{id:'next',sessionId,role:'user',content:{text:'next'},createdAt:1000}})
    messages.handleSessionPush(device,'local-db:sessions:activity',{sessionId,phase:'running'})
    queue.handleProjectionPush({sessionId,pendingQueue:[queuedRow({clientId:'queued',text:'queued'})]},device)
    interactions.handleInteractionRequest({sessionId,request:{kind:'permission',requestId:'approve'}},device)
  }
  return {messages,queue,interactions,open,close,push,calls,disconnect:()=>{listening=false}}
}

for(const order of ['ABa','AaB','ABaAa','ABCac','ABRa','AABaa','ABb','AABa'])test('live task pane ownership '+order,async()=>{
  const {open,close,messages,queue,interactions,push,calls}=paneStores()
  for(const step of order){
    if(step==='R'){
      messages.invalidateLiveTailTrust()
      await messages.resubscribeAndHeal('pc','task')
    }else{
      if(step===step.toUpperCase()) await open(step)
      else await close(step.toUpperCase())
    }
  }
  push()
  assert.deepEqual(messages.getMessages('task','pc').map(row=>row.id),['next'])
  assert.equal(messages.isSessionRunning('task','pc'),true)
  assert.equal(queue.getBubbles('task','pc')[0]?.clientId,'queued')
  assert.equal(interactions.getPending('task','pc')[0]?.requestId,'approve')
  assert.equal(queue.activeTargets.size,1)
  assert.equal(interactions.activeTargets.size,1)
  assert.equal(calls.filter(x=>x==='subscribe').length,['AaB','ABRa'].includes(order)?2:1)
  assert.equal(calls.filter(x=>x==='compact').length,order==='AaB'?1:0)
  await close(order==='ABb'?'A':'B')
  assert.equal(messages.isSessionOpen('task','pc'),false)
  assert.equal(queue.activeTargets.size+interactions.activeTargets.size,0)
  assert.deepEqual(calls.slice(-3),['unsubscribe','compact','evict'])
})

for(const leave of [false,true])test('live task pane after remote control is reenabled, first pane leaves '+leave,async()=>{
  const {open,close,messages,queue,interactions,calls,push,disconnect}=paneStores()
  await open('A')
  await open('B')
  const received=[[],[]]
  const stop=received.map(rows=>messages.onChanged(()=>{
    if(messages.getMessages('task','pc').length)rows.push('next')
  }))
  const revoked=extract('core/AppServices',"      if (reason === 'revoked') {",'      this.modulePushListeners.forEach')
  const {revoke}=build("function revoke(deviceId,reason){"+revoked+"}",{hilog:{warn(){}},DOMAIN:0,TAG:''},'revoke')
  disconnect()
  revoke.call({messages,interactions,inputQueue:queue,pendingTaskReads:new Map(),invalidateUsageDevice(){}},'pc','revoked')
  if(leave){stop[0]();await close('A')}
  await messages.resubscribeAndHeal('pc','task')
  push()
  assert.equal(received[0].length>0,!leave)
  assert.equal(received[1].length>0,true)
  assert.equal(calls.filter(x=>x==='subscribe').length,2)
  if(!leave)await close('A')
  await close('B')
  assert.equal(calls.filter(x=>x==='unsubscribe').length,1)
})

test('offline bubbles stay editable in place, send only edits and forget locally deleted messages',async t=>{
  const run=await reviewedQueue('not-received')
  t.after(()=>run.queue.clearAll())
  run.offline()
  for(const id of ['first','second','third'])await run.queue.enqueueText('a',run.session,id,[],id)
  const source=read('pages/TaskPage')
  const click=extract('pages/TaskPage',"      if (!this.isCreationBlockingRemoteOps()\n        && (item.phase === 'queued'",'\n    })')
  const refresh=source.slice(source.indexOf('    if (this.selectedQueueClientId && !this.queueBubbles.some'),source.indexOf('    this.reconcileMessageEdit();',source.indexOf('    if (this.selectedQueueClientId && !this.queueBubbles.some')))
  const {Page}=build('class Page {'+methods('pages/TaskPage',['queueActionBlocked','canDeletePendingInput'])+'\ntap(item){'+click+'}\nrefresh(){'+refresh+'}}',
    {AppServices:{instance:{inputQueue:run.queue}}},'Page')
  const rows=()=>run.queue.getBubbles('a-session','a')
  const page=Object.assign(new Page(),{deviceId:'a',sessionId:'a-session',queueBubbles:rows(),remoteControlsUnavailable:true,
    queueInteractionLocked:false,isCreationBlockingRemoteOps:()=>false})
  assert.deepEqual(page.queueBubbles.map(x=>x.phase),['connection-waiting','connection-waiting','connection-waiting'])
  for(const item of page.queueBubbles){
    page.tap(item)
    page.refresh()
    assert.equal(page.selectedQueueClientId,item.clientId)
    assert.ok(!page.queueActionBlocked()&&page.canDeletePendingInput(item))
    assert.ok(run.queue.editableConnectionInput('a','a-session',item.clientId))
  }
  page.queueBubbles=[{phase:'sending',clientId:'third'}]
  page.refresh()
  assert.equal(page.selectedQueueClientId,'')
  const lease=new QueueEditLease('lease')
  await run.queue.setEditLock('a','a-session','first',true,lease)
  await run.queue.updateDocument('a','a-session','first',Object.assign(new SerializedComposerDocument(),{text:'edited'}),[],[])
  await run.queue.setEditLock('a','a-session','first',false,lease)
  assert.deepEqual(rows().map(x=>x.text),['edited','second','third'])
  await run.queue.confirmPendingDeletion(run.queue.describePendingDeletion('a','a-session','second'),()=>true)
  await run.recover()
  assert.deepEqual(run.sent,['first','third'])
  assert.equal(rows().find(x=>x.clientId==='first')?.text,'edited')
  assert.deepEqual(run.sentText,['edited','third'])
  const upload=uploadFixture()
  run.queue.adoptUploads('a',run.session,new SerializedComposerDocument(),'upload',upload.batch)
  await run.queue.enqueueText('a',run.session,'following',[],'following')
  page.queueBubbles=rows()
  const follower=rows().find(item=>item.clientId==='following')
  assert.equal(follower.phase,'previous-waiting')
  page.tap(follower)
  page.refresh()
  assert.equal(page.selectedQueueClientId,'following')
  assert.ok(!page.queueActionBlocked()&&page.canDeletePendingInput(follower))
  upload.finish()
})

test('projected history merges a delayed tool and its authoritative detail before the answer on reentry',async()=>{
  const {messages,open,close}=paneStores()
  await open('page')
  const start=Date.parse('2026-12-30T02:00:00Z')
  const row=(id,role,offset)=>({id,clientId:id,sessionId:'task',role,content:{text:id},createdAt:new Date(start+offset).toISOString()})
  const user=row('user','user',0),answer=row('answer','assistant',90000),next=row('next','user',153000)
  const call={...row('use','tool_use',85000),toolUseId:'call',content:{toolName:'Bash',input:{command:'echo step'}}}
  const summary={key:'work',startedAtMs:start,endedAtMs:start+89000,firstMessageId:'use',lastMessageId:'result',revision:'1'}
  messages.materializeStreamingProjection('task',{createdAt:new Date(start+91000).toISOString(),text:'',
    tools:[{toolName:'Bash',input:call.content.input,toolUseId:'call',settled:true,hints:{}}]})
  messages.invalidateLiveTailTrust()
  const details=[call,{...row('result','tool_result',86000),toolUseId:'call'}].map(messages.parseTestRow)
  const snapshot=()=>({projected:true,projectionPatchRevision:0,projectionLease:messages.snapshotIdentity('pc','task'),
    hasMore:false,authorityRevision:-1,items:messages.parseTestProjection({version:1,items:[
      {type:'messages',messages:[user]},{type:'work',summary},{type:'messages',messages:[answer,next]}]},'task').messages})
  messages.applyLatestWindow('task',snapshot())
  assert.ok(messages.getMessages('task','pc').some(row=>row.id==='streaming-tool-call'))
  for(let i=0;i<2;i++){
    await close('page')
    await open('page')
    messages.historyDetailBodies.set(messages.historyDetailKey('pc','task','history-work:work'),details)
    const merged=messages.applyLatestWindow('task',snapshot())
    assert.deepEqual(merged.filter(row=>row.role==='tool_use').map(row=>row.id),['use'])
    assert.deepEqual(merged.slice(-2).map(row=>row.id),['answer','next'])
  }
})

test('opening the selected workspace task and returning leaves its pane subscribed',async()=>{
  const {open,close,push,messages,calls}=paneStores()
  const buttons=[]
  const {Page}=build('class Page {'+methods('pages/TaskPage',['partnerSelection','workspaceTarget','openWorkspaceTask','panelHeaderLeading'])+'}',
    {UiIconButton:button=>buttons.push(button),$r:value=>value,FLOATING_GLASS_LEVEL:2},'Page')
  const target={deviceId:'pc',sessionId:'task'}
  let routed
  const page=Object.assign(new Page(),{aux:{content:'workspace'},sideBySide:()=>true,label:key=>key,
    partnerTabs:()=>[target],getUIContext:()=>({getRouter:()=>({pushUrl:({params})=>{
      assert.deepEqual(params,{...target,nestedTask:true})
      routed=open('route')
      return routed
    }})})})
  await open('pane')
  page.panelHeaderLeading()
  assert.equal(buttons.length,1)
  buttons[0].onAction()
  await routed
  await close('route')
  push()
  assert.equal(messages.getMessages('task','pc')[0].id,'next')
  assert.deepEqual(calls,['subscribe'])
  await close('pane')
})
for(const timeout of [false,true])test('timeout='+timeout+' offline edit and deletion keep the live session subscribed and allow the second queue projection to settle',async t=>{
  let accepted=false
  const run=await reviewedQueue(id=>accepted && id==='first'?'accepted':'not-received')
  const {messages,calls,disconnect}=paneStores()
  const device='a',sessionId='a-session'
  const rows=()=>run.queue.getBubbles(sessionId,device)
  const healed=[]
  messages.healSessionHistory=async(d,id)=>{healed.push([d,id])}
  await messages.openSession(device,sessionId,'pane')
  run.queue.activateSession(device,sessionId,'pane')
  t.after(async()=>{run.queue.clearAll();await messages.closeSession(sessionId,device,'pane')})
  const first=timeout?'second':'first',removed=timeout?'third':'second'
  if(timeout){
    const pending=Promise.withResolvers()
    run.holdNextSend(pending.promise)
    const sending=run.queue.enqueueText(device,run.session,'first',[],'first')
    await new Promise(setImmediate)
    assert.deepEqual(run.writes,['first'])
    pending.reject(new DlError('INVOKE_TIMEOUT','invoke timeout',true))
    await sending.catch(()=>{})
    run.holdNextSend(undefined)
    assert.equal(rows()[0]?.phase,'failed')
  }
  disconnect()
  messages.invalidateOwnerLiveTailTrust()
  run.offline()
  for(const id of (timeout?['second','third']:['first','second','third']))await run.queue.enqueueText(device,run.session,id,[],id)
  const lease=new QueueEditLease('lease')
  await run.queue.setEditLock(device,sessionId,first,true,lease)
  await run.queue.updateDocument(device,sessionId,first,Object.assign(new SerializedComposerDocument(),{text:'edited'}),[],[])
  await run.queue.setEditLock(device,sessionId,first,false,lease)
  await run.queue.confirmPendingDeletion(run.queue.describePendingDeletion(device,sessionId,removed),()=>true)
  accepted=timeout
  messages.resubscribeAll(true)
  await run.recover()
  assert.equal(messages.subscriptionAckedSessions.has(sessionId),true)
  assert.deepEqual(run.sentText,timeout?['edited']:['edited','third'])
  assert.deepEqual(calls,['subscribe','subscribe'])
  assert.deepEqual(healed,[[device,sessionId]])
  const confirmed=new Set()
  const received=timeout?['first',...run.sent]:run.sent
  for(const id of received){
    const pendingQueue=id==='first'?[queuedRow({clientId:timeout?'second':'third',text:timeout?'edited':'third'})]:[]
    run.queue.handleProjectionPush({sessionId,pendingQueue},device)
    confirmed.add(id)
    run.queue.setDeliveredClientIds(sessionId,confirmed,device)
    messages.handleSessionPush(device,'local-db:messages:created',{sessionId,message:{id,sessionId,role:'assistant',content:{text:id},createdAt:1000+confirmed.size}})
  }
  assert.deepEqual(messages.getMessages(sessionId,device).map(row=>row.id),received)
  assert.deepEqual(rows(),[])
})
test('presence restores the selectable directory after a device rejoins',()=>{
 const {tasks,presence}=setup()
 tasks.confirmedDirectory=new Set(['a'])
 tasks.removedDevices.add('b')
 presence('b',true,true)
 assert.equal(tasks.confirmedDirectory.has('b'),true)
 assert.equal(tasks.removedDevices.has('b'),false)
})

test('a delayed subscription failure from the half-open link cannot clear a newer acknowledgment or owner',async()=>{
  const {messages,open,close,push,calls,disconnect}=paneStores()
  const old=Promise.withResolvers()
  const subscribe=messages.client.subscribe
  messages.client.subscribe=()=>old.promise
  await open('pane')
  disconnect()
  messages.invalidateOwnerLiveTailTrust()
  messages.client.subscribe=subscribe
  await messages.resubscribeAndHeal('pc','task')
  old.reject(new DlError('INVOKE_TIMEOUT','invoke timeout',true))
  await new Promise(setImmediate)
  assert.equal(messages.subscriptionAckedSessions.has('task'),true)
  assert.deepEqual([...messages.sessionOwners.get('task')],['pane'])
  push()
  assert.deepEqual(messages.getMessages('task','pc').map(row=>row.id),['next'])
  assert.deepEqual(calls,['subscribe'])
  await close('pane')
})

test('a peer close invalidates the old acknowledgment and reopening restores the active topic once',async()=>{
 const {messages,open,close,calls,push,disconnect}=paneStores()
 let reads=0
 messages.healSessionHistory=async()=>{reads++}
 await open('pane')
 disconnect()
 push()
 assert.equal(messages.getMessages('task','pc').length,0)
 const closed=extract(appPath,"      if (reason === 'revoked') {",'      this.modulePushListeners.forEach')
 const {onClose}=build('function onClose(deviceId,reason){'+closed+'}',{},'onClose')
 onClose.call({messages,sessionSubscribedDevices:new Set(['pc'])},'pc','user')
 assert.equal(messages.subscriptionAckedSessions.has('task'),false)
 messages.recoverPeerReads('pc',true)
 await new Promise(setImmediate)
 messages.recoverPeerReads('pc',true)
 push()
 assert.deepEqual(calls,['subscribe','subscribe'])
 assert.equal(reads,1)
 assert.equal(messages.getMessages('task','pc').length,1)
 await close('pane')
})

test('a silently dropped subscription heals once after acceptance, unless a push or departure intervenes',async t=>{
 t.mock.timers.enable({apis:['setTimeout']})
 for(const action of ['silent','push','leave','background']){
   const {messages,open,close,calls,push,disconnect}=paneStores()
   let reads=0,queue=0
   messages.healSessionHistory=async()=>{reads++}
   messages.refreshInputProjection=()=>{queue++}
   await open('pane')
   if(action==='silent')disconnect()
   const inputQueue=new InputQueueStore()
   const bind=extract(appPath,'this.inputQueue.onInputAccepted(', '    this.interactions.setLinkOpener')
   Function(stripTypeScriptTypes(bind)).call({messages,inputQueue,unarchiveAfterSend(){},newSessionCreations:{noteInputAccepted(){}}})
   inputQueue.acceptedListeners[0]('pc','task','a')
   inputQueue.acceptedListeners[0]('pc','task','b')
   if(action==='push')push()
   if(action==='leave')await close('pane')
   if(action==='background')messages.setForeground(false)
   t.mock.timers.tick(60000)
   await new Promise(setImmediate)
   t.mock.timers.tick(60000)
   await new Promise(setImmediate)
   const expected=action==='silent'?1:0
   assert.deepEqual([calls.filter(c=>c==='subscribe').length,reads,queue],[1+expected,expected,expected])
   if(action==='silent'){push();assert.equal(messages.getMessages('task','pc').length,1)}
   if(action!=='leave')await close('pane')
 }
})

test('reopening one device restores its list once and leaves other subscriptions untouched',()=>{
 const {DeviceSubscriptions}=build('class DeviceSubscriptions {'+methods(appPath,['restoreDeviceSubscription','ensureSessionSubscription','sessionSubscriptionStillNeeded','syncSessionSubscriptions'])+'}',{},'DeviceSubscriptions')
 const calls=[]
 const subscriptions=Object.assign(new DeviceSubscriptions(),{
   taskAccountTransition:{active:false},client:{getStatus:()=> 'online'},tasks:{deviceList:['a','b'].map(deviceId=>({deviceId,online:true,remoteControlEnabled:true}))},
   sessionSubscribedDevices:new Set(['b']),sessionSubscriptionOperations:new Map(),sessionSubscriptionGeneration:1,sessionSubscriptionRetryTimers:new Map(),
   subscribeSessions:device=>calls.push(device)
 })
 subscriptions.restoreDeviceSubscription('a')
 subscriptions.restoreDeviceSubscription('a')
 subscriptions.syncSessionSubscriptions()
 assert.deepEqual(calls,['a'])
 assert.deepEqual([...subscriptions.sessionSubscribedDevices],['b'])
})

function taskPushReceiver(messages){
  const {Receiver}=build(paths.map(path=>clean(read(path))).join('\n')+'\nclass Receiver {\n'+methods(appPath,['dispatchPush'])+'\n}',
    {PROJECT_ALIASES_CHANGED:'project-alias',DRAFT_CHANGED:'draft'},'Receiver')
  return Object.assign(new Receiver(),{messages,acceptTaskReadActivity:()=>true,tasks:{handleSessionsPush(){}},
    isSharedTaskPeer:()=>false,inputQueue:{handleProjectionPush(){}}})
}

test('only pushes for the accepted session on the right computer stop silence recovery',async t=>{
 t.mock.timers.enable({apis:['setTimeout']})
 const {messages,open,close,calls}=paneStores()
 await open('pane')
 const receiver=taskPushReceiver(messages)
 const push=(pc,id)=>receiver.dispatchPush(pc,'maker:input:projection',{sessionId:id,pendingQueue:[]})
 messages.inputAccepted('pc','task')
 push('other','task')
 push('pc','other')
 t.mock.timers.tick(9999)
 assert.deepEqual(calls,['subscribe'])
 t.mock.timers.tick(1)
 await new Promise(setImmediate)
 assert.deepEqual(calls,['subscribe','subscribe'])
 messages.inputAccepted('pc','task')
 push('pc','task')
 t.mock.timers.tick(60000)
 await new Promise(setImmediate)
 assert.deepEqual(calls,['subscribe','subscribe'])
 await close('pane')
})

test('reopened and silently lost task subscriptions restore both unanswered questions and approvals',async t=>{
 t.mock.timers.enable({apis:['setTimeout']})
 for(const silent of [false,true]){
  const {messages,interactions,open,close,disconnect}=paneStores()
  const reads=[]
  interactions.attach({connectionIdentity:()=> 'new',getStatus:()=> 'online',async invoke(device,opts){
   reads.push([device,opts.channel,...opts.args])
   return {payload:{ok:true,result:['permission','ask_user_question'].map(kind=>({request:{kind,requestId:kind}}))}}
  }})
  const inputQueue={refresh:(device,id)=>reads.push([device,'projection',id])}
  const bind=extract(appPath,'this.messages.refreshInputProjection =','    this.inputQueue.onInputAccepted(')
  Function(stripTypeScriptTypes(bind)).call({messages,inputQueue,interactions})
  await open('pane')
  disconnect()
  if(silent){
   messages.inputAccepted('pc','task')
   t.mock.timers.tick(10000)
  }else{
   messages.interruptPeerSubscriptions('pc')
   messages.recoverPeerReads('pc',true)
  }
  await new Promise(setImmediate)
  assert.deepEqual(interactions.getPending('task','pc').map(item=>item.kind),['permission','ask_user_question'])
  assert.deepEqual(reads,[['pc','projection','task'],['pc','maker:get-pending-interactions','task']])
  await close('pane')
 }
})

test('D1 keeps the main connection online while missed delivery and edited offline input recover without a task push',async t=>{
  t.mock.timers.enable({apis:['setTimeout']})
  const run=await reviewedQueue('unknown')
  const {messages,calls,disconnect}=paneStores()
  const device='a',id=run.session.id,inputQueue=run.queue
  const accepted=[],healed=[],topics=[]
  const subscribe=messages.client.subscribe
  messages.client.subscribe=async(peer,names)=>{topics.push(...names);await subscribe(peer,names)}
  messages.healSessionHistory=async(peer,session)=>{healed.push([peer,session])}
  const bind=extract(appPath,'this.inputQueue.onInputAccepted(', '    this.interactions.setLinkOpener')
  Function(stripTypeScriptTypes(bind)).call({messages,inputQueue,unarchiveAfterSend(){},newSessionCreations:{noteInputAccepted(){}}})
  const late=Promise.withResolvers()
  let stale
  inputQueue.onInputAccepted((peer,session,key)=>{
    accepted.push(key)
    if(key==='first'){
      run.holdRead(late.promise)
      stale=inputQueue.refresh(peer,session)
    }
  })
  messages.refreshInputProjection=(peer,session)=>inputQueue.refresh(peer,session)
  await messages.openSession(device,id,'pane')
  inputQueue.activateSession(device,id,'pane')
  t.after(async()=>{inputQueue.clearAll();await messages.closeSession(id,device,'pane')})
  await inputQueue.refresh(device,id)
  disconnect()
  const pending=Promise.withResolvers()
  run.holdNextSend(pending.promise)
  const first=inputQueue.enqueueText(device,run.session,'first',[],'first')
  await new Promise(setImmediate)
  pending.reject(new DlError('INVOKE_TIMEOUT','invoke timeout',true))
  await assert.rejects(first)
  run.holdNextSend(undefined)
  assert.equal(inputQueue.getBubbles(id,device)[0].phase,'failed')
  run.offline()
  for(const key of ['second','third'])await inputQueue.enqueueText(device,run.session,key,[],key)
  const lease=new QueueEditLease('lease')
  await inputQueue.setEditLock(device,id,'second',true,lease)
  await inputQueue.updateDocument(device,id,'second',Object.assign(new SerializedComposerDocument(),{text:'edited'}),[],[])
  await inputQueue.setEditLock(device,id,'second',false,lease)
  await inputQueue.confirmPendingDeletion(inputQueue.describePendingDeletion(device,id,'third'),()=>true)
  await run.recover()
  assert.deepEqual(run.sentText,['first','edited'])
  assert.deepEqual(accepted,['first','second'])
  late.resolve()
  assert.equal(await stale,false)
  assert.equal(inputQueue.getBubbles(id,device).find(row=>row.clientId==='second')?.phase,'queued')
  assert.equal(messages.subscriptionAckedSessions.has(id),true)
  assert.deepEqual(calls,['subscribe'])
  const reads=run.reads()
  run.setProjection([])
  t.mock.timers.tick(9999)
  await new Promise(setImmediate)
  assert.deepEqual(topics,['session:'+id])
  t.mock.timers.tick(1)
  await new Promise(setImmediate)
  assert.deepEqual(topics,['session:'+id,'session:'+id])
  assert.deepEqual(healed,[[device,id]])
  assert.equal(run.reads(),reads+1)
  assert.deepEqual(inputQueue.getProjection(id,device).pendingQueue,[])
  t.mock.timers.tick(120000)
  await new Promise(setImmediate)
  assert.deepEqual(calls,['subscribe','subscribe'])
  assert.deepEqual(run.writes,['first','first','second'])
})

test('a sessions list activity after acceptance cannot prove that the individual task subscription survived',async t=>{
  t.mock.timers.enable({apis:['setTimeout']})
  const {messages,open,close,calls,disconnect}=paneStores()
  const receiver=taskPushReceiver(messages)
  await open('pane')
  disconnect()
  messages.inputAccepted('pc','task')
  receiver.dispatchPush('pc','local-db:sessions:activity',{sessionId:'task',phase:'running'})
  assert.equal(messages.isSessionRunning('task','pc'),true)
  t.mock.timers.tick(10000)
  await new Promise(setImmediate)
  assert.deepEqual(calls,['subscribe','subscribe'])
  messages.inputAccepted('pc','task')
  receiver.dispatchPush('pc','maker:input:projection',{sessionId:'task',pendingQueue:[]})
  t.mock.timers.tick(10000)
  await new Promise(setImmediate)
  assert.deepEqual(calls,['subscribe','subscribe'])
  await close('pane')
})
