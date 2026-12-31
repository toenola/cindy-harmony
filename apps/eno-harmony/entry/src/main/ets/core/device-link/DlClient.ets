/**
 * Device Link 客户端（ArkTS 精简实现）。
 *
 * 行为对齐 packages/device-link/src/client.ts，只实现一期需要的路径：
 *  连接 → hello/hello-ack → 心跳(20s ping / pong miss 判死) → invoke/
 *  invoke-result（request id 配对 + 超时）→ push 分发 → link-open/link-accept
 *  → subscribe/unsubscribe → 指数退避重连(1s→30s, 稳定 10s 清零)。
 *
 * 一期不实现：可靠传输/分片重组（不声明 reliable-transport-v1 能力，桌面
 * 被控端自动走普通帧兼容路径）、notify 推送、多设备并发节流。
 */

import { hilog } from '@kit.PerformanceAnalysisKit';
import { WsAdapter, WsCallbacks } from '../../network/WsAdapter';
import {
  Envelope, EnvelopeKind, HelloPayload, HelloAckPayload, LinkOpenPayload,
  PresenceSnapshot, LinkClosePayload, PresenceSetPayload,
  PROTOCOL_VERSION, PING_INTERVAL_MS, PONG_MISS_LIMIT, REQUEST_TIMEOUT_MS,
  HANDSHAKE_TIMEOUT_MS, RECONNECT_STABLE_RESET_MS,
  RECONNECT_CONGESTION_STABLE_RESET_MS, ReconnectStability,
  OWNER_CONTROLLER_CAPABILITIES, encodeEnvelope, decodeEnvelope,
  DlError,
} from './DlProtocol';
import { resolveRemoteControlDecision, safeErrorMessage } from '../tasks/TaskModels';
import { ConnectionAttemptState } from './ConnectionAttemptState';
import { gunzipInvokeResult } from './InvokeResultGunzip';
import { InvokeSignal, listingFlightKey, isControllerCoalescibleListingChannel, isViewPackageBlockRequest, resolveInvokePriority, createInvokeTransfers, InvokeTransfers, PreparedInvokeTransfer } from './portable/index';
import { resolveInvokeTimeoutMs } from './InvokePolicy';
import { InvokeScheduler, invokeCancelled, bypassInvokeScheduling, invokePhysicalPeerId } from './InvokeScheduler';

export { DlError } from './DlProtocol';

const DOMAIN = 0x0000;
const TAG = 'CindyDl';
const BACKGROUND_STOP_GRACE_MS = 2500;
const BACKGROUND_SUSPEND_SUSPECT_MS = 10000;

/** 只有能证明请求尚未发出的连接错误，才允许进入本地 outbox 自动续发。 */
export function isSafeUnsentDlError(value: Object | undefined): boolean {
  if (value instanceof DlError) {
    if (value.inFlight) return false;
    return value.code === 'NOT_CONNECTED'
      || value.code === 'BACKPRESSURE'
      || value.code === 'LINK_NOT_OPEN'
      || value.code === 'DEVICE_OFFLINE'
      || value.code === 'DEVICE_UNRESPONSIVE';
  }
  // Error text can come from an in-flight operation and is not proof of non-dispatch.
  return false;
}

/**
 * invoke-result 只有 `ok=true` 才算业务调用成功。
 *
 * request id 能配对只说明收到了响应；订阅被桌面端拒绝时也会返回 invoke-result。
 * 若把这种响应当成功，调用方会永久记成“已订阅”，之后不再重试 sessions topic。
 */
export function assertInvokeSucceeded(env: Envelope): void {
  if (env.payload === undefined || env.payload === null
    || typeof env.payload !== 'object' || Array.isArray(env.payload)) {
    throw new DlError('INVALID_RESPONSE', 'invoke result payload is invalid');
  }
  const payload = env.payload as Record<string, Object>;
  if (payload['ok'] === true) return;

  let code = 'IPC_ERROR';
  let message = 'invoke failed';
  const error = payload['error'];
  if (error !== undefined && error !== null && typeof error === 'object' && !Array.isArray(error)) {
    const record = error as Record<string, Object>;
    if (typeof record['code'] === 'string' && record['code'].length > 0) code = record['code'];
    if (typeof record['message'] === 'string' && record['message'].length > 0) message = record['message'];
  } else {
    if (typeof payload['errorCode'] === 'string' && payload['errorCode'].length > 0) {
      code = payload['errorCode'];
    }
    if (typeof payload['errorMessage'] === 'string' && payload['errorMessage'].length > 0) {
      message = payload['errorMessage'];
    }
  }
  throw new DlError(code, message);
}

/** 简单延时。 */
function delay(ms: number): Promise<void> {
  return new Promise<void>((resolve) => {
    setTimeout(resolve, ms);
  });
}

/** invoke 参数。 */
export class DlInvokeOptions {
  cancelBeforeWrite?: InvokeSignal;
  channel: string = '';
  args: Object[] = [];
  /** 0/缺省 = 使用默认 30s 超时。 */
  timeoutMs: number | undefined = undefined;
  background?: boolean;
  preSend: (() => void) | undefined = undefined;
  traceRequest: ((phase: string, requestId: string) => void) | undefined = undefined;
}

/** openLink 参数。 */
export class DlOpenLinkOptions {
  current?: () => boolean;
  controllerName: string = '';
  appVersion: string = '';
  capabilities: string[] = [];
}

/** Registered only by the authenticated shared-task composition root, never by message text. */
export interface ScopedPeerPort {
  current(): boolean;
  identity(): string;
  status(): string;
  invoke(channel: string, args: Object[], timeoutMs: number, preSend?: () => void): Promise<Object | undefined>;
  subscribe(topics: string[]): Promise<void>;
  unsubscribe(topics: string[]): Promise<void>;
  close(): void;
  supportsHistoryView(): boolean;
}

/** 事件回调集合（host 注入）。 */
export class DlEvents {
  /** 'stopped' | 'connecting' | 'online' */
  onStatus: (status: string) => void = (status: string) => {
  };
  onConnectionAttemptFailed: () => void = () => {};
  onPresence: (snap: PresenceSnapshot) => void = (snap: PresenceSnapshot) => {
  };
  /** push 帧（src=deviceId） */
  onPush: (
    deviceId: string,
    channel: string,
    payload: Object | undefined,
    ownerStamp: Object | undefined,
  ) => void = (
    deviceId: string,
    channel: string,
    payload: Object | undefined,
    ownerStamp: Object | undefined,
  ) => {
    };
  /** 握手成功（hello-ack 收到）。 */
  onHelloAck: (ack: HelloAckPayload) => void = (ack: HelloAckPayload) => {
  };
  /** 握手前被拒/断开（疑似 401 token 失效），上层应刷新 token 后重连。 */
  onAuthFailed: () => void = () => {
  };
  /** 被控端主动 link-close（如撤权）。 */
  onLinkClosed: (deviceId: string, reason: string) => void =
    (deviceId: string, reason: string) => {
    };
}

