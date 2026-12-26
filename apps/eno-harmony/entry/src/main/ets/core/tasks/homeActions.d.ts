import { AutoRunTiming } from '../scheduler/automationPortable'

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
export interface InboxTaskState {
  pinnedAt: string | null
  status: string
  snoozedUntil: string | null
  snoozedAt: string | null
  createdAt: string | null
  userSendAt: string | null
  lastActivityAt: string | null
  inboxHandledAt?: string
  imInboxBound: boolean
  worktreePath: string
  orcaRole: string
  lastTurnInboxPolicy: string
}
export interface InboxTaskSignals {
  waiting: boolean
  running: boolean
  unread: boolean
  following: boolean
  teammate: boolean
  projectMuted: boolean
  turnInboxPolicy?: string
  autoRunStartedAtMs?: number
  autoRuns?: AutoRunTiming[]
}
export function taskInboxSection(task: InboxTaskState, signals: InboxTaskSignals, nowMs: number): string | null
export interface InboxCompanion { role: string }
export interface InboxOwner {
  source: string
  companion: InboxCompanion
  projectDir: string | null
  workingDir: string
}
export function isTeammateOwnInboxTask(session: InboxOwner): boolean
export function parseAutoRunStartedAt(value: Object | undefined): number | undefined
export interface InboxActivityTimes {
  lastActivityAt?: string | null
  userSendAt: string | null
  createdAt: string | null
  updatedAt: string
}
export function getSessionInboxActivityAt(session: InboxActivityTimes): string
export interface StartingBaseline {
  completionToken?: string
  userSendAtMs: number
}
export interface SessionStartingTracker {
  mark(sessionId: string, clientId: string, baseline: StartingBaseline): boolean
  clear(sessionId: string, clientId?: string): boolean
  settle(sessionId: string): boolean
  settleResult(sessionId: string, completionToken: string | undefined): boolean
  settleTurnEnd(sessionId: string, userSendAtMs: number, turnEndedAtMs: number): boolean
  has(sessionId: string): boolean
  reset(): void
}
export interface SessionStartingSink {
  mark: (sessionId: string, clientId: string) => void
  clear: (sessionId: string, clientId?: string) => void
}
export function createSessionStartingTracker(onExpire: (sessionId: string) => void): SessionStartingTracker
export function setSessionStartingSink(next: SessionStartingSink): void
export function beginSessionStart(sessionId: string, clientId: string): void
export function cancelSessionStart(sessionId: string, clientId?: string): void
export function trackSessionStart(sessionId: string, clientId: string, send: () => Promise<Object | undefined>,
  isHeld: (result: Object | undefined) => boolean): Promise<Object | undefined>
export function goalStartId(sessionId: string): string
export function isInputHeldByHost(projection: Object | undefined): boolean
