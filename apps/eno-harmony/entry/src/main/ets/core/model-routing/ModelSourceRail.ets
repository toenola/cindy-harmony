import { ComposerModelGroup, ComposerModelOption, modelProviderKind } from '../ComposerCatalog';
import { RemoteAgentCatalog } from '../tasks/RemoteAgentCatalogs';
import { PluginEngine, PluginEngineModel } from '../plugin-engines/PluginEngines';
import { PickerComputerPresentation, PickerSourcePresentation, pickerSourceKey } from './ModelPickerPresentation';

export const MODEL_SOURCE_ALL = 'picker:all';
export const MODEL_SOURCE_FAVORITES = 'picker:favorites';
export const MODEL_SOURCE_SMART = 'picker:smart';

export class ModelSourceTile {
  key: string = '';
  kind: string = 'all';
  label: string = '';
  mark: string = '';
  iconUrl: string = '';
  initials: string = '';
  deviceId: string = '';
  deviceName: string = '';
  remote: boolean = false;
  available: boolean = true;
  startsComputer: boolean = false;
}

export class ModelSourceRailLabels {
  all: string = '';
  favorites: string = '';
  smart: string = '';
}

export function pluginSourceKey(engine: PluginEngine, hostDeviceId: string): string {
  if (engine.providerId.includes('@')) return JSON.stringify([engine.deviceId || hostDeviceId,
    engine.providerId.split('@')[1], engine.hostAccount]);
  return JSON.stringify(['plugin', engine.deviceId || hostDeviceId, engine.providerId]);
}

function pinnedTile(key: string, kind: string, label: string): ModelSourceTile {
  const tile = new ModelSourceTile();
  tile.key = key;
  tile.kind = kind;
  tile.label = label;
  return tile;
}

function sourceTile(source: PickerSourcePresentation, computer: PickerComputerPresentation, hostDeviceId: string): ModelSourceTile {
  const tile = new ModelSourceTile();
  tile.key = source.key;
  tile.kind = source.kind;
  tile.label = source.account ? source.name + ' · ' + source.account : source.name;
  tile.mark = source.models.length > 0 ? modelProviderKind(source.models[0]) : source.mark;
  tile.initials = source.initials;
  tile.deviceId = computer.deviceId;
  tile.deviceName = computer.name;
  tile.remote = computer.deviceId !== hostDeviceId;
  tile.available = source.available;
  return tile;
}

function pluginTile(engine: PluginEngine, hostDeviceId: string, hostName: string): ModelSourceTile {
  const tile = new ModelSourceTile();
  tile.key = pluginSourceKey(engine, hostDeviceId);
  tile.kind = 'plugin';
  tile.label = engine.name;
  if (engine.harnessBrand === 'antigravity') tile.mark = 'gemini';
  else tile.iconUrl = engine.iconDataUrl;
  tile.initials = engine.name.trim().slice(0, 1).toUpperCase();
  tile.deviceId = engine.deviceId || hostDeviceId;
  tile.deviceName = engine.deviceName || (engine.deviceId ? '' : hostName);
  tile.remote = tile.deviceId !== hostDeviceId;
  tile.available = engine.availability === 'available';
  return tile;
}

export function modelSourceTiles(computers: PickerComputerPresentation[], plugins: PluginEngine[],
  hostDeviceId: string, hostName: string, hasFavorites: boolean, hasSmart: boolean,
  labels: ModelSourceRailLabels): ModelSourceTile[] {
  const tiles: ModelSourceTile[] = [pinnedTile(MODEL_SOURCE_ALL, 'all', labels.all)];
  if (hasFavorites) tiles.push(pinnedTile(MODEL_SOURCE_FAVORITES, 'favorites', labels.favorites));
  if (hasSmart) tiles.push(pinnedTile(MODEL_SOURCE_SMART, 'smart', labels.smart));
  const order: string[] = [];
  const byComputer = new Map<string, ModelSourceTile[]>();
  const add = (deviceId: string, tile: ModelSourceTile): void => {
    let list = byComputer.get(deviceId);
    if (list === undefined) {
      list = [];
      byComputer.set(deviceId, list);
      order.push(deviceId);
    }
    list.push(tile);
  };
  for (const computer of computers) {
    for (const source of computer.sources) add(computer.deviceId, sourceTile(source, computer, hostDeviceId));
  }
  for (const engine of plugins) add(engine.deviceId || hostDeviceId, pluginTile(engine, hostDeviceId, hostName));
  const local = order.indexOf(hostDeviceId);
  if (local > 0) {
    order.splice(local, 1);
    order.unshift(hostDeviceId);
  }
  for (const deviceId of order) {
    const list = byComputer.get(deviceId) ?? [];
    for (let i = 0; i < list.length; i++) {
      list[i].startsComputer = i === 0 && deviceId !== hostDeviceId;
      tiles.push(list[i]);
    }
  }
  return tiles;
}

