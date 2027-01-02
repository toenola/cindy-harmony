import { KeyboardAvoidMode, window } from '@kit.ArkUI';
import { AppServices } from '../../core/AppServices';
import { harmonyV12String, localDateLabel } from '../../core/HarmonyStrings';
import { PeerSnapshot } from '../../core/device-link/portable/index';
import { RelayRoute } from '../../core/device-link/RelayRoute';
import { Directory, liveDevice, ManagedDevice } from '../../core/management/Directory';
import { deviceBytes, deviceGridColumns, deviceIdleKey, DeviceLink, deviceLink, DeviceMeter, deviceMeters, DeviceRoute,
  deviceSections, deviceSeen, deviceSystemLabel, deviceSystemName } from '../../core/management/DevicePresentation';
import { checkUpdates, computer, DEVICE_PRESET_ICON_IDS, deviceIconId, installUpdate, machine, Machine,
  saveMobilePeerUpdatePolicy, suspendMobilePeerUpdateVerification, updatable, Update, updateEntry, UpdatePatch, UpdatePolicy,
  updatePolicy, verifyUpdate, watchUpdates } from '../../core/management/portable';
import { DeviceView, readNum } from '../../core/tasks/TaskModels';
import { DEFAULT_READING_SIZE, READING_SIZE_KEY, readingFont } from '../../core/settings/ReadingAppearance';
import { UI_APP_FOREGROUND_STORAGE_KEY, UI_FONT_HINT, UI_FONT_SECONDARY, UI_ICON_SIZE_STANDARD, UI_RADIUS_SMALL_CONTROL,
  UI_SPACE_GROUP, UI_SPACE_INLINE, UI_SPACE_PAGE, UI_SPACE_SECTION, UI_SPACE_TIGHT, UI_TOUCH_TARGET_MIN } from '../UiKit';
import { UiIconButton } from '../common/UiActions';
import { UiCard } from '../common/UiList';
import { uiConfirm, uiConfirmCopy } from '../common/UiOverlay';
import { UiPaneSheet } from '../common/UiPaneSheet';
import { UiSingleLineInput } from '../common/UiSingleLineInput';
import { FLOATING_GLASS_LEVEL, SETTINGS_ROW_INSET } from '../common/UiSurfaceTokens';
import { SelectionMark } from '../settings/ImageChoice';
import { SettingsRow, SettingsSection } from '../settings/SettingsList';
import { SettingsScaffold } from '../settings/SettingsScaffold';
import { DeviceCard, DeviceEntry, DeviceFace } from './DeviceCard';
import { DeviceChoice, DeviceDetail, DeviceMeterFace } from './DeviceDetail';
import { DeviceGlyph } from './DeviceGlyph';

const READING_INTERVAL_MS = 2000;
const MACHINE_INTERVAL_MS = 15000;
const ICON_TILE_MIN_WIDTH = 84;
const DEVICE_NAME_LIMIT = 64;
const AUTOMATIC_ICON = '';
const SHELLS: string[] = ['auto', 'zsh', 'bash', 'fish', 'sh', 'pwsh', 'powershell', 'cmd', 'gitbash', 'wsl'];
const DAY_HOURS = 24;
const DEFAULT_WINDOW_HOURS = 2;

@Component
export struct DeviceManagementPanel {
  @Prop @Watch('onPaneVisible') paneVisible: boolean = false;
  @Prop backHidden: boolean = false;
  initialDeviceId: string = '';
  onClose: () => void = () => {};
  registerBack: (handler: () => boolean) => void = () => {};
  @StorageProp(UI_APP_FOREGROUND_STORAGE_KEY) @Watch('onForeground') foreground: boolean = true;
  @StorageProp(READING_SIZE_KEY) private readingSize: number = DEFAULT_READING_SIZE;
  @StorageProp('cindySystemFontSizeScale') fontScale: number = 1;
  @State private online: DeviceEntry[] = [];
  @State private offline: DeviceEntry[] = [];
  @State private target: DeviceEntry | null = null;
  @State private busy: boolean = false;
  @State private error: string = '';
  @State private reachable: boolean = false;
  @State private machineNote: string = '';
  @State private meters: DeviceMeterFace[] = [];
  @State private facts: string = '';
  @State private update: Update = { kind: '' };
  @State private policy: UpdatePolicy | undefined = undefined;
  @State private saving: boolean = false;
  @State private paneExtent: number = 0;
  @State private choice: DeviceChoice = '';
  @State private shellIndex: number = 0;
  @State @Watch('onRenaming') private renaming: DeviceEntry | null = null;
  @State private keyboardOverlap: number = 0;
  @State private draft: string = '';
  @State private iconEditing: DeviceEntry | null = null;
  private directory: Directory = new Directory();
  private entries: DeviceEntry[] = [];
  private mounted: boolean = false;
  private machineTimer: number = -1;
  private readingTimer: number = -1;
  private offUpdates?: () => void;
  private offTasks?: () => void;
  private offOwner?: () => void;
  private offStatus?: () => void;
  private offLink?: () => void;
  private verificationKey: string = '';
  private unsupported: boolean = false;
  private paneBottom: number = 0;
  private hostWindow?: window.Window;
  private priorAvoidMode?: KeyboardAvoidMode;
  private keyboardListener: (height: number) => void = (height: number): void => this.syncKeyboard(height);

