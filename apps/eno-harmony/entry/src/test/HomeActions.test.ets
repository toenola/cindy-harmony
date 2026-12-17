import { describe, expect, it } from '@ohos/hypium';
import { applyRemoteProjectArchive, createOfflineCompleteIntent, evaluateOfflineInboxIntentReplay, normalizeOfflineInboxIntents,
  normalizeTaskTags, previewRemoteProjectArchive, ProjectArgs, resolveOfflineSnoozeIntent, taskSnoozeOptions,
  taskTagEditRevision, taskTagErrorKey } from '../main/ets/core/tasks/homeActions';

export default function homeActionsTests(): void {
  describe('HomeActions', (): void => {
    it('keeps the newest action per host and rejects changed or attached tasks', 0, (): void => {
      const raw: Record<string, Object> = { 'lastActivityAt': '2026-01-01T00:00:00Z' };
      const intent = createOfflineCompleteIntent('pc', 's', raw);
      expect(evaluateOfflineInboxIntentReplay(intent, raw, { isRunning: false }).reason).assertEqual('preflight-unknown');
      raw['imAttached'] = true;
      expect(evaluateOfflineInboxIntentReplay(intent, raw, { isRunning: false }).reason).assertEqual('attached');
      raw['lastActivityAt'] = '2026-02-01T00:00:00Z';
      expect(evaluateOfflineInboxIntentReplay(intent, raw, { isRunning: false }).reason).assertEqual('new-activity');
      const second = createOfflineCompleteIntent('pc2', 's', raw);
      expect(normalizeOfflineInboxIntents([intent, second, intent]).length).assertEqual(2);
    });
    it('omits a past evening and drops a snooze superseded by a send', 0, (): void => {
      expect(taskSnoozeOptions(new Date(2026, 11, 12, 18, 0)).length).assertEqual(4);
      const raw: Record<string, Object> = { 'userSendAt': '2026-01-01T00:00:00Z' };
      const item = resolveOfflineSnoozeIntent('pc', 's', raw, '9999-12-31T23:59:59.999Z');
      raw['userSendAt'] = '2026-02-01T00:00:00Z';
      expect(evaluateOfflineInboxIntentReplay(item!, raw, { isRunning: false }).reason).assertEqual('superseded-by-activity');
    });
    it('keeps edit revision for a conflicting tag and recognizes busy hosts', 0, (): void => {
      const tags = normalizeTaskTags(JSON.parse('[{"id":"t","color":"none","name":"A","revision":1,"favoriteOrder":null}]'));
      const latest = normalizeTaskTags(JSON.parse('[{"id":"t","color":"blue","name":"B","revision":2,"favoriteOrder":null}]'));
      expect(taskTagEditRevision(tags[0], latest)).assertEqual(1);
      expect(taskTagErrorKey(new Error('[DEVICE_LINK_BUSY]'), 'get')).assertEqual('remoteBusy');
    });
    it('applies only eligible members and preserves successful updates on a late skip', 0, async (): Promise<void> => {
      const ids: string[] = [];
      const input: ProjectArgs = {
        deviceId: 'pc', directory: '/p', action: 'archive', isCurrent: (): boolean => true,
        invoke: async (device: string, channel: string, args: Object[]): Promise<Object> => {
          if (channel === 'worktree:removal-preview') return JSON.parse('{"hasWorktree":true,"dirty":true}');
          const req = args[0] as Record<string, Object>;
          if (req['operation'] === 'preview') return JSON.parse('[{"id":"p","blocked":"pinned","hasWorktree":false},{"id":"x","blocked":null,"hasWorktree":true},{"id":"y","blocked":null,"hasWorktree":false}]');
          return req['sessionId'] === 'x' ? 'updated' : 'running';
        },
        onMemberUpdated: (id: string): void => { ids.push(id); }
      };
      const preview = await previewRemoteProjectArchive(input);
      expect(preview.summary.dirtyWorktreeCount).assertEqual(1);
      expect(preview.summary.skippedPinned).assertEqual(1);
      input.members = preview.summary.eligible;
      const result = await applyRemoteProjectArchive(input);
      expect(result.skippedRunning).assertEqual(1);
      expect(ids.join(',')).assertEqual('x');
    });
  });
}
