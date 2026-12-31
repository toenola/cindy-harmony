import { discovery } from "../../entry/src/main/ets/core/device-link/portable/discovery.js";
import './polyfill';
import { directAttachment } from './directAttachment';
import { createDirectReadWatch } from './directReadWatch';
import { uploadNativeMedia, openNativeMediaReader } from '../../../../packages/agent-net/src/nativeMedia';
import { buildAgentNetMediaKey, parseAgentNetMediaKey } from '../../../../packages/agent-net-protocol/src/index';
import { AgentNetSocket } from '../../../../packages/agent-net/src/portableSocket';
import { PortableAgentNetClient } from '../../../../packages/agent-net/src/portableClient';
import { NativeTransport } from '../../../../packages/agent-net/src/nativeTransport';
import { agentNetStunServer, certificatePayload, certificatePolicyValid, extractDateHeader, syncAgentNetClockOffset } from '../../../../packages/agent-net-protocol/src/index';
import { fromBase64Url, toBase64Url } from '../../../../packages/agent-net/src/portableBytes';
import { isIpv4Literal, resolveUdpServerCandidatesPortable } from '../../../../packages/agent-net/src/doh';
import { isUsableIpv6Candidate } from '../../../../packages/agent-net/src/types';
import { InvokeResultCache } from '../../../../packages/device-link/src/invokeTransfer';

export function createInvokeTransfers(gunzip) {
  const cache = new InvokeResultCache({
    gunzipBase64() { throw new Error('ASYNC_INVOKE_GUNZIP_REQUIRED'); },
    gunzipBase64Async: gunzip,
  });
  return {
    clear: () => cache.clear(),
    prepare(peer, channel, args, withoutBase) {
      if (channel !== 'local-db:sessions:list' && channel !== 'maker:remote-resources:list') return undefined;
      const request = cache.prepare(peer, { channel, args }, withoutBase);
      return {
        transfer: request.payload.transfer,
        decode: async result => await request.decode(result),
        retryWithoutBase: () => request.retryWithoutBase(),
      };
    },
  };
}


// Mobile's sanitizeCandidateIps (agentNetRuntime.ts): this phone's interface addresses as direct candidates.
const sanitizeCandidateIps = raw => {
  const out = [];
  const seen = new Set();
  for (const item of raw) {
    const ip = typeof item === 'string' ? item.trim().split('%')[0] : '';
    if (!ip || seen.has(ip)) continue;
    if (isIpv4Literal(ip)) {
      if (ip === '0.0.0.0' || ip.startsWith('127.') || ip.startsWith('169.254.')) continue;
      seen.add(ip); out.push(ip);
    } else if (ip.includes(':') && isUsableIpv6Candidate(ip)) {
      seen.add(ip); out.push(ip);
    }
  }
  return out;
};

