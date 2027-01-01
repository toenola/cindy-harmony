import type { DlClient } from '../device-link/DlClient';
import type { PluginEngineStore } from '../plugin-engines/PluginEngineStore';
import { DlInvokeOptions } from '../device-link/DlClient';
import { unwrapInvokeResult } from './TaskStore';
import { recordOrEmpty } from './TaskModels';
import { ComposerModelOption, ModelSelectionHint, ProviderListOptions, hasProviderCatalog,
  parseProviderModelOptions, parseModelVisibilityOverrides, providerCatalogUnavailable } from '../ComposerCatalog';
import { pluginCreateOptions } from '../plugin-engines/PluginEngines';
import { RemoteAgentCatalog, remoteAgentModelOptions } from './RemoteAgentCatalogs';
import { MODEL_SPEED_ULTRAFAST } from './ModelSpeed';
import { ModelRoute, ModelRoutingResult } from '../model-routing/ModelRoutingModels';
import { routedCreationRuntime, routedAcpEngine, routedAcpExecutionDevice } from '../model-routing/ModelRoutingCreation';
import type { NewSessionCreationParams } from './NewSessionCreationStore';
import { NewSessionModelUnavailable, isTransientNewSessionError } from './NewSessionCreationStore';
type NewAgentKind = 'claude-code' | 'codex' | 'pi';

