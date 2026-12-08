import { ComposerModelOption } from '../ComposerCatalog';
import { ModelQuotaExpiry, ModelQuotaCopy, ModelPickerQuota, ModelQuotaSummary, modelQuotaKey, modelQuotaSummaryLine,
  projectModelQuota } from '../messages/ModelPickerQuota';
import { QuotaMemberReading, averageModelQuota } from '../messages/ModelQuotaPool';
import { readNum, readObj, readStr, recordOrEmpty } from '../tasks/TaskModels';
import { ModelRoute, ModelRouteRow, ModelRoutingCatalog } from './ModelRoutingModels';

function quotaOption(candidate: ModelRoute, label: string): ComposerModelOption {
  const option = new ComposerModelOption();
  option.id = candidate.model; option.label = label; option.providerId = candidate.providerId;
  option.agentDeviceId = candidate.agentDeviceId; option.subscription = true;
  return option;
}
function candidatesFor(row: ModelRouteRow, catalog: ModelRoutingCatalog, expand: boolean = true): ModelRoute[] {
  const result: ModelRoute[] = [];
  for (const candidate of row.candidates) {
    const owner = catalog.sourceRoutes.find((group): boolean => group.id === row.parentId);
    const disabled = owner?.sources.some((source): boolean => source.off
      && source.providerId === candidate.providerId && source.agentDeviceId === candidate.agentDeviceId
      && (!source.accountId || source.accountId === candidate.accountId)) === true;
    if (disabled) continue;
    if (!candidate.mergedRouteId) { result.push(candidate); continue; }
    if (!expand) continue;
    const expanded = catalog.expandedRoutes.find((item: ModelRouteRow): boolean =>
      item.parentId === candidate.mergedRouteId && item.parentModel === candidate.mergedModel);
    if (expanded !== undefined) result.push(...candidatesFor(expanded, catalog, false));
  }
  return result;
}
function snapshotRemaining(candidate: ModelRoute, values: ModelPickerQuota[], now: number): number | null {
  const readings: number[] = [];
  for (const sample of values) {
    if (!sample.key.startsWith('route:')) continue;
    const trace = recordOrEmpty(sample.raw)['trace'];
    if (!Array.isArray(trace)) continue;
    for (const item of trace as Object[]) {
      const row = recordOrEmpty(item), quota = readObj(row, 'quota');
      if (readStr(row, 'providerId') !== candidate.providerId || readStr(row, 'agentDeviceId') !== candidate.agentDeviceId
        || (candidate.accountId && readStr(row, 'accountId') !== candidate.accountId)
        || readStr(row, 'model') !== candidate.model) continue;
      const used = readNum(quota, 'usedPercent', NaN), reset = readNum(quota, 'resetAtMs', NaN);
      if (Number.isFinite(used) && !(Number.isFinite(reset) && reset <= now)) readings.push(Math.max(0, Math.min(100, 100 - used)));
    }
  }
  return readings.length ? Math.min(...readings) : null;
}

export async function readModelRouteQuotas(device: string, catalog: ModelRoutingCatalog | null,
  values: ModelPickerQuota[], requested: Set<string>,
  invoke: (target: string, channel: string, args: Object[]) => Promise<Object | undefined>,
): Promise<ModelPickerQuota[]> {
  if (catalog === null) return [];
  const result: ModelPickerQuota[] = [];
  for (const row of catalog.routes.concat(catalog.expandedRoutes)) {
    const key = 'route:' + row.id;
    if (requested.has(key)) continue;
    const candidates = candidatesFor(row, catalog);
    if (!candidates.some((candidate: ModelRoute): boolean => !values.some((pool: ModelPickerQuota): boolean =>
      pool.key === modelQuotaKey(device, quotaOption(candidate, row.name)) && pool.accounts.length > 0))) continue;
    requested.add(key);
    const selection: Record<string, Object> = {}; selection['type'] = 'route'; selection['id'] = row.id;
    const request: Record<string, Object> = {};
    request['selection'] = selection; request['dryRun'] = true; request['cachedQuota'] = true; request['passiveQuota'] = true;
    try {
      const sample = new ModelPickerQuota(); sample.key = key;
      sample.raw = await invoke(device, 'model-groups:resolve', [request]); result.push(sample);
    } catch (_error) {
    }
  }
  return result;
}

function mergeSummary(into: ModelQuotaSummary, child: ModelQuotaSummary): void {
  into.readings.push(...child.readings);
  child.expiring.forEach((expiry: ModelQuotaExpiry, key: string): void => {
    const previous = into.expiring.get(key);
    if (previous === undefined || expiry.reset < previous.reset) into.expiring.set(key, expiry);
  });
}

export function projectModelRouteQuota(row: ModelRouteRow, catalog: ModelRoutingCatalog,
  device: string, values: ModelPickerQuota[], now: number = Date.now(), copy: ModelQuotaCopy = new ModelQuotaCopy()): ModelQuotaSummary {
  const summary = new ModelQuotaSummary();
  for (const candidate of candidatesFor(row, catalog)) {
    const option = quotaOption(candidate, row.name);
    const child = projectModelQuota(option, device, values, now, candidate.accountId ? [candidate.accountId] : [], copy);
    if (child.readings.length === 0) {
      const left = snapshotRemaining(candidate, values, now);
      if (left !== null) {
        const reading = new QuotaMemberReading();
        reading.key = JSON.stringify([modelQuotaKey(device, option), candidate.accountId, candidate.model]);
        reading.cycle = left;
        child.readings.push(reading);
      }
    }
    mergeSummary(summary, child);
  }
  summary.left = averageModelQuota(summary.readings);
  return summary;
}

export function modelRouteQuotaLine(row: ModelRouteRow, catalog: ModelRoutingCatalog | null,
  device: string, values: ModelPickerQuota[], copy: ModelQuotaCopy = new ModelQuotaCopy()): string {
  return catalog === null ? '' : modelQuotaSummaryLine(projectModelRouteQuota(row, catalog, device, values, Date.now(), copy), copy);
}

export function modelRouteQuotaHints(catalog: ModelRoutingCatalog | null, device: string,
  values: ModelPickerQuota[], copy: ModelQuotaCopy): Map<string, string> {
  const hints = new Map<string, string>();
  if (catalog === null) return hints;
  for (const row of catalog.routes.concat(catalog.expandedRoutes)) {
    hints.set(row.id, modelRouteQuotaLine(row, catalog, device, values, copy));
  }
  return hints;
}
