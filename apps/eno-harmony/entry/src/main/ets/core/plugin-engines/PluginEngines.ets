import { normalizeModelSpeeds, convergeFastMode } from '../messages/portable/taskPresentation';
import { readNum, readObj, readStr, recordOrEmpty } from '../tasks/TaskModels';

const PREFIX = 'acp-plugin:';
export const MAX_PLUGIN_ENGINES = 32;
export const GEMINI_ENGINE_ICON = 'gemini';

export class PluginEngineModel {
  id: string = 'default';
  label: string = '默认模型';
  efforts: string[] = [];
  speeds: string[] = [];
}

export class HostModelRouting {
  protocols: string[] = [];
  providers: string[] = [];
}

export class PluginEngine {
  boundByok: boolean = false;
  pluginOwnLogin: boolean = false;
  hostModelRouting?: HostModelRouting;
  hostModelRoutingDeclared: boolean = false;
  hasAccounts: boolean = false;
  standaloneProvider: boolean = false;
  hidden: boolean = false;
  defaultModelAllowed: boolean = true;
  hostAccount: string = '';
  providerId: string = '';
  deviceId: string = '';
  deviceName: string = '';
  remoteEnabled: boolean = false;
  name: string = '';
  iconDataUrl: string = '';
  harnessBrand: string = '';
  availability: string = 'unknown';
  availabilityMessage: string = '';
  models: PluginEngineModel[] = [];
  permissionModes: string[] = [];
  defaultPermissionMode: string = '';
  reportsUsage: boolean = false;
}

export function pluginEngineKey(providerId: string): string {
  if (!providerId.startsWith(PREFIX)) return '';
  const raw = providerId.slice(PREFIX.length);
  const at = raw.indexOf('@');
  const key = at < 0 ? raw : raw.slice(0, at);
  if (at >= 0 && (!/^[^\s\u0000-\u001f\u007f@]{1,128}$/.test(raw.slice(at + 1))
    || key.slice(key.lastIndexOf(':') + 1).includes('~'))) return '';
  const separator = key.lastIndexOf(':');
  return separator > 0 && separator < key.length - 1 ? key : '';
}

export function isPluginEngineSession(agentKind: string, providerId: string): boolean {
  if (agentKind === 'codex' || agentKind === 'cc' || agentKind === 'claude-code' || agentKind === 'pi') return false;
  return agentKind === 'acp' || pluginEngineKey(providerId).length > 0;
}

export function findPluginEngine(engines: PluginEngine[], providerId: string, remote: boolean = false): PluginEngine | undefined {
  if (remote && providerId.includes('@')) return undefined;
  const exact = engines.find((engine: PluginEngine): boolean => engine.providerId === providerId);
  if (exact || providerId.includes('@byok-') || !providerId.includes('@')) return exact;
  const base = engines.find((engine: PluginEngine): boolean => !engine.deviceId && engine.providerId === PREFIX + pluginEngineKey(providerId));
  if (!base?.hostModelRouting) return undefined;
  const routed = remotePluginRows([base], base.deviceId, base.deviceName)[0];
  routed.providerId = providerId;
  routed.models = [];
  return routed;
}

