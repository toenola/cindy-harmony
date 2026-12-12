import { AppServices } from '../core/AppServices';
import { PresenceSnapshot } from '../core/device-link/DlProtocol';
import { CardAccount, UsageCardInstance } from '../core/usage-card/UsageCardStore';
import { uiToast } from './common/UiOverlay';

@Component
export struct UsageCardOptions {
  @Prop @Watch('load') formId: string = '';
  @Prop @Watch('load') device: string = '';
  @Prop @Watch('load') updated: number = 0;
  onDevice: (device: string) => void = () => {};
  @State private expanded: boolean = false;
  @State private accounts: CardAccount[] = [];
  @State private card: UsageCardInstance = new UsageCardInstance();
  @State private devices: PresenceSnapshot[] = [];

  private load(): void {
    if (!this.expanded) return;
    const app = AppServices.instance;
    const store = app.usageCards;
    const state = store?.refreshTargets();
    const item = state?.instances.find((row: UsageCardInstance): boolean => row.formId === this.formId);
    if (!store || !item || item.owner !== app.usageCardOwner) return;
    this.card = item;
    this.accounts = store.accountOptions(this.formId, item.owner);
    this.devices = app.tasks.deviceList.filter((row: PresenceSnapshot): boolean => row.remoteControlEnabled);
  }

  private mode(id: string): number {
    return this.card.hidden?.includes(id) ? 2 : this.card.pinned?.includes(id) ? 1 : 0;
  }

  private async choose(id: string, index: number): Promise<void> {
    const pinned = (this.card.pinned ?? []).filter((key: string): boolean => key !== id);
    const hidden = (this.card.hidden ?? []).filter((key: string): boolean => key !== id);
    if (index === 1) pinned.push(id);
    if (index === 2) hidden.push(id);
    try {
      await AppServices.instance.usageCards?.configureAccounts(this.formId, this.card.owner, pinned, hidden);
    } catch (_) { uiToast(this.getUIContext(), $r('app.string.sys_save_failed')); }
    this.load();
  }

  build() {
    Column({ space: 8 }) {
      Row() {
        Text($r('app.string.sys_options')).layoutWeight(1).fontColor($r('app.color.text_primary'))
        SymbolGlyph(this.expanded ? $r('sys.symbol.chevron_up') : $r('sys.symbol.chevron_down')).fontSize(16)
      }.width('100%').constraintSize({ minHeight: 44 }).onClick(() => { this.expanded = !this.expanded; this.load(); })
      if (this.expanded) {
        Row() {
          Text($r('app.string.sys_computer')).layoutWeight(1).fontColor($r('app.color.text_secondary'))
          Select([{ value: $r('app.string.sys_auto') } as SelectOption].concat(this.devices.map((row: PresenceSnapshot): SelectOption =>
            ({ value: row.selfName || row.deviceName } as SelectOption))))
            .selected(this.devices.findIndex((row: PresenceSnapshot): boolean => row.deviceId === this.device) + 1)
            .onSelect((index: number) => {
              const next = index ? this.devices[index - 1]?.deviceId : '';
              if (next !== undefined && next !== this.device) this.onDevice(next);
            })
        }.width('100%')
        ForEach(this.accounts, (row: CardAccount) => {
          Row() {
            Text(row.name).layoutWeight(1).fontColor($r('app.color.text_secondary'))
            Select([{ value: $r('app.string.sys_default') }, { value: $r('app.string.sys_pin') }, { value: $r('app.string.sys_hide') }]).selected(this.mode(row.id))
              .onSelect((index: number) => {
                if (index !== this.mode(row.id)) void this.choose(row.id, index);
              })
          }.width('100%')
        }, (row: CardAccount) => JSON.stringify([row.id, row.name, this.mode(row.id)]))
      }
    }.width('100%')
  }
}
