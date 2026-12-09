import { describe, expect, it } from '@ohos/hypium';
import { DlError } from '../main/ets/core/device-link/DlProtocol';
import { taskReadCanReplay } from '../main/ets/core/tasks/TaskReadState';
import { parseSession } from '../main/ets/core/tasks/TaskModels';
import { TeammateRosterEntry } from '../main/ets/core/tasks/TeammateRoster';
import { homePartnerWorkspace, homeTeammateKey, TaskListEntry } from '../main/ets/pages/TaskListPresentation';
import { buildPermissionDecision, providerShareTrustLabel } from '../main/ets/core/interactions/InteractionPresentation';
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

    it('keeps transport errors replayable but never schedules a permanent denial', 0, (): void => {
      expect(taskReadCanReplay(new DlError('LINK_NOT_OPEN', 'read superseded'))).assertTrue();
      expect(taskReadCanReplay(new DlError('ACCESS_REVOKED', 'was DEVICE_OFFLINE'))).assertFalse();
      expect(taskReadCanReplay(new Error('[DEVICE_UNRESPONSIVE] INVOKE_TIMEOUT'))).assertFalse();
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
