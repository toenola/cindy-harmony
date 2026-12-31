/**
 * 远程 Agent：同账号其他电脑上的模型目录（v1.3.5 D2）。
 *
 * 行为事实源：`apps/mobile/src/session/remoteAgentCatalogs.ts`、`useRemoteAgentCatalogs.ts`、
 * `sessionAgentSwitch.ts`（resolveAgentLocationPick）、`packages/model-providers/src/remoteModels.ts`。
 *
 * - 手机直接经 device-link 向那台电脑取 `maker:provider:list`，只保留开了「允许被远程调用」的供应商，
 *   并按 `remoteModelIds` 收窄模型；读的是 Cindy 电脑端，不直连模型厂商。
 * - 有缓存先用缓存，再在后台刷新；读不到只影响那一台，绝不挡住被控电脑自己的目录。
 */

import { CatalogDisplayLease, CatalogReadTime, catalogAccessDenied } from './CatalogDisplayLease';
import { DlClient, DlInvokeOptions } from '../device-link/DlClient';
import { PresenceSnapshot } from '../device-link/DlProtocol';
import {
  ComposerModelOption, ModelSelectionHint, ProviderListOptions, parseModelVisibilityOverrides, parseProviderModelOptions, providerCatalogUnavailable,
} from '../ComposerCatalog';
import { deviceDisplayName } from './DeviceDisplayName';
import { readBool, readStr, recordOrEmpty } from './TaskModels';
import { unwrapInvokeResult } from './TaskStore';
import { isTransientRemoteError } from './homeActions';
import { pluginEngineKey } from '../plugin-engines/PluginEngines';

export const PROVIDER_LIST_CHANNEL = 'maker:provider:list';
const CATALOG_RETRY_DELAYS: number[] = [5000, 10000, 20000, 60000];
const SHARE_RETRY_COOLDOWN_MS = 10000;

interface CatalogBackoff {
  failures: number;
  retryAt: number;
}

function recordCatalogFailure(failuresByDevice: Map<string, CatalogBackoff>, device: string): void {
  const failures = (failuresByDevice.get(device)?.failures ?? 0) + 1;
  const delay = CATALOG_RETRY_DELAYS[Math.min(failures - 1, CATALOG_RETRY_DELAYS.length - 1)];
  const next: CatalogBackoff = { failures, retryAt: Date.now() + delay };
  failuresByDevice.set(device, next);
}

export class RemoteAgentLocations {
  devices: Set<string> = new Set();
  complete: boolean = false;
  readAt: number = Date.now();
  retained: boolean = false;
}

function parseRemoteAgentLocations(value: Object | undefined): RemoteAgentLocations {
  const raw = recordOrEmpty(value);
  const result = new RemoteAgentLocations();
  const rows = raw['locations'];
  if (!Array.isArray(rows)) throw new Error('INVALID_MODEL_LOCATIONS');
  result.complete = raw['status'] === 'complete';
  for (const row of rows as Object[]) {
    const id = readStr(recordOrEmpty(row), 'agentDeviceId');
    if (id && !id.startsWith('share:')) result.devices.add(id);
  }
  return result;
}

/** 一台可选电脑的目录状态；payload 只含开了远程调用的供应商。 */
export class RemoteAgentCatalog {
  deviceId: string = '';
  name: string = '';
  /** loading = 还没读到；error = 读不到（离线 / 没开远程控制 / 旧版本）且没有缓存。 */
  status: string = 'loading';
  /** 此刻连不上，只因任务的 Agent 在这台才留在清单里；目录可能来自缓存。 */
  offline: boolean = false;
  /** 与 `maker:provider:list` 同形的 `{ providers, modelVisibilityOverrides }`；没有时为 undefined。 */
  payload: Object | undefined = undefined;
  shareProvider: string = '';
  shareLabel: string = '';
  shareOwner: string = '';
  sharePaused: boolean = false;
  shareHostOffline: boolean = false;
  shareTrusted: boolean = false;
  recoverable: boolean = false;
}

export function remoteCatalogNamePending(catalog: RemoteAgentCatalog | undefined): boolean {
  return catalog === undefined || catalog.status === 'loading' || (catalog.status === 'error' && catalog.recoverable);
}

