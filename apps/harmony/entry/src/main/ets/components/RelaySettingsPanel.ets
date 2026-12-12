import { UiListGroup, UiListRow } from './common/UiList';
import { relayJoinView, relayJoinErrorKey, relayJoinCanRetry } from '../core/device-link/RelayJoinPresentation';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { RelayAccountDirectory, RelayAccountOffer } from '../core/device-link/RelayAccountDirectory';
import { AppServices } from '../core/AppServices';
import { AppConfig } from '../AppConfig';
import { AgentNetRejection, RelayRoute } from '../core/device-link/RelayRoute';
import { RelayEnrollment, RelayEnrollmentAccount } from '../core/device-link/RelayEnrollment';
import { parseRelayJoinLink } from '../core/device-link/RelayJoinLink';
import { harmonyV12String } from '../core/HarmonyStrings';
import { REENROLLMENT_APPROVAL, agentNetRejectionNoticeShown, agentNetRejoinSheetMode } from '../core/device-link/AgentNetRejectionPresentation';
import { UI_FONT_TITLE_S, UI_SPACE_PAGE, UI_TOUCH_TARGET_MIN, uiFontSize } from './UiKit';

const RELAY_SETTINGS_ROW_MIN_HEIGHT = 48;
const RELAY_DIALOG_MAX_WIDTH = 440;

@Component
export struct RelaySettingsPanel {
  @State private sheetOpen: boolean = false;
  private dialogId: number = -1;
  private dialogGeneration: number = 0;
  @State private sheetMode: string = '';
  @State private detailName: string = '';
  @State private detailAddress: string = '';
  @BuilderParam otherSettings: () => void = this.emptyOtherSettings;
  @Prop hostsOtherSettings: boolean = true;

  @Builder
  private emptyOtherSettings() {}
  @State private directoryLoading: boolean = false;
  @State private directoryIssue: boolean = false;
  @State private directoryOpen: boolean = false;
  @State private joined: boolean = false;
  @State private selectedOffer: RelayAccountOffer = new RelayAccountOffer();
  @State private uri: string = '';
  @State private busy: boolean = false;
  @State private code: string = '';
  @State private issue: string = '';
  @State private name: string = '';
  @State private encrypted: boolean = false;
  @State private preferAgentNet: boolean = false;
  @State private canToggle: boolean = false;
  @State private custom: boolean = false;
  @State private offers: RelayAccountOffer[] = [];
  @State private phase: string = '';
  @State private rejectionCode: string = '';
  private presetSeed: string = '';
  private epoch: number = -1;
  private mounted: boolean = false;
  private generation: number = 0;
  private enrollment: RelayEnrollment = new RelayEnrollment();
  private unsubscribe: (() => void) | undefined;
  private unsubscribeRejection: (() => void) | undefined;
  private unsubscribeRejoin: (() => void) | undefined;