  aboutToAppear(): void {
    this.mounted = true;
    this.registerBack(() => this.goBack());
    this.offOwner = Directory.observe(() => {
      if (this.paneVisible && !this.directory.current()) this.showPane();
    });
    this.offUpdates = watchUpdates(() => {
      if (!this.directory.current()) return;
      if (this.target) {
        this.update = updateEntry(this.target.row.deviceId);
        this.policy = updatePolicy(this.target.row.deviceId);
      }
      for (const entry of this.entries) entry.row.update = updateEntry(entry.row.deviceId).kind;
      this.refreshFaces();
    });
    this.offTasks = AppServices.instance.tasks.onChanged(() => this.syncLiveDevices());
    this.offStatus = AppServices.instance.onStatus(() => {
      this.refreshFaces();
      this.monitor();
    });
    this.offLink = AppServices.instance.onModulePush((device: string, channel: string): void => {
      if (channel !== 'link-opened' && channel !== 'link-closed') return;
      this.refreshFaces();
      if (device === this.target?.row.deviceId) this.verifyCurrentUpdate();
    });
    if (this.paneVisible) this.showPane();
  }

  aboutToDisappear(): void {
    this.mounted = false;
    this.stopTimers();
    this.stopKeyboard();
    this.offOwner?.();
    this.offUpdates?.();
    this.offTasks?.();
    this.offStatus?.();
    this.offLink?.();
  }

  private onPaneVisible(): void {
    if (this.paneVisible) this.showPane();
    else this.stopTimers();
  }

  private onForeground(): void {
    this.monitor();
    this.watchReadings();
  }

  private active(): boolean { return this.mounted && this.paneVisible && this.foreground; }

  private stopTimers(): void {
    clearInterval(this.machineTimer);
    clearInterval(this.readingTimer);
  }

  private showPane(): void {
    if (this.directory.current()) {
      this.watchReadings();
      this.monitor();
      void this.reload();
      return;
    }
    if (!this.directory.sameAccount()) {
      this.stopTimers();
      this.onClose();
      return;
    }
    const deviceId = this.target?.row.deviceId ?? '';
    this.directory = new Directory();
    this.busy = false;
    this.entries = [];
    this.online = [];
    this.offline = [];
    this.closeDetail();
    this.renaming = null;
    this.iconEditing = null;
    this.watchReadings();
    void this.reload(deviceId);
  }

  private goBack(): boolean {
    if (this.renaming || this.iconEditing) {
      this.renaming = null;
      this.iconEditing = null;
      return true;
    }
    if (this.choice) {
      this.choice = '';
      return true;
    }
    if (!this.target) return false;
    this.error = '';
    this.closeDetail();
    return true;
  }

  private closeDetail(): void {
    this.target = null;
    this.choice = '';
    this.monitor();
  }

  private copy(name: string, ...args: string[]): string {
    return harmonyV12String(this.getUIContext().getHostContext(), name, ...args);
  }

  private routeLabel(link: DeviceLink): string {
    switch (link.route) {
      case DeviceRoute.Direct: return this.copy('sys_direct');
      case DeviceRoute.Relay: return this.copy('sys_relay');
      case DeviceRoute.Pending: return this.copy('v167_dev_pending');
      case DeviceRoute.Offline: return this.copy('v160_device_offline');
      default: return '';
    }
  }

