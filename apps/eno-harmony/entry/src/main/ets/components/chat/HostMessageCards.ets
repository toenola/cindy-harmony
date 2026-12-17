import { safeErrorMessage } from '../../core/tasks/TaskModels';
import { AppServices } from '../../core/AppServices';
import { ChatOwnedTaskTarget } from '../../core/chat/ChatCards';
import { ChatResourceStore } from '../../core/chat/ChatResourceStore';
import { GroupPlan, GroupStep, botGroupPlanStepState } from '../../core/chat/groupCards';
import { HostCard, GroupMember, LiveTask, groupData, liveTasks, privateTasks, messagePlan, planAllowed } from '../../core/chat/HostCards';
import { PresenceSnapshot } from '../../core/device-link/DlProtocol';
import { taskDisplayTitle } from '../../pages/TaskListPresentation';
import { openPrLink } from '../SessionPrLinks';
import { UiActionButton, UiActionKind } from '../common/UiActions';
import { GlassListDivider } from '../common/GlassListDivider';
import { UiCard, UiListRow } from '../common/UiList';
import { UiCardSurface } from '../common/UiSurfaceModifiers';
import { UI_FONT_BODY, UI_FONT_SECONDARY, UI_SPACE_GROUP, UI_SPACE_INLINE, UI_SPACE_PAGE, UI_SPACE_TIGHT,
  UI_TOUCH_TARGET_MIN } from '../UiKit';

