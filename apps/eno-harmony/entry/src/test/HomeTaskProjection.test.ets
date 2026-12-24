import { wallpaperKey, parseWall } from '../main/ets/core/settings/WallpaperStore';
import { homeCloudRows } from '../main/ets/core/chat/ChatListPresentation';
import { ChatActor } from '../main/ets/core/chat/ChatModels';
import { GroupPlan, GroupStep, nextPlanAction } from '../main/ets/core/chat/groupCards';
import { HostCard, privateTasks, planAllowed } from '../main/ets/core/chat/HostCards';
import { ChatResource } from '../main/ets/core/chat/ChatResourceAdapter';
import { Candidate, groupCandidates, importConfirmation } from '../main/ets/core/tasks/ImportStore';
import { ImportItem, toggleCompanionImportEntries } from '../main/ets/core/tasks/importActions';
import { AutoRunTiming, inboxAutomationFacts } from '../main/ets/core/scheduler/automationPortable';
import { projectAliasComparisonKey } from '../main/ets/core/tasks/homeActions';
import { snapshotInboxPolicy, SessionLiveActivity } from '../main/ets/core/tasks/TaskStore';
import { describe, expect, it } from '@ohos/hypium';
import { resolveTaskRightStatus, TaskListEntry, taskVisibleInTaskList } from '../main/ets/pages/TaskListPresentation';
import { homeCreatorDevice, homeCost, homeFollowers, homeMatches, inboxAutoRunWakeAt, inboxGroup, InboxRow, inboxRows, inboxSections, InboxSignals, movePin, orderedPins,
  homeProjectChoices, homeTitleOnly, snoozeUntil, toggleHomeOption } from '../main/ets/pages/HomeTaskProjection';
import { parseSession, RemoteSession } from '../main/ets/core/tasks/TaskModels';
import { TeammateRosterEntry } from '../main/ets/core/tasks/TeammateRoster';
import { scopedHomeFilters, parseTaskListPreferences, serializeTaskListPreferences } from '../main/ets/core/tasks/TaskListPreferenceStore';

import { OrcaQuestionRow, projectOrcaQuestions } from '../main/ets/core/tasks/TaskOrcaVisibility';
import { filterTaskSearchPage, listTaskSearchProjects, searchCachedTaskSessions, TaskSearchOrigin,
  TaskSearchPage, TaskSearchRequest, TaskSearchResult } from '../main/ets/core/tasks/TaskSearchStore';

