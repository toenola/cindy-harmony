import { UsageSource } from './UsageDashboard';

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

export class UsagePeriod {
  kind: string = 'other';
  value: number = -1;
  resetAt: number = 0;
}

export function shortAccountName(name: string): string {
  const chars: string[] = [];
  for (let i = 0; i < name.length; i++) {
    const width = (name.codePointAt(i) ?? 0) > 0xffff ? 2 : 1;
    chars.push(name.slice(i, i + width));
    i += width - 1;
  }
  return chars.length > 12 ? chars.slice(0, 6).join('') + '…' + chars.slice(-5).join('') : name;
}

export function usagePeriodKind(label: string, requireGemini: boolean): string {
  let period = label.trim().replace(/ *[0-9]+%$/, '').replace(/^Sisa /, '').replace(/(剩余|剩餘|所余|所餘|の残り| 남음| left| übrig| restantes?| restant)$/, '').trim();
  const gemini = /^Gemini(?: Models)? · /i;
  if (requireGemini && !gemini.test(period)) return '';
  period = period.replace(gemini, '');
  if (/^(5h|5-hour|5 *(小时|小時|时|時|時間|시간|Stunden|horas|jam|heures))$/i.test(period)) return 'five';
  if (/^(7d|week|周限|週限|每周|每週|本周|本週|是周|是週|今週|이번 주|Weekly|Wöchentlich|Semanal|Minggu ini|Hebdomadaire)$/i.test(period)) return 'week';
  return '';
}

export function isAgyUsage(source: UsageSource): boolean {
  const brand = /(?:^| · )(Antigravity|Google Gemini)(?: · |$)/i;
  return /(?:^|:)acp-plugin:(?:_root__|_ns__[a-z0-9-]+__)?(?:agy|agy-acp|agy-plugin|cindy-antigravity-acp|cindy-antigravity-plugin|antigravity):(?:agy|antigravity)(?:~[^:]+)?(?::account:[^:]+)?$/i.test(source.id)
    || ((source.id.includes('acp-plugin:') || source.id.startsWith('share:'))
      && (brand.test(source.name) || brand.test(source.detail?.title ?? '')));
}

export function isAgyOtherPool(source: UsageSource): boolean {
  return isAgyUsage(source) && /Claude|GPT/i.test(source.detail?.plan ?? '');
}

export function projectUsageAccount(source: UsageSource): CardAccount {
  const row = new CardAccount();
  const agy = isAgyUsage(source);
  row.id = source.id;
  row.name = source.name;
  row.logo = agy ? 'agy' : source.logo;
  row.shortName = shortAccountName(row.name);
  row.resetsAt = source.resetsAtMs;
  row.reset = source.when.slice(0, 100);
  if (!source.reserve && source.unit === '%') {
    row.value = source.value + '%'; row.fill = Math.round(100 * source.fill);
  }
  const detail = source.detail;
  if (!detail) return row;
  const requireGemini = agy && !/(?:^| · )Gemini(?: Models)?$/i.test(detail.plan) && !isAgyOtherPool(source);
  for (const window of detail.windows) {
    const period = usagePeriodKind(window.label, requireGemini);
    if (period === 'five') row.fiveHour = Math.round(100 * window.fraction);
    if (period === 'week') row.week = Math.round(100 * window.fraction);
  }
  row.weekOnly = detail.ringCount === 1 && row.week >= 0;
  const primary = usagePeriodKind(detail.bigCaption, requireGemini);
  if (row.weekOnly || (primary === 'week' && row.week >= 0)) row.weekResetAt = row.resetsAt;
  else if (row.fiveHour >= 0 && (detail.ringCount === 1 || primary === 'five')) row.fiveHourResetAt = row.resetsAt;
  if (row.fiveHour >= 0 && !row.fiveHourResetAt) row.fiveHourResetAt = source.fiveHourResetAt;
  if (row.week >= 0 && !row.weekResetAt) row.weekResetAt = source.weekResetAt;
  return row;
}

export function usageAccountPeriods(account: CardAccount, source: UsageSource): UsagePeriod[] {
  const five = new UsagePeriod(), week = new UsagePeriod();
  five.kind = 'five'; five.value = account.fiveHour; five.resetAt = account.fiveHourResetAt;
  week.kind = 'week'; week.value = account.week; week.resetAt = account.weekResetAt;
  if (account.weekOnly) return [week];
  if (account.fiveHour < 0 && account.week < 0) {
    const other = new UsagePeriod();
    other.value = Math.round(100 * source.fill);
    return [other];
  }
  return source.detail?.ringCount === 1 ? [five] : [five, week];
}