  aboutToAppear(): void {
    this.mounted = true;
    this.epoch = AppServices.instance.auth.sessionEpoch;
    const pendingLink = AppServices.instance.takePendingRelayLink();
    this.sync();
    if (pendingLink) this.openLinkSheet(pendingLink);
    void this.loadOffers();
    this.unsubscribe = AppServices.instance.onStatus(() => this.sync());
    const route = RelayRoute.instance;
    this.rejectionCode = route.rejection?.code ?? '';
    this.unsubscribeRejection = route.onRejectionChanged((state: AgentNetRejection | null): void => {
      this.rejectionCode = state?.code ?? '';
    });
    this.unsubscribeRejoin = route.onRejoinRequested((): void => this.openRejoin());
  }
  aboutToDisappear(): void {
    this.closeRelayDialog();
    this.mounted = false;
    this.generation += 1;
    this.unsubscribe?.();
    this.unsubscribeRejection?.();
    this.unsubscribeRejoin?.();
    this.uri = '';
    this.presetSeed = '';
  }
  private label(key: string): string {
    return harmonyV12String(this.getUIContext().getHostContext(), key);
  }
  private sync(): void {
    const route = RelayRoute.instance;
    this.name = route.legacy?.name ?? (route.agentNet ? (route.agentNet.name || this.label('relay_custom')) : this.label('relay_official'));
    this.encrypted = route.agentNet !== undefined;
    this.canToggle = route.canToggleEncryption;
    this.custom = route.custom;
    if (route.issue) this.issue = this.label('relay_load_failed');
  }
  private current(generation: number): void {
    if (!this.mounted || generation !== this.generation || this.epoch !== AppServices.instance.auth.sessionEpoch) {
      throw new Error('RELAY_CANCELLED');
    }
  }
  private directory(generation: number): RelayAccountDirectory {
    return new RelayAccountDirectory(() => AppServices.instance.auth.getAccessToken(), () => this.current(generation),
      () => AppServices.instance.auth.forceRefreshToken());
  }
  private async loadOffers(): Promise<void> {
    if (this.directoryLoading || this.busy) return;
    this.directoryLoading = true;
    this.directoryIssue = false;
    const generation = this.generation;
    try {
      const offers = await this.directory(generation).offers();
      this.current(generation);
      this.offers = offers;
    } catch (_error) {
      if (this.mounted && generation === this.generation) this.directoryIssue = true;
    } finally {
      if (this.mounted) this.directoryLoading = false;
    }
  }
  private async joinOffer(offer: RelayAccountOffer): Promise<void> {
    if (this.busy) return;
    const generation = ++this.generation;
    this.busy = true;
    this.issue = '';
    this.code = '';
    this.phase = 'account_invite';
    try {
      const services = AppServices.instance;
      const deviceId = await services.auth.ensureDeviceId();
      this.current(generation);
      const invite = await this.directory(generation).invite(offer, deviceId, services.getSelfDeviceName() || 'Cindy Harmony');
      this.current(generation);
      this.phase = 'enrollment';
      this.uri = invite.uri;
      this.presetSeed = invite.seed;
      this.busy = false;
      await this.join();
    } catch (_error) {
      if (this.mounted && generation === this.generation) this.reportFailure(_error);
    } finally {
      if (this.mounted && generation === this.generation) this.busy = false;
    }
  }
  private async join(): Promise<void> {
    if (this.busy || !this.uri.trim()) return;
    const uri = this.uri;
    if (parseRelayJoinLink(uri) === null) {
      this.issue = this.label('relay_invalid');
      return;
    }
    const services = AppServices.instance;
    const generation = ++this.generation;
    this.phase = 'enrollment';
    this.busy = true;
    this.issue = '';
    this.code = '';
    try {
      const account = new RelayEnrollmentAccount();
      account.realm = AppConfig.region;
      account.accountId = services.auth.cacheAccountId;
      account.deviceId = await services.auth.ensureDeviceId();
      account.deviceName = services.getSelfDeviceName() || 'Cindy Harmony';
      this.current(generation);
      await this.enrollment.join(uri, account, () => this.current(generation), (code: string) => {
        this.current(generation);
        this.uri = '';
        this.presetSeed = '';
        this.code = code;
      }, this.preferAgentNet, this.presetSeed);
      this.current(generation);
      this.phase = 'activation';
      await services.activateRelay(true);
      this.current(generation);
      this.joined = true;
      this.uri = '';
      this.code = '';
      this.sync();
    } catch (error) {
      if (this.mounted && this.epoch === services.auth.sessionEpoch && generation === this.generation) {
        this.reportFailure(error);
      }
    } finally {
      if (generation === this.generation && this.mounted) this.busy = false;
    }
  }
  private reportFailure(error: Object): void {
    const message = error instanceof Error ? error.message : '';
    const safe = /^[A-Z][A-Z0-9_]{2,100}$/.test(message) ? message : (error instanceof Error ? error.name : 'UNKNOWN');
    hilog.warn(0, 'CindyRelay', 'join stage=%{public}s code=%{public}s', this.phase, safe);
    this.issue = this.label(safe === REENROLLMENT_APPROVAL ? 'relay_reenrollment' : relayJoinErrorKey(safe, this.sheetMode === 'offer'));
  }
  private cancel(): void {
    this.generation += 1;
    this.busy = false;
    this.uri = '';
    this.presetSeed = '';
    this.code = '';
    this.issue = '';
    // A consumed code is never retried automatically; credentials already saved remain account scoped.
  }
  private async encryption(enabled: boolean): Promise<void> {
    if (this.busy || !this.canToggle) return;
    const generation = ++this.generation;
    this.busy = true;
    this.issue = '';
    try {
      await RelayRoute.instance.setEncryption(AppServices.instance.auth.cacheAccountId, enabled);
      this.current(generation);
      await AppServices.instance.activateRelay(true);
      this.current(generation);
      this.sync();
    } catch (_error) {
      if (this.mounted && generation === this.generation) this.issue = this.label('relay_switch_failed');
    } finally {
      if (this.mounted && generation === this.generation) this.busy = false;
    }
  }
  private async official(): Promise<void> {
    if (this.busy) return;
    const generation = ++this.generation;
    this.busy = true;
    this.issue = '';
    try {
      await AppServices.instance.useOfficialRelay();
      this.current(generation);
      this.sync();
    } catch (_error) {
      if (this.mounted) this.issue = this.label('relay_switch_failed');
    } finally {
      if (this.mounted) this.busy = false;
    }
  }