class ReceivedShareCatalogs {
  rows: RemoteAgentCatalog[] = [];
  ready: boolean = false;
  supported: boolean = true;
  readAt: number = Date.now();
  leases: Map<string, CatalogDisplayLease> = new Map();
  missing: Set<string> = new Set();
}

function receivedShareRows(value: Object | undefined, started: CatalogReadTime,
  changed: () => void): ReceivedShareCatalogs {
  const result = new ReceivedShareCatalogs();
  const raw = recordOrEmpty(value);
  const shares = raw['shares'];
  if (!Array.isArray(shares)) throw new Error('INVALID_SHARE_CATALOG');
  result.ready = raw['ready'] !== false;
  const seen = new Set<string>();
  for (const item of (shares as Object[]).slice(0, 64)) {
    const share = recordOrEmpty(item);
    const id = readStr(share, 'shareId');
    const deviceId = readStr(share, 'agentDeviceId');
    const providerId = readStr(share, 'providerId');
    const status = readStr(share, 'status');
    if (!/^[A-Za-z0-9][A-Za-z0-9._:-]{0,127}$/.test(id) || deviceId !== 'share:' + id || seen.has(deviceId)
      || !providerId || (status !== 'active' && status !== 'paused')) continue;
    seen.add(deviceId);
    const row = new RemoteAgentCatalog();
    row.deviceId = deviceId;
    row.shareProvider = providerId;
    row.shareLabel = readStr(share, 'providerLabel') || providerId;
    row.shareOwner = readStr(recordOrEmpty(share['owner']), 'displayName');
    row.sharePaused = status === 'paused';
    row.shareHostOffline = share['hostOnline'] !== true && share['standbyOnline'] !== true;
    row.offline = row.shareHostOffline;
    row.status = 'error';
    row.recoverable = !row.sharePaused;
    result.rows.push(row);
    if (row.sharePaused) continue;
    const catalog = recordOrEmpty(share['catalog']);
    const filtered = remoteAgentProviderList(catalog);
    if (filtered === undefined) { result.missing.add(deviceId); continue; }
    const payload = recordOrEmpty(filtered);
    const providers = payload['providers'] as Object[];
    payload['providers'] = providers.filter((provider: Object) => readStr(recordOrEmpty(provider), 'id') === providerId);
    const lease = new CatalogDisplayLease();
    if (lease.accept(catalog, started, () => {
      if (row.payload !== undefined) {
        row.payload = undefined;
        row.status = 'error';
        changed();
      }
    })) {
      row.payload = payload;
      row.status = 'ready';
      row.shareTrusted = Number(recordOrEmpty(catalog['providerContinuity'])['remainingMs']) > 0;
      row.offline = row.shareHostOffline && !row.shareTrusted;
      result.leases.set(deviceId, lease);
    } else {
      row.recoverable = providers.length > 0;
    }
  }
  return result;
}

function keepReceivedPayloads(previous: ReceivedShareCatalogs, next: ReceivedShareCatalogs): void {
  next.rows = next.rows.map((row: RemoteAgentCatalog): RemoteAgentCatalog => {
    const lease = previous.leases.get(row.deviceId);
    const last = previous.rows.find((item: RemoteAgentCatalog): boolean => item.deviceId === row.deviceId);
    if (!next.missing.has(row.deviceId) || last === undefined || last.shareProvider !== row.shareProvider) return row;
    lease?.checkExpiry();
    if (lease === undefined || last.payload === undefined) return row;
    last.shareLabel = row.shareLabel;
    last.shareOwner = row.shareOwner;
    last.shareHostOffline = row.shareHostOffline;
    last.offline = row.shareHostOffline && !last.shareTrusted;
    previous.leases.delete(row.deviceId);
    next.leases.set(row.deviceId, lease);
    return last;
  });
}

export class RemoteAgentDevice {
  deviceId: string = '';
  name: string = '';
  canOpen: boolean = false;
  offline: boolean = false;
}

/** 被控电脑的目录带「允许被远程调用」标记，说明它认得远程 Agent 的位置参数。 */
export function remoteAgentLocationSupported(value: Object | undefined): boolean {
  const providers = recordOrEmpty(value)['providers'];
  if (!Array.isArray(providers)) return false;
  for (const provider of providers as Object[]) {
    if (typeof recordOrEmpty(provider)['remoteInvocationEnabled'] === 'boolean') return true;
  }
  return false;
}

