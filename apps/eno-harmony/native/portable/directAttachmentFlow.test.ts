// Run from apps/eno-harmony with sh native/portable/test-direct-flow.sh.
// Execute the ArkTS queues and upload policy with in-memory platform and RPC adapters.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { createHash } from 'node:crypto';
import { transformSync } from 'esbuild';
import { directAttachment } from './directAttachment';
import { sharedTaskHostPeer } from '../../../../packages/device-link/src/sharedTaskPeer';

const data = Buffer.alloc(1024 * 1024 + 3, 0xfc);
const sha = createHash('sha256').update(data).digest('hex');
const ticket = 'ab'.repeat(18);
const image = { uri: 'file://photo', name: 'photo.jpg', size: data.length, mimeType: 'image/jpeg' };
const code = new Map<string, Function>();
async function fixture(path: string | null = 'direct') {
  const calls: string[] = [], progress: number[] = [], chunks: Buffer[] = [];
  const auth = { sessionEpoch: 1, getAccessToken: async () => 'token' };
  const state = { path, supported: true, legacy: false, badDigest: false, device: 'pc', onCall: (_op: string) => {} };
  const listeners = new Set<() => void>();
  const subscribe = (listener: () => void) => { listeners.add(listener); return () => listeners.delete(listener); };
  const client = { backgroundPauseRevision: 0, status: 'online', getStatus: () => client.status,
    canStartUpload: () => app.appInForeground && client.status === 'online' };
  const lifecycle = new Set<(device: string, channel: string, active: boolean) => void>();
  const app = { auth, client, appInForeground: true, onStatus: subscribe,
    onModulePush(listener: (device: string, channel: string, active: boolean) => void) {
      lifecycle.add(listener);
      return () => lifecycle.delete(listener);
    } };
  const route = { onRejectionChanged: subscribe, rejection: null as string | null, agentNet: true, generation: 1, socket: null as any,
    assertGeneration(n: number) { if (n !== this.generation) throw Error('route changed'); } };
  const diagnostics: string[][] = [];
  const deps: Record<string, any> = {
    '@kit.PerformanceAnalysisKit': { hilog: { info: (_domain, _tag, _format, ...args) => diagnostics.push(args) } },
    RelayRoute: { RelayRoute: { instance: route } }, AppServices: { AppServices: { instance: app } },
    BackgroundUpload: { BackgroundUpload: { cancel() {} } },
    ImagePicker: { buildImageCandidate: async () => ({ ...image }) },
    ImagePreprocess: { readFileBytes: async () => data.buffer,
      preprocessImage: async () => ({ ...image, bytes: data.buffer }) },
    '@kit.CryptoArchitectureKit': { cryptoFramework: { createMd() {
      const hash = createHash('sha256');
      return { update: ({ data }) => hash.update(data), digest: () => ({ data: hash.digest() }) };
    } } },
    '@kit.ArkTS': { util: {
      TextEncoder: { create: () => ({ encodeInto: s => Buffer.from(s) }) },
      TextDecoder: { create: () => ({ decodeToString: b => b.toString() }) },
      Base64Helper: class {
        encodeToStringSync(b) { return b.toString('base64'); }
        decodeSync(s) { return Buffer.from(s, 'base64'); }
      },
    } },
  };
  function load(name: string) {
    const folder = ['InvokeScheduler', 'AgentNetSocket'].includes(name) ? 'device-link' : 'attachments';
    if (!code.has(name)) {
      const src = readFileSync(name === 'host' ? 'native/portable/host.ts' : 'entry/src/main/ets/core/' + folder + '/' + name + '.ets', 'utf8');
      code.set(name, new Function('module', 'require', transformSync(src, { loader: 'ts', format: 'cjs' }).code));
    }
    const mod = { exports: {} };
    code.get(name)!(mod, (id: string) => deps[id.split('/').pop()!] ?? {});
    return deps[name] = mod.exports;
  }
  deps.AgentNetPairing = { base64Url: b => Buffer.from(b).toString('base64url') };
  for (const name of ['InvokeScheduler', 'ScopedAttachmentRoutes', 'AttachmentModels', 'AttachmentOssRef',
    'ComposerAttachmentItems', 'AttachmentUpload', 'ComposerFileQueue', 'ComposerImageQueue', 'NewSessionAttachments', 'AgentNetSocket']) load(name);
  const socket = route.socket = Object.create(deps.AgentNetSocket.AgentNetSocket.prototype);
  socket.active = true; socket.guard = () => {};
  socket.invokeFile = async (device, request, guard) => {
    guard();
    const op = request.payload ? JSON.parse(request.payload).args[0].request.op : request.action;
    calls.push(device + '/' + op);
    state.onCall(op);
    if (op === 'caps') return { version: 1, streamTransport: !state.legacy, attachments: true, streamAttachments: true };
    if (op === 'stream-open') return { connection: ticket };
    if (op === 'write') chunks.push(Buffer.from(request.body, 'base64'));
    return JSON.stringify({ ok: true, result: { ticket } });
  };
  // Run the real host bridge, replacing only discovery, directory and native media I/O.
  deps.directAttachment = { directAttachment };
  deps.portableSocket = { AgentNetSocket: { openWithBindings: async () => ({
    on() {}, supports: id => state.supported && id === 'pc', pathTo: () => state.path,
  }) } };
  deps.portableClient = { PortableAgentNetClient: class {
    async directory() { return [{ certificate: { deviceId: 'pc', transportKey: 'key' } }]; }
  } };
  deps.portableBytes = { fromBase64Url: s => Buffer.from(s, 'base64url') };
  deps.index = { buildAgentNetMediaKey: () => 'encrypted-key' };
  deps.nativeMedia = { uploadNativeMedia: async (_client, _engine, device, key, size, read, options) => {
    options.assertCurrent(); calls.push(device + '/fallback'); state.onCall('fallback');
    assert.equal(key, 'key');
    const bytes = await read(0, size);
    assert.deepEqual(Buffer.from(bytes), data);
    options.onProgress(size, size);
    return { sha256: state.badDigest ? '0'.repeat(64) : createHash('sha256').update(bytes).digest('hex') };
  } };
  socket.connection = await load('host').connect('{"certificate":{}}', {
    attachmentRoute: socket.attachmentRoute.bind(socket), check() {}, command: () => '{"ok":true,"value":{}}',
  });
  const file = Object.assign(new deps.ComposerAttachmentItems.ComposerFile(),
    { name: '文档.pdf', uri: 'file://doc', status: 'failed' });
  const queue = new deps.ComposerFileQueue.ComposerFileQueue();
  queue.allowDirect = true; queue.files = [file]; queue.targetDevice = () => state.device;
  queue.onChanged = () => { if (progress.at(-1) !== file.uploadPercent) progress.push(file.uploadPercent); };
  async function send() { queue.retry(file.localId); await file.uploadTask; }
  function foreground(active: boolean) {
    app.appInForeground = active;
    lifecycle.forEach(listener => listener('', 'app-foreground', active));
  }
  function pause() {
    foreground(false);
    client.backgroundPauseRevision++;
    client.status = 'connecting';
    route.socket = undefined;
  }
  function resume() {
    if (!app.appInForeground) foreground(true);
    client.status = 'online';
    route.socket = socket;
    listeners.forEach(listener => listener());
  }
  return { app, pause, resume, foreground, lifecycle, listeners, deps, auth, route, state, calls, chunks, progress, queue, file, send, diagnostics };
}

