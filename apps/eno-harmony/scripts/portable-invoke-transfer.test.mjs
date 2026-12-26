import assert from 'node:assert/strict';
import { existsSync } from 'node:fs';
import { test } from 'node:test';

const ready = existsSync(new URL('../.cache/interop/server.mjs', import.meta.url));
const skip = ready ? false : 'interop bundle missing; prepare .cache/interop as described in docs/self-hosted-relay-plan.md';
const { fixtureDecoder, fixtureRows, fixtureValue, localFixtureExchange, measureTransfers, transferChannels } =
  ready ? await import('./invoke-transfer-fixture.mjs') : {};

await test('both opted-in channels read a full gzip result, not-modified and delta', { skip }, async () => {
  for (let i = 0; i < 20; i++) await measureTransfers(localFixtureExchange(), 'host', () => {});
  const samples = new Map();
  for (let i = 0; i < 40; i++) {
    await measureTransfers(localFixtureExchange(), 'host', line => {
      const sample = JSON.parse(line);
      const list = samples.get(sample.channel) ?? [];
      list.push(sample);
      samples.set(sample.channel, list);
    });
  }
  const median = vals => vals.sort((a, b) => a - b)[Math.floor(vals.length / 2)];
  for (const list of samples.values()) {
    const result = list[0];
    result.samples = list.length;
    result.baseline.decodeMs = median(list.map(row => row.baseline.decodeMs));
    result.timings.forEach((phase, i) => { phase.decodeMs = median(list.map(row => row.timings[i].decodeMs)); });
    console.info(JSON.stringify(result));
  }
});

await test('a bad delta requests exactly one base-free read, and a late gzip reply cannot restore a cleared base', { skip }, async () => {
  const channel = transferChannels[1];
  const rows = fixtureRows(channel);
  const cache = fixtureDecoder();
  const args = [{ collectionId: 'fixture' }];
  const exchange = localFixtureExchange();
  const seed = cache.prepare('desk', channel, args, false);
  assert.deepEqual((await seed.decode(exchange({ channel, args, transfer: seed.transfer }, rows))).result, fixtureValue(channel, rows));
  for (const [peer, params] of [['other', args], ['desk', [{ collectionId: 'other' }]]]) {
    assert.equal(cache.prepare(peer, channel, params, false).transfer.ifNoneMatch, undefined);
  }
  const next = cache.prepare('desk', channel, args, false);
  rows[3].title += ' update';
  const delta = exchange({ channel, args, transfer: next.transfer }, rows);
  assert(delta.transfer?.delta);
  delta.transfer.delta.base = 'wrong';
  assert.equal((await next.decode(delta)).ok, false);
  assert.equal(next.retryWithoutBase(), true);
  const full = cache.prepare('desk', channel, args, true);
  assert.deepEqual(full.transfer, { gzip: 1 });
  assert.deepEqual((await full.decode(exchange({ channel, args, transfer: full.transfer }, rows))).result, fixtureValue(channel, rows));
  assert(!full.retryWithoutBase());
  assert.equal(cache.prepare('desk', 'maker:schedule:list-sidebar-index-runs', [], false), undefined);
  assert.equal(cache.prepare('desk', 'maker:send', [], false), undefined);

  let finish;
  const pendingCache = fixtureDecoder(() => new Promise(resolve => { finish = resolve; }));
  const late = pendingCache.prepare('desk', channel, args, false);
  const decoding = late.decode(exchange({ channel, args, transfer: late.transfer }, rows));
  pendingCache.clear();
  finish(JSON.stringify(fixtureValue(channel, rows)));
  assert.equal((await decoding).ok, true);
  assert.equal(pendingCache.prepare('desk', channel, args, false).transfer.ifNoneMatch, undefined);
});
