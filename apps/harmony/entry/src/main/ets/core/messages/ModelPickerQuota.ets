import { common } from '@kit.AbilityKit';
import { harmonyV12String } from '../HarmonyStrings';
/** 模型选择器的账号额度：每台电脑、每个来源读一次，再按模型桶投影。 */
import { ComposerModelOption } from '../ComposerCatalog';
import { readNum, readObj, readStr, recordOrEmpty } from '../tasks/TaskModels';
import { selectUsageBucket } from './AccountUsage';

export class ModelQuotaCopy {
  remaining: string = '剩余';
  resets: string = '重置';
  account: string = '账号';
}
export function modelQuotaCopy(context: common.Context | undefined): ModelQuotaCopy {
  const copy = new ModelQuotaCopy();
  copy.remaining = harmonyV12String(context, 'v142_quota_remaining');
  copy.resets = harmonyV12String(context, 'v142_quota_resets');
  copy.account = harmonyV12String(context, 'v142_quota_account');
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
      // 额度不可用时隐藏本行额度，不显示 0%。
    }
  }
  return values;
}

export class ModelQuotaWindow {
  used: number = NaN;
  reset: number = NaN;
  minutes: number = 0;
}

function claudeFamily(value: string): string {
  const normalized = value.toLowerCase();
  return ['fable', 'mythos', 'opus', 'sonnet', 'haiku'].find((family: string): boolean => normalized.includes(family)) ?? '';
}

/** Same scope for the percentage and its expiry hint. Unknown windows never become zero. */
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
      append(bucket['primary'], 'usedPercent', 0); append(bucket['secondary'], 'usedPercent', 0);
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

function tightest(windows: ModelQuotaWindow[]): number | null {
  if (windows.length === 0) return null;
  return Math.max(0, Math.min(100, 100 - Math.max(...windows.map((row: ModelQuotaWindow): number => row.used))));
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
  expiring: Map<string, ModelQuotaExpiry> = new Map();
}
export function projectModelQuota(option: ComposerModelOption, deviceId: string,
  values: ModelPickerQuota[], now: number = Date.now(), accountIds: string[] = [], copy: ModelQuotaCopy = new ModelQuotaCopy()): ModelQuotaSummary {
  const summary = new ModelQuotaSummary();
  const source = sourceOf(option);
  if (!source) return summary;
  const quota = values.find((value: ModelPickerQuota): boolean => value.key === modelQuotaKey(deviceId, option));
  if (quota === undefined) return summary;
  const readings: number[] = [];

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
    const left = tightest(windows);
    if (left !== null) readings.push(left);
    const soon = expiring(windows, now);
    const key = readStr(account, 'accountKey') || JSON.stringify([quota.key, readStr(account, 'id')]);
    if (soon !== undefined) {
      const expiry = new ModelQuotaExpiry(); expiry.reset = soon.reset;
      expiry.hint = `${readStr(account, 'identity') || copy.account} · ${new Date(soon.reset * 1000).toLocaleString()} ${copy.resets}`;
      const previous = summary.expiring.get(key);
      if (previous === undefined || expiry.reset < previous.reset) summary.expiring.set(key, expiry);
    }
  }
  if (quota.accounts.length > 0) {
    summary.left = averageModelQuota(readings);
    return summary;
  }
  const windows = modelQuotaWindows(source, quota.raw, option, now);
  const left = tightest(windows);
  if (left === null) return summary;
  const soon = expiring(windows, now);
  summary.left = left;
  if (soon !== undefined) {
    const expiry = new ModelQuotaExpiry(); expiry.reset = soon.reset;
    expiry.hint = new Date(soon.reset * 1000).toLocaleString() + ' ' + copy.resets;
    summary.expiring.set(quota.key, expiry);
  }
  return summary;
}

export function averageModelQuota(readings: number[]): number | null {
  return readings.length ? readings.reduce((sum: number, value: number): number => sum + value, 0) / readings.length : null;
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
