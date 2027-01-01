import { preferences } from '@kit.ArkData';
import { SecureStore } from '../storage/SecureStore';
import { TeammateRosterEntry } from '../tasks/TeammateRoster';
import { HomeGroupRow } from './HomeGroupRows';

const KEY = 'home.hostedGroups.v1';
export const HOME_GROUP_CACHE_FILE = 'cindy_home_cache';
const GROUP_LIMIT = 200;

interface SnapshotMember { id: string; name: string }
interface SnapshotGroup {
  id: string; deviceId: string; title: string; picture: string; timestamp: number; unread: number; assistantSessions?: string[]; members: SnapshotMember[];
}
interface Snapshot { scope: string; groups: SnapshotGroup[] }

export class HomeGroupSnapshot {
  private current: string = '';
  private store?: preferences.Preferences;
  private tail: Promise<void> = Promise.resolve();

  async init(store: preferences.Preferences, legacy: SecureStore): Promise<void> {
    this.store = store;
    const value = await store.get(KEY, '');
    this.current = typeof value === 'string' ? value : '';
    if (await legacy.get(KEY, '')) await legacy.remove(KEY);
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
        row.assistantSessions = group.assistantSessions ?? [];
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
        timestamp: row.timestamp, unread: row.unread, assistantSessions: row.assistantSessions, members: row.members.slice(0, 16).map((member: TeammateRosterEntry): SnapshotMember =>
          ({ id: member.id, name: member.name.slice(0, 160) })),
      }));
    const snapshot: Snapshot = { scope: scope, groups: groups };
    const encoded = JSON.stringify(snapshot);
    if (encoded === this.current) return;
    this.current = encoded;
    const store = this.store;
    this.tail = this.tail.then(async (): Promise<void> => {
      await store.put(KEY, encoded);
      await store.flush();
    }).catch((): void => {});
  }

  clear(): Promise<void> {
    this.current = '';
    const store = this.store;
    if (!store) return this.tail;
    this.tail = this.tail.then(async (): Promise<void> => {
      await store.delete(KEY);
      await store.flush();
    }).catch((): void => {});
    return this.tail;
  }
}