  private seenLabel(row: ManagedDevice): string {
    const seen = deviceSeen(row.lastSeenAt, Date.now());
    if (seen.key === 'v167_dev_seen_date') return this.copy(seen.key, localDateLabel(row.lastSeenAt));
    return seen.count > 0 ? this.copy(seen.key, String(seen.count)) : this.copy(seen.key);
  }

  private stateLabel(row: ManagedDevice): string {
    if (!row.online) return this.seenLabel(row);
    if (!computer(row)) return this.copy('v160_device_online');
    if (!row.remoteControlEnabled) return this.copy('acct_no_control');
    return this.copy(row.busy ? 'v167_dev_busy' : 'v167_dev_connected');
  }

  private faceOf(row: ManagedDevice): DeviceFace {
    const controllable = computer(row);
    const encrypted = RelayRoute.instance.agentNet !== undefined;
    const snapshot: PeerSnapshot | null = controllable && row.online && encrypted
      ? AppServices.instance.devicePeerSnapshot(row.deviceId) : null;
    const face = new DeviceFace();
    face.name = row.name;
    face.isSelf = row.isSelf;
    face.online = row.online;
    face.iconId = deviceIconId(row, row.icon);
    face.updateReady = row.online && row.update === 'available';
    face.link = deviceLink(row, controllable, encrypted, snapshot);
    face.route = this.routeLabel(face.link);
    face.system = this.systemName(row);
    face.state = this.stateLabel(row);
    face.stateWarn = controllable && (row.busy || !row.remoteControlEnabled);
    face.version = row.appVersion ? 'v' + row.appVersion : '';
    face.spoken = [row.name, row.isSelf ? this.copy('v167_dev_self') : '', face.route,
      face.link.encrypted ? this.copy('v167_dev_encrypted') : '', face.state,
      face.link.latency ? this.copy('v167_dev_latency') + ' ' + face.link.latency : '',
      face.updateReady ? this.copy('v160_device_available') : '', row.online ? '' : face.version]
      .filter((part: string): boolean => !!part).join(' · ');
    return face;
  }

  private refreshFaces(): void {
    if (!this.active() || !this.directory.current()) return;
    for (const entry of this.entries) entry.show(this.faceOf(entry.row));
  }

  private watchReadings(): void {
    clearInterval(this.readingTimer);
    if (!this.active()) return;
    this.refreshFaces();
    this.readingTimer = setInterval(() => this.refreshFaces(), READING_INTERVAL_MS);
  }

  private showEntries(rows: ManagedDevice[]): void {
    this.entries = rows.map((row: ManagedDevice): DeviceEntry => {
      const kept = this.entries.find((entry: DeviceEntry): boolean => entry.row.deviceId === row.deviceId);
      if (!kept) return new DeviceEntry(row, this.faceOf(row));
      kept.row = row;
      kept.show(this.faceOf(row));
      return kept;
    });
    this.arrange();
  }

  private arrange(): void {
    const sections = deviceSections(this.entries.map((entry: DeviceEntry): DeviceView => entry.row));
    const entryOf = (row: DeviceView): DeviceEntry =>
      this.entries.find((entry: DeviceEntry): boolean => entry.row.deviceId === row.deviceId)!;
    this.online = sections.online.map(entryOf);
    this.offline = sections.offline.map(entryOf);
  }

  private syncLiveDevices(): void {
    if (!this.directory.current()) return;
    let moved = false;
    for (const live of AppServices.instance.tasks.deviceList) {
      const entry = this.entries.find((item: DeviceEntry): boolean => item.row.deviceId === live.deviceId);
      if (!entry || !computer(entry.row)) continue;
      const next = liveDevice(entry.row, live);
      if (!next) continue;
      const linkChanged = entry.row.online !== next.online || entry.row.remoteControlEnabled !== next.remoteControlEnabled ||
        entry.row.appVersion !== next.appVersion;
      moved = moved || entry.row.online !== next.online;
      entry.row = next;
      entry.show(this.faceOf(next));
      if (entry === this.target && linkChanged) {
        this.clearMachine();
        this.monitor();
      }
    }
    if (moved) this.arrange();
  }

