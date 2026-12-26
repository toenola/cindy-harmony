export interface GroupMentionContext {
  mode: string; messages?: Object[]; quoteMessageId?: string; quoteAuthorName?: string; activeSpeakerIds?: string[]; topicText?: string
}
export interface GroupMentionRequest {
  query: string; all?: string; direct: boolean; assistantEnabled: boolean; context: GroupMentionContext
}
export interface GroupMentionOption { id: string; label: string; hint: string; dividerBefore: boolean }
export function serverMentionOptions(members: Object[], selfId: string, messages: Object[], root: Object | undefined,
  input: GroupMentionRequest): GroupMentionOption[]
export function hostMentionOptions(members: Object[], input: GroupMentionRequest): GroupMentionOption[]