export async function connect(configText, host) {
  if (typeof globalThis.URL !== 'function') globalThis.URL=class {
    constructor(value){Object.assign(this,JSON.parse(host.parseUrl(value)));}
  };
  const config = JSON.parse(configText);
  const assertCurrent = () => host.check();
  let closed = false;
  const guard = () => { if (closed) throw new Error('AGENT_NET_CLOSED'); assertCurrent(); };
  const command = input => {
    guard();
    const reply = JSON.parse(host.command(JSON.stringify(input)));
    if (!reply.ok) throw new Error(reply.code || 'AGENT_NET_ENGINE_FAILED');
    return reply.value;
  };
  const engine = {
    command: async input => command(input),
    assertCurrent: guard,
    destroy: async () => host.destroy()
  };
  const identity = command({op:'identity'});
  const verifyCertificate = (root, certificate, now = Date.now()) => certificatePolicyValid(certificate, now)
    && command({op:'verify', key:root, text:certificatePayload(certificate), signature:certificate.signature}) === true;
  const sockets = new Set();
  const createWebSocket = (url, headers) => {
    const ws = {readyState:0, bufferedAmount:0, binaryType:'arraybuffer', onmessage:null, onerror:null, onclose:null,
      send(data) { guard(); wire.send(typeof data === 'string' ? data : toBase64Url(data), typeof data !== 'string'); },
      close() { sockets.delete(wire); wire.close(); }};
    const wire = host.socket(url, JSON.stringify(headers), {
      open() { ws.readyState=1; },
      message(data,binary) { if(!closed) ws.onmessage?.({data:binary ? fromBase64Url(data).buffer : data}); },
      error(status) { ws.onerror?.({message: status === 401 || status === 403 ? 'HTTP ' + status : 'AGENT_NET_NETWORK_ERROR'}); },
      close(code) { ws.readyState=3; ws.onclose?.({code}); }
    });
    sockets.add(wire);
    return ws;
  };
  const fetch = async (url, init={}) => {
    guard();
    if (init.signal?.aborted) throw new Error('AGENT_NET_CANCELLED');
    const binary=init.body instanceof Uint8Array;
    const result=JSON.parse(await host.binaryRequest(url,init.method||'GET',JSON.stringify(init.headers||{}),
      binary?toBase64Url(init.body):(init.body||''),binary));
    guard();
    const bytes=fromBase64Url(result.body);
    return {ok:result.status>=200&&result.status<300,status:result.status,
      headers:{get(name){const key=Object.keys(result.headers||{}).find(k=>k.toLowerCase()===name.toLowerCase());return key?result.headers[key]:null}},
      json:async()=>JSON.parse(new TextDecoder().decode(bytes)),
      arrayBuffer:async()=>bytes.buffer};

  };
  const client = new PortableAgentNetClient(config.baseUrl, {
    identity,
    sign:async text=>command({op:'sign',text}),
    random:async()=>command({op:'random'})
  }, config.certificate, config.rootPublicKey, {
    assertCurrent:guard,
    sha256:bytes=>host.sha256(toBase64Url(bytes)),
    verifyCertificate, createWebSocket, fetch,
    ownerPinnedHttp:true,
    relayUdpEnabled:()=>true
  });
  let transport;
  let socket;
  let relayRetrying = false;
  const reachability = () => host.reachabilityChanged?.();
  try {
    socket = await AgentNetSocket.openWithBindings({
      client,userId:config.accountId,assertCurrent:guard,lanDiscovery:!!host.createLan,
      onIdentityRefused: reason => { host.identityRefused?.(reason); },
      onRelayConnected: () => { relayRetrying = false; host.relayConnected?.(); reachability(); },
      onRelayConnectFailed: () => { relayRetrying = true; reachability(); },
      onPeerDialSlow: reachability,
      onPeerDial: reachability,
      onPathChanged: reachability,
      bindings: {
        createDiscovery: (options) => discovery(options, command, guard, host.createLan),
        verifyCertificate,
        // Mobile's createTransport with Agent-Net on (agentNetRuntime.ts): the enhanced transport with UDP, and the relay's
        // UDP server once /api/agent-net/info names it; until then, and whenever UDP fails, datagrams stay on the WebSocket.
        createTransport: async options => {
          transport = await NativeTransport.create(engine, {
            ...options,
            resolveUdpServerCandidates: server => resolveUdpServerCandidatesPortable(server, {
              systemLookup: async address => (await host.resolveRelayAddresses(address))[0] ?? null,
              systemLookupAll: address => host.resolveRelayAddresses(address),
            }),
          },
            async () => sanitizeCandidateIps(JSON.parse(await host.localAddresses())),true);
          const created = transport;
          if (created.supports('stun') || created.supports('relay-udp-v2')) {
            void host.request(config.baseUrl + '/api/agent-net/info', 'GET', '{}', '').then(text => {
              guard();
              const reply = JSON.parse(text);
              syncAgentNetClockOffset(config.baseUrl, extractDateHeader(reply.headers));
              const server = reply.status === 200 && reply.body
                ? agentNetStunServer(config.baseUrl, JSON.parse(reply.body)) : null;
              if (server) return created.configureUdpServer(server);
            }).catch(() => undefined);
          }
          return created;
        }
      }
    });
    const directReads = createDirectReadWatch(
      deviceId => socket.pathTo(deviceId),
      deviceId => socket.directStalled(deviceId),
    );
    socket.on('message', event => host.message(typeof event === 'string' ? event : event.toString()));
    socket.on('close', code => { directReads.clear(); host.close(code || 1006); });
    socket.on('error', ()=>host.error());
    return {
      watchRead: directReads.watchRead,
      isSlow(deviceId) {
        if (closed || !socket.knowsPeer(deviceId) || socket.pathTo(deviceId) !== null) return false;
        return socket.isRetryingPeer(deviceId) || (relayRetrying && !socket.relayConnected() && socket.supports(deviceId));
      },
      peerSnapshot(deviceId) {
        const snapshot = closed ? null : socket.peerSnapshot(deviceId, 'passive');
        return snapshot ? { path: snapshot.path, rttMs: snapshot.rttMs } : null;
      },
      send(text, beforeSend) {
        guard();
        if (!beforeSend) return socket.send(text);
        beforeSend();
        socket.sendGuarded(text, { replacement: null, isAuthorized: () => {
          try { guard(); beforeSend(); return true; } catch { return false; }
        }});
      },
      async direct(device, bytes, originalName, mimeType, sha256, invoke, current, progress) {
        guard();
        return directAttachment(socket, device, bytes, { size: bytes.length, originalName, mimeType, sha256 },
          (request, check) => invoke(device, request, () => { guard(); check(); }), current, progress,
          (path, code) => host.attachmentRoute?.(path, code));
      },
      // Mobile's notifyMobileAgentNetNetworkChanged (agentNetRuntime.ts): a route change (lost and back, Wi-Fi <-> cellular) also
      // replaces the relay connection; both gather this phone's candidates again.
      networkChanged(routeChanged) {guard();if(routeChanged)socket.replaceRelayConnection();else socket.networkChanged({ resetWebRtcBackoff: false });},
      async upload(deviceId,encoded,contentType,sha256,current,onProgress) {
        const check = () => { guard(); current(); };
        check();
        const bytes=fromBase64Url(encoded);
        if(bytes.length>30*1024*1024)throw new Error('ATTACHMENT_TOO_LARGE');
        const directory=await client.directory();check();
        const recipient=directory.find(item=>item.certificate.deviceId===deviceId);
        if(!recipient)throw new Error('AGENT_NET_MEDIA_PEER_UNAVAILABLE');
        const result=await uploadNativeMedia(client,engine,deviceId,recipient.certificate.transportKey,bytes.length,
          async(offset,length)=>bytes.slice(offset,offset+length),{assertCurrent:check,onProgress});
        check();
        if (result.sha256 !== sha256) throw new Error('INVALID_MEDIA_HASH');
        return buildAgentNetMediaKey({slot:config.relayId,networkId:config.certificate.networkId,id:result.id,headerSha256:result.headerSha256,contentType});
      },
      async download(key) {
        guard();
        const ref=parseAgentNetMediaKey(key);
        if(!ref||ref.slot!==config.relayId||ref.networkId!==config.certificate.networkId||ref.grantId||ref.sharedTask)
          throw new Error('AGENT_NET_MEDIA_SCOPE_MISMATCH');
        const reader=await openNativeMediaReader(client,engine,ref.id,ref.headerSha256,{assertCurrent:guard});
        try{
          if(reader.size>30*1024*1024)throw new Error('ATTACHMENT_TOO_LARGE');
          const output=new Uint8Array(reader.size);
          await reader.read(0,reader.size-1,async(bytes,offset)=>{output.set(bytes,offset);});
          guard();return 'data:'+ref.contentType+';base64,'+toBase64Url(output).replace(/-/g,'+').replace(/_/g,'/');
        }finally{await reader.close();}
      },
      async deleteMedia(key) {
        const ref=parseAgentNetMediaKey(key);
        if(!ref||ref.slot!==config.relayId||ref.networkId!==config.certificate.networkId)throw new Error('AGENT_NET_MEDIA_SCOPE_MISMATCH');
        await client.request('DELETE','/media/'+encodeURIComponent(ref.id));
      },
      close() {if(closed)return;directReads.clear();socket.close();sockets.forEach(wire=>wire.close());sockets.clear();host.destroy();closed=true;},
      async request(method,resource,body){guard();return JSON.stringify(await client.request(method,resource,body?JSON.parse(body):undefined));},
      async directory() {guard();const devices=await client.directory();return JSON.stringify(devices);}
    };
  } catch(error) {
    socket?.close();sockets.forEach(wire=>wire.close());sockets.clear();await engine.destroy();closed=true;throw error;
  }
}

