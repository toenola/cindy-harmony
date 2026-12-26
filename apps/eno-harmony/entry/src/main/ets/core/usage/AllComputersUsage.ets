import { DlClient, DlInvokeOptions } from '../device-link/DlClient';
import { PresenceSnapshot } from '../device-link/DlProtocol';
import { unwrapInvokeResult } from '../tasks/TaskStore';
import { recordOrEmpty } from '../tasks/TaskModels';
import { CardAccount, projectUsageAccount } from './UsageAccounts';
import { readUsageResetTimes, usageResetProviders } from './UsageResetTimes';
import { UsageProviderBalance, UsageSnapshot, UsageSource, parseUsageSnapshot } from './UsageDashboard';
import { UsageHistoryRow, readUsageHistoryRows } from './UsageHistory';

export const USAGE_ALL_COMPUTERS_CONCURRENCY = 4;
const USAGE_SNAPSHOT_CHANNEL = 'device-link:usage-widget:snapshot:v1';
const USAGE_RESET_TIMEOUT_MS = 8000;

export class UsageComputer {
  id: string = '';
  name: string = '';
}

export class UsageComputerState {
  kind: string = 'waiting';
  deviceName: string = '';
  receivedAtMs: number = 0;
  snapshot: UsageSnapshot | null = null;
}

export class UsageHistoryRequest {
  sinceDay: string = '';
  onQuotaRead: () => void = (): void => {};
  onRows: (deviceId: string, rows: UsageHistoryRow[] | null) => void = (): void => {};
}

export class UsageComputerPlanSection {
  deviceId: string = '';
  deviceName: string = '';
  snapshot: UsageSnapshot = new UsageSnapshot();
  sources: UsageSource[] = [];
}

export class UsageAccountRow {
  key: string = '';
  deviceName: string = '';
  sameName: boolean = false;
  source: UsageSource = new UsageSource();
  owner: UsageSnapshot = new UsageSnapshot();
  account: CardAccount = new CardAccount();
}

export class UsageBalanceItem {
  key: string = '';
  source: UsageSource = new UsageSource();
  deviceName: string = '';
  disambiguateDevice: boolean = false;
}

export class UsageProviderBalanceItem {
  deviceId: string = '';
  deviceName: string = '';
  balance: UsageProviderBalance = new UsageProviderBalance();
}

export class AllComputersUsageView {
  snapshotCount: number = 0;
  planSections: UsageComputerPlanSection[] = [];
  tokenDeviceId: string = '';
  balances: UsageBalanceItem[] = [];
  providerBalances: UsageProviderBalanceItem[] = [];
  outdatedDevices: UsageComputer[] = [];
  waitingDevices: UsageComputer[] = [];
  latestUpdatedAtMs: number = 0;
}

class UsageSnapshotEntry {
  deviceId: string = '';
  deviceName: string = '';
  receivedAtMs: number = 0;
  snapshot: UsageSnapshot = new UsageSnapshot();
}

class UsageSourceOwner {
  deviceId: string = '';
  stale: boolean = false;
  freshness: number = 0;
  receivedAtMs: number = 0;
}

class UsageAccountBalance {
  source: UsageSource = new UsageSource();
  owner: UsageSourceOwner = new UsageSourceOwner();
  order: number = 0;
}

class UsageOrderedBalance {
  order: number = 0;
  item: UsageBalanceItem = new UsageBalanceItem();
}

class UsageRemoteSourceId {
  peerId: string = '';
  localId: string = '';
}

function isUsageComputer(device: PresenceSnapshot): boolean {
  return device.remoteControlEnabled
    && ((!device.platform && !device.remoteControlKnown) || device.platform === 'darwin' || device.platform === 'win32' || device.platform === 'linux');
}

export function usageComputers(devices: PresenceSnapshot[], previous: UsageComputer[]): UsageComputer[] {
  const retained = new Set<string>(previous.map((row: UsageComputer): string => row.id));
  return devices.filter((device: PresenceSnapshot): boolean => isUsageComputer(device)
    || (!device.remoteControlKnown && retained.has(device.deviceId))).map((device: PresenceSnapshot): UsageComputer => {
    const computer = new UsageComputer();
    computer.id = device.deviceId;
    computer.name = device.selfName || device.deviceName;
    return computer;
  });
}

function snapshotFreshness(snapshot: UsageSnapshot): number {
  return snapshot.updatedAtMs > 0 ? snapshot.updatedAtMs : snapshot.generatedAtMs;
}

