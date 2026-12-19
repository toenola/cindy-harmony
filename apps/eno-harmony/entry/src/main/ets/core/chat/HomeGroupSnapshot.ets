import { SecureStore } from '../storage/SecureStore';
import { TeammateRosterEntry } from '../tasks/TeammateRoster';
import { HomeGroupRow } from './HomeGroupRows';

const KEY = 'home.hostedGroups.v1';
const GROUP_LIMIT = 200;

interface SnapshotMember { id: string; name: string }
interface SnapshotGroup {
  id: string; deviceId: string; title: string; picture: string; timestamp: number; unread: number; members: SnapshotMember[];
}
interface Snapshot { scope: string; groups: SnapshotGroup[] }

export class HomeGroupSnapshot {
  private current: string = '';
  private store?: SecureStore;
  private tail: Promise<void> = Promise.resolve();

  async init(store: SecureStore): Promise<void> {
    this.store = store;
    this.current = await store.get(KEY, '').catch((): string => '');
  }

  restore(scope: string): HomeGroupRow[] {
    if (!scope || !this.current) return [];
    try {
      const snapshot = JSON.parse(this.current) as Snapshot;
      if (snapshot.scope !== scope) return [];
      return snapshot.groups.map((group: SnapshotGroup): HomeGroupRow => {
        const row = new HomeGroupRow();
        row.id = group.id;
        row.deviceId = group.deviceId;
        row.title = group.title;
        row.picture = group.picture;
        row.timestamp = group.timestamp;
        row.unread = group.unread;
        row.members = group.members.map((member: SnapshotMember): TeammateRosterEntry => {
          const entry = new TeammateRosterEntry();
          entry.id = member.id;
          entry.deviceId = group.deviceId;
          entry.name = member.name;
          entry.avatarFallback = Array.from(member.name)[0] ?? '';
          return entry;
        });
        row.subtitle = row.members.map((member: TeammateRosterEntry): string => member.name).join('、');
        return row;
      });
    } catch (_) { return []; }
  }

  save(scope: string, rows: HomeGroupRow[]): void {
    if (!scope || !this.store) return;
    const groups = rows.slice().sort((a: HomeGroupRow, b: HomeGroupRow): number => b.timestamp - a.timestamp)
      .slice(0, GROUP_LIMIT).map((row: HomeGroupRow): SnapshotGroup => ({
        id: row.id, deviceId: row.deviceId, title: row.title.slice(0, 512), picture: row.picture.includes('?') ? '' : row.picture.slice(0, 2048),
        timestamp: row.timestamp, unread: row.unread, members: row.members.slice(0, 16).map((member: TeammateRosterEntry): SnapshotMember =>
          ({ id: member.id, name: member.name.slice(0, 160) })),
      }));
    const snapshot: Snapshot = { scope: scope, groups: groups };
    const encoded = JSON.stringify(snapshot);
    if (encoded === this.current) return;
    this.current = encoded;
    this.tail = this.tail.then(() => this.store?.set(KEY, encoded)).catch((): void => {});
  }

  clear(): Promise<void> {
    this.current = '';
    this.tail = this.tail.then(() => this.store?.remove(KEY)).catch((): void => {});
    return this.tail;
  }
}
