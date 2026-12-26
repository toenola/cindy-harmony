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
const button = label => browser.match(new RegExp("if \\([^\\n]*\\{\\s*UiActionButton\\(\\{ label: '" + label + "'[^\\n]*\\n\\s*\\}\\n"))[0];
const models = read('core/tasks/TaskModels');
const helper = name => models.slice(models.indexOf('function ' + name + '('), models.indexOf('\n}', models.indexOf('function ' + name + '(')) + 2);
const code = [helper('recordOrEmpty'), helper('readStr'), helper('readNum'), read('core/files/WorkdirFiles').replace(/^import [\s\S]*?;$/gm, '').replace(/^export /gm, ''),
  'const UiActionButton = row => Browser.shown.push(row);\nclass Browser {\nstatic shown = [];\n' + ['open', 'loadSiblings', 'canPage', 'pagePreview', 'rows', 'sorted', 'go'].map(method).join('\n')
    + '\nbar() {\n' + button('上一项') + button('下一项') + '}\n}'].join('\n');
const { Browser, WorkdirEntry } = Function(stripTypeScriptTypes(code, { mode: 'transform' }) + '\nreturn { Browser, WorkdirEntry };')();
const settle = () => new Promise(resolve => setImmediate(resolve));
const file = (name, more = {}) => ({ name, relPath: 'docs/' + name, type: 'file', size: 1, mtimeMs: 1, ...more });

function phone(listing) {
  const requests = [];
  const page = Object.assign(new Browser(), {
    workdir: '/work', path: '', entries: [], matches: [], siblings: [], sort: 'name', searching: true, preview: null, previewSeq: 0,
    searchSeq: 0, thumbVisible: new Map(), cache: new Map(), current: () => true, reload() {},
    readPreview(row) { this.preview = row; this.previewSeq++; },
    async call(request, current) {
      requests.push([request.op, request.relPath]);
      const value = await listing();
      if (!current()) throw new Error('OWNER_CHANGED');
      return value;
    },
  });
  const bar = () => { Browser.shown = []; page.bar(); return Browser.shown.map(row => [row.label, row.actionEnabled]); };
  return { page, requests, bar, press(label) { bar(); Browser.shown.find(row => row.label === label).onAction(); } };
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
