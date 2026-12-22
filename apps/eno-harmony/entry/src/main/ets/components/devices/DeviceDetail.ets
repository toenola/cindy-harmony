import { pasteboard } from '@kit.BasicServicesKit';
import { LengthMetrics, router } from '@kit.ArkUI';
import { harmonyV12String } from '../../core/HarmonyStrings';
import { computer, updatable, Update, UpdatePatch, UpdatePolicy } from '../../core/management/portable';
import { UI_FONT_ACTION, UI_FONT_BODY, UI_FONT_HINT, UI_FONT_SECONDARY, UI_FONT_TITLE_S, UI_ICON_SIZE_STANDARD,
  UI_RADIUS_CONTENT, UI_RADIUS_PILL, UI_SPACE_GROUP, UI_SPACE_INLINE, UI_SPACE_PAGE, UI_SPACE_TIGHT,
  UI_TOUCH_TARGET_MIN } from '../UiKit';
import { SessionImportControl } from '../SessionImportPanel';
import { UiActionButton, UiActionKind } from '../common/UiActions';
import { UiFactRow } from '../common/UiFactRow';
import { UiCard, UiListGroup, UiListRow } from '../common/UiList';
import { uiToast } from '../common/UiOverlay';
import { DeviceEntry, DeviceMenuButton } from './DeviceCard';
import { DeviceGlyph } from './DeviceGlyph';

const SHELLS: string[] = ['auto', 'zsh', 'bash', 'fish', 'sh', 'pwsh', 'powershell', 'cmd', 'gitbash', 'wsl'];
const HOURS: number[] = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23];
const UPDATE_LABELS: Record<string, string> = { 'checking': 'v160_device_checking', 'up-to-date': 'v160_device_latest',
  'unsupported': 'v160_device_unsupported', 'unavailable': 'v160_device_unavailable', 'available': 'v160_device_available',
  'downloading': 'v160_device_downloading', 'relaunching': 'v160_device_restarting' };
const DEVICE_TILE_EXTENT = 52;

export class DeviceMeterFace {
  label: string = '';
  value: string = '';
  used: number = -1;
}

@Component
export struct DeviceDetail {
  @ObjectLink entry: DeviceEntry;
  @Prop reachable: boolean = false;
  @Prop menuEnabled: boolean = true;
  @Prop systemLabel: string = '';
  @Prop connectionLabel: string = '';
  @Prop machineNote: string = '';
  @Prop meters: DeviceMeterFace[] = [];
  @Prop facts: string = '';
  @Prop update: Update = { kind: '' };
  @Prop policy: UpdatePolicy | undefined = undefined;
  @Prop saving: boolean = false;
  onRename: () => void = () => {};
  onIcon: () => void = () => {};
  onRemove: () => void = () => {};
  onUpdate: () => void = () => {};
  onCheckUpdate: () => void = () => {};
  onPolicy: (patch: UpdatePatch) => void = () => {};
  @State private shellIndex: number = 0;

  private copy(name: string, ...args: string[]): string {
    return harmonyV12String(this.getUIContext().getHostContext(), name, ...args);
  }

  private specs(): string {
    return [this.entry.row.modelLabel, this.entry.row.cpuLabel, this.entry.row.memoryGb ? this.entry.row.memoryGb + ' GB' : '']
      .filter((part: string): boolean => !!part).join(' · ');
  }

  private updateText(): string {
    const label = UPDATE_LABELS[this.update.phase || this.update.kind];
    return [this.update.ready ? this.copy('v160_device_downloaded') : label ? this.copy(label) : '', this.update.targetVersion ?? '']
      .filter((part: string): boolean => !!part).join(' ');
  }

  private updateNotes(): string[] {
    const reason = this.update.reason ?? '';
    const notes: string[] = [];
    if (reason === 'restart_unverified' || reason === 'running_previous_version') notes.push(this.copy('link162_restartUnverified'));
    if (['manual_download', 'relaunch_not_started', 'relaunch_cancelled'].includes(reason)) notes.push(this.copy('link162_installUnverified'));
    if (this.update.legacyChannel || reason === 'legacy_channel_unverified') notes.push(this.copy('link162_legacyChannel'));
    return notes;
  }

  private durationLabel(hours: number): string {
    return this.copy(hours === 1 ? 'link162_windowHours_one' : 'link162_windowHours_other', String(hours));
  }

