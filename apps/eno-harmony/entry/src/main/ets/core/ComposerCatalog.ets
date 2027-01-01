/**
 * Composer 运行时能力目录：权限模式 / 推理强度 / 模型选项的模型与解析。
 *
 * 任务详情页与新建任务页共用同一份 capabilities / provider:list 数据口径，
 * 解析规则集中在这里，避免两页各自维护一份漂移的拷贝。
 */

import { readBool, readNum, readObj, readStr, recordOrEmpty } from './tasks/TaskModels';

const DISPLAY_EFFORT_ORDER: string[] = ['minimal', 'low', 'medium', 'high', 'xhigh', 'max', 'ultra', 'persistent'];

export function orderEffortsForDisplay(efforts: string[]): string[] {
  if (efforts.some((effort: string): boolean => !DISPLAY_EFFORT_ORDER.includes(effort))) return efforts;
  return efforts.slice().sort((a: string, b: string): number =>
    DISPLAY_EFFORT_ORDER.indexOf(a) - DISPLAY_EFFORT_ORDER.indexOf(b));
}

export class ComposerChoiceOption {
  id: string = '';
  label: string = '';
  description: string = '';
}

export class ComposerModelOption {
  pluginSpeeds: string[] = [];
  pluginFast: boolean | string = false;
  hostProxyAllowed: boolean = false;
  xaiNative: boolean = false;
  wireModelId: string = '';
  id: string = '';
  pickerHarness: string = '';
  piContextUnverified: boolean = false;
  contextVerified: boolean = false;
  fallbackOnlyDefaultProvider: boolean = false;
  pickerConfigurationId: string = '';
  pickerEffort: string = '';
  pickerFast: boolean = false;
  pickerRecommendedHarness: string = '';
  pickerNativeApi: string = '';
  pickerOutboundApi: string = '';
  pickerModelFamily: string = '';
  label: string = '';
  description: string = '';
  efforts: string[] = [];
  defaultEffort: string = '';
  supportsFastMode: boolean = false;
  /** Codex 模型明确声明的超快档能力（#6559）；旧 Host 缺省 false。 */
  supportsUltrafastMode: boolean = false;
  effortDisplayNames: Record<string, string> = {};
  /** provider-aware 目录行；空值表示旧 capabilities 扁平回退。 */
  providerId: string = '';
  providerName: string = '';
  pickerProviderTitle: string = '';
  pickerProviderAccount: string = '';
  providerLogoKind: string = '';
  modelIcon: string = '';
  subscription: boolean = false;
  /** Server entitlement state. Paid models stay visible for discovery but are not routable. */
  availability: string = 'available';
  contextWindow: number = 0;
  suspended: boolean = false;
  selectedRoute: boolean = false;
  openAiSubscription: boolean = false;
  subscriptionPool: string = '';
  /**
   * 该模型被远端标记为哪些 agent 的新任务默认种子（model-access v3 `newSessionDefault`）。
   * 客户端不跨 agent 投影；缺省表示不作为默认。
   */
  newSessionDefaultAgents: string[] = [];
  /** 远端陈列顺序；缺省用一个大值排到已标记项之后，保留稳定回退。 */
  sortOrder: number = Number.MAX_SAFE_INTEGER;
  /** 远程 Agent：这一行来自哪台电脑的目录；空 = 被控电脑自己的目录。 */
  agentDeviceId: string = '';
  /** 远程目录所在电脑的展示名，分组标题用。 */
  agentDeviceName: string = '';
}

export class ComposerModelGroup {
  key: string = '';
  name: string = '';
  options: ComposerModelOption[] = [];
}

export class ProviderListOptions {
  capabilities: string[] = [];
}

export interface ModelSelectionHint {
  model: string;
  providerId: string;
}

export function modelNeedsReselection(
  visibility: Map<string, boolean> | null | undefined,
  agent: string,
  model: string,
  providerId: string | null | undefined,
): boolean {
  if (visibility === null || visibility === undefined || model.length === 0) return false;
  if (providerId) return visibility.get(agent + ':' + providerId + ':' + model) === false;
  let offerings = 0;
  for (const key of visibility.keys()) {
    if (!key.startsWith(agent + ':') || !key.endsWith(':' + model)) continue;
    offerings += 1;
    if (visibility.get(key) !== false) return false;
  }
  return offerings > 0;
}

