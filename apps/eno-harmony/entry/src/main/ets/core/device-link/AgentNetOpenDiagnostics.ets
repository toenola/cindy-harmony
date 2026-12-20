export enum AgentNetOpenStep {
  Prepare,
  NativeEngine,
  PortableHandshake,
  NotifyOpen,
  NetworkObserver,
}

const ERROR_NAMES = ['Error', 'TypeError', 'RangeError', 'ReferenceError', 'SyntaxError', 'URIError', 'BusinessError'];
const FAILURE_INTERVAL_MS = 60_000;
const FAILURE_KEY_LIMIT = 64;

export class AgentNetOpenFailure {
  stage: string = 'OTHER';
  operation: string = 'AgentNetSocket.open';
  name: string = 'Unknown';
  businessError: boolean = false;
  code: number = 0;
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
    }
    const key = JSON.stringify([result.stage, result.operation, result.name, result.businessError, result.code]);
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
