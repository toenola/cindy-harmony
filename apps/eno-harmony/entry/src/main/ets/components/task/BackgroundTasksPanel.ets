import { BackgroundTaskLists, BackgroundTaskRow } from '../../core/messages/SessionBackgroundTasks';
import { UI_FONT_BODY, UI_FONT_SECONDARY, UI_SPACE_INLINE, UI_SPACE_PAGE } from '../UiKit';
import { UiEmptyState } from '../common/UiStatus';

@Component
export struct BackgroundTasksPanel {
  @Require @Prop lists: BackgroundTaskLists = new BackgroundTaskLists();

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
