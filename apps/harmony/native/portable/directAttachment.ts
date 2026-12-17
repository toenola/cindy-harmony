import { uploadPeerAttachment, canSendPeerAttachment } from '../../../../packages/device-link/src/peerAttachment';
import { FILE_PEER_CHANNEL } from '../../../../packages/device-link/src/filePeer';
import { isScopedPeer } from '../../../../packages/device-link/src/protocol';
import { toBase64Url } from '../../../../packages/agent-net/src/portableBytes';

export async function directAttachment(socket, device, bytes, metadata, invoke, current, progress,
    diagnose: (path: 'direct' | 'fallback', code: string) => void = () => {}) {
  if (!device || isScopedPeer(device) || device.startsWith('guest:') || bytes.length !== metadata.size ||
      !bytes.length || bytes.length > 30 * 1024 * 1024 || !/^[a-f0-9]{64}$/.test(metadata.sha256)) {
    throw new Error('INVALID_PEER_ATTACHMENT');
  }
  let active = true;
  const encrypted = () => socket.supports(device) && socket.pathTo(device) !== null;
  const check = () => {
    current();
    if (!active || !encrypted() || socket.pathTo(device) !== 'direct') throw new Error('FILE_PEER_UNAVAILABLE');
  };
  const cleanup = () => {
    if (!encrypted()) throw new Error('FILE_PEER_UNAVAILABLE');
  };
  const call = async (request, guard = check) => {
    guard();
    return invoke(request, guard);
  };
  const fallback = (code: string) => {
    current();
    diagnose('fallback', code);
    return '';
  };
  let connection;
  try {
    check();
    const caps = await call({ action: 'caps' });
    if (caps?.version !== 1 || caps.streamTransport !== true || caps.attachments !== true ||
        !canSendPeerAttachment(caps, bytes.length) || (caps.maxBytes !== undefined &&
          (!Number.isSafeInteger(caps.maxBytes) || caps.maxBytes < bytes.length))) return fallback('FILE_PEER_UNSUPPORTED');
    const opened = await call({ action: 'stream-open' });
    if (typeof opened?.connection !== 'string' || !/^[a-f0-9-]{36}$/.test(opened.connection)) return fallback('FILE_PEER_ANSWER');
    connection = opened.connection;
    const result = await uploadPeerAttachment(metadata, async (offset, length) => {
      check();
      const data = toBase64Url(bytes.subarray(offset, offset + length)).replace(/-/g, '+').replace(/_/g, '/');
      return data + '='.repeat((4 - data.length % 4) % 4);
    }, async (request, timeoutMs, body) => {
      const payload = JSON.stringify({ channel: FILE_PEER_CHANNEL, args: [{ action: 'attachment', connection, request }] });
      const raw = await call({ action: 'stream-rpc', connection, payload, timeoutMs, body }, request.op === 'cancel' ? cleanup : check);
      const reply = JSON.parse(raw);
      if (reply?.ok !== true) throw new Error('FILE_PEER_UPLOAD');
      return reply.result;
    }, check, loaded => { check(); progress(loaded, bytes.length); }, caps.streamAttachments === true);
    diagnose('direct', 'OK');
    return result;
  } catch (error) {
    const code = (error as { code?: string })?.code ?? (error instanceof Error ? error.message : '');
    return fallback(['FILE_PEER_UNAVAILABLE', 'FILE_PEER_UPLOAD', 'INVALID_PEER_ATTACHMENT',
      'FILE_PEER_EXPIRED', 'ACCESS_REVOKED', 'INVOKE_TIMEOUT'].includes(code) ? code : 'FILE_PEER_RPC_FAILED');
  } finally {
    active = false;
    if (connection) void call({ action: 'close', connection }, cleanup).catch(() => {});
  }
}
