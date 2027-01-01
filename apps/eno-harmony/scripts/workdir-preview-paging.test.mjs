// Tier 1. Previous and next in a file preview must move, or say that they cannot.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import test from 'node:test';

const read = path => readFileSync(new URL('../entry/src/main/ets/' + path + '.ets', import.meta.url), 'utf8');
const browser = read('pages/files/WorkdirBrowser');
const method = name => {
  const start = browser.search(new RegExp('^  private (?:async )?' + name + '\\(', 'm'));
  return start < 0 ? '' : browser.slice(start, browser.indexOf('\n  }\n', start) + 5);
};
const capsule = browser.match(/  previewActions\(\) \{\n    Row\(\) \{\n([\s\S]*?)\n    \}\n/)[1];
const models = read('core/tasks/TaskModels');
const helper = name => models.slice(models.indexOf('function ' + name + '('), models.indexOf('\n}', models.indexOf('function ' + name + '(')) + 2);
const code = [helper('recordOrEmpty'), helper('readStr'), helper('readNum'), read('core/files/WorkdirFiles').replace(/^import [\s\S]*?;$/gm, '').replace(/^export /gm, ''),
  read('core/files/PreviewSwipe').replace(/^export /gm, ''),
  'const UiIconButton = row => Browser.shown.push(row);\nclass Browser {\nstatic shown = [];\n' + ['open', 'loadSiblings', 'canPage', 'pagePreview', 'showsText', 'swipeText', 'previewStandsAlone', 'previewInset', 'transferring', 'waitingForDownload', 'transferPercent', 'cancelLabel', 'rows', 'sorted', 'go'].map(method).join('\n')
    + '\nbar() {\n' + capsule + '}\n}'].join('\n');
const touch = { Down: 0, Up: 1, Move: 2, Cancel: 3 };
const { Browser, WorkdirEntry, PreviewSwipe } = Function('TouchType', '$r', 'harmonyV12String', 'getContext', 'UI_TOUCH_TARGET_MIN', 'UI_SPACE_INLINE', 'workdirDownloadPercent', stripTypeScriptTypes(code, { mode: 'transform' }) + '\nreturn { Browser, WorkdirEntry, PreviewSwipe };')(touch, key => key, (_context, key) => key, () => ({}), 44, 8, (received, total) => Math.floor(received / total * 100));
const settle = () => new Promise(resolve => setImmediate(resolve));
const file = (name, more = {}) => ({ name, relPath: 'docs/' + name, type: 'file', size: 1, mtimeMs: 1, ...more });

function phone(listing) {
  const requests = [];
  const page = Object.assign(new Browser(), {
    workdir: '/work', path: '', entries: [], matches: [], siblings: [], sort: 'name', searching: true, preview: null, previewSeq: 0,
    waitingDownloads: [], downloadPhase: '', downloadReceived: 0, downloadTotal: 0, drawingBusy: false, previewUrl: '', bottomInset: 28, previewKind: 'text', textSwipe: new PreviewSwipe(),
    searchSeq: 0, thumbVisible: new Map(), cache: new Map(), current: () => true, reload() {},
    readPreview(row) { this.preview = row; this.previewSeq++; },
    async call(request, current) {
      requests.push([request.op, request.relPath]);
      const value = await listing();
      if (!current()) throw new Error('OWNER_CHANGED');
      return value;
    },
  });
  const icons = () => { Browser.shown = []; page.bar(); return Browser.shown; };
  const bar = () => icons().filter(row => row.label !== 'workdir_download').map(row => [row.label, row.actionEnabled]);
  return { page, requests, bar, icons, press(label) { bar(); Browser.shown.find(row => row.label === label).onAction(); } };
}
const hit = (path, line = 0) => new WorkdirEntry(path.split('/').pop(), path, false, 0, 0, line);
const entries = [file('c.md'), file('a.md'), { ...file('sub'), type: 'directory' }, file('b.md')];

test('a file opened from search pages through the files of its own folder', async () => {
  const t = phone(() => entries);
  t.page.matches = [hit('docs/b.md', 7), hit('other/z.md')];
  t.page.open(t.page.matches[0]);
  assert.deepEqual(t.bar(), []);
  await settle();
  assert.deepEqual(t.requests, [['listDir', 'docs']]);
  assert.equal(t.page.preview.line, 7);
  assert.deepEqual(t.bar(), [['上一项', true], ['下一项', true]]);
  t.press('下一项');
  assert.equal(t.page.preview.path, 'docs/c.md');
  assert.deepEqual(t.bar(), [['上一项', true], ['下一项', false]]);
  t.press('上一项');
  t.press('上一项');
  assert.equal(t.page.preview.path, 'docs/a.md');
  assert.deepEqual(t.bar(), [['上一项', false], ['下一项', true]]);
});

test('a search hit has no page buttons when its folder cannot be read, no longer holds it, or holds nothing else', async () => {
  for (const listing of [() => { throw new Error('offline'); }, () => [file('a.md')], () => [file('b.md')]]) {
    const t = phone(listing);
    t.page.open(hit('docs/b.md'));
    await settle();
    assert.equal(t.page.preview.path, 'docs/b.md');
    assert.deepEqual(t.bar(), []);
  }
});

test('a folder read that finishes after another hit was opened does not replace its neighbours', async () => {
  const slow = Promise.withResolvers();
  const replies = [slow.promise, [file('y.md', { relPath: 'other/y.md' }), file('z.md', { relPath: 'other/z.md' })]];
  const t = phone(() => replies.shift());
  t.page.open(hit('docs/b.md'));
  t.page.preview = null;
  t.page.open(hit('other/z.md'));
  await settle();
  slow.resolve(entries);
  await settle();
  t.press('上一项');
  assert.equal(t.page.preview.path, 'other/y.md');
});

test('the first and last file of an open folder disable the side that has nothing', () => {
  const t = phone();
  Object.assign(t.page, { searching: false, entries: ['b.md', 'a.md'].map(name => hit('docs/' + name)) });
  t.page.open(t.page.entries[1]);
  assert.deepEqual(t.bar(), [['上一项', false], ['下一项', true]]);
  t.press('下一项');
  assert.deepEqual(t.bar(), [['上一项', true], ['下一项', false]]);
  assert.deepEqual(t.requests, []);
});

function folder(kind = 'text') {
  const t = phone();
  Object.assign(t.page, { searching: false, previewKind: kind, entries: ['a.md', 'b.md', 'c.md'].map(name => hit('docs/' + name)) });
  t.page.open(t.page.entries[1]);
  let now = 5e9;
  const send = (type, x, y, wait = 0, id = 0, fingers = 1) => {
    now += wait * 1e6;
    t.page.swipeText({ type, timestamp: now, touches: Array(fingers).fill({ id }), changedTouches: [{ id, windowX: x, windowY: y }] });
  };
  return { ...t, send, shown: () => t.page.preview.path.slice(5),
    drag(points) {
      send(touch.Down, 300, 400);
      for (const [x, y, wait] of points) send(touch.Move, 300 + x, 400 + y, wait);
      const [x, y] = points.at(-1);
      send(touch.Up, 300 + x, 400 + y, 8);
    } };
}

test('a sideways swipe over text or Markdown opens the neighbouring file, slow or fast', () => {
  for (const kind of ['text', 'markdown']) {
    for (const [points, file] of [
      [[[-40, 2, 60], [-120, 6, 120]], 'c.md'], [[[40, 2, 60], [120, 6, 120]], 'a.md'],
      [[[-300, 0, 40]], 'c.md'], [[[-30, 0, 30]], 'c.md'], [[[-20, 0, 200], [-60, 4, 900]], 'c.md'],
    ]) {
      const t = folder(kind);
      t.drag(points);
      assert.equal(t.shown(), file, kind + ' ' + JSON.stringify(points));
    }
  }
});

test('reading, holding, a short nudge and a slanted drag stay on the file', () => {
  for (const points of [
    [[0, -60, 60], [-4, -300, 100]], [[-3, -10, 20], [-200, -20, 100]], [[0, 0, 600], [-200, 0, 200]],
    [[-30, 0, 300]], [[-10, 0, 10]], [[-20, 4, 40], [-100, 70, 100]],
  ]) {
    const t = folder();
    t.drag(points);
    assert.equal(t.shown(), 'b.md', JSON.stringify(points));
  }
});

test('selecting text, a second finger or a cancelled touch gives up paging until the next touch', () => {
  for (const interrupt of [t => t.page.textSwipe.cancel(), t => t.send(touch.Down, 200, 400, 5, 1, 2), t => t.send(touch.Cancel, 280, 400, 5)]) {
    const t = folder();
    t.send(touch.Down, 300, 400);
    t.send(touch.Move, 270, 400, 20);
    interrupt(t);
    t.send(touch.Move, 100, 400, 60);
    t.send(touch.Up, 100, 400, 8);
    assert.equal(t.shown(), 'b.md');
    t.drag([[-120, 0, 100]]);
    assert.equal(t.shown(), 'c.md');
  }
});

test('a touch that starts on content scrolling sideways belongs to it, the next one can page', () => {
  const t = folder();
  t.page.textSwipe.yieldTouch({ type: touch.Down });
  t.drag([[-200, 0, 100]]);
  assert.equal(t.shown(), 'b.md');
  t.drag([[-200, 0, 100]]);
  assert.equal(t.shown(), 'c.md');
});

test('previews with their own gestures are not paged by the text swipe', () => {
  for (const kind of ['image', 'pdf', 'html', 'model', 'mermaid', 'drawio', 'video', 'audio']) {
    const t = folder(kind);
    t.drag([[-200, 0, 100]]);
    assert.equal(t.shown(), 'b.md', kind);
  }
});

test('one capsule holds the file actions as icons and follows what the file allows', () => {
  const t = folder();
  assert.deepEqual(t.icons().map(row => row.label), ['上一项', 'workdir_download', '下一项']);
  assert.ok(t.icons().every(row => row.glyph.startsWith('sys.symbol.')));
  Object.assign(t.page, { previewKind: 'image', previewUrl: 'file://a.png', annotate: () => true });
  assert.deepEqual(t.icons().map(row => row.label), ['上一项', 'workdir_download', '圈点', '下一项']);
  t.page.drawingBusy = true;
  assert.equal(t.icons()[2].loading, true);
  t.page.siblings = [t.page.preview];
  assert.deepEqual(t.icons().map(row => row.label), ['workdir_download', '圈点']);
  t.page.downloadPhase = 'saving';
  assert.deepEqual([t.icons()[0].label, t.icons()[0].actionEnabled, t.icons()[0].working], ['workdir_download', false, false]);
});

test('the download icon turns into its own progress and cancels when tapped', () => {
  const t = folder();
  const calls = [];
  Object.assign(t.page, { stopDownload: interrupted => calls.push(['stop', interrupted]), downloadFile: row => calls.push(['download', row.path]) });
  const icon = () => t.icons()[1];
  icon().onAction();
  t.page.downloadPhase = 'preparing';
  assert.deepEqual([icon().label, icon().working, icon().percent, icon().actionEnabled], ['workdir_download_cancel', true, -1, true]);
  Object.assign(t.page, { downloadPhase: 'downloading', downloadReceived: 1, downloadTotal: 4 });
  assert.deepEqual([icon().label, icon().working, icon().percent], ['workdir_download_cancel · 25%', true, 25]);
  icon().onAction();
  assert.deepEqual(calls, [['download', t.page.preview.path], ['stop', false]]);
});

test('previews that cannot scroll past the capsule stay above it, text runs beneath it', () => {
  const t = folder();
  const shown = { previewUrl: 'file://a', modelLease: {}, htmlSnapshot: {}, diagramReady: true };
  Object.assign(t.page, shown);
  for (const kind of ['image', 'pdf', 'video', 'audio', 'html', 'model', 'mermaid', 'drawio']) {
    t.page.previewKind = kind;
    assert.equal(t.page.previewStandsAlone(), true, kind);
  }
  for (const kind of ['text', 'markdown', 'unsupported']) {
    t.page.previewKind = kind;
    assert.equal(t.page.previewStandsAlone(), false, kind);
  }
  Object.assign(t.page, { previewUrl: '', modelLease: null, htmlSnapshot: null, diagramReady: false });
  for (const kind of ['image', 'pdf', 'html', 'model', 'mermaid']) {
    t.page.previewKind = kind;
    assert.equal(t.page.previewStandsAlone(), false, kind + ' message');
  }
  assert.equal(t.page.previewInset(), 28 + 44 + 16);
  t.page.downloadPhase = 'downloading';
  assert.equal(t.page.previewInset(), 28 + 44 + 16);
});

test('swiping away from an active transfer offers a second download, not cancellation of the first',()=>{
 const t=folder(),calls=[]
 Object.assign(t.page,{downloadPhase:'downloading',downloadPath:'docs/a.md',waitingDownloads:[],downloadFile:r=>calls.push(r.path),stopDownload:()=>calls.push('wrong')})
 t.icons()[1].onAction()
 assert.deepEqual(calls,['docs/b.md'])
})