  private hourLabel(hour: number): string {
    return String(hour).padStart(2, '0') + ':00';
  }

  private async copyDeviceId(): Promise<void> {
    await pasteboard.getSystemPasteboard()
      .setData(pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, this.entry.row.deviceId));
    uiToast(this.getUIContext(), $r('app.string.task_detail_copied'));
  }

  @Builder
  private divider() {
    Divider().color($r('app.color.border')).margin({ left: UI_SPACE_PAGE })
  }

  @Builder
  private heading(title: ResourceStr) {
    Text(title).fontSize(UI_FONT_SECONDARY).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_secondary'))
      .width('100%').padding({ left: UI_SPACE_TIGHT })
  }

  @Builder
  private identity() {
    Row({ space: UI_SPACE_GROUP }) {
      Button() {
        Stack({ alignContent: Alignment.BottomEnd }) {
          Stack() { DeviceGlyph({ iconId: this.entry.face.iconId, extent: UI_ICON_SIZE_STANDARD }) }
            .width('100%').height('100%')
          SymbolGlyph($r('sys.symbol.square_and_pencil')).fontSize(UI_FONT_HINT).fontColor([$r('app.color.text_secondary')])
            .padding(3).backgroundColor($r('app.color.bg_card')).borderRadius(UI_RADIUS_PILL)
            .border({ width: 1, color: $r('app.color.border') })
        }.width('100%').height('100%').accessibilityLevel('no-hide-descendants')
      }
      .type(ButtonType.Normal).buttonStyle(ButtonStyleMode.TEXTUAL).padding(0)
      .width(DEVICE_TILE_EXTENT).height(DEVICE_TILE_EXTENT)
      .backgroundColor($r('app.color.bg_chip')).borderRadius(UI_RADIUS_CONTENT)
      .accessibilityText($r('app.string.v167_dev_icon_change'))
      .onClick(() => this.onIcon())
      Column({ space: UI_SPACE_TIGHT }) {
        Text(this.entry.face.name).fontSize(UI_FONT_TITLE_S).fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary')).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
        Text([this.entry.row.appVersion ? 'Cindy ' + this.entry.row.appVersion : '', this.entry.face.isSelf ? this.copy('v167_dev_self') : '']
          .filter((part: string): boolean => !!part).join(' · '))
          .fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
      }.layoutWeight(1).alignItems(HorizontalAlign.Start)
      DeviceMenuButton({ removable: !this.entry.face.isSelf, menuEnabled: this.menuEnabled, onRename: () => this.onRename(), onIcon: () => this.onIcon(),
        onRemove: () => this.onRemove() })
    }.width('100%')
  }

  @Builder
  private information() {
    UiListGroup({ heading: '', headingHidden: true, outlined: true }) {
      Column() {
        UiFactRow({ label: $r('app.string.v12_search_status'), value: this.entry.face.state })
        if (this.connectionLabel) {
          this.divider()
          UiFactRow({ label: $r('app.string.v167_dev_connection'), value: this.connectionLabel })
        }
        if (this.entry.face.link.latency) {
          this.divider()
          UiFactRow({ label: $r('app.string.v167_dev_latency'), value: this.entry.face.link.latency })
        }
        this.divider()
        UiFactRow({ label: $r('app.string.v167_dev_system'), value: this.systemLabel })
        if (this.specs()) {
          this.divider()
          UiFactRow({ label: $r('app.string.v167_dev_specs'), value: this.specs() })
        }
      }.width('100%').padding({ top: UI_SPACE_TIGHT, bottom: UI_SPACE_TIGHT })
    }
    if (computer(this.entry.row) && !this.entry.row.remoteControlEnabled) {
      Row({ space: UI_SPACE_INLINE }) {
        SymbolGlyph($r('sys.symbol.lock')).fontSize(UI_FONT_BODY).fontColor([$r('app.color.warn')])
        Text(this.copy('acct_no_control') + ' · ' + this.copy('v167_dev_remote_off')).fontSize(UI_FONT_SECONDARY)
          .fontColor($r('app.color.text_secondary')).layoutWeight(1)
      }.width('100%').padding({ left: UI_SPACE_TIGHT, right: UI_SPACE_TIGHT }).alignItems(VerticalAlign.Top).accessibilityGroup(true)
    }
  }

  @Builder
  private liveStatus() {
    this.heading($r('app.string.v167_dev_live'))
    UiCard({ outlined: true }) {
      Column({ space: UI_SPACE_GROUP }) {
        if (this.machineNote) {
          Text(this.machineNote).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
        }
        ForEach(this.meters, (meter: DeviceMeterFace) => {
          Column({ space: UI_SPACE_TIGHT }) {
            Row({ space: UI_SPACE_INLINE }) {
              Text(meter.label).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_primary')).layoutWeight(1)
              Text(meter.value).fontSize(UI_FONT_HINT).fontColor($r('app.color.text_secondary'))
            }.width('100%')
            Progress({ value: Math.max(0, meter.used), total: 100, type: ProgressType.Linear })
              .width('100%').style({ strokeWidth: UI_SPACE_TIGHT })
              .color(meter.used >= 90 ? $r('app.color.warn') : $r('app.color.accent'))
              .accessibilityLevel('no')
          }.width('100%').accessibilityGroup(true).accessibilityText(meter.label + ' · ' + meter.value)
        }, (meter: DeviceMeterFace): string => JSON.stringify(meter))
        if (this.facts) {
          Text(this.facts).fontSize(UI_FONT_HINT).fontColor($r('app.color.text_secondary'))
        }
      }.width('100%').alignItems(HorizontalAlign.Start)
    }
  }

  @Builder
  private updateCard() {
    this.heading($r('app.string.v167_dev_update_section'))
    UiListGroup({ heading: '', headingHidden: true, outlined: true }) {
      if (updatable(this.entry.row)) {
        Column({ space: UI_SPACE_INLINE }) {
          Text(this.updateText()).fontSize(UI_FONT_ACTION).fontColor($r('app.color.text_primary'))
          ForEach(this.updateNotes(), (note: string) => {
            Text(note).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
          }, (note: string): string => note)
          Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(UI_SPACE_INLINE), cross: LengthMetrics.vp(UI_SPACE_INLINE) } }) {
            if (this.update.kind === 'available') {
              UiActionButton({ label: $r('app.string.acct_update'), kind: UiActionKind.Primary, onAction: () => this.onUpdate() })
            }
            UiActionButton({ label: $r('app.string.acct_deviceLink_piKernel_check'), actionEnabled: this.update.kind !== 'updating',
              onAction: () => this.onCheckUpdate() })
          }.width('100%')
        }.width('100%').padding(UI_SPACE_PAGE).alignItems(HorizontalAlign.Start)
      }
      if (this.policy) {
        if (updatable(this.entry.row)) { this.divider() }
        this.policyOptions()
      }
    }
  }

  @Builder
  private policyOptions() {
    UiListRow({ label: $r('app.string.link162_idleInstall'), switchValue: this.policy!.autoRelaunchOnIdle,
      rowEnabled: !this.saving, onRowClick: () => this.onPolicy({ autoRelaunchOnIdle: !this.policy!.autoRelaunchOnIdle }) })
    if (this.policy!.autoRelaunchOnIdle && this.policy!.timeZone) {
      Row({ space: UI_SPACE_INLINE }) {
        Text($r('app.string.link162_windowStart')).fontSize(UI_FONT_BODY).fontColor($r('app.color.text_primary')).layoutWeight(1)
        Select([-1].concat(HOURS).map((hour: number): SelectOption => ({
          value: hour < 0 ? $r('app.string.link162_anyTime') : this.hourLabel(hour) })))
          .selected((this.policy!.autoUpdateWindow?.startHour ?? -1) + 1)
          .value(this.policy!.autoUpdateWindow ? this.hourLabel(this.policy!.autoUpdateWindow!.startHour) : $r('app.string.link162_anyTime'))
          .enabled(!this.saving).onSelect((index: number) => this.onPolicy({ autoUpdateWindow: index === 0 ? null :
            { startHour: index - 1, durationHours: this.policy!.autoUpdateWindow?.durationHours ?? 2 } }))
      }.width('100%').constraintSize({ minHeight: UI_TOUCH_TARGET_MIN }).padding({ left: UI_SPACE_PAGE, right: UI_SPACE_INLINE })
      if (this.policy!.autoUpdateWindow) {
        Row({ space: UI_SPACE_INLINE }) {
          Text($r('app.string.link162_windowDuration')).fontSize(UI_FONT_BODY).fontColor($r('app.color.text_primary')).layoutWeight(1)
          Select(HOURS.map((index: number): SelectOption => ({ value: this.durationLabel(index + 1) })))
            .selected(this.policy!.autoUpdateWindow!.durationHours - 1)
            .value(this.durationLabel(this.policy!.autoUpdateWindow!.durationHours)).enabled(!this.saving)
            .onSelect((index: number) => this.onPolicy({ autoUpdateWindow: { startHour: this.policy!.autoUpdateWindow!.startHour,
              durationHours: index + 1 } }))
        }.width('100%').constraintSize({ minHeight: UI_TOUCH_TARGET_MIN }).padding({ left: UI_SPACE_PAGE, right: UI_SPACE_INLINE })
      }
      Text($r('app.string.link162_desktopTimeZone', this.policy!.timeZone)).fontSize(UI_FONT_HINT)
        .fontColor($r('app.color.text_secondary')).padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE, bottom: UI_SPACE_GROUP })
    }
    if (this.saving) {
      Text($r('app.string.link162_savingPolicy')).fontSize(UI_FONT_HINT).fontColor($r('app.color.text_secondary'))
        .padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE, bottom: UI_SPACE_GROUP })
    }
  }

  @Builder
  private actions() {
    this.heading($r('app.string.v167_dev_actions'))
    UiListGroup({ heading: '', headingHidden: true, outlined: true }) {
      UiListRow({ label: $r('app.string.acct_remoteTerminal_title'), showChevron: true, onRowClick: () => {
        void router.pushUrl({ url: 'pages/TerminalPage', params: { deviceId: this.entry.row.deviceId, shell: SHELLS[this.shellIndex] } });
      } })
      this.divider()
      Row({ space: UI_SPACE_INLINE }) {
        Text($r('app.string.v160_device_shell')).fontSize(UI_FONT_BODY).fontColor($r('app.color.text_primary')).layoutWeight(1)
        Select(SHELLS.map((shell: string): SelectOption => ({ value: shell === 'auto' ? $r('app.string.v160_device_auto') : shell })))
          .selected(this.shellIndex).value(this.shellIndex ? SHELLS[this.shellIndex] : $r('app.string.v160_device_auto'))
          .onSelect((index: number) => { if (index !== this.shellIndex) this.shellIndex = index; })
      }.width('100%').constraintSize({ minHeight: UI_TOUCH_TARGET_MIN }).padding({ left: UI_SPACE_PAGE, right: UI_SPACE_INLINE })
      this.divider()
      UiListRow({ label: $r('app.string.acct_remoteDesktop_title'), showChevron: true, onRowClick: () => {
        void router.pushUrl({ url: 'pages/DesktopPage', params: { deviceId: this.entry.row.deviceId } });
      } })
      this.divider()
      SessionImportControl({ deviceId: this.entry.row.deviceId, online: this.entry.face.online })
      this.divider()
      UiListRow({ label: $r('app.string.acct_mcpApps_sessionPluginDetails'), showChevron: true, onRowClick: () => {
        void router.pushUrl({ url: 'pages/PluginPage', params: { deviceId: this.entry.row.deviceId } });
      } })
    }
  }

  build() {
    Column({ space: UI_SPACE_GROUP }) {
      this.identity()
      this.information()
      if (this.reachable) {
        this.liveStatus()
        if (updatable(this.entry.row) || this.policy) { this.updateCard() }
        this.actions()
      }
      Button() {
        Text(this.copy('acct_devices_management_fields_deviceId') + '  ' + this.entry.row.deviceId).fontSize(UI_FONT_HINT)
          .fontColor($r('app.color.text_tertiary')).textAlign(TextAlign.Center).accessibilityLevel('no')
      }
      .type(ButtonType.Normal).buttonStyle(ButtonStyleMode.TEXTUAL).backgroundColor(Color.Transparent)
      .width('100%').constraintSize({ minHeight: UI_TOUCH_TARGET_MIN }).padding(UI_SPACE_INLINE)
      .accessibilityText(this.copy('acct_devices_management_fields_deviceId') + ' ' + this.entry.row.deviceId)
      .accessibilityDescription($r('app.string.g1_copy_message'))
      .onClick(() => { void this.copyDeviceId(); })
    }.width('100%').alignItems(HorizontalAlign.Start)
  }
}
