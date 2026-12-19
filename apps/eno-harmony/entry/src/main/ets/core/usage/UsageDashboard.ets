/** Mobile UsageDashboard / usageWidgetSync projection. Read-only desktop snapshot, no vendor calls. */
import { DlClient, DlInvokeOptions } from '../device-link/DlClient';
import { PresenceSnapshot } from '../device-link/DlProtocol';
import { unwrapInvokeResult } from '../tasks/TaskStore';
import { readNum, readObj, readStr, recordOrEmpty } from '../tasks/TaskModels';

export class UsageWindow {
  label: string = '';
  color: string = '';
  fraction: number = 0;
}
export class UsageDetail {
  ringCount: number = 0;
  bigCaption: string = '';
  title: string = '';
  plan: string = '';
  windows: UsageWindow[] = [];
}
function parseUsageDetail(value: Object | undefined): UsageDetail | null {
  const raw = recordOrEmpty(value);
  const rings = raw['rings'];
  const legend = raw['legend'];
  const detail = new UsageDetail();
  detail.title = readStr(raw, 'title');
  detail.plan = readStr(raw, 'plan');
  detail.bigCaption = readStr(raw, 'bigCaption');
  if (Array.isArray(rings)) {
    const ringCount = rings.length;
    detail.ringCount = ringCount;
    (rings as Object[]).slice(0, 24).forEach((entry: Object, index: number): void => {
      const ring = recordOrEmpty(entry);
      const fraction = readNum(ring, 'fraction', NaN);
      if (!Number.isFinite(fraction) || fraction < 0 || fraction > 1) return;
      const key = recordOrEmpty(Array.isArray(legend) ? (legend as Object[])[index] : undefined);
      const window = new UsageWindow();
      window.label = readStr(key, 'label') || (ringCount === 1 ? detail.bigCaption : '');
      window.color = readStr(ring, 'color') || readStr(key, 'color');
      window.fraction = fraction;
      detail.windows.push(window);
    });
  }
  return detail.title || detail.plan || detail.windows.length > 0 ? detail : null;
}

export class UsageQuotaTab {
  id: string = '';
  label: string = '';
  sources: UsageSource[] = [];
}
export class UsageSource {
  sourceId: string = '';
  title: string = '';
  children: UsageSource[] = [];
  id: string = '';
  kind: string = '';
  name: string = '';
  logo: string = '';
  monogram: string = '';
  value: string = '';
  unit: string = '';
  label: string = '';
  level: string = '';
  fill: number = 0;
  accountCount: number = 1;
  cycleFill: number = 0;
  reserve: boolean = false;
  emphasized: boolean = false;
  when: string = '';
  resetsAtMs: number = 0;
  stale: boolean = false;
  unusedAtReset: boolean = false;
  detail: UsageDetail | null = null;
}
export class UsageDay {
  date: string = '';
  tokens: number[] = [];
  money: number[] = [];
  paid: number = 0;
  acpEstimate: number | null = null;
  acpMissingPrice: boolean = false;
  modelTokens: number[] = [];
  modelMoney: number[] = [];
}
export class UsageModelTotal {
  name: string = '';
  tokens: number = 0;
  constructor(name: string, tokens: number) { this.name = name; this.tokens = tokens; }
}
export class UsageSnapshot {
  otherModels: UsageModelTotal[] = [];
  routing: UsageQuotaTab[] = [];
  defaultScope: string = '';
  allModelsLabel: string = '';
  generatedAtMs: number = 0;
  updatedAtMs: number = 0;
  moneySymbol: string = '';
  locale: string = '';
  scope: string = '';
  sources: UsageSource[] = [];
  days: UsageDay[] = [];
  models: string[] = [];
  modelHarnesses: string[] = [];
  strings: Record<string, Object> = {};
}
export class UsageSeries {
  name: string = '';
  colorIndex: number = 0;
  values: number[] = [];
  total: number = 0;
  estimated: number | null = null;
  hasEstimate: boolean = false;
  harness: string = '';
  key: string = '';
  other: boolean = false;
  details: UsageModelTotal[] = [];
}
export function usageSum(values: number[]): number {
  return values.reduce((sum: number, value: number): number => sum + value, 0);
}
function nonnegative(value: number): number {
  return Number.isFinite(value) ? Math.max(0, value) : 0;
}
function numbers(value: Object | undefined, signed: boolean = false): number[] {
  if (!Array.isArray(value)) return [];
  return (value as Object[]).slice(0, 65).map((item: Object): number =>
    typeof item === 'number' && Number.isFinite(item as number) ? (signed ? item as number : nonnegative(item as number)) : 0);
}
function parseUsageSources(values: Object | undefined, depth: number = 0): UsageSource[] {
  const sources: UsageSource[] = [];
  if (!Array.isArray(values)) return sources;
  (values as Object[]).slice(0, 64).forEach((value: Object): void => {
    const raw = recordOrEmpty(value);
    if (raw['kind'] !== 'subscription' && raw['kind'] !== 'balance') return;
    const item = new UsageSource();
    item.id = readStr(raw, 'id'); item.kind = readStr(raw, 'kind');
    item.name = readStr(raw, 'name'); item.logo = readStr(raw, 'logo');
    item.monogram = readStr(raw, 'monogram'); item.value = readStr(raw, 'value');
    item.unit = readStr(raw, 'unit'); item.label = readStr(raw, 'label');
    item.level = readStr(raw, 'level'); item.fill = Math.min(1, nonnegative(readNum(raw, 'fill', 0)));
    item.accountCount = readNum(raw, 'accountCount', 1);
    item.cycleFill = Math.min(1, nonnegative(readNum(raw, 'cycleFill', 0)));
    item.when = readStr(raw, 'when'); item.resetsAtMs = nonnegative(readNum(raw, 'resetsAtMs', 0));
    item.reserve = raw['reserve'] === true; item.emphasized = raw['emphasized'] === true;
    item.stale = raw['stale'] === true;
    item.unusedAtReset = raw['unusedAtReset'] === true;
    item.detail = parseUsageDetail(raw['detail']);
    item.title = readStr(raw, 'title');
    item.sourceId = readStr(raw, 'sourceId');
    if (depth < 4 && Array.isArray(raw['children'])) item.children = parseUsageSources(raw['children'], depth + 1);
    sources.push(item);
  });
  return sources;
}

