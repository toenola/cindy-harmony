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
