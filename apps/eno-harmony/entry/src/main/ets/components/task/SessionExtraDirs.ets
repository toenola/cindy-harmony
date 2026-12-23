import { PaneSheetScrollConnection, paneSheetScroll } from '../common/PaneSheetScroll';
import { AppServices } from '../../core/AppServices';
import { safeErrorMessage, readNum, readStr, recordOrEmpty, RemoteSession } from '../../core/tasks/TaskModels';
import { readTaskDetail } from '../../core/tasks/TaskDetails';
import { UiActionButton } from '../common/UiActions';
import { UI_FONT_SECONDARY } from '../UiKit';

@Component
export struct SessionExtraDirs {
  sheetScroll?: PaneSheetScrollConnection;
  private readonly sheetScroller: Scroller = new Scroller();
  device: string = '';
  session: RemoteSession = new RemoteSession();
  @State private dirs: string[] = [];
  @State private entries: string[] = [];
  @State private folder: string = '';
  @State private parentDir: string = '';
  @State private busy: boolean = false;
  @State private projectSettings: boolean = false;
  @State private notice: string = '';
  private active: boolean = false;

  private taskCopy(key: string): string {
    return this.getUIContext().getHostContext()!.resourceManager.getStringByNameSync(key);
  }

  aboutToAppear(): void {
    this.active = true;
    this.dirs = this.session.extraDirs.slice();
    void this.inspectProject();
  }

  aboutToDisappear(): void { this.active = false; }

  private async inspectProject(): Promise<void> {
    this.busy = true;
    try {
      const data = recordOrEmpty(await AppServices.instance.invokeOwnedModule(this.device,
        'sidebar-settings:get-project-aliases', [], undefined, (): boolean => this.active));
      if (this.active) this.projectSettings = data['settingsSupported'] === true && readNum(data, 'settingsVersion', 0) >= 6;
    } catch (_) {
      if (this.active) this.notice = this.taskCopy('v160_task_settings_error');
    } finally {
      if (this.active) this.busy = false;
    }
  }

  private async browse(path: string): Promise<void> {
    this.busy = true;
    this.notice = '';
    try {
      const data = recordOrEmpty(await AppServices.instance.invokeOwnedModule(this.device,
        'fs:list-dir', [path], undefined, (): boolean => this.active));
      if (!this.active) return;
      this.folder = readStr(data, 'resolvedPath');
      this.parentDir = readStr(data, 'parent');
      const entries = data['entries'];
      this.entries = Array.isArray(entries) ? (entries as Object[]).filter((entry: Object): boolean =>
        (readStr(recordOrEmpty(entry), 'kind') || 'dir') === 'dir').slice(0, 30)
        .map((entry: Object): string => readStr(recordOrEmpty(entry), 'path')) : [];
    } catch (error) {
      if (this.active) this.notice = safeErrorMessage(error);
    } finally { if (this.active) this.busy = false; }
  }

  private async change(path: string, remove: boolean): Promise<void> {
    if (this.busy) return;
    if (!remove && this.dirs.includes(path)) {
      this.notice = this.taskCopy('v160_task_duplicate');
      return;
    }
    const next = remove ? this.dirs.filter((dir: string): boolean => path !== dir) : this.dirs.concat([path]);
    this.busy = true;
    this.notice = '';
    try {
      const result = await readTaskDetail(this.device, 'maker:set-extra-dirs', [this.session.id, next], (): boolean => this.active);
      if (!this.active) return;
      const updated = await AppServices.instance.tasks.loadSession(this.device, this.session.id);
      if (this.active) this.dirs = Array.isArray(result) ? result as string[] : updated?.extraDirs ?? this.dirs;
    } catch (error) {
      if (this.active) this.notice = safeErrorMessage(error);
    } finally { if (this.active) this.busy = false; }
  }

  @Builder
  directoryRow(path: string, remove: boolean) {
    Row({ space: 8 }) {
      Text(path).fontSize(UI_FONT_SECONDARY).layoutWeight(1)
        .fontColor(remove ? $r('app.color.text_primary') : $r('app.color.accent'))
        .onClick(() => { if (!remove && !this.busy) void this.browse(path); })
      UiActionButton({ label: remove ? this.taskCopy('v160_task_remove') : this.taskCopy('v160_task_add'), actionEnabled: !this.busy,
        onAction: () => { void this.change(path, remove); } })
    }.width('100%')
  }

  build() {
    Scroll(this.sheetScroller) {
      Column({ space: 10 }) {
        if (this.busy) { LoadingProgress().width(24).height(24) }
        if (this.notice) { Text(this.notice).fontColor($r('app.color.warn')).fontSize(UI_FONT_SECONDARY) }
        if (!this.dirs.length) {
          Text(this.projectSettings ? this.taskCopy('v160_task_project_settings') : this.taskCopy('v160_task_no_dirs'))
            .fontColor($r('app.color.text_secondary')).fontSize(UI_FONT_SECONDARY)
        }
        ForEach(this.dirs, (dir: string) => { this.directoryRow(dir, true) }, (dir: string): string => dir)
        if (!this.projectSettings) {
          UiActionButton({ label: this.folder ? this.taskCopy('v160_task_collapse') : this.taskCopy('v160_task_browse'), actionEnabled: !this.busy,
            onAction: () => { if (this.folder) this.folder = ''; else void this.browse(this.session.workingDir); } })
          if (this.folder) {
            if (this.parentDir) {
              UiActionButton({ label: this.taskCopy('v160_task_up'), actionEnabled: !this.busy, onAction: () => { void this.browse(this.parentDir); } })
            }
            this.directoryRow(this.folder, false)
            ForEach(this.entries, (dir: string) => { this.directoryRow(dir, false) }, (dir: string): string => dir)
          }
        }
      }.alignItems(HorizontalAlign.Start).padding(16).width('100%')
        .onAreaChange(() => this.sheetScroll?.measure())
    }.height('100%').align(Alignment.Top)
      .attributeModifier(paneSheetScroll(this.sheetScroll, this.sheetScroller))
  }
}
