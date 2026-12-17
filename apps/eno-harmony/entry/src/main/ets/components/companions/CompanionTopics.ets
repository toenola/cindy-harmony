import { AppServices } from '../../core/AppServices';
import { RemoteSession } from '../../core/tasks/TaskModels';
import { CompanionTopic } from '../../core/tasks/CompanionTopic';
import { taskRelativeTime } from '../../pages/TaskListPresentation';
import { UI_SPACE_PAGE } from '../UiKit';
import { UiListGroup, UiListRow } from '../common/UiList';
import { UiEmptyState } from '../common/UiStatus';

@Component
struct CompanionTopicRow {
  @Require device: string = '';
  @Require topic: CompanionTopic;
  @Require select: (topic: CompanionTopic) => void;
  @State private session: RemoteSession | undefined = undefined;

  aboutToAppear(): void {
    void AppServices.instance.tasks.loadSession(this.device, this.topic.sessionId, 'bot').then((row?: RemoteSession): void => {
      if (row?.status === 'active') this.session = row;
    });
  }

  build() {
    UiListRow({ label: this.session?.title || $r('app.string.link162_indexTitle'), rowEnabled: !!this.session,
      detail: taskRelativeTime(this.session?.updatedAt ?? ''),
      onRowClick: (): void => this.select(this.topic) })
  }
}

@Component
export struct CompanionTopics {
  @Require device: string = '';
  @Require @Prop topics: CompanionTopic[] = [];
  @Require select: (topic: CompanionTopic) => void;

  build() {
    if (this.topics.length) {
      Column() {
        UiListGroup({ heading: '', headingHidden: true }) {
          ForEach(this.topics, (topic: CompanionTopic) => {
            CompanionTopicRow({ device: this.device, topic, select: this.select })
          }, (topic: CompanionTopic): string => JSON.stringify(topic))
        }
      }.width('100%').padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE })
    } else {
      UiEmptyState({ heading: $r('app.string.link162_indexEmptySearch') })
    }
  }
}