test('existing task prefers direct transport and preserves digest, file bytes and progress', async () => {
  const f = await fixture();
  await f.send();
  assert.equal(f.file.status, 'ready', f.file.errorText);
  assert.deepEqual(f.calls, ['caps','stream-open','begin','write','write','finish','close'].map(op => 'pc/' + op));
  assert.deepEqual(Buffer.concat(f.chunks), data);
  const ref = JSON.parse(decodeURIComponent(f.file.ref.path.split('://')[1]));
  assert.deepEqual([ref.originalName, ref.size, ref.sha256], [f.file.name, data.length, sha]);
  assert.deepEqual(f.progress, [0, 99]);
  assert.deepEqual(f.diagnostics, [['direct', 'OK']]);
});

for (const mode of ['relay', 'unknown', 'unsupported', 'old', 'lost', 'no RPC']) {
  test(mode + ' uses encrypted fallback exactly once', async () => {
    const f = await fixture(mode === 'relay' ? 'relay' : mode === 'unknown' ? null : 'direct');
    if (mode === 'unsupported') f.state.supported = false;
    if (mode === 'old') f.state.legacy = true;
    if (mode === 'no RPC') f.route.socket.invokeFile = undefined;
    if (mode === 'lost') f.state.onCall = op => { if (op === 'write') f.state.path = 'relay'; };
    await f.send();
    assert.equal(f.file.status, 'ready', f.file.errorText);
    assert.equal(f.deps.AttachmentOssRef.parseAttachmentOssRef(f.file.ref.path).ossKey, 'encrypted-key');
    const expected = mode === 'lost' ? ['caps','stream-open','begin','write','cancel','close'] : mode === 'old' ? ['caps'] : [];
    assert.deepEqual(f.calls, [...expected, 'fallback'].map(op => 'pc/' + op));
  });
}

