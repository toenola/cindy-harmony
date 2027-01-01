// Tier 1. Files returned by the Agent-Net host as data addresses must reach previews and downloads byte for byte.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { test } from 'node:test';

const app = path => readFileSync(new URL('../' + path, import.meta.url), 'utf8');
const ets = path => app('entry/src/main/ets/' + path).replace(/^import [\s\S]*?;$/gm, '').replace(/^export /gm, '');
const between = (text, from, to) => {
  const start = text.indexOf(from);
  assert.notEqual(start, -1, from);
  return text.slice(start, text.indexOf(to, start));
};

const hostDownload = between(app('native/portable/host.ts'), 'async download(key) {', '\n      async deleteMedia').trim().replace(/,$/, '');

const mediaBase64 = between(ets('core/device-link/AgentNetSocket.ets'), 'async mediaBase64(', '  attachmentRoute(');
const mediaHost = Function('util', stripTypeScriptTypes('const host = {' + mediaBase64 + '};') + 'return host;')({
  Base64Helper: class { async encodeToString(bytes) { return Buffer.from(bytes).toString('base64'); } },
});

function hostFile(bytes, contentType, size = bytes.byteLength) {
  const { download } = Function('guard', 'parseAgentNetMediaKey', 'config', 'openNativeMediaReader', 'client', 'engine', 'host',
    'return {' + hostDownload + '};')(
    () => {}, () => ({ slot: 'relay', networkId: 'network', contentType }),
    { relayId: 'relay', certificate: { networkId: 'network' } },
    async () => ({ size, close: async () => {}, read: async (_start, _end, write) => write(bytes, 0) }), {}, {}, mediaHost);
  return download('key');
}

function phone() {
  const stored = new Map();
  const requests = [];
  const fileIo = {
    OpenMode: { CREATE: 1, WRITE_ONLY: 2, TRUNC: 4, READ_ONLY: 0 },
    listFile: async () => [],
    openSync(path, mode) {
      if (mode === 0 && !stored.has(path)) throw new Error('ENOENT');
      if (mode !== 0) stored.set(path, Buffer.alloc(0));
      return { fd: path };
    },
    writeSync(path, data) { stored.set(path, Buffer.concat([stored.get(path), Buffer.from(data)])); return data.byteLength; },
    closeSync() {},
    statSync: path => ({ size: stored.get(path).length }),
    accessSync: path => stored.has(path),
    unlinkSync: path => stored.delete(path),
    async read(path, target, { offset, length }) { return stored.get(path).copy(new Uint8Array(target), 0, offset, offset + length); },
  };
  const util = {
    generateRandomUUID: () => crypto.randomUUID(),
    TextEncoder: { create: () => ({ encodeInto: text => new TextEncoder().encode(text) }) },
    TextDecoder: { create: () => ({ decodeToString: bytes => new TextDecoder().decode(bytes) }) },
    Base64Helper: class {
      decodeSync(text) {
        assert.equal(text.length % 4, 0, 'incomplete base64');
        return new Uint8Array(Buffer.from(text, 'base64'));
      }
    },
  };
  const http = {
    RequestMethod: {},
    createHttp: () => ({ on() {}, destroy() {}, async requestInStream(url) { requests.push(url); throw new Error('not a normalized URL'); } }),
  };
  const sources = ['TransferCache', 'WorkdirDownloadState', 'InlineFile', 'WorkdirDownload', 'TextPreviewPages', 'TextPreviewFile',
    'TextAttachmentPreview'].map(name => ets('core/files/' + name + '.ets')).join('\n');
  const api = Function('fileIo', 'util', 'http', 'picker', 'HarmonyHttp', 'readExactFileBytes',
    stripTypeScriptTypes(sources, { mode: 'transform' }) + '\nreturn { WorkdirDownload, downloadTextPreviewFile, loadTextAttachmentPreview };')(
    fileIo, util, http, {}, class {}, () => new ArrayBuffer(0));
  return { ...api, stored, requests, context: { cacheDir: '/cache' } };
}

const current = () => true;
const files = [
  ['a text file with a charset', 'text/plain; charset=utf-8', Buffer.from('第三方声明 line\n'.repeat(40_000))],
  ['a PDF', 'application/pdf', Buffer.concat([Buffer.from('%PDF-1.7\n'), Buffer.from(Array.from({ length: 300_001 }, (_, i) => i % 256))])],
];
for (const [name, contentType, content] of files) {
  for (const extra of [0, 1, 2]) {
    test(name + ' read over Agent-Net is stored unchanged with ' + extra + ' trailing bytes', async () => {
      const bytes = Buffer.concat([content, Buffer.alloc(extra, 'x')]);
      const { WorkdirDownload, context, stored, requests } = phone();
      const download = new WorkdirDownload(context);
      await download.receive(await hostFile(bytes, contentType), current, () => {});
      assert.ok(stored.get(download.path).equals(bytes));
      assert.deepEqual(requests, []);
    });
  }
}

test('a large text attachment read over Agent-Net opens as pages and removes its file afterwards', async () => {
  const { loadTextAttachmentPreview, context, stored } = phone();
  const text = 'first line\n' + 'x'.repeat(99).concat('\n').repeat(4_000);
  const preview = await loadTextAttachmentPreview(context, await hostFile(Buffer.from(text), 'text/plain'), current);
  assert.ok(preview.pages.count > 1);
  assert.match(await preview.pages.read(0), /^first line\n/);
  preview.pages.release();
  assert.equal(stored.size, 0);
});

test('a small text attachment read over Agent-Net shows its whole text', async () => {
  const { loadTextAttachmentPreview, context } = phone();
  const preview = await loadTextAttachmentPreview(context, await hostFile(Buffer.from('短文本'), 'text/plain'), current);
  assert.deepEqual([preview.text, preview.truncated], ['短文本', false]);
});

test('a file over the Agent-Net limit is explained in the folder and when sharing', async () => {
  const error = await hostFile(new Uint8Array(0), 'application/pdf', 30 * 1024 * 1024 + 1).catch(reason => reason);
  const browser = app('entry/src/main/ets/pages/files/WorkdirBrowser.ets');
  const failure = between(browser, 'private failure(error: Error): string {', '\n  }').replace('private ', '') + '\n}';
  const { Folder, shareFailureKind } = Function('harmonyV12String', 'getContext', stripTypeScriptTypes(ets('core/files/InlineFile.ets')
    + '\nclass Folder {' + failure + '}\n'
    + between(ets('core/files/RemoteFileService.ets'), 'function shareFailureKind(', '\n}') + '\n}')
    + '\nreturn { Folder, shareFailureKind };')((_, key) => key, () => ({}));
  assert.equal(new Folder().failure(error), 'v170_agent_net_file_limit');
  assert.equal(shareFailureKind(error.message), 'limit');
});
