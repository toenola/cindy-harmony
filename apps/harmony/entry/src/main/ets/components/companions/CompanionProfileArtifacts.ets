import { GlassCard } from '../common/GlassCard';
import { AppServices } from '../../core/AppServices';
import { CompanionArtifactRow, companionArtifactRows } from '../../core/tasks/CompanionArtifacts';
import { readStr, recordOrEmpty } from '../../core/tasks/TaskModels';
import { UI_FONT_SECONDARY, UI_SPACE_GROUP, UI_SPACE_PAGE } from '../UiKit';
import { UiListGroup, UiListRow } from '../common/UiList';

@Component
export struct CompanionProfileArtifacts {
  @Require @Prop @Watch('changeIdentity') deviceId: string = '';
  @Require @Prop @Watch('changeIdentity') botId: string = '';
  @Require @Prop @Watch('changeIdentity') sessionId: string = '';
  @Require @Prop @Watch('changeOnline') online: boolean = false;
  @Require onOpenTask: (deviceId: string, sessionId: string) => void = (): void => {};
  @Require onOpenFile: (deviceId: string, sessionId: string, relativePath: string) => void = (): void => {};
  @State private rows: CompanionArtifactRow[] = [];
  @State private state: string = 'loading';
  private request: number = 0;
  private refreshTimer: number = -1;
  private unsubscribe?: () => void;

  aboutToAppear(): void {
    this.unsubscribe = AppServices.instance.onModulePush((device: string, channel: string, payload: Object | undefined): void => {
      if (channel === 'app-foreground') {
        if (payload === true) void this.load();
        else this.invalidate();
      } else if (this.online && this.sessionId && device === this.deviceId && channel === 'maker:bot-delegation:changed'
        && readStr(recordOrEmpty(payload), 'parentSessionId') === this.sessionId && this.refreshTimer < 0) {
        ++this.request;
        this.refreshTimer = setTimeout((): void => {
          this.refreshTimer = -1;
          void this.load();
        }, 300);
      }
    });
    void this.load();
  }

  aboutToDisappear(): void {
    this.unsubscribe?.();
    this.unsubscribe = undefined;
    this.invalidate();
  }

  private invalidate(): void {
    ++this.request;
    if (this.refreshTimer >= 0) {
      clearTimeout(this.refreshTimer);
      this.refreshTimer = -1;
    }
  }

  private changeIdentity(): void {
    this.invalidate();
    this.rows = [];
    this.state = 'loading';
    void this.load();
  }

  private changeOnline(): void {
    this.invalidate();
    if (this.online) void this.load();
  }

  private async load(): Promise<void> {
    if (!this.online || !this.sessionId || this.unsubscribe === undefined || !AppServices.instance.appInForeground) return;
    const revision = ++this.request;
    const current = (): boolean => revision === this.request;
    try {
      const raw = await AppServices.instance.invokeOwnedModule(this.deviceId, 'maker:bot-delegations:list',
        [this.sessionId], undefined, current);
      if (!current()) return;
      if (recordOrEmpty(raw)['ok'] === true) {
        this.rows = companionArtifactRows(raw, this.botId);
        this.state = 'loaded';
      } else {
        this.state = 'failed';
      }
    } catch (_error) {
      if (current()) this.state = 'failed';
    }
  }

  @Builder
  private note(label: ResourceStr) {
    Text(label).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
      .width('100%').padding(UI_SPACE_PAGE)
  }

  build() {
    Column({ space: UI_SPACE_GROUP }) {
      if (!this.online) {
        GlassCard() { this.note($r('app.string.companion_host_offline')) }
      } else {
        ForEach(this.rows, (row: CompanionArtifactRow) => {
          UiListGroup({ heading: row.title, headingHidden: row.title.length === 0 }) {
            ForEach(row.files, (path: string) => {
              UiListRow({ label: path, rowEnabled: !!row.childSessionId, showChevron: !!row.childSessionId,
                onRowClick: (): void => { if (row.childSessionId) this.onOpenFile(this.deviceId, row.childSessionId, path); } })
            }, (path: string, index: number): string => `${path}:${index}`)
            if (row.childSessionId) {
              UiListRow({ label: $r('app.string.companion_open_source_task'), showChevron: true,
                onRowClick: (): void => { if (row.childSessionId) this.onOpenTask(this.deviceId, row.childSessionId); } })
            }
          }
        }, (row: CompanionArtifactRow): string => JSON.stringify(row))
      }
      if (this.state === 'failed' || (this.online && (this.state === 'loading'
        || (this.state === 'loaded' && this.rows.length === 0)))) {
        GlassCard() {
          if (this.state === 'failed') {
            this.note($r('app.string.companion_profile_read_failed'))
            UiListRow({ label: $r('app.string.v151_memory_retry'), rowEnabled: this.online,
              onRowClick: (): void => { void this.load(); } })
          } else if (this.state === 'loading') {
            this.note($r('app.string.v151_memory_loading'))
          } else {
            this.note($r('app.string.companion_artifacts_empty'))
          }
        }
      }
    }
    .width('100%').alignItems(HorizontalAlign.Start)
  }
}
