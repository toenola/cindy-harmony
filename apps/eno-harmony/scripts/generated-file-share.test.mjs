// Tier 1. A generated workbook must reach ShareKit with the original bytes and extension.
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { stripTypeScriptTypes } from 'node:module'
import { test } from 'node:test'

const source = readFileSync(new URL('../entry/src/main/ets/core/files/RemoteFileService.ets', import.meta.url), 'utf8')
const fileProjection = readFileSync(new URL('../entry/src/main/ets/core/messages/DeliveredFiles.ets', import.meta.url), 'utf8')
const inlineFile = readFileSync(new URL('../entry/src/main/ets/core/files/InlineFile.ets', import.meta.url), 'utf8')
const clean = text => text.replace(/^import .*;$/gm, '').replaceAll('export ', '')
const loadService = new Function(
  'fileIo', 'fileUri', 'util', 'HarmonyHttp', 'systemShare', 'uniformTypeDescriptor',
  'zlib', 'hilog', 'WORKDIR_DOWNLOAD_MAX_BYTES',
  stripTypeScriptTypes(clean(readFileSync(new URL('../entry/src/main/ets/core/files/WorkdirDownloadState.ets', import.meta.url), 'utf8')) + '\n' + clean(fileProjection) + '\n' + clean(inlineFile) + '\n' + clean(source), { mode: 'transform' }) +
  '\nreturn { RemoteFileService, generatedFileTarget, shareFailureKind, shareDeliveredFiles }'
)

function fixture() {
  const observed = { httpRequests: 0, shared: false }
  const fileIo = {
    OpenMode: {},
    openSync(path) { observed.path = path; return { fd: 1 } },
    writeSync(fd, data) { observed.bytes = Buffer.from(data); return data.byteLength },
    closeSync() {},
    listFileSync() { return [] },
    mkdirSync() {},
    rmdirSync(path) { observed.cleaned = path },
  }
  class Base64Helper {
    decodeSync(value) { return Uint8Array.from(Buffer.from(value, 'base64')) }
  }
  class Http {
    async downloadBytes() {
      observed.httpRequests++
      return Uint8Array.of(1, 2).buffer
    }
  }
  class ShareController {
    on() {}
    constructor(data) { this.data = data }
    async show(_context, options) {
      observed.shared = true
      observed.records = this.data.records
      observed.mode = options.selectionMode
    }
  }
  const systemShare = {
    SharePreviewMode: { DETAIL: 1 }, SelectionMode: { SINGLE: 1, BATCH: 2 },
    SharedData: class {
      constructor(record) { this.records = [record] }
      addRecord(record) { this.records.push(record) }
    },
    ShareController,
  }
  const service = loadService(fileIo, { getUriFromPath: path => path },
    { Base64Helper, generateRandomUUID: () => '00000000-0000-0000-0000-000000000000' },
    Http, systemShare, { UniformDataType: { FILE: 1 } },
    { async compressFiles(paths) { observed.compressed = paths } }, { warn() {} }, 100 * 1024 * 1024)
  return { observed, ...service }
}

test('sandbox absolute path decodes once and rejects authorities', () => {
  const { generatedFileTarget } = fixture()
  assert.equal(generatedFileTarget('sandbox:/private/tmp/a%20b.xlsx'), '/private/tmp/a b.xlsx')
  assert.equal(generatedFileTarget('sandbox://host/a.xlsx'), '')
})

test('computer denial and missing temp file are separate outcomes', () => {
  const { shareFailureKind } = fixture()
  assert.equal(shareFailureKind('[PERMISSION_DENIED]'), 'denied')
  assert.equal(shareFailureKind('该路径位于敏感目录,已阻止远程取件'), 'denied')
  assert.equal(shareFailureKind('[MEDIA_SOURCE_MISSING]'), 'missing')
})

const routes = [
  { name: 'Agent-Net Excel', source: 'data:application/vnd.openxmlformats-officedocument.spreadsheetml.sheet;base64,AQI=', requests: 0 },
  { name: 'Signed HTTP download', source: 'https://example.invalid/object', requests: 1 },
]
for (const route of routes) {
  test(route.name + ' reaches system sharing', async () => {
    const { observed, RemoteFileService } = fixture()
    await new RemoteFileService().shareUrl({ cacheDir: '/cache' }, route.source, 'a.xlsx')
    assert.equal(observed.httpRequests, route.requests)
    assert.deepEqual([...observed.bytes], [1, 2])
    assert.match(observed.path, /a\.xlsx$/)
    assert.equal(observed.shared, true)
  })
}

test('delivered files share one batch with distinct local names', async () => {
  const { observed, shareDeliveredFiles } = fixture()
  const progress = []
  await shareDeliveredFiles({ cacheDir: '/cache' }, [{ name: 'a.pdf' }, { name: 'A.pdf' }],
    async () => 'https://example.invalid/file', () => true, index => progress.push(index))
  assert.equal(observed.mode, 2)
  assert.deepEqual(observed.records.map(record => record.title), ['a.pdf', 'A (2).pdf'])
  assert.deepEqual(progress, [0, 1])
  assert.equal(observed.httpRequests, 2)
})

test('a delivery exceeding the ShareKit batch limit hands off a single ZIP', async () => {
  const { observed, shareDeliveredFiles } = fixture()
  const files = Array.from({ length: 21 }, (_, index) => ({ name: `file-${index}.txt` }))
  await shareDeliveredFiles({ cacheDir: '/cache' }, files,
    async () => 'data:text/plain;base64,AQI=', () => true, () => {})
  assert.equal(observed.mode, 1)
  assert.equal(observed.compressed.length, files.length)
  assert.equal(observed.records.length, 1)
  assert.match(observed.records[0].uri, /\.zip$/)
})

test('a failure stops the delivery before opening ShareKit and removes its staging directory', async () => {
  const { observed, shareDeliveredFiles } = fixture()
  const files = [{ name: 'first.pdf' }, { name: 'unavailable.pdf' }, { name: 'last.pdf' }]
  await assert.rejects(shareDeliveredFiles({ cacheDir: '/cache' }, files,
    async file => file.name === 'unavailable.pdf' ? '' : 'https://example.invalid/file',
    () => true, () => {}), /INVALID_MEDIA_RESPONSE/)
  assert.equal(observed.shared, false)
  assert.equal(observed.httpRequests, 1)
  assert.match(observed.cleaned, /^\/cache\/cindy-delivery-/)
})