for (const change of ['remove', 'account', 'target', 'route']) {
  for (const stage of ['write', 'finish']) {
    test(change + ' during ' + stage + ' blocks stale receipt and fallback', async () => {
      const f = await fixture();
      f.state.onCall = op => {
        if (op !== stage) return;
        if (change === 'remove') f.queue.remove(f.file.localId);
        if (change === 'account') f.auth.sessionEpoch++;
        if (change === 'target') f.state.device = 'other';
        if (change === 'route') f.route.generation++;
      };
      await f.send();
      assert.ok(f.calls.includes('pc/' + stage));
      assert.equal(f.file.ref, null);
      assert.ok(!f.calls.includes('pc/fallback'));
      assert.deepEqual(f.calls.slice(f.calls.indexOf('pc/' + stage) + 1).filter(x => !['pc/cancel','pc/close'].includes(x)), []);
      if (change !== 'remove') assert.equal(f.file.status, change === 'account' ? 'uploading' : 'failed');
      if (stage === 'write') assert.deepEqual(f.progress, [0]);
    });
  }
}

test('finish failure resets direct progress before encrypted retry', async () => {
  const f = await fixture();
  f.state.onCall = op => { if (op === 'finish') throw Error('peer rejected digest'); };
  await f.send();
  assert.equal(f.file.status, 'ready', f.file.errorText);
  assert.deepEqual(f.calls.slice(-3), ['pc/cancel', 'pc/close', 'pc/fallback']);
  assert.deepEqual(f.progress, [0, 99, 0, 99]);
});

test('shared file and image stay on scoped route and fail closed after revocation', async () => {
  const f = await fixture();
  const peer = sharedTaskHostPeer('task', 'pc');
  const uploads = f.deps.AttachmentUpload;
  const sendFile = () => uploads.uploadDocument(f.file.uri, f.file.name, 'token', peer);
  const sendImage = () => uploads.uploadImage(image, 'token', peer);
  const unregister = f.deps.ScopedAttachmentRoutes.registerScopedAttachments(peer, {
    current: () => true, upload: async (uri, name, mimeType) => {
      f.calls.push(uri);
      return f.deps.AttachmentOssRef.buildAttachmentOssRef({ originalName: name, mimeType,
        ossKey: 'scoped', size: data.length, sha256: sha });
    },
  });
  assert.equal((await sendFile()).id, 'shared-upload:scoped');
  assert.equal((await sendImage()).sha256, sha);
  unregister();
  await assert.rejects(sendFile(), /ACCESS_REVOKED/);
  await assert.rejects(sendImage(), /ACCESS_REVOKED/);
  assert.deepEqual(f.calls, [f.file.uri, image.uri]);
});

