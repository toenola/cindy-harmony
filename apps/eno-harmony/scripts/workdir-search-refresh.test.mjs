// Tier 1. File name results stay on screen while a changed folder is read again.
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
const models = read('core/tasks/TaskModels');
const helper = name => models.slice(models.indexOf('function ' + name + '('), models.indexOf('\n}', models.indexOf('function ' + name + '(')) + 2);
const shown = browser.match(/if \((this\.searching && this\.searchPending)\) \{\s*Column\(\)[^\n]*\n\s*\} else if \(([^\n]*)\) \{\s*Column\(\) \{\s*LoadingProgress/);
const code = [helper('recordOrEmpty'), helper('readStr'), helper('readNum'), read('core/files/WorkdirFiles').replace(/^import [\s\S]*?;$/gm, '').replace(/^export /gm, ''),
  'class Browser {' + ['changed', 'reload', 'search', 'readIndex', 'refreshIndex', 'applyIndex', 'back', 'rows'].map(method).join('\n')
    + '\nblank() { return ' + shown[1] + ' || (' + shown[2] + '); }\n}'].join('\n');
const settle = () => new Promise(resolve => setImmediate(resolve));

function phone(files) {
  let timers = [];
  const listings = [];
  const Browser = Function('AppServices', 'setTimeout', 'clearTimeout', stripTypeScriptTypes(code, { mode: 'transform' }) + '\nreturn Browser;')(
    { instance: { moduleScope: 'm' } }, run => timers.push(run), () => { timers = []; });
  const page = Object.assign(new Browser(), {
    workdir: '/work', path: '', entries: [{}], matches: [], cache: new Map(), searching: true, contents: false, query: 'item', preview: null,
    searchSeq: 0, indexSeq: 0, previewSeq: 0, index: null, indexRun: null, indexStale: false, searchPending: false, foreground: true, ignoredReady: true,
    showIgnoredDirs: false, lastListedIgnored: false, loading: false, watchDirty: false, error: '',
    watchDebounce: { next: (current, run) => () => { if (current()) run(); } }, readFence: { capture: () => () => true },
    current: () => true, failure: () => 'failed',
    async call(request, current) {
      if (request.op !== 'listAllFiles') return [];
      const reply = Promise.withResolvers();
      listings.push(reply);
      const value = await reply.promise;
      if (!current()) throw new Error('OWNER_CHANGED');
      return { files: value };
    },
  });
  return { page, listings, names: () => page.blank() ? null : page.matches.map(row => row.path),
    async change() { page.changed(); const due = timers; timers = []; due.forEach(run => run()); await settle(); },
    async answer(value) {
      const reply = listings.at(-1);
      if (value instanceof Error) reply.reject(value); else reply.resolve(value);
      await settle();
    },
    async open() { page.search(); await this.answer(files); } };
}

test('a changed file keeps the results until the new list replaces them', async () => {
  const t = phone(['item-1', 'other']);
  await t.open();
  assert.deepEqual(t.names(), ['item-1']);
  await t.change();
  assert.equal(t.listings.length, 2);
  assert.deepEqual(t.names(), ['item-1']);
  await t.answer(['item-1', 'item-2']);
  assert.deepEqual(t.names(), ['item-1', 'item-2']);
});

test('results of a search from an empty folder stay while that folder is read again', async () => {
  const t = phone(['item-1']);
  await t.open();
  Object.assign(t.page, { entries: [], loading: true });
  assert.deepEqual(t.names(), ['item-1']);
});

test('a failed refresh keeps the results and is not repeated', async () => {
  const t = phone(['item-1']);
  await t.open();
  await t.change();
  await t.answer(new Error('offline'));
  assert.deepEqual([t.names(), t.page.error, t.listings.length], [['item-1'], '', 2]);
});

test('changes during a scan add one scan after it', async () => {
  const t = phone(['item-1']);
  await t.open();
  await t.change();
  await t.change();
  await t.change();
  assert.equal(t.listings.length, 2);
  await t.answer(['item-1', 'item-2']);
  assert.equal(t.listings.length, 3);
  await t.answer(['item-3']);
  assert.deepEqual([t.names(), t.listings.length], [['item-3'], 3]);
});

test('a keyword typed during the refresh searches the list at hand, then the new one', async () => {
  const t = phone(['item-1', 'other']);
  await t.open();
  await t.change();
  t.page.query = 'other';
  t.page.search();
  assert.deepEqual(t.names(), ['other']);
  await t.answer(['item-1', 'other', 'other-2']);
  assert.deepEqual(t.names(), ['other', 'other-2']);
});

test('a file open over the results delays the scan until the results are back', async () => {
  const t = phone(['item-1']);
  await t.open();
  t.page.preview = { path: 'item-1' };
  await t.change();
  assert.equal(t.listings.length, 1);
  t.page.back();
  await settle();
  assert.equal(t.listings.length, 2);
  assert.deepEqual(t.names(), ['item-1']);
  await t.answer(['item-1', 'item-2']);
  assert.deepEqual(t.names(), ['item-1', 'item-2']);
});

test('a closed search or a content search does not scan, and the next name search starts from a new list', async () => {
  for (const change of [{ searching: false }, { contents: true }]) {
    const t = phone(['item-1']);
    await t.open();
    Object.assign(t.page, change);
    await t.change();
    assert.equal(t.listings.length, 1);
    Object.assign(t.page, { searching: true, contents: false });
    t.page.search();
    await t.answer(['item-9']);
    assert.deepEqual(t.names(), ['item-9']);
  }
});

test('clearing the keyword clears the results', async () => {
  const t = phone(['item-1']);
  await t.open();
  t.page.query = '';
  t.page.search();
  assert.deepEqual(t.names(), []);
});
