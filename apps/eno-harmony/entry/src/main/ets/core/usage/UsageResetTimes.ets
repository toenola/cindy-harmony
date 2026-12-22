import { selectUsageBucket } from '../messages/AccountUsage';
import { PluginUsage, normalizePluginUsage, pluginEngineKey } from '../plugin-engines/PluginEngines';
import { readNum, readObj, readStr, recordOrEmpty } from '../tasks/TaskModels';
import { projectUsageAccount, usagePeriodKind } from './UsageAccounts';
import { UsageSnapshot, UsageSource, UsageWindow } from './UsageDashboard';

export type UsageResetRead = (channel: string, args: Object[]) => Promise<Object | undefined>;

const ACCOUNTS_CHANNEL = 'maker:subscription-accounts';
const PLUGIN_USAGE_CHANNEL = 'maker:get-plugin-engine-usage';
const PLUGIN_PREFIX = 'acp-plugin:';
const ACCOUNT_SEPARATOR = ':account:';
const FIVE_HOUR_MINUTES = 300;
const WEEK_MINUTES = 7 * 24 * 60;

function resetProvider(source: UsageSource): string {
  if (source.kind !== 'subscription' || source.stale) return '';
  if (source.id.startsWith('share:') || source.id.startsWith('remote:')) return '';
  if (!source.id.startsWith(PLUGIN_PREFIX) && source.logo !== 'claude' && source.logo !== 'codex') return '';
  const account = projectUsageAccount(source);
  const missing = (account.fiveHour >= 0 && !account.fiveHourResetAt) || (account.week >= 0 && !account.weekResetAt);
  return missing ? source.id.split(ACCOUNT_SEPARATOR)[0] : '';
}

export function usageResetProviders(snapshot: UsageSnapshot): string[] {
  const providers = new Set<string>();
  for (const source of snapshot.sources) {
    const provider = resetProvider(source);
    if (provider) providers.add(provider);
  }
  return Array.from(providers);
}

function setReset(source: UsageSource, period: string, resetAt: number): void {
  if (period === 'five') source.fiveHourResetAt = resetAt;
  if (period === 'week') source.weekResetAt = resetAt;
}

function applyClaude(source: UsageSource, usage: Record<string, Object>): void {
  setReset(source, 'five', readNum(readObj(usage, 'fiveHour'), 'resetsAt', 0) * 1000);
  setReset(source, 'week', readNum(readObj(usage, 'sevenDay'), 'resetsAt', 0) * 1000);
}

function applyCodex(source: UsageSource, usage: Record<string, Object>, now: number): void {
  const bucket = selectUsageBucket(readObj(usage, 'buckets'), '', now);
  for (const name of ['primary', 'secondary']) {
    const window = readObj(bucket, name);
    const resetAt = readNum(window, 'resetsAt', 0) * 1000;
    if (!resetAt) continue;
    const minutes = readNum(window, 'windowMinutes', WEEK_MINUTES);
    setReset(source, minutes === FIVE_HOUR_MINUTES ? 'five' : minutes >= WEEK_MINUTES ? 'week' : '', resetAt);
  }
}

function applyPlugin(source: UsageSource, usage: PluginUsage | null): void {
  if (usage === null) return;
  const plan = source.detail?.plan ?? '';
  for (const window of usage.windows) {
    const separator = window.label.lastIndexOf(' · ');
    const group = separator < 0 ? '' : window.label.slice(0, separator);
    const pool = group.replace(/\s+models$/i, '').replace(/\s+and\s+/gi, ' & ');
    const shown = !group || plan === pool || plan.endsWith(' · ' + pool)
      || (source.detail?.windows ?? []).some((row: UsageWindow): boolean => row.label.startsWith(group + ' · '));
    if (!shown) continue;
    setReset(source, usagePeriodKind(separator < 0 ? window.label : window.label.slice(separator + 3), false), window.resetsAt);
  }
}

async function readOrBlank(read: UsageResetRead, channel: string, args: Object[]): Promise<Object | undefined> {
  try {
    return await read(channel, args);
  } catch (_error) {
    return undefined;
  }
}

async function readProviderResets(provider: string, snapshot: UsageSnapshot, read: UsageResetRead,
  isCurrent: () => boolean): Promise<void> {
  const request: Record<string, Object> = { 'action': 'read', 'providerId': provider };
  const pool = await readOrBlank(read, ACCOUNTS_CHANNEL, [request]);
  if (!isCurrent()) return;
  if (pool !== undefined) {
    const accounts = recordOrEmpty(pool)['accounts'];
    if (!Array.isArray(accounts)) return;
    for (const entry of accounts as Object[]) {
      const account = recordOrEmpty(entry), id = readStr(account, 'id'), usage = readObj(account, 'usage');
      const sourceId = id === 'default' ? provider : provider + ACCOUNT_SEPARATOR + id;
      const source = snapshot.sources.find((row: UsageSource): boolean => row.id === sourceId);
      if (!source) continue;
      if (provider.startsWith(PLUGIN_PREFIX)) applyPlugin(source, normalizePluginUsage(usage['plugin']));
      else if (source.logo === 'claude') applyClaude(source, readObj(usage, 'claude'));
      else applyCodex(source, readObj(usage, 'codex'), Date.now());
    }
    return;
  }
  if (!provider.startsWith(PLUGIN_PREFIX)) return;
  const usage = await readOrBlank(read, PLUGIN_USAGE_CHANNEL, [pluginEngineKey(provider)]);
  const source = snapshot.sources.find((row: UsageSource): boolean => row.id === provider);
  if (isCurrent() && source) applyPlugin(source, normalizePluginUsage(usage));
}

export async function readUsageResetTimes(snapshot: UsageSnapshot, read: UsageResetRead,
  isCurrent: () => boolean): Promise<void> {
  await Promise.all(usageResetProviders(snapshot).map((provider: string): Promise<void> =>
    readProviderResets(provider, snapshot, read, isCurrent)));
}