/**
 * 那台电脑允许远程调用的供应商（没有该标记的旧数据按未开放处理），并按 `remoteModelIds`
 * 只留允许远程使用的模型。返回与 `maker:provider:list` 同形的结果；不是目录时返回 undefined。
 */
export function remoteAgentProviderList(value: Object | undefined): Object | undefined {
  const root = recordOrEmpty(value);
  const rawProviders = root['providers'];
  if (!Array.isArray(rawProviders)) return undefined;
  const providers: Object[] = [];
  for (const raw of rawProviders as Object[]) {
    const provider = recordOrEmpty(raw);
    if (!readBool(provider, 'remoteInvocationEnabled', false)) continue;
    providers.push(remoteInvocationModels(provider));
  }
  const out: Record<string, Object> = {};
  out['providers'] = providers;
  const overrides = root['modelVisibilityOverrides'];
  if (overrides !== undefined && overrides !== null) out['modelVisibilityOverrides'] = overrides;
  return out;
}

function remoteInvocationModels(provider: Record<string, Object>): Record<string, Object> {
  const ids = provider['remoteModelIds'];
  if (ids === undefined) return provider;
  const allowed = new Set<string>();
  if (Array.isArray(ids) && (ids as Object[]).every((id: Object): boolean => typeof id === 'string')) {
    (ids as Object[]).forEach((id: Object): void => { allowed.add(id as string); });
  }
  const next: Record<string, Object> = {};
  Object.keys(provider).forEach((key: string): void => { next[key] = provider[key]; });
  const models = recordOrEmpty(provider['models']);
  const filtered: Record<string, Object> = {};
  Object.keys(models).forEach((agent: string): void => {
    const list = models[agent];
    filtered[agent] = Array.isArray(list)
      ? (list as Object[]).filter((model: Object): boolean => {
        const id = recordOrEmpty(model)['id'];
        return typeof id === 'string' && allowed.has(id as string);
      })
      : list;
  });
  next['models'] = filtered;
  return next;
}

/**
 * 可以让 Agent 运行的其他电脑：排除被控电脑与没开远程控制的电脑；离线电脑读不了目录不列，
 * 但任务当前（或挂着的）Agent 所在电脑始终保留。可用在前、再按名字，顺序稳定。
 */
export function selectRemoteAgentDevices(devices: PresenceSnapshot[], controlledDeviceId: string,
  keepDeviceIds: string[], unnamed: string): RemoteAgentDevice[] {
  const names = new Map<string, string>();
  for (const device of devices) names.set(device.deviceId, device.deviceName);
  const out: RemoteAgentDevice[] = [];
  for (const device of devices) {
    if (device.deviceId.length === 0 || device.deviceId === controlledDeviceId) continue;
    const canOpen = device.online && device.remoteControlEnabled;
    if (!canOpen && keepDeviceIds.indexOf(device.deviceId) < 0) continue;
    const item = new RemoteAgentDevice();
    item.deviceId = device.deviceId;
    item.name = deviceDisplayName(device.deviceId, device.deviceName, unnamed, names);
    item.canOpen = canOpen;
    item.offline = !device.online;
    out.push(item);
  }
  out.sort((a: RemoteAgentDevice, b: RemoteAgentDevice): number => {
    if (a.canOpen !== b.canOpen) return a.canOpen ? -1 : 1;
    const byName = a.name.localeCompare(b.name);
    return byName !== 0 ? byName : a.deviceId.localeCompare(b.deviceId);
  });
  return out;
}

/**
 * 把各台电脑的远程目录解析成模型行，接在被控电脑自己的目录之后。selection 只作用于 Agent 当前
 * 所在的那台（selectionDeviceId），保证当前模型即使被隐藏也留在目录里。离线电脑的缓存行只为
 * 让用户看到 Agent 在哪台，不能选。
 */
