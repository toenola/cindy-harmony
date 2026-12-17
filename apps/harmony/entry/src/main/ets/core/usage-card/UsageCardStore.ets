import { buildAllComputersUsageView, UsageComputerState } from '../usage/AllComputersUsage';
import { UsageSnapshot, UsageDay, UsageSource, usageCompact, usageSum, usageTotals } from '../usage/UsageDashboard';
import { recordOrEmpty } from '../tasks/TaskModels';
// Two 20-minute work cycles cover the 30-minute system cache refresh.
const CARD_STALE_MS = 40 * 60 * 1000;

export class CardAccount {
  logo: string = '';
  shortName: string = '';
  fiveHour: number = -1;
  week: number = -1;
  weekOnly: boolean = false;
  observedAt?: number;
  fiveHourResetAt: number = 0;
  weekResetAt: number = 0;
  id: string = ''; name: string = ''; value: string = ''; reset: string = ''; fill: number = 0;
  resetsAt: number = 0; resetMinutes?: number;
}
export class UsageCardData {
  publishedAt: number = 0;
  daily: boolean = false;
  accounts: CardAccount[] = [];
  trend: number[] = [];
  trendDates: string[] = [];

  formId: string = ''; deviceId: string = ''; deviceName: string = '';
  dimension: number = 2;
  status: string = 'signed-out'; updatedAt: number = 0; stale: boolean = true;
  source1: string = ''; value1: string = ''; reset1: string = ''; fill1: number = 0;
  source2: string = ''; value2: string = ''; reset2: string = ''; fill2: number = 0;
  tokens: string = ''; paid: string = '';
  estimatedCost: string = '';
  estimateIncomplete: boolean = false;
}
export class UsageCardInstance {
  daily: boolean = false;
  pinned: string[] = [];
  hidden: string[] = [];
  formId: string = ''; owner: string = ''; deviceId: string = ''; dimension: number = 2;
}
function accountKey(device: string, id: string): string {
  return !device || id.startsWith('share:') || id.startsWith('remote:') ? id : 'remote:' + device + ':' + id;
}
export class UsageCardSnapshot {
  scope?: string;
  receivedAtMs?: number;
  generatedAtMs?: number;
  deviceId: string = ''; data: UsageCardData = new UsageCardData();
}
export class UsageCardLedger {
  version: number = 1; owner: string = ''; generation: number = 0;
  instances: UsageCardInstance[] = []; snapshots: UsageCardSnapshot[] = [];

}
/** Synchronous private-file transactions in the card provider app process. Native adapter reads
 * the current on-disk owner on every operation; no credential or auth token is stored here. */
export interface UsageCardStorage { read(): string; write(json: string): void; }
export type UsageCardPublish = (formId: string, data: UsageCardData) => Promise<void>;
function localCardDay(now: number): string {
  const date = new Date(now);
  return String(date.getFullYear()) + '-' + String(date.getMonth() + 1).padStart(2, '0') + '-' + String(date.getDate()).padStart(2, '0');
}

function shortAccountName(name: string): string {
  const chars: string[] = [];
  for (let i = 0; i < name.length; i++) {
    const width = (name.codePointAt(i) ?? 0) > 0xffff ? 2 : 1;
    chars.push(name.slice(i, i + width));
    i += width - 1;
  }
  return chars.length > 12 ? chars.slice(0, 6).join('') + '…' + chars.slice(-5).join('') : name;
}

function cardPeriod(label: string, requireGemini: boolean): string {
  let period = label.trim().replace(/ *[0-9]+%$/, '').replace(/^Sisa /, '').replace(/(剩余|剩餘|所余|所餘|の残り| 남음| left| übrig| restantes?| restant)$/, '').trim();
  const gemini = /^Gemini(?: Models)? · /i;
  if (requireGemini && !gemini.test(period)) return '';
  period = period.replace(gemini, '');
  if (/^(5h|5-hour|5 *(小时|小時|时|時|時間|시간|Stunden|horas|jam|heures))$/i.test(period)) return 'five';
  if (/^(7d|week|周限|週限|每周|每週|本周|本週|是周|是週|今週|이번 주|Weekly|Wöchentlich|Semanal|Minggu ini|Hebdomadaire)$/i.test(period)) return 'week';
  return '';
}

function isAgy(source: UsageSource): boolean {
  const brand = /(?:^| · )(Antigravity|Google Gemini)(?: · |$)/i;
  return /(?:^|:)acp-plugin:(?:_root__|_ns__[a-z0-9-]+__)?(?:agy|agy-acp|agy-plugin|cindy-antigravity-acp|cindy-antigravity-plugin|antigravity):(?:agy|antigravity)(?:~[^:]+)?(?::account:[^:]+)?$/i.test(source.id)
    || ((source.id.includes('acp-plugin:') || source.id.startsWith('share:'))
      && (brand.test(source.name) || brand.test(source.detail?.title ?? '')));
}