export class DlClientOptions {
  reconnectWaitMs?: () => number;
  sharedTaskTransport: string = '';
  readBufferBytes: number = 32 * 1024 * 1024;
  invokeTransfers: InvokeTransfers = createInvokeTransfers(gunzipInvokeResult);
  subscriptionCapabilities: string[] = OWNER_CONTROLLER_CAPABILITIES.slice();
  getWsUrl: () => string = () => '';
  /** 每次(重)连前取新鲜 token；null = 无登录态，跳过本轮重连。 */
  getToken: () => Promise<string | null> = async () => null;
  getHello: () => HelloPayload = () => new HelloPayload();
  createWs: () => WsAdapter = () => {
    throw new DlError('NO_WS_FACTORY', 'createWs not injected');
  };
  /** As the shared client's transportAttestation: attached to every link-open with its own request id. */
  transportAttestation: (peer: string, requestId: string) => Record<string, Object> | undefined = () => undefined;
  remoteControlDecisionFor: (peer: string) => boolean | undefined = () => undefined;
  events: DlEvents = new DlEvents();
}

const SESSION_READS: string[] = [
  'local-db:sessions:get', 'local-db:history:messages', 'local-db:messages:list', 'maker:input:get-projection', 'maker:list-active',
];
const READ_BUFFER_BYTES = 32 * 1024 * 1024;

function frameBytes(text: string): number {
  let bytes = 0;
  for (let i = 0; i < text.length && bytes <= READ_BUFFER_BYTES; i++) {
    const c = text.charCodeAt(i);
    if (c >= 0xD800 && c <= 0xDBFF && i + 1 < text.length &&
      text.charCodeAt(i + 1) >= 0xDC00 && text.charCodeAt(i + 1) <= 0xDFFF) {
      bytes += 4; i++;
    } else bytes += c < 128 ? 1 : c < 2048 ? 2 : 3;
  }
  return bytes;
}

class LinkOpenRetry {
  preSend?: () => void;
  envelope: Envelope;
  timers: number[] = [];
  lastSent: number = Date.now();
  attempts: number = 0;
  offline: boolean = false;
  disabled: boolean = false;

  constructor(envelope: Envelope) {
    this.envelope = envelope;
  }
}

class PendingRequest {
  guestSocket?: WsAdapter;
  opening?: LinkOpenRetry;
  resolve: (env: Envelope) => void = () => {
  };
  reject: (err: DlError) => void = () => {
  };
  timer: number = 0;
  label: string = '';
  trace: ((phase: string, requestId: string) => void) | undefined = undefined;
  inFlight: boolean = false;
  deviceId: string = '';
  boundedRead: boolean = false;
}

export class DlClient {
  private opts: DlClientOptions;
  private ws: WsAdapter | undefined = undefined;
  private wsCallbacks: WsCallbacks = new WsCallbacks();
  private status: string = 'stopped'; // 'stopped' | 'connecting' | 'online'
  private transportEpoch: number = 0;
  private lifecycleEpoch: number = 0;
  private connectGeneration: number = 0;
  private connectionAttempt: ConnectionAttemptState = new ConnectionAttemptState();
  private readFlights: Map<string, Promise<Envelope>> = new Map();
  private readReleases: Set<() => void> = new Set();
  private readBuffered: Map<string, number> = new Map();
  private invokeScheduler: InvokeScheduler = new InvokeScheduler();
  private peerEpochs: Map<string, number> = new Map();

  connectionIdentity(deviceId: string): string {
    const scoped = this.scopedPeers.get(deviceId);
    if (scoped !== undefined) return 'scoped:' + scoped.identity();
    return `${this.transportEpoch}:${this.peerEpochs.get(deviceId) ?? 0}`;
  }

  private invalidatePeer(deviceId: string): void {
    const error = new DlError('LINK_NOT_OPEN', 'peer link changed');
    this.invokeScheduler.cancel(deviceId, error);
    this.pending.forEach((request: PendingRequest, requestId: string) => {
      if (request.deviceId !== deviceId) return;
      this.pending.delete(requestId);
      this.clearTimer(request.timer);
      request.reject(new DlError(error.code, error.message, request.inFlight));
    });
    this.peerCapabilities.delete(deviceId);
    this.peerEpochs.set(deviceId, (this.peerEpochs.get(deviceId) ?? 0) + 1);
  }

  private peerCapabilities: Map<string, string[]> = new Map();
  private scopedPeers: Map<string, ScopedPeerPort> = new Map();

  hasScopedPeers(): boolean { return this.scopedPeers.size > 0; }
  hasScopedPeer(peer: string): boolean { return this.scopedPeers.get(peer)?.current() === true; }

  registerScopedPeer(peer: string, port: ScopedPeerPort): void {
    if (invokePhysicalPeerId(peer) === peer || !port.current()) throw new DlError('INVALID_SCOPE', 'invalid shared peer');
    const previous = this.scopedPeers.get(peer);
    if (previous !== undefined && previous !== port) previous.close();
    this.invalidatePeer(peer);
    this.scopedPeers.set(peer, port);
  }

  removeScopedPeer(peer: string): void {
    const port = this.scopedPeers.get(peer);
    this.scopedPeers.delete(peer);
    this.invalidatePeer(peer);
    port?.close();
  }

  clearScopedPeers(): void {
    const peers: string[] = [];
    this.scopedPeers.forEach((_port: ScopedPeerPort, peer: string): void => { peers.push(peer); });
    for (const peer of peers) this.removeScopedPeer(peer);
  }

  private scopedPort(peer: string): ScopedPeerPort | undefined {
    const port = this.scopedPeers.get(peer);
    if (port !== undefined && !port.current()) throw new DlError('ACCESS_REVOKED', 'shared task access ended');
    if (peer.length > 128 && port === undefined) throw new DlError('ACCESS_REVOKED', 'shared task access is not registered');
    return port;
  }

  private scopedResponse(result: Object | undefined): Envelope {
    const envelope = new Envelope();
    envelope.kind = EnvelopeKind.INVOKE_RESULT;
    const payload: Record<string, Object> = { 'ok': true };
    if (result !== undefined) payload['result'] = result;
    envelope.payload = payload;
    return envelope;
  }

  hasPeerCapability(deviceId: string, capability: string): boolean {
    return (this.peerCapabilities.get(deviceId) ?? []).includes(capability);
  }

  supportsHistoryView(deviceId: string): boolean {
    const port = this.scopedPeers.get(deviceId);
    if (port !== undefined) return port.current() && port.supportsHistoryView();
    const capabilities = this.peerCapabilities.get(deviceId);
    return capabilities !== undefined && (capabilities.length === 0
      || capabilities.includes('history-view-v1') || capabilities.includes('transport-ack-v2'));
  }
  private stopped = true;
  private backgroundAt: number = -1;
  private backgroundTimer: number = -1;
  private sendHoldUntil: number = 0;
  private paused: boolean = false;
  backgroundPauseRevision: number = 0;
  /**
   * 重连退避与 1013 拥塞稳定性状态（纯逻辑，单测覆盖计时语义与代次竞态）。
   * 普通退避连续在线 10 秒清零；1013 拥塞历史必须连续在线 15 分钟才清除——
   * 短暂重连成功不代表 relay 已恢复，提前清零会让客户端回到秒级重试打穿 relay。
   */
  private stability: ReconnectStability = new ReconnectStability();
  private reconnectTimer: number = -1;
  private handshakeTimer: number = -1;
  private heartbeatTimer: number = -1;
  private stableTimer: number = -1;
  /** 1013 拥塞期的独立稳定窗计时器，与普通退避窗互不影响。 */
  private congestionStableTimer: number = -1;
  private pongMiss = 0;
  private helloAcked = false;
  private requestSeq = (Date.now() % 1000000) + Math.floor(Math.random() * 1000);
  private pending: Map<string, PendingRequest> = new Map();
  private deviceId: string = '';
  private userId: string = '';