export function remoteAgentModelOptions(catalogs: RemoteAgentCatalog[], agent: string,
  selection: ModelSelectionHint | undefined, selectionDeviceId: string | null, existingHost: string = ''): ComposerModelOption[] {
  const out: ComposerModelOption[] = [];
  for (const catalog of catalogs) {
    if (catalog.payload === undefined) continue;
    const hint = selectionDeviceId === catalog.deviceId ? selection : undefined;
    const options = parseProviderModelOptions(catalog.payload, agent,
      parseModelVisibilityOverrides(catalog.payload), hint, hint !== undefined);
    for (const option of options) {
      option.agentDeviceId = catalog.deviceId;
      option.agentDeviceName = catalog.name;
      if (agent === 'claude-code' && existingHost && catalog.deviceId !== existingHost && !catalog.shareProvider) {
        const stale = recordOrEmpty(recordOrEmpty(catalog.payload)['providerContinuity'])['stale'] === true;
        option.piContextUnverified = stale || !option.contextVerified || option.contextWindow <= 0;
      }
      if (catalog.offline && (catalog.shareProvider || !option.selectedRoute)) option.suspended = true;
      out.push(option);
    }
  }
  return out;
}

/** 选中一行模型时 Agent 位置怎么处理。relocates = false 时位置不变（含撤销挂着的换位置）。 */
export class AgentLocationPick {
  relocates: boolean = false;
  /** 带给被控端的新位置；null = 改回被控电脑。 */
  relocateTo: string | null = null;
  needsConfirm: boolean = false;
}

/**
 * 与 Mobile resolveAgentLocationPick 同口径：catalogDeviceId 是这一行来自哪台电脑的目录（null = 被控电脑）。
 * 与任务当前位置不同才换位置；换到下一条消息时所在电脑以外、且不是当前所在电脑时才确认。
 */
export function resolveAgentLocationPick(current: string | null, effective: string | null,
  catalogDeviceId: string | null): AgentLocationPick {
  const pick = new AgentLocationPick();
  pick.relocates = catalogDeviceId !== current;
  pick.relocateTo = catalogDeviceId;
  pick.needsConfirm = catalogDeviceId !== effective && catalogDeviceId !== current;
  return pick;
}

/** `maker:switch-session-agent` 第 7 个参数：Agent 换到哪台电脑运行；null = 改回被控电脑。 */
export class AgentLocationArgument {
  agentDeviceId: string | null = null;
}

/** 按设备缓存并单飞读取其他电脑的远程目录；账号切换时整体清空。 */
export class RemoteAgentCatalogStore {
  private client: DlClient | undefined = undefined;
  private openLink: ((deviceId: string) => Promise<void>) | undefined = undefined;
  private account: () => string = (): string => '';
  private payloads: Map<string, Object> = new Map();
  private leases: Map<string, CatalogDisplayLease> = new Map();
  private failed: Map<string, boolean> = new Map();
  private operations: Map<string, Promise<void>> = new Map();
  private locationBackoff: Map<string, CatalogBackoff> = new Map();
  private locations: Map<string, RemoteAgentLocations> = new Map();
  private received: Map<string, ReceivedShareCatalogs> = new Map();
  private receivedBackoff: Map<string, CatalogBackoff> = new Map();
  private receivedReads: Map<string, Promise<boolean | null>> = new Map();
  private shareRetries: Set<string> = new Set();
  private shareRetriedAt: Map<string, number> = new Map();
  private locationReads: Map<string, Promise<RemoteAgentLocations | null>> = new Map();
  private listeners: Array<() => void> = [];
  private generation: number = 0;

  attach(client: DlClient, openLink: (deviceId: string) => Promise<void>, account: () => string): void {
    this.client = client;
    this.openLink = openLink;
    this.account = account;
  }

  onChanged(listener: () => void): () => void {
    this.listeners.push(listener);
    return (): void => {
      const index = this.listeners.indexOf(listener);
      if (index >= 0) this.listeners.splice(index, 1);
    };
  }

  cachedDeviceIds(): string[] {
    this.leases.forEach((lease: CatalogDisplayLease) => lease.checkExpiry());
    return Array.from(this.payloads.keys());
  }

