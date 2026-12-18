import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { test } from 'node:test';

const read = path => readFileSync(new URL('../entry/src/main/ets/' + path, import.meta.url), 'utf8');
const browser = read('pages/files/WorkdirBrowser.ets');
const files = read('core/files/WorkdirFiles.ets');
const paths = ['workdirName', 'workdirParent'].map(name => {
  const start = files.indexOf('function ' + name + '(');
  return files.slice(start, files.indexOf('\n}', start) + 2);
}).join('\n');
const methods = ['headerTitle', 'back', 'go', 'atRoot', 'showStats', 'statsInset'].map(name => {
  const start = browser.indexOf('  private ' + name + '(');
  return browser.slice(start, browser.indexOf('\n  }', start) + 4);
}).join('\n');
const Browser = Function('getContext', 'harmonyV12String', 'UI_SPACE_INLINE',
  stripTypeScriptTypes(paths + '\nclass Browser {' + methods + '}') + '\nreturn Browser;')(
  () => ({}), (_, key) => key === 'task_detail_folder' ? '项目文件夹' : '', 8);

function view() {
  return Object.assign(new Browser(), {
    workdir: '/project/cindy-harmony/', path: '', preview: null, panelEmbedded: true,
    searching: false, drawing: false, entries: [], thumbVisible: new Set(), cache: new Map(),
    previewSeq: 0, searchSeq: 0, current: () => true, reload: () => {},
  });
}

test('folder heading reflects the current directory and file preview', () => {
  const page = view();
  assert.equal(page.headerTitle(), '项目文件夹 · cindy-harmony');
  page.go('apps/mobile');
  assert.equal(page.headerTitle(), '项目文件夹 · mobile');
  page.preview = { name: 'readme.md' };
  assert.equal(page.headerTitle(), '项目文件夹 · readme.md');
  page.back();
  assert.equal(page.headerTitle(), '项目文件夹 · mobile');
});

test('header back unwinds annotation, preview, search and directories before delegating to the host', () => {
  const page = view();
  const actions = [];
  page.closeDrawing = () => { page.drawing = false; };
  page.leavePanel = () => actions.push('panel');
  page.close = () => actions.push('sheet');
  page.go('apps/mobile');
  page.searching = true;
  page.preview = { name: 'image.jpg' };
  page.drawing = true;
  page.back();
  assert.equal(page.preview.name, 'image.jpg');
  page.back();
  assert.equal(page.searching, true);
  page.back();
  assert.equal(page.path, 'apps/mobile');
  page.back();
  assert.equal(page.path, 'apps');
  page.back();
  assert.equal(page.atRoot(), true);
  assert.deepEqual(actions, []);
  page.back();
  page.panelEmbedded = false;
  page.back();
  assert.deepEqual(actions, ['panel', 'sheet']);
});

test('directory statistics reserve scroll space only while visible', () => {
  const page = view();
  page.loading = true;
  page.statsHeight = 36;
  assert.equal(page.statsInset(), 0);
  page.entries = [{ folder: true }];
  for (const listMode of [false, true]) {
    page.listMode = listMode;
    assert.equal(page.statsInset(), 52);
    page.searching = true;
    assert.equal(page.statsInset(), 0);
    page.searching = false;
    page.preview = { name: 'image.jpg' };
    assert.equal(page.showStats(), false);
    page.preview = null;
    page.drawing = true;
    assert.equal(page.showStats(), false);
    page.drawing = false;
  }
});