test('new task prepares local file and failed image directly for the original computer', async () => {
  const f = await fixture();
  const photo = Object.assign(new f.deps.ComposerAttachmentItems.ComposerImage(), image, { status: 'failed' });
  f.file.status = 'local';
  const batch = new f.deps.NewSessionAttachments.NewSessionAttachments('pc', [photo], [f.file]);
  const remembered: string[] = [];
  await batch.prepare(() => true, { token: f.auth.getAccessToken, rememberImage: id => remembered.push(id) });
  assert.deepEqual(remembered, ['pc']);
  assert.deepEqual([photo.status, f.file.status], ['ready','ready']);
  assert.deepEqual([photo.ref.sha256, f.file.ref.sha256], [sha, sha]);
  assert.equal(f.calls.filter(c => c === 'pc/finish').length, 2);
  assert.ok(!f.calls.includes('pc/fallback'));
});

test('new task cancelled during direct write does not save or fall back', async () => {
  const f = await fixture();
  let current = true, saves = 0;
  const batch = new f.deps.NewSessionAttachments.NewSessionAttachments('pc', [], [f.file]);
  f.state.onCall = op => { if (op === 'write') current = false; };
  await batch.prepare(() => current, { token: f.auth.getAccessToken }, () => saves++);
  assert.equal(current, false);
  assert.equal(saves, 0);
  assert.equal(f.file.ref, null);
  assert.ok(!f.calls.includes('pc/fallback'));
});

test('processed image with inconsistent byte count cannot open either transport', async () => {
  const f = await fixture();
  f.deps.ImagePreprocess.preprocessImage = async () => ({ ...image, bytes: new ArrayBuffer(1) });
  await assert.rejects(f.deps.AttachmentUpload.uploadImage(image, 'token', 'pc'), /INVALID_MEDIA_SIZE/);
  assert.deepEqual(f.calls, []);
});

test('existing task image retries on the direct path after removal of an earlier image', async () => {
  const f = await fixture();
  const q = new f.deps.ComposerImageQueue.ComposerImageQueue();
  q.allowDirect = true; q.targetDevice = () => 'pc';
  const makePhoto = () => Object.assign(new f.deps.ComposerAttachmentItems.ComposerImage(), image, { status: 'failed' });
  const first = makePhoto(), second = makePhoto();
  q.images = [first, second];
  f.state.onCall = op => { if (op === 'write') q.remove(first.localId); };
  q.retry(first.localId);
  await first.uploadTask;
  assert.equal(first.ref, null);
  assert.deepEqual(f.calls.slice(-2), ['pc/cancel','pc/close']);
  f.state.onCall = () => {};
  q.retry(second.localId);
  await second.uploadTask;
  assert.equal(second.status, 'ready');
  assert.equal(second.ref.sha256, sha);
  assert.equal(second.uploadPercent, 99);
  assert.ok(!f.calls.includes('pc/fallback'));
});

test('handoff to new task keeps one in-flight transfer on its original target', async () => {
  const f = await fixture();
  const batch = new f.deps.NewSessionAttachments.NewSessionAttachments('pc', [], [f.file]);
  const sending = f.send();
  const copy = await batch.copyForCreation({ copy: async () => 'file://saved' }, 'session');
  copy.claim();
  f.state.device = 'other';
  await Promise.all([sending, copy.prepare(() => true, { token: f.auth.getAccessToken })]);
  assert.equal(copy.files[0].ref.path, f.file.ref.path);
  assert.equal(f.calls.filter(op => op === 'pc/finish').length, 1);
  assert.ok(f.calls.every(op => op.startsWith('pc/')));
});

test('fallback rejects mismatched digest and permits a clean direct retry', async () => {
  const f = await fixture('relay');
  f.state.badDigest = true;
  await f.send();
  assert.equal(f.file.status, 'failed');
  assert.match(f.file.errorText, /INVALID_MEDIA_HASH/);
  assert.equal(f.file.ref, null);
  f.state.path = 'direct';
  await f.send();
  assert.equal(f.file.status, 'ready');
  assert.equal(f.file.ref.sha256, sha);
  assert.equal(f.calls.filter(op => op === 'pc/fallback').length, 1);
});

