import { harmonyV12String } from '../core/HarmonyStrings';
import { SessionImportControl } from '../components/SessionImportPanel';
import { router } from '@kit.ArkUI';
import { AppServices } from '../core/AppServices';
import { Directory, ManagedDevice } from '../core/management/Directory';
import { checkUpdates, computer, DEVICE_PRESET_ICON_IDS, installUpdate, machine, Machine, updatable,
  updateEntry, Update, watchUpdates } from '../core/management/portable';
import { readObj } from '../core/tasks/TaskModels';
import { uiConfirm, uiConfirmCopy } from '../components/common/UiOverlay';

const SHELLS: string[] = ['auto', 'zsh', 'bash', 'fish', 'sh', 'pwsh', 'powershell', 'cmd', 'gitbash', 'wsl'];
const LABELS: Record<string, string> = { 'checking': 'v160_device_checking', 'up-to-date': 'v160_device_latest',
  'unsupported': 'v160_device_unsupported', 'unavailable': 'v160_device_unavailable', 'available': 'v160_device_available',
  'downloading': 'v160_device_downloading', 'relaunching': 'v160_device_restarting' };

@Entry
@Component
struct DevicePage {
  private updateLabel(phase: string): string {
    return LABELS[phase] ? harmonyV12String(getContext(this), LABELS[phase]) : '';
  }

  private spaceText(bytes: Object): string {
    return typeof bytes === 'number' ? (bytes / 1073741824).toFixed(1) + ' GB' : harmonyV12String(getContext(this), 'v160_device_unknown');
  }

  private statusText(value: Machine): string {
    if (value.kind === 'update-required') return harmonyV12String(getContext(this), 'v160_device_upgrade');
    const data = value.status;
    if (!data) return harmonyV12String(getContext(this), 'v160_device_unreadable');
    const cpu = readObj(data, 'cpu');
    const memory = readObj(data, 'memory');
    const disk = readObj(data, 'disk');
    const lines = [harmonyV12String(getContext(this), 'v160_device_cores', String(cpu['logicalCores'])) + '  ' + (cpu['busyPercent'] ?? '—') + '%',
      harmonyV12String(getContext(this), 'v160_device_memory') + this.spaceText(memory['availableBytes']) + ' / ' + this.spaceText(memory['totalBytes'])];
    if (disk['totalBytes']) lines.push(harmonyV12String(getContext(this), 'v160_device_disk') + this.spaceText(disk['freeBytes']) + ' / ' + this.spaceText(disk['totalBytes']));
    if (data['idleSeconds'] != null) lines.push(harmonyV12String(getContext(this), 'v160_device_idle', String(data['idleSeconds'])));
    if (data['onBattery'] != null) lines.push(data['onBattery'] ? harmonyV12String(getContext(this), 'v160_device_battery') : harmonyV12String(getContext(this), 'v160_device_power'));
    if (data['runningTasks'] != null) lines.push(harmonyV12String(getContext(this), 'v160_device_running') + data['runningTasks']);
    return lines.join('\n');
  }

  @State private rows: ManagedDevice[] = [];
  @State private target: ManagedDevice | null = null;
  @State private busy: boolean = false;
  @State private shellIndex: number = 0;
  @State private draft: string = '';
  @State private error: string = '';
  @State private summary: string = '';
  @State private update: Update = { kind: '' };
  @StorageProp('cindyAppForeground') @Watch('monitor') foreground: boolean = true;
  private directory: Directory = new Directory();
  private visible: boolean = false;
  private timer: number = -1;
  private stop?: () => void;
  private deviceOff?: () => void;
  private ownerOff?: () => void;
  private statusOff?: () => void;
  private unsupported: boolean = false;

