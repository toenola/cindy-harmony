import { hilog } from '@kit.PerformanceAnalysisKit';
import { DlError } from '../device-link/DlProtocol';
import {
  boundByokEngines, PluginEngine, PluginEngineModel, PluginUsage, acceptsPluginModel, findPluginEngine, remotePluginRows, normalizePluginEngines, normalizePluginUsage, pluginEngineKey,
} from './PluginEngines';

export class PluginPickerPeer {
  id: string = '';
  name: string = '';
  online: boolean = false;
}

type PluginRead = (deviceId: string, channel: string, args: Object[], current: () => boolean) => Promise<Object | undefined>;

class CachedPluginUsage {
  result: Promise<PluginUsage | null> = Promise.resolve(null);
  freshUntil: number = Infinity;
}

const CACHE_MS = 60000;
const FAILURE_DELAYS_MS: number[] = [5000, 10000, 20000, 60000];
const NO_BACKOFF_CODES: string[] = ['PLUGIN_ENGINE_READ_NOT_CURRENT', 'CHANNEL_NOT_ALLOWED',
  'DEVICE_LINK_CHANNEL_NOT_ALLOWED', 'INVALID_PARAMS', 'PRECONDITION_FAILED', 'PERMISSION_DENIED',
  'ACCESS_REVOKED', 'NOT_FOUND'];

class PluginReadBackoff {
  step: number = 0;
  retryAt: number = 0;
}

function backoffEligible(error: Object): boolean {
  const message = error instanceof Error ? error.message : '';
  const code = error instanceof DlError ? error.code : /^\[([A-Z_]+)\]/.exec(message)?.[1] ?? message;
  return !NO_BACKOFF_CODES.includes(code);
}

export class PluginEngineStore {
  private scope: string = '';
  private bound: Map<string, PluginEngine[]> = new Map();

  boundEngines(device: string): PluginEngine[] {
    this.syncScope();
    return this.bound.get(device) ?? [];
  }

  updateBound(device: string, payload: Object | undefined): void {
    this.syncScope();
    this.bound.set(device, boundByokEngines(payload));
  }

  async readBound(device: string, current: () => boolean): Promise<PluginEngine[]> {
    const options: Record<string, Object> = { 'capabilities': ['provider-logo-kinds-v2', 'mobile-bound-byok-picker-v1'] };
    const payload = await this.read(device, 'maker:provider:list', [options], current);
    if (!current()) return [];
    this.updateBound(device, payload);
    return this.bound.get(device) ?? [];
  }

  private engines: Map<string, PluginEngine[]> = new Map<string, PluginEngine[]>();
  private fresh: Map<string, number> = new Map<string, number>();
  private reading: Map<string, Promise<PluginEngine[]>> = new Map<string, Promise<PluginEngine[]>>();
  private readTokens: Map<string, Object> = new Map();
  private usage: Map<string, Map<string, CachedPluginUsage>> = new Map<string, Map<string, CachedPluginUsage>>();

  private readonly backoff: Map<string, PluginReadBackoff> = new Map();
  private readonly owner: () => string;
  private readonly read: PluginRead;
  private readonly now: () => number;

  constructor(owner: () => string, read: PluginRead, now: () => number = () => Date.now()) {
    this.owner = owner;
    this.read = read;
    this.now = now;
  }

  private syncScope(): string {
    const scope = this.owner();
    if (scope !== this.scope) {
      this.scope = scope;
      this.engines.clear();
      this.bound.clear();
      this.fresh.clear();
      this.reading.clear();
      this.readTokens.clear();
      this.usage.clear();
      this.backoff.clear();
    }
    return scope;
  }

  listCached(deviceId: string): PluginEngine[] {
    this.syncScope();
    return this.engines.get(deviceId) ?? [];
  }

  find(deviceId: string, providerId: string): PluginEngine | undefined {
    this.syncScope();
    if (providerId.includes('@byok-')) return this.bound.get(deviceId)?.find((row: PluginEngine) => row.providerId === providerId);
    return findPluginEngine(this.listCached(deviceId), providerId);
  }

  invalidate(device: string): void {
    this.readTokens.delete(device);
    this.reading.delete(device);
    this.engines.delete(device);
    this.bound.delete(device);
    this.fresh.delete(device);
    this.usage.delete(device);
    this.backoff.delete(device);
  }

