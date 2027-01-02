import { COMPANION_THREAD_PREVIEW, CompanionThread, nextCompanionThreadLimit } from '../../core/tasks/CompanionThreads';
import { CompanionTopicReader, CompanionTopicSession, CompanionTopicTarget } from '../../core/tasks/CompanionTopicReader';
import { RemoteSession } from '../../core/tasks/TaskModels';
import { taskRelativeTime } from '../../pages/TaskListPresentation';
import { DEFAULT_READING_SIZE, READING_SIZE_KEY, readingFont } from '../../core/settings/ReadingAppearance';
import { UI_FONT_LIST_TITLE, UI_FONT_SECONDARY, UI_ICON_SIZE_COMPACT, UI_RADIUS_CONTROL, UI_SPACE_INLINE, UI_SPACE_PAGE, UI_SPACE_TIGHT,
  UI_TOUCH_TARGET_MIN, uiAnimateState } from '../UiKit';
import { uiAccessibleString } from '../common/UiAccessibility';
import { UiActionButton } from '../common/UiActions';
import { UiListRow } from '../common/UiList';
import { DRAWER_COMPANION_TOPIC_INSET } from '../common/UiSurfaceTokens';

@Component
export struct CompanionThreadList {
  @Require reader: CompanionTopicReader;
  @Require @Prop topicKey: string = '';
  @Require @Prop deviceId: string = '';
  @Require @Prop botId: string = '';
  @Require @Prop rootSessionId: string = '';
  @Prop @Watch('request') active: boolean = false;
  @Prop @Watch('request') refreshKey: string = '';
  @Prop readRevision: number = 0;
  @Prop hasTasks: boolean = false;
  @Prop now: number = 0;
  @StorageProp(READING_SIZE_KEY) private readingSize: number = DEFAULT_READING_SIZE;
  @State private shown: number = COMPANION_THREAD_PREVIEW;
  onOpen: (session: RemoteSession, thread: CompanionThread) => void = (): void => {};

  aboutToAppear(): void { this.request(); }

  aboutToDisappear(): void { this.reader.drop(this.topicKey); }

  private request(): void {
    if (!this.active) {
      this.reader.drop(this.topicKey);
      return;
    }
    const target = new CompanionTopicTarget();
    target.key = this.topicKey;
    target.deviceId = this.deviceId;
    target.botId = this.botId;
    target.rootSessionId = this.rootSessionId;
    target.refreshKey = this.refreshKey;
    target.limit = this.shown;
    this.reader.want(target);
  }

  private rows(): CompanionThread[] {
    return this.readRevision >= 0 ? this.reader.topics(this.topicKey)?.rows() ?? [] : [];
  }

  private readState(): string {
    return this.readRevision >= 0 && !this.hasTasks ? this.reader.topics(this.topicKey)?.state ?? '' : '';
  }

  private item(thread: CompanionThread): CompanionTopicSession | undefined {
    return this.reader.topics(this.topicKey)?.sessions.get(thread.sessionId);
  }

  private label(thread: CompanionThread): ResourceStr {
    const item = this.item(thread);
    if (!item?.session) return item?.failed ? $r('app.string.g2_resource_retry') : $r('app.string.g2_resource_loading');
    const title = item.session.title.trim();
    if (thread.unreadCount) return title + ' · ' + thread.unreadCount;
    return title || $r('app.string.g2_topic');
  }

  private openThread(thread: CompanionThread): void {
    const session = this.item(thread)?.session;
    if (session) this.onOpen(session, thread);
    else this.reader.retry(this.topicKey);
  }

  private rowKey(thread: CompanionThread): string {
    const item = this.item(thread);
    return JSON.stringify([thread.sessionId, thread.at, thread.unreadCount, item?.failed, item?.session?.title]);
  }

  private time(thread: CompanionThread): string {
    return taskRelativeTime(thread.at > 0 ? new Date(thread.at).toISOString() : '', this.now);
  }

  private spoken(thread: CompanionThread): string {
    const context = this.getUIContext();
    return [this.label(thread), this.time(thread), $r('app.string.g2_topic')]
      .map((part: ResourceStr): string => uiAccessibleString(context, part)).filter((part: string): boolean => part.length > 0).join(' · ');
  }

  @Builder
  private topicRow(thread: CompanionThread) {
    Button() {
      Row({ space: UI_SPACE_INLINE }) {
        SymbolGlyph($r('sys.symbol.ellipsis_message')).fontSize(UI_ICON_SIZE_COMPACT)
          .fontColor([$r('app.color.text_secondary')]).flexShrink(0)
        Text(this.label(thread))
          .fontSize(readingFont(UI_FONT_LIST_TITLE, this.readingSize)).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary'))
          .maxLines(1).wordBreak(WordBreak.BREAK_ALL).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
        Text(this.time(thread))
          .fontSize(readingFont(UI_FONT_SECONDARY, this.readingSize)).fontColor($r('app.color.text_secondary')).maxLines(1)
      }
      .width('100%')
      .constraintSize({ minHeight: UI_TOUCH_TARGET_MIN })
      .padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE, top: UI_SPACE_INLINE, bottom: UI_SPACE_INLINE })
      .accessibilityLevel('no-hide-descendants')
    }
    .type(ButtonType.Normal)
    .buttonStyle(ButtonStyleMode.TEXTUAL)
    .backgroundColor(Color.Transparent)
    .borderRadius(UI_RADIUS_CONTROL)
    .width('100%')
    .padding(0)
    .enabled(this.item(thread) !== undefined)
    .accessibilityText(this.spoken(thread))
    .onClick((): void => this.openThread(thread))
  }

  build() {
    Column() {
      if (this.rows().length) {
        ForEach(this.rows().slice(0, this.shown), (thread: CompanionThread) => {
          this.topicRow(thread)
        }, (thread: CompanionThread): string => this.rowKey(thread))
        if (this.rows().length > COMPANION_THREAD_PREVIEW) {
          UiActionButton({ compact: true,
            label: this.shown < this.rows().length ? $r('app.string.g2_show_more') : $r('app.string.g2_show_less'),
            onAction: (): void => {
              uiAnimateState(this.getUIContext(), (): void => {
                this.shown = nextCompanionThreadLimit(this.shown, this.rows().length);
              });
              this.request();
            } }).margin({ left: UI_SPACE_PAGE + UI_SPACE_INLINE })
        }
      } else if (this.readState() === 'failed') {
        UiListRow({ label: $r('app.string.g2_resource_failed'), value: $r('app.string.g2_resource_retry'),
          onRowClick: (): void => this.reader.retry(this.topicKey) })
      }
    }.width('100%').alignItems(HorizontalAlign.Start).padding({ left: DRAWER_COMPANION_TOPIC_INSET, right: UI_SPACE_TIGHT })
  }
}
