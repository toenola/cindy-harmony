import { AvatarFiles, TeammateAvatarFiles } from './TeammateAvatarFiles';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { readNum, readStr, recordOrEmpty } from './TaskModels';
import { TeammateRosterEntry } from './TeammateRoster';

const KEY = 'snapshot.v1';
const MAX_ROWS = 200;
const MAX_CHARS = 500 * 1024;
const MAX_AVATAR = 128 * 1024;
const MEDIA_REF = /^cindy-media:\/\/blobs\/[0-9a-f]{64}\.(?:png|jpe?g|webp)$/;
const PRESET_REF = /^cindy:\/\/avatar\/preset\/(?:cindy|dash|lizi)$/;
const DATA_IMAGE = /^data:image\/(?:png|jpeg|webp);base64,[A-Za-z0-9+/]+=*$/;

function avatarKey(device: string, reference: string): string {
  return JSON.stringify([device, reference]);
}

export function teammateDisplayKey(row: TeammateRosterEntry): string {
  return JSON.stringify([row.deviceId, row.id]);
}

export function compareTeammateDisplay(left: TeammateRosterEntry, right: TeammateRosterEntry): number {
  return right.timestamp - left.timestamp || teammateDisplayKey(left).localeCompare(teammateDisplayKey(right));
}

/** A successful response replaces only its host's shard, including an authoritative empty list. */
export function mergeTeammateDisplay(
  previous: TeammateRosterEntry[], device: string, incoming: TeammateRosterEntry[],
): TeammateRosterEntry[] {
  const old = new Map<string, TeammateRosterEntry>();
  previous.forEach((row: TeammateRosterEntry): void => { old.set(teammateDisplayKey(row), row); });
  const next = new Map<string, TeammateRosterEntry>();
  for (const row of previous) if (row.deviceId !== device) next.set(teammateDisplayKey(row), row);
  for (const row of incoming) {
    if (row.deviceId !== device) continue;
    const key = teammateDisplayKey(row);
    const prior = old.get(key);
    next.set(key, prior && prior.session.id === row.session.id && prior.name === row.name &&
      prior.preview === row.preview && prior.avatarKind === row.avatarKind && prior.avatarValue === row.avatarValue &&
      prior.avatarFallback === row.avatarFallback && prior.timestamp === row.timestamp && prior.running === row.running &&
      prior.mainUnreadCount === row.mainUnreadCount && prior.topicUnreadCount === row.topicUnreadCount &&
      prior.hostPin === row.hostPin && prior.pinnedAt === row.pinnedAt && prior.replyAt === row.replyAt && prior.readAt === row.readAt
      && JSON.stringify(prior.followingSessionRefs) === JSON.stringify(row.followingSessionRefs) ? prior : row);
  }
  const rows = Array.from(next.values()).sort(compareTeammateDisplay);
  return rows.length === previous.length && rows.every((row: TeammateRosterEntry, i: number): boolean => row === previous[i])
    ? previous : rows;
}

class DisplayAvatar {
  device: string = '';
  reference: string = '';
  source: string = '';
}

/** Last-known display only. Neither session authorization nor online/running flags survive restart. */
export class TeammateDisplaySnapshot {
  rows: TeammateRosterEntry[] = [];
  avatars: Map<string, DisplayAvatar> = new Map();

  encode(scope: string): string {
    const rows: Record<string, Object>[] = [];
    const avatars: DisplayAvatar[] = [];
    const root: Record<string, Object> = {};
    root['scope'] = scope;
    root['rows'] = rows;
    root['avatars'] = avatars;
    for (const row of this.rows.slice(0, MAX_ROWS)) {
      const value = row.avatarKind === 'asset' && PRESET_REF.test(row.avatarValue) ||
        row.avatarKind === 'media' && MEDIA_REF.test(row.avatarValue) ||
        row.avatarKind === 'emoji' && row.avatarValue.length <= 32 ? row.avatarValue : '';
      const record: Record<string, Object> = {};
      record['id'] = row.id;
      record['device'] = row.deviceId;
      record['session'] = row.session.id;
      record['name'] = row.name.slice(0, 240);
      record['kind'] = value ? row.avatarKind : '';
      record['value'] = value;
      record['fallback'] = row.avatarFallback.slice(0, 32);
      record['timestamp'] = row.timestamp;
      record['hostPin'] = row.hostPin;
      record['pinnedAt'] = row.pinnedAt;
      rows.push(record);
      if (JSON.stringify(record).length > 1800) rows.pop();
    }
    let size = JSON.stringify(root).length;
    for (const row of rows) {
      const avatar = this.avatars.get(avatarKey(readStr(row, 'device'), readStr(row, 'value')));
      if (!avatar || avatars.includes(avatar)) continue;
      const bytes = JSON.stringify(avatar).length + 1;
      if (size + bytes > MAX_CHARS) continue;
      avatars.push(avatar);
      size += bytes;
    }
    return JSON.stringify(root);
  }

