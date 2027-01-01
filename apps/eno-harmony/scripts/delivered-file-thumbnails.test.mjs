import {attachmentPreviewKind} from '../entry/src/main/ets/core/chat/groupCards.js'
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
const attachmentFileTypes = read('core/attachments/AttachmentFileTypes').replaceAll('export ', '')
const helperStubs = `
class RemoteImageRef {
  url = ''; base64 = ''; originalName = ''; name = ''; mimeType = ''; size = 0; sha256 = '';
}
${attachmentFileTypes}
function findSubagentGroupByKey(items, key) {
  return items.find(item => item.type === 'subagent_group' && item.key === key) ?? null;
}
function uiAnimateState(_context, action) { action() }
function isAbsoluteMediaPath(value) {
  return value.startsWith('/') || /^[A-Za-z]:[\\/]/.test(value) || value.startsWith('\\\\');
}
function splitFileReferenceLocation(raw) {
  return { path: raw.trim() };
}
function queryValue(query, key) {
  const pairs = query.split('&');
  for (const pair of pairs) {
    const eq = pair.indexOf('=');
    if (eq <= 0 || pair.slice(0, eq) !== key) continue;
    try { return decodeURIComponent(pair.slice(eq + 1)); } catch { return ''; }
  }
  return '';
}
function recordOrEmpty(value) {
  if (value !== undefined && value !== null && typeof value === 'object' && !Array.isArray(value)) return value;
  return {};
}
function readStr(obj, key) {
  if (obj === undefined || obj === null) return '';
  const v = obj[key];
  return typeof v === 'string' ? v : '';
}
`
const subscription = source.slice(source.indexOf('    this.pickerFavoriteUnsubscribe ='), source.indexOf('    this.registerComposerBack?.('))
const methods = source.slice(source.indexOf('  private ensureImageSource('), source.indexOf('  private markdownImageRef('))
  + source.slice(source.indexOf('  private resolveImageUrl('), source.indexOf('  private ossUrlRouteGeneration'))
const deliveredMethods = source.slice(source.indexOf('  private ensureDeliveredFileThumbnails('), source.indexOf('  private ensureImageSource('))
const normalizeMethod = source.slice(source.indexOf('  private normalizeMarkdownImageUrl('), source.indexOf('  private resolveImageUrl('))
const imageUrlsMethod = source.slice(source.indexOf('  private ensureImageUrls('), source.indexOf('  private ensureDeliveredFileThumbnails('))
const subagentMethods = source.slice(source.indexOf('  private currentSubagentDetail('), source.indexOf('  private closeSubagentDetail('))
const between = (from, to) => source.slice(source.indexOf(from), source.indexOf(to, source.indexOf(from)))
const expandMethods = between('  private toggleWorkGroup(', '  private loadDeferredWorkChildren(')
  + between('  private revealFocusedMessage(', '  private focusMessageTarget(')
  + source.match(/  private toggleExpanded\([\s\S]*?\n  }\n/)[0] + source.match(/  private isIn\([\s\S]*?\n  }\n/)[0]
const allMethods = subagentMethods + expandMethods + methods + imageUrlsMethod + deliveredMethods + normalizeMethod
const create = Function('AppServices', 'hilog', 'normalizeImageUrlScheme', 'parseAttachmentOssRef', 'isImageMimeType', 'attachmentPreviewKind',
  stripTypeScriptTypes(errorClass + '\n' + media + '\n' + helperStubs + '\nclass Page { subscribe() {\n' + subscription + '\n}\n' + allMethods +
    '\n}\n') + 'return { Page, DlError }')

function makePage(isShared = false) {
  const calls = []
  let listener
  let connection = 'initial'
  let linked = false
  const sharedFetchCalls = []
  const app = {
    client: { connectionIdentity: () => connection },
    hasDeviceLink: () => linked, isSharedTaskPeer: () => isShared,
    localAttachmentPreviews: { read() {} },
    onModulePush(callback) { listener = callback },
    sharedGuest(device) {
      return {
        fetch(url) {
          const request = Promise.withResolvers()
          sharedFetchCalls.push({ ...request, device, url })
          return request.promise
        }
      }
    },
    messages: { fetchRemoteMedia(device, url, thumbnail, skipCache) {
      const request = Promise.withResolvers()
      calls.push({ ...request, device, url, thumbnail, skipCache })
      return request.promise
    } },
  }
  const { Page, DlError } = create({ instance: app }, { info() {}, debug() {} }, url => url, () => null, () => true, attachmentPreviewKind)
  const page = Object.assign(new Page(), {
    deviceId: 'host', imageStates: new Map(), imageSources: new Map(), imageResolutions: new Map(),
    interruptedImages: new Map(), syncCloudStall() {}, items: [], questionReadingSection: null,
    subagentDetailKey: '', holdDisclosure() {}, loadDeferredWorkChildren() {}, expandedWorkGroups: [], getUIContext() {},
    renderItemContainsClientId(row, clientId) { return row.clientId === clientId || (row.children ?? []).some(child => child.clientId === clientId) },
    session() { return { workingDir: '/task', remoteHostId: '' } },
  })
  page.subscribe()
  return { calls, page, app, DlError, sharedFetchCalls,
    async succeed(index, value) {
      calls[index].resolve({ inlineBase64: value, mimeType: 'image/webp' })
      await setImmediate()
    },
    async fail(index, code) {
      calls[index].reject(new DlError(code, 'request failed', true))
      await setImmediate()
    },
    async succeedShared(index, getUrl) {
      sharedFetchCalls[index].resolve({ getUrl })
      await setImmediate()
    },
  }
}