test('removing during encrypted fallback ignores late progress and completion', async () => {
  const f = await fixture('relay');
  f.state.onCall = op => { if (op === 'fallback') f.queue.remove(f.file.localId); };
  await f.send();
  assert.deepEqual(f.calls, ['pc/fallback']);
  assert.equal(f.file.ref, null);
  assert.equal(f.queue.files.length, 0);
  assert.deepEqual(f.progress, [0]);
});

test('first write failure fences queued writes when fallback starts without user cancellation', async () => {
  const f = await fixture();
  const socket = f.route.socket;
  const dispatch = socket.invokeFile;
  const queued = Promise.withResolvers<void>();
  const fallback = Promise.withResolvers<void>();
  let lateDispatch: Promise<unknown> | undefined;
  let readyCount = 0;
  const changed = f.queue.onChanged;
  f.queue.onChanged = () => {
    changed();
    if (f.file.status === 'ready') readyCount++;
  };
  f.state.onCall = op => { if (op === 'fallback') fallback.resolve(); };
  socket.invokeFile = async (device, request, guard) => {
    const rpc = request.payload && JSON.parse(request.payload).args[0].request;
    if (rpc?.op !== 'write') return dispatch(device, request, guard);
    if (rpc.offset === 0) {
      await dispatch(device, request, guard);
      await queued.promise;
      throw Error('first chunk rejected by peer');
    }
    // The scheduler accepted the second write on a direct path. Hold its
    // pre-send check until native fallback has actually started.
    guard();
    queued.resolve();
    lateDispatch = fallback.promise.then(() => dispatch(device, request, guard));
    return lateDispatch;
  };

  await f.send();
  assert.ok(lateDispatch, 'second chunk must reach the queue before the first fails');
  assert.deepEqual(f.calls, ['pc/caps', 'pc/stream-open', 'pc/begin', 'pc/write',
    'pc/cancel', 'pc/close', 'pc/fallback']);
  await assert.rejects(lateDispatch, /FILE_PEER_UNAVAILABLE/);
  assert.equal(f.chunks.length, 1);
  assert.equal(f.chunks[0].length, 1024 * 1024);
  assert.equal(readyCount, 1);
  assert.equal(f.deps.AttachmentOssRef.parseAttachmentOssRef(f.file.ref.path).ossKey, 'encrypted-key');
  assert.deepEqual(f.progress, [0, 99]);
  assert.deepEqual(f.diagnostics, [['fallback', 'FILE_PEER_RPC_FAILED']]);
});

test('diagnostics prefer the timeout code over a different message and allow only known messages', async () => {
  for (const [error, expected] of [
    [Object.assign(new Error('PRIVATE_NAME /tmp/private timed out'), { code: 'INVOKE_TIMEOUT' }), 'INVOKE_TIMEOUT'],
    [Object.assign(new Error('FILE_PEER_EXPIRED'), { code: 'INVOKE_TIMEOUT' }), 'INVOKE_TIMEOUT'],
    [new Error('ACCESS_REVOKED'), 'ACCESS_REVOKED'],
  ] as const) {
    const f = await fixture();
    f.state.onCall = op => { if (op === 'write') throw error; };
    await f.send();
    assert.equal(f.file.status, 'ready');
    assert.deepEqual(f.diagnostics, [['fallback', expected]]);
  }
});

test('direct errors emit only route and fixed code, never exception or file data', async () => {
  const f = await fixture();
  f.state.onCall = op => { if (op === 'write') throw Object.assign(new Error('PRIVATE_NAME /tmp/private file content'), { code: 'PRIVATE_ACCOUNT_ID' }); };
  await f.send();
  assert.equal(f.file.status, 'ready');
  assert.deepEqual(f.diagnostics, [['fallback', 'FILE_PEER_RPC_FAILED']]);
});

