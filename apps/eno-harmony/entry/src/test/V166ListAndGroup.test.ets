import { describe, expect, it } from '@ohos/hypium';
import { DrawerGesture, drawerImageStripYields, drawerOpeningMotion, drawerSettlesOpen } from '../main/ets/components/common/TaskDrawer';
import { groupReplyDirection, groupReplyDrag } from '../main/ets/core/chat/ChatTimelinePresentation';
import { retainTaskSearchResults, taskSearchResultInScope, TaskSearchOrigin, TaskSearchResult } from '../main/ets/core/tasks/TaskSearchStore';
import { ChatServerApi } from '../main/ets/core/chat/ChatServerApi';
import { ChatInvitationPreview, ChatInvitationStore, ChatInviteShares } from '../main/ets/core/chat/ChatInvitationStore';
import { ChatJoinReceipt, ChatJoinRequestPage, chatVerificationOptions, cloudJoinPolicy } from '../main/ets/core/chat/ChatJoinControl';
import { ChatStore } from '../main/ets/core/chat/ChatStore';
import { ChatResource, ChatResourceAdapter } from '../main/ets/core/chat/ChatResourceAdapter';
import { ChatResourceStore, ChatHostPersistence, ChatHostPending } from '../main/ets/core/chat/ChatResourceStore';
import { ChatMe, ChatMember, ChatOutboxStorage, ChatPending, ChatRoomPage, ChatSnapshot } from '../main/ets/core/chat/ChatModels';

const ROOM = '00000000-0000-4000-8000-000000000001';
const SELF = '00000000-0000-4000-8000-000000000002';
const REQUEST = '00000000-0000-4000-8000-000000000003';
const TOKEN = 'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA';

class JoinTestShares implements ChatInviteShares {
  publicLink(address: string): string { return address; }
  async resolve(_shareId: string): Promise<string> { return TOKEN; }
  async create(_groupId: string, _token: string, _actorId: string): Promise<string> { return TOKEN; }
}

class JoinTestOutbox implements ChatOutboxStorage {
  async read(_owner: string): Promise<ChatPending[]> { return []; }
  async write(_owner: string, _rows: ChatPending[]): Promise<void> {}
}

class JoinTestHostDisk implements ChatHostPersistence {
  async read(_owner: string, _device: string, _group: string): Promise<ChatHostPending[]> { return []; }
  async write(_owner: string, _device: string, _group: string, _rows: ChatHostPending[]): Promise<void> {}
}

function identity(capability?: Object): ChatMe {
  const capabilities: Record<string, Object> = { 'groupMemberInvites': 1 };
  if (capability !== undefined) capabilities['groupJoinControl'] = capability;
  return { actor: { id: SELF, kind: 'human', externalId: SELF, name: 'Applicant' }, capabilities };
}

function groupSnapshot(role: string, external: boolean = false): ChatSnapshot {
  const self: ChatMember = { id: SELF, name: 'Applicant', kind: 'human', role, external, state: 'joined', ownerActorId: SELF };
  return {
    room: { id: ROOM, name: 'Garden', kind: 'group', archived: false, revision: 1, created_at: '', updated_at: '',
      org_name: 'Garden', allow_member_invites: true, member_invite_permission: 'org_members', bot_invite_permission: 'managers_only',
      org_policy_locks: { minExternalVerification: 'approval_required' } },
    members: [self], messages: [], cursor: '0',
  };
}

function groupPage(snapshot: ChatSnapshot): ChatRoomPage {
  return { snapshot, messages: [], before: null, threadRootId: '' };
}

