import { computer, MarketCounts, MarketItem, pluginMarketFilterCount } from './portable';
import { ManagedDevice } from './Directory';

export const PLUGIN_SCOPES: string[] = ['all', 'official', 'community', 'organization', 'custom'];
const PLUGIN_CARD_MIN_WIDTH = 200;
const PLUGIN_CARD_ROOMY_WIDTH = 300;
const DAY_MS = 86400000;
const RELATIVE_DAYS = 30;

export enum MarketItemState {
  Install = 'install',
  Update = 'update',
  Installed = 'installed',
  Conflict = 'conflict',
  Unverified = 'unverified',
}

export class PluginGrid {
  columns: number = 1;
  roomy: boolean = true;
}

export function manageableHosts(rows: ManagedDevice[]): ManagedDevice[] {
  return rows.filter((row: ManagedDevice): boolean => computer(row));
}

export function pluginMarketTarget(rows: ManagedDevice[], installed: string, chosen: string, remembered: string): string {
  const explicit = installed || chosen;
  if (explicit && rows.some((row: ManagedDevice): boolean => row.deviceId === explicit)) return explicit;
  const preferred = rows.find((row: ManagedDevice): boolean => row.online && row.deviceId === remembered);
  return preferred?.deviceId ?? rows.find((row: ManagedDevice): boolean => row.online)?.deviceId ??
    rows.find((row: ManagedDevice): boolean => row.deviceId === remembered)?.deviceId ?? rows[0]?.deviceId ?? '';
}

export function marketFilter(filterIndex: number, query: string): string {
  return query.trim() ? 'all' : PLUGIN_SCOPES[filterIndex];
}

export function marketShowsCategories(filter: string): boolean {
  return filter === 'all' || filter === 'official' || filter === 'community';
}

export function marketCategory(filter: string, selected: string): string {
  return marketShowsCategories(filter) ? selected : 'all';
}

export function marketItemsInCategory(items: MarketItem[], category: string): MarketItem[] {
  return category === 'all' ? items : items.filter((item: MarketItem): boolean => item.category === category);
}

export function countedLabel(label: string, count: number | undefined): string {
  return count === undefined ? label : label + ' ' + count;
}

export function marketFilterLabel(label: string, counts: MarketCounts | null, filter: string): string {
  return countedLabel(label, pluginMarketFilterCount(counts, filter));
}

export function marketItemState(item: MarketItem): MarketItemState {
  if (item.installState === 'conflict') return MarketItemState.Conflict;
  if (item.sourceType !== 'server' && !item.sourceIdentity) return MarketItemState.Unverified;
  if (item.installState === 'update-available') return MarketItemState.Update;
  return item.installState === 'installed' ? MarketItemState.Installed : MarketItemState.Install;
}

export function pluginGrid(paneWidth: number, fontScale: number, gap: number, inset: number): PluginGrid {
  const grid = new PluginGrid();
  const available = paneWidth - 2 * inset;
  grid.columns = available >= 2 * PLUGIN_CARD_MIN_WIDTH * fontScale + gap ? 2 : 1;
  grid.roomy = (available - (grid.columns - 1) * gap) / grid.columns >= PLUGIN_CARD_ROOMY_WIDTH * fontScale;
  return grid;
}

export function publishedDaysAgo(publishedAt: string, now: number): number {
  const published = Date.parse(publishedAt);
  if (Number.isNaN(published)) return -1;
  const midnight = new Date(now).setHours(0, 0, 0, 0);
  const days = Math.max(0, Math.ceil((midnight - published) / DAY_MS));
  return days <= RELATIVE_DAYS ? days : -1;
}
