import { recordSharedOwnerPresence, SharedCooldown, sharedRemoteRefusal } from '../main/ets/core/shared-tasks/SharedCooldown';
import { describe, expect, it } from '@ohos/hypium';
import { SharedTasksStore } from '../main/ets/core/shared-tasks/SharedTasksStore';
import { SharedTaskAccess } from '../main/ets/core/shared-tasks/SharedTaskAccess';
import { SharedTasksHost, SharedTaskRequest, SharedTaskHostCommand, SharedTaskInvitation, SharedTaskDetail,
  SharedTaskGuestTransport, SharedTaskSessionTarget, sharedTaskHostPeerKey, sharedTaskCan, SharedTaskFault, sharedTaskFailure, parseSharedTaskItem, parseSharedTaskDetail } from '../main/ets/core/shared-tasks/SharedTaskModels';
import { recordOrEmpty } from '../main/ets/core/tasks/TaskModels';

// Unit tier: production management and scoped access lifetimes. Existing content-export tests do
// not cover membership or guest transport. Minimal failure: one admission + one late result/revoke.
// In-memory ports; no real waits/I/O. Runtime budget <5s, awaiting Lead's serial verification.
function detail(): Object {
  return JSON.parse('{"sharedTaskId":"share","sessionId":"task","ownerAccountId":"owner","hostDeviceId":"host","title":"Shared task","revision":1,"status":"active","guests":[{"memberId":"member","accountId":"guest","version":1,"deviceIds":["phone"],"displayName":"Guest","joinedAt":1}]}') as Object;
}
function listing(): Object { const raw = JSON.parse('{"sharedTasks":[]}') as Record<string, Object>; const items: Object[] = [detail()]; raw['sharedTasks'] = items; return raw; }
class GuestTransport implements SharedTaskGuestTransport {
  target: SharedTaskSessionTarget = { sharedTaskId: 'share', sessionId: 'task', peer: sharedTaskHostPeerKey('share', 'host'),
    hostDeviceId: 'host', ownerAccountId: 'owner', title: 'Shared task', guest: true, transport: 'official-scoped' };
  closed: boolean = false;
  unsubscriptions: number = 0;
  notifyRevoked: () => void = (): void => {};
  finish: (value: Object) => void = (_value: Object): void => {};
  async invoke(_channel: string, _args: Object[]): Promise<Object | undefined> { return detail(); }
  subscribe(_listener: (channel: string, payload: Object) => void): () => void { return (): void => { this.unsubscriptions++; }; }
  async upload(_localUri: string, _name: string, _mime: string): Promise<string> { return 'shared-reference'; }
  fetch(_reference: string): Promise<Object | undefined> { return new Promise<Object>((resolve) => { this.finish = resolve; }); }
  onRevoked(listener: () => void): () => void { this.notifyRevoked = listener; return (): void => { this.notifyRevoked = (): void => {}; }; }
  close(): void { this.closed = true; }
}
class SharingHost implements SharedTasksHost {
  transport: GuestTransport = new GuestTransport();
  nextList: Object = listing();
  ownerCalls: number = 0;
  joinCalls: number = 0;
  revoked: string = '';
  ownerOpenError: string = '';
  async request(path: string, _options: SharedTaskRequest): Promise<Object | undefined> {
    if (this.revoked && path.endsWith('/' + this.revoked)) throw new SharedTaskFault('NOT_FOUND', 404);
    if (path.endsWith('/leave')) return JSON.parse('{"status":"left","memberId":"member"}') as Object;
    return path.endsWith('/share') ? detail() : this.nextList;
  }
  async ownerInvoke(_device: string, _command: SharedTaskHostCommand): Promise<Object | undefined> { this.ownerCalls++; return detail(); }
  parseInvitation(input: string): SharedTaskInvitation | null {
    if (input !== 'valid') return null;
    const result: SharedTaskInvitation = { kind: 'official', invitation: 'token', server: 'official', sharedTaskId: '' }; return result;
  }
  async join(_invitation: SharedTaskInvitation, _name: string, _current: () => boolean): Promise<Object | undefined> {
    this.joinCalls++; return JSON.parse('{"sharedTaskId":"share","memberId":"member","status":"joined","created":true}') as Object;
  }
  async openGuest(_detail: SharedTaskDetail): Promise<SharedTaskGuestTransport> { return this.transport; }
  async openOwner(_detail: SharedTaskDetail): Promise<void> {
    this.ownerCalls++;
    if (this.ownerOpenError) throw new Error(this.ownerOpenError);
  }
  invitationLink(_invitation: string, _detail: SharedTaskDetail): string { return 'invitation'; }
}
class CooldownHost extends SharingHost implements SharedTasksHost {
  calls: string[] = [];
  disabled: boolean = true;
  async ownerInvoke(device: string, command: SharedTaskHostCommand): Promise<Object | undefined> {
    this.calls.push(device + ':' + (command.action));
    if ((device === 'a' || device === 'c') && this.disabled) throw new SharedTaskFault('REMOTE_DISABLED');
    return JSON.parse('{"available":true}') as Object;
  }
}

