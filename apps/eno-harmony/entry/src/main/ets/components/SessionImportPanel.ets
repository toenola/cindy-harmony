import { PaneSheetScrollConnection, paneSheetList } from './common/PaneSheetScroll';
import { UiWindowPaneSheet, uiWindowPaneSheetOptions } from './common/UiWindowPaneSheet';
import { UiActionButton, UiActionKind } from './common/UiActions';
import { SettingsRow } from './settings/SettingsList';
import { UiPanelHeading } from './common/UiNavigation';
import { router } from '@kit.ArkUI';
import { AppServices } from '../core/AppServices';
import { Candidate, ImportStore, SessionJob, SessionItem, SessionScan, ImportGroup, groupCandidates, importConfirmation } from '../core/tasks/ImportStore';

@Component
export struct SessionImportControl {
  @Prop deviceId: string;
  @Prop online: boolean;
  @State shown: boolean = false;
  @Builder
  private panelOverlay() {
    UiWindowPaneSheet({ heading: $r('app.string.vh_sessions'), scrollBody: false, onRequestClose: (): void => { this.shown = false; },
      nestedContent: (scroll: PaneSheetScrollConnection): void => { this.panel(scroll); } })
  }

  @Builder
  panel(scroll: PaneSheetScrollConnection) {
    SessionImportPanel({ sheetScroll: scroll, deviceId: this.deviceId, online: this.online, open: (session: string) => {
      this.shown = false;
      void router.pushUrl({ url: 'pages/TaskPage', params: { nestedTask: true, deviceId: this.deviceId, sessionId: session } });
    } })
  }
  build() {
    SettingsRow({ label: $r('app.string.vh_sessions'), rowEnabled: this.online, chevron: true, onRowClick: (): void => { this.shown = true; } })
      .bindContentCover($$this.shown, this.panelOverlay(), uiWindowPaneSheetOptions((): void => { this.shown = false; }))
  }
}

@Component
struct SessionImportPanel {
  sheetScroll?: PaneSheetScrollConnection;
  private readonly sheetScroller: Scroller = new Scroller();
  deviceId: string = '';
  @Prop online: boolean;
  open: (session: string) => void = () => {};
  private store!: ImportStore;
  private timer: number = -1;
  private closed: boolean = false;
  @State rows: Candidate[] = [];
  @State selected: string[] = [];
  @State query: string = '';
  @State job: SessionJob | null = null;
  @State confirm: boolean = false;
  @State busy: boolean = false;
  @State error: boolean = false;
  private folderWarning(item: Candidate): Resource {
    return item.missingDir ? $r('app.string.vh_missing') : $r('app.string.v171_folderUnconfirmed');
  }