  /** 按设备清单拼出当前目录状态（只读，不发请求）。 */
  catalogs(devices: RemoteAgentDevice[]): RemoteAgentCatalog[] {
    return devices.map((device: RemoteAgentDevice): RemoteAgentCatalog => {
      const catalog = new RemoteAgentCatalog();
      catalog.deviceId = device.deviceId;
      catalog.name = device.name;
      catalog.offline = !device.canOpen;
      const lease = this.leases.get(device.deviceId);
      if (catalog.offline) lease?.retain();
      else lease?.checkExpiry();
      catalog.payload = this.payloads.get(device.deviceId);
      catalog.status = catalog.payload !== undefined ? 'ready'
        : !device.canOpen || this.failed.has(device.deviceId) ? 'error' : 'loading';
      catalog.recoverable = device.canOpen ? this.failed.get(device.deviceId) === true : device.offline;
      return catalog;
    });
  }

  /** 对可连接的电脑后台刷新目录；有缓存时继续显示缓存。 */
  refresh(devices: RemoteAgentDevice[]): void {
    for (const device of devices) {
      if (!device.canOpen || this.operations.has(device.deviceId)) continue;
      const generation = this.generation;
      const account = this.account();
      const operation: Promise<void> = Promise.resolve().then((): Promise<void> => this.read(device.deviceId, generation,
        account, (): boolean => this.operations.get(device.deviceId) === operation));
      this.operations.set(device.deviceId, operation);
      void operation.then((): void => {
        if (this.operations.get(device.deviceId) === operation) this.operations.delete(device.deviceId);
      });
    }
  }

  private retainedLocations(cached: RemoteAgentLocations | undefined): RemoteAgentLocations | null {
    if (!cached) return null;
    const retained = new RemoteAgentLocations();
    retained.devices = cached.devices;
    retained.retained = true;
    return retained;
  }

  readLocations(device: string): Promise<RemoteAgentLocations | null> {
    const cached = this.locations.get(device);
    const now = Date.now();
    if (cached && now - cached.readAt < 15000) return Promise.resolve(cached);
    const backoff = this.locationBackoff.get(device);
    if (backoff && now < backoff.retryAt) return Promise.resolve(this.retainedLocations(cached));
    const pending = this.locationReads.get(device);
    if (pending) return pending;
    const read = this.loadLocations(device).then((result: RemoteAgentLocations): RemoteAgentLocations => {
      if (this.locationReads.get(device) !== read) throw new Error('MODEL_LOCATIONS_STALE');
      this.locations.set(device, result);
      this.locationBackoff.delete(device);
      return result;
    }, (error: Error): RemoteAgentLocations | null => {
      if (this.locationReads.get(device) !== read) throw new Error('MODEL_LOCATIONS_STALE');
      if (error.message === 'MODEL_LOCATIONS_STALE' || catalogAccessDenied(error)) throw error;
      recordCatalogFailure(this.locationBackoff, device);
      return this.retainedLocations(cached);
    }).finally(() => {
      if (this.locationReads.get(device) === read) this.locationReads.delete(device);
    });
    this.locationReads.set(device, read);
    return read;
  }

  invalidateLocations(device: string): void {
    this.locationBackoff.delete(device);
    this.locations.delete(device);
    this.locationReads.delete(device);
  }

  private async loadLocations(device: string): Promise<RemoteAgentLocations> {
    const client = this.client;
    if (!client) throw new Error('NOT_CONNECTED');
    const generation = this.generation, account = this.account();
    if (this.openLink !== undefined) await this.openLink(device);
    if (generation !== this.generation || account !== this.account()) throw new Error('MODEL_LOCATIONS_STALE');
    const options = new DlInvokeOptions();
    options.channel = 'maker:model-catalog:read';
    const request: Record<string, Object> = { 'op': 'locations' };
    options.args = [request];
    try {
      return parseRemoteAgentLocations(unwrapInvokeResult(await client.invoke(device, options)));
    } catch (error) {
      if (!providerCatalogUnavailable(String(error))) throw error as Error;
      const result = new RemoteAgentLocations();
      result.complete = true;
      return result;
    }
  }

  hasReceivedCatalogs(host: string): boolean {
    return this.received.has(host);
  }

  receivedSupported(host: string): boolean {
    const source = this.received.get(host);
    return source?.ready === true && source.supported;
  }

  receivedShareOwner(host: string, deviceId: string): string {
    return this.received.get(host)?.rows.find((row: RemoteAgentCatalog): boolean =>
      row.deviceId === deviceId)?.shareOwner.trim() ?? '';
  }