export function permissionModeLabel(id: string, fallback: string): string {
  if (id === 'default') return '默认';
  if (id === 'ask') return '每次询问';
  if (id === 'acceptEdits') return '自动接受编辑';
  if (id === 'bypassPermissions') return '完全访问';
  if (id === 'auto') return '自动';
  return fallback.length > 0 ? fallback : id;
}

export function permissionModeDescription(id: string, fallback: string): string {
  if (id === 'default') return '使用当前 Agent 的默认权限策略。';
  if (id === 'ask') return '只读工具直接运行；写文件、执行命令和 MCP 工具每次询问。';
  if (id === 'acceptEdits') return '自动允许文件编辑；其它敏感操作仍会询问。';
  if (id === 'auto') return '工作区内写入和安全命令自动运行；高风险操作仍会询问。';
  if (id === 'bypassPermissions') return '所有工具无需询问即可运行。风险最高，仅用于可信任务。';
  return fallback;
}

/** 工具栏始终展示能力目录中的当前模式名称；旧主机缺目录时使用稳定中文回退。 */
export function selectedPermissionModeLabel(
  options: ComposerChoiceOption[],
  selectedId: string,
): string {
  for (let i = 0; i < options.length; i++) {
    if (options[i].id === selectedId) return options[i].label;
  }
  return permissionModeLabel(selectedId, '权限模式');
}

export function effortLevelLabel(id: string, fallback: string): string {
  if (id === 'minimal') return '最小';
  if (id === 'low') return '低';
  if (id === 'medium') return '中';
  if (id === 'high') return '高';
  if (id === 'xhigh') return '超高';
  if (id === 'max') return '最高';
  if (id === 'ultra') return '极致';
  return fallback.length > 0 ? fallback : id;
}

export function composerModelKey(option: ComposerModelOption): string {
  const key = option.providerId.length > 0 ? `${option.providerId}::${option.id}` : option.id;
  // 两台电脑可以有同名供应商与模型，远程目录的行必须带上电脑才能区分。
  return option.agentDeviceId.length > 0 ? `device:${option.agentDeviceId}::${key}` : key;
}

/** 新建任务与任务详情按同一供应商口径组织模型目录。 */
export function groupComposerModelOptions(source: ComposerModelOption[]): ComposerModelGroup[] {
  const groups: ComposerModelGroup[] = [];
  for (let i = 0; i < source.length; i++) {
    const option = source[i];
    const providerId = option.providerId.trim();
    const providerName = option.providerName.trim();
    const providerKey = providerId.length > 0
      ? providerId : providerName.length > 0 ? providerName : 'default-provider';
    const key = option.agentDeviceId.length > 0 ? `device:${option.agentDeviceId}::${providerKey}` : providerKey;
    let group: ComposerModelGroup | undefined = undefined;
    for (let j = 0; j < groups.length; j++) {
      if (groups[j].key === key) {
        group = groups[j];
        break;
      }
    }
    if (group === undefined) {
      group = new ComposerModelGroup();
      group.key = key;
      group.name = providerName.length > 0
        ? providerName : providerId.length > 0 ? providerId : '默认供应商';
      // 远程目录每个供应商一段，标题写成「供应商 · 电脑名」（对齐 Mobile 远程 Agent 目录）。
      if (option.agentDeviceName.length > 0) group.name += ' · ' + option.agentDeviceName;
      groups.push(group);
    }
    group.options.push(option);
  }
  const names = new Map<string, number>();
  for (const group of groups) names.set(group.name, (names.get(group.name) ?? 0) + 1);
  for (const group of groups) if ((names.get(group.name) ?? 0) > 1) group.name += ' · ' + group.key;
  return groups;
}

/** 与 Mobile 新建页同口径：切换模型后保留仍受支持的档位，否则回落模型默认档。 */
export function reconcileModelEffort(option: ComposerModelOption, currentEffort: string): string {
  if (option.efforts.length === 0) return '';
  if (option.efforts.indexOf(currentEffort) >= 0) return currentEffort;
  if (option.defaultEffort.length > 0 && option.efforts.indexOf(option.defaultEffort) >= 0) {
    return option.defaultEffort;
  }
  return option.efforts[0];
}