  constructor(opts: DlClientOptions) {
    this.opts = opts;
  }

  getStatus(deviceId: string = ''): string {
    if (deviceId.length > 128) {
      const port = this.scopedPeers.get(deviceId);
      return port !== undefined && port.current() ? port.status() : 'stopped';
    }
    return this.status;
  }

  canStartUpload(): boolean {
    return this.status === 'online' && (this.backgroundAt < 0 || Date.now() < this.sendHoldUntil);
  }

  getDeviceId(): string {
    return this.deviceId;
  }

  /** 有界等待连接就绪；超时返回 false（调用方决定是否继续）。 */
  async waitUntilOnline(timeoutMs: number, signal?: InvokeSignal): Promise<boolean> {
    if (signal?.aborted) throw invokeCancelled(signal);
    if (this.status === 'online') {
      return true;
    }
    if (this.reconnectTimer >= 0) this.connectNow('wait-until-online');
    const deadline = Date.now() + timeoutMs;
    while (this.status !== 'online' && Date.now() < deadline && !this.stopped && !this.paused) {
      if (signal?.aborted) throw invokeCancelled(signal);
      await delay(Math.max(0, Math.min(200, deadline - Date.now())));
    }
    if (signal?.aborted) throw invokeCancelled(signal);
    return this.status === 'online';
  }

  // ─── 生命周期 ───────────────────────────────────────────────────────────────

  start(): void {
    if (!this.stopped) return;
    this.stopped = false;
    this.stability.reset();
    void this.connect('start');
  }

  enterBackground(sendHoldUntil: number, now: number = Date.now()): void {
    if (this.stopped || this.backgroundAt >= 0) return;
    this.backgroundAt = now;
    this.sendHoldUntil = sendHoldUntil;
    this.backgroundTimer = setTimeout((): void => {
      this.backgroundTimer = -1;
      if (Date.now() >= this.sendHoldUntil) this.pauseBackgroundTransport();
    }, BACKGROUND_STOP_GRACE_MS);
  }

  releaseBackgroundSend(): void {
    this.sendHoldUntil = 0;
    if (this.backgroundTimer < 0) this.pauseBackgroundTransport();
  }

  private pauseBackgroundTransport(): void {
    if (this.backgroundAt < 0 || this.paused || this.stopped) return;
    this.paused = true;
    this.backgroundPauseRevision++;
    this.connectGeneration++;
    this.clearAllTimers();
    const socket = this.ws;
    this.ws = undefined;
    this.failAllPending(new DlError('NOT_CONNECTED', 'background'));
    socket?.terminate();
    this.setStatus('connecting');
  }

  private clearBackground(): void {
    this.clearTimer(this.backgroundTimer);
    this.backgroundTimer = -1;
    this.backgroundAt = -1;
    this.sendHoldUntil = 0;
    this.paused = false;
  }

  /** 前台恢复可显式绕过当前 1013 timer；普通请求不能打穿拥塞冷却。 */
  connectNow(reason: string, overrideCongestionCooldown: boolean = false,
    keepInFlightAttempt: boolean = false): void {
    if (reason === 'foreground') {
      const now = Date.now();
      if (this.backgroundAt >= 0 && now - this.backgroundAt > BACKGROUND_SUSPEND_SUSPECT_MS
        && now >= this.sendHoldUntil) this.pauseBackgroundTransport();
      this.clearBackground();
    }
    if (this.paused || this.status === 'online') return;
    if (this.reconnectTimer >= 0 && (this.opts.reconnectWaitMs?.() ?? 0) > 0) return;
    if (reason === 'foreground' && keepInFlightAttempt && !this.stopped
      && this.connectionAttempt.shouldKeep(this.status, this.reconnectTimer >= 0, Date.now())) return;
    if (this.stopped) {
      this.stability.reset();
    } else if (this.stability.getCongestionStreak() > 0 && this.reconnectTimer >= 0
      && !overrideCongestionCooldown) {
      hilog.info(DOMAIN, TAG, 'connectNow parked by congestion cooldown streak=%{public}d',
        this.stability.getCongestionStreak());
      return;
    }
    this.stopped = false;
    this.stability.resetNormalBackoff();
    this.clearTimer(this.reconnectTimer);
    this.reconnectTimer = -1;
    void this.connect(reason);
  }

  stop(): void {
    if (this.stopped) return;
    this.clearBackground();
    this.stopped = true;
    this.lifecycleEpoch += 1;
    this.connectGeneration += 1;
    this.clearAllTimers();
    this.clearReadBuffers();
    this.failAllPending(new DlError('NOT_CONNECTED', 'client stopped'));
    if (this.ws) this.ws.terminate();
    this.ws = undefined;
    this.setStatus('stopped');
  }

  private async connect(reason: string): Promise<void> {
    if (this.stopped || this.paused) return;
    this.connectGeneration += 1;
    const generation = this.connectGeneration;
    this.transportEpoch += 1;
    this.opts.invokeTransfers.clear();
    this.clearTimer(this.handshakeTimer);
    this.handshakeTimer = -1;
    this.connectionAttempt.clear();
    this.setStatus('connecting');
    this.helloAcked = false;
    // 丢弃旧 socket 与在途请求
    this.failAllPending(new DlError('NOT_CONNECTED', `reconnect (${reason})`));
    const previousWs = this.ws;
    this.ws = undefined;
    previousWs?.terminate();

    let token: string | null = null;
    try {
      token = await this.opts.getToken();
    } catch (e) {
      hilog.warn(DOMAIN, TAG, 'getToken failed: %{public}s', safeErrorMessage(e));
    }
    if (this.stopped || generation !== this.connectGeneration) return;
    if (token === null || token.length === 0) {
      hilog.warn(DOMAIN, TAG, 'no token, schedule reconnect');
      this.scheduleReconnect('no-token');
      return;
    }
    if (this.stopped) return;

    const ws = this.opts.createWs();
    this.ws = ws;
    this.bindWs(ws);

    const url = this.opts.getWsUrl();
    const headers: Record<string, string> = {};
    headers['Authorization'] = `Bearer ${token}`;
    hilog.info(DOMAIN, TAG, 'connecting %{public}s (reason=%{public}s)', url, reason);
    this.armHandshakeTimer(ws);
    ws.connect(url, headers);
  }

