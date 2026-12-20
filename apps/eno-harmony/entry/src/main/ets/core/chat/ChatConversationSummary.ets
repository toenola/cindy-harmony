import { TeammateRosterEntry } from '../tasks/TeammateRoster';
import { markdownPlainText } from '../messages/MarkdownParser';
import { chatDisplayName, ChatSnapshot, ChatBlock, ChatMessage, ChatMember, ChatRead, chatMessageText, compareChatSequence } from './ChatModels';
import { botGroupListTaskTitle, isBotGroupListMessage, readBotGroupAssistantNotice, isBotGroupAssistantNoticeHidden } from './groupCards';
export interface ChatConversationSummary { roomId: string; text: string; unread: number; mentioned: boolean; timestamp: number; avatars: string[]; members?: TeammateRosterEntry[]; head: string }
export interface ChatSummaryFailure { attempts: number; retryAt: number }
export function chatConversationSummary(snapshot: ChatSnapshot, self: string, attachmentLabel: () => string): ChatConversationSummary {
  const group = snapshot.room.kind === 'group';
  const shown = group ? snapshot.messages.filter((message: ChatMessage): boolean => {
    const notice = readBotGroupAssistantNotice(message);
    return !notice || !snapshot.members.some((member: ChatMember): boolean => member.id === message.authorId && member.assistant === true)
      || !isBotGroupAssistantNoticeHidden(notice, self);
  }) : snapshot.messages;
  const main = snapshot.reads?.find((r: ChatRead): boolean => r.thread_key === 'main');
  const incoming = shown.filter((m: ChatMessage): boolean => {
    if (m.deleted || m.authorId === self || m.origin === 'system' || m.origin === 'import') return false;
    const read = m.threadRootId ? snapshot.reads?.find((r: ChatRead): boolean => r.thread_key === m.threadRootId) : main;
    return !read?.muted && compareChatSequence(m.seq, read?.read_seq ?? '0') > 0 && (!m.threadRootId || read?.following || !!m.mentions?.includes(self));
  });
  const latest = shown.filter((m: ChatMessage): boolean => group ? isBotGroupListMessage(m) : !m.deleted)
    .sort((a: ChatMessage, b: ChatMessage): number => compareChatSequence(b.seq, a.seq))[0];
  let text = '';
  if (latest) {
    let body = chatMessageText(latest);
    if (group) {
      const words = latest.content.filter((block: ChatBlock): boolean => block.type !== 'media')
        .map((block: ChatBlock): string => block.text ?? block.fallback ?? '').join('\n').trim();
      const raw = words || botGroupListTaskTitle(latest) || latest.content.filter((block: ChatBlock): boolean => block.type === 'media')
        .map((block: ChatBlock): string => block.caption?.trim() || attachmentLabel()).join(', ');
      body = markdownPlainText(raw).replace(/\s+/g, ' ').trim();
    }
    const name = chatDisplayName(snapshot, latest.authorId, latest.author.name);
    text = group && !body ? '' : `${name}: ${body}`.slice(0, 160);
  }
  const muted = main?.muted || snapshot.room.archived || !!snapshot.room.dissolved_at;
  return { roomId: snapshot.room.id, text,
    unread: muted ? 0 : incoming.length, mentioned: !muted && incoming.some((m: ChatMessage): boolean => !!m.mentions?.includes(self)),
    timestamp: Math.max(Date.parse(snapshot.room.created_at) || 0, latest ? Date.parse(latest.createdAt) || 0 : 0),
    members: snapshot.members.filter((m: ChatMember): boolean => m.state === 'joined').slice(0, 5).map((member: ChatMember): TeammateRosterEntry => {
      const row = new TeammateRosterEntry();
      row.id = member.id;
      row.name = chatDisplayName(snapshot, member.id, member.name);
      row.avatarFallback = Array.from(row.name)[0] ?? '';
      row.avatarValue = member.avatar ?? '';
      row.avatarKind = row.avatarValue.startsWith('cindy://avatar/') ? 'asset' : row.avatarValue.startsWith('https://') ? 'image' : 'emoji';
      return row;
    }),
    avatars: snapshot.members.filter((m: ChatMember): boolean => m.state === 'joined' && !!m.avatar).slice(0, 4).map((m: ChatMember): string => m.avatar ?? ''), head: snapshot.room.head ?? String(snapshot.room.revision) };
}
