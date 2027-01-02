import { pasteboard } from '@kit.BasicServicesKit';
import { LengthMetrics, router } from '@kit.ArkUI';
import { harmonyV12String } from '../../core/HarmonyStrings';
import { computer, updatable, Update, UpdatePatch, UpdatePolicy } from '../../core/management/portable';
import { DEFAULT_READING_SIZE, READING_SIZE_KEY, readingFont } from '../../core/settings/ReadingAppearance';
import { UI_FONT_ACTION, UI_FONT_HINT, UI_FONT_SECONDARY, UI_FONT_TITLE_S, UI_ICON_SIZE_COMPACT, UI_ICON_SIZE_STANDARD,
  UI_RADIUS_CONTENT, UI_RADIUS_PILL, UI_SPACE_GROUP, UI_SPACE_INLINE, UI_SPACE_TIGHT, UI_TOUCH_TARGET_MIN } from '../UiKit';
import { SessionImportControl } from '../SessionImportPanel';
import { UiActionButton, UiActionKind } from '../common/UiActions';
import { UiFactRow } from '../common/UiFactRow';
import { uiToast } from '../common/UiOverlay';
import { SettingsCustomRow, SettingsRow, SettingsSection } from '../settings/SettingsList';
import { DeviceEntry, DeviceMenuButton } from './DeviceCard';
import { DeviceGlyph } from './DeviceGlyph';