function parseOtherModels(value: Object | undefined): UsageModelTotal[] {
  const rows: UsageModelTotal[] = [];
  if (!Array.isArray(value)) return rows;
  for (const item of value as Object[]) {
    const row = recordOrEmpty(item);
    const name = readStr(row, 'name').trim(), tokens = readNum(row, 'tokens', 0);
    if (!name || !Number.isFinite(tokens) || tokens <= 0) return [];
    rows.push(new UsageModelTotal(name, tokens));
  }
  return rows;
}

function routeExcluded(source: UsageSource, excluded: Set<string>): boolean {
  return excluded.has(source.sourceId) || source.children.some((child: UsageSource): boolean => routeExcluded(child, excluded));
}

function visibleRoutes(sources: UsageSource[], smart: boolean, excluded: Set<string>): UsageSource[] {
  const visible: UsageSource[] = [];
  for (const source of sources) {
    if (source.kind !== 'subscription') continue;
    if (!excluded.size || !routeExcluded(source, excluded)) visible.push(source);
    else if (!smart && !source.sourceId) visible.push(...visibleRoutes(source.children, false, excluded));
  }
  return visible;
}

export function usageQuotaTabs(snapshot: UsageSnapshot, accounts: UsageSource[]): UsageQuotaTab[] {
  const tabs: UsageQuotaTab[] = [];
  if (snapshot.routing.length === 0) return tabs;
  const retained = new Set<string>(accounts.map((source: UsageSource): string => source.id));
  const excluded = new Set<string>();
  for (const source of snapshot.sources) {
    if (source.kind === 'subscription' && !retained.has(source.id)) excluded.add(source.id);
  }
  for (const scope of snapshot.routing) {
    const tab = new UsageQuotaTab();
    tab.id = scope.id; tab.label = scope.label;
    tab.sources = visibleRoutes(scope.sources, tab.id === 'routes', excluded);
    if (tab.sources.length > 0) tabs.push(tab);
  }
  if (snapshot.allModelsLabel && accounts.length > 0) {
    const all = new UsageQuotaTab();
    all.id = 'all'; all.label = snapshot.allModelsLabel; all.sources = accounts;
    tabs.push(all);
  }
  return tabs;
}