  private openLinkSheet(uri: string = ''): void {
    if (this.busy || this.sheetOpen) return;
    this.issue = '';
    this.sheetMode = 'link';
    this.uri = uri;
    void this.openRelayDialog();
  }

  private openOfferSheet(offer: RelayAccountOffer): void {
    if (this.busy || this.sheetOpen) return;
    this.issue = '';
    this.sheetMode = 'offer';
    this.selectedOffer = offer;
    void this.openRelayDialog();
  }

  private openCurrentSheet(): void {
    if (this.busy || this.sheetOpen) return;
    this.issue = '';
    this.sheetMode = 'current';
    this.detailName = this.currentRelayName();
    this.detailAddress = RelayRoute.instance.apiBase;
    void this.openRelayDialog();
  }

  private rejectionShown(): boolean {
    return agentNetRejectionNoticeShown(this.rejectionCode);
  }

  private rejoinOffer(): RelayAccountOffer | undefined {
    const route = RelayRoute.instance;
    const relayId = route.agentNet?.relayId ?? route.legacy?.relayId ?? '';
    if (!relayId) return undefined;
    return this.offers.find((offer: RelayAccountOffer): boolean => offer.relayId === relayId);
  }

  private openRejoin(): void {
    const offer = this.rejoinOffer();
    const mode = agentNetRejoinSheetMode(this.sheetOpen ? this.sheetMode : '', offer !== undefined);
    if (!this.sheetOpen) {
      if (mode === 'offer' && offer !== undefined) this.openOfferSheet(offer);
      else this.openLinkSheet();
      return;
    }
    if (this.busy || mode === this.sheetMode) return;
    this.issue = '';
    if (mode === 'offer' && offer !== undefined) this.selectedOffer = offer;
    else this.uri = '';
    this.sheetMode = mode;
  }

  private finishSheet(): void {
    if (!this.sheetMode) return;
    this.cancel();
    this.joined = false;
    this.sheetMode = '';
    this.selectedOffer = new RelayAccountOffer();
    this.detailAddress = '';
    this.detailName = '';
    this.sheetOpen = false;
    this.sync();
  }

