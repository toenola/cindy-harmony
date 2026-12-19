import { ChatRemoteInvoke, ChatResourceAdapter } from './ChatResourceAdapter';
import { HomeGroupRow, hostedGroupRow } from './HomeGroupRows';
import { readStr, recordOrEmpty } from '../tasks/TaskModels';

export class HomeGroupDirectory {
  private rows: Map<string, HomeGroupRow[]> = new Map();
  private inFlight: Map<string, ChatResourceAdapter> = new Map();
  private pending: Set<string> = new Set();

  private invoke: ChatRemoteInvoke;
  private changed: (rows: HomeGroupRow[]) => void;

  constructor(invoke: ChatRemoteInvoke, changed: (rows: HomeGroupRow[]) => void) {
    this.invoke = invoke;
    this.changed = changed;
  }

  reconcile(devices: string[], locale: string): void {
    for (const device of Array.from(this.rows.keys())) {
      if (!devices.includes(device)) this.remove(device);
    }
    for (const device of Array.from(this.inFlight.keys())) {
      if (!devices.includes(device)) this.remove(device);
    }
    for (const device of devices) {
      if (!this.rows.has(device) && !this.inFlight.has(device)) void this.refresh(device, locale);
    }
  }

  private publish(): void {
    const all: HomeGroupRow[] = [];
    this.rows.forEach((rows: HomeGroupRow[]): void => { all.push(...rows); });
    this.changed(all);
  }

  private remove(device: string): void {
    this.inFlight.get(device)?.dispose();
    this.inFlight.delete(device);
    this.pending.delete(device);
    if (this.rows.delete(device)) this.publish();
  }

  clear(): void {
    this.inFlight.forEach((adapter: ChatResourceAdapter): void => adapter.dispose());
    this.inFlight.clear();
    this.pending.clear();
    this.rows.clear();
    this.publish();
  }

  async refresh(device: string, locale: string): Promise<void> {
    if (this.inFlight.has(device)) {
      this.pending.add(device);
      return;
    }
    const adapter = new ChatResourceAdapter(this.invoke, device, locale);
    this.inFlight.set(device, adapter);
    try {
      const rows: HomeGroupRow[] = [];
      const cursors = new Set<string>();
      let cursor = '';
      do {
        cursors.add(cursor);
        const result = recordOrEmpty(await adapter.list(cursor));
        if (this.inFlight.get(device) !== adapter || readStr(result, 'collectionId') !== 'bot-groups' || !Array.isArray(result['items'])) return;
        for (const value of result['items'] as Object[]) {
          const row = hostedGroupRow(device, value, locale);
          if (row) rows.push(row);
        }
        cursor = readStr(result, 'nextCursor');
        if (cursor && cursors.has(cursor)) return;
      } while (cursor);
      this.rows.set(device, rows);
      this.publish();
    } catch (_) {
      if (this.inFlight.get(device) === adapter && !this.rows.has(device)) this.rows.set(device, []);
    } finally {
      if (this.inFlight.get(device) === adapter) {
        this.inFlight.delete(device);
        if (this.pending.delete(device)) void this.refresh(device, locale);
      }
    }
  }
}
