import { ChatMember, ChatRoom, ChatSnapshot, ChatInvitePermission, ChatJoinScope, ChatJoinVerification, ChatOrgPolicyLocks, chatManager } from './ChatModels';

export const CHAT_JOIN_NOTE_LIMIT = 200;
export const CHAT_JOIN_REQUEST_PAGE_LIMIT = 50;
export interface ChatJoinPolicy {
  organization: boolean;
  joinScope: ChatJoinScope;
  joinVerification: ChatJoinVerification;
  memberInvitePermission: ChatInvitePermission;
  botInvitePermission: ChatInvitePermission;
  pendingCount: number;
  locks?: ChatOrgPolicyLocks | null;
  externalCount: number;
  publicAddress: boolean;
}

export interface ChatPendingJoinRequest {
  id: string;
  status: string;
  note?: string | null;
  createdAt: string;
  expiresAt?: string | null;
}

export interface ChatJoinReceipt {
  groupId: string;
  status?: string;
  requestId?: string;
  expiresAt?: string | null;
}

export interface ChatJoinRequest {
  id: string;
  actorId: string;
  displayName: string;
  orgName?: string | null;
  department?: string | null;
  external?: boolean;
  sourceKind: string;
  inviterName?: string | null;
  note?: string | null;
  createdAt: string;
}

export interface ChatJoinRequestPage {
  requests: ChatJoinRequest[];
  hasMore: boolean;
  nextBefore?: string | null;
}

export function chatJoinControlEnabled(capability: Object | undefined): boolean { return capability === 1; }

export function chatJoinApprovalRequired(supported: boolean, joined: boolean, requiresApproval?: boolean): boolean {
  return supported && !joined && requiresApproval === true;
}

export function chatMemberInvitePermission(permission?: ChatInvitePermission, legacy?: boolean): ChatInvitePermission {
  return permission ?? (legacy === true ? 'all_members' : 'managers_only');
}

export function chatBotInvitePermission(permission?: ChatInvitePermission, organization: boolean = false): ChatInvitePermission {
  return permission ?? (organization ? 'org_members' : 'all_members');
}

export function chatMemberMayInvite(member: ChatMember | undefined, permission: ChatInvitePermission): boolean {
  return member !== undefined && (member.role === 'owner' || member.role === 'admin' || permission === 'all_members'
    || (permission === 'org_members' && member.external !== true));
}

export function cloudJoinPolicy(room: ChatRoom, members: ChatMember[]): ChatJoinPolicy {
  const organization = !!(room.org_id || room.org_name);
  return {
    organization,
    joinScope: room.join_scope ?? 'any',
    joinVerification: room.join_verification ?? 'open',
    memberInvitePermission: chatMemberInvitePermission(room.member_invite_permission, room.allow_member_invites),
    botInvitePermission: chatBotInvitePermission(room.bot_invite_permission, organization),
    pendingCount: room.pending_join_request_count ?? 0,
    locks: room.org_policy_locks,
    externalCount: members.filter((member: ChatMember): boolean => member.kind === 'human' && member.state === 'joined' && member.external === true).length,
    publicAddress: !!room.public_address,
  };
}

export function chatVerificationOptions(policy: ChatJoinPolicy): ChatJoinVerification[] {
  const values: ChatJoinVerification[] = [];
  const minimum = policy.locks?.minExternalVerification;
  if (!minimum || policy.joinScope === 'org_only') values.push('open');
  if (policy.organization && policy.joinScope === 'any' && minimum !== 'approval_required') values.push('external_approval');
  values.push('approval_required', 'closed');
  return values;
}

export function chatInvitationActor(snapshot: ChatSnapshot, selfId: string, supportsJoinControl: boolean,
  legacyMemberInvites: boolean): ChatMember | undefined {
  const manager = chatManager(snapshot, selfId);
  const self = snapshot.members.find((member: ChatMember): boolean => member.id === selfId && member.state === 'joined');
  if (!supportsJoinControl) {
    return self ? manager ?? (legacyMemberInvites && snapshot.room.allow_member_invites ? self : undefined) : undefined;
  }
  if (manager) return manager;
  const member = self ?? snapshot.members.find((row: ChatMember): boolean => row.ownerActorId === selfId && row.state === 'joined');
  return chatMemberMayInvite(member, chatMemberInvitePermission(snapshot.room.member_invite_permission,
    snapshot.room.allow_member_invites)) ? member : undefined;
}

export function chatBotInvitationActor(snapshot: ChatSnapshot, selfId: string, supportsJoinControl: boolean): ChatMember | undefined {
  const self = snapshot.members.find((member: ChatMember): boolean => member.id === selfId && member.state === 'joined');
  if (!supportsJoinControl) return self;
  const manager = chatManager(snapshot, selfId);
  if (manager) return manager;
  const member = self ?? snapshot.members.find((row: ChatMember): boolean => row.ownerActorId === selfId && row.state === 'joined');
  return chatMemberMayInvite(member, chatBotInvitePermission(snapshot.room.bot_invite_permission,
    !!(snapshot.room.org_id || snapshot.room.org_name))) ? member : undefined;
}

export type HostedJoinAction = 'update' | 'list-join-requests' | 'decide-join-request';

export function hostedJoinControlAvailable(group: Record<string, Object> | undefined): boolean {
  if (group?.['serverBacked'] !== true || group['supportsJoinControl'] !== true || group['conversationKind'] === 'direct' ||
    group['archived'] === true || group['dissolvedAt']) return false;
  const members = group['members'] as Record<string, Object>[] | undefined;
  return members?.some((member: Record<string, Object>): boolean => (member['isSelf'] === true || member['isOwned'] === true) &&
    (member['role'] === 'owner' || member['role'] === 'admin')) === true;
}

export function hostedJoinPolicy(group: Record<string, Object> | undefined): ChatJoinPolicy {
  const organization = !!group?.['orgName'];
  const members = group?.['members'] as Record<string, Object>[] | undefined;
  return {
    organization,
    joinScope: (group?.['joinScope'] as ChatJoinScope | undefined) ?? 'any',
    joinVerification: (group?.['joinVerification'] as ChatJoinVerification | undefined) ?? 'open',
    memberInvitePermission: chatMemberInvitePermission(group?.['memberInvitePermission'] as ChatInvitePermission | undefined,
      group?.['allowMemberInvites'] === true),
    botInvitePermission: chatBotInvitePermission(group?.['botInvitePermission'] as ChatInvitePermission | undefined, organization),
    pendingCount: (group?.['pendingJoinRequestCount'] as number | undefined) ?? 0,
    locks: group?.['orgPolicyLocks'] as ChatOrgPolicyLocks | undefined,
    externalCount: members?.filter((member: Record<string, Object>): boolean => member['actorKind'] === 'human' &&
      member['status'] === 'active' && member['external'] === true).length ?? 0,
    publicAddress: !!group?.['publicAddress'],
  };
}
