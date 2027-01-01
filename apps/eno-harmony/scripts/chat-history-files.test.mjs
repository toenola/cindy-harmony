import test from 'node:test'
import assert from 'node:assert/strict'
import { createHash } from 'node:crypto'
import { accessSync, mkdirSync, mkdtempSync, readFileSync, readdirSync, rmSync, utimesSync, writeFileSync } from 'node:fs'
import * as fs from 'node:fs/promises'
import { stripTypeScriptTypes } from 'node:module'
import { tmpdir } from 'node:os'
import { join } from 'node:path'

const source = name => readFileSync(new URL('../entry/src/main/ets/' + name + '.ets', import.meta.url), 'utf8')
const load = (name, result, ...scope) => Function(...scope, stripTypeScriptTypes(source(name)
  .replace(/^import .*$/gm, '').replace(/^export /gm, ''), { mode: 'transform' }) + ';return ' + result)

const exists = path => { try { accessSync(path); return true } catch { return false } }
const fileIo = {
  OpenMode: { CREATE: 1, WRITE_ONLY: 2, TRUNC: 4 }, failRename: false,
  accessSync: exists, mkdirSync, access: async path => exists(path), unlink: fs.unlink, listFile: fs.readdir, stat: fs.stat,
  readText: path => fs.readFile(path, 'utf8'),
  open: async path => { const handle = await fs.open(path, 'w'); return { fd: handle, handle } },
  write: async (handle, buffer) => (await handle.write(new Uint8Array(buffer))).bytesWritten,
  fsync: handle => handle.sync(), close: file => file.handle.close(),
  async rename(from, to) { if (this.failRename) throw new Error('RENAME'); await fs.rename(from, to) },
}
const cryptoFramework = { createMd() { const hash = createHash('sha256')
  return { update: async blob => { hash.update(blob.data) }, digest: async () => ({ data: new Uint8Array(hash.digest()) }) } } }
const util = { TextEncoder: class { encodeInto(text) { return new Uint8Array(new TextEncoder().encode(text)) } } }
const Files = load('core/chat/ChatHistoryFiles', 'ChatHistoryFiles', 'fileIo', 'cryptoFramework', 'util', 'chatId', 'chatCursor', 'validateChatMessage')(
  fileIo, cryptoFramework, util, id => id, value => value, message => { if (!message.id) throw new Error('INVALID'); return message })
const state = (room, cursor = '1') => ({ version: 1, generation: 'g', snapshot: { room: { id: room } }, cursor,
  messages: [{ id: 'message', text: '群消息' }], pages: [], metadataDirty: false, membersDirty: false, stale: [] })

function setup(t) {
  const dir = mkdtempSync(join(tmpdir(), 'chat-history-'))
  t.after(() => { fileIo.failRename = false; rmSync(dir, { recursive: true, force: true }) })
  const files = new Files(); files.init(dir)
  return { files, root: join(dir, 'chat-history-v1') }
}

test('group history is kept per account, survives a failed replacement and treats damage as no cache', async t => {
  const { files, root } = setup(t)
  await files.write('first', 'room', state('room'))
  assert.deepEqual(await files.read('first', 'room'), state('room'))
  assert.equal(await files.read('second', 'room'), null)
  assert.equal(readdirSync(root).some(name => name.includes('first')), false)
  fileIo.failRename = true
  await assert.rejects(files.write('first', 'room', state('room', '2')), /RENAME/)
  fileIo.failRename = false
  assert.equal((await files.read('first', 'room')).cursor, '1')
  await files.write('first', 'room', state('room', '3'))
  const [name] = readdirSync(root).filter(name => name.endsWith('.json'))
  writeFileSync(join(root, name), '{"version":1')
  assert.equal(await files.read('first', 'room'), null)
  await files.write('first', 'room', null)
  assert.equal(readdirSync(root).filter(name => name.endsWith('.json')).length, 0)
})

test('each account keeps its eight most recent groups and logout removes every account', async t => {
  const { files, root } = setup(t)
  await files.write('second', 'other', state('other'))
  for (let i = 0; i < 9; i++) {
    await files.write('first', 'room' + i, state('room' + i))
    const name = readdirSync(root).find(name => name.endsWith('-room' + i + '.json'))
    utimesSync(join(root, name), i + 1, i + 1)
  }
  assert.equal(await files.read('first', 'room0'), null)
  assert.equal((await files.read('first', 'room8')).cursor, '1')
  assert.equal((await files.read('second', 'other')).cursor, '1')
  await files.clear()
  assert.deepEqual(readdirSync(root), [])
  await new Files().clear()
})

