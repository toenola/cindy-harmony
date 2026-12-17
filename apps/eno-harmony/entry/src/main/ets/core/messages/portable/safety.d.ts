export function isProviderSafetyRefusalError(message: string, reason: string): boolean;
export function canonicalSafetyModelId(model: string): string | null;
export class SafetyRetry {
  sync(session: string, model: string, surface: string, live: string, persisted: string, client: string,
    recovery: string, staged: string, busy: boolean): string;
  arm(): void;
  cancel(): void;
  capture(): Object | null;
  accept(captured: Object | null, modelId: string, selectionKey: string): string;
}
