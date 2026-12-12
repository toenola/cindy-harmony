import { projectAliasComparisonKey } from '../main/ets/core/tasks/homeActions';
import { snapshotInboxPolicy, SessionLiveActivity } from '../main/ets/core/tasks/TaskStore';
import { describe, expect, it } from '@ohos/hypium';
import { TaskListEntry } from '../main/ets/pages/TaskListPresentation';
import { homeCreatorDevice, homeCost, homeFollowers, homeMatches, inboxGroup, inboxSections, InboxSignals, movePin, orderedPins,
  snoozeUntil, toggleHomeOption } from '../main/ets/pages/HomeTaskProjection';
import { parseSession } from '../main/ets/core/tasks/TaskModels';
import { TeammateRosterEntry } from '../main/ets/core/tasks/TeammateRoster';
import { scopedHomeFilters, parseTaskListPreferences, serializeTaskListPreferences } from '../main/ets/core/tasks/TaskListPreferenceStore';

function row(id: string, date: string): TaskListEntry {
  const entry = new TaskListEntry();
  entry.key = 'pc:' + id;
  entry.deviceId = 'pc';
  entry.session.id = id;
  entry.session.lastActivityAt = date;
  return entry;
}

export default function homeTaskProjectionTests(): void {
  describe('HomeTaskProjection', (): void => {
    it('isolates host filter choices across accounts and discards damaged pin maps', 0, (): void => {
      const prefs = parseTaskListPreferences('{"filterOwner":"a","pinnedOrders":[["x"]]}');
      expect(Object.keys(prefs.pinnedOrders).length).assertEqual(0);
      const keys = ['info:cost', 'project:p', 'partner:none', 'partner:abc', 'plugin:id:xyz', 'days:3'];
      expect(scopedHomeFilters(keys, prefs.filterOwner, 'a').length).assertEqual(6);
      expect(scopedHomeFilters(keys, prefs.filterOwner, 'b').join(',')).assertEqual('info:cost,partner:none,days:3');
    });
    it('compares muted Windows projects without changing remote path case', 0, (): void => {
      expect(projectAliasComparisonKey('local:C:\\App\\', 'win32')).assertEqual('local:c:/app');
      expect(projectAliasComparisonKey('remote:PC:/App/', 'win32')).assertEqual('remote:PC:/App');
    });
    it('uses the local teammate source and hides it even before roster load', 0, (): void => {
      const entry = row('a', '2026-01-01');
      entry.session = parseSession(JSON.parse('{"id":"a","taskTeammate":{"id":"bot"},"createdBySession":{"deviceId":"elsewhere","sessionId":"b","botId":"other"},"pluginSession":{"instanceId":"p","name":"Plugin"}}'));
      expect(homeCreatorDevice(entry)).assertEqual('pc');
      expect(homeMatches(entry, ['partner:none'], 0, '', 'time')).assertFalse();
      expect(entry.session.pluginSessionName).assertEqual('Plugin');
    });
    it('keeps the policy of a completed turn but clears it for a different completion', 0, (): void => {
      const activity = new SessionLiveActivity();
      activity.phase = 'completed'; activity.completionToken = 'old'; activity.turnInboxPolicy = 'silent';
      expect(snapshotInboxPolicy('completed', 'old', '', activity)).assertEqual('silent');
      expect(snapshotInboxPolicy('completed', 'next', '', activity)).assertEqual('');
      expect(snapshotInboxPolicy('completed', 'next', 'notify', activity)).assertEqual('notify');
      expect(snapshotInboxPolicy('running', '', '', activity)).assertEqual('');
    });
    it('distinguishes an absent handled marker from explicit null and reopens a pin after new activity', 0, (): void => {
      const raw: Record<string, Object> = JSON.parse('{"pinnedAt":"2026-01-01","lastActivityAt":"2026-01-02"}');
      const signals = new InboxSignals();
      expect(inboxGroup(parseSession(raw), signals, 0)).assertEqual('');
      const session = parseSession(JSON.parse('{"pinnedAt":"2026-01-01","inboxHandledAt":null,"lastActivityAt":"2026-01-02"}'));
      expect(inboxGroup(session, signals, 0)).assertEqual('pending');
      session.inboxHandledAt = session.lastActivityAt;
      signals.following = true;
      expect(inboxGroup(session, signals, 0)).assertEqual('working');
      session.lastActivityAt = '2026-02-02';
      expect(inboxGroup(session, signals, 0)).assertEqual('pending');
    });
    it('expires snoozes after user input, orders timed before indefinite, and puts archive first', 0, (): void => {
      const a = row('a', '2026-01-03');
      const b = row('b', '2026-01-01');
      a.session.snoozedUntil = '9999-12-31T23:59:59.999Z';
      b.session.snoozedUntil = '2026-01-06';
      const signals = new InboxSignals();
      signals.status = 'waiting';
      const groups = inboxSections([a, b], 0, () => signals);
      expect(groups[2].rows[0].key).assertEqual('pc:b');
      expect(inboxGroup(b.session, signals, Date.parse('2026-01-06'))).assertEqual('pending');
      a.session.snoozedAt = '2026-01-01';
      a.session.userSendAt = '2026-01-02';
      expect(snoozeUntil(a.session)).assertEqual(0);
      b.session.status = 'archived';
      expect(inboxGroup(b.session, signals, 0)).assertEqual('archived');
    });
    it('respects silent and explicit notification policies without hiding running tasks', 0, (): void => {
      const entry = row('a', '2026-01-03');
      const signals = new InboxSignals();
      signals.muted = true;
      expect(inboxGroup(entry.session, signals, 0)).assertEqual('');
      signals.policy = 'notify';
      expect(inboxGroup(entry.session, signals, 0)).assertEqual('pending');
      signals.policy = 'silent';
      signals.status = 'running';
      expect(inboxGroup(entry.session, signals, 0)).assertEqual('working');
    });
    it('filters pending child tasks separately from plugin pages and agents', 0, (): void => {
      const entry = row('a', '2026-01-03');
      entry.session = parseSession(JSON.parse('{"createdBySession":{"sessionId":"x"},"agentKind":"codex"}'));
      const filters = ['hide:created', 'agent:codex'];
      expect(homeMatches(entry, filters, 0, '', 'time')).assertFalse();
      expect(homeMatches(entry, filters, 0, '', 'error')).assertTrue();
      entry.session.source = 'plugin-page';
      entry.session.pluginInstanceId = 'p';
      expect(homeMatches(entry, filters, 0, '', 'waiting')).assertFalse();
      expect(homeMatches(entry, ['plugin:id:p'], 0, '', 'time')).assertTrue();
      expect(toggleHomeOption(['days:1', 'hide:im'], 'days:7').join()).assertEqual('hide:im,days:7');
    });
    it('formats CNY and legacy cost and retains shared visitors when hiding partners', 0, (): void => {
      const entry = row('task', '2026-01-03');
      entry.session = parseSession(JSON.parse('{"totalMoney":{"currency":"CNY","amount":1.25,"approximate":false,"kind":"actual-cost"}}'));
      expect(homeCost(entry.session)).assertEqual('¥1.25');
      entry.session.totalMoney = undefined;
      entry.session.totalCostUsd = 0.001;
      expect(homeCost(entry.session)).assertEqual('<$0.01');
      expect(homeMatches(entry, ['partner:none'], 0, 'partner', 'time', true)).assertTrue();
    });
    it('keeps independent preferences after migrating the previous partner switch', 0, (): void => {
      const settings = parseTaskListPreferences('{"hidePartnerTasks":true}');
      settings.inboxFilters = ['days:3'];
      settings.pinnedOrders['one'] = ['a', 'b'];
      const saved = parseTaskListPreferences(serializeTaskListPreferences(settings));
      expect(saved.taskFilters.join()).assertEqual('partner:none');
      expect(saved.inboxFilters.join()).assertEqual('days:3');
      expect(saved.pinnedOrders['one'].join()).assertEqual('a,b');
    });
    it('indexes followers by device and sorts their display names', 0, (): void => {
      const a = new TeammateRosterEntry();
      a.deviceId = 'pc';
      a.name = 'Z';
      a.followingSessionRefs = ['x'];
      const b = new TeammateRosterEntry();
      b.deviceId = 'pc';
      b.name = 'A';
      b.followingSessionRefs = ['x', 'other::x'];
      const index = homeFollowers([a, b]);
      expect(index.get('pc:x')?.[0].name).assertEqual('A');
      expect(index.get('other:x')?.length).assertEqual(1);
    });
    it('retains hidden pins across moves and forgets the previous rank after repinning', 0, (): void => {
      const a = row('a', '2026-01-03');
      const b = row('b', '2026-01-01');
      a.session.pinnedAt = '2026-01-02';
      b.session.pinnedAt = '2026-01-01';
      const order = movePin([a, b], ['pc:a\u00002026-01-02', 'hidden', 'pc:b\u00002026-01-01'], 0, 1);
      expect(order[1]).assertEqual('hidden');
      expect(orderedPins([a, b], order, 'manual')[0].key).assertEqual('pc:b');
      expect(orderedPins([a, b], order, 'activity')[0].key).assertEqual('pc:a');
      a.session.pinnedAt = '2026-01-05';
      expect(orderedPins([a, b], order, 'manual')[0].key).assertEqual('pc:a');
    });
  });
}
