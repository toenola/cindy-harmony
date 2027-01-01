import { AppServices } from '../../core/AppServices';
import { COMPANION_THREAD_LIST, COMPANION_THREAD_PREVIEW, CompanionThread, companionThreadRequest, companionThreads,
  companionThreadSession, companionThreadsUnsupported, nextCompanionThreadLimit } from '../../core/tasks/CompanionThreads';
import { RemoteSession } from '../../core/tasks/TaskModels';
import { taskRelativeTime } from '../../pages/TaskListPresentation';
import { UI_FONT_SECONDARY, UI_SPACE_PAGE, UI_TOUCH_TARGET_MIN, uiAnimateState } from '../UiKit';
import { UiActionButton } from '../common/UiActions';
import { UiListRow } from '../common/UiList';
import { DRAWER_COMPANION_AVATAR } from '../common/UiSurfaceTokens';

type ThreadReadState = 'loading' | 'loaded' | 'failed' | 'unsupported' | 'hidden';

interface CompanionThreadNote {
  label: ResourceStr;
}

@Component
struct CompanionThreadRow {
  @Require @Prop deviceId: string = '';
  @Require @Prop thread: CompanionThread = new CompanionThread();
  @Prop @Watch('reload') refreshKey: string = '';
  @Prop now: number = 0;
  @State private session?: RemoteSession = undefined;
  @State private state: ThreadReadState = 'loading';
  private revision: number = 0;
  onOpen: (session: RemoteSession, thread: CompanionThread) => void = (): void => {};

  aboutToAppear(): void { this.reload(); }

  aboutToDisappear(): void { this.revision += 1; }

  private reload(): void { void this.read(); }

  private async read(): Promise<void> {
    const revision = ++this.revision;
    const current = (): boolean => revision === this.revision;
    if (this.state === 'failed') this.state = 'loading';
    try {
      const result = await AppServices.instance.invokeOwnedModule(this.deviceId, 'local-db:sessions:get',
        [this.thread.sessionId], undefined, current);
      if (!current()) return;
      if (result === undefined || result === null) {
        this.state = 'failed';
        return;
      }
      this.session = companionThreadSession(result, this.thread.sessionId);
      this.state = this.session ? 'loaded' : 'hidden';
    } catch (_) {
      if (current()) this.state = 'failed';
    }
  }

  private label(): ResourceStr {
    if (this.state === 'loading' && !this.session) return $r('app.string.g2_resource_loading');
    if (this.state === 'failed' || !this.session) return $r('app.string.g2_resource_retry');
    if (this.thread.unreadCount) return this.session.title.trim() + ' · ' + this.thread.unreadCount;
    return this.session.title.trim() || $r('app.string.g2_topic');
  }

  build() {
    Column() {
      if (this.state !== 'hidden') {
        UiListRow({ label: this.label(), leadingGlyph: $r('sys.symbol.ellipsis_message'),
          value: taskRelativeTime(this.thread.at > 0 ? new Date(this.thread.at).toISOString() : '', this.now),
          status: $r('app.string.g2_topic'), rowEnabled: this.state !== 'loading' || this.session !== undefined,
          onRowClick: (): void => {
            if (this.state === 'failed' || !this.session) this.reload();
            else this.onOpen(this.session, this.thread);
          } })
      }
    }.width('100%')
  }
}

@Component
export struct CompanionThreadList {
  @Require @Prop deviceId: string = '';
  @Require @Prop botId: string = '';
  @Require @Prop rootSessionId: string = '';
  @Prop @Watch('reload') refreshKey: string = '';
  @Prop now: number = 0;
  @State private threads: CompanionThread[] = [];
  @State private state: ThreadReadState = 'loading';
  @State private shown: number = COMPANION_THREAD_PREVIEW;
  private revision: number = 0;
  private unsubscribe?: () => void;
  onOpen: (session: RemoteSession, thread: CompanionThread) => void = (): void => {};

  aboutToAppear(): void {
    this.unsubscribe = AppServices.instance.onModulePush((_device: string, channel: string, payload: Object | undefined): void => {
      if (channel === 'app-foreground' && payload === true) this.reload();
    });
    this.reload();
  }

  aboutToDisappear(): void {
    this.unsubscribe?.();
    this.unsubscribe = undefined;
    this.revision += 1;
  }

  private reload(): void { void this.read(); }

  private async read(): Promise<void> {
    const revision = ++this.revision;
    const current = (): boolean => revision === this.revision;
    if (this.state === 'failed') this.state = 'loading';
    try {
      const result = await AppServices.instance.invokeOwnedModule(this.deviceId, COMPANION_THREAD_LIST,
        companionThreadRequest(this.botId, this.rootSessionId), undefined, current);
      if (!current()) return;
      this.threads = companionThreads(result, this.rootSessionId);
      this.state = 'loaded';
    } catch (error) {
      if (current()) this.state = companionThreadsUnsupported(error as Error) ? 'unsupported' : 'failed';
    }
  }

  @Builder
  private note($$: CompanionThreadNote) {
    Text($$.label).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
      .width('100%').constraintSize({ minHeight: UI_TOUCH_TARGET_MIN })
      .padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE })
  }

  build() {
    Column() {
      if (this.state === 'unsupported') {
        this.note({ label: $r('app.string.g2_topic_unavailable') })
      } else if (this.state === 'failed') {
        UiListRow({ label: $r('app.string.g2_resource_failed'), value: $r('app.string.g2_resource_retry'),
          onRowClick: (): void => this.reload() })
      } else if (!this.threads.length) {
        this.note({ label: this.state === 'loaded' ? $r('app.string.g2_resource_empty') : $r('app.string.g2_resource_loading') })
      } else {
        ForEach(this.threads.slice(0, this.shown), (thread: CompanionThread) => {
          CompanionThreadRow({ deviceId: this.deviceId, thread: thread, refreshKey: this.refreshKey, now: this.now,
            onOpen: (session: RemoteSession, item: CompanionThread): void => this.onOpen(session, item) })
        }, (thread: CompanionThread): string => `${thread.sessionId}:${thread.at}:${thread.unreadCount}`)
        if (this.threads.length > COMPANION_THREAD_PREVIEW) {
          UiActionButton({ compact: true,
            label: this.shown < this.threads.length ? $r('app.string.g2_show_more') : $r('app.string.g2_show_less'),
            onAction: (): void => uiAnimateState(this.getUIContext(), (): void => {
              this.shown = nextCompanionThreadLimit(this.shown, this.threads.length);
            }) }).margin({ left: UI_SPACE_PAGE })
        }
      }
    }.width('100%').alignItems(HorizontalAlign.Start).padding({ left: DRAWER_COMPANION_AVATAR })
  }
}
