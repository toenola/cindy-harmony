export { applyScheduleDesktopNotificationCapability, createInitialAutomationFormState, buildValidatedAutomationWriteInput, isHydratedScheduleFresh, isAutomationFormDirty, ALL_INTERVAL_OPTION_MINUTES } from '../../../mobile/src/scheduler/automationsModel'
export { collectGeneratedSessionIds } from '../../../../packages/maker-shared/src/scheduleDelete'
import { activeScheduleFailures, normalizeScheduleList, normalizeScheduleRuns, summarizeSchedule, toMillis } from '../../../../packages/maker-shared/src/scheduleModel'
import { isTimedAutoRun } from '../../../../packages/maker-shared/src/liveTaskPriority'

export { autoRunHoldUntil, isTimedAutoRun } from '../../../../packages/maker-shared/src/liveTaskPriority'

export function inboxAutomationFacts(schedules: unknown[], compactRuns: Record<string, unknown>[]) {
  const runs = normalizeScheduleRuns(compactRuns.map(run => ({ ...run, id: run.runId })));
  const activeFailures = activeScheduleFailures(runs);
  const failed = runs.filter(run => activeFailures.has(run.id));
  const failedScheduleIds = new Set(failed.map(run => run.scheduleId));
  const sessions = new Map<string, { failed: boolean; autoRuns: { nextFireAt: number }[] }>();
  const factsFor = (id: string) => {
    const facts = sessions.get(id) ?? { failed: false, autoRuns: [] };
    sessions.set(id, facts);
    return facts;
  };
  for (const run of failed) {
    if (run.sessionId) factsFor(run.sessionId).failed = true;
  }
  for (const schedule of normalizeScheduleList(schedules)) {
    if (!schedule.targetSessionId || !isTimedAutoRun(schedule)) continue;
    const facts = factsFor(schedule.targetSessionId);
    if (failedScheduleIds.has(schedule.id)) facts.failed = true;
    else facts.autoRuns.push({ nextFireAt: toMillis(schedule.nextFireAt) });
  }
  return sessions;
}

export { activeScheduleFailures, isUnreadScheduleRun, SCHEDULE_STATUS_RANK, showsExpiredScheduleRetention } from '../../../../packages/maker-shared/src/scheduleModel'

export function intervalDuration(intervalMs: number): { unit: string; count: number } {
  const prefix = 'devices.automations.presentation.duration.';
  const duration = { unit: '', count: 0 };
  summarizeSchedule({ id: '', name: '', status: 'paused', intervalMs }, [], 0, {
    translate: (key, fallback, values) => {
      if (key.startsWith(prefix)) {
        duration.unit = key.slice(prefix.length);
        duration.count = Number(values?.count);
      }
      return fallback;
    },
  });
  return duration;
}
