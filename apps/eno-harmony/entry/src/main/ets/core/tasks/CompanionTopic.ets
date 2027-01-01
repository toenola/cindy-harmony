export interface CompanionTopic {
  title?: string;
  pinnedAt?: string;
  unreadCount?: number;
  lastMessageAt?: number;
  botId: string;
  sessionId: string;
  rootSessionId: string;
  rootClientId: string;
}