  private async reload(deviceId: string = ''): Promise<void> {
    if (this.busy) return;
    this.error = '';
    this.busy = true;
    const directory = this.directory;
    try {
      const rows = await directory.list();
      if (!this.mounted) return;
      this.showEntries(rows);
      const id = deviceId || this.target?.row.deviceId || this.initialDeviceId;
      this.initialDeviceId = '';
      if (id) {
        const entry = this.entries.find((item: DeviceEntry): boolean => item.row.deviceId === id);
        if (!entry) {
          this.closeDetail();
          this.error = this.copy('v160_device_missing');
        } else if (entry !== this.target) this.openDevice(entry);
        else this.monitor();
      }
      if (this.foreground && !this.target) void this.probe(false);
    } catch (_) { if (directory.current()) this.error = this.copy('v160_device_directory'); }
    finally { if (directory.current()) this.busy = false; }
  }

  private openDevice(entry: DeviceEntry): void {
    this.target = entry;
    this.choice = '';
    this.shellIndex = 0;
    this.error = '';
    this.update = updateEntry(entry.row.deviceId);
    this.policy = updatePolicy(entry.row.deviceId);
    this.unsupported = false;
    this.clearMachine();
    this.monitor();
  }

  private clearMachine(): void {
    this.meters = [];
    this.facts = '';
    this.machineNote = this.copy('v160_device_loading');
  }

  private verifyCurrentUpdate(): void {
    const row = this.target?.row;
    if (!row || !this.allowed(row)) {
      if (row && this.verificationKey) suspendMobilePeerUpdateVerification(row.deviceId);
      this.verificationKey = '';
      return;
    }
    if (!this.active() || !updatable(row)) return;
    const key = JSON.stringify([row.deviceId, AppServices.instance.client.connectionIdentity(row.deviceId), row.appVersion]);
    if (key === this.verificationKey) return;
    this.verificationKey = key;
    void verifyUpdate(this.directory.invoke, row.deviceId, row.appVersion);
  }

  private monitor(): void {
    clearInterval(this.machineTimer);
    this.verifyCurrentUpdate();
    this.reachable = this.target !== null && this.allowed(this.target.row);
    if (!this.reachable || !this.active() || this.unsupported) return;
    void this.measure(false);
    this.machineTimer = setInterval(() => { void this.measure(false); }, MACHINE_INTERVAL_MS);
  }

  private allowed(row: ManagedDevice): boolean {
    return computer(row) && row.online && row.remoteControlEnabled && this.directory.current() &&
      AppServices.instance.client.getStatus() === 'online';
  }

  private async measure(force: boolean): Promise<void> {
    const entry = this.target;
    if (!entry || !this.allowed(entry.row)) return;
    const directory = this.directory;
    const result = await machine(directory.invoke, entry.row.deviceId, force);
    if (!directory.current() || !this.active() || entry !== this.target || !this.allowed(entry.row)) return;
    this.showMachine(result);
    this.unsupported = result.kind === 'update-required';
    if (this.unsupported) clearInterval(this.machineTimer);
  }

  private meterFace(meter: DeviceMeter): DeviceMeterFace {
    const face = new DeviceMeterFace();
    face.used = meter.used;
    const percent = meter.used < 0 ? '—' : meter.used + '%';
    if (meter.kind === 'cpu') {
      face.label = 'CPU';
      face.value = percent + ' · ' + this.copy('v167_dev_cores', String(meter.total));
      return face;
    }
    face.label = this.copy(meter.kind === 'memory' ? 'v167_dev_memory' : 'v167_dev_disk');
    const free = meter.free < 0 ? this.copy('v160_device_unknown') : deviceBytes(meter.free);
    face.value = percent + ' · ' + this.copy(meter.kind === 'memory' ? 'v167_dev_memory_value' : 'v167_dev_disk_value',
      free, deviceBytes(meter.total));
    return face;
  }

  private showMachine(value: Machine): void {
    const data = value.kind === 'update-required' ? undefined : value.status;
    if (!data) {
      this.meters = [];
      this.facts = '';
      this.machineNote = this.copy(value.kind === 'update-required' ? 'v160_device_upgrade' : 'v160_device_unreadable');
      return;
    }
    this.machineNote = '';
    this.meters = deviceMeters(data).map((meter: DeviceMeter): DeviceMeterFace => this.meterFace(meter));
    const facts: string[] = [];
    if (data['idleSeconds'] != null) {
      const idle = deviceIdleKey(readNum(data, 'idleSeconds', 0));
      facts.push(idle.count > 0 ? this.copy(idle.key, String(idle.count)) : this.copy(idle.key));
    }
    if (data['onBattery'] != null) facts.push(this.copy(data['onBattery'] ? 'v160_device_battery' : 'v160_device_power'));
    if (data['runningTasks'] != null) {
      const running = readNum(data, 'runningTasks', 0);
      facts.push(running > 0 ? this.copy('v167_dev_tasks', String(running)) : this.copy('v167_dev_tasks_none'));
    }
    this.facts = facts.join(' · ');
  }

