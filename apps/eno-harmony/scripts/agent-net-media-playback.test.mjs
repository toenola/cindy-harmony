// Tier 1. Video and audio read over Agent-Net arrive as data addresses, which the system player rejects.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import test from 'node:test';

const read = path => readFileSync(new URL('../entry/src/main/ets/' + path + '.ets', import.meta.url), 'utf8');
const ets = path => read(path).replace(/^import [\s\S]*?;$/gm, '').replace(/^export /gm, '');
const method = (source, name) => {
  const start = source.search(new RegExp('^  private (?:async )?' + name + '\\(', 'm'));
  return start < 0 ? '' : source.slice(start, source.indexOf('\n  }\n', start) + 5);
};
const settle = () => new Promise(resolve => setTimeout(resolve, 5));
const inline = (bytes, type = 'video/mp4') => 'data:' + type + ';base64,' + Buffer.from(bytes).toString('base64');
const playerSource = read('components/common/FileMediaPlayer');
const playerClass = ets('components/common/FileMediaPlayer').replace('@Component', '').replace('struct ', 'class ')
  .replace(/@(?:Prop|State|Watch\('\w+'\)) /g, '').replace(/\n  build\(\) \{[\s\S]*\n  \}\n/, '\n');
const videoSource = playerSource.match(/Video\(\{ src: (this\.\w+) \}\)/)[1];

function player(source) {
  const stored = new Map();
  let full = false;
  const fileIo = {
    OpenMode: { CREATE: 1, WRITE_ONLY: 2, TRUNC: 4 }, listFile: async () => [],
    openSync(path) { stored.set(path, Buffer.alloc(0)); return { fd: path }; },
    writeSync(path, data) {
      if (full) throw new Error('ENOSPC');
      stored.set(path, Buffer.concat([stored.get(path), Buffer.from(data)]));
      return data.byteLength;
    },
    closeSync() {}, accessSync: path => stored.has(path), unlinkSync: path => stored.delete(path),
  };
  const util = { generateRandomUUID: () => crypto.randomUUID(),
    Base64Helper: class { decodeSync(text) { return new Uint8Array(Buffer.from(text, 'base64')); } } };
  const code = ['TransferCache', 'WorkdirDownloadState', 'InlineFile', 'WorkdirDownload'].map(name => ets('core/files/' + name)).join('\n')
    + '\n' + playerClass + '\nFileMediaPlayer.prototype.shown = function() { return this.failed ? "" : ' + videoSource + '; };';
  const { FileMediaPlayer } = Function('fileIo', 'fileUri', 'util', 'http', 'picker', stripTypeScriptTypes(code, { mode: 'transform' })
    + '\nreturn { FileMediaPlayer };')(fileIo, { getUriFromPath: path => 'file://cindy' + path }, util, {}, {});
  const view = Object.assign(new FileMediaPlayer(), { source, getUIContext: () => ({ getHostContext: () => ({ cacheDir: '/cache' }) }) });
  view.aboutToAppear?.();
  return { view, stored, fill(value) { full = value; }, change(next) { view.source = next; view.prepare?.(); } };
}

for (const [name, type] of [['video', 'video/mp4'], ['audio', 'audio/wav']]) {
  test(name + ' read over Agent-Net plays from a local file that is removed when the preview closes', async () => {
    const t = player(inline('media bytes', type));
    await settle();
    const shown = t.view.shown();
    assert.match(shown, /^file:\/\/cindy\/cache\/cindy-workdir-download-/);
    assert.equal(t.stored.get(shown.slice('file://cindy'.length)).toString(), 'media bytes');
    t.view.aboutToDisappear();
    assert.equal(t.stored.size, 0);
  });
}

test('changing the file keeps only the new local copy', async () => {
  const t = player(inline('first'));
  await settle();
  t.change(inline('second'));
  await settle();
  assert.deepEqual([...t.stored.values()].map(String), ['second']);
  assert.ok(t.stored.has(t.view.shown().slice('file://cindy'.length)));
  assert.match(playerSource, /@Prop @Watch\('prepare'\) source/);
});

test('closing before the local copy is ready leaves nothing behind', async () => {
  const t = player(inline('media'));
  t.view.aboutToDisappear();
  await settle();
  assert.equal(t.stored.size, 0);
});

test('a relay address reaches the player unchanged', () => {
  const t = player('https://files/clip.mp4?signature=1');
  assert.equal(t.view.shown(), 'https://files/clip.mp4?signature=1');
  assert.equal(t.stored.size, 0);
});