export function normalizePluginEngines(value: Object | undefined): PluginEngine[] {
  if (!Array.isArray(value)) return [];
  const engines: PluginEngine[] = [];
  let remainingIconChars = 512 * 1024;
  for (const entry of (value as Object[]).slice(0, 256)) {
    const raw = recordOrEmpty(entry);
    const providerId = readStr(raw, 'providerId');
    const name = readStr(raw, 'name').trim().slice(0, 64);
    if (readStr(raw, 'accountProviderOf') || providerId.includes('~')) continue;
    if (!pluginEngineKey(providerId) || !name || findPluginEngine(engines, providerId) !== undefined) continue;
    if (engines.length >= MAX_PLUGIN_ENGINES) break;
    const engine = new PluginEngine();
    engine.providerId = providerId;
    engine.name = name;
    engine.hidden = raw['hidden'] === true;
    engine.defaultModelAllowed = raw['defaultModelAllowed'] !== false;
    engine.hostModelRoutingDeclared = raw['hostModelRoutingDeclared'] === true;
    engine.hasAccounts = !!raw['accounts'] && typeof raw['accounts'] === 'object';
    const disabled = raw['disabledModels'];
    engine.standaloneProvider = raw['standaloneProvider'] === true || (Array.isArray(disabled) && disabled.length > 0);
    const routing = readObj(raw, 'hostModelRouting');
    const protocols = routing['protocols'];
    const providers = routing['providers'];
    if (Array.isArray(protocols)) {
      const host = new HostModelRouting();
      host.protocols = ['openai-responses', 'openai-chat', 'anthropic-messages', 'google-generative-ai']
        .filter((api: string): boolean => protocols.includes(api));
      if (Array.isArray(providers)) {
        for (const slug of providers as Object[]) {
          if (typeof slug === 'string' && /^[a-z0-9][a-z0-9-]{0,31}$/.test(slug)) host.providers.push(slug);
        }
      }
      if (host.protocols.length) engine.hostModelRouting = host;
    }
    const remoteUse = readObj(raw, 'remoteUse');
    engine.remoteEnabled = remoteUse['supported'] === true && remoteUse['enabled'] === true;
    const state = readStr(readObj(raw, 'availability'), 'state');
    if (state === 'available' || state === 'unavailable') engine.availability = state;
    engine.availabilityMessage = readStr(readObj(raw, 'availability'), 'message').trim().slice(0, 200);
    const modes = raw['permissionModes'];
    if (Array.isArray(modes)) {
      for (const value of (modes as Object[]).slice(0, 32)) {
        const id = typeof value === 'string' ? value : readStr(recordOrEmpty(value), 'id');
        if (id && id.length <= 64 && !engine.permissionModes.includes(id)) engine.permissionModes.push(id);
      }
    }
    engine.defaultPermissionMode = readStr(raw, 'defaultPermissionMode');
    const models = raw['models'];
    if (Array.isArray(models)) {
      const ids = new Set<string>();
      for (const entry of (models as Object[]).slice(0, 200)) {
        const row = recordOrEmpty(entry);
        const id = readStr(row, 'id');
        if (!id.trim() || id.length > 256 || ids.has(id)) continue;
        ids.add(id);
        const model = new PluginEngineModel();
        model.id = id;
        model.label = (readStr(row, 'displayName').trim() || readStr(row, 'label').trim() || id).slice(0, 200);
        model.speeds = normalizeModelSpeeds(row['speeds']) ?? [];
        const efforts = row['efforts'];
        if (Array.isArray(efforts)) {
          model.efforts = ['minimal', 'low', 'medium', 'high', 'xhigh', 'max']
            .filter((level: string): boolean => (efforts as Object[]).includes(level));
        }
        engine.models.push(model);
      }
    }
    engine.reportsUsage = raw['reportsUsage'] === true;
    engine.harnessBrand = readStr(raw, 'harnessBrand');
    const icon = readStr(raw, 'iconDataUrl');
    if (engine.harnessBrand === 'antigravity') {
      engine.iconDataUrl = GEMINI_ENGINE_ICON;
    } else if (icon.startsWith('data:image/') && icon.length <= 64 * 1024 && icon.length <= remainingIconChars) {
      engine.iconDataUrl = icon;
      remainingIconChars -= icon.length;
    }
    engines.push(engine);
  }
  return engines;
}

