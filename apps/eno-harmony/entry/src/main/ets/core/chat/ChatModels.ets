/** Chat Server wire subset, pinned to upstream 91179cedad. Never substitute a device identity. */
import { chatGroupMemberName } from './groupCards';
export function chatDisplayName(snapshot: ChatSnapshot, id: string, fallback: string): string {
  if (snapshot.room.kind === 'direct') return fallback;
  const members = snapshot.room.assistant === false ? snapshot.members.filter((m: ChatMember): boolean => !m.assistant) : snapshot.members;
  const member = members.find((m: ChatMember): boolean => m.id === id);
  return member?.kind === 'bot' ? chatGroupMemberName(member, members) : fallback;
}

export interface ChatActor {
  id: string; kind: string; externalId: string; name: string; avatar?: string | null;
  homeDeviceId?: string | null; disabled?: boolean;
}
export interface ChatMember {
  id: string; kind: string; name: string; state: string; ownerActorId: string; ownerName?: string; groupAvatar?: string | null;
  role: string; external?: boolean; assistant?: boolean; avatar?: string | null; nickname?: string | null; guestAccess?: string; accessRevision?: number;
}
export type ChatJoinScope = 'any' | 'org_only';
export type ChatJoinVerification = 'open' | 'external_approval' | 'approval_required' | 'closed';
export type ChatInvitePermission = 'managers_only' | 'org_members' | 'all_members';
export type ChatJoinDecision = 'approve' | 'reject' | 'reject_and_ban';
export type ChatJoinSetting = 'joinScope' | 'joinVerification' | 'memberInvitePermission' | 'botInvitePermission';

export interface ChatOrgPolicyLocks {
  joinScope?: 'org_only';
  minExternalVerification?: 'external_approval' | 'approval_required';
  disallowPublicAddress?: boolean;
}

