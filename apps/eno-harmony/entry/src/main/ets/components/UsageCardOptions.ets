import { AppServices } from '../core/AppServices';
import { CardAccount } from '../core/usage/UsageAccounts';
import { UsageCardInstance } from '../core/usage-card/UsageCardStore';
import { uiToast } from './common/UiOverlay';
import { SettingsRow, SettingsSection } from './settings/SettingsList';

@Component
export struct UsageCardOptions {
  @Prop @Watch('load') formId: string = '';
  @Prop @Watch('load') updated: number = 0;
  @State private expanded: boolean = false;
  @State private accounts: CardAccount[] = [];
  @State private card: UsageCardInstance = new UsageCardInstance();

  private load(): void {
    if (!this.expanded) return;
    const app = AppServices.instance;
    const store = app.usageCards;
    const state = store?.refreshTargets();
    const item = state?.instances.find((row: UsageCardInstance): boolean => row.formId === this.formId);
    if (!store || !item || item.owner !== app.usageCardOwner) return;
    this.card = item;
    this.accounts = store.accountOptions(this.formId, item.owner);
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

  @Builder
  private modePicker(row: CardAccount) {
    Select([{ value: $r('app.string.sys_default') }, { value: $r('app.string.sys_pin') }, { value: $r('app.string.sys_hide') }])
      .selected(this.mode(row.id))
      .onSelect((index: number) => {
        if (index !== this.mode(row.id)) void this.choose(row.id, index);
      })
  }

  build() {
    SettingsSection() {
      SettingsRow({ label: $r('app.string.sys_options'), chevron: true,
        chevronGlyph: this.expanded ? $r('sys.symbol.chevron_up') : $r('sys.symbol.chevron_down'),
        onRowClick: (): void => { this.expanded = !this.expanded; this.load(); } })
      if (this.expanded) {
        SettingsRow({ label: $r('app.string.sys_computer'), value: $r('app.string.v143_ui_usage_all_computers') })
        ForEach(this.accounts, (row: CardAccount) => {
          SettingsRow({ label: row.name, accessory: (): void => this.modePicker(row) })
        }, (row: CardAccount) => JSON.stringify([row.id, row.name, this.mode(row.id)]))
      }
    }
  }
}
