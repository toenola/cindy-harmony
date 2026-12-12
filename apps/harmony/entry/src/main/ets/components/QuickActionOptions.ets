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
    this.destination = QUICK_DESTINATIONS.indexOf(this.settings.destination);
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
    } catch (_) { uiToast(this.getUIContext(), '卡片设置保存失败'); }
  }

  build() {
    Column({ space: 12 }) {
      if (!this.calling) {
        Row() {
          Text('快速打开').layoutWeight(1).fontColor($r('app.color.text_primary'))
          Select(QUICK_LABELS.map((name: string): SelectOption => ({ value: name })))
            .selected(this.destination).value(QUICK_LABELS[this.destination])
            .onSelect((index: number) => { this.destination = index; })
        }.width('100%')
        Row() {
          Text('电脑').layoutWeight(1).fontColor($r('app.color.text_primary'))
          Select([{ value: '自动' } as SelectOption].concat(this.devices.map((row: PresenceSnapshot): SelectOption =>
            ({ value: row.selfName || row.deviceName }))))
            .selected(this.devices.findIndex((row: PresenceSnapshot) => row.deviceId === this.device) + 1)
            .value(this.devices.find((row: PresenceSnapshot) => row.deviceId === this.device)?.deviceName ?? '自动')
            .onSelect((index: number) => { this.device = index ? this.devices[index - 1].deviceId : ''; })
        }.width('100%')
      }
      Row() {
        Text('语音伙伴').layoutWeight(1).fontColor($r('app.color.text_primary'))
        Select([{ value: '每次选择' } as SelectOption].concat(this.buddies.map((row: TeammateRosterEntry): SelectOption =>
          ({ value: row.name }))))
          .value(this.buddies.find((row: TeammateRosterEntry) => this.keyFor(row) === this.buddy)?.name ?? '每次选择')
          .selected(this.buddies.findIndex((row: TeammateRosterEntry) => this.keyFor(row) === this.buddy) + 1)
          .onSelect((index: number) => { this.buddy = index ? this.keyFor(this.buddies[index - 1]) : ''; })
      }.width('100%')
      if (this.calling && !this.buddies.length) {
        Text('暂无在线伙伴，请检查电脑连接').fontColor($r('app.color.text_secondary'))
      }
      Button(this.calling ? '开始通话' : '保存').height(50).width('100%')
        .backgroundColor($r('app.color.chat_cta')).fontColor($r('app.color.chat_cta_text'))
        .enabled(!this.calling || this.buddies.some((row: TeammateRosterEntry) => this.keyFor(row) === this.buddy))
        .onClick(() => { void this.submit(); })
    }.width('100%').padding(16)
  }
}
