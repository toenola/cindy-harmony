import { TeammateRosterEntry } from '../../../core/tasks/TeammateRoster';
import { ChatJoinPolicy, ChatJoinRequestPage } from '../../../core/chat/ChatJoinControl';
import { ChatHttpError, ChatJoinDecision } from '../../../core/chat/ChatModels';

export class GroupSettingsMember {
  id: string = '';
  name: string = '';
  nickname: string = '';
  profileName: string = '';
  self: boolean = false;
  own: boolean = false;
  bot: boolean = false;
  assistant: boolean = false;
  external: boolean = false;
  paused: boolean = false;
  answering: boolean = false;
  customAvatar: boolean = false;
  role: string = '';
  access: string = 'chat';
  accessRevision: number = -1;
  ownerName: string = '';
  avatar: TeammateRosterEntry = new TeammateRosterEntry();
}

export class GroupSettingsComputer {
  id: string = '';
  name: string = '';
}

export class GroupInviteCandidate {
  id: string = '';
  name: string = '';
  avatar: TeammateRosterEntry = new TeammateRosterEntry();
}

export class GroupSettingsSupport {
  rename: boolean = false;
  about: boolean = false;
  picture: boolean = false;
  profile: boolean = false;
  memberAvatar: boolean = false;
  inviteFriends: boolean = false;
  inviteBots: boolean = false;
  notifications: boolean = false;
  computers: boolean = false;
  ownBots: boolean = false;
  access: boolean = false;
  roles: boolean = false;
  removeMember: boolean = false;
  removeOwnBot: boolean = false;
  joinControl: boolean = false;
  topicMode: boolean = false;
  slowmode: boolean = false;
  memberInvites: boolean = false;
  memberMentionAll: boolean = false;
  replyInThread: boolean = false;
  assistant: boolean = false;
  mentionAllBots: boolean = false;
  speakingMode: boolean = false;
  archive: boolean = false;
  restore: boolean = false;
  leave: boolean = false;
  dissolve: boolean = false;
}

export class GroupSettingsData {
  id: string = '';
  name: string = '';
  revision?: number;
  picture: string = '';
  deviceId: string = '';
  topic: string = '';
  description: string = '';
  members: GroupSettingsMember[] = [];
  serverBacked: boolean = true;
  archived: boolean = false;
  dissolved: boolean = false;
  online: boolean = true;
  owner: boolean = false;
  manager: boolean = false;
  writable: boolean = false;
  selfWritable: boolean = false;
  joinWritable: boolean = false;
  canInviteFriends: boolean = false;
  canInviteBots: boolean = false;
  notificationMode: string = 'all';
  notificationInherited: boolean = false;
  computers: GroupSettingsComputer[] = [];
  computerId: string = '';
  topicMode: boolean = false;
  topicPostPermission: string = 'all';
  slowmodeSeconds: number = 0;
  topicPostSlowmodeSeconds: number = 0;
  allowMemberInvites: boolean = false;
  allowMemberMentionAll: boolean = false;
  allowMentionAllBots: boolean = false;
  replyInThread: boolean = false;
  assistantEnabled: boolean = false;
  assistantWritable: boolean = false;
  singleSpeaker: boolean = false;
  responseMode: string = 'mentioned';
  speakingMode: string = 'auto';
  projectShown: boolean = false;
  projectName: string = '';
  joinPolicy?: ChatJoinPolicy;
  support: GroupSettingsSupport = new GroupSettingsSupport();
}

export class GroupMembership {
  self?: GroupSettingsMember;
  canLeave: boolean = false;
  mustTransfer: boolean = false;
  mustDissolve: boolean = false;
  candidates: GroupSettingsMember[] = [];
}

export type GroupSettingsInput = Record<string, Object | null>;

export interface GroupSettingsSource {
  read(): GroupSettingsData | undefined;
  onChanged(listener: () => void): () => void;
  perform(type: string, input: GroupSettingsInput): Promise<void>;
  candidates(): GroupInviteCandidate[];
  pickAvatar(): Promise<string>;
  inviteLink(): Promise<string>;
  linkAvailable(link: string): boolean;
  revokeInvite(link: string): Promise<void>;
  joinRequests(): Promise<ChatJoinRequestPage>;
  decideJoinRequest(requestId: string, decision: ChatJoinDecision): Promise<void>;
}

