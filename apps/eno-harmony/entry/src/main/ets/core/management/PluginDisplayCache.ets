import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { ManagedDevice } from './Directory';
import { PluginRow } from './portable';

const DISPLAY_KEY = 'plugin.display.v1';
const MAX_SCOPES = 4;
const MAX_SCOPE_CHARS = 524288;
export const PLUGIN_REUSE_MS = 30000;

export interface InstalledPluginFace {
  id: string;
  name: string;
  version: string;
  description: string;
  author: string;
  iconDataUrl: string;
  enabled: boolean;
  builtin: boolean;
  ui: boolean;
}

export function installedFace(row: PluginRow): InstalledPluginFace {
  return {
    id: row.id, name: row.name, version: row.version, description: row.description, author: row.author,
    iconDataUrl: row.iconDataUrl, enabled: row.enabled, builtin: row.builtin, ui: row.ui
  };
}

class ComputerDisplay {
  deviceId: string = '';
  rows: InstalledPluginFace[] = [];
}

export class PluginDisplaySnapshot {
  scope: string = '';
  devices: ManagedDevice[] | null = null;
  installed: ComputerDisplay[] = [];

  rows(deviceId: string): InstalledPluginFace[] | undefined {
    return this.installed.find((entry: ComputerDisplay): boolean => entry.deviceId === deviceId)?.rows;
  }
}

interface MarketPreference {
  account: string;
  deviceId: string;
}

interface SavedPluginDisplay {
  entries: PluginDisplaySnapshot[];
  market: MarketPreference[];
}

export class PluginDisplayCache {
  private store?: preferences.Preferences;
  private entries: PluginDisplaySnapshot[] = [];
  private market: MarketPreference[] = [];
  private loaded: boolean = false;
  private restoring?: Promise<void>;
  private writes: Promise<void> = Promise.resolve();
  private revision: number = 0;

  async init(context: common.Context): Promise<void> {
    this.store = await preferences.getPreferences(context, { name: 'cindy_plugin_display' });
    await this.restore();
  }

  snapshot(scope: string): PluginDisplaySnapshot {
    const entry = this.entries.find((item: PluginDisplaySnapshot): boolean => item.scope === scope);
    if (entry) return entry;
    const next = new PluginDisplaySnapshot();
    next.scope = scope;
    return next;
  }

  restore(): Promise<void> {
    if (this.loaded) return Promise.resolve();
    if (this.restoring) return this.restoring;
    const revision = this.revision;
    const task = (async (): Promise<void> => {
      try {
        const value = await this.store?.get(DISPLAY_KEY, '');
        if (revision !== this.revision || typeof value !== 'string' || !value) return;
        const saved = JSON.parse(value) as SavedPluginDisplay;
        this.entries = saved.entries.map((entry: PluginDisplaySnapshot): PluginDisplaySnapshot => {
          const next = new PluginDisplaySnapshot();
          next.scope = entry.scope;
          next.devices = entry.devices;
          next.installed = entry.installed;
          return next;
        });
        this.market = saved.market;
      } finally {
        if (revision === this.revision) {
          this.loaded = true;
          this.restoring = undefined;
        }
      }
    })();
    this.restoring = task;
    return task;
  }

  directory(scope: string, rows: ManagedDevice[]): void {
    const entry = this.snapshot(scope);
    entry.devices = rows.map((row: ManagedDevice): ManagedDevice => {
      const next = new ManagedDevice();
      next.deviceId = row.deviceId;
      next.name = row.name;
      next.appVersion = row.appVersion;
      next.online = row.online;
      next.remoteControlEnabled = row.remoteControlEnabled;
      next.remoteControlKnown = row.remoteControlKnown;
      return next;
    });
    entry.installed = entry.installed.filter((entryRow: ComputerDisplay): boolean =>
      !!entry.devices?.some((device: ManagedDevice): boolean => device.deviceId === entryRow.deviceId));
    this.remember(entry);
  }

  update(scope: string, deviceId: string, rows: PluginRow[]): void {
    const entry = this.snapshot(scope);
    const shard = new ComputerDisplay();
    shard.deviceId = deviceId;
    shard.rows = rows.map(installedFace);
    entry.installed = [shard].concat(entry.installed.filter((other: ComputerDisplay): boolean => other.deviceId !== deviceId));
    this.remember(entry);
  }

  private dropLargestIcons(entry: PluginDisplaySnapshot): void {
    let excess = JSON.stringify(entry).length - MAX_SCOPE_CHARS;
    if (excess <= 0) return;
    const faces: InstalledPluginFace[] = [];
    for (const shard of entry.installed) {
      for (const row of shard.rows) faces.push(row);
    }
    faces.sort((a: InstalledPluginFace, b: InstalledPluginFace): number => b.iconDataUrl.length - a.iconDataUrl.length);
    for (const face of faces) {
      if (excess <= 0) return;
      excess -= face.iconDataUrl.length;
      face.iconDataUrl = '';
    }
  }

  private remember(entry: PluginDisplaySnapshot): void {
    this.dropLargestIcons(entry);
    while (entry.installed.length && JSON.stringify(entry).length > MAX_SCOPE_CHARS) entry.installed.pop();
    while (entry.devices?.length && JSON.stringify(entry).length > MAX_SCOPE_CHARS) entry.devices.pop();
    this.entries = [entry].concat(this.entries.filter((other: PluginDisplaySnapshot): boolean => other.scope !== entry.scope))
      .slice(0, MAX_SCOPES);
  }

  preferred(account: string): string {
    return this.market.find((item: MarketPreference): boolean => item.account === account)?.deviceId ?? '';
  }

  prefer(account: string, deviceId: string): void {
    const preference: MarketPreference = { account: account, deviceId: deviceId };
    this.market = [preference].concat(this.market.filter((item: MarketPreference): boolean => item.account !== account))
      .slice(0, MAX_SCOPES);
  }

  save(): Promise<void> {
    const revision = this.revision;
    const task = this.writes.then(async (): Promise<void> => {
      if (revision !== this.revision) return;
      const value: SavedPluginDisplay = { entries: this.entries, market: this.market };
      await this.store?.put(DISPLAY_KEY, JSON.stringify(value));
      await this.store?.flush();
    });
    this.writes = task.catch((): void => {});
    return task;
  }

  clear(): Promise<void> {
    this.revision += 1;
    this.loaded = true;
    this.restoring = undefined;
    this.entries = [];
    this.market = [];
    const task = this.writes.then(async (): Promise<void> => {
      await this.store?.delete(DISPLAY_KEY);
      await this.store?.flush();
    });
    this.writes = task.catch((): void => {});
    return task;
  }
}
