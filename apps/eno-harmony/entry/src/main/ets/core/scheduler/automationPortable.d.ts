export interface Cadence {
  preset: string
  clock: string
  intervalMinutes: string
  cronExpr: string
}
export interface FormState {
  draft: Record<string, Object>
  cadence: Cadence
}
export interface FormRequest extends FormState {
  cadenceTouched: boolean
  invalidClockMessage: string
  initialSchedule?: Object
}
export interface Validation {
  ok: boolean
  message: string
  payload: Record<string, Object>
}
export function createInitialAutomationFormState(schedule?: Object): FormState
export function buildValidatedAutomationWriteInput(input: FormRequest): Validation
export function isHydratedScheduleFresh(summary: Object, detail: Object): boolean
export function collectGeneratedSessionIds(runs: Object[], known: string[], target: string): string[]
export function isUnreadScheduleRun(run: Object): boolean
export const ALL_INTERVAL_OPTION_MINUTES: number[]
export function isAutomationFormDirty(initial: FormState | null, draft: Record<string, Object>, cadence: Cadence, cadenceTouched: boolean): boolean
export function activeScheduleFailures(runs: Object[]): Set<string>
export function showsExpiredScheduleRetention(schedule: Object): boolean
export interface AutoRunTiming {
  nextFireAt: number
}
export interface InboxAutomationFacts {
  failed: boolean
  autoRuns: AutoRunTiming[]
}
export interface AutoRunTask {
  lastActivityAt: string | null
  userSendAt: string
}
export function autoRunHoldUntil(task: AutoRunTask, autoRuns: AutoRunTiming[]): number
export function isTimedAutoRun(schedule: Object): boolean
export function inboxAutomationFacts(schedules: Object[], compactRuns: Object[]): Map<string, InboxAutomationFacts>
export function applyScheduleDesktopNotificationCapability(payload: Record<string, Object>, support?: boolean): Record<string, Object>
export const SCHEDULE_STATUS_RANK: Record<string, number>
export interface IntervalDuration {
  unit: string
  count: number
}
export function intervalDuration(intervalMs: number): IntervalDuration
