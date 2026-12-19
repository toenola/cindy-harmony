import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { stripTypeScriptTypes } from 'node:module'
import { setImmediate } from 'node:timers/promises'
import test from 'node:test'

const read = path => readFileSync(new URL('../entry/src/main/ets/' + path + '.ets', import.meta.url), 'utf8')
const source = read('pages/TaskPage')
const media = read('core/messages/RemoteMediaState').replaceAll('export ', '')
const protocol = read('core/device-link/DlProtocol')
const errorStart = protocol.indexOf('export class DlError')
const errorClass = protocol.slice(errorStart, protocol.indexOf('\n}', errorStart) + 2).replace('export ', '')
const subscription = source.slice(source.indexOf('    this.pickerFavoriteUnsubscribe ='), source.indexOf('    this.registerComposerBack?.('))
const methods = source.slice(source.indexOf('  private ensureImageSource('), source.indexOf('  private markdownImageRef('))
  + source.slice(source.indexOf('  private resolveImageUrl('), source.indexOf('  private ossUrlRouteGeneration'))
const create = Function('AppServices', 'hilog', 'normalizeImageUrlScheme', 'parseAttachmentOssRef', 'isImageMimeType',
  stripTypeScriptTypes(errorClass + '\n' + media + '\nclass Page { subscribe() {\n' + subscription + '\n}\n' + methods +
    '\n}\n') + 'return { Page, DlError }')

function fixture() {
  const calls = []
  let listener
  let connection = 'initial'
  let linked = false
  const app = {
    client: { connectionIdentity: () => connection },
    hasDeviceLink: () => linked, isSharedTaskPeer: () => false,
    localAttachmentPreviews: { read() {} },
    onModulePush(callback) { listener = callback },
    messages: { fetchRemoteMedia(device, url, thumbnail, skipCache) {
      const request = Promise.withResolvers()
      calls.push({ ...request, device, url, thumbnail, skipCache })
      return request.promise
    } },
  }
  const { Page, DlError } = create({ instance: app }, { info() {}, debug() {} }, url => url, () => null, () => true)
  const page = Object.assign(new Page(), {
    deviceId: 'host', imageStates: new Map(), imageSources: new Map(), imageResolutions: new Map(),
    interruptedImages: new Map(), syncCloudStall() {},
  })
  page.subscribe()
  const ref = { url: 'cindy-media://photo' }
  page.ensureImageSource(ref.url, ref)
  return {
    calls, page, ref,
    open(identity, device = 'host') {
      if (device === 'host') { connection = identity; linked = true }
      listener(device, 'link-opened')
    },
    async fail(index, code) {
      calls[index].reject(new DlError(code, 'request failed', true))
      await setImmediate()
    },
    async succeed(index, value) {
      calls[index].resolve({ inlineBase64: value, mimeType: 'image/webp' })
      await setImmediate()
    },
  }
}

for (const early of [false, true]) {
  test('a new peer link retries a disconnected image once when notification arrives ' + (early ? 'first' : 'last'), async () => {
    const f = fixture()
    if (early) f.open('next')
    await f.fail(0, early ? 'LINK_NOT_OPEN' : 'NOT_CONNECTED')
    if (!early) {
      f.open('other', 'another-host')
      assert.equal(f.calls.length, 1)
      f.open('next')
    }
    assert.equal(f.calls.length, 2)
    assert.equal(f.calls[1].skipCache, false)
    await f.fail(1, 'LINK_NOT_OPEN')
    f.open('next')
    assert.equal(f.calls.length, 2)
    f.open('later')
    assert.equal(f.calls.length, 3)
    await f.succeed(2, 'ok')
    assert.equal(f.page.imageSources.get(f.ref.url), 'data:image/webp;base64,ok')
  })
}

