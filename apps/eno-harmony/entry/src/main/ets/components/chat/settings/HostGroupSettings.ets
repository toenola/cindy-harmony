import { groupAvatarEntry } from '../../../core/chat/ChatMemberAvatar';
import { ChatActor, ChatJoinDecision } from '../../../core/chat/ChatModels';
import { ChatJoinRequestPage, hostedJoinControlAvailable, hostedJoinPolicy } from '../../../core/chat/ChatJoinControl';
import { ChatResourceAction } from '../../../core/chat/ChatResourceAdapter';
import { ChatResourceStore } from '../../../core/chat/ChatResourceStore';
import { readNum, readStr, recordOrEmpty } from '../../../core/tasks/TaskModels';
import { TeammateRosterEntry } from '../../../core/tasks/TeammateRoster';
import { GroupInviteCandidate, GroupSettingsComputer, GroupSettingsData, GroupSettingsInput, GroupSettingsMember,
  GroupSettingsSource } from './GroupSettingsModel';

const JOIN_FIELDS: string[] = ['joinScope', 'joinVerification', 'memberInvitePermission', 'botInvitePermission', 'disablePublicAddress'];

export function hostMemberAvatar(member: Record<string, Object>, name: string, serverBacked: boolean, deviceId: string,
  companions: TeammateRosterEntry[]): TeammateRosterEntry {
  const botId = readStr(member, 'botId');
  const bot = !serverBacked || member['actorKind'] === 'bot';
  return companions.find((entry: TeammateRosterEntry): boolean => bot && entry.deviceId === deviceId && entry.id === botId)
    ?? groupAvatarEntry(botId, name, readStr(member, 'avatarUrl') || readStr(member, 'avatar'), deviceId);
}

export class HostGroupSettings implements GroupSettingsSource {
  private readonly host: ChatResourceStore;
  private readonly deviceId: string;
  private readonly online: () => boolean;
  private readonly companions: () => TeammateRosterEntry[];
  private readonly actors: () => ChatActor[];

  constructor(host: ChatResourceStore, deviceId: string, online: () => boolean,
    companions: () => TeammateRosterEntry[], actors: () => ChatActor[]) {
    this.host = host;
    this.deviceId = deviceId;
    this.online = online;
    this.companions = companions;
    this.actors = actors;
  }

  private allows(id: string): boolean {
    return this.host.resource?.actions?.some((action: ChatResourceAction): boolean => action.id === id && action.disabled === true) !== true;
  }

  private rows(group: Record<string, Object>, key: string): Record<string, Object>[] {
    const value = group[key];
    return Array.isArray(value) ? (value as Object[]).map((row: Object): Record<string, Object> => recordOrEmpty(row)) : [];
  }

  onChanged(listener: () => void): () => void { return this.host.onChanged(listener); }