export function stringArrayHas(value: Object | undefined, expected: string): boolean {
  if (!Array.isArray(value)) return false;
  const values = value as Object[];
  for (let i = 0; i < values.length; i++) {
    if (values[i] === expected) return true;
  }
  return false;
}

export function parseChoiceOptions(value: Object | undefined, permission: boolean): ComposerChoiceOption[] {
  const out: ComposerChoiceOption[] = [];
  if (!Array.isArray(value)) return out;
  const rows = value as Object[];
  let hasAsk = false;
  if (permission) {
    for (let i = 0; i < rows.length; i++) {
      const raw = rows[i];
      if (raw === 'ask') hasAsk = true;
      else if (raw !== null && typeof raw === 'object' && !Array.isArray(raw)
        && readStr(raw as Record<string, Object>, 'id') === 'ask') hasAsk = true;
    }
  }
  const seenIds = new Set<string>();
  for (let i = 0; i < rows.length; i++) {
    const raw = rows[i];
    let id = '';
    let displayName = '';
    let description = '';
    if (typeof raw === 'string') {
      id = raw as string;
    } else if (raw !== null && typeof raw === 'object' && !Array.isArray(raw)) {
      const record = raw as Record<string, Object>;
      id = readStr(record, 'id');
      displayName = readStr(record, 'displayName') || readStr(record, 'name');
      description = readStr(record, 'description');
    }
    if (id.length === 0 || (permission && (id === 'plan' || (id === 'default' && hasAsk)))) continue;
    if (seenIds.has(id)) continue;
    seenIds.add(id);
    const option = new ComposerChoiceOption();
    option.id = id;
    option.label = permission
      ? permissionModeLabel(id, displayName)
      : effortLevelLabel(id, displayName);
    option.description = permission
      ? permissionModeDescription(id, description)
      : description;
    out.push(option);
  }
  return out;
}

export function parseModelOptions(value: Object | undefined): ComposerModelOption[] {
  const out: ComposerModelOption[] = [];
  if (!Array.isArray(value)) return out;
  const rows = value as Object[];
  for (let i = 0; i < rows.length; i++) {
    const raw = rows[i];
    const option = new ComposerModelOption();
    if (typeof raw === 'string') {
      option.id = raw as string;
      option.label = option.id;
    } else if (raw !== null && typeof raw === 'object' && !Array.isArray(raw)) {
      const record = raw as Record<string, Object>;
      option.id = readStr(record, 'id');
      option.label = readStr(record, 'displayName') || readStr(record, 'name') || option.id;
      option.description = readStr(record, 'description');
      option.defaultEffort = readStr(record, 'defaultEffort');
      option.supportsFastMode = readBool(record, 'supportsFastMode', false);
      option.supportsUltrafastMode = readBool(record, 'supportsUltrafastMode', false);
      option.availability = readAvailability(record);
      option.contextWindow = readNum(record, 'contextWindow', 0);
      readNewSessionDefaults(record, option);
      readEffortDisplayNames(record, option);
      const rawEfforts = record['efforts'];
      if (Array.isArray(rawEfforts)) {
        const effortValues = rawEfforts as Object[];
        for (let j = 0; j < effortValues.length; j++) {
          if (typeof effortValues[j] === 'string') option.efforts.push(effortValues[j] as string);
        }
      }
    }
    if (option.id.length > 0) out.push(option);
  }
  return out;
}

/**
 * 读取远端默认标记与陈列顺序。
 *
 * 语义对齐 packages/model-providers/src/types.ts 的 `newSessionDefault`：v3 显式标记
 * 'claude-code' / 'codex' / 'pi'，客户端不跨 agent 投影，非法值整项忽略而不整表失败。
 */
function readNewSessionDefaults(record: Record<string, Object>, option: ComposerModelOption): void {
  const order = record['sortOrder'];
  if (typeof order === 'number' && Number.isFinite(order)) option.sortOrder = order as number;
  // 显式停用的模型不参与默认种子（对齐 desktop 的 defaultEnabled !== false 过滤）。
  if (!readBool(record, 'defaultEnabled', true)) return;
  const raw = record['newSessionDefault'];
  if (!Array.isArray(raw)) return;
  const rows = raw as Object[];
  for (let i = 0; i < rows.length; i++) {
    if (typeof rows[i] === 'string') {
      const agent = (rows[i] as string).trim();
      if (agent.length > 0) option.newSessionDefaultAgents.push(agent);
    }
  }
}

