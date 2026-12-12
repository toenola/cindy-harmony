import { UsageSnapshot, UsageDay, UsageSource, usageCompact, usageSum } from '../usage/UsageDashboard';
import { recordOrEmpty } from '../tasks/TaskModels';
export class CardAccount {
  id: string = ''; name: string = ''; value: string = ''; reset: string = ''; fill: number = 0;
  resetsAt: number = 0;
}
export class UsageCardData {
  daily: boolean = false;
  accounts: CardAccount[] = [];
  trend: number[] = [];

  formId: string = ''; deviceId: string = ''; deviceName: string = '';
  dimension: number = 2;
  status: string = 'signed-out'; updatedAt: number = 0; stale: boolean = true;
  source1: string = ''; value1: string = ''; reset1: string = ''; fill1: number = 0;
  source2: string = ''; value2: string = ''; reset2: string = ''; fill2: number = 0;
  tokens: string = ''; paid: string = '';
}
export class UsageCardInstance {
  daily: boolean = false;
  pinned: string[] = [];
  hidden: string[] = [];
  formId: string = ''; owner: string = ''; deviceId: string = ''; dimension: number = 2;
}
export class UsageCardSnapshot {
  deviceId: string = ''; data: UsageCardData = new UsageCardData();
}
export class UsageCardLedger {
  version: number = 1; owner: string = ''; generation: number = 0;
  instances: UsageCardInstance[] = []; snapshots: UsageCardSnapshot[] = [];
  autoDeviceId: string = '';
  autoUnsupported: boolean = false;
}
/** Synchronous private-file transactions in the card provider app process. Native adapter reads
 * the current on-disk owner on every operation; no credential or auth token is stored here. */
export interface UsageCardStorage { read(): string; write(json: string): void; }
export type UsageCardPublish = (formId: string, data: UsageCardData) => Promise<void>;
export function projectUsageCard(snapshot: UsageSnapshot, device: string, name: string): UsageCardData {
  const data = new UsageCardData(); data.deviceId = device; data.deviceName = name.slice(0, 120);
  data.status = 'snapshot'; data.updatedAt = snapshot.updatedAtMs || snapshot.generatedAtMs;
  data.accounts = snapshot.sources
    .map((source: UsageSource): CardAccount => {
      const row = new CardAccount();
      row.id = source.id; row.name = source.name.slice(0, 100);
      row.value = (source.value + source.unit).slice(0, 100);
      row.reset = source.when.slice(0, 100); row.fill = Math.round(100 * source.fill);
      row.resetsAt = source.stale ? 0 : source.resetsAtMs;
      return row;
    });
  const totals = snapshot.days.slice(-30).map((item: UsageDay): number => usageSum(item.tokens));
  const peak = Math.max(1, ...totals);
  data.trend = totals.map((total: number): number => Math.round(100 * total / peak));
  const day = snapshot.days[snapshot.days.length - 1];
  if (day) { data.tokens = usageCompact(usageSum(day.tokens)); data.paid = snapshot.moneySymbol.slice(0, 4) + day.paid.toFixed(2); }
  data.stale = snapshot.sources.some((source: UsageSource): boolean => source.stale);
  return data;
}
function arrangeAccounts(rows: CardAccount[], card: UsageCardInstance, now: number): CardAccount[] {
  const shown = rows.filter((row: CardAccount): boolean => !(card.hidden ?? []).includes(row.id));
  const available = shown.length ? shown : rows;
  const first: CardAccount[] = [];
  for (const id of card.pinned ?? []) {
    const match = available.find((row: CardAccount): boolean => row.id === id);
    if (match && !first.includes(match)) first.push(match);
  }
  const ordered = first.concat(available.filter((row: CardAccount): boolean => !first.includes(row)));
  for (const row of ordered) {
    if (!row.resetsAt) continue;
    const minutes = Math.max(1, Math.floor((row.resetsAt - now) / 60000));
    const hours = Math.floor(minutes / 60);
    row.reset = row.resetsAt <= now ? '等待重置' : (hours ? hours + '小时' : '') + (minutes % 60 || !hours ? minutes % 60 + '分钟' : '') + '后重置';
  }
  return ordered;
}

