import { Directory, liveDevice, ManagedDevice } from './Directory';
import { PresenceSnapshot } from '../device-link/DlProtocol';
import { installedFace, InstalledPluginFace, PluginDisplayCache, PLUGIN_REUSE_MS } from './PluginDisplayCache';
import { PluginMarketCache, PluginMarketQuery } from './PluginMarketCache';
import { recordOrEmpty, readStr } from '../tasks/TaskModels';
import { manageableHosts, pluginMarketTarget } from './PluginMarketView';
import { MarketItem, MarketPage, PluginDetail, PluginRow, PluginSession, pluginSession, PluginState } from './portable';

const MAX_ACTIVE_READS = 2;
const PLUGIN_CHANGES_DELAY_MS = 150;

export interface PluginWorkspacePorts {
  current: () => boolean;
  online: () => boolean;
  foreground: () => boolean;
  uuid: () => string;
  changedPlugins: (device: string) => void;
  cacheFailure: () => void;
}

export class PluginHostView {
  device: ManagedDevice;
  rows: InstalledPluginFace[] | undefined;
  live: boolean;
  operation: PluginState | undefined;
  issue: string;
  online: boolean;
  operationAvailable: boolean;

  constructor(device: ManagedDevice, rows: InstalledPluginFace[] | undefined, live: boolean,
    operation: PluginState | undefined, issue: string, online: boolean, operationAvailable: boolean) {
    this.device = device;
    this.rows = rows;
    this.live = live;
    this.operation = operation;
    this.issue = issue;
    this.online = online;
    this.operationAvailable = operationAvailable;
  }
}

class PluginHost {
  device: ManagedDevice;
  session?: PluginSession;
  state?: PluginState;
  snapshotRevision: number = 0;
  ready: boolean = false;
  updated: number = Number.NEGATIVE_INFINITY;
  issue: string = '';
  marketRevision: number = 0;
  binding: number = 0;
  selected: string = '';
  lastRows?: PluginRow[];
  selection: number = 0;
  operation: string = '';
  reading?: Promise<void>;
  readingBinding: number = -1;

  constructor(device: ManagedDevice) { this.device = device; }
}

export class PluginWorkspace {
  readonly market: PluginMarketCache = new PluginMarketCache();
  private cache: PluginDisplayCache;
  private directory: Directory;
  private scope: string;
  private account: string;
  private ports: PluginWorkspacePorts;
  private now: () => number;
  private devices: ManagedDevice[] | null = null;
  private hosts: Map<string, PluginHost> = new Map();
  private listeners: Set<(changedOn: string, expiredOn: string) => void> = new Set();
  private translate: (key: string, count?: string) => string = () => '';
  private directoryRead?: Promise<void>;
  private wanted: Set<string> = new Set();
  private allComputers: boolean = false;
  private pending: Array<() => void> = [];
  private activeReads: number = 0;
  private catalogReads: Map<string, Promise<MarketPage | undefined>> = new Map();
  private countReads: Map<string, Promise<void>> = new Map();
  private closed: boolean = false;
  private displayDirty: boolean = false;
  private marketRevision: number = 0;
  private changedHosts: Set<string> = new Set();
  private changesTimer: number = -1;
  directoryFailed: boolean = false;

  constructor(cache: PluginDisplayCache, directory: Directory, scope: string, account: string,
    ports: PluginWorkspacePorts, now: () => number = () => Date.now()) {
    this.cache = cache;
    this.directory = directory;
    this.scope = scope;
    this.account = account;
    this.ports = ports;
    this.now = now;
  }

  current(): boolean { return !this.closed && this.ports.current(); }

  watch(changed: (changedOn: string, expiredOn: string) => void, translate: (key: string, count?: string) => string): () => void {
    if (!this.listeners.size) {
      const now = this.now();
      this.hosts.forEach((host: PluginHost): void => {
        if (now - host.updated >= PLUGIN_REUSE_MS) {
          host.ready = false;
          host.selected = '';
        }
      });
    }
    this.listeners.add(changed);
    this.translate = translate;
    return (): void => {
      this.listeners.delete(changed);
      if (this.listeners.size) return;
      this.translate = () => '';
      this.wanted.clear();
      this.allComputers = false;
      clearTimeout(this.changesTimer);
      this.changesTimer = -1;
      this.hosts.forEach((host: PluginHost): void => {
        if (host.state?.open) this.detach(host);
        else host.operation = '';
      });
    };
  }

