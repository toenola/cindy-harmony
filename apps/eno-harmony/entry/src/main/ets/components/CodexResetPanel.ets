import { safeErrorMessage } from '../core/tasks/TaskModels';
import { AppServices } from '../core/AppServices';
import { harmonyV12String } from '../core/HarmonyStrings';
import { CodexResetSnapshot, CodexResetStore, resetPatch } from '../core/usage/CodexResetStore';
import { uiConfirm, uiConfirmCopy, uiToast } from './common/UiOverlay';
import { UiActionButton } from './common/UiActions';
import { UiListRow } from './common/UiList';

@Component
export struct CodexResetPanel {
  @Prop @Watch('reload') deviceId: string = '';
  @Prop @Watch('reload') sessionId: string = '';
  @Prop @Watch('reload') providerId: string = 'openai';
  onLimits: (raw: Record<string, Object>) => void = () => {};
  @State private info: CodexResetSnapshot | null = null;
  @State private expanded: boolean = false;
  @State private custom: boolean = false;
  @State private days: string = '';
  @State private pending: boolean = false;
  @State private errorText: string = '';
  private store: CodexResetStore | null = null;
  private generation: number = 0;
  private off: () => void = () => {};
  private owner: string = '';
  private copy(key: string): string {
    return harmonyV12String(this.getUIContext().getHostContext(), 'v160_reset_' + key);
  }
  aboutToAppear(): void {
    this.off = AppServices.instance.auth.onChanged((): void => {
      if (this.owner !== AppServices.instance.moduleScope) this.clear();
    });
    this.reload();
  }
  aboutToDisappear(): void { this.off(); this.clear(); }
  private clear(): void {
    this.generation++; this.info = null; this.store = null; this.pending = false;
    this.errorText = ''; this.custom = false; this.expanded = false;
  }
  private reload(): void {
    this.clear();
    const app = AppServices.instance, epoch = this.generation, device = this.deviceId;
    this.owner = app.moduleScope;
    const current = (): boolean => epoch === this.generation && this.owner === app.moduleScope;
    this.store = new CodexResetStore(this.providerId,
      (channel: string, args: Object[]): Promise<Object | undefined> => app.invokeOwnedModule(device, channel, args, undefined, current),
      (raw: Record<string, Object>): void => {
        if (!current()) return;
        this.info = this.store?.snapshot ?? null;
        this.days = String(this.info?.settings['minimumDays'] ?? 0); this.onLimits(raw);
      });
    this.store.load().catch((): void => { if (current()) this.errorText = this.copy('load_failed'); });
  }
  private async submit(key: string, value: number | boolean): Promise<void> {
    if (this.pending || !this.store || !this.info) return;
    const store = this.store, info = this.info;
    this.pending = true; this.errorText = '';
    try {
      if (key === 'reset') {
        const ok = await uiConfirm(this.getUIContext(), uiConfirmCopy(this.copy('reset_title'),
          this.copy('confirm').replace('{account}', info.account || this.copy('account')), this.copy('consume'), this.copy('cancel')));
        if (!ok || store !== this.store) return;
        const result = await store.reset(info.key);
        if (store === this.store && result) uiToast(this.getUIContext(), this.copy(result));
      } else {
        await store.save(key ? resetPatch(info.settings, key, value) : null);
        if (store === this.store && !key) this.custom = false;
      }
    } catch (err) {
      if (store === this.store) this.errorText = safeErrorMessage(err) || this.copy('failed');
    } finally { if (store === this.store) this.pending = false; }
  }
  private checked(key: string): boolean { return this.info?.settings[key] === true; }
  private customDays(): boolean { return this.custom || Number(this.info?.settings['minimumDays']) > 3; }
  private unit(key: string, n: number): string {
    if (key === 'minimumDays') return n === 0 ? this.copy('unlimited') : this.copy('days').replace('{n}', String(n));
    return n === 30 ? this.copy('minutes') : this.copy('hours').replace('{n}', String(n / 60));
  }
  @Builder
  private condition(key: string) {
    Row() {
      Text(this.copy(key)).fontColor($r('app.color.text_primary')).layoutWeight(1)
      Toggle({ type: ToggleType.Switch, isOn: this.checked(key) })
        .enabled(!this.pending && !!this.info?.accountKey)
        .onChange((on: boolean): void => { if (on !== this.checked(key)) void this.submit(key, on); })
    }.width('100%')
  }
  @Builder
  private choices(key: string, values: number[]) {
    Select(values.map((n: number): SelectOption => {
      const item: SelectOption = { value: n === -1 ? this.copy('custom') : this.unit(key, n) }; return item;
    })).value(key === 'minimumDays' && this.customDays() ? this.copy('custom') : this.unit(key, Number(this.info?.settings[key])))
      .onSelect((i: number): void => {
        const current = Number(this.info?.settings[key]);
        if (values[i] === (key === 'minimumDays' && this.customDays() ? -1 : current)) return;
        if (key === 'minimumDays') this.custom = values[i] === -1;
        if (values[i] !== -1 && values[i] !== current) void this.submit(key, values[i]);
      })
  }
  build() {
    Column({ space: 8 }) {
      if (this.info) {
        if (!this.info.account && !this.info.counted && !this.info.auto && !this.info.expires) {
          Text(this.copy('empty')).fontColor($r('app.color.text_secondary'))
        }
        if (this.info.account) { UiListRow({ label: this.copy('account'), detail: this.info.account }) }
        if (this.info.counted) { UiListRow({ label: this.copy('count'), value: String(this.info.count) }) }
        if (this.info.expires > 0) { UiListRow({ label: this.copy('expires'), detail: new Date(this.info.expires * 1000).toLocaleString() }) }
        if (this.info.auto) {
          this.condition('enabled')
          UiListRow({ label: this.copy('rules'), showChevron: true, onRowClick: (): void => { this.expanded = !this.expanded; } })
          if (this.expanded) {
            Column({ space: 8 }) {
              this.condition('lowQuota')
              if (this.checked('lowQuota')) {
                Text(this.copy('minimum')).fontColor($r('app.color.text_secondary'))
                this.choices('minimumDays', [3, 2, 1, 0, -1])
                if (this.customDays()) {
                  Row() {
                    TextInput({ text: this.days }).type(InputType.Number).layoutWeight(1)
                      .onChange((value: string): void => { this.days = value; })
                    UiActionButton({ label: this.copy('apply'), actionEnabled: /^\d+$/.test(this.days) && Number(this.days) <= 365,
                      onAction: (): void => { void this.submit('minimumDays', Number(this.days)); } })
                  }
                }
              }
              this.condition('expiring')
              if (this.checked('expiring')) { this.choices('expiryMinutes', [30, 60, 360, 1440]) }
              if (this.info.customized) {
                UiActionButton({ label: this.copy('defaults'), onAction: (): void => { void this.submit('', false); } })
              }
            }.enabled(!this.pending && !!this.info.accountKey).width('100%')
          }
        }
        if (this.info.key) {
          UiActionButton({ label: this.copy('consume'), actionEnabled: !this.pending, onAction: (): void => { void this.submit('reset', true); } })
        }
      } else if (!this.errorText) {
        Text($r('app.string.v131_usage_loading')).fontColor($r('app.color.text_secondary'))
      }
      if (this.errorText) { Text(this.errorText).fontColor($r('app.color.danger')) }
    }.width('100%')
  }
}
