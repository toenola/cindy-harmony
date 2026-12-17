import { ArchiveUndo, watchArchiveUndo, taskArchiveMachine, taskArchiveKey } from '../core/tasks/TaskAutoArchive';
import { AppServices } from '../core/AppServices';
import { UiActionButton } from './common/UiActions';

@Component
export struct TaskArchiveUndoNotice {
  @State private item: ArchiveUndo | null = null;
  private off: () => void = () => {};
  private accountOff: () => void = () => {};
  aboutToAppear(): void {
    this.off = watchArchiveUndo((item: ArchiveUndo | null): void => { this.item = item?.owner() ? item : null; });
    this.accountOff = AppServices.instance.auth.onChanged((): void => { if (!this.item?.owner()) this.item = null; });
  }
  aboutToDisappear(): void { this.off(); this.accountOff(); }
  build() {
    if (this.item) {
      Row({ space: 8 }) {
        Text(this.item.title || $r('app.string.v160_pr_untitled')).layoutWeight(1).maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis }).fontColor($r('app.color.text_primary'))
        Text($r('app.string.v160_pr_archived')).fontColor($r('app.color.text_secondary'))
        UiActionButton({ label: $r('app.string.v160_pr_undo'), onAction: (): void => this.item?.restore() })
      }.width('94%').constraintSize({ maxWidth: 480 }).padding(10).borderRadius(16).backgroundColor($r('app.color.bg_card'))
    }
  }
}

@Component
export struct TaskArchiveCardHint {
  deviceId: string = '';
  sessionId: string = '';
  callId: string = '';
  @Prop @Watch('sync') armed: boolean = false;
  @Prop observedMerge: boolean = false;
  @State private phase: string = 'inactive';
  private archiveIdentity: string = '';
  private off: () => void = () => {};
  private sync(): void {
    taskArchiveMachine.setArmed(this.archiveIdentity, this.callId, this.armed, this.observedMerge);
    this.phase = taskArchiveMachine.getState(this.archiveIdentity);
  }
  aboutToAppear(): void {
    this.archiveIdentity = taskArchiveKey(this.deviceId, this.sessionId);
    this.off = taskArchiveMachine.onChange((key: string): void => {
      if (this.archiveIdentity === key) this.phase = taskArchiveMachine.getState(key);
    });
    this.sync();
  }
  aboutToDisappear(): void { this.off(); }
  build() {
    if (this.armed && this.phase !== 'inactive') {
      Row() {
        Text(this.phase === 'pending' ? $r('app.string.v160_pr_on_leave') : $r('app.string.v160_pr_cancelled'))
          .fontColor($r('app.color.text_secondary')).layoutWeight(1)
        if (this.phase === 'pending') {
          UiActionButton({ label: $r('app.string.v160_action_cancel'), onAction: (): void => taskArchiveMachine.cancel(this.archiveIdentity) })
        }
      }.width('100%')
    }
  }
}