  dispose(): void {
    this.closed = true;
    clearTimeout(this.changesTimer);
    this.hosts.forEach((host: PluginHost): void => this.detach(host));
    this.listeners.clear();
  }

  private notify(changedOn: string = '', expiredOn: string = ''): void {
    if (this.current()) this.listeners.forEach((listener: (device: string, expired: string) => void): void =>
      listener(changedOn, expiredOn));
  }

  private save(): void { void this.cache.save().catch((): void => this.ports.cacheFailure()); }

  private saveDisplay(): void {
    if (!this.displayDirty || this.reading()) return;
    this.displayDirty = false;
    this.save();
  }

  marketTarget(installed: string, chosen: string, pinned: string): string {
    const devices = this.views().map((entry: PluginHostView): ManagedDevice => entry.device);
    return pluginMarketTarget(devices, installed, chosen || pinned, this.preferred());
  }

  hasDirectory(): boolean {
    return this.current() && (this.devices !== null || this.cache.snapshot(this.scope).devices !== null);
  }

  preferred(): string { return this.cache.preferred(this.account); }

  prefer(deviceId: string): void {
    if (!this.current()) return;
    this.cache.prefer(this.account, deviceId);
    this.save();
  }

  views(): PluginHostView[] {
    if (!this.current()) return [];
    const cached = this.cache.snapshot(this.scope);
    return (this.devices ?? cached.devices ?? []).map((device: ManagedDevice): PluginHostView => {
      const host = this.hosts.get(device.deviceId);
      const online = device.online && this.ports.online();
      let rows = cached.rows(device.deviceId);
      if (host?.session && host.state?.hasSnapshot) rows = host.state.rows.map(installedFace);
      let issue = host?.issue ?? '';
      if (!online) issue = 'v160_plugin_offline';
      else if (!device.remoteControlEnabled) issue = 'v160_plugin_denied';
      const available = !!host?.session && this.reachable(host) && !host.state?.busy;
      const operation = host?.state?.open || host?.operation ? host?.state : undefined;
      return new PluginHostView(device, rows, host !== undefined && this.ready(host), operation, issue, online, available);
    });
  }

  loadDirectory(): Promise<void> {
    if (this.directoryRead) return this.directoryRead;
    this.directoryFailed = false;
    this.directoryRead = this.readDirectory();
    return this.directoryRead;
  }

  private async readDirectory(): Promise<void> {
    try {
      await this.cache.restore().catch((): void => this.ports.cacheFailure());
      if (!this.current() || !this.listeners.size) return;
      this.notify();
      const devices = manageableHosts(await this.directory.list());
      if (!this.current()) return;
      this.devices = devices;
      this.hosts.forEach((host: PluginHost, device: string): void => {
        if (devices.some((row: ManagedDevice): boolean => row.deviceId === device)) return;
        this.detach(host);
        this.hosts.delete(device);
        this.changedHosts.delete(device);
        this.market.invalidate(device, true);
      });
      for (const row of devices) this.updateDevice(row);
      this.cache.directory(this.scope, devices);
      this.displayDirty = true;
    } catch (_) {
      this.directoryFailed = true;
    } finally {
      this.directoryRead = undefined;
      this.notify();
    }
  }

  private updateDevice(row: ManagedDevice): void {
    const host = this.hosts.get(row.deviceId);
    if (!host) {
      const next = new PluginHost(row);
      next.marketRevision = ++this.marketRevision;
      this.hosts.set(row.deviceId, next);
      return;
    }
    const changed = row.online !== host.device.online || row.remoteControlEnabled !== host.device.remoteControlEnabled ||
      row.appVersion !== host.device.appVersion;
    host.device = row;
    if (changed) this.detach(host);
  }

  presence(live: PresenceSnapshot): void {
    if (!this.current() || !this.devices) return;
    const host = this.hosts.get(live.deviceId);
    if (!host) return;
    const row = liveDevice(host.device, live);
    if (!row) return;
    const reconnect = row.online && row.remoteControlEnabled &&
      (!host.device.online || !host.device.remoteControlEnabled || host.device.appVersion !== row.appVersion);
    this.devices = this.devices.map((device: ManagedDevice): ManagedDevice => device.deviceId === row.deviceId ? row : device);
    this.updateDevice(row);
    this.notify();
    if (reconnect && this.wanted.has(row.deviceId)) void this.refresh([row.deviceId], false);
  }

