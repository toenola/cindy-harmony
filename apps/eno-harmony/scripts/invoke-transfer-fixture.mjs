import assert from 'node:assert/strict';
import { createHash, randomUUID } from 'node:crypto';
import { performance } from 'node:perf_hooks';
import { gzipSync, gunzipSync } from 'node:zlib';
import { encodeInvokeResultTransfer, InboundInvokeTransferOptions, InvokeDeltaBases } from '../.cache/interop/server.mjs';
import { createInvokeTransfers } from '../entry/src/main/ets/core/device-link/portable/index.js';

export const transferChannels = ['local-db:sessions:list', 'maker:remote-resources:list'];

export const fixtureRows = channel => Array.from({ length: 160 }, (_, i) => ({
  id: 'row-' + i,
  title: (channel === transferChannels[0] ? '任务 ' : '资源 ') + i,
  preview: createHash('sha256').update('fixture/' + i).digest('hex').repeat(3),
}));

export const fixtureValue = (channel, rows) => channel === transferChannels[0] ? rows : { items: rows };

const contentTag = text => createHash('sha256').update(text).digest('base64url');
const gunzip = async (encoded, maxChars) => {
  const value = gunzipSync(Buffer.from(encoded, 'base64'), { maxOutputLength: maxChars * 3 }).toString('utf8');
  assert(value.length <= maxChars);
  return value;
};

export function fixtureEncoder() {
  const inbound = new InboundInvokeTransferOptions();
  const bases = new InvokeDeltaBases();
  return (frame, value) => {
    inbound.record(frame.src, frame.id, frame.payload);
    const options = inbound.get(frame.src, frame.id);
    if (!options) return { ok: true, result: value };
    return encodeInvokeResultTransfer(options, { ok: true, result: value }, {
      contentTag,
      gzipBase64: text => gzipSync(text).toString('base64'),
    }, { src: frame.src, bases });
  };
}

export function fixtureDecoder(decode = gunzip) {
  return createInvokeTransfers(decode);
}

export async function measureTransfers(exchange, label, output = console.info) {
  for (const channel of transferChannels) {
    const rows = fixtureRows(channel);
    const args = channel === transferChannels[0] ? [160, 'active'] : [{ collectionId: 'fixture' }];
    const cache = fixtureDecoder();
    const timings = [];
    const size = payload => Buffer.byteLength(JSON.stringify(payload));
    const legacy = await exchange({ channel, args }, rows);
    assert.equal(legacy.transfer, undefined);
    assert.deepEqual(legacy.result, fixtureValue(channel, rows));
    const baseline = JSON.stringify(legacy);
    const before = performance.now();
    JSON.parse(baseline);
    const baselineMs = performance.now() - before;
    for (const expected of ['gzip', 'notModified', 'delta']) {
      if (expected === 'delta') rows[3].title += ' 更新';
      const operation = cache.prepare('desktop', channel, args, false);
      const response = await exchange({ channel, args, transfer: operation.transfer }, rows);
      const t = performance.now();
      assert.deepEqual((await operation.decode(response)).result, fixtureValue(channel, rows));
      const elapsed = performance.now() - t;
      assert(response.transfer?.[expected === 'gzip' ? 'gzipBase64' : expected]);
      assert.equal(operation.retryWithoutBase(), false);
      timings.push({ phase: expected, requests: 1, replyBytes: size(response), decodeMs: +elapsed.toFixed(3) });
    }
    output(JSON.stringify({ label, channel, baseline: { requests: 1, replyBytes: Buffer.byteLength(baseline), decodeMs: +baselineMs.toFixed(3) }, timings }));
  }
}

export function localFixtureExchange() {
  const encode = fixtureEncoder();
  return (payload, rows) => encode({ src: 'phone', id: randomUUID(), payload }, fixtureValue(payload.channel, rows));
}
