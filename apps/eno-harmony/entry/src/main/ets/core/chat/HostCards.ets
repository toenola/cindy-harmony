import { GroupPlan, GroupStep, canSkipBotGroupPlanStep, nextPlanAction } from './groupCards';
import { ChatResource, ChatResourceAction, ChatResourceBlock } from './ChatResourceAdapter';

export interface GroupMember { botId: string; name: string; actorKind?: string; status: string; isOwned?: boolean }
export interface LiveTask {
  taskId: string; deviceId?: string; title?: string; state?: string; requesterName?: string; summary?: string; openable?: boolean; prUrl?: string
}
interface Process { groupId: string; deviceId: string; sessionId?: string; clientId?: string; executionId?: string; durationMs?: number; startedTasks?: LiveTask[] }
interface PlanRef { id: string }
export interface GroupData {
  openPlan?: PlanRef; plans?: GroupPlan[]; members?: GroupMember[]; archived?: boolean; dissolvedAt?: number; supportsGroupExecution?: boolean
}
export interface HostCard {
  kind: string; planId?: string; task?: LiveTask; liveTasks?: LiveTask[]; liveTask?: LiveTask; process?: Process
}
export function groupData(resource: ChatResource): GroupData {
  return resource.blocks.find((b: ChatResourceBlock) => b.primitive === 'bot-group-chat')!.data as Object as GroupData;
}
export function messagePlan(resource: ChatResource, card: HostCard): GroupPlan | undefined {
  return card.kind === 'plan' ? groupData(resource).plans?.find((p: GroupPlan) => p.id === card.planId) : undefined;
}
export function hostChatBody(content: string, resource?: ChatResource | null, card?: HostCard): string {
  return resource && card && messagePlan(resource, card) ? '' : content;
}
export function liveTasks(card: HostCard): LiveTask[] {
  return card.liveTasks ?? (card.liveTask ? [card.liveTask] : []);
}
export function privateTasks(card: HostCard, group: string): LiveTask[] {
  if (card.process?.groupId !== group) return [];
  const ids = new Set<string>(liveTasks(card).map((task: LiveTask) => task.taskId));
  return (card.process.startedTasks ?? []).filter((task: LiveTask) => !ids.has(task.taskId));
}
export function planAllowed(resource: ChatResource, plan: GroupPlan, action: string, step?: GroupStep): boolean {
  const data = groupData(resource);
  if (data.supportsGroupExecution === false || data.archived || data.dissolvedAt ||
    data.openPlan?.id !== plan.id || plan.canManage === false) return false;
  const id = ['reassign','skip','remove'].includes(action) ? 'plan-edit' : 'plan-' + action;
  if (resource.actions?.some((a: ChatResourceAction): boolean => a.id === id && a.disabled === true)) return false;
  if (action === 'auto-continue') return plan.kind === 'work' && plan.canManage === true && plan.canSetAutoContinue === true &&
    typeof plan.autoContinue === 'boolean' && ['proposed','running','waiting'].includes(plan.status);
  if (action === 'skip') return !!step && canSkipBotGroupPlanStep(plan, step);
  if (action === 'reassign') return !!step && (plan.status === 'proposed' ||
    (plan.kind !== 'talk' && plan.status === 'waiting' && ['pending','failed'].includes(step.status)));
  if (action === 'remove') return !!step && plan.status === 'proposed' && plan.steps.length > 1;
  if (action === 'start' || action === 'dismiss') return plan.status === 'proposed';
  return !!action && nextPlanAction(plan) === action;
}
