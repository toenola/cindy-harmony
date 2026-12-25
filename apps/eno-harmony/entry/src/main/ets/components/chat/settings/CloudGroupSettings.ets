import { util } from '@kit.ArkTS';
import { ChatActor, ChatAssistantComputer, ChatHttpError, ChatJoinDecision, ChatMember, ChatRead,
  chatDisplayName, chatManager } from '../../../core/chat/ChatModels';
import { ChatInviteShares } from '../../../core/chat/ChatInvitationStore';
import { ChatJoinRequestPage, cloudJoinPolicy } from '../../../core/chat/ChatJoinControl';
import { ChatStore } from '../../../core/chat/ChatStore';
import { TeammateRosterEntry } from '../../../core/tasks/TeammateRoster';
import { GroupInviteCandidate, GroupSettingsComputer, GroupSettingsData, GroupSettingsInput, GroupSettingsMember,
  GroupSettingsSource, groupAvatarEntry } from './GroupSettingsModel';

const ASSISTANT_AVATAR = 'cindy://avatar/preset/cindy';

export function cloudMemberAvatar(member: ChatMember, name: string): TeammateRosterEntry {
  return groupAvatarEntry(member.id, name,
    member.assistant === true ? ASSISTANT_AVATAR : member.groupAvatar ?? member.avatar ?? '');
}

export class CloudGroupSettings implements GroupSettingsSource {
  private readonly store: ChatStore;
  private readonly shares: ChatInviteShares | null;
  private readonly pick: () => Promise<string>;
  private readonly operations: Map<string, string> = new Map();
  private inviteOperation: string = '';
  private revokeOperation: string = '';

  constructor(store: ChatStore, shares: ChatInviteShares | null, pick: () => Promise<string>) {
    this.store = store;
    this.shares = shares;
    this.pick = pick;
  }

  onChanged(listener: () => void): () => void { return this.store.onChanged(listener); }

  read(): GroupSettingsData | undefined {
    const store = this.store;
    const snapshot = store.page?.snapshot;
    const selfId = store.me?.actor.id;
    if (!snapshot || !selfId) return undefined;
    const room = snapshot.room;
    const manager = chatManager(snapshot, selfId);
    const data = new GroupSettingsData();
    data.id = room.id;
    data.name = room.name;
    data.revision = room.revision;
    data.picture = /^https:\/\//i.test(room.avatar ?? '') ? room.avatar ?? '' : '';
    data.topic = room.topic ?? '';
    data.description = room.description ?? '';
    data.archived = room.archived;
    data.dissolved = !!room.dissolved_at;
    data.members = snapshot.members.filter((member: ChatMember): boolean => member.state === 'joined')
      .map((member: ChatMember): GroupSettingsMember => this.member(member, selfId));
    const self = data.members.find((member: GroupSettingsMember): boolean => member.self);
    data.owner = manager?.role === 'owner' && !data.dissolved;
    data.manager = manager !== undefined && !data.dissolved;
    data.writable = data.manager && !data.archived;
    data.selfWritable = self !== undefined && !data.archived && !data.dissolved;
    data.joinWritable = data.writable;
    data.canInviteFriends = this.shares !== null && store.canInviteMembers();
    data.canInviteBots = data.selfWritable && store.canAddBots();
    const read = snapshot.reads?.find((row: ChatRead): boolean => row.thread_key === 'main');
    data.notificationMode = read?.muted ? 'none' : read?.notification_scope ?? room.default_notification_scope ?? 'all';
    data.notificationInherited = !read?.muted && !read?.notification_scope;
    data.computers = (snapshot.assistantComputers ?? []).map((row: ChatAssistantComputer): GroupSettingsComputer => {
      const computer = new GroupSettingsComputer();
      computer.id = row.id;
      computer.name = row.name;
      return computer;
    });
    data.computerId = room.assistant_device_id ?? '';
    data.topicMode = room.chat_mode === 'topic';
    data.topicPostPermission = room.topic_post_permission ?? 'all';
    data.slowmodeSeconds = room.slowmode_seconds ?? 0;
    data.topicPostSlowmodeSeconds = room.topic_post_slowmode_seconds ?? 0;
    data.allowMemberInvites = room.allow_member_invites === true;
    data.allowMemberMentionAll = room.allow_member_mention_all === true;
    data.allowMentionAllBots = room.allow_mention_all_bots === true;
    data.replyInThread = room.bot_reply_in_thread === true;
    data.assistantEnabled = room.assistant !== false;
    data.singleSpeaker = store.capability('groupSingleSpeaker');
    data.responseMode = room.response_mode ?? 'mentioned';
    data.speakingMode = room.speaking_mode ?? 'auto';
    data.joinPolicy = cloudJoinPolicy(room, snapshot.members);
    const support = data.support;
    support.rename = true;
    support.about = true;
    support.picture = store.capability('groupAvatar');
    support.profile = self !== undefined;
    support.memberAvatar = store.capability('groupMemberAvatar');
    support.inviteFriends = data.selfWritable;
    support.inviteBots = data.selfWritable;
    support.notifications = self !== undefined && snapshot.reads !== undefined && store.capability('groupNotificationSettings');
    support.computers = self !== undefined && snapshot.assistantComputers !== undefined;
    support.ownBots = true;
    support.access = true;
    support.roles = true;
    support.removeMember = true;
    support.removeOwnBot = data.selfWritable;
    support.joinControl = store.supportsJoinControl();
    support.topicMode = store.capability('groupTopicMode');
    support.slowmode = store.capability('groupSlowmode');
    support.memberInvites = store.capability('groupMemberInvites') && !support.joinControl;
    support.memberMentionAll = store.capability('groupMemberMentionAll');
    support.replyInThread = store.capability('groupBotReplyInThread');
    data.assistantWritable = data.writable;
    support.assistant = store.capability('groupAssistant');
    support.mentionAllBots = store.capability('groupMentionAudiences');
    support.speakingMode = !data.singleSpeaker;
    support.archive = true;
    support.restore = true;
    support.leave = true;
    support.dissolve = store.capability('groupLifecycleVersion');
    return data;
  }

