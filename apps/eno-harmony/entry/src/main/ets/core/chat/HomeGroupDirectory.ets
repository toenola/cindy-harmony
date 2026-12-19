import { ChatRemoteInvoke, ChatResourceAdapter } from './ChatResourceAdapter';
import { HomeGroupRow, hostedGroupRow } from './HomeGroupRows';
import { readStr, recordOrEmpty } from '../tasks/TaskModels';

const GROUP_CHANGE_DEBOUNCE_MS = 250;
const GROUP_RETRY_BASE_MS = 900;
const GROUP_RETRY_CAP_MS = 30000;
const GROUP_AUTO_RETRIES = 3;

class HostGroupRead {
  adapter?: ChatResourceAdapter;
  pending: boolean = false;
  failures: number = 0;
  retryAt: number = 0;
  timer: number = -1;
}

export class HomeGroupDirectory {
  private rows: Map<string, HomeGroupRow[]> = new Map();
  private hosts: Map<string, HostGroupRead> = new Map();
  private invoke: ChatRemoteInvoke;
  private changed: (rows: HomeGroupRow[], persist: boolean) => void;

  constructor(invoke: ChatRemoteInvoke, changed: (rows: HomeGroupRow[], persist: boolean) => void) {
    this.invoke = invoke;
    this.changed = changed;
  }

  restore(rows: HomeGroupRow[]): void {
    for (const row of rows) {
      const hostRows = this.rows.get(row.deviceId) ?? [];
      hostRows.push(row);
      this.rows.set(row.deviceId, hostRows);
    }
    this.publish(false);
  }

  reconcile(devices: string[], locale: string): void {
    for (const device of Array.from(this.hosts.keys())) {
      if (!devices.includes(device)) this.cancel(device);
    }
    for (const device of devices) {
      if (this.hosts.has(device)) continue;
      const host = new HostGroupRead();
      this.hosts.set(device, host);
      void this.read(device, locale, host);
    }
  }

  remove(device: string): void {
    this.cancel(device);
    if (this.rows.delete(device)) this.publish(true);
  }

  private publish(persist: boolean): void {
    const all: HomeGroupRow[] = [];
    this.rows.forEach((rows: HomeGroupRow[]): void => { all.push(...rows); });
    this.changed(all, persist);
  }

  private cancel(device: string): void {
    const host = this.hosts.get(device);
    if (!host) return;
    host.adapter?.dispose();
    clearTimeout(host.timer);
    this.hosts.delete(device);
  }

  clear(): void {
    for (const device of Array.from(this.hosts.keys())) this.cancel(device);
    this.rows.clear();
    this.publish(false);
  }

  changedOnHost(device: string, locale: string): void {
    const host = this.hosts.get(device);
    if (!host) return;
    host.pending = true;
    if (!host.adapter && host.timer < 0) this.schedule(device, locale, host, GROUP_CHANGE_DEBOUNCE_MS);
  }

  private schedule(device: string, locale: string, host: HostGroupRead, delay: number): void {
    host.timer = setTimeout(() => {
      host.timer = -1;
      void this.read(device, locale, host);
    }, Math.max(delay, host.retryAt - Date.now()));
  }

  private async read(device: string, locale: string, host: HostGroupRead): Promise<void> {
    host.pending = false;
    const adapter = new ChatResourceAdapter(this.invoke, device, locale);
    host.adapter = adapter;
    try {
      const rows: HomeGroupRow[] = [];
      const cursors = new Set<string>();
      let cursor = '';
      do {
        cursors.add(cursor);
        const result = recordOrEmpty(await adapter.list(cursor));
        if (this.hosts.get(device) !== host) return;
        if (readStr(result, 'collectionId') !== 'bot-groups' || !Array.isArray(result['items'])) throw new Error('INVALID_GROUP_DIRECTORY');
        for (const value of result['items'] as Object[]) {
          const row = hostedGroupRow(device, value, locale);
          if (row) rows.push(row);
        }
        cursor = readStr(result, 'nextCursor');
        if (cursor && cursors.has(cursor)) throw new Error('INVALID_GROUP_CURSOR');
      } while (cursor);
      host.failures = 0;
      host.retryAt = 0;
      this.rows.set(device, rows);
      this.publish(true);
    } catch (_) {
      const delay = Math.min(GROUP_RETRY_CAP_MS, GROUP_RETRY_BASE_MS * 2 ** Math.min(host.failures, 6));
      host.failures++;
      host.retryAt = Date.now() + delay;
    } finally {
      if (this.hosts.get(device) === host) {
        host.adapter = undefined;
        if (host.pending || (host.failures > 0 && host.failures <= GROUP_AUTO_RETRIES)) {
          this.schedule(device, locale, host, GROUP_CHANGE_DEBOUNCE_MS);
        }
      }
    }
  }
}