function parseRemoteSourceId(sourceId: string): UsageRemoteSourceId | null {
  if (!sourceId.startsWith('remote:')) return null;
  const rest = sourceId.slice('remote:'.length);
  const separator = rest.indexOf(':');
  if (separator <= 0 || separator === rest.length - 1) return null;
  const parsed = new UsageRemoteSourceId();
  parsed.peerId = rest.slice(0, separator);
  parsed.localId = rest.slice(separator + 1);
  return parsed;
}

function isAccountWideBalance(source: UsageSource): boolean {
  return source.id === 'cindy' || source.logo === 'cindy';
}

function isFresherOwner(candidate: UsageSourceOwner, existing: UsageSourceOwner | undefined): boolean {
  if (existing === undefined) return true;
  if (candidate.stale !== existing.stale) return !candidate.stale;
  if (candidate.freshness !== existing.freshness) return candidate.freshness > existing.freshness;
  return candidate.receivedAtMs > existing.receivedAtMs;
}

function compareTokenCandidate(a: UsageSnapshotEntry, b: UsageSnapshotEntry): number {
  const scopeDiff = Number(b.snapshot.scope === 'all') - Number(a.snapshot.scope === 'all');
  if (scopeDiff !== 0) return scopeDiff;
  const dailyDiff = Number(b.snapshot.days.length > 0) - Number(a.snapshot.days.length > 0);
  if (dailyDiff !== 0) return dailyDiff;
  const generatedDiff = b.snapshot.generatedAtMs - a.snapshot.generatedAtMs;
  if (generatedDiff !== 0) return generatedDiff;
  const receivedDiff = b.receivedAtMs - a.receivedAtMs;
  if (receivedDiff !== 0) return receivedDiff;
  return b.snapshot.updatedAtMs - a.snapshot.updatedAtMs;
}

function coveredByPeer(remote: UsageRemoteSourceId, deviceId: string, localIds: Map<string, Set<string>>): boolean {
  return remote.peerId !== deviceId && (localIds.get(remote.peerId)?.has(remote.localId) ?? false);
}

function sourceOwner(entry: UsageSnapshotEntry, source: UsageSource): UsageSourceOwner {
  const owner = new UsageSourceOwner();
  owner.deviceId = entry.deviceId;
  owner.stale = source.stale;
  owner.freshness = snapshotFreshness(entry.snapshot);
  owner.receivedAtMs = entry.receivedAtMs;
  return owner;
}

function orderedComputers(computers: UsageComputer[], states: Map<string, UsageComputerState>): UsageComputer[] {
  const ordered = computers.slice();
  const seen = new Set<string>(computers.map((computer: UsageComputer): string => computer.id));
  states.forEach((state: UsageComputerState, id: string): void => {
    if (seen.has(id) || state.kind !== 'snapshot') return;
    seen.add(id);
    const computer = new UsageComputer();
    computer.id = id;
    computer.name = state.deviceName;
    ordered.push(computer);
  });
  return ordered;
}

function planSourcesFor(entry: UsageSnapshotEntry, localIds: Map<string, Set<string>>,
  owners: Map<string, UsageSourceOwner>): UsageSource[] {
  return entry.snapshot.sources.filter((source: UsageSource): boolean => {
    if (source.kind !== 'subscription') return false;
    const remote = parseRemoteSourceId(source.id);
    if (remote !== null) {
      if (coveredByPeer(remote, entry.deviceId, localIds)) return false;
      return owners.get(source.id)?.deviceId === entry.deviceId;
    }
    return !source.id.startsWith('share:') || owners.get(source.id)?.deviceId === entry.deviceId;
  });
}