  aboutToAppear(): void {
    this.ownerOff = Directory.observe(() => {
      if (this.visible && !this.directory.current()) this.onPageShow();
    });
    this.stop = watchUpdates(() => {
      if (!this.directory.current()) return;
      if (this.target) this.update = updateEntry(this.target.deviceId);
      for (const row of this.rows) row.update = updateEntry(row.deviceId).kind;
      this.rows = this.rows.slice();
    });
    this.deviceOff = AppServices.instance.tasks.onChanged(() => {
      const row = this.target;
      if (!row || !computer(row)) return;
      for (const live of AppServices.instance.tasks.deviceList) {
        if (row.deviceId !== live.deviceId || (row.online === live.online &&
          row.remoteControlEnabled === live.remoteControlEnabled && row.appVersion === live.appVersion)) continue;
        row.online = live.online;
        row.remoteControlEnabled = live.remoteControlEnabled;
        row.appVersion = live.appVersion;
        this.summary = '';
        this.monitor();
        if (this.allowed(row)) void this.probe(false);
      }
    });
    this.statusOff = AppServices.instance.onStatus(() => this.monitor());
  }

  onPageShow(): void {
    this.visible = true;
    if (!this.directory.current()) {
      if (!this.directory.sameAccount()) { router.back(); return; }
      const deviceId = this.target?.deviceId;
      this.directory = new Directory();
      this.busy = false;
      this.target = null;
      this.rows = [];
      this.monitor();
      void this.reload(deviceId);
      return;
    }
    void this.reload();
  }

  onPageHide(): void { this.visible = false; clearInterval(this.timer); }

  aboutToDisappear(): void { this.onPageHide(); this.ownerOff?.(); this.stop?.(); this.statusOff?.(); this.deviceOff?.(); }

  onBackPress(): boolean {
    if (!this.target) return false;
    this.target = null;
    this.error = '';
    this.monitor();
    return true;
  }

  private async reload(deviceId?: string): Promise<void> {
    if (this.busy) return;
    this.error = '';
    this.busy = true;
    const directory = this.directory;
    try {
      this.rows = await directory.list();
      const id = deviceId || this.target?.deviceId || ((router.getParams() as Record<string, string>)?.['deviceId'] ?? '');
      if (id) {
        const item = this.rows.find((v: ManagedDevice): boolean => v.deviceId === id);
        if (item) this.openDevice(item);
        else { this.target = null; this.error = harmonyV12String(getContext(this), 'v160_device_missing'); }
      }
      if (this.foreground) void this.probe(false);
    } catch (_) { if (directory.current()) this.error = harmonyV12String(getContext(this), 'v160_device_directory'); }
    finally { if (directory.current()) this.busy = false; }
  }

  private openDevice(row: ManagedDevice): void {
    this.target = row;
    this.draft = row.name;
    this.update = updateEntry(row.deviceId);
    this.unsupported = false;
    this.summary = '';
    this.monitor();
  }

  private monitor(): void {
    clearInterval(this.timer);
    if (!this.target || !this.visible || !this.foreground || !this.allowed(this.target) || this.unsupported) return;
    void this.measure(false);
    this.timer = setInterval(() => { void this.measure(false); }, 15000);
  }

  private allowed(row: ManagedDevice): boolean {
    return computer(row) && row.online && row.remoteControlEnabled && this.directory.current() &&
      AppServices.instance.client.getStatus() === 'online';
  }

  private async measure(force: boolean): Promise<void> {
    const row = this.target;
    if (!row || !this.allowed(row)) return;
    const directory = this.directory;
    const result = await machine(directory.invoke, row.deviceId, force);
    if (!directory.current() || !this.visible || !this.foreground || row.deviceId !== this.target?.deviceId || !this.allowed(row)) return;
    this.summary = this.statusText(result);
    this.unsupported = result.kind === 'update-required';
    if (this.unsupported) clearInterval(this.timer);
  }

  private async probe(force: boolean): Promise<void> {
    const directory = this.directory;
    const targets = force && this.target ? [this.target] : this.rows;
    await checkUpdates(directory.invoke, targets, force, () => this.visible && this.foreground &&
      directory.current() && AppServices.instance.client.getStatus() === 'online');
  }