  private async openRelayDialog(): Promise<void> {
    this.sheetOpen = true;
    const generation = ++this.dialogGeneration;
    const prompt = this.getUIContext().getPromptAction();
    try {
      const id = await prompt.openCustomDialog({
        builder: () => { this.relayDialog() },
        alignment: DialogAlignment.Center,
        autoCancel: false,
        onWillDismiss: (action: DismissDialogAction): void => {
          this.dialogId = -1;
          this.dialogGeneration += 1;
          this.finishSheet();
          action.dismiss();
        },
      });
      if (this.mounted && this.sheetOpen && generation === this.dialogGeneration) this.dialogId = id;
      else prompt.closeCustomDialog(id);
    } catch (_) {
      if (generation === this.dialogGeneration) this.finishSheet();
    }
  }

  private closeRelayDialog(): void {
    const id = this.dialogId;
    this.dialogId = -1;
    this.dialogGeneration += 1;
    this.finishSheet();
    if (id >= 0) this.getUIContext().getPromptAction().closeCustomDialog(id);
  }

  private submitSheet(): void {
    if (!this.sheetOpen || this.busy || this.joined) return;
    if (this.sheetMode === 'offer') void this.joinOffer(this.selectedOffer);
    else if (this.sheetMode === 'link') void this.join();
  }

  private currentRelayName(): string {
    const route = RelayRoute.instance;
    const relayId = route.legacy?.relayId ?? route.agentNet?.relayId;
    // Older memberships can store the relay's generic default name.
    if (this.name && this.name !== '我的中转' && this.name !== this.label('relay_custom')) return this.name;
    const matching = this.offers.find((offer: RelayAccountOffer): boolean =>
      (relayId ? offer.relayId === relayId :
        offer.baseUrl.replace(/\/+$/, '') === route.apiBase.replace(/\/+$/, '')));
    return matching?.ownerDeviceName || route.apiBase;
  }

  @Builder
  private settingsDivider() {
    Divider().color($r('app.color.border')).margin({ left: 16 })
  }

  @Builder
  private rejectionNotice(withAction: boolean, inset: number) {
    Row({ space: 8 }) {
      SymbolGlyph($r('sys.symbol.exclamationmark_triangle')).fontSize(uiFontSize(16))
        .fontColor([$r('app.color.warn')]).flexShrink(0)
      Text(this.label(this.rejectionCode === REENROLLMENT_APPROVAL ? 'relay_reenrollment' : 'relay_agent_net_rejected')).fontSize(uiFontSize(13)).fontColor($r('app.color.text_primary'))
        .layoutWeight(1)
      if (withAction) {
        Button(this.label('relay_rejoin')).buttonStyle(ButtonStyleMode.TEXTUAL)
          .fontSize(uiFontSize(14)).fontWeight(FontWeight.Medium)
          .constraintSize({ minHeight: UI_TOUCH_TARGET_MIN }).padding({ left: 8, right: 8 }).flexShrink(0)
          .enabled(!this.busy)
          .onClick(() => { RelayRoute.instance.rejoin(); })
      }
    }
    .width('100%')
    .constraintSize({ minHeight: UI_TOUCH_TARGET_MIN })
    .padding({ left: inset, right: withAction ? 4 : inset, top: 4, bottom: 4 })
  }