  private async probe(force: boolean): Promise<void> {
    const directory = this.directory;
    const targets = force && this.target ? [this.target.row] : this.entries.map((entry: DeviceEntry): ManagedDevice => entry.row);
    await checkUpdates(directory.invoke, targets, force, () => this.active() && directory.current() &&
      AppServices.instance.client.getStatus() === 'online');
  }

  private async refresh(): Promise<void> {
    await this.reload();
    if (this.target) await this.measure(true);
  }

  private async savePolicy(patch: UpdatePatch): Promise<void> {
    const entry = this.target;
    if (!entry || this.saving || !this.allowed(entry.row)) return;
    this.saving = true;
    this.error = '';
    const directory = this.directory;
    try {
      const saved = await saveMobilePeerUpdatePolicy(directory.invoke, entry.row.deviceId, patch);
      if (!saved && directory.current() && this.target === entry) this.error = this.copy('link162_policyUnverified');
    } finally { this.saving = false; }
  }

  private async confirmUpdate(entry: DeviceEntry, directory: Directory): Promise<void> {
    const update = this.update;
    if (!update.targetVersion || !update.currentVersion) return;
    const row = entry.row;
    const hint = row.platform === 'win32' ? 'link162_windowsPermissionHint' :
      row.platform === 'linux' ? 'link162_linuxPermissionHint' : '';
    const message = [row.name + '  ' + update.currentVersion + ' → ' + update.targetVersion,
      update.busy ? this.copy('link162_busyWarning') : '', hint ? this.copy(hint) : '']
      .filter((part: string): boolean => !!part).join('\n');
    if (!await uiConfirm(this.getUIContext(), uiConfirmCopy(this.copy('v160_device_restart'), message,
      this.copy('v160_device_update'), this.copy('v160_device_cancel')))) return;
    if (!directory.current() || !this.allowed(entry.row) || this.target !== entry ||
      update.targetVersion !== this.update.targetVersion) return;
    const failure = await installUpdate(directory.invoke, row.deviceId, update.targetVersion, update.currentVersion);
    if (directory.current() && failure) {
      this.error = this.copy(failure === 'PEER_APP_UPDATE_VERSION_CHANGED' ? 'v160_device_changed' : 'v160_device_incomplete');
    }
  }

  private async perform(action: string, entry: DeviceEntry, value: string = ''): Promise<void> {
    if (this.busy) return;
    const directory = this.directory;
    const row = entry.row;
    this.busy = true;
    this.error = '';
    try {
      if (action === 'update') {
        await this.confirmUpdate(entry, directory);
        return;
      }
      if (action === 'remove') {
        if (!await uiConfirm(this.getUIContext(), uiConfirmCopy(this.copy('v160_device_remove_title'),
          this.copy('v160_device_confirm', row.name), this.copy('v160_device_remove'), this.copy('v160_device_cancel'), true))) return;
        await directory.remove(row);
        if (!directory.current()) return;
        this.closeDetail();
      } else if (action === 'rename') await directory.rename(row, value);
      else await directory.icon(row.deviceId, value);
      if (!directory.current()) return;
      this.busy = false;
      await this.reload();
    } catch (failure) {
      if (!directory.current()) return;
      if ((failure as Error).message === 'ALREADY_EXISTS') {
        this.busy = false;
        await this.reload();
        const online = this.entries.some((item: DeviceEntry): boolean => item.row.deviceId === row.deviceId && item.row.online);
        if (!this.error) this.error = this.copy(online ? 'v160_device_online_remove' : 'v160_device_refused');
      } else this.error = this.copy('v160_device_failed');
    } finally { if (directory.current()) this.busy = false; }
  }

  private onRenaming(): void {
    if (this.renaming) void this.watchKeyboard();
    else this.stopKeyboard();
  }

