import { stackPageTransition } from '../components/common/StackPageTransition';
import { UiWindowPaneSheet, uiWindowPaneSheetOptions } from '../components/common/UiWindowPaneSheet';
import { coldStartup, STARTUP_PHASE } from '../components/common/StartupSplash';
import { HANDOFF_PANEL_CURVE, HANDOFF_PANEL_OFFSET, UI_MOTION_FEEDBACK_MS, UI_MOTION_HANDOFF_PANEL_MS } from '../components/common/UiSurfaceTokens';
import { handoffCurve, LoginBrandPhase, LoginBrandStage } from '../components/auth/LoginBrandStage';
import { LoginSurface, LoginViewport, resolveLoginSurface } from '../components/auth/LoginStage';
import { harmonyV12String } from '../core/HarmonyStrings';
import { scanBarcode, scanCore } from '@kit.ScanKit';
import { decodeLogin, QrLogin } from '../core/auth/QrLogin';
import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { enterAccount } from '../components/auth/AccountControls';
import { LoginCaptcha } from '../components/auth/LoginCaptcha';
import { uiConfirm, uiConfirmCopy, uiToast } from '../components/common/UiOverlay';
import { LoginFlow, legalLink, loginIdentifier, phoneDigits } from '../core/auth/LoginFlow';
import { router } from '@kit.ArkUI';
import { AppServices } from '../core/AppServices';
import { AccountDeletionStatus, AuthApiError, LoginMember, LoginOutcome } from '../core/auth/AuthApi';
import { UI_FONT_BODY, UI_FONT_SECONDARY, UI_RADIUS_CONTAINER, UI_SPACE_INLINE, UI_SPACE_PAGE, UI_SPACE_SECTION, UI_TOUCH_TARGET_MIN, uiFontSize,
  uiLineHeight } from '../components/UiKit';
import { UiActionButton, UiSheetPrimaryButton } from '../components/common/UiActions';
import { GlassListDivider } from '../components/common/GlassListDivider';
import { UiCard, UiListRow } from '../components/common/UiList';

@Entry
@Component
struct LoginPage {
  private coldSplashHandoff(): boolean {
    const params = router.getParams() as Record<string, Object> | undefined;
    return params?.['coldSplash'] === true;
  }

  pageTransition() {
    if (this.coldSplashHandoff()) {
      PageTransitionEnter({ type: RouteType.Push, duration: 0 }).opacity(1)
    }
    stackPageTransition((router.getParams() as Record<string, Object>)?.['addingAccount'] === true)
  }

  private handoff: boolean = false;
  @StorageProp(STARTUP_PHASE) private splashPhase: string = 'done';
  @State private viewportWidth: number = LoginViewport.width;
  @State private viewportHeight: number = LoginViewport.height;
  @State private panelOpacity: number = 1;
  @State private panelLift: number = 0;
  @State contact: string = '';
  @State code: string = '';
  @State codeSent: boolean = false;
  @State private kind: string = '';
  @State private accepted: boolean = false;
  @State private challengeOpen: boolean = false;
  @State private previous: LoginOutcome = new LoginOutcome();
  private flow: LoginFlow = new LoginFlow();
  private resolveCaptcha?: (value: string) => void;
  private active: boolean = false;
  private adding: boolean = false;
  private activating: boolean = false;
  @State private waiting: string = '';
  private qr?: QrLogin;
  private unsubscribe?: () => void;
  private primary: string = '';
  @State submitting: boolean = false;
  @State error: string = '';
  @State countdown: number = 0;
  @State accountDeletionStatus: AccountDeletionStatus | null = null;
  private timer: number = -1;
  private deletionPollTimer: number = -1;
  private deletionPollInFlight: boolean = false;

  aboutToAppear(): void {
    this.handoff = this.coldSplashHandoff();
    if (this.handoff) {
      this.panelOpacity = 0;
      this.panelLift = coldStartup.reduced ? 0 : HANDOFF_PANEL_OFFSET;
    }
    this.active = true;
    this.adding = AppServices.instance.auth.isLoggedIn;
    this.unsubscribe = AppServices.instance.onDeepLink(() => this.openLoginLink());
    void this.loadMethods().then(() => this.openLoginLink());
    void this.refreshAccountDeletionStatus();
    this.deletionPollTimer = setInterval(() => void this.refreshAccountDeletionStatus(), 30000);
  }

