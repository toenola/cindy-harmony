export type SettingsInvoke = (channel: string, args: Object[]) => Promise<Object | undefined>;
export interface PluginFeatures { accountReconnect?: string; tasks: boolean; settings: boolean }
export function pluginCapabilities(invoke: SettingsInvoke, id: string): Promise<PluginFeatures>;
export function preferences(invoke: SettingsInvoke, device: string, id: string, patch?: Record<string, Object>): Promise<Record<string, Object>>;
export interface SettingsAsset { mime: string; policy: string; body?: string; bytes?: ArrayBuffer }
export class SettingsHost {
  constructor(ports: Object);
  open(): Promise<string>;
  start(): Promise<void>;
  file(path: string): SettingsAsset | undefined;
  receive(raw: string): Promise<void>;
  close(): Promise<void>;
}
