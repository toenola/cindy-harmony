import { InvokeSignal } from '../device-link/portable/index';
export interface PluginAsset {
  mime: string;
  body?: string;
  bytes?: ArrayBuffer;
  policy: string;
}
export interface CardLink {
  sessionId: string;
  deviceId?: string;
}
export function parseGhostCardSessionLink(url: string): CardLink | null;
export function pluginHistory(content: Object | undefined): Record<string, Object> | undefined;
export function extractPayloadToolCardIds(text: string): string[];
export function assertMobileViewPackage(value: Object): void;
export class PluginView {
  constructor(owner: string, device: string, session: string, client: string, key: string,
    invoke: (input: Object, timeout?: number, signal?: InvokeSignal) => Promise<Object | undefined>, inject: (script: string) => void,
    fail: (update: boolean) => void, resize: (height: number) => void, openLink: (url: string) => void);
  open(proxy: string, origin: string, theme: string, locale: string): Promise<void>;
  context(theme: string, locale: string): void;
  file(url: string): PluginAsset | undefined;
  receive(raw: string): void;
  close(): void;
}
export interface PluginAction {
  id: string;
  label: string;
  url?: string;
  disabled: boolean;
}
export interface PluginCardContent {
  text: string;
  items: PluginAction[];
}
export class PluginActions {
  constructor(session: string, call: string, invoke: (channel: string, input: Object) => Promise<Object | undefined>,
    notice: (text: string) => void);
  load(): Promise<PluginCardContent | undefined>;
  select(id: string): Promise<void>;
  close(): void;
}
export interface PackageContents {
  html: string;
  files: Map<string, Uint8Array>;
}
export function unpackMobileViewPackage(descriptor: Object, chunks: Uint8Array[]): Promise<PackageContents>;
