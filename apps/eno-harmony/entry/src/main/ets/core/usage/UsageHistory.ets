import { gunzipInvokeResult } from '../device-link/InvokeResultGunzip';
import { readStr, recordOrEmpty } from '../tasks/TaskModels';

const HISTORY_CHANNEL = 'maker:usage:device-rows';
const HISTORY_FORMAT = 'usage-device-rows-v1';
const HISTORY_MAX_BASE64 = 1500000;
const HISTORY_MAX_CHARS = 32 * 1024 * 1024;
const HISTORY_DAYS = 30;
const AUXILIARY_AGENT = 'auxiliary';

export type UsageHistoryInvoke = (channel: string, args: Object[]) => Promise<Object | undefined>;
export type UsageHistoryInflate = (base64: string, maxChars: number) => Promise<string>;
export type UsageHistoryName = (deviceId: string, agentKind: string, model: string) => string;

export class UsageHistoryRow {
  day: string = '';
  agentKind: string = '';
  model: string = '';
  tokens: number = 0;
}

export class UsageHistoryShare {
  key: string = '';
  agentKind: string = '';
  name: string = '';
  rank: number = 0;
  tokens: number = 0;
  share: number = 0;
}

export class UsageHistoryDay {
  date: string = '';
  tokens: number = 0;
  models: UsageHistoryShare[] = [];
}

export class UsageHistory {
  days: UsageHistoryDay[] = [];
  models: UsageHistoryShare[] = [];
  peak: number = 0;
}

interface ModelIdRule {
  pattern: RegExp;
  replacement: string;
}

const MODEL_ID_RULES: ModelIdRule[] = [
  { pattern: /\[\d+[km]\]$/, replacement: '' },
  { pattern: /^(?:global|us|eu|jp|au|ap)\./, replacement: '' },
  { pattern: /^(?:anthropic|meta|amazon|cohere|mistral|deepseek|ai21|twelvelabs|writer)\./, replacement: '' },
  { pattern: /^(?:@cf\/|workers-ai\/(?:@cf\/)?|accounts\/fireworks\/(?:models|routers)\/)/, replacement: '' },
  {
    pattern: /^(?:chatgpt|codex|openai-codex|x-ai|x-ai-grok|xai|anthropic-claude|anthropic|openai|google|deepseek-ai|deepseek|z-ai|zhipu|zai-org|moonshotai|moonshot|minimax|qwen|alibaba|bytedance-seed|bytedance|tencent|xiaomimimo|xiaomi|meta-llama|meta|nvidia|mistralai|mistral|cohere|amazon|stepfun|baichuan|01-ai|perplexity|microsoft|ibm|poolside|iflytek)\//,
    replacement: '',
  },
  { pattern: /-20\d{6}$/, replacement: '' },
  { pattern: /-v\d+:\d+$/, replacement: '' },
  { pattern: /(claude-(?:opus|sonnet|haiku|fable|mythos)-\d+)\.(\d+)/, replacement: '$1-$2' },
  { pattern: /v(\d+)p(\d+)/, replacement: 'v$1.$2' },
];
const MODEL_BRANDS: string[] = ['Gemini', 'DeepSeek', 'Grok', 'GLM', 'Kimi', 'MiMo', 'MiniMax'];

