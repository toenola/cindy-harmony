import { sessionPluginWindows } from '../messages/portable/taskPresentation';
import { PluginUsageWindow } from './PluginEngines';

export function selectSessionAntigravityQuota(windows: PluginUsageWindow[], providerId: string,
  model: string, modelLabel: string): PluginUsageWindow[] {
  return sessionPluginWindows(windows, providerId, model, modelLabel) as PluginUsageWindow[];
}