  static decode(raw: string, scope: string): TeammateDisplaySnapshot {
    const out = new TeammateDisplaySnapshot();
    if (!scope || !raw || raw.length > MAX_CHARS) return out;
    try {
      const root = recordOrEmpty(JSON.parse(raw) as Object);
      if (readStr(root, 'scope') !== scope || !Array.isArray(root['rows'])) return out;
      const unique = new Map<string, TeammateRosterEntry>();
      for (const item of (root['rows'] as Object[]).slice(0, MAX_ROWS)) {
        const record = recordOrEmpty(item);
        const row = new TeammateRosterEntry();
        row.hostPin = record['hostPin'] === true;
        row.pinnedAt = typeof record['pinnedAt'] === 'number' ? record['pinnedAt'] as number : 0;
        row.id = readStr(record, 'id');
        row.deviceId = readStr(record, 'device');
        row.session.id = readStr(record, 'session');
        if (!row.id || !row.deviceId || !row.session.id) continue;
        row.session.source = 'bot';
        row.name = readStr(record, 'name') || row.id;
        row.session.title = row.name;
        row.avatarKind = readStr(record, 'kind');
        row.avatarValue = readStr(record, 'value');
        row.avatarFallback = readStr(record, 'fallback');
        row.timestamp = readNum(record, 'timestamp', 0);
        unique.set(teammateDisplayKey(row), row);
      }
      out.rows = Array.from(unique.values()).sort(compareTeammateDisplay);
      if (Array.isArray(root['avatars'])) {
        for (const item of root['avatars'] as Object[]) {
          const row = recordOrEmpty(item);
          out.putAvatar(readStr(row, 'device'), readStr(row, 'reference'), readStr(row, 'source'));
        }
      }
    } catch (_error) {
      return new TeammateDisplaySnapshot();
    }
    return out;
  }

  putAvatar(device: string, reference: string, source: string): boolean {
    if (!MEDIA_REF.test(reference) || source.length > MAX_AVATAR || !DATA_IMAGE.test(source) ||
      !this.rows.some((row: TeammateRosterEntry): boolean =>
        row.deviceId === device && row.avatarKind === 'media' && row.avatarValue === reference)) return false;
    const key = avatarKey(device, reference);
    if (this.avatars.get(key)?.source === source) return false;
    const avatar = new DisplayAvatar();
    avatar.device = device;
    avatar.reference = reference;
    avatar.source = source;
    this.avatars.delete(key);
    this.avatars.set(key, avatar);
    while (this.avatars.size > 24) {
      const first = this.avatars.keys().next();
      if (first.done) break;
      this.avatars.delete(first.value);
    }
    return true;
  }
}

class AvatarBinding {
  device: string = '';
  reference: string = '';
  source: string = '';
  retriedDecode: boolean = false;
  request?: Promise<string>;
  listeners: Set<(source: string) => void> = new Set();
}

export class TeammateDisplayCache {
  private bindings: Map<string, AvatarBinding> = new Map();
  private files?: AvatarFiles;
  private fetchAvatar: (device: string, reference: string) => Promise<string>;

  constructor(fetchAvatar: (device: string, reference: string) => Promise<string>, files?: AvatarFiles) {
    this.fetchAvatar = fetchAvatar;
    this.files = files;
  }

  private store: preferences.Preferences | undefined = undefined;
  private scope: string = '';
  private raw: string = '';
  private snapshot: TeammateDisplaySnapshot = new TeammateDisplaySnapshot();
  private timer: number = -1;
  private dirty: boolean = false;
  private writing: boolean = false;
  private mutation: Promise<void> = Promise.resolve();
  private generation: number = 0;

  async init(context: common.Context): Promise<void> {
    this.files = new TeammateAvatarFiles(context.cacheDir);
    try {
      this.store = await preferences.getPreferences(context, { name: 'cindy_teammate_display' });
      const raw = await this.store.get(KEY, '');
      if (typeof raw === 'string') this.raw = raw;
    } catch (_error) {
      // Display cache failures never prevent app startup.
    }
  }

  setScope(scope: string): void {
    if (this.scope === scope) return;
    this.bindings.forEach((binding: AvatarBinding): void => {
      binding.listeners.forEach((listener): void => listener(''));
    });
    this.bindings.clear();
    this.generation += 1;
    this.scope = scope;
    if (this.timer >= 0) clearTimeout(this.timer);
    this.timer = -1;
    this.dirty = false;
    this.snapshot = TeammateDisplaySnapshot.decode(this.raw, scope);
  }

  get revision(): number { return this.generation; }

  read(): TeammateRosterEntry[] { return this.snapshot.rows; }

  replaceDevice(device: string, rows: TeammateRosterEntry[]): TeammateRosterEntry[] {
    if (!this.scope) return this.snapshot.rows;
    const next = mergeTeammateDisplay(this.snapshot.rows, device, rows);
    if (next !== this.snapshot.rows) {
      this.replaceRows(next);
      this.save();
    }
    return next;
  }

