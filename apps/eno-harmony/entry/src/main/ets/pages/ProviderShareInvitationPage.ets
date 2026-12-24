import { router } from '@kit.ArkUI';
import { pasteboard } from '@kit.BasicServicesKit';
import { AppServices } from '../core/AppServices';
import { RelayRoute } from '../core/device-link/RelayRoute';
import { PresenceSnapshot } from '../core/device-link/DlProtocol';
import { harmonyV12String } from '../core/HarmonyStrings';
import { ShareComputer } from '../core/provider-share/ProviderShareStore';
import { ProviderShareInvitationPorts, ProviderShareInvitationStore } from '../core/provider-share/ProviderShareInvitationStore';
import { UiActionButton, UiActionKind, UiIconButton } from '../components/common/UiActions';
import { UiListGroup, UiListRow } from '../components/common/UiList';
import { UI_FONT_BODY, UI_FONT_SECONDARY, UI_FONT_TITLE_S, UI_SPACE_GROUP, UI_SPACE_INLINE, UI_SPACE_PAGE,
  UI_TOUCH_TARGET_MIN } from '../components/UiKit';

@Entry
@Component
struct ProviderShareInvitationPage {
  @State private revision: number = 0;
  @State private copyNotice: string = '';
  private shown: boolean = false;
  private alive: boolean = false;
  private off: (() => void)[] = [];
  private sequence: number = -1;
  private owner: string = '';
  private relay: number = -1;
  private preparing: string = '';
  private invitationPorts: ProviderShareInvitationPorts = {
    computers: (current: () => boolean): Promise<ShareComputer[]> => this.readComputers(current),
    invoke: (device: string, channel: string, args: Object[], current?: () => boolean): Promise<Object | undefined> =>
      AppServices.instance.invokeOwnedModule(device, channel, args, undefined, current),
    refreshCatalog: (device: string): void => { void AppServices.instance.remoteAgentCatalogs.refreshReceived(device, true); },
    changed: (): void => { if (this.alive) this.revision++; }
  };
  private store: ProviderShareInvitationStore = new ProviderShareInvitationStore(this.invitationPorts);

  private view(): ProviderShareInvitationStore { this.revision; return this.store; }

  aboutToAppear(): void {
    this.alive = true;
    const app = AppServices.instance;
    this.off.push(app.providerShareLinks.onChanged((): void => this.sync()));
    this.off.push(app.auth.onChanged((): void => this.sync()));
    this.off.push(app.onStatus((): void => this.sync()));
    this.off.push(app.onCatalogRevoked((device: string): void => this.store.revoke(device)));
    this.off.push(app.onModulePush((device: string, channel: string, payload: Object | undefined): void => {
      if (channel === 'app-foreground') this.sync();
      if (channel === 'link-closed' && (payload === 'revoked' || payload === 'ACCESS_REVOKED')) this.store.revoke(device);
    }));
  }

  onPageShow(): void { this.shown = true; this.sync(); }

  onPageHide(): void { this.shown = false; this.store.setForeground(false); }

  aboutToDisappear(): void {
    this.shown = false;
    this.alive = false;
    this.store.stop();
    this.off.forEach((off: () => void): void => off());
    this.off = [];
  }

  private sync(): void {
    if (!this.alive) return;
    const app = AppServices.instance, intents = app.providerShareLinks, owner = app.providerShareOwner;
    const foreground = this.shown && app.appInForeground;
    if (this.sequence === intents.sequence && this.owner === owner && this.relay === RelayRoute.instance.generation) {
      this.store.setForeground(foreground);
      return;
    }
    this.store.stop();
    this.copyNotice = '';
    if (this.shown) intents.takePresentation(owner);
    this.store.present(!owner ? 'login' : intents.link ? 'loading' : 'invalid');
    this.store.setForeground(foreground);
    if (!foreground || !owner || intents.link === null || app.taskAccountTransition.active) return;
    const sequence = intents.sequence, key = JSON.stringify([sequence, owner]);
    if (this.preparing === key) return;
    this.preparing = key;
    void this.prepare(sequence, owner).finally((): void => { if (this.preparing === key) this.preparing = ''; });
  }

  private async prepare(sequence: number, owner: string): Promise<void> {
    const app = AppServices.instance, intents = app.providerShareLinks;
    try { await RelayRoute.instance.prepare(app.auth.cacheAccountId); } catch (_) { return; }
    if (!this.alive || !this.shown || !app.appInForeground || app.taskAccountTransition.active ||
      sequence !== intents.sequence || owner !== app.providerShareOwner) return;
    const link = intents.take();
    if (!link) { this.store.present('invalid'); return; }
    const relay = RelayRoute.instance.generation;
    this.sequence = sequence;
    this.owner = owner;
    this.relay = relay;
    this.store.start(link, (): boolean => this.alive && sequence === intents.sequence && owner === app.providerShareOwner
      && relay === RelayRoute.instance.generation && !app.auth.accountSwitchInProgress && !app.taskAccountTransition.active);
  }

