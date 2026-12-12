import { describe, expect, it } from '@ohos/hypium';
import { TaskStore } from '../main/ets/core/tasks/TaskStore';
import { DlChannels, DlError } from '../main/ets/core/device-link/DlProtocol';
import { taskReadFailure, taskReadActivityMatches, taskReadSnapshotDecision, TaskReadDwell } from '../main/ets/core/tasks/TaskReadState';
import { parseSession, RemoteSession } from '../main/ets/core/tasks/TaskModels';
import { TeammateRosterEntry } from '../main/ets/core/tasks/TeammateRoster';
import { aggregatePartnerTaskStatus, resolvePartnerTaskStatus, homePartnerWorkspace, homeTeammateKey, partnerPanelRows, partnerNeedsAction, resolveTaskRightStatus, TaskRightStatusKind, partnerWorkspaceContains, taskEntriesForDeviceScope, TaskListEntry } from '../main/ets/pages/TaskListPresentation';
import { buildPermissionDecision, providerShareTrustLabel } from '../main/ets/core/interactions/InteractionPresentation';
import { projectIconColors, projectIconWithSelection } from '../main/ets/core/projects/ProjectIconPalette';
import { hostSupportsProjectIcon } from '../main/ets/core/projects/ProjectSymbolPaths';
import { SharedTaskFault, sharedTaskFailure } from '../main/ets/core/shared-tasks/SharedTaskModels';

