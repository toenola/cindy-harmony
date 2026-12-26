import { createBotGroupMentionSearch } from '../../../../packages/maker-shared/src/botGroupMemberSearch'
import { readBotGroupQuote } from '../../../../packages/maker-shared/src/botGroupQuote'
import { chatMessageMentions } from '../../../mobile/src/session/botGroupMentions'
import { botGroupMentionOptions, chatGroupMemberName, chatGroupMentionRoster, chatGroupOwnerName, collectBotGroupMentionContextIds,
  isActiveBotGroupMember, sortBotGroupMentionCandidates, type BotGroupMentionContextInput } from '../../../../packages/maker-shared/src/botGroupPresentation'

type View = Parameters<typeof chatGroupMentionRoster>[0][number]
type ServerMember = Parameters<typeof chatGroupMemberName>[0] & { kind: string; displayName?: string; [key: string]: unknown }
type ServerMessage = Parameters<typeof chatMessageMentions>[0] & {
  id: string; authorId: string; deleted: boolean; origin?: string; title?: string | null
  author: { name: string; kind: string }; content: { type: string; text?: string; fallback?: string }[]
}
interface Request {
  query: string; all?: string; direct: boolean; assistantEnabled: boolean; context: BotGroupMentionContextInput
}

function rank(members: readonly View[], input: Request) {
  const candidates = sortBotGroupMentionCandidates(
    chatGroupMentionRoster(members, input.direct ? 'direct' : undefined, input.assistantEnabled).filter(isActiveBotGroupMember))
  if (!candidates.length) return []
  const contextIds = collectBotGroupMentionContextIds(candidates, input.context)
  const matches = createBotGroupMentionSearch(candidates, { contextIds })(input.query)
  return botGroupMentionOptions(matches, input.query, { all: input.all }, { mode: input.context.mode, contextIds }).map(option => ({
    id: option.kind === 'member' ? option.member.botId : '',
    label: option.label,
    hint: option.kind !== 'member' ? option.kind : option.ownBuddy ? 'ownBuddy' : option.badge ?? option.recommended ?? '',
    dividerBefore: option.dividerBefore === true,
  }))
}

function serverMessage(message: ServerMessage) {
  return {
    id: message.id, authorBotId: message.authorId, authorName: message.author.name, deleted: message.deleted,
    kind: message.origin === 'system' ? 'notice' : 'message', title: message.title, mentions: chatMessageMentions(message),
    content: message.content.flatMap(block => block.type === 'media' ? [] : [block.text ?? block.fallback ?? '']).join('\n'),
    quote: message.origin === 'system' ? null : readBotGroupQuote(message.content),
  }
}

export function serverMentionOptions(members: readonly ServerMember[], selfId: string, messages: readonly ServerMessage[],
  root: ServerMessage | undefined, input: Request) {
  const owners = input.assistantEnabled ? members : members.filter(member => member.assistant !== true)
  const views = members.filter(member => member.state === 'joined').map(member => ({
    ...member, botId: member.id, actorId: member.id, actorKind: member.kind, status: 'active',
    name: chatGroupMemberName(member, owners), displayName: member.displayName ?? (member.kind === 'bot' ? member.name : undefined),
    isSelf: member.id === selfId, isOwned: member.ownerActorId === selfId, ownerName: chatGroupOwnerName(member, owners),
  })) as unknown as View[]
  return rank(views, { ...input, context: { ...input.context, messages: messages.map(serverMessage),
    rootMessage: root ? serverMessage(root) : null } })
}

export const hostMentionOptions = rank