  private armHandshakeTimer(ws: WsAdapter): void {
    this.clearTimer(this.handshakeTimer);
    this.connectionAttempt.arm(Date.now(), HANDSHAKE_TIMEOUT_MS);
    this.handshakeTimer = setTimeout(() => {
      if (this.ws !== ws) return;
      this.handshakeTimer = -1;
      this.connectionAttempt.clear();
      if (!this.helloAcked && this.ws === ws) {
        hilog.warn(DOMAIN, TAG, 'handshake timeout');
        this.failAllPending(new DlError('NOT_CONNECTED', 'handshake timeout'));
        ws.terminate();
        this.ws = undefined;
        this.scheduleReconnect('handshake-timeout');
      }
    }, HANDSHAKE_TIMEOUT_MS);
  }

  private bindWs(ws: WsAdapter): void {
    const cb = new WsCallbacks();
    cb.onOpen = () => {
      if (this.ws !== ws) return;
      this.armHandshakeTimer(ws);
      hilog.info(DOMAIN, TAG, 'ws open, send hello');
      const hello = this.opts.getHello();
      const env = new Envelope();
      env.kind = EnvelopeKind.HELLO;
      const payload: Record<string, Object> = {};
      payload['deviceName'] = hello.deviceName;
      payload['platform'] = hello.platform;
      payload['appVersion'] = hello.appVersion;
      payload['remoteControlEnabled'] = hello.remoteControlEnabled;
      payload['busy'] = hello.busy;
      if (hello.capabilities.length > 0) payload['capabilities'] = hello.capabilities;
      env.payload = payload;
      this.sendEnvelope(env);
    };
    cb.onMessage = (data) => {
      if (this.ws !== ws) return;
      this.handleFrame(data.toString());
    };
    cb.onClose = (code: number, reason: string) => {
      if (this.ws !== ws) return;
      hilog.info(DOMAIN, TAG, 'ws closed code=%{public}d reason=%{public}s', code, reason);
      this.ws = undefined;
      this.failAllPending(new DlError('NOT_CONNECTED', `closed ${code} ${reason}`));
      this.clearTimer(this.heartbeatTimer);
      this.clearTimer(this.stableTimer);
      this.stableTimer = -1;
      this.clearTimer(this.congestionStableTimer);
      this.congestionStableTimer = -1;
      // 断线即中断稳定期并推进代次：拥塞 streak 必须等下一次连接重新累计满 15 分钟
      // 才清除，旧计时器的结算在新连接上一律作废。
      this.stability.noteClosed(code);
      // 握手前断开且带 401/unauthorized 特征 → 触发 token 刷新重连。
      if (!this.helloAcked && !this.stopped && /\b401\b|unauthorized/i.test(`${code} ${reason}`)) {
        this.opts.events.onAuthFailed();
      }
      if (!this.stopped) {
        this.scheduleReconnect(`close-${code}`);
      }
    };
    cb.onError = (err: Error) => {
      if (this.ws !== ws) return;
      hilog.warn(DOMAIN, TAG, 'ws error: %{public}s', err.message);
      // 握手前失败：401 → 触发 token 刷新重连；其他错误 → 立即重连
      // （鸿蒙侧 401 只触发 error 不触发 close，不能干等握手超时）。
      if (!this.helloAcked && !this.stopped) {
        if (/\b401\b|unauthorized/i.test(err.message)) {
          this.opts.events.onAuthFailed();
        }
        this.ws = undefined;
        this.failAllPending(new DlError('NOT_CONNECTED', `ws error: ${err.message}`));
        this.clearTimer(this.handshakeTimer);
        this.clearTimer(this.heartbeatTimer);
        this.clearTimer(this.stableTimer);
        this.stableTimer = -1;
        this.clearTimer(this.congestionStableTimer);
        this.congestionStableTimer = -1;
        // ws error 不是 relay 拥塞信号：只推进代次，不累计 1013 streak。
        this.stability.noteClosed(0);
        this.scheduleReconnect('ws-error');
      }
    };
    ws.setCallbacks(cb);
  }

  // ─── 帧处理 ─────────────────────────────────────────────────────────────────

  private handleFrame(text: string): void {
    const env = decodeEnvelope(text);
    if (env === null) {
      hilog.warn(DOMAIN, TAG, 'drop invalid frame');
      return;
    }
    // Canonical scoped peers are local registry keys, never identities supplied by a wire.
    // Private guest sockets validate their scope and restore physical addresses before this point.
    if (env.src.length > 128 || env.dst.length > 128) {
      hilog.warn(DOMAIN, TAG, 'drop non-physical wire identity');
      return;
    }
    switch (env.kind) {
      case EnvelopeKind.HELLO_ACK:
        this.handleHelloAck(env);
        break;
      case EnvelopeKind.PONG:
        this.pongMiss = 0;
        break;
      case EnvelopeKind.PRESENCE_CHANGED:
        this.handlePresence(env);
        break;
      case EnvelopeKind.INVOKE_RESULT:
        this.handleInvokeResult(env, text);
        break;
      case EnvelopeKind.LINK_ACCEPT:
        this.handleLinkAccept(env);
        break;
      case EnvelopeKind.LINK_CLOSE:
        this.handleLinkClose(env);
        break;
      case EnvelopeKind.PUSH:
        this.handlePush(env);
        break;
      case EnvelopeKind.RELAY_ERROR:
        this.handleRelayError(env);
        break;
      default:
        hilog.warn(DOMAIN, TAG, 'unhandled kind=%{public}s', env.kind);
    }
  }

  private handleHelloAck(env: Envelope): void {
    const ack = new HelloAckPayload();
    const p = this.payloadObj(env);
    ack.serverProtocolVersion = this.readNum(p, 'serverProtocolVersion', 0);
    ack.deviceId = this.readStr(p, 'deviceId');
    ack.userId = this.readStr(p, 'userId');
    if (ack.serverProtocolVersion !== PROTOCOL_VERSION) {
      hilog.error(DOMAIN, TAG, 'protocol version mismatch server=%{public}d client=%{public}d',
        ack.serverProtocolVersion, PROTOCOL_VERSION);
      this.ws?.terminate();
      return;
    }
    if (ack.deviceId.length === 0 || ack.deviceId.length > 128) {
      hilog.warn(DOMAIN, TAG, 'drop non-physical hello identity');
      this.ws?.terminate();
      return;
    }
    this.deviceId = ack.deviceId;
    this.userId = ack.userId;
    this.helloAcked = true;
    this.clearTimer(this.handshakeTimer);
    this.handshakeTimer = -1;
    this.connectionAttempt.clear();
    this.setStatus('online');
    this.startHeartbeat();
    // 稳定在线后清零普通退避；1013 拥塞历史走独立的更长稳定窗。
    const onlineAtMs = Date.now();
    this.stability.noteOnline(onlineAtMs);
    const generation = this.stability.getGeneration();
    this.clearTimer(this.stableTimer);
    this.stableTimer = setTimeout(() => {
      this.stableTimer = -1;
      if (this.stopped || this.status !== 'online') return;
      this.stability.settleNormalWindow(generation, Date.now());
    }, RECONNECT_STABLE_RESET_MS);
    // 拥塞窗只在本次连接持续在线满 15 分钟后清除 streak：中途断线会推进代次让本次
    // 结算作废，期内新的 1013 继续累计。已在计时中则不重建，避免顺延窗口。
    if (this.stability.getCongestionStreak() > 0 && this.congestionStableTimer < 0) {
      this.congestionStableTimer = setTimeout(() => {
        this.congestionStableTimer = -1;
        if (this.stopped || this.status !== 'online') return;
        if (this.stability.settleCongestionWindow(generation, Date.now())) {
          hilog.info(DOMAIN, TAG, 'congestion cooldown cleared after stable window');
        }
      }, RECONNECT_CONGESTION_STABLE_RESET_MS);
    }
    this.opts.events.onHelloAck(ack);
  }