export function groupAvatarEntry(id: string, name: string, avatar: string, deviceId: string = ''): TeammateRosterEntry {
  const entry = new TeammateRosterEntry();
  entry.id = id;
  entry.deviceId = deviceId;
  entry.name = name;
  entry.avatarFallback = Array.from(name)[0] ?? '';
  if (/^https:\/\//i.test(avatar)) entry.avatarKind = 'image';
  else if (/^cindy:\/\/avatar\/preset\/(cindy|dash|lizi)$/.test(avatar)) entry.avatarKind = 'asset';
  else if (avatar && avatar.length <= 16 && !/[a-zA-Z0-9/:\x00-\x1f]/.test(avatar)) entry.avatarKind = 'emoji';
  if (entry.avatarKind) entry.avatarValue = avatar;
  return entry;
}

export function groupMembership(members: GroupSettingsMember[], serverBacked: boolean): GroupMembership {
  const result = new GroupMembership();
  result.self = members.find((member: GroupSettingsMember): boolean => member.self);
  if (!serverBacked) return result;
  const owner = members.some((member: GroupSettingsMember): boolean => (member.self || member.own) && member.role === 'owner');
  const otherOwner = members.some((member: GroupSettingsMember): boolean => !member.self && !member.own && member.role === 'owner');
  result.canLeave = result.self !== undefined && (!owner || otherOwner);
  if (!owner || otherOwner) return result;
  const people = members.filter((member: GroupSettingsMember): boolean => !member.bot && !member.self && member.role !== 'owner');
  result.candidates = people.filter((member: GroupSettingsMember): boolean => member.role === 'admin')
    .concat(people.filter((member: GroupSettingsMember): boolean => member.role !== 'admin'));
  result.mustTransfer = result.self !== undefined && result.candidates.length > 0;
  result.mustDissolve = result.candidates.length === 0;
  return result;
}

function memberTier(member: GroupSettingsMember): number {
  if (member.assistant) return 2;
  if (member.bot) return member.own ? 3 : 4;
  return member.role === 'owner' ? 0 : member.role === 'admin' ? 1 : 5;
}

export function groupMembersInOrder(members: GroupSettingsMember[]): GroupSettingsMember[] {
  return members.slice().sort((a: GroupSettingsMember, b: GroupSettingsMember): number => memberTier(a) - memberTier(b));
}

export function groupSelf(data: GroupSettingsData): GroupSettingsMember | undefined {
  return data.members.find((member: GroupSettingsMember): boolean => member.self);
}

export function groupOwnBots(data: GroupSettingsData): GroupSettingsMember[] {
  return data.members.filter((member: GroupSettingsMember): boolean => member.bot && member.own && !member.assistant);
}

export function groupNameMatches(name: string, query: string): boolean {
  return name.toLocaleLowerCase().includes(query.trim().toLocaleLowerCase());
}

export function groupAccessLabel(member: GroupSettingsMember): Resource {
  if (member.paused) return $r('app.string.group169_paused');
  if (member.access === 'none') return $r('app.string.group169_access_none');
  return member.access === 'tools' ? $r('app.string.group169_access_tools') : $r('app.string.group169_access_chat');
}

export function groupRoleLabel(role: string): Resource {
  switch (role) {
    case 'owner': return $r('app.string.group169_role_owner');
    case 'admin': return $r('app.string.group169_role_admin');
    case 'guest': return $r('app.string.group169_role_guest');
    default: return $r('app.string.group169_role_member');
  }
}

export function groupSettingsErrorCode(error: Object): string {
  if (error instanceof ChatHttpError && error.code) return error.code;
  return error instanceof Error ? error.message : 'CHAT_UNAVAILABLE';
}

export function groupSettingsConflict(error: Object): boolean {
  return /REVISION_CONFLICT|PRECONDITION_FAILED/.test(groupSettingsErrorCode(error));
}
