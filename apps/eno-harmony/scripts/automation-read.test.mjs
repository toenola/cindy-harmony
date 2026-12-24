// Tier 1: production controller over deterministic RPC gates, no network or timers.
// Covers progressive peer rendering, summary/full separation, paging and owner fences.
import { test } from 'node:test';
import { activeScheduleFailures, inboxAutomationFacts, isTimedAutoRun, isUnreadScheduleRun, SCHEDULE_STATUS_RANK } from '../entry/src/main/ets/core/scheduler/automationPortable.js';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
const source = readFileSync(new URL('../entry/src/main/ets/core/scheduler/AutomationReadStore.ets', import.meta.url), 'utf8');
const invokeSource = readFileSync(new URL('../entry/src/main/ets/core/device-link/InvokeError.ets', import.meta.url), 'utf8');
const invokeErrorCode = new Function(stripTypeScriptTypes(invokeSource.replace(/^import .*;$/gm, '').replaceAll('export ', ''), { mode: 'transform' }) + '\nreturn invokeErrorCode;')();
const readStr = (row, key) => typeof row?.[key] === 'string' ? row[key] : '';
const readNum = (row, key, fallback) => typeof row?.[key] === 'number' ? row[key] : fallback;
const recordOrEmpty = value => value && typeof value === 'object' && !Array.isArray(value) ? value : {};
const { automationError, AutomationReadStore, parseAutomationSchedules, parseAutomationRuns, activeAutomationFailure, displayAutomationRuns } = new Function(
  'activeScheduleFailures', 'inboxAutomationFacts', 'isTimedAutoRun', 'isUnreadScheduleRun', 'SCHEDULE_STATUS_RANK', 'readObj', 'invokeErrorCode', 'readStr', 'readNum', 'recordOrEmpty', stripTypeScriptTypes(source.replace(/^import .*;$/gm, '').replaceAll('export ', ''), { mode: 'transform' }) +
  '\nreturn { automationError, AutomationReadStore, parseAutomationSchedules, parseAutomationRuns, activeAutomationFailure, displayAutomationRuns };'
)(activeScheduleFailures, inboxAutomationFacts, isTimedAutoRun, isUnreadScheduleRun, SCHEDULE_STATUS_RANK, (row, key) => recordOrEmpty(row[key]), invokeErrorCode, readStr, readNum, recordOrEmpty);
const device = id => ({ deviceId: id, deviceName: id, platform: 'macos', remoteControlEnabled: true, online: true });
function gate() { let resolve, reject; const promise = new Promise((yes, no) => { resolve = yes; reject = no; }); return { promise, resolve, reject }; }

test('fast computer renders while slow peer is pending; retry only reads that peer', async () => {
  const slow = gate(); const calls = [];
  let failSlow = true;
  const store = new AutomationReadStore(async (peer, channel, args) => {
    calls.push({ peer, channel, args });
    if (peer === 'slow' && failSlow) return slow.promise;
    return [{ id: peer, name: peer, summaryOnly: true }];
  }, () => {});
  store.configure('owner', true, [device('fast'), device('slow')]);
  await store.loadComputer('fast'); // joins no new request; fast continuation is already queued
  assert.equal(store.computers[0].schedules[0].id, 'fast');
  assert.equal(store.computers[1].loading, true);
  assert.deepEqual(calls[0].args, [null, { summaryOnly: true }]);
  slow.reject(new Error('offline')); await slow.promise.catch(() => {}); await Promise.resolve();
  assert.equal(store.computers[1].error, 'read_failed');
  failSlow = false; await store.loadComputer('slow');
  assert.equal(store.computers[1].schedules[0].id, 'slow');
  assert.equal(calls.filter(call => call.peer === 'fast').length, 1);
});

test('inbox keeps the last compact run facts when a refresh only updates schedules', async () => {
  const firstLoad = gate();
  let title = 'Before';
  let indexReads = 0;
  const store = new AutomationReadStore(async (_device, channel) => {
    if (channel === 'maker:schedule:list') {
      return [{ id: 'schedule', name: title, status: 'active', targetSessionId: 'session' }];
    }
    assert.equal(channel, 'maker:schedule:list-sidebar-index-runs');
    if (++indexReads === 2) throw new Error('index unavailable');
    return { runs: [{ runId: 'failed', scheduleId: 'schedule', status: 'failed', firedAt: 1 }] };
  }, () => {
    if (store.computers[0]?.loaded) firstLoad.resolve();
  }, true);
  store.configure('owner', true, [device('pc')]);
  await firstLoad.promise;
  const computer = store.computers[0];
  const facts = computer.inboxFacts;
  assert.deepEqual(facts.get('session'), { failed: true, autoRuns: [] });
  title = 'After';
  await store.loadComputer('pc', true);
  assert.equal(indexReads, 2);
  assert.equal(computer.inboxFacts, facts);
  assert.equal(computer.schedules[0].name, 'After');
});