export interface ChatRoom {
  id: string; name: string; kind: string; avatar?: string | null; head?: string; archived: boolean; revision: number;
  created_at: string; updated_at: string; dissolved_at?: string | null;
  assistant?: boolean;
  assistant_device_id?: string | null;
  topic?: string;
  description?: string;
  response_mode?: 'all' | 'mentioned';
  speaking_mode?: 'auto' | 'sequential';
  allow_mention_all_bots?: boolean;
  bot_reply_in_thread?: boolean;
  topic_post_permission?: 'all' | 'managers';
  default_notification_scope?: 'all' | 'mentions';
  chat_mode?: string;
  slowmode_seconds?: number;
  topic_post_slowmode_seconds?: number;
  public_address?: string | null;
  allow_member_mention_all?: boolean; allow_member_invites?: boolean;
  org_id?: string | null; org_name?: string | null;
  join_scope?: ChatJoinScope; join_verification?: ChatJoinVerification;
  member_invite_permission?: ChatInvitePermission; bot_invite_permission?: ChatInvitePermission;
  pending_join_request_count?: number; org_policy_locks?: ChatOrgPolicyLocks | null;
}
export interface ChatBlock {
  type: string; text?: string; fallback?: string; mediaId?: string; caption?: string;
  namespace?: string; schemaRevision?: number; data?: Record<string, Object | null>;
}
export interface ChatAuthor { kind: string; name: string }
export interface ChatReaction { emoji: string; count: number; me: boolean }
export interface ChatMessage {
  id: string; seq: string; authorId: string; author: ChatAuthor; createdAt: string;
  locked?: boolean; title?: string | null; entryMode?: string; entry_mode?: string;
  deleted: boolean; threadRootId: string | null; content: ChatBlock[]; replyCount?: number;
  reactions?: ChatReaction[]; revision?: number; origin?: string; mentions?: string[]; mentionAudience?: string;
}
export interface ChatSendReceipt {
  id: string; seq?: string; revision?: number; createdAt?: string; author?: ChatAuthor; authorId?: string; content?: ChatBlock[];
}
export interface ChatRead { thread_key: string; read_seq: string; muted?: boolean; following?: boolean; notification_scope?: string | null }
export interface ChatAssistantComputer { id: string; name: string }
export interface SnapshotReaction extends ChatReaction { message_id: string }
export interface ChatSnapshot {
  reactions?: SnapshotReaction[];
  assistantComputers?: ChatAssistantComputer[];
  room: ChatRoom; members: ChatMember[]; messages: ChatMessage[]; cursor: string; reads?: ChatRead[];
}
export interface ChatMe { actor: ChatActor; capabilities?: Record<string, Object> }
export interface ChatSendBody {
  operationId: string; content: ChatBlock[]; mentions: string[];
  replyToId?: string; threadRootId?: string; mentionAudience?: string; independentReplies?: boolean;
}
export interface ChatPending {
  owner: string; roomId: string; body: ChatSendBody; state: string; error: string;
}
/** Stable owner contains account, realm and endpoint; auth epoch is fenced by the request closure. */
export interface ChatOutboxStorage {
  read(owner: string): Promise<ChatPending[]>;
  write(owner: string, rows: ChatPending[]): Promise<void>;
}
export type ChatRequest = (path: string, method: string, body?: Object, actorId?: string) => Promise<Object>;
export interface ChatTarget { kind: string; roomId: string; deviceId: string }
export interface ChatMedia { name: string; type: string; size: number | string; url: string }
export type ChatOlderStatus = 'idle' | 'loading' | 'failed';
export interface ChatRoomPage { snapshot: ChatSnapshot; messages: ChatMessage[]; before: string | null; threadRootId: string; verified?: boolean; historyGeneration?: string }
export function validChatId(id: string): boolean {
  return /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(id);
}
export function chatId(id: string): string {
  if (!validChatId(id)) throw new Error('INVALID_CHAT_ID');
  return id;
}
export function chatCursor(seq: string): string {
  if (!/^\d{1,30}$/.test(seq)) throw new Error('INVALID_CHAT_CURSOR');
  return seq.replace(/^0+(?=\d)/, '');
}
/** Decimal comparison retains precision beyond Number.MAX_SAFE_INTEGER. */
export function compareChatSequence(a: string, b: string): number {
  const x = chatCursor(a), y = chatCursor(b);
  return x.length !== y.length ? x.length - y.length : x === y ? 0 : x > y ? 1 : -1;
}
export function chatManager(snapshot: ChatSnapshot, self: string): ChatMember | undefined {
  const rows = snapshot.members.filter((m: ChatMember): boolean => m.state === 'joined'
    && (m.id === self || m.ownerActorId === self) && (m.role === 'owner' || m.role === 'admin'));
  return rows.find((m: ChatMember): boolean => m.role === 'owner')
    ?? rows.find((m: ChatMember): boolean => m.id === self) ?? rows[0];
}
export function chatMessageText(message: ChatMessage): string {
  if (message.deleted) return '';
  return message.content.map((b: ChatBlock): string => b.text ?? b.fallback ?? b.caption ?? '').join('\n');
}
export function putChatMessage(rows: Map<string, ChatMessage>, m: ChatMessage): void {
  const prior = rows.get(m.id);
  if (prior && (m.revision ?? 0) < (prior.revision ?? 0)) return;
  if (!prior || ((prior.replyCount === undefined || m.replyCount !== undefined) && (prior.reactions === undefined || m.reactions !== undefined))) {
    rows.set(m.id, m); return;
  }
  const kept = JSON.parse(JSON.stringify(m)) as ChatMessage;
  kept.replyCount = m.replyCount ?? prior.replyCount; kept.reactions = m.reactions ?? prior.reactions; rows.set(m.id, kept);
}
export function mergeChatMessages(old: ChatMessage[], incoming: ChatMessage[]): ChatMessage[] {
  const rows = new Map<string, ChatMessage>();
  old.forEach((m: ChatMessage): void => { rows.set(m.id, m); });
  incoming.forEach((m: ChatMessage): void => { putChatMessage(rows, m); });
  return Array.from(rows.values()).sort((a: ChatMessage, b: ChatMessage): number => compareChatSequence(a.seq, b.seq));
}
export function chatError(error: Object): string {
  return error instanceof Error ? error.message : 'CHAT_UNAVAILABLE';
}