  private async perform(action: string, value: string = ''): Promise<void> {
    const row = this.target;
    if (!row || this.busy) return;
    const directory = this.directory;
    this.busy = true;
    this.error = '';
    try {
      if (action === 'remove') {
        if (!await uiConfirm(this.getUIContext(), uiConfirmCopy(harmonyV12String(getContext(this), 'v160_device_remove_title'), harmonyV12String(getContext(this), 'v160_device_confirm', row.name), harmonyV12String(getContext(this), 'v160_device_remove'), harmonyV12String(getContext(this), 'v160_device_cancel')))) return;
        await directory.remove(row);
        if (!directory.current()) return;
        this.target = null;
        this.monitor();
      } else if (action === 'rename') {
        await directory.rename(row, this.draft.trim());
      } else if (action === 'icon') {
        await directory.icon(row.deviceId, value);
      } else {
        const update = this.update;
        if (!update.targetVersion || !update.currentVersion) return;
        if (!await uiConfirm(this.getUIContext(), uiConfirmCopy(harmonyV12String(getContext(this), 'v160_device_restart'),
          row.name + '  ' + update.currentVersion + ' → ' + update.targetVersion +
          (update.busy ? '\n' + harmonyV12String(getContext(this), 'v160_device_busy') : ''), harmonyV12String(getContext(this), 'v160_device_update'), harmonyV12String(getContext(this), 'v160_device_cancel')))) return;
        if (!directory.current() || !this.allowed(row)) return;
        const error = await installUpdate(directory.invoke, row.deviceId, update.targetVersion, update.currentVersion);
        if (directory.current() && error) this.error = error === 'PEER_APP_UPDATE_VERSION_CHANGED' ? harmonyV12String(getContext(this), 'v160_device_changed') : harmonyV12String(getContext(this), 'v160_device_incomplete');
        return;
      }
      if (!directory.current()) return;
      this.busy = false;
      await this.reload();
    } catch (e) {
      if (!directory.current()) return;
      if ((e as Error).message === 'ALREADY_EXISTS') {
        this.busy = false;
        await this.reload();
        if (!this.error) this.error = this.target?.online ? harmonyV12String(getContext(this), 'v160_device_online_remove') : harmonyV12String(getContext(this), 'v160_device_refused');
      } else this.error = harmonyV12String(getContext(this), 'v160_device_failed');
    } finally { if (directory.current()) this.busy = false; }
  }

