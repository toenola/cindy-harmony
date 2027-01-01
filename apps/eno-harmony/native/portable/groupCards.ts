import { canSkipBotGroupPlanStep, botGroupPlanStepState, botGroupPlanFollowUp } from '../../../../packages/maker-shared/src/botGroupPresentation'
export { chatGroupMemberName, isBotGroupListMessage, botGroupListTaskTitle } from '../../../../packages/maker-shared/src/botGroupPresentation'
export { attachmentPreviewKind } from '../../../../packages/maker-shared/src/attachmentPreview'
export { canSkipBotGroupPlanStep, botGroupPlanStepState }
export function nextPlanAction(plan: Parameters<typeof botGroupPlanFollowUp>[0]) {
  return botGroupPlanFollowUp(plan)?.kind ?? ''
}
export { BOT_GROUP_SLOWMODE_PRESET_SECONDS, activeBotGroupSlowmodeSeconds, canLockBotGroupTopic,
  computeBotGroupSlowmodeCooldownMs, readBotGroupAssistantNotice, isBotGroupAssistantNoticeHidden } from '../../../../packages/maker-shared/src/botGroupChat'

import { botGroupMentionTone } from '../../../../packages/maker-shared/src/botGroupMentions'
import { chatGroupOwnerName } from '../../../../packages/maker-shared/src/botGroupPresentation'
import { botGroupMemberMentionLabels, botGroupMentionMember, chatMessageMentions, KNOWN_BOT_GROUP_ALL_LABELS,
  KNOWN_BOT_GROUP_ALL_BOTS_LABELS, LEGACY_BOT_GROUP_ALL_BOTS_LABELS, splitMobileBotGroupMentionSegments,
  type BotGroupMentionContext } from '../../../mobile/src/session/botGroupMentions'

type Member = Parameters<typeof chatGroupOwnerName>[0]
export function chatMentionSegments(text: string, message: Parameters<typeof chatMessageMentions>[0],
  roster: Member[], selfMemberId: string) {
  if (!/[@＠]/.test(text)) return [{ text, tone: 'text' }]
  const members = roster.map(member => ({
    ...member, botId: member.id, actorKind: member.kind, ownerName: chatGroupOwnerName(member, roster),
  })) as BotGroupMentionContext['members']
  const allLabels = KNOWN_BOT_GROUP_ALL_LABELS
  const allBotsLabels = [...KNOWN_BOT_GROUP_ALL_BOTS_LABELS, ...LEGACY_BOT_GROUP_ALL_BOTS_LABELS]
  const labels = [...allLabels, ...allBotsLabels, ...members.flatMap(botGroupMemberMentionLabels)]
  const mentions = chatMessageMentions(message)
  const context = { members, mentions, serverBacked: true, allLabels, allBotsLabels, labels, selfMemberId, onPress() {} }
  return splitMobileBotGroupMentionSegments(text, labels, context).map(segment => {
    if (!segment.mention) return { text: segment.text, tone: 'text' }
    const member = botGroupMentionMember(segment.text, context)
    return { text: segment.text, tone: botGroupMentionTone(segment.text, mentions, allLabels, allBotsLabels, member?.botId, selfMemberId) }
  })
}

import { readBotGroupProcessMessages, projectBotGroupProcess, type BotGroupProcessMessage, type BotGroupProcessRef } from '../../../../packages/maker-shared/src/botGroupProcess'
import { projectWorkActivities, resolveWorkStepState, summarizeTeammateWork, type ProjectedToolActivity } from '../../../../packages/maker-shared/src/workActivityProjection'
import { describeToolUse, type ToolUseDescriptor } from '../../../../packages/maker-shared/src/toolUseDescriptor'

function processLine(descriptor: ToolUseDescriptor, key = '', hasError = false) {
  const named = descriptor.kind === 'command' && !descriptor.command
    ? { ...descriptor, command: descriptor.toolName } : descriptor
  return { kind: 'tool', key, toolName: descriptor.toolName, descriptor: named, status: 'done', hasError }
}

function toolLine(activity: ProjectedToolActivity) {
  const { toolName, toolInput } = activity.message
  const source = describeToolUse(toolName ?? '', toolInput, activity.message)
  const descriptor = source.kind === 'command' && activity.intentOverride && !source.description
    ? { ...source, intent: activity.intentOverride } : source
  return processLine(descriptor, activity.key, resolveWorkStepState(activity, source) === 'error')
}

export async function loadGroupProcess(
  ref: BotGroupProcessRef, read: (clientId: string) => Promise<BotGroupProcessMessage[]>, cancelled: () => boolean,
) {
  const messages = await readBotGroupProcessMessages(ref, read, cancelled)
  const process = projectBotGroupProcess(messages, false)
  const segments = process.segments.map(segment => {
    if (segment.kind === 'content') return { id: segment.key, kind: 'text', text: segment.item.text ?? '', lines: [] }
    const { activities } = projectWorkActivities(segment.items, false, true)
    const { latestTool } = summarizeTeammateWork(activities)
    return { id: segment.key, kind: 'work', text: '', ...(latestTool ? { title: processLine(latestTool) } : {}),
      lines: activities.flatMap(activity => activity.kind === 'tool' ? [toolLine(activity)] : []) }
  })
  return { segments, durationMs: process.durationMs ?? -1 }
}