  async linkOnline(): Promise<void> {
    if (!this.current() || !this.listeners.size) return;
    if (!this.devices || this.directoryFailed) await this.loadDirectory();
    if (!this.current() || !this.listeners.size) return;
    this.notify();
    const devices = !this.allComputers && this.wanted.size ? Array.from(this.wanted) :
      (this.devices ?? []).map((device: ManagedDevice): string => device.deviceId);
    await this.refresh(devices, false, this.allComputers, this.allComputers);
  }

  async linkClosed(device: string = '', reason: string = ''): Promise<void> {
    if (device) {
      const host = this.hosts.get(device);
      if (host) this.detach(host);
      this.notify();
      if (reason === 'transport-timeout' && host && this.wanted.has(device) && this.reachable(host)) {
        await this.refresh([device], false);
      }
    } else {
      this.hosts.forEach((host: PluginHost): void => this.detach(host));
      this.notify();
    }
  }

  resourceChanged(device: string, payload: Object | undefined): void {
    if (!this.current() || readStr(recordOrEmpty(payload), 'collectionId') !== 'plugins') return;
    const host = this.hosts.get(device);
    if (!host) return;
    host.updated = Number.NEGATIVE_INFINITY;
    this.expireMarket(host);
    this.changedHosts.add(device);
    this.notify();
    this.refreshChanged();
  }

  refreshChanged(): void {
    if (!this.current() || !this.listeners.size || !this.ports.foreground() || this.changesTimer >= 0 || !this.changedHosts.size) return;
    this.changesTimer = setTimeout((): void => {
      this.changesTimer = -1;
      if (!this.current() || !this.listeners.size || !this.ports.foreground()) return;
      for (const device of this.changedHosts) {
        this.changedHosts.delete(device);
        void this.refreshChangedHost(device);
      }
    }, PLUGIN_CHANGES_DELAY_MS);
  }

  private async refreshChangedHost(device: string): Promise<void> {
    await this.hosts.get(device)?.reading;
    if (!this.current() || !this.listeners.size || !this.ports.foreground()) {
      if (this.current() && this.hosts.has(device)) this.changedHosts.add(device);
      return;
    }
    const host = this.hosts.get(device);
    if (!host) return;
    host.updated = Number.NEGATIVE_INFINITY;
    await this.refresh([device], false);
    this.notify('', device);
  }

  private expireMarket(host: PluginHost): void {
    host.selected = '';
    host.marketRevision = ++this.marketRevision;
    this.market.invalidate(host.device.deviceId, false);
  }

  private detach(host: PluginHost): void {
    const session = host.session;
    host.session = undefined;
    host.binding += 1;
    host.ready = false;
    host.updated = Number.NEGATIVE_INFINITY;
    host.snapshotRevision = 0;
    if (session) {
      session.leave();
      const state = session.state();
      host.state = state.open ? state : undefined;
    }
    this.expireMarket(host);
  }

  private reachable(host: PluginHost): boolean {
    return this.current() && this.ports.online() && host.device.online && host.device.remoteControlEnabled;
  }

  private ready(host: PluginHost): boolean { return this.reachable(host) && host.ready && host.session !== undefined; }

  private session(host: PluginHost): PluginSession {
    if (!host.session) {
      const id = host.device.deviceId;
      const binding = host.binding;
      const session = pluginSession(id, this.directory.invoke, () => this.reachable(host) &&
        binding === host.binding, this.ports.uuid,
        () => this.sessionChanged(host), (key: string, count?: string): string => this.translate(key, count));
      host.session = session;
      host.state = session.state();
      host.snapshotRevision = host.state.snapshotRevision;
    }
    return host.session;
  }

