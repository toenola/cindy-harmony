import { MarketCounts, MarketItem, MarketPage, PluginDetail } from './portable';
import { PLUGIN_REUSE_MS } from './PluginDisplayCache';

class MarketEntry<T> {
  deviceId: string;
  value: T;
  at: number;

  constructor(deviceId: string, value: T, at: number) {
    this.deviceId = deviceId;
    this.value = value;
    this.at = at;
  }
}

function remember<T>(entries: Map<string, MarketEntry<T>>, key: string, entry: MarketEntry<T>, limit: number): void {
  entries.delete(key);
  entries.set(key, entry);
  if (entries.size > limit) entries.delete(entries.keys().next().value);
}

export class PluginMarketQuery {
  deviceId: string;
  filter: string;
  query: string;
  category: string;

  constructor(deviceId: string, filter: string, query: string, category: string) {
    this.deviceId = deviceId;
    this.filter = filter;
    this.query = query;
    this.category = category;
  }

  key(): string { return JSON.stringify([this.deviceId, this.filter, this.query]); }

  countsKey(): string { return JSON.stringify([this.deviceId, this.query]); }

  detailKey(item: MarketItem): string {
    return JSON.stringify([this.key(), item.pluginId, item.releaseId, item.sourceType, item.sourceIdentity, item.installState]);
  }
}

export class PluginMarketCache {
  private lists: Map<string, MarketEntry<MarketPage>> = new Map();
  private counts: Map<string, MarketEntry<MarketCounts | null>> = new Map();
  private details: Map<string, MarketEntry<PluginDetail>> = new Map();

  list(query: PluginMarketQuery): MarketPage | undefined { return this.lists.get(query.key())?.value; }
  count(query: PluginMarketQuery): MarketCounts | null { return this.counts.get(query.countsKey())?.value ?? null; }
  detail(key: string): PluginDetail | undefined { return this.details.get(key)?.value; }

  freshList(query: PluginMarketQuery, now: number): boolean {
    return this.fresh(this.lists.get(query.key()), now);
  }

  freshCount(query: PluginMarketQuery, now: number): boolean { return this.fresh(this.counts.get(query.countsKey()), now); }
  freshDetail(key: string, now: number): boolean { return this.fresh(this.details.get(key), now); }

  private fresh<T>(entry: MarketEntry<T> | undefined, now: number): boolean {
    return entry !== undefined && now - entry.at < PLUGIN_REUSE_MS;
  }

  putList(query: PluginMarketQuery, value: MarketPage, now: number): void {
    const entry = new MarketEntry<MarketPage>(query.deviceId, value, now);
    remember(this.lists, query.key(), entry, 6);
  }

  putCount(query: PluginMarketQuery, value: MarketCounts | null, now: number): void {
    const entry = new MarketEntry<MarketCounts | null>(query.deviceId, value, now);
    remember(this.counts, query.countsKey(), entry, 6);
  }

  putDetail(device: string, key: string, value: PluginDetail, now: number): void {
    const entry = new MarketEntry<PluginDetail>(device, value, now);
    remember(this.details, key, entry, 24);
  }

  invalidate(device: string, discard: boolean): void {
    this.expire(this.lists, device, discard);
    this.expire(this.counts, device, discard);
    this.expire(this.details, device, discard);
  }

  private expire<T>(entries: Map<string, MarketEntry<T>>, device: string, discard: boolean): void {
    entries.forEach((entry: MarketEntry<T>, key: string): void => {
      if (entry.deviceId !== device) return;
      if (discard) entries.delete(key);
      else entry.at = Number.NEGATIVE_INFINITY;
    });
  }
}