// Shared account-directory parsers keep Harmony's invitation rules identical to Mobile.
export { parseRelayAccountOffers, parseRelayAccountJoinBoard, serializeRelayAccountJoinBoard }
  from '../../../../packages/device-link/src/relayAccountDirectory';
import {parseRelayAccountOffers,parseRelayAccountJoinBoard,serializeRelayAccountJoinBoard} from '../../../../packages/device-link/src/relayAccountDirectory';
export function accountOffers(value){return JSON.stringify(parseRelayAccountOffers(JSON.parse(value)))}
export function accountBoard(value,now){return JSON.stringify(parseRelayAccountJoinBoard(JSON.parse(value),now))}
export function editAccountBoard(value,now,deviceId,requestId,request){
 const board=parseRelayAccountJoinBoard(JSON.parse(value),now);
 if(request){board.requests[deviceId]=JSON.parse(request);delete board.invites[deviceId]}
 else {if(board.requests[deviceId]?.requestId===requestId)delete board.requests[deviceId];if(board.invites[deviceId]?.requestId===requestId)delete board.invites[deviceId]}
 return JSON.stringify(serializeRelayAccountJoinBoard(board));
}
// Account-directory parsing runs before any Agent-Net connection exists.
export function installUrlParser(parse, query) {
  if (typeof globalThis.URLSearchParams !== 'function') globalThis.URLSearchParams = class {
    constructor(value) { this.values = JSON.parse(query(String(value))); }
    get(key) { return Object.prototype.hasOwnProperty.call(this.values, key) ? this.values[key] : null; }
  };
  if (typeof globalThis.URL !== 'function') globalThis.URL = class {
    constructor(value) { Object.assign(this, JSON.parse(parse(value))); }
  };
}

