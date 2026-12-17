import { SettingsHeader } from '../components/common/SettingsHeader';
import { UiListGroup, UiListRow, UiCard } from '../components/common/UiList';
import { UiActionButton, UiActionKind, UiIconButton } from '../components/common/UiActions';
import { UI_SPACE_PAGE, UI_SPACE_INLINE, UI_FONT_TITLE_S, UI_FONT_SECONDARY, UI_TOUCH_TARGET_MIN } from '../components/UiKit';
import { harmonyV12String } from '../core/HarmonyStrings';
import { SessionImportControl } from '../components/SessionImportPanel';
import { router } from '@kit.ArkUI';
import { AppServices } from '../core/AppServices';
import { Directory, ManagedDevice } from '../core/management/Directory';
import { checkUpdates, verifyUpdate, computer, DEVICE_PRESET_ICON_IDS, installUpdate, machine, Machine, updatable,
  updatePolicy, UpdatePolicy, UpdatePatch, saveMobilePeerUpdatePolicy, suspendMobilePeerUpdateVerification,
  updateEntry, Update, watchUpdates } from '../core/management/portable';
import { readObj } from '../core/tasks/TaskModels';
import { uiConfirm, uiConfirmCopy } from '../components/common/UiOverlay';

const SHELLS: string[] = ['auto', 'zsh', 'bash', 'fish', 'sh', 'pwsh', 'powershell', 'cmd', 'gitbash', 'wsl'];
const HOURS: number[] = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23];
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
  @State private policy: UpdatePolicy | undefined = undefined;
  @State private saving: boolean = false;
  @State private update: Update = { kind: '' };
  @StorageProp('cindyAppForeground') @Watch('monitor') foreground: boolean = true;
  private directory: Directory = new Directory();
  private visible: boolean = false;
  private timer: number = -1;
  private stop?: () => void;
  private deviceOff?: () => void;
  private ownerOff?: () => void;
  private statusOff?: () => void;
  private linkOff?: () => void;
  private verificationKey: string = '';
  private unsupported: boolean = false;

  aboutToAppear(): void {
    this.ownerOff = Directory.observe(() => {
      if (this.visible && !this.directory.current()) this.onPageShow();
    });
    this.stop = watchUpdates(() => {
      if (!this.directory.current()) return;
      if (this.target) {
        this.update = updateEntry(this.target.deviceId);
        this.policy = updatePolicy(this.target.deviceId);
      }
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
      }
    });
    this.statusOff = AppServices.instance.onStatus(() => this.monitor());
    this.linkOff = AppServices.instance.onModulePush((device: string, channel: string): void => {
      if (device === this.target?.deviceId && (channel === 'link-opened' || channel === 'link-closed')) this.verifyCurrentUpdate();
    });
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

  aboutToDisappear(): void { this.onPageHide(); this.ownerOff?.(); this.stop?.(); this.statusOff?.(); this.linkOff?.(); this.deviceOff?.(); }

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
      if (this.foreground && !this.target) void this.probe(false);
    } catch (_) { if (directory.current()) this.error = harmonyV12String(getContext(this), 'v160_device_directory'); }
    finally { if (directory.current()) this.busy = false; }
  }

  private openDevice(row: ManagedDevice): void {
    this.target = row;
    this.draft = row.name;
    this.update = updateEntry(row.deviceId);
    this.policy = updatePolicy(row.deviceId);
    this.unsupported = false;
    this.summary = '';
    this.monitor();
  }

  private verifyCurrentUpdate(): void {
    const row = this.target;
    if (!row || !this.allowed(row)) {
      if (row && this.verificationKey) suspendMobilePeerUpdateVerification(row.deviceId);
      this.verificationKey = '';
      return;
    }
    if (!this.visible || !this.foreground || !updatable(row)) return;
    const key = JSON.stringify([row.deviceId, AppServices.instance.client.connectionIdentity(row.deviceId), row.appVersion]);
    if (key === this.verificationKey) return;
    this.verificationKey = key;
    void verifyUpdate(this.directory.invoke, row.deviceId, row.appVersion);
  }

  private monitor(): void {
    clearInterval(this.timer);
    this.verifyCurrentUpdate();
    if (!this.target || !this.allowed(this.target) || !this.visible || !this.foreground) return;
    if (this.unsupported) return;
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

  private async savePolicy(patch: UpdatePatch): Promise<void> {
    const row = this.target;
    if (!row || this.saving || !this.allowed(row)) return;
    this.saving = true;
    this.error = '';
    const directory = this.directory;
    try {
      const saved = await saveMobilePeerUpdatePolicy(directory.invoke, row.deviceId, patch);
      if (!saved && directory.current() && this.target === row) {
        this.error = harmonyV12String(getContext(this), 'link162_policyUnverified');
      }
    } finally { this.saving = false; }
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
          (update.busy ? '\n' + harmonyV12String(getContext(this), 'link162_busyWarning') : '') +
          (row.platform === 'win32' || row.platform === 'linux' ? '\n' + harmonyV12String(getContext(this),
            row.platform === 'win32' ? 'link162_windowsPermissionHint' : 'link162_linuxPermissionHint') : ''), harmonyV12String(getContext(this), 'v160_device_update'), harmonyV12String(getContext(this), 'v160_device_cancel')))) return;
        if (!directory.current() || !this.allowed(row) || this.target !== row || update.targetVersion !== this.update.targetVersion) return;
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

  private durationLabel(hours: number): string {
    return harmonyV12String(getContext(this), hours === 1 ? 'link162_windowHours_one' : 'link162_windowHours_other', String(hours));
  }

  @Builder
  private policyOptions() {
    UiListGroup({ heading: '', headingHidden: true, outlined: true }) {
      UiListRow({ label: $r('app.string.link162_idleInstall'), switchValue: this.policy!.autoRelaunchOnIdle,
        rowEnabled: !this.saving, onRowClick: () => { void this.savePolicy({ autoRelaunchOnIdle: !this.policy!.autoRelaunchOnIdle }); } })
      if (this.policy!.autoRelaunchOnIdle && this.policy!.timeZone) {
        Row() {
          Text($r('app.string.link162_windowStart')).layoutWeight(1)
          Select([-1].concat(HOURS).map((hour: number): SelectOption => ({
            value: hour < 0 ? $r('app.string.link162_anyTime') : String(hour).padStart(2, '0') + ':00' })))
            .selected((this.policy!.autoUpdateWindow?.startHour ?? -1) + 1)
            .value(this.policy!.autoUpdateWindow ? String(this.policy!.autoUpdateWindow!.startHour).padStart(2, '0') + ':00' : $r('app.string.link162_anyTime'))
            .enabled(!this.saving).onSelect((index: number) => {
              void this.savePolicy({ autoUpdateWindow: index === 0 ? null :
                { startHour: index - 1, durationHours: this.policy!.autoUpdateWindow?.durationHours ?? 2 } });
            })
        }.width('100%')
        if (this.policy!.autoUpdateWindow) {
          Row() {
            Text($r('app.string.link162_windowDuration')).layoutWeight(1)
            Select(HOURS.map((index: number): SelectOption => ({ value: this.durationLabel(index + 1) })))
              .selected(this.policy!.autoUpdateWindow!.durationHours - 1)
              .value(this.durationLabel(this.policy!.autoUpdateWindow!.durationHours)).enabled(!this.saving)
              .onSelect((index: number) => {
                void this.savePolicy({ autoUpdateWindow: { startHour: this.policy!.autoUpdateWindow!.startHour, durationHours: index + 1 } });
              })
          }.width('100%')
        }
        Text($r('app.string.link162_desktopTimeZone', this.policy!.timeZone)).fontColor($r('app.color.text_secondary'))
      }
      if (this.saving) { Text($r('app.string.link162_savingPolicy')) }
    }
  }

  @Builder
  private detail() {
    UiCard({ outlined: true }) {
      Column({ space: UI_SPACE_INLINE }) {
        Text(this.target!.name).fontSize(UI_FONT_TITLE_S).fontWeight(FontWeight.Bold)
        Text(this.target!.platform + '  ' + this.target!.appVersion + '  ' + (this.target!.online ? harmonyV12String(getContext(this), 'v160_device_online') : harmonyV12String(getContext(this), 'v160_device_offline')))
        Text(this.target!.specs)
        Text(this.target!.deviceId).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary')).copyOption(CopyOptions.LocalDevice)
        if (computer(this.target!) && !this.target!.remoteControlEnabled) { Text($r('app.string.acct_no_control')) }
        if (this.allowed(this.target!)) {
          Text(this.summary || harmonyV12String(getContext(this), 'v160_device_loading')).fontColor($r('app.color.text_secondary'))
          UiActionButton({ label: $r('app.string.acct_cloud_cloudSettings_instance_refresh'), onAction: () => { void this.measure(true); } })
          if (updatable(this.target!)) {
            Text((this.update.ready ? harmonyV12String(getContext(this), 'v160_device_downloaded') : this.updateLabel(this.update.phase || this.update.kind)) + ' ' + (this.update.targetVersion || ''))
            if (this.update.reason === 'restart_unverified' || this.update.reason === 'running_previous_version') {
              Text($r('app.string.link162_restartUnverified'))
            }
            if (['manual_download', 'relaunch_not_started', 'relaunch_cancelled'].includes(this.update.reason ?? '')) {
              Text($r('app.string.link162_installUnverified'))
            }
            if (this.update.legacyChannel || this.update.reason === 'legacy_channel_unverified') {
              Text($r('app.string.link162_legacyChannel'))
            }
            if (this.update.kind === 'available') {
              UiActionButton({ label: $r('app.string.acct_update'), onAction: () => { void this.perform('update'); } })
            }
            UiActionButton({ label: $r('app.string.acct_deviceLink_piKernel_check'), actionEnabled: this.update.kind !== 'updating', onAction: () => { void this.probe(true); } })
          }
        }
      }.width('100%').alignItems(HorizontalAlign.Start)
    }
    if (this.allowed(this.target!) && this.policy) { this.policyOptions() }
    if (this.allowed(this.target!)) {
      UiListGroup({ heading: '', headingHidden: true, outlined: true }) {
        Row({ space: UI_SPACE_INLINE }) {
          Select(SHELLS.map((v: string): SelectOption => ({ value: v === 'auto' ? harmonyV12String(getContext(this), 'v160_device_shell') : v })))
            .selected(this.shellIndex).value(this.shellIndex ? SHELLS[this.shellIndex] : harmonyV12String(getContext(this), 'v160_device_shell'))
            .onSelect((index: number) => { if (index !== this.shellIndex) this.shellIndex = index; })
          UiListRow({ label: $r('app.string.acct_remoteTerminal_title'), showChevron: true, onRowClick: () => {
            void router.pushUrl({ url: 'pages/TerminalPage', params: {
              deviceId: this.target!.deviceId, shell: SHELLS[this.shellIndex] } });
          } }).layoutWeight(1)
        }.padding({ left: UI_SPACE_PAGE })
        UiListRow({ label: $r('app.string.acct_remoteDesktop_title'), showChevron: true, onRowClick: () => {
          void router.pushUrl({ url: 'pages/DesktopPage', params: { deviceId: this.target!.deviceId } });
        } })
        SessionImportControl({ deviceId: this.target!.deviceId, online: this.target!.online })
        UiListRow({ label: $r('app.string.acct_mcpApps_sessionPluginDetails'), showChevron: true, onRowClick: () => {
          void router.pushUrl({ url: 'pages/PluginPage', params: { deviceId: this.target!.deviceId } });
        } })
      }
    }
    UiCard({ outlined: true }) {
      Column({ space: UI_SPACE_INLINE }) {
        TextInput({ text: this.draft, placeholder: $r('app.string.acct_devices_list_renameDevice_placeholder') }).maxLength(64).onChange((v: string) => { this.draft = v; })
        UiActionButton({ label: $r('app.string.acct_settings_projectInfo_saveName'),
          actionEnabled: !!this.draft.trim() && this.draft.trim() !== this.target!.name, onAction: () => { void this.perform('rename'); } })
        Select([harmonyV12String(getContext(this), 'v160_device_auto')].concat(DEVICE_PRESET_ICON_IDS).map((v: string): SelectOption => ({ value: v })))
          .selected(DEVICE_PRESET_ICON_IDS.indexOf(this.target!.icon) + 1)
          .value(this.target!.icon || harmonyV12String(getContext(this), 'v160_device_auto'))
          .onSelect((i: number) => {
            const icon = i === 0 ? '' : DEVICE_PRESET_ICON_IDS[i - 1];
            if (icon !== undefined && icon !== this.target!.icon) void this.perform('icon', icon);
          })
      }.width('100%').alignItems(HorizontalAlign.Start)
    }
    if (!this.target!.isSelf) {
      UiActionButton({ label: $r('app.string.acct_remove'), kind: UiActionKind.Danger, onAction: () => { void this.perform('remove'); } })
    }
    UiActionButton({ label: $r('app.string.acct_list'), onAction: () => { this.onBackPress(); } })
  }

  build() {
    Column() {
      SettingsHeader({ heading: this.target ? $r('app.string.acct_devices_management_details') : $r('app.string.acct_devices_management_title'),
        goBack: () => { if (!this.onBackPress()) router.back(); } }) {
        UiIconButton({ glyph: $r('sys.symbol.arrow_clockwise'), label: harmonyV12String(getContext(this), 'acct_refresh_list'),
          actionEnabled: !this.busy, onAction: () => { void this.reload(); } })
      }
      Scroll() {
        Column({ space: UI_SPACE_PAGE }) {
          if (this.error) { Text(this.error).fontColor($r('app.color.danger')) }
          if (this.busy) { LoadingProgress().width(UI_TOUCH_TARGET_MIN).height(UI_TOUCH_TARGET_MIN) }
          if (this.target) {
            this.detail()
          } else {
            if (this.rows.length) {
              UiListGroup({ heading: '', headingHidden: true, outlined: true }) {
                ForEach(this.rows, (row: ManagedDevice, index: number) => {
                  if (index > 0) { Divider().color($r('app.color.border')).margin({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE }) }
                  UiListRow({ label: (row.icon || (computer(row) ? '💻' : '📱')) + '  ' + row.name +
                    (row.isSelf ? harmonyV12String(getContext(this), 'v160_device_self') : ''),
                    value: row.online ? (this.updateLabel(row.update) || harmonyV12String(getContext(this), 'v160_device_online')) :
                      harmonyV12String(getContext(this), 'v160_device_offline'), showChevron: true, onRowClick: () => this.openDevice(row) })
                }, (row: ManagedDevice, index: number): string => JSON.stringify([index, row]))
              }
            }
            if (!this.rows.length && !this.busy && !this.error) { Text($r('app.string.acct_empty')) }
          }
        }.width('100%').padding(UI_SPACE_PAGE).enabled(!this.busy).alignItems(HorizontalAlign.Start)
      }.width('100%').layoutWeight(1).align(Alignment.Top)
    }.width('100%').height('100%').backgroundColor($r('app.color.bg_card'))
  }
}