test('opening a summary fetches full configuration; histories grow 15, 40, 65, 90, 100', async () => {
  const requests = [];
  const store = new AutomationReadStore(async (peer, channel, args) => {
    requests.push({ peer, channel, args });
    if (channel.endsWith(':list')) return [{ id: 's', summaryOnly: true }];
    if (channel.endsWith(':get')) return { id: args[0], prompt: 'full prompt' };
    return Array.from({ length: args[1] }, (_, i) => ({ id: 'r' + i, scheduleId: 's', firedAt: i, status: 'success' }));
  }, () => {});
  store.configure('owner', true, [device('pc')]);
  store.openDetail('pc', 's'); await Promise.resolve(); await Promise.resolve();
  assert.equal(store.detail.prompt, 'full prompt'); assert.equal(store.detail.summaryOnly, false);
  for (let i = 0; i < 4; i++) await store.loadRuns(true);
  assert.deepEqual(requests.filter(call => call.channel.endsWith(':list-runs')).map(call => call.args[1]), [15, 40, 65, 90, 100]);
  assert.equal(store.hasMore, false);
  assert.ok(requests.every(call => ['maker:schedule:list', 'maker:schedule:get', 'maker:schedule:list-runs'].includes(call.channel)));
});

test('a late old-owner directory cannot enter the next account', async () => {
  const old = gate();
  const store = new AutomationReadStore(async () => old.promise, () => {});
  store.configure('owner', true, [device('pc')]);
  store.configure('other-owner', false, []);
  old.resolve([{ id: 'private-old-plan' }]); await old.promise; await Promise.resolve();
  assert.equal(store.computers.length, 0);
});

test('foreground return restarts a detail read canceled while in flight', async () => {
  const detail = gate(); let calls = 0;
  const store = new AutomationReadStore(async (peer, channel) => {
    if (channel.endsWith(':get')) { calls++; return calls === 1 ? detail.promise : { id: 's', prompt: 'new' }; }
    return [];
  }, () => {});
  store.configure('owner', true, [device('pc')]); store.openDetail('pc', 's');
  store.configure('owner', false, [device('pc')]); store.configure('owner', true, [device('pc')]);
  await Promise.resolve(); await Promise.resolve();
  detail.resolve({ id: 's', prompt: 'stale' }); await detail.promise; await Promise.resolve();
  assert.equal(store.detail.prompt, 'new'); assert.equal(store.detailLoading, false);
});

test('healthy check recovers only precheck failures; later success also clears execution failures', () => {
  const runs = parseAutomationRuns([
    { id: 'pre', scheduleId: 's', status: 'failed', firedAt: 1, failureKind: 'precheck' },
    { id: 'exe', scheduleId: 's', status: 'failed', firedAt: 2, failureKind: 'execution' },
    { id: 'check', scheduleId: 's', status: 'skipped', firedAt: 3, preRunHookResult: { checkSucceeded: true } },
  ]);
  assert.equal(activeAutomationFailure(runs).id, 'exe');
  const recovered = parseAutomationRuns([{ id: 'ok', scheduleId: 's', status: 'success', firedAt: 4 }]).concat(runs);
  assert.equal(activeAutomationFailure(recovered), undefined);
});

test('persistent-session run history keeps newest row per task without losing taskless failures', () => {
  const runs = parseAutomationRuns([
    { id: 'old', scheduleId: 's', sessionId: 'session', status: 'failed', firedAt: 1 },
    { id: 'new', scheduleId: 's', sessionId: 'session', status: 'success', firedAt: 2 },
    { id: 'taskless', scheduleId: 's', status: 'failed', firedAt: 3 },
  ]);
  assert.deepEqual(displayAutomationRuns(runs).map(run => run.id), ['taskless', 'new']);
});

test('events during a slow detail read coalesce into one follow-up for the current selection', async () => {
  const pending = gate(); let calls = 0;
  const store = new AutomationReadStore(async (_peer, channel) => {
    if (channel.endsWith(':get')) { calls++; return calls === 1 ? pending.promise : { id: 's', prompt: 'current' }; }
    return [];
  }, () => {});
  store.configure('owner', true, [device('pc')]); store.openDetail('pc', 's');
  await store.loadDetail(true); await store.loadDetail(true);
  pending.resolve({ id: 's', prompt: 'before event' }); await pending.promise; await Promise.resolve(); await Promise.resolve();
  assert.equal(calls, 2); assert.equal(store.detail.prompt, 'current');
});

test('failed refresh retains the previous computer directory', async () => {
  let failed = false;
  const store = new AutomationReadStore(async () => {
    if (failed) throw new Error('connection lost');
    return [{ id: 's', name: 'retained' }];
  }, () => {});
  store.configure('owner', true, [device('pc')]); await Promise.resolve(); await Promise.resolve();
  failed = true; await store.loadComputer('pc');
  assert.equal(store.computers[0].schedules[0].name, 'retained'); assert.equal(store.computers[0].error, 'read_failed');
});


test('legacy optional recurring field remains periodic; only explicit false is a one-time task', () => {
  const rows = parseAutomationSchedules([{ id: 'old', cronExpr: '0 9 * * *' }, { id: 'once', recurring: false }]);
  assert.equal(rows.find(row => row.id === 'old').recurring, true);
  assert.equal(rows.find(row => row.id === 'once').recurring, false);
});

 test('plain RPC errors and repeated IPC wrappers classify correctly', () => {
  for (const prefix of ['', '[IPC_ERROR] ', '[IPC_ERROR] [IPC_ERROR] ']) {
    assert.equal(automationError(new Error(prefix + '[CHANNEL_NOT_ALLOWED] unavailable')), 'needs_update');
    assert.equal(automationError(new Error(prefix + '[UNSUPPORTED_CAPABILITY] unavailable')), 'needs_update');
  }
});
