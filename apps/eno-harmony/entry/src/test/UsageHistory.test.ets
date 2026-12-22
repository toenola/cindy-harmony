import { describe, expect, it } from '@ohos/hypium';
import {
  UsageHistory, UsageHistoryRow, UsageHistoryShare, buildUsageHistory, parseUsageHistoryRows, readUsageHistoryRows,
  usageHistoryAgents, usageHistoryDates, usageHistoryModels, usageHistoryPercent, usageHistoryTick, usageModelName,
} from '../main/ets/core/usage/UsageHistory';

function rowJson(day: string, agentKind: string, model: string, input: number, cacheRead: number = 0): string {
  const row: Record<string, Object> = { 'day': day, 'agentKind': agentKind, 'model': model, 'inputTokens': input,
    'outputTokens': 0, 'cacheReadTokens': cacheRead, 'cacheCreateTokens': 0 };
  return JSON.stringify(row);
}

function rowsOf(items: string[]): UsageHistoryRow[] {
  return parseUsageHistoryRows('{"modelRows":[' + items.join(',') + ']}');
}

function brief(rows: UsageHistoryShare[]): string {
  return rows.map((row: UsageHistoryShare): string => `${row.agentKind}/${row.name}=${row.tokens}#${row.rank}`).join(',');
}

function sample(): UsageHistory {
  const reads = new Map<string, UsageHistoryRow[] | null>();
  reads.set('mac', rowsOf([
    rowJson('2026-12-20', 'codex', 'gpt-6.2-sol#billing=subscription', 100, 200),
    rowJson('2026-12-21', 'claude-code', 'claude-opus-5-5', 500),
    rowJson('2026-12-21', 'auxiliary', 'gpt-6-luna', 50),
    rowJson('2026-11-01', 'codex', 'gpt-6.2-sol', 9000),
  ]));
  reads.set('pc', rowsOf([
    rowJson('2026-12-20', 'codex', 'openai/gpt-6.2-sol#billing=api', 400),
    rowJson('2026-12-20', 'pi', 'gpt-6.2-sol', 10),
    rowJson('2026-12-20', 'codex', 'gpt-unused', 0),
  ]));
  reads.set('old', null);
  return buildUsageHistory(reads, usageHistoryDates(new Date(2026, 11, 22)),
    (deviceId: string, _agentKind: string, model: string): string =>
      deviceId === 'pc' && model === 'openai/gpt-6.2-sol' ? 'Sol' : '');
}

export default function usageHistoryTests(): void {
  describe('UsageHistory', () => {
    it('adds_all_four_token_counts_and_rejects_a_damaged_row', 0, () => {
      const row = parseUsageHistoryRows('{"modelRows":[{"day":"2026-12-20","agentKind":"codex","model":"gpt-6",'
        + '"inputTokens":1,"outputTokens":20,"cacheReadTokens":300,"cacheCreateTokens":4000}]}')[0];
      expect(row.tokens).assertEqual(4321);
      let rejected = false;
      try { rowsOf([rowJson('2026-12-20', 'codex', 'gpt-6', -1)]); } catch (_error) { rejected = true; }
      expect(rejected).assertTrue();
    });

    it('merges_the_same_agent_and_model_across_computers_inside_thirty_days', 0, () => {
      const history = sample();
      expect(history.days.length).assertEqual(30);
      expect(history.days[0].date).assertEqual('2026-11-23');
      expect(history.days[29].date).assertEqual('2026-12-22');
      expect(brief(usageHistoryModels(history, '')))
        .assertEqual('codex/Sol=700#0,claude-code/Opus 5.5=500#1,auxiliary/GPT-6 Luna=50#2,pi/GPT-6.2 Sol=10#3');
      expect(history.peak).assertEqual(710);
    });

    it('a_selected_day_keeps_model_ranks_and_recalculates_shares', 0, () => {
      const history = sample();
      const models = usageHistoryModels(history, '2026-12-21');
      expect(brief(models)).assertEqual('claude-code/Opus 5.5=500#1,auxiliary/GPT-6 Luna=50#2');
      expect(usageHistoryPercent(models[0].share)).assertEqual('90.9%');
      expect(usageHistoryModels(history, '2026-12-22').length).assertEqual(0);
      expect(usageHistoryAgents(history, '2026-12-22').length).assertEqual(0);
    });

    it('agent_totals_leave_out_auxiliary_requests', 0, () => {
      const history = sample();
      const agents = usageHistoryAgents(history, '');
      expect(agents.map((row: UsageHistoryShare): string => row.agentKind + '=' + row.tokens).join(','))
        .assertEqual('codex=700,claude-code=500,pi=10');
      expect(usageHistoryAgents(history, '2026-12-21')[0].share).assertEqual(1);
    });

    it('reads_thirty_days_of_models_and_reports_unreadable_computers', 0, async () => {
      const inflate = async (_text: string, _limit: number): Promise<string> =>
        '{"modelRows":[' + rowJson('2026-12-20', 'codex', 'gpt-6', 7) + ']}';
      let sent = '';
      const reply = (json: string): (channel: string, args: Object[]) => Promise<Object | undefined> =>
        async (channel: string, args: Object[]): Promise<Object | undefined> => {
          sent = channel + JSON.stringify(args);
          return JSON.parse(json) as Object;
        };
      const rows = await readUsageHistoryRows(reply('{"format":"usage-device-rows-v1","rowsGz":"x"}'), '2026-11-23', inflate);
      expect(sent).assertEqual('maker:usage:device-rows[{"sinceDay":"2026-11-23","modelsOnly":true}]');
      expect(rows?.[0].tokens).assertEqual(7);
      expect(await readUsageHistoryRows(reply('{"format":"usage-device-rows-v1","oversize":true}'), '2026-11-23', inflate)).assertNull();
      expect(await readUsageHistoryRows(reply('{"format":"other","rowsGz":"x"}'), '2026-11-23', inflate)).assertNull();
      expect(await readUsageHistoryRows(async (): Promise<Object | undefined> => {
        throw new Error('[CHANNEL_NOT_ALLOWED] blocked');
      }, '2026-11-23', inflate)).assertNull();
    });

    it('names_models_like_the_desktop_and_keeps_distinct_variants_apart', 0, () => {
      expect(usageModelName('us.anthropic.claude-haiku-4-5-20251001-v1:0')).assertEqual('Haiku 4.5');
      expect(usageModelName('claude-opus-5.5[1m]')).assertEqual('Opus 5.5');
      expect(usageModelName('gpt-5.1-codex-max')).assertEqual('GPT-5.1 Codex Max');
      expect(usageModelName('deepseek/deepseek-v4-pro')).assertEqual('DeepSeek V4 Pro');
      expect(usageModelName('codex-auto-review')).assertEqual('codex-auto-review');
      expect(usageModelName('sub2api/gpt-6.2-sol')).assertEqual('GPT-6.2 Sol · sub2api');
    });

    it('places_one_round_reference_line_below_the_highest_bar', 0, () => {
      expect(usageHistoryTick(1024000000)).assertEqual(500000000);
      expect(usageHistoryTick(2300)).assertEqual(2000);
      expect(usageHistoryTick(0)).assertEqual(0);
      expect(usageHistoryPercent(0.31)).assertEqual('31%');
      expect(usageHistoryPercent(0.00001)).assertEqual('0%');
    });
  });
}
