import { QuestionNavigatorDataSource } from '../main/ets/components/task/QuestionNavigatorDataSource';
import { describe, expect, it } from '@ohos/hypium';
import { DlError } from '../main/ets/core/device-link/DlProtocol';
import { mergeQuestionIndex, parseQuestionIndexPage, QuestionEntry, readQuestionIndexPage } from '../main/ets/core/messages/QuestionNavigation';
import { agentErrorGuidance, groupCoolingGuidance } from '../main/ets/core/messages/SessionTailPresentation';
import { deriveSystemCardPresentation } from '../main/ets/core/messages/SystemCardPresentation';

class QuestionListChanges implements DataChangeListener {
  events: string[] = [];
  onDataReloaded(): void { this.events.push('reload'); }
  onDataAdded(index: number): void { this.onDataAdd(index); }
  onDataAdd(index: number): void { this.events.push('add:' + index); }
  onDataMoved(_from: number, _to: number): void {}
  onDataMove(_from: number, _to: number): void {}
  onDataDeleted(index: number): void { this.onDataDelete(index); }
  onDataDelete(index: number): void { this.events.push('delete:' + index); }
  onDataChanged(index: number): void { this.onDataChange(index); }
  onDataChange(index: number): void { this.events.push('change:' + index); }
  onDatasetChange(_operations: DataOperation[]): void {}
}