  private async readComputers(current: () => boolean): Promise<ShareComputer[]> {
    const app = AppServices.instance;
    if (RelayRoute.instance.agentNet && !await app.client.waitUntilOnline(5000)) return [];
    if (!current()) return [];
    if (!await app.loadDevices()) throw new Error('DEVICE_DIRECTORY_UNAVAILABLE');
    return app.tasks.deviceList.filter((device: PresenceSnapshot): boolean => device.online && device.remoteControlEnabled)
      .map((device: PresenceSnapshot): ShareComputer => {
        const computer = new ShareComputer();
        computer.id = device.deviceId;
        computer.name = device.deviceName || device.selfName || device.deviceId;
        return computer;
      });
  }

  private label(key: string, ...args: string[]): string {
    return harmonyV12String(this.getUIContext().getHostContext(), 'v168_provider_share_' + key, ...args);
  }

  private displayedLink(): string {
    return this.view().kind === 'login' ? AppServices.instance.providerShareLinks.link ?? '' : this.view().link;
  }

  private async copy(): Promise<void> {
    const link = this.displayedLink(), sequence = AppServices.instance.providerShareLinks.sequence;
    if (!link) return;
    try {
      await pasteboard.getSystemPasteboard().setData(pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, link));
      if (this.alive && sequence === AppServices.instance.providerShareLinks.sequence && link === this.displayedLink()) {
        this.copyNotice = 'v142_share_copied';
      }
    } catch (_) {
      if (this.alive && sequence === AppServices.instance.providerShareLinks.sequence && link === this.displayedLink()) {
        this.copyNotice = 'v142_share_copy_failed';
      }
    }
  }

  private statusText(): string {
    const view = this.view();
    if (view.kind === 'approved') return this.label('approved', view.computer.name);
    if (view.kind === 'pending') return this.label('pending', view.code);
    if (view.kind === 'loading') return harmonyV12String(this.getUIContext().getHostContext(), 'v142_share_loading');
    return this.label(view.kind);
  }

  private close(): void { this.store.stop(); router.back(); }

  onBackPress(): boolean { this.store.stop(); return false; }

  @Builder
  private intro() {
    Text(this.label('heading', this.view().owner, this.view().provider)).fontSize(UI_FONT_TITLE_S)
      .fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary'))
    Text(this.label('body', this.view().computer.name)).fontSize(UI_FONT_BODY).fontColor($r('app.color.text_secondary'))
    Text(this.label('note')).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
    UiActionButton({ label: this.view().kind === 'accepting' ? $r('app.string.v142_share_loading') : $r('app.string.v168_provider_share_accept'),
      kind: UiActionKind.Primary,
      actionEnabled: this.view().kind === 'preview', onAction: (): void => this.store.accept() })
  }

  @Builder
  private actions() {
    if (['failed', 'offline', 'update'].includes(this.view().kind)) {
      UiActionButton({ label: $r('app.string.v142_share_retry'), kind: UiActionKind.Primary,
        onAction: (): void => { this.copyNotice = ''; void this.store.retry(); } })
    } else if (this.view().kind !== 'loading' && this.view().kind !== 'login') {
      UiActionButton({ label: $r('app.string.v142_share_back'), onAction: (): void => this.close() })
    }
    if (['login', 'failed', 'offline', 'update'].includes(this.view().kind) && this.displayedLink()) {
      UiActionButton({ label: $r('app.string.v142_share_copy_link'), onAction: (): void => { void this.copy(); } })
      if (this.copyNotice) {
        Text(harmonyV12String(this.getUIContext().getHostContext(), this.copyNotice))
          .fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
      }
    }
  }

  build() {
    Column() {
      Row({ space: UI_SPACE_INLINE }) {
        UiIconButton({ glyph: $r('sys.symbol.chevron_left'), label: $r('app.string.v142_share_back'),
          onAction: (): void => this.close() })
        Text($r('app.string.v168_provider_share_title')).fontSize(UI_FONT_TITLE_S).fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary')).layoutWeight(1)
      }.width('100%').constraintSize({ minHeight: UI_TOUCH_TARGET_MIN }).padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE })
      Scroll() {
        Column({ space: UI_SPACE_GROUP }) {
          if (this.view().kind === 'preview' || this.view().kind === 'accepting') {
            this.intro()
          } else if (this.view().kind === 'choose') {
            UiListGroup({ heading: this.label('choose'), outlined: true }) {
              ForEach(this.view().computers, (computer: ShareComputer) => {
                UiListRow({ label: computer.name, onRowClick: (): void => this.store.select(computer) })
              }, (computer: ShareComputer): string => computer.id)
            }
          } else {
            Text(this.statusText()).fontSize(UI_FONT_BODY).fontColor($r('app.color.text_secondary'))
            this.actions()
          }
        }.width('100%').alignItems(HorizontalAlign.Start).padding(UI_SPACE_PAGE)
      }.width('100%').layoutWeight(1).align(Alignment.Top)
    }.width('100%').height('100%').backgroundColor($r('app.color.bg_page'))
  }
}