export function parseUsageSnapshot(value: Object | undefined): UsageSnapshot | null {
  const root = recordOrEmpty(value);
  const usage = readObj(root, 'usage');
  if (root['version'] !== 1 || !Array.isArray(root['sources'])
    || !Array.isArray(usage['daily']) || !Array.isArray(usage['days'])) return null;
  const out = new UsageSnapshot();
  out.generatedAtMs = nonnegative(readNum(root, 'generatedAtMs', 0));
  out.updatedAtMs = nonnegative(readNum(root, 'updatedAtMs', 0));
  out.moneySymbol = readStr(root, 'moneySymbol');
  out.locale = readStr(root, 'locale');
  out.scope = readStr(usage, 'scope');
  out.strings = readObj(root, 'strings');
  out.sources = parseUsageSources(root['sources']);
  out.otherModels = parseOtherModels(usage['otherModelTokens']);
  const routing = readObj(root, 'routing');
  out.defaultScope = readStr(routing, 'defaultScope');
  out.allModelsLabel = readStr(routing, 'allModelsLabel');
  if (Array.isArray(routing['scopes'])) {
    for (const value of routing['scopes'] as Object[]) {
      const scope = recordOrEmpty(value), tab = new UsageQuotaTab();
      tab.id = readStr(scope, 'id'); tab.label = readStr(scope, 'label');
      tab.sources = parseUsageSources(scope['sources']);
      if (tab.id && tab.label && tab.sources.length) out.routing.push(tab);
    }
  }
  if (Array.isArray(usage['models'])) {
    out.models = (usage['models'] as Object[]).slice(0, 64).map((model: Object): string =>
      readStr(recordOrEmpty(model), 'name'));
    out.modelHarnesses = (usage['models'] as Object[]).slice(0, 64).map((model: Object): string =>
      readStr(recordOrEmpty(model), 'harness'));
  }
  const daily = usage['daily'] as Object[];
  const dates = usage['days'] as Object[];
  const start = Math.max(0, daily.length - 30);
  for (let i = start; i < daily.length; i++) {
    const raw = recordOrEmpty(daily[i]);
    const day = new UsageDay();
    day.date = typeof dates[i] === 'string' ? dates[i] as string : '';
    day.tokens = numbers(raw['tokens']); day.money = numbers(raw['money'], true);
    day.paid = readNum(raw, 'paid', 0);
    if (!Number.isFinite(day.paid)) day.paid = 0;
    const quote = raw['acpEstimate'];
    day.acpEstimate = typeof quote === 'number' && Number.isFinite(quote) && quote >= 0 ? quote : null;
    day.acpMissingPrice = typeof raw['acpMissingPrice'] === 'boolean' ? raw['acpMissingPrice'] === true
      : day.acpEstimate === null && (day.tokens[4] ?? 0) > 0;
    day.modelTokens = numbers(raw['modelTokens']); day.modelMoney = numbers(raw['models'], true);
    out.days.push(day);
  }
  return out;
}

export function usageHasModels(snapshot: UsageSnapshot): boolean {
  return snapshot.models.length > 0 && snapshot.days.length > 0 && snapshot.days.every((day: UsageDay): boolean =>
    day.modelTokens.length === snapshot.models.length + 1);
}

export function usageRangeStart(snapshot: UsageSnapshot, days: number): number {
  return Math.max(0, snapshot.days.length - Math.max(1, Math.min(30, days)));
}

/** Chart uses full daily series; legend and totals sum only the selected calendar buckets. */
export function usageSeries(snapshot: UsageSnapshot, other: string, start: number = 0,
  end: number = snapshot.days.length, plugin: string = 'ACP'): UsageSeries[] {
  const modelMode = usageHasModels(snapshot);
  const names = modelMode ? snapshot.models.concat([other]) : ['Codex', 'Claude Code', 'Pi', plugin, other];
  const indices = modelMode ? names.map((_name: string, i: number): number => i) : [1, 0, 2, 4, 3];
  const days = snapshot.days.slice(start, end);
  const pricedDays = days.filter((day: UsageDay): boolean => day.modelMoney.length === names.length);
  const all = names.map((name: string, index: number): UsageSeries => {
    const series = new UsageSeries();
    series.name = name; series.colorIndex = index;
    series.other = index === names.length - 1;
    series.harness = modelMode ? snapshot.modelHarnesses[index] ?? '' : ['codex', 'claude-code', 'pi', 'acp', ''][index];
    series.key = (modelMode ? 'model:' : 'harness:') + index + ':' + name + ':' + series.harness;
    series.values = snapshot.days.map((day: UsageDay): number =>
      (modelMode ? day.modelTokens : day.tokens)[indices[index]] ?? 0);
    series.total = usageSum(series.values.slice(start, end));
    if (modelMode && pricedDays.length > 0) {
      series.estimated = pricedDays.reduce((sum: number, day: UsageDay): number => sum + day.modelMoney[index], 0);
      series.hasEstimate = pricedDays.some((day: UsageDay): boolean => day.modelMoney[index] !== 0);
    }
    return series;
  });
  return modelMode ? all : all.filter((series: UsageSeries): boolean => series.values.some((value: number) => value > 0));
}

