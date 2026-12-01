import { describe, expect, it } from '@ohos/hypium';
import { DlOpenLinkOptions } from '../main/ets/core/device-link/DlClient';
import { EnvelopeKind, OWNER_CONTROLLER_CAPABILITIES, UNSENT_INPUTS_CAPABILITY }
  from '../main/ets/core/device-link/DlProtocol';
import { InputQueueStore } from '../main/ets/core/messages/InputQueueStore';
import { createSharedTaskGuestClient } from '../main/ets/core/shared-tasks/SharedTaskGuestClient';
import { recordOrEmpty } from '../main/ets/core/tasks/TaskModels';
import { LinkHarness } from './V132Link.test';
import { SharedRelay, target, ports } from './SharedTaskGuestClient.test';

function capabilities(payload: Object | undefined): Object[] {
  return recordOrEmpty(payload)['capabilities'] as Object[];
}

function advertised(payload: Object | undefined): Object[] {
  const args = recordOrEmpty(payload)['args'] as Object[];
  return capabilities(args[0]);
}

function retainedSnapshot(session: string): Object {
  const snapshot = JSON.parse('{"unsentInputs":[{"generation":"1","item":{"clientId":"held","text":"fixture",'
    + '"persistedContent":"fixture","model":"model","workingDir":"/fixture","createOpts":{},'
    + '"chatMessage":{"role":"user","createdAt":"2026-12-01T00:00:00Z"}}}]}') as Record<string, Object>;
  snapshot['sessionId'] = session;
  return snapshot;
}

// Unit #14119: exercise real transport frames and queue entry points. Prior tests did not combine
// the Owner rollout switch, a host that does not echo capabilities, and an independent shared link.
export default function controllerCapabilitiesTests(): void {
  describe('ControllerCapabilities', () => {
    it('owner_rollout_does_not_leak_into_guest_link_or_subscription', 0, async () => {
      for (const enabled of [false, true]) {
        const owner = new LinkHarness();
        const ownerCaps = OWNER_CONTROLLER_CAPABILITIES.filter((cap: string): boolean => cap !== UNSENT_INPUTS_CAPABILITY);
        if (enabled) ownerCaps.push(UNSENT_INPUTS_CAPABILITY);
        owner.options.subscriptionCapabilities = ownerCaps.slice();
        const ownerSocket = await owner.online();
        try {
          const openOptions = new DlOpenLinkOptions();
          openOptions.capabilities = ownerCaps.slice();
          const opened = owner.client.openLink('host', openOptions);
          const link = ownerSocket.sent.find(row => row.kind === EnvelopeKind.LINK_OPEN);
          if (!link) throw new Error('Missing Owner link-open');
          expect(capabilities(link.payload).includes(UNSENT_INPUTS_CAPABILITY)).assertEqual(enabled);
          const noCapabilities: Record<string, Object> = {};
          ownerSocket.receive(EnvelopeKind.LINK_ACCEPT, noCapabilities, link.id, 'host', 'controller');
          await opened;
          const subscribed = owner.client.subscribe('host', ['session:owner']);
          const request = ownerSocket.invocations()[0];
          ownerSocket.succeed(request);
          await subscribed;
          expect(advertised(request.payload).includes(UNSENT_INPUTS_CAPABILITY)).assertEqual(enabled);
          const relay = new SharedRelay();
          const guest = await createSharedTaskGuestClient(target(), 'member', ports(relay));
          const queue = new InputQueueStore();
          try {
            const guestLink = relay.sent.find((row: Record<string, Object>): boolean => row['kind'] === 'link-open');
            await guest.routing.subscribeTopics(['session:task']);
            const subscriptions = relay.sent.filter((row: Record<string, Object>): boolean =>
              recordOrEmpty(row['payload'])['channel'] === 'device-link:subscribe');
            expect(subscriptions.length).assertEqual(2);
            for (const list of [capabilities(guestLink?.['payload']), advertised(subscriptions[0]['payload']),
              advertised(subscriptions[1]['payload'])]) {
              expect(list.includes('maker-event-batch-v1')).assertTrue();
              expect(list.includes(UNSENT_INPUTS_CAPABILITY)).assertFalse();
              expect(list.includes('reliable-transport-v1')).assertFalse();
            }
            queue.attach(owner.client);
            queue.setUnsentScope((device: string): boolean => enabled && device === 'host');
            const guestPeer = guest.target.peer;
            queue.handleProjectionPush(retainedSnapshot('owner'), 'host');
            queue.handleProjectionPush(retainedSnapshot('task'), guestPeer);
            expect(queue.getBubbles('owner', 'host').some(row => row.phase === 'unsent')).assertEqual(enabled);
            expect(queue.getBubbles('task', guestPeer).length).assertEqual(0);
            const sends = ownerSocket.invocations().length;
            await queue.mutateUnsent(guestPeer, 'task', 'held', '1', 'retry');
            expect(ownerSocket.invocations().length).assertEqual(sends);
          } finally {
            queue.clearAll();
            guest.close();
          }
        } finally {
          owner.client.stop();
        }
      }
    });
  });
}
