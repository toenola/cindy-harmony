import { AgentNetOpenDiagnostics, AgentNetOpenStep } from './AgentNetOpenDiagnostics';
import { NativeLan } from './portable/discovery';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { webSocket, http, connection } from '@kit.NetworkKit';
import { util, url } from '@kit.ArkTS';
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { connect, BinaryResponse, Connection, PeerSnapshot, PortableHost, WireCallbacks, WireSocket } from './portable/index';
import { WsAdapter, WsCallbacks, WsMessage } from '../../network/WsAdapter';
import { HarmonyHttp, HttpMethod } from '../../network/HarmonyHttp';
import { AgentNetEngine, AgentNetEngineOptions } from './AgentNetEngine';
import { base64Url } from './AgentNetPairing';

const agentNetOpenDiagnostics = new AgentNetOpenDiagnostics();

function networkBearerLabel(bearer: connection.NetBearType): string {
  switch (bearer) {
    case connection.NetBearType.BEARER_WIFI: return 'wifi';
    case connection.NetBearType.BEARER_CELLULAR: return 'cellular';
    case connection.NetBearType.BEARER_ETHERNET: return 'ethernet';
    case connection.NetBearType.BEARER_BLUETOOTH: return 'bluetooth';
    case connection.NetBearType.BEARER_VPN: return 'vpn';
    default: return 'other';
  }
}

async function logAgentNetOpenAttempt(attempt: number, foregroundMs: number): Promise<void> {
  let defaultNetwork = 'unknown';
  let bearer = 'unknown';
  try {
    const handle = await connection.getDefaultNet();
    defaultNetwork = handle.netId > 0 ? 'present' : 'absent';
    if (handle.netId > 0) {
      const capabilities = await connection.getNetCapabilities(handle);
      bearer = networkBearerLabel(capabilities.bearerTypes[0]);
    } else {
      bearer = 'none';
    }
  } catch (_) { bearer = 'unknown'; }
  hilog.info(0, 'CindyRelay', 'agent-net open attempt attempt=%{public}d foregroundMs=%{public}d defaultNetwork=%{public}s bearer=%{public}s',
    attempt, foregroundMs, defaultNetwork, bearer);
}

function logAgentNetOpenFailure(attempt: number, step: AgentNetOpenStep, error: Object): void {
  try {
    const failure = agentNetOpenDiagnostics.failure(step, error, Date.now());
    if (!failure) return;
    hilog.warn(0, 'CindyRelay', 'agent-net open failed attempt=%{public}d stage=%{public}s operation=%{public}s name=%{public}s businessError=%{public}s code=%{public}d errorCode=%{public}s',
      attempt, failure.stage, failure.operation, failure.name, String(failure.businessError), failure.code, failure.errorCode);
  } catch (_) {}
}

export class AgentNetSocketConfig {
  baseUrl: string = '';
  name: string = '';
  accountId: string = '';
  rootPublicKey: string = '';
  certificate: Record<string, Object> = {};
  seed: string = '';
  relayId: string = '';
  deviceId: string = '';
}
class NetworkState {
  connected: boolean = false;
  type: number = -1;
  reachable: boolean = false;
}
class AgentNetMessage implements WsMessage {
  private text: string;
  constructor(text: string) { this.text = text; }
  toString(): string { return this.text; }
}
class AgentNetWire implements WireSocket {
  private socket: webSocket.WebSocket = webSocket.createWebSocket();
  private active: boolean = true;
  constructor(address: string, headers: string, callbacks: WireCallbacks) {
    // As a browser WebSocket: a socket that reports an error is already closed. The uplink only reconnects on its close,
    // and closing it from the error handler makes this wire inactive before the native close event arrives.
    const fail = (status: number): void => {
      if (!this.active) return;
      this.active = false;
      callbacks.error(status);
      callbacks.close(1006);
    };
    this.socket.on('open', (error: BusinessError) => {
      if (this.active) { if (error) fail(0); else callbacks.open(); }
    });
    this.socket.on('message', (_error: BusinessError, data: string | ArrayBuffer) => {
      if (!this.active) return;
      if (_error) { fail(0); return; }
      callbacks.message(typeof data === 'string' ? data : base64Url(new Uint8Array(data)), typeof data !== 'string');
    });
    this.socket.on('error', (error: BusinessError): void => { fail(Number((error as Object as BusinessError<string>).data ?? '0')); });
    this.socket.on('close', (_error: BusinessError, result: webSocket.CloseResult) => {
      if (!this.active) return;
      this.active = false;
      callbacks.close(result.code);
    });
    const options: webSocket.WebSocketRequestOptions = {
      header: JSON.parse(headers) as Record<string, string>,
    };
    void this.socket.connect(address, options).catch((): void => { fail(0); });
  }
  send(data: string, binary: boolean): void {
    const decoded = binary ? new util.Base64Helper().decodeSync(
      data.replace(/-/g, '+').replace(/_/g, '/') + '='.repeat((4 - data.length % 4) % 4)) : undefined;
    void this.socket.send(decoded ? decoded.buffer as ArrayBuffer : data).catch(() => {});
  }
  close(): void {
    this.active = false;
    void this.socket.close().catch(() => {});
  }
}