export default function v151HomeTests(): void {
  describe('V151Home', (): void => {
    it('retains paused collaboration under its source device even with a duplicate partner id', 0, (): void => {
      const first = new TeammateRosterEntry();
      first.deviceId = 'first'; first.id = 'partner'; first.session.id = 'inbox';
      const second = new TeammateRosterEntry();
      second.deviceId = 'second'; second.id = 'partner'; second.session.id = 'inbox';
      const entry = new TaskListEntry();
      entry.deviceId = 'first'; entry.key = 'first:collab';
      const origin: Record<string, Object> = {};
      origin['sessionId'] = 'inbox'; origin['deviceId'] = 'second'; origin['botId'] = 'partner';
      const raw: Record<string, Object> = {};
      raw['id'] = 'collab'; raw['status'] = 'active'; raw['createdBySession'] = origin;
      entry.session = parseSession(raw);
      const groups = homePartnerWorkspace([entry], [first, second]);
      expect(groups.get(homeTeammateKey(second))?.[0].key).assertEqual('first:collab');
      expect(groups.has(homeTeammateKey(first))).assertFalse();
    });

    it('keeps both hosts in the partner workspace while the ordinary list is scoped to one', 0, (): void => {
      const roster: TeammateRosterEntry[] = [];
      const entries: TaskListEntry[] = [];
      for (const deviceId of ['first', 'second']) {
        const partner = new TeammateRosterEntry();
        partner.deviceId = deviceId; partner.id = 'partner'; partner.session.id = 'inbox';
        roster.push(partner);
        const task = new TaskListEntry();
        task.deviceId = deviceId;
        task.key = deviceId + ':collab';
        task.session.id = 'collab';
        task.session.status = 'active';
        task.session.taskTeammateId = partner.id;
        entries.push(task);
      }
      const archived = new TaskListEntry();
      archived.deviceId = 'second'; archived.key = 'second:archived';
      archived.session.id = 'archived'; archived.session.status = 'archived'; archived.session.taskTeammateId = 'partner';
      entries.push(archived);
      const scoped = taskEntriesForDeviceScope(entries, 'first');
      expect(scoped.map((entry: TaskListEntry): string => entry.key).join(',')).assertEqual('first:collab');
      const workspace = homePartnerWorkspace(entries, roster);
      expect(workspace.get(homeTeammateKey(roster[0]))?.[0].deviceId).assertEqual('first');
      expect(workspace.get(homeTeammateKey(roster[1]))?.[0].deviceId).assertEqual('second');
      expect(workspace.get(homeTeammateKey(roster[1]))?.length).assertEqual(1);
      expect(partnerWorkspaceContains(workspace, 'second', 'collab')).assertTrue();
      expect(partnerWorkspaceContains(workspace, 'first', 'missing')).assertFalse();
    });

    it('lists all unfinished collaborations across devices without a display cap', 0, (): void => {
      const entries: TaskListEntry[] = [];
      for (let i = 0; i < 27; i++) {
        const entry = new TaskListEntry();
        entry.deviceId = i % 2 === 0 ? 'first' : 'second';
        entry.session.id = i.toString();
        entry.key = entry.deviceId + ':' + entry.session.id;
        if (i === 26) entry.session.status = 'archived';
        entries.push(entry);
      }
      const rows = partnerPanelRows('owner', entries, (entry: TaskListEntry): TaskRightStatusKind =>
        entry.session.id === '25' ? 'done' : entry.session.id === '1' ? 'error' : 'running');
      expect(rows.length).assertEqual(25);
      expect(rows[0].deviceId).assertEqual('second');
      expect(rows[0].sessionId).assertEqual('1');
      expect(rows[0].status).assertEqual('error');
    });

    it('lights the partner avatar for authorization, replies and errors only', 0, (): void => {
      expect(partnerNeedsAction(resolveTaskRightStatus('', false, 1, true))).assertTrue();
      expect(partnerNeedsAction(resolveTaskRightStatus('needs-interaction', true, 0, false))).assertTrue();
      expect(partnerNeedsAction(resolveTaskRightStatus('error', true, 0, false))).assertTrue();
      expect(partnerNeedsAction(resolveTaskRightStatus('error', false, 0, false))).assertFalse();
      expect(partnerNeedsAction(resolveTaskRightStatus('running', false, 0, true))).assertFalse();
      expect(partnerNeedsAction(resolveTaskRightStatus('completed', true, 0, false))).assertFalse();
      expect(partnerNeedsAction(resolveTaskRightStatus('', false, 0, false))).assertFalse();
    });

    it('reconciles the same activity but never clears a newer completion after reconnect', 0, (): void => {
      expect(taskReadActivityMatches('completed', 'completed', 'old', 'new', 'same', 'same')).assertFalse();
      expect(taskReadActivityMatches('completed', 'completed', 'old', 'old', '', '')).assertTrue();
      expect(taskReadActivityMatches('completed', 'completed', '', '', 'old', 'new')).assertFalse();
      expect(taskReadActivityMatches('completed', 'completed', '', '', 'old', 'old')).assertTrue();
      expect(taskReadActivityMatches('completed', 'completed', 'old-push-token', '', 'old', 'old')).assertTrue();
    });

    it('waits for recovery after a circuit break and confirms unsupported reads only locally', 0, (): void => {
      expect(taskReadFailure(new DlError('LINK_NOT_OPEN', 'read superseded'))).assertEqual('replay');
      expect(taskReadFailure(new DlError('ACCESS_REVOKED', 'was DEVICE_OFFLINE'))).assertEqual('rollback');
      expect(taskReadFailure(new Error('[DEVICE_UNRESPONSIVE] INVOKE_TIMEOUT'))).assertEqual('replay');
      expect(taskReadFailure(new Error('[IPC_ERROR] [CHANNEL_NOT_ALLOWED]'))).assertEqual('confirm');
    });

    it('cancels a read before dwell and acknowledges each new visible completion once', 0, (): void => {
      const actions = new Map<number, () => void>();
      let id = 0;
      let cleared = 0;
      const dwell = new TaskReadDwell((action: () => void, ms: number): number => {
        expect(ms).assertEqual(200);
        actions.set(++id, action);
        return id;
      }, (timer: number): void => { actions.delete(timer); });
      const acknowledge = (): void => { cleared++; };
      const first = new Object();
      dwell.update(false, 'first', first, acknowledge);
      expect(actions.size).assertEqual(0);
      dwell.update(true, 'first', first, acknowledge);
      dwell.update(false, 'first', first, acknowledge);
      expect(actions.size).assertEqual(0);
      dwell.update(true, 'first', first, acknowledge);
      actions.get(id)?.(); actions.delete(id);
      dwell.update(true, 'first', first, acknowledge);
      expect(actions.size).assertEqual(0);
      dwell.update(true, 'first', new Object(), acknowledge);
      actions.get(id)?.();
      expect(cleared).assertEqual(2);
    });

    it('holds a legacy receipt while recovery metadata is unavailable', 0, (): void => {
      expect(taskReadSnapshotDecision('completed', 'completed', '', '', 'original', '', true, false)).assertEqual('hold');
      expect(taskReadSnapshotDecision('completed', 'completed', '', '', 'original', 'original', true, false)).assertEqual('verified');
      expect(taskReadSnapshotDecision('completed', 'completed', '', '', 'original', 'newer', true, false)).assertEqual('discard');
    });

    it('does not supersede an in-flight read when a routine snapshot lacks a token', 0, (): void => {
      expect(taskReadSnapshotDecision('completed', 'completed', '', '', 'original', '', false, false)).assertEqual('hold');
      expect(taskReadSnapshotDecision('completed', 'completed', 'old', 'new', '', '', false, false)).assertEqual('discard');
    });

    it('acknowledges once after each synchronized connection even without local attention', 0, (): void => {
      const actions = new Map<number, () => void>();
      let id = 0;
      let cleared = 0;
      const dwell = new TaskReadDwell((action: () => void, _ms: number): number => {
        actions.set(++id, action);
        return id;
      }, (timer: number): void => { actions.delete(timer); });
      const acknowledge = (): void => { cleared++; };
      dwell.update(true, 'first', null, acknowledge);
      actions.get(id)?.(); actions.delete(id);
      dwell.update(false, 'second', null, acknowledge);
      expect(actions.size).assertEqual(0);
      dwell.update(true, 'second', null, acknowledge);
      actions.get(id)?.(); actions.delete(id);
      dwell.update(true, 'second', null, acknowledge);
      expect(actions.size).assertEqual(0);
      expect(cleared).assertEqual(2);
    });

    it('uses the host version for the symbol and initials palettes', 0, (): void => {
      expect(projectIconColors(2, false).length).assertEqual(0);
      expect(projectIconColors(3, false).includes('red')).assertTrue();
      expect(projectIconColors(4, true).length).assertEqual(0);
      expect(projectIconColors(5, true).includes('red')).assertTrue();
    });

    it('keeps icon color across edits unless initials cannot use the selected gradient', 0, (): void => {
      expect(projectIconWithSelection('symbol', 'Folder', 'gradient-ocean', 11)).assertEqual('symbol:Folder:gradient-ocean');
      expect(projectIconWithSelection('text', 'XY', 'peach', 11)).assertEqual('text:XY:peach');
      expect(projectIconWithSelection('text', 'XY', 'gradient-ocean', 11)).assertEqual('text:XY');
    });

    it('surfaces activity from a collaboration when the partner conversation is quiet', 0, (): void => {
      expect(aggregatePartnerTaskStatus('time', ['running'])).assertEqual('running');
      expect(aggregatePartnerTaskStatus('time', ['running', 'error'])).assertEqual('error');
      expect(aggregatePartnerTaskStatus('error', ['waiting'])).assertEqual('waiting');
    });

    it('clears a read partner error on push without changing authorization priority', 0, (): void => {
      const store = new TaskStore();
      const deviceId = 'partner-device';
      const session = new RemoteSession();
      session.id = 'partner-task';
      store.upsertSession(deviceId, session);
      const raw: Record<string, Object> = {};
      raw['sessionId'] = session.id;
      raw['phase'] = 'error';
      raw['attention'] = true;
      store.handleSessionsPush(deviceId, DlChannels.SESSION_ACTIVITY, raw);
      const unread = store.getLiveActivity(session.id, deviceId);
      const status = resolvePartnerTaskStatus(unread?.phase ?? '', unread?.attention === true, 0, false);
      expect(status).assertEqual('error');
      expect(aggregatePartnerTaskStatus('time', [status])).assertEqual('error');
      expect(resolvePartnerTaskStatus(unread?.phase ?? '', unread?.attention === true, 1, false)).assertEqual('waiting');
      store.clearReadAttention(deviceId, session.id);
      raw['attention'] = false;
      store.handleSessionsPush(deviceId, DlChannels.SESSION_ACTIVITY, raw);
      const read = store.getLiveActivity(session.id, deviceId);
      const readStatus = resolvePartnerTaskStatus(read?.phase ?? '', read?.attention === true, 0, false);
      expect(read === null).assertTrue();
      expect(readStatus).assertEqual('time');
      expect(aggregatePartnerTaskStatus('time', [readStatus])).assertEqual('time');
    });

    it('only submits the explicit host-provided share-trust update', 0, (): void => {
      const metadata: Record<string, Object> = {};
      metadata['hostOwnedConfirmation'] = 'shared_provider_credential'; metadata['sharedProviderOwnerName'] = 'Alice';
      const update: Record<string, Object> = {};
      update['type'] = 'providerShareCredentialTrustShare'; update['destination'] = 'localSettings';
      const request: Record<string, Object> = {};
      request['metadata'] = metadata; request['suggestions'] = [update];
      expect(providerShareTrustLabel(request)).assertEqual('Alice');
      expect(buildPermissionDecision(request, 'allow-once')['permissionUpdates'] === undefined).assertTrue();
      expect(JSON.stringify(buildPermissionDecision(request, 'trust-share')['permissionUpdates'])).assertEqual(JSON.stringify([update]));
      update['extra'] = true;
      expect(providerShareTrustLabel(request)).assertEqual('');
    });

    it('does not send rich project icons to an old host or apply gradients to initials', 0, (): void => {
      expect(hostSupportsProjectIcon('symbol:Folder:peach', 10)).assertFalse();
      expect(hostSupportsProjectIcon('text:AB:peach', 11)).assertTrue();
      expect(hostSupportsProjectIcon('text:AB:gradient-sunset', 11)).assertFalse();
      expect(hostSupportsProjectIcon('symbol:Folder:gradient-sunset', 11)).assertTrue();
    });

    it('distinguishes a blocked legacy route and an incomplete encrypted identity', 0, (): void => {
      expect(sharedTaskFailure(new SharedTaskFault('AGENT_NET_SHARING_ROUTE_REQUIRED'))).assertEqual('legacy-blocked');
      expect(sharedTaskFailure(new SharedTaskFault('AGENT_NET_SHARING_MEMBER_UNAVAILABLE'))).assertEqual('agent-net-identity');
      expect(sharedTaskFailure(new SharedTaskFault('ACCESS_REVOKED'))).assertEqual('ended');
    });
  });
}
