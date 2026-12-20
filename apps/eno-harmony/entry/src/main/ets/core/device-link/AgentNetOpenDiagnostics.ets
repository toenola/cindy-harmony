export enum AgentNetOpenStep {
  Prepare,
  NativeEngine,
  PortableHandshake,
  NotifyOpen,
  NetworkObserver,
}

const ERROR_NAMES = ['Error', 'TypeError', 'RangeError', 'ReferenceError', 'SyntaxError', 'URIError', 'BusinessError'];
const OPEN_ERROR_CODES: string[] = [
  'AGENT_NET_CANCELLED', 'AGENT_NET_CLOSED', 'AGENT_NET_COMMAND_FAILED', 'AGENT_NET_CONNECTION_CLOSED',
  'AGENT_NET_CREATE_FAILED', 'AGENT_NET_ENGINE_CLOSED', 'AGENT_NET_ENGINE_FAILED', 'AGENT_NET_ENGINE_REQUIRED',
  'AGENT_NET_HANDSHAKE_TIMEOUT', 'AGENT_NET_IDENTITY_CHANGED', 'AGENT_NET_INIT_FAILED', 'AGENT_NET_INVALID_COMMAND',
  'AGENT_NET_INVALID_HANDLE', 'AGENT_NET_INVALID_OPTIONS', 'AGENT_NET_NATIVE_COMMAND_FAILED',
  'AGENT_NET_NATIVE_EXPORTS_UNAVAILABLE', 'AGENT_NET_NATIVE_UPDATE_REQUIRED', 'AGENT_NET_NETWORK_ERROR',
  'AGENT_NET_ORIGIN_MISMATCH', 'AGENT_NET_RECEIVE_BACKPRESSURE', 'AGENT_NET_REQUEST_FAILED',
  'AGENT_NET_REQUEST_TIMEOUT', 'AGENT_NET_ROUTE_CHANGED', 'AGENT_NET_SOCKET_CLOSED', 'AGENT_NET_SOCKET_ERROR',
  'AGENT_NET_UPGRADE_UNCONFIRMED', 'IDENTITY_CERTIFICATE_MISMATCH', 'INVALID_CONTROL', 'INVALID_DATAGRAM_FRAME',
  'INVALID_HELLO', 'INVALID_NATIVE_IO', 'INVALID_NATIVE_RANDOM', 'NATIVE_PEER_LIST_REQUIRED',
  'NATIVE_TRANSPORT_CLOSED', 'SECURE_AGENT_NET_URL_REQUIRED', 'UNTRUSTED_DIRECTORY',
];
const FAILURE_INTERVAL_MS = 60_000;
const FAILURE_KEY_LIMIT = 64;

export class AgentNetOpenFailure {
  stage: string = 'OTHER';
  operation: string = 'AgentNetSocket.open';
  name: string = 'Unknown';
  businessError: boolean = false;
  code: number = 0;
  errorCode: string = '-';
}

function isOpenErrorCode(value: string): boolean {
  return OPEN_ERROR_CODES.includes(value) || /^AGENT_NET_(UPGRADE_[1-5][0-9]{2}|CLOSED_[1-4][0-9]{3})$/.test(value);
}

export class AgentNetOpenDiagnostics {
  private lastFailure: Map<string, number> = new Map();
  private sequence: number = 0;

  begin(): number { return ++this.sequence; }

  failure(step: AgentNetOpenStep, error: Object | null | undefined, now: number): AgentNetOpenFailure | undefined {
    const result = new AgentNetOpenFailure();
    switch (step) {
      case AgentNetOpenStep.NativeEngine:
        result.stage = 'NATIVE_ENGINE';
        result.operation = 'AgentNetEngine.create';
        break;
      case AgentNetOpenStep.PortableHandshake:
        result.stage = 'PORTABLE_HANDSHAKE';
        result.operation = 'portable.connect';
        break;
      case AgentNetOpenStep.NetworkObserver:
        result.stage = 'NETWORK_OBSERVER';
        result.operation = 'AgentNetSocket.watchNetwork';
        break;
      case AgentNetOpenStep.NotifyOpen:
        result.operation = 'AgentNetSocket.onOpen';
        break;
      default:
        break;
    }
    if (error !== null && typeof error === 'object') {
      const value = error as Record<string, Object>;
      const name = error instanceof Error ? error.name : value['name'];
      if (typeof name === 'string' && ERROR_NAMES.includes(name)) result.name = name;
      const code = value['code'];
      if (typeof code === 'number' && Number.isSafeInteger(code) && code > 0 && code <= 2147483647) {
        result.businessError = true;
        result.code = code;
      } else if (result.name === 'BusinessError') result.businessError = true;
      const message = error instanceof Error ? error.message : '';
      if (typeof code === 'string' && isOpenErrorCode(code)) result.errorCode = code;
      else if (isOpenErrorCode(message)) result.errorCode = message;
    }
    const key = JSON.stringify([result.stage, result.operation, result.name, result.businessError, result.code, result.errorCode]);
    const last = this.lastFailure.get(key);
    if (last !== undefined && now - last >= 0 && now - last < FAILURE_INTERVAL_MS) return undefined;
    this.lastFailure.delete(key);
    this.lastFailure.set(key, now);
    if (this.lastFailure.size > FAILURE_KEY_LIMIT) {
      for (const oldest of this.lastFailure.keys()) {
        this.lastFailure.delete(oldest);
        break;
      }
    }
    return result;
  }
}