  @Builder
  private detail() {
    Text(this.target!.name).fontSize(22).fontWeight(FontWeight.Bold)
    Text(this.target!.platform + '  ' + this.target!.appVersion + '  ' + (this.target!.online ? harmonyV12String(getContext(this), 'v160_device_online') : harmonyV12String(getContext(this), 'v160_device_offline')))
    Text(this.target!.specs)
    Text(this.target!.deviceId).copyOption(CopyOptions.LocalDevice)
    if (computer(this.target!) && !this.target!.remoteControlEnabled) { Text($r('app.string.acct_no_control')) }
    if (this.allowed(this.target!)) {
      Text(this.summary || harmonyV12String(getContext(this), 'v160_device_loading')).lineHeight(24)
      Button($r('app.string.acct_cloud_cloudSettings_instance_refresh')).onClick(() => { void this.measure(true); })
      if (updatable(this.target!)) {
        Text((this.update.ready ? harmonyV12String(getContext(this), 'v160_device_downloaded') : this.updateLabel(this.update.phase || this.update.kind)) + ' ' + (this.update.targetVersion || ''))
        if (this.update.kind === 'available') {
          Button($r('app.string.acct_update')).onClick(() => { void this.perform('update'); })
        }
        Button($r('app.string.acct_deviceLink_piKernel_check')).enabled(this.update.kind !== 'updating').onClick(() => { void this.probe(true); })
      }
      Row({ space: 8 }) {
        Select(SHELLS.map((v: string): SelectOption => ({ value: v === 'auto' ? harmonyV12String(getContext(this), 'v160_device_shell') : v })))
          .selected(this.shellIndex).value(this.shellIndex ? SHELLS[this.shellIndex] : harmonyV12String(getContext(this), 'v160_device_shell'))
          .onSelect((index: number) => { if (index !== this.shellIndex) this.shellIndex = index; })
        Button($r('app.string.acct_remoteTerminal_title')).onClick(() => {
          void router.pushUrl({ url: 'pages/TerminalPage', params: {
            deviceId: this.target!.deviceId, shell: SHELLS[this.shellIndex] } });
        })
      }
      Button($r('app.string.acct_remoteDesktop_title')).onClick(() => {
        void router.pushUrl({ url: 'pages/DesktopPage', params: { deviceId: this.target!.deviceId } });
      })
      SessionImportControl({ deviceId: this.target!.deviceId, online: this.target!.online })
      Button($r('app.string.acct_mcpApps_sessionPluginDetails')).onClick(() => {
        void router.pushUrl({ url: 'pages/PluginPage', params: { deviceId: this.target!.deviceId } });
      })
    }
    TextInput({ text: this.draft, placeholder: $r('app.string.acct_devices_list_renameDevice_placeholder') }).maxLength(64).onChange((v: string) => { this.draft = v; })
    Button($r('app.string.acct_settings_projectInfo_saveName')).enabled(!!this.draft.trim() && this.draft.trim() !== this.target!.name)
      .onClick(() => { void this.perform('rename'); })
    Select([harmonyV12String(getContext(this), 'v160_device_auto')].concat(DEVICE_PRESET_ICON_IDS).map((v: string): SelectOption => ({ value: v })))
      .selected(DEVICE_PRESET_ICON_IDS.indexOf(this.target!.icon) + 1)
      .value(this.target!.icon || harmonyV12String(getContext(this), 'v160_device_auto'))
      .onSelect((i: number) => {
        const icon = i === 0 ? '' : DEVICE_PRESET_ICON_IDS[i - 1];
        if (icon !== undefined && icon !== this.target!.icon) void this.perform('icon', icon);
      })
    if (!this.target!.isSelf) {
      Button($r('app.string.acct_remove')).fontColor($r('app.color.danger')).backgroundColor($r('app.color.bg_card'))
        .onClick(() => { void this.perform('remove'); })
    }
    Button($r('app.string.acct_list')).onClick(() => { this.onBackPress(); })
  }

  build() {
    Navigation() {
      Scroll() {
        Column({ space: 14 }) {
          if (this.error) { Text(this.error).fontColor($r('app.color.danger')) }
          if (this.busy) { LoadingProgress().width(32).height(32) }
          if (this.target) {
            this.detail()
          } else {
            ForEach(this.rows, (row: ManagedDevice) => {
              Row({ space: 8 }) {
                Text(row.icon || (computer(row) ? '💻' : '📱'))
                Text(row.name + (row.isSelf ? harmonyV12String(getContext(this), 'v160_device_self') : '')).layoutWeight(1)
                Text(row.online ? (this.updateLabel(row.update) || harmonyV12String(getContext(this), 'v160_device_online')) : harmonyV12String(getContext(this), 'v160_device_offline'))
              }.padding(16).width('100%').backgroundColor($r('app.color.bg_card')).borderRadius(16)
                .onClick(() => this.openDevice(row))
            }, (row: ManagedDevice): string => JSON.stringify(row))
            if (!this.rows.length && !this.busy && !this.error) { Text($r('app.string.acct_empty')) }
          }
          Button($r('app.string.acct_refresh_list')).onClick(() => { void this.reload(); })
        }.width('100%').padding(16).enabled(!this.busy).alignItems(HorizontalAlign.Start)
      }.width('100%').height('100%')
    }.title(this.target ? $r('app.string.acct_devices_management_details') : $r('app.string.acct_devices_management_title')).titleMode(NavigationTitleMode.Mini).mode(NavigationMode.Stack)
  }
}