export class UsageCardStore {
  private storage: UsageCardStorage;
  private publish: UsageCardPublish;
  private now: () => number;
  private failedForms: Set<string> = new Set();
  // All Store instances in the provider process share publication order, including the extension.
  private static publishing: Promise<void> = Promise.resolve();
  constructor(storage: UsageCardStorage, publish: UsageCardPublish, now: () => number = Date.now) {
    this.storage = storage; this.publish = publish; this.now = now;
  }
  private read(): UsageCardLedger {
    const json = this.storage.read();
    if (!json) return new UsageCardLedger();
    const raw = recordOrEmpty(JSON.parse(json) as Object);
    if (raw['version'] !== 1) throw new Error('USAGE_CARD_INVALID_STATE');
    const data = JSON.parse(json) as UsageCardLedger;
    if (!Array.isArray(data.instances) || !Array.isArray(data.snapshots) || data.instances.length > 64 || data.snapshots.length > 64) throw new Error('USAGE_CARD_INVALID_STATE');
    return data;
  }
  private save(data: UsageCardLedger): void { this.storage.write(JSON.stringify(data)); }
  /** Ownership changes/logout clear personal data. A same-owner process-generation change is
   * only a request fence: persistent widget computer choices survive application restarts. */
  setOwner(owner: string, generation: number): Promise<void> {
    const state = this.read();
    if (state.owner === owner && state.generation === generation) return Promise.resolve();
    const ownerChanged = state.owner !== owner;
    state.owner = owner; state.generation = generation;
    if (ownerChanged || !owner) {
      state.snapshots = []; state.autoDeviceId = ''; state.autoUnsupported = false;
      state.instances.forEach((instance: UsageCardInstance): void => { instance.owner = owner; instance.deviceId = ''; instance.hidden = []; instance.pinned = []; });
    }
    this.save(state); return this.publishAll();
  }
  register(formId: string, deviceId: string = '', dimension: number = 2, daily: boolean = false): UsageCardData {
    if (!formId || formId.length > 128) throw new Error('USAGE_CARD_INVALID_ID');
    const state = this.read();
    if (!state.instances.some((instance: UsageCardInstance): boolean => instance.formId === formId)) {
      if (state.instances.length >= 64) throw new Error('USAGE_CARD_TOO_MANY');
      const instance = new UsageCardInstance(); instance.formId = formId; instance.owner = state.owner;
      instance.daily = daily; instance.deviceId = deviceId; instance.dimension = dimension === 4 || dimension === 3 ? dimension : 2; state.instances.push(instance); this.save(state);
    }
    return this.data(formId);
  }
  resize(formId: string, dimension: number): Promise<void> {
    const state = this.read(), instance = state.instances.find((instance: UsageCardInstance): boolean => instance.formId === formId);
    if (instance) { instance.dimension = dimension === 4 || dimension === 3 ? dimension : 2; this.save(state); }
    return this.publishAll();
  }
  remove(formId: string): void {
    const state = this.read(); state.instances = state.instances.filter((instance: UsageCardInstance): boolean => instance.formId !== formId); this.save(state);
  }
  configure(formId: string, deviceId: string): Promise<void> {
    const state = this.read(), instance = state.instances.find((instance: UsageCardInstance): boolean => instance.formId === formId);
    if (!state.owner || !instance || instance.owner !== state.owner) throw new Error('USAGE_CARD_OWNER_REQUIRED');
    instance.deviceId = deviceId; this.save(state); return this.publishAll();
  }
  accountOptions(formId: string, owner: string): CardAccount[] {
    const state = this.read();
    const card = state.instances.find((item: UsageCardInstance): boolean => item.formId === formId);
    if (!owner || state.owner !== owner || !card || card.owner !== owner || card.daily) return [];
    const item = state.snapshots.find((entry: UsageCardSnapshot): boolean => entry.deviceId === (card.deviceId || state.autoDeviceId));
    return item?.data.accounts ?? [];
  }
  refreshTargets(): UsageCardLedger {
    const state = this.read();
    state.snapshots = [];
    return state;
  }
  configureAccounts(formId: string, owner: string, pinned: string[], hidden: string[]): Promise<void> {
    const state = this.read();
    const instance = state.instances.find((item: UsageCardInstance): boolean => item.formId === formId);
    if (!owner || owner !== state.owner || !instance || instance.owner !== owner || instance.daily) throw new Error('USAGE_CARD_OWNER_REQUIRED');
    instance.pinned = pinned; instance.hidden = hidden;
    this.save(state); return this.publishAll();
  }
  /** Publish only a current owner's already-authorized snapshot. Never fetch vendors/background WS. */
  sync(owner: string, generation: number, snapshot: UsageSnapshot, deviceId: string, deviceName: string,
    target: string = 'all'): Promise<void> {
    const state = this.read();
    if (!owner || owner !== state.owner || generation !== state.generation) throw new Error('USAGE_CARD_STALE');
    if (!deviceId) throw new Error('USAGE_CARD_INVALID_DEVICE');
    const entry = new UsageCardSnapshot(); entry.deviceId = deviceId; entry.data = projectUsageCard(snapshot, deviceId, deviceName);
    const previous = state.snapshots.find((item: UsageCardSnapshot): boolean => item.deviceId === deviceId);
    if (previous && previous.data.updatedAt > entry.data.updatedAt) return Promise.resolve();
    state.snapshots = state.snapshots.filter((item: UsageCardSnapshot): boolean => item.deviceId !== deviceId).concat([entry]).slice(-64);
    if (target !== 'pinned') {
      state.autoDeviceId = deviceId;
      state.autoUnsupported = false;
    }
    this.save(state);
    return this.publishAll(target, deviceId);
  }
  automaticDevice(owner: string, generation: number): string {
    const state = this.read();
    return owner && owner === state.owner && generation === state.generation ? state.autoDeviceId : '';
  }
  markPinnedUnsupported(owner: string, generation: number, deviceId: string): Promise<void> {
    const state = this.read();
    if (!owner || owner !== state.owner || generation !== state.generation) return Promise.resolve();
    const entry = new UsageCardSnapshot();
    entry.deviceId = deviceId; entry.data.deviceId = deviceId; entry.data.status = 'unsupported';
    state.snapshots = state.snapshots.filter((item: UsageCardSnapshot): boolean => item.deviceId !== deviceId).concat([entry]).slice(-64);
    this.save(state);
    return this.publishAll('pinned', deviceId);
  }
  markAutomaticUnsupported(owner: string, generation: number, deviceId: string): Promise<void> {
    const state = this.read();
    if (!owner || owner !== state.owner || generation !== state.generation || !deviceId) return Promise.resolve();
    if (state.autoDeviceId === deviceId && state.autoUnsupported === true) return Promise.resolve();
    state.autoDeviceId = deviceId; state.autoUnsupported = true;
    this.save(state);
    return this.publishAll('auto');
  }
  invalidateDevice(deviceId: string): Promise<void> {
    const state = this.read(); state.snapshots = state.snapshots.filter((entry: UsageCardSnapshot): boolean => entry.deviceId !== deviceId);
    if (state.autoDeviceId === deviceId) { state.autoDeviceId = ''; state.autoUnsupported = false; }
    this.save(state); return this.publishAll();
  }
  data(formId: string): UsageCardData {
    const state = this.read(), instance = state.instances.find((instance: UsageCardInstance): boolean => instance.formId === formId);
    const blank = new UsageCardData(); blank.formId = formId;
    if (!state.owner || !instance || instance.owner !== state.owner) return blank;
    blank.daily = instance.daily ?? false;
    blank.dimension = instance.dimension; blank.status = 'unavailable'; blank.deviceId = instance.deviceId;
    if (!instance.deviceId && state.autoUnsupported === true) {
      blank.status = 'unsupported';
      return blank;
    }
    const snapshot = state.snapshots.find((snapshot: UsageCardSnapshot): boolean => snapshot.deviceId === (instance.deviceId || state.autoDeviceId));
    if (!snapshot) return blank;
    const data = JSON.parse(JSON.stringify(snapshot.data)) as UsageCardData;
    data.daily = instance.daily ?? false;
    if (data.accounts) {
      data.accounts = data.daily ? [] : arrangeAccounts(data.accounts, instance, this.now()).slice(0,
        instance.dimension === 4 ? 7 : instance.dimension === 3 ? 6 : 4);
      const a = data.accounts[0], b = data.accounts[1];
      data.source1 = a?.name ?? ''; data.value1 = a?.value ?? ''; data.reset1 = a?.reset ?? ''; data.fill1 = a?.fill ?? 0;
      data.source2 = b?.name ?? ''; data.value2 = b?.value ?? ''; data.reset2 = b?.reset ?? ''; data.fill2 = b?.fill ?? 0;
    }
    if (!data.daily) data.trend = [];
    data.formId = formId; data.dimension = instance.dimension; data.stale = data.stale || !data.updatedAt || this.now() - data.updatedAt > 15 * 60 * 1000;
    return data;
  }
  target(formId: string, owner: string): string | null {
    const state = this.read();
    if (!owner || state.owner !== owner) return null;
    const instance = state.instances.find((instance: UsageCardInstance): boolean => instance.formId === formId && instance.owner === owner);
    return instance ? instance.deviceId : null;
  }
  failedPublications(): string[] { return Array.from(this.failedForms); }
  /** System onUpdateForm only republishes the cached projection and recomputes its age. */
  publishAll(target: string = 'all', deviceId: string = ''): Promise<void> {
    const run = UsageCardStore.publishing.then(async (): Promise<void> => {
      const instances = this.read().instances;
      const ids = instances.map((instance: UsageCardInstance): string => instance.formId);
      for (const instance of instances) {
        if (target === 'auto' && instance.deviceId) continue;
        if (target === 'pinned' && instance.deviceId !== deviceId) continue;
        const id = instance.formId;
        const data = this.data(id); // Ledger read failures remain reportable, outside the publish-only catch.
        try { await this.publish(id, data); this.failedForms.delete(id); }
        catch { this.failedForms.add(id); }
      }
      this.failedForms.forEach((id: string): void => { if (!ids.includes(id)) this.failedForms.delete(id); });
    });
    UsageCardStore.publishing = run.catch(() => {}); return run;
  }
}