test('one history file that cannot be deleted stops neither the other files nor the rest of logout', async t => {
  const { files, root } = setup(t)
  for (const room of ['a', 'b', 'c']) await files.write('first', room, state(room))
  const stuck = readdirSync(root).find(name => name.endsWith('-b.json'))
  t.mock.method(fileIo, 'unlink', async path => { if (path.endsWith(stuck)) throw new Error('BUSY'); await fs.unlink(path) })
  const app = source('core/AppServices')
  const start = app.indexOf('    this.auth.setLogoutCleanup(')
  const wire = Function('scheduleUsageRefresh', 'RelayRoute', 'getVoiceHistoryStore', 'return ' + stripTypeScriptTypes(
    "(function () { const downloadOwner = 'scope', departingOwner = 'account', departingAccountId = 'a', departingDrafts = this.composerDrafts;" + app.slice(start, app.indexOf('\n    });', start) + 8) + '})'))
  for (const switching of [false, true]) {
    const calls = []
    const service = name => new Proxy({}, { get: (_target, key) => (...args) => {
      calls.push([name + '.' + String(key), ...args]); return Promise.resolve() } })
    let cleanup
    const own = { sharedContext: null, auth: { sessionEpoch: 1, setLogoutCleanup(run) { cleanup = run } }, chatHistoryFiles: files,
      clearCreationAssets() {}, resetSessionSubscriptions() {} }
    const services = new Proxy(own, { get: (target, key) => key in target ? target[key] : service(String(key)), set: () => true })
    wire(async () => {}, { instance: service('relay') }, () => service('voiceHistory')).call(services)
    const run = cleanup(switching)
    if (switching) {
      await run
      assert.ok(calls.some(([step])=>step==='composerDrafts.claimExisting'))
    }
    else await assert.rejects(run, /CHAT_HISTORY_CLEAR_FAILED/)
    for (const step of ['usageCards.setOwner', 'tasks.clearAll', 'securityObservability.clearUser', 'messages.clearAllCachedSessions', ...(switching ? [] : ['voiceDictionary.clear','composerDrafts.clearOwner','composerAttachmentDrafts.clearOwner']), 'taskAccountTransition.complete']) {
      assert.ok(calls.some(([name]) => name === step), step)
    }
    assert.deepEqual(readdirSync(root), [stuck])
  }
})

test('upgrading removes only retired chat history keys and writes nothing when there are none', async () => {
  const app = source('core/AppServices')
  const prefixes = Function('return ' + app.match(/RETIRED_CHAT_HISTORY_KEYS = (\[.*\]);/)[1])()
  const secure = source('core/storage/SecureStore')
  const start = secure.indexOf('  async removeKeysWithPrefix(')
  const Store = Function(stripTypeScriptTypes('class Store {' + secure.slice(start, secure.indexOf('\n  }', start) + 4) + '}') + ';return Store')()
  const values = new Map(['chat.history.v1:a:r', 'chat.history-index.v1:a', 'chat.outbox.v1:a', 'chat.roster.v1:a', 'auth.refreshToken', 'device.id'].map(key => [key, 'v']))
  let flushes = 0
  const store = Object.assign(new Store(), { pref: { getAll: async () => Object.fromEntries(values),
    delete: async key => { values.delete(key) }, flush: async () => { flushes++ } } })
  for (const prefix of prefixes) await store.removeKeysWithPrefix(prefix)
  assert.deepEqual([...values.keys()], ['chat.outbox.v1:a', 'chat.roster.v1:a', 'auth.refreshToken', 'device.id'])
  assert.equal(flushes, 2)
  for (const prefix of prefixes) await store.removeKeysWithPrefix(prefix)
  assert.equal(flushes, 2)
})

test('a connection closed while still connecting is closed on open and never reported as open', () => {
  const sockets = []
  const webSocket = { createWebSocket() {
    const socket = { handlers: {}, closes: 0, on(name, run) { this.handlers[name] = run }, connect() {}, close() { this.closes++ } }
    sockets.push(socket); return socket
  } }
  const Adapter = load('network/HarmonyWsAdapter', 'HarmonyWsAdapter', 'webSocket', 'hilog', 'util', 'WsCallbacks', 'safeErrorMessage')(
    webSocket, { info() {}, warn() {}, error() {} }, {}, class {}, () => '')
  for (const [stop, opens, closes] of [[null, 1, 0], ['close', 0, 2], ['terminate', 0, 2]]) {
    let opened = 0
    const adapter = new Adapter(); adapter.setCallbacks({ onOpen() { opened++ } }); adapter.connect('wss://example.test', {})
    if (stop) adapter[stop]()
    sockets.at(-1).handlers.open()
    assert.equal(opened, opens); assert.equal(sockets.at(-1).closes, closes)
  }
})

test('draft write and cleanup failures cannot skip remaining logout steps',async()=>{
  const app=source('core/AppServices')
  const start=app.indexOf("    let departingOwner = ''")
  const end=app.indexOf('\n    });',app.indexOf('    this.auth.setLogoutCleanup(',start))
  const wire=Function('scheduleUsageRefresh','RelayRoute','getVoiceHistoryStore','return '+stripTypeScriptTypes(
    '(function(){'+app.slice(start,end+8)+'})'))
  const calls=[]
  const service=name=>new Proxy({}, {get:(_,key)=>async(...args)=>{
    const step=name+'.'+String(key)
    calls.push([step,...args])
    if(['composerDrafts.flushAll','composerDraftSync.flushOwner','composerDrafts.clearOwner'].includes(step))throw Error('storage')
  }})
  let cleanup
  const own={sharedContext:null,auth:{cacheAccountId:'a',sessionEpoch:1,setLogoutCleanup(run){cleanup=run}},usageCardOwner:'account',
    taskCompletionPush:{bridge:service('bridge')},clearCreationAssets(){},resetSessionSubscriptions(){}}
  wire(async()=>{},{instance:service('relay')},()=>service('voiceHistory')).call(new Proxy(own,{get:(t,k)=>k in t?t[k]:service(String(k)),set:()=>true}))
  await own.auth.beforeSessionEnd()
  own.auth.cacheAccountId=''
  await assert.rejects(cleanup(false),/CLEANUP_FAILED/)
  for(const name of ['composerDrafts.flushAll','composerDraftSync.flushOwner','composerDraftSync.clearOwner','composerDrafts.clearExisting',
    'composerAttachmentDrafts.clearOwner','messages.clearAllCachedSessions','taskAccountTransition.complete'])assert.ok(calls.some(([k])=>k===name),name)
  assert.deepEqual(calls.find(([k])=>k==='voiceDictionary.clear'),['voiceDictionary.clear','a'])
})