export default function v166ListAndGroupTests(): void {
  describe('V166ListAndGroup', () => {
    it('mirrors drawer fling and delegates only the opening motion at the matching image edge', 0, () => {
      expect(drawerOpeningMotion(-80, true)).assertEqual(80);
      expect(drawerOpeningMotion(-80, false)).assertEqual(-80);
      expect(drawerSettlesOpen(0.2, 700)).assertTrue();
      expect(drawerSettlesOpen(0.2, -700, true)).assertTrue();
      expect(drawerSettlesOpen(0.8, 700, true)).assertFalse();
      expect(drawerSettlesOpen(0.5, 20, true)).assertTrue();
      expect(DrawerGesture.accepts(12, 320)).assertFalse();
      expect(DrawerGesture.accepts(308, 320)).assertFalse();
      expect(drawerImageStripYields(30, true, false, false)).assertTrue();
      expect(drawerImageStripYields(-30, false, true, true)).assertTrue();
      expect(drawerImageStripYields(-30, true, false, true)).assertFalse();
      expect(drawerImageStripYields(30, false, true, true)).assertFalse();
    });

    it('accepts the mirrored group reply only for a horizontal-enough swipe', 0, () => {
      expect(groupReplyDirection(-52, 12, 10)).assertTrue();
      expect(groupReplyDirection(52, 12, 10, true)).assertTrue();
      expect(groupReplyDirection(-52, 12, 10, true)).assertFalse();
      expect(groupReplyDirection(52, 40, 10, true)).assertFalse();
      expect(groupReplyDrag(52, 52, 80, true)).assertEqual(groupReplyDrag(-52, 52, 80));
      expect(groupReplyDrag(-52, 52, 80, true)).assertEqual(0);
    });

    it('retains a previous search page while typing but accepts only the current computer and project', 0, () => {
      const first = new TaskSearchResult(), second = new TaskSearchResult(), third = new TaskSearchResult();
      first.deviceId = 'studio'; first.session.workingDir = '/work/repo/.cindy-worktrees/feature';
      second.deviceId = 'studio'; second.session.workingDir = '/work/other';
      third.deviceId = 'laptop'; third.session.workingDir = '/work/repo';
      const origin = new TaskSearchOrigin(); origin.deviceId = 'studio'; origin.workingDirs = ['/work/repo'];
      const previous = [first, second, third];
      const kept = retainTaskSearchResults('next query', previous);
      expect(kept.length).assertEqual(3);
      const visible = kept.filter((row: TaskSearchResult): boolean => taskSearchResultInScope(row.deviceId, row.session, [origin]));
      expect(visible.length).assertEqual(1);
      expect(visible[0] === first).assertTrue();
      origin.deviceId = 'laptop';
      expect(taskSearchResultInScope(first.deviceId, first.session, [origin])).assertFalse();
      expect(retainTaskSearchResults('   ', previous).length).assertEqual(0);
    });

    it('requests approval with the note and withdraws without navigating to the room', 0, async () => {
      const paths: string[] = [];
      let note = '';
      const api = new ChatServerApi(async (path: string, method: string, body?: Object): Promise<Object> => {
        paths.push(method + ' ' + path);
        if (path === '/v1/me') return identity(1);
        if (path.endsWith('/preview')) {
          const preview: ChatInvitationPreview = { groupId: ROOM, name: 'Garden', inviterName: 'Host', joined: false, requiresApproval: true };
          return preview;
        }
        if (path.endsWith('/request')) {
          note = (body as Record<string, Object>)['note'] as string;
          const receipt: ChatJoinReceipt = { groupId: ROOM, status: 'pending', requestId: REQUEST };
          return receipt;
        }
        const empty: Record<string, Object> = {};
        return empty;
      });
      let sequence = 0;
      const invite = new ChatInvitationStore('account', api, new JoinTestShares(), (): string => 'operation-' + (++sequence), (): boolean => true);
      await invite.read(TOKEN);
      expect(invite.preview?.requiresApproval).assertTrue();
      expect(paths.length).assertEqual(2);
      await invite.accept('  from the design team  ');
      expect(paths[2]).assertEqual('POST /v1/invite-links/request');
      expect(note).assertEqual('from the design team');
      expect(invite.preview?.pendingRequest?.id).assertEqual(REQUEST);
      expect(invite.joinedRoom).assertEqual('');
      await invite.accept();
      expect(paths.length).assertEqual(3);
      await invite.withdraw();
      expect(paths[3]).assertEqual('DELETE /v1/conversations/' + ROOM + '/join-requests/mine');
      expect(invite.preview?.pendingRequest === null).assertTrue();
      expect(invite.preview?.requiresApproval).assertTrue();
    });

    it('keeps direct joining and the legacy member permission without numeric capability version one', 0, async () => {
      const paths: string[] = [];
      const api = new ChatServerApi(async (path: string, method: string): Promise<Object> => {
        paths.push(method + ' ' + path);
        if (path === '/v1/me') return identity(true);
        if (path.endsWith('/preview')) {
          const preview: ChatInvitationPreview = { groupId: ROOM, name: 'Garden', joined: false, requiresApproval: true };
          return preview;
        }
        const receipt: ChatJoinReceipt = { groupId: ROOM };
        return receipt;
      });
      const invite = new ChatInvitationStore('account', api, new JoinTestShares(), (): string => 'operation-1', (): boolean => true);
      await invite.read('https://example.test/g/garden');
      expect(invite.preview?.requiresApproval).assertFalse();
      await invite.accept();
      expect(paths[2]).assertEqual('POST /v1/public-addresses/join');
      expect(invite.joinedRoom).assertEqual(ROOM);
      const store = new ChatStore('account', api, new JoinTestOutbox());
      store.me = identity(); store.page = groupPage(groupSnapshot('member', true));
      expect(store.supportsJoinControl()).assertFalse();
      expect(store.canInviteMembers()).assertTrue();
      expect(store.canAddBots()).assertTrue();
    });

    it('applies organization invite policy and rechecks moderator role before reading requests', 0, async () => {
      let current = groupSnapshot('member', true);
      let reads = 0;
      const api = new ChatServerApi(async (path: string, _method: string, _body?: Object, actor?: string): Promise<Object> => {
        if (path.endsWith('/snapshot')) return current;
        expect(path.endsWith('join-requests?status=pending&limit=50')).assertTrue();
        expect(actor).assertEqual(SELF);
        reads++;
        const result: ChatJoinRequestPage = { requests: [], hasMore: false };
        return result;
      });
      const store = new ChatStore('account', api, new JoinTestOutbox());
      store.me = identity(1); store.page = groupPage(current);
      expect(store.canInviteMembers()).assertFalse();
      expect(store.canAddBots()).assertFalse();
      expect(chatVerificationOptions(cloudJoinPolicy(current.room, current.members)).join(',')).assertEqual('approval_required,closed');
      current = groupSnapshot('admin', true);
      store.page = groupPage(current);
      expect(store.canInviteMembers()).assertTrue();
      expect(store.canAddBots()).assertTrue();
      await store.listJoinRequests();
      current = groupSnapshot('member');
      let error = '';
      try { await store.listJoinRequests(); } catch (failure) { error = failure instanceof Error ? failure.message : ''; }
      expect(error).assertEqual('ROLE_REQUIRED');
      expect(reads).assertEqual(1);
    });

    it('reads hosted requests only while the server-backed group advertises approval and the viewer manages it', 0, async () => {
      const manager: Record<string, Object> = { 'isSelf': true, 'role': 'admin' };
      const data: Record<string, Object> = { 'serverBacked': true, 'supportsJoinControl': true,
        'supportsSettingsManagement': true, 'revision': 7, 'members': [manager], 'messages': [] };
      const resource: ChatResource = { ref: { collectionId: 'bot-groups', kind: 'bot-group', id: ROOM },
        blocks: [{ primitive: 'bot-group-chat', data }] };
      let invokes = 0;
      const adapter = new ChatResourceAdapter(async (_device: string, channel: string, args: Object[]): Promise<Object> => {
        if (channel.endsWith(':get')) return resource;
        invokes++;
        const request = args[0] as Record<string, Object>;
        expect(request['actionId']).assertEqual('list-join-requests');
        expect((request['input'] as Record<string, Object>)['expectedRevision']).assertEqual(7);
        const page: ChatJoinRequestPage = { requests: [], hasMore: false };
        const response: Record<string, Object> = { 'result': page };
        return response;
      }, 'computer');
      const store = new ChatResourceStore('account', ROOM, adapter, new JoinTestHostDisk());
      store.resource = resource;
      await store.listJoinRequests();
      data['serverBacked'] = false;
      let error = '';
      try { await store.listJoinRequests(); } catch (failure) { error = failure instanceof Error ? failure.message : ''; }
      expect(error).assertEqual('UNSUPPORTED_OPERATION');
      expect(invokes).assertEqual(1);
    });
  });
}
