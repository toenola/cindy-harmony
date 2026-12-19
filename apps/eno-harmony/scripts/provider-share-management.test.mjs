// Tier 1: production sharing parsers and page-owned controller with an injected clock.
// Covers real RPC boundaries, one-use/expiry behavior, approval metadata and bounded reads.
// No network, real waits, device state or credentials.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
const models = readFileSync(new URL('../entry/src/main/ets/core/provider-share/ProviderShareModels.ets', import.meta.url), 'utf8');
const controller = readFileSync(new URL('../entry/src/main/ets/core/provider-share/ProviderShareStore.ets', import.meta.url), 'utf8');
const strip = source => stripTypeScriptTypes(source.replace(/^import[\s\S]*?;\n/gm, '').replaceAll('export ', ''), { mode: 'transform' });
const invokeSource = readFileSync(new URL('../entry/src/main/ets/core/device-link/InvokeError.ets', import.meta.url), 'utf8');
const invokeErrorCode = new Function(stripTypeScriptTypes(invokeSource.replace(/^import .*;$/gm, '').replaceAll('export ', ''), { mode: 'transform' }) + '\nreturn invokeErrorCode;')();
const readStr = (row, key) => typeof row?.[key] === 'string' ? row[key] : '';
const readNum = (row, key, fallback) => typeof row?.[key] === 'number' ? row[key] : fallback;
const recordOrEmpty = value => value && typeof value === 'object' && !Array.isArray(value) ? value : {};
const { shareError, ProviderShareStore, parseShareLink, parseOwnedShares, parseShareGroup, parseShareQuotas, parseShareProviders, shareProviderGate } = new Function(
  'invokeErrorCode', 'readStr', 'readNum', 'recordOrEmpty', strip(models) + '\n' + strip(controller) +
  '\nreturn { shareError, ProviderShareStore, parseShareLink, parseOwnedShares, parseShareGroup, parseShareQuotas, parseShareProviders, shareProviderGate };'
)(invokeErrorCode, readStr, readNum, recordOrEmpty);
const flush = async () => { for (let i = 0; i < 30; i++) await Promise.resolve(); };
class Clock {
  time = 1_000_000; seq = 0; tasks = new Map();
  now() { return this.time; }
  after(callback, delay) { const id = ++this.seq; this.tasks.set(id, { at: this.time + delay, callback }); return id; }
  cancel(id) { this.tasks.delete(id); }
  async advance(ms) {
    const end = this.time + ms;
    for (;;) {
      const next = [...this.tasks].filter(([,task]) => task.at <= end).sort((a,b) => a[1].at - b[1].at)[0];
      if (!next) break;
      this.tasks.delete(next[0]); this.time = next[1].at; next[1].callback(); await flush();
    }
    this.time = end; await flush();
  }
}
const device = id => ({ deviceId: id, deviceName: id, online: true, remoteControlEnabled: true, platform: 'macos' });
const request = (id, linkId) => ({ requestId: id, displayName: id, pairingCode: '1234', createdAt: '2026-12-01T00:00:00Z', ...(linkId ? { linkId } : {}) });
function gate() { let resolve, reject; const promise = new Promise((yes,no) => { resolve=yes; reject=no; }); return { promise,resolve,reject }; }
function fixture(custom) {
  const clock = new Clock(); const calls = []; const share = { shareId: 'share', providerId: 'anthropic', providerLabel: 'Claude', members: [], requests: [] };
  const reply = result => ({ result, respondedAt: clock.now() });
  const invoke = async (device, channel, args, current) => {
    const command = args[0]?.command;
    calls.push({ device, channel, args, action: command?.action || args[0]?.action, at: clock.now(), current });
    if (custom) { const value = await custom({ device, channel, args, command, current, reply, share, clock }); if (value !== undefined) return value; }
    if (current && !current()) throw new Error('OWNER_CHANGED');
    if (channel === 'maker:provider:list') return { providers: [{ id: 'anthropic', name: 'Claude', source: 'builtin', connected: true, remoteInvocationEnabled: true, auth: { method: 'oauth', native: 'claude' } }] };
    if (args[0].action === 'view') return { config: null, members: [] };
    if (command.action === 'owned') return reply({ ready: true, shares: [share] });
    if (command.action === 'quota-account') return reply({ state: 'ready', windows: [{ kind: 'week', remainingPercent: 80 }] });
    if (command.action === 'create-link') return reply({ link: 'https://example.invalid/share/link', linkId: 'a'.repeat(64), expiresAt: new Date(clock.now() + 300_000).toISOString() });
    return reply({ ok: true });
  };
  const store = new ProviderShareStore(invoke, () => {}, clock);
  store.configure('owner', true, [device('pc')]);
  return { store, clock, calls, share, reply };
}
async function open(f) { f.store.open('pc', 'anthropic', 'Claude'); await flush(); }

