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

export class UsageSource {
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
export class UsageSnapshot {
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
/** Missing snapshots are unavailable, never a fabricated zero balance. */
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
  (root['sources'] as Object[]).slice(0, 64).forEach((value: Object): void => {
    const raw = recordOrEmpty(value);
    if (raw['kind'] !== 'subscription' && raw['kind'] !== 'balance') return;
    const item = new UsageSource();
    item.id = readStr(raw, 'id'); item.kind = readStr(raw, 'kind');
    item.name = readStr(raw, 'name'); item.logo = readStr(raw, 'logo');
    item.monogram = readStr(raw, 'monogram'); item.value = readStr(raw, 'value');
    item.unit = readStr(raw, 'unit'); item.label = readStr(raw, 'label');
    item.level = readStr(raw, 'level'); item.fill = Math.min(1, nonnegative(readNum(raw, 'fill', 0)));
    item.when = readStr(raw, 'when'); item.resetsAtMs = nonnegative(readNum(raw, 'resetsAtMs', 0));
    item.reserve = raw['reserve'] === true; item.emphasized = raw['emphasized'] === true;
    item.stale = raw['stale'] === true;
    item.unusedAtReset = raw['unusedAtReset'] === true;
    item.detail = parseUsageDetail(raw['detail']);
    out.sources.push(item);
  });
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
  end: number = snapshot.days.length): UsageSeries[] {
  const modelMode = usageHasModels(snapshot);
  const names = modelMode ? snapshot.models.concat([other]) : ['Codex', 'Claude Code', 'Pi'];
  const indices = modelMode ? names.map((_name: string, i: number): number => i) : [1, 0, 2];
  const days = snapshot.days.slice(start, end);
  const pricedDays = days.filter((day: UsageDay): boolean => day.modelMoney.length === names.length);
  const all = names.map((name: string, index: number): UsageSeries => {
    const series = new UsageSeries();
    series.name = name; series.colorIndex = index;
    series.other = modelMode && index === snapshot.models.length;
    series.harness = modelMode ? snapshot.modelHarnesses[index] ?? '' : ['codex', 'claude-code', 'pi'][index];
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