/**
 * 远端标记的新任务默认模型。
 *
 * 语义对齐 apps/desktop/src/renderer/features/cc-agent/deviceLinkDraftDefaults.ts：
 * 只取被**当前 agent** 标记的候选，按 `sortOrder` 再按目录顺序取第一个；
 * 保留候选原始 provider 身份，不按显示名跨 provider 合并。无标记时返回 null，
 * 由调用方回退到当前稳定默认值——用户手动选择始终优先，目录刷新不得改回默认。
 */
export function resolveNewSessionDefaultModel(
  options: ComposerModelOption[],
  agent: string,
): ComposerModelOption | null {
  if (agent.length === 0) return null;
  let best: ComposerModelOption | null = null;
  let bestOrder = 0;
  for (let i = 0; i < options.length; i++) {
    const option = options[i];
    if (option.availability === 'requires_payment') continue;
    if (!stringArrayHasAgent(option.newSessionDefaultAgents, agent)) continue;
    if (best === null || option.sortOrder < bestOrder) {
      best = option;
      bestOrder = option.sortOrder;
    }
  }
  return best;
}

function stringArrayHasAgent(values: string[], agent: string): boolean {
  for (let i = 0; i < values.length; i++) {
    if (values[i] === agent) return true;
  }
  return false;
}

function readEffortDisplayNames(record: Record<string, Object>, option: ComposerModelOption): void {  const displayNames = readObj(record, 'effortDisplayNames');
  const keys = Object.keys(displayNames);
  for (let i = 0; i < keys.length; i++) {
    const label = readStr(displayNames, keys[i]);
    if (label.length > 0) option.effortDisplayNames[keys[i]] = label;
  }
}

/**
 * 解析被控端 maker:provider:list 的 per-provider 模型目录。
 * capabilities.availableModels 是跨 provider 去重后的旧平面列表，只能作为旧主机回退；
 * 只要 provider:list 有 connected 来源，就必须以这里的用户配置为准，保留同名模型的
 * 不同 provider 行、订阅标记、模型图标和 per-provider Fast/effort 能力。
 *
 * 同名模型必须保留 providerId，否则新任务可能被路由到错误的凭证来源。
 */
