import { InvokeSignal, resolveInvokePriority } from './portable/index';
import { DlError } from './DlProtocol';

const MAX_ACTIVE = 12;
const MAX_BACKGROUND_ACTIVE = 4;
const DETAIL_RESERVE_DELAY_MS = 250;
const MAX_QUEUED = 128;
const MAX_BACKGROUND_QUEUED = 96;

export function isBackgroundInvoke(channel: string, args: Object[] = []): boolean {
  return resolveInvokePriority(channel, undefined, args) === 'background';
}

export function bypassInvokeScheduling(channel: string, args: Object[]): boolean {
  if (channel === 'device-link:subscribe' || channel === 'device-link:unsubscribe') return true;
  const request = args.length > 0 ? args[0] : undefined;
  return channel === 'device-link:remote-desktop:v1' && request !== undefined && request !== null
    && typeof request === 'object' && !Array.isArray(request)
    && (request as Record<string, Object>)['op'] === 'heartbeat';
}

export function invokePhysicalPeerId(peerId: string): string {
  if (peerId.length <= 128 || peerId.length > 2048) return peerId;
  try {
    const parsed: Object = JSON.parse(peerId.replace(/~+$/, '')) as Object;
    if (!Array.isArray(parsed)) return peerId;
    const parts = parsed as Object[];
    if (parts.length !== 4 || typeof parts[0] !== 'string'
      || !/^[A-Za-z0-9][A-Za-z0-9._:-]{0,127}$/.test(parts[0] as string)
      || typeof parts[3] !== 'string' || (parts[3] as string).length < 1
      || (parts[3] as string).length > 128) return peerId;
    if (parts[1] === 'host') {
      if (parts[2] !== null) return peerId;
    } else if (parts[1] === 'guest') {
      if (typeof parts[2] !== 'string'
        || !/^[A-Za-z0-9][A-Za-z0-9._:-]{0,127}$/.test(parts[2] as string)) return peerId;
    } else {
      return peerId;
    }
    return JSON.stringify(parts).padEnd(129, '~') === peerId ? parts[3] as string : peerId;
  } catch (_error) {
    return peerId;
  }
}

export function invokeCancelled(signal: InvokeSignal): Error {
  return signal.reason ?? new DlError('NOT_CONNECTED', 'view package transfer cancelled');
}

class InvokeJob {
  peerId: string = '';
  background: boolean = false;
  interactive: boolean = false;
  latestTask: string = '';
  detailSince: number = -1;
  start: () => void = () => {};
  cancel: (error: DlError) => void = (_error: DlError) => {};
}

class PeerQueue {
  active: number = 0;
  interactive: number = 0;
  background: number = 0;
  jobs: InvokeJob[] = [];
  running: Set<InvokeJob> = new Set();
}

export class InvokeScheduler {
  private peers: Map<string, PeerQueue> = new Map();
  private now: () => number;

  constructor(now: () => number = () => Date.now()) {
    this.now = now;
  }

  hasForegroundBacklog(peerId: string): boolean {
    const state = this.peers.get(invokePhysicalPeerId(peerId));
    return state !== undefined && (state.interactive > 0 || state.jobs.some((job: InvokeJob) => !job.background));
  }

