import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { stripTypeScriptTypes } from 'node:module'
import test from 'node:test'
import { GROUP_MENTION_READ_MS, hasReadableGroupMention } from '../entry/src/main/ets/core/chat/groupCards.js'
import { hostMentionOptions, serverMentionOptions } from '../entry/src/main/ets/core/chat/groupMentionPicker.js'

const read = path => readFileSync(new URL('../entry/src/main/ets/' + path + '.ets', import.meta.url), 'utf8')
const clean = source => source.replace(/^import .*$/gm, '').replace(/^export /gm, '')

test('a mention is read once after staying readable, and leaving early or covering the chat restarts the wait', t => {
  t.mock.timers.enable({ apis: ['setTimeout'] })
  const Dwell = Function('GROUP_MENTION_READ_MS', stripTypeScriptTypes(clean(read('core/chat/ChatMentionDwell'))) +
    '\nreturn ChatMentionDwell')(GROUP_MENTION_READ_MS)
  const dwell = new Dwell(), done = []
  let shown = new Set(['a', 'b'])
  const update = (unread = ['a', 'b']) => dwell.update(unread, id => shown.has(id), id => done.push(id))
  update()
  t.mock.timers.tick(GROUP_MENTION_READ_MS - 1)
  assert.deepEqual(done, [])
  shown = new Set(['a'])
  update()
  t.mock.timers.tick(1)
  assert.deepEqual(done, ['a'])
  update()
  t.mock.timers.tick(GROUP_MENTION_READ_MS)
  assert.deepEqual(done, ['a'])
  shown = new Set(['b'])
  update(['b'])
  dwell.clear()
  t.mock.timers.tick(GROUP_MENTION_READ_MS)
  assert.deepEqual(done, ['a'])
  update(['b'])
  t.mock.timers.tick(GROUP_MENTION_READ_MS)
  assert.deepEqual(done, ['a', 'b'])
})

test('a mention clipped by the edge of the chat is not readable until enough of it shows', () => {
  const Scroll = Function('hasReadableGroupMention', 'Edge', 'LengthMetrics', 'CONVERSATION_LIST_TOP_INSET',
    stripTypeScriptTypes(clean(read('components/chat/ChatTimelineScroll'))) + '\nreturn ChatTimelineScroll')(hasReadableGroupMention, {}, {}, 0)
  const scroll = new Scroll()
  scroll.reset(['a', 'b'])
  Object.assign(scroll, { first: 0, last: 1, viewportHeight: 600 })
  const at = y => scroll.readable('b', { getItemRect: () => ({ y, height: 100 }) })
  assert.equal(at(100), true)
  assert.equal(at(595), false)
  assert.equal(at(-95), false)
  assert.equal(scroll.readable('missing', { getItemRect: () => ({ y: 0, height: 100 }) }), false)
})

const member = (id, name, extra = {}) => ({ id, kind: 'human', name, state: 'joined', role: 'member', ...extra })
const members = [member('me', 'Me', { role: 'owner' }), member('zed', 'Zed'), member('zhang', '张伟'), member('gone', 'Zoe', { state: 'left' }),
  member('ada', 'Ada', { kind: 'bot', ownerActorId: 'me' }), member('bob', 'Bob')]
const said = (id, authorId, name) => ({ id, authorId, author: { name, kind: 'human' }, deleted: false, threadRootId: null,
  content: [{ type: 'text', text: 'hello' }] })
const request = (query, extra = {}) => ({ query, direct: false, assistantEnabled: true, context: { mode: 'group' }, ...extra })

test('cloud candidates put recent speakers forward, leave out absent people and find Chinese names by pinyin', () => {
  const ids = (query, messages = [], extra) => serverMentionOptions(members, 'me', messages, undefined, request(query, extra)).map(row => row.id)
  assert.deepEqual(ids(''), ['ada', 'zed', 'zhang', 'bob', 'me'])
  assert.deepEqual(ids('', [], { direct: true }), ['ada', 'zed', 'zhang', 'bob'])
  assert.deepEqual(ids('', [said('1', 'bob', 'Bob')]), ['bob', 'ada', 'zed', 'zhang', 'me'])
  assert.deepEqual(ids('zhang'), ['zhang'])
  assert.deepEqual(ids('nobody'), [])
  const all = serverMentionOptions(members, 'me', [], undefined, request('', { all: '所有人' }))
  assert.deepEqual(all.filter(row => row.id === '').map(row => row.label), ['所有人'])
})

test('hosted candidates keep the companion id used for sending', () => {
  const rows = hostMentionOptions([{ botId: 'ada', name: 'Ada', status: 'active' }, { botId: 'old', name: 'Old', status: 'left' }], request('a'))
  assert.deepEqual(rows.map(row => [row.id, row.label]), [['ada', 'Ada']])
})

const hostedGroup = (messages, data = {}) => ({ ref: { collectionId: 'bot-groups', kind: 'bot-group', id: 'group' },
  blocks: [{ primitive: 'bot-group-chat', data: { serverBacked: true, supportsPersonalMask: true, conversationKind: 'group', messages, ...data } }] })