export function buildAllComputersUsageView(computers: UsageComputer[],
  states: Map<string, UsageComputerState>): AllComputersUsageView {
  const view = new AllComputersUsageView();
  const entries: UsageSnapshotEntry[] = [];
  for (const computer of orderedComputers(computers, states)) {
    const state = states.get(computer.id);
    if (state !== undefined && state.kind === 'snapshot' && state.snapshot !== null) {
      const entry = new UsageSnapshotEntry();
      entry.deviceId = computer.id;
      entry.deviceName = computer.name || state.deviceName;
      entry.receivedAtMs = state.receivedAtMs;
      entry.snapshot = state.snapshot;
      entries.push(entry);
    } else if (state !== undefined && state.kind === 'update-desktop') {
      view.outdatedDevices.push(computer);
    } else {
      view.waitingDevices.push(computer);
    }
  }
  view.snapshotCount = entries.length;

  const localIds = new Map<string, Set<string>>();
  for (const entry of entries) {
    const ids = new Set<string>();
    entry.snapshot.sources.forEach((source: UsageSource): void => {
      if (source.kind === 'subscription' && !source.id.startsWith('remote:')) ids.add(source.id);
    });
    localIds.set(entry.deviceId, ids);
  }

  const owners = new Map<string, UsageSourceOwner>();
  for (const entry of entries) {
    for (const source of entry.snapshot.sources) {
      if (source.kind !== 'subscription') continue;
      const remote = parseRemoteSourceId(source.id);
      const uncoveredRemote = remote !== null && !coveredByPeer(remote, entry.deviceId, localIds);
      if (!source.id.startsWith('share:') && !uncoveredRemote) continue;
      const candidate = sourceOwner(entry, source);
      if (isFresherOwner(candidate, owners.get(source.id))) owners.set(source.id, candidate);
    }
  }

  for (const entry of entries) {
    const sources = planSourcesFor(entry, localIds, owners);
    if (sources.length === 0) continue;
    const section = new UsageComputerPlanSection();
    section.deviceId = entry.deviceId;
    section.deviceName = entry.deviceName;
    section.snapshot = entry.snapshot;
    section.sources = sources;
    view.planSections.push(section);
  }

  if (entries.length > 0) {
    view.tokenDeviceId = entries.slice().sort(compareTokenCandidate)[0].deviceId;
  }

  const accountBalances = new Map<string, UsageAccountBalance>();
  const deviceBalances: UsageOrderedBalance[] = [];
  const deviceBalanceCount = new Map<string, number>();
  let order = 0;
  for (const entry of entries) {
    for (const source of entry.snapshot.sources) {
      if (source.kind !== 'balance' || (source.value.length === 0 && source.label.length === 0)) continue;
      const itemOrder = order++;
      if (isAccountWideBalance(source)) {
        const existing = accountBalances.get(source.id);
        const candidate = sourceOwner(entry, source);
        if (isFresherOwner(candidate, existing?.owner)) {
          const balance = new UsageAccountBalance();
          balance.source = source;
          balance.owner = candidate;
          balance.order = existing !== undefined ? existing.order : itemOrder;
          accountBalances.set(source.id, balance);
        }
      } else {
        const ordered = new UsageOrderedBalance();
        ordered.order = itemOrder;
        ordered.item.key = `${entry.deviceId}:${source.id}`;
        ordered.item.source = source;
        ordered.item.deviceName = entry.deviceName;
        deviceBalances.push(ordered);
        deviceBalanceCount.set(source.id, (deviceBalanceCount.get(source.id) ?? 0) + 1);
      }
    }
  }
  const combined: UsageOrderedBalance[] = [];
  accountBalances.forEach((balance: UsageAccountBalance): void => {
    const ordered = new UsageOrderedBalance();
    ordered.order = balance.order;
    ordered.item.key = balance.source.id;
    ordered.item.source = balance.source;
    combined.push(ordered);
  });
  deviceBalances.forEach((balance: UsageOrderedBalance): void => {
    balance.item.disambiguateDevice = (deviceBalanceCount.get(balance.item.source.id) ?? 0) > 1;
    combined.push(balance);
  });
  combined.sort((a: UsageOrderedBalance, b: UsageOrderedBalance): number => a.order - b.order);
  view.balances = combined.map((balance: UsageOrderedBalance): UsageBalanceItem => balance.item);

  for (const entry of entries) {
    for (const balance of entry.snapshot.providerBalances) {
      const item = new UsageProviderBalanceItem();
      item.deviceId = entry.deviceId;
      item.deviceName = entry.deviceName;
      item.balance = balance;
      view.providerBalances.push(item);
    }
    if (entry.snapshot.updatedAtMs > 0) view.latestUpdatedAtMs = Math.max(view.latestUpdatedAtMs, entry.snapshot.updatedAtMs);
  }
  return view;
}

export function usageAccountRows(view: AllComputersUsageView, computers: UsageComputer[]): UsageAccountRow[] {
  const rows: UsageAccountRow[] = [];
  const counts = new Map<string, number>();
  const nameKey = (row: UsageAccountRow): string => JSON.stringify([row.account.logo, row.account.name]);
  for (const section of view.planSections) {
    for (const source of section.sources) {
      const row = new UsageAccountRow();
      const peer = parseRemoteSourceId(source.id)?.peerId;
      row.key = section.deviceId + ':' + source.id;
      row.deviceName = computers.find((computer: UsageComputer): boolean => computer.id === peer)?.name || section.deviceName;
      row.source = source;
      row.owner = section.snapshot;
      row.account = projectUsageAccount(source);
      rows.push(row);
      counts.set(nameKey(row), (counts.get(nameKey(row)) ?? 0) + 1);
    }
  }
  rows.forEach((row: UsageAccountRow): void => { row.sameName = (counts.get(nameKey(row)) ?? 0) > 1; });
  return rows;
}