/** All inputs are creation snapshots; leaving the editor does not invalidate the pipeline. */
export class NewSessionRuntimePreparation {
  remoteCatalogs: RemoteAgentCatalog[] = [];
  unavailableText: string = '';
  private client: DlClient;
  private pluginEngines: PluginEngineStore;
  constructor(client: DlClient, pluginEngines: PluginEngineStore) {
    this.client = client;
    this.pluginEngines = pluginEngines;
  }
  async validateOrdinary(params: NewSessionCreationParams, current: () => boolean,
    routing?: ModelRoutingResult, blockedSourceText: string = ''): Promise<void> {
    const request = new DlInvokeOptions(); request.channel = 'maker:provider:list';
    const options = new ProviderListOptions(); options.capabilities = ['provider-logo-kinds-v2']; request.args = [options];
    let raw: Object | undefined = undefined;
    try { raw = unwrapInvokeResult(await this.client.invoke(params.deviceId, request)); }
    catch (error) {
      if (providerCatalogUnavailable(String(error))) return;
      if (params.intent !== null && error instanceof Error && isTransientNewSessionError(error)) throw error;
      throw new Error(this.unavailableText);
    }
    if (!current()) return;
    if (!hasProviderCatalog(raw)) throw new Error(this.unavailableText);
    const kind = params.session.agentKind === 'cc' ? 'claude-code' : params.session.agentKind;
    // A remote execution source belongs to that computer's catalog, not the controlled host's local rows.
    if (params.session.agentDeviceId) return;
    const models = parseProviderModelOptions(raw, kind, parseModelVisibilityOverrides(raw), undefined);
    const eligible = models.filter((model: ComposerModelOption): boolean => model.id === params.session.model
      && (!params.session.providerId || model.providerId === params.session.providerId)
      && !model.suspended && model.availability !== 'requires_payment');
    if (!eligible.length) throw new NewSessionModelUnavailable(this.unavailableText);
    if (routing && !params.session.providerId) {
      const ids = eligible.map((model: ComposerModelOption): string => model.providerId);
      const source = kind === 'codex' && ids.includes('openai') ? 'openai' : ids.includes('xd') ? 'xd' : ids[0];
      if (routing.blocksFallback(params.session.agentKind, source, '')) throw new NewSessionModelUnavailable(blockedSourceText);
    }
  }
  async applyRoutingCreation(params: NewSessionCreationParams, route: ModelRoute, isCurrent: () => boolean): Promise<void> {
    if (route.agentKind === 'acp') {
      if (params.session.workspaceKind === 'project' && params.prepareWorktree !== undefined) throw new Error('MODEL_ROUTING_ENGINE_UNSUPPORTED');
      const executionDevice = routedAcpExecutionDevice(route.agentDeviceId, params.deviceId);
      const host = executionDevice || params.deviceId;
      const engines = await this.pluginEngines.load(host);
      if (!isCurrent()) throw new Error('MODEL_ROUTING_STALE');
      const engine = routedAcpEngine(route, engines, host !== params.deviceId);
      const data: Record<string, Object> = {};
      const runtime = routedCreationRuntime(route, data, undefined,
        params.legacyPlanRestore || params.session.permissionMode, params.session.planModeEnabled, engine);
      const permission = runtime.permissionMode;
      params.createOptions = pluginCreateOptions(params.createOptions, engine, route.model, executionDevice, runtime.fastMode);
      params.createOptions['permissionMode'] = permission;
      params.createOptions['planMode'] = false;
      params.planModeArm = false;
      params.legacyPlanRestore = '';
      params.session.agentKind = 'acp';
      params.session.model = route.model;
      params.session.providerId = route.providerId;
      params.session.agentDeviceId = executionDevice;
      params.session.permissionMode = permission;
      params.session.planModeEnabled = permission === 'plan';
      params.createOptions['effort'] = runtime.effort;
      params.session.effort = runtime.effort;
      params.session.fastMode = runtime.fastMode !== false;
      params.session.fastModeTier = runtime.fastMode === MODEL_SPEED_ULTRAFAST ? MODEL_SPEED_ULTRAFAST : '';
      return;
    }
    const kind: NewAgentKind = route.agentKind === 'codex' ? 'codex' : route.agentKind === 'pi' ? 'pi' : 'claude-code';
    const capabilitiesRequest = new DlInvokeOptions(); capabilitiesRequest.channel = 'maker:get-capabilities'; capabilitiesRequest.args = [kind];
    const rawCapabilities = unwrapInvokeResult(await this.client.invoke(params.deviceId, capabilitiesRequest));
    if (!isCurrent()) throw new Error('MODEL_ROUTING_STALE');
    const capabilities = recordOrEmpty(rawCapabilities);
    if (!Array.isArray(capabilities['permissionModes'])) throw new Error('MODEL_ROUTING_CAPABILITIES_UNAVAILABLE');
    let row: ComposerModelOption | undefined = undefined;
    if (!route.agentDeviceId) {
      const providerRequest = new DlInvokeOptions(); providerRequest.channel = 'maker:provider:list';
      const providerOptions = new ProviderListOptions(); providerOptions.capabilities = ['provider-logo-kinds-v2']; providerRequest.args = [providerOptions];
      try {
        const payload = unwrapInvokeResult(await this.client.invoke(params.deviceId, providerRequest));
        if (!isCurrent()) throw new Error('MODEL_ROUTING_STALE');
        if (!hasProviderCatalog(payload)) throw new Error('MODEL_ROUTING_CATALOG_INVALID');
        const rows = parseProviderModelOptions(payload, kind, parseModelVisibilityOverrides(payload), undefined);
        row = rows.find((option: ComposerModelOption): boolean => option.id === route.model && option.providerId === route.providerId);
        if (!row || row.suspended || row.availability === 'requires_payment') throw new Error('MODEL_ROUTING_SOURCE_UNAVAILABLE');
      } catch (error) {
        if (!providerCatalogUnavailable(String(error))) {
          if (error instanceof Error) throw error; throw new Error('MODEL_ROUTING_CATALOG_UNAVAILABLE');
        }
        // An older host may resolve routes but lack the provider catalogue. Trust its concrete
        // resolution, never a same-name provider from another computer or the old draft.
      }
    } else {
      const hint: ModelSelectionHint = { model: route.model, providerId: route.providerId };
      row = remoteAgentModelOptions(this.remoteCatalogs, kind, hint, route.agentDeviceId).find((option: ComposerModelOption): boolean =>
        option.agentDeviceId === route.agentDeviceId && option.providerId === route.providerId && option.id === route.model);
    }
    if (!isCurrent()) throw new Error('MODEL_ROUTING_STALE');
    const runtime = routedCreationRuntime(route, capabilities, row,
      params.legacyPlanRestore || params.session.permissionMode, params.session.planModeEnabled);
    const options: Record<string, Object> = {};
    for (const key of Object.keys(params.createOptions)) {
      if (key !== 'agentDeviceId' && key !== 'effort') options[key] = params.createOptions[key];
    }
    params.createOptions = options;
    params.createOptions['agentKind'] = kind; params.createOptions['model'] = route.model;
    params.createOptions['providerId'] = route.providerId;
    if (route.agentDeviceId) params.createOptions['agentDeviceId'] = route.agentDeviceId;
    if (runtime.effort) params.createOptions['effort'] = runtime.effort;
    params.createOptions['permissionMode'] = runtime.permissionMode; params.createOptions['planMode'] = runtime.planMode;
    params.createOptions['fastMode'] = runtime.fastMode;
    params.planModeArm = runtime.planModeArm; params.legacyPlanRestore = runtime.legacyPlanRestore;
    params.session.agentKind = kind === 'claude-code' ? 'cc' : kind;
    params.session.model = route.model; params.session.providerId = route.providerId; params.session.agentDeviceId = route.agentDeviceId;
    params.session.effort = runtime.effort; params.session.permissionMode = runtime.permissionMode;
    params.session.planModeEnabled = runtime.planModeEnabled;
    params.session.fastMode = runtime.fastMode === true || runtime.fastMode === MODEL_SPEED_ULTRAFAST;
    params.session.fastModeTier = runtime.fastMode === MODEL_SPEED_ULTRAFAST ? MODEL_SPEED_ULTRAFAST : '';
  }

}