  prune(allowed: Set<string>, known: Set<string>, directoryLoaded: boolean): void {
    const next = this.snapshot.rows.filter((row: TeammateRosterEntry): boolean =>
      allowed.has(row.deviceId) || (!directoryLoaded && !known.has(row.deviceId)));
    if (next.length !== this.snapshot.rows.length) {
      this.replaceRows(next);
      this.save();
    }
  }

  private replaceRows(next: TeammateRosterEntry[]): void {
    const kept = new Set<string>();
    for (const row of next) {
      if (row.avatarKind === 'media') kept.add(avatarKey(row.deviceId, row.avatarValue));
    }
    for (const row of this.snapshot.rows) {
      if (row.avatarKind !== 'media') continue;
      const key = avatarKey(row.deviceId, row.avatarValue);
      if (!kept.has(key)) {
        this.forgetAvatar(row.deviceId, row.avatarValue);
        this.bindings.delete(key);
      }
    }
    this.snapshot.rows = next;
  }

  watchAvatar(device: string, reference: string, listener: (source: string) => void): () => void {
    const key = avatarKey(device, reference);
    let binding = this.bindings.get(key);
    if (!binding) {
      binding = new AvatarBinding();
      binding.device = device;
      binding.reference = reference;
      binding.source = this.snapshot.avatars.get(key)?.source ?? '';
      if (!binding.source) binding.source = this.files?.lookup(this.scope + key) ?? '';
      this.bindings.set(key, binding);
    }
    const active = binding;
    active.listeners.add(listener);
    listener(active.source);
    return (): void => {
      active.listeners.delete(listener);
      this.releaseAvatar(key, active);
    };
  }

  private releaseAvatar(key: string, binding: AvatarBinding): void {
    if (!binding.listeners.size && !binding.request && !binding.retriedDecode && this.bindings.get(key) === binding) {
      this.bindings.delete(key);
    }
  }

  async avatarDecodeFailed(device: string, reference: string, online: boolean): Promise<void> {
    const binding = this.bindings.get(avatarKey(device, reference));
    if (!binding?.source) return;
    this.forgetAvatar(device, reference);
    if (online) await this.loadAvatar(device, reference, true);
  }

  async loadAvatar(device: string, reference: string, retryDecode: boolean = false): Promise<void> {
    const key = avatarKey(device, reference);
    const binding = this.bindings.get(key);
    if (!binding || binding.source || binding.request || binding.retriedDecode || !MEDIA_REF.test(reference)) return;
    binding.retriedDecode = retryDecode;
    const request = this.fetchAvatar(device, reference);
    binding.request = request;
    const source = await request;
    if (this.bindings.get(key) !== binding || binding.request !== request) return;
    binding.request = undefined;
    this.releaseAvatar(key, binding);
    if (!DATA_IMAGE.test(source)) return;
    binding.source = source;
    try {
      if (this.files) binding.source = this.files.store(this.scope + key, source);
    } catch (_error) {
      hilog.debug(0, 'CindyCompanionPerf', 'avatar_failure reason=cache_write');
    }
    binding.listeners.forEach((listener): void => listener(binding.source));
  }

  async linkOpened(device: string): Promise<void> {
    const loads: Promise<void>[] = [];
    this.bindings.forEach((binding: AvatarBinding, key: string): void => {
      if (binding.device !== device) return;
      binding.retriedDecode = false;
      if (binding.listeners.size) loads.push(this.loadAvatar(device, binding.reference));
      else this.releaseAvatar(key, binding);
    });
    await Promise.all(loads);
  }

  linkClosed(device?: string): void {
    this.bindings.forEach((binding: AvatarBinding, key: string): void => {
      if (device && binding.device !== device) return;
      binding.request = undefined;
      this.releaseAvatar(key, binding);
    });
  }

  forgetAvatar(device: string, reference: string): void {
    const key = avatarKey(device, reference);
    const binding = this.bindings.get(key);
    if (binding) {
      binding.source = '';
      binding.listeners.forEach((listener): void => listener(''));
    }
    this.files?.remove(this.scope + key);
    if (this.snapshot.avatars.delete(key)) this.save();
  }

  private save(): void {
    if (!this.store || !this.scope) return;
    this.dirty = true;
    if (this.timer >= 0 || this.writing) return;
    this.timer = setTimeout((): void => {
      this.timer = -1;
      const store = this.store;
      if (!store || !this.scope || !this.dirty) return;
      this.dirty = false;
      const next = this.snapshot.encode(this.scope);
      if (next === this.raw) return;
      const generation = this.generation;
      this.writing = true;
      this.mutation = this.mutation.then(async (): Promise<void> => {
        if (generation !== this.generation) return;
        await store.put(KEY, next);
        await store.flush();
        if (generation === this.generation) this.raw = next;
      }).catch((): void => {}).finally((): void => {
        this.writing = false;
        if (this.dirty) this.save();
      });
    }, 350);
  }

  async clear(): Promise<void> {
    this.setScope('');
    this.raw = '';
    this.files?.clear();
    const store = this.store;
    if (store) {
      this.mutation = this.mutation.then(async (): Promise<void> => {
        await store.delete(KEY);
        await store.flush();
      }).catch((): void => {});
      await this.mutation;
    }
  }
}