export function usageChartSeries(snapshot: UsageSnapshot, other: string, start: number, end: number,
  plugin: string, unavailable: string): UsageSeries[] {
  const rows = usageSeries(snapshot, other, start, end, plugin).filter((row: UsageSeries): boolean => usageSum(row.values) > 0);
  const named = rows.filter((row: UsageSeries): boolean => !row.other);
  const rest = rows.find((row: UsageSeries): boolean => row.other) ?? new UsageSeries();
  let top: UsageSeries[] = [];
  if (rows.length > 4) {
    top = named.slice().sort((a: UsageSeries, b: UsageSeries): number => usageSum(b.values) - usageSum(a.values)).slice(0, 3);
    const hidden = named.filter((row: UsageSeries): boolean => !top.includes(row));
    rest.name = other; rest.key = 'other'; rest.other = true;
    rest.values = snapshot.days.map((_day: UsageDay, i: number): number =>
      (rest.values[i] ?? 0) + usageSum(hidden.map((row: UsageSeries): number => row.values[i])));
    for (const row of hidden) {
      rest.total += row.total;
      if (row.total > 0) rest.details.push(new UsageModelTotal(row.name, row.total));
      if (row.hasEstimate) {
        rest.hasEstimate = true;
        rest.estimated = (rest.estimated ?? 0) + (row.estimated ?? 0);
      }
    }
  }
  if (!rest.other) return rows;
  let missing = rest.total - usageSum(rest.details.map((row: UsageModelTotal): number => row.tokens));
  if (start === 0 && end === snapshot.days.length && usageHasModels(snapshot)) {
    const reported = usageSum(snapshot.otherModels.map((row: UsageModelTotal): number => row.tokens));
    if (reported <= missing) {
      rest.details.push(...snapshot.otherModels);
      missing -= reported;
    }
  }
  rest.details.sort((a: UsageModelTotal, b: UsageModelTotal): number => b.tokens - a.tokens);
  if (missing > 0) rest.details.push(new UsageModelTotal(unavailable, missing));
  if (rows.length <= 4) return rows;
  return named.filter((row: UsageSeries): boolean => top.includes(row)).concat([rest]);
}