  receivedCatalogs(host: string, all: boolean, keep: string[],
    name: (owner: string) => string, numbered: (label: string, index: number) => string,
    offline: (label: string) => string, unavailable: string): RemoteAgentCatalog[] {
    const source = this.received.get(host);
    const rows: RemoteAgentCatalog[] = [];
    const counts = new Map<string, number>();
    for (const row of source?.rows ?? []) {
      const kept = keep.includes(row.deviceId);
      if (!kept && (!all || row.sharePaused)) continue;
      const label = row.shareOwner ? name(row.shareOwner) : unavailable;
      const countKey = JSON.stringify([row.shareOwner, row.shareLabel]);
      const count = (counts.get(countKey) ?? 0) + 1;
      counts.set(countKey, count);
      const display = count > 1 ? numbered(label, count) : label;
      const projection = new RemoteAgentCatalog();
      projection.deviceId = row.deviceId;
      projection.status = row.status === 'error' && this.shareReading(host, row) ? 'loading' : row.status;
      projection.recoverable = row.recoverable;
      projection.offline = row.offline;
      projection.payload = row.payload;
      projection.shareProvider = row.shareProvider;
      projection.shareLabel = row.shareLabel;
      projection.shareOwner = row.shareOwner;
      projection.sharePaused = row.sharePaused;
      projection.shareHostOffline = row.shareHostOffline;
      projection.name = row.shareHostOffline && !row.sharePaused ? offline(display) : display;
      rows.push(projection);
    }
    if (source?.ready && source.supported) {
      for (const id of keep) {
        if (!id.startsWith('share:') || rows.some((row: RemoteAgentCatalog) => row.deviceId === id)) continue;
        const row = new RemoteAgentCatalog();
        row.deviceId = id;
        row.name = unavailable;
        row.shareLabel = unavailable;
        row.status = 'error';
        rows.push(row);
      }
    }
    return rows;
  }

  private shareReading(host: string, row: RemoteAgentCatalog): boolean {
    return row.recoverable && !row.shareHostOffline && pluginEngineKey(row.shareProvider).length === 0
      && (this.receivedReads.has(host) || this.shareRetries.has(JSON.stringify([host, row.deviceId])));
  }

  async retryReceivedShare(host: string, deviceId: string): Promise<void> {
    const client = this.client;
    const key = JSON.stringify([host, deviceId]);
    const now = Date.now();
    if (!client || this.shareRetries.has(key) || now - (this.shareRetriedAt.get(key) ?? 0) < SHARE_RETRY_COOLDOWN_MS) return;
    const generation = this.generation, account = this.account();
    const current = (): boolean => generation === this.generation && account === this.account();
    this.shareRetriedAt.set(key, now);
    this.shareRetries.add(key);
    this.notify();
    try {
      if (this.openLink !== undefined) await this.openLink(host);
      if (!current()) return;
      const options = new DlInvokeOptions();
      options.channel = 'maker:model-catalog:read';
      const request: Record<string, Object> = { 'op': 'retry-share-directory', 'agentDeviceId': deviceId };
      options.args = [request];
      unwrapInvokeResult(await client.invoke(host, options));
    } catch (_error) {
      if (!current()) return;
    }
    if (!current()) return;
    await this.refreshReceived(host, true);
    if (!current()) return;
    this.shareRetries.delete(key);
    this.notify();
  }

  refreshReceived(host: string, force: boolean = false): Promise<boolean | null> {
    const cached = this.received.get(host);
    const now = Date.now();
    if (!force && cached && now - cached.readAt < 15000) return Promise.resolve(cached.ready);
    if (!force && now < (this.receivedBackoff.get(host)?.retryAt ?? 0)) return Promise.resolve(false);
    const pending = this.receivedReads.get(host);
    if (!force && pending) return pending;
    const account = this.account();
    const current = (): boolean => this.receivedReads.get(host) === read && account === this.account();
    const read = Promise.resolve().then(() => this.loadReceived(host, current)).finally(() => {
      if (this.receivedReads.get(host) === read) this.receivedReads.delete(host);
    });
    this.receivedReads.set(host, read);
    return read;
  }

  invalidateReceived(host: string): void {
    this.receivedBackoff.delete(host);
    this.receivedReads.delete(host);
    const previous = this.received.get(host);
    if (!previous) return;
    this.received.delete(host);
    previous.leases.forEach((lease: CatalogDisplayLease) => lease.clear());
    this.notify();
  }

