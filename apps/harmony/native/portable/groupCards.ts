import { canSkipBotGroupPlanStep, botGroupPlanStepState, botGroupPlanFollowUp } from '../../../../packages/maker-shared/src/botGroupPresentation'
export { canSkipBotGroupPlanStep, botGroupPlanStepState }
export function nextPlanAction(plan: Parameters<typeof botGroupPlanFollowUp>[0]) {
  return botGroupPlanFollowUp(plan)?.kind ?? ''
}