const hostedRow = (id, threadRootId) => ({ id, kind: 'message', authorKind: 'user', isSelf: false, content: id, sequence: 1, createdAt: 1, threadRootId })
const settle = async () => { for (let turn = 0; turn < 20; turn++) await Promise.resolve() }

function hostedStore(resource, answer) {
  const { Adapter, Store } = Function('chatError', 'DlError', 'chatHostAttachments', 'normalizeBotGroupTopicTitle', 'compareChatSequence', 'readStr', 'recordOrEmpty',
    stripTypeScriptTypes(clean(read('core/chat/ChatResourceAdapter')) + clean(read('core/chat/ChatResourceStore'))) +
    '\nreturn { Adapter: ChatResourceAdapter, Store: ChatResourceStore }')(error => error.message, class extends Error {}, () => [], () => '',
    (a, b) => Number(BigInt(a) - BigInt(b)), (row, key) => String(row?.[key] ?? ''), value => value ?? {})
  const calls = []
  const adapter = new Adapter(async (_device, channel, [request]) => {
    if (channel.endsWith(':get')) return resource()
    calls.push([request.actionId, request.input])
    return { result: await answer(request.input) }
  }, 'computer')
  return { store: new Store('me', 'group', adapter, {}), calls }
}

test('a hosted group loads every unread mention after a refresh and an older computer is never asked', async () => {
  const pages = { '': { mentions: [{ messageId: 'b', sequence: '9' }], hasMore: true }, 9: { mentions: [{ messageId: 'a', sequence: '4' }], hasMore: false } }
  const { store, calls } = hostedStore(() => hostedGroup([hostedRow('a'), hostedRow('b')]), input => pages[input.before ?? ''])
  await store.refresh()
  await settle()
  assert.deepEqual(store.mentions.map(row => row.messageId), ['b', 'a'])
  assert.deepEqual(calls, [['mask-mentions', {}], ['mask-mentions', { before: '9' }]])

  const old = hostedStore(() => hostedGroup([hostedRow('a')], { supportsPersonalMask: false }), () => ({ mentions: [] }))
  await old.store.refresh()
  await settle()
  assert.deepEqual(old.calls, [])
})

test('a hosted mention read while the list is loading does not come back, and a refresh during loading reads once more', async () => {
  const waiting = []
  const { store, calls } = hostedStore(() => hostedGroup([hostedRow('a')]), input => input.readIds ? {} :
    new Promise(resolve => waiting.push(() => resolve({ mentions: [{ messageId: 'a', sequence: '4' }], hasMore: false }))))
  await store.refresh()
  await store.refresh()
  await store.refresh()
  assert.equal(waiting.length, 1)
  await store.markMentionRead('a')
  assert.deepEqual(calls.at(-1), ['mask-mentions', { readIds: ['a'], operationId: 'mention:a' }])
  waiting[0]()
  await settle()
  assert.deepEqual(store.mentions, [])
  assert.equal(waiting.length, 2)
  waiting[1]()
  await settle()
  assert.equal(waiting.length, 2)
  assert.deepEqual(store.mentions, [])
})

test('hosted mentions are read only in the visible timeline while the chat is in front', t => {
  t.mock.timers.enable({ apis: ['setTimeout'] })
  const source = read('pages/chat/ChatResourceWorkspace')
  const methods = ['timelineCovered', 'updateMentionRead', 'listedMessages'].map(name => {
    const start = source.indexOf('  private ' + name + '(')
    return source.slice(start, source.indexOf('\n  }', start) + 4)
  }).join('\n')
  const Workspace = Function('readStr', stripTypeScriptTypes('class Workspace {' + methods + '}') + '\nreturn Workspace')((row, key) => row[key])
  const Dwell = Function('GROUP_MENTION_READ_MS', stripTypeScriptTypes(clean(read('core/chat/ChatMentionDwell'))) +
    '\nreturn ChatMentionDwell')(GROUP_MENTION_READ_MS)
  const done = []
  const store = { messages: [hostedRow('main', ''), hostedRow('reply', 'main'), { ...hostedRow('gone', ''), deleted: true }],
    mentions: [{ messageId: 'main' }, { messageId: 'reply' }, { messageId: 'gone' }], markMentionRead: async id => { done.push(id) } }
  const base = { store, alive: true, foreground: true, topicId: '', gallery: [], publicImages: [], timelineScroll: { readable: () => true } }
  const wait = change => {
    const view = Object.assign(new Workspace(), base, { mentionDwell: new Dwell() }, change)
    view.updateMentionRead()
    t.mock.timers.tick(GROUP_MENTION_READ_MS)
    return done.splice(0)
  }
  assert.deepEqual(wait({}), ['main'])
  assert.deepEqual(wait({ topicId: 'main' }), ['main', 'reply'])
  for (const change of [{ foreground: false }, { covered: true }, { mentionsOpen: true }, { topicsOpen: true }, { fullScreenInput: true },
    { attachmentMenu: true }, { gallery: ['image'] }, { passiveRestore: true }]) assert.deepEqual(wait(change), [], JSON.stringify(change))
  assert.deepEqual(wait({ passiveRestore: true, interactedAfterRestore: true }), ['main'])
})