test('link expiry uses the responding computer clock, keeps legacy durations, is capped at 24 hours, and requires linkId', () => {
  const value = { respondedAt: 10_000, result: { link: 'https://example.invalid/share/link', linkId: 'a'.repeat(64), expiresAt: new Date(310_000).toISOString() } };
  assert.equal(parseShareLink(value, 50_000).expiresAt, 350_000);
  value.result.expiresAt = new Date(90_000_000).toISOString(); assert.equal(parseShareLink(value, 50_000).expiresAt, 86_450_000);
  delete value.result.linkId; assert.throws(() => parseShareLink(value, 50_000), error => error.code === 'needs_update');
});

test('a malformed approval row rejects the whole owned roster', () => {
  assert.throws(() => parseOwnedShares({ ready: true, shares: [{ shareId: 's', providerId: 'anthropic', providerLabel: 'Claude', members: [], requests: [request('valid'), { ...request('invalid'), pairingCode: 'abc' }] }] }), error => error.code === 'failed');
});

test('catalogue gates match Mobile and Claude subscription email disclosure is retained', () => {
  const providers = parseShareProviders({ providers: [
    { id: 'anthropic', source: 'builtin', connected: true, remoteInvocationEnabled: true, auth: { method: 'oauth' } },
    { id: 'acp-plugin:engine', connected: true, remoteInvocationEnabled: true },
    { id: 'off', connected: true, remoteInvocationEnabled: false },
  ] });
  assert.equal(providers.length, 2); assert.equal(providers[0].claudeEmail, true);
  assert.equal(shareProviderGate(providers[0], true), 'ready'); assert.equal(shareProviderGate(providers[1], true), 'invocation_off');
});

test('own quota accounts and member quota targets are distinct; shared members are never queried directly', async () => {
  const f = fixture(async ({ args }) => {
    if (args[0]?.action !== 'view') return undefined;
    return { config: { members: [{ key: 'local', kind: 'local', providerId: 'anthropic' }, { key: 'remote', kind: 'device', providerId: 'other', agentDeviceId: 'other-pc' }, { key: 'shared', kind: 'share', providerId: 'borrowed' }] }, members: [
      { key: 'local', kind: 'local', label: 'pc', state: 'available' }, { key: 'remote', kind: 'device', label: 'other-pc', state: 'full' }, { key: 'shared', kind: 'share', label: '', ownerName: 'Donor', state: 'offline' },
    ] };
  });
  await open(f);
  assert.deepEqual(f.calls.filter(call => call.action === 'quota-account').map(call => [call.device, call.args[0].command.providerId]), [['pc', 'anthropic'], ['other-pc', 'other']]);
  assert.equal(f.store.group.members[2].quotaDevice, '');
  assert.equal(parseShareQuotas({ accounts: [{ state: 'unlimited', windows: [] }, { state: 'ready', windows: [{ kind: 'week', remainingPercent: 25 }] }] }).length, 2);
  assert.ok(f.calls.filter(call => call.action === 'owned').every(call => call.args[0].command.includeUsage === false));
});

test('link watching reads requests every five seconds without waiting on a slow group read', async () => {
  const slow = gate();
  const f = fixture(async ({ args }) => args[0]?.action === 'view' ? slow.promise : undefined);
  await open(f); await f.store.createLink(); await flush();
  const start = f.clock.now(); await f.clock.advance(20_000);
  const reads = f.calls.filter(call => call.action === 'owned' && call.at > start).map(call => call.at - start);
  assert.deepEqual(reads, [5000, 10000, 15000, 20000]);
  assert.equal(f.calls.filter(call => call.action === 'view').length, 1);
  f.store.dispose(); slow.resolve({ config: null, members: [] }); await flush();
});