  onPageShow(): void {
    const services = AppServices.instance;
    if (services.providerShareLinks.takePresentation(services.providerShareOwner)) {
      void router.pushUrl({ url: 'pages/ProviderShareInvitationPage' });
    }
  }

  aboutToDisappear(): void {
    this.active = false;
    this.unsubscribe?.();
    this.qr?.cancel();
    this.endChallenge('');
    if (this.timer >= 0) {
      clearInterval(this.timer);
      this.timer = -1;
    }
    if (this.deletionPollTimer >= 0) {
      clearInterval(this.deletionPollTimer);
      this.deletionPollTimer = -1;
    }
  }

  private async refreshAccountDeletionStatus(): Promise<void> {
    const auth = AppServices.instance.auth;
    if (auth.isLoggedIn || auth.deletionReceipt.length === 0) {
      this.accountDeletionStatus = null;
      if (auth.deletionReceipt.length === 0 && this.deletionPollTimer >= 0) {
        clearInterval(this.deletionPollTimer);
        this.deletionPollTimer = -1;
      }
      return;
    }
    if (this.deletionPollInFlight) return;
    this.deletionPollInFlight = true;
    try {
      const status = await auth.getAccountDeletionStatus();
      if (status === null) return;
      if (status.status === 'cancelled') {
        await auth.clearAccountDeletionReceipt();
        this.accountDeletionStatus = null;
        return;
      }
      this.accountDeletionStatus = status;
      if (status.status === 'completed' && this.deletionPollTimer >= 0) {
        clearInterval(this.deletionPollTimer);
        this.deletionPollTimer = -1;
      }
    } catch (e) {
      if (e instanceof AuthApiError && e.code === 'ACCOUNT_DELETION_RECEIPT_INVALID') {
        await auth.clearAccountDeletionReceipt();
        this.accountDeletionStatus = null;
      }
    } finally {
      this.deletionPollInFlight = false;
    }
  }

  private accountDeletionStatusTitle(): string {
    const status = this.accountDeletionStatus?.status;
    if (status === 'processing') return '账号注销处理中';
    if (status === 'completed') return '账号已注销';
    return '账号注销待处理';
  }

  private accountDeletionStatusDetail(): string {
    const status = this.accountDeletionStatus;
    if (status === null) return '';
    if (status.status === 'processing') return '账号正在处理注销请求，请稍候。';
    if (status.status === 'completed') return '账号注销已完成。';
    const date = status.deleteAfter.length > 0 ? `（预计 ${status.deleteAfter.slice(0, 10)}）` : '';
    return `账号将在等待期结束后永久删除；等待期间重新登录可撤销${date}。`;
  }

  private dismissAccountDeletionStatus(): void {
    void AppServices.instance.auth.clearAccountDeletionReceipt().then(() => {
      this.accountDeletionStatus = null;
    });
  }


  onBackPress(): boolean {
    if (this.activating) return true;
    if (this.waiting) { this.qr?.cancel(); return true; }
    if (this.challengeOpen) {
      this.endChallenge('');
      return true;
    }
    if (!this.submitting && (this.codeSent || this.previous.status)) {
      this.goBack();
      return true;
    }
    return false;
  }

  private goBack(): void {
    clearInterval(this.timer);
    this.timer = -1;
    this.countdown = 0;
    this.error = '';
    this.code = '';
    if (this.codeSent) {
      this.codeSent = false;
      return;
    }
    this.previous = new LoginOutcome();
    this.kind = this.primary;
    this.contact = '';
    this.flow.reset();
  }

  private async loadMethods(): Promise<void> {
    this.submitting = true;
    this.error = '';
    try {
      this.primary = await this.flow.initialize();
      this.kind = this.primary;
      if (!this.kind) this.error = harmonyV12String(getContext(this), 'v160_login_unavailable');
    } catch (_) {
      this.error = harmonyV12String(getContext(this), 'v160_login_network');
    } finally { this.submitting = false; }
  }