  read(): GroupSettingsData | undefined {
    const group = this.host.groupData();
    if (!group) return undefined;
    const data = new GroupSettingsData();
    data.id = this.host.groupId;
    data.deviceId = this.deviceId;
    data.name = readStr(group, 'name');
    data.picture = readStr(group, 'avatarUrl');
    data.topic = readStr(group, 'topic');
    data.description = readStr(group, 'description');
    data.serverBacked = group['serverBacked'] === true;
    data.archived = group['archived'] === true;
    data.dissolved = !!group['dissolvedAt'];
    data.online = this.online() && this.host.error !== 'SOURCE_OFFLINE';
    if (typeof group['revision'] === 'number') data.revision = group['revision'] as number;
    const speaking = this.rows(recordOrEmpty(group['round']), 'speakers')
      .map((speaker: Record<string, Object>): string => readStr(speaker, 'botId'));
    const members = this.rows(group, 'members');
    data.members = members.map((member: Record<string, Object>): GroupSettingsMember =>
      this.member(member, data.serverBacked, speaking));
    const joined = data.serverBacked && members.some((member: Record<string, Object>): boolean =>
      member['isSelf'] === true && !!readStr(member, 'actorId'));
    const mine = data.members.filter((member: GroupSettingsMember): boolean => member.self || member.own);
    const hostDecides = group['supportsSettingsManagement'] !== true;
    data.owner = data.serverBacked && !data.dissolved && mine.some((member: GroupSettingsMember): boolean => member.role === 'owner');
    data.manager = !data.dissolved && (hostDecides || data.owner ||
      mine.some((member: GroupSettingsMember): boolean => member.role === 'admin'));
    data.writable = data.manager && data.online && !data.archived && this.allows('update');
    data.canInviteBots = joined && data.writable && this.allows('add-member') && group['canInviteBots'] !== false;
    data.notificationMode = readStr(group, 'notificationMode') || 'all';
    data.notificationInherited = group['notificationModeInherited'] === true;
    data.computers = this.rows(group, 'assistantComputers').map((row: Record<string, Object>): GroupSettingsComputer => {
      const computer = new GroupSettingsComputer();
      computer.id = readStr(row, 'id');
      computer.name = readStr(row, 'name');
      return computer;
    });
    data.computerId = readStr(group, 'assistantDeviceId');
    data.topicMode = group['chatMode'] === 'topic';
    data.topicPostPermission = readStr(group, 'topicPostPermission') || 'all';
    data.slowmodeSeconds = readNum(group, 'slowmodeSeconds', 0);
    data.topicPostSlowmodeSeconds = readNum(group, 'topicPostSlowmodeSeconds', 0);
    data.allowMemberInvites = group['allowMemberInvites'] === true;
    data.allowMemberMentionAll = group['allowMemberMentionAll'] === true;
    data.allowMentionAllBots = group['allowMentionAllBots'] === true;
    data.replyInThread = group['botReplyInThread'] === true;
    data.assistantEnabled = group['assistantEnabled'] === true;
    data.singleSpeaker = group['singleSpeaker'] === true;
    data.responseMode = readStr(group, 'replyMode') || 'mentioned';
    data.speakingMode = readStr(group, 'speakingMode') || 'auto';
    data.projectShown = group['projectDirName'] !== undefined;
    data.projectName = readStr(group, 'projectDirName');
    data.joinPolicy = hostedJoinPolicy(group);
    const support = data.support;
    const active = data.online && !data.archived && !data.dissolved;
    support.rename = true;
    support.inviteBots = joined && data.writable && this.allows('add-member');
    support.notifications = joined && group['supportsNotificationSettings'] === true && !!group['notificationMode'] && this.allows('notifications');
    support.computers = joined && Array.isArray(group['assistantComputers']) && this.allows('assistantDevice');
    support.ownBots = group['supportsOwnBotRemoval'] === true;
    support.removeMember = group['supportsMemberRemoval'] === true && this.allows('remove-member');
    support.removeOwnBot = active && support.ownBots && this.allows('remove-member');
    support.joinControl = hostedJoinControlAvailable(group);
    data.joinWritable = data.online && support.joinControl;
    support.topicMode = group['supportsTopicMode'] === true;
    support.slowmode = group['supportsSlowmode'] === true;
    support.memberInvites = group['supportsMemberInvites'] === true && group['supportsJoinControl'] !== true;
    support.memberMentionAll = group['supportsMemberMentionAll'] === true;
    support.replyInThread = group['supportsBotReplyInThread'] === true;
    support.assistant = group['supportsGroupAssistant'] === true && typeof group['assistantEnabled'] === 'boolean';
    data.assistantWritable = data.writable && group['supportsAssistantManagement'] === true && data.revision !== undefined &&
      this.allows('set-assistant');
    support.mentionAllBots = group['supportsMentionAudiences'] === true;
    support.speakingMode = !data.singleSpeaker;
    support.archive = !hostDecides && this.allows('delete') &&
      data.members.some((member: GroupSettingsMember): boolean => member.own && member.role === 'owner');
    support.leave = joined && group['supportsGroupLeave'] === true && this.allows('leave');
    support.dissolve = group['supportsDissolve'] === true && this.allows('dissolve');
    return data;
  }

