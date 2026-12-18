import { AppServices } from '../../core/AppServices';
import { AgentTaskUpdate } from '../../core/messages/AgentTaskStore';
import {
  BackgroundTaskLists, BackgroundTaskRow, backgroundTaskSnapshots, listSessionBackgroundTasks,
} from '../../core/messages/SessionBackgroundTasks';
import { UI_FONT_BODY, UI_FONT_SECONDARY, UI_SPACE_INLINE, UI_SPACE_PAGE } from '../UiKit';
import { UiEmptyState } from '../common/UiStatus';

@Component
export struct BackgroundTasksPanel {
  @Require @Prop @Watch('reload') deviceId: string = '';
  @Require @Prop @Watch('reload') sessionId: string = '';
  @Prop @Watch('reload') active: boolean = true;
  @State private lists: BackgroundTaskLists = new BackgroundTaskLists();
  private snapshots: AgentTaskUpdate[] = [];
  private unsubscribe?: () => void;
  private revision: number = 0;

  aboutToAppear(): void {
    this.reload();
  }

  aboutToDisappear(): void {
    this.revision++;
    this.unsubscribe?.();
    this.unsubscribe = undefined;
  }

  private reload(): void {
    const revision = ++this.revision;
    this.unsubscribe?.();
    this.snapshots = [];
    if (!this.active) return;
    this.refresh();
    this.unsubscribe = AppServices.instance.messages.onChanged((textSessions?: ReadonlySet<string>): void => {
      if (textSessions === undefined) this.refresh();
    });
    void this.loadRunning(revision);
  }

  private async loadRunning(revision: number): Promise<void> {
    const current = (): boolean => revision === this.revision;
    const response = await AppServices.instance.invokeOwnedModule(this.deviceId,
      'maker:session-background-tasks:list', [this.sessionId], undefined, current)
      .catch((): undefined => undefined);
    if (!current() || !response) return;
    this.snapshots = backgroundTaskSnapshots(response);
    this.refresh();
  }

  private refresh(): void {
    const store = AppServices.instance.messages;
    const updates = store.getTaskUpdates(this.sessionId, this.deviceId);
    this.snapshots = this.snapshots.filter((item: AgentTaskUpdate): boolean =>
      !updates.has(item.taskId) && !updates.has(item.parentToolUseId));
    this.lists = listSessionBackgroundTasks(store.getMessagesWithStreaming(this.sessionId, this.deviceId),
      updates, store.isSessionStreaming(this.sessionId, this.deviceId), this.snapshots);
  }

  private statusLabel(status: string): Resource {
    if (status === 'failed') return $r('app.string.v163_bg_failed');
    if (status === 'stopped') return $r('app.string.v163_bg_stopped');
    if (status === 'completed') return $r('app.string.v163_bg_completed');
    return $r('app.string.v163_bg_running');
  }

  @Builder
  taskRow(item: BackgroundTaskRow) {
    Row({ space: UI_SPACE_INLINE }) {
      Text(item.title || $r('app.string.v163_bg_task'))
        .fontSize(UI_FONT_BODY).fontColor($r('app.color.text_primary'))
        .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
      Text(this.statusLabel(item.status)).fontSize(UI_FONT_SECONDARY)
        .fontColor(item.status === 'failed' ? $r('app.color.danger') : $r('app.color.text_secondary'))
    }.width('100%').padding({ top: UI_SPACE_INLINE, bottom: UI_SPACE_INLINE })
  }

  @Builder
  sectionLabel(label: Resource) {
    Text(label).fontSize(UI_FONT_SECONDARY).fontWeight(FontWeight.Medium)
      .fontColor($r('app.color.text_secondary')).padding({ top: UI_SPACE_PAGE, bottom: UI_SPACE_INLINE })
  }

  build() {
    Stack() {
      if (!this.lists.running.length && !this.lists.completed.length) {
        UiEmptyState({ heading: $r('app.string.v163_bg_empty') })
      } else {
        List() {
          if (this.lists.running.length) {
            ListItem() { this.sectionLabel($r('app.string.v163_bg_running')) }
            ForEach(this.lists.running, (item: BackgroundTaskRow) => {
              ListItem() { this.taskRow(item) }
            }, (item: BackgroundTaskRow): string => JSON.stringify([item.key, item.title]))
          }
          if (this.lists.completed.length) {
            ListItem() { this.sectionLabel($r('app.string.v163_bg_ended')) }
            ForEach(this.lists.completed, (item: BackgroundTaskRow) => {
              ListItem() { this.taskRow(item) }
            }, (item: BackgroundTaskRow): string => JSON.stringify([item.key, item.status, item.title]))
          }
        }.width('100%').height('100%').padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE, bottom: UI_SPACE_PAGE })
      }
    }.width('100%').height('100%').backgroundColor($r('app.color.task_detail_surface'))
  }
}
