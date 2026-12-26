// Tier 1. A search hit carries no size; downloading it must verify against the size the computer reports.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import test from 'node:test';

const read = path => readFileSync(new URL('../entry/src/main/ets/' + path + '.ets', import.meta.url), 'utf8');
const ets = path => read(path).replace(/^import [\s\S]*?;$/gm, '').replace(/^export /gm, '');
const browser = read('pages/files/WorkdirBrowser');
const method = name => {
  const start = browser.search(new RegExp('^  private (?:async )?' + name + '\\(', 'm'));
  return start < 0 ? '' : browser.slice(start, browser.indexOf('\n  }\n', start) + 5);
};
const fn = (source, name) => {
  const start = source.indexOf('function ' + name + '(');
  return source.slice(start, source.indexOf('\n}', start) + 2);
};
const models = ets('core/tasks/TaskModels');
const code = [fn(models, 'recordOrEmpty'), fn(models, 'readStr'), ets('core/files/WorkdirFiles'), ets('core/files/TransferCache'),
  ets('core/files/WorkdirDownloadState'), ets('core/files/InlineFile'), ets('core/files/WorkdirDownload'), ets('core/files/WorkdirSystemDownload'),
  'class Browser {' + ['search', 'readIndex', 'applyIndex', 'sizedEntry', 'stopDownload', 'downloadFile', 'restoreDownload', 'readPreview'].map(method).join('\n') + '}',
].join('\n');

const MB = 1024 * 1024;
const settle = () => new Promise(resolve => setTimeout(resolve, 5));

function phone({ disk = { size: 4, mtimeMs: 7.5 }, sent = Buffer.from('data'), save = true, inline = false } = {}) {
  const stored = new Map(), tasks = new Map(), requests = [], exports = [], toasts = [];
  const put = (path, data) => stored.set(path, Buffer.concat([stored.get(path), Buffer.from(data)]));
  const fileIo = {
    OpenMode: { CREATE: 1, WRITE_ONLY: 2, TRUNC: 4, READ_ONLY: 0 },
    accessSync: path => path === '/cache/workdir-exports' || stored.has(path), mkdirSync() {}, listFile: async () => [],
    listFileSync: directory => [...stored.keys()].filter(path => path.startsWith(directory + '/')).map(path => path.slice(directory.length + 1)),
    openSync(path) { stored.set(path, Buffer.alloc(0)); return { fd: path }; },
    writeSync(path, data) { put(path, data); return data.byteLength ?? data.length; },
    closeSync() {}, close: async () => {}, readTextSync: path => stored.get(path).toString(),
    renameSync(from, to) { stored.set(to, stored.get(from)); stored.delete(from); },
    statSync: path => ({ size: stored.get(path).length }), unlinkSync: path => stored.delete(path),
    copyFile: async (from, to) => { stored.set(to, stored.get(from)); },
  };
  const agent = {
    Action: {}, Mode: {}, State: { COMPLETED: 64, FAILED: 65 }, remove: async () => {},
    create: async (_context, config) => {
      const task = { tid: 't' + tasks.size, config, on() {}, off() {}, start: async () => { stored.set(config.saveas, sent); } };
      tasks.set(task.tid, task);
      return task;
    },
    getTask: async (_context, id) => tasks.get(id),
    show: async () => ({ progress: { state: 64, processed: sent.length, sizes: [sent.length] } }),
  };
  const http = { RequestMethod: {}, createHttp: () => {
    const on = {};
    return { on(name, callback) { on[name] = callback; }, destroy() {},
      async requestInStream() { on.dataReceive(sent); on.dataEnd(); return 200; } };
  } };
  const util = {
    generateRandomUUID: () => crypto.randomUUID(),
    Base64Helper: class { decodeSync(text) { return new Uint8Array(Buffer.from(text, 'base64')); } },
  };
  const picker = { DocumentSaveOptions: class {}, DocumentViewPicker: class { save = async () => save ? ['/picked'] : []; } };
  const app = { moduleScope: 'scope', auth: { getAccessToken: async () => null } };
  const globals = { fileIo, request: { agent, BasicServicesKit: {} }, util, http, picker, common: {},
    AppServices: { instance: app }, RelayRoute: { instance: { agentNet: inline ? {} : undefined, cacheScope: owner => owner } },
    getContext: () => ({ cacheDir: '/cache' }), $r: key => key.replace('app.string.', ''), uiToast: (_, text) => toasts.push(text),
    setTimeout: callback => setTimeout(callback, 0), clearTimeout() {}, workdirPreviewKind: () => 'unsupported', deleteUpload: async () => {} };
  const api = Function(...Object.keys(globals), stripTypeScriptTypes(code, { mode: 'transform' })
    + '\nreturn { Browser, WorkdirEntry, WorkdirSystemDownload, DownloadReceipt };')(...Object.values(globals));
  let answer = () => ({ relPath: 'docs/report.zip', type: 'file', ...disk });
  const page = Object.assign(new api.Browser(), {
    active: true, foreground: true, owner: 'me', device: 'pc', workdir: '/work', download: undefined, downloadPhase: '', downloadError: '',
    downloadEntry: null, downloadReady: false, sizeRead: 0, previewSeq: 0, searching: true, searchSeq: 0, contents: false, query: 'report',
    current: () => true, getUIContext: () => ({ getHostContext: () => undefined }), releaseTextPages() {},
    systemDownload: new api.WorkdirSystemDownload({ cacheDir: '/cache' }),
    async call(request, current) {
      requests.push([request.op, request.relPath]);
      if (request.op === 'listAllFiles') return { files: ['docs/report.zip'] };
      if (request.op === 'searchCollect') return { matches: [{ relPath: 'docs/report.zip', lineNumber: 3, lineText: 'the report' }] };
      const value = await answer();
      if (!current()) throw new Error('OWNER_CHANGED');
      return value;
    },
    previewMedia: () => ({ async exportUrl(path, modified, _current, _resolve, _release, take) {
      exports.push([path, modified]);
      if (inline) return 'data:application/zip;base64,' + sent.toString('base64');
      take('object');
      return 'https://files/object';
    } }),
  });
  return { page, stored, requests, exports, toasts, ...api, answerWith(next) { answer = next; },
    async hit(contents = false) { page.contents = contents; page.search(); await settle(); return page.matches[0]; } };
}

