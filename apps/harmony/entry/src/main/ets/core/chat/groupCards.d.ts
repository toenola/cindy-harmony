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