  private openLegal(privacy: boolean): void {
    const context = getContext(this) as common.UIAbilityContext;
    context.startAbility({ action: 'ohos.want.action.viewData', uri: legalLink(privacy) }).catch(() => {
      uiToast(this.getUIContext(), harmonyV12String(getContext(this), 'v160_login_link'));
    });
  }

  private accept(value: boolean): void {
    this.accepted = value;
    if (value) {
      try {
        const store = preferences.getPreferencesSync(getContext(this), { name: 'privacy_consent' });
        store.putSync('accepted', true);
        void store.flush().catch((): void => {});
      } catch (_) {}
    }
  }

  private challenge(): Promise<string> {
    return new Promise<string>((resolve) => {
      this.resolveCaptcha = resolve;
      this.challengeOpen = true;
    });
  }

  private endChallenge(value: string): void {
    this.challengeOpen = false;
    const resolve = this.resolveCaptcha;
    this.resolveCaptcha = undefined;
    resolve?.(value);
  }

  private showFailure(error: Object): void {
    const code = error instanceof AuthApiError ? error.code : '';
    if (code === 'ACCOUNT_DELETION_PENDING') this.error = harmonyV12String(getContext(this), 'v160_login_pending');
    else if (code === 'ACCOUNT_DELETION_PROCESSING') this.error = harmonyV12String(getContext(this), 'v160_login_processing');
    else if (code === 'RATE_LIMITED' || code === 'HTTP_429') this.error = harmonyV12String(getContext(this), 'v160_login_rate');
    else if (code === 'EMAIL_UNAVAILABLE') this.error = harmonyV12String(getContext(this), 'v160_login_email');
    else if (code.startsWith('CAPTCHA_')) this.error = harmonyV12String(getContext(this), 'v160_login_challenge');
    else if (code.includes('CODE') || code === 'HTTP_400') this.error = harmonyV12String(getContext(this), 'v160_login_expired');
    else this.error = harmonyV12String(getContext(this), 'v160_login_failed');
  }

  private async sendCode(): Promise<void> {
    const identifier = loginIdentifier(this.kind, this.contact);
    if (!identifier || this.submitting || (this.codeSent && this.countdown > 0)) return;
    this.submitting = true;
    this.error = '';
    const epoch = AppServices.instance.auth.sessionEpoch;
    const current = (): boolean => this.active && epoch === AppServices.instance.auth.sessionEpoch;
    try {
      if (!this.accepted) {
        const agree = await uiConfirm(this.getUIContext(), uiConfirmCopy(harmonyV12String(getContext(this), 'v160_login_legal'),
          harmonyV12String(getContext(this), 'v160_login_read'), harmonyV12String(getContext(this), 'v160_login_agree'), harmonyV12String(getContext(this), 'v160_login_cancel')));
        if (!agree || !current()) return;
        this.accept(true);
      }
      if (this.previous.status === 'binding_required') await this.flow.binding(this.previous, identifier);
      else if (!await this.flow.send(this.kind, identifier, !this.codeSent, () => this.challenge(), current)) return;
      if (!current()) return;
      this.codeSent = true;
      this.code = '';
      this.countdown = 60;
      const until = Date.now() + 60000;
      clearInterval(this.timer);
      this.timer = setInterval(() => {
        this.countdown = Math.max(0, Math.ceil((until - Date.now()) / 1000));
        if (!this.countdown) clearInterval(this.timer);
      }, 1000);
    } catch (error) {
      if (current()) this.showFailure(error as Error);
    } finally { this.submitting = false; }
  }

  private async submitCode(selected: string = ''): Promise<void> {
    if (this.submitting) return;
    this.submitting = true;
    this.error = '';
    const auth = AppServices.instance.auth;
    const epoch = auth.sessionEpoch;
    try {
      const next = await this.flow.submit(this.previous, this.kind, loginIdentifier(this.kind, this.contact),
        this.code, await auth.ensureDeviceId(), selected);
      if (!this.active) return;
      if (epoch !== auth.sessionEpoch) {
        this.error = harmonyV12String(getContext(this), 'v160_login_changed');
        return;
      }
      await this.completeLogin(next, epoch);
    } catch (error) {
      this.showFailure(error as Error);
    } finally {
      this.activating = false;
      this.submitting = false;
    }
  }

