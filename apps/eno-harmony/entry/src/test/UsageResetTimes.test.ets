import { describe, expect, it } from '@ohos/hypium';
import { projectUsageAccount, usageAccountPeriods, UsagePeriod } from '../main/ets/core/usage/UsageAccounts';
import { UsageSnapshot, UsageSource, parseUsageSnapshot } from '../main/ets/core/usage/UsageDashboard';
import { UsageResetRead, readUsageResetTimes, usageResetProviders } from '../main/ets/core/usage/UsageResetTimes';

const HOUR_MS = 3600000;

function sourceJson(id: string, logo: string, windows: string[], caption: string, plan: string = '', resetsAtMs: number = 0): string {
  return '{"kind":"subscription","name":"A","unit":"%","value":"50","id":' + JSON.stringify(id)
    + ',"logo":' + JSON.stringify(logo) + ',"resetsAtMs":' + resetsAtMs
    + ',"detail":{"plan":' + JSON.stringify(plan) + ',"bigCaption":' + JSON.stringify(caption)
    + ',"rings":[' + windows.map((): string => '{"fraction":0.5}').join(',')
    + '],"legend":[' + windows.map((label: string): string => '{"label":' + JSON.stringify(label) + '}').join(',') + ']}}';
}

function snapshotOf(sources: string[]): UsageSnapshot {
  const value = parseUsageSnapshot(JSON.parse('{"version":1,"usage":{"days":[],"daily":[]},"sources":['
    + sources.join(',') + ']}') as Object);
  if (value === null) throw new Error('INVALID_FIXTURE');
  return value;
}

function sourceOf(snapshot: UsageSnapshot, id: string): UsageSource {
  const source = snapshot.sources.find((row: UsageSource): boolean => row.id === id);
  if (source === undefined) throw new Error('MISSING_SOURCE');
  return source;
}