  load(deviceId: string, refresh: boolean = false): Promise<PluginEngine[]> {
    const scope = this.syncScope();
    if (!scope || !deviceId) return Promise.resolve([]);
    const previous = this.engines.get(deviceId) ?? [];
    if (!refresh && (this.fresh.get(deviceId) ?? 0) > Date.now()) return Promise.resolve(previous);
    if (!refresh && (this.backoff.get(deviceId)?.retryAt ?? 0) > this.now()) return Promise.resolve(previous);
    if (refresh) this.fresh.delete(deviceId);
    const pending = this.reading.get(deviceId);
    if (!refresh && pending !== undefined) return pending;
    const token = new Object();
    this.readTokens.set(deviceId, token);
    const current = (): boolean => scope === this.owner() && this.readTokens.get(deviceId) === token;
    const request = this.read(deviceId, 'maker:list-plugin-engines', [], current);
    const run: Promise<PluginEngine[]> = request.then((raw: Object | undefined): PluginEngine[] => {
      if (!current()) return [];
      if (!Array.isArray(raw)) {
        this.recordReadFailure(deviceId);
        hilog.debug(0, 'CindyPluginMark', 'catalog_invalid');
        return previous;
      }
      this.backoff.delete(deviceId);
      const next = normalizePluginEngines(raw);
      hilog.debug(0, 'CindyPluginMark', 'catalog_loaded engines=%{public}d icons=%{public}d',
        next.length, next.filter((engine: PluginEngine): boolean => !!engine.iconDataUrl).length);
      this.engines.set(deviceId, next);
      this.fresh.set(deviceId, Date.now() + CACHE_MS);
      const entries = this.usage.get(deviceId);
      entries?.forEach((_read: CachedPluginUsage, id: string): void => {
        if (findPluginEngine(next, id)?.reportsUsage !== true) entries.delete(id);
      });
      return next;
    }).catch((error: Object): PluginEngine[] => {
      if (!current()) return [];
      if (backoffEligible(error)) this.recordReadFailure(deviceId);
      else this.backoff.delete(deviceId);
      hilog.debug(0, 'CindyPluginMark', 'catalog_read_failed');
      return previous;
    }).finally((): void => {
      if (this.reading.get(deviceId) === run) this.reading.delete(deviceId);
    });
    this.reading.set(deviceId, run);
    return run;
  }

  private recordReadFailure(deviceId: string): void {
    const entry = this.backoff.get(deviceId) ?? new PluginReadBackoff();
    entry.retryAt = this.now() + FAILURE_DELAYS_MS[entry.step];
    entry.step = Math.min(entry.step + 1, FAILURE_DELAYS_MS.length - 1);
    this.backoff.set(deviceId, entry);
  }

  async verifyRecovered(device: string, provider: string, model: string, remote: boolean): Promise<boolean> {
    const scope = this.syncScope();
    if (provider.includes('@byok-')) {
      if (remote) return false;
      const bound = await this.readBound(device, (): boolean => scope === this.owner());
      const match = findPluginEngine(bound, provider);
      return !!match && acceptsPluginModel(match, model);
    }
    const rows = await this.load(device, true);
    if (scope !== this.owner() || !this.fresh.has(device) || this.engines.get(device) !== rows) return false;
    const engine = findPluginEngine(rows, provider, remote);
    return engine?.availability === 'available' && (!remote || engine.remoteEnabled)
      && acceptsPluginModel(engine, model);
  }

  async loadPicker(host: string, peers: PluginPickerPeer[], current: () => boolean,
    update: (rows: PluginEngine[]) => void): Promise<void> {
    const owner = this.syncScope();
    const active = (): boolean => owner === this.owner() && current();
    if (!active()) return;
    const local = await this.load(host);
    if (!active()) return;
    let rows = local;
    update(rows);
    const online = peers.filter((peer: PluginPickerPeer): boolean =>
      peer.online && peer.id !== host);
    let next = 0;
    const readPeer = async (): Promise<void> => {
      while (active() && next < online.length) {
        const peer = online[next++];
        const result = await this.load(peer.id);
        if (!active()) return;
        rows = rows.concat(remotePluginRows(result, peer.id, peer.name));
        update(rows);
      }
    };
    await Promise.all([readPeer(), readPeer(), readPeer()]);
  }

  readUsage(deviceId: string, providerId: string): Promise<PluginUsage | null> {
    if (providerId.includes('~')) return Promise.resolve(null);
    const scope = this.syncScope();
    const key = pluginEngineKey(providerId);
    if (!scope || !deviceId || !key) return Promise.resolve(null);
    const engines = this.engines.get(deviceId);
    if (engines !== undefined && findPluginEngine(engines, providerId)?.reportsUsage !== true) return Promise.resolve(null);
    const entries = this.usage.get(deviceId) ?? new Map<string, CachedPluginUsage>();
    const now = Date.now();
    const previous = entries.get(providerId);
    if (previous !== undefined && now < previous.freshUntil) return previous.result;
    entries.forEach((entry: CachedPluginUsage, id: string): void => {
      if (entry.freshUntil <= now) entries.delete(id);
    });
    const entry = new CachedPluginUsage();
    entries.set(providerId, entry);
    this.usage.set(deviceId, entries);
    const current = (): boolean => scope === this.owner() && entries.get(providerId) === entry;
    entry.result = this.read(deviceId, 'maker:get-plugin-engine-usage', [key], current)
      .then((raw: Object | undefined): PluginUsage | null => current() ? normalizePluginUsage(raw) : null)
      .catch((): null => null).finally((): void => { entry.freshUntil = now + CACHE_MS; });
    return entry.result;
  }
}
