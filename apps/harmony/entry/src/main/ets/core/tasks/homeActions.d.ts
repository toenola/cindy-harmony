export interface TaskTag {
  id: string
  name: string
  color: string
  revision: number
}
export function normalizeTaskTags(value: Object | undefined, limit?: number): TaskTag[]
export function taskTagNameKey(tag: TaskTag): string | null
export function taskTagEditRevision(tag: TaskTag, catalog: TaskTag[]): number
export function taskTagErrorKey(error: Error, action: string): string
export function reconcileTaskTags(tags: TaskTag[], catalog: TaskTag[]): TaskTag[]
export const TASK_TAG_COLORS: string[]
export interface ProjectArgs {
  invoke: (device: string, channel: string, args: Object[]) => Promise<Object | undefined>
  deviceId: string
  directory: string
  action: string
  isCurrent: () => boolean
  members?: Object[]
  onMemberUpdated?: (session: string, status: string) => void
}
export interface ProjectCounts {
  skippedPinned: number
  skippedRunning: number
  skippedAttached: number
}
export interface ProjectSummary extends ProjectCounts {
  eligible: Object[]
  dirtyWorktreeCount: number
}
export interface Preview {
  ok: boolean
  unsupported?: boolean
  summary: ProjectSummary
}
export interface Applied extends ProjectCounts {
  succeededIds: string[]
  failedIds: string[]
}
export function previewRemoteProjectArchive(input: ProjectArgs): Promise<Preview>
export function applyRemoteProjectArchive(input: ProjectArgs): Promise<Applied>
export interface Intent {
  deviceId: string
  sessionId: string
  sessionTitle?: string
  kind: string
  createdAt: string
  snoozedUntil?: string | null
}
export interface Decision {
  action: string
  reason: string
}
export interface Live { isRunning: boolean }
export interface SnoozeOption { id: string; until: Date }
export const INDEFINITE_SNOOZE_UNTIL: string
export function taskSnoozeOptions(now: Date): SnoozeOption[]
export function normalizeOfflineInboxIntents(rows: Object[]): Intent[]
export function createOfflineCompleteIntent(device: string, id: string, session: Object): Intent
export function resolveOfflineSnoozeIntent(device: string, id: string, session: Object, until: string | null): Intent | null
export function projectSessionWithOfflineInboxIntent(session: Object, intent: Intent): Record<string, Object>
export function evaluateOfflineInboxIntentReplay(intent: Intent, session: Object | null, live: Live): Decision
export function isTransientRemoteError(error: Error): boolean
export function isDeviceUnresponsiveRemoteError(error: Error): boolean
export function isTaskBusyArchiveBlockedError(error: Error): boolean
export function isExplicitRemoteNotFoundError(error: Error): boolean
export function isWorktreeChannelNotAllowedError(error: Error): boolean
export function projectAliasComparisonKey(value: string, platform: string): string | null
