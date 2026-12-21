import assert from 'node:assert/strict';
import { test } from 'node:test';
import { createDirectReadWatch } from '../native/portable/directReadWatch.ts';

test('reports once after two distinct direct read channels stall together for four seconds', ({ mock }) => {
  let now = 0;
  mock.method(performance, 'now', () => now);
  mock.timers.enable({ apis: ['setTimeout'] });
  const reports = [];
  const watch = createDirectReadWatch(() => 'direct', peer => reports.push(peer));
  const advance = duration => { now += duration; mock.timers.tick(duration); };

  const finishList = watch.watchRead('peer', 'local-db:sessions:list');
  const finishAnotherList = watch.watchRead('peer', 'local-db:sessions:list');
  watch.watchRead('peer', 'maker:input:enqueue');
  advance(4_000);
  assert.deepEqual(reports, []);

  const finishDetail = watch.watchRead('peer', 'local-db:sessions:get');
  advance(3_999);
  assert.deepEqual(reports, []);
  advance(1);
  assert.deepEqual(reports, ['peer']);
  advance(4_000);
  assert.deepEqual(reports, ['peer']);
  finishDetail();
  finishList();
  finishAnotherList();
  watch.clear();
});

test('ignores relay reads and confirms the direct path again after a route change', ({ mock }) => {
  let now = 0;
  let path = 'relay';
  mock.method(performance, 'now', () => now);
  mock.timers.enable({ apis: ['setTimeout'] });
  const reports = [];
  const watch = createDirectReadWatch(() => path, peer => reports.push(peer));
  const advance = duration => { now += duration; mock.timers.tick(duration); };

  watch.watchRead('peer', 'local-db:sessions:get');
  const finish = watch.watchRead('peer', 'local-db:messages:view');
  advance(4_000);
  path = 'direct';
  advance(4_000);
  assert.deepEqual(reports, []);
  finish();
  advance(4_000);
  assert.deepEqual(reports, []);

  watch.watchRead('peer', 'local-db:messages:view');
  advance(4_000);
  assert.deepEqual(reports, ['peer']);
  watch.clear();
  advance(4_000);
  assert.deepEqual(reports, ['peer']);
});
