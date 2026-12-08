import { common } from '@kit.AbilityKit';
import { harmonyV12String } from '../HarmonyStrings';
import { ComposerModelOption } from '../ComposerCatalog';
import { readNum, readObj, readStr, recordOrEmpty } from '../tasks/TaskModels';
import { selectUsageBucket } from './AccountUsage';
import { ModelQuotaPresentation, QuotaMemberReading, quotaPresentation } from './ModelQuotaPool';

export class ModelQuotaCopy {
  remaining: string = '剩余';
  resets: string = '重置';
  account: string = '账号';
  enjoy: string = '尽情用';
}
export function modelQuotaCopy(context: common.Context | undefined): ModelQuotaCopy {
  const copy = new ModelQuotaCopy();
  copy.remaining = harmonyV12String(context, 'v142_quota_remaining');
  copy.resets = harmonyV12String(context, 'v142_quota_resets');
  copy.account = harmonyV12String(context, 'v142_quota_account');
  copy.enjoy = harmonyV12String(context, 'v143_quota_enjoy');
  return copy;
}

export class ModelPickerQuota {
  key: string = '';
  source: string = '';
  identity: string = '';
  raw: Object | undefined = undefined;
  accounts: Record<string, Object>[] = [];
}

function sourceOf(option: ComposerModelOption): string {
  if (!option.subscription && !option.openAiSubscription) return '';
  if (option.providerId === 'openai') return 'codex';
  if (option.providerId === 'anthropic') return 'claude';
  if (option.providerId === 'xai') return 'xai';
  return '';
}

export function modelQuotaKey(deviceId: string, option: ComposerModelOption): string {
  return JSON.stringify([option.agentDeviceId || deviceId, option.providerId]);
}

export async function readModelPickerQuotas(
  deviceId: string,
  options: ComposerModelOption[],
  invoke: (target: string, channel: string, args: Object[]) => Promise<Object | undefined>,
): Promise<ModelPickerQuota[]> {
  const sources = new Map<string, ComposerModelOption>();
  for (const option of options) {
    if (sourceOf(option) && option.providerId) sources.set(modelQuotaKey(deviceId, option), option);
  }
  const values: ModelPickerQuota[] = [];
  for (const key of sources.keys()) {
    const option = sources.get(key);
    if (option === undefined) continue;
    const source = sourceOf(option);
    const target = option.agentDeviceId || deviceId;
    const value = new ModelPickerQuota();
    value.key = key;
    value.source = source;
    try {
      if ((option.providerId === 'openai' && source === 'codex')
        || (option.providerId === 'anthropic' && source === 'claude')) {
        const request: Record<string, Object> = {};
        request['action'] = 'read';
        request['providerId'] = option.providerId;
        const pool = recordOrEmpty(await invoke(target, 'maker:subscription-accounts', [request]));
        if (readStr(pool, 'providerId') !== option.providerId || !Array.isArray(pool['accounts'])) continue;
        const accounts = pool['accounts'] as Object[];
        value.accounts = accounts.map((raw: Object): Record<string, Object> => recordOrEmpty(raw));

      } else {
        const channel = source === 'codex' ? 'maker:usage:codex-rate-limits'
          : `maker:usage:${source}-subscription`;
        const raw = await invoke(target, channel, [option.providerId]);
        const returnedProvider = readStr(recordOrEmpty(raw), 'providerId');
        if (returnedProvider && returnedProvider !== option.providerId) continue;
        value.raw = raw;
      }
      values.push(value);
    } catch (_error) {
    }
  }
  return values;
}

export class ModelQuotaWindow {
  used: number = NaN;
  reset: number = NaN;
  minutes: number = 0;
  poolKey: string = '';
}

function claudeFamily(value: string): string {
  const normalized = value.toLowerCase();
  return ['fable', 'mythos', 'opus', 'sonnet', 'haiku'].find((family: string): boolean => normalized.includes(family)) ?? '';
}