export function parseProviderModelOptions(
  value: Object | undefined,
  agent: string,
  visibilityOverrides: Map<string, boolean>,
  selectionHint: ModelSelectionHint | undefined,
  existingSessionRoute: boolean = false,
): ComposerModelOption[] {
  if (value === undefined || value === null || typeof value !== 'object' || Array.isArray(value)) {
    return [];
  }
  const root = value as Record<string, Object>;
  const rawProvidersValue = root['providers'];
  if (!Array.isArray(rawProvidersValue)) return [];
  const rawProviders = rawProvidersValue as Object[];
  const out: ComposerModelOption[] = [];
  const candidates: string[] = [];
  if (selectionHint !== undefined) {
    for (const raw of rawProviders) {
      const provider = recordOrEmpty(raw);
      if (!readBool(provider, 'connected', false) || !stringArrayHas(provider['agents'], agent)
        || (!existingSessionRoute && readBool(provider, 'suspended', false))) continue;
      const models = readObj(provider, 'models')[agent];
      if (!Array.isArray(models)) continue;
      for (const rawModel of models as Object[]) {
        const model = recordOrEmpty(rawModel);
        if (readStr(model, 'id') === selectionHint.model
          && (existingSessionRoute || (!readBool(model, 'disabled', false)
            && readStr(model, 'status') !== 'retired'
            && readAvailability(model) !== 'requires_payment'))) candidates.push(readStr(provider, 'id'));
      }
    }
  }
  const explicit = selectionHint?.providerId ?? '';
  const activeSource = explicit ? (candidates.indexOf(explicit) >= 0 ? explicit : '')
    : agent === 'codex' && candidates.indexOf('openai') >= 0 ? 'openai'
      : candidates.indexOf('xd') >= 0 ? 'xd' : candidates[0] ?? '';
  const hasVisibility = root['modelVisibilityOverrides'] !== undefined && root['modelVisibilityOverrides'] !== null;
  for (let i = 0; i < rawProviders.length; i++) {
    const rawProvider: Object = rawProviders[i];
    if (rawProvider === null || typeof rawProvider !== 'object' || Array.isArray(rawProvider)) continue;
    const provider = rawProvider as Record<string, Object>;
    if (!readBool(provider, 'connected', false)) continue;
    const suspended = readBool(provider, 'suspended', false);
    const providerId = readStr(provider, 'id');
    if (providerId.length === 0 || !stringArrayHas(provider['agents'], agent)) continue;
    const modelsByAgent = readObj(provider, 'models');
    const rawModelsValue = modelsByAgent[agent];
    if (!Array.isArray(rawModelsValue)) continue;
    const access = readObj(provider, 'access');
    const subscription = readStr(access, 'kind') === 'subscription';
    const identity = readStr(readObj(provider, 'subscriptionAccount'), 'identity')
      || readStr(readObj(provider, 'openAiAccount'), 'identity');
    const providerTitle = readStr(provider, 'name') || providerId;
    const providerName = providerTitle + (identity ? ' · ' + identity : '');
    const providerLogoKind = readStr(provider, 'logoKind');
    const rawModels = rawModelsValue as Object[];
    for (let j = 0; j < rawModels.length; j++) {
      const rawModel = rawModels[j];
      if (rawModel === null || typeof rawModel !== 'object' || Array.isArray(rawModel)) continue;
      const model = rawModel as Record<string, Object>;
      const id = readStr(model, 'id');
      if (id.length === 0) continue;
      const visibilityKey = `${agent}:${providerId}:${id}`;
      const visibility = visibilityOverrides.get(visibilityKey);
      const isSelected = selectionHint !== undefined
        && selectionHint.model === id && activeSource === providerId;
      if ((suspended || readBool(model, 'disabled', false) || readStr(model, 'status') === 'retired')
        && !(existingSessionRoute && isSelected)) continue;
      if (visibility === false && !isSelected) continue;
      if (hasVisibility && visibility === undefined && !readBool(model, 'defaultEnabled', true) && !isSelected) continue;
      const option = new ComposerModelOption();
      option.id = id;
      option.label = readStr(model, 'name') || readStr(model, 'displayName') || id;
      option.description = readStr(model, 'description');
      option.defaultEffort = readStr(model, 'defaultEffort');
      option.supportsFastMode = readBool(model, 'supportsFastMode', false);
      option.supportsUltrafastMode = readBool(model, 'supportsUltrafastMode', false);
      readNewSessionDefaults(model, option);
      readEffortDisplayNames(model, option);
      option.providerId = providerId;
      option.providerName = providerName;
      option.pickerProviderTitle = providerTitle;
      option.pickerProviderAccount = identity;
      option.pickerRecommendedHarness = readStr(model, 'recommendedAgent');
      option.pickerHarness = agent;
      option.pickerNativeApi = model['nativeApi'] === null ? 'none' : readStr(model, 'nativeApi');
      option.pickerOutboundApi = readStr(model, 'api') || (agent === 'pi' ? readStr(model, 'piApi') : '')
        || readStr(readObj(model, 'route'), 'wireProtocol')
        || readStr(readObj(readObj(provider, 'routing'), agent), 'wireProtocol');
      option.pickerModelFamily = readStr(model, 'group');
      option.providerLogoKind = providerLogoKind;
      option.modelIcon = readStr(model, 'icon');
      option.subscription = subscription;
      option.availability = readAvailability(model);
      option.contextWindow = readNum(model, 'contextWindow', 0);
      option.suspended = suspended || readBool(model, 'disabled', false) || readStr(model, 'status') === 'retired';
      option.selectedRoute = isSelected;
      const auth = readObj(provider, 'auth');
      option.xaiNative = readStr(auth, 'native') === 'xai';
      option.hostProxyAllowed = option.xaiNative || (provider['source'] === 'user' && !readStr(auth, 'native'));
      option.wireModelId = readStr(model, 'wireModelId') || id;
      option.fallbackOnlyDefaultProvider = providerId === 'xai' || readStr(auth, 'native') === 'xai';
      const override = readNum(model, 'contextWindowOverride', 0);
      option.contextVerified = model['contextWindowVerified'] === true || (Number.isFinite(override) && override > 0);
      option.piContextUnverified = agent === 'pi' && provider['source'] === 'user'
        && model['contextWindowVerified'] !== true && !(Number.isFinite(override) && override > 0);
      option.subscriptionPool = readStr(provider, 'subscriptionPool');
      option.openAiSubscription = readStr(auth, 'method') === 'oauth'
        && (providerId === 'openai' || readStr(auth, 'native') === 'codex');
      const rawEfforts = model['efforts'];
      if (Array.isArray(rawEfforts)) {
        const efforts = rawEfforts as Object[];
        for (let k = 0; k < efforts.length; k++) {
          if (typeof efforts[k] === 'string') option.efforts.push(efforts[k] as string);
        }
      }
      out.push(option);
    }
  }
  return out;
}