export class UsageTotals {
  tokens: number = 0;
  estimated: number | null = null;
  paid: number | null = null;
  estimateQuoted: boolean = false;
  estimateMissing: boolean = false;
  average: number = 0;
}
export function usageTotals(snapshot: UsageSnapshot, start: number, end: number,
  filter: UsageSeries | undefined = undefined): UsageTotals {
  const days = snapshot.days.slice(start, end);
  const totals = new UsageTotals();
  totals.tokens = filter === undefined
    ? days.reduce((sum: number, day: UsageDay): number => sum + usageSum(day.tokens), 0)
    : usageSum(filter.values.slice(start, end));
  if (filter !== undefined) {
    totals.estimated = filter.hasEstimate ? filter.estimated : null;
  } else {
    totals.estimateQuoted = days.some((day: UsageDay): boolean => day.acpEstimate !== null);
    totals.estimateMissing = days.some((day: UsageDay): boolean => day.acpMissingPrice);
    if (totals.estimateQuoted || totals.estimateMissing
      || days.some((day: UsageDay): boolean => day.money.some((value: number): boolean => value !== 0))) {
      totals.estimated = days.reduce((sum: number, day: UsageDay): number =>
        sum + usageSum(day.money) + (day.acpEstimate ?? 0), 0);
    }
    if (days.some((day: UsageDay): boolean => day.paid !== 0)) {
      totals.paid = days.reduce((sum: number, day: UsageDay): number => sum + day.paid, 0);
    }
  }
  totals.average = days.length > 0 ? totals.tokens / days.length : 0;
  return totals;
}
export function usageEstimateLabel(totals: UsageTotals, money: (value: number) => string,
  unavailable: string, partial: string): string {
  const value = totals.estimated ?? 0;
  if (totals.estimateMissing && !totals.estimateQuoted && value === 0) return unavailable;
  const formatted = value > 0 && value < 0.01 ? '<' + money(0.01) : money(value);
  return totals.estimateMissing ? formatted + ' · ' + partial : formatted;
}
export function usageCompact(value: number): string {
  const n = nonnegative(value);
  const sizes = [1e9, 1e6, 1e3]; const units = ['B', 'M', 'K'];
  for (let i = 0; i < sizes.length; i++) {
    if (n >= sizes[i]) return (n / sizes[i]).toFixed(1).replace(/\.0$/, '') + units[i];
  }
  return Math.round(n).toLocaleString();
}
export function usageResetLabel(source: UsageSource, strings: Record<string, Object>, now: number,
  expired: string): string {
  if (source.stale || !source.resetsAtMs) return source.when;
  const left = source.resetsAtMs - now;
  if (left <= 0) return expired;
  const minutes = Math.max(1, Math.floor(left / 60000));
  const d = Math.floor(minutes / 1440), h = Math.floor(minutes % 1440 / 60), m = minutes % 60;
  const key = d ? (h ? 'daysHours' : 'days') : h ? (m ? 'hoursMinutes' : 'hours') : 'minutes';
  const template = readStr(strings, 'durationShort.' + key);
  if (!template) return source.when;
  const duration = template.replace('{{d}}', String(d)).replace('{{h}}', String(h)).replace('{{m}}', String(m));
  return readStr(strings, 'resetsIn').replace('{{duration}}', duration) || duration;
}
export class UsageReadResult {
  snapshot: UsageSnapshot | null = null;
  deviceId: string = '';
  deviceName: string = '';
  issue: string = 'unavailable';
}
export function usageCandidates(devices: PresenceSnapshot[], preferred: string, pinned: string = ''): PresenceSnapshot[] {
  const rank = (device: PresenceSnapshot): number =>
    device.deviceId === preferred ? 0 : device.platform === 'darwin' ? 1 : 2;
  return devices.filter((device: PresenceSnapshot): boolean => device.online && device.remoteControlEnabled
    && (device.platform === 'darwin' || device.platform === 'win32' || device.platform === 'linux')
    && (!pinned || device.deviceId === pinned))
    .sort((a: PresenceSnapshot, b: PresenceSnapshot): number => rank(a) - rank(b));
}
/** Sequential fallback only until one computer answers; no polling or broadcast fan-out. */
export async function readUsageDashboard(client: DlClient, devices: PresenceSnapshot[], preferred: string,
  isCurrent: () => boolean, pinned: string = '', open?: (id: string) => Promise<void>): Promise<UsageReadResult> {
  const result = new UsageReadResult();
  const candidates = usageCandidates(devices, preferred, pinned);
  if (!candidates.length) { result.issue = 'offline'; return result; }
  let tooOld = 0;
  for (const device of candidates) {
    if (!isCurrent()) return result;
    try {
      if (open) await open(device.deviceId);
      if (!isCurrent()) return result;
      const options = new DlInvokeOptions();
      options.channel = 'device-link:usage-widget:snapshot:v1'; options.args = [];
      const envelope = await client.invoke(device.deviceId, options);
      if (!isCurrent()) return result;
      const raw = recordOrEmpty(unwrapInvokeResult(envelope));
      const snapshot = raw['ok'] === true ? parseUsageSnapshot(raw['snapshot']) : null;
      if (snapshot !== null) {
        result.snapshot = snapshot; result.deviceId = device.deviceId;
        result.deviceName = device.selfName || device.deviceName; result.issue = ''; return result;
      }
    } catch (error) {
      if (String(error).includes('CHANNEL_NOT_ALLOWED')) tooOld++;
    }
  }
  if (tooOld === candidates.length) {
    result.issue = 'unsupported';
    result.deviceId = candidates[0].deviceId;
  }
  return result;
}