export default function usageResetTimesTests(): void {
  describe('UsageResetTimes', () => {
    it('reads_each_provider_once_and_fills_only_its_own_accounts', 0, async () => {
      const both = ['5 小时 50%', '本周 50%'];
      const five = Math.floor(Date.now() / 1000) + 3600, week = five + 86400;
      const snapshot = snapshotOf([
        sourceJson('anthropic', 'claude', both, '本周剩余', '', week * 1000),
        sourceJson('anthropic:account:two', 'claude', both, '本周剩余', '', week * 1000),
        sourceJson('openai', 'codex', both, '5 小时剩余', '', five * 1000),
        sourceJson('share:1', 'claude', both, '本周剩余', '', week * 1000),
        sourceJson('remote:mac:anthropic', 'claude', both, '本周剩余', '', week * 1000),
        sourceJson('kimi', 'kimi', both, '本周剩余', '', week * 1000),
      ]);
      const calls: string[] = [];
      const read: UsageResetRead = async (channel: string, args: Object[]): Promise<Object | undefined> => {
        const provider = (args[0] as Record<string, Object>)['providerId'] as string;
        calls.push(channel + '=' + provider);
        return JSON.parse(provider === 'anthropic'
          ? '{"accounts":[{"id":"two","usage":{"claude":{"fiveHour":{"resetsAt":' + (five + 60) + '}}}},'
            + '{"id":"default","usage":{"claude":{"fiveHour":{"resetsAt":' + five + '},"sevenDay":{"resetsAt":' + week + '}}}}]}'
          : '{"accounts":[{"id":"default","usage":{"codex":{"buckets":{"codex":{'
            + '"primary":{"windowMinutes":300,"resetsAt":' + five + '},"secondary":{"windowMinutes":10080,"resetsAt":' + week + '}}}}}}]}') as Object;
      };
      await readUsageResetTimes(snapshot, read, (): boolean => true);
      expect(calls.sort().join(',')).assertEqual('maker:subscription-accounts=anthropic,maker:subscription-accounts=openai');
      expect(projectUsageAccount(sourceOf(snapshot, 'anthropic')).fiveHourResetAt).assertEqual(five * 1000);
      expect(projectUsageAccount(sourceOf(snapshot, 'anthropic')).weekResetAt).assertEqual(week * 1000);
      expect(projectUsageAccount(sourceOf(snapshot, 'anthropic:account:two')).fiveHourResetAt).assertEqual((five + 60) * 1000);
      expect(projectUsageAccount(sourceOf(snapshot, 'openai')).weekResetAt).assertEqual(week * 1000);
      for (const id of ['share:1', 'remote:mac:anthropic', 'kimi']) {
        expect(projectUsageAccount(sourceOf(snapshot, id)).fiveHourResetAt).assertEqual(0);
      }
      expect(usageResetProviders(snapshot).length).assertEqual(0);
    });

    it('takes_plugin_times_only_from_the_pool_on_screen', 0, async () => {
      const provider = 'acp-plugin:antigravity:agy';
      const snapshot = snapshotOf([sourceJson(provider, 'google', ['5h 50%', 'Weekly 50%'], 'Weekly left', 'Ultra · Gemini')]);
      const now = Date.now(), channels: string[] = [];
      const read: UsageResetRead = async (channel: string, args: Object[]): Promise<Object | undefined> => {
        channels.push(channel);
        if (channel === 'maker:subscription-accounts') throw new Error('Account not found');
        expect(args[0] as string).assertEqual('antigravity:agy');
        return JSON.parse('{"updatedAt":' + now + ',"windows":['
          + '{"label":"Gemini Models · 5h","remainingPercent":50,"resetsAt":' + (now + HOUR_MS) + '},'
          + '{"label":"Gemini Models · weekly","remainingPercent":50,"resetsAt":' + (now + 9 * HOUR_MS) + '},'
          + '{"label":"Claude and GPT models · 5h","remainingPercent":50,"resetsAt":' + (now + 2 * HOUR_MS) + '}]}') as Object;
      };
      await readUsageResetTimes(snapshot, read, (): boolean => true);
      expect(channels.length).assertEqual(2);
      const row = projectUsageAccount(snapshot.sources[0]);
      expect(row.fiveHourResetAt).assertEqual(now + HOUR_MS);
      expect(row.weekResetAt).assertEqual(now + 9 * HOUR_MS);
    });

    it('drops_a_late_answer_after_the_account_changes_and_keeps_failures_blank', 0, async () => {
      const both = ['5 小时 50%', '本周 50%'];
      const snapshot = snapshotOf([sourceJson('anthropic', 'claude', both, '本周剩余')]);
      let current = true;
      await readUsageResetTimes(snapshot, async (): Promise<Object | undefined> => {
        current = false;
        return JSON.parse('{"accounts":[{"id":"default","usage":{"claude":{"fiveHour":{"resetsAt":1900000000}}}}]}') as Object;
      }, (): boolean => current);
      expect(snapshot.sources[0].fiveHourResetAt).assertEqual(0);
      await readUsageResetTimes(snapshot, async (): Promise<Object | undefined> => { throw new Error('OFFLINE'); }, (): boolean => true);
      expect(snapshot.sources[0].fiveHourResetAt).assertEqual(0);
    });

    it('shows_one_bar_for_week_only_and_other_periods', 0, () => {
      const snapshot = snapshotOf([
        sourceJson('a', 'claude', ['5 小时 50%', '本周 50%'], '本周剩余'),
        sourceJson('b', 'codex', ['本周 50%'], '本周剩余', '', 1000),
        sourceJson('c', 'grok', ['本月 50%'], '本月剩余', '', 1000),
      ]);
      const kinds = snapshot.sources.map((source: UsageSource): string =>
        usageAccountPeriods(projectUsageAccount(source), source).map((period: UsagePeriod): string => period.kind).join('+'));
      expect(kinds.join(',')).assertEqual('five+week,week,other');
      expect(projectUsageAccount(snapshot.sources[1]).weekResetAt).assertEqual(1000);
    });
  });
}
