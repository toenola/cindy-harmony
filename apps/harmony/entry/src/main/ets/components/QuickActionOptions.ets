import { AppServices } from '../core/AppServices';
import { QuickSettings, QUICK_DESTINATIONS, QUICK_LABELS } from '../core/shortcuts/QuickAction';
import { PresenceSnapshot } from '../core/device-link/DlProtocol';
import { TeammateRosterEntry } from '../core/tasks/TeammateRoster';
import { uiToast } from './common/UiOverlay';

@Component
export struct QuickActionOptions {
  @Prop devices: PresenceSnapshot[] = [];
  @Prop buddies: TeammateRosterEntry[] = [];
  @Prop settings: QuickSettings = new QuickSettings();
  @Prop storageKey: string = '';
  @Prop calling: boolean = false;
  onDone: (buddy?: TeammateRosterEntry) => void = () => {};
  @State private destination: number = 0;
  @State private device: string = '';
  @State private buddy: string = '';

  aboutToAppear(): void {
    const index = QUICK_DESTINATIONS.indexOf(this.settings.destination);
    if (index >= 0) this.destination = index;
    this.device = this.settings.device;
    this.buddy = this.settings.buddy;
  }

  private keyFor(row: TeammateRosterEntry): string { return JSON.stringify([row.deviceId, row.id]); }

  private async submit(): Promise<void> {
    if (this.calling) {
      const match = this.buddies.find((row: TeammateRosterEntry) => this.keyFor(row) === this.buddy);
      if (match) this.onDone(match);
      return;
    }
    const settings = new QuickSettings();
    settings.device = this.device;
    settings.buddy = this.buddy;
    settings.destination = QUICK_DESTINATIONS[this.destination];
    try {
      await AppServices.instance.privateClientStorage.set(this.storageKey, JSON.stringify(settings));
      this.onDone();
    } catch (_) { uiToast(this.getUIContext(), $r('app.string.sys_save_failed')); }
  }

  build() {
    Column({ space: 12 }) {
      if (!this.calling) {
        Row() {
          Text($r('app.string.sys_open')).layoutWeight(1).fontColor($r('app.color.text_primary'))
          Select(QUICK_LABELS.map((name: Resource): SelectOption => ({ value: name })))
            .selected(this.destination).value(QUICK_LABELS[this.destination])
            .onSelect((index: number) => { this.destination = index; })
        }.width('100%')
        Row() {
          Text($r('app.string.sys_computer')).layoutWeight(1).fontColor($r('app.color.text_primary'))
          Select([{ value: $r('app.string.sys_auto') } as SelectOption].concat(this.devices.map((row: PresenceSnapshot): SelectOption =>
            ({ value: row.selfName || row.deviceName }))))
            .selected(this.devices.findIndex((row: PresenceSnapshot) => row.deviceId === this.device) + 1)
            .value(this.devices.find((row: PresenceSnapshot) => row.deviceId === this.device)?.deviceName ?? $r('app.string.sys_auto'))
            .onSelect((index: number) => { this.device = index ? this.devices[index - 1].deviceId : ''; })
        }.width('100%')
      }
      Row() {
        Text($r('app.string.sys_buddy')).layoutWeight(1).fontColor($r('app.color.text_primary'))
        Select([{ value: $r('app.string.sys_choose') } as SelectOption].concat(this.buddies.map((row: TeammateRosterEntry): SelectOption =>
          ({ value: row.name }))))
          .value(this.buddies.find((row: TeammateRosterEntry) => this.keyFor(row) === this.buddy)?.name ?? $r('app.string.sys_choose'))
          .selected(this.buddies.findIndex((row: TeammateRosterEntry) => this.keyFor(row) === this.buddy) + 1)
          .onSelect((index: number) => { this.buddy = index ? this.keyFor(this.buddies[index - 1]) : ''; })
      }.width('100%')
      if (this.calling && !this.buddies.length) {
        Text($r('app.string.sys_none')).fontColor($r('app.color.text_secondary'))
      }
      Button(this.calling ? $r('app.string.sys_start') : $r('app.string.sys_save')).height(50).width('100%')
        .backgroundColor($r('app.color.chat_cta')).fontColor($r('app.color.chat_cta_text'))
        .enabled(!this.calling || this.buddies.some((row: TeammateRosterEntry) => this.keyFor(row) === this.buddy))
        .onClick(() => { void this.submit(); })
    }.width('100%').padding(16)
  }
}
