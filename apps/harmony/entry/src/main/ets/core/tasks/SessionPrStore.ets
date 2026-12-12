import { AppServices } from '../AppServices';
import { PresenceSnapshot } from '../device-link/DlProtocol';
import { readStr, recordOrEmpty } from './TaskModels';
import { PrRow, PR_STATUS_REFRESH_INTERVAL_MS, createPrReader, readPulls } from './prTasks';

type Subscriber = (rows: PrRow[]) => void;

class PrEntry {
  rows: PrRow[] = [];
  subscribers: Map<Subscriber, boolean> = new Map();
  timer: number = -1;
  started: number = 0;
  loading: boolean = false;
  dirty: boolean = false;
  detailed: boolean = false;
  revision: number = 0;
  device: string;
  session: string;
  constructor(device: string, session: string) { this.device = device; this.session = session; }
}

class SessionPrStore {
  private read = createPrReader();
  private owner: string = '';
  private entries: Map<string, PrEntry> = new Map();
  private off: Array<() => void> = [];

  private scope(): void {
    const app = AppServices.instance;
    const owner = JSON.stringify([app.auth.cacheAccountId, app.auth.sessionEpoch]);
    if (owner === this.owner) return;
    this.owner = owner;
    this.entries.forEach((row: PrEntry): void => {
      clearTimeout(row.timer); row.subscribers.forEach((_detail: boolean, fn: Subscriber): void => fn([]));
    });
    this.entries.clear();
  }
  private trim(): void {
    if (this.entries.size <= 300) return;
    for (const key of this.entries.keys()) {
      if (!this.entries.get(key)?.subscribers.size) this.entries.delete(key);
      if (this.entries.size <= 300) break;
    }
  }
  private watch(): void {
    if (this.off.length) return;
    const app = AppServices.instance;
    const resume = (): void => {
      this.scope();
      this.entries.forEach((entry: PrEntry): void => {
        if (entry.subscribers.size && entry.timer < 0 && !entry.loading) this.schedule(entry, false);
      });
    };
    this.off.push(app.auth.onChanged(resume), app.onStatus(resume), app.tasks.onChanged(resume),
      app.onModulePush((device: string, channel: string, payload: Object | undefined): void => {
        if (channel === 'app-foreground') { resume(); return; }
        if (channel !== 'git-context:pr-refs-changed' && channel !== 'git-context:pr-status-changed') return;
        const id = readStr(recordOrEmpty(payload), 'sessionId');
        this.entries.forEach((row: PrEntry): void => {
          if (row.device === device && (!id || id === row.session)) this.schedule(row, true);
        });
      }));
  }
  subscribe(device: string, session: string, detail: boolean, fn: Subscriber): () => void {
    this.scope(); this.watch();
    const key = JSON.stringify([device, session]);
    const entry = this.entries.get(key) ?? new PrEntry(device, session);
    this.entries.delete(key);
    this.entries.set(key, entry);
    entry.subscribers.set(fn, detail);
    this.trim();
    fn(entry.rows);
    if (detail && !entry.detailed) entry.started = 0;
    this.schedule(entry, detail && !entry.detailed);
    return (): void => {
      entry.subscribers.delete(fn);
      if (!entry.subscribers.size) { clearTimeout(entry.timer); entry.timer = -1; this.trim(); }
      let active = false;
      this.entries.forEach((row: PrEntry): void => { if (row.subscribers.size) active = true; });
      if (!active) { this.off.forEach((off: () => void): void => off()); this.off = []; }
    };
  }
  refresh(device: string, session: string): void {
    const row = this.entries.get(JSON.stringify([device, session]));
    if (row) this.schedule(row, true);
  }
  edited(device: string, session: string): void {
    const entry = this.entries.get(JSON.stringify([device, session]));
    if (!entry) return;
    entry.started = 0; entry.revision++; this.schedule(entry, true);
  }
  private schedule(row: PrEntry, event: boolean): void {
    if (!row.subscribers.size) return;
    if (row.loading) { if (event) row.dirty = true; return; }
    const app = AppServices.instance;
    clearTimeout(row.timer); row.timer = -1;
    if (!app.appInForeground || app.client.getStatus() !== 'online' || !app.tasks.deviceList.some((device: PresenceSnapshot): boolean =>
      device.deviceId === row.device && device.online && device.remoteControlEnabled)) return;
    const wait = row.started + (event ? 10000 : PR_STATUS_REFRESH_INTERVAL_MS) - Date.now();
    if (wait > 0) {
      row.timer = setTimeout((): void => { row.timer = -1; this.schedule(row, event); }, wait);
    } else void this.load(row);
  }
  private async load(row: PrEntry): Promise<void> {
    const app = AppServices.instance, owner = this.owner, revision = row.revision;
    const current = (): boolean => owner === this.owner && revision === row.revision && row.subscribers.size > 0;
    row.started = Date.now(); row.loading = true;
    let detail = false;
    row.subscribers.forEach((flag: boolean): void => { if (flag) detail = true; });
    try {
      const rows = await readPulls(row.device, row.session, detail, row.rows,
        (device: string, channel: string, args: Object[]): Promise<Object | undefined> =>
          this.read(device, JSON.stringify([owner, app.client.connectionIdentity(device)]), channel,
            () => app.invokeOwnedModule(device, channel, args, undefined, current)));
      if (!current()) return;
      row.rows = rows; row.detailed = detail;
      row.subscribers.forEach((_flag: boolean, fn: Subscriber): void => fn(rows));
    } catch { return; }
    finally {
      row.loading = false;
      const dirty = row.dirty; row.dirty = false;
      if (owner === this.owner) this.schedule(row, dirty);
    }
  }
}

export const sessionPrStore = new SessionPrStore();