  private async watchKeyboard(): Promise<void> {
    const context = this.getUIContext().getHostContext();
    if (this.priorAvoidMode !== undefined || context === undefined) return;
    this.priorAvoidMode = this.getUIContext().getKeyboardAvoidMode();
    this.getUIContext().setKeyboardAvoidMode(KeyboardAvoidMode.NONE);
    const hostWindow = await window.getLastWindow(context);
    if (!this.mounted || !this.renaming || this.hostWindow) return;
    this.hostWindow = hostWindow;
    hostWindow.on('keyboardHeightChange', this.keyboardListener);
  }

  private stopKeyboard(): void {
    this.hostWindow?.off('keyboardHeightChange', this.keyboardListener);
    this.hostWindow = undefined;
    this.keyboardOverlap = 0;
    if (this.priorAvoidMode !== undefined) this.getUIContext().setKeyboardAvoidMode(this.priorAvoidMode);
    this.priorAvoidMode = undefined;
  }

  private syncKeyboard(height: number): void {
    if (!height || !this.hostWindow) {
      this.keyboardOverlap = 0;
      return;
    }
    const windowBottom = this.getUIContext().px2vp(this.hostWindow.getWindowProperties().windowRect.height);
    this.keyboardOverlap = Math.max(0, this.paneBottom - windowBottom + this.getUIContext().px2vp(height));
  }

  private startRename(entry: DeviceEntry): void {
    this.draft = entry.row.name;
    this.renaming = entry;
  }

  private canRename(): boolean {
    const name = this.draft.trim();
    return !this.busy && !!name && name !== this.renaming?.row.name;
  }

  private saveName(): void {
    const entry = this.renaming;
    if (!entry || !this.canRename()) return;
    this.renaming = null;
    void this.perform('rename', entry, this.draft.trim());
  }

  private chooseIcon(iconId: string): void {
    const entry = this.iconEditing;
    this.iconEditing = null;
    if (entry && entry.row.icon !== iconId) void this.perform('icon', entry, iconId);
  }

  private connectionLabel(entry: DeviceEntry): string {
    if (!entry.face.online) return '';
    return [entry.face.route, entry.face.link.encrypted ? this.copy('v167_dev_encrypted') : '']
      .filter((part: string): boolean => !!part).join(' · ');
  }

  private systemName(row: ManagedDevice): string {
    return deviceSystemName(row.deviceId, row.platform, this.copy('v167_dev_cloud'), this.copy('v160_device_unknown'));
  }

  private shellLabel(index: number): string {
    return index === 0 ? this.copy('v160_device_auto') : SHELLS[index];
  }

  private startLabel(hour: number): string {
    return hour < 0 ? this.copy('link162_anyTime') : String(hour).padStart(2, '0') + ':00';
  }

  private durationLabel(hours: number): string {
    return this.copy(hours === 1 ? 'link162_windowHours_one' : 'link162_windowHours_other', String(hours));
  }

  private choiceHeading(): Resource {
    if (this.choice === 'shell') return $r('app.string.v160_device_shell');
    return this.choice === 'start' ? $r('app.string.link162_windowStart') : $r('app.string.link162_windowDuration');
  }

  private choiceOptions(): string[] {
    if (this.choice === 'shell') return SHELLS.map((_shell: string, index: number): string => this.shellLabel(index));
    const options = Array.from({ length: DAY_HOURS }, (_value: Object, index: number): string =>
      this.choice === 'start' ? this.startLabel(index) : this.durationLabel(index + 1));
    return this.choice === 'start' ? [this.startLabel(-1)].concat(options) : options;
  }

  private choiceIndex(): number {
    if (this.choice === 'shell') return this.shellIndex;
    const updateWindow = this.policy?.autoUpdateWindow;
    return this.choice === 'start' ? (updateWindow?.startHour ?? -1) + 1 : (updateWindow?.durationHours ?? 0) - 1;
  }

  private pickOption(index: number): void {
    if (index === this.choiceIndex()) return;
    const updateWindow = this.policy?.autoUpdateWindow;
    if (this.choice === 'shell') this.shellIndex = index;
    else if (this.choice === 'start') {
      void this.savePolicy({ autoUpdateWindow: index === 0 ? null :
        { startHour: index - 1, durationHours: updateWindow?.durationHours ?? DEFAULT_WINDOW_HOURS } });
    } else if (updateWindow) {
      void this.savePolicy({ autoUpdateWindow: { startHour: updateWindow.startHour, durationHours: index + 1 } });
    }
  }

