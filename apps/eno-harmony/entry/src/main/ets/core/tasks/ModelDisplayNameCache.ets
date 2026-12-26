import { common } from '@kit.AbilityKit';
import { WorkspacePreferenceStorage } from './NewSessionPreferenceStore';

/** Only real catalog names are retained; account changes invalidate in-flight reads and writes. */
export class ModelDisplayNameCache {
  private storage: WorkspacePreferenceStorage;
  constructor(storage: WorkspacePreferenceStorage = new WorkspacePreferenceStorage()) { this.storage = storage; }
  private owner: string = '';
  private generation: number = 0;
  private names: Map<string, string> = new Map();
  private writes: Promise<void> = Promise.resolve();
  private ready: Promise<void> = Promise.resolve();
  private listeners: Array<() => void> = [];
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
      const newer = this.names;
      this.names = new Map();
      for (const row of rows.slice(-200)) this.names.set(row[0], row[1]);
      newer.forEach((name: string, key: string): void => this.put(key, name));
    } catch (_error) { this.names.clear(); }
    for (const listener of this.listeners.slice()) listener();
  }
  onRestored(listener: () => void): () => void {
    this.listeners.push(listener);
    return (): void => { this.listeners = this.listeners.filter((item: () => void): boolean => item !== listener); };
  }
  private put(key: string, name: string): void {
    this.names.delete(key);
    this.names.set(key, name);
  }
  private key(device: string, provider: string, agent: string, model: string): string {
    return JSON.stringify([device, provider, agent, model]);
  }
  read(device: string, provider: string, agent: string, model: string): string {
    return this.names.get(this.key(device, provider, agent, model)) ?? '';
  }
  display(device: string, provider: string, agent: string, model: string, catalogName: string, pending: boolean): string {
    if (catalogName && catalogName !== model) {
      this.record(device, provider, agent, model, catalogName);
      return catalogName;
    }
    return (pending ? this.read(device, provider, agent, model) : '') || model.slice(model.lastIndexOf('/') + 1) || model;
  }
  record(device: string, provider: string, agent: string, model: string, name: string): void {
    if (!this.owner || !name || name === model) return;
    const recent = Array.from(this.names.keys()).slice(-100);
    const stale = [this.key(device, '', agent, model), this.key(device, provider, agent, model)]
      .filter((key: string): boolean => this.names.get(key) !== name || !recent.includes(key));
    if (!stale.length) return;
    stale.forEach((key: string): void => this.put(key, name));
    while (this.names.size > 200) this.names.delete(this.names.keys().next().value);
    const rows: string[][] = [];
    this.names.forEach((value: string, key: string): void => { rows.push([key, value]); });
    const raw = JSON.stringify(rows), owner = this.owner;
    this.writes = this.writes.then(() => this.storage.set('model.names.v1.' + encodeURIComponent(owner), raw));
  }
}
