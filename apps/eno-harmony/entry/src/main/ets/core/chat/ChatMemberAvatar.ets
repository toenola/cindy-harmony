import { TeammateRosterEntry } from '../tasks/TeammateRoster';
import { ChatMember } from './ChatModels';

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

const ASSISTANT_AVATAR = 'cindy://avatar/preset/cindy';

export function cloudMemberAvatar(member: ChatMember, name: string): TeammateRosterEntry {
  return groupAvatarEntry(member.id, name,
    member.assistant === true ? ASSISTANT_AVATAR : member.groupAvatar ?? member.avatar ?? '');
}