  private handlePresence(env: Envelope): void {
    const snap = new PresenceSnapshot();
    const p = this.payloadObj(env);
    snap.deviceId = this.readStr(p, 'deviceId');
    snap.online = this.readBool(p, 'online', false);
    snap.deviceName = this.readStr(p, 'deviceName');
    snap.selfName = this.readStr(p, 'selfName');
    snap.platform = this.readStr(p, 'platform');
    snap.appVersion = this.readStr(p, 'appVersion');
    snap.lastSeenAt = this.readNum(p, 'lastSeenAt', 0);
    snap.remoteControlKnown = typeof p['remoteControlEnabled'] === 'boolean';
    snap.remoteControlEnabled = this.readBool(p, 'remoteControlEnabled', false);
    snap.busy = this.readBool(p, 'busy', false);
    if (snap.deviceId.length === 0 || snap.deviceId.length > 128) return;
    if (snap.online && snap.remoteControlKnown && !snap.remoteControlEnabled) {
      this.peerEpochs.set(snap.deviceId, (this.peerEpochs.get(snap.deviceId) ?? 0) + 1);
    }
    this.pending.forEach((request: PendingRequest): void => {
      const opening = request.opening;
      if (!opening || request.deviceId !== snap.deviceId) return;
      const known = this.opts.remoteControlDecisionFor(snap.deviceId);
      opening.disabled = resolveRemoteControlDecision(snap.online, snap.remoteControlKnown, snap.remoteControlEnabled,
        known ?? (opening.disabled ? false : undefined)) === false;
      if (!snap.online) opening.offline = true;
      else this.resendOpening(opening, true);
    });
    this.opts.events.onPresence(snap);
  }

  private handleInvokeResult(env: Envelope, text: string): void {
    const match = this.pending.get(env.id);
    if (match === undefined || (env.src && match.deviceId !== env.src)) return;
    const req = this.takePending(env.id);
    if (req === undefined) return;
    this.clearTimer(req.timer);
    req.trace?.('invoke_result', env.id);
    if (req.boundedRead) {
      const bytes = frameBytes(text);
      const peer = JSON.stringify([req.deviceId, this.connectionIdentity(req.deviceId)]);
      const used = this.readBuffered.get(peer) ?? 0;
      const configured = this.opts.readBufferBytes;
      const limit = Number.isFinite(configured) && configured > 0 ? Math.min(READ_BUFFER_BYTES, configured) : READ_BUFFER_BYTES;
      if (used + bytes > limit) {
        req.reject(new DlError('PAYLOAD_TOO_LARGE', '[PAYLOAD_TOO_LARGE] Read response exceeds the per-device buffer. Request a smaller page.', true));
        return;
      }
      this.readBuffered.set(peer, used + bytes);
      let reserved = true;
      let timer = -1;
      const release = (): void => {
        if (!reserved) return;
        reserved = false;
        this.clearTimer(timer);
        this.readReleases.delete(release);
        const remaining = (this.readBuffered.get(peer) ?? 0) - bytes;
        if (remaining > 0) this.readBuffered.set(peer, remaining);
        else this.readBuffered.delete(peer);
      };
      env.releaseReadBuffer = release;
      // History consumers release on unwrap. Bound the delivery turn even for
      // legacy callers that inspect an envelope without going through unwrap.
      this.readReleases.add(release);
      timer = setTimeout(release, 0);
    }
    req.resolve(env);
  }

  private clearReadBuffers(): void {
    this.opts.invokeTransfers.clear();
    this.readReleases.forEach((release: () => void): void => release());
    this.readBuffered.clear();
  }

  private handleLinkAccept(env: Envelope): void {
    const req = this.takePending(env.id);
    if (req === undefined) return;
    const capabilities = this.payloadObj(env)['capabilities'];
    this.invalidatePeer(env.src);
    if (Array.isArray(capabilities)) {
      const supported: string[] = [];
      for (const value of capabilities as Object[]) {
        if (typeof value === 'string') supported.push(value);
      }
      this.peerCapabilities.set(env.src, supported);
    }
    this.clearTimer(req.timer);
    req.resolve(env);
  }

  private handleLinkClose(env: Envelope): void {
    this.invalidatePeer(env.src);
    const p = this.payloadObj(env);
    const reason = this.readStr(p, 'reason');
    hilog.warn(DOMAIN, TAG, 'peer closed link reason=%{public}s', /^[a-zA-Z0-9_-]{1,80}$/.test(reason) ? reason : 'unspecified');
    this.opts.events.onLinkClosed(env.src, reason);
  }

  private handlePush(env: Envelope): void {
    const p = this.payloadObj(env);
    const channel = this.readStr(p, 'channel');
    const payload = p['payload'];
    this.opts.events.onPush(env.src, channel, payload, p['ownerStamp']);
  }

  private handleRelayError(env: Envelope): void {
    const p = this.payloadObj(env);
    const relayCode = this.readStr(p, 'code');
    if (relayCode === 'PEER_UNREACHABLE' && env.src) return;
    const code = relayCode === 'PEER_UNREACHABLE' ? 'NOT_CONNECTED' : relayCode;
    const message = this.readStr(p, 'message');
    const req = this.takePending(env.id);
    if (req !== undefined) {
      this.clearTimer(req.timer);
      req.trace?.('relay_error', env.id);
      if (req.guestSocket && (relayCode === 'DEVICE_OFFLINE' || relayCode === 'PEER_UNREACHABLE')) {
        const counts = p['neverWritten'] as Record<string, number> | undefined;
        if (env.src || this.opts.sharedTaskTransport !== 'agent-net' || req.guestSocket !== this.ws || counts?.[env.id] !== 1) {
          req.reject(new DlError('NOT_CONNECTED', relayCode, true));
          return;
        }
      }
      req.reject(new DlError(code.length > 0 ? code : 'RELAY_ERROR', message));
    }
  }

  // ─── 对外能力 ───────────────────────────────────────────────────────────────

