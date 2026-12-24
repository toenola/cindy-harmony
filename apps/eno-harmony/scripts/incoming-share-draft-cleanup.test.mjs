import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { stripTypeScriptTypes } from 'node:module'
import test from 'node:test'

const root = new URL('../entry/src/main/ets/', import.meta.url)
const source = ['core/messages/ComposerDocument', 'core/incoming-share/IncomingShareStore',
  'core/incoming-share/IncomingComposerDraftBridge'].map(path =>
  readFileSync(new URL(path + '.ets', root), 'utf8').replace(/^import\s[\s\S]*?from ['"][^'"\n]+['"];?\r?\n/gm, '')
    .replace(/^export /gm, '')).join('\n')
const { IncomingComposerDraftBridge, textComposerDocument, composerDocumentProjectedText, incomingComposerReceipts, IncomingShareDestination, reconcileComposerProjectedText } =
  Function('recordOrEmpty', stripTypeScriptTypes(source, { mode: 'transform' }) +
    ';return { IncomingComposerDraftBridge, textComposerDocument, composerDocumentProjectedText, incomingComposerReceipts, IncomingShareDestination, reconcileComposerProjectedText }')(
    value => value && typeof value === 'object' ? value : {})
const target = { ownerKey: 'owner', deviceId: 'pc', sessionId: '' }
const sourceFile = name => ({ uri: 'share/' + name, name, mime: 'text/plain', size: 1 })

async function setup() {
  let ledger = ''
  let document = textComposerDocument('My existing draft')
  const storage = { read: () => ledger, write: value => { ledger = value } }
  const files = { allocate: name => 'owned/' + name, async copy() {}, async remove() {} }
  const documents = { read: async () => document, async compareAndSave(_target, _expected, next) {
    document = next
    return true
  } }
  const bridge = new IncomingComposerDraftBridge(storage, files)
  await bridge.setOwner('owner', 1)
  return { bridge, documents, storage, files }
}

test('removing the last shared file ends recovery without losing the existing draft', async () => {
  const { bridge, documents, storage, files } = await setup()
  await bridge.adopt('files', target, '', [sourceFile('one'), sourceFile('two')])
  const delivery = await bridge.consume(target, documents)
  bridge.ack(delivery, delivery.files.map(file => file.uri))
  await bridge.removeFile(target, delivery.files[0].id)
  assert.equal(bridge.pendingTargets().length, 1)
  await bridge.removeFile(target, delivery.files[1].id)
  assert.deepEqual(bridge.pendingTargets(), [])
  const restarted = new IncomingComposerDraftBridge(storage, files)
  await restarted.setOwner('owner', 2)
  assert.deepEqual(restarted.pendingTargets(), [])
  const normal = restarted.clearDiscardedReceipts(target, await documents.read())
  assert.deepEqual(incomingComposerReceipts(normal), [])
  assert.equal(composerDocumentProjectedText(normal), 'My existing draft')
})

test('opening the owner ledger cleans old empty imports but preserves text and unresolved sends', async () => {
  const { bridge, documents, storage, files } = await setup()
  const second = { ...target, sessionId: 'session' }
  await bridge.adopt('legacy', target, '', [sourceFile('legacy')])
  await bridge.adopt('text', target, 'Shared text', [])
  await bridge.adopt('queued', second, '', [sourceFile('queued')])
  const first = await bridge.consume(target, documents)
  bridge.ack(first, first.files.map(file => file.uri))
  const queued = await bridge.consume(second, documents)
  bridge.ack(queued, queued.files.map(file => file.uri))
  bridge.prepareInput(queued, 'client', 'session')
  const old = JSON.parse(storage.read())
  old.batches.find(batch => batch.batchId === 'legacy').files[0].removed = true
  storage.write(JSON.stringify(old))

  const restarted = new IncomingComposerDraftBridge(storage, files)
  await restarted.setOwner('owner', 2)
  assert.deepEqual(JSON.parse(storage.read()).batches.map(batch => batch.batchId), ['text', 'queued'])
  assert.deepEqual(restarted.pendingInputIds(second), ['client'])
})

for (const editOwnText of [false, true]) {
  test('removing shared text retires its receipt and preserves other text after ' +
    (editOwnText ? 'an unrelated edit' : 'deleting one character'), async () => {
    const { bridge, documents } = await setup()
    await bridge.adopt('text', target, 'Shared text', [])
    const delivery = await bridge.consume(target, documents)
    bridge.ack(delivery, [])
    let before = await documents.read()
    if (editOwnText) {
      const edited = textComposerDocument('Edited by me\n\nShared text')
      edited.incomingShareBatchIds = before.incomingShareBatchIds
      bridge.removeDraftText(target, before, edited)
      assert.equal(bridge.pendingTargets().length, 1)
      before = edited
    }
    const after = textComposerDocument(editOwnText ? 'Edited by me' : 'My existing draft\n\nShared tex')
    after.incomingShareBatchIds = before.incomingShareBatchIds
    bridge.removeDraftText(target, before, after)
    assert.deepEqual(bridge.pendingTargets(), [])
    assert.equal(bridge.retainDraftDelivery(delivery), null)
    assert.equal(composerDocumentProjectedText(bridge.clearDiscardedReceipts(target, after)),
      editOwnText ? 'Edited by me' : 'My existing draft\n\nShared tex')
  })
}