test('file, permission and format failures wait for manual retry', async () => {
  for (const code of ['FILE_NOT_FOUND', 'ACCESS_REVOKED', 'UNSUPPORTED_TYPE']) {
    const f = fixture()
    await f.fail(0, code)
    f.open('next')
    assert.equal(f.calls.length, 1)
    assert.equal(f.page.imageStatus(f.ref.url), 'error')
    f.page.retryImage(f.ref.url, f.ref)
    assert.equal(f.calls[1].skipCache, true)
  }
})

test('an older request cannot replace or restart the current image', async () => {
  const f = fixture()
  f.page.retryImage(f.ref.url, f.ref)
  await f.succeed(1, 'new')
  f.open('next')
  await f.fail(0, 'LINK_NOT_OPEN')
  assert.equal(f.calls.length, 2)
  assert.equal(f.page.imageSources.get(f.ref.url), 'data:image/webp;base64,new')
})

test('manual retry supersedes queued link recovery and a late successful reply', async () => {
  const f = fixture()
  await f.fail(0, 'NOT_CONNECTED')
  f.page.retryImage(f.ref.url, f.ref)
  f.open('next')
  assert.equal(f.calls.length, 2)
  const replacement = { url: 'cindy-media://replacement' }
  f.page.ensureImageSource(f.ref.url, replacement)
  await f.succeed(2, 'replacement')
  await f.succeed(1, 'old')
  assert.equal(f.page.imageSources.get(f.ref.url), 'data:image/webp;base64,replacement')
})

test('link recovery does not replenish the single native force refresh', async () => {
  const f = fixture()
  await f.succeed(0, 'initial')
  f.page.localImagePreviews = new Map()
  f.page.handleNativeImageError(f.ref.url, f.ref)
  assert.equal(f.calls[1].skipCache, true)
  await f.fail(1, 'NOT_CONNECTED')
  f.open('next')
  assert.equal(f.calls[2].skipCache, false)
  await f.succeed(2, 'recovered')
  f.page.handleNativeImageError(f.ref.url, f.ref)
  assert.equal(f.calls.length, 3)
  assert.equal(f.page.imageStatus(f.ref.url), 'error')
})

test('a four-image gallery keeps unloaded positions and requests only the page selected', () => {
  const pageMethods = source.slice(source.indexOf('  private openImagePreview('), source.indexOf('\n  //', source.indexOf('  private showGallery(')))
  const viewer = read('components/ImageViewer')
  const settle = viewer.slice(viewer.indexOf('  private settlePan('), viewer.indexOf('  private updateViewport('))
  const Gallery = Function('AppServices', 'uiAnimateFastState', stripTypeScriptTypes('class Gallery {' + pageMethods + settle + '}') + ';return Gallery')(
    { instance: { localAttachmentPreviews: { read: () => '' } } }, (_, apply) => apply())
  const calls = []
  const gallery = Object.assign(new Gallery(), {
    imageSources: new Map([['one', '1'], ['three', '3']]), localImagePreviews: new Map(), messageGalleries: new WeakMap(),
    imageStatus() { return 'idle' },
    getUIContext() {}, reclamp() {}, ensureImageSource(key, ref) { calls.push([key, ref.url]) },
    onPage(index) { this.loadPreview(index) }
  })
  const group = ['one', 'two', 'three', 'four'].map(url => ({ url }))
  gallery.openImagePreview(group[2], group)
  gallery.imageIndex = gallery.previewStart
  gallery.sources = gallery.previewResolved
  gallery.imageSources.set('unrelated', '5')
  gallery.syncPreview()
  assert.equal(gallery.previewResolved, gallery.sources)
  assert.equal(gallery.imageIndex, 2)
  assert.deepEqual(gallery.sources, ['1', '', '3', ''])
  assert.deepEqual(calls, [])
  gallery.settlePan(1)
  assert.deepEqual(calls, [['two', 'two']])
  gallery.imageSources.set('two', '2')
  gallery.syncPreview()
  assert.deepEqual(gallery.previewResolved, ['1', '2', '3', ''])
})