  @Builder
  private errorText() {
    if (this.error) {
      Text(this.error).fontSize(readingFont(UI_FONT_SECONDARY, this.readingSize)).fontColor($r('app.color.danger')).width('100%')
        .padding({ left: SETTINGS_ROW_INSET, right: SETTINGS_ROW_INSET })
    }
  }

  @Builder
  private section(title: string, entries: () => DeviceEntry[]) {
    Text(title + ' ' + entries().length).fontSize(readingFont(UI_FONT_SECONDARY, this.readingSize)).fontWeight(FontWeight.Medium)
      .fontColor($r('app.color.text_secondary')).width('100%')
      .padding({ left: SETTINGS_ROW_INSET, right: SETTINGS_ROW_INSET, top: UI_SPACE_GROUP })
    GridRow({ columns: deviceGridColumns(this.paneExtent, this.fontScale, UI_SPACE_GROUP, UI_SPACE_PAGE), gutter: UI_SPACE_GROUP }) {
      ForEach(entries(), (entry: DeviceEntry) => {
        GridCol({ span: 1 }) {
          DeviceCard({ entry: entry, menuEnabled: !this.busy, onOpen: () => this.openDevice(entry),
            onRename: () => this.startRename(entry), onIcon: () => { this.iconEditing = entry; },
            onRemove: () => { void this.perform('remove', entry); } })
        }
      }, (entry: DeviceEntry): string => entry.row.deviceId)
    }.width('100%')
  }

  @Builder
  private deviceList() {
    this.errorText()
    if (this.online.length) { this.section(this.copy('v160_device_online'), () => this.online) }
    if (this.offline.length) { this.section(this.copy('v160_device_offline'), () => this.offline) }
    if (!this.online.length && !this.offline.length && !this.error) {
      Column() {
        if (this.busy) {
          LoadingProgress().width(UI_TOUCH_TARGET_MIN).height(UI_TOUCH_TARGET_MIN)
        } else {
          Text($r('app.string.acct_empty')).fontSize(readingFont(UI_FONT_SECONDARY, this.readingSize)).fontColor($r('app.color.text_secondary'))
        }
      }.width('100%').padding({ top: UI_SPACE_SECTION })
    }
  }

  @Builder
  private iconTile(iconId: string, glyphId: string, label: string) {
    GridCol({ span: 1 }) {
      Button() {
        Column({ space: UI_SPACE_TIGHT }) {
          DeviceGlyph({ iconId: glyphId, extent: UI_ICON_SIZE_STANDARD })
          Text(label).fontSize(UI_FONT_HINT).fontColor($r('app.color.text_secondary')).maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          SelectionMark({ chosen: this.iconEditing?.row.icon === iconId })
        }.width('100%').padding(UI_SPACE_INLINE).accessibilityLevel('no-hide-descendants')
      }
      .type(ButtonType.Normal).buttonStyle(ButtonStyleMode.TEXTUAL).width('100%').padding(0)
      .constraintSize({ minHeight: UI_TOUCH_TARGET_MIN })
      .borderRadius(UI_RADIUS_SMALL_CONTROL)
      .backgroundColor(Color.Transparent)
      .accessibilityText(label).accessibilitySelected(this.iconEditing?.row.icon === iconId)
      .onClick(() => this.chooseIcon(iconId))
    }
  }

