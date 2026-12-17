import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { test } from 'node:test';
import { runInNewContext } from 'node:vm';

const polyfill = await readFile(new URL('../native/portable/polyfill.ts', import.meta.url), 'utf8');

test('missing Stage queue runs a callback once after the current stack and before timers', async () => {
  const timers = [];
  const events = [];
  const stage = { queueMicrotask: globalThis.queueMicrotask, setTimeout: callback => timers.push(callback) };
  delete stage.queueMicrotask;
  runInNewContext(polyfill, stage);

  events.push('start');
  stage.queueMicrotask(() => events.push('microtask'));
  stage.setTimeout(() => events.push('timer'));
  events.push('stack-end');
  assert.deepEqual(events, ['start', 'stack-end']);
  await Promise.resolve();
  assert.deepEqual(events, ['start', 'stack-end', 'microtask']);
  assert.equal(timers.length, 1);
  timers.shift()();
  await Promise.resolve();
  assert.deepEqual(events, ['start', 'stack-end', 'microtask', 'timer']);
});

test('existing native queue is unchanged', () => {
  const native = globalThis.queueMicrotask;
  const stage = { queueMicrotask: native };
  runInNewContext(polyfill, stage);
  assert.equal(stage.queueMicrotask, native);
});

test('the fallback reports a thrown callback error once', async () => {
  const timers = [];
  const stage = { setTimeout: callback => timers.push(callback) };
  runInNewContext(polyfill, stage);
  const failure = new Error('callback failure');
  stage.queueMicrotask(() => { throw failure; });
  await Promise.resolve();
  await Promise.resolve();
  assert.equal(timers.length, 1);
  assert.throws(timers.shift(), error => error === failure);
});
