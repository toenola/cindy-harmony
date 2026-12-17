import { RelayRoute } from '../../core/device-link/RelayRoute';
import { preferences } from '@kit.ArkData';
import { AppServices } from '../../core/AppServices';
import { safeErrorMessage, readStr, recordOrEmpty } from '../../core/tasks/TaskModels';
import { restoreFailure, restoreVariant } from '../../core/tasks/WorktreeActions';
import { UiActionButton } from '../common/UiActions';
import { UI_FONT_SECONDARY } from '../UiKit';

@Component
export struct WorktreeRestoreBanner {
  device: string = '';
  task: string = '';
  @State private variant: string = '';
  @State private feedback: string = '';
  @State private restoring: boolean = false;
  private path: string = '';
  private dismissalKey: string = '';
  private active: boolean = false;

  private taskCopy(key: string): string {
    return this.getUIContext().getHostContext()!.resourceManager.getStringByNameSync(key);
  }

  aboutToAppear(): void {
    this.active = true;
    const owner = AppServices.instance.auth.cacheAccountId;
    if (owner) this.dismissalKey = JSON.stringify([RelayRoute.instance.cacheScope(owner), this.device, this.task]);
    void this.probe();
  }

  aboutToDisappear(): void { this.active = false; }

  private dismissal(value?: string): string {
    if (!this.dismissalKey) return '';
    try {
      const prefs = preferences.getPreferencesSync(getContext(this), { name: 'worktree_restore' });
      if (value === undefined) return prefs.getSync(this.dismissalKey, '') as string;
      prefs.putSync(this.dismissalKey, value);
      void prefs.flush().catch(() => {});
      return value;
    } catch (_) { return ''; }
  }

  private async probe(): Promise<void> {
    const invoke = AppServices.instance.newSessionWorktree(this.device, (): boolean => this.active);
    try {
      const status = recordOrEmpty(await invoke('worktree:restore-status', [this.task]));
      if (!this.active) return;
      const variant = restoreVariant(status);
      if (!variant) {
        if (status['state'] === 'present' && !status['hasSnapshot']) this.dismissal('');
        return;
      }
      this.path = readStr(status, 'worktreePath');
      if (status['autoRestoreFailed'] === true) {
        this.feedback = this.taskCopy(restoreFailure(readStr(status, 'autoRestoreFailureReason') || 'git-error'));
      } else if (this.dismissal() === variant + ':' + this.path) return;
      this.variant = variant;
    } catch (_) { return; }
  }

  private async restore(): Promise<void> {
    if (this.restoring) return;
    this.restoring = true;
    this.feedback = '';
    const app = AppServices.instance;
    const invoke = app.newSessionWorktree(this.device, (): boolean => this.active);
    try {
      const result = recordOrEmpty(await invoke('worktree:restore-for-session', [this.task]));
      if (!this.active) return;
      if (!result['ok']) this.feedback = this.taskCopy(restoreFailure(readStr(result, 'reason')));
      else if (result['snapshotApplied'] === false) {
        this.variant = 'pending';
        this.feedback = this.taskCopy('v160_task_partial');
      } else {
        this.variant = '';
        this.dismissal('');
        await app.tasks.loadSession(this.device, this.task);
      }
    } catch (error) {
      if (this.active) this.feedback = this.taskCopy(restoreFailure(safeErrorMessage(error).includes('WORKTREE_REFERENCES_UNVERIFIED')
        ? 'references-unverified' : 'unknown'));
    } finally {
      if (this.active) this.restoring = false;
    }
  }

  build() {
    if (this.variant) {
      Column({ space: 4 }) {
        Text(this.feedback || (this.variant === 'pending' ? this.taskCopy('v160_task_pending') : this.taskCopy('v160_task_missing')))
          .fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_primary'))
        Row() {
          Text(this.path).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            .fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary')).layoutWeight(1)
          UiActionButton({ label: this.restoring ? this.taskCopy('v160_task_restoring') : this.variant === 'pending' ? this.taskCopy('v160_task_apply_snapshot') : this.taskCopy('v160_task_restore'),
            actionEnabled: !this.restoring, onAction: () => { void this.restore(); } })
          UiActionButton({ label: this.taskCopy('v160_task_close'), actionEnabled: !this.restoring, onAction: () => {
            this.dismissal(this.variant + ':' + this.path);
            this.variant = '';
          } })
        }.width('100%')
      }.width('100%').alignItems(HorizontalAlign.Start).padding({ left: 16, right: 16, top: 6 })
    }
  }
}
