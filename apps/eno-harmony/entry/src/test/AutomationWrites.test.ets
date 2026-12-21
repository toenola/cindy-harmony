import { activeAutomationFailure, AutomationSchedule, parseAutomationRuns, parseAutomationSchedules } from '../main/ets/core/scheduler/AutomationReadStore';
import { describe, expect, it } from '@ohos/hypium';
import { AutomationWriteStore } from '../main/ets/core/scheduler/AutomationWriteStore';
import { buildValidatedAutomationWriteInput, createInitialAutomationFormState, FormRequest,
  isHydratedScheduleFresh } from '../main/ets/core/scheduler/automationPortable';
import { canControlCodexReset, CodexResetStore, resetPatch } from '../main/ets/core/usage/CodexResetStore';

export default function automationWritesTests(): void {
  describe('AutomationWrites', (): void => {
    it('orders expired automations after active and paused even when they are newest', 0, () => {
      const rows: Record<string, Object>[] = [
        { 'id': 'expired', 'status': 'expired', 'lastFiredAt': 9 },
        { 'id': 'paused', 'status': 'paused', 'lastFiredAt': 8 },
        { 'id': 'older-active', 'status': 'active', 'lastFiredAt': 1 },
        { 'id': 'newer-active', 'status': 'active', 'lastFiredAt': 2 },
      ];
      expect(parseAutomationSchedules(rows).map((row: AutomationSchedule): string => row.id).join(','))
        .assertEqual('newer-active,older-active,paused,expired');
    });

    it('keeps a PR status failure after a healthy plugin check and clears it after a matching recovery or execution', 0, () => {
      const failedCheck: Record<string, Object> = { 'checkSource': 'pr-status' };
      const successfulPluginCheck: Record<string, Object> = { 'checkSource': 'plugin', 'checkSucceeded': true };
      const successfulPrCheck: Record<string, Object> = { 'checkSource': 'pr-status', 'checkSucceeded': true };
      const failure: Record<string, Object> = { 'id': 'pr-failure', 'status': 'failed', 'scheduleId': 'one', 'firedAt': 2,
        'failureKind': 'precheck', 'preRunHookResult': failedCheck };
      const unrelated: Record<string, Object> = { 'id': 'plugin-ok', 'status': 'skipped', 'scheduleId': 'one', 'firedAt': 3,
        'preRunHookResult': successfulPluginCheck };
      const matched: Record<string, Object> = { 'id': 'pr-ok', 'status': 'skipped', 'scheduleId': 'one', 'firedAt': 4,
        'preRunHookResult': successfulPrCheck };
      const executed: Record<string, Object> = { 'id': 'ran', 'status': 'success', 'scheduleId': 'one', 'firedAt': 5 };
      expect(activeAutomationFailure(parseAutomationRuns([failure, unrelated]))?.id).assertEqual('pr-failure');
      expect(activeAutomationFailure(parseAutomationRuns([failure, unrelated, matched])) === undefined).assertTrue();
      expect(activeAutomationFailure(parseAutomationRuns([failure, unrelated, executed])) === undefined).assertTrue();
    });

    it('acceptsOnlySafePrecheckContextFromHost', 0, (): void => {
      const runs = parseAutomationRuns(JSON.parse('[{"id":"b","scheduleId":"s","preRunHookResult":{"decision":"block","precheckContext":{"script":"检查.mjs","code":"HTTP 404","failures":4}}},{"id":"a","scheduleId":"s","preRunBlocked":true,"precheckContext":{"script":"/private/a","code":"stderr: data","failures":-1}}]') as Object);
      expect(runs[0].checkScript).assertEqual('检查.mjs');
      expect(runs[0].checkCode).assertEqual('HTTP 404');
      expect(runs[0].checkFailures).assertEqual(4);
      expect(runs[1].checkScript + runs[1].checkCode).assertEqual('');
      expect(runs[1].checkFailures).assertEqual(0);
      expect(runs[1].failureKind).assertEqual('precheck');
    });
    it('keeps one shot timing until cadence changes and rejects invalid clocks', 0, (): void => {
      const raw: Record<string, Object> = { 'id': 'a', 'name': 'A', 'prompt': 'p', 'manual': false, 'recurring': false,
        'timezone': 'UTC', 'cronExpr': '0 9 * * *', 'updatedAt': 2 };
      const state = createInitialAutomationFormState(raw);
      const input: FormRequest = { draft: state.draft, cadence: state.cadence, cadenceTouched: false, invalidClockMessage: 'clock' };
      const result = buildValidatedAutomationWriteInput(input);
      expect(result.ok).assertTrue();
      expect(result.payload['recurring']).assertEqual(false);
      expect(result.payload['manual']).assertEqual(false);
      input.cadenceTouched = true; input.cadence.preset = 'daily'; input.cadence.clock = '25:00';
      expect(buildValidatedAutomationWriteInput(input).message).assertEqual('clock');
      const old: Record<string, Object> = { 'id': 'a', 'updatedAt': 1 };
      expect(isHydratedScheduleFresh(raw, old)).assertFalse();
    });
    it('keeps legacy and running history and excludes future events from unread', 0, (): void => {
      const runs = parseAutomationRuns(JSON.parse('[{"id":"legacy-session:a","scheduleId":"a","status":"success","firedAt":5},{"id":"b","scheduleId":"a","status":"running","firedAt":4},{"id":"c","scheduleId":"a","status":"failed","firedAt":3},{"id":"d","scheduleId":"a","status":"success","firedAt":9999999999999}]'));
      expect(runs.find((row) => row.id === 'legacy-session:a')?.canDelete).assertFalse();
      expect(runs.find((row) => row.id === 'legacy-session:a')?.canMarkRead).assertFalse();
      expect(runs.find((row) => row.id === 'b')?.canDelete).assertFalse();
      expect(runs.find((row) => row.id === 'c')?.canMarkRead).assertTrue();
      expect(runs.find((row) => row.id === 'd')?.unread).assertFalse();
    });
    it('previews unique tasks and removes only the project configuration', 0, async (): Promise<void> => {
      const plan = new AutomationSchedule();
      plan.id = 'x'; plan.targetSessionId = 'a'; plan.projectManaged = true; plan.raw['projectConfigId'] = 'config'; plan.workingDir = '/p';
      const writes: string[] = [];
      const store = new AutomationWriteStore(async (device: string, channel: string, args: Object[]): Promise<Object | undefined> => {
        if (channel.endsWith('list-runs')) return JSON.parse('[{"sessionId":"a"},{"sessionId":"b"},{"sessionId":"b"}]');
        if (channel.endsWith('get-inflight-count')) return 2;
        writes.push(channel); return undefined;
      });
      const pending = store.change('pc', plan, 'delete', async (running: number, tasks: number): Promise<boolean> =>
        running === 2 && tasks === 1, (): boolean => true);
      expect(store.busy('pc', 'x')).assertTrue();
      expect(await pending).assertTrue();
      expect(writes.join(',')).assertEqual('maker:project-automation:remove-schedule');
      expect(store.busy('pc', 'x')).assertFalse();
      expect(await store.change('pc', plan, 'pause', async (): Promise<boolean> => false, (): boolean => true)).assertFalse();
      expect(writes.length).assertEqual(1);
    });
    it('updates reset conditions together and filters nonlocal accounts', 0, (): void => {
      const settings: Record<string, Object> = { 'lowQuota': false, 'expiring': false };
      expect(resetPatch(settings, 'enabled', true)['lowQuota']).assertEqual(true);
      settings['lowQuota'] = true;
      expect(resetPatch(settings, 'lowQuota', false)['enabled']).assertEqual(false);
      expect(canControlCodexReset('codex', 'codex/x', 'openai', '', false, true)).assertFalse();
      expect(canControlCodexReset('codex', 'm', 'openai', '', true, true)).assertFalse();
      expect(canControlCodexReset('codex', 'm', 'openai', '', false, true)).assertTrue();
    });
    it('rejects wrong accounts and consumes a confirmation once', 0, async (): Promise<void> => {
      const keys: string[] = [];
      const store = new CodexResetStore('openai', async (channel: string, args: Object[]): Promise<Object> => {
        if (channel.endsWith('auto-use')) return JSON.parse('{"providerId":"openai","autoUse":{"accountKey":"other"}}');
        if (channel.endsWith('limit-reset')) {
          keys.push(String(args[0])); return JSON.parse('{"outcome":"reset","rateLimits":{"account":{}}}');
        }
        return JSON.parse('{"rateLimitResetCredits":{"availableCount":1},"resetOffer":{"idempotencyKey":"k"},"autoUse":{"accountKey":"me"}}');
      }, (): void => {});
      await store.load();
      let rejected = false;
      try { await store.save(null); } catch { rejected = true; }
      expect(rejected).assertTrue();
      expect(store.snapshot?.accountKey).assertEqual('me');
      const first = store.reset('k');
      expect(await store.reset('k')).assertEqual('');
      expect(await first).assertEqual('reset');
      expect(keys.join(',')).assertEqual('k');
    });
  });
}
