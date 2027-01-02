import { VoiceSettingsGroup } from '../components/VoiceSettingsGroup';
import { NewPermissionGroup } from '../components/NewPermissionGroup';
import { stackPageTransition } from '../components/common/StackPageTransition';
import { AccountAvatar } from '../components/auth/AccountAvatar';
import { UsageDashboardPanel } from '../components/UsageDashboardPanel';
import { DeviceManagementPanel } from '../components/devices/DeviceManagementPanel';
import { GiftCardPanel } from '../components/gift-card/GiftCardPanel';
import { PluginMarketPanel } from '../components/plugin-market/PluginMarketPanel';
import { AppearanceSettings } from '../components/settings/AppearanceSettings';
import { SettingsCustomRow, SettingsNote, SettingsRow, SettingsSection, SettingsTextRow } from '../components/settings/SettingsList';
import { SettingsScaffold } from '../components/settings/SettingsScaffold';
import { UserBubbleEditor } from '../components/auth/UserBubblePanel';
import { uiWindowPaneSheetOptions } from '../components/common/UiWindowPaneSheet';
import { AccountControls } from '../components/auth/AccountControls';
import { legalLink } from '../core/auth/LoginFlow';
import { AppAppearance } from '../core/settings/AppAppearance';
import { LANGUAGE_NAMES, languageIndex } from '../core/settings/LanguageNames';
import { ProviderSharesPanel } from '../components/ProviderSharesPanel';
import { DEFAULT_READING_SIZE, FRIENDLY_STATUS_KEY, READING_SIZE_KEY, readingFont, readingStatusColor } from '../core/settings/ReadingAppearance';
import { UiEmptyState } from '../components/common/UiStatus';
import { uiAccessibleString } from '../components/common/UiAccessibility';
import {
  VOICE_END_CUE_KEY, VOICE_INPUT_ENABLED_KEY, VOICE_SETTING_DEFAULT,
} from '../core/voice/VoiceInputPreferences';
import { UI_FONT_ACTION, UI_FONT_BODY, UI_FONT_CAPTION, UI_FONT_SECONDARY, UI_RADIUS_CONTROL, UI_SPACE_GROUP, UI_SPACE_INLINE,
  UI_SPACE_TIGHT } from '../components/UiKit';
import { FLOATING_GLASS_LEVEL, SETTINGS_AVATAR, SETTINGS_DIVIDER_WIDTH } from '../components/common/UiSurfaceTokens';
import { UiActionButton, UiActionKind, UiIconButton } from '../components/common/UiActions';
import { harmonyV12String } from '../core/HarmonyStrings';
import { PromptRecommendationSettings } from '../components/PromptRecommendationPanel';
import { RelaySettingsPanel } from '../components/RelaySettingsPanel';
import { SETTINGS_CATEGORIES, SETTINGS_SERVICE_CATEGORIES, settingsCategoryIcon, settingsCategoryOwnsScroll, settingsCategoryScreen,
  settingsCategoryTint, settingsCategoryTitleKey, settingsDetail, settingsFollowsCategory, settingsInitialCategory, settingsReturnsToCategory,
  settingsScreenAfterResize, settingsSidebarWidth, settingsSplitLayout, settingsSubscreenOpen, SettingsScreen } from '../core/settings/SettingsCategories';
/**
 * 设置页：按 Mobile 的信息架构呈现账号、版本、通知、设备、调试与法律信息。
 *
 * Harmony 独有的 Huawei Push Token 逻辑仍由 TaskCompletionPushService 负责，
 * 本页只调整它的分组、行高和颜色语义；推送开关、token 获取/刷新/删除流程不改。
 */

import { router } from '@kit.ArkUI';
import { uiToast, uiNotice } from '../components/common/UiOverlay';
import { common } from '@kit.AbilityKit';
import { pasteboard } from '@kit.BasicServicesKit';
import { AppConfig } from '../AppConfig';
import { AppServices } from '../core/AppServices';
import {
  AccountDeletionChallenge, AccountDeletionAvailability, AuthApiError,
} from '../core/auth/AuthApi';
import { PresenceSnapshot } from '../core/device-link/DlProtocol';
import {
  VoiceDictionaryEntryView, buildVoiceDictionaryEntryViews,
} from '../core/messages/VoiceDictionaryStore';


@Entry
@Component
struct SettingsPage {
  pageTransition() {
    stackPageTransition((router.getParams() as Record<string, Object>)?.['replacing'] !== true)
  }

  private providerShareBack: (() => boolean) | undefined = undefined;
  @State screen: SettingsScreen = 'main';
  private directUsage: boolean = false;
  private foldedUsageCategory: string = '';
  @State private usageOverlayFormId: string = '';
  private usageReceiver?: (formId: string) => void;
  @State private usageFormId: string = '';
  @State category: string = settingsInitialCategory(false);
  @State pageWidth: number = 0;
  @State deviceId: string = '';
  @State relayStatus: string = 'stopped';
  @State selfDeviceName: string = '';
  @State accountDisplayName: string = '';
  @State accountEmail: string = '';
  @State settingsRevision: number = 0;

  @State taskCompletionPushEnabled: boolean = false;
  @State taskCompletionPushBusy: boolean = false;
  @State pushPublicKey: string = '';
  @State private savedPushKey: string = '';
  @State pushBridgeError: string = '';
  @State taskCompletionPushToken: string = '';
  @State taskCompletionPushStatus: string = '';

  @StorageProp(READING_SIZE_KEY) private readingSize: number = DEFAULT_READING_SIZE;
  @StorageProp(FRIENDLY_STATUS_KEY) private friendlyStatus: boolean = false;

  @StorageProp(VOICE_INPUT_ENABLED_KEY) private voiceInputEnabled: boolean = VOICE_SETTING_DEFAULT;
  @StorageProp(VOICE_END_CUE_KEY) private voiceEndCueAllowed: boolean = VOICE_SETTING_DEFAULT;
  @State private voiceSettingSaving: boolean = false;

  private async changeVoiceSetting(isInput: boolean, value: boolean): Promise<void> {
    if (this.voiceSettingSaving) return;
    this.voiceSettingSaving = true;
    try {
      const store = AppServices.instance.voiceInputPreferences;
      if (isInput) await store.setInputEnabled(value);
      else await store.setEndCueAllowed(value);
    } catch (_) {
      uiToast(this.getUIContext(), $r('app.string.settings_voice_save_failed'));
    } finally {
      this.voiceSettingSaving = false;
    }
  }

  @State dictionaryRefreshing: boolean = false;
  @State dictionaryError: boolean = false;
  @State private dictionaryEntries: VoiceDictionaryEntryView[] = [];
  @State private dictionaryHasHosts: boolean = false;
  @State private dictionaryHasOnlineHost: boolean = false;

  @State renameDraft: string = '';
  @State renameMessage: string = '';
  @State renameSaving: boolean = false;

  @State loggingOut: boolean = false;

