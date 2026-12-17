import { PluginUsageWindow } from './PluginEngines';

const PLUGIN_WEEKLY_WINDOW_MINUTES = 10080;
const MAX_WINDOW_MINUTES = 527040;
const NAMED_PERIOD_MINUTES = new Map<string, number>([
  ['hour', 60],
  ['hourly', 60],
  ['每小时', 60],
  ['每小時', 60],
  ['day', 1440],
  ['daily', 1440],
  ['日限', 1440],
  ['每日', 1440],
  ['今日', 1440],
  ['week', PLUGIN_WEEKLY_WINDOW_MINUTES],
  ['weekly', PLUGIN_WEEKLY_WINDOW_MINUTES],
  ['周限', PLUGIN_WEEKLY_WINDOW_MINUTES],
  ['本周', PLUGIN_WEEKLY_WINDOW_MINUTES],
  ['每周', PLUGIN_WEEKLY_WINDOW_MINUTES],
  ['週限', PLUGIN_WEEKLY_WINDOW_MINUTES],
  ['本週', PLUGIN_WEEKLY_WINDOW_MINUTES],
  ['每週', PLUGIN_WEEKLY_WINDOW_MINUTES],
  ['month', 30 * 1440],
  ['monthly', 30 * 1440],
  ['月限', 30 * 1440],
  ['本月', 30 * 1440],
  ['每月', 30 * 1440],
]);

const PERIOD_UNIT_MINUTES = new Map<string, number>([
  ['m', 1],
  ['min', 1],
  ['mins', 1],
  ['minute', 1],
  ['minutes', 1],
  ['分', 1],
  ['分钟', 1],
  ['分鐘', 1],
  ['h', 60],
  ['hr', 60],
  ['hrs', 60],
  ['hour', 60],
  ['hours', 60],
  ['时', 60],
  ['小时', 60],
  ['時', 60],
  ['小時', 60],
  ['d', 1440],
  ['day', 1440],
  ['days', 1440],
  ['天', 1440],
  ['日', 1440],
  ['w', PLUGIN_WEEKLY_WINDOW_MINUTES],
  ['wk', PLUGIN_WEEKLY_WINDOW_MINUTES],
  ['week', PLUGIN_WEEKLY_WINDOW_MINUTES],
  ['weeks', PLUGIN_WEEKLY_WINDOW_MINUTES],
  ['周', PLUGIN_WEEKLY_WINDOW_MINUTES],
  ['週', PLUGIN_WEEKLY_WINDOW_MINUTES],
]);

const GENERIC_GROUP_TOKENS = new Set<string>([
  'model',
  'models',
  'and',
  'or',
  'the',
  'for',
  'of',
  'with',
  'via',
  'in',
  'on',
  'all',
  'other',
  'others',
  'default',
  'quota',
  'limit',
  'limits',
  'usage',
  'window',
  'remaining',
  'tier',
  'plan',
  'group',
  'pro',
  'flash',
  'mini',
  'nano',
  'lite',
  'fast',
  'max',
  'ultra',
  'oss',
  'preview',
  'latest',
  'beta',
  'alpha',
  'thinking',
  'reasoning',
  'chat',
  'code',
  'coding',
]);

function groupName(window: PluginUsageWindow): string {
  const label = window.label.trim();
  const split = label.lastIndexOf(' · ');
  if (split <= 0) return '';
  const period = label.slice(split + 3).trim().toLowerCase();
  if (NAMED_PERIOD_MINUTES.has(period)) return label.slice(0, split).trim();
  const match = /^(\d{1,6})\s*([a-z一-鿿]+)$/.exec(period);
  const minutes = match === null ? 0 : Number(match[1]) * (PERIOD_UNIT_MINUTES.get(match[2]) ?? 0);
  return minutes >= 1 && minutes <= MAX_WINDOW_MINUTES ? label.slice(0, split).trim() : '';
}

function tokens(text: string): Set<string> {
  return new Set<string>(text.toLowerCase().split(/[^a-z0-9]+/).filter((part: string): boolean =>
    part.length >= 2 && !/^\d+$/.test(part) && !GENERIC_GROUP_TOKENS.has(part)));
}

export function selectSessionAntigravityQuota(windows: PluginUsageWindow[], providerId: string,
  model: string, modelLabel: string): PluginUsageWindow[] {
  const identity = /(?:^|:)acp-plugin:([^:]+):([^:~]+)(?:~[^:]+)?(?::account:[^:]+)?$/i.exec(providerId);
  const modelId = model.trim();
  if (identity === null || !/^(?:_root__|_ns__[a-z0-9-]+__)?(?:agy|agy-acp|agy-plugin|cindy-antigravity-acp|cindy-antigravity-plugin|antigravity)$/i.test(identity[1])
    || !/^(?:agy|antigravity)$/i.test(identity[2]) || !modelId || modelId === 'default') return windows;
  if (windows.some((row: PluginUsageWindow): boolean => row.models !== undefined)) {
    return windows.filter((row: PluginUsageWindow): boolean => row.models === undefined || row.models.includes(modelId));
  }
  const groups = new Set<string>();
  for (const row of windows) {
    const group = groupName(row);
    if (group) groups.add(group);
  }
  const modelTokens = tokens(modelId + ' ' + modelLabel);
  let best = '', bestScore = 0, tied = false;
  groups.forEach((group: string): void => {
    let score = 0;
    tokens(group).forEach((token: string): void => { if (modelTokens.has(token)) score++; });
    if (score > bestScore) {
      best = group; bestScore = score; tied = false;
    } else if (score > 0 && score === bestScore) tied = true;
  });
  return windows.filter((row: PluginUsageWindow): boolean => {
    const group = groupName(row);
    return !group || (!tied && group === best);
  });
}
