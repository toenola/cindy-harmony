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

export async function loadGroupProcess(
  ref: BotGroupProcessRef, read: (clientId: string) => Promise<BotGroupProcessMessage[]>, cancelled: () => boolean,
) {
  const messages = await readBotGroupProcessMessages(ref, read, cancelled)
  const process = projectBotGroupProcess(messages, false)
  const entries = process.segments.flatMap(segment => segment.kind === 'content'
    ? [{ id: segment.key, kind: 'text', value: segment.item.text ?? '' }]
    : segment.items.flatMap(item => item.kind === 'thinking'
      ? [{ id: item.key, kind: 'thinking', value: '' }]
      : (item.toolCalls ?? []).map(tool => ({ id: tool.clientId, kind: 'tool', value: tool.toolName ?? '' }))))
  return { entries, durationMs: process.durationMs ?? -1 }
}

export { parseBotGroupAttachmentLinkHref } from '../../../../packages/maker-shared/src/botGroupAttachmentLinks'
