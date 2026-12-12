export type PrInvoke = (device: string, channel: string, args: Object[], timeout?: number) => Promise<Object | undefined>
export interface PrChecks {
  passed: number
  pending: number
  skipped: number
  failed: number
}
export function lastUserAuthoredClientId(messages: Object[]): string | null
export interface PrRow {
  lastSeenAt: number
  url: string
  label: string
  kind: string
  state: string
  title: string
  conflicts: boolean
  attention: boolean
  checks: PrChecks | null
}
export interface PrLink {
  id: string
  url: string
  label: string
  pinned: boolean
  group: string
}
export const PR_STATUS_REFRESH_INTERVAL_MS: number
export function links(raw: Object | undefined): PrLink[]
export function readPulls(device: string, id: string, detail: boolean, previous: PrRow[], invoke: PrInvoke): Promise<PrRow[]>
export interface ArchiveMachine {
  enable(key: string): () => boolean
  setArmed(key: string, card: string, armed: boolean, merged: boolean): void
  cancelPending(key: string): void
  cancel(key: string): void
  getState(key: string): string
  onChange(handler: (key: string) => void): () => void
  noteUserMessage(key: string, id: string | null): void
}
export interface ArchivePorts {
  device: string
  id: string
  lead: boolean
  owner: () => boolean
  active: () => boolean
  running: () => boolean
  draft: () => Promise<boolean>
  invoke: PrInvoke
  archive: (current: () => boolean) => Promise<void>
}
export function createGhostCardTaskAutoArchive(): ArchiveMachine
export function checkLeave(machine: ArchiveMachine, key: string, disable: () => boolean, ports: ArchivePorts): void
export function createPrReader(): (device: string, generation: string, channel: string, read: () => Promise<Object | undefined>) => Promise<Object | undefined>
