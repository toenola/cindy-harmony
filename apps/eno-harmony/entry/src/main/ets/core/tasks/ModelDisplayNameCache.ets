import { common } from '@kit.AbilityKit';
import { WorkspacePreferenceStorage } from './NewSessionPreferenceStore';
import { ComposerModelOption } from '../ComposerCatalog';

/** Only real catalog names are retained; account changes invalidate in-flight reads and writes. */
export class ModelDisplayNameCache {
  private storage: WorkspacePreferenceStorage;
  constructor(storage: WorkspacePreferenceStorage = new WorkspacePreferenceStorage()) { this.storage = storage; }
  private owner: string = '';
  private generation: number = 0;
  private names: Map<string, string> = new Map();
  private writes: Promise<void> = Promise.resolve();
  private ready: Promise<void> = Promise.resolve();
  async init(context: common.Context): Promise<void> { await this.storage.init(context); }
  setAccountScope(owner: string): Promise<void> {
    if (owner === this.owner) return this.ready;
    const previous = this.owner;
    this.owner = owner;
    const generation = ++this.generation;
    this.names.clear();
    if (previous) {
      this.writes = this.writes.then(() => this.storage.set('model.names.v1.' + encodeURIComponent(previous), '[]'));
    }
    this.ready = this.restore(owner, generation);
    return this.ready;
  }
  private async restore(owner: string, generation: number): Promise<void> {
    await this.writes;
    if (!owner) return;
    const raw = await this.storage.get('model.names.v1.' + encodeURIComponent(owner), '[]');
    if (generation !== this.generation) return;
    try {
      const rows = JSON.parse(raw) as string[][];
      for (const row of rows.slice(-200)) {
        if (!this.names.has(row[0])) this.names.set(row[0], row[1]);
      }
    } catch (_error) { this.names.clear(); }
  }
  private key(device: string, provider: string, agent: string, model: string): string {
    return JSON.stringify([device, provider, agent, model]);
  }
  read(device: string, provider: string, agent: string, model: string): string {
    return this.names.get(this.key(device, provider, agent, model)) ?? '';
  }
  display(device: string, provider: string, agent: string, model: string, catalogName: string, pending: boolean): string {
    return (catalogName !== model ? catalogName : '') || (pending ? this.read(device, provider, agent, model) : '')
      || model.slice(model.lastIndexOf('/') + 1) || model;
  }
  record(device: string, agent: string, options: ComposerModelOption[]): void {
    if (!this.owner) return;
    let changed = false;
    const generic = new Set<string>();
    for (const option of options) {
      if (!option.label || option.label === option.id) continue;
      const genericKey = this.key(option.agentDeviceId || device, '', agent, option.id);
      if (!generic.has(genericKey)) {
        generic.add(genericKey);
        if (this.names.get(genericKey) !== option.label) { this.names.set(genericKey, option.label); changed = true; }
      }
      const key = this.key(option.agentDeviceId || device, option.providerId, agent, option.id);
      if (this.names.get(key) === option.label) continue;
      this.names.set(key, option.label); changed = true;
    }
    if (!changed) return;
    while (this.names.size > 200) this.names.delete(this.names.keys().next().value);
    const rows: string[][] = [];
    this.names.forEach((name: string, key: string): void => { rows.push([key, name]); });
    const raw = JSON.stringify(rows), owner = this.owner;
    this.writes = this.writes.then(() => this.storage.set('model.names.v1.' + encodeURIComponent(owner), raw));
  }
}