  private member(member: ChatMember, selfId: string): GroupSettingsMember {
    const row = new GroupSettingsMember();
    row.id = member.id;
    row.name = chatDisplayName(this.store.page!.snapshot, member.id, member.nickname || member.name);
    row.nickname = member.nickname ?? '';
    row.profileName = member.name;
    row.self = member.id === selfId;
    row.bot = member.kind === 'bot';
    row.own = member.ownerActorId === selfId;
    row.assistant = member.assistant === true;
    row.external = member.external === true;
    row.role = member.role;
    row.access = member.guestAccess ?? 'chat';
    row.accessRevision = member.accessRevision ?? -1;
    row.ownerName = member.ownerName ?? this.store.page!.snapshot.members.find((other: ChatMember): boolean =>
      other.id === member.ownerActorId && other.kind === 'human' && other.state === 'joined')?.name ?? '';
    row.customAvatar = !!member.groupAvatar;
    row.avatar = cloudMemberAvatar(member, row.name);
    return row;
  }

  async perform(type: string, input: GroupSettingsInput): Promise<void> {
    const key = JSON.stringify([type, input]);
    let operation = this.operations.get(key);
    if (!operation) {
      operation = util.generateRandomUUID();
      this.operations.set(key, operation);
    }
    try {
      await this.store.manage(type, input, operation);
    } catch (error) {
      if (error instanceof ChatHttpError && error.status >= 400 && error.status < 500) this.operations.delete(key);
      throw error instanceof Error ? error : new Error('CHAT_UNAVAILABLE');
    }
    this.operations.delete(key);
  }

  candidates(): GroupInviteCandidate[] {
    const members = this.store.page?.snapshot.members ?? [];
    return this.store.actors.filter((actor: ChatActor): boolean => actor.kind === 'bot' &&
      !members.some((member: ChatMember): boolean => member.id === actor.id && member.state === 'joined'))
      .map((actor: ChatActor): GroupInviteCandidate => {
        const row = new GroupInviteCandidate();
        row.id = actor.id;
        row.name = actor.name;
        row.avatar = groupAvatarEntry(actor.id, actor.name, actor.avatar ?? '');
        return row;
      });
  }

  pickAvatar(): Promise<string> { return this.pick(); }

  async inviteLink(): Promise<string> {
    if (!this.shares) throw new Error('CHAT_UNAVAILABLE');
    this.inviteOperation = this.inviteOperation || util.generateRandomUUID();
    return this.store.inviteLink(this.shares, this.inviteOperation);
  }

  linkAvailable(link: string): boolean {
    return link.length > 0 && (!link.includes('/g/') || !!this.store.groupPublicAddress());
  }

  async revokeInvite(link: string): Promise<void> {
    if (!this.shares) throw new Error('CHAT_UNAVAILABLE');
    this.revokeOperation = this.revokeOperation || util.generateRandomUUID();
    await this.store.revokeInvite(this.shares, link, this.revokeOperation);
    this.inviteOperation = '';
    this.revokeOperation = '';
  }

  joinRequests(): Promise<ChatJoinRequestPage> { return this.store.listJoinRequests(); }

  async decideJoinRequest(requestId: string, decision: ChatJoinDecision): Promise<void> {
    await this.perform('decideJoinRequest', { 'requestId': requestId, 'decision': decision });
  }
}