function orcaRow(device: string, raw: string): OrcaQuestionRow {
  const row = new OrcaQuestionRow();
  row.session = parseSession(JSON.parse(raw) as Record<string, Object>);
  row.deviceId = device;
  row.key = device + ':' + row.session.id;
  return row;
}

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
    it('routes remote Worker questions to a reachable Lead and shows the Worker when the Lead is filtered out', 0, (): void => {
      const lead = orcaRow('desk-a', '{"id":"lead","orcaRole":"lead","canonicalDeviceId":"alias-a"}');
      const worker = orcaRow('desk-b', '{"id":"w","orcaHasPendingQuestion":true,"orcaRemoteLead":{"leadDeviceId":"alias-a","leadSessionId":"lead"}}');
      let questions = projectOrcaQuestions([lead, worker], (): boolean => true);
      expect(taskVisibleInTaskList(worker.session, false, questions.visibleWorkers.has(worker.key))).assertFalse();
      expect(questions.pendingCounts.get(lead.key)).assertEqual(1);
      expect(questions.workerTargets.get(lead.key)).assertEqual(worker.key);
      const signals = new InboxSignals();
      signals.status = resolveTaskRightStatus('', false, questions.pendingCounts.get(lead.key) ?? 0, false);
      expect(inboxGroup(lead.session, signals, 0)).assertEqual('pending');

      questions = projectOrcaQuestions([lead, worker], (): boolean => false);
      signals.visibleWorker = questions.visibleWorkers.has(worker.key);
      signals.status = resolveTaskRightStatus('', false, questions.pendingCounts.get(worker.key) ?? 0, false);
      expect(taskVisibleInTaskList(worker.session, false, signals.visibleWorker)).assertTrue();
      expect(inboxGroup(worker.session, signals, 0)).assertEqual('pending');
      expect(questions.pendingCounts.has(lead.key)).assertFalse();
      worker.pendingKnown = true;
      expect(projectOrcaQuestions([lead, worker], (): boolean => false).visibleWorkers.has(worker.key)).assertFalse();
    });

    it('surfaces remote Worker permission, review, handoff and unhandled errors directly', 0, (): void => {
      const worker = orcaRow('desk-b', '{"id":"w","orcaHasPendingQuestion":false,"orcaRemoteLead":{"leadDeviceId":"desk-a","leadSessionId":"lead"}}');
      const lead = orcaRow('desk-a', '{"id":"lead","orcaRole":"lead"}');
      for (const kind of ['permission', 'plan_review', 'input_handoff']) {
        worker.pendingKinds = [kind];
        expect(projectOrcaQuestions([lead, worker], (): boolean => true).visibleWorkers.has(worker.key)).assertTrue();
      }
      worker.pendingKinds = [];
      worker.phase = 'error';
      worker.errorAttention = true;
      expect(projectOrcaQuestions([lead, worker], (): boolean => true).visibleWorkers.has(worker.key)).assertTrue();
      worker.errorAttention = false;
      expect(projectOrcaQuestions([lead, worker], (): boolean => true).visibleWorkers.has(worker.key)).assertFalse();
    });

    it('excludes active Workers from search and project counts while honoring archived and released scopes', 0, (): void => {
      const remote = orcaRow('pc', '{"id":"remote","orcaRemoteLead":{"leadDeviceId":"lead-pc","leadSessionId":"lead"}}').session;
      const released = orcaRow('pc', '{"id":"released","orcaRemoteLead":{"leadDeviceId":"lead-pc","leadSessionId":"lead","releasedAt":0}}').session;
      const archived = orcaRow('pc', '{"id":"archived","status":"archived","orcaRole":"worker"}').session;
      const sessions: RemoteSession[] = [remote, released, archived];
      const origin = new TaskSearchOrigin();
      origin.deviceId = 'pc';
      const request = new TaskSearchRequest();
      request.query = 'needle';
      for (const session of sessions) {
        session.title = 'needle';
        session.workingDir = '/project';
      }
      expect(listTaskSearchProjects('pc', '', sessions).length).assertEqual(0);
      expect(searchCachedTaskSessions(origin, request, sessions).results.length).assertEqual(2);
      request.filters.status = 'archived';
      expect(searchCachedTaskSessions(origin, request, sessions).results[0]?.session.id).assertEqual('archived');
      request.filters.status = 'active';
      expect(searchCachedTaskSessions(origin, request, sessions).results.length).assertEqual(0);

      const indexed = new TaskSearchPage();
      const result = new TaskSearchResult();
      result.session.id = remote.id;
      result.session.status = 'active';
      indexed.results.push(result);
      request.filters.status = 'all';
      expect(filterTaskSearchPage(indexed, request, sessions).results.length).assertEqual(0);
    });

    it('uses the current host and replaces a cloud placeholder only with its real conversation', 0, (): void => {
      const actor: ChatActor = { id: 'a', externalId: 'b', kind: 'bot', name: 'Twin', homeDeviceId: 'new' };
      const old = new TeammateRosterEntry();
      old.id = 'b';
      old.deviceId = 'old';
      expect(homeCloudRows([old], [actor])[0].cloudActorId).assertEqual('a');
      old.deviceId = 'new';
      expect(homeCloudRows([old], [actor]).length).assertEqual(1);
      expect(homeCloudRows([old], [actor])[0].cloudActorId).assertEqual('');
    });
    it('separates remote wallpapers and recovers damaged choices', 0, (): void => {
      expect(wallpaperKey('b', 'd')).assertEqual('remote:d:b');
      expect(wallpaperKey('b', 'd', true)).assertEqual('b');
      expect(wallpaperKey('__proto__')).assertEqual('');
      expect(parseWall('{', true).selected).assertEqual('follow');
      expect(parseWall('{}', false).selected).assertEqual('none');
    });
    it('uses strict import thresholds and lists dialogue last', 0, (): void => {
      const item = JSON.parse('{"title":"One","group":"dialogue","groupName":"","sizeBytes":1073741824}') as Candidate;
      const other = JSON.parse('{"title":"Two","group":"p","groupName":"App","sizeBytes":1}') as Candidate;
      expect(importConfirmation([item])).assertFalse();
      expect(importConfirmation([item, other])).assertTrue();
      expect(importConfirmation(new Array<Candidate>(50).fill(other))).assertFalse();
      expect(importConfirmation(new Array<Candidate>(51).fill(other))).assertTrue();
      expect(groupCandidates([item, other], '')[0].id).assertEqual('p');
      expect(groupCandidates([item, other], 'APP').length).assertEqual(1);
    });
    it('clears mutually exclusive imports when changing a selection', 0, (): void => {
      const items = JSON.parse('[{"id":"a"},{"id":"b","exclusiveWith":["a"]}]') as ImportItem[];
      expect(toggleCompanionImportEntries(items, ['a'], ['b'], true).join(',')).assertEqual('b');
    });
    it('prevents historical plan edits and skips only eligible queued turns', 0, (): void => {
      const resource = JSON.parse('{"blocks":[{"primitive":"bot-group-chat","data":{"openPlan":{"id":"p"}}}],"actions":[{"id":"plan-edit"}]}') as ChatResource;
      const step: GroupStep = { position: 0, status: 'running', botId: 'b', botName: 'B', task: '', executionStatus: 'queued', executionId: 'e', canStop: true };
      const plan: GroupPlan = { id: 'p', status: 'running', kind: 'talk', steps: [step], currentStep: 0, canManage: true };
      expect(planAllowed(resource, plan, 'skip', step)).assertTrue();
      plan.id = 'old';
      expect(planAllowed(resource, plan, 'skip', step)).assertFalse();
      plan.status = 'waiting';
      step.status = 'failed';
      expect(nextPlanAction(plan)).assertEqual('retry');
    });
    it('does not expose private task references from other groups or duplicate public cards', 0, (): void => {
      const card = JSON.parse('{"liveTask":{"taskId":"x"},"process":{"groupId":"g","startedTasks":[{"taskId":"x"},{"taskId":"y"}]}}') as HostCard;
      expect(privateTasks(card, 'other').length).assertEqual(0);
      expect(privateTasks(card, 'g')[0].taskId).assertEqual('y');
    });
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
    it('defaults to a preview and separates list, inbox and pinned display preferences', 0, (): void => {
      const tasks = toggleHomeOption([], 'info:text');
      expect(homeTitleOnly([], true, false, 'list')).assertFalse();
      expect(homeTitleOnly(tasks, false, false, 'list')).assertTrue();
      expect(homeTitleOnly(tasks, false, true, 'card')).assertFalse();
      expect(homeTitleOnly(tasks, true, true, 'card')).assertTrue();
      expect(homeTitleOnly(toggleHomeOption(tasks, 'info:text'), false, false, 'list')).assertFalse();
    });

    it('shows the first six projects until expanded', 0, (): void => {
      const rows = ['a', 'b', 'c', 'd', 'e', 'f', 'g'];
      expect(homeProjectChoices(rows, false).join()).assertEqual('a,b,c,d,e,f');
      expect(homeProjectChoices(rows, true).join()).assertEqual(rows.join());
    });

    it('expires snoozes after user input, orders by latest activity, and puts archive first', 0, (): void => {
      const a = row('a', '2026-01-03');
      const b = row('b', '2026-01-01');
      a.session.snoozedUntil = '9999-12-31T23:59:59.999Z';
      b.session.snoozedUntil = '2026-01-06';
      const signals = new InboxSignals();
      signals.status = 'waiting';
      const groups = inboxSections([a, b], 0, () => signals);
      expect(groups[2].rows[0].key).assertEqual('pc:a');
      expect(inboxGroup(b.session, signals, Date.parse('2026-01-06'))).assertEqual('pending');
      a.session.snoozedAt = '2026-01-01';
      a.session.userSendAt = '2026-01-02';
      expect(snoozeUntil(a.session)).assertEqual(0);
      b.session.status = 'archived';
      expect(inboxGroup(b.session, signals, 0)).assertEqual('archived');
    });
    it('hides only the completing pending row and keeps closed sections as headers', 0, (): void => {
      const done = row('c', '2026-01-01');
      done.session.status = 'archived';
      const sections = inboxSections([row('a', '2026-01-03'), row('b', '2026-01-02'), done], 0, () => new InboxSignals());
      const shape = (completing: string[]): string =>
        inboxRows(sections, ['working', 'snoozed', 'archived'], completing, true)
          .map((item: InboxRow): string => item.kind === 'task' ? item.entry.key : item.kind + item.section.rows.length).join();
      expect(shape([])).assertEqual('header2,pc:a,pc:b,header0,header0,header1');
      expect(shape(['pc:a'])).assertEqual('header1,pc:b,header0,header0,header1');
      expect(shape(['pc:a', 'pc:b'])).assertEqual('header0,empty0,header0,header0,header1');
      expect(shape([])).assertEqual('header2,pc:a,pc:b,header0,header0,header1');
    });
    it('keeps a delivery with a run ten minutes away in working through the start grace period', 0, (): void => {
      const delivered = Date.parse('2026-01-03T00:00:00Z');
      const next = delivered + 600000;
      const entry = row('a', new Date(delivered).toISOString());
      const signals = new InboxSignals();
      signals.status = 'done';
      const timing: AutoRunTiming = { nextFireAt: next };
      signals.automation = { failed: false, autoRuns: [timing] };
      expect(inboxAutoRunWakeAt(entry.session, signals)).assertEqual(next + 60000);
      const held = inboxSections([entry], next + 59999, () => signals);
      expect(held[0].rows.length).assertEqual(0);
      expect(held[1].rows[0].key).assertEqual(entry.key);
      const expired = inboxSections([entry], next + 60000, () => signals);
      expect(expired[0].rows[0].key).assertEqual(entry.key);
      expect(expired[1].rows.length).assertEqual(0);
      signals.automation.autoRuns[0].nextFireAt++;
      expect(inboxGroup(entry.session, signals, delivered)).assertEqual('pending');
    });
    it('puts questions, failed runs and explicit notification in pending without waiting for the scheduled run', 0, (): void => {
      const delivered = Date.parse('2026-01-03T00:00:00Z');
      const entry = row('a', new Date(delivered).toISOString());
      const signals = new InboxSignals();
      const timing: AutoRunTiming = { nextFireAt: delivered + 300000 };
      signals.automation = { failed: false, autoRuns: [timing] };
      signals.status = 'waiting';
      expect(inboxGroup(entry.session, signals, delivered)).assertEqual('pending');
      signals.status = 'error';
      expect(inboxGroup(entry.session, signals, delivered)).assertEqual('pending');
      signals.status = 'done'; signals.policy = 'notify';
      expect(inboxGroup(entry.session, signals, delivered)).assertEqual('pending');
    });
    it('excludes an unrecovered compact run by schedule ID even without a session ID', 0, (): void => {
      const delivered = Date.parse('2026-01-03T00:00:00Z');
      const entry = row('a', new Date(delivered).toISOString());
      const signals = new InboxSignals();
      signals.status = 'done';
      const timed: Record<string, Object> = { 'id': 'timed', 'status': 'active', 'targetSessionId': 'a',
        'nextFireAt': delivered + 300000 };
      const manual: Record<string, Object> = { 'id': 'manual', 'status': 'active', 'manual': true,
        'targetSessionId': 'a', 'nextFireAt': delivered + 300000 };
      const schedules: Record<string, Object>[] = [timed, manual];
      const failure: Record<string, Object> = { 'runId': 'bad', 'scheduleId': 'timed', 'status': 'failed', 'firedAt': delivered - 2000 };
      signals.automation = inboxAutomationFacts(schedules, [failure]).get(entry.session.id);
      expect(signals.automation?.autoRuns.length).assertEqual(0);
      expect(inboxGroup(entry.session, signals, delivered)).assertEqual('pending');
      expect(signals.automation?.failed).assertTrue();
      signals.following = true;
      signals.status = 'time';
      entry.session.inboxHandledAt = entry.session.lastActivityAt;
      expect(inboxGroup(entry.session, signals, delivered)).assertEqual('working');
      signals.status = 'done';
      const recovered: Record<string, Object> = { 'runId': 'good', 'scheduleId': 'timed', 'status': 'success', 'firedAt': delivered - 1000 };
      signals.automation = inboxAutomationFacts(schedules, [failure, recovered]).get(entry.session.id);
      expect(signals.automation?.autoRuns.length).assertEqual(1);
      expect(inboxGroup(entry.session, signals, delivered)).assertEqual('working');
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