export default function v166ConversationTests(): void {
  describe('V166Conversation', () => {
    it('merges older indexed questions with visible rows and deduplicates answered cards', 0, () => {
      const index = parseQuestionIndexPage(JSON.parse('[' +
        '{"id":"older","isOwn":true,"preview":"Older","sender":{"createdAt":"2026-12-16T11:00:00Z"}},' +
        '{"id":"answer-card","isOwn":true,"isAnswer":true,"answerRequestId":"req","preview":"Card","sender":{"createdAt":"2026-12-16T12:00:00Z"}},' +
        '{"id":"latest","isOwn":true,"preview":"Indexed","sender":{"createdAt":"2026-12-16T13:00:00Z"}}]') as Object,
        null, Number.NEGATIVE_INFINITY);
      const reply = new QuestionEntry();
      reply.clientId = 'question-reply:req:0';
      reply.rowKey = 'visible-reply';
      reply.answerRequestId = 'req';
      reply.createdAtMs = Date.parse('2026-12-16T12:01:00Z');
      const latest = new QuestionEntry();
      latest.clientId = 'latest';
      latest.rowKey = 'visible-latest';
      latest.preview = 'Visible';
      const merged = mergeQuestionIndex(index?.entries ?? null, [reply, latest]);
      expect(merged.map((row: QuestionEntry): string => row.clientId).join(',')).assertEqual('older,question-reply:req:0,latest');
      expect(merged[2].preview).assertEqual('Visible');
    });

    it('retains the page and cursor after a transient or nonadvancing older read', 0, async () => {
      const raw = JSON.parse('{"entries":[{"id":"visible","isOwn":true,"preview":"Visible","sender":{}}],'
        + '"hasMore":true,"nextCursor":{"createdAt":30,"rowid":2},"clearedAtMs":10}') as Object;
      const previous = parseQuestionIndexPage(raw, null, 0);
      const cursor = previous?.before ?? null;
      expect(cursor?.rowid).assertEqual(2);
      const older = await readQuestionIndexPage((args: Object[]): Promise<Object> => {
        expect(args[0]).assertEqual('session');
        const opts = args[1] as Record<string, Object>;
        expect(opts['before'] === cursor).assertTrue();
        expect(opts['clearedAtMs']).assertEqual(10);
        return Promise.resolve(raw);
      }, 'session', cursor, 10, 0, previous);
      expect(older === previous).assertTrue();

      const timeout = (_args: Object[]): Promise<Object> =>
        Promise.reject(new DlError('INVOKE_TIMEOUT', 'Index timed out'));
      expect((await readQuestionIndexPage(timeout, 'session', cursor, 10, 0, previous)) === previous).assertTrue();
      expect(await readQuestionIndexPage(timeout, 'session', null, 10, 0)).assertEqual(null);
    });

    it('falls back to loaded questions when the older index is unsupported, denied or oversized', 0, async () => {
      const raw = JSON.parse('{"entries":[],"hasMore":true,"nextCursor":{"createdAt":30,"rowid":2},"clearedAtMs":10}') as Object;
      const previous = parseQuestionIndexPage(raw, null, 0);
      const loaded = new QuestionEntry();
      loaded.clientId = 'loaded';
      for (const code of ['CHANNEL_NOT_ALLOWED', 'PERMISSION_DENIED', 'PAYLOAD_TOO_LARGE']) {
        const unavailable = await readQuestionIndexPage((_args: Object[]): Promise<Object> =>
          Promise.reject(new DlError(code, 'Index unavailable')), 'session', previous?.before ?? null, 10, 0, previous);
        expect(unavailable).assertEqual(null);
        expect(mergeQuestionIndex(unavailable?.entries ?? null, [loaded])[0].clientId).assertEqual('loaded');
      }
    });

    it('inserts older question rows before visible rows without replacing the list', 0, () => {
      const source = new QuestionNavigatorDataSource();
      const visible = new QuestionEntry();
      visible.clientId = 'visible';
      const earlier = new QuestionEntry();
      earlier.clientId = 'earlier';
      source.replace([visible], true);
      const changes = new QuestionListChanges();
      source.registerDataChangeListener(changes);
      source.replace([earlier, visible], true);
      expect(changes.events.join(',')).assertEqual('add:1');
      expect(source.getData(2).question?.clientId).assertEqual('visible');
    });

    it('uses all four cooldown variants and omits a redacted model name', 0, () => {
      const code = '[REMOTE_AGENT_GROUP_COOLING]';
      const text = (key: string, args: string[]): string => [key].concat(args).join('|');
      const date = (ms: number): string => String(ms);
      expect(agentErrorGuidance('LAZY_CREATE_FAILED: ' + code, '')).assertEqual('v166_group_cooling');
      expect(groupCoolingGuidance(code + ' model=gpt-6\nresetAtMs=200', 100, date, text))
        .assertEqual('v166_group_model_cooling_until|gpt-6|200');
      expect(groupCoolingGuidance(code + '\nmodel=gpt-6\nresetAtMs=50', 100, date, text))
        .assertEqual('v166_group_model_cooling|gpt-6');
      expect(groupCoolingGuidance(code + '\nmodel=token=fixture\nresetAtMs=200', 100, date, text))
        .assertEqual('v166_group_cooling_until|200');
      expect(groupCoolingGuidance(code + '\nmodel=bad{value}', 100, date, text)).assertEqual('v166_group_cooling');
      expect(agentErrorGuidance('Worktree checkout failed', 'worktree-reservation-conflict'))
        .assertEqual('v166_worktree_reservation_conflict');
    });

    it('summarizes route cards and keeps their reason in the expanded copy', 0, () => {
      const text = (key: string, args: string[]): string => [key].concat(args).join('|');
      const data: Record<string, Object> = {
        'pluginName': 'Group', 'modelName': 'Model · Group · Computer', 'source': 'model-group',
        'outcome': 'routed', 'effort': 'high', 'reason': 'Best fit',
      };
      const card = deriveSystemCardPresentation('plugin-model-route', data, text, (_effort: string): string => 'High');
      expect(card.summary).assertEqual('Model · Group · Computer · High');
      expect(card.title).assertEqual('v166_model_route_routed|Group|Model · Group · Computer · High');
      expect(card.body).assertEqual('Best fit');
      const incomplete: Record<string, Object> = { 'pluginName': 'Group' };
      expect(deriveSystemCardPresentation('plugin-model-route', incomplete, text).title).assertEqual('');
    });
  });
}