export function projectUsageCard(snapshot: UsageSnapshot, device: string, name: string): UsageCardData {
  const data = new UsageCardData(); data.deviceId = device; data.deviceName = name.slice(0, 120);
  data.status = 'snapshot'; data.updatedAt = snapshot.updatedAtMs || snapshot.generatedAtMs;
  for (const source of snapshot.sources) {
    const detail = source.detail;
    if (source.kind !== 'subscription' || source.stale || !detail) continue;
    const agy = isAgy(source);
    const geminiPool = /(?:^| · )Gemini(?: Models)?$/i.test(detail.plan);
    if (agy && /Claude|GPT/i.test(detail.plan)) continue;
    const requireGemini = agy && !geminiPool;
    const row = new CardAccount();
    for (const window of detail.windows) {
      const period = cardPeriod(window.label, requireGemini);
      if (period === 'five') row.fiveHour = Math.round(100 * window.fraction);
      if (period === 'week') row.week = Math.round(100 * window.fraction);
    }
    if (row.fiveHour < 0 && row.week < 0) continue;
    row.id = source.id;
    row.name = source.name;
    row.logo = agy ? 'agy' : source.logo;
    row.shortName = shortAccountName(row.name);
    if (!source.reserve && source.unit === '%') {
      row.value = source.value + '%'; row.fill = Math.round(100 * source.fill);
    }
    row.weekOnly = detail.ringCount === 1 && row.week >= 0;
    const primary = cardPeriod(detail.bigCaption, requireGemini);
    row.resetsAt = source.resetsAtMs;
    row.reset = source.when.slice(0, 100);
    if (row.weekOnly || (primary === 'week' && row.week >= 0)) row.weekResetAt = row.resetsAt;
    else if (row.fiveHour >= 0 && (detail.ringCount === 1 || primary === 'five')) row.fiveHourResetAt = row.resetsAt;
    data.accounts.push(row);
  }
  const days = snapshot.days.slice(-7);
  data.trendDates = days.map((item: UsageDay): string => item.date);
  const totals = days.map((item: UsageDay): number => usageSum(item.tokens));
  const peak = Math.max(1, ...totals);
  data.trend = totals.map((total: number): number => total > 0 ? Math.max(1, Math.round(100 * total / peak)) : 0);
  const day = snapshot.days[snapshot.days.length - 1];
  if (day) {
    const today = usageTotals(snapshot, snapshot.days.length - 1, snapshot.days.length);
    data.tokens = usageCompact(today.tokens);
    const symbol = snapshot.moneySymbol.slice(0, 4);
    data.paid = symbol + day.paid.toFixed(2);
    data.estimateIncomplete = today.estimateMissing;
    const cost = today.estimated ?? (day.tokens.length && today.tokens === 0 && !today.estimateMissing ? 0 : null);
    if (cost !== null && !(today.estimateMissing && !today.estimateQuoted && cost === 0)) {
      data.estimatedCost = cost > 0 && cost < 0.01 ? '<' + symbol + '0.01' : symbol + cost.toFixed(2);
    }
  }
  data.stale = !data.updatedAt;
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
    row.resetMinutes = row.resetsAt <= now ? 0 : Math.max(1, Math.floor((row.resetsAt - now) / 60000));
  }
  return ordered;
}