  private async completeLogin(next: LoginOutcome, epoch: number): Promise<void> {
    const auth = AppServices.instance.auth;
      if (next.status === 'ok') {
        this.activating = true;
        await auth.acceptLogin(next, epoch);
        const entered = auth.sessionEpoch;
        if (next.newAccount) await AppServices.instance.onboarding.markEligible(next.membershipId);
        await enterAccount(entered);
      } else if (['select_account', 'signup_required', 'binding_required'].includes(next.status)) {
        this.previous = next;
        this.code = '';
        this.codeSent = false;
        if (next.status === 'binding_required') {
          this.contact = '';
          this.kind = next.bindType;
        }
      } else this.error = harmonyV12String(getContext(this), 'v160_login_unsupported');
  }

  private openLoginLink(): void {
    if (this.submitting || !this.active) return;
    const link = AppServices.instance.takeLoginUri();
    if (link) void this.scan(link);
  }

  private async scan(link: string = ''): Promise<void> {
    if (this.submitting || this.previous.status || this.codeSent) return;
    this.submitting = true;
    this.error = '';
    const app = AppServices.instance;
    const epoch = app.auth.sessionEpoch;
    const current = (): boolean => this.active && epoch === app.auth.sessionEpoch;
    try {
      if (!this.accepted || link) {
        if (!await uiConfirm(this.getUIContext(), uiConfirmCopy(harmonyV12String(getContext(this), 'v160_login_qr'),
          harmonyV12String(getContext(this), 'v160_login_qr_consent'), harmonyV12String(getContext(this), 'v160_login_agree'), harmonyV12String(getContext(this), 'v160_login_cancel'))) || !current()) return;
        this.accept(true);
      }
      let raw = link;
      if (!raw) {
        const result = await scanBarcode.startScanForResult(getContext(this) as common.UIAbilityContext,
          { scanTypes: [scanCore.ScanType.QR_CODE], enableMultiMode: false, enableAlbum: false });
        raw = result.originalValue;
      }
      if (!current()) return;
      const row = decodeLogin(raw);
      if (!row) throw new Error('INVALID_QR_LOGIN');
      this.waiting = row.n || harmonyV12String(getContext(this), 'v160_login_computer');
      this.qr = new QrLogin();
      const next = await this.qr.run(row, await app.auth.ensureDeviceId(), app.getSelfDeviceName(), current);
      if (next && current()) await this.completeLogin(next, epoch);
    } catch (error) {
      const code = error instanceof AuthApiError ? error.code : (error as Error).message;
      if (current()) this.error = code === 'QR_LOGIN_EXPIRED' ? harmonyV12String(getContext(this), 'v160_login_qr_expired') :
        code === 'REGION_MISMATCH' ? harmonyV12String(getContext(this), 'v160_login_qr_region') :
        code === 'QR_LOGIN_DENIED' ? harmonyV12String(getContext(this), 'v160_login_qr_denied') : harmonyV12String(getContext(this), 'v160_login_qr_failed');
    } finally {
      this.activating = false;
      this.waiting = '';
      this.qr = undefined;
      this.submitting = false;
    }
  }

  private surface(): LoginSurface {
    return resolveLoginSurface(this.viewportWidth, this.viewportHeight);
  }

  private playHandoff(): void {
    if (!this.handoff) return;
    const surface = this.surface();
    coldStartup.settle(coldStartup.reduced ? UI_MOTION_FEEDBACK_MS * 2 : surface.handoffMs());
    this.getUIContext().animateTo({
      duration: coldStartup.reduced ? UI_MOTION_FEEDBACK_MS : UI_MOTION_HANDOFF_PANEL_MS,
      delay: coldStartup.reduced ? UI_MOTION_FEEDBACK_MS : surface.panelDelayMs(),
      curve: handoffCurve(HANDOFF_PANEL_CURVE),
    }, () => {
      this.panelOpacity = 1;
      this.panelLift = 0;
    });
  }

  @Builder
  private captchaOverlay() {
    UiWindowPaneSheet({ heading: harmonyV12String(getContext(this), 'v160_login_verify'),
      onRequestClose: (): void => this.endChallenge(''),
      content: (): void => { this.captchaSheet(); } })
  }

