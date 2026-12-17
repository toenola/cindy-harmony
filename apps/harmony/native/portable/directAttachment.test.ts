import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { directAttachment } from './directAttachment';
import { sharedTaskHostPeer } from '../../../../packages/device-link/src/sharedTaskPeer';

const id = 'ab'.repeat(18);
const bytes = Buffer.alloc(1024 * 1024 + 1, 255);
const metadata = { size: bytes.length, sha256: createHash('sha256').update(bytes).digest('hex'), originalName: 'a.pdf', mimeType: 'application/pdf' };
function upload(mode = '', peer = 'pc') {
  let path = mode === 'relay' ? 'relay' : 'direct';
  let active = true;
  const calls: string[] = [], progress: number[] = [], received: Buffer[] = [];
  const socket = { supports: () => mode !== 'revoked', pathTo: () => path };
  const run = directAttachment(socket, peer, bytes, metadata, async (request, guard) => {
    const op = request.payload ? JSON.parse(request.payload).args[0].request.op : request.action;
    if (op === 'write') {
      if (mode === 'switch') path = 'relay';
      if (mode === 'cancel') active = false;
    }
    guard(); calls.push(op);
    if (op === 'caps') return { version: 1, attachments: true, streamTransport: mode !== 'old', streamAttachments: true, maxBytes: mode === 'small' ? 1 : bytes.length };
    if (op === 'stream-open') return { connection: id };
    if (op === 'write') received.push(Buffer.from(request.body, 'base64'));
    return JSON.stringify({ ok: op !== mode, result: { ticket: id } });
  }, () => { if (!active) throw new Error('cancelled'); }, n => progress.push(n));
  return { calls, progress, received, run };
}
test('direct chunks preserve metadata, canonical bytes and acknowledged progress', async () => {
  const attempt = upload();
  assert.deepEqual(JSON.parse(decodeURIComponent((await attempt.run).split('://')[1])), { ...metadata, ticket: id });
  assert.deepEqual(Buffer.concat(attempt.received), bytes);
  assert.deepEqual(attempt.progress, [1024 * 1024, bytes.length]);
  assert.deepEqual(attempt.calls, ['caps', 'stream-open', 'begin', 'write', 'write', 'finish', 'close']);
});
test('unsupported links never send data and scoped tasks cannot enter owned fallback', async () => {
  for (const mode of ['relay', 'revoked', 'old', 'small']) {
    const attempt = upload(mode); assert.equal(await attempt.run, ''); assert.ok(!attempt.calls.includes('stream-open'));
  }
  await assert.rejects(upload('', sharedTaskHostPeer('task', 'pc')).run, /INVALID_PEER_ATTACHMENT/);
});
test('path loss at dispatch and rejected finish clean tickets and permit fallback', async () => {
  for (const mode of ['switch', 'finish']) {
    const attempt = upload(mode); assert.equal(await attempt.run, '');
    assert.deepEqual(attempt.calls.slice(-2), ['cancel', 'close']);
    if (mode === 'switch') assert.equal(attempt.received.length, 0);
  }
});
test('cancellation during dispatch blocks queued data and fallback', async () => {
  const attempt = upload('cancel'); await assert.rejects(attempt.run, /cancelled/);
  assert.deepEqual(attempt.calls, ['caps', 'stream-open', 'begin', 'cancel', 'close']);
});