  @Builder
  settingsBody() {
    Column({ space: 20 }) {
      UiListGroup({ outlined: true, heading: this.label('relay_service'), footer: this.label(this.encrypted ? 'relay_encrypted' : 'relay_boundary') }) {
        if (this.rejectionShown()) {
          this.rejectionNotice(true, 16)
          this.settingsDivider()
        }
        if (this.custom) {
          UiListRow({ label: $r('app.string.settings_audit_relay_current'), rowMinHeight: RELAY_SETTINGS_ROW_MIN_HEIGHT, value: this.currentRelayName(),
            showChevron: true, onRowClick: () => this.openCurrentSheet() })
        } else {
          UiListRow({ label: $r('app.string.settings_audit_relay_current'), rowMinHeight: RELAY_SETTINGS_ROW_MIN_HEIGHT, value: this.name })
        }
        if (this.custom || RelayRoute.instance.issue) {
          this.settingsDivider()
          UiListRow({ label: this.label('relay_switch_official'), rowEnabled: !this.busy,
            rowMinHeight: RELAY_SETTINGS_ROW_MIN_HEIGHT, showUnselectedIndicator: true,
            onRowClick: () => void this.official() })
          if (this.issue && !this.sheetOpen) {
            Text(this.issue).fontSize(uiFontSize(13)).fontColor($r('app.color.danger')).padding(16)
          }
        }
        if (!this.custom) {
          ForEach(this.offers, (offer: RelayAccountOffer) => {
            this.settingsDivider()
            UiListRow({ label: offer.name, value: offer.ownerDeviceName, showChevron: true,
              onRowClick: () => this.openOfferSheet(offer) })
          }, (offer: RelayAccountOffer) => offer.ownerDeviceId)
          if (this.offers.length === 0) {
            this.settingsDivider()
            UiListRow({ label: this.label('relay_custom'), value: this.directoryLoading ? this.label('relay_loading') : this.label('relay_retry'),
              showChevron: true, onRowClick: () => { this.directoryOpen = true; void this.loadOffers(); } })
          }
          if (this.directoryIssue) {
            Text(this.label('relay_directory_failed')).fontSize(uiFontSize(13)).fontColor($r('app.color.danger')).padding(16).width('100%')
          } else if (this.directoryOpen && !this.directoryLoading && this.offers.length === 0) {
            Text(this.label('relay_directory_empty')).fontSize(uiFontSize(13)).fontColor($r('app.color.text_secondary')).padding(16).width('100%')
          }
          this.settingsDivider()
          UiListRow({ label: this.label('relay_share_join'), showChevron: true,
            onRowClick: () => this.openLinkSheet() })
        }
      }
      if (this.custom || this.hostsOtherSettings) {
        UiListGroup({ outlined: true, heading: $r('app.string.settings_other_group') }) {
          if (this.custom) {
            Row({ space: 12 }) {
              Column({ space: 4 }) {
                Text(this.label('relay_enable_encryption')).fontSize(uiFontSize(14)).fontColor($r('app.color.text_primary'))
                Text(this.label('relay_encryption_note')).fontSize(uiFontSize(12)).fontColor($r('app.color.text_secondary'))
              }.layoutWeight(1).alignItems(HorizontalAlign.Start)
              Toggle({ type: ToggleType.Switch, isOn: this.encrypted }).enabled(this.canToggle && !this.busy)
                .accessibilityText(this.label('relay_enable_encryption'))
                .onChange((enabled: boolean) => { if (enabled !== this.encrypted) void this.encryption(enabled); })
            }.width('100%').constraintSize({ minHeight: 52 }).padding({ left: 16, right: 12, top: 8, bottom: 8 })
            if (this.hostsOtherSettings) this.settingsDivider()
          }
          if (this.hostsOtherSettings) this.otherSettings()
        }
      }
    }.width('100%').alignItems(HorizontalAlign.Start)
  }

  private sheetView(): string {
    return relayJoinView(this.busy, this.joined, this.issue.length > 0);
  }