export class ChatHttpError extends Error {
  readonly code: string;
  readonly status: number;
  readonly retryAt: number;
  readonly slowmodeScope: string;
  constructor(status: number, retryAt: number = 0, code: string = '', slowmodeScope: string = '') {
    super(`HTTP_${status}`);
    this.status = status; this.retryAt = retryAt; this.code = code; this.slowmodeScope = slowmodeScope;
  }
}

export function validateChatMessage(message: ChatMessage): ChatMessage {
  if (!message || !message.author || typeof message.author.name !== 'string' || typeof message.authorId !== 'string'
    || !Array.isArray(message.content) || typeof message.deleted !== 'boolean') throw new Error('INVALID_CHAT_MESSAGE');
  chatId(message.id); chatCursor(message.seq);
  if (message.threadRootId) chatId(message.threadRootId);
  message.content.forEach((block: ChatBlock): void => {
    if (!block || typeof block.type !== 'string'
      || (block.text !== undefined && typeof block.text !== 'string')
      || (block.fallback !== undefined && typeof block.fallback !== 'string')
      || (block.caption !== undefined && typeof block.caption !== 'string')) throw new Error('INVALID_CHAT_CONTENT');
  }); return message;
}

export function postedChatMessage(receipt: ChatSendReceipt, body: ChatSendBody, self: ChatActor): ChatMessage | null {
  if (receipt.author && receipt.authorId && Array.isArray(receipt.content)) return validateChatMessage(receipt as ChatMessage);
  if (!/^\d{1,30}$/.test(receipt.seq ?? '')) return null;
  return { id: receipt.id, seq: receipt.seq as string, revision: receipt.revision ?? 1, authorId: self.id,
    author: { kind: self.kind, name: self.name }, createdAt: receipt.createdAt || new Date().toISOString(), deleted: false,
    threadRootId: body.threadRootId ?? null, content: body.content, mentions: body.mentions, mentionAudience: body.mentionAudience };
}

export interface ChatDeltaData { conversationId?: string; hidden?: boolean; revision?: number; message?: ChatMessage; threadRootId?: string | null }
export interface ChatDelta { type: string; entityId?: string; data?: ChatDeltaData }
export interface ChatDeltaBatch { cursor: string; changes: ChatDelta[]; hasMore?: boolean }

export interface ChatMentionsPage { messages: ChatMessage[]; hasMore: boolean }

export interface ChatListState { conversationId: string; hidden: boolean; revision: number }

export interface ChatThreadRow { root: ChatMessage | null; latestReply: ChatMessage | null; replyCount: number }
export interface ChatThreadPage { threads: ChatThreadRow[]; hasMore: boolean; nextBefore: string | null }
export interface ChatExecution {
  id: string; conversation_id?: string; bot_id: string; requester_id?: string; source_message_id: string;
  status: string; epoch: number; plan_id?: string | null; target_thread_root_id?: string | null; threadRootId?: string | null;
}
export function executionTopic(row: ChatExecution, room: ChatRoom, source?: ChatMessage): string {
  if ((row.conversation_id && row.conversation_id !== room.id) || row.plan_id
    || !['queued', 'running', 'needs_input'].includes(row.status)) return '';
  if (row.target_thread_root_id !== undefined) return row.target_thread_root_id ?? '';
  if (row.threadRootId !== undefined) return row.threadRootId ?? '';
  if (!source || source.deleted || source.id !== row.source_message_id) return '';
  return source.threadRootId ?? (room.chat_mode === 'topic' ? source.id : '');
}