class DeferredDirectoryHost extends SharingHost implements SharedTasksHost {
  resolve: (value: Object) => void = (_value: Object): void => {};
  reject: (error: Error) => void = (_error: Error): void => {};
  request(_path: string, _options: SharedTaskRequest): Promise<Object | undefined> {
    return new Promise<Object>((resolve, reject) => {
      this.resolve = resolve;
      this.reject = reject;
    });
  }
}
export default function sharedTasksStoreTests(): void {
  describe('SharedTasksStore', () => {
    // Unit: fake time checks the documented backoff without timer or network waits.
    it('backs off at 5, 10, 20 and 30 minutes and tolerates clock rollback', 0, () => {
      let now = 10000000;
      const cooldown = new SharedCooldown((): number => now);
      for (const minutes of [5, 10, 20, 30, 30]) {
        cooldown.refuse('host');
        expect(cooldown.remaining('host')).assertEqual(minutes * 60000);
        cooldown.refuse('host', true);
        expect(cooldown.remaining('host')).assertEqual(minutes * 60000);
        now += minutes * 60000 - 1;
        expect(cooldown.blocked('host')).assertTrue();
        now += 1;
        expect(cooldown.blocked('host')).assertFalse();
      }
      cooldown.refuse('host');
      now -= 1;
      expect(cooldown.blocked('host')).assertFalse();
    });

    it('evicts the least recently recorded peer above 256 and clears only the recovered host', 0, () => {
      const cooldown = new SharedCooldown((): number => 1000);
      for (let i = 0; i < 256; i++) cooldown.refuse('peer-' + i);
      expect(cooldown.blocked('peer-0')).assertTrue();
      cooldown.refuse('peer-0');
      cooldown.refuse('overflow');
      expect(cooldown.blocked('peer-1')).assertFalse();
      expect(cooldown.blocked('peer-0')).assertTrue();
      const own = sharedTaskHostPeerKey('share', 'host');
      const other = sharedTaskHostPeerKey('share', 'other');
      cooldown.refuse('host');
      cooldown.refuse(own);
      cooldown.refuse(other);
      expect(cooldown.clearHostDevice('host')).assertTrue();
      expect(cooldown.blocked('host')).assertFalse();
      expect(cooldown.blocked(own)).assertFalse();
      expect(cooldown.blocked(other)).assertTrue();
      expect(cooldown.clearHostDevice('host')).assertFalse();
    });

    it('maps all scoped and unscoped refusals without swallowing ordinary offline errors', 0, () => {
      for (const prefix of ['', 'DEVICE_LINK_']) {
        for (const code of ['REMOTE_DISABLED', 'ACCESS_REVOKED', 'CONTROL_DISABLED']) {
          const wrapped = new Error('Remote call failed: [' + prefix + code + '] details');
          expect(sharedRemoteRefusal(wrapped)).assertTrue();
          expect(sharedTaskFailure(wrapped)).assertEqual(code === 'ACCESS_REVOKED' ? 'ended' : 'remote-disabled');
        }
      }
      expect(sharedRemoteRefusal(new SharedTaskFault('DEVICE_OFFLINE'))).assertFalse();
    });

    it('keeps sessionSource optional and discards malformed values without losing the task', 0, () => {
      const row = recordOrEmpty(detail());
      expect(parseSharedTaskItem(row).sessionSource === undefined).assertTrue();
      const max = 'x'.repeat(64);
      row['sessionSource'] = max;
      expect(parseSharedTaskDetail(row, 'share').sessionSource).assertEqual(max);
      for (const source of [max + 'x', 'invalid\nline', 'invalid\u007f']) {
        row['sessionSource'] = source;
        expect(parseSharedTaskItem(row).sessionSource === undefined).assertTrue();
      }
      const nullable = JSON.parse(JSON.stringify(detail()).replace('{"sharedTaskId"', '{"sessionSource":null,"sharedTaskId"')) as Object;
      expect(parseSharedTaskItem(nullable).sessionSource === null).assertTrue();
    });

    it('an owner-open refusal cools its host without retrying the open', 0, async () => {
      const host = new SharingHost();
      host.ownerOpenError = 'REMOTE_DISABLED';
      const store = new SharedTasksStore(host);
      try {
        store.configure('route', 'owner', 'Owner', true);
        await store.open('share');
        expect(store.issue).assertEqual('remote-disabled');
        expect(host.ownerCalls).assertEqual(1);
        store.selectOwnerTask('host', 'task');
        store.setVisible(true);
        await store.refresh();
        expect(store.issue).assertEqual('remote-disabled');
        expect(store.loading).assertFalse();
        expect(host.ownerCalls).assertEqual(1);
      } finally { store.dispose(); }
    });

    it('retains unavailable guest memberships until a complete list removes a cooled share', 0, async () => {
      const host = new SharingHost();
      const store = new SharedTasksStore(host);
      store.configure('route', 'guest', 'Guest', true);
      store.setVisible(true);
      await store.refresh();
      host.nextList = JSON.parse('{"sharedTasks":[],"unavailableSharedTaskIds":["share"]}') as Object;
      await store.refresh();
      expect(store.joined().length).assertEqual(1);
      host.nextList = JSON.parse('{"sharedTasks":[]}') as Object;
      store.noteOwnerPresence('route', 'guest', 'host', false);
      await store.refresh();
      expect(store.items.length).assertEqual(0);
      store.noteOwnerPresence('route', 'guest', 'host', true);
      await store.refresh();
      expect(store.items.length).assertEqual(0);
      store.dispose();
    });

    it('shows only current owned shares after an unavailable authority responds', 0, async () => {
      const host = new SharingHost();
      const store = new SharedTasksStore(host);
      try {
        store.configure('route', 'owner', 'Owner', true);
        store.setVisible(true);
        await store.refresh();
        expect(store.owned().length).assertEqual(1);
        host.nextList = JSON.parse('{"sharedTasks":[],"unavailableSharedTaskIds":["share"]}') as Object;
        await store.refresh();
        expect(store.owned().length).assertEqual(0);
        host.nextList = listing();
        await store.refresh();
        expect(store.owned().length).assertEqual(1);
      } finally { store.dispose(); }
    });

    // Unit: an old owner rejects the new hint, then disables remote control.
    // The production refresh must not probe that same owner on the following background tick.
    // Unit regression at the AppServices presence gate: an offline false followed
    // by an authoritative online false must still enter cooldown, without a host read.
    it('records cooldown when a peer comes online with remote control disabled', 0, async () => {
      const states: Map<string, boolean> = new Map();
      const host = new CooldownHost();
      const store = new SharedTasksStore(host);
      store.configure('route', 'owner', 'Owner', true);
      expect(recordSharedOwnerPresence(states, 'b', false, true, false)).assertFalse();
      expect(states.has('b')).assertFalse();
      const forward = recordSharedOwnerPresence(states, 'b', true, true, false);
      expect(forward).assertTrue();
      if (forward) store.noteOwnerPresence('route', 'owner', 'b', false, true);
      store.selectOwnerTask('b', 'task');
      store.setVisible(true);
      await store.refresh();
      expect(host.calls.length).assertEqual(0);
      expect(store.issue).assertEqual('remote-disabled');
      expect(recordSharedOwnerPresence(states, 'b', true, true, false)).assertFalse();
      store.dispose();
    });

    it('isolates owner cooldown without extending the state wire request', 0, async () => {
      const host = new CooldownHost();
      const store = new SharedTasksStore(host);
      store.configure('route-1', 'owner', 'Owner', true);
      store.selectOwnerTask('a', 'task', 'source');
      store.setVisible(true);
      await store.refresh();
      expect(store.issue).assertEqual('remote-disabled');
      expect(host.calls.join(',')).assertEqual('a:state');
      store.noteOwnerPresence('route-1', 'owner', 'b', false, false);
      store.selectOwnerTask('b', 'task');
      await store.refresh();
      expect(store.issue).assertEqual('');
      expect(host.calls.includes('b:state')).assertTrue();
      const before = host.calls.length;
      store.selectOwnerTask('a', 'task');
      await store.refresh();
      expect(host.calls.length).assertEqual(before);
      store.noteOwnerPresence('route-1', 'owner', 'c', false, true);
      host.disabled = false;
      store.noteOwnerPresence('route-2', 'owner', 'a', true);
      await store.refresh();
      expect(host.calls.length).assertEqual(before);
      store.noteOwnerPresence('route-1', 'owner', 'a', true);
      await store.refresh();
      expect(host.calls.length > before).assertTrue();
      await store.refresh(true);
      const after = host.calls.length;
      store.selectOwnerTask('c', 'task');
      await store.refresh();
      expect(host.calls.length).assertEqual(after);
      expect(store.issue).assertEqual('remote-disabled');
      store.setVisible(false);
      store.dispose();
    });

    // Regression: a stalled directory must leave loading and late data must not replace
    // either segment. Fake deadline and HTTP port, unit tier, no waits.
    it('directory_finishes_empty_failure_and_timeout_without_late_publication', 0, async () => {
      const host = new DeferredDirectoryHost();
      let expire: () => void = (): void => {};
      const store = new SharedTasksStore(host, (callback: () => void): (() => void) => {
        expire = callback;
        return (): void => {};
      });
      store.configure('owner:1', 'owner', 'Owner', true);
      store.setVisible(true);
      let idle = new Promise<void>((resolve) => {
        store.onChanged((): void => { if (!store.loading) resolve(); });
      });
      host.resolve(listing());
      await idle;
      expect(store.owned().length).assertEqual(1);
      expect(store.joined().length).assertEqual(0);
      let work = store.refresh();
      host.resolve(JSON.parse('{"sharedTasks":[]}') as Object);
      await work;
      expect(store.loaded).assertTrue();
      expect(store.items.length).assertEqual(0);
      work = store.refresh();
      host.reject(new Error('NETWORK'));
      await work;
      expect(store.issue.length > 0).assertTrue();
      expect(store.loading).assertFalse();
      work = store.refresh();
      expire();
      await work;
      expect(store.issue).assertEqual('timeout');
      expect(store.loading).assertFalse();
      host.resolve(listing());
      await Promise.resolve();
      expect(store.joined().length).assertEqual(0);
      expect(store.owned().length).assertEqual(0);
      store.dispose();
    });
    it('joining_opens_authenticated_scoped_task_and_never_an_owner_link', 0, async () => {
      const host = new SharingHost(), store = new SharedTasksStore(host);
      store.configure('guest:1', 'guest', 'Guest', true); store.setVisible(true); await store.join('valid');
      expect(store.access?.target.peer).assertEqual(sharedTaskHostPeerKey('share', 'host'));
      expect(host.ownerCalls).assertEqual(0); expect(host.joinCalls).assertEqual(1); store.dispose();
    });
    it('invalid_invitation_does_not_call_any_join_endpoint', 0, async () => {
      const host = new SharingHost(), store = new SharedTasksStore(host);
      store.configure('guest:1', 'guest', 'Guest', true); await store.join('foreign');
      expect(host.joinCalls).assertEqual(0); expect(store.issue).assertEqual('invitation'); store.dispose();
    });
    it('guest_cannot_invite_remove_members_or_close_host_sharing', 0, async () => {
      const host = new SharingHost(), store = new SharedTasksStore(host);
      store.configure('guest:1', 'guest', 'Guest', true); await store.join('valid');
      await store.invite(); await store.remove('member'); await store.closeSharing();
      expect(host.ownerCalls).assertEqual(0); expect(store.issue).assertEqual('forbidden'); store.dispose();
    });
    it('leaving_closes_scoped_transport_and_clears_task_access', 0, async () => {
      const host = new SharingHost(), store = new SharedTasksStore(host);
      store.configure('guest:1', 'guest', 'Guest', true); await store.join('valid'); await store.leave();
      expect(host.transport.closed).assertTrue(); expect(store.access === null).assertTrue(); expect(store.ended).assertTrue(); store.dispose();
    });
    it('revocation_invalidates_inflight_media_and_releases_subscriptions', 0, async () => {
      const transport = new GuestTransport();
      const access = new SharedTaskAccess(transport, (): boolean => true, (): void => {});
      access.subscribe((_channel: string, _payload: Object): void => {});
      const read = access.fetch('/task/file'); let rejected = false;
      const checked = read.catch((): void => { rejected = true; });
      transport.notifyRevoked(); transport.finish(detail()); await checked;
      expect(rejected).assertTrue(); expect(transport.closed).assertTrue(); expect(transport.unsubscriptions).assertEqual(1);
    });
    it('unavailable_other_management_task_does_not_revoke_current_guest_task', 0, async () => {
      const host = new SharingHost(), store = new SharedTasksStore(host);
      store.configure('guest:1', 'guest', 'Guest', true); store.setVisible(true); await store.refresh(); await store.join('valid');
      store.setTaskVisible(true); await store.refresh(); host.revoked = 'other'; store.select('other'); await store.refresh();
      expect(host.transport.closed).assertFalse(); expect(store.access?.active).assertTrue(); store.dispose();
    });
    it('active_guest_revocation_is_still_watched_when_management_shows_the_directory', 0, async () => {
      const host = new SharingHost(), store = new SharedTasksStore(host);
      store.configure('guest:1', 'guest', 'Guest', true); store.setVisible(true); await store.refresh(); await store.join('valid');
      store.setTaskVisible(true); await store.refresh(); host.revoked = 'share'; store.showList(); await store.refresh();
      expect(host.transport.closed).assertTrue(); expect(store.access === null).assertTrue(); store.dispose();
    });
    it('partial_authority_list_retains_membership_while_guest_controls_stay_owner_only', 0, async () => {
      const host = new SharingHost(), store = new SharedTasksStore(host);
      store.configure('guest:1', 'guest', 'Guest', true); store.setVisible(true); await store.refresh();
      host.nextList = JSON.parse('{"sharedTasks":[],"unavailableSharedTaskIds":["share"]}') as Object; await store.refresh();
      expect(store.items.length).assertEqual(1);
      expect(sharedTaskCan(true, 'agent.configure')).assertFalse(); expect(sharedTaskCan(true, 'approval.resolve', false, true)).assertFalse();
      expect(sharedTaskCan(true, 'input.edit', true)).assertTrue(); expect(sharedTaskCan(true, 'file.write')).assertTrue(); store.dispose();
    });
  });
}