export type DeviceChoice = '' | 'shell' | 'start' | 'duration';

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
  @StorageProp(READING_SIZE_KEY) private readingSize: number = DEFAULT_READING_SIZE;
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
  @Prop shell: string = '';
  @Prop shellLabel: string = '';
  @Prop startLabel: string = '';
  @Prop durationLabel: string = '';
  onRename: () => void = () => {};
  onIcon: () => void = () => {};
  onRemove: () => void = () => {};
  onUpdate: () => void = () => {};
  onCheckUpdate: () => void = () => {};
  onPolicy: (patch: UpdatePatch) => void = () => {};
  onChoose: (choice: DeviceChoice) => void = () => {};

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

  private policyNote(): string | undefined {
    const notes: string[] = [];
    if (this.policy?.autoRelaunchOnIdle && this.policy.timeZone) notes.push(this.copy('link162_desktopTimeZone', this.policy.timeZone));
    if (this.saving) notes.push(this.copy('link162_savingPolicy'));
    return notes.length ? notes.join('\n') : undefined;
  }

  private async copyDeviceId(): Promise<void> {
    await pasteboard.getSystemPasteboard()
      .setData(pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, this.entry.row.deviceId));
    uiToast(this.getUIContext(), $r('app.string.task_detail_copied'));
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
            .borderWidth(1).borderColor($r('app.color.border'))
        }.width('100%').height('100%').accessibilityLevel('no-hide-descendants')
      }
      .type(ButtonType.Normal).buttonStyle(ButtonStyleMode.TEXTUAL).padding(0)
      .width(DEVICE_TILE_EXTENT).height(DEVICE_TILE_EXTENT)
      .backgroundColor($r('app.color.bg_chip')).borderRadius(UI_RADIUS_CONTENT)
      .accessibilityText($r('app.string.v167_dev_icon_change'))
      .onClick(() => this.onIcon())
      Column({ space: UI_SPACE_TIGHT }) {
        Text(this.entry.face.name).fontSize(readingFont(UI_FONT_TITLE_S, this.readingSize)).fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary')).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
        Text([this.entry.row.appVersion ? 'Cindy ' + this.entry.row.appVersion : '', this.entry.face.isSelf ? this.copy('v167_dev_self') : '']
          .filter((part: string): boolean => !!part).join(' · '))
          .fontSize(readingFont(UI_FONT_SECONDARY, this.readingSize)).fontColor($r('app.color.text_secondary'))
      }.layoutWeight(1).alignItems(HorizontalAlign.Start)
      DeviceMenuButton({ removable: !this.entry.face.isSelf, menuEnabled: this.menuEnabled, onRename: () => this.onRename(), onIcon: () => this.onIcon(),
        onRemove: () => this.onRemove() })
    }.width('100%')
  }

  @Builder
  private fact(label: Resource, value: () => string) {
    SettingsCustomRow() {
      UiFactRow({ label: label, value: value() })
    }
  }

  @Builder
  private information() {
    SettingsSection() {
      this.fact($r('app.string.v12_search_status'), (): string => this.entry.face.state)
      if (this.connectionLabel) {
        this.fact($r('app.string.v167_dev_connection'), (): string => this.connectionLabel)
      }
      if (this.entry.face.link.latency) {
        this.fact($r('app.string.v167_dev_latency'), (): string => this.entry.face.link.latency)
      }
      this.fact($r('app.string.v167_dev_system'), (): string => this.systemLabel)
      if (this.specs()) {
        this.fact($r('app.string.v167_dev_specs'), (): string => this.specs())
      }
      if (computer(this.entry.row) && !this.entry.row.remoteControlEnabled) {
        SettingsCustomRow() {
          Row({ space: UI_SPACE_INLINE }) {
            SymbolGlyph($r('sys.symbol.lock')).fontSize(UI_ICON_SIZE_COMPACT).fontColor([$r('app.color.warn')])
            Text(this.copy('acct_no_control') + ' · ' + this.copy('v167_dev_remote_off'))
              .fontSize(readingFont(UI_FONT_SECONDARY, this.readingSize)).fontColor($r('app.color.text_secondary')).layoutWeight(1)
          }.width('100%').alignItems(VerticalAlign.Top).accessibilityGroup(true)
        }
      }
    }
  }

  @Builder
  private liveStatus() {
    SettingsSection({ heading: $r('app.string.v167_dev_live') }) {
      SettingsCustomRow() {
        Column({ space: UI_SPACE_GROUP }) {
          if (this.machineNote) {
            Text(this.machineNote).fontSize(readingFont(UI_FONT_SECONDARY, this.readingSize)).fontColor($r('app.color.text_secondary'))
          }
          ForEach(this.meters, (meter: DeviceMeterFace) => {
            Column({ space: UI_SPACE_TIGHT }) {
              Row({ space: UI_SPACE_INLINE }) {
                Text(meter.label).fontSize(readingFont(UI_FONT_SECONDARY, this.readingSize))
                  .fontColor($r('app.color.text_primary')).layoutWeight(1)
                Text(meter.value).fontSize(readingFont(UI_FONT_HINT, this.readingSize)).fontColor($r('app.color.text_secondary'))
              }.width('100%')
              Progress({ value: Math.max(0, meter.used), total: 100, type: ProgressType.Linear })
                .width('100%').style({ strokeWidth: UI_SPACE_TIGHT })
                .color(meter.used >= 90 ? $r('app.color.warn') : $r('app.color.accent'))
                .accessibilityLevel('no')
            }.width('100%').accessibilityGroup(true).accessibilityText(meter.label + ' · ' + meter.value)
          }, (meter: DeviceMeterFace): string => JSON.stringify(meter))
          if (this.facts) {
            Text(this.facts).fontSize(readingFont(UI_FONT_HINT, this.readingSize)).fontColor($r('app.color.text_secondary'))
          }
        }.width('100%').alignItems(HorizontalAlign.Start)
      }
    }
  }

  @Builder
  private updateSection() {
    SettingsSection({ heading: $r('app.string.v167_dev_update_section'), footer: this.policyNote() }) {
      if (updatable(this.entry.row)) {
        SettingsCustomRow() {
          Column({ space: UI_SPACE_INLINE }) {
            Text(this.updateText()).fontSize(readingFont(UI_FONT_ACTION, this.readingSize)).fontColor($r('app.color.text_primary'))
            ForEach(this.updateNotes(), (note: string) => {
              Text(note).fontSize(readingFont(UI_FONT_SECONDARY, this.readingSize)).fontColor($r('app.color.text_secondary'))
            }, (note: string): string => note)
            Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(UI_SPACE_INLINE), cross: LengthMetrics.vp(UI_SPACE_INLINE) } }) {
              if (this.update.kind === 'available') {
                UiActionButton({ label: $r('app.string.acct_update'), kind: UiActionKind.Primary, onAction: () => this.onUpdate() })
              }
              UiActionButton({ label: $r('app.string.acct_deviceLink_piKernel_check'), actionEnabled: this.update.kind !== 'updating',
                onAction: () => this.onCheckUpdate() })
            }.width('100%')
          }.width('100%').alignItems(HorizontalAlign.Start)
        }
      }
      if (this.policy) {
        SettingsRow({ label: $r('app.string.link162_idleInstall'), switchValue: this.policy.autoRelaunchOnIdle, rowEnabled: !this.saving,
          onSwitch: (enabled: boolean): void => this.onPolicy({ autoRelaunchOnIdle: enabled }) })
        if (this.policy.autoRelaunchOnIdle && this.policy.timeZone) {
          SettingsRow({ label: $r('app.string.link162_windowStart'), value: this.startLabel, chevron: true, rowEnabled: !this.saving,
            onRowClick: (): void => this.onChoose('start') })
          if (this.policy.autoUpdateWindow) {
            SettingsRow({ label: $r('app.string.link162_windowDuration'), value: this.durationLabel, chevron: true,
              rowEnabled: !this.saving, onRowClick: (): void => this.onChoose('duration') })
          }
        }
      }
    }
  }

  @Builder
  private actions() {
    SettingsSection({ heading: $r('app.string.v167_dev_actions') }) {
      SettingsRow({ label: $r('app.string.acct_remoteTerminal_title'), chevron: true, onRowClick: (): void => {
        void router.pushUrl({ url: 'pages/TerminalPage', params: { deviceId: this.entry.row.deviceId, shell: this.shell } });
      } })
      SettingsRow({ label: $r('app.string.v160_device_shell'), value: this.shellLabel, chevron: true,
        onRowClick: (): void => this.onChoose('shell') })
      SettingsRow({ label: $r('app.string.acct_remoteDesktop_title'), chevron: true, onRowClick: (): void => {
        void router.pushUrl({ url: 'pages/DesktopPage', params: { deviceId: this.entry.row.deviceId } });
      } })
      SessionImportControl({ deviceId: this.entry.row.deviceId, online: this.entry.face.online })
      SettingsRow({ label: $r('app.string.acct_mcpApps_sessionPluginDetails'), chevron: true, onRowClick: (): void => {
        void router.pushUrl({ url: 'pages/PluginPage', params: { deviceId: this.entry.row.deviceId } });
      } })
    }
  }

  build() {
    Column({ space: UI_SPACE_GROUP }) {
      SettingsSection() {
        SettingsCustomRow() {
          this.identity()
        }
      }
      this.information()
      if (this.reachable) {
        this.liveStatus()
        if (updatable(this.entry.row) || this.policy) { this.updateSection() }
        this.actions()
      }
      Button() {
        Text(this.copy('acct_devices_management_fields_deviceId') + '  ' + this.entry.row.deviceId)
          .fontSize(readingFont(UI_FONT_HINT, this.readingSize))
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
