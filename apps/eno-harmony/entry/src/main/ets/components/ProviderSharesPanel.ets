import { pasteboard } from '@kit.BasicServicesKit';
import { AppServices } from '../core/AppServices';
import { PresenceSnapshot } from '../core/device-link/DlProtocol';
import { AppConfig } from '../AppConfig';
import { harmonyV12String, localDateLabel } from '../core/HarmonyStrings';
import { ProviderShareStore, ShareComputer, ShareQuotaReading } from '../core/provider-share/ProviderShareStore';
import { UnusedShareLink, OwnedProviderShare, ShareProvider, ShareRequest, ShareMember, ShareGroupMember, ShareQuotaAccount, ShareQuotaWindow } from '../core/provider-share/ProviderShareModels';
import { DEFAULT_READING_SIZE, READING_SIZE_KEY, readingFont } from '../core/settings/ReadingAppearance';
import { uiConfirm, uiConfirmCopy } from './common/UiOverlay';
import { UiActionButton, UiActionKind } from './common/UiActions';
import { UiEmptyState } from './common/UiStatus';
import { SETTINGS_ROW_INSET } from './common/UiSurfaceTokens';
import { SettingsCustomRow, SettingsRow, SettingsSection } from './settings/SettingsList';
import { SettingsScaffold } from './settings/SettingsScaffold';
import { UI_FONT_ACTION, UI_FONT_SECONDARY, UI_FONT_TITLE_L, UI_ICON_SIZE_COMPACT, UI_SPACE_GROUP, UI_SPACE_INLINE,
  UI_SPACE_TIGHT } from './UiKit';

