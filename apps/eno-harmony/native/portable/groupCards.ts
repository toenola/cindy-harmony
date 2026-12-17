import { canSkipBotGroupPlanStep, botGroupPlanStepState, botGroupPlanFollowUp } from '../../../../packages/maker-shared/src/botGroupPresentation'
export { chatGroupMemberName } from '../../../../packages/maker-shared/src/botGroupPresentation'
export { attachmentPreviewKind } from '../../../../packages/maker-shared/src/attachmentPreview'
export { canSkipBotGroupPlanStep, botGroupPlanStepState }
export function nextPlanAction(plan: Parameters<typeof botGroupPlanFollowUp>[0]) {
  return botGroupPlanFollowUp(plan)?.kind ?? ''
}
export { BOT_GROUP_SLOWMODE_PRESET_SECONDS, activeBotGroupSlowmodeSeconds, canLockBotGroupTopic,
  computeBotGroupSlowmodeCooldownMs } from '../../../../packages/maker-shared/src/botGroupChat'