export function boundByokEngines(payload: Object | undefined): PluginEngine[] {
  const catalog = readObj(recordOrEmpty(payload), 'mobileBoundByok');
  const routes = catalog['routes'];
  if (catalog['version'] !== 1 || !Array.isArray(routes)) return [];
  const grouped = new Map<string, PluginEngine>();
  for (const route of routes as Object[]) {
    const row = recordOrEmpty(route);
    const provider = readStr(row, 'providerId');
    const id = readStr(row, 'routeProviderId');
    const modelId = readStr(row, 'modelId');
    if (!provider.startsWith('byok-') || !id.endsWith('@' + provider) || modelId === 'default') continue;
    const model: Record<string, Object> = { 'id': modelId, 'displayName': row['modelName'], 'efforts': row['efforts'], 'speeds': row['speeds'] };
    const raw: Record<string, Object> = { 'providerId': id, 'name': row['engineName'], 'models': [model],
      'permissionModes': row['permissionModes'], 'defaultPermissionMode': row['defaultPermissionMode'] };
    const engine = normalizePluginEngines([raw])[0];
    if (!engine?.models.length) continue;
    const current = grouped.get(id);
    if (current) {
      if (!acceptsPluginModel(current, modelId)) current.models.push(engine.models[0]);
    } else {
      engine.availability = 'available';
      engine.defaultModelAllowed = false;
      engine.boundByok = true;
      engine.pluginOwnLogin = row['pluginOwnLogin'] === true;
      grouped.set(id, engine);
    }
  }
  return Array.from(grouped.values());
}

export class PluginUsageWindow {
  label: string = '';
  remainingPercent: number = 0;
  resetsAt: number = 0;
  models: string[] | undefined = undefined;
}

export class PluginUsageBalance {
  currency: string = '';
  amount: string = '';
}

export class PluginUsage {
  updatedAt: number = 0;
  windows: PluginUsageWindow[] = [];
  balances: PluginUsageBalance[] = [];
}

function validTimestamp(value: number): boolean {
  return Number.isSafeInteger(value) && value > 0 && value <= 8.64e15;
}

/** Only show measured quota. Missing/invalid replies never become a fabricated zero. */
export function normalizePluginUsage(value: Object | undefined): PluginUsage | null {
  const raw = recordOrEmpty(value);
  const usage = new PluginUsage();
  usage.updatedAt = readNum(raw, 'updatedAt', 0);
  if (!validTimestamp(usage.updatedAt)) return null;
  const windows = raw['windows'];
  const balances = raw['balances'];
  if (windows !== undefined) {
    if (!Array.isArray(windows) || windows.length > 24) return null;
    for (const item of windows as Object[]) {
      const row = recordOrEmpty(item);
      const window = new PluginUsageWindow();
      window.label = readStr(row, 'label');
      window.remainingPercent = readNum(row, 'remainingPercent', NaN);
      const resetsAt = readNum(row, 'resetsAt', NaN);
      if (!window.label.trim() || window.label.length > 120 || !Number.isFinite(window.remainingPercent)
        || window.remainingPercent < 0 || window.remainingPercent > 100
        || (row['resetsAt'] !== undefined && !validTimestamp(resetsAt))) return null;
      window.resetsAt = Number.isFinite(resetsAt) ? resetsAt : 0;
      if (Array.isArray(row['models'])) {
        window.models = (row['models'] as Object[]).filter((model: Object): boolean => typeof model === 'string')
          .map((model: Object): string => String(model));
      }
      usage.windows.push(window);
    }
  }
  if (balances !== undefined) {
    if (!Array.isArray(balances) || balances.length > 8) return null;
    for (const item of balances as Object[]) {
      const row = recordOrEmpty(item);
      const balance = new PluginUsageBalance();
      balance.currency = readStr(row, 'currency');
      balance.amount = readStr(row, 'amount');
      if (!/^[A-Z]{3}$/.test(balance.currency) || !/^-?\d{1,15}(?:\.\d{1,12})?$/.test(balance.amount)) return null;
      usage.balances.push(balance);
    }
  }
  return usage.windows.length || usage.balances.length ? usage : null;
}