import { CONTROLLER_COALESCIBLE_LISTING_CHANNELS, normalizeRemoteListingArgsKey } from '../../../../packages/device-link/src/invokePolicy';
export { isControllerCoalescibleListingChannel, resolveInvokePriority, isViewPackageBlockRequest } from '../../../../packages/device-link/src/invokePolicy';

export function listingFlightKey(channel: string, args: unknown[]): string {
  const normalized = normalizeRemoteListingArgsKey(channel, args, { allowedChannels: CONTROLLER_COALESCIBLE_LISTING_CHANNELS });
  return normalized && !normalized.fresh ? normalized.key : '';
}

export { providerGroupCoolingModel } from '../../../../packages/maker-shared/src/errorRedaction';

import { buildProviderShareLink, parseProviderShareInvitationIntent, parseProviderShareLink, PROVIDER_SHARE_LINK_TTL_MS }
  from '../../../../packages/device-link/src/providerShareInvitation';
import { buildAgentNetSharingInvitation, parseAgentNetSharingInvitation } from '../../../../packages/agent-net/src/sharingInvitation';
export { PROVIDER_SHARE_LINK_TTL_MS };

export function providerShareDeepLink(input: string): string | null {
  try {
    const url = new URL(input);
    const custom = ['cindy:', 'cindycn:', 'cindydev:'].includes(url.protocol);
    const web = url.protocol === 'https:' || url.protocol === 'http:';
    if (!(custom && url.host === 'provider-share') && !(web && url.pathname.endsWith('/provider-share/join'))) return null;
    const app = url.protocol === 'cindycn:' || input.endsWith('?app=cindycn') ? 'cindycn'
      : url.protocol === 'cindydev:' || input.endsWith('?app=cindydev') ? 'cindydev' : 'cindy';
    const encrypted = parseAgentNetSharingInvitation(input, 'provider-share');
    if (encrypted) return buildAgentNetSharingInvitation(encrypted.receipt, encrypted.server, app);
    const parsed = custom ? parseProviderShareInvitationIntent(input) : parseProviderShareLink(input);
    return parsed ? buildProviderShareLink(parsed.invitation, parsed.server, app) : '';
  } catch {
    return null;
  }
}
