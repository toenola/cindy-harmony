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
const code = [fn(ets('core/messages/DeliveredFiles'),'safeShareName'),fn(models, 'recordOrEmpty'), fn(models, 'readStr'), ets('core/files/WorkdirFiles'), ets('core/files/TransferCache'),
  ets('core/files/WorkdirDownloadState'), ets('core/files/InlineFile'), ets('core/files/WorkdirDownload'), ets('core/files/WorkdirSystemDownload'),
  'class Browser {' + ['pauseOnDisconnect','releaseDownloadObject','meta','search', 'readIndex', 'applyIndex', 'sizedEntry', 'stopDownload', 'nextDownload', 'waitingForDownload', 'cancelDownloadPath', 'transferFile', 'downloadFile', 'restoreDownload', 'setForeground', 'downloadNotice', 'transferring', 'readPreview'].map(method).join('\n') + '}',
].join('\n');

const MB = 1024 * 1024;
const settle = () => new Promise(resolve => setTimeout(resolve, 5));

function phone({ disk = { size: 4, mtimeMs: 7.5 }, sent = Buffer.from('data'), save = true, inline = false } = {}) {
  const stored = new Map(), tasks = new Map(), requests = [], exports = [], toasts = [], picks = [], deleted = [];
  const system = { state: 64 };
  let choice = save ? ['/picked'] : [];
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
    Action: {}, Mode: {}, State: { COMPLETED: 64, FAILED: 65 }, remove: async id => { tasks.delete(id); },
    create: async (_context, config) => {
      await system.creating;
      const task = { tid: 't' + tasks.size, config, on() {}, off() {}, start: async () => { await system.starting; stored.set(config.saveas, sent); }, resume: async () => {} };
      tasks.set(task.tid, task);
      return task;
    },
    getTask: async (_context, id) => tasks.get(id),
    show: async () => ({ progress: { state: system.state, processed: sent.length, sizes: [sent.length] } }),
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
  const picker = { DocumentSaveOptions: class {}, DocumentViewPicker: class { save = async options => { picks.push(options.newFileNames[0]); return choice; }; } };
  const app = { tasks:{confirmedComputerOffline:()=>false}, moduleScope: 'scope', usageCardOwner: 'me', auth: { getAccessToken: async () => 'token' } };
  const globals = { harmonyV12String:(_,k)=>k,fileIo, request: { agent, BasicServicesKit: {} }, util, http, picker, common: {},
    AppServices: { instance: app }, RelayRoute: { instance: { agentNet: inline ? {} : undefined, cacheScope: owner => owner } },
    getContext: () => ({ cacheDir: '/cache' }), $r: key => key.replace('app.string.', ''), uiToast: (_, text) => toasts.push(text),
    setTimeout: callback => setTimeout(callback, 0), clearTimeout() {}, workdirPreviewKind: () => 'unsupported', deleteUpload: async key => { deleted.push(key); }, exceedsAgentNetFileLimit: () => false };
  const api = Function(...Object.keys(globals), stripTypeScriptTypes(code, { mode: 'transform' })
    + '\nreturn { Browser, WorkdirEntry, WorkdirSystemDownload, DownloadReceipt };')(...Object.values(globals));
  let answer = () => ({ relPath: 'docs/report.zip', type: 'file', ...disk });
  const page = Object.assign(new api.Browser(), {
    active: true, foreground: true, failedDownloads: [], waitingDownloads: [], downloadPath: '', owner: 'me', device: 'pc', workdir: '/work', download: undefined, downloadPhase: '', heldNotice: '',
    sizeRead: 0, previewSeq: 0, searching: true, searchSeq: 0, contents: false, query: 'report',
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
  return { page, stored, requests, exports, toasts, picks, deleted, tasks, system, app, ...api,
    pick(next) { choice = next; }, leave: () => page.setForeground(false), enter: () => page.setForeground(true), answerWith(next) { answer = next; },
    async hit(contents = false) { page.contents = contents; page.search(); await settle(); return page.matches[0]; } };
}

for (const contents of [false, true]) for (const inline of [false, true]) {
  test('a file found by ' + (contents ? 'its text' : 'its name') + ' downloads ' + (inline ? 'over Agent-Net' : 'through the relay'), async () => {
    const t = phone({ inline });
    await t.page.downloadFile(await t.hit(contents));
    assert.deepEqual(t.toasts, ['workdir_download_saved']);
    assert.equal(t.stored.get('/picked')?.toString(), 'data');
    assert.deepEqual(t.exports, [['docs/report.zip', 7.5]]);
  });
}

test('a transfer that does not match the size reported for a search hit is still rejected', async () => {
  const t = phone({ sent: Buffer.from('dat') });
  await t.page.downloadFile(await t.hit());
  assert.deepEqual(t.toasts, ['workdir_download_failed']);
  assert.equal(t.stored.has('/picked'), false);
  assert.ok(t.requests.some(([op]) => op === 'stat'));
});

test('a search hit over the limit is explained before anything is transferred', async () => {
  const t = phone({ disk: { size: 100 * MB + 1, mtimeMs: 7.5 } });
  await t.page.downloadFile(await t.hit());
  assert.deepEqual(t.toasts, ['workdir_download_limit']);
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
  assert.deepEqual([t.page.downloadPhase, t.toasts], ['', []]);
  reply.resolve({ type: 'file', size: 4, mtimeMs: 7.5 });
  await run;
  assert.deepEqual([t.page.downloadPhase, t.toasts, t.exports.length], ['', [], 0]);
});

test('a finished download opens the save picker, and cancelling it leaves nothing behind', async () => {
  for (const inline of [false, true]) {
    const t = phone({ save: false, inline }), row = await t.hit();
    await t.page.downloadFile(row);
    assert.equal(t.picks.length, 1);
    assert.deepEqual([t.page.downloadPhase, t.toasts], ['', []]);
    t.leave();
    t.enter();
    t.page.restoreDownload();
    await settle();
    assert.equal(t.picks.length, 1);
    assert.deepEqual([t.page.downloadPhase, t.toasts], ['', []]);
    t.pick(['/picked']);
    await t.page.downloadFile(row);
    assert.equal(t.picks.length, 2);
    assert.equal(t.exports.length, 1);
    assert.equal(t.stored.get('/picked')?.toString(), 'data');
    assert.deepEqual(t.toasts, ['workdir_download_saved']);
  }
});

test('a download left running shows progress on return and asks where to save once', async () => {
  const t = phone({ save: false }), row = await t.hit();
  t.system.state = 1;
  const run = t.page.downloadFile(row);
  await settle();
  assert.deepEqual([t.page.downloadPhase, t.page.downloadTotal], ['downloading', 4]);
  t.leave();
  await run;
  assert.deepEqual([t.page.downloadPhase, t.toasts, t.picks.length], ['', [], 0]);
  t.enter();
  await settle();
  assert.equal(t.page.downloadPhase, 'downloading');
  t.leave();
  await settle();
  t.system.state = 64;
  t.enter();
  await settle();
  assert.deepEqual([t.page.downloadPhase, t.toasts, t.picks.length, t.exports.length], ['', [], 1, 1]);
  t.leave();
  t.enter();
  await settle();
  assert.equal(t.picks.length, 1);
});

test('returning before the previous wait has ended still picks the download up again', async () => {
  const t = phone({ save: false }), row = await t.hit();
  t.system.state = 1;
  void t.page.downloadFile(row);
  await settle();
  t.leave();
  t.enter();
  await settle();
  assert.equal(t.page.downloadPhase, 'downloading');
  t.system.state = 64;
  await settle();
  assert.equal(t.picks.length, 1);
});

test('two pages following the same download ask where to save once', async () => {
  const t = phone({ save: false }), row = await t.hit();
  t.system.state = 1;
  void t.page.downloadFile(row);
  await settle();
  const other = Object.assign(new t.Browser(), t.page, { download: undefined, receipt: undefined, downloadPhase: '', downloadPath: '', waitingDownloads: [] });
  other.restoreDownload();
  await settle();
  assert.equal(other.downloadPhase, 'downloading');
  t.system.state = 64;
  await settle();
  assert.deepEqual([t.picks.length, other.downloadPhase, t.page.downloadPhase], [1, '', '']);
});

test('a connection that drops during the transfer or while choosing does not lose the file', async () => {
  const t = phone(), row = await t.hit(), choice = Promise.withResolvers();
  t.system.state = 1;
  t.pick(choice.promise);
  const run = t.page.downloadFile(row);
  await settle();
  t.app.moduleScope = 'reconnected';
  await settle();
  assert.equal(t.page.downloadPhase, 'downloading');
  t.system.state = 64;
  await settle();
  assert.equal(t.page.downloadPhase, 'saving');
  t.leave();
  t.app.moduleScope = 'reconnected again';
  t.enter();
  choice.resolve(['/picked']);
  await run;
  assert.equal(t.stored.get('/picked')?.toString(), 'data');
  assert.deepEqual(t.toasts, ['workdir_download_saved']);
  assert.deepEqual(t.deleted, ['object']);
  assert.equal(t.picks.length, 1);
});

test('cancelling a transfer ends it without a notice and does not bring it back', async () => {
  const t = phone(), row = await t.hit();
  t.system.state = 1;
  const run = t.page.downloadFile(row);
  await settle();
  t.page.stopDownload(false);
  assert.equal(t.page.transferring(), false);
  await run;
  t.leave();
  t.enter();
  await settle();
  assert.deepEqual([t.page.downloadPhase, t.toasts, t.picks.length], ['', [], 0]);
  assert.equal([...t.stored.keys()].some(path => path.startsWith('/cache/workdir-exports/')), false);
});

test('a save that fails says so and the next tap asks again without downloading', async () => {
  const t = phone(), row = await t.hit();
  t.pick(Promise.reject(new Error('picker')));
  await t.page.downloadFile(row);
  assert.deepEqual([t.page.downloadPhase, t.toasts], ['', ['workdir_download_save_failed']]);
  t.pick(['/picked']);
  await t.page.downloadFile(row);
  assert.deepEqual([t.toasts.at(-1), t.exports.length], ['workdir_download_saved', 1]);
});

test('an interruption in the background is explained once the user is back', async () => {
  const t = phone(), row = await t.hit(), reply = Promise.withResolvers();
  t.answerWith(() => reply.promise);
  const run = t.page.downloadFile(row);
  t.leave();
  assert.deepEqual(t.toasts, []);
  t.enter();
  t.leave();
  t.enter();
  assert.deepEqual(t.toasts, ['workdir_download_interrupted']);
  reply.resolve({ type: 'file', size: 4, mtimeMs: 7.5 });
  await run;
  assert.equal(t.exports.length, 0);
});

for (const step of ['creating', 'starting']) {
  test('cancelling while the system download is ' + step + ' discards it for good', async () => {
    const t = phone(), row = await t.hit(), gate = Promise.withResolvers();
    t.system[step] = gate.promise;
    const run = t.page.downloadFile(row);
    await settle();
    t.page.stopDownload(false);
    gate.resolve();
    await run;
    await settle();
    t.leave();
    t.enter();
    await settle();
    assert.deepEqual([t.page.downloadPhase, t.toasts, t.picks], ['', [], []]);
    assert.deepEqual([...t.stored.keys()].filter(path => path.startsWith('/cache/workdir-exports/')), []);
    assert.equal(t.tasks.size, 0);
    assert.deepEqual(t.deleted, ['object']);
  });

  test('leaving while the system download is ' + step + ' keeps it and asks where to save once', async () => {
    const t = phone(), row = await t.hit(), gate = Promise.withResolvers();
    t.system[step] = gate.promise;
    const run = t.page.downloadFile(row);
    await settle();
    t.leave();
    t.enter();
    gate.resolve();
    await run;
    await settle();
    assert.deepEqual([t.toasts, t.picks.length, t.exports.length], [['workdir_download_saved'], 1, 1]);
  });
}

test('leaving while a system download fails to start is explained', async () => {
  const t = phone(), row = await t.hit(), gate = Promise.withResolvers();
  t.system.creating = gate.promise;
  const run = t.page.downloadFile(row);
  await settle();
  t.leave();
  gate.reject(new Error('agent'));
  await run;
  t.enter();
  await settle();
  assert.deepEqual([t.toasts, t.picks, t.deleted], [['workdir_download_interrupted'], [], ['object']]);
});

test('two exports selected together reach the picker in order without duplicate transfers', async()=>{
 const t=phone(), row=await t.hit(), gate=Promise.withResolvers()
 t.system.starting=gate.promise
 const first=t.page.downloadFile(row)
 const other=new t.WorkdirEntry('second.zip','second.zip',false,4,8)
 await t.page.downloadFile(other)
 await t.page.downloadFile(other)
 await settle()
 assert.equal(t.exports.length,1)
 gate.resolve()
 await first
 await settle()
 assert.deepEqual(t.picks,['report.zip','second.zip'])
})
test('resume checks the host version before reusing partial bytes',async()=>{
 const t=phone(),row=await t.hit()
 t.system.state=1
 const run=t.page.downloadFile(row)
 await settle()
 t.leave()
 await run
 t.answerWith(()=>({type:'file',size:4,mtimeMs:9}))
 t.system.state=64
 t.enter()
 await settle()
 assert.deepEqual(t.exports,[[row.path,7.5],[row.path,9]])
 assert.equal(t.tasks.size,0)
})
test('account exit removes only this owners partial and completed files',()=>{
 const t=phone()
 for(const owner of ['me','other']){
  const r=Object.assign(new t.DownloadReceipt(),{owner})
  t.page.systemDownload.create(r)
  t.stored.set(t.page.systemDownload.file(r),Buffer.from('part'))
 }
 t.page.systemDownload.removeOwner('me')
 assert.deepEqual(t.page.systemDownload.records().map(r=>r.owner),['other'])
 assert.equal([...t.stored.keys()].filter(path=>path.endsWith('.part')).length,1)
})
test('queued cancellation leaves the current transfer intact',async()=>{
 const t=phone(),row=await t.hit()
 t.system.state=1
 const run=t.page.downloadFile(row)
 await settle()
 await t.page.downloadFile(new t.WorkdirEntry('b','b',false,4,8))
 t.system.state=64
 assert.equal(t.page.waitingDownloads.length,1)
 t.page.cancelDownloadPath('b')
 t.system.state=64
 await run
 assert.deepEqual(t.picks,['report.zip'])
})
test('separate folder panels share one transfer slot and release it before saving',async()=>{
 const t=phone(), gate=Promise.withResolvers(), choice=Promise.withResolvers()
 t.system.starting=gate.promise
 t.pick(choice.promise)
 const other=Object.assign(new t.Browser(),t.page,{waitingDownloads:[],downloadPath:''})
 const first=t.page.downloadFile(new t.WorkdirEntry('a','a',false,4,8))
 const second=other.downloadFile(new t.WorkdirEntry('b','b',false,4,8))
 await settle()
 const count=t.exports.length
 gate.resolve()
 await settle()
 const completed=t.exports.length
 choice.resolve([])
 await Promise.all([first,second])
 assert.equal(count,1)
 assert.equal(completed,2)
})
test('a disconnected preparation resumes on connectivity and never replays a cancelled request',async()=>{
 const t=phone(), row=await t.hit(), gate=Promise.withResolvers()
 t.answerWith(()=>gate.promise)
 const run=t.page.downloadFile(row)
 t.page.downloadsPaused=true
 t.page.stopDownload(true)
 gate.resolve({type:'file',size:4,mtimeMs:7.5})
 await run
 assert.equal(t.exports.length,0)
 t.page.downloadsPaused=false
 t.page.restoreDownload()
 await settle()
 assert.deepEqual(t.picks,['report.zip'])
})
for(const code of ['NOT_CONNECTED','LINK_NOT_OPEN','NETWORK_UNAVAILABLE'])test('offline version read pauses '+code,async()=>{
 const t=phone(),row=await t.hit()
 t.answerWith(()=>{throw Object.assign(Error('offline'),{code})})
 await t.page.downloadFile(row,true)
 assert.equal(t.page.waitingDownloads[0]?.path,row.path)
 assert.deepEqual(t.toasts,[])
})
test('cancelling paused file removes its cloud staging object',async()=>{
 const t=phone(),row=await t.hit()
 const receipt={owner:'me',root:'/work',device:'pc',path:row.path,object:'stage'}
 t.page.systemDownload={records:()=>[receipt],remove(){}}
 t.page.waitingDownloads=[row]
 t.page.cancelDownloadPath(row.path)
 await settle()
 assert.deepEqual(t.deleted,['stage'])
})
test('active OS download keeps progress while computer is offline and stat failures stay in row',async()=>{
 const t=phone(),row=await t.hit()
 t.page.downloadPath=row.path;t.page.downloadPhase='downloading';t.page.downloadsPaused=true
 t.page.receipt={task:'t'};t.page.transferPercent=()=>65
 assert.equal(t.page.meta(row),'65%')
 t.page.transferPercent=()=>-1
 assert.equal(t.page.meta(row),'v160_device_downloading')
 Object.assign(t.page,{downloadPath:'',downloadPhase:'',downloadsPaused:false,receipt:undefined})
 t.answerWith(()=>{throw Error('failure')})
 await t.page.downloadFile(row,true)
 assert.equal(t.page.meta(row),'v171_downloadFailed')
})
test('system save uses the same safe file name as sharing',async()=>{
 const t=phone(),row=await t.hit()
 row.name='a:b?.zip';row.modified=7.5;row.size=4
 await t.page.downloadFile(row)
 assert.deepEqual(t.picks,['a_b_.zip'])
})