  @State deletionAvailable: boolean = false;
  @State deletionAvailabilityLoading: boolean = false;
  @State deletionAvailability: AccountDeletionAvailability | null = null;
  @State deletionChallenge: AccountDeletionChallenge | null = null;
  @State deletionCode: string = '';
  @State deletionAcknowledged: boolean = false;
  @State deletionBusy: boolean = false;
  @State deletionError: string = '';

  private pushUnsubscribe: (() => void) | null = null;
  private deepLinkUnsubscribe: (() => void) | null = null;
  private statusUnsubscribe: (() => void) | null = null;
  private taskUnsubscribe: (() => void) | null = null;
  private voiceUnsubscribe: (() => void) | null = null;
  private authUnsubscribe: (() => void) | null = null;
  private renameTimer: number = -1;
  private renameWriteInFlight: boolean = false;
  private queuedRename: string | null = null;

  aboutToAppear(): void {
    this.syncPageState();
    const services = AppServices.instance;
    const args = router.getParams() as Record<string, Object> | undefined;
    if (services.hasPendingRelayLink() || args?.['connection'] === true) {
      this.category = settingsInitialCategory(true);
      this.screen = 'category';
    }
    if (args?.['usage'] === true) {
      this.openDirectUsage(args['formId'] as string);
    }
    if (args?.['account'] === true) {
      this.category = 'accounts';
      this.screen = 'category';
    }
    this.pushPublicKey = services.taskCompletionPushPreference.publicKey;
    this.pushUnsubscribe = services.taskCompletionPush.onChanged(() => {
      this.syncTaskCompletionPushState();
    });
    this.statusUnsubscribe = services.onStatus((status: string) => {
      this.relayStatus = status;
      this.settingsRevision += 1;
    });
    this.taskUnsubscribe = services.tasks.onChanged(() => {
      this.settingsRevision += 1;
      this.syncDictionaryView();
      if (this.screen === 'voice') void this.hydrateVoiceDictionary();
    });
    this.voiceUnsubscribe = services.voiceDictionary.onChanged(() => {
      this.syncDictionaryView();
    });
    this.authUnsubscribe = services.auth.onChanged(() => {
      this.accountDisplayName = services.auth.displayName;
      this.accountEmail = services.auth.email;
      this.settingsRevision += 1;
    });
    this.deepLinkUnsubscribe = services.onDeepLink(() => {
      if (services.hasPendingRelayLink()) {
        void router.replaceUrl({ url: 'pages/SettingsPage', params: { replacing: true } });
        return;
      }
      const home = 'pages/TaskListPage';
      if (router.getStateByUrl(home).length > 0) router.back({ url: home });
      else void router.replaceUrl({ url: home });
    });
    // 保留现有 Huawei Push Kit 状态同步与通知权限刷新逻辑。
    void services.taskCompletionPush.refreshNotificationStatus();
    void services.auth.ensureDeviceId().then((id: string) => {
      this.deviceId = id;
      this.settingsRevision += 1;
    });
    void services.loadDevices();
    void this.hydrateVoiceDictionary();
    void this.refreshDeletionAvailability();
  }

  onPageShow(): void {
    this.pageVisible = true;
    this.usageReceiver = (formId: string): void => {
      this.bubbleOpen = false;
      const split = this.settingsSplit();
      const categoryVisible = this.screen === 'category' || (split && this.screen === 'main');
      if (categoryVisible && this.category === 'usage') {
        this.usageFormId = formId;
      } else if (split && categoryVisible) {
        this.openCategory('usage');
        this.usageFormId = formId;
      } else {
        this.usageOverlayFormId = formId;
      }
    };
    AppServices.instance.visibleUsageSettings = this.usageReceiver;
  }

  onPageHide(): void { this.pageVisible = false; }

  private openDirectUsage(formId: string): void {
    this.usageFormId = formId;
    this.directUsage = true;
    this.category = 'usage';
    this.screen = 'category';
  }

  private leaveUsage(): void {
    if (this.usageOverlayFormId) {
      this.usageOverlayFormId = '';
    } else if (this.directUsage) router.back();
    else this.screen = 'main';
  }

  aboutToDisappear(): void {
    const services = AppServices.instance;
    if (services.visibleUsageSettings === this.usageReceiver) services.visibleUsageSettings = undefined;
    if (this.renameTimer >= 0) {
      clearTimeout(this.renameTimer);
      this.renameTimer = -1;
    }
    if (this.pushUnsubscribe !== null) this.pushUnsubscribe();
    if (this.deepLinkUnsubscribe !== null) this.deepLinkUnsubscribe();
    if (this.statusUnsubscribe !== null) this.statusUnsubscribe();
    if (this.taskUnsubscribe !== null) this.taskUnsubscribe();
    if (this.voiceUnsubscribe !== null) this.voiceUnsubscribe();
    if (this.authUnsubscribe !== null) this.authUnsubscribe();
    this.pushUnsubscribe = null;
    this.deepLinkUnsubscribe = null;
    this.statusUnsubscribe = null;
    this.taskUnsubscribe = null;
    this.voiceUnsubscribe = null;
    this.authUnsubscribe = null;
  }

  private syncPageState(): void {
    const services = AppServices.instance;
    this.syncTaskCompletionPushState();
    this.relayStatus = services.client.getStatus();
    this.selfDeviceName = services.getSelfDeviceName();
    this.accountDisplayName = services.auth.displayName;
    this.accountEmail = services.auth.email;
  }

  // ─── 现有 Harmony 推送逻辑：保持服务调用与状态语义不变 ──────────────────────

  private syncTaskCompletionPushState(): void {
    const service = AppServices.instance.taskCompletionPush;
    this.pushBridgeError = service.bridge.error;
    this.savedPushKey = AppServices.instance.taskCompletionPushPreference.publicKey;
    this.taskCompletionPushEnabled = service.enabled;
    this.taskCompletionPushBusy = service.status === 'loading';
    this.taskCompletionPushToken = service.token;
    if (service.status === 'loading') {
      this.taskCompletionPushStatus = service.enabled ? '正在获取 Push Token…' : '正在开启推送…';
    } else if (service.errorMessage.length > 0) {
      this.taskCompletionPushStatus = service.errorMessage;
    } else if (service.enabled && service.token.length > 0) {
      this.taskCompletionPushStatus = '已开启';
    } else {
      this.taskCompletionPushStatus = '';
    }
  }

  private async setTaskCompletionPushEnabled(enabled: boolean): Promise<void> {
    if (this.taskCompletionPushBusy) return;
    const service = AppServices.instance.taskCompletionPush;
    const success = enabled
      ? await service.enable(getContext(this) as common.UIAbilityContext)
      : await service.disable();
    this.syncTaskCompletionPushState();
    if (!success && service.errorMessage.length > 0) {
      uiToast(this.getUIContext(), service.errorMessage);
    }
  }

  private async refreshTaskCompletionPushToken(): Promise<void> {
    const success = await AppServices.instance.taskCompletionPush.refreshToken();
    this.syncTaskCompletionPushState();
    uiToast(this.getUIContext(),
      success ? 'Push Token 已更新' : AppServices.instance.taskCompletionPush.errorMessage);
  }

