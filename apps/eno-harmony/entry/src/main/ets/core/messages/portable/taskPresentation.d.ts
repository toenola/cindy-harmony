export function projectionContainsInput(projection: Record<string,Object>, clientId: string): boolean;
export interface ChatBackoffOptions { baseMs: number; maxMs: number; }
export interface ChatConnectionEnd { closeCode?: number; healthySince?: number; }
export interface ChatReconnectBackoff { nextDelay(end: ChatConnectionEnd): number; reset(): void; }
export function createChatReconnectBackoff(options: ChatBackoffOptions): ChatReconnectBackoff;
export function sharedPermissionRiskSummary(request: Record<string,Object>): string;
export interface PermissionEvidence {
  title: string;
  scope: string;
  code: string;
  details: string;
}
export function permissionEvidence(request: Record<string,Object>, always: boolean, label: (key:string)=>string): PermissionEvidence;
export function modelGroupText(message: string, label: (key:string)=>string): string;
export function contextOverflow(message: string, reason: string): boolean;
export function queuedModelUnavailable(message: string, projection: Record<string,Object>): boolean;
export function piSubscriptionCatalogMissModel(message: string): string | undefined;
export function taskErrorKey(message: string, reason: string, providerId: string, waiting: string): string;
export interface DeviceVersion { deviceId: string; online: boolean; appVersion: string; }
export function versionNotice(devices: DeviceVersion[], host: string, supplier: string, template: string): string;
export function windowNotice(message: string, current: string, pending: string, devices: DeviceVersion[], host: string, supplier: string, text: string, template: string): string;
export function toolLoopText(details: Object | undefined, label: (key:string)=>string): string;
export function outboxFailureText(message: string, label: (key:string)=>string): string;