export function addReceivedShareTiles(tiles: ModelSourceTile[], catalogs: RemoteAgentCatalog[],
  unavailable: string, paused: string): ModelSourceTile[] {
  for (const catalog of catalogs) {
    if (!catalog.deviceId.startsWith('share:') || tiles.some((tile: ModelSourceTile) => tile.deviceId === catalog.deviceId)) continue;
    const tile = new ModelSourceTile();
    tile.key = JSON.stringify([catalog.deviceId, catalog.shareProvider, '']);
    tile.kind = 'provider';
    tile.label = catalog.shareLabel;
    tile.initials = catalog.shareLabel.trim().slice(0, 1).toUpperCase();
    const provider = new ComposerModelOption();
    provider.providerId = catalog.shareProvider;
    tile.mark = modelProviderKind(provider);
    tile.deviceId = catalog.deviceId;
    tile.deviceName = catalog.sharePaused ? paused : catalog.shareHostOffline ? catalog.name : unavailable;
    tile.remote = true;
    tile.available = false;
    tile.startsComputer = true;
    tiles.push(tile);
  }
  return tiles;
}

export function filterGroupsBySource(groups: ComposerModelGroup[], key: string, hostDeviceId: string): ComposerModelGroup[] {
  if (key === MODEL_SOURCE_ALL) return groups;
  if (key === MODEL_SOURCE_SMART) return [];
  if (key === MODEL_SOURCE_FAVORITES) {
    return groups.filter((group: ComposerModelGroup): boolean => group.key === MODEL_SOURCE_FAVORITES);
  }
  const result: ComposerModelGroup[] = [];
  for (const group of groups) {
    if (group.key === MODEL_SOURCE_FAVORITES) continue;
    const options = group.options.filter((option: ComposerModelOption): boolean =>
      pickerSourceKey(option, hostDeviceId) === key);
    if (options.length === 0) continue;
    const projected = new ComposerModelGroup();
    projected.key = group.key;
    projected.name = group.name;
    projected.options = options;
    result.push(projected);
  }
  return result;
}

export function pluginFavorites(engine: PluginEngine, items: Object[], model: string): Record<string, Object>[] {
  const source = engine.deviceId ? 'agent-device-favorite:' + JSON.stringify([engine.deviceId, engine.providerId]) : engine.providerId;
  return (items as Record<string, Object>[]).filter((row: Record<string, Object>): boolean =>
    !!row['uid'] && row['providerId'] === source && row['modelId'] === model);
}

export function filterPluginsBySource(plugins: PluginEngine[], key: string, hostDeviceId: string, items: Object[] = []): PluginEngine[] {
  if (key === MODEL_SOURCE_FAVORITES) {
    return plugins.filter((engine: PluginEngine): boolean => engine.availability === 'available' &&
      (engine.models.some((model: PluginEngineModel): boolean => pluginFavorites(engine, items, model.id).length > 0)
        || (engine.defaultModelAllowed && pluginFavorites(engine, items, 'default').length > 0)));
  }
  if (key === MODEL_SOURCE_ALL) return plugins;
  return plugins.filter((engine: PluginEngine): boolean => pluginSourceKey(engine, hostDeviceId) === key);
}

export function sourceShowsRoutes(key: string): boolean {
  return key === MODEL_SOURCE_ALL || key === MODEL_SOURCE_SMART;
}