  @Builder
  private relayDialog() {
    Column({ space: 12 }) {
      Text(this.sheetView() === 'joined' ? $r('app.string.relay_joined')
        : this.sheetMode === 'current' ? $r('app.string.settings_audit_relay_current')
        : this.sheetMode === 'link' ? $r('app.string.relay_share_join') : $r('app.string.relay_join_title'))
        .fontSize(UI_FONT_TITLE_S).fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary')).width('100%').textAlign(TextAlign.Center)
      if (this.rejectionShown() && this.sheetView() !== 'joined') {
        if (this.sheetMode === 'current') {
          this.rejectionNotice(true, 0)
        } else {
          this.rejectionNotice(false, 0)
        }
      }
      if (this.sheetMode === 'current' || (this.sheetMode === 'offer' && this.sheetView() !== 'joined')) {
        Column({ space: 4 }) {
          Text(this.sheetMode === 'current' ? this.detailName
            : (this.selectedOffer.ownerDeviceName || this.selectedOffer.name))
            .fontSize(uiFontSize(16)).fontColor($r('app.color.text_primary')).textAlign(TextAlign.Center)
          if (this.sheetMode !== 'current' || this.detailAddress !== this.detailName) {
            Text(this.sheetMode === 'current' ? this.detailAddress : this.selectedOffer.baseUrl)
              .fontSize(uiFontSize(14)).fontColor($r('app.color.text_secondary')).textAlign(TextAlign.Center)
              .wordBreak(WordBreak.BREAK_ALL)
          }
        }.width('100%').alignItems(HorizontalAlign.Center)
      }
      if (this.sheetMode !== 'current') {
        if (this.sheetView() === 'waiting') {
          Row({ space: 12 }) {
            LoadingProgress().width(28).height(28)
            Text(this.label('relay_account_waiting')).fontColor($r('app.color.text_secondary'))
              .textAlign(TextAlign.Center).flexShrink(1)
          }.width('100%').justifyContent(FlexAlign.Center)
          if (this.code) {
            Text(this.code).fontSize(uiFontSize(28)).fontColor($r('app.color.text_primary')).width('100%').textAlign(TextAlign.Center)
          }
        } else if (this.sheetView() === 'joined') {
          Text(this.label('relay_joined_note')).fontColor($r('app.color.text_secondary')).width('100%').textAlign(TextAlign.Center)
        } else {
          if (this.sheetView() === 'failed') {
            Text(this.issue).fontColor($r('app.color.danger')).width('100%').textAlign(TextAlign.Center)
          } else {
            Text($r('app.string.settings_audit_relay_join_hint')).fontColor($r('app.color.text_secondary')).width('100%').textAlign(TextAlign.Center)
          }
          if (this.sheetMode === 'link') {
            TextArea({ text: this.uri, placeholder: this.label('relay_link') }).width('100%').height(92).maxLength(2048)
              .onChange((value: string) => { this.uri = value; this.presetSeed = ''; this.issue = ''; })
          }
        }
      }
      Row({ space: 8 }) {
        if (this.sheetMode === 'current' || this.sheetView() === 'joined') {
          Button($r('app.string.relay_done')).buttonStyle(ButtonStyleMode.EMPHASIZED)
            .width('100%').constraintSize({ minHeight: 44 }).onClick(() => this.closeRelayDialog())
        } else if (this.sheetView() === 'waiting') {
          Button($r('app.string.relay_cancel')).buttonStyle(ButtonStyleMode.NORMAL)
            .width('100%').constraintSize({ minHeight: 44 }).onClick(() => this.closeRelayDialog())
        } else {
          Button(this.sheetView() === 'failed' ? $r('app.string.v131_close') : $r('app.string.v131_cancel'))
            .buttonStyle(ButtonStyleMode.NORMAL).layoutWeight(1).constraintSize({ minHeight: 44 })
            .onClick(() => this.closeRelayDialog())
          Button(this.sheetView() === 'failed' ? $r('app.string.relay_retry') : $r('app.string.relay_submit'))
            .buttonStyle(ButtonStyleMode.EMPHASIZED).layoutWeight(1).constraintSize({ minHeight: 44 })
            .enabled(relayJoinCanRetry(this.sheetMode === 'offer', this.uri))
            .onClick(() => this.submitSheet())
        }
      }.width('100%').justifyContent(FlexAlign.Center)
    }
    .width('100%').constraintSize({ maxWidth: RELAY_DIALOG_MAX_WIDTH })
    .alignItems(HorizontalAlign.Center).padding(UI_SPACE_PAGE)
  }

  build() {
    this.settingsBody()
  }
}