  @Builder
  private iconChoices() {
    Column() {
      UiCard({ inset: UI_SPACE_INLINE }) {
        GridRow({ columns: Math.max(3, Math.min(8, Math.floor((this.paneExtent - 2 * UI_SPACE_SECTION) / (ICON_TILE_MIN_WIDTH * this.fontScale)))),
          gutter: UI_SPACE_TIGHT }) {
          this.iconTile(AUTOMATIC_ICON, this.iconEditing ? deviceIconId(this.iconEditing.row, '') : 'desktop', this.copy('v160_device_auto'))
          ForEach(DEVICE_PRESET_ICON_IDS, (iconId: string) => {
            this.iconTile(iconId, iconId, this.copy('v167_dev_icon_' + iconId.replace(/-/g, '_')))
          }, (iconId: string): string => iconId)
        }.width('100%')
      }
    }.width('100%').padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE, top: UI_SPACE_INLINE, bottom: UI_SPACE_PAGE })
  }

  @Builder
  private nameEditor() {
    UiSingleLineInput({ label: $r('app.string.acct_devices_list_renameDevice_placeholder'), value: this.draft, canSave: this.canRename(),
      onChange: (value: string): void => { this.draft = value.slice(0, DEVICE_NAME_LIMIT); },
      onCancel: (): void => { this.renaming = null; }, onSave: (): void => this.saveName() })
  }

  @Builder
  private refreshAction() {
    UiIconButton({ glyph: $r('sys.symbol.arrow_clockwise'), label: this.copy('acct_devices_management_liveStatus_refreshShort'),
      floating: true, glassUnderlay: FLOATING_GLASS_LEVEL, loading: this.busy, onAction: () => { void this.refresh(); } })
  }

  @Builder
  private deviceDetail() {
    this.errorText()
    if (this.target) {
      DeviceDetail({ entry: this.target, reachable: this.reachable, menuEnabled: !this.busy,
        systemLabel: deviceSystemLabel(this.target.face.system, this.target.row.osVersion), connectionLabel: this.connectionLabel(this.target),
        machineNote: this.machineNote, meters: this.meters, facts: this.facts, update: this.update,
        policy: this.policy, saving: this.saving, shell: SHELLS[this.shellIndex], shellLabel: this.shellLabel(this.shellIndex),
        startLabel: this.startLabel(this.policy?.autoUpdateWindow?.startHour ?? -1),
        durationLabel: this.durationLabel(this.policy?.autoUpdateWindow?.durationHours ?? DEFAULT_WINDOW_HOURS),
        onChoose: (choice: DeviceChoice): void => { this.choice = choice; },
        onRename: () => this.startRename(this.target!),
        onIcon: () => { this.iconEditing = this.target; },
        onRemove: () => { void this.perform('remove', this.target!); },
        onUpdate: () => { void this.perform('update', this.target!); },
        onCheckUpdate: () => { void this.probe(true); },
        onPolicy: (patch: UpdatePatch) => { void this.savePolicy(patch); } })
    }
  }

  @Builder
  private choiceList() {
    this.errorText()
    SettingsSection({ footer: this.saving ? $r('app.string.link162_savingPolicy') : undefined }) {
      ForEach(this.choiceOptions(), (option: string, index: number) => {
        SettingsRow({ label: option, checkedRow: this.choiceIndex() === index, rowEnabled: this.choice === 'shell' || !this.saving,
          onRowClick: (): void => this.pickOption(index) })
      }, (option: string): string => this.choice + option)
    }
  }

  build() {
    Stack() {
      SettingsScaffold({ heading: $r('app.string.acct_devices_management_title'), backHidden: this.backHidden,
        goBack: (): void => this.onClose(), trailing: (): void => this.refreshAction(), content: (): void => this.deviceList() })
        .visibility(this.target ? Visibility.Hidden : Visibility.Visible)
      if (this.target) {
        SettingsScaffold({ heading: $r('app.string.acct_devices_management_details'), goBack: (): void => { this.goBack(); },
          trailing: (): void => this.refreshAction(), content: (): void => this.deviceDetail() })
          .visibility(this.choice ? Visibility.Hidden : Visibility.Visible)
      }
      if (this.choice) {
        SettingsScaffold({ heading: this.choiceHeading(), goBack: (): void => { this.goBack(); },
          content: (): void => this.choiceList() })
      }
      if (this.iconEditing) {
        UiPaneSheet({ heading: $r('app.string.v167_dev_icon_change'), bodyUnderSystemBar: true,
          onRequestClose: (): void => { this.iconEditing = null; }, content: (): void => this.iconChoices() })
      }
      if (this.renaming) {
        Column() {
          UiPaneSheet({ heading: $r('app.string.v12_interaction_rename_label'), showHeaderClose: false,
            keyboardInset: this.keyboardOverlap,
            onRequestClose: (): void => { this.renaming = null; }, content: (): void => this.nameEditor() })
        }.width('100%').height('100%').padding({ bottom: this.keyboardOverlap })
      }
    }.width('100%').height('100%')
    .onAreaChange((_old: Area, area: Area) => {
      this.paneExtent = Number(area.width);
      this.paneBottom = Number(area.globalPosition.y ?? 0) + Number(area.height);
    })
  }
}