/** A valid empty catalog is authoritative; only unsupported hosts use the flat list. */
export function hasProviderCatalog(value: Object | undefined): boolean {
  if (value === undefined || value === null || typeof value !== 'object' || Array.isArray(value)) return false;
  return Array.isArray((value as Record<string, Object>)['providers']);
}

/** Same thresholds as Mobile modelWindowSwitchConfirmation; no guessed window values. */
export function modelWindowSwitchDecision(used: number, target: number, remoteHostId: string): string {
  if (!Number.isFinite(used) || !Number.isFinite(target) || used <= 0 || target <= 0) return 'allow';
  if (remoteHostId.length > 0 && used / target >= 0.9) return 'blocked';
  return used >= target ? 'confirm' : 'allow';
}

function readAvailability(record: Record<string, Object>): string {
  const value = readStr(record, 'availability');
  return value === 'requires_payment' ? 'requires_payment' : 'available';
}

/** 从 provider:list 结果提取 modelVisibilityOverrides；无则返回空表。 */
export function parseModelVisibilityOverrides(value: Object | undefined): Map<string, boolean> {
  const out = new Map<string, boolean>();
  if (value === undefined || value === null || typeof value !== 'object' || Array.isArray(value)) {
    return out;
  }
  const raw = (value as Record<string, Object>)['modelVisibilityOverrides'];
  if (raw === undefined || raw === null || typeof raw !== 'object' || Array.isArray(raw)) {
    return out;
  }
  const overrides = raw as Record<string, Object>;
  const keys = Object.keys(overrides);
  for (let i = 0; i < keys.length; i++) {
    if (typeof overrides[keys[i]] === 'boolean') out.set(keys[i], overrides[keys[i]] as boolean);
  }
  return out;
}

/** 模型/Agent 目录行首的提供方标识。 */
export function modelProviderKind(option: ComposerModelOption): string {
  const icon = option.modelIcon.toLowerCase();
  const logo = option.providerLogoKind.toLowerCase();
  const provider = option.providerId.toLowerCase();
  const id = option.id.toLowerCase();
  if (icon.includes('claude') || logo.includes('anthropic') || provider === 'anthropic') return 'claude';
  if (icon.includes('openai') || logo.includes('openai') || provider === 'openai') return 'openai';
  if (icon.includes('deepseek') || logo.includes('deepseek') || provider === 'deepseek'
    || id.includes('deepseek')) return 'deepseek';
  if (option.providerId.length === 0 && (id.includes('gpt') || id.includes('openai') || id.includes('codex'))) {
    return 'openai';
  }
  return 'other';
}

export function providerCatalogUnavailable(error: string): boolean {
  return /CHANNEL_NOT_ALLOWED|UNSUPPORTED_CAPABILITY|not registered|No handler/i.test(error);
}

/** Picker presentation only. Identity stays keyed by provider and execution device. */
export function pickerVisibleGroups(groups: ComposerModelGroup[], current: string, all: boolean,
  query: string): ComposerModelGroup[] {
  const text = query.trim().toLowerCase();
  const result: ComposerModelGroup[] = [];
  for (const group of groups) {
    if (!all && group.key !== current) continue;
    const matches = group.options.filter((option: ComposerModelOption): boolean => !text
      || group.name.toLowerCase().includes(text) || option.label.toLowerCase().includes(text)
      || option.id.toLowerCase().includes(text) || option.description.toLowerCase().includes(text));
    if (matches.length === 0) continue;
    const projected = new ComposerModelGroup();
    projected.key = group.key;
    projected.name = group.name;
    projected.options = matches;
    result.push(projected);
  }
  return result.sort((a: ComposerModelGroup, b: ComposerModelGroup): number => {
    const first = a.options[0].agentDeviceId;
    const second = b.options[0].agentDeviceId;
    if (!first || !second) return Number(!!first) - Number(!!second);
    return first.localeCompare(second);
  });
}