  private copyTaskCompletionPushToken(): void {
    if (this.taskCompletionPushToken.length === 0) return;
    const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, this.taskCompletionPushToken);
    pasteboard.getSystemPasteboard().setData(data).then(() => {
      uiToast(this.getUIContext(), 'Push Token 已复制');
    }).catch(() => {
      uiToast(this.getUIContext(), '复制失败');
    });
  }

  private pushKeySubmittable(): boolean {
    const draft = this.pushPublicKey.trim();
    return draft !== this.savedPushKey || (draft.length > 0 && this.pushBridgeError.length > 0);
  }

  private async savePushKey(): Promise<void> {
    const value = this.pushPublicKey.trim();
    if (value && !/^[A-Za-z0-9_-]{42}[AEIMQUYcgkosw048]$/.test(value)) {
      this.pushBridgeError = 'INVALID_PUBLIC_KEY';
      return;
    }
    this.pushPublicKey = value;
    try {
      await AppServices.instance.taskCompletionPush.savePublicKey(value);
    } catch (error) {
      this.pushBridgeError = 'SAVE_FAILED';
    }
  }

  private showTaskCompletionPushInfo(): void {
    void uiNotice(this.getUIContext(), uiAccessibleString(this.getUIContext(), $r('app.string.settings_audit_task_notifications')),
      uiAccessibleString(this.getUIContext(), $r('app.string.v162_push_info')), '知道了');
  }

  // ─── Mobile 对齐能力 ───────────────────────────────────────────────────────

  private desktopDevices(): PresenceSnapshot[] {
    const out: PresenceSnapshot[] = [];
    const devices = AppServices.instance.tasks.deviceList;
    for (let i = 0; i < devices.length; i++) {
      const device = devices[i];
      if (device.deviceId === this.deviceId) continue;
      if (device.platform !== 'darwin' && device.platform !== 'win32' && device.platform !== 'linux') continue;
      out.push(device);
    }
    return out;
  }

  private syncDictionaryView(): void {
    const hosts = this.desktopDevices();
    const ids: string[] = [];
    for (let i = 0; i < hosts.length; i++) ids.push(hosts[i].deviceId);
    this.dictionaryEntries = buildVoiceDictionaryEntryViews(AppServices.instance.voiceDictionary.all(ids));
    this.dictionaryHasHosts = hosts.length > 0;
    this.dictionaryHasOnlineHost = hosts.some((host: PresenceSnapshot): boolean => host.online);
  }

  private async hydrateVoiceDictionary(): Promise<void> {
    const hosts = this.desktopDevices();
    for (let i = 0; i < hosts.length; i++) {
      await AppServices.instance.voiceDictionary.hydrate(hosts[i].deviceId);
    }
    this.syncDictionaryView();
  }

  private async refreshVoiceDictionary(): Promise<void> {
    if (this.dictionaryRefreshing) return;
    this.dictionaryRefreshing = true;
    this.dictionaryError = false;
    const hosts = this.desktopDevices();
    if (hosts.length === 0) {
      await this.hydrateVoiceDictionary();
      this.dictionaryRefreshing = false;
      return;
    }
    let failed = false;
    for (let i = 0; i < hosts.length; i++) {
      await AppServices.instance.voiceDictionary.hydrate(hosts[i].deviceId);
      if (!hosts[i].online) continue;
      try {
        await AppServices.instance.fetchVoiceDictionary(hosts[i].deviceId);
      } catch (_) {
        failed = true;
      }
    }
    this.dictionaryError = failed;
    this.dictionaryRefreshing = false;
    this.syncDictionaryView();
  }

  private voiceStatus(empty: boolean = false): Resource {
    if (!this.dictionaryHasHosts) return $r('app.string.settings_audit_dictionary_connect');
    if (!this.dictionaryHasOnlineHost) {
      return empty ? $r('app.string.settings_audit_dictionary_offline')
        : $r('app.string.settings_audit_dictionary_cached');
    }
    return $r('app.string.settings_audit_dictionary_manage');
  }

  private openVoiceDictionary(): void {
    this.screen = 'voice';
    void this.refreshVoiceDictionary();
  }

  private openRename(): void {
    const current = this.deviceName();
    this.renameDraft = current;
    this.renameMessage = '';
    this.renameSaving = false;
    this.screen = 'rename';
  }

  private deviceName(): string {
    return this.selfDeviceName.trim().length > 0 ? this.selfDeviceName : 'Cindy Harmony';
  }

  private updateRenameDraft(value: string): void {
    this.renameDraft = value.slice(0, 64);
    this.renameMessage = '';
    if (this.renameTimer >= 0) clearTimeout(this.renameTimer);
    const name = this.renameDraft.trim();
    if (name.length === 0) return;
    this.renameTimer = setTimeout(() => {
      this.renameTimer = -1;
      void this.saveRename(name, false);
    }, 650);
  }

  private async saveRename(name: string, acceptClosedDraft: boolean): Promise<void> {
    const trimmed = name.trim();
    if (trimmed.length === 0) {
      this.renameMessage = '设备名称不能为空。';
      return;
    }
    if (trimmed === this.deviceName().trim()) {
      this.renameMessage = '';
      return;
    }
    if (this.renameWriteInFlight) {
      this.queuedRename = trimmed;
      this.renameMessage = '保存中…';
      return;
    }
    this.renameWriteInFlight = true;
    this.renameSaving = true;
    this.renameMessage = '保存中…';
    try {
      const saved = await AppServices.instance.renameSelfDevice(trimmed);
      if (acceptClosedDraft || this.renameDraft.trim() === trimmed) {
        this.selfDeviceName = saved;
        this.renameDraft = saved.length > 0 ? saved : 'Cindy Harmony';
        this.renameMessage = '已保存。';
      }
    } catch (e) {
      this.renameMessage = this.errorText(e, '设备名称保存失败，请稍后重试。');
    } finally {
      this.renameWriteInFlight = false;
      this.renameSaving = false;
      const queued = this.queuedRename;
      this.queuedRename = null;
      if (queued !== null && queued !== this.deviceName().trim()) {
        void this.saveRename(queued, false);
      }
    }
  }

  private resetRename(): void {
    if (this.renameSaving) return;
    this.renameDraft = '';
    this.renameMessage = '正在恢复默认名称…';
    if (this.renameTimer >= 0) clearTimeout(this.renameTimer);
    this.renameWriteInFlight = true;
    this.renameSaving = true;
    AppServices.instance.renameSelfDevice('').then((saved: string) => {
      this.selfDeviceName = saved;
      this.renameDraft = saved.length > 0 ? saved : 'Cindy Harmony';
      this.renameMessage = '已恢复默认名称。';
    }).catch((e: Object) => {
      this.renameMessage = this.errorText(e, '恢复默认名称失败，请稍后重试。');
    }).finally(() => {
      this.renameWriteInFlight = false;
      this.renameSaving = false;
    });
  }

  private flushRename(): void {
    if (this.renameTimer >= 0) {
      clearTimeout(this.renameTimer);
      this.renameTimer = -1;
    }
    const draft = this.renameDraft.trim();
    if (draft.length > 0 && draft !== this.deviceName().trim()) {
      void this.saveRename(draft, true);
    }
  }

  private closeRename(): void {
    this.flushRename();
    this.returnFromSubscreen();
  }

  private copyText(value: string, successMessage: string = '已复制'): void {
    if (value.length === 0) return;
    const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, value);
    pasteboard.getSystemPasteboard().setData(data).then(() => {
      uiToast(this.getUIContext(), successMessage);
    }).catch(() => {
      uiToast(this.getUIContext(), '复制失败');
    });
  }

  private openExternal(url: string): void {
    const context = getContext(this) as common.UIAbilityContext;
    context.startAbility({ action: 'ohos.want.action.viewData', uri: url }).catch(() => {
      uiToast(this.getUIContext(), '无法打开链接');
    });
  }

  private openOfficialFeedback(): void {
    if (AppServices.instance.auth.isLoggedIn) {
      AppServices.instance.acceptDeepLinkUri('cindy://public-group/cindy');
      return;
    }
    this.openExternal(AppConfig.region === 'global'
      ? 'https://share.cindy.app/g/cindy' : 'https://share.cindy.com.cn/g/cindy');
  }



  private relayLabel(): string {
    if (this.relayStatus === 'online') return harmonyV12String(this.getUIContext().getHostContext(), 'v160_settings_online');
    if (this.relayStatus === 'connecting') return harmonyV12String(this.getUIContext().getHostContext(), 'v160_settings_connecting');
    return harmonyV12String(this.getUIContext().getHostContext(), 'v160_settings_offline');
  }

  private relayDetail(): string {
    if (this.relayStatus === 'online') return harmonyV12String(this.getUIContext().getHostContext(), 'v160_settings_sync');
    if (this.relayStatus === 'connecting') return harmonyV12String(this.getUIContext().getHostContext(), 'v160_settings_resubscribe');
    return harmonyV12String(this.getUIContext().getHostContext(), 'v160_settings_reconnect');
  }

  private accountNameLabel(): string {
    if (this.accountDisplayName.trim().length > 0) return this.accountDisplayName.trim();
    if (this.accountEmail.trim().length > 0) return this.accountEmail.trim();
    return '已登录';
  }

  private async refreshDeletionAvailability(): Promise<void> {
    if (!AppServices.instance.auth.isLoggedIn) return;
    this.deletionAvailabilityLoading = true;
    try {
      const availability = await AppServices.instance.auth.getAccountDeletionAvailability();
      this.deletionAvailability = availability;
      this.deletionAvailable = availability.available;
    } catch (_) {
      this.deletionAvailability = null;
      this.deletionAvailable = false;
    } finally {
      this.deletionAvailabilityLoading = false;
    }
  }

  private openDeletion(): void {
    this.deletionError = '';
    this.deletionChallenge = null;
    this.deletionCode = '';
    this.deletionAcknowledged = false;
    this.screen = 'deletion';
    if (this.deletionAvailability === null) void this.refreshDeletionAvailability();
  }

  private async requestDeletionChallenge(): Promise<void> {
    if (this.deletionBusy) return;
    this.deletionBusy = true;
    this.deletionError = '';
    try {
      this.deletionChallenge = await AppServices.instance.auth.requestAccountDeletionChallenge();
      this.deletionCode = '';
      this.deletionAcknowledged = false;
    } catch (e) {
      this.deletionError = this.errorText(e, '验证码发送失败，请稍后重试。');
    } finally {
      this.deletionBusy = false;
    }
  }

  private async confirmDeletion(): Promise<void> {
    const challenge = this.deletionChallenge;
    if (challenge === null || this.deletionCode.length !== 6
      || !this.deletionAcknowledged || this.deletionBusy) return;
    this.deletionBusy = true;
    this.deletionError = '';
    try {
      await AppServices.instance.auth.confirmAccountDeletion(
        challenge.challengeId, challenge.receiptToken, this.deletionCode,
      );
      await AppServices.instance.auth.completeAccountDeletion();
      uiToast(this.getUIContext(), '账号注销已提交');
      router.clear();
      router.replaceUrl({ url: 'pages/LoginPage' });
    } catch (e) {
      this.deletionError = this.errorText(e, '操作未完成，请稍后重试。');
    } finally {
      this.deletionBusy = false;
    }
  }

  private errorText(error: Object | undefined, fallback: string): string {
    if (error instanceof AuthApiError) {
      if (error.code === 'ACCOUNT_DELETION_CHALLENGE_INVALID') return '验证码已失效，请重新发送。';
      if (error.code === 'CODE_ATTEMPTS_EXCEEDED') return '验证码尝试次数过多，请重新发送。';
      if (error.code === 'RATE_LIMITED') return '操作过于频繁，请稍后再试。';
      if (error.code === 'ACCOUNT_DELETION_PENDING') return '账号已经在注销处理中。';
      if (error.code === 'ACCOUNT_DELETION_PROCESSING') return '账号注销正在处理，暂时不能重复操作。';
      if (error.code === 'ACCOUNT_DELETION_UNAVAILABLE') return '当前暂不支持账号注销。';
      if (error.code === 'HTTP_401') return '登录状态已失效，请重新登录。';
      if (error.code === 'HTTP_429') return '操作过于频繁，请稍后再试。';
      if (error.code === 'HTTP_400') return '验证码错误或已过期，请检查后重试。';
      if (error.code === 'HTTP_409') return '账号当前正在注销处理中。';
    }
    return fallback;
  }

  private logout(): void {
    if (this.loggingOut) return;
    this.loggingOut = true;
    AppServices.instance.auth.logout().then(() => {
      uiToast(this.getUIContext(), '已退出登录');
      router.clear();
      router.replaceUrl({ url: 'pages/LoginPage' });
    }).catch(() => {
      this.loggingOut = false;
      if (!AppServices.instance.auth.isLoggedIn) {
        router.clear();
        router.replaceUrl({ url: 'pages/LoginPage' });
        return;
      }
      uiToast(this.getUIContext(), '退出登录失败，请重试');
    });
  }

  // ─── 页面 ───────────────────────────────────────────────────────────────────

  @Builder
  private accountSummary() {
    Row({ space: UI_SPACE_GROUP }) {
      AccountAvatar({ name: this.accountNameLabel() }).width(SETTINGS_AVATAR).height(SETTINGS_AVATAR)
      Column({ space: UI_SPACE_TIGHT }) {
        Text(this.accountNameLabel())
          .fontSize(readingFont(UI_FONT_ACTION, this.readingSize))
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (this.accountEmail.trim().length > 0
          && this.accountEmail.trim() !== this.accountNameLabel()) {
          Text(this.accountEmail)
            .fontSize(readingFont(UI_FONT_CAPTION, this.readingSize))
            .fontColor($r('app.color.text_secondary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        Row({ space: UI_SPACE_INLINE }) {
          Circle()
            .width(UI_SPACE_INLINE)
            .height(UI_SPACE_INLINE)
            .fill(this.relayStatus === 'online'
              ? readingStatusColor('positive', this.friendlyStatus, $r('app.color.success'))
              : this.relayStatus === 'connecting'
                ? readingStatusColor('attention', this.friendlyStatus, $r('app.color.warn')) : $r('app.color.text_tertiary'))
            .accessibilityLevel('no')
          Text(this.relayLabel())
            .fontSize(readingFont(UI_FONT_CAPTION, this.readingSize))
            .fontColor($r('app.color.text_secondary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
            .accessibilityText(`${this.relayLabel()} · ${this.relayDetail()}`)
        }
        .width('100%')
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
  }

  @Builder
  private notificationInfo() {
    UiIconButton({ glyph: $r('sys.symbol.info_circle'),
      label: uiAccessibleString(this.getUIContext(), $r('app.string.settings_audit_notification_info')),
      onAction: () => this.showTaskCompletionPushInfo() })
  }

  @Builder
  private notificationsContent() {
    SettingsSection() {
      SettingsRow({
        label: $r('app.string.settings_audit_task_notifications'),
        detail: $r('app.string.settings_audit_task_notifications_detail'),
        switchValue: this.taskCompletionPushEnabled,
        rowEnabled: !this.taskCompletionPushBusy,
        accessory: (): void => this.notificationInfo(),
        onSwitch: (enabled: boolean): void => { void this.setTaskCompletionPushEnabled(enabled); },
      })
    }
    SettingsSection({ heading: $r('app.string.v162_push_key') }) {
      SettingsCustomRow() {
        Row({ space: UI_SPACE_INLINE }) {
          TextInput({ text: this.pushPublicKey, placeholder: $r('app.string.v162_push_key') })
            .fontSize(readingFont(UI_FONT_SECONDARY, this.readingSize)).fontColor($r('app.color.text_primary'))
            .layoutWeight(1).onChange((value: string) => { this.pushPublicKey = value; })
            .onSubmit(() => void this.savePushKey())
          UiActionButton({ label: $r('app.string.v160_action_save'), kind: UiActionKind.Primary,
            actionEnabled: this.pushKeySubmittable(), onAction: () => void this.savePushKey() })
        }.width('100%')
      }
    }
    if (this.pushBridgeError === 'NOTIFICATION_PROVIDER_NOT_CONFIGURED') {
      SettingsNote({ message: $r('app.string.v162_push_missing') })
    } else if (this.pushBridgeError) {
      SettingsNote({ message: this.pushBridgeError === 'INVALID_PUBLIC_KEY' ? $r('app.string.v162_push_invalid') :
        $r('app.string.v162_push_failed', this.pushBridgeError) })
    }
    if (this.taskCompletionPushEnabled || this.taskCompletionPushStatus.length > 0) {
      SettingsSection() {
        SettingsCustomRow() {
          Row({ space: UI_SPACE_INLINE }) {
            Text('Push Token')
              .fontSize(readingFont(UI_FONT_ACTION, this.readingSize))
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_primary'))
            if (this.taskCompletionPushStatus.length > 0) {
              Text(this.taskCompletionPushStatus)
                .fontSize(readingFont(UI_FONT_SECONDARY, this.readingSize))
                .fontColor(this.taskCompletionPushStatus === '已开启'
                  ? $r('app.color.success') : $r('app.color.text_secondary'))
                .textAlign(TextAlign.End)
                .layoutWeight(1)
            }
          }
          .width('100%')
        }
        if (this.taskCompletionPushToken.length > 0) {
          SettingsCustomRow() {
            Column({ space: UI_SPACE_GROUP }) {
              Text(this.taskCompletionPushToken)
                .fontSize(readingFont(UI_FONT_CAPTION, this.readingSize))
                .fontFamily('monospace')
                .fontColor($r('app.color.code_text'))
                .width('100%')
                .padding(UI_SPACE_GROUP)
                .backgroundColor($r('app.color.bg_code'))
                .borderRadius(UI_RADIUS_CONTROL)
                .wordBreak(WordBreak.BREAK_ALL)
              Row({ space: UI_SPACE_GROUP }) {
                Column() {
                  UiActionButton({ label: $r('app.string.acct_groupChat_thread_copy'), fullWidth: true,
                    onAction: () => this.copyTaskCompletionPushToken() })
                }.layoutWeight(1)
                Column() {
                  UiActionButton({ label: '重新获取', fullWidth: true, actionEnabled: !this.taskCompletionPushBusy,
                    onAction: () => void this.refreshTaskCompletionPushToken() })
                }.layoutWeight(1)
              }
              .width('100%')
            }
            .width('100%')
          }
        }
      }
    }
  }

  @Builder
  private localVoiceSettings() {
    SettingsSection({ footer: $r('app.string.settings_voice_local') }) {
      SettingsRow({ label: $r('app.string.settings_voice_input'), switchValue: this.voiceInputEnabled,
        rowEnabled: !this.voiceSettingSaving,
        onSwitch: (value: boolean): void => { void this.changeVoiceSetting(true, value); } })
      SettingsRow({ label: $r('app.string.settings_voice_end_cue'), switchValue: this.voiceEndCueAllowed,
        rowEnabled: !this.voiceSettingSaving && this.voiceInputEnabled,
        onSwitch: (value: boolean): void => { void this.changeVoiceSetting(false, value); } })
      SettingsRow({ label: $r('app.string.settings_audit_dictionary'), detail: this.voiceStatus(),
        value: $r('app.string.settings_audit_dictionary_count', this.dictionaryEntries.length), chevron: true,
        onRowClick: () => this.openVoiceDictionary() })
    }
  }

  @Builder
  private deviceSection() {
    SettingsSection({ heading: $r('app.string.settings_audit_device') }) {
      SettingsRow({ label: $r('app.string.settings_audit_device_name'), value: this.deviceName(),
        detail: '电脑端授权列表会显示这个名称。', chevron: true, onRowClick: () => this.openRename() })
      SettingsRow({ label: '被控权限', value: '电脑端管理',
        detail: '手机只作为控制端。允许被控、撤销和恢复权限仍在电脑端设置里完成。' })
    }
  }

  @Builder
  private generalContent() {
    NewPermissionGroup()
    SettingsSection() {
      PromptRecommendationSettings()
      SettingsRow({ label: $r('app.string.settings_audit_language'), chevron: true,
        value: LANGUAGE_NAMES[languageIndex(AppAppearance.instance.language)],
        onRowClick: (): void => this.openCategory('appearance') })
    }
  }

  @Builder
  private developerContent() {
    SettingsSection() {
      SettingsRow({ label: $r('app.string.acct_settings_debug_userId'), value: this.accountUserId(),
        onRowClick: () => this.copyText(this.accountUserId()) })
      SettingsRow({ label: $r('app.string.acct_devices_management_fields_deviceId'),
        value: this.deviceId.length > 0 ? this.deviceId : '初始化中', onRowClick: () => this.copyText(this.deviceId) })
      SettingsRow({ label: 'Auth Server', value: AppConfig.authApiBaseUrl,
        onRowClick: () => this.copyText(AppConfig.authApiBaseUrl) })
      SettingsRow({ label: $r('app.string.acct_settings_debug_authRegion'), value: AppConfig.region === 'global' ? 'Global' : 'CN' })
      SettingsRow({ label: 'Device Link', value: this.relayLabel(), detail: this.relayDetail() })
    }
  }

  @Builder
  private aboutContent() {
    SettingsSection() {
      SettingsRow({ label: $r('app.string.settings_audit_version'), value: AppConfig.appVersion })
      SettingsRow({ label: $r('app.string.settings_audit_platform'), value: 'HarmonyOS' })
      SettingsRow({ label: $r('app.string.settings_audit_usage'), value: $r('app.string.settings_audit_off') })
      if (AppConfig.region !== 'global') {
        SettingsRow({ label: $r('app.string.settings_audit_registration'), value: '沪ICP备11033765号-89A' })
      }
    }
    SettingsSection() {
      SettingsRow({ label: $r('app.string.settings_audit_privacy'), chevron: true,
        onRowClick: () => this.openExternal(legalLink(true)) })
      SettingsRow({ label: $r('app.string.settings_audit_agreement'), chevron: true,
        onRowClick: () => this.openExternal(legalLink(false)) })
      SettingsRow({ label: $r('app.string.v167_onboarding_replay'), chevron: true,
        onRowClick: (): void => { void router.pushUrl({ url: 'pages/OnboardingPage', params: { replay: true } }); } })
      SettingsRow({ label: $r('app.string.v151_official_feedback'), detail: $r('app.string.v151_official_feedback_hint'),
        chevron: true, onRowClick: (): void => this.openOfficialFeedback() })
    }
  }

  @Builder
  private homeFooter() {
    if (this.deletionAvailable) {
      SettingsSection({ heading: $r('app.string.settings_audit_danger') }) {
        SettingsRow({ label: $r('app.string.settings_audit_delete'), destructive: true, chevron: true,
          onRowClick: (): void => this.openDeletion() })
      }
    }
    SettingsNote({ message: '退出只会清除这台手机上的登录态和本地远程镜像，不会影响电脑端任务。' })
    UiActionButton({ label: this.loggingOut ? $r('app.string.v160_accounts_out') : $r('app.string.v160_accounts_all'),
      kind: UiActionKind.Danger, fullWidth: true, actionEnabled: !this.loggingOut, onAction: () => this.logout() })
  }

  private settingsSplit(): boolean {
    return settingsSplitLayout(this.pageWidth);
  }

  private categoryTitle(category: string): string {
    return harmonyV12String(this.getUIContext().getHostContext(), settingsCategoryTitleKey(category));
  }

  private openCategory(category: string): void {
    this.foldedUsageCategory = '';
    if (this.screen === 'rename') this.flushRename();
    this.usageOverlayFormId = '';
    this.directUsage = false;
    this.usageFormId = '';
    this.category = category;
    this.screen = this.settingsSplit() ? 'main' : settingsCategoryScreen(category);
  }

  @Builder
  private providerSharesPane() {
    ProviderSharesPanel({ embedded: this.settingsSplit(), onClose: (): void => { this.screen = 'main'; },
      registerBack: (handler: (() => boolean) | undefined): void => { this.providerShareBack = handler; } })
  }

  private returnFromSubscreen(): void {
    this.screen = settingsReturnsToCategory(this.category) ? 'category' : 'main';
  }

  @Builder
  private categoryRow(category: string) {
    SettingsRow({ label: this.categoryTitle(category), icon: settingsCategoryIcon(category),
      iconTint: settingsCategoryTint(category), chevron: true,
      selectedRow: this.settingsSplit() ? this.category === category : undefined,
      dividerHidden: this.settingsSplit() && settingsFollowsCategory(category, this.category),
      rowEnabled: category !== 'accounts' || !this.loggingOut,
      onRowClick: (): void => this.openCategory(category) })
  }

  @Builder
  private homeList() {
    SettingsSection() {
      SettingsCustomRow() {
        this.accountSummary()
      }
    }
    SettingsSection() {
      this.categoryRow('accounts')
      ForEach(SETTINGS_SERVICE_CATEGORIES, (category: string) => {
        this.categoryRow(category)
      }, (category: string) => category)
    }
    SettingsSection() {
      ForEach(SETTINGS_CATEGORIES, (category: string) => {
        this.categoryRow(category)
      }, (category: string) => category)
    }
    this.homeFooter()
  }

  @Builder
  private homeScreen() {
    SettingsScaffold({ heading: $r('app.string.v160_settings_title'), goBack: (): void => router.back(),
      content: (): void => this.homeList() })
  }

  @Builder
  private categoryContent(category: string) {
    if (category === 'accounts') {
      AccountControls({ loggingOut: this.loggingOut })
    } else if (category === 'notifications') {
      this.notificationsContent()
    } else if (category === 'general') {
      this.generalContent()
    } else if (category === 'connection') {
      RelaySettingsPanel()
      this.deviceSection()
    } else if (category === 'about') {
      this.aboutContent()
    } else if (category === 'developer') {
      this.developerContent()
    }
  }

  @Builder
  private usagePanel(overlay: boolean) {
    UsageDashboardPanel({ active: overlay || !settingsSubscreenOpen(this.screen), backHidden: this.settingsSplit() && !overlay,
      formId: overlay ? this.usageOverlayFormId : this.usageFormId,
      onBack: (): void => this.leaveUsage() })
      .width('100%').height('100%')
  }

  @Builder
  private settingsSidebar() {
    Column() {
      this.homeScreen()
    }
    .width(settingsSidebarWidth(this.pageWidth))
    .height('100%')
    Column()
      .width(SETTINGS_DIVIDER_WIDTH)
      .height('100%')
      .backgroundColor($r('app.color.border'))
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }

  private categoryShown(): boolean {
    return this.screen === 'category' || (this.screen === 'main' && this.settingsSplit());
  }

  private openDetails(): string[] {
    const detail = settingsDetail(this.settingsSplit(), this.screen, this.category);
    return detail === 'home' ? [] : [detail];
  }

  private homeShown(): boolean {
    return this.openDetails().length === 0 && !settingsSubscreenOpen(this.screen);
  }

  private detailShown(): boolean {
    return this.openDetails().length > 0 && !settingsSubscreenOpen(this.screen);
  }

  private paneShown(): boolean {
    return this.pageVisible && !settingsSubscreenOpen(this.screen);
  }

  private closeHostedPane(): void {
    if (this.settingsSplit()) this.openCategory(settingsInitialCategory(false));
    else this.screen = 'main';
  }

  @Builder
  private detailPane(detail: string) {
    if (detail === 'usage') {
      this.usagePanel(false)
    } else if (detail === 'devices') {
      DeviceManagementPanel({ paneVisible: this.paneShown() && !this.usageOverlayFormId, backHidden: this.settingsSplit(),
        onClose: (): void => this.closeHostedPane(),
        registerBack: (handler: () => boolean): void => { this.hostedPaneBacks['devices'] = handler; } })
    } else if (detail === 'plugins') {
      PluginMarketPanel({ paneVisible: this.paneShown() && !this.usageOverlayFormId, backHidden: this.settingsSplit(),
        onClose: (): void => this.closeHostedPane(),
        registerBack: (handler: () => boolean): void => { this.hostedPaneBacks['plugins'] = handler; } })
    } else if (detail === 'giftCard') {
      GiftCardPanel({ backHidden: this.settingsSplit(), onClose: (): void => this.closeHostedPane(),
        registerBack: (handler: () => boolean): void => { this.hostedPaneBacks['giftCard'] = handler; } })
    } else if (detail === 'appearance') {
      AppearanceSettings({ backHidden: this.settingsSplit(), onClose: (): void => this.closeHostedPane(),
        registerBack: (handler: () => boolean): void => { this.hostedPaneBacks['appearance'] = handler; },
        showBubbleEditor: (): void => { this.bubbleOpen = true; } })
    } else if (detail === 'voice') {
      VoiceSettingsGroup({ heading: this.categoryTitle('voice'), backHidden: this.settingsSplit(),
        revision: this.settingsRevision, visible: this.paneShown(), hosts: (): PresenceSnapshot[] => this.desktopDevices(),
        onClose: (): void => { this.screen = 'main'; },
        registerBack: (handler: () => boolean): void => { this.hostedPaneBacks['voice'] = handler; },
        localSettings: (): void => this.localVoiceSettings() })
    } else if (detail === 'sharing') {
      this.providerSharesPane()
    } else {
      SettingsScaffold({ heading: this.categoryTitle(detail), backHidden: this.settingsSplit(),
        goBack: (): void => { this.screen = 'main'; }, content: (): void => this.categoryContent(detail) })
    }
  }

  @Builder
  private subscreen() {
    if (this.screen === 'voice') {
      this.voiceScreen()
    } else if (this.screen === 'rename') {
      this.renameScreen()
    } else if (this.screen === 'deletion') {
      this.deletionScreen()
    }
  }

  private accountUserId(): string {
    const id = AppServices.instance.auth.cacheAccountId;
    return id.length > 0 ? id : '未同步';
  }

  @Builder
  private dictionaryRefreshButton() {
    UiIconButton({ glyph: $r('sys.symbol.arrow_clockwise'), floating: true, glassUnderlay: FLOATING_GLASS_LEVEL,
      label: uiAccessibleString(this.getUIContext(),
        this.dictionaryRefreshing ? $r('app.string.settings_audit_refreshing') : $r('app.string.settings_audit_refresh')),
      actionEnabled: !this.dictionaryRefreshing, onAction: () => void this.refreshVoiceDictionary() })
  }

  @Builder
  private dictionaryEntry(entry: VoiceDictionaryEntryView) {
    Column({ space: UI_SPACE_TIGHT }) {
      Text(entry.text)
        .fontSize(readingFont(UI_FONT_ACTION, this.readingSize))
        .fontColor($r('app.color.text_primary'))
        .width('100%')
      if (entry.aliases.length > 0) {
        Text(`常被听成：${entry.aliases.join('、')}`)
          .fontSize(readingFont(UI_FONT_SECONDARY, this.readingSize))
          .fontColor($r('app.color.text_secondary'))
          .width('100%')
      }
    }
    .width('100%')
  }

  @Builder
  private dictionaryContent() {
    if (this.dictionaryError) {
      SettingsNote({ message: $r('app.string.settings_audit_dictionary_error'), tint: $r('app.color.warn') })
    }
    if (this.dictionaryEntries.length === 0) {
      SettingsNote({ message: $r('app.string.settings_audit_dictionary_count', this.dictionaryEntries.length) })
      UiEmptyState({ heading: $r('app.string.settings_audit_dictionary_empty'), message: this.voiceStatus(true) })
    } else {
      SettingsSection({ heading: $r('app.string.settings_audit_dictionary_count', this.dictionaryEntries.length) }) {
        ForEach(this.dictionaryEntries, (entry: VoiceDictionaryEntryView) => {
          SettingsCustomRow() {
            this.dictionaryEntry(entry)
          }
        }, (entry: VoiceDictionaryEntryView) => JSON.stringify(entry))
      }
    }
  }

  @Builder
  private voiceScreen() {
    SettingsScaffold({ heading: $r('app.string.settings_audit_dictionary'), goBack: (): void => this.returnFromSubscreen(),
      trailing: (): void => this.dictionaryRefreshButton(), content: (): void => this.dictionaryContent() })
  }

  @Builder
  private renameContent() {
    SettingsSection() {
      SettingsCustomRow() {
        Row({ space: UI_SPACE_INLINE }) {
          TextInput({ placeholder: $r('app.string.settings_audit_device_name'), text: this.renameDraft })
            .fontSize(readingFont(UI_FONT_BODY, this.readingSize))
            .fontColor($r('app.color.text_primary'))
            .layoutWeight(1)
            .maxLength(64)
            .enabled(!this.renameSaving)
            .onChange((value: string) => this.updateRenameDraft(value))
            .onSubmit(() => this.closeRename())
          UiIconButton({
            glyph: $r('sys.symbol.xmark'),
            label: uiAccessibleString(this.getUIContext(), $r('app.string.settings_audit_reset_name')),
            actionEnabled: !this.renameSaving, onAction: () => this.resetRename(),
          })
        }
        .width('100%')
      }
    }
    SettingsNote({ message: this.renameMessage.length > 0 ? this.renameMessage : $r('app.string.settings_audit_autosave') })
  }

  @Builder
  private renameScreen() {
    SettingsScaffold({ heading: $r('app.string.settings_audit_device_name'), goBack: (): void => this.closeRename(),
      content: (): void => this.renameContent() })
  }

  @Builder
  private deletionVerification(maskedTarget: string) {
    SettingsSection({ heading: '验证账号所有权' }) {
      SettingsTextRow({ message: `验证码已发送至 ${maskedTarget}，10 分钟内有效。` })
      SettingsCustomRow() {
        TextInput({ placeholder: $r('app.string.acct_common_settings_contactChange_codePlaceholder'), text: this.deletionCode })
          .type(InputType.Number)
          .fontSize(readingFont(UI_FONT_BODY, this.readingSize))
          .fontColor($r('app.color.text_primary'))
          .maxLength(6)
          .enabled(!this.deletionBusy)
          .onChange((value: string) => this.deletionCode = value.replace(/\D/g, ''))
      }
      SettingsCustomRow() {
        Row({ space: UI_SPACE_INLINE }) {
          Checkbox()
            .select(this.deletionAcknowledged)
            .selectedColor($r('app.color.danger'))
            .hitTestBehavior(HitTestMode.None)
            .focusable(false)
            .accessibilityLevel('no')
          Text('我已了解：这台手机会立即退出；30 天内重新登录可撤销；到期后账号将永久删除且无法恢复。')
            .fontSize(readingFont(UI_FONT_SECONDARY, this.readingSize))
            .fontColor($r('app.color.text_secondary'))
            .layoutWeight(1)
        }
        .width('100%')
        .accessibilityGroup(true)
        .accessibilityRole(AccessibilityRoleType.CHECKBOX)
        .accessibilityChecked(this.deletionAcknowledged)
        .onClick(() => this.deletionAcknowledged = !this.deletionAcknowledged)
      }
    }
    UiActionButton({ label: this.deletionBusy ? '确认中' : '确认注销账号', kind: UiActionKind.Danger, fullWidth: true,
      actionEnabled: !this.deletionBusy && this.deletionCode.length === 6 && this.deletionAcknowledged,
      onAction: () => void this.confirmDeletion() })
    UiActionButton({ label: $r('app.string.acct_common_settings_contactChange_resend'), fullWidth: true,
      actionEnabled: !this.deletionBusy, onAction: () => void this.requestDeletionChallenge() })
  }

  @Builder
  private deletionIntroduction() {
    SettingsSection({ heading: '注销前请确认' }) {
      SettingsTextRow({ message: '确认后，这台手机立即退出；其他客户端会在登录状态失效后退出。' })
      SettingsTextRow({ message: '账号进入 30 天等待期；期间重新登录即可取消注销。' })
      SettingsTextRow({ message: '等待期结束后，Cindy 登录账号将被永久删除。' })
    }
    if (this.deletionAvailability?.manualAppleRevocationRequired === true) {
      SettingsNote({ message: '使用 Apple 登录的授权可能需要你在 Apple ID 设置中手动停止使用 Cindy。' })
    }
    SettingsNote({ message: `验证码将发送至 ${this.deletionAvailability?.maskedTarget ?? ''}。` })
    UiActionButton({ label: this.deletionBusy ? '发送中' : '发送验证码', kind: UiActionKind.Primary, fullWidth: true,
      actionEnabled: !this.deletionBusy, onAction: () => void this.requestDeletionChallenge() })
  }

  @Builder
  private deletionContent() {
    if (this.deletionAvailabilityLoading) {
      SettingsNote({ message: '正在确认账号状态…' })
    } else if (!this.deletionAvailable) {
      SettingsSection({ heading: '当前无法进行此操作' }) {
        SettingsTextRow({ message: '请返回设置页稍后重试。' })
      }
    } else if (this.deletionChallenge !== null) {
      this.deletionVerification(this.deletionChallenge.maskedTarget)
    } else {
      this.deletionIntroduction()
    }
    if (this.deletionError.length > 0) {
      SettingsNote({ message: this.deletionError, tint: $r('app.color.danger') })
    }
  }

  @Builder
  private deletionScreen() {
    SettingsScaffold({ heading: $r('app.string.settings_audit_delete'), goBack: (): void => { this.screen = 'main'; },
      content: (): void => this.deletionContent() })
  }

  @State private bubbleOpen: boolean = false;
  @State private pageVisible: boolean = false;
  private hostedPaneBacks: Record<string, () => boolean> = {};

  onBackPress(): boolean {
    if (this.usageOverlayFormId) { this.leaveUsage(); return true; }
    if (this.bubbleOpen) { this.bubbleOpen = false; return true; }
    if (this.categoryShown() && this.hostedPaneBacks[this.category]?.()) return true;
    if (this.screen === 'main' && this.settingsSplit() && settingsCategoryOwnsScroll(this.category)) {
      return this.providerShareBack?.() ?? false;
    }
    if (this.screen === 'category') {
      if (this.settingsSplit()) return false;
      if (this.category === 'usage') this.leaveUsage();
      else this.screen = 'main';
      return true;
    }
    if (this.screen === 'voice') {
      this.returnFromSubscreen();
      return true;
    }
    if (this.screen === 'rename') {
      this.closeRename();
      return true;
    }
    if (this.screen === 'deletion') {
      this.screen = 'main';
      return true;
    }
    if (this.screen !== 'provider_shares') return false;
    if (!this.providerShareBack?.()) this.screen = 'main';
    return true;
  }

  @Builder
  private bubbleEditorOverlay() {
    UserBubbleEditor({ close: () => { this.bubbleOpen = false; } })
  }

  build() {
    Stack() {
      Column().width('100%').height('100%').backgroundColor($r('app.color.settings_page_surface'))
        .expandSafeArea([SafeAreaType.SYSTEM, SafeAreaType.CUTOUT],
          [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM, SafeAreaEdge.START, SafeAreaEdge.END])
      if (this.pageWidth > 0) {
        Row() {
          if (this.settingsSplit()) {
            this.settingsSidebar()
          }
          Stack() {
            Stack() {
              if (!this.settingsSplit()) {
                Column() {
                  this.homeScreen()
                }
                .width('100%')
                .height('100%')
                .visibility(this.homeShown() ? Visibility.Visible : Visibility.Hidden)
                .accessibilityLevel(this.homeShown() ? 'auto' : 'no-hide-descendants')
              }
              Stack() {
                ForEach(this.openDetails(), (detail: string) => {
                  this.detailPane(detail)
                }, (detail: string): string => detail)
              }
              .width('100%')
              .height('100%')
              .visibility(this.detailShown() ? Visibility.Visible : Visibility.Hidden)
              .accessibilityLevel(this.detailShown() ? 'auto' : 'no-hide-descendants')
              this.subscreen()
            }
            .width('100%')
            .height('100%')
            .visibility(this.usageOverlayFormId ? Visibility.Hidden : Visibility.Visible)
            if (this.usageOverlayFormId) {
              this.usagePanel(true)
            }
          }
          .layoutWeight(1)
          .height('100%')
        }
        .width('100%')
        .height('100%')
        .alignItems(VerticalAlign.Top)
      }
    }
    .width('100%')
    .height('100%')
    .bindContentCover($$this.bubbleOpen, this.bubbleEditorOverlay(),
      uiWindowPaneSheetOptions((): void => { this.bubbleOpen = false; }))
    .onAreaChange((_old: Area, next: Area) => {
      this.resizeSettings(Number(next.width));
    })
  }

  private resizeSettings(width: number): void {
    if (width <= 0 || width === this.pageWidth) return;
    const measured = this.pageWidth > 0;
    const wasSplit = this.settingsSplit();
    this.pageWidth = width;
    if (this.settingsSplit()) {
      if (this.usageOverlayFormId && (this.screen === 'main' || this.screen === 'category')) {
        this.foldedUsageCategory = this.category;
        this.usageFormId = this.usageOverlayFormId;
        this.usageOverlayFormId = '';
        this.category = 'usage';
      }
    } else if (this.foldedUsageCategory) {
      this.category = this.foldedUsageCategory;
      this.foldedUsageCategory = '';
      this.usageOverlayFormId = this.usageFormId;
      this.usageFormId = '';
      return;
    }
    if (measured) this.screen = settingsScreenAfterResize(wasSplit, this.settingsSplit(), this.screen, this.category);
  }
}
