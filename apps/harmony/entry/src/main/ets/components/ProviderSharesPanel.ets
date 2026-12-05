import { pasteboard } from '@kit.BasicServicesKit';
import { AppServices } from '../core/AppServices';
import { PresenceSnapshot } from '../core/device-link/DlProtocol';
import { harmonyV12String } from '../core/HarmonyStrings';
import { ProviderShareStore, ShareComputer, ShareQuotaReading } from '../core/provider-share/ProviderShareStore';
import { OwnedProviderShare, ShareProvider, ShareRequest, ShareMember, ShareGroupMember, ShareQuotaAccount, ShareQuotaWindow } from '../core/provider-share/ProviderShareModels';
import { UiListRow } from './common/UiList';
import { UiIconButton, UiActionButton } from './common/UiActions';
import { UiEmptyState } from './common/UiStatus';
import { uiFontSize, uiLineHeight, UI_SPACE_PAGE, UI_FONT_TITLE_S } from './UiKit';

@Component
export struct ProviderSharesPanel {
  onClose: () => void = () => {};
  registerBack: (handler: (() => boolean) | undefined) => void = () => {};
  @State private revision: number = 0;
  @State private copyNotice: string = '';
  private alive: boolean = false;
  private off: Array<() => void> = [];
  private store: ProviderShareStore = new ProviderShareStore(
    (device: string, channel: string, args: Object[], current?: () => boolean): Promise<Object | undefined> =>
      AppServices.instance.invokeOwnedModule(device, channel, args, undefined, current),
    (): void => { if (this.alive) this.revision++; });
  private copy(key: string): string { return harmonyV12String(this.getUIContext().getHostContext(), 'v142_share_' + key); }
  private view(): ProviderShareStore { this.revision; return this.store; }
  private title(): string {
    return this.view().providerId ? this.view().share?.label || this.view().provider()?.name || this.view().label
      : this.view().device ? this.copy('pick') : this.copy('title');
  }
  aboutToAppear(): void {
    this.alive = true;
    this.registerBack((): boolean => { if (!this.store.device) return false; this.store.back(); this.copyNotice = ''; return true; });
    const services = AppServices.instance;
    this.off.push(services.tasks.onChanged((): void => this.configure()));
    this.off.push(services.auth.onChanged((): void => this.configure()));
    this.off.push(services.onStatus((): void => this.configure()));
    this.off.push(services.onModulePush((device: string, channel: string, _payload: Object | undefined): void => {
      if (channel === 'app-foreground') this.configure();
      if (device === this.store.device && ['maker:provider:changed', 'maker:model-catalog:changed'].includes(channel)) void this.store.loadCatalog();
    }));
    this.configure();
  }
  aboutToDisappear(): void {
    this.alive = false; this.off.forEach((off: () => void): void => off()); this.off = [];
    this.registerBack(undefined); this.store.dispose();
  }
  private configure(): void {
    if (!this.alive) return;
    const services = AppServices.instance;
    const devices = services.tasks.deviceList.map((row: PresenceSnapshot): PresenceSnapshot => {
      const device = new PresenceSnapshot(); device.deviceId = row.deviceId; device.deviceName = row.deviceName;
      device.selfName = row.selfName; device.platform = row.platform; device.remoteControlEnabled = row.remoteControlEnabled;
      device.online = row.online && services.client.getStatus() === 'online'; return device;
    });
    this.store.configure(services.moduleScope, services.appInForeground, devices);
  }
  private open(device: string, provider: string, label: string): void { this.copyNotice = ''; this.store.open(device, provider, label); }
  private async copyLink(): Promise<void> {
    const link = this.store.link;
    if (link === null || link.expiresAt <= Date.now()) return;
    try {
      await pasteboard.getSystemPasteboard().setData(pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, link.text));
      if (this.alive && this.store.link === link) this.copyNotice = 'copied';
    } catch (_) { if (this.alive && this.store.link === link) this.copyNotice = 'copy_failed'; }
  }
  private countdown(): string {
    const seconds = Math.max(0, Math.ceil(((this.view().link?.expiresAt ?? 0) - this.view().now) / 1000));
    return `${Math.floor(seconds / 60)}:${`${seconds % 60}`.padStart(2, '0')}`;
  }
  private date(time: number): string { return new Date(time).toLocaleString(); }
  private grouped(): boolean { return this.view().group?.grouped ?? this.view().provider()?.grouped ?? false; }
  private quota(key: string): ShareQuotaReading | undefined { return this.view().quotas.find((row: ShareQuotaReading): boolean => row.key === key); }
  private memberState(member: ShareGroupMember): string {
    if (member.state === 'available') return member.running > 0 ? this.copy('running') + ` ${member.running}` : this.copy('idle');
    if (member.state === 'cooling' && member.quotaExhausted) return this.copy('exhausted')
      + (member.resetAt > this.view().now ? ' · ' + this.date(member.resetAt) : '');
    if (member.state === 'unavailable') return this.copy(['provider-off', 'share-paused', 'share-removed'].includes(member.reason) ? member.reason.replace('-', '_') : 'disconnected');
    return this.copy(member.state);
  }
  @Builder
  private text(text: string, secondary: boolean = false) {
    Text(text).fontSize(uiFontSize(14)).lineHeight(uiLineHeight(21))
      .fontColor(secondary ? $r('app.color.text_secondary') : $r('app.color.text_primary')).width('100%')
  }
  @Builder
  private heading(text: string) {
    Text(text).fontSize(uiFontSize(16)).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary')).width('100%').padding({ top: 12 })
  }
  @Builder
  private error(key: string, retry: () => void) {
    Row({ space: 12 }) {
      Text(this.copy(key)).fontSize(uiFontSize(13)).fontColor($r('app.color.text_secondary')).layoutWeight(1)
      UiActionButton({ label: this.copy('retry'), onAction: retry })
    }.width('100%').constraintSize({ minHeight: 44 })
  }
  @Builder
  private quotaBlock(key: string) {
    if (this.quota(key) === undefined || this.quota(key)?.loading) { this.text(this.copy('loading'), true) }
    else if (this.quota(key)?.error) { this.text(this.copy(this.quota(key)?.error ?? 'failed'), true) }
    else {
      ForEach(this.quota(key)?.accounts ?? [], (account: ShareQuotaAccount, index: number) => {
        Column({ space: 6 }) {
          if ((this.quota(key)?.accounts.length ?? 0) > 1) { this.text(this.copy('account') + ` ${index + 1}`, true) }
          if (account.state !== 'ready') { this.text(this.copy(account.state.replace('-', '_')), true) }
          else {
            ForEach(account.windows, (window: ShareQuotaWindow) => {
              Column({ space: 4 }) {
                UiListRow({ label: window.label || this.copy(window.kind), value: `${Math.round(window.remaining)}%` })
                Progress({ value: window.remaining, total: 100, type: ProgressType.Linear }).width('100%')
                  .accessibilityText((window.label || this.copy(window.kind)) + ` ${Math.round(window.remaining)}%`)
                if (window.resetsAt > 0) { this.text(this.copy('resets') + ' · ' + this.date(window.resetsAt), true) }
              }.width('100%')
            }, (window: ShareQuotaWindow) => JSON.stringify([window.kind, window.label, window.remaining, window.resetsAt]))
            if (account.balance !== null) { this.text(this.copy('balance') + ` ${account.currency} ${account.balance.toFixed(2)}`) }
            if (account.balance === null && account.windows.length === 0) { this.text(this.copy('no_quota'), true) }
          }
        }.width('100%')
      }, (account: ShareQuotaAccount, index: number) => JSON.stringify([index, account]))
    }
  }
  @Builder
  private overview() {
    if (this.view().computers.length === 0) { UiEmptyState({ heading: this.copy('no_computers') }) }
    ForEach(this.view().computers, (computer: ShareComputer) => {
      Column({ space: 8 }) {
        this.heading(computer.name)
        if (!computer.online) { this.text(this.copy('offline'), true) }
        else if (computer.error) { this.error(computer.error, (): void => { void this.store.loadComputer(computer.id); }) }
        else if (computer.loading) { this.text(this.copy('loading'), true) }
        ForEach(this.store.rows(computer), (share: OwnedProviderShare) => {
          UiListRow({ label: share.label, value: share.requests.length ? this.copy('pending') + ` ${share.requests.length}` : `${share.members.length} ` + this.copy('members'),
            showChevron: true, onRowClick: (): void => this.open(computer.id, share.providerId, share.label) })
        }, (share: OwnedProviderShare) => JSON.stringify([share.id, share.requests.length, share.members.length, share.label]))
        UiListRow({ label: this.copy('other_provider'), rowEnabled: computer.online, showChevron: true,
          onRowClick: (): void => { this.copyNotice = ''; this.store.pick(computer.id); } })
      }.width('100%')
    }, (computer: ShareComputer) => JSON.stringify([computer.id, computer.name, computer.online, computer.loading, computer.error, computer.shares]))
  }
  @Builder
  private pick() {
    if (this.view().catalogError) { this.error(this.view().catalogError, (): void => { void this.store.loadCatalog(); }) }
    else if (!this.view().catalogReady) { this.text(this.copy('loading'), true) }
    else if (this.view().shareable().length === 0) { UiEmptyState({ heading: this.copy('no_providers'), message: this.copy('provider_hint') }) }
    ForEach(this.view().shareable(), (provider: ShareProvider) => {
      UiListRow({ label: provider.name, showChevron: true, onRowClick: (): void => this.open(this.store.device, provider.id, provider.name) })
    }, (provider: ShareProvider) => provider.id)
    if (this.view().shareable().length > 0) { this.text(this.copy('provider_hint'), true) }
  }
  @Builder
  private requests() {
    if ((this.view().share?.requests.length ?? 0) > 0) { this.heading(this.copy('pending')) }
    if (this.view().sharesError) { this.error(this.view().sharesError, (): void => { void this.store.refreshDetail(); }) }
    ForEach(this.view().share?.requests ?? [], (request: ShareRequest) => {
      Column({ space: 8 }) {
        this.text(request.name + ' · ' + this.date(request.createdAt))
        this.text(this.copy('pairing'), true)
        Text(request.pairingCode).fontSize(uiFontSize(28)).fontWeight(FontWeight.Medium).fontFamily('monospace')
          .fontColor($r('app.color.text_primary')).copyOption(CopyOptions.LocalDevice).width('100%')
        this.text(this.copy(this.grouped() ? 'approval_group' : 'approval'), true)
        if (this.view().provider()?.claudeEmail) { this.text(this.copy('claude_email'), true) }
        Row({ space: 12 }) {
          UiActionButton({ label: this.copy('reject'), actionEnabled: !this.view().writing && this.view().available(),
            onAction: (): void => { void this.store.decide(request, 'reject'); } })
          UiActionButton({ label: this.copy('approve'), actionEnabled: !this.view().writing && this.view().available() && this.view().catalogReady && this.view().provider() !== undefined,
            onAction: (): void => { void this.store.decide(request, 'approve'); } })
        }.width('100%')
      }.width('100%').padding({ top: 8, bottom: 8 })
    }, (request: ShareRequest) => JSON.stringify([request.id, request.pairingCode, this.view().catalogReady, this.view().provider()?.claudeEmail, this.grouped(), this.view().writing]))
  }
  @Builder
  private detail() {
    this.requests()
    this.heading(this.copy('link'))
    if (this.view().catalogError) { this.error(this.view().catalogError, (): void => { void this.store.loadCatalog(); }) }
    else if (this.view().gate() !== 'ready') {
      ForEach([this.copy(this.view().gate())], (text: string) => { this.text(text, true) }, (text: string) => text)
    }
    if (this.view().notice) { this.text(this.copy(this.view().notice), true) }
    if (this.view().link !== null && (this.view().link?.expiresAt ?? 0) > this.view().now) {
      Text(this.view().link?.text ?? '').fontSize(uiFontSize(13)).fontColor($r('app.color.text_primary')).copyOption(CopyOptions.LocalDevice).width('100%')
      Text(this.copy('expires_in') + ' ' + this.countdown()).fontSize(uiFontSize(13)).fontColor($r('app.color.text_secondary')).width('100%')
      UiActionButton({ label: this.copy('copy_link'), onAction: (): void => { void this.copyLink(); } })
      if (this.copyNotice) { this.text(this.copy(this.copyNotice), true) }
    } else {
      if (this.view().link !== null) { this.text(this.copy('expired'), true) }
      UiActionButton({ label: this.copy('create_link'), actionEnabled: !this.view().writing && this.view().gate() === 'ready',
        onAction: (): void => { this.copyNotice = ''; void this.store.createLink(); } })
    }
    this.text(this.copy('link_hint'), true)
    this.heading(this.copy('computers_quotas'))
    if (this.view().groupError) { this.error(this.view().groupError, (): void => { void this.store.refreshDetail(); }) }
    if (this.view().group === null) {
      if (!this.view().groupError) { this.text(this.copy('loading'), true) }
    } else if (this.view().group?.grouped) {
      ForEach(this.view().group?.members ?? [], (member: ShareGroupMember) => {
        Column({ space: 8 }) {
          UiListRow({ label: (member.kind === 'share' ? member.ownerName || this.copy('shared_computer') : member.label)
            + (member.providerName ? ' · ' + member.providerName : ''), value: this.memberState(member) })
          if (member.quotaDevice) { this.quotaBlock(member.key) }
        }.width('100%')
      }, (member: ShareGroupMember) => JSON.stringify([member, this.quota(member.key)]))
    } else {
      this.text(this.view().computers.find((computer: ShareComputer): boolean => computer.id === this.store.device)?.name ?? '')
      this.quotaBlock('host')
    }
    this.heading(this.copy('members'))
    ForEach(this.view().share?.members ?? [], (member: ShareMember) => {
      UiListRow({ label: member.note || member.name, value: this.copy(member.status), detail: member.running > 0 ? this.copy('running') + ` ${member.running}` : undefined })
    }, (member: ShareMember) => JSON.stringify(member))
    if (this.view().sharesLoaded && (this.view().share?.members.length ?? 0) === 0) { this.text(this.copy('no_members'), true) }
  }
  build() {
    Column() {
      Row({ space: 8 }) {
        UiIconButton({ glyph: $r('sys.symbol.chevron_left'), label: this.copy('back'), onAction: (): void => {
          if (this.store.device) { this.store.back(); this.copyNotice = ''; } else this.onClose();
        } })
        Text(this.title()).fontSize(UI_FONT_TITLE_S).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary'))
          .layoutWeight(1).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      }.width('100%').constraintSize({ minHeight: 56 }).padding({ left: 4, right: UI_SPACE_PAGE })
      Scroll() {
        Column({ space: 12 }) {
          if (this.view().providerId) { this.detail() }
          else if (this.view().device) { this.pick() }
          else { this.overview() }
        }.width('100%').padding(UI_SPACE_PAGE).alignItems(HorizontalAlign.Start)
      }.width('100%').layoutWeight(1).align(Alignment.TopStart)
    }.width('100%').height('100%').backgroundColor($r('app.color.bg_page'))
  }
}
