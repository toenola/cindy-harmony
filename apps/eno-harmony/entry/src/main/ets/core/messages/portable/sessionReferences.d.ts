export type SessionDeviceLookup = (sessionId: string) => string | undefined;
export type ReferenceInvoke = (device: string, channel: string, args: Object[]) => Promise<Object | undefined>;
export interface LinkOptions { deviceId: string }
export interface LinkTarget { sessionId: string; messageClientId: string | null; deviceId: string | null }
export function buildMobileSessionDeepLink(id: string, options: LinkOptions): string;
export function buildMobileSessionMessageDeepLink(id: string, clientId: string, options: LinkOptions): string;
export function parseSessionDeepLinkUrl(text: string): LinkTarget | null;
export function extractMobileSessionReferences(text: string, lookup: SessionDeviceLookup, previous?: Object, devices?: Object): Object[];
export function prepareMobileQueuedSessionReferences(item: Record<string, Object>, invoke: ReferenceInvoke, lookup: SessionDeviceLookup, target: string): Promise<Record<string, Object>>;
export function prepareMobileQueuedSessionReferencesForSteer(item: Record<string, Object>, invoke: ReferenceInvoke, lookup: SessionDeviceLookup, target: string): Promise<Record<string, Object>>;