test('leaving for the background stops reads; returning immediately reflects an expired link', async () => {
  const f = fixture(); await open(f); await f.store.createLink(); await flush();
  const expires = f.store.link.expiresAt;
  f.store.configure('owner', false, [device('pc')]); const count = f.calls.length;
  await f.clock.advance(301_000); assert.equal(f.calls.length, count);
  f.store.configure('owner', true, [device('pc')]); assert.ok(f.store.now >= expires); await flush();
  assert.equal(f.store.writing, false); assert.equal(f.store.gate(), 'ready');
});

test('an application using the displayed link consumes it while retaining the pending request', async () => {
  const f = fixture(); await open(f); await f.store.createLink();
  f.share.requests = [request('applicant', 'a'.repeat(64))]; await f.clock.advance(5000);
  assert.equal(f.store.link, null); assert.equal(f.store.share.requests[0].id, 'applicant');
});

test('an uncertain approval is sent once, keeps the applicant visible and rereads reality', async () => {
  const f = fixture(async ({ command }) => {
    if (command?.action === 'approve') { const error = new Error('timeout'); error.code = 'INVOKE_TIMEOUT'; throw error; }
  });
  f.share.requests = [request('applicant')]; await open(f);
  const before = f.calls.filter(call => call.action === 'owned').length;
  await f.store.decide(f.store.share.requests[0], 'approve'); await flush();
  assert.equal(f.calls.filter(call => call.action === 'approve').length, 1);
  assert.equal(f.store.notice, 'uncertain'); assert.equal(f.store.share.requests.length, 1);
  assert.ok(f.calls.filter(call => call.action === 'owned').length > before);
});

test('closing before dispatch invalidates the queued write guard and drops the secret link', async () => {
  const pending = gate(); let dispatched = 0;
  const f = fixture(async ({ command, current, reply }) => {
    if (command?.action !== 'create-link') return undefined;
    await pending.promise;
    if (!current()) throw new Error('OWNER_CHANGED');
    dispatched++; return reply({});
  });
  await open(f); const write = f.store.createLink(); f.store.close(); pending.resolve(); await write;
  assert.equal(dispatched, 0); assert.equal(f.store.link, null); assert.equal(f.store.writing, false);
});

test('overview is limited to four concurrent computers and stops issuing queued reads when hidden', async () => {
  const pending = gate(); const calls = [];
  const clock = new Clock();
  const store = new ProviderShareStore(async (peer) => { calls.push(peer); await pending.promise; return { respondedAt: clock.now(), result: { ready: true, shares: [] } }; }, () => {}, clock);
  const devices = Array.from({ length: 10 }, (_,i) => device('pc' + i));
  store.configure('owner', true, devices); assert.equal(calls.length, 4);
  store.configure('owner', false, devices); pending.resolve(); await flush(); assert.equal(calls.length, 4);
});

test('quota polling has at most three active computers and stops taking queued targets in background', async () => {
  const pending = gate();
  const f = fixture(async ({ args, command, reply }) => {
    if (args[0]?.action === 'view') return {
      config: { members: Array.from({length: 8}, (_,i) => ({ key: 'k'+i, kind: 'device', providerId: 'provider', agentDeviceId: 'pc'+i })) },
      members: Array.from({length: 8}, (_,i) => ({ key: 'k'+i, kind: 'device', label: 'pc'+i, state: 'available' })),
    };
    if (command?.action === 'quota-account') { await pending.promise; return reply({ state: 'ready', windows: [] }); }
  });
  await open(f); assert.equal(f.calls.filter(call => call.action === 'quota-account').length, 3);
  f.store.configure('owner', false, [device('pc')]); pending.resolve(); await flush();
  assert.equal(f.calls.filter(call => call.action === 'quota-account').length, 3);
});