  /** 向目标设备发 invoke，返回原始响应帧（调用方解析 invoke-result payload）。 */
  async invoke(deviceId: string, options: DlInvokeOptions): Promise<Envelope> {
    const timeout = resolveInvokeTimeoutMs(options.channel, options.timeoutMs);
    const block = isViewPackageBlockRequest(options.channel, options.args);
    const priority = resolveInvokePriority(options.channel, options.background, options.args);
    const deadlineMs = Date.now() + Math.min(timeout, 30_000);
    const signal = options.cancelBeforeWrite;
    const remainingPackageMs = (): number => Math.floor(deadlineMs - Date.now());
    const checkBlock = (): void => {
      if (signal?.aborted) throw invokeCancelled(signal);
      if (block && (remainingPackageMs() <= 0 || this.invokeScheduler.hasForegroundBacklog(deviceId))) {
        throw new DlError('BACKPRESSURE', 'view package block deferred for foreground traffic');
      }
    };
    const waitForBlock = async (): Promise<number> => {
      let delay = 16;
      while (this.invokeScheduler.hasForegroundBacklog(deviceId) && remainingPackageMs() > 0) {
        if (signal?.aborted) throw invokeCancelled(signal);
        options.preSend?.();
        const wait = Math.min(deadlineMs - Date.now(), delay + Math.floor(Math.random() * 16));
        await new Promise<void>((resolve, reject) => {
          const abort = (): void => {
            clearTimeout(timer);
            signal?.removeEventListener('abort', abort);
            if (signal) reject(invokeCancelled(signal));
          };
          const timer = setTimeout(() => {
            signal?.removeEventListener('abort', abort);
            resolve();
          }, wait);
          signal?.addEventListener('abort', abort);
        });
        delay = Math.min(delay * 2, 128);
      }
      checkBlock();
      return remainingPackageMs();
    };
    const scoped = this.scopedPort(deviceId);
    if (scoped !== undefined) {
      const identity = scoped.identity();
      const send = async (): Promise<Envelope> => {
        if (this.scopedPort(deviceId) !== scoped || identity !== scoped.identity()) {
          throw new DlError('ACCESS_REVOKED', 'shared task identity changed');
        }
        const preSend = (): void => {
          checkBlock();
          if (this.scopedPort(deviceId) !== scoped || identity !== scoped.identity()) throw new DlError('ACCESS_REVOKED', 'shared task identity changed');
          options.preSend?.();
        };
        const budget = block ? remainingPackageMs() : timeout;
        preSend();
        const result = await scoped.invoke(options.channel, options.args, budget, preSend);
        if (this.scopedPort(deviceId) !== scoped || identity !== scoped.identity()) {
          throw new DlError('ACCESS_REVOKED', 'shared task identity changed');
        }
        return this.scopedResponse(result);
      };
      const wait = block ? await waitForBlock() : Math.min(timeout, 30_000);
      return this.invokeScheduler.run<Envelope>(deviceId, priority === 'background', wait, send, priority === 'interactive', signal, options.channel, options.args);
    }
    const lifecycle = this.lifecycleEpoch;
    const account = this.userId;
    options.preSend?.();
    if (this.status !== 'online' && !await this.waitUntilOnline(timeout, signal)) {
      throw new DlError('NOT_CONNECTED', 'wait online timeout');
    }
    if (lifecycle !== this.lifecycleEpoch || (account.length > 0 && account !== this.userId)) {
      throw new DlError('NOT_CONNECTED', 'invoke owner changed while waiting online');
    }
    const owner = this.connectionIdentity(deviceId);
    const userId = this.userId;
    const send = async (): Promise<Envelope> => {
      const preSend = (): void => {
        if (lifecycle !== this.lifecycleEpoch || userId !== this.userId
          || owner !== this.connectionIdentity(deviceId) || this.status !== 'online') {
          throw new DlError('NOT_CONNECTED', 'invoke owner changed before dispatch');
        }
        checkBlock();
        options.preSend?.();
      };
      if (block) {
        const budget = remainingPackageMs();
        return this.requestEnvelope(EnvelopeKind.INVOKE, deviceId, options.channel, options.args, budget, preSend, options.traceRequest);
      }
      const key = JSON.stringify([userId, deviceId, owner]);
      const prepared = deviceId.length <= 128 ? this.opts.invokeTransfers.prepare(key, options.channel, options.args, false) : undefined;
      if (!prepared) {
        return this.requestEnvelope(EnvelopeKind.INVOKE, deviceId, options.channel,
          options.args, timeout, preSend, options.traceRequest);
      }
      const started = Date.now();
      const deadline = started + Math.min(timeout, 30_000);
      const decode = async (request: PreparedInvokeTransfer, budget: number): Promise<Envelope> => {
        const env = await this.requestEnvelope(EnvelopeKind.INVOKE, deviceId, options.channel,
          options.args, budget, preSend, options.traceRequest, request.transfer);
        const response = this.payloadObj(env);
        if (response['transfer'] !== undefined) {
          env.payload = await request.decode(response);
        }
        if (lifecycle !== this.lifecycleEpoch || userId !== this.userId
          || owner !== this.connectionIdentity(deviceId) || this.status !== 'online') {
          env.releaseReadBuffer?.();
          throw new DlError('LINK_NOT_OPEN', 'read superseded', true);
        }
        return env;
      };
      const result = await decode(prepared, timeout);
      const remaining = deadline - Date.now();
      if (!prepared.retryWithoutBase() || remaining < 100) return result;
      result.releaseReadBuffer?.();
      const full = this.opts.invokeTransfers.prepare(key, options.channel, options.args, true);
      if (!full) return result;
      return decode(full, remaining);
    };
    const wait = block ? await waitForBlock() : Math.min(timeout, 30_000);
    const dispatch = (): Promise<Envelope> => bypassInvokeScheduling(options.channel, options.args) ? send()
      : this.invokeScheduler.run<Envelope>(deviceId, priority === 'background',
        wait, send, priority === 'interactive', signal, options.channel, options.args);
    // Per-call fences and trace hooks belong to the caller, never to a coalesced operation.
    if (options.preSend || options.traceRequest) return dispatch();
    const listing = SESSION_READS.includes(options.channel) ? JSON.stringify([options.channel, options.args])
      : listingFlightKey(options.channel, options.args);
    if (!listing) return dispatch();
    const key = JSON.stringify([userId, deviceId, owner, listing, timeout]);
    const existing = this.readFlights.get(key);
    if (existing !== undefined) return existing;
    const flight = dispatch().then((env: Envelope): Envelope => {
      if (lifecycle !== this.lifecycleEpoch || userId !== this.userId ||
        owner !== this.connectionIdentity(deviceId) || this.status !== 'online') {
        env.releaseReadBuffer?.();
        throw new DlError('LINK_NOT_OPEN', 'read superseded', true);
      }
      return env;
    }).finally((): void => { this.readFlights.delete(key); });
    this.readFlights.set(key, flight);
    return flight;
  }

  linkScope(deviceId: string): () => boolean {
    const lifecycle = this.lifecycleEpoch;
    const peer = this.peerEpochs.get(deviceId);
    return (): boolean => lifecycle === this.lifecycleEpoch && peer === this.peerEpochs.get(deviceId)
      && this.opts.remoteControlDecisionFor(deviceId) !== false;
  }

  /** 建立控制链路（link-open → 等 link-accept）。 */
  openLink(deviceId: string, options: DlOpenLinkOptions, timeoutMs: number = REQUEST_TIMEOUT_MS): Promise<Envelope> {
    const scoped = this.scopedPort(deviceId);
    if (scoped !== undefined) return Promise.resolve(this.scopedResponse(undefined));
    const payload = new LinkOpenPayload();
    payload.controllerName = options.controllerName;
    payload.protocolVersion = PROTOCOL_VERSION;
    payload.appVersion = options.appVersion;
    payload.capabilities = options.capabilities;
    const current = this.linkScope(deviceId);
    return this.requestEnvelope(EnvelopeKind.LINK_OPEN, deviceId, '', [payload], timeoutMs, (): void => {
      if (!current() || options.current?.() === false || !this.canStartUpload()) {
        throw new DlError('LINK_NOT_OPEN', 'link access changed');
      }
    });
  }