  aboutToAppear(): void {
    this.store = new ImportStore(this.deviceId, false);
    void this.scan(false);
  }
  aboutToDisappear(): void { this.closed = true; clearTimeout(this.timer); }
  private async scan(force: boolean): Promise<void> {
    this.busy = true;
    this.error = false;
    try {
      const latest = await this.store.session('job:latest') as SessionJob;
      if (this.closed) return;
      if (latest?.status === 'running' && !this.closed) { this.job = latest; this.poll(); }
      const data = await this.store.session(force ? 'scan:force' : 'scan') as SessionScan;
      this.rows = data.candidates;
      this.selected = this.selected.filter((key: string) => this.rows.some((r: Candidate) => r.key === key));
      this.confirm = false;
    } catch { this.error = true; }
    finally { this.busy = false; }
  }
  private poll(): void {
    if (this.closed || !this.store.current()) return;
    clearTimeout(this.timer);
    this.timer = setTimeout(() => { void this.progress(); }, 1000);
  }
  private async progress(): Promise<void> {
    try {
      const job = await this.store.session('job:' + this.job!.requestId) as SessionJob;
      if (this.closed) return;
      if (job) {
        this.job = job;
        if (job.status !== 'running') {
          void AppServices.instance.tasks.loadSessions(this.deviceId);
          await this.scan(true);
          return;
        }
      }
    } catch {}
    this.poll();
  }
  private async action(stop: boolean): Promise<void> {
    if (this.busy || !this.online) return;
    const chosen = this.rows.filter((row: Candidate) => this.selected.includes(row.key));
    if (!stop && !this.confirm && importConfirmation(chosen)) { this.confirm = true; return; }
    this.busy = true;
    this.error = false;
    try {
      const input: Record<string, Object> = {};
      if (stop) input['requestId'] = this.job!.requestId;
      else input['keys'] = this.selected.slice(0, 400);
      const job = await this.store.session('', stop ? 'cancel' : 'import', input) as SessionJob;
      if (this.closed) return;
      if (!stop) {
        this.job = job;
        this.selected = [];
        this.confirm = false;
        if (job.status === 'running') this.poll();
        else { void AppServices.instance.tasks.loadSessions(this.deviceId); await this.scan(true); }
      }
    } catch { this.error = true; }
    finally { this.busy = false; }
  }
  private status(row: SessionItem): Resource {
    if (row.status === 'queued') return $r('app.string.vh_queued');
    if (row.status === 'running') return row.step === 'copy' ? $r('app.string.vh_copy') :
      row.step === 'verify' ? $r('app.string.vh_verify') : $r('app.string.vh_written');
    if (row.status === 'action') return row.issue === 'directory-unconfirmed' ? $r('app.string.v171_folderUnconfirmed') : $r('app.string.vh_missing');
    if (row.status === 'cancelled') return $r('app.string.vh_cancelled');
    if (row.status === 'ready') return row.mode === 'native' ? $r('app.string.vh_native') : $r('app.string.vh_handoff');
    return $r('app.string.vh_error');
  }
  build() {
    Column({ space: 10 }) {
      if (this.error) { Text($r('app.string.vh_error')) }
      if (this.busy) { LoadingProgress().width(32) }
      if (this.job?.status === 'running') {
        UiActionButton({ label: $r('app.string.vh_cancel'), actionEnabled: this.online && !this.busy, onAction: () => { void this.action(true); } })
      } else {
        TextInput({ placeholder: $r('app.string.vh_search'), text: this.query }).onChange((v: string) => { this.query = v; })
        if (this.confirm) { Text($r('app.string.vh_confirm_many')) }
        Row({ space: 8 }) {
          UiActionButton({ label: $r('app.string.vh_refresh'), actionEnabled: this.online && !this.busy, onAction: () => { void this.scan(true); } })
          Text(this.selected.length + ' / 400')
          UiActionButton({ label: this.confirm ? $r('app.string.vh_confirm') : $r('app.string.vh_submit'), kind: UiActionKind.Primary, actionEnabled: this.online && !this.busy && this.selected.length > 0, onAction: () => { void this.action(false); } })
        }
      }
      List({ space: 8, scroller: this.sheetScroller }) {
        ForEach(this.job?.items ?? [], (item: SessionItem) => {
          ListItem() {
            Column({ space: 4 }) {
              Text(item.title)
              Row({ space: 8 }) {
                Text(this.status(item))
                Text(item.status === 'ready' ? item.harnessLabel || item.harness : String(item.messagesWritten))
                if (item.status === 'ready' && item.sessionId && this.job?.status !== 'running') {
                  UiActionButton({ label: $r('app.string.vh_open'), onAction: () => this.open(item.sessionId) })
                }
              }
            }.alignItems(HorizontalAlign.Start)
          }
        }, (item: SessionItem) => JSON.stringify(item) + this.job?.status)
        if (this.job?.status !== 'running') {
          if (!this.busy && !groupCandidates(this.rows, this.query).length) {
            ListItem() { Text($r('app.string.vh_empty')) }
          }
          ForEach(groupCandidates(this.rows, this.query), (group: ImportGroup) => {
            ListItem() { UiPanelHeading({ heading: group.id === 'dialogue' ? $r('app.string.vh_dialogue') : group.title }) }
            ForEach(group.rows, (item: Candidate) => {
              ListItem() {
                Row({ space: 8 }) {
                  Checkbox().select(this.selected.includes(item.key)).enabled(!this.busy && !item.unsupported &&
                    (this.selected.length < 400 || this.selected.includes(item.key))).onChange((on: boolean) => {
                      if (on === this.selected.includes(item.key)) return;
                      this.confirm = false;
                      this.selected = on ? this.selected.concat(item.key) : this.selected.filter((key: string) => key !== item.key);
                    })
                  Column() {
                    Text(item.title)
                    if (item.unsupported) { Text($r('app.string.vh_unsupported')) }
                    else if (item.archived) { Text($r('app.string.vh_archived')) }
                    if (item.missingDir || item.directoryUnconfirmed) { Text(this.folderWarning(item)) }
                  }.layoutWeight(1).alignItems(HorizontalAlign.Start)
                  Text(item.source)
                }.constraintSize({ minHeight: 44 })
              }
            }, (item: Candidate) => JSON.stringify([item.key, item]))
          }, (group: ImportGroup) => JSON.stringify([group.id, group.rows]))
        }
      }.width('100%').layoutWeight(1)
        .attributeModifier(paneSheetList<ListAttribute>(this.sheetScroll, this.sheetScroller))
        .onScrollIndex(() => this.sheetScroll?.measure())
    }.padding(16).height('100%')
  }
}