export function pureHostEngine(engine: PluginEngine): boolean {
  return !engine.hasAccounts && !engine.standaloneProvider && !engine.models.length
    && (engine.hostModelRoutingDeclared || engine.hostModelRouting !== undefined);
}

export function acceptsPluginModel(engine: PluginEngine, model: string): boolean {
  if (engine.boundByok) return engine.models.some((row: PluginEngineModel): boolean => row.id === model);
  if (engine.providerId.includes('@')) return !!engine.hostModelRouting && !!model && model !== 'default';
  return !pureHostEngine(engine) && ((model === 'default' && engine.defaultModelAllowed) || engine.models.some((row: PluginEngineModel): boolean => row.id === model));
}

export function pluginPickerModels(engine: PluginEngine, activeModel: string): PluginEngineModel[] {
  if (engine.providerId.includes('@') && !engine.models.length && acceptsPluginModel(engine, activeModel)) {
    const model = new PluginEngineModel();
    model.id = activeModel;
    model.label = activeModel;
    return [model];
  }
  if (pureHostEngine(engine)) return [];
  if (!engine.defaultModelAllowed) return engine.models;
  if (engine.models.length === 0) return [new PluginEngineModel()];
  if (activeModel === 'default' && !engine.models.some((model: PluginEngineModel): boolean => model.id === 'default')) {
    return [new PluginEngineModel()].concat(engine.models);
  }
  return engine.models;
}

export function pluginChoiceKey(engine: PluginEngine): string {
  return engine.deviceId + '\n' + engine.providerId;
}

export function remotePluginRows(remote: PluginEngine[], device: string, name: string): PluginEngine[] {
  return remote.map((engine: PluginEngine): PluginEngine => {
      const row = new PluginEngine();
      row.providerId = engine.providerId;
      row.name = engine.name;
      row.hostModelRouting = engine.hostModelRouting;
      row.hostModelRoutingDeclared = engine.hostModelRoutingDeclared;
      row.hasAccounts = engine.hasAccounts;
      row.standaloneProvider = engine.standaloneProvider;
      row.hidden = engine.hidden;
      row.defaultModelAllowed = engine.defaultModelAllowed;
      row.iconDataUrl = engine.iconDataUrl;
      row.harnessBrand = engine.harnessBrand;
      row.availability = engine.availability;
      row.models = engine.models;
      row.permissionModes = engine.permissionModes;
      row.defaultPermissionMode = engine.defaultPermissionMode;
      row.remoteEnabled = engine.remoteEnabled;
      row.reportsUsage = engine.reportsUsage;
      row.availabilityMessage = engine.availabilityMessage;
      row.deviceId = device;
      row.deviceName = name;
      return row;
    });
}

/** Build plugin creation options without inheriting a previous built-in route's device. */
export function pluginCreateOptions(previous: Record<string, Object>, engine: PluginEngine, model: string,
  executionDevice: string, fast: boolean | string = false): Record<string, Object> {
  const options: Record<string, Object> = {};
  for (const key of Object.keys(previous)) {
    if (key !== 'agentDeviceId') options[key] = previous[key];
  }
  options['agentKind'] = 'acp';
  options['providerId'] = engine.providerId;
  options['model'] = model;
  options['fastMode'] = convergeFastMode(engine.models.find((row: PluginEngineModel) => row.id === model)?.speeds ?? [], fast);
  options['effort'] = '';
  if (executionDevice) options['agentDeviceId'] = executionDevice;
  return options;
}

export function searchedPluginModels(engine: PluginEngine, active: string, search: string): PluginEngineModel[] {
  const query = search.trim().toLowerCase();
  const models = pluginPickerModels(engine, active);
  if (!query || [engine.name, engine.providerId, engine.deviceName].some((name: string) => name.toLowerCase().includes(query))) return models;
  return models.filter((model: PluginEngineModel): boolean => model.id.toLowerCase().includes(query) || model.label.toLowerCase().includes(query));
}
