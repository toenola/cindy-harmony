import { UsageComputerState } from '../main/ets/core/usage/AllComputersUsage';
import { describe, expect, it } from '@ohos/hypium';
import { UsageDetail, UsageWindow, parseUsageSnapshot, UsageSnapshot, UsageSource, UsageDay } from '../main/ets/core/usage/UsageDashboard';
import { projectUsageCard, UsageCardStore, UsageCardStorage, UsageCardData } from '../main/ets/core/usage-card/UsageCardStore';
// Unit value: real card Store protects owner isolation, per-instance computer scope, snapshot-only
// background refresh and logout publication ordering (v1.3.9 F2). UsageDashboard tests cannot
// exercise persisted native form instances. Minimal inputs: two form IDs/one snapshot or logout
// behind a deferred publish. Memory storage/publisher, no vendor, socket, wall-time waits.
// Runtime measurement pending Lead's serial Hvigor pass.
class CardStorage implements UsageCardStorage {
  json: string = ''; failWrite: boolean = false; read(): string { return this.json; } write(json: string): void { if (this.failWrite) throw new Error('DISK_FAILURE'); this.json = json; }
}
class CardPublisher {
  data: UsageCardData[] = [];
  async publish(_id: string, data: UsageCardData): Promise<void> { this.data.push(data); }
}
function snapshot(): UsageSnapshot {
  const snapshot = new UsageSnapshot(); snapshot.updatedAtMs = 1000; snapshot.moneySymbol = '$';
  const source = new UsageSource(); source.kind = 'subscription'; source.name = 'Subscription'; source.value = '70'; source.unit = '%'; source.fill = 0.7; source.when = 'Tomorrow';
  const detail = new UsageDetail(); detail.ringCount = 1; detail.bigCaption = 'Weekly left';
  const week = new UsageWindow(); week.label = 'Weekly'; week.fraction = 0.7; detail.windows = [week]; source.detail = detail;
  snapshot.sources = [source]; const day = new UsageDay(); day.tokens = [1000, 2000, 3000]; day.paid = 0.5; snapshot.days = [day]; return snapshot;
}
export default function usageCardTests(): void {
  describe('UsageCard', () => {
    it('combines_four_four_one_and_keeps_the_all_scope_token_snapshot', 0, async () => {
      const storage = new CardStorage();
      const store = new UsageCardStore(storage, async (): Promise<void> => {}, (): number => new Date(2026, 11, 15, 12).getTime());
      await store.setOwner('owner', 1); store.register('quota'); store.register('daily', '', 2, true);
      for (const id of ['a', 'b', 'c']) {
        const value = snapshot(); value.scope = id === 'a' ? 'all' : 'local';
        value.generatedAtMs = id === 'a' ? 1000 : 2000; value.days[0].date = '2026-12-15';
        value.days[0].money = [id === 'a' ? 3 : 7]; value.days[0].tokens = [id === 'a' ? 12 : 20];
        value.sources = [];
        for (let i = 0; i < (id === 'c' ? 1 : 4); i++) {
          const source = snapshot().sources[0]; source.id = 'share:' + i; source.name = 'Plan' + i; value.sources.push(source);
        }
        await store.sync('owner', 1, value, id, id);
      }
      expect(store.data('quota').accounts.length).assertEqual(4);
      expect(store.data('daily').tokens).assertEqual('12'); expect(store.data('daily').estimatedCost).assertEqual('$3.00');
      await store.configureAccounts('quota', 'owner', ['share:3'], ['share:2']);
      expect(store.data('quota').source1).assertEqual('Plan3'); expect(store.data('quota').accounts.length).assertEqual(3);
      await store.setOwner('other', 2); expect(store.data('quota').accounts.length).assertEqual(0);
    });
    it('counts_same_device_subscriptions_before_and_after_card_eligibility', 0, () => {
      const raw = '{"version":1,"usage":{"days":[],"daily":[]},"sources":[' +
        '{"kind":"subscription","id":"local","detail":{"rings":[{"fraction":0.1},{"fraction":0.8}],"legend":[{"label":"5 小时 10%"},{"label":"本周 80%"}]}},' +
        '{"kind":"subscription","id":"share:1","stale":true,"detail":{"rings":[{"fraction":0.4}],"bigCaption":"Weekly left"}},' +
        '{"kind":"subscription","id":"share:2","detail":{"title":"Antigravity","plan":"Claude & GPT","rings":[{"fraction":0.5}],"bigCaption":"本周剩余"}},' +
        '{"kind":"subscription","id":"credits","reserve":true,"value":"45","unit":"credits","detail":{"rings":[]}}]}';
      const value = parseUsageSnapshot(JSON.parse(raw) as Object);
      expect(value !== null).assertTrue();
      if (!value) return;
      expect(value.sources.length).assertEqual(4);
      expect(value.sources.filter((s: UsageSource): boolean => !s.stale).length).assertEqual(3);
      expect(value.sources.filter((s: UsageSource): boolean => !s.stale && !!s.detail?.windows.length).length).assertEqual(2);
      const rows = projectUsageCard(value, 'pc', 'PC').accounts;
      expect(rows.length).assertEqual(1); expect(rows[0].id).assertEqual('local');
      const active = parseUsageSnapshot(JSON.parse(raw.replace('"stale":true', '"stale":false').replace('Claude & GPT', 'Gemini')
        .replace('"rings":[]', '"rings":[{"fraction":0}],"bigCaption":"Weekly left"')) as Object);
      expect(active !== null).assertTrue();
      if (!active) return;
      const eligible = projectUsageCard(active, 'pc', 'PC').accounts;
      expect(eligible.length).assertEqual(4); expect(eligible[2].logo).assertEqual('agy');
      expect(eligible[3].week).assertEqual(0); expect(eligible[3].value).assertEqual('');
    });
    it('projects_only_named_gemini_windows_and_keeps_same_brand_accounts_distinct', 0, () => {
      const value = parseUsageSnapshot(JSON.parse('{"version":1,"usage":{"days":[],"daily":[]},"sources":[{"kind":"subscription","id":"acp-plugin:antigravity:agy:account:1","name":"abc123456xyz","unit":"%","value":"95","detail":{"plan":"Google AI Ultra · Gemini","rings":[{"fraction":0.95},{"fraction":0}],"legend":[{"label":"Weekly 95%"},{"label":"5-hour 0%"}]}},{"kind":"subscription","id":"acp-plugin:antigravity:agy:account:2","name":"abc123456xyz","unit":"%","value":"95","detail":{"plan":"Claude and GPT models","rings":[{"fraction":0.95},{"fraction":0}],"legend":[{"label":"Weekly 95%"},{"label":"5-hour 0%"}]}},{"kind":"balance"},{"kind":"subscription","name":"week","detail":{"rings":[{"fraction":0.6}],"bigCaption":"本周剩余"}},{"kind":"subscription","name":"invalid","detail":{"rings":[{},{"fraction":0.6}],"legend":[{"label":"5 小时"},{"label":"本周"}]}}]}') as Object);
      expect(value !== null).assertTrue();
      if (!value) return;
      const rows = projectUsageCard(value, 'pc', 'Computer').accounts;
      expect(rows.length).assertEqual(3);
      expect(rows[0].shortName).assertEqual('abc123456xyz'); expect(rows[0].logo).assertEqual('agy');
      expect(rows[0].week).assertEqual(95); expect(rows[0].fiveHour).assertEqual(0);

      expect(rows[1].weekOnly).assertTrue(); expect(rows[1].week).assertEqual(60);
      expect(rows[2].weekOnly).assertFalse(); expect(rows[2].fiveHour).assertEqual(-1);
    });
    it('keeps_actual_cost_separate_from_partial_and_unavailable_quotes', 0, () => {
      const value = snapshot(); const day = value.days[0]; day.acpMissingPrice = true;
      const absent = projectUsageCard(value, 'pc', 'Computer');
      expect(absent.estimatedCost).assertEqual(''); expect(absent.estimateIncomplete).assertTrue();
      day.money = [1, 2]; day.acpEstimate = 0.25;
      const partial = projectUsageCard(value, 'pc', 'Computer');
      expect(partial.estimatedCost).assertEqual('$3.25'); expect(partial.estimateIncomplete).assertTrue();
      expect(partial.paid).assertEqual('$0.50');
    });
    it('keeps_reserve_windows_and_only_the_named_reset', 0, () => {
      const value = snapshot(), source = value.sources[0];
      source.reserve = true; source.unit = 'credits'; source.value = '345'; source.resetsAtMs = 123456;
      const detail = new UsageDetail(); detail.ringCount = 2; detail.bigCaption = '5 小时剩余';
      const five = new UsageWindow(); five.label = '5-hour 0%'; five.fraction = 0;
      const week = new UsageWindow(); week.label = '每周'; week.fraction = 0.62;
      detail.windows = [week, five]; source.detail = detail;
      const row = projectUsageCard(value, 'pc', 'PC').accounts[0];
      expect(row.fiveHour).assertEqual(0); expect(row.week).assertEqual(62); expect(row.value).assertEqual('');
      expect(row.fiveHourResetAt).assertEqual(123456); expect(row.weekResetAt).assertEqual(0);
      detail.bigCaption = 'Weekly left';
      const weekly = projectUsageCard(value, 'pc', 'PC').accounts[0];
      expect(weekly.weekResetAt).assertEqual(123456); expect(weekly.fiveHourResetAt).assertEqual(0);
      detail.bigCaption = 'unassigned';
      const unknown = projectUsageCard(value, 'pc', 'PC').accounts[0];
      expect(unknown.weekResetAt + unknown.fiveHourResetAt).assertEqual(0);
    });
    it('filters_unverified_pools_before_pinning_and_handles_long_unicode_names', 0, async () => {
      const value = snapshot(); value.sources = [];
      for (let i = 0; i < 8; i++) {
        const source = snapshot().sources[0]; source.id = 'share:' + i; source.name = 'Account' + i;
        const detail = source.detail;
        if (!detail) throw new Error('missing detail');
        detail.title = 'Owner · Google Gemini'; detail.plan = 'Ultra · Gemini';
        if (i === 0) detail.plan = 'Claude & GPT';
        if (i === 1) detail.plan = '';
        if (i === 2) source.stale = true;
        if (i === 3) { source.unit = ''; source.value = '$75'; detail.windows[0].label = ''; }
        if (i === 4) { detail.plan = ''; detail.windows[0].label = 'Sisa Gemini Models · 7d'; }
        if (i === 7) source.name = '🚀ab' + 'x'.repeat(120) + 'yz好';
        value.sources.push(source);
      }
      const store = new UsageCardStore(new CardStorage(), async (): Promise<void> => {});
      await store.setOwner('owner', 1); store.register('quota'); await store.sync('owner', 1, value, 'pc', 'PC');
      await store.configureAccounts('quota', 'owner', ['share:0', 'share:7'], []);
      const rows = store.data('quota').accounts;
      expect(rows.length).assertEqual(4); expect(rows[0].shortName).assertEqual('🚀abxxx…xxyz好');
      expect(rows[0].name).assertEqual(value.sources[7].name); expect(rows[1].name).assertEqual('Account4');
      expect(rows[1].logo).assertEqual('agy'); expect(rows[1].week).assertEqual(70);
      expect(JSON.stringify(rows).includes('share:')).assertFalse();
    });
    it('separates_zero_usage_tiny_quotes_and_missing_days', 0, () => {
      const value = snapshot(); const day = value.days[0]; day.tokens = [0, 0, 0]; day.money = [0, 0, 0]; day.paid = 0;
      const zero = projectUsageCard(value, 'pc', 'PC');
      expect(zero.estimatedCost).assertEqual('$0.00'); expect(zero.tokens).assertEqual('0');
      day.money = [0.003]; expect(projectUsageCard(value, 'pc', 'PC').estimatedCost).assertEqual('<$0.01');
      value.days = []; const empty = projectUsageCard(value, 'pc', 'PC');
      expect(empty.tokens + empty.estimatedCost + empty.paid).assertEqual('');
    });
    it('preserves_v1_remaining_and_expands_cached_short_names_without_rewriting_the_ledger', 0, () => {
      const storage = new CardStorage();
      storage.json = '{"version":1,"owner":"o","instances":[{"owner":"o","formId":"q","deviceId":"pc"}],' +
        '"snapshots":[{"deviceId":"pc","data":{"status":"snapshot","accounts":[' +
        '{"name":"lab-claude-demo-A01","shortName":"lab…A01","fiveHour":0,"week":100},' +
        '{"name":"lab-claude-demo-B02","fiveHour":100,"week":24},' +
        '{"name":"weekly","week":81,"weekOnly":true},{"name":"unknown","fiveHour":-1}]}}]}';
      const saved = storage.json;
      const store = new UsageCardStore(storage, async (): Promise<void> => {});
      const rows = store.data('q').accounts;
      expect(rows[0].shortName).assertEqual('lab-cl…o-A01'); expect(rows[1].shortName).assertEqual('lab-cl…o-B02');
      expect(rows[0].fiveHour).assertEqual(0); expect(rows[0].week).assertEqual(100);
      expect(rows[1].fiveHour).assertEqual(100); expect(rows[1].week).assertEqual(24);
      expect(rows[2].weekOnly).assertTrue(); expect(rows[2].fiveHour).assertEqual(-1); expect(rows[2].week).assertEqual(81);
      expect(rows.length).assertEqual(3);
      expect(storage.json).assertEqual(saved);
    });
    it('upgrades_v1_without_trend_and_rechecks_local_day_at_publication', 0, async () => {
      const storage = new CardStorage();
      storage.json = '{"version":1,"owner":"o","generation":1,"autoDeviceId":"pc","instances":[{"owner":"o","formId":"q","deviceId":"pc","dimension":2,"pinned":["a"]},{"owner":"o","formId":"d","deviceId":"pc","dimension":3,"daily":true}],"snapshots":[{"deviceId":"pc","data":{"status":"snapshot","updatedAt":1000,"paid":"$9","accounts":[{"id":"cindy","name":"balance"},{"id":"payg","name":"legacy","value":"$7"},{"id":"a","name":"old","week":0}]}}]}';
      let now = new Date(2026, 11, 15, 23, 59).getTime();
      const store = new UsageCardStore(storage, async (): Promise<void> => {}, (): number => now);
      expect(store.data('d').status).assertEqual('unavailable'); expect(store.data('q').accounts.length).assertEqual(1);
      expect(store.data('q').accounts[0].shortName).assertEqual('old');
      const value = snapshot(); value.days[0].date = '2026-12-15'; value.sources[0].id = 'a';
      await store.sync('o', 1, value, 'pc', 'PC');
      expect(store.data('d').tokens).assertEqual('6K'); expect(store.data('q').accounts[0].week).assertEqual(70);
      now = new Date(2026, 11, 16, 0, 0).getTime();
      expect(store.data('d').status).assertEqual('unavailable'); expect(store.data('d').tokens).assertEqual('');
      expect(store.data('q').accounts.length).assertEqual(1);
    });
    it('today_local_beats_yesterday_global_without_losing_the_offline_quota', 0, async () => {
      const store = new UsageCardStore(new CardStorage(), async (): Promise<void> => {}, (): number => new Date(2026, 11, 15, 12).getTime());
      await store.setOwner('o', 1); store.register('d', '', 2, true); store.register('q');
      const old = snapshot(); old.scope = 'all'; old.days[0].date = '2026-12-14';
      await store.sync('o', 1, old, 'a', 'A'); expect(store.data('d').status).assertEqual('unavailable');
      const fresh = snapshot(); fresh.scope = 'local'; fresh.days[0].date = '2026-12-15'; fresh.days[0].tokens = [32]; fresh.sources = [];
      await store.sync('o', 1, fresh, 'b', 'B'); expect(store.data('d').tokens).assertEqual('32');
      expect(store.data('q').accounts.length).assertEqual(1);
    });
    it('rejects_late_first_reply_after_directory_or_presence_revocation', 0, async () => {
      const store = new UsageCardStore(new CardStorage(), async (): Promise<void> => {});
      await store.setOwner('o', 1); store.register('q');
      const started = store.beginRead(['a','b','c']);
      await store.reconcileDirectory('o', 1, new Set<string>(['b','c'])); await store.invalidateDevice('b');
      const results = new Map<string, UsageComputerState>();
      for (const id of ['a','b','c']) {
        const row = new UsageComputerState(); row.snapshot = snapshot(); row.snapshot.sources[0].name = id; results.set(id, row);
      }
      await store.syncComputers('o', 1, results, started);
      expect(store.data('q').accounts.length).assertEqual(1); expect(store.data('q').source1).assertEqual('c');
    });
    it('old_device_keys_removed_on_logout_and_bad_ledger_errors_are_async', 0, async () => {
      const storage = new CardStorage(); const store = new UsageCardStore(storage, async (): Promise<void> => {});
      storage.json = '{"version":1,"owner":"o","generation":1,"instances":[],"snapshots":[],"autoDeviceId":"old-pc","autoUnsupported":true}';
      await store.setOwner('', 2); expect(storage.json.includes('old-pc')).assertFalse(); expect(storage.json.includes('autoUnsupported')).assertFalse();
      storage.json = '{}'; let rejected = 0;
      await store.invalidateDevice('a').catch((): void => { rejected++; });
      await store.reconcileDirectory('o', 1, new Set<string>()).catch((): void => { rejected++; });
      expect(rejected).assertEqual(2);
    });
    it('republishes_same_snapshot_with_fresh_clock_and_clears_yesterday_at_midnight', 0, async () => {
      let now = new Date(2026, 11, 15, 23, 58).getTime();
      const publisher = new CardPublisher(), storage = new CardStorage();
      const store = new UsageCardStore(storage, (id: string, data: UsageCardData): Promise<void> => publisher.publish(id, data), (): number => now);
      await store.setOwner('owner', 1);
      expect(store.register('daily', 'pc', 2, true).publishedAt).assertEqual(now);
      const value = snapshot(); value.updatedAtMs = now; value.days[0].date = '2026-12-15';
      const zero = new UsageDay(), tiny = new UsageDay(); zero.tokens = [0]; tiny.tokens = [1];
      value.days.unshift(zero, tiny);
      await store.sync('owner', 1, value, 'pc', 'Computer');
      const saved = storage.json;
      expect(publisher.data[0].trend.join(',')).assertEqual('0,1,100');
      now += 60000; await store.publishAll();
      expect(publisher.data[1].publishedAt).assertEqual(now);
      expect(publisher.data[1].updatedAt).assertEqual(value.updatedAtMs);
      expect(publisher.data[1].tokens).assertEqual('6K');
      now += 60000; await store.publishAll();
      expect(publisher.data[2].publishedAt).assertEqual(now);
      expect(publisher.data[2].status).assertEqual('unavailable');
      expect(publisher.data[2].tokens).assertEqual(''); expect(publisher.data[2].trend.length).assertEqual(0);
      expect(storage.json).assertEqual(saved);
    });
    it('quota_countdown_projects_minutes_until_reset_then_waits', 0, async () => {
      let now = 2000;
      const publisher = new CardPublisher();
      const store = new UsageCardStore(new CardStorage(),
        (id: string, data: UsageCardData): Promise<void> => publisher.publish(id, data), (): number => now);
      await store.setOwner('owner', 1);
      store.register('quota', 'pc');
      const value = snapshot();
      value.sources[0].resetsAtMs = now + 61 * 60000;
      await store.sync('owner', 1, value, 'pc', 'Computer');
      expect(store.data('quota').accounts[0].resetMinutes).assertEqual(61);
      now = value.sources[0].resetsAtMs - 1;
      expect(store.data('quota').accounts[0].resetMinutes).assertEqual(1);
      now++;
      expect(store.data('quota').accounts[0].resetMinutes).assertEqual(0);
    });
    it('quota_order_hidden_priority_and_daily_series_are_isolated_per_form', 0, async () => {
      const publisher = new CardPublisher();
      const store = new UsageCardStore(new CardStorage(), (id: string, data: UsageCardData): Promise<void> => publisher.publish(id, data), (): number => new Date(2026, 11, 15, 12).getTime());
      await store.setOwner('owner', 1);
      store.register('quota', '', 4); store.register('daily', '', 3, true);
      const value = snapshot(); value.days[0].date = '2026-12-15'; value.sources[0].id = 'a';
      const other = snapshot().sources[0]; other.id = 'b'; other.name = 'B';
      value.sources.push(other);
      const earlier = new UsageDay(); earlier.tokens = [3000]; value.days.unshift(earlier);
      await store.sync('owner', 1, value, 'pc', 'Computer');
      await store.configureAccounts('quota', 'owner', ['remote:pc:b', 'remote:pc:b'], []);
      expect(store.data('quota').source1).assertEqual('B');
      expect(store.data('quota').accounts.length).assertEqual(2);
      expect(store.data('quota').dimension).assertEqual(4);
      await store.configureAccounts('quota', 'owner', ['remote:pc:b'], ['remote:pc:b']);
      expect(store.data('quota').source1).assertEqual('Subscription');
      expect(store.data('quota').accounts.length).assertEqual(1);
      await store.configureAccounts('quota', 'owner', ['remote:pc:b'], ['remote:pc:a', 'remote:pc:b']);
      expect(store.data('quota').source1).assertEqual('B');
      expect(store.data('daily').trend.join(',')).assertEqual('50,100');
      expect(store.data('daily').accounts.length).assertEqual(0);
      expect(store.data('daily').paid).assertEqual('$0.50');
    });
    it('late_snapshot_keeps_newer_values_and_unsupported_computer_can_recover', 0, async () => {
      const publisher = new CardPublisher();
      const store = new UsageCardStore(new CardStorage(), (id: string, data: UsageCardData): Promise<void> => publisher.publish(id, data));
      await store.setOwner('owner', 1); store.register('p', 'pc');
      const fresh = snapshot(); fresh.updatedAtMs = 3000;
      await store.sync('owner', 1, fresh, 'pc', 'New');
      await store.sync('owner', 1, snapshot(), 'pc', 'Old');
      expect(store.data('p').updatedAt).assertEqual(3000);
      const results = new Map<string, UsageComputerState>();
      const unsupported = new UsageComputerState(); unsupported.kind = 'update-desktop'; results.set('pc', unsupported);
      await store.syncComputers('owner', 1, results);
      expect(store.data('p').status).assertEqual('unsupported');
      await store.sync('owner', 1, fresh, 'pc', 'New');
      expect(store.data('p').status).assertEqual('snapshot');
      await store.setOwner('other', 2);
      expect(store.accountOptions('p', 'owner').length).assertEqual(0);
      store.remove('p');
      expect(store.refreshTargets().instances.length).assertEqual(0);
    });
    it('real_snapshot_projects_quota_reset_and_today_usage_without_credentials', 0, async () => {
      const publisher = new CardPublisher(), store = new UsageCardStore(new CardStorage(), (id: string, data: UsageCardData): Promise<void> => publisher.publish(id, data), (): number => 2000);
      await store.setOwner('owner', 1); store.register('form'); await store.sync('owner', 1, snapshot(), 'computer', 'My Computer');
      const data = store.data('form'); expect(data.source1).assertEqual('Subscription'); expect(data.value1).assertEqual('70%');
      expect(data.reset1).assertEqual('Tomorrow'); expect(data.tokens).assertEqual('6K'); expect(data.paid).assertEqual('$0.50'); expect(data.stale).assertFalse();
    });
    it('old_pinned_card_migrates_without_losing_account_preferences', 0, async () => {
      const storage = new CardStorage();
      storage.json = '{"version":1,"owner":"owner","generation":1,"instances":[{"formId":"q","owner":"owner","deviceId":"a","pinned":["share:b"]}],"snapshots":[]}';
      const store = new UsageCardStore(storage, async (): Promise<void> => {});
      for (const id of ['a', 'b']) {
        const value = snapshot(); value.sources[0].id = 'share:' + id; value.sources[0].name = id;
        await store.sync('owner', 1, value, id, id);
      }
      expect(store.target('q', 'owner')).assertEqual(''); expect(store.data('q').source1).assertEqual('b');
      expect(store.data('q').accounts.length).assertEqual(2);
    });
    it('same_owner_restart_resets_generation_fence_without_losing_merged_snapshot', 0, async () => {
      const storage = new CardStorage(), publisher = new CardPublisher();
      const publish = (id: string, data: UsageCardData): Promise<void> => publisher.publish(id, data);
      const first = new UsageCardStore(storage, publish, (): number => 2000);
      await first.setOwner('owner', 99); first.register('pinned', 'computer');
      await first.sync('owner', 99, snapshot(), 'computer', 'My Computer');
      const restarted = new UsageCardStore(storage, publish, (): number => 2000);
      await restarted.setOwner('owner', 1);
      expect(restarted.target('pinned', 'owner')).assertEqual('');
      expect(restarted.data('pinned').source1).assertEqual('Subscription');
      let rejected = false;
      try { await first.sync('owner', 99, snapshot(), 'other', 'Old request'); } catch { rejected = true; }
      expect(rejected).assertTrue(); expect(restarted.target('pinned', 'owner')).assertEqual('');
      await restarted.setOwner('', 2); await restarted.setOwner('owner', 3);
      expect(restarted.target('pinned', 'owner')).assertEqual(''); expect(restarted.data('pinned').source1).assertEqual('');
    });
    it('logout_and_old_owner_sync_cannot_restore_previous_quota', 0, async () => {
      const publisher = new CardPublisher(), store = new UsageCardStore(new CardStorage(), (id: string, data: UsageCardData): Promise<void> => publisher.publish(id, data));
      await store.setOwner('a', 1); store.register('form'); await store.sync('a', 1, snapshot(), 'computer', 'Private Computer');
      await store.setOwner('', 2); let stale = false;
      try { await store.sync('a', 1, snapshot(), 'computer', 'Private Computer'); } catch { stale = true; }
      expect(stale).assertTrue(); expect(store.data('form').status).assertEqual('signed-out'); expect(store.data('form').source1).assertEqual('');
      expect(publisher.data[publisher.data.length - 1].source1).assertEqual(''); expect(store.target('form', 'a') === null).assertTrue();
    });
    it('isolates_stale_sources_and_ages_daily_by_generation_independently_of_quota', 0, async () => {
      const now = new Date(2026, 11, 15, 12).getTime();
      const storage = new CardStorage();
      const store = new UsageCardStore(storage, async (): Promise<void> => {}, (): number => now);
      await store.setOwner('owner', 1); store.register('quota'); store.register('daily', '', 2, true);
      const value = snapshot(); value.days[0].date = '2026-12-15'; value.generatedAtMs = now;
      const expired = snapshot().sources[0]; expired.stale = true;
      const balance = new UsageSource(); balance.kind = 'balance'; balance.stale = true;
      value.sources.push(expired, balance); value.updatedAtMs = now - 60 * 60 * 1000;
      await store.sync('owner', 1, value, 'pc', 'PC');
      expect(store.data('quota').stale).assertTrue(); expect(store.data('daily').stale).assertFalse();
      expect(store.data('daily').updatedAt).assertEqual(now);
      value.updatedAtMs = now; await store.sync('owner', 1, value, 'pc', 'PC');
      expect(store.data('quota').accounts.length).assertEqual(1);
      expect(store.data('quota').stale).assertFalse(); expect(store.data('daily').stale).assertFalse();
      storage.json = storage.json.replace('"stale":false', '"stale":true');
      expect(store.data('quota').stale).assertFalse(); expect(store.data('daily').stale).assertFalse();
    });
    it('system_refresh_recomputes_age_from_cache_and_removal_cleans_form_reference', 0, async () => {
      let now = 1000; const publisher = new CardPublisher();
      const store = new UsageCardStore(new CardStorage(), (id: string, data: UsageCardData): Promise<void> => publisher.publish(id, data), (): number => now);
      await store.setOwner('owner', 1); store.register('form'); await store.sync('owner', 1, snapshot(), 'computer', 'Computer');
      for (const minutes of [16, 20, 30, 40]) {
        now = 1000 + minutes * 60 * 1000; await store.publishAll();
        expect(publisher.data[publisher.data.length - 1].stale).assertFalse();
      }
      now++; await store.publishAll(); expect(publisher.data[publisher.data.length - 1].stale).assertTrue();
      store.remove('form'); expect(store.target('form', 'owner') === null).assertTrue(); expect(store.data('form').source1).assertEqual('');
    });
    it('logout_publication_follows_an_inflight_old_snapshot_and_finishes_blank', 0, async () => {
      const published: UsageCardData[] = []; let resume: () => void = (): void => {};
      const store = new UsageCardStore(new CardStorage(), async (_id: string, data: UsageCardData): Promise<void> => {
        if (data.status === 'snapshot') await new Promise<void>((resolve) => { resume = resolve; });
        published.push(data);
      });
      await store.setOwner('owner', 1); store.register('form');
      const syncing = store.sync('owner', 1, snapshot(), 'computer', 'Private');
      await Promise.resolve(); const logout = store.setOwner('', 2); resume(); await Promise.all([syncing, logout]);
      expect(published[published.length - 1].status).assertEqual('signed-out');
      expect(published[published.length - 1].source1).assertEqual('');
    });
    it('one_unavailable_form_does_not_block_other_forms_or_logout_publication', 0, async () => {
      const published: string[] = [];
      const store = new UsageCardStore(new CardStorage(), async (id: string, data: UsageCardData): Promise<void> => {
        if (id === 'deleted') throw new Error('FORM_REMOVED'); published.push(data.status);
      });
      await store.setOwner('owner', 1); store.register('deleted'); store.register('visible');
      await store.sync('owner', 1, snapshot(), 'computer', 'Computer');
      expect(published[published.length - 1]).assertEqual('snapshot');
      expect(store.failedPublications()[0]).assertEqual('deleted');
      await store.setOwner('', 2); expect(published[published.length - 1]).assertEqual('signed-out');
      expect(store.data('visible').source1).assertEqual('');
    });
    it('owner_ledger_write_failure_is_not_swallowed_as_a_form_publication_error', 0, async () => {
      const storage = new CardStorage(), publisher = new CardPublisher();
      const store = new UsageCardStore(storage, (id: string, data: UsageCardData): Promise<void> => publisher.publish(id, data));
      await store.setOwner('owner', 1); storage.failWrite = true; let failure = '';
      try { await store.setOwner('', 2); } catch (error) { failure = String(error); }
      expect(failure.includes('DISK_FAILURE')).assertTrue();
    });
    // Unit: the real ledger distinguishes widget publications with two forms on one computer.
    it('same_local_id_independent_settings_and_visible_oldest_age_until_directory_removal', 0, async () => {
      const now = 7200000;
      const store = new UsageCardStore(new CardStorage(), async (): Promise<void> => {}, (): number => now);
      await store.setOwner('owner', 1); store.register('q');
      for (const id of ['a', 'b']) {
        const value = snapshot(); value.sources[0].id = 'local'; value.sources[0].name = id;
        value.updatedAtMs = id === 'a' ? 1000 : now;
        await store.sync('owner', 1, value, id, id);
      }
      const rows = store.accountOptions('q', 'owner'); expect(rows.length).assertEqual(2);
      expect(rows[0].id === rows[1].id).assertFalse(); expect(store.data('q').stale).assertTrue();
      await store.configureAccounts('q', 'owner', [rows[1].id], [rows[0].id]);
      expect(store.data('q').source1).assertEqual('b'); expect(store.data('q').stale).assertFalse();
      await store.reconcileDirectory('other', 1, new Set<string>()); expect(store.accountOptions('q','owner').length).assertEqual(2);
      await store.reconcileDirectory('owner', 1, new Set<string>(['b'])); expect(store.accountOptions('q','owner').length).assertEqual(1);
    });
    it('offline_retains_rows_while_successful_empty_clears_only_that_computer', 0, async () => {
      const store = new UsageCardStore(new CardStorage(), async (): Promise<void> => {});
      await store.setOwner('owner', 1); store.register('q');
      const a = snapshot(); a.sources[0].id = 'x';
      const b = snapshot(); b.sources[0].id = 'remote:a:x';
      await store.sync('owner', 1, a, 'a', 'A'); await store.sync('owner', 1, b, 'b', 'B');
      expect(store.data('q').accounts.length).assertEqual(1);
      const empty = snapshot(); empty.sources = [];
      await store.sync('owner', 1, empty, 'b', 'B'); expect(store.data('q').accounts.length).assertEqual(1);
      await store.sync('owner', 1, empty, 'a', 'A'); expect(store.data('q').accounts.length).assertEqual(0);
    });
    it('revoked_computer_projection_is_removed_without_affecting_other_form', 0, async () => {
      const publisher = new CardPublisher(), store = new UsageCardStore(new CardStorage(), (id: string, data: UsageCardData): Promise<void> => publisher.publish(id, data));
      await store.setOwner('owner', 1); store.register('a', 'a'); store.register('b', 'b');
      await store.sync('owner', 1, snapshot(), 'a', 'A'); await store.sync('owner', 1, snapshot(), 'b', 'B');
      await store.invalidateDevice('a'); expect(store.data('a').accounts.length).assertEqual(1); expect(store.data('b').accounts.length).assertEqual(1);
    });
  });
}
