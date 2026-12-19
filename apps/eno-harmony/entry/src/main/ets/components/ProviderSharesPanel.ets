import { pasteboard } from '@kit.BasicServicesKit';
import { AppServices } from '../core/AppServices';
import { PresenceSnapshot } from '../core/device-link/DlProtocol';
import { harmonyV12String } from '../core/HarmonyStrings';
import { ProviderShareStore, ShareComputer, ShareQuotaReading } from '../core/provider-share/ProviderShareStore';
import { UnusedShareLink, OwnedProviderShare, ShareProvider, ShareRequest, ShareMember, ShareGroupMember, ShareQuotaAccount, ShareQuotaWindow } from '../core/provider-share/ProviderShareModels';
import { UiListGroup, UiListRow } from './common/UiList';
import { uiConfirm, uiConfirmCopy } from './common/UiOverlay';
import { UiIconButton, UiActionButton, UiActionKind } from './common/UiActions';
import { UiEmptyState } from './common/UiStatus';
import { uiFontSize, uiLineHeight, UI_SPACE_PAGE, UI_FONT_TITLE_S, UI_SPACE_INLINE, UI_SPACE_GROUP, UI_FONT_SECONDARY, UI_ICON_SIZE_COMPACT } from './UiKit';

@Component
export struct ProviderSharesPanel {
  @Prop embedded: boolean = false;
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
  private copy(key: string, ...args: Array<string | number>): string {
    return harmonyV12String(this.getUIContext().getHostContext(), 'v142_share_' + key, ...args);
  }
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
  private shareSummary(share: OwnedProviderShare): string {
    if (share.requests.length) return this.copy('pending') + ' ' + share.requests.length;
    if (share.members.length) return share.members.length + ' ' + this.copy('members');
    return this.copy('unused') + ' ' + (share.links?.length ?? 0);
  }
  private linkExpiry(expiresAt: number): string {
    const remaining = expiresAt - this.view().now;
    if (remaining <= 0) return this.copy('expired');
    if (remaining >= 3600000) {
      const totalMinutes = Math.ceil(remaining / 60000);
      const hours = Math.floor(totalMinutes / 60), minutes = totalMinutes % 60;
      return minutes ? this.copy('expires_hours_minutes', hours, minutes) : this.copy('expires_hours', hours);
    }
    const seconds = Math.ceil(remaining / 1000);
    return this.copy('expires_in', `${Math.floor(seconds / 60)}:${String(seconds % 60).padStart(2, '0')}`);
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
  private divider() {
    Divider().color($r('app.color.border')).margin({ left: UI_SPACE_PAGE })
  }
  @Builder
  private quotaBlock(key: string) {
    if (this.quota(key) === undefined || this.quota(key)?.loading) { Text(this.copy('loading')).fontSize(uiFontSize(14)).lineHeight(uiLineHeight(21)).fontColor($r('app.color.text_secondary')).width('100%').padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE, bottom: 12 }) }
    else if (this.quota(key)?.error) { Text(this.copy(this.quota(key)?.error ?? 'failed')).fontSize(uiFontSize(14)).lineHeight(uiLineHeight(21)).fontColor($r('app.color.text_secondary')).width('100%').padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE, bottom: 12 }) }
    else {
      ForEach(this.quota(key)?.accounts ?? [], (account: ShareQuotaAccount, index: number) => {
        Column({ space: 6 }) {
          if ((this.quota(key)?.accounts.length ?? 0) > 1) { Text(this.copy('account') + ` ${index + 1}`).fontSize(uiFontSize(14)).lineHeight(uiLineHeight(21)).fontColor($r('app.color.text_secondary')).width('100%').padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE }) }
          if (account.state !== 'ready') { Text(this.copy(account.state.replace('-', '_'))).fontSize(uiFontSize(14)).lineHeight(uiLineHeight(21)).fontColor($r('app.color.text_secondary')).width('100%').padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE }) }
          else {
            ForEach(account.windows, (window: ShareQuotaWindow) => {
              Column({ space: 4 }) {
                UiListRow({ label: window.label || this.copy(window.kind), value: `${Math.round(window.remaining)}%` })
                Progress({ value: window.remaining, total: 100, type: ProgressType.Linear }).width('calc(100% - 32vp)').margin({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE })
                  .accessibilityText((window.label || this.copy(window.kind)) + ` ${Math.round(window.remaining)}%`)
                if (window.resetsAt > 0) { Text(this.copy('resets') + ' · ' + this.date(window.resetsAt)).fontSize(uiFontSize(14)).lineHeight(uiLineHeight(21)).fontColor($r('app.color.text_secondary')).width('100%').padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE }) }
              }.width('100%')
            }, (window: ShareQuotaWindow) => JSON.stringify([window.kind, window.label, window.remaining, window.resetsAt]))
            if (account.balance !== null) { Text(this.copy('balance') + ` ${account.currency} ${account.balance.toFixed(2)}`).fontSize(uiFontSize(14)).lineHeight(uiLineHeight(21)).fontColor($r('app.color.text_primary')).width('100%').padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE }) }
            if (account.balance === null && account.windows.length === 0) { Text(this.copy('no_quota')).fontSize(uiFontSize(14)).lineHeight(uiLineHeight(21)).fontColor($r('app.color.text_secondary')).width('100%').padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE }) }
          }
        }.width('100%').padding({ bottom: 12 })
      }, (account: ShareQuotaAccount, index: number) => JSON.stringify([index, account]))
    }
  }
  @Builder
  private overview() {
    if (this.view().computers.length === 0) { UiEmptyState({ heading: this.copy('no_computers') }) }
    ForEach(this.view().computers, (computer: ShareComputer) => {
      UiListGroup({ outlined: true, heading: computer.name }) {
        if (!computer.online) { Text(this.copy('offline')).fontSize(uiFontSize(14)).lineHeight(uiLineHeight(21)).fontColor($r('app.color.text_secondary')).width('100%').padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE, top: 12, bottom: 12 }) }
        else if (computer.error) { Row({ space: 12 }) {
          Text(this.copy(computer.error)).fontSize(uiFontSize(13)).fontColor($r('app.color.text_secondary')).layoutWeight(1)
          UiActionButton({ label: this.copy('retry'), onAction: (): void => { void this.store.loadComputer(computer.id); } })
        }.width('100%').constraintSize({ minHeight: 44 }).padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE }) }
        else if (computer.loading) { Text(this.copy('loading')).fontSize(uiFontSize(14)).lineHeight(uiLineHeight(21)).fontColor($r('app.color.text_secondary')).width('100%').padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE, top: 12, bottom: 12 }) }
        if (!computer.online || computer.error || computer.loading) { this.divider() }
        ForEach(this.store.rows(computer), (share: OwnedProviderShare) => {
          UiListRow({ label: share.label, value: this.shareSummary(share),
            showChevron: true, onRowClick: (): void => this.open(computer.id, share.providerId, share.label) })
          this.divider()
        }, (share: OwnedProviderShare) => JSON.stringify([share.id, share.requests.length, share.members.length, share.links?.length, share.label]))
        UiListRow({ label: this.copy('other_provider'), rowEnabled: computer.online, showChevron: true,
          onRowClick: (): void => { this.copyNotice = ''; this.store.pick(computer.id); } })
      }
    }, (computer: ShareComputer) => JSON.stringify([computer.id, computer.name, computer.online, computer.loading, computer.error, computer.shares]))
  }
  @Builder
  private pick() {
    if (this.view().catalogError) { Row({ space: 12 }) {
      Text(this.copy(this.view().catalogError)).fontSize(uiFontSize(13)).fontColor($r('app.color.text_secondary')).layoutWeight(1)
      UiActionButton({ label: this.copy('retry'), onAction: (): void => { void this.store.loadCatalog(); } })
    }.width('100%').constraintSize({ minHeight: 44 }) }
    else if (!this.view().catalogReady) { Text(this.copy('loading')).fontSize(uiFontSize(14)).lineHeight(uiLineHeight(21)).fontColor($r('app.color.text_secondary')).width('100%') }
    else if (this.view().shareable().length === 0) { UiEmptyState({ heading: this.copy('no_providers'), message: this.copy('provider_hint') }) }
    if (this.view().shareable().length > 0) {
      UiListGroup({ outlined: true, heading: '', headingHidden: true, footer: this.copy('provider_hint') }) {
        ForEach(this.view().shareable(), (provider: ShareProvider, index: number) => {
          if (index > 0) { this.divider() }
          UiListRow({ label: provider.name, showChevron: true, onRowClick: (): void => this.open(this.store.device, provider.id, provider.name) })
        }, (provider: ShareProvider, index: number) => `${index}:${provider.id}`)
      }
    }
  }
  @Builder
  private requests() {
    if (this.view().sharesError) { Row({ space: 12 }) {
      Text(this.copy(this.view().sharesError)).fontSize(uiFontSize(13)).fontColor($r('app.color.text_secondary')).layoutWeight(1)
      UiActionButton({ label: this.copy('retry'), onAction: (): void => { void this.store.refreshDetail(); } })
    }.width('100%').constraintSize({ minHeight: 44 }) }
    if ((this.view().share?.requests.length ?? 0) > 0) {
      UiListGroup({ outlined: true, heading: this.copy('pending') }) {
        ForEach(this.view().share?.requests ?? [], (request: ShareRequest, index: number) => {
          if (index > 0) { this.divider() }
          Column({ space: 8 }) {
            Text(request.name + ' · ' + this.date(request.createdAt)).fontSize(uiFontSize(14)).lineHeight(uiLineHeight(21)).fontColor($r('app.color.text_primary')).width('100%')
            Text(this.copy('pairing')).fontSize(uiFontSize(14)).lineHeight(uiLineHeight(21)).fontColor($r('app.color.text_secondary')).width('100%')
            Text(request.pairingCode).fontSize(uiFontSize(28)).fontWeight(FontWeight.Medium).fontFamily('monospace')
              .fontColor($r('app.color.text_primary')).copyOption(CopyOptions.LocalDevice).width('100%')
            Text(this.copy(this.grouped() ? 'approval_group' : 'approval')).fontSize(uiFontSize(14)).lineHeight(uiLineHeight(21)).fontColor($r('app.color.text_secondary')).width('100%')
            if (this.view().provider()?.claudeEmail) { Text(this.copy('claude_email')).fontSize(uiFontSize(14)).lineHeight(uiLineHeight(21)).fontColor($r('app.color.text_secondary')).width('100%') }
            Row({ space: 12 }) {
              UiActionButton({ label: this.copy('reject'), actionEnabled: !this.view().writing && this.view().available(),
                onAction: (): void => { void this.store.decide(request, 'reject'); } })
              UiActionButton({ label: this.copy('approve'), actionEnabled: !this.view().writing && this.view().available() && this.view().catalogReady && this.view().provider() !== undefined,
                onAction: (): void => { void this.store.decide(request, 'approve'); } })
            }.width('100%')
          }.width('100%').padding(UI_SPACE_PAGE)
        }, (request: ShareRequest, index: number) => JSON.stringify([index, request.id, request.pairingCode, this.view().available(), this.view().provider() !== undefined, this.view().catalogReady, this.view().provider()?.claudeEmail, this.grouped(), this.view().writing]))
      }
    }
  }
  private removeMember(member: ShareMember): void {
    const name = member.note || member.name;
    void this.store.removeMember(member, () => uiConfirm(this.getUIContext(),
      uiConfirmCopy(this.copy('member_removeConfirmTitle', name), this.copy('member_removeConfirmBody', name, this.title()),
        this.copy('member_removeConfirm'), $r('app.string.vh_cancel'), true)));
  }

  @Builder
  private members() {
    if (this.view().memberNotice) {
      Text(this.copy(this.view().memberNotice, this.view().memberName))
        .fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary')).width('100%')
        .accessibilityLevel('yes')
    }
    if (this.view().share?.members.length) {
      UiListGroup({ outlined: true, heading: this.copy('members'), footer: this.copy('member_footer') }) {
        ForEach(this.view().share?.members ?? [], (member: ShareMember, index: number) => {
          if (index > 0) { this.divider() }
          UiListRow({ label: member.note || member.name, value: this.copy(member.status),
            detail: member.running > 0 ? this.copy('running') + ` ${member.running}` : undefined })
          Row({ space: UI_SPACE_INLINE }) {
            if (this.view().updatingMember === member.id) {
              LoadingProgress().width(UI_ICON_SIZE_COMPACT).height(UI_ICON_SIZE_COMPACT)
            }
            UiActionButton({ label: this.copy(member.status === 'paused' ? 'member_resume' : 'member_pause'),
              actionEnabled: !this.view().writing && this.view().available(),
              onAction: (): void => { void this.store.toggleMember(member); } }).layoutWeight(1)
            UiActionButton({ label: this.copy('member_remove'), kind: UiActionKind.Danger,
              actionEnabled: !this.view().writing && this.view().available(),
              onAction: (): void => this.removeMember(member) }).layoutWeight(1)
          }.width('100%').padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE, bottom: UI_SPACE_GROUP })
        }, (member: ShareMember, index: number) => JSON.stringify([index, member, this.view().writing, this.view().available()]))
      }
    } else if (!this.view().sharesError) {
      Text(this.copy(this.view().sharesLoaded ? 'no_members' : 'loading'))
        .fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary')).width('100%')
    }
  }

  @Builder
  private detail() {
    this.requests()
    UiListGroup({ outlined: true, heading: this.copy('link'), footer: this.copy('link_hint') }) {
      Column({ space: 12 }) {
        if (this.view().catalogError) { Row({ space: 12 }) {
          Text(this.copy(this.view().catalogError)).fontSize(uiFontSize(13)).fontColor($r('app.color.text_secondary')).layoutWeight(1)
          UiActionButton({ label: this.copy('retry'), onAction: (): void => { void this.store.loadCatalog(); } })
        }.width('100%').constraintSize({ minHeight: 44 }) }
        else if (this.view().gate() !== 'ready') {
          ForEach([this.copy(this.view().gate())], (text: string) => { Text(text).fontSize(uiFontSize(14)).lineHeight(uiLineHeight(21)).fontColor($r('app.color.text_secondary')).width('100%') }, (text: string) => text)
        }
        if (this.view().notice) { Text(this.copy(this.view().notice)).fontSize(uiFontSize(14)).lineHeight(uiLineHeight(21)).fontColor($r('app.color.text_secondary')).width('100%') }
        if (this.view().link !== null && (this.view().link?.expiresAt ?? 0) > this.view().now) {
          Text(this.view().link?.text ?? '').fontSize(uiFontSize(13)).fontColor($r('app.color.text_primary')).copyOption(CopyOptions.LocalDevice).width('100%')
          Text(this.linkExpiry(this.view().link?.expiresAt ?? 0)).fontSize(uiFontSize(13)).fontColor($r('app.color.text_secondary')).width('100%')
          UiActionButton({ label: this.copy('copy_link'), onAction: (): void => { void this.copyLink(); } })
          if (this.copyNotice) { Text(this.copy(this.copyNotice)).fontSize(uiFontSize(14)).lineHeight(uiLineHeight(21)).fontColor($r('app.color.text_secondary')).width('100%') }
        } else {
          if (this.view().link !== null) { Text(this.copy('expired')).fontSize(uiFontSize(14)).lineHeight(uiLineHeight(21)).fontColor($r('app.color.text_secondary')).width('100%') }
          UiActionButton({ label: this.copy('create_link'), actionEnabled: !this.view().writing && this.view().gate() === 'ready',
            onAction: (): void => { this.copyNotice = ''; void this.store.createLink(); } })
        }
      }.width('100%').padding(UI_SPACE_PAGE).alignItems(HorizontalAlign.Start)
    }
    if (this.view().unusedLinks().length > 0) {
      UiListGroup({ outlined: true, heading: this.copy('unused') }) {
        ForEach(this.view().unusedLinks(), (link: UnusedShareLink, index: number) => {
          if (index > 0) { this.divider() }
          Row() {
            Column() {
              Text(this.date(link.createdAt)).fontColor($r('app.color.text_primary'))
              Text(this.linkExpiry(link.expiresAt))
                .fontSize(uiFontSize(13)).fontColor($r('app.color.text_secondary'))
            }.alignItems(HorizontalAlign.Start).layoutWeight(1)
            UiActionButton({ label: this.copy('revoke'), actionEnabled: this.view().available() && !this.view().writing,
              onAction: (): void => { void this.store.revokeLink(link.id); } })
          }.width('100%').padding(UI_SPACE_PAGE)
        }, (link: UnusedShareLink, index: number) => JSON.stringify([link.id, index, this.view().writing, this.view().available(), Math.floor(this.view().now / 15000)]))
      }
    }
    UiListGroup({ outlined: true, heading: this.copy('computers_quotas') }) {
      if (this.view().groupError) { Row({ space: 12 }) {
        Text(this.copy(this.view().groupError)).fontSize(uiFontSize(13)).fontColor($r('app.color.text_secondary')).layoutWeight(1)
        UiActionButton({ label: this.copy('retry'), onAction: (): void => { void this.store.refreshDetail(); } })
      }.width('100%').constraintSize({ minHeight: 44 }).padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE }) }
      if (this.view().group === null) {
        if (!this.view().groupError) { Text(this.copy('loading')).fontSize(uiFontSize(14)).lineHeight(uiLineHeight(21)).fontColor($r('app.color.text_secondary')).width('100%').padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE, top: 12, bottom: 12 }) }
      } else if (this.view().group?.grouped) {
        ForEach(this.view().group?.members ?? [], (member: ShareGroupMember, index: number) => {
          if (index > 0) { this.divider() }
          Column() {
            UiListRow({ label: (member.kind === 'share' ? member.ownerName || this.copy('shared_computer') : member.label)
              + (member.providerName ? ' · ' + member.providerName : ''), value: this.memberState(member) })
            if (member.quotaDevice) { this.quotaBlock(member.key) }
          }.width('100%')
        }, (member: ShareGroupMember, index: number) => JSON.stringify([index, member, this.quota(member.key)]))
      } else {
        UiListRow({ label: this.view().computers.find((computer: ShareComputer): boolean => computer.id === this.store.device)?.name ?? '' })
        this.quotaBlock('host')
      }
    }
    this.members()
  }
  build() {
    Column() {
      if (!this.embedded || this.view().device) {
        Row({ space: 8 }) {
          UiIconButton({ glyph: $r('sys.symbol.chevron_left'), label: this.copy('back'), onAction: (): void => {
            if (this.store.device) { this.store.back(); this.copyNotice = ''; } else this.onClose();
          } })
          Text(this.title()).fontSize(UI_FONT_TITLE_S).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary'))
            .layoutWeight(1).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        }.width('100%').constraintSize({ minHeight: 56 }).padding({ left: 4, right: UI_SPACE_PAGE })
      }
      Scroll() {
        Column({ space: 20 }) {
          if (this.view().providerId) { this.detail() }
          else if (this.view().device) { this.pick() }
          else { this.overview() }
        }.width('100%').padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE, top: 12, bottom: 32 }).alignItems(HorizontalAlign.Start)
      }.width('100%').layoutWeight(1).align(Alignment.TopStart)
    }.width('100%').height('100%').backgroundColor($r('app.color.bg_page'))
  }
}
