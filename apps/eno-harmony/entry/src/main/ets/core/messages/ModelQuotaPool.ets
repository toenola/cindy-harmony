export class QuotaMemberReading {
  key: string = '';
  cycle: number = 0;
  shortBlocked: boolean = false;
  shortResetMs: number | null = null;
  cohort: string = '';
  fullUsd: number | null = null;
  fullWeightedTokens: number | null = null;
  planPrior: number | null = null;
}

export class ModelQuotaPresentation {
  state: string = 'unavailable';
  usableNowPct: number | null = null;
  cycleRemainingPct: number | null = null;
  shortThrottled: boolean = false;
  recoveryTargetPct: number | null = null;
  resetsAtMs: number | null = null;
  enjoyUseHints: string[] = [];
}

function calibrated(row: QuotaMemberReading): boolean {
  return row.fullUsd !== null || row.fullWeightedTokens !== null;
}

function median(values: number[]): number | null {
  if (values.length === 0) return null;
  values.sort((a: number, b: number): number => a - b);
  return (values[Math.floor(values.length / 2)] + values[Math.floor((values.length - 1) / 2)]) / 2;
}

function capacityWeights(members: QuotaMemberReading[]): Map<string, number> {
  const result = new Map<string, number>();
  for (const row of members) {
    if (row.fullUsd !== null) result.set(row.key, row.fullUsd);
    else if (row.fullWeightedTokens !== null) {
      const ratios: number[] = [];
      for (const peer of members) {
        if (peer.cohort === row.cohort && peer.fullUsd !== null && peer.fullWeightedTokens !== null) {
          ratios.push(peer.fullUsd / peer.fullWeightedTokens);
        }
      }
      result.set(row.key, Math.max(0.5, row.fullWeightedTokens * (median(ratios) ?? 0.000003)));
    }
  }
  for (const row of members) {
    if (result.has(row.key) || row.planPrior === null) continue;
    const equivalent: number[] = [], scaled: number[] = [];
    for (const peer of members) {
      const weight = result.get(peer.key);
      if (!calibrated(peer) || peer.cohort !== row.cohort || peer.planPrior === null || weight === undefined) continue;
      if (peer.planPrior === row.planPrior) equivalent.push(weight);
      scaled.push(weight * row.planPrior / peer.planPrior);
    }
    result.set(row.key, median(equivalent) ?? median(scaled) ?? row.planPrior);
  }
  const global = median(Array.from(result.values())) ?? 1;
  for (const row of members) {
    if (result.has(row.key)) continue;
    const comparable: number[] = [];
    for (const peer of members) {
      const weight = result.get(peer.key);
      if (peer.cohort === row.cohort && weight !== undefined && (calibrated(peer) || peer.planPrior !== null)) comparable.push(weight);
    }
    result.set(row.key, median(comparable) ?? global);
  }
  return result;
}

export function averageModelQuota(readings: QuotaMemberReading[]): number | null {
  return quotaPresentation(readings).usableNowPct;
}

export function quotaPresentation(readings: QuotaMemberReading[], loading: boolean = false): ModelQuotaPresentation {
  const result = new ModelQuotaPresentation();
  const unique = new Map<string, QuotaMemberReading>();
  for (const row of readings) {
    const previous = unique.get(row.key);
    if (previous === undefined || (!calibrated(previous) && calibrated(row))) unique.set(row.key, row);
  }
  const members = Array.from(unique.values());
  if (members.length === 0) {
    result.state = loading ? 'loading' : 'unavailable';
    return result;
  }
  const weights = capacityWeights(members);
  let weighted = 0, total = 0, blocked = false, runnable = false;
  let reset: number | null = null;
  for (const row of members) {
    const weight = weights.get(row.key) ?? 1;
    total += weight;
    weighted += row.cycle * weight;
    blocked = blocked || row.shortBlocked;
    runnable = runnable || (!row.shortBlocked && Math.round(row.cycle) > 0);
    if (row.shortBlocked && row.shortResetMs !== null) reset = reset === null ? row.shortResetMs : Math.min(reset, row.shortResetMs);
  }
  result.state = 'ready';
  result.cycleRemainingPct = weighted / total;
  result.shortThrottled = !runnable && blocked;
  result.usableNowPct = result.shortThrottled ? 0 : result.cycleRemainingPct;
  if (result.shortThrottled) {
    result.resetsAtMs = reset;
    let projected = 0;
    if (reset !== null) {
      for (const row of members) {
        if (row.shortBlocked && row.shortResetMs !== null && row.shortResetMs <= reset + 30 * 60000) {
          projected += row.cycle * (weights.get(row.key) ?? 1);
        }
      }
    }
    const level = projected / total;
    const cycle = weighted / total;
    result.recoveryTargetPct = level > 1 ? level : cycle > 1 ? cycle : null;
  }
  return result;
}
