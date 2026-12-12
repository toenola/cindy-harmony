import { AppServices } from '../../core/AppServices';
import { OrcaWorker } from '../../core/tasks/OrcaCollaboration';
import { RemoteSession } from '../../core/tasks/TaskModels';
import { dispatchSnapshot, memberPatch } from '../../core/tasks/OrcaAssignment';
import { UiActionButton } from '../common/UiActions';
import { uiConfirm, uiConfirmCopy } from '../common/UiOverlay';

@Component
export struct OrcaMemberSheet {
  device: string = '';
  session: RemoteSession = new RemoteSession();
  closePanel: () => void = () => {};
  @State private members: OrcaWorker[] = [];
  @State private selected: string = '';
  @State private role: string = '';
  @State private label: string = '';
  @State private assignment: string = '';
  @State private notice: string = '';
  @State private busy: boolean = false;
  private alive: boolean = false;
  private epoch: number = 0;
  private attempt: string = '';
  private snapshot: number = 0;
  private used: Set<number> = new Set();
  private unsubscribe?: () => void;

  aboutToAppear(): void {
    this.alive = true;
    this.epoch = AppServices.instance.auth.sessionEpoch;
    this.unsubscribe = AppServices.instance.orca.onChanged((device: string, lead: string) => {
      if (device === this.device && lead === this.leadId() && !this.busy) void this.reload();
    });
    void this.reload();
  }

  aboutToDisappear(): void { this.alive = false; this.unsubscribe?.(); }

  private leadId(): string {
    return this.session.orcaRole === 'lead' ? this.session.id : this.session.orcaLeadSessionId;
  }

  private current(): boolean { return this.alive && this.epoch === AppServices.instance.auth.sessionEpoch; }

  private async reload(): Promise<void> {
    try {
      const rows = await AppServices.instance.orca.list(this.device, this.leadId(), this.epoch);
      if (!this.current()) return;
      this.members = rows.filter((row: OrcaWorker): boolean => this.session.orcaRole === 'lead' || row.sessionId === this.session.id);
      if (this.selected && !this.members.some((row: OrcaWorker) => row.id === this.selected)) {
        this.selected = '';
        this.notice = '成员已移除';
      }
    } catch (error) { if (this.current()) this.notice = (error as Error).message; }
  }

  private select(row: OrcaWorker): void {
    this.selected = row.id;
    this.role = row.role;
    this.label = row.label;
    this.assignment = '';
    this.notice = '';
  }

  private async apply(action: string, row: OrcaWorker): Promise<void> {
    if (this.busy) return;
    this.busy = true;
    this.notice = '';
    const app = AppServices.instance;
    try {
      const patch: Record<string, Object> = action === 'update' ? memberPatch(this.role, this.label, row.role, row.label) : {};
      if (action === 'update' && !Object.keys(patch).length) return;
      if (action === 'dispatch') {
        const task = this.assignment.trim();
        if (!task) return;
        const key = JSON.stringify([row.leadSideSessionId, task]);
        if (this.attempt !== key) {
          this.snapshot = dispatchSnapshot(app.messages.getMessages(this.session.id, this.device), this.session,
            app.messages.hasMore(this.session.id, this.device), this.used, Date.now(), Math.floor(Math.random() * 0x7fffffff));
          this.used.add(this.snapshot);
          this.attempt = key;
        }
        patch['task'] = task;
        patch['snapshot'] = this.snapshot;
      } else if (action !== 'update') {
        const title = action === 'end' ? '结束团队' : action === 'archive' ? '归档成员' : '设为空闲';
        if (!await uiConfirm(this.getUIContext(), uiConfirmCopy(title, action === 'end' ? '确认结束当前协同团队？' : row.name,
          title, '取消', true))) return;
      }
      if (!this.current()) return;
      await app.orca.manage(this.device, this.leadId(), row, action, patch, () => this.current());
      if (!this.current()) return;
      if (action === 'dispatch') { this.attempt = ''; this.assignment = ''; }
      if (action === 'end' || (action === 'archive' && this.session.orcaRole === 'worker')) {
        await app.tasks.loadSession(this.device, this.session.id);
        if (this.current()) this.closePanel();
        return;
      }
      this.selected = '';
      await this.reload();
    } catch (error) {
      if (this.current()) this.notice = (error as Error).message;
    } finally { this.busy = false; }
  }

  build() {
    Scroll() {
      Column({ space: 12 }) {
        if (this.notice) { Text(this.notice).fontColor($r('app.color.warn')) }
        if (this.busy) { LoadingProgress().width(24).height(24) }
        ForEach(this.members, (row: OrcaWorker) => {
          if (!this.selected) {
            UiActionButton({ label: row.name + ' · ' + row.status, actionEnabled: !this.busy, onAction: () => this.select(row) })
          } else if (this.selected === row.id) {
            Text(row.name + ' · ' + row.model + ' ' + row.executionDeviceName).fontColor($r('app.color.text_primary'))
            TextInput({ text: this.role, placeholder: '角色' }).onChange((text: string) => { this.role = text; })
            TextInput({ text: this.label, placeholder: '成员标识' }).onChange((text: string) => { this.label = text; })
            UiActionButton({ label: '保存修改', actionEnabled: !this.busy && !!Object.keys(memberPatch(this.role, this.label, row.role, row.label)).length,
              onAction: () => { void this.apply('update', row); } })
            if (this.session.orcaRole === 'lead') {
              TextArea({ text: this.assignment, placeholder: '给成员派发任务' }).enabled(!this.busy)
                .onChange((text: string) => { this.assignment = text; })
              UiActionButton({ label: '派发', actionEnabled: !this.busy && !!this.assignment.trim() && row.reachable,
                onAction: () => { void this.apply('dispatch', row); } })
            }
            UiActionButton({ label: '设为空闲', actionEnabled: !this.busy && row.status !== 'idle', onAction: () => { void this.apply('idle', row); } })
            UiActionButton({ label: '归档成员', actionEnabled: !this.busy, onAction: () => { void this.apply('archive', row); } })
            UiActionButton({ label: '返回', actionEnabled: !this.busy, onAction: () => { this.selected = ''; } })
          }
        }, (row: OrcaWorker) => JSON.stringify(row))
        if (this.session.orcaRole === 'lead' && !this.selected) {
          UiActionButton({ label: '结束团队', actionEnabled: !this.busy, onAction: () => { void this.apply('end', new OrcaWorker()); } })
        }
      }.width('100%').padding(16)
    }.height('100%').align(Alignment.Top)
  }
}