function routedModelId(raw: string): string {
  return raw.trim().replace(/#billing=(?:api|subscription)$/, '');
}

function usageModelId(raw: string): string {
  let id = routedModelId(raw).replace(/^byok-[^/]+\//i, '').toLowerCase();
  let previous = '';
  while (id !== previous) {
    previous = id;
    for (const rule of MODEL_ID_RULES) id = id.replace(rule.pattern, rule.replacement);
  }
  return id || raw;
}

function titledVariant(value: string): string {
  return value.split('-').map((part: string): string => part.charAt(0).toUpperCase() + part.slice(1)).join(' ');
}

export function usageModelName(raw: string): string {
  const id = usageModelId(raw);
  const slash = id.lastIndexOf('/');
  if (slash > 0 && slash < id.length - 1) return usageModelName(id.slice(slash + 1)) + ' · ' + id.slice(0, slash);
  const claude = id.match(/^claude-(opus|sonnet|haiku|fable|mythos)(?:-(\d+)(?:-(\d+))?)?/);
  if (claude !== null) {
    const version = claude[2] ? ' ' + claude[2] + (claude[3] ? '.' + claude[3] : '') : '';
    return titledVariant(claude[1]) + version + id.slice(claude[0].length);
  }
  const gpt = id.match(/^gpt-([^-]+)(?:-(.+))?$/);
  if (gpt !== null) return 'GPT-' + gpt[1] + (gpt[2] ? ' ' + titledVariant(gpt[2]) : '');
  const brand = MODEL_BRANDS.find((name: string): boolean => id.startsWith(name.toLowerCase() + '-'));
  return brand === undefined ? id : brand + ' ' + titledVariant(id.slice(brand.length + 1));
}

export function usageHistoryDates(now: Date): string[] {
  const dates: string[] = [];
  for (let offset = HISTORY_DAYS - 1; offset >= 0; offset--) {
    const day = new Date(now.getFullYear(), now.getMonth(), now.getDate() - offset);
    dates.push(`${day.getFullYear()}-${String(day.getMonth() + 1).padStart(2, '0')}-${String(day.getDate()).padStart(2, '0')}`);
  }
  return dates;
}

function tokenCount(row: Record<string, Object>, key: string): number {
  const value = row[key];
  if (typeof value !== 'number' || !Number.isSafeInteger(value) || value < 0) throw new Error('USAGE_HISTORY_INVALID');
  return value;
}

export function parseUsageHistoryRows(text: string): UsageHistoryRow[] {
  const values = recordOrEmpty(JSON.parse(text) as Object)['modelRows'];
  if (!Array.isArray(values)) throw new Error('USAGE_HISTORY_INVALID');
  return (values as Object[]).map((value: Object): UsageHistoryRow => {
    const raw = recordOrEmpty(value);
    const row = new UsageHistoryRow();
    row.day = readStr(raw, 'day');
    row.agentKind = readStr(raw, 'agentKind');
    row.model = readStr(raw, 'model');
    if (!/^\d{4}-\d{2}-\d{2}$/.test(row.day) || !row.agentKind || !row.model.trim()) throw new Error('USAGE_HISTORY_INVALID');
    row.tokens = tokenCount(raw, 'inputTokens') + tokenCount(raw, 'outputTokens')
      + tokenCount(raw, 'cacheReadTokens') + tokenCount(raw, 'cacheCreateTokens');
    return row;
  });
}

export async function readUsageHistoryRows(invoke: UsageHistoryInvoke, sinceDay: string,
  inflate: UsageHistoryInflate = gunzipInvokeResult): Promise<UsageHistoryRow[] | null> {
  try {
    const request: Record<string, Object> = { 'sinceDay': sinceDay, 'modelsOnly': true };
    const reply = recordOrEmpty(await invoke(HISTORY_CHANNEL, [request]));
    const packed = readStr(reply, 'rowsGz');
    if (reply['format'] !== HISTORY_FORMAT || !packed || packed.length > HISTORY_MAX_BASE64) return null;
    return parseUsageHistoryRows(await inflate(packed, HISTORY_MAX_CHARS));
  } catch (_error) {
    return null;
  }
}

function ranked(rows: UsageHistoryShare[]): UsageHistoryShare[] {
  const total = rows.reduce((sum: number, row: UsageHistoryShare): number => sum + row.tokens, 0);
  rows.forEach((row: UsageHistoryShare): void => { row.share = row.tokens / total; });
  return rows.sort((a: UsageHistoryShare, b: UsageHistoryShare): number =>
    b.tokens - a.tokens || (a.key < b.key ? -1 : 1));
}

function addTokens(rows: Map<string, UsageHistoryShare>, key: string, agentKind: string, tokens: number): UsageHistoryShare {
  const row = rows.get(key) ?? new UsageHistoryShare();
  row.key = key;
  row.agentKind = agentKind;
  row.tokens += tokens;
  rows.set(key, row);
  return row;
}

export function buildUsageHistory(reads: Map<string, UsageHistoryRow[] | null>, dates: string[],
  nameOf: UsageHistoryName): UsageHistory {
  const history = new UsageHistory();
  const models = new Map<string, UsageHistoryShare>();
  const byDay = new Map<string, Map<string, UsageHistoryShare>>();
  dates.forEach((date: string): void => { byDay.set(date, new Map<string, UsageHistoryShare>()); });
  reads.forEach((rows: UsageHistoryRow[] | null, deviceId: string): void => {
    for (const row of rows ?? []) {
      const day = byDay.get(row.day);
      if (day === undefined || row.tokens === 0) continue;
      const key = row.agentKind + ' ' + usageModelId(row.model);
      const model = addTokens(models, key, row.agentKind, row.tokens);
      if (!model.name) model.name = nameOf(deviceId, row.agentKind, routedModelId(row.model));
      addTokens(day, key, row.agentKind, row.tokens);
    }
  });
  history.models = ranked(Array.from(models.values()));
  history.models.forEach((model: UsageHistoryShare, rank: number): void => {
    model.rank = rank;
    if (!model.name) model.name = usageModelName(model.key.slice(model.agentKind.length + 1));
  });
  history.days = dates.map((date: string): UsageHistoryDay => {
    const day = new UsageHistoryDay();
    day.date = date;
    day.models = ranked(Array.from((byDay.get(date) as Map<string, UsageHistoryShare>).values()));
    for (const row of day.models) {
      const model = models.get(row.key) as UsageHistoryShare;
      row.name = model.name;
      row.rank = model.rank;
      day.tokens += row.tokens;
    }
    history.peak = Math.max(history.peak, day.tokens);
    return day;
  });
  return history;
}

export function usageHistoryModels(history: UsageHistory, date: string): UsageHistoryShare[] {
  return date ? history.days.find((day: UsageHistoryDay): boolean => day.date === date)?.models ?? [] : history.models;
}

export function usageHistoryAgents(history: UsageHistory, date: string): UsageHistoryShare[] {
  const agents = new Map<string, UsageHistoryShare>();
  for (const model of usageHistoryModels(history, date)) {
    if (model.agentKind !== AUXILIARY_AGENT) addTokens(agents, model.agentKind, model.agentKind, model.tokens);
  }
  return ranked(Array.from(agents.values()));
}

export function usageHistoryTick(peak: number): number {
  let tick = 0;
  for (let unit = 1; unit <= peak; unit *= 10) {
    for (const step of [1, 2, 5]) {
      if (unit * step <= peak * 0.95) tick = unit * step;
    }
  }
  return tick;
}

export function usageHistoryPercent(share: number): string {
  const percent = share * 100;
  if (Math.abs(percent - Math.round(percent)) < 0.05) return Math.round(percent) + '%';
  return percent.toFixed(1).replace(/\.0$/, '') + '%';
}