test('guarded dispatch preserves refusal and never hands the frame to the socket', async () => {
  const f = await fixture();
  assert.throws(() => f.route.socket.send('frame', () => { throw new Error('ACCESS_REVOKED'); }), /ACCESS_REVOKED/);
});

test('host group queues keep encrypted OSS for files and images on LAN', async () => {
  const f = await fixture();
  f.queue.allowDirect = false;
  await f.send();
  const q = new f.deps.ComposerImageQueue.ComposerImageQueue();
  q.targetDevice = () => 'pc';
  const photo = Object.assign(new f.deps.ComposerAttachmentItems.ComposerImage(), image, { status: 'failed' });
  q.images = [photo]; q.retry(photo.localId); await photo.uploadTask;
  for (const ref of [f.file.ref.path, photo.ref.url]) assert.equal(f.deps.AttachmentOssRef.parseAttachmentOssRef(ref).ossKey, 'encrypted-key');
  assert.deepEqual(f.calls, ['pc/fallback', 'pc/fallback']);
});

test('direct document without a local transfer ID uses the peer ticket', async () => {
  const f = await fixture();
  const ref = await f.deps.AttachmentUpload.uploadDocument(f.file.uri, f.file.name, 'token', 'pc', undefined, undefined, undefined, true);
  assert.equal(ref.id, 'harmony-upload:' + ticket);
});

test('device switch cancels only editor uploads and releases only owned local refs', () => {
  const source = readFileSync('entry/src/main/ets/pages/NewSessionPage.ets', 'utf8');
  const method = source.slice(source.indexOf('  private releaseUnsentTray('), source.indexOf('  private restoreEditTarget('));
  const js = transformSync('class Editor {' + method + '}', { loader: 'ts' }).code;
  for (const epoch of [1, 2]) {
    const cancelled = [], recycled = [];
    const id = item => item.localId;
    const Editor = Function('AppServices', 'BackgroundUpload', 'imageDraftId', 'fileDraftId', js + ';return Editor')(
      { instance: { auth: { sessionEpoch: epoch } } }, { cancel: key => cancelled.push(key) }, id, id);
    const row = (localId, extra = {}) => ({ localId, uploadRevision: 1, ref: localId, uploadedHere: true, ...extra });
    const handed = row('sent', { creationOwned: true });
    const page = Object.assign(new Editor(), { trayEpoch: 1, cancelImagePicking() {},
      composerImages: [row('photo'), row('sync', { draftId: 'draft' }), handed],
      fileQueue: { files: [row('file'), row('restored', { uploadedHere: false }), row('materializing')], cancelPicking() {} },
      recycleComposerImage: item => recycled.push(item.ref), recycleComposerFileRef: ref => recycled.push(ref) });
    page.releaseUnsentTray('materializing', true);
    assert.deepEqual(cancelled, ['photo', 'sync', 'file', 'restored', 'materializing']);
    assert.deepEqual(recycled, epoch === 1 ? ['photo', 'file'] : []);
    assert.equal(handed.uploadRevision, 1);
    assert.deepEqual(page.fileQueue.files, []);
  }
});

const flushUpload = () => new Promise<void>(resolve => setImmediate(resolve));

for (const early of [true, false]) {
  test(early ? 'picker returns minutes before foreground' : 'picker returns while reconnecting', async t => {
    const f = await fixture();
    f.pause();
    t.mock.timers.enable({ apis: ['setTimeout'] });
    if (!early) f.foreground(true);
    const send = f.send();
    await flushUpload();
    if (early) {
      t.mock.timers.tick(180000);
      await flushUpload();
    }
    assert.equal(f.file.status, 'uploading');
    assert.deepEqual(f.calls, []);
    f.resume();
    await send;
    assert.equal(f.file.status, 'ready');
    assert.equal(f.calls.filter(c => c === 'pc/finish').length, 1);
    assert.equal(f.listeners.size, 0);
  });
}