test('removing shared text alone retains the imported attachment until it is removed', async () => {
  const { bridge, documents } = await setup()
  await bridge.adopt('both', target, 'Shared text', [sourceFile('file.txt')])
  const delivery = await bridge.consume(target, documents)
  bridge.ack(delivery, delivery.files.map(file => file.uri))
  bridge.removeDraftText(target, await documents.read(), textComposerDocument('My existing draft\n\nShared tex'))
  assert.equal(bridge.pendingTargets().length, 1)
  await bridge.removeFile(target, delivery.files[0].id)
  assert.deepEqual(bridge.pendingTargets(), [])
})

for (const kind of ['attachment', 'text']) {
  test('the new task computer picker unlocks after removing the last shared ' + kind, async () => {
    const { bridge, documents } = await setup()
    const isFile = kind === 'attachment'
    await bridge.adopt(kind, target, isFile ? '' : 'Shared text', isFile ? [sourceFile('file.txt')] : [])
    const delivery = await bridge.consume(target, documents)
    const fileUris = delivery.files.map(file => file.uri)
    bridge.ack(delivery, fileUris)

    const source = readFileSync(new URL('pages/NewSessionPage.ets', root), 'utf8')
    const methods = ['applyNewSessionInput', 'setNewSessionDocument', 'incomingTarget', 'consumeIncomingDraft',
      'forgetIncomingFile', 'removeComposerFile'].map(name => {
      const start = source.search(new RegExp('^  private (?:async )?' + name + '\\(', 'm'))
      assert.notEqual(start, -1, name)
      return source.slice(start, source.indexOf('\n  }', start) + 4)
    }).join('\n')
    const app = { incomingComposer: bridge, usageCardOwner: target.ownerKey, auth: { sessionEpoch: 1 }, composerDrafts: { save() {} } }
    const Page = Function('AppServices', 'IncomingShareDestination', 'reconcileComposerProjectedText',
      'composerDocumentProjectedText', 'incomingComposerReceipts', 'NEW_SESSION_COMPOSER_DRAFT_ID',
      stripTypeScriptTypes('class Page {' + methods + '}') + ';return Page;')(
      { instance: app }, IncomingShareDestination, reconcileComposerProjectedText,
      composerDocumentProjectedText, incomingComposerReceipts, 'draft')
    const button = source.slice(source.indexOf('  worktreeOptions()'))
    const enabledExpression = button.match(/\.enabled\(([^\n]+)\)\.opacity/)[1]
    const isPickerEnabled = Function('return ' + enabledExpression)
    const stateFields = new Set(Array.from(source.matchAll(/^\s*@State\s+(?:private\s+)?(\w+)/gm), match => match[1]))
    const page = Object.assign(new Page(), {
      pageActive: true, incomingRestored: true, selectedDeviceId: target.deviceId, incomingDelivery: delivery,
      incomingGeneration: 1, incomingBusy: false, creating: false, newSessionDocument: await documents.read(),
      newSessionInputRevision: 0, voiceRun: { inspectDraft() {} }, scheduleNewSessionDraftCheckpoint() {},
      fileQueue: {
        files: fileUris.map(uri => ({ uri, localId: uri })),
        remove(id) { this.files = this.files.filter(file => file.localId !== id) },
      },
    })
    let enabled = isPickerEnabled.call(page)
    const reactivePage = new Proxy(page, {
      set(subject, key, value, receiver) {
        const changed = subject[key] !== value
        const result = Reflect.set(subject, key, value, receiver)
        if (changed && stateFields.has(key) && enabledExpression.includes('this.' + key)) enabled = isPickerEnabled.call(receiver)
        return result
      },
    })
    const pending = []
    bridge.onChanged(() => pending.push(reactivePage.consumeIncomingDraft()))
    assert.equal(enabled, false)
    if (isFile) {
      reactivePage.removeComposerFile(fileUris[0])
      assert.deepEqual(page.fileQueue.files, [])
    } else {
      let text = composerDocumentProjectedText(page.newSessionDocument)
      while (text.length > 'My existing draft'.length) {
        text = text.slice(0, -1)
        reactivePage.applyNewSessionInput(text)
      }
    }
    assert.equal(pending.length, 1)
    await Promise.all(pending)
    assert.deepEqual(bridge.pendingTargets(), [])
    assert.equal(page.incomingDelivery, null)
    assert.equal(page.input, 'My existing draft')
    assert.equal(enabled, true)
  })
}