export function modelFavoriteSource(option: ComposerModelOption): string {
  if (!option.agentDeviceId) return option.providerId;
  return 'agent-device-favorite:' + JSON.stringify([option.agentDeviceId, option.providerId]);
}

export function modelFavoriteMutation(option: ComposerModelOption, harness: string, effort: string, fast: boolean,
  items: Object[]): Record<string, Object> {
  const agent = harness === 'claude-code' ? 'cc' : harness;
  const source = modelFavoriteSource(option);
  const prior = items.find((item: Object): boolean => {
    const row = recordOrEmpty(item);
    return readStr(row, 'uid').length > 0 && readStr(row, 'providerId') === source
      && readStr(row, 'modelId') === option.id && readStr(row, 'agent') === agent
      && readStr(row, 'effort') === effort && (row['fast'] === true) === fast;
  });
  const mutation: Record<string, Object> = {};
  if (prior !== undefined) {
    mutation['kind'] = 'remove';
    mutation['expected'] = prior;
    return mutation;
  }
  const item: Record<string, Object> = {};
  item['providerId'] = source;
  item['modelId'] = option.id;
  item['agent'] = agent;
  if (effort) item['effort'] = effort;
  if (fast) item['fast'] = true;
  mutation['kind'] = 'add';
  mutation['item'] = item;
  return mutation;
}

export function recommendedPickerEffort(option: ComposerModelOption): string {
  return option.efforts.includes(option.defaultEffort) ? option.defaultEffort : option.efforts[0] ?? '';
}

export function pickerConfiguredOption(option: ComposerModelOption, id: string, effort: string,
  fast: boolean): ComposerModelOption {
  const configured = new ComposerModelOption();
  configured.id = option.id;
  configured.pickerHarness = option.pickerHarness;
  configured.piContextUnverified = option.piContextUnverified;
  configured.contextVerified = option.contextVerified;
  configured.fallbackOnlyDefaultProvider = option.fallbackOnlyDefaultProvider;
  configured.pickerRecommendedHarness = option.pickerRecommendedHarness;
  configured.pickerNativeApi = option.pickerNativeApi;
  configured.pickerOutboundApi = option.pickerOutboundApi;
  configured.pickerModelFamily = option.pickerModelFamily;
  configured.label = option.label;
  configured.description = option.description;
  configured.efforts = option.efforts;
  configured.defaultEffort = option.defaultEffort;
  configured.supportsFastMode = option.supportsFastMode;
  configured.supportsUltrafastMode = option.supportsUltrafastMode;
  configured.effortDisplayNames = option.effortDisplayNames;
  configured.providerId = option.providerId;
  configured.providerName = option.providerName;
  configured.pickerProviderTitle = option.pickerProviderTitle;
  configured.pickerProviderAccount = option.pickerProviderAccount;
  configured.providerLogoKind = option.providerLogoKind;
  configured.modelIcon = option.modelIcon;
  configured.subscription = option.subscription;
  configured.availability = option.availability;
  configured.contextWindow = option.contextWindow;
  configured.suspended = option.suspended;
  configured.selectedRoute = option.selectedRoute;
  configured.openAiSubscription = option.openAiSubscription;
  configured.subscriptionPool = option.subscriptionPool;
  configured.newSessionDefaultAgents = option.newSessionDefaultAgents;
  configured.sortOrder = option.sortOrder;
  configured.agentDeviceId = option.agentDeviceId;
  configured.agentDeviceName = option.agentDeviceName;
  configured.pickerConfigurationId = id;
  configured.pickerEffort = option.efforts.includes(effort) ? effort : recommendedPickerEffort(option);
  configured.pickerFast = fast && option.supportsFastMode;
  return configured;
}

function pickerProtocol(api: string): string {
  if (api === 'openai-completions' || api === 'openai-chat') return 'openai-chat';
  if (api === 'anthropic-messages' || api === 'anthropic') return 'anthropic-messages';
  if (api === 'google-generative-ai' || api === 'google') return 'google-generative-ai';
  return api;
}

