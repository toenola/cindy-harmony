import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { test } from 'node:test';
import { providerShareDeepLink, PROVIDER_SHARE_LINK_TTL_MS } from '../entry/src/main/ets/core/device-link/portable/index.js';

function load(name, bindings, result) {
  const source = readFileSync(new URL('../entry/src/main/ets/' + name + '.ets', import.meta.url), 'utf8');
  const code = stripTypeScriptTypes(source.replace(/^import [\s\S]*?from '[^']+';\n/gm, '').replaceAll('export ', ''), { mode: 'transform' });
  return Function(...Object.keys(bindings), code + '\nreturn ' + result)(...Object.values(bindings));
}

const recordOrEmpty = value => value && typeof value === 'object' ? value : {};
const readStr = (row, key) => typeof row[key] === 'string' ? row[key] : '';
class ShareComputer {
  id = '';
  name = '';
}
const { ProviderShareInvitationStore } = load('core/provider-share/ProviderShareInvitationStore',
  { recordOrEmpty, readStr, ShareComputer, shareError: error => error.message }, '{ProviderShareInvitationStore}');
const { ProviderShareLinkIntent } = load('core/provider-share/ProviderShareLinkIntent',
  { PROVIDER_SHARE_LINK_TTL_MS, providerShareDeepLink, installSharingWebApis() {}, sharingParseUrl() {}, sharingQueryPairs() {} },
  '{ProviderShareLinkIntent}');

const token = 'A'.repeat(43);
const url = 'https://relay.example';
const publicLink = url + '/provider-share/join#' + token;
const schemeLink = (scheme, invitation) => scheme + '://provider-share/join?invitation=' + invitation + '&server=' + encodeURIComponent(url);

test('recognized V1 and Agent-Net invitation links normalize and remain pending only for the same owner', t => {
  t.mock.timers.enable({ apis: ['setTimeout'] });
  const receipt = { v: 2, kind: 'provider-share', invitation: token, networkId: 'net', rootPublicKey: token,
    resourceId: 'share', hostDeviceId: 'pc', region: 'global' };
  const encoded = 'an2.' + Buffer.from(JSON.stringify(receipt)).toString('base64url');
  assert.equal(providerShareDeepLink(publicLink), publicLink);
  assert.equal(providerShareDeepLink(schemeLink('cindycn', token)), publicLink + '?app=cindycn');
  assert.equal(providerShareDeepLink(schemeLink('cindydev', encoded)),
    url + '/api/agent-net/provider-share/join#' + encoded + '?app=cindydev');
  assert.equal(providerShareDeepLink(schemeLink('cindy', 'bad-token')), '');
  assert.equal(providerShareDeepLink('cindy://shared-task/join'), null);

  const intent = new ProviderShareLinkIntent();
  assert.equal(intent.receive(schemeLink('cindy', token), '', false), true);
  assert.equal(intent.takePresentation(''), true);
  assert.equal(intent.takePresentation(''), false);
  intent.updateOwner('signed-in');
  assert.equal(intent.takePresentation('signed-in'), true);
  assert.equal(intent.link, publicLink);
  intent.updateOwner('other-account');
  assert.equal(intent.take(), null);
  intent.receive(publicLink, 'other-account', true);
  assert.equal(intent.take(), '');
  intent.receive(publicLink, 'other-account', false);
  t.mock.timers.tick(PROVIDER_SHARE_LINK_TTL_MS);
  assert.equal(intent.take(), null);
});

function fixture(reply, computers = [{ id: 'pc', name: 'Computer' }]) {
  let time = Date.UTC(2026, 11, 24), timerId = 0, active = true;
  const timers = new Map(), requests = [], catalogs = [];
  const clock = {
    now: () => time,
    after(callback, delay) {
      const id = ++timerId;
      timers.set(id, { at: time + delay, callback });
      return id;
    },
    cancel: id => timers.delete(id),
  };
  const store = new ProviderShareInvitationStore({
    computers: async () => computers,
    async invoke(device, channel, args, current) {
      assert.equal(channel, 'provider-group:remote');
      assert.equal(current(), true);
      requests.push({ device, ...args[0] });
      const result = await reply(args[0], time);
      if (!current()) throw new Error('OWNER_CHANGED');
      return result;
    },
    refreshCatalog: device => catalogs.push(device),
    changed() {},
  }, clock);
  store.setForeground(true);
  store.start(publicLink, () => active);
  return {
    store, requests, catalogs, timers,
    changeOwner() { active = false; },
    advance(ms) {
      time += ms;
      for (const [id, timer] of timers) {
        if (timer.at <= time) { timers.delete(id); timer.callback(); }
      }
    },
  };
}

const preview = { status: 'preview', owner: 'Sharer', provider: 'Example' };
const tick = async () => { await Promise.resolve(); await Promise.resolve(); };

test('opening, choosing and retrying send only preview until explicit acceptance', async () => {
  const f = fixture(({ operation }) => operation === 'preview' ? preview : { status: 'approved' },
    [{ id: 'pc', name: 'Computer' }, { id: 'other', name: 'Other' }]);
  await tick();
  assert.equal(f.store.kind, 'choose');
  assert.deepEqual(f.requests, []);
  f.store.select(f.store.computers[0]);
  await tick();
  assert.equal(f.store.kind, 'preview');
  await f.store.retry();
  f.store.select(f.store.computers[0]);
  await tick();
  assert.deepEqual(f.requests.map(row => row.operation), ['preview', 'preview']);
  f.store.accept();
  f.store.accept();
  await tick();
  assert.deepEqual(f.requests.map(row => row.operation), ['preview', 'preview', 'accept']);
  assert.equal(f.store.kind, 'approved');
  assert.deepEqual(f.catalogs, ['pc']);
});

test('results from a previous account cannot show or refresh catalogs', async () => {
  let resolve;
  const accepted = new Promise(done => { resolve = done; });
  const f = fixture(({ operation }) => operation === 'preview' ? preview : accepted);
  await tick();
  f.store.accept();
  f.changeOwner();
  resolve({ status: 'approved' });
  await tick();
  assert.notEqual(f.store.kind, 'approved');
  assert.deepEqual(f.catalogs, []);
});

test('status polling pauses in background and stops after expiry or leaving the page', async () => {
  const answer = ({ operation }, time) => {
    if (operation === 'preview') return preview;
    if (operation === 'accept') return { status: 'pending', pairingCode: '1234', requestId: 'req',
      expiresAt: new Date(time - 50_000).toISOString() };
    return { status: 'pending' };
  };
  const expired = fixture(answer);
  await tick();
  expired.store.accept();
  await tick();
  assert.equal(expired.store.code, '1234');
  expired.store.setForeground(false);
  expired.advance(5000);
  assert.equal(expired.requests.length, 2);
  expired.store.setForeground(true);
  expired.advance(0);
  await tick();
  assert.deepEqual(expired.requests.at(-1), { device: 'pc', action: 'receive-share', operation: 'status', requestId: 'req' });
  expired.advance(5000);
  await tick();
  assert.equal(expired.store.kind, 'uncertain');
  assert.equal(expired.requests.length, 3);
  assert.equal(expired.timers.size, 0);

  let resolveStatus;
  const status = new Promise(resolve => { resolveStatus = resolve; });
  const closed = fixture((request, time) => request.operation === 'status' ? status : answer(request, time));
  await tick();
  closed.store.accept();
  await tick();
  closed.advance(5000);
  closed.advance(1000);
  assert.equal(closed.requests.length, 3);
  closed.store.stop();
  resolveStatus({ status: 'approved' });
  await tick();
  closed.advance(5000);
  assert.equal(closed.requests.length, 3);
  assert.deepEqual(closed.catalogs, []);
  assert.equal(closed.timers.size, 0);
});


test('retry previews the only computer once remote access is allowed again', async () => {
  const computers = [{ id: 'pc', name: 'Computer' }];
  const f = fixture(() => preview, computers);
  await tick();
  assert.equal(f.store.kind, 'preview');
  computers.pop();
  f.store.revoke('pc');
  assert.equal(f.store.kind, 'offline');
  computers.push({ id: 'pc', name: 'Computer' });
  await f.store.retry();
  assert.equal(f.store.kind, 'preview');
  assert.deepEqual(f.requests.map(row => row.operation), ['preview', 'preview']);
});

test('an approval in flight can finish in the background after the polling deadline', async () => {
  let resolveStatus;
  const status = new Promise(resolve => { resolveStatus = resolve; });
  const f = fixture(({ operation }, time) => {
    if (operation === 'preview') return preview;
    if (operation === 'accept') return { status: 'pending', pairingCode: '1234', requestId: 'req',
      expiresAt: new Date(time - 50_000).toISOString() };
    return status;
  });
  await tick();
  f.store.accept();
  await tick();
  f.advance(5000);
  assert.equal(f.requests.at(-1).operation, 'status');
  f.store.setForeground(false);
  f.advance(5001);
  resolveStatus({ status: 'approved' });
  await tick();
  assert.equal(f.store.kind, 'approved');
  assert.deepEqual(f.catalogs, ['pc']);
  assert.equal(f.requests.length, 3);
  assert.equal(f.timers.size, 0);
});