function makeFile(name, url, path) {
  return { url, path, title: name, name, bytes: 1024, delivery: 'explicit' }
}

test('thumbnail states map uses file.url as key with resolvedUrl and status after download', async () => {
  const f = makePage(false)
  const file = makeFile('a (1).png', 'xdt-file://local/?path=%2Ftask%2Fa%20(1).png', '/task/a (1).png')
  f.page.ensureDeliveredFileThumbnails([file])
  assert.equal(f.calls.length, 1)
  assert.equal(f.calls[0].url, f.page.deliveredFileImageRef(file).url)
  await f.succeed(0, 'thumbdata')
  const states = f.page.deliveredFileThumbnailStates([file])
  assert.equal(states.get(file.url).resolvedUrl, 'data:image/webp;base64,thumbdata')
  assert.equal(states.get(file.url).status, 'ready')
})

test('shared task uses file.url directly as image key', async () => {
  const f = makePage(true)
  const file = makeFile('photo.jpg', 'xdt-file://local/?path=%2Ftask%2Fphoto.jpg', '/task/photo.jpg')
  f.page.ensureDeliveredFileThumbnails([file])
  assert.equal(f.calls.length, 0)
  assert.equal(f.sharedFetchCalls.length, 1)
  const ref = f.page.deliveredFileImageRef(file)
  assert.equal(ref.url, file.url)
  await f.succeedShared(0, 'shared-thumb-url')
  const states = f.page.deliveredFileThumbnailStates([file])
  assert.equal(states.get(file.url).resolvedUrl, 'shared-thumb-url')
})

test('non-image files do not trigger thumbnail download', () => {
  const f = makePage(false)
  const files = [
    makeFile('report.pdf', 'xdt-file://local/?path=%2Ftask%2Freport.pdf', '/task/report.pdf'),
    makeFile('data.xlsx', 'xdt-file://local/?path=%2Ftask%2Fdata.xlsx', '/task/data.xlsx'),
  ]
  f.page.ensureDeliveredFileThumbnails(files)
  assert.equal(f.calls.length, 0)
  const states = f.page.deliveredFileThumbnailStates(files)
  assert.equal(states.size, 0)
})

test('more than five files requests only first five images on initial load', () => {
  const f = makePage(false)
  const files = []
  for (let i = 0; i < 8; i++) {
    files.push(makeFile(`img${i}.png`, `xdt-file://local/?path=%2Ftask%2Fimg${i}.png`, `/task/img${i}.png`))
  }
  f.page.ensureImageUrls([{ type: 'tool_media', images: [], files }])
  assert.equal(f.calls.length, 5)
  for (let i = 0; i < 5; i++) {
    assert.equal(f.calls[i].url, f.page.deliveredFileImageRef(files[i]).url)
  }
})

test('subagent group children images are requested when detail is opened, not before', () => {
  const f = makePage(false)
  const imgFile = makeFile('sub.png', 'xdt-file://local/?path=%2Ftask%2Fsub.png', '/task/sub.png')
  const subagentGroup = {
    type: 'subagent_group', key: 'grp1', children: [
      { type: 'tool_media', images: [], files: [imgFile] },
    ],
  }
  f.page.items = [subagentGroup]
  f.page.ensureImageUrls(f.page.items)
  assert.equal(f.calls.length, 0)
  f.page.ensureVisibleImages()
  assert.equal(f.calls.length, 0)
  f.page.openSubagentDetail(subagentGroup)
  assert.equal(f.calls.length, 1)
  assert.equal(f.calls[0].url, f.page.deliveredFileImageRef(imgFile).url)
  const later = makeFile('later.png', 'xdt-file://local/?path=%2Ftask%2Flater.png', '/task/later.png')
  subagentGroup.children.push({ type: 'tool_media', images: [], files: [later] })
  f.page.ensureVisibleImages()
  assert.equal(f.calls.length, 2)
})

function subagentWithImage(key, name) {
  const file = makeFile(name, `xdt-file://local/?path=%2Ftask%2F${name}`, `/task/${name}`)
  return { type: 'subagent_group', key, children: [{ type: 'tool_media', images: [], files: [file], clientId: name }] }
}

test('expanding a subagent group in place requests its images and later arrivals', () => {
  const f = makePage(false)
  const nested = subagentWithImage('inner', 'inner.png')
  const outer = subagentWithImage('outer', 'outer.png')
  outer.children.push(nested)
  f.page.items = [outer]
  f.page.ensureVisibleImages()
  assert.equal(f.calls.length, 0)
  f.page.toggleWorkGroup('outer')
  assert.equal(f.calls.length, 1)
  f.page.toggleWorkGroup('inner')
  assert.equal(f.calls.length, 2)
  outer.children.push(subagentWithImage('x', 'later.png').children[0])
  f.page.ensureVisibleImages()
  assert.equal(f.calls.length, 3)
})

test('jumping to a message inside a subagent group requests its images', () => {
  const f = makePage(false)
  const group = subagentWithImage('outer', 'outer.png')
  f.page.items = [group]
  f.page.revealFocusedMessage(group, 'outer.png')
  assert.deepEqual(f.page.expandedWorkGroups, ['outer'])
  assert.equal(f.calls.length, 1)
})