function pickerUsesNativePath(row: ComposerModelOption): boolean {
  const api = pickerProtocol(row.pickerOutboundApi);
  if (row.pickerHarness === 'pi' || !api) return !!api;
  return api === (row.pickerHarness === 'codex' ? 'openai-responses' : 'anthropic-messages');
}

/** Mobile resolves the recommended Harness first, then that Harness's default effort and Fast off. */
export function pickerRecommendedOption(option: ComposerModelOption, compatible: ComposerModelOption[],
  pinned: string = ''): ComposerModelOption {
  const candidates = [option].concat(compatible);
  const get = (harness: string): ComposerModelOption | undefined =>
    candidates.find((row: ComposerModelOption): boolean => row.pickerHarness === harness);
  const declared = candidates.map((row: ComposerModelOption): string => row.pickerRecommendedHarness)
    .find((value: string): boolean => !!value);
  const official = get(declared === 'cc' ? 'claude-code' : declared ?? '');
  let preferred = pinned ? get(pinned) : undefined;
  if (preferred === undefined && official !== undefined
    && (!official.pickerOutboundApi || pickerUsesNativePath(official))) preferred = official;
  const family = candidates.map((row: ComposerModelOption): string => row.pickerModelFamily)
    .find((value: string): boolean => !!value) ?? '';
  const id = option.id.toLowerCase().replace(/^.*[/:]/, '');
  if (preferred === undefined && (family === 'grok' || (!family && id.startsWith('grok')))) preferred = get('pi');
  const metadata = candidates.map((row: ComposerModelOption): string => pickerProtocol(row.pickerNativeApi))
    .filter((api: string): boolean => ['none', 'anthropic-messages', 'openai-responses',
      'openai-chat', 'google-generative-ai'].includes(api));
  const nativeApis = Array.from(new Set(metadata));
  const reference = nativeApis.length === 1 && nativeApis[0] !== 'none' ? nativeApis[0]
    : nativeApis.length === 0 && option.providerId === 'anthropic' && get('claude-code') ? 'anthropic-messages'
      : nativeApis.length === 0 && option.providerId === 'openai' && get('codex') ? 'openai-responses' : '';
  if (preferred === undefined && reference) {
    const direct = get(reference === 'anthropic-messages' ? 'claude-code'
      : reference === 'openai-responses' ? 'codex' : 'pi');
    const pi = get('pi');
    if (direct !== undefined && pickerUsesNativePath(direct)) preferred = direct;
    else if (pi !== undefined && pickerUsesNativePath(pi)) preferred = pi;
  }
  const pi = get('pi');
  if (preferred === undefined && pi?.pickerOutboundApi === 'google-generative-ai') preferred = pi;
  const nativeHarness = option.providerId === 'anthropic' || family === 'anthropic' || (!family && id.startsWith('claude'))
    ? 'claude-code'
    : option.providerId === 'openai' || family === 'gpt' || family === 'gpt-budget'
      || option.id.startsWith('codex/') || (!family && /^gpt[-_]/.test(id)) ? 'codex' : '';
  if (preferred === undefined && nativeHarness) preferred = get(nativeHarness);
  if (preferred === undefined && !reference && !nativeHarness) preferred = pi;
  return pickerConfiguredOption(preferred ?? get('claude-code') ?? get('codex') ?? pi ?? option, 'recommended', '', false);
}

export function pickerFavorites(rows: ComposerModelGroup[], items: Object[]): ComposerModelGroup[] {
  const favorites = new ComposerModelGroup();
  favorites.key = 'picker:favorites';
  favorites.name = '收藏';
  for (const item of items) {
    const row = recordOrEmpty(item);
    const uid = readStr(row, 'uid');
    if (!uid) continue;
    for (const group of rows) {
      const option = group.options.find((candidate: ComposerModelOption): boolean => {
        const harness = candidate.pickerHarness === 'claude-code' ? 'cc' : candidate.pickerHarness;
        return readStr(row, 'providerId') === modelFavoriteSource(candidate) && readStr(row, 'modelId') === candidate.id
          && readStr(row, 'agent') === harness;
      });
      if (option !== undefined) {
        favorites.options.push(pickerConfiguredOption(option, uid, readStr(row, 'effort'), row['fast'] === true));
        break;
      }
    }
  }
  return favorites.options.length > 0 ? [favorites].concat(rows) : rows;
}
