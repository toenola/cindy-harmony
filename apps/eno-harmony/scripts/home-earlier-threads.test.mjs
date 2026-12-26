import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { stripTypeScriptTypes } from 'node:module'
import test from 'node:test'
import * as homeActions from '../entry/src/main/ets/core/tasks/homeActions.js'

const read = path => readFileSync(new URL('../entry/src/main/ets/' + path + '.ets', import.meta.url), 'utf8')
const clean = source => source.replace(/^import\s[\s\S]*?from ['"][^'"\n]+['"];?\r?\n/gm, '').replace(/^export /gm, '')
const build = (paths, deps, output) => Function(...Object.keys(deps),
  stripTypeScriptTypes(paths.map(path => clean(read(path))).join('\n')) + '\nreturn ' + output)(...Object.values(deps))
const { TaskStore } = build(['core/tasks/ModelSpeed', 'core/tasks/ErrorAttention', 'core/tasks/TaskModels',
  'core/tasks/TaskOrcaVisibility', 'core/tasks/EarlierTaskPages', 'core/tasks/TaskReadState', 'core/tasks/TaskStore'],
{ ...homeActions, DlChannels: { SESSIONS_LIST: 'list' }, DlInvokeOptions: class {},
  invokePhysicalPeerId: id => id.replace(/^shared:/, '') }, '{ TaskStore }')
const threads = build(['core/tasks/ModelSpeed', 'core/tasks/TaskModels', 'core/tasks/CompanionThreads'],
  { ...homeActions, invokeErrorCode: error => error.code ?? '' },
  '{ companionThreads, companionThreadsUnsupported, companionThreadSession, nextCompanionThreadLimit }')

const at = n => new Date(Date.UTC(2026, 0, 1) + n * 1000).toISOString()
const task = (n, extra = {}) => ({ id: 't' + n, status: 'active', updatedAt: at(n), workingDir: '/a', ...extra })
const page = (rows, more = true) => ({ sessions: rows,
  nextCursor: more ? { id: rows.at(-1).id, updatedAt: Date.parse(rows.at(-1).updatedAt) } : null })
function setup(reply, device = 'pc') {
  const calls = []
  let connection = '1'
  const tasks = new TaskStore()
  tasks.refreshActiveSessions = async () => {}
  tasks.attach({ connectionIdentity: () => connection, invoke: async (_device, options) => {
    calls.push(options.args)
    return { payload: { ok: true, result: await reply(options.args, calls.length) } }
  } })
  return { tasks, calls, device, reconnect: () => { connection = '2' }, ids: () => tasks.getSessions(device).map(row => row.id) }
}

test('an old desktop keeps its plain list and never offers earlier tasks', async () => {
  const app = setup(() => Array.from({ length: 200 }, (_, i) => task(900 - i)))
  assert.equal(await app.tasks.loadSessions('pc'), true)
  assert.equal(app.ids().length, 200)
  assert.equal(app.tasks.earlierSessionsState('pc'), undefined)
  await app.tasks.loadEarlierSessions('pc', () => true)
  assert.equal(app.calls.length, 1)
})

test('shared task peers are read without the page option that their desktop rejects', async () => {
  const app = setup(() => [task(1)], 'shared:pc')
  assert.equal(await app.tasks.loadSessions('shared:pc'), true)
  assert.deepEqual(app.calls[0][2], { includePinned: true })
})

test('earlier tasks stay in the list when the periodic refresh returns only the recent window', async () => {
  let recent = page([task(9), task(8)])
  const app = setup(args => args[2].before ? page([task(7), task(6)], false) : recent)
  await app.tasks.loadSessions('pc')
  assert.equal(app.tasks.earlierSessionsState('pc'), 'idle')
  await app.tasks.loadEarlierSessions('pc', () => true)
  assert.deepEqual(app.calls[1], [200, 'active', { taskPage: true, before: { id: 't8', updatedAt: Date.parse(at(8)) } }])
  assert.deepEqual(app.ids(), ['t9', 't8', 't7', 't6'])
  assert.equal(app.tasks.earlierSessionsState('pc'), undefined)

  recent = page([task(10), task(9)])
  await app.tasks.loadSessions('pc')
  assert.deepEqual(app.ids(), ['t10', 't9', 't8', 't7', 't6'])

  app.reconnect()
  await app.tasks.loadSessions('pc')
  assert.deepEqual(app.ids(), ['t10', 't9'])
  assert.equal(app.tasks.earlierSessionsState('pc'), 'idle')
})