test('a copy that cannot be written shows the playback failure and can be retried', async () => {
  const t = player(inline('media'));
  await settle();
  t.fill(true);
  t.change(inline('media again'));
  await settle();
  assert.equal(t.view.failed, true);
  assert.equal(t.stored.size, 0);
  t.fill(false);
  t.view.prepare();
  await settle();
  assert.equal(t.view.failed, false);
  assert.deepEqual([...t.stored.values()].map(String), ['media again']);
  assert.match(playerSource, /\.onError\(\(\): void => \{ this\.failed = true; \}\)/);
});

test('every preview plays through the shared player', () => {
  for (const path of ['components/HomeModulePanel', 'components/common/ComposerDraftFilePreview', 'pages/TaskPage', 'pages/files/WorkdirBrowser']) {
    assert.match(read(path), /FileMediaPlayer\(\{ source: /, path);
    assert.doesNotMatch(read(path), /\bVideo\(\{/, path);
  }
});

function toolMedia(resolve) {
  const opened = [], toasts = [];
  const { Page } = Function('uiToast', stripTypeScriptTypes(ets('core/files/InlineFile') + '\nclass Page {'
    + ['beginFilePreview', 'openToolMedia'].map(name => method(read('pages/TaskPage'), name)).join('\n') + '}') + '\nreturn { Page };')(
    (_, text) => toasts.push(text));
  const page = Object.assign(new Page(), { filePreviewGeneration: 0, filePreviewOpen: false, pageLifecycleGeneration: 1,
    isCurrentPageLifecycle: () => true, releaseFilePreviewPages() {}, getUIContext: () => ({}), v12String: key => key,
    resolveDownloadableUrl: resolve, openUrl: url => opened.push(url) });
  return { page, opened, toasts };
}
const clip = { kind: 'video', title: 'clip', url: 'cindy-media://clip', mimeType: 'video/mp4' };

test('tool media read over Agent-Net opens in the preview, not in the browser', async () => {
  const t = toolMedia(async () => inline('media'));
  await t.page.openToolMedia(clip);
  assert.deepEqual(t.opened, []);
  assert.deepEqual([t.page.filePreviewOpen, t.page.filePreviewStatus, t.page.filePreviewTitle, t.page.filePreviewMediaUrl, t.page.filePreviewDownloadRaw],
    [true, 'ready', 'clip', inline('media'), clip.url]);
});

test('tool media with a relay address keeps opening as before', async () => {
  const t = toolMedia(async () => 'https://files/clip.mp4');
  await t.page.openToolMedia(clip);
  assert.deepEqual([t.opened, t.page.filePreviewOpen], [['https://files/clip.mp4'], false]);
});

test('media over the Agent-Net limit is explained in tool results, group chats and drafts', async () => {
  const tooLarge = async () => { throw new Error('ATTACHMENT_TOO_LARGE'); };
  const tool = toolMedia(tooLarge);
  await tool.page.openToolMedia(clip);
  assert.deepEqual(tool.toasts, ['v170_agent_net_file_limit']);

  const { Home } = Function('harmonyV12String', stripTypeScriptTypes(ets('core/files/InlineFile') + '\nclass Home {'
    + method(read('components/HomeModulePanel'), 'previewHost') + '}') + '\nreturn { Home };')((_, key) => key);
  const home = Object.assign(new Home(), { alive: true, generation: 1, mediaScope: () => 'me', hostMedia: { resolve: tooLarge },
    copy: key => key, getUIContext: () => ({ getHostContext: () => undefined }) });
  await home.previewHost('pc', 'cindy-media://clip', 'clip.mp4', 'video/mp4');
  assert.equal(home.error, 'v170_agent_net_file_limit');

  const draftSource = read('components/common/ComposerDraftFilePreview');
  const { Draft } = Function(stripTypeScriptTypes(ets('core/files/InlineFile') + '\nclass Draft {' + method(draftSource, 'load')
    + '\nmessage() { return ' + draftSource.match(/Text\((this\.\w+ \? [\s\S]*?)\)\n/)[1].replace(/\$r/g, 'String') + '; }\n}') + '\nreturn { Draft };')();
  const draft = Object.assign(new Draft(), { current: () => true, resolveSource: tooLarge });
  await draft.load();
  assert.equal(draft.message(), 'app.string.v170_agent_net_file_limit');
});