for (const contents of [false, true]) for (const inline of [false, true]) {
  test('a file found by ' + (contents ? 'its text' : 'its name') + ' downloads ' + (inline ? 'over Agent-Net' : 'through the relay'), async () => {
    const t = phone({ inline });
    await t.page.downloadFile(await t.hit(contents));
    assert.equal(t.page.downloadError, '');
    assert.deepEqual(t.toasts, ['workdir_download_saved']);
    assert.equal(t.stored.get('/picked')?.toString(), 'data');
    assert.deepEqual(t.exports, [['docs/report.zip', 7.5]]);
  });
}

test('a transfer that does not match the size reported for a search hit is still rejected', async () => {
  const t = phone({ sent: Buffer.from('dat') });
  await t.page.downloadFile(await t.hit());
  assert.equal(t.page.downloadError, 'workdir_download_failed');
  assert.equal(t.stored.has('/picked'), false);
  assert.ok(t.requests.some(([op]) => op === 'stat'));
});

test('a search hit over the limit is explained before anything is transferred', async () => {
  const t = phone({ disk: { size: 100 * MB + 1, mtimeMs: 7.5 } });
  await t.page.downloadFile(await t.hit());
  assert.equal(t.page.downloadError, 'workdir_download_limit');
  assert.deepEqual(t.exports, []);
});

for (const [name, modified, reused] of [['the same version', 7.5, true], ['an older version of the same size', 6, false]]) {
  test('a finished download of ' + name + (reused ? ' is reused' : ' is not reused') + ' from search', async () => {
    const t = phone();
    const receipt = Object.assign(new t.DownloadReceipt(), { owner: 'me', device: 'pc', root: '/work', path: 'docs/report.zip',
      name: 'report.zip', size: 4, modified, ready: true });
    t.page.systemDownload.create(receipt);
    t.stored.set(t.page.systemDownload.file(receipt), Buffer.from('kept'));
    await t.page.downloadFile(await t.hit());
    assert.equal(t.stored.get('/picked')?.toString(), reused ? 'kept' : 'data');
    assert.equal(t.exports.length, reused ? 0 : 1);
  });
}

test('cancelling while the size is being read stops the download', async () => {
  const t = phone(), row = await t.hit(), reply = Promise.withResolvers();
  t.answerWith(() => reply.promise);
  const run = t.page.downloadFile(row);
  assert.equal(t.page.downloadPhase, 'preparing');
  await t.page.downloadFile(row);
  assert.equal(t.requests.filter(([op]) => op === 'stat').length, 1);
  t.page.stopDownload(false);
  assert.deepEqual([t.page.downloadPhase, t.page.downloadError], ['', '']);
  reply.resolve({ type: 'file', size: 4, mtimeMs: 7.5 });
  await run;
  assert.deepEqual([t.page.downloadPhase, t.page.downloadError, t.exports.length], ['', '', 0]);
});

test('opening another file clears a failed download notice and keeps a file waiting to be saved', async () => {
  const failed = phone({ sent: Buffer.from('dat') });
  const row = await failed.hit();
  await failed.page.downloadFile(row);
  failed.page.readPreview(row);
  assert.equal(failed.page.downloadError, 'workdir_download_failed');
  failed.page.readPreview(new failed.WorkdirEntry('next.zip', 'next.zip', false, 1, 1));
  assert.equal(failed.page.downloadError, '');

  const waiting = phone({ save: false });
  await waiting.page.downloadFile(await waiting.hit());
  waiting.page.readPreview(new waiting.WorkdirEntry('next.zip', 'next.zip', false, 1, 1));
  assert.equal(waiting.page.downloadError, 'workdir_download_ready');
});