@Component
export struct ProviderSharesPanel {
  @StorageProp(READING_SIZE_KEY) private readingSize: number = DEFAULT_READING_SIZE;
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
  private back(): boolean {
    if (!this.store.device) return false;
    this.store.back();
    this.copyNotice = '';
    return true;
  }
  aboutToAppear(): void {
    this.alive = true;
    this.registerBack((): boolean => this.back());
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
    if (remaining >= 3600000) {
      const totalMinutes = Math.ceil(remaining / 60000);
      const hours = Math.floor(totalMinutes / 60), minutes = totalMinutes % 60;
      return minutes ? this.copy('expires_hours_minutes', hours, minutes) : this.copy('expires_hours', hours);
    }
    const seconds = Math.ceil(remaining / 1000);
    return this.copy('expires_in', `${Math.floor(seconds / 60)}:${String(seconds % 60).padStart(2, '0')}`);
  }
  private date(time: number): string { return localDateLabel(time, true, AppConfig.locale); }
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
  private note(content: () => string) {
    Text(content()).fontSize(readingFont(UI_FONT_SECONDARY, this.readingSize)).fontColor($r('app.color.text_secondary')).width('100%')
  }
  @Builder
  private pageNote(content: () => string) {
    Text(content()).fontSize(readingFont(UI_FONT_SECONDARY, this.readingSize)).fontColor($r('app.color.text_secondary')).width('100%')
      .padding({ left: SETTINGS_ROW_INSET, right: SETTINGS_ROW_INSET })
  }
  @Builder
  private headline(label: () => string, value: () => string) {
    Row({ space: UI_SPACE_GROUP }) {
      Text(label()).fontSize(readingFont(UI_FONT_ACTION, this.readingSize)).fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary')).layoutWeight(1)
      Text(value()).fontSize(readingFont(UI_FONT_SECONDARY, this.readingSize)).fontColor($r('app.color.text_secondary'))
        .constraintSize({ maxWidth: '45%' }).textAlign(TextAlign.End)
    }.width('100%').accessibilityGroup(true).accessibilityText([label(), value()].filter((part: string): boolean => !!part).join(' · '))
  }
  @Builder
  private retryRow(error: () => string, retry: () => void) {
    Row({ space: UI_SPACE_GROUP }) {
      Text(this.copy(error())).fontSize(readingFont(UI_FONT_SECONDARY, this.readingSize)).fontColor($r('app.color.text_secondary')).layoutWeight(1)
      UiActionButton({ label: this.copy('retry'), onAction: (): void => retry() })
    }.width('100%')
  }
  @Builder
  private quotaBlock(key: string) {
    if (this.quota(key) === undefined || this.quota(key)?.loading) { this.note((): string => this.copy('loading')) }
    else if (this.quota(key)?.error) { this.note((): string => this.copy(this.quota(key)?.error || 'failed')) }
    else {
      ForEach(this.quota(key)?.accounts ?? [], (account: ShareQuotaAccount, index: number) => {
        Column({ space: UI_SPACE_INLINE }) {
          if ((this.quota(key)?.accounts.length ?? 0) > 1) { this.note((): string => this.copy('account') + ` ${index + 1}`) }
          if (account.state !== 'ready') { this.note((): string => this.copy(account.state.replace('-', '_'))) }
          else {
            ForEach(account.windows, (window: ShareQuotaWindow) => {
              Column({ space: UI_SPACE_TIGHT }) {
                Row({ space: UI_SPACE_INLINE }) {
                  Text(window.label || this.copy(window.kind)).fontSize(readingFont(UI_FONT_SECONDARY, this.readingSize))
                    .fontColor($r('app.color.text_primary')).layoutWeight(1)
                  Text(`${Math.round(window.remaining)}%`).fontSize(readingFont(UI_FONT_SECONDARY, this.readingSize))
                    .fontColor($r('app.color.text_secondary'))
                }.width('100%').accessibilityLevel('no-hide-descendants')
                Progress({ value: window.remaining, total: 100, type: ProgressType.Linear }).width('100%')
                  .accessibilityText((window.label || this.copy(window.kind)) + ` ${Math.round(window.remaining)}%`)
                if (window.resetsAt > 0) { this.note((): string => this.copy('resets') + ' · ' + this.date(window.resetsAt)) }
              }.width('100%')
            }, (window: ShareQuotaWindow) => JSON.stringify([window.kind, window.label, window.remaining, window.resetsAt]))
            if (account.balance !== null) {
              Text(this.copy('balance') + ` ${account.currency} ${account.balance.toFixed(2)}`)
                .fontSize(readingFont(UI_FONT_SECONDARY, this.readingSize)).fontColor($r('app.color.text_primary')).width('100%')
            }
            if (account.balance === null && account.windows.length === 0) { this.note((): string => this.copy('no_quota')) }
          }
        }.width('100%')
      }, (account: ShareQuotaAccount, index: number) => JSON.stringify([index, account]))
    }
  }
  @Builder
  private overview() {
    if (this.view().computers.length === 0) { UiEmptyState({ heading: this.copy('no_computers') }) }
    ForEach(this.view().computers, (computer: ShareComputer) => {
      SettingsSection({ heading: computer.name }) {
        if (!computer.online) {
          SettingsCustomRow() { this.note((): string => this.copy('offline')) }
        } else if (computer.error) {
          SettingsCustomRow() { this.retryRow((): string => computer.error, (): void => { void this.store.loadComputer(computer.id); }) }
        } else if (computer.loading) {
          SettingsCustomRow() { this.note((): string => this.copy('loading')) }
        }
        ForEach(this.store.rows(computer), (share: OwnedProviderShare) => {
          SettingsRow({ label: share.label, value: this.shareSummary(share), chevron: true,
            onRowClick: (): void => this.open(computer.id, share.providerId, share.label) })
        }, (share: OwnedProviderShare) => JSON.stringify([share.id, share.requests.length, share.members.length, share.links?.length, share.label]))
        SettingsRow({ label: this.copy('other_provider'), rowEnabled: computer.online, chevron: true,
          onRowClick: (): void => { this.copyNotice = ''; this.store.pick(computer.id); } })
      }
    }, (computer: ShareComputer) => JSON.stringify([computer.id, computer.name, computer.online, computer.loading, computer.error, computer.shares]))
  }
  @Builder
  private pick() {
    if (this.view().catalogError) {
      SettingsSection() {
        SettingsCustomRow() { this.retryRow((): string => this.view().catalogError, (): void => { void this.store.loadCatalog(); }) }
      }
    }
    else if (!this.view().catalogReady) { this.pageNote((): string => this.copy('loading')) }
    else if (this.view().shareable().length === 0) { UiEmptyState({ heading: this.copy('no_providers'), message: this.copy('provider_hint') }) }
    if (this.view().shareable().length > 0) {
      SettingsSection({ footer: this.copy('provider_hint') }) {
        ForEach(this.view().shareable(), (provider: ShareProvider) => {
          SettingsRow({ label: provider.name, chevron: true, onRowClick: (): void => this.open(this.store.device, provider.id, provider.name) })
        }, (provider: ShareProvider, index: number) => `${index}:${provider.id}`)
      }
    }
  }
  @Builder
  private requests() {
    if (this.view().sharesError) {
      SettingsSection() {
        SettingsCustomRow() { this.retryRow((): string => this.view().sharesError, (): void => { void this.store.refreshDetail(); }) }
      }
    }
    if ((this.view().share?.requests.length ?? 0) > 0) {
      SettingsSection({ heading: this.copy('pending') }) {
        ForEach(this.view().share?.requests ?? [], (request: ShareRequest) => {
          SettingsCustomRow() {
            Column({ space: UI_SPACE_INLINE }) {
              Text(request.name + ' · ' + this.date(request.createdAt)).fontSize(readingFont(UI_FONT_ACTION, this.readingSize))
                .fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary')).width('100%')
              this.note((): string => this.copy('pairing'))
              Text(request.pairingCode).fontSize(readingFont(UI_FONT_TITLE_L, this.readingSize)).fontWeight(FontWeight.Medium).fontFamily('monospace')
                .fontColor($r('app.color.text_primary')).copyOption(CopyOptions.LocalDevice).width('100%')
              this.note((): string => this.copy(this.grouped() ? 'approval_group' : 'approval'))
              if (this.view().provider()?.claudeEmail) { this.note((): string => this.copy('claude_email')) }
              Row({ space: UI_SPACE_GROUP }) {
                UiActionButton({ label: this.copy('reject'), actionEnabled: !this.view().writing && this.view().available(),
                  onAction: (): void => { void this.store.decide(request, 'reject'); } })
                UiActionButton({ label: this.copy('approve'), actionEnabled: !this.view().writing && this.view().available() && this.view().catalogReady && this.view().provider() !== undefined,
                  onAction: (): void => { void this.store.decide(request, 'approve'); } })
              }.width('100%')
            }.width('100%')
          }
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
        .fontSize(readingFont(UI_FONT_SECONDARY, this.readingSize)).fontColor($r('app.color.text_secondary')).width('100%')
        .padding({ left: SETTINGS_ROW_INSET, right: SETTINGS_ROW_INSET })
        .accessibilityLevel('yes')
    }
    if (this.view().share?.members.length) {
      SettingsSection({ heading: this.copy('members'), footer: this.copy('member_footer') }) {
        ForEach(this.view().share?.members ?? [], (member: ShareMember) => {
          SettingsCustomRow() {
            Column({ space: UI_SPACE_INLINE }) {
              this.headline((): string => member.note || member.name, (): string => this.copy(member.status))
              if (member.running > 0) { this.note((): string => this.copy('running') + ` ${member.running}`) }
              Row({ space: UI_SPACE_INLINE }) {
                if (this.view().updatingMember === member.id) {
                  LoadingProgress().width(UI_ICON_SIZE_COMPACT).height(UI_ICON_SIZE_COMPACT)
                }
                UiActionButton({ label: this.copy(member.status === 'paused' ? 'member_resume' : 'member_pause'), fullWidth: true,
                  actionEnabled: !this.view().writing,
                  onAction: (): void => { void this.store.toggleMember(member); } }).layoutWeight(1)
                UiActionButton({ label: this.copy('member_remove'), kind: UiActionKind.Danger, fullWidth: true,
                  actionEnabled: !this.view().writing,
                  onAction: (): void => this.removeMember(member) }).layoutWeight(1)
              }.width('100%')
            }.width('100%')
          }
        }, (member: ShareMember, index: number) => JSON.stringify([index, member, this.view().writing]))
      }
    } else if (!this.view().sharesError) {
      this.pageNote((): string => this.copy(this.view().sharesLoaded ? 'no_members' : 'loading'))
    }
  }

  @Builder
  private linkSection() {
    SettingsSection({ heading: this.copy('link'), footer: this.copy('link_hint') }) {
      SettingsCustomRow() {
        Column({ space: UI_SPACE_GROUP }) {
          if (this.view().catalogError) {
            this.retryRow((): string => this.view().catalogError, (): void => { void this.store.loadCatalog(); })
          } else if (this.view().gate() !== 'ready') {
            this.note((): string => this.copy(this.view().gate()))
          }
          if (this.view().notice) { this.note((): string => this.copy(this.view().notice)) }
          if (this.view().link !== null && (this.view().link?.expiresAt ?? 0) > this.view().now) {
            Text(this.view().link?.text ?? '').fontSize(readingFont(UI_FONT_SECONDARY, this.readingSize))
              .fontColor($r('app.color.text_primary')).copyOption(CopyOptions.LocalDevice).width('100%')
            this.note((): string => this.linkExpiry(this.view().link?.expiresAt ?? 0))
            UiActionButton({ label: this.copy('copy_link'), onAction: (): void => { void this.copyLink(); } })
            if (this.copyNotice) { this.note((): string => this.copy(this.copyNotice)) }
          } else {
            if (this.view().link !== null) { this.note((): string => this.copy('expired')) }
            UiActionButton({ label: this.copy('create_link'), actionEnabled: !this.view().writing && this.view().gate() === 'ready',
              onAction: (): void => { this.copyNotice = ''; void this.store.createLink(); } })
          }
        }.width('100%').alignItems(HorizontalAlign.Start)
      }
    }
  }

  @Builder
  private detail() {
    this.requests()
    this.linkSection()
    if (this.view().unusedLinks().length > 0) {
      SettingsSection({ heading: this.copy('unused') }) {
        ForEach(this.view().unusedLinks(), (link: UnusedShareLink) => {
          SettingsCustomRow() {
            Row({ space: UI_SPACE_GROUP }) {
              Column({ space: UI_SPACE_TIGHT }) {
                Text(this.date(link.createdAt)).fontSize(readingFont(UI_FONT_ACTION, this.readingSize)).fontColor($r('app.color.text_primary'))
                this.note((): string => this.linkExpiry(link.expiresAt))
              }.alignItems(HorizontalAlign.Start).layoutWeight(1)
              UiActionButton({ label: this.copy('revoke'), actionEnabled: this.view().available() && !this.view().writing,
                onAction: (): void => { void this.store.revokeLink(link.id); } })
            }.width('100%')
          }
        }, (link: UnusedShareLink, index: number) => JSON.stringify([link.id, index, this.view().writing, this.view().available(), Math.floor(this.view().now / 15000)]))
      }
    }
    SettingsSection({ heading: this.copy('computers_quotas') }) {
      if (this.view().groupError) {
        SettingsCustomRow() { this.retryRow((): string => this.view().groupError, (): void => { void this.store.refreshDetail(); }) }
      }
      if (this.view().group === null) {
        if (!this.view().groupError) {
          SettingsCustomRow() { this.note((): string => this.copy('loading')) }
        }
      } else if (this.view().group?.grouped) {
        ForEach(this.view().group?.members ?? [], (member: ShareGroupMember) => {
          SettingsCustomRow() {
            Column({ space: UI_SPACE_GROUP }) {
              this.headline((): string => (member.kind === 'share' ? member.ownerName || this.copy('shared_computer') : member.label)
                + (member.providerName ? ' · ' + member.providerName : ''), (): string => this.memberState(member))
              if (member.quotaDevice) { this.quotaBlock(member.key) }
            }.width('100%')
          }
        }, (member: ShareGroupMember, index: number) => JSON.stringify([index, member, this.quota(member.key)]))
      } else {
        SettingsCustomRow() {
          Column({ space: UI_SPACE_GROUP }) {
            this.headline((): string => this.view().computers.find((computer: ShareComputer): boolean => computer.id === this.store.device)?.name ?? '',
              (): string => '')
            this.quotaBlock('host')
          }.width('100%')
        }
      }
    }
    this.members()
  }
  build() {
    if (this.view().providerId) {
      SettingsScaffold({ heading: this.title(), goBack: (): void => { this.back(); }, content: (): void => this.detail() })
    } else if (this.view().device) {
      SettingsScaffold({ heading: this.title(), goBack: (): void => { this.back(); }, content: (): void => this.pick() })
    } else {
      SettingsScaffold({ heading: this.title(), backHidden: this.embedded, goBack: (): void => this.onClose(), content: (): void => this.overview() })
    }
  }
}