  @Builder
  private captchaSheet() {
    LoginCaptcha({ kind: this.kind, finish: (value: string) => this.endChallenge(value) })
  }

  @Builder
  private deletionNotice() {
    if (this.accountDeletionStatus !== null) {
      Column({ space: 7 }) {
        Text(this.accountDeletionStatusTitle())
          .fontSize(uiFontSize(15))
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
        Text(this.accountDeletionStatusDetail())
          .fontSize(uiFontSize(12))
          .lineHeight(uiLineHeight(17))
          .fontColor($r('app.color.text_secondary'))
        if (this.accountDeletionStatus.status === 'completed') {
          UiActionButton({ label: $r('app.string.acct_devices_list_a11y_close'), onAction: () => this.dismissAccountDeletionStatus() })
        }
      }
      .width('100%')
      .padding(16)
      .backgroundColor($r('app.color.bg_card'))
      .border({ width: 1, color: $r('app.color.border') })
      .borderRadius(UI_RADIUS_CONTAINER)
    }
  }

  @Builder
  private loginPanel() {
    UiCard({ outlined: true }) {
      Column({ space: UI_SPACE_PAGE }) {
        if (this.waiting) {
          Text(harmonyV12String(getContext(this), 'v160_login_qr_wait', this.waiting)).fontSize(UI_FONT_BODY).fontColor($r('app.color.text_primary'))
          UiActionButton({ label: $r('app.string.acct_automations_actions_cancel'), actionEnabled: !this.activating, onAction: () => this.qr?.cancel() })
        } else if (!this.kind) {
          if (this.submitting) {
            LoadingProgress().width(32).height(32)
          } else {
            UiSheetPrimaryButton({ label: $r('app.string.acct_mcpApps_retry'), onAction: () => { void this.loadMethods(); } })
          }
        } else if (this.previous.status === 'select_account') {
          Text($r('app.string.acct_choose')).fontSize(UI_FONT_BODY).fontColor($r('app.color.text_primary')).width('100%')
          Column() {
            ForEach(this.previous.accounts, (row: LoginMember, index: number) => {
              if (index > 0) GlassListDivider({ start: UI_SPACE_PAGE })
              UiListRow({ label: row.displayName || row.email, detail: row.orgName ? row.orgName : undefined, showChevron: true,
                rowEnabled: !this.submitting, onRowClick: () => { void this.submitCode(row.id); } })
            }, (row: LoginMember, index: number): string => index + ':' + JSON.stringify(row))
          }
        } else if (this.previous.status === 'signup_required') {
          Text(harmonyV12String(getContext(this), 'v160_login_signup', this.previous.targetMasked)).fontSize(UI_FONT_BODY).fontColor($r('app.color.text_primary'))
          UiSheetPrimaryButton({ label: $r('app.string.acct_signup'), actionEnabled: !this.submitting, onAction: () => { void this.submitCode(); } })
        } else if (!this.codeSent) {
          if (this.previous.status === 'binding_required') {
            Text(this.kind === 'phone' ? $r('app.string.acct_bind_phone') : $r('app.string.acct_bind_email')).fontSize(UI_FONT_BODY).fontColor($r('app.color.text_primary'))
          }
          TextInput({ placeholder: this.kind === 'phone' ? $r('app.string.acct_phone') : $r('app.string.acct_email'), text: this.contact })
            .type(this.kind === 'phone' ? InputType.PhoneNumber : InputType.Email).enabled(!this.submitting).height(UI_TOUCH_TARGET_MIN)
            .onChange((v: string) => { this.contact = this.kind === 'phone' ? phoneDigits(v) : v; })
          UiSheetPrimaryButton({ label: $r('app.string.acct_send'), actionEnabled: !this.submitting && !!loginIdentifier(this.kind, this.contact),
            onAction: () => { void this.sendCode(); } })
          Row() {
            Checkbox().select(this.accepted).onChange((v: boolean) => this.accept(v))
            Text() {
              Span(harmonyV12String(getContext(this), 'v160_login_consent'))
              Span(harmonyV12String(getContext(this), 'v160_login_terms')).fontColor($r('sys.color.ohos_id_color_emphasize')).onClick(() => this.openLegal(false))
              Span(harmonyV12String(getContext(this), 'v160_login_and'))
              Span(harmonyV12String(getContext(this), 'v160_login_privacy')).fontColor($r('sys.color.ohos_id_color_emphasize')).onClick(() => this.openLegal(true))
            }.fontSize(uiFontSize(13)).fontColor($r('app.color.text_secondary')).layoutWeight(1)
          }.enabled(!this.submitting)
        } else {
          Text(harmonyV12String(getContext(this), 'v160_login_sent', this.contact)).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
          Row({ space: UI_SPACE_INLINE }) {
            TextInput({ placeholder: $r('app.string.acct_common_settings_contactChange_codePlaceholder'), text: this.code }).type(InputType.Number).maxLength(6)
              .enabled(!this.submitting).onChange((v: string) => { this.code = v.replace(/\D/g, ''); }).layoutWeight(1).height(UI_TOUCH_TARGET_MIN)
            UiActionButton({ label: this.countdown ? this.countdown + 's' : $r('app.string.acct_resend'),
              actionEnabled: !this.submitting && !this.countdown, onAction: () => { void this.sendCode(); } })
          }
          UiSheetPrimaryButton({ label: this.previous.status === 'binding_required' ? $r('app.string.acct_bind') : $r('app.string.acct_login'),
            actionEnabled: !this.submitting && this.code.length === 6, onAction: () => { void this.submitCode(); } })
        }
        if (!this.waiting && !this.previous.status && !this.codeSent && canIUse('SystemCapability.Multimedia.Camera.Core')) {
          UiActionButton({ label: $r('app.string.acct_settings_qrLogin_scanTitle'), actionEnabled: !this.submitting, onAction: () => { void this.scan(); } })
        }
        if (this.error) {
          Text(this.error).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.danger'))
        }
        if (this.codeSent || this.previous.status) {
          UiActionButton({ label: $r('app.string.acct_devices_companionImport_back'), actionEnabled: !this.submitting, onAction: () => this.goBack() })
        } else if (this.adding) {
          UiActionButton({ label: $r('app.string.acct_automations_actions_cancel'), actionEnabled: !this.activating, onAction: () => router.back() })
        }
      }
      .width('100%')
    }
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Column().width('100%').height('100%').backgroundColor($r('app.color.start_window_background'))
        .expandSafeArea([SafeAreaType.SYSTEM, SafeAreaType.CUTOUT], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM, SafeAreaEdge.START, SafeAreaEdge.END])
      Scroll() {
        Stack({ alignContent: Alignment.TopStart }) {
          LoginBrandStage({ viewportWidth: this.viewportWidth, viewportHeight: this.viewportHeight,
            phase: this.handoff ? LoginBrandPhase.Handoff : LoginBrandPhase.Final, reduced: coldStartup.reduced })
            .height(this.viewportHeight)
          Column({ space: UI_SPACE_PAGE }) {
            this.deletionNotice()
            this.loginPanel()
          }
          .width(this.surface().loginWidth())
          .constraintSize({ maxWidth: 540 })
          .margin({ left: this.surface().loginLeft(), top: this.surface().loginTop(), bottom: UI_SPACE_SECTION })
          .opacity(this.panelOpacity)
          .accessibilityLevel(this.splashPhase === 'handoff' ? 'no-hide-descendants' : 'auto')
          .translate({ y: this.panelLift * this.surface().scale })
        }
        .width('100%')
      }
      .width('100%')
      .height('100%')
      .align(Alignment.TopStart)
      .scrollBar(BarState.Off)
      if (this.splashPhase === 'handoff') {
        Column().width('100%').height('100%').hitTestBehavior(HitTestMode.Block)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.start_window_background'))
    .onAreaChange((_old: Area, area: Area) => {
      LoginViewport.update(area);
      this.viewportWidth = LoginViewport.width;
      this.viewportHeight = LoginViewport.height;
    })
    .onAppear(() => this.playHandoff())
    .bindContentCover($$this.challengeOpen, this.captchaOverlay(),
      uiWindowPaneSheetOptions((): void => this.endChallenge('')))
  }
}
