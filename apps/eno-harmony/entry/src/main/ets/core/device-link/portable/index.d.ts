export interface InvokeSignal {
  aborted: boolean;
  reason?: Error;
  addEventListener(name: string, callback: () => void): void;
  removeEventListener(name: string, callback: () => void): void;
}

export interface WireCallbacks {
  open(): void;
  message(data: string, binary: boolean): void;
  close(code: number): void;
  error(status: number): void;
}
export interface WireSocket {
  send(data: string, binary: boolean): void;
  close(): void;
}
import { NativeLan } from './discovery';
export interface BinaryResponse {
  status: number;
  headers: Record<string, string>;
  body: ArrayBuffer;
}
export interface PortableHost {
  createLan?: () => NativeLan;
  parseUrl(value: string): string;
  check(): void;
  attachmentRoute(path: string, code: string): void;
  command(input: string): string;
  destroy(): void;
  sha256(bytes: Uint8Array): string;
  mediaBase64(bytes: Uint8Array): Promise<string>;
  binaryRequest(url: string, method: string, headers: string, body: string | Uint8Array): Promise<BinaryResponse>;
  request(url: string, method: string, headers: string, body: string): Promise<string>;
  localAddresses(): Promise<string>;
  resolveRelayAddresses(address: string): Promise<string[]>;
  socket(url: string, headers: string, callbacks: WireCallbacks): WireSocket;
  message(text: string): void;
  close(code: number): void;
  error(): void;
  identityRefused?(reason: string): void;
  relayConnected?(): void;
  reachabilityChanged?(): void;
}
export interface PeerSnapshot {
  path: 'direct' | 'relay';
  rttMs: number | null;
}
export interface Connection {
  isSlow(deviceId: string): boolean;
  peerSnapshot(deviceId: string): PeerSnapshot | null;
  send(text: string, beforeSend?: () => void): void;
  watchRead(deviceId: string, channel: string): (() => void) | undefined;
  direct(device: string, bytes: Uint8Array, name: string, mime: string, sha: string,
    invoke: (device: string, request: Record<string, Object>, guard: () => void) => Promise<Object | undefined>,
    current: () => void, progress: (loaded: number, total: number) => void): Promise<string>;
  networkChanged(routeChanged: boolean): void;
  close(): void;
  directory(): Promise<string>;
  upload(deviceId: string, bytes: Uint8Array, contentType: string, sha: string, current: () => void,
    progress: (loaded: number, total: number) => void): Promise<string>;
  download(key: string): Promise<string>;
  deleteMedia(key: string): Promise<void>;
  request(method: string, resource: string, body: string): Promise<string>;
}
export const connect: (config: string, host: PortableHost) => Promise<Connection>;
export function accountOffers(value: string): string;
export function accountBoard(value: string, now: number): string;
export function editAccountBoard(value: string, now: number, deviceId: string, requestId: string, request: string): string;
export function installUrlParser(parse: (value: string) => string, query: (value: string) => string): void;
export interface PreparedInvokeTransfer {
  transfer: Record<string, Object>;
  decode(result: Object): Promise<Object>;
  retryWithoutBase(): boolean;
}
export interface InvokeTransfers {
  clear(): void;
  prepare(peer: string, channel: string, args: Object[], withoutBase: boolean): PreparedInvokeTransfer | undefined;
}
export function createInvokeTransfers(gunzip: (base64: string, maxChars: number) => Promise<string>): InvokeTransfers;

export function listingFlightKey(channel: string, args: Object[]): string;
export function isControllerCoalescibleListingChannel(channel: string): boolean;
export function resolveInvokePriority(channel: string, background: boolean | undefined, args: Object[]): string;
export function isViewPackageBlockRequest(channel: string, args: Object[]): boolean;

export function providerGroupCoolingModel(value: string | undefined): string | undefined;
export const PROVIDER_SHARE_LINK_TTL_MS: number;
export function providerShareDeepLink(input: string): string | null;