test('offline upload fails five seconds after returning from a long background stay', async t => {
  const f = await fixture();
  t.mock.timers.enable({ apis: ['setTimeout'] });
  f.pause();
  const send = f.send();
  await flushUpload();
  t.mock.timers.tick(180000);
  await flushUpload();
  assert.equal(f.file.status, 'uploading');
  f.foreground(true);
  t.mock.timers.tick(4999);
  await flushUpload();
  assert.equal(f.file.status, 'uploading');
  t.mock.timers.tick(1);
  await send;
  assert.equal(f.file.status, 'failed');
  assert.equal(f.listeners.size, 0);
  assert.equal(f.lifecycle.size, 0);
  f.resume();
  assert.deepEqual(f.calls, []);
});

test('leaving during a reconnect cancels the deadline and the next foreground gets five seconds', async t => {
  const f = await fixture();
  t.mock.timers.enable({ apis: ['setTimeout'] });
  f.pause();
  f.foreground(true);
  const send = f.send();
  await flushUpload();
  t.mock.timers.tick(4500);
  f.pause();
  t.mock.timers.tick(60000);
  f.foreground(true);
  t.mock.timers.tick(4999);
  await flushUpload();
  assert.equal(f.file.status, 'uploading');
  t.mock.timers.tick(1);
  await send;
  assert.equal(f.file.status, 'failed');
  assert.equal(f.lifecycle.size + f.listeners.size, 0);
});

test('stopping or rejecting a paused connection ends the wait without a foreground event', async () => {
  for (const stopped of [true, false]) {
    const f = await fixture();
    f.pause();
    const send = f.send();
    await flushUpload();
    if (stopped) f.app.client.status = 'stopped';
    else f.route.rejection = 'ACCESS_REVOKED';
    f.listeners.forEach(listener => listener());
    await send;
    assert.equal(f.file.status, 'failed');
    assert.equal(f.lifecycle.size + f.listeners.size, 0);
    assert.deepEqual(f.calls, []);
  }
});

test('removed or retargeted uploads cannot transfer on a later connection', async () => {
  for (const change of ['remove', 'account', 'target', 'route']) {
    const f = await fixture();
    f.pause();
    const send = f.send();
    await flushUpload();
    assert.equal(f.file.status, 'uploading');
    if (change === 'remove') f.queue.remove(f.file.localId);
    if (change === 'account') f.auth.sessionEpoch++;
    if (change === 'target') f.state.device = 'other';
    if (change === 'route') f.route.generation++;
    f.resume();
    await send;
    assert.deepEqual(f.calls, []);
  }
});

test('interrupted direct transfer retries once after minutes in background', async t => {
  const f = await fixture();
  t.mock.timers.enable({ apis: ['setTimeout'] });
  f.state.onCall = op => {
    if (op === 'begin') {
      f.pause();
      throw Error('AGENT_NET_CLOSED');
    }
  };
  const send = f.send();
  await flushUpload();
  t.mock.timers.tick(180000);
  await flushUpload();
  assert.equal(f.file.status, 'uploading');
  f.state.onCall = () => {};
  f.resume();
  await send;
  assert.equal(f.file.status, 'ready');
  assert.equal(f.calls.filter(c => c === 'pc/begin').length, 2);
  assert.equal(f.calls.filter(c => c === 'pc/finish').length, 1);
  assert.ok(!f.calls.includes('pc/fallback'));
});

test('encrypted relay retries only one background closure and never a permission failure', async () => {
  for (const reason of ['AGENT_NET_ROUTE_CHANGED', 'ACCESS_REVOKED', 'AGENT_NET_CONNECTION_CLOSED']) {
    const f = await fixture('relay');
    f.state.onCall = op => {
      if (op !== 'fallback') return;
      if (reason !== 'AGENT_NET_CONNECTION_CLOSED') f.pause();
      throw Error(reason);
    };
    const send = f.send();
    await flushUpload();
    f.resume();
    await flushUpload();
    f.resume();
    await send;
    assert.equal(f.file.status, 'failed');
    assert.equal(f.calls.length, reason === 'AGENT_NET_ROUTE_CHANGED' ? 2 : 1);
  }
});
