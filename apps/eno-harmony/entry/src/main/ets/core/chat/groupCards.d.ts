export function chatGroupMemberName(member: Object, members: Object[]): string
export function isBotGroupListMessage(message: Object): boolean
export function botGroupListTaskTitle(message: Object): string | undefined
export interface GroupAssistantNotice { type: string; requesterId: string | null; reason?: string }
export function readBotGroupAssistantNotice(message: Object): GroupAssistantNotice | null
export function isBotGroupAssistantNoticeHidden(notice: GroupAssistantNotice, selfId: string): boolean
export function attachmentPreviewKind(name: string, mimeType?: string): string
export interface GroupStep {
  position: number; botId: string; botName: string; task: string; status: string; canStop?: boolean
  resultMessageId?: string; executionId?: string; executionStatus?: string
}
export interface GroupPlan {
  id: string; kind?: string; status: string; steps: GroupStep[]; currentStep: number | null
  canManage?: boolean; supportsPendingSkip?: boolean; canSetAutoContinue?: boolean; autoContinue?: boolean; revision?: number
}
export function botGroupPlanStepState(plan: GroupPlan, step: GroupStep): string
export function canSkipBotGroupPlanStep(plan: GroupPlan, step: GroupStep): boolean
export function nextPlanAction(plan: GroupPlan): string
export const BOT_GROUP_SLOWMODE_PRESET_SECONDS: number[]
export interface GroupInterval {
  supportsSlowmode: boolean; chatMode?: string; threadRootId: string; slowmodeSeconds?: number;
  topicPostSlowmodeSeconds?: number; viewerRole?: string; viewerActorKind?: string
}
export interface GroupLock {
  supportsTopicLock: boolean; chatMode?: string; viewerRole?: string; threadRootId: string | null;
  messageAuthorKind: string; messageOrigin?: string; deleted: boolean; locked?: boolean
}
export interface GroupCooldown { intervalSeconds: number; lastSentAt: number; serverRetryAt: number; now: number }
export function activeBotGroupSlowmodeSeconds(input: GroupInterval): number
export function canLockBotGroupTopic(input: GroupLock): boolean
export function computeBotGroupSlowmodeCooldownMs(input: GroupCooldown): number
export interface ChatMentionSegment { text: string; tone: string }
export function chatMentionSegments(text: string, message: Object, roster: Object[], selfMemberId: string): ChatMentionSegment[]

export interface GroupProcessSegment {
  id: string; kind: string; text: string; title?: Record<string, Object>; lines: Record<string, Object>[]
}
export interface GroupProcessView { segments: GroupProcessSegment[]; durationMs: number }
export function loadGroupProcess(ref: Object, read: (clientId: string) => Promise<Object[]>, cancelled: () => boolean): Promise<GroupProcessView>
export function parseBotGroupAttachmentLinkHref(url: string): string | null
export const GROUP_MENTION_READ_MS: number
export function hasReadableGroupMention(visibleHeight: number, messageHeight: number, viewportHeight: number): boolean
export const BOT_GROUP_TOPIC_TITLE_MAX_CHARS: number
export function normalizeBotGroupTopicTitle(raw: string | null | undefined): string | null
export function limitBotGroupTopicTitleEdit(value: string, previous?: string, unchangedSuffix?: string): string
export interface GroupRenameViewer { supported: boolean; chatMode?: string; id: string; role?: string }
export function canRenameChatTopic(message: Object, viewer: GroupRenameViewer): boolean
export function chatTopicTitle(message: Object): string
export function isUnreadGroupMentionForSelf(message: Object, selfId: string): boolean

export interface SharePlugin {pluginId:string; scope:string; name:string; description:string}
export interface SharePage {items:SharePlugin[]; cursor:string}
export interface ShareTarget {pluginId:string; scope:string}
export interface PluginPresentation {caption:string; market?:ShareTarget}
export function buildBotGroupPluginCard(id:string,scope:string,name:string,label?:string):Object
export function readBotGroupPluginCard(message:Object):Object | undefined
export function groupPluginSharePath(url:string,base:string):string|null
export function groupPluginUrls(text:string,base:string):string[]
export function groupPluginPresentation(text:string,card:Object|undefined,links:Object[]):PluginPresentation|null
export function groupPluginPage(value:Object,scope:string):SharePage
export function batchGroupPlugin(epoch:number,scope:string,id:string,read:(body:string)=>Promise<Object>):Promise<SharePlugin|null|undefined>
export function groupPluginShareDetail(value:Object,url:string):SharePlugin|null
