// Tier 1: actual read controller and projection. Missing coverage: capability gating,
// page snapshot revisions and cross-child tool IDs; smallest failing input is two pages.
// In-process gates only, no device, network or real-time waits.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
const source = readFileSync(new URL('../entry/src/main/ets/core/messages/SubagentConversation.ets', import.meta.url), 'utf8');
const invokeSource = readFileSync(new URL('../entry/src/main/ets/core/device-link/InvokeError.ets', import.meta.url), 'utf8');
const invokeErrorCode = new Function(stripTypeScriptTypes(invokeSource.replace(/^import .*;$/gm, '').replaceAll('export ', ''), { mode: 'transform' }) + '\nreturn invokeErrorCode;')();
const readStr = (row, key) => typeof row?.[key] === 'string' ? row[key] : '';
const readNum = (row, key, fallback) => typeof row?.[key] === 'number' ? row[key] : fallback;
const recordOrEmpty = value => value && typeof value === 'object' && !Array.isArray(value) ? value : {};
const { SubagentConversationStore, parseSubagentEntries, projectSubagentConversation } = new Function(
  'invokeErrorCode', 'readStr', 'readNum', 'recordOrEmpty', stripTypeScriptTypes(source.replace(/^import .*;$/gm, '').replaceAll('export ', ''), { mode: 'transform' }) +
  '\nreturn { SubagentConversationStore, parseSubagentEntries, projectSubagentConversation };'
)(invokeErrorCode, readStr, readNum, recordOrEmpty);
const detail = revision => ({ supported: true, run: { id: 'run', parentSessionId: 'session', provider: 'codex', status: 'completed', updatedAt: 1, transcriptRevision: revision, capabilities: { viewFullTranscript: true } } });

test('no transcript capability keeps the existing summary without reading a page', async () => {
  const channels = [];
  const store = new SubagentConversationStore(async channel => { channels.push(channel); return { supported: false }; }, 'session', 'codex', 'alias', () => {});
  await store.refresh();
  assert.equal(store.state.full, false);
  assert.deepEqual(channels, ['local-db:subagent-runs:detail']);
});

test('finish the current snapshot before rereading a revised transcript, each page is 25', async () => {
  const pages = [];
  let revision = 'v1';
  let count = 0;
  const store = new SubagentConversationStore(async (channel, args) => {
    if (channel.endsWith(':detail')) return detail(revision);
    pages.push(args[0]); count++;
    return { supported: true, entries: [{ id: 'reply', sequence: 1, role: 'subagent', content: count === 3 ? 'edited' : 'original' }], nextCursor: count === 1 ? 'page2' : undefined };
  }, 'session', 'codex', 'alias', () => {});
  await store.refresh(); revision = 'v2'; await store.refresh(); await store.refresh();
  assert.equal(pages[0].cursor, undefined); assert.equal(pages[1].cursor, 'page2'); assert.equal(pages[2].cursor, undefined);
  assert.ok(pages.every(page => page.limit === 25));
  assert.equal(store.state.rows[0].content, 'edited');
  await store.refresh(); assert.equal(pages.length, 3);
});

test('tool halves pair within a child and orphan results remain visible', () => {
  const rows = projectSubagentConversation(parseSubagentEntries([
    { id: 'a', role: 'tool', childId: 'a', toolCallId: 'same', toolPhase: 'start', content: 'read' },
    { id: 'b', role: 'tool', childId: 'b', toolCallId: 'same', toolPhase: 'end', content: 'orphan' },
    { id: 'c', role: 'tool', childId: 'a', toolCallId: 'same', toolPhase: 'end', content: 'result', isError: true },
    { id: 'sys', role: 'system', content: 'noise' },
  ]));
  assert.equal(rows.length, 2); assert.equal(rows[0].result, 'result'); assert.equal(rows[0].isError, true); assert.equal(rows[1].result, 'orphan');
});

test('closing during a read prevents late transcript publication', async () => {
  let resolve;
  const pending = new Promise(r => { resolve = r; });
  let publications = 0;
  const store = new SubagentConversationStore(() => pending, 'session', 'codex', 'alias', () => publications++);
  const read = store.refresh(); store.cancel(); resolve(detail('v1')); await read;
  assert.equal(publications, 1); assert.equal(store.state.full, false);
});

test('unchanged detail refresh does not duplicate the assignment or returned result', async () => {
  const store = new SubagentConversationStore(async channel => {
    if (channel.endsWith(':detail')) {
      const reply = detail('v1'); reply.run.description = 'assignment'; reply.run.returnedResult = 'result'; return reply;
    }
    return { supported: true, entries: [{ id: 'p', role: 'parent', content: 'assignment' }, { id: 'r', role: 'subagent', content: 'result' }] };
  }, 'session', 'codex', 'alias', () => {});
  await store.refresh(); await store.refresh();
  assert.equal(store.state.assignment, ''); assert.equal(store.state.result, ''); assert.equal(store.state.rows.length, 2);
});

test('wrapped unsupported RPC retains summary while a network failure stays visible', async () => {
  const error = new Error('[IPC_ERROR] [CHANNEL_NOT_ALLOWED] unavailable'); error.code = 'IPC_ERROR';
  const store = new SubagentConversationStore(async () => { throw error; }, 'session', 'codex', 'alias', () => {});
  await store.refresh(); assert.equal(store.state.full, false); assert.equal(store.state.error, '');
  error.code = 'INVOKE_TIMEOUT'; error.message = 'request timed out';
  await store.refresh(); assert.equal(store.state.error, 'request timed out');
});

test('plain RPC errors and repeated IPC wrappers keep the parent summary', async () => {
  for (const prefix of ['', '[IPC_ERROR] ', '[IPC_ERROR] [IPC_ERROR] ']) {
    const store = new SubagentConversationStore(async () => { throw new Error(prefix + '[CHANNEL_NOT_ALLOWED] unavailable'); }, 'session', 'codex', 'alias', () => {});
    store.state.full = true;
    await store.refresh();
    assert.equal(store.state.full, false); assert.equal(store.state.error, '');
  }
});

test('poll stops for unsupported, completed and replaced owners; a foreground read can restart it', async () => {
  const panel = readFileSync(new URL('../entry/src/main/ets/components/SubagentConversationPanel.ets', import.meta.url), 'utf8');
  const method = panel.slice(panel.indexOf('  private async poll('), panel.indexOf('  @Builder\n  prose'));
  const services = { appInForeground: true, auth: { sessionEpoch: 1 } };
  const timers = [];
  const Poll = new Function('AppServices', 'setTimeout', stripTypeScriptTypes('class Poll {\n' + method + '\n}', { mode: 'transform' }) + '\nreturn Poll;')(
    { instance: services }, callback => timers.push(callback));
  for (const state of [{ full: false, running: true }, { full: true, running: false }, { full: true, running: true }]) {
    const poll = Object.assign(new Poll(), { alive: true, epoch: 1, pollGeneration: 0, provider: 'codex', state });
    let reads = 0;
    poll.store = { refresh: async () => { reads++; } };
    timers.length = 0;
    await poll.poll();
    assert.equal(reads, 1);
    assert.equal(timers.length, state.full && state.running ? 1 : 0);
    poll.state = { full: true, running: true };
    timers.length = 0;
    await poll.poll(); // foreground or explicit fresh read
    assert.equal(timers.length, 1);
    poll.store.refresh = async () => { services.auth.sessionEpoch = 2; };
    timers.length = 0;
    await poll.poll();
    assert.equal(timers.length, 0);
    await poll.poll();
    assert.equal(timers.length, 0);
    services.auth.sessionEpoch = 1;
  }
});