  /** 显式关闭控制链路。 */
  closeLink(deviceId: string, reason: string): void {
    if (deviceId.length > 128) { this.removeScopedPeer(deviceId); return; }
    this.invalidatePeer(deviceId);
    const close = new LinkClosePayload();
    close.reason = reason;
    const env = new Envelope();
    env.kind = EnvelopeKind.LINK_CLOSE;
    env.dst = deviceId;
    env.payload = close;
    this.sendEnvelope(env);
  }

  /** 订阅推送 topic（device-link:subscribe 控制帧）。 */
  async subscribe(deviceId: string, topics: string[], timeoutMs: number = REQUEST_TIMEOUT_MS): Promise<Envelope> {
    const scoped = this.scopedPort(deviceId);
    if (scoped !== undefined) {
      const identity = scoped.identity();
      await scoped.subscribe(topics);
      if (this.scopedPort(deviceId) !== scoped || identity !== scoped.identity()) throw new DlError('ACCESS_REVOKED', 'shared task identity changed');
      return this.scopedResponse(undefined);
    }
    const arg = new SubscribeArgs();
    arg.topics = topics;
    arg.controllerName = this.opts.getHello().deviceName;
    arg.capabilities = this.opts.subscriptionCapabilities.slice();
    const args: Object[] = [arg];
    const opts = new DlInvokeOptions();
    opts.channel = 'device-link:subscribe';
    opts.args = args;
    opts.timeoutMs = timeoutMs;
    const env = await this.invoke(deviceId, opts);
    assertInvokeSucceeded(env);
    return env;
  }

  /** 注销推送 topic。 */
  async unsubscribe(deviceId: string, topics: string[], timeoutMs: number = REQUEST_TIMEOUT_MS): Promise<Envelope> {
    const scoped = this.scopedPort(deviceId);
    if (scoped !== undefined) {
      await scoped.unsubscribe(topics);
      return this.scopedResponse(undefined);
    }
    const arg = new SubscribeArgs();
    arg.topics = topics;
    const args: Object[] = [arg];
    const opts = new DlInvokeOptions();
    opts.channel = 'device-link:unsubscribe';
    opts.args = args;
    opts.timeoutMs = timeoutMs;
    const env = await this.invoke(deviceId, opts);
    assertInvokeSucceeded(env);
    return env;
  }

  /** 更新自身 presence（fire-and-forget）。 */
  setPresence(remoteControlEnabled: boolean, busy: boolean): void {
    const p = new PresenceSetPayload();
    p.remoteControlEnabled = remoteControlEnabled;
    p.busy = busy;
    const env = new Envelope();
    env.kind = EnvelopeKind.PRESENCE_SET;
    env.payload = p;
    this.sendEnvelope(env);
  }

  // ─── 内部 ───────────────────────────────────────────────────────────────────

  private requestEnvelope(
    kind: string,
    dst: string,
    channel: string,
    args: Object[],
    timeoutMs: number,
    preSend: (() => void) | undefined = undefined,
    trace: ((phase: string, requestId: string) => void) | undefined = undefined,
    transfer: Record<string, Object> | undefined = undefined,
  ): Promise<Envelope> {
    const doSend = (): Promise<Envelope> => {
      if (this.status !== 'online') {
        return Promise.reject(new DlError('NOT_CONNECTED', 'not online'));
      }
      preSend?.();
      const id = this.nextId();
      const env = new Envelope();
      env.kind = kind;
      env.id = id;
      env.dst = dst;
      if (kind === EnvelopeKind.INVOKE) {
        const ip = new InvokePayloadForSend();
        ip.channel = channel;
        ip.args = args;
        ip.transfer = transfer;
        env.payload = ip;
      } else {
        env.payload = args.length > 0 ? args[0] : undefined;
        if (kind === EnvelopeKind.LINK_OPEN) {
          (env.payload as LinkOpenPayload).transportAttestation = this.opts.transportAttestation(dst, id);
        }
      }
      return new Promise<Envelope>((resolve, reject) => {
        const req = new PendingRequest();
        req.deviceId = dst;
        req.boundedRead = kind === EnvelopeKind.INVOKE && (SESSION_READS.includes(channel) || isControllerCoalescibleListingChannel(channel) || channel === 'local-db:messages:view' || transfer !== undefined);
        let finishRead: (() => void) | undefined;
        req.resolve = (value: Envelope): void => { finishRead?.(); resolve(value); };
        req.reject = (error: DlError): void => { finishRead?.(); reject(error); };
        if (kind === EnvelopeKind.LINK_OPEN) {
          const opening = new LinkOpenRetry(env);
          opening.preSend = preSend;
          req.opening = opening;
          for (const delay of [5000, 15000]) {
            if (delay < timeoutMs) opening.timers.push(setTimeout((): void => this.resendOpening(opening, false), delay));
          }
          const stop = (): void => opening.timers.forEach((timer: number): void => clearTimeout(timer));
          req.resolve = (value: Envelope): void => { stop(); resolve(value); };
          req.reject = (error: DlError): void => { stop(); reject(error); };
        }
        req.label = `${kind}:${channel}`;
        req.trace = trace;
        req.timer = setTimeout(() => {
          this.pending.delete(id);
          trace?.('invoke_timeout', id);
          req.reject(new DlError('INVOKE_TIMEOUT',
            `${kind} ${channel} timeout after ${timeoutMs}ms`, req.inFlight));
        }, timeoutMs);
        this.pending.set(id, req);
        // 在进入 send 前先按“可能已发出”处理；即使适配器同步触发 close，
        // failAllPending 也不能把这次写请求误判为可自动重放。
        if (this.opts.sharedTaskTransport && kind === EnvelopeKind.INVOKE) req.guestSocket = this.ws;
        req.inFlight = true;
        let sent = false;
        try {
          trace?.('adapter_send_start', id);
          sent = this.sendEnvelope(env, channel === 'device-link:file-peer' || channel === 'maker:input:enqueue' ? (): void => {
            if (!this.pending.has(id)) {
              if (channel === 'device-link:file-peer') throw new Error('FILE_PEER_EXPIRED');
              throw new DlError('CANCELLED', 'invoke no longer pending', false);
            }
            preSend?.();
          } : kind === EnvelopeKind.LINK_OPEN ? preSend : undefined);
          if (sent && kind === EnvelopeKind.INVOKE && invokePhysicalPeerId(dst) === dst && this.pending.has(id)) {
            finishRead = this.ws?.watchRead?.(dst, channel);
          }
          trace?.(sent ? 'adapter_accepted' : 'adapter_rejected', id);
        } catch (e) {
          this.pending.delete(id);
          this.clearTimer(req.timer);
          const message = safeErrorMessage(e);
          trace?.('adapter_error', id);
          finishRead?.();
          if ((channel === 'device-link:file-peer' || channel === 'maker:input:enqueue') && e instanceof Error) reject(e);
          else req.reject(new DlError('SEND_FAILED', message, true));
          return;
        }
        if (!sent) {
          req.inFlight = false;
          this.pending.delete(id);
          this.clearTimer(req.timer);
          req.reject(new DlError('NOT_CONNECTED', 'socket unavailable before send'));
        }
      });
    };
    if (kind === EnvelopeKind.LINK_OPEN) {
      const deadline = Date.now() + timeoutMs;
      const open = async (): Promise<Envelope> => {
        if (this.status !== 'online' && !await this.waitUntilOnline(timeoutMs)) {
          throw new DlError('NOT_CONNECTED', 'wait online timeout');
        }
        while (this.backgroundAt >= 0 && Date.now() >= this.sendHoldUntil && !this.paused && !this.stopped
          && Date.now() < deadline) {
          await delay(Math.min(200, deadline - Date.now()));
        }
        return doSend();
      };
      return open();
    }
    if (this.status === 'online') {
      return doSend();
    }
    // 未在线：等待连接就绪（连接中 / 重连中不立即失败，让首拉与手动重试自动恢复）。
    return this.waitUntilOnline(timeoutMs).then((ok: boolean) => {
      if (!ok) {
        return Promise.reject(new DlError('NOT_CONNECTED', 'wait online timeout'));
      }
      return doSend();
    });
  }