@Component
export struct HostMessageCards {
  store!: ChatResourceStore;
  card!: HostCard;
  @Prop foreground: boolean = true;
  onTask: (target: ChatOwnedTaskTarget) => void = () => {};
  @State pending: boolean = false;
  @State failed: boolean = false;
  @State pick: number = -1;
  private online(): boolean {
    const app = AppServices.instance;
    return this.foreground && app.client.getStatus() === 'online' && app.tasks.deviceList.some((d: PresenceSnapshot) =>
      d.deviceId === this.store.adapter.deviceId && d.remoteControlEnabled && d.online);
  }
  private allowed(plan: GroupPlan, action: string, step?: GroupStep): boolean {
    return !!this.store.resource && planAllowed(this.store.resource, plan, action, step);
  }
  private candidates(): GroupMember[] {
    return (groupData(this.store.resource!).members ?? []).filter((m: GroupMember) =>
      m.status === 'active' && (!m.actorKind || m.actorKind === 'bot'));
  }
  private async act(plan: GroupPlan, action: string, step?: GroupStep, bot?: string): Promise<void> {
    if (this.pending || !this.online() || !this.allowed(plan, action, step)) return;
    const input: Record<string, Object> = {};
    input['planId'] = plan.id;
    if (step) {
      input['position'] = step.position;
      input['action'] = action;
      if (bot) input['botId'] = bot;
      if (action === 'skip' && step.executionId) input['executionId'] = step.executionId;
    }
    if (action === 'auto-continue') {
      input['autoContinue'] = !plan.autoContinue;
      if (plan.revision !== undefined) input['expectedPlanRevision'] = plan.revision;
    }
    this.pick = -1;
    this.failed = false;
    this.pending = true;
    try { await this.store.perform(step ? 'plan-edit' : 'plan-' + action, input); }
    catch (err) {
      if (/CONFLICT|REVISION/.test(safeErrorMessage(err))) await this.store.refresh();
      this.failed = true;
    } finally { this.pending = false; }
  }
  private status(state: string): Resource {
    switch (state) {
      case 'proposed': return $r('app.string.vh_proposal');
      case 'pending': return $r('app.string.vh_pending');
      case 'waiting': return $r('app.string.vh_paused');
      case 'started':
      case 'running': return $r('app.string.vh_running');
      case 'queued': return $r('app.string.vh_queued');
      case 'superseded': return $r('app.string.vh_superseded');
      case 'dismissed':
      case 'cancelled': return $r('app.string.vh_cancelled');
      case 'stopped': return $r('app.string.vh_stopped');
      case 'done':
      case 'completed': return $r('app.string.vh_done');
      case 'idle': return $r('app.string.vh_idle');
      case 'timed-out': return $r('app.string.vh_timeout');
      case 'skipped': return $r('app.string.vh_skipped');
      case 'failed': return $r('app.string.vh_failed_task');
      default: return $r('app.string.vh_ref');
    }
  }
  private target(task: LiveTask): string {
    return task.deviceId || this.card.process?.deviceId || this.store.adapter.deviceId;
  }
  private title(task: LiveTask, restricted: boolean): ResourceStr {
    if (restricted) {
      const session = AppServices.instance.tasks.findSessionById(task.taskId, this.target(task));
      return session ? taskDisplayTitle(session) : $r('app.string.vh_ref');
    }
    return task.title || $r('app.string.vh_ref');
  }
  @Builder
  taskRow(task: LiveTask, restricted: boolean) {
    Column({ space: UI_SPACE_TIGHT }) {
      Row({ space: UI_SPACE_INLINE }) {
        Text(this.title(task, restricted)).fontSize(UI_FONT_BODY).fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary')).layoutWeight(1)
        if (task.state) { Text(this.status(task.state)).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary')) }
        if ((restricted || task.openable) && task.taskId && this.target(task)) {
          UiActionButton({ label: $r('app.string.vh_open'), kind: UiActionKind.Primary, compact: true,
            onAction: () => this.onTask({ deviceId: this.target(task), sessionId: task.taskId, clientId: '', executionId: '', kind: 'task' }) })
        }
      }
      if (task.requesterName) { Text(task.requesterName).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary')) }
      if (task.summary) { Text(task.summary).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_primary')) }
      if (task.prUrl) {
        UiActionButton({ label: $r('app.string.vh_pr'), compact: true, onAction: () => openPrLink(this.getUIContext(), task.prUrl!) })
      }
    }.padding(UI_SPACE_GROUP).width('100%').alignItems(HorizontalAlign.Start).attributeModifier(new UiCardSurface(false, true))
  }
  @Builder
  planRow(plan: GroupPlan) {
    Column({ space: UI_SPACE_INLINE }) {
      Row({ space: UI_SPACE_INLINE }) {
        Text(plan.kind === 'talk' ? $r('app.string.vh_talk') : $r('app.string.vh_work')).fontSize(UI_FONT_BODY)
          .fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
        Text(this.status(plan.status)).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
      }
      ForEach(plan.steps, (step: GroupStep) => {
        Column({ space: UI_SPACE_TIGHT }) {
          Row({ space: UI_SPACE_INLINE }) {
            Text(step.botName).fontSize(UI_FONT_SECONDARY).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary')).layoutWeight(1)
            Text(this.status(step.executionStatus === 'queued' && step.status === 'running' ? 'queued' : botGroupPlanStepState(plan, step)))
              .fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
          }
          Text(step.task).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_primary'))
          if (this.resultText(step)) { Text(this.resultText(step)).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary')) }
          Row() {
            if (this.allowed(plan, 'skip', step)) {
              UiActionButton({ label: $r('app.string.vh_skip'), compact: true, onAction: () => { void this.act(plan, 'skip', step); } })
            }
            if (this.allowed(plan, 'reassign', step)) {
              UiActionButton({ label: $r('app.string.vh_assign'), compact: true,
                onAction: () => { this.pick = this.pick === step.position ? -1 : step.position; } })
            }
            if (this.allowed(plan, 'remove', step)) {
              UiActionButton({ label: $r('app.string.vh_remove'), kind: UiActionKind.Danger, compact: true,
                onAction: () => { void this.act(plan, 'remove', step); } })
            }
          }.enabled(this.online() && !this.pending)
          if (this.pick === step.position) {
            UiCard({ inset: 0, outlined: true }) {
              ForEach(this.candidates(), (member: GroupMember, index: number) => {
                if (index > 0) GlassListDivider({ start: UI_SPACE_PAGE })
                UiListRow({ label: member.name, checkedRow: member.botId === step.botId,
                  rowEnabled: this.online() && !this.pending,
                  onRowClick: () => { if (member.botId !== step.botId) void this.act(plan, 'reassign', step, member.botId); } })
              }, (member: GroupMember, index: number) => JSON.stringify([index, member.botId, member.name]))
            }
          }
        }.alignItems(HorizontalAlign.Start)
      }, (step: GroupStep) => JSON.stringify([plan.id, step.position, step]))
      if (this.allowed(plan, 'auto-continue')) {
        Row({ space: UI_SPACE_INLINE }) {
          Text($r('app.string.vh_auto')).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_primary')).layoutWeight(1)
          Toggle({ type: ToggleType.Switch, isOn: plan.autoContinue }).enabled(!this.pending && this.online())
            .onChange((on: boolean) => { if (on !== plan.autoContinue) void this.act(plan, 'auto-continue'); })
        }.width('100%').constraintSize({ minHeight: UI_TOUCH_TARGET_MIN })
      }
      Row({ space: UI_SPACE_INLINE }) {
        if (this.allowed(plan, 'start')) {
          UiActionButton({ label: $r('app.string.vh_start'), kind: UiActionKind.Primary, onAction: () => { void this.act(plan, 'start'); } })
        }
        if (this.allowed(plan, 'dismiss')) {
          UiActionButton({ label: $r('app.string.vh_dismiss'), onAction: () => { void this.act(plan, 'dismiss'); } })
        }
        if (this.allowed(plan, 'continue')) {
          UiActionButton({ label: $r('app.string.vh_resume'), onAction: () => { void this.act(plan, 'continue'); } })
        }
        if (this.allowed(plan, 'retry')) {
          UiActionButton({ label: $r('app.string.vh_retry'), onAction: () => { void this.act(plan, 'retry'); } })
        }
      }.enabled(this.online() && !this.pending)
      if (this.failed) { Text($r('app.string.vh_error')).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.danger')) }
    }.width('100%').padding(UI_SPACE_GROUP).alignItems(HorizontalAlign.Start).attributeModifier(new UiCardSurface(false, true))
  }
  private resultText(step: GroupStep): string {
    return this.store.messages.find(row => row.id === step.resultMessageId && row.card?.planId === this.card.planId && !row.deleted)?.content ?? '';
  }
  build() {
    Column({ space: UI_SPACE_INLINE }) {
      if (this.store.resource && messagePlan(this.store.resource, this.card)) {
        this.planRow(messagePlan(this.store.resource, this.card)!)
      }
      if (this.card.task) { this.taskRow(this.card.task, false) }
      ForEach(liveTasks(this.card), (task: LiveTask) => { this.taskRow(task, false) },
        (task: LiveTask) => JSON.stringify([task.taskId, task]))
      ForEach(privateTasks(this.card, this.store.groupId), (task: LiveTask) => { this.taskRow(task, true) },
        (task: LiveTask) => JSON.stringify([task.taskId, task]))
    }.width('100%')
  }
}