  private sessionChanged(host: PluginHost): void {
    if (!host.session || !this.reachable(host)) return;
    const state = host.session.state();
    const succeeded = state.outcome === 'succeeded' && host.state?.outcome !== 'succeeded';
    if (host.operation === 'install' && state.outcome === 'failed' && host.state?.outcome !== 'failed') this.expireMarket(host);
    host.state = state;
    let changedMarket = '';
    if (succeeded) {
      const deviceId = host.device.deviceId;
      host.selected = '';
      this.ports.changedPlugins(deviceId);
      if (host.operation === 'install' || host.operation === 'remove') {
        host.marketRevision = ++this.marketRevision;
        this.market.invalidate(deviceId, true);
        changedMarket = deviceId;
      }
    }
    if (state.hasSnapshot && state.snapshotRevision > host.snapshotRevision) {
      host.snapshotRevision = state.snapshotRevision;
      host.ready = true;
      host.updated = this.now();
      host.issue = '';
      host.lastRows = state.rows;
      this.cache.update(this.scope, host.device.deviceId, state.rows);
      this.displayDirty = true;
      this.saveDisplay();
    }
    if (state.finalReadback === 'failed') {
      host.ready = false;
      host.updated = Number.NEGATIVE_INFINITY;
    }
    if (state.capability === 'unsupported' || (host.reading && state.error && !state.open) || state.finalReadback === 'failed') {
      host.ready = false;
      host.updated = Number.NEGATIVE_INFINITY;
      host.issue = state.capability === 'unsupported' ? 'v160_plugin_upgrade' : 'v160_plugin_load';
    }
    this.notify(changedMarket);
  }

  reading(): boolean { return this.activeReads > 0 || this.pending.length > 0; }

  async refresh(devices: string[], force: boolean, rememberSelection: boolean = false,
    allComputers: boolean = false): Promise<void> {
    if (rememberSelection) {
      this.wanted = new Set(devices);
      this.allComputers = allComputers;
    }
    const reads = devices.map((id: string): Promise<void> => {
      const host = this.hosts.get(id);
      if (host && this.reachable(host) && this.changedHosts.delete(id)) host.updated = Number.NEGATIVE_INFINITY;
      return this.refreshHost(id, force);
    });
    if (this.reading()) this.notify();
    await Promise.all(reads);
    this.saveDisplay();
  }

  private refreshHost(id: string, force: boolean): Promise<void> {
    const host = this.hosts.get(id);
    if (!host || !this.reachable(host)) return Promise.resolve();
    if (host.reading && host.readingBinding === host.binding) return host.reading;
    if (!force && this.ready(host) && this.now() - host.updated < PLUGIN_REUSE_MS) return Promise.resolve();
    const binding = host.binding;
    const task = new Promise<void>((resolve: () => void): void => {
      this.pending.push((): void => {
        void this.readHost(host, binding, force).finally((): void => {
          if (host.readingBinding === binding) host.reading = undefined;
          this.activeReads -= 1;
          this.notify();
          resolve();
          this.drain();
        });
      });
    });
    host.reading = task;
    host.readingBinding = binding;
    this.drain();
    return task;
  }

  private drain(): void {
    while (this.activeReads < MAX_ACTIVE_READS && this.pending.length) {
      const next = this.pending.shift();
      this.activeReads += 1;
      next?.();
    }
  }

  private async readHost(host: PluginHost, binding: number, force: boolean): Promise<void> {
    if (binding !== host.binding || !this.listeners.size || !this.reachable(host)) return;
    const existing = host.session !== undefined;
    const session = this.session(host);
    if (session.state().open) {
      if (force && existing) await session.act('query', '');
    } else await session.refresh();
  }

  settingsValid(device: string, id: string, approval: string): boolean {
    if (!this.current()) return false;
    const row = this.hosts.get(device)?.lastRows?.find((entry: PluginRow): boolean => entry.id === id);
    return !!row?.enabled && row.approval === approval;
  }

  liveRow(device: string, id: string): PluginRow | undefined {
    const host = this.hosts.get(device);
    if (!host || !this.ready(host) || host.state?.open) return undefined;
    return host.state?.rows.find((row: PluginRow): boolean => row.id === id);
  }

  hasLiveMarket(device: string): boolean {
    const host = this.hosts.get(device);
    return !!host?.session && this.reachable(host) && host.state?.hasSnapshot === true && host.state.capability === 'supported';
  }

  validatedDetail(device: string, key: string): boolean {
    const host = this.hosts.get(device);
    return !!host && host.selected === key && this.ready(host) && !host.state?.open;
  }