  private async loadReceived(host: string, current: () => boolean): Promise<boolean | null> {
    const client = this.client;
    if (!client) return false;
    let next: ReceivedShareCatalogs;
    try {
      if (this.openLink) await this.openLink(host);
      if (!current()) return null;
      const options = new DlInvokeOptions();
      options.channel = 'maker:provider-share:received-catalogs';
      const request = new ProviderListOptions();
      request.capabilities = ['provider-logo-kinds-v2'];
      options.args = [request];
      const started = new CatalogReadTime();
      const value = unwrapInvokeResult(await client.invoke(host, options));
      if (!current()) return null;
      next = receivedShareRows(value, started, () => this.notify());
    } catch (error) {
      if (!current()) return null;
      if (catalogAccessDenied(error as Object)) this.invalidateReceived(host);
      if (!providerCatalogUnavailable(String(error))) {
        recordCatalogFailure(this.receivedBackoff, host);
        this.receivedReads.delete(host);
        this.notify();
        return false;
      }
      next = new ReceivedShareCatalogs();
      next.ready = true;
      next.supported = false;
    }
    this.receivedBackoff.delete(host);
    const previous = this.received.get(host);
    if (previous !== undefined) keepReceivedPayloads(previous, next);
    this.received.set(host, next);
    this.receivedReads.delete(host);
    previous?.leases.forEach((lease: CatalogDisplayLease) => lease.clear());
    this.notify();
    return next.ready;
  }

  resetConnection(): void {
    this.generation += 1;
    this.operations.clear();
    this.locations.clear();
    this.locationReads.clear();
    this.locationBackoff.clear();
    this.receivedReads.clear();
    this.receivedBackoff.clear();
    this.shareRetries.clear();
    this.shareRetriedAt.clear();
    for (const host of Array.from(this.received.keys())) this.invalidateReceived(host);
    this.failed.clear();
    this.leases.forEach((lease: CatalogDisplayLease) => lease.retain());
  }

  clearAll(): void {
    this.resetConnection();
    this.leases.forEach((lease: CatalogDisplayLease) => lease.clear());
    this.leases.clear();
    this.payloads.clear();
    this.notify();
  }

  revoke(device: string): void {
    this.invalidateReceived(device);
    this.invalidateLocations(device);
    this.operations.delete(device);
    const lease = this.leases.get(device);
    this.leases.delete(device);
    lease?.clear();
  }

  markStale(device: string): void {
    this.invalidateLocations(device);
    this.leases.get(device)?.retain();
    this.operations.delete(device);
  }

  private notify(): void {
    for (const listener of this.listeners.slice()) listener();
  }

  private async read(deviceId: string, generation: number, account: string, ownsRead: () => boolean): Promise<void> {
    const client = this.client;
    if (!client || !ownsRead()) return;
    const lease = this.leases.get(deviceId) ?? new CatalogDisplayLease();
    this.leases.set(deviceId, lease);
    lease.begin(account);
    const current = (): boolean => generation === this.generation && account === this.account()
      && this.leases.get(deviceId) === lease && ownsRead();
    try {
      if (this.openLink !== undefined) await this.openLink(deviceId);
      if (!current()) return;
      const options = new DlInvokeOptions();
      options.channel = PROVIDER_LIST_CHANNEL;
      const request = new ProviderListOptions();
      request.capabilities = ['provider-logo-kinds-v2'];
      options.args = [request];
      const started = new CatalogReadTime();
      const raw = unwrapInvokeResult(await client.invoke(deviceId, options));
      const payload = remoteAgentProviderList(raw);
      if (!current()) return;
      if (payload === undefined) {
        this.failed.set(deviceId, false);
      } else {
        if (!lease.accept(raw, started, (): void => {
          this.payloads.delete(deviceId);
          this.notify();
        })) return;
        this.payloads.set(deviceId, payload);
        this.failed.delete(deviceId);
      }
      this.notify();
    } catch (_error) {
      if (!current()) return;
      if (catalogAccessDenied(_error as Object)) this.revoke(deviceId);
      this.failed.set(deviceId, isTransientRemoteError(_error as Error));
      this.notify();
    }
  }
}
