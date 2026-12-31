import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { stripTypeScriptTypes } from 'node:module'

const source = name => readFileSync(new URL('../entry/src/main/ets/' + name + '.ets', import.meta.url), 'utf8')
const compile = (code, result, scope = {}) => Function(...Object.keys(scope),
  stripTypeScriptTypes(code.replace(/^import [\s\S]*?;$/gm, '').replace(/^export /gm, ''), { mode: 'transform' }) + ';return ' + result)(...Object.values(scope))
const { ChatDraftBook, emptyChatDraft } = compile(source('core/chat/ChatDraftHandoff'), '{ ChatDraftBook, emptyChatDraft }')
const { ComposerImage, ComposerFile } = compile(source('core/attachments/ComposerAttachmentItems'), '{ ComposerImage, ComposerFile }',
  { createComposerAttachmentLocalId: () => crypto.randomUUID() })
const BackgroundUpload = { cancelled: [], cancel(id) { this.cancelled.push(id) } }
const queueScope = { BackgroundUpload, parseAttachmentOssRef: () => null }
const ComposerImageQueue = compile(source('core/attachments/ComposerImageQueue').replace(/^export \{.*$/gm, ''), 'ComposerImageQueue', queueScope)
const ComposerFileQueue = compile(source('core/attachments/ComposerFileQueue').replace(/^export \{.*$/gm, ''), 'ComposerFileQueue', queueScope)

function pageClass(name, methods, scope) {
  const code = source('pages/chat/' + name)
  const editor = code.slice(code.indexOf('  private readonly draftEditor'), code.indexOf('\n  };', code.indexOf('  private readonly draftEditor')) + 5)
  const bodies = methods.map(method => {
    const start = code.search(new RegExp('^  (?:private )?(?:async )?' + method + '\\(', 'm'))
    assert.notEqual(start, -1, method)
    const line = code.slice(start, code.indexOf('\n', start))
    return line.endsWith('}') ? line : code.slice(start, code.indexOf('\n  }', start) + 4)
  })
  return compile('class Page {\n' + [editor, ...bodies].join('\n') + '\n}', 'Page', { emptyChatDraft, ...scope })
}

const util = { generateRandomUUID: () => crypto.randomUUID() }
const CloudPage = pageClass('ChatWorkspace', ['draftContent', 'applyDraft', 'draftConsumed', 'switchDraft', 'sync', 'aboutToDisappear',
  'send', 'draftImages', 'draftFiles', 'followOwnSend'], { util, ComposerImage, ComposerFile, clearTimeout })
const HostPage = pageClass('ChatResourceWorkspace', ['draftContent', 'applyDraft', 'draftConsumed', 'restoreDraft', 'keepDraft', 'aboutToDisappear',
  'send', 'followOwnSend'], { util, clearTimeout, RemoteSerializedAttachment: class {} })

const shared = () => ({ alive: true, inputFocused: false, inputGeneration: 0, inputSession: { advance: () => 1 }, mentionDwell: { clear() {} },
  registerPaneBack() {}, updateMentionRead() {}, syncCooldown() {}, timelineScroll: { jumpLatest() {} },
  draft: '', draftKey: '', draftRevision: 0, mentionRevision: 0, quoteRevision: 0, quoteId: '', sending: false })

function openCloud(drafts, room, topic = '', owner = 'account', send = async () => {}) {
  const page = Object.assign(new CloudPage(), shared(), { drafts, attachments: [], mentions: [], mentionAll: false, version: 0, memberRevision: 0,
    cancelAttachmentPick() {}, memberName: (_id, name) => name, async run(action) { try { await action() } catch (error) { this.error = error.message } },
    store: { owner, me: { actor: { id: 'me' } }, timelineMessages: () => [], send,
      page: { threadRootId: topic, snapshot: { room: { id: room }, members: [{ id: 'friend', name: '朋友' }] } } } })
  page.sync()
  return page
}

function openHost(drafts, group, device = 'pc', owner = 'account', send = async () => {}) {
  const page = Object.assign(new HostPage(), shared(), { drafts, mentionIds: [], images: [], files: [],
    imageQueue: new ComposerImageQueue(), fileQueue: new ComposerFileQueue(),
    groupMark: () => ({ members: [{ id: 'bot', name: '伙伴' }] }),
    store: { owner, groupId: group, adapter: { deviceId: device }, send } })
  page.imageQueue.isBusy = page.fileQueue.isBusy = () => page.sending
  page.imageQueue.onChanged = rows => { page.images = rows }
  page.fileQueue.onChanged = rows => { page.files = rows }
  page.restoreDraft()
  return page
}

const type = (page, text) => { page.draft = text; page.draftRevision++ }
const attachment = (kind, status) => Object.assign(new kind(), { status, uri: 'file://' + status, name: status,
  ref: status === 'ready' ? { url: 'remote', path: 'remote', originalName: status } : null })

test('a cloud group keeps text, mentions, quote and attachment previews per topic after its page is rebuilt', () => {
  const drafts = new ChatDraftBook()
  const page = openCloud(drafts, 'room')
  type(page, '@朋友 主群')
  Object.assign(page, { mentions: ['friend'], quoteId: 'quoted', attachments: [{ mediaId: 'photo', caption: '照片' }, { mediaId: 'doc', caption: '文档' }] })
  drafts.imageUris.set('photo', 'file://photo'); drafts.fileSizes.set('doc', 2048)
  page.store.page.threadRootId = 'topic'; page.sync()
  assert.equal(page.draft, '')
  type(page, '话题')
  page.aboutToDisappear()

  assert.equal(openCloud(drafts, 'other').draft, '')
  assert.equal(openCloud(drafts, 'room', '', 'another account').draft, '')
  assert.equal(openCloud(drafts, 'room', 'topic').draft, '话题')
  const restored = openCloud(drafts, 'room')
  assert.deepEqual([restored.draft, restored.mentions, restored.quoteId], ['@朋友 主群', ['friend'], 'quoted'])
  assert.deepEqual(restored.draftImages().map(image => [image.uri, image.name]), [['file://photo', '照片']])
  assert.deepEqual(restored.draftFiles().map(file => [file.size, file.name]), [[2048, '文档']])
})

test('a computer group keeps its draft by account, computer and group and drops unfinished uploads', () => {
  const drafts = new ChatDraftBook()
  const page = openHost(drafts, 'group')
  type(page, '@伙伴 你好')
  Object.assign(page, { mentionIds: ['bot'], quoteId: 'quoted' })
  const uploading = attachment(ComposerImage, 'uploading')
  page.imageQueue.swapTray([attachment(ComposerImage, 'ready'), uploading])
  page.fileQueue.swapTray([attachment(ComposerFile, 'ready'), attachment(ComposerFile, 'failed')])
  page.aboutToDisappear()
  assert.equal(uploading.removed, true)
  assert.ok(BackgroundUpload.cancelled.includes(uploading.localId))

  for (const other of [openHost(drafts, 'group', 'laptop'), openHost(drafts, 'other'), openHost(drafts, 'group', 'pc', 'another account'), openCloud(drafts, 'group')])
    assert.equal(other.draft, '')
  const restored = openHost(drafts, 'group')
  assert.deepEqual([restored.draft, restored.mentionIds, restored.quoteId], ['@伙伴 你好', ['bot'], 'quoted'])
  assert.deepEqual([restored.images.map(row => row.status), restored.files.map(row => row.status)], [['ready'], ['ready']])
})

for (const [name, open] of [['cloud', (drafts, send) => openCloud(drafts, 'room', '', 'account', send)],
  ['computer', (drafts, send) => openHost(drafts, 'room', 'pc', 'account', send)]]) {
  test(`a ${name} message queued after its page closed does not come back as a draft`, async () => {
    const drafts = new ChatDraftBook(), saved = Promise.withResolvers()
    const page = open(drafts, async (...args) => { await saved.promise; args.find(value => typeof value === 'function')() })
    type(page, '已发送')
    const sending = page.send()
    page.aboutToDisappear()
    const reopened = open(drafts)
    assert.equal(reopened.draft, '已发送')
    saved.resolve(); await sending
    assert.equal(reopened.draft, '')
    reopened.aboutToDisappear()
    assert.equal(open(drafts).draft, '')
  })

  test(`a ${name} message that could not be queued stays as a draft, and later edits survive a successful one`, async () => {
    const drafts = new ChatDraftBook()
    const failed = open(drafts, async () => { throw new Error('DISK_WRITE_FAILED') })
    type(failed, '没发出')
    const failing = failed.send()
    failed.aboutToDisappear(); await failing
    assert.equal(open(drafts).draft, '没发出')

    const saved = Promise.withResolvers()
    const page = open(drafts, async (...args) => { await saved.promise; args.find(value => typeof value === 'function')() })
    page.quoteId = 'first'
    const sending = page.send()
    type(page, '接着写'); page.quoteRevision++; page.quoteId = 'second'
    page.aboutToDisappear()
    saved.resolve(); await sending
    const next = open(drafts)
    assert.deepEqual([next.draft, next.quoteId], ['接着写', 'second'])
  })

  test(`a ${name} page that closes after its replacement opened cannot overwrite newer text`, () => {
    const drafts = new ChatDraftBook()
    const old = open(drafts)
    type(old, '旧')
    const replacement = open(drafts)
    assert.equal(replacement.draft, '旧')
    type(replacement, '旧和新')
    old.aboutToDisappear()
    replacement.aboutToDisappear()
    assert.equal(open(drafts).draft, '旧和新')
  })
}

test('drafts survive a session refresh of the same account and are gone after switching or signing out', async () => {
  const Runtime = compile(source('core/CloudChatRuntime'), 'CloudChatRuntime', { ChatDraftBook, AppConfig: { region: 'cn', chatApiBaseUrl: 'chat' } })
  const auth = { isLoggedIn: true, cacheAccountId: 'first', sessionEpoch: 1 }
  const runtime = new Runtime(auth, {}, {}, () => '')
  runtime.syncIdentity()
  type(openCloud(runtime.drafts, 'room', '', 'first'), '草稿')
  const page = openCloud(runtime.drafts, 'room', '', 'first')

  auth.sessionEpoch++; runtime.syncIdentity()
  page.store.page = null; page.store.me = null; page.sync()
  assert.equal(openCloud(runtime.drafts, 'room', '', 'first').draft, '草稿')

  const leaving = openCloud(runtime.drafts, 'room', '', 'first')
  auth.cacheAccountId = 'second'; auth.sessionEpoch++; runtime.syncIdentity()
  leaving.aboutToDisappear()
  auth.cacheAccountId = 'first'; runtime.syncIdentity()
  assert.equal(openCloud(runtime.drafts, 'room', '', 'first').draft, '')

  const last = openCloud(runtime.drafts, 'room', '', 'first')
  type(last, '退出前')
  await runtime.shutdown()
  auth.isLoggedIn = false; auth.cacheAccountId = ''; runtime.syncIdentity()
  last.aboutToDisappear()
  auth.isLoggedIn = true; auth.cacheAccountId = 'first'; runtime.syncIdentity()
  assert.equal(openCloud(runtime.drafts, 'room', '', 'first').draft, '')
})