export { parseBotGroupAttachmentLinkHref } from '../../../../packages/maker-shared/src/botGroupAttachmentLinks'

export { GROUP_MENTION_READ_MS, hasReadableGroupMention } from '../../../../packages/maker-shared/src/botGroupMentions'
export { BOT_GROUP_TOPIC_TITLE_MAX_CHARS, normalizeBotGroupTopicTitle, limitBotGroupTopicTitleEdit } from '../../../../packages/maker-shared/src/botGroupChat'
import { canRenameBotGroupTopic, normalizeBotGroupTopicTitle, readBotGroupThreadShareCard } from '../../../../packages/maker-shared/src/botGroupChat'
type ShareMessage = Parameters<typeof readBotGroupThreadShareCard>[0]
export function canRenameChatTopic(message: ShareMessage & {
  authorId: string; author: { kind: string }; threadRootId: string | null; title?: string | null
  origin?: string; deleted: boolean; entryMode?: 'standard' | 'topic'; entry_mode?: 'standard' | 'topic'
  content: { type?: string; namespace?: string }[]
}, viewer: { supported: boolean; chatMode?: 'standard' | 'topic'; id: string; role?: 'owner' | 'admin' | 'member' }) {
  return canRenameBotGroupTopic({
    supportsTopicRename: viewer.supported, chatMode: viewer.chatMode, viewerActorId: viewer.id, viewerRole: viewer.role,
    threadRootId: message.threadRootId, messageAuthorId: message.authorId, messageOrigin: message.origin, deleted: message.deleted,
    messageAuthorKind: message.author.kind as 'human', title: message.title, entryMode: message.entryMode ?? message.entry_mode,
    isSpecialCard: message.content.some(block => block.type === 'card' && block.namespace === 'cindy.plan')
      || Boolean(readBotGroupThreadShareCard(message)),
  })
}
export function chatTopicTitle(message: { threadRootId: string | null; origin?: string; title?: string | null }) {
  return message.threadRootId || message.origin === 'system' ? '' : normalizeBotGroupTopicTitle(message.title) ?? ''
}
export { isUnreadGroupMentionForSelf } from '../../../../packages/maker-shared/src/teammateStatus'

import { parsePluginCatalogPage, parsePluginResolveResponse } from '../../../../packages/plugin-protocol/src/catalog'
import { parsePublicPluginPresentation } from '../../../../packages/plugin-protocol/src/publicPresentation'
import { publicGroupPlugin, marketPluginPreviews } from '../../../../packages/maker-shared/src/botGroupPluginShare'
export { buildBotGroupPluginCard, readBotGroupPluginCard, groupPluginSharePath, groupPluginCaption } from '../../../../packages/maker-shared/src/botGroupPluginShare'
export { groupPluginUrls, groupPluginPresentation } from '../../../../packages/maker-shared/src/botGroupPluginPreview'
export function visiblePlugin(item: {scope:string,id:string}, id:string, scope:string) {
  return item.scope === scope && (scope === 'public' || (scope === 'organization' && item.id === id))
}
function shareItem(item: {id:string,name:string,scope:string,description?:string|null}) {
  return {pluginId:item.id, name:item.name, scope:item.scope, description:item.description ?? ''}
}
export function groupPluginPage(value:unknown,scope:string) {
  const page=parsePluginCatalogPage(value)
  if(scope==='organization' && page.organizationAccessError) throw Error(page.organizationAccessError.code)
  return {items:page.plugins.filter(p=>p.scope===scope).map(shareItem),cursor:page.nextCursor ?? ''}
}
const marketReads = {public:marketPluginPreviews(), organization:marketPluginPreviews()}
let shareOwner = {epoch:-1}
export function batchGroupPlugin(epoch:number,scope:'public'|'organization',id:string,read:(body:string)=>Promise<unknown>) {
  if(shareOwner.epoch!==epoch) shareOwner={epoch}
  return marketReads[scope](shareOwner,id,async ids=>{
    const targets=ids.map((pluginId,i)=>({key:String(i),pluginId}))
    const page=parsePluginResolveResponse(await read(JSON.stringify({targets})),targets)
    if(scope==='organization' && page.organizationAccessError) throw Error(page.organizationAccessError.code)
    return page.results.flatMap(row=>{
      const pluginId=targets[Number(row.key)]?.pluginId
      if(!pluginId || row.status!=='available' || !visiblePlugin(row.plugin,pluginId,scope)) return []
      return [{...shareItem(row.plugin),pluginId}]
    })
  })
}
export function groupPluginShareDetail(value:unknown,url:string) {
  const item=publicGroupPlugin(value,url,parsePublicPluginPresentation)
  return item ? {...item,scope:'public',description:item.description ?? ''} : null
}
