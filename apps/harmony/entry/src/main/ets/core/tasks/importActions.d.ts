export interface ImportSource { id: string; kind: string; name: string }
export interface ImportItem { id: string; category: string; name: string; selected: boolean; enabled?: boolean; description?: string }
export interface ImportPreview { id: string; source: ImportSource; name: string; avatarImageBase64?: string; entries: ImportItem[] }
export interface ImportCheck { entryId: string; status: string; message?: string }
export interface ImportResult { requestId: string; botId: string; canonicalSessionId?: string; status: string; checks: ImportCheck[]; saved?: boolean; savedEntryIds?: string[] }
export interface ImportApi {
  sources(): Promise<ImportSource[]>
  preview(source: string): Promise<ImportPreview>
  status(request: string): Promise<ImportResult | undefined>
  start(input: Record<string, Object>): Promise<ImportResult>
}
export function remoteCompanionImportApi(read: (id: string) => Promise<Object>, invoke: (source: string, selection: Object) => Promise<Object>): ImportApi
export function toggleCompanionImportEntries(items: ImportItem[], selected: string[], ids: string[], checked: boolean): string[]
export function compactCompanionImportSelection(preview: ImportPreview, selected: string[]): Record<string, Object>
export function areCompanionImportEntriesSelected(items: ImportItem[], selected: string[]): boolean