  async counts(query: PluginMarketQuery, force: boolean): Promise<void> {
    const host = this.hosts.get(query.deviceId);
    const session = host?.session;
    if (!host || !session || !this.hasLiveMarket(query.deviceId)) return;
    if (!force && this.market.freshCount(query, this.now())) return;
    const revision = host.marketRevision;
    const key = JSON.stringify([query.countsKey(), revision]);
    const reading = this.countReads.get(key);
    if (reading) return reading;
    const task = session.counts(query.query).then((counts): void => {
      if (this.current() && host.marketRevision === revision) this.market.putCount(query, counts, this.now());
    });
    this.countReads.set(key, task);
    try { await task; }
    finally { this.countReads.delete(key); }
  }

  async catalog(query: PluginMarketQuery, more: boolean, force: boolean): Promise<MarketPage | undefined> {
    const device = query.deviceId;
    const host = this.hosts.get(device);
    const session = host?.session;
    const existing = this.market.list(query);
    if (!host || !session || !this.hasLiveMarket(device)) return existing;
    if (!more && !force && this.market.freshList(query, this.now())) return existing;
    if (more && !existing?.cursor) return existing;
    const cursor = more ? existing!.cursor : '';
    const revision = host.marketRevision;
    const key = JSON.stringify([query.key(), cursor, revision]);
    const reading = this.catalogReads.get(key);
    if (reading) return reading;
    const task = this.readCatalog(host, session, query, cursor, existing, revision, force);
    this.catalogReads.set(key, task);
    try { return await task; }
    finally { this.catalogReads.delete(key); }
  }

  private async readCatalog(host: PluginHost, session: PluginSession, query: PluginMarketQuery, cursor: string,
    existing: MarketPage | undefined, revision: number, force: boolean): Promise<MarketPage | undefined> {
    const page = await session.catalog(query.filter, query.query, cursor, query.category, force);
    if (!this.current() || host.marketRevision !== revision) return this.market.list(query);
    if (page.error && !page.items.length && existing) {
      const preserved: MarketPage = { items: existing.items, cursor: existing.cursor, error: page.error };
      return preserved;
    }
    const result: MarketPage = {
      items: cursor && existing ? existing.items.concat(page.items) : page.items, cursor: page.cursor, error: page.error
    };
    this.market.putList(query, result, page.error ? Number.NEGATIVE_INFINITY : this.now());
    return result;
  }

  async select(query: PluginMarketQuery, item: MarketItem): Promise<PluginDetail | undefined> {
    const device = query.deviceId;
    const host = this.hosts.get(device);
    const session = host?.session;
    const key = query.detailKey(item);
    if (!host || !session || !this.hasLiveMarket(device)) return undefined;
    if (host.selected === key && this.market.freshDetail(key, this.now())) return this.market.detail(key);
    host.selected = '';
    const selection = ++host.selection;
    const revision = host.marketRevision;
    const detail = await session.select(item);
    if (!this.current() || host.marketRevision !== revision || host.selection !== selection) return undefined;
    host.selected = key;
    this.market.putDetail(device, key, detail, this.now());
    return detail;
  }

  showConsent(device: string, consent: string): void {
    const host = this.hosts.get(device);
    if (!host?.session || !this.reachable(host) || !host.state?.open) return;
    const canCancel = host.session.showConsent(consent);
    if (canCancel !== host.state.cancel) this.sessionChanged(host);
  }

  async act(device: string, kind: string, id: string, approval: string): Promise<void> {
    const host = this.hosts.get(device);
    const session = host?.session;
    if (!host || !session || !this.reachable(host) || host.state?.busy) throw new Error('PLUGIN_CHANGED');
    if (kind === 'yes' || kind === 'no' || kind === 'query' || kind === 'cancel') {
      const state = host.state;
      if (!state?.open || ((kind === 'yes' || kind === 'no') && state.consent !== id) ||
        (kind === 'cancel' && !state.cancel)) throw new Error('PLUGIN_CHANGED');
      await session.act(kind, id);
      return;
    }
    if (kind === 'install') {
      if (!this.validatedDetail(device, id)) throw new Error('PLUGIN_CHANGED');
      host.operation = kind;
      try { await session.install(); }
      catch (failure) {
        this.expireMarket(host);
        throw failure as Error;
      }
      return;
    }
    const row = this.liveRow(device, id);
    if (!row || row.approval !== approval) throw new Error('PLUGIN_CHANGED');
    host.operation = kind;
    await session.act(kind, id);
  }
}