export function modelQuotaWindows(source: string, raw: Object | undefined, option: ComposerModelOption,
  now: number): ModelQuotaWindow[] {
  const root = recordOrEmpty(raw);
  const result: ModelQuotaWindow[] = [];
  const append = (value: Object | undefined, field: string, minutes: number): void => {
    const window = recordOrEmpty(value), row = new ModelQuotaWindow();
    row.used = readNum(window, field, NaN); row.reset = readNum(window, 'resetsAt', NaN);
    row.minutes = readNum(window, 'windowMinutes', minutes);
    if (Number.isFinite(row.used) && !(Number.isFinite(row.reset) && row.reset * 1000 <= now)) result.push(row);
  };
  if (source === 'codex') {
    const table = readObj(root, 'rateLimitsByLimitId');
    const bucket = Object.keys(table).length > 0
      ? selectUsageBucket(table, option.id.replace(/^chatgpt\//, ''), now) : readObj(root, 'rateLimits');
    if (bucket !== null) {
      const key = Object.keys(table).find((id: string): boolean => table[id] === bucket) ?? '';
      append(bucket['primary'], 'usedPercent', 0); append(bucket['secondary'], 'usedPercent', 0);
      if (key && key !== 'codex' && key !== '__default__') {
        for (const row of result) row.poolKey = 'pool:codex:' + JSON.stringify([key]);
      }
    }
  } else if (source === 'claude') {
    append(root['fiveHour'], 'utilization', 300); append(root['sevenDay'], 'utilization', 10080);
    const scoped = root['scoped'];
    if (Array.isArray(scoped)) {
      const family = claudeFamily(option.id) || claudeFamily(option.label);
      const matched = (scoped as Object[]).map((entry: Object): Record<string, Object> => recordOrEmpty(entry))
        .find((window: Record<string, Object>): boolean => !!family
          && (claudeFamily(readStr(window, 'modelId')) || claudeFamily(readStr(window, 'modelDisplayName'))) === family);
      if (matched !== undefined) append(matched, 'utilization', 10080);
    }
  } else if (source === 'xai' && now - readNum(root, 'updatedAt', 0) <= 30 * 60 * 1000) {
    append(root, 'creditUsagePercent', 10080);
  }
  return result;
}

function applyCapacity(account: Record<string, Object>, source: string, cycle: ModelQuotaWindow,
  row: QuotaMemberReading): void {
  row.cohort = JSON.stringify([source, cycle.poolKey, cycle.minutes]);
  if (Array.isArray(account['capacity'])) {
    for (const item of account['capacity'] as Object[]) {
      const estimate = recordOrEmpty(item);
      const key = readStr(estimate, 'poolKey');
      if (readStr(estimate, 'status') !== 'ready' || readNum(estimate, 'windowMinutes', 0) !== cycle.minutes
        || (cycle.poolKey ? key !== cycle.poolKey : key.startsWith('pool:'))) continue;
      const dollars = readNum(estimate, 'fullUsd', 0);
      if (Number.isFinite(dollars) && dollars > 0) row.fullUsd = dollars;
      const tokens = readNum(estimate, 'fullWeightedTokens', 0);
      if (Number.isFinite(tokens) && tokens > 0) row.fullWeightedTokens = tokens;
      if (row.fullUsd !== null || row.fullWeightedTokens !== null) break;
    }
  }
  for (const key of ['planTier', 'planType', 'planDisplayName', 'plan']) {
    const plan = readStr(account, key).toLowerCase().replace(/×/g, 'x');
    if (source === 'codex') {
      if (/\bpro[\s_-]*max\b/.test(plan)) { row.planPrior = 1200; return; }
      if (/\bpro[\s_-]*lite\b/.test(plan)) { row.planPrior = 300; return; }
      if (/\bpro\b/.test(plan)) { row.planPrior = 600; return; }
      if (/\b(team|enterprise|business|edu)\b/.test(plan)) { row.planPrior = 120; return; }
      if (/\bplus\b/.test(plan)) { row.planPrior = 60; return; }
    } else if (source === 'claude') {
      if (/\b20x\b|max[_\s-]*20/.test(plan)) { row.planPrior = 1200; return; }
      if (/\b5x\b|\bmax\b|max[_\s-]*5/.test(plan)) { row.planPrior = 300; return; }
      if (/\b(team|enterprise)\b/.test(plan)) { row.planPrior = 120; return; }
      if (/\bpro\b/.test(plan)) { row.planPrior = 60; return; }
    }
  }
}

function memberReading(windows: ModelQuotaWindow[], key: string, source: string,
  account: Record<string, Object>): QuotaMemberReading | null {
  if (windows.length === 0) return null;
  const short = windows.filter((row: ModelQuotaWindow): boolean => row.minutes > 0 && row.minutes <= 360);
  const long = windows.filter((row: ModelQuotaWindow): boolean => row.minutes === 0 || row.minutes > 360);
  const cycle = (long.length > 0 ? long : windows).reduce((a: ModelQuotaWindow, b: ModelQuotaWindow): ModelQuotaWindow =>
    b.used > a.used ? b : a);
  const row = new QuotaMemberReading();
  row.key = key;
  row.cycle = Math.max(0, Math.min(100, 100 - cycle.used));
  applyCapacity(account, source, cycle, row);
  if (long.length > 0 && Math.round(row.cycle) > 0) {
    const exhausted = short.filter((item: ModelQuotaWindow): boolean => item.used >= 100);
    row.shortBlocked = exhausted.length > 0;
    for (const item of exhausted) {
      if (Number.isFinite(item.reset)) row.shortResetMs = Math.max(row.shortResetMs ?? 0, item.reset * 1000);
    }
  }
  return row;
}

function expiring(windows: ModelQuotaWindow[], now: number): ModelQuotaWindow | undefined {
  return windows.filter((row: ModelQuotaWindow): boolean => {
    const remainingMs = row.reset * 1000 - now, duration = row.minutes * 60000;
    return row.minutes > 1440 && remainingMs > 0 && remainingMs <= 86400000
      && row.used <= 90 * (1 - remainingMs / duration);
  }).sort((a: ModelQuotaWindow, b: ModelQuotaWindow): number => a.reset - b.reset)[0];
}

export class ModelQuotaExpiry {
  reset: number = 0;
  hint: string = '';
}
export class ModelQuotaSummary {
  left: number | null = null;
  readings: QuotaMemberReading[] = [];
  expiring: Map<string, ModelQuotaExpiry> = new Map();
}
export function projectModelQuota(option: ComposerModelOption, deviceId: string,
  values: ModelPickerQuota[], now: number = Date.now(), accountIds: string[] = [], copy: ModelQuotaCopy = new ModelQuotaCopy()): ModelQuotaSummary {
  const summary = new ModelQuotaSummary();
  const source = sourceOf(option);
  if (!source) return summary;
  const quota = values.find((value: ModelPickerQuota): boolean => value.key === modelQuotaKey(deviceId, option));
  if (quota === undefined) return summary;

  const accounts = quota.accounts.filter((account: Record<string, Object>): boolean =>
    (accountIds.length === 0 || accountIds.includes(readStr(account, 'id')))
      && (quota.accounts.length === 1 || account['paused'] !== true));
  for (const account of accounts) {
    const usage = readObj(account, 'usage');
    let raw: Object | undefined = usage[source];
    if (source === 'codex') {
      const wrapper: Record<string, Object> = {};
      wrapper['rateLimitsByLimitId'] = readObj(readObj(usage, 'codex'), 'buckets'); raw = wrapper;
    }
    const windows = modelQuotaWindows(source, raw, option, now);
    const soon = expiring(windows, now);
    const key = JSON.stringify([source, readStr(account, 'accountKey') || JSON.stringify([quota.key, readStr(account, 'id')])]);
    const reading = memberReading(windows, key, source, account);
    if (reading !== null) summary.readings.push(reading);
    if (soon !== undefined) {
      const expiry = new ModelQuotaExpiry(); expiry.reset = soon.reset;
      expiry.hint = `${copy.enjoy} · ${readStr(account, 'identity') || copy.account} · ${new Date(soon.reset * 1000).toLocaleString()} ${copy.resets}`;
      const previous = summary.expiring.get(key);
      if (previous === undefined || expiry.reset < previous.reset) summary.expiring.set(key, expiry);
    }
  }
  if (quota.accounts.length > 0) {
    summary.left = quotaPresentation(summary.readings).usableNowPct;
    return summary;
  }
  const windows = modelQuotaWindows(source, quota.raw, option, now);
  const reading = memberReading(windows, quota.key, source, recordOrEmpty(undefined));
  if (reading === null) return summary;
  summary.readings.push(reading);
  const soon = expiring(windows, now);
  summary.left = quotaPresentation(summary.readings).usableNowPct;
  if (soon !== undefined) {
    const expiry = new ModelQuotaExpiry(); expiry.reset = soon.reset;
    expiry.hint = copy.enjoy + ' · ' + new Date(soon.reset * 1000).toLocaleString() + ' ' + copy.resets;
    summary.expiring.set(quota.key, expiry);
  }
  return summary;
}

export function presentModelQuota(summary: ModelQuotaSummary, loading: boolean = false): ModelQuotaPresentation {
  const result = quotaPresentation(summary.readings, loading);
  summary.expiring.forEach((expiry: ModelQuotaExpiry): void => { result.enjoyUseHints.push(expiry.hint); });
  return result;
}
export function modelQuotaSummaryLine(summary: ModelQuotaSummary, copy: ModelQuotaCopy = new ModelQuotaCopy()): string {
  if (summary.left === null) return '';
  const hints: string[] = [];
  summary.expiring.forEach((expiry: ModelQuotaExpiry): void => { hints.push(expiry.hint); });
  return `${copy.remaining} ${Math.round(summary.left)}%${hints.length ? ' · ' + hints.join(' · ') : ''}`;
}
export function modelQuotaLine(option: ComposerModelOption, deviceId: string,
  values: ModelPickerQuota[], now: number = Date.now(), copy: ModelQuotaCopy = new ModelQuotaCopy()): string {
  return modelQuotaSummaryLine(projectModelQuota(option, deviceId, values, now, [], copy), copy);
}
