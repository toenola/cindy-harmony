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
const hinted = browser.match(/if \(([^\n]*)\) \{\s*Text\(this\.nameSearchHint\(\)\)/)?.[1] ?? 'false';
const code = [helper('recordOrEmpty'), helper('readStr'), helper('readNum'), read('core/files/WorkdirFiles').replace(/^import [\s\S]*?;$/gm, '').replace(/^export /gm, ''),
  'class Browser {' + ['changed', 'reload', 'search', 'readIndex', 'refreshIndex', 'applyIndex', 'nameSearchHint', 'back', 'rows'].map(method).join('\n')
    + '\nblank() { return ' + shown[1] + ' || (' + shown[2] + '); }\nhintShown() { return ' + hinted + '; }\n}'].join('\n');
const strings = locale => Object.fromEntries(JSON.parse(readFileSync(new URL('../entry/src/main/resources/' + locale + '/element/string.json', import.meta.url), 'utf8')).string.map(row => [row.name, row.value]));
const zh = strings('base');
const settle = () => new Promise(resolve => setImmediate(resolve));

function phone(files, truncated = false) {
  let timers = [];
  const listings = [];
  const Browser = Function('AppServices', 'setTimeout', 'clearTimeout', 'AppConfig', '$r', stripTypeScriptTypes(code, { mode: 'transform' }) + '\nreturn Browser;')(
    { instance: { moduleScope: 'm' } }, run => timers.push(run), () => { timers = []; }, { locale: 'zh-CN' },
    (key, ...args) => args.reduce((text, arg, at) => text.replace('%' + (at + 1) + '$s', arg), zh[key.replace('app.string.', '')]));
  const page = Object.assign(new Browser(), {
    workdir: '/work', path: '', entries: [{}], matches: [], cache: new Map(), searching: true, contents: false, query: 'item', preview: null,
    searchSeq: 0, indexSeq: 0, previewSeq: 0, index: null, indexRun: null, indexStale: false, searchPending: false, partialIndexSize: 0, foreground: true, ignoredReady: true,
    showIgnoredDirs: false, lastListedIgnored: false, loading: false, watchDirty: false, error: '',
    watchDebounce: { next: (current, run) => () => { if (current()) run(); } }, readFence: { capture: () => () => true },
    current: () => true, failure: () => 'failed',
    async call(request, current) {
      if (request.op !== 'listAllFiles') return [];
      const reply = Promise.withResolvers();
      listings.push(reply);
      const value = await reply.promise;
      if (!current()) throw new Error('OWNER_CHANGED');
      return Array.isArray(value) ? { files: value, truncated: false } : value;
    },
  });
  return { page, listings, hint: () => page.hintShown() ? page.nameSearchHint() : '', names: () => page.blank() ? null : page.matches.map(row => row.path),
    async change() { page.changed(); const due = timers; timers = []; due.forEach(run => run()); await settle(); },
    async answer(value) {
      const reply = listings.at(-1);
      if (value instanceof Error) reply.reject(value); else reply.resolve(value);
      await settle();
    },
    async open() { page.search(); await this.answer({ files, truncated }); } };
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

const many = (count, name = 'file') => Array.from({ length: count }, (_, at) => name + '-' + at);

test('the hint follows the keyword, the scan and what the list covers', async () => {
  const t = phone(['item-1']);
  t.page.query = ' ';
  t.page.search();
  assert.equal(t.hint(), '输入关键字按文件名搜索。');
  t.page.query = 'item';
  t.page.search();
  assert.equal(t.hint(), '正在建立文件索引…');
  await t.answer(['item-1']);
  assert.deepEqual([t.names(), t.hint()], [['item-1'], '']);
  t.page.query = 'fanfare';
  t.page.search();
  assert.deepEqual([t.names(), t.hint()], [[], '没有匹配的文件名。']);
});

test('a shortened list says how many files were searched, with and without a match', async () => {
  const t = phone([...many(19999), 'item-1'], true);
  await t.open();
  assert.deepEqual([t.names(), t.hint()], [['item-1'], '仅搜索了前 20,000 个文件。']);
  t.page.query = 'fanfare';
  t.page.search();
  assert.equal(t.hint(), '仅搜索了前 20,000 个文件，其中没有匹配的文件名。');
  t.page.query = '';
  t.page.search();
  assert.equal(t.hint(), '输入关键字按文件名搜索。');
});

test('a background scan keeps the hint and replaces it together with the list', async () => {
  const t = phone(many(20000), true);
  await t.open();
  const before = '仅搜索了前 20,000 个文件，其中没有匹配的文件名。';
  assert.equal(t.hint(), before);
  await t.change();
  assert.deepEqual([t.listings.length, t.hint()], [2, before]);
  await t.answer(['other']);
  assert.equal(t.hint(), '没有匹配的文件名。');
  await t.change();
  assert.equal(t.hint(), '没有匹配的文件名。');
  await t.answer({ files: ['item-1', ...many(1999)], truncated: true });
  assert.deepEqual([t.names(), t.hint()], [['item-1'], '仅搜索了前 2,000 个文件。']);
  await t.change();
  await t.answer(new Error('offline'));
  assert.deepEqual([t.names(), t.hint(), t.page.error], [['item-1'], '仅搜索了前 2,000 个文件。', '']);
});

test('a failed first scan leaves the error alone, and trying again shows the scan', async () => {
  const t = phone([]);
  t.page.search();
  await t.answer(new Error('offline'));
  assert.deepEqual([t.page.error, t.hint()], ['failed', '']);
  void t.page.reload();
  await settle();
  assert.deepEqual([t.page.error, t.hint()], ['', '正在建立文件索引…']);
  await t.answer(['other']);
  assert.equal(t.hint(), '没有匹配的文件名。');
});

test('a scan the computer reports as failed is not taken for an empty folder', async () => {
  const failed = { files: [], truncated: false, error: 'Error: EACCES' };
  const first = phone([]);
  first.page.search();
  await first.answer(failed);
  assert.deepEqual([first.page.error, first.hint()], ['failed', '']);
  const t = phone(['item-1']);
  await t.open();
  await t.change();
  await t.answer(failed);
  assert.deepEqual([t.names(), t.hint(), t.page.error], [['item-1'], '', '']);
});

test('a list dropped while search was closed does not lend its size to a failed scan', async () => {
  const t = phone(many(3), true);
  await t.open();
  t.page.searching = false;
  await t.change();
  t.page.searching = true;
  t.page.search();
  await t.answer(new Error('offline'));
  assert.deepEqual([t.page.error, t.hint()], ['failed', '']);
});

test('a content search shows none of the file name hints', async () => {
  const t = phone(many(3), true);
  await t.open();
  t.page.contents = true;
  t.page.search();
  assert.equal(t.hint(), '');
});

test('every language has the five hints with the count where it is needed', () => {
  for (const locale of ['base', 'en_US', 'zh_TW', 'lzh_Hans', 'lzh_Hant', 'ja', 'ko', 'de', 'fr', 'es', 'pt_BR', 'pt_PT', 'id']) {
    const texts = strings(locale);
    for (const [name, counted] of [['prompt', false], ['indexing', false], ['partial', true], ['partial_none', true], ['none', false]]) {
      const text = texts['v170_file_search_' + name];
      assert.ok(text, locale + ' ' + name);
      assert.deepEqual([text.includes('%1$s'), text.includes('{{')], [counted, false], locale + ' ' + name);
    }
  }
});