test('approval waits for known provider metadata even when requests are already available', async () => {
  const pending = gate();
  const f = fixture(async ({ channel }) => channel === 'maker:provider:list' ? pending.promise : undefined);
  f.share.requests = [request('applicant')]; await open(f);
  await f.store.decide(f.store.share.requests[0], 'approve');
  assert.equal(f.calls.filter(call => call.action === 'approve').length, 0);
  f.store.dispose(); pending.resolve({ providers: [] }); await flush();
});

test('returning from a newly chosen provider restores the picker and discards its secret link', async () => {
  const f = fixture(); f.store.pick('pc'); await flush();
  const reads = f.calls.filter(call => call.channel === 'maker:provider:list').length;
  f.store.open('pc', 'anthropic', 'Claude'); await flush(); await f.store.createLink();
  assert.equal(f.calls.filter(call => call.channel === 'maker:provider:list').length, reads);
  f.store.back();
  assert.equal(f.store.device, 'pc'); assert.equal(f.store.providerId, ''); assert.equal(f.store.link, null); assert.equal(f.store.catalogReady, true);
});

test('a dispatched SEND_FAILED link creation is uncertain and is never replayed', async () => {
  const f = fixture(async ({ command }) => {
    if (command?.action !== 'create-link') return undefined;
    const error = new Error('connection closed after dispatch'); error.code = 'SEND_FAILED'; error.inFlight = true; throw error;
  });
  await open(f); await f.store.createLink(); await flush();
  assert.equal(f.store.notice, 'uncertain'); assert.equal(f.store.link, null);
  assert.equal(f.calls.filter(call => call.action === 'create-link').length, 1);
});

 test('plain RPC errors and repeated IPC wrappers classify correctly', () => {
  for (const prefix of ['', '[IPC_ERROR] ', '[IPC_ERROR] [IPC_ERROR] ']) {
    assert.equal(shareError(new Error(prefix + '[CHANNEL_NOT_ALLOWED] unavailable')), 'needs_update');
    assert.equal(shareError(new Error(prefix + '[UNSUPPORTED_CAPABILITY] unavailable')), 'needs_update');
    assert.equal(shareError(new Error(prefix + '[NOT_FOUND] missing')), 'gone');
    assert.equal(shareError(new Error(prefix + '[UNAVAILABLE] unavailable')), 'not_ready');
    assert.equal(shareError(new Error(prefix + '[DEVICE_LINK_NOT_CONNECTED] unavailable')), 'not_ready');
  }
});

const unused = (letter, time = 900_000) => ({
  linkId: letter.repeat(64), createdAt: new Date(time).toISOString(), expiresAt: new Date(time + 300_000).toISOString(),
});

test('a link survives delayed or legacy listings and disappears when accepted without an approval request', async () => {
  const f = fixture();
  await open(f);
  f.share.links = [];
  await f.store.createLink(); await flush();
  assert.ok(f.store.link);
  f.share.links = [unused('a')];
  await f.clock.advance(5000);
  delete f.share.links;
  await f.clock.advance(5000);
  assert.ok(f.store.link);
  f.share.links = [];
  await f.clock.advance(5000);
  assert.equal(f.store.link, null);
});

test('link-only shares remain visible and revoke sends the link id once, ignoring stale listings', async () => {
  const f = fixture();
  f.share.links = [unused('a'), unused('b', 950_000), unused('c', 1)];
  await flush();
  assert.equal(f.store.rows(f.store.computers[0]).length, 1);
  await open(f);
  await f.store.createLink(); await flush();
  assert.deepEqual(f.store.unusedLinks().map(row => row.id), ['b'.repeat(64), 'a'.repeat(64)]);
  const id = 'a'.repeat(64);
  await Promise.all([f.store.revokeLink(id), f.store.revokeLink(id)]); await flush();
  assert.deepEqual(f.calls.filter(c => c.action === 'revoke-link').map(c => c.args[0].command), [{ action: 'revoke-link', linkId: id }]);
  assert.equal(f.store.link, null);
  assert.equal(f.store.notice, 'revoked');
  assert.deepEqual(f.store.unusedLinks().map(row => row.id), ['b'.repeat(64)]);
});

const shareMember = () => ({ memberId: 'm1', displayName: 'Amy', note: 'A', status: 'active', runningTasks: 0 });