export class UsageCardStore {
  private storage: UsageCardStorage;
  private publish: UsageCardPublish;
  private now: () => number;
  private accessEpoch: number = 0;
  private revokedAt: Map<string, number> = new Map<string, number>();
  beginRead(ids: string[]): number {
    for (const id of ids) {
      if (!this.revokedAt.has(id)) this.revokedAt.set(id, 0);
    }
    return this.accessEpoch;
  }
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
    const automatic = typeof raw['autoDeviceId'] === 'string' ? raw['autoDeviceId'] as string : '';
    for (const card of data.instances) {
      const device = card.deviceId || automatic;
      if (!device) continue;
      card.pinned = (card.pinned ?? []).map((id: string): string => accountKey(device, id));
      card.hidden = (card.hidden ?? []).map((id: string): string => accountKey(device, id));
      card.deviceId = '';
    }
    const ledger = new UsageCardLedger();
    ledger.owner = data.owner; ledger.generation = data.generation;
    ledger.instances = data.instances; ledger.snapshots = data.snapshots;
    return ledger;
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
      this.revokedAt.clear();
      state.snapshots = [];
      state.instances.forEach((instance: UsageCardInstance): void => { instance.owner = owner; instance.deviceId = ''; instance.hidden = []; instance.pinned = []; });
    }
    this.save(state); return this.publishAll();
  }
  register(formId: string, _legacyDevice: string = '', dimension: number = 2, daily: boolean = false): UsageCardData {
    if (!formId || formId.length > 128) throw new Error('USAGE_CARD_INVALID_ID');
    const state = this.read();
    if (!state.instances.some((instance: UsageCardInstance): boolean => instance.formId === formId)) {
      if (state.instances.length >= 64) throw new Error('USAGE_CARD_TOO_MANY');
      const instance = new UsageCardInstance(); instance.formId = formId; instance.owner = state.owner;
      instance.daily = daily; instance.dimension = dimension === 4 || dimension === 3 ? dimension : 2; state.instances.push(instance); this.save(state);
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
  accountOptions(formId: string, owner: string): CardAccount[] {
    const state = this.read();
    const card = state.instances.find((item: UsageCardInstance): boolean => item.formId === formId);
    if (!owner || state.owner !== owner || !card || card.owner !== owner || card.daily) return [];
    return this.aggregate(state.snapshots)?.accounts ?? [];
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
  sync(owner: string, generation: number, snapshot: UsageSnapshot, deviceId: string, deviceName: string): Promise<void> {
    const result = new UsageComputerState(); result.kind = 'snapshot'; result.snapshot = snapshot;
    result.deviceName = deviceName; result.receivedAtMs = this.now();
    const results = new Map<string, UsageComputerState>(); results.set(deviceId, result);
    return this.syncComputers(owner, generation, results);
  }
  syncComputers(owner: string, generation: number, results: Map<string, UsageComputerState>,
    started: number = this.accessEpoch): Promise<void> {
    this.cacheComputers(owner, generation, results, started);
    return this.publishAll();
  }
  cacheComputers(owner: string, generation: number, results: Map<string, UsageComputerState>,
    started: number = this.accessEpoch): void {
    const state = this.read();
    if (!owner || owner !== state.owner || generation !== state.generation) throw new Error('USAGE_CARD_STALE');
    results.forEach((result: UsageComputerState, id: string): void => {
      if ((this.revokedAt.get(id) ?? 0) > started) return;
      if (!id) throw new Error('USAGE_CARD_INVALID_DEVICE');
      const index = state.snapshots.findIndex((item: UsageCardSnapshot): boolean => item.deviceId === id);
      const previous = state.snapshots[index];
      const entry = new UsageCardSnapshot(); entry.deviceId = id; entry.receivedAtMs = result.receivedAtMs;
      const snapshot = result.snapshot;
      if (snapshot) {
        entry.generatedAtMs = snapshot.generatedAtMs; entry.scope = snapshot.scope;
        entry.data = projectUsageCard(snapshot, id, result.deviceName);
        if (previous && (previous.generatedAtMs || previous.data.updatedAt) > (entry.generatedAtMs || entry.data.updatedAt)) return;
      } else if (result.kind === 'update-desktop') entry.data.status = 'unsupported';
      else return;
      if (index >= 0) state.snapshots[index] = entry;
      else state.snapshots.push(entry);
    });
    state.snapshots = state.snapshots.slice(-64);
    this.save(state);
  }
  private aggregate(entries: UsageCardSnapshot[], today: string = ''): UsageCardData | null {
    const states = new Map<string, UsageComputerState>();
    const rows = new Map<UsageSource, CardAccount>();
    for (const item of entries) {
      if (item.data.status !== 'snapshot') continue;
      const dates = item.data.trendDates;
      if (today && (!dates || dates[dates.length - 1] !== today)) continue;
      const snapshot = new UsageSnapshot(); snapshot.scope = item.scope ?? '';
      snapshot.generatedAtMs = item.generatedAtMs ?? 0; snapshot.updatedAtMs = item.data.updatedAt;
      if (item.data.trendDates?.length) snapshot.days.push(new UsageDay());
      for (const row of item.data.accounts ?? []) {
        if (row.id === 'cindy' || ((row.fiveHour ?? -1) < 0 && (row.week ?? -1) < 0)) continue;
        const source = new UsageSource(); source.kind = 'subscription'; source.id = row.id ?? '';
        snapshot.sources.push(source); rows.set(source, row);
      }
      const state = new UsageComputerState(); state.kind = 'snapshot'; state.snapshot = snapshot;
      state.receivedAtMs = item.receivedAtMs ?? 0; states.set(item.deviceId, state);
    }
    const view = buildAllComputersUsageView([], states);
    const token = entries.find((item: UsageCardSnapshot): boolean => item.deviceId === view.tokenDeviceId);
    if (!token) return null;
    const data = token.data; data.accounts = [];
    for (const section of view.planSections) {
      for (const source of section.sources) {
        const row = rows.get(source);
        if (row) {
          row.id = accountKey(section.deviceId, source.id);
          row.observedAt = section.snapshot.updatedAtMs;
          data.accounts.push(row);
        }
      }
    }
    data.deviceId = ''; data.deviceName = '';
    data.updatedAt = today ? (token.generatedAtMs || data.updatedAt) : (view.latestUpdatedAtMs || data.updatedAt);
    return data;
  }
  async reconcileDirectory(owner: string, generation: number, ids: Set<string>): Promise<void> {
    const state = this.read();
    if (!owner || state.owner !== owner || state.generation !== generation) return Promise.resolve();
    this.revokedAt.forEach((_version: number, id: string): void => {
      if (!ids.has(id)) this.revokedAt.set(id, ++this.accessEpoch);
    });
    const kept = state.snapshots.filter((item: UsageCardSnapshot): boolean => ids.has(item.deviceId));
    if (kept.length === state.snapshots.length) return Promise.resolve();
    state.snapshots = kept; this.save(state); return this.publishAll();
  }
  async invalidateDevice(deviceId: string): Promise<void> {
    this.revokedAt.set(deviceId, ++this.accessEpoch);
    const state = this.read(); state.snapshots = state.snapshots.filter((entry: UsageCardSnapshot): boolean => entry.deviceId !== deviceId);
    this.save(state); return this.publishAll();
  }
  data(formId: string): UsageCardData {
    const state = this.read(), instance = state.instances.find((instance: UsageCardInstance): boolean => instance.formId === formId);
    const now = this.now();
    const blank = new UsageCardData(); blank.formId = formId; blank.publishedAt = now;
    if (!state.owner || !instance || instance.owner !== state.owner) return blank;
    blank.daily = instance.daily ?? false;
    blank.dimension = instance.dimension; blank.status = 'unavailable'; blank.deviceId = instance.deviceId;
    const data = this.aggregate(state.snapshots, instance.daily ? localCardDay(now) : '');
    if (!data) {
      if (state.snapshots.some((item: UsageCardSnapshot): boolean => item.data.status === 'unsupported')) blank.status = 'unsupported';
      return blank;
    }
    data.publishedAt = now;
    data.daily = instance.daily ?? false;
    data.accounts = data.daily ? [] : arrangeAccounts(data.accounts, instance, now).slice(0, 4);
    if (data.accounts.length) data.updatedAt = Math.min(...data.accounts.map((row: CardAccount): number => row.observedAt ?? 0));
    data.accounts.forEach((row: CardAccount, index: number): void => {
      row.id = String(index);
      row.shortName = shortAccountName(row.name);
      row.logo = row.logo ?? '';
      row.fiveHour = row.fiveHour ?? -1; row.week = row.week ?? -1;
      row.weekOnly = row.weekOnly ?? false;
      row.fiveHourResetAt = row.fiveHourResetAt ?? 0; row.weekResetAt = row.weekResetAt ?? 0;
    });
    const a = data.accounts[0], b = data.accounts[1];
    data.source1 = a?.name ?? ''; data.value1 = a?.value ?? ''; data.reset1 = a?.reset ?? ''; data.fill1 = a?.fill ?? 0;
    data.source2 = b?.name ?? ''; data.value2 = b?.value ?? ''; data.reset2 = b?.reset ?? ''; data.fill2 = b?.fill ?? 0;
    data.estimatedCost = data.estimatedCost ?? '';
    data.estimateIncomplete = data.estimateIncomplete ?? false;
    data.trend = data.daily ? (data.trend ?? []).slice(-7) : [];
    data.trendDates = data.daily ? (data.trendDates ?? []).slice(-7) : [];
    data.formId = formId; data.dimension = instance.dimension;
    data.stale = !data.updatedAt || now - data.updatedAt > CARD_STALE_MS;
    return data;
  }
  target(formId: string, owner: string): string | null {
    const state = this.read();
    if (!owner || state.owner !== owner) return null;
    const instance = state.instances.find((instance: UsageCardInstance): boolean => instance.formId === formId && instance.owner === owner);
    return instance ? '' : null;
  }
  failedPublications(): string[] { return Array.from(this.failedForms); }
  /** System onUpdateForm only republishes the cached projection and recomputes its age. */
  publishAll(): Promise<void> {
    const run = UsageCardStore.publishing.then(async (): Promise<void> => {
      const instances = this.read().instances;
      const ids = instances.map((instance: UsageCardInstance): string => instance.formId);
      for (const instance of instances) {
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