  private member(member: Record<string, Object>, serverBacked: boolean, speaking: string[]): GroupSettingsMember {
    const row = new GroupSettingsMember();
    const botId = readStr(member, 'botId');
    row.id = readStr(member, 'actorId') || botId;
    row.name = readStr(member, 'name');
    row.nickname = readStr(member, 'nickname');
    row.profileName = readStr(member, 'displayName') || row.name;
    row.self = member['isSelf'] === true;
    row.own = member['isOwned'] === true;
    row.bot = !serverBacked || member['actorKind'] === 'bot';
    row.assistant = member['assistant'] === true;
    row.external = member['external'] === true;
    row.answering = speaking.includes(botId);
    row.paused = readStr(member, 'status') === 'paused';
    row.role = readStr(member, 'role');
    row.access = readStr(member, 'guestAccess') || 'chat';
    row.accessRevision = readNum(member, 'accessRevision', -1);
    row.ownerName = readStr(member, 'ownerName');
    row.avatar = hostMemberAvatar(member, row.name, serverBacked, this.deviceId, this.companions());
    return row;
  }

  async perform(type: string, input: GroupSettingsInput): Promise<void> {
    const group = this.host.groupData();
    const membership = type === 'member';
    const request: Record<string, Object> = {};
    Object.keys(input).forEach((key: string): void => {
      const value = input[key];
      if (value !== null && !(membership && key === 'action')) request[key === 'responseMode' ? 'replyMode' : key] = value;
    });
    if (type === 'update' && JOIN_FIELDS.some((key: string): boolean => request[key] !== undefined)) {
      await this.host.joinControl('update', request);
      return;
    }
    let action = type;
    if (type === 'update' && request['assistant'] !== undefined) action = 'set-assistant';
    else if (type === 'archive') action = 'delete';
    else if (membership) {
      action = input['action'] === 'invite' ? 'add-member' : 'remove-member';
      if (action === 'add-member') request['botId'] = request['actorId'];
    }
    if (['update', 'set-assistant', 'delete', 'add-member', 'remove-member', 'dissolve'].includes(action) &&
      group?.['supportsSettingsManagement'] === true && request['expectedRevision'] === undefined) request['expectedRevision'] = group['revision'];
    await this.host.perform(action, request);
  }

  candidates(): GroupInviteCandidate[] {
    const group = this.host.groupData() ?? {} as Record<string, Object>;
    const present: Set<string> = new Set();
    for (const member of this.rows(group, 'members')) {
      present.add(readStr(member, 'botId'));
      present.add(readStr(member, 'actorId'));
    }
    const local = this.companions().filter((entry: TeammateRosterEntry): boolean => entry.deviceId === this.deviceId);
    const rows = local.filter((entry: TeammateRosterEntry): boolean => !present.has(entry.id))
      .map((entry: TeammateRosterEntry): GroupInviteCandidate => {
        const row = new GroupInviteCandidate();
        row.id = entry.id;
        row.name = entry.name;
        row.avatar = entry;
        return row;
      });
    for (const actor of this.actors()) {
      if (actor.kind !== 'bot' || !actor.externalId || !actor.homeDeviceId || actor.homeDeviceId === this.deviceId ||
        present.has(actor.id) || present.has(actor.externalId) ||
        local.some((entry: TeammateRosterEntry): boolean => entry.id === actor.externalId)) continue;
      const row = new GroupInviteCandidate();
      row.id = actor.externalId;
      row.name = actor.name;
      row.avatar = groupAvatarEntry(actor.id, actor.name, actor.avatar ?? '');
      rows.push(row);
    }
    return rows;
  }

  async pickAvatar(): Promise<string> { return ''; }
  async inviteLink(): Promise<string> { throw new Error('UNSUPPORTED_OPERATION'); }
  linkAvailable(_link: string): boolean { return false; }
  async revokeInvite(_link: string): Promise<void> { throw new Error('UNSUPPORTED_OPERATION'); }

  joinRequests(): Promise<ChatJoinRequestPage> { return this.host.listJoinRequests(); }

  async decideJoinRequest(requestId: string, decision: ChatJoinDecision): Promise<void> {
    await this.host.joinControl('decide-join-request', { 'requestId': requestId, 'decision': decision });
  }
}