async function readComputerResets(client: DlClient, deviceId: string, snapshot: UsageSnapshot,
  isCurrent: () => boolean): Promise<void> {
  await readUsageResetTimes(snapshot, async (channel: string, args: Object[]): Promise<Object | undefined> => {
    const options = new DlInvokeOptions();
    options.channel = channel;
    options.args = args;
    options.timeoutMs = USAGE_RESET_TIMEOUT_MS;
    options.preSend = (): void => { if (!isCurrent()) throw new Error('USAGE_RESET_STALE'); };
    return unwrapInvokeResult(await client.invoke(deviceId, options));
  }, isCurrent);
}

function readComputerHistory(client: DlClient, deviceId: string, sinceDay: string,
  isCurrent: () => boolean): Promise<UsageHistoryRow[] | null> {
  return readUsageHistoryRows(async (channel: string, args: Object[]): Promise<Object | undefined> => {
    const options = new DlInvokeOptions();
    options.channel = channel;
    options.args = args;
    options.preSend = (): void => { if (!isCurrent()) throw new Error('USAGE_HISTORY_STALE'); };
    return unwrapInvokeResult(await client.invoke(deviceId, options));
  }, sinceDay);
}

async function readComputerUsage(client: DlClient, device: PresenceSnapshot): Promise<UsageComputerState | null> {
  try {
    const options = new DlInvokeOptions();
    options.channel = USAGE_SNAPSHOT_CHANNEL;
    options.args = [];
    const envelope = await client.invoke(device.deviceId, options);
    const raw = recordOrEmpty(unwrapInvokeResult(envelope));
    const snapshot = raw['ok'] === true ? parseUsageSnapshot(raw['snapshot']) : null;
    if (snapshot === null) return null;
    const state = new UsageComputerState();
    state.kind = 'snapshot';
    state.deviceName = device.selfName || device.deviceName;
    state.receivedAtMs = Date.now();
    state.snapshot = snapshot;
    return state;
  } catch (error) {
    if (!String(error).includes('CHANNEL_NOT_ALLOWED')) return null;
    const state = new UsageComputerState();
    state.kind = 'update-desktop';
    state.receivedAtMs = Date.now();
    return state;
  }
}

export async function readAllComputersUsage(client: DlClient, devices: PresenceSnapshot[], preferred: string,
  isCurrent: () => boolean, onState: (deviceId: string, state: UsageComputerState, complete: boolean) => void,
  open?: (id: string) => Promise<void>, history?: UsageHistoryRequest): Promise<void> {
  const rank = (device: PresenceSnapshot): number =>
    device.deviceId === preferred ? 0 : device.platform === 'darwin' ? 1 : 2;
  const candidates = devices.filter((device: PresenceSnapshot): boolean => isUsageComputer(device) && device.online)
    .sort((a: PresenceSnapshot, b: PresenceSnapshot): number => rank(a) - rank(b));
  const readQuota = async (device: PresenceSnapshot): Promise<void> => {
    const state = await readComputerUsage(client, device);
    if (!isCurrent() || state === null) return;
    if (state.snapshot !== null && usageResetProviders(state.snapshot).length > 0) {
      onState(device.deviceId, state, false);
      await readComputerResets(client, device.deviceId, state.snapshot, isCurrent);
      if (!isCurrent()) return;
    }
    onState(device.deviceId, state, true);
  };
  let cursor = 0;
  let quotasLeft = candidates.length;
  if (quotasLeft === 0) history?.onQuotaRead();
  const worker = async (): Promise<void> => {
    while (cursor < candidates.length) {
      if (!isCurrent()) return;
      const device = candidates[cursor++];
      let linked = true;
      if (open) {
        try { await open(device.deviceId); } catch (_) { linked = false; }
        if (!isCurrent()) return;
      }
      if (linked) await readQuota(device);
      if (!isCurrent()) return;
      quotasLeft--;
      if (history === undefined) continue;
      if (quotasLeft === 0) history.onQuotaRead();
      const rows = linked ? await readComputerHistory(client, device.deviceId, history.sinceDay, isCurrent) : null;
      if (!isCurrent()) return;
      history.onRows(device.deviceId, rows);
    }
  };
  const workers: Promise<void>[] = [];
  for (let index = 0; index < Math.min(USAGE_ALL_COMPUTERS_CONCURRENCY, candidates.length); index++) {
    workers.push(worker());
  }
  await Promise.all(workers);
}
