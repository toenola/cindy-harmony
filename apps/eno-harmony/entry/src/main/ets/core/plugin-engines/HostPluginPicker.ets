import { ComposerModelOption } from '../ComposerCatalog';
import { PluginEngine, PluginEngineModel, pluginEngineKey, pureHostEngine, remotePluginRows } from './PluginEngines';

export function pickerEngines(engines: PluginEngine[], options: ComposerModelOption[]): PluginEngine[] {
  const rows: PluginEngine[] = [];
  for (const engine of engines) {
    if (engine.hidden) continue;
    if (!pureHostEngine(engine) && (engine.defaultModelAllowed || engine.models.length)) rows.push(engine);
    const routing = engine.hostModelRouting;
    if (!routing || engine.deviceId || engine.availability === 'unavailable' || engine.providerId.includes('@')) continue;
    const choices = new Map<string, PluginEngine>();
    for (const option of options) {
      if (option.providerId.startsWith('byok-') || !option.hostProxyAllowed || option.agentDeviceId || option.suspended || option.availability === 'requires_payment') continue;
      if (routing.providers.length && !routing.providers.includes(option.providerId)
        && !(option.xaiNative && routing.providers.includes('xai'))) continue;
      const api = option.pickerOutboundApi;
      if (!routing.protocols.includes(api === 'openai-completions' ? 'openai-chat' : api)) continue;
      const provider = engine.providerId + '@' + option.providerId;
      const id = option.wireModelId || option.id;
      if (!pluginEngineKey(provider) || !id || id === 'default') continue;
      let choice = choices.get(provider);
      if (!choice) {
        choice = remotePluginRows([engine], '', '')[0];
        choice.providerId = provider;
        choice.defaultModelAllowed = false;
        choice.name = engine.name + ' · ' + option.providerName;
        choice.hostAccount = option.pickerProviderAccount;
        choice.models = [];
        choices.set(provider, choice);
        rows.push(choice);
      }
      if (choice.models.some((item: PluginEngineModel): boolean => item.id === id)) continue;
      const model = new PluginEngineModel();
      model.id = id;
      model.label = option.label;
      choice.models.push(model);
    }
  }
  return rows;
}