  private resendOpening(opening: LinkOpenRetry, presence: boolean): void {
    if (this.status !== 'online' || opening.disabled || opening.attempts >= 2) return;
    const interval = presence && opening.offline ? (opening.attempts === 0 ? 0 : 500) : 1500;
    if (Date.now() - opening.lastSent < interval) return;
    const id = opening.envelope.id;
    const request = this.pending.get(id);
    if (!request?.inFlight || request.opening !== opening) return;
    if (presence) opening.offline = false;
    try {
      if (!this.canStartUpload()) return;
      opening.preSend?.();
      if (!this.sendEnvelope(opening.envelope, opening.preSend)) return;
      opening.attempts++;
      opening.lastSent = Date.now();
    } catch (_) {}
  }

  private sendEnvelope(env: Envelope, beforeSend?: () => void): boolean {
    const ws = this.ws;
    if (!ws) return false;
    return ws.send(encodeEnvelope(env), beforeSend);
  }

  private takePending(id: string): PendingRequest | undefined {
    const req = this.pending.get(id);
    if (req === undefined) return undefined;
    this.pending.delete(id);
    return req;
  }

  private failAllPending(err: DlError): void {
    this.invokeScheduler.clearPhysical(err);
    this.pending.forEach((req: PendingRequest, id: string) => {
      this.clearTimer(req.timer);
      req.reject(new DlError(err.code, err.message, err.inFlight || req.inFlight));
    });
    this.pending.clear();
  }

  private startHeartbeat(): void {
    this.clearTimer(this.heartbeatTimer);
    this.pongMiss = 0;
    this.heartbeatTimer = setInterval(() => {
      const env = new Envelope();
      env.kind = EnvelopeKind.PING;
      env.id = `ping-${this.nextSeq()}`;
      this.sendEnvelope(env);
      this.pongMiss += 1;
      if (this.pongMiss >= PONG_MISS_LIMIT) {
        hilog.warn(DOMAIN, TAG, 'heartbeat dead, force reconnect');
        this.clearTimer(this.heartbeatTimer);
        this.failAllPending(new DlError('NOT_CONNECTED', 'heartbeat dead'));
        this.ws?.terminate();
        this.ws = undefined;
        // 心跳判死同样中断稳定期，旧计时器不得在新连接上清掉拥塞状态。
        this.clearTimer(this.stableTimer);
        this.stableTimer = -1;
        this.clearTimer(this.congestionStableTimer);
        this.congestionStableTimer = -1;
        // 心跳判死不是 relay 拥塞信号：只推进代次，不累计 1013 streak。
        this.stability.noteClosed(0);
        if (!this.stopped) this.scheduleReconnect('heartbeat-dead');
      }
    }, PING_INTERVAL_MS);
  }

  ownerConnectionAttemptFailed(): boolean {
    return this.status === 'connecting' && !this.helloAcked && this.reconnectTimer >= 0;
  }

  private scheduleReconnect(reason: string): void {
    if (this.stopped) return;
    if (this.reconnectTimer >= 0) return;
    const delay = this.opts.reconnectWaitMs?.() || this.stability.nextReconnectDelayMs(Math.random());
    this.setStatus('connecting');
    hilog.info(DOMAIN, TAG,
      'reconnect in %{public}d ms (reason=%{public}s congestion=%{public}d)',
      delay, reason, this.stability.getCongestionStreak());
    this.reconnectTimer = setTimeout(() => {
      this.reconnectTimer = -1;
      void this.connect(reason);
    }, delay);
    if (this.ownerConnectionAttemptFailed()) this.opts.events.onConnectionAttemptFailed();
  }

  private setStatus(s: string): void {
    if (this.status === s) return;
    this.status = s;
    if (s !== 'online') {
      this.clearReadBuffers();
      this.transportEpoch += 1;
      this.peerCapabilities.clear();
    }
    this.opts.events.onStatus(s);
  }

  private nextId(): string {
    return `r${this.nextSeq()}`;
  }

  private nextSeq(): number {
    this.requestSeq += 1;
    return this.requestSeq;
  }

  private clearTimer(timer: number): void {
    if (timer >= 0) {
      clearTimeout(timer);
    }
  }

  private clearAllTimers(): void {
    this.clearTimer(this.reconnectTimer);
    this.reconnectTimer = -1;
    this.clearTimer(this.handshakeTimer);
    this.handshakeTimer = -1;
    this.clearTimer(this.heartbeatTimer);
    this.connectionAttempt.clear();
    this.heartbeatTimer = -1;
    this.clearTimer(this.stableTimer);
    this.stableTimer = -1;
    this.clearTimer(this.congestionStableTimer);
    this.congestionStableTimer = -1;
    // 显式停止时完整回收：推进代次让所有在途稳定窗结算作废。
    this.stability.noteClosed(0);
  }

  private payloadObj(env: Envelope): Record<string, Object> {
    if (env.payload !== undefined && typeof env.payload === 'object') {
      return env.payload as Record<string, Object>;
    }
    return {};
  }

  private readStr(obj: Record<string, Object>, key: string): string {
    const v = obj[key];
    return typeof v === 'string' ? v : '';
  }

  private readNum(obj: Record<string, Object>, key: string, def: number): number {
    const v = obj[key];
    return typeof v === 'number' ? v : def;
  }

  private readBool(obj: Record<string, Object>, key: string, def: boolean): boolean {
    const v = obj[key];
    return typeof v === 'boolean' ? v : def;
  }
}

class InvokePayloadForSend {
  channel: string = '';
  args: Object[] = [];
  transfer: Record<string, Object> | undefined = undefined;
}

/** device-link:subscribe / unsubscribe 的控制帧参数。 */
class SubscribeArgs {
  topics: string[] = [];
  controllerName: string = '';
  capabilities: string[] = [];
}