test('one tap reads on until the project has a task and gives up after five batches', async () => {
  let project = 5
  const app = setup((args, call) => page([task(100 - call, { workingDir: call === project ? '/wanted' : '/a' })]))
  await app.tasks.loadSessions('pc')
  await app.tasks.loadEarlierSessions('pc', row => row.workingDir === '/wanted')
  assert.equal(app.calls.length, 5)
  project = 0
  await app.tasks.loadEarlierSessions('pc', row => row.workingDir === '/wanted')
  assert.equal(app.calls.length, 10)
  assert.equal(app.tasks.earlierSessionsState('pc'), 'idle')
  assert.equal(app.ids().length, 10)
})

test('a failed page can be retried and a refresh during loading does not discard the result', async () => {
  let answer
  const app = setup(args => args[2].before ? answer() : page([task(9)]))
  await app.tasks.loadSessions('pc')
  answer = () => ({ sessions: [task(12)], nextCursor: { id: 't12', updatedAt: Date.parse(at(12)) } })
  await app.tasks.loadEarlierSessions('pc', () => true)
  assert.equal(app.tasks.earlierSessionsState('pc'), 'retry')
  assert.deepEqual(app.ids(), ['t9'])

  const slow = Promise.withResolvers()
  answer = () => slow.promise
  const loading = app.tasks.loadEarlierSessions('pc', () => true)
  assert.equal(app.tasks.earlierSessionsState('pc'), 'loading')
  await app.tasks.loadEarlierSessions('pc', () => true)
  await app.tasks.loadSessions('pc')
  app.tasks.removeLocalSession('pc', 't7')
  slow.resolve(page([task(8), task(7), task(5, { source: 'bot' }),
    task(4, { source: 'bot', companion: { id: 'ada', role: 'channel' } })], false))
  await loading
  assert.deepEqual(app.ids(), ['t9', 't8', 't4'])
})

test('companion topics show only replied topics of this chat, newest first, three then eight more', () => {
  const topic = (sessionId, lastReplyAt, extra = {}) =>
    ({ sessionId, rootSessionId: 'chat', rootClientId: 'm', replyCount: 1, lastReplyAt, createdAt: 5, ...extra })
  const rows = threads.companionThreads([topic('old', 1), topic('fresh', 9), topic('unanswered', null),
    topic('empty', 20, { replyCount: 0 }), topic('other', 20, { rootSessionId: 'elsewhere' }), topic('chat', 20),
    topic('lost', 20, { rootClientId: '' })], 'chat')
  assert.deepEqual(rows.map(row => row.sessionId), ['fresh', 'unanswered', 'old'])
  assert.throws(() => threads.companionThreads({}, 'chat'))
  assert.deepEqual([3, 11, 19].map(shown => threads.nextCompanionThreadLimit(shown, 12)), [11, 19, 3])
})

test('a topic that is archived, foreign or not a companion chat is not opened from home', () => {
  const open = row => threads.companionThreadSession(row, 'topic')?.id
  assert.equal(open({ id: 'topic', source: 'bot', status: 'active' }), 'topic')
  assert.equal(open({ id: 'topic', source: 'bot', status: 'archived' }), undefined)
  assert.equal(open({ id: 'topic', source: 'desktop', status: 'active' }), undefined)
  assert.equal(open({ id: 'different', source: 'bot', status: 'active' }), undefined)
  assert.equal(threads.companionThreadsUnsupported(Object.assign(new Error('no'), { code: 'CHANNEL_NOT_ALLOWED' })), true)
  assert.equal(threads.companionThreadsUnsupported(Object.assign(new Error('late'), { code: 'TIMEOUT' })), false)
})
