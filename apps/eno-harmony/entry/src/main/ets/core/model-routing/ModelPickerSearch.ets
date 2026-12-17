import { ModelRouteRow, ModelRoutingCatalog } from './ModelRoutingModels';
import { ModelRoutingSnapshot } from './ModelRoutingStore';

export function searchedRoutes(snapshot: ModelRoutingSnapshot, query: string): ModelRoutingSnapshot {
  const text = query.trim().toLowerCase();
  if (!text || !snapshot.catalog) return snapshot;
  const match = (route: ModelRouteRow): boolean =>
    [route.name, route.id, route.parentName, route.parentModel].join(' ').toLowerCase().includes(text);
  const filtered = new ModelRoutingSnapshot();
  filtered.status = snapshot.status;
  filtered.catalog = new ModelRoutingCatalog();
  filtered.catalog.routes = snapshot.catalog.routes.filter(match);
  filtered.catalog.expandedRoutes = snapshot.catalog.expandedRoutes.filter(match);
  return filtered;
}

export function hasPickerRoutes(snapshot: ModelRoutingSnapshot, query: string): boolean {
  const catalog = searchedRoutes(snapshot, query).catalog;
  return catalog !== null && (catalog.routes.length > 0 || catalog.expandedRoutes.length > 0);
}