export class AgentNetSocket implements WsAdapter, PortableHost {
  createLan?: () => NativeLan;
  private config: AgentNetSocketConfig;
  private guard: () => void;
  private readonly lastForegroundAt: () => number;
  private openStep: AgentNetOpenStep = AgentNetOpenStep.Prepare;
  private callbacks: WsCallbacks = new WsCallbacks();
  private connection: Connection | undefined;
  private engine: AgentNetEngine | undefined;
  private active: boolean = true;
  private network: connection.NetConnection | undefined;
  private previousNetwork: NetworkState | undefined;
  private lastConnectedType: number | undefined;
  private networkPathChanged: boolean = false;
  private networkRevision: number = 0;
  private readonly onIdentityState: (reason: string) => void;
  private onLocalNetworkChanged: (unavailable: boolean) => void;

  constructor(config: AgentNetSocketConfig, guard: () => void,
    onLocalNetworkChanged: (unavailable: boolean) => void = () => {},
    onIdentityState: (reason: string) => void = (_reason: string): void => {},
    lastForegroundAt: () => number = (): number => -1) {
    this.config = config;
    this.guard = guard;
    this.onLocalNetworkChanged = onLocalNetworkChanged;
    this.onIdentityState = onIdentityState;
    this.lastForegroundAt = lastForegroundAt;
  }
  setCallbacks(callbacks: WsCallbacks): void { this.callbacks = callbacks; }
  connect(_url: string, _headers: Record<string, string>): void {
    const attempt = agentNetOpenDiagnostics.begin();
    const foregroundAt = this.lastForegroundAt();
    void logAgentNetOpenAttempt(attempt, foregroundAt < 0 ? -1 : Math.max(0, Date.now() - foregroundAt));
    void this.open(attempt).catch((error: Object) => {
      if (this.active) {
        logAgentNetOpenFailure(attempt, this.openStep, error);
        this.destroy();
        this.callbacks.onError(new Error('AGENT_NET_CONNECTION_FAILED'));
      }
    });
  }
  private async open(attempt: number): Promise<void> {
    this.openStep = AgentNetOpenStep.Prepare;
    this.check();
    const options = new AgentNetEngineOptions();
    options.seed = this.config.seed;
    options.context = this.config.relayId;
    options.deviceId = this.config.deviceId;
    // Mobile's transport engine with Agent-Net on (agentNetIdentity.ts newTransportEngine): its own UDP socket carries the
    // relay's UDP path and direct paths, so relayed packets and acknowledgements no longer pass through this thread.
    options.udp = true;
    options.enhancedTransport = true;
    this.openStep = AgentNetOpenStep.NativeEngine;
    this.engine = await AgentNetEngine.create(options, () => this.check());
    this.openStep = AgentNetOpenStep.PortableHandshake;
    const connection = await connect(JSON.stringify(this.config), this);
    this.openStep = AgentNetOpenStep.NotifyOpen;
    try {
      this.check();
      this.connection = connection;
      this.callbacks.onOpen();
      this.openStep = AgentNetOpenStep.NetworkObserver;
      this.watchNetwork(attempt);
    } catch (error) {
      if (this.active) logAgentNetOpenFailure(attempt, this.openStep, error);
      connection.close();
    }
  }
  /** The phone's default network, as Mobile's network listener (DeviceLinkContext.tsx onNetworkState) reads it. */
  private watchNetwork(attempt: number): void {
    const network = connection.createNetConnection();
    // As Mobile's networkRevision: a capability read that a later event overtook is not applied.
    network.on('netAvailable', (handle: connection.NetHandle): void => {
      const revision = ++this.networkRevision;
      void connection.getNetCapabilities(handle).then((capabilities: connection.NetCapabilities): void => {
        if (revision === this.networkRevision) this.networkState(true, capabilities);
      }).catch((): void => undefined);
    });
    network.on('netCapabilitiesChange', (info: connection.NetCapabilityInfo): void => {
      this.networkRevision += 1;
      this.networkState(true, info.netCap);
    });
    network.on('netLost', (): void => {
      this.networkRevision += 1;
      this.networkState(false, undefined);
    });
    network.register((error: BusinessError): void => {
      if (this.active && error) logAgentNetOpenFailure(attempt, AgentNetOpenStep.NetworkObserver, error);
    });
    this.network = network;
  }
  /**
   * Mobile's onNetworkState and recoverNetwork, the Agent-Net part: a change of network type, connectivity or reachability
   * gathers candidates again; losing the network or a new type (Wi-Fi <-> cellular) also replaces the relay connection.
   */
  private networkState(connected: boolean, capabilities: connection.NetCapabilities | undefined): void {
    if (!this.active || this.network === undefined) return;
    const next = new NetworkState();
    next.connected = connected;
    next.type = capabilities?.bearerTypes[0] ?? -1;
    next.reachable = capabilities?.networkCap?.includes(connection.NetCap.NET_CAPABILITY_VALIDATED) === true;
    const previous = this.previousNetwork;
    const urgent = previous !== undefined && (previous.type !== next.type || previous.connected !== next.connected
      || previous.reachable !== next.reachable);
    this.previousNetwork = next;
    if (previous?.connected !== connected) this.onLocalNetworkChanged(!connected);
    if (!connected) this.networkPathChanged = true;
    else if (next.type !== -1) {
      if (this.lastConnectedType !== undefined && this.lastConnectedType !== next.type) this.networkPathChanged = true;
      this.lastConnectedType = next.type;
    }
    if (!connected) return;
    const routeChanged = this.networkPathChanged;
    this.networkPathChanged = false;
    if (!urgent && !routeChanged) return;
    // An event racing the connection's close finds it closed: nothing to tell.
    try { this.connection?.networkChanged(routeChanged); } catch (_error) { return; }
  }
  check(): void {
    this.guard();
    if (!this.active) throw new Error('AGENT_NET_CONNECTION_CLOSED');
  }
  command(input: string): string {
    this.check();
    if (!this.engine) throw new Error('AGENT_NET_ENGINE_REQUIRED');
    return this.engine.command(input);
  }
  destroy(): void { this.engine?.close(); this.engine = undefined; }
  parseUrl(value: string): string {
    const parsed = url.URL.parseURL(value);
    const properties: Record<string, string> = {
      'protocol': parsed.protocol, 'hostname': parsed.hostname, 'host': parsed.host,
      'username': parsed.username, 'password': parsed.password, 'search': parsed.search,
      'hash': parsed.hash, 'pathname': parsed.pathname, 'href': parsed.href, 'origin': parsed.origin,
    };
    return JSON.stringify(properties);
  }
  sha256(bytes: Uint8Array): string {
    this.check();
    const md = cryptoFramework.createMd('SHA256');
    if (bytes.length) md.updateSync({ data: bytes });
    return base64Url(md.digestSync().data);
  }
  binaryRequest(address: string, method: string, headers: string, body: string | Uint8Array): Promise<BinaryResponse> {
    this.check();
    if (!address.startsWith(this.config.baseUrl + '/api/agent-net/')
      || !['GET', 'POST', 'PUT', 'DELETE', 'PATCH'].includes(method)) {
      return Promise.reject(new Error('AGENT_NET_ORIGIN_MISMATCH'));
    }
    return new Promise<BinaryResponse>((resolve, reject) => {
      const request = http.createHttp();
      const options: http.HttpRequestOptions = {
        method: method as http.RequestMethod,
        header: JSON.parse(headers) as Record<string, string>,
        expectDataType: http.HttpDataType.ARRAY_BUFFER,
        maxRedirects: 0, connectTimeout: 15000, readTimeout: 60000,
        maxLimit: 32 * 1024 * 1024,
      };
      if (body) options.extraData = typeof body === 'string' ? body : body.buffer as ArrayBuffer;
      request.request(address, options, (error: BusinessError, result: http.HttpResponse) => {
        request.destroy();
        try {
          this.check();
          if (error) { reject(new Error('AGENT_NET_NETWORK_ERROR')); return; }
          const responseHeaders: Record<string, string> = {};
          const original = result.header as Record<string, Object>;
          Object.keys(original).forEach((key: string) => { responseHeaders[key] = String(original[key]); });
          let bytes: ArrayBuffer;
          if (result.result instanceof ArrayBuffer) {
            bytes = result.result;
          } else {
            const text = new util.TextEncoder().encodeInto(String(result.result));
            bytes = text.buffer.slice(text.byteOffset, text.byteOffset + text.byteLength) as ArrayBuffer;
          }
          resolve({ status: result.responseCode, headers: responseHeaders, body: bytes });
        } catch (_error) { reject(new Error('AGENT_NET_ROUTE_CHANGED')); }
      });
    });
  }
  async mediaBase64(bytes: Uint8Array): Promise<string> {
    if (bytes.length === 0) return '';
    const text = await new util.Base64Helper().encodeToString(bytes);
    return text.slice(0, Math.ceil(bytes.length * 4 / 3));
  }
  attachmentRoute(path: string, code: string): void {
    hilog.info(0, 'CindyDl', 'attachment route=%{public}s code=%{public}s', path, code);
  }
  invokeFile?: (device: string, request: Record<string, Object>, guard: () => void) => Promise<Object | undefined>;
  async direct(device: string, bytes: ArrayBuffer, name: string, mime: string, sha: string,
    current: () => void, progress: (loaded: number, total: number) => void): Promise<string> {
    this.check();
    if (!this.connection || !this.invokeFile) {
      this.attachmentRoute('fallback', 'FILE_PEER_UNAVAILABLE');
      return '';
    }
    return this.connection.direct(device, new Uint8Array(bytes), name, mime, sha, this.invokeFile, current, progress);
  }
  async upload(deviceId: string, bytes: ArrayBuffer, mimeType: string, sha: string,
    current: () => void, progress: (loaded: number, total: number) => void): Promise<string> {
    this.check();
    if (!this.connection) throw new Error('AGENT_NET_NOT_CONNECTED');
    return this.connection.upload(deviceId, new Uint8Array(bytes), mimeType, sha, current, progress);
  }
  async download(key: string): Promise<string> {
    this.check();
    if (!this.connection) throw new Error('AGENT_NET_NOT_CONNECTED');
    return this.connection.download(key);
  }
  async deleteMedia(key: string): Promise<void> {
    this.check();
    if (!this.connection) throw new Error('AGENT_NET_NOT_CONNECTED');
    await this.connection.deleteMedia(key);
  }
  async request(address: string, method: string, headers: string, body: string): Promise<string> {
    this.check();
    if (!address.startsWith(this.config.baseUrl + '/api/agent-net/')) throw new Error('AGENT_NET_ORIGIN_MISMATCH');
    if (!['GET', 'POST', 'PUT', 'DELETE', 'PATCH'].includes(method)) throw new Error('AGENT_NET_INVALID_METHOD');
    const response = await new HarmonyHttp().requestJson(address, method as HttpMethod,
      JSON.parse(headers) as Record<string, string>, body || undefined, 12000, true);
    this.check();
    const result: Record<string, Object> = { 'status': response.statusCode, 'body': response.body };
    if (response.date) {
      const responseHeaders: Record<string, string> = { 'date': response.date };
      result['headers'] = responseHeaders;
    }
    return JSON.stringify(result);
  }
  /** Every address of this phone's networks (Mobile's localIpAddresses); the bundle keeps the usable ones. */
  async localAddresses(): Promise<string> {
    this.check();
    const found: string[] = [];
    for (const net of await connection.getAllNets()) {
      // As Android's enumeration skips an interface it cannot read: a network going away (a VPN tearing down) costs only its own addresses.
      let properties: connection.ConnectionProperties;
      try { properties = await connection.getConnectionProperties(net); } catch (_error) { continue; }
      properties.linkAddresses.forEach((link: connection.LinkAddress): void => { found.push(link.address.address); });
    }
    this.check();
    return JSON.stringify(found);
  }
  async resolveRelayAddresses(address: string): Promise<string[]> {
    this.check();
    const resolved = await connection.getAddressesByName(address);
    this.check();
    return resolved.map((entry: connection.NetAddress): string => entry.address);
  }
  socket(address: string, headers: string, callbacks: WireCallbacks): WireSocket {
    this.check();
    if (!address.startsWith(this.config.baseUrl.replace(/^http/, 'ws') + '/api/agent-net/')) {
      throw new Error('AGENT_NET_ORIGIN_MISMATCH');
    }
    return new AgentNetWire(address, headers, callbacks);
  }
  identityRefused(reason: string): void {
    try { this.check(); } catch (_error) { return; }
    this.onIdentityState(reason);
  }
  relayConnected(): void {
    try { this.check(); } catch (_error) { return; }
    this.onIdentityState('');
  }
  message(text: string): void {
    this.check();
    this.callbacks.onMessage(new AgentNetMessage(text));
  }
  error(): void {
    if (this.active) this.callbacks.onError(new Error('AGENT_NET_NETWORK_ERROR'));
  }
  close(code: number = 1000): void {
    const active = this.active;
    this.active = false;
    this.network?.unregister((): void => undefined);
    this.network = undefined;
    this.connection?.close();
    this.connection = undefined;
    this.destroy();
    if (active) this.callbacks.onClose(code, 'Agent-Net closed');
  }
  terminate(): void { this.close(1000); }
  send(text: string, beforeSend?: () => void): boolean {
    let guardError: Error | undefined;
    const sendGuard = beforeSend === undefined ? undefined : (): void => {
      try {
        beforeSend();
      } catch (error) {
        guardError = error as Error;
        throw error as Error;
      }
    };
    try {
      this.check();
      if (!this.connection) return false;
      this.connection.send(text, sendGuard);
      return true;
    } catch (_error) {
      if (guardError !== undefined) throw guardError;
      return false;
    }
  }

  watchRead(deviceId: string, channel: string): (() => void) | undefined {
    return this.connection?.watchRead(deviceId, channel);
  }

  reachabilityChanged?: () => void;

  isSlow(deviceId: string): boolean {
    return this.active && this.connection?.isSlow(deviceId) === true;
  }

  peerSnapshot(deviceId: string): PeerSnapshot | null {
    return this.active ? this.connection?.peerSnapshot(deviceId) ?? null : null;
  }

  async apiRequest(method: string, path: string, body: string = ''): Promise<string> {
    this.check();
    if (!this.connection) throw new Error('AGENT_NET_NOT_CONNECTED');
    return this.connection.request(method, path, body);
  }
  async directory(): Promise<string> {
    this.check();
    if (!this.connection) throw new Error('AGENT_NET_NOT_CONNECTED');
    return this.connection.directory();
  }
}