  run<T>(peerId: string, background: boolean, waitMs: number, run: () => Promise<T>, interactive: boolean = false,
    signal?: InvokeSignal, channel: string = '', args: Object[] = []): Promise<T> {
    if (signal?.aborted) return Promise.reject(invokeCancelled(signal));
    const deviceId = invokePhysicalPeerId(peerId);
    let peer = this.peers.get(deviceId);
    if (peer === undefined) {
      peer = new PeerQueue();
      this.peers.set(deviceId, peer);
    }
    const state = peer;
    if (state.jobs.length >= (background ? MAX_BACKGROUND_QUEUED : MAX_QUEUED) && !(interactive && state.active < MAX_ACTIVE + 2)) {
      return Promise.reject(new DlError('BACKPRESSURE', 'local remote invoke queue is full'));
    }
    return new Promise<T>((resolve, reject) => {
      const queuedAt = this.now();
      const job = new InvokeJob();
      let timer: number = -1;
      let detailTimer: number = -1;
      job.peerId = peerId;
      job.background = background;
      job.interactive = interactive;
      if (!background && !interactive) {
        const request = args[1] as Record<string, Object> | undefined;
        if (channel === 'local-db:messages:view' && typeof args[0] === 'string' && request?.['before'] == null) {
          job.latestTask = args[0] as string;
        }
        if (channel === 'local-db:sessions:get') job.detailSince = queuedAt;
      }
      const clearTimers = (): void => {
        if (timer >= 0) clearTimeout(timer);
        if (detailTimer >= 0) clearTimeout(detailTimer);
      };
      const abort = (): void => {
        const index = state.jobs.indexOf(job);
        if (index < 0 || !signal) return;
        state.jobs.splice(index, 1);
        clearTimers();
        signal.removeEventListener('abort', abort);
        reject(invokeCancelled(signal));
        this.drain(deviceId, state);
      };
      signal?.addEventListener('abort', abort);
      job.cancel = (error: DlError): void => {
        signal?.removeEventListener('abort', abort);
        clearTimers();
        reject(new DlError(error.code, error.message));
      };
      job.start = (): void => {
        signal?.removeEventListener('abort', abort);
        clearTimers();
        if (this.now() - queuedAt >= waitMs) {
          reject(new DlError('BACKPRESSURE', 'remote invoke expired before dispatch'));
          return;
        }
        state.active += 1;
        state.running.add(job);
        if (interactive) state.interactive += 1;
        if (background) state.background += 1;
        let result: Promise<T>;
        try {
          result = run();
        } catch (error) {
          result = Promise.reject(error);
        }
        void result.then(resolve, reject).finally(() => {
          state.active -= 1;
          state.running.delete(job);
          if (interactive) state.interactive -= 1;
          if (background) state.background -= 1;
          this.drain(deviceId, state);
        });
      };
      timer = setTimeout(() => {
        const index = state.jobs.indexOf(job);
        if (index < 0) return;
        state.jobs.splice(index, 1);
        job.cancel(new DlError('BACKPRESSURE', 'remote invoke expired before dispatch'));
        this.drain(deviceId, state);
      }, waitMs);
      state.jobs.push(job);
      this.drain(deviceId, state);
      if (job.detailSince >= 0 && state.jobs.includes(job) && waitMs > DETAIL_RESERVE_DELAY_MS) {
        detailTimer = setTimeout((): void => this.drain(deviceId, state), DETAIL_RESERVE_DELAY_MS);
      }
    });
  }

  cancel(peerId: string, error: DlError): void {
    const deviceId = invokePhysicalPeerId(peerId);
    const state = this.peers.get(deviceId);
    if (state === undefined) return;
    const cancelled = state.jobs.filter((job: InvokeJob) => job.peerId === peerId);
    state.jobs = state.jobs.filter((job: InvokeJob) => job.peerId !== peerId);
    for (const job of cancelled) job.cancel(error);
    this.drain(deviceId, state);
  }

  clear(error: DlError): void {
    this.peers.forEach((state: PeerQueue, peerId: string) => {
      for (const job of state.jobs.splice(0)) job.cancel(error);
      this.drain(peerId, state);
    });
  }

  /** The owner socket has no authority over jobs dispatched by registered scoped transports. */
  clearPhysical(error: DlError): void {
    this.peers.forEach((state: PeerQueue, deviceId: string) => {
      const cancelled = state.jobs.filter((job: InvokeJob) => invokePhysicalPeerId(job.peerId) === job.peerId);
      state.jobs = state.jobs.filter((job: InvokeJob) => invokePhysicalPeerId(job.peerId) !== job.peerId);
      for (const job of cancelled) job.cancel(error);
      this.drain(deviceId, state);
    });
  }

  private drain(peerId: string, state: PeerQueue): void {
    while (state.active < MAX_ACTIVE + 2 && state.jobs.length > 0) {
      let index = state.jobs.findIndex((job: InvokeJob) => job.interactive);
      if (index < 0 && state.active === MAX_ACTIVE) {
        const running = Array.from(state.running);
        const pages = running.filter((job: InvokeJob): boolean => job.latestTask.length > 0);
        if (pages.length === 0) {
          index = state.jobs.findIndex((job: InvokeJob): boolean => job.latestTask.length > 0);
        } else if (pages.length === 1) {
          const current = pages[0];
          index = state.jobs.findIndex((job: InvokeJob): boolean => job.latestTask.length > 0
            && (job.latestTask !== current.latestTask || job.peerId !== current.peerId));
        }
        if (index < 0 && !running.some((job: InvokeJob): boolean => job.detailSince >= 0)) {
          const now = this.now();
          index = state.jobs.findIndex((job: InvokeJob): boolean =>
            job.detailSince >= 0 && now - job.detailSince >= DETAIL_RESERVE_DELAY_MS);
        }
      }
      if (index < 0 && state.active >= MAX_ACTIVE) break;
      if (index < 0) index = state.jobs.findIndex((job: InvokeJob) => !job.background);
      if (index < 0) {
        if (state.background >= MAX_BACKGROUND_ACTIVE) break;
        index = 0;
      }
      state.jobs.splice(index, 1)[0].start();
    }
    if (state.active === 0 && state.jobs.length === 0) this.peers.delete(peerId);
  }
}
