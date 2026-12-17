// Tier 1. A generated workbook must reach ShareKit with the original bytes and extension.
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { stripTypeScriptTypes } from 'node:module'
import { test } from 'node:test'

const source = readFileSync(new URL('../entry/src/main/ets/core/files/RemoteFileService.ets', import.meta.url), 'utf8')
const loadService = new Function(
  'fileIo', 'fileUri', 'util', 'HarmonyHttp', 'systemShare', 'uniformTypeDescriptor',
  stripTypeScriptTypes(source.replace(/^import .*;$/gm, '').replaceAll('export ', ''), { mode: 'transform' }) +
  '\nreturn { RemoteFileService, generatedFileTarget, shareFailureKind }'
)

function fixture() {
  const observed = { httpRequests: 0, shared: false }
  const fileIo = {
    OpenMode: {},
    openSync(path) { observed.path = path; return { fd: 1 } },
    writeSync(fd, data) { observed.bytes = Buffer.from(data); return data.byteLength },
    closeSync() {},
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
    async show() { observed.shared = true }
  }
  const systemShare = {
    SharePreviewMode: { DETAIL: 1 }, SelectionMode: { SINGLE: 1 }, SharedData: class {}, ShareController,
  }
  const service = loadService(fileIo, { getUriFromPath: path => path }, { Base64Helper }, Http,
    systemShare, { UniformDataType: { FILE: 1 } })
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
