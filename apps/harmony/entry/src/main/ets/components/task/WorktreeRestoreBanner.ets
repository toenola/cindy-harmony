import { preferences } from '@kit.ArkData';
import { AppServices } from '../../core/AppServices';
import { readStr, recordOrEmpty } from '../../core/tasks/TaskModels';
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
  private active: boolean = false;

  aboutToAppear(): void {
    this.active = true;
    void this.probe();
  }

  aboutToDisappear(): void { this.active = false; }

  private dismissal(value?: string): string {
    const prefs = preferences.getPreferencesSync(getContext(this), { name: 'worktree_restore' });
    const key = this.device + ':' + this.task;
    if (value === undefined) return prefs.getSync(key, '') as string;
    prefs.putSync(key, value);
    void prefs.flush();
    return value;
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
        this.feedback = restoreFailure(readStr(status, 'autoRestoreFailureReason') || 'git-error');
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
      if (!result['ok']) this.feedback = restoreFailure(readStr(result, 'reason'));
      else if (result['snapshotApplied'] === false) {
        this.variant = 'pending';
        this.feedback = '工作树已恢复，快照尚未应用';
      } else {
        this.variant = '';
        this.dismissal('');
        await app.tasks.loadSession(this.device, this.task);
      }
    } catch (error) {
      if (this.active) this.feedback = restoreFailure((error as Error).message.includes('WORKTREE_REFERENCES_UNVERIFIED')
        ? 'references-unverified' : 'unknown');
    } finally {
      if (this.active) this.restoring = false;
    }
  }

  build() {
    if (this.variant) {
      Column({ space: 4 }) {
        Text(this.feedback || (this.variant === 'pending' ? '有待应用的工作树快照' : '工作树已移除，可以恢复'))
          .fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_primary'))
        Row() {
          Text(this.path).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            .fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary')).layoutWeight(1)
          UiActionButton({ label: this.restoring ? '恢复中…' : this.variant === 'pending' ? '应用快照' : '恢复',
            actionEnabled: !this.restoring, onAction: () => { void this.restore(); } })
          UiActionButton({ label: '关闭', actionEnabled: !this.restoring, onAction: () => {
            this.dismissal(this.variant + ':' + this.path);
            this.variant = '';
          } })
        }.width('100%')
      }.width('100%').alignItems(HorizontalAlign.Start).padding({ left: 16, right: 16, top: 6 })
    }
  }
}