test('member writes use the exact command, refresh state and require confirmation only for removal', async () => {
  const writes = [];
  const f = fixture(({ command, share }) => {
    if (command?.action !== 'set-member') return;
    writes.push(command);
    if (command.status === 'remove') share.members = [];
    else share.members[0].status = command.status === 'pause' ? 'paused' : 'active';
  });
  f.share.members = [shareMember()];
  await open(f);
  const member = () => f.store.share.members[0];
  await f.store.toggleMember(member()); await flush();
  assert.equal(member().status, 'paused');
  assert.equal(f.store.memberName, 'A');
  assert.equal(f.store.memberNotice, 'member_paused');
  await f.store.toggleMember(member()); await flush();
  assert.equal(member().status, 'active');
  await f.store.removeMember(member(), async () => false);
  assert.equal(writes.length, 2);
  await f.store.removeMember(member(), async () => true); await flush();
  assert.deepEqual(writes, ['pause', 'resume', 'remove'].map(status => ({ action: 'set-member', memberId: 'm1', status })));
  assert.equal(f.store.share.members.length, 0);
  assert.equal(f.store.memberNotice, 'member_removed');
});

test('an older owned list cannot restore a removed member while the next refresh is pending', async () => {
  const old = gate(), latest = gate();
  let pending;
  const f = fixture(({ command }) => {
    if (command?.action === 'owned' && pending) return pending.promise;
  });
  f.share.members = [shareMember()];
  await open(f);
  pending = old;
  const refresh = f.store.refreshDetail(); await flush();
  await f.store.removeMember(f.store.share.members[0], async () => true);
  pending = latest;
  old.resolve(f.reply({ ready: true, shares: [f.share] }));
  await refresh; await flush();
  assert.deepEqual(f.store.share.members, []);
  latest.resolve(f.reply({ ready: true, shares: [f.share] })); await flush();
  assert.equal(f.store.share.members.length, 1);
});

test('member confirmation and dispatched writes are scoped to the open share', async () => {
  const dialog = gate(), write = gate();
  const f = fixture(({ command }) => command?.action === 'set-member' ? write.promise : undefined);
  f.share.members = [shareMember()];
  await open(f);
  const removal = f.store.removeMember(f.store.share.members[0], () => dialog.promise);
  await open(f);
  dialog.resolve(true); await removal;
  assert.equal(f.calls.some(call => call.action === 'set-member'), false);
  const pause = f.store.toggleMember(f.store.share.members[0]);
  await f.store.toggleMember(f.store.share.members[0]);
  assert.equal(f.calls.filter(call => call.action === 'set-member').length, 1);
  f.store.configure('new-owner', true, [device('pc')]);
  assert.equal(f.calls.find(call => call.action === 'set-member').current(), false);
  write.resolve(f.reply({ ok: true })); await pause;
  assert.equal(f.store.memberNotice, '');
  assert.equal(f.store.share, null);
});

test('a failed or unconfirmed member write keeps the member and releases the write lock', async () => {
  let disconnected = false;
  const f = fixture(({ command, reply }) => {
    if (command?.action !== 'set-member') return;
    if (disconnected) throw Object.assign(new Error('disconnected'), { inFlight: true });
    return reply({ ok: false });
  });
  f.share.members = [shareMember()];
  await open(f);
  await f.store.removeMember(f.store.share.members[0], async () => true);
  assert.equal(f.store.memberNotice, 'failed');
  disconnected = true;
  await f.store.toggleMember(f.store.share.members[0]);
  assert.equal(f.store.memberNotice, 'uncertain');
  assert.equal(f.store.share.members[0].status, 'active');
  assert.equal(f.store.writing, false);
});

test('member actions still dispatch when presence is offline and report uncertain delivery', async () => {
  const f = fixture(({ command }) => {
    if (command?.action === 'set-member') throw new Error('[DEVICE_OFFLINE] offline')
  })
  f.share.members = [shareMember()]
  await open(f)
  f.store.configure('owner', true, [{ ...device('pc'), online: false }])
  await f.store.toggleMember(f.store.share.members[0])
  assert.equal(f.store.memberNotice, 'uncertain')
  assert.equal(f.store.share.members[0].status, 'active')
})
