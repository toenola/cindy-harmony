import { VoiceSettingsGroup } from '../components/VoiceSettingsGroup';
import { NewPermissionGroup } from '../components/NewPermissionGroup';
import { stackPageTransition } from '../components/common/StackPageTransition';
import { AccountAvatar } from '../components/auth/AccountAvatar';
import { UsageDashboardPanel } from '../components/UsageDashboardPanel';
import { SettingsHeader } from '../components/common/SettingsHeader';
import { DeviceManagementPanel } from '../components/devices/DeviceManagementPanel';
import { GiftCardPanel } from '../components/gift-card/GiftCardPanel';
import { PluginMarketPanel } from '../components/plugin-market/PluginMarketPanel';
import { WallpaperControl } from '../components/WallpaperLayer';
import { AppIconChoice } from '../components/auth/AppIconChoice';
import { UserBubblePanel, UserBubbleEditor } from '../components/auth/UserBubblePanel';
import { uiWindowPaneSheetOptions } from '../components/common/UiWindowPaneSheet';
import { AppearanceControls } from '../components/auth/AppearanceControls';
import { AccountControls } from '../components/auth/AccountControls';
import { legalLink } from '../core/auth/LoginFlow';
import { ProviderSharesPanel } from '../components/ProviderSharesPanel';
import { UiSegmented } from '../components/common/UiSegmented';
import { DRAWER_RIGHT_KEY, DEFAULT_READING_SIZE, WORKER_REPORTS_KEY, FRIENDLY_STATUS_KEY, READING_SIZE_KEY, readingFont, readingStatusColor, StatusTone } from '../core/settings/ReadingAppearance';
import { UiEmptyState } from '../components/common/UiStatus';
import { uiAccessibleString } from '../components/common/UiAccessibility';
import {
  VOICE_END_CUE_KEY, VOICE_INPUT_ENABLED_KEY, VOICE_SETTING_DEFAULT,
} from '../core/voice/VoiceInputPreferences';
import { UI_FONT_TITLE_S, UI_FONT_BODY, UI_FONT_LIST_TITLE, UI_SPACE_INLINE, UI_SPACE_PAGE, UI_TOUCH_TARGET_MIN } from '../components/UiKit';
import { UiCard, UiListGroup, UiListRow } from '../components/common/UiList';
import { UiActionButton, UiActionKind, UiIconButton } from '../components/common/UiActions';
import { harmonyV12String } from '../core/HarmonyStrings';
import { PromptRecommendationSettings } from '../components/PromptRecommendationPanel';
import { RelaySettingsPanel } from '../components/RelaySettingsPanel';
import { SETTINGS_CATEGORIES, SETTINGS_SERVICE_CATEGORIES, SETTINGS_SIDEBAR_WIDTH, settingsCategoryHostsPane,
  settingsCategoryOwnsScroll, settingsCategoryScreen, settingsCategoryTitleKey, settingsInitialCategory, settingsReturnsToCategory,
  settingsScreenAfterResize, settingsSplitLayout, SettingsScreen } from '../core/settings/SettingsCategories';
/**
 * 设置页：按 Mobile 的信息架构呈现账号、版本、通知、设备、调试与法律信息。
 *
 * Harmony 独有的 Huawei Push Token 逻辑仍由 TaskCompletionPushService 负责，
 * 本页只调整它的分组、行高和颜色语义；推送开关、token 获取/刷新/删除流程不改。
 */

import { LengthMetrics, router } from '@kit.ArkUI';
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
import {
  UI_LIST_CLICK_EFFECT,
  UI_RADIUS_CONTAINER, UI_RADIUS_CONTROL, UI_RADIUS_PILL,
  uiFontSize, uiLineHeight,
} from '../components/UiKit';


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
  @State pushBridgeError: string = '';
  @State taskCompletionPushToken: string = '';
  @State taskCompletionPushStatus: string = '';

  @StorageProp(READING_SIZE_KEY) private readingSize: number = DEFAULT_READING_SIZE;
  @StorageProp(WORKER_REPORTS_KEY) private oneLineReports: boolean = false;
  @StorageProp(FRIENDLY_STATUS_KEY) private friendlyStatus: boolean = false;
  @StorageProp(DRAWER_RIGHT_KEY) private drawerRight: boolean = false;
  @State private appearanceSaving: boolean = false;

  private async saveAppearance(size: number, friendly: boolean, reports: boolean = this.oneLineReports): Promise<void> {
    if (this.appearanceSaving || (size === this.readingSize && friendly === this.friendlyStatus && reports === this.oneLineReports)) return;
    this.appearanceSaving = true;
    try {
      const appearance = AppServices.instance.readingAppearance;
      if (size !== this.readingSize) await appearance.setReadingSize(size);
      else if (reports !== this.oneLineReports) await appearance.setOneLineReports(reports);
      else await appearance.setFriendlyStatus(friendly);
    } catch (_) {
      uiToast(this.getUIContext(), $r('app.string.reading_appearance_save_failed'));
    } finally {
      this.appearanceSaving = false;
    }
  }

  private async saveDrawerPosition(right: boolean): Promise<void> {
    if (this.appearanceSaving || right === this.drawerRight) return;
    this.appearanceSaving = true;
    try {
      await AppServices.instance.readingAppearance.setDrawerRight(right);
    } catch (_) {
      uiToast(this.getUIContext(), $r('app.string.reading_appearance_save_failed'));
    } finally {
      this.appearanceSaving = false;
    }
  }

  @Builder
  appearanceStatusSample(label: Resource, tone: StatusTone, normal: Resource) {
    Row({ space: 5 }) {
      Circle().width(8).height(8).fill(readingStatusColor(tone, this.friendlyStatus, normal))
        .accessibilityLevel('no')
      Text(label).fontSize(uiFontSize(12)).fontColor($r('app.color.text_secondary'))
    }
  }

  @Builder
  readingAppearanceGroup() {
    UiListGroup({ outlined: true, heading: $r('app.string.appearance_group_reading'),
      footer: $r('app.string.reading_appearance_local') }) {
      Column({ space: 8 }) {
        Text($r('app.string.reading_appearance_size')).fontSize(readingFont(UI_FONT_BODY, this.readingSize))
          .fontColor($r('app.color.text_primary')).width('100%')
        UiSegmented({ labels: ['88%', '94%', '100%', '112%', '125%'], selectedIndex: this.readingSize,
          onSelectionChange: (index: number): void => { void this.saveAppearance(index, this.friendlyStatus); } })
          .constraintSize({ minHeight: 44 }).enabled(!this.appearanceSaving)
      }.width('100%').padding({ left: 16, right: 16, top: 12, bottom: 8 })
      this.settingsDivider()
      VoiceSettingToggleRow({ label: $r('app.string.v171_workerReports'), checkedValue: this.oneLineReports,
        rowEnabled: !this.appearanceSaving,
        onChange: (enabled: boolean): void => { void this.saveAppearance(this.readingSize, this.friendlyStatus, enabled); } })
      this.settingsDivider()
      VoiceSettingToggleRow({ label: $r('app.string.reading_appearance_colors'), checkedValue: this.friendlyStatus,
        rowEnabled: !this.appearanceSaving,
        onChange: (friendly: boolean): void => { void this.saveAppearance(this.readingSize, friendly); } })
      this.settingsDivider()
      Column({ space: 8 }) {
        Text($r('app.string.reading_appearance_preview')).fontSize(readingFont('17fp', this.readingSize))
          .lineHeight(readingFont('27fp', this.readingSize)).fontColor($r('app.color.text_primary')).width('100%')
        Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(14), cross: LengthMetrics.vp(6) } }) {
          this.appearanceStatusSample($r('app.string.reading_appearance_online'), 'positive', $r('app.color.success'))
          this.appearanceStatusSample($r('app.string.reading_appearance_connecting'), 'attention', $r('app.color.warn'))
          this.appearanceStatusSample($r('app.string.reading_appearance_offline'), 'error', $r('app.color.danger'))
        }.width('100%')
      }.width('100%').padding({ left: 16, right: 16, top: 12, bottom: 14 })
    }
  }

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

  private closeRename(): void {
    if (this.renameTimer >= 0) {
      clearTimeout(this.renameTimer);
      this.renameTimer = -1;
    }
    const draft = this.renameDraft.trim();
    if (draft.length > 0 && draft !== this.deviceName().trim()) {
      void this.saveRename(draft, true);
    }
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
  private pageHeader(title: Resource | null, onBack: () => void) {
    SettingsHeader({ heading: title ?? this.categoryTitle(this.category), goBack: onBack })
  }

  @Builder
  private accountHeader() {
    Row({ space: 12 }) {
      AccountAvatar({ name: this.accountNameLabel() }).width(56).height(56)
      Column({ space: 3 }) {
        Text(this.accountNameLabel())
          .fontSize(uiFontSize(17))
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (this.accountEmail.trim().length > 0
          && this.accountEmail.trim() !== this.accountNameLabel()) {
          Text(this.accountEmail)
            .fontSize(uiFontSize(12))
            .fontColor($r('app.color.text_secondary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        Row({ space: 6 }) {
          Circle()
            .width(7)
            .height(7)
            .fill(this.relayStatus === 'online'
              ? readingStatusColor('positive', this.friendlyStatus, $r('app.color.success'))
              : this.relayStatus === 'connecting'
                ? readingStatusColor('attention', this.friendlyStatus, $r('app.color.warn')) : $r('app.color.text_tertiary'))
          Text(`${this.relayLabel()} · ${this.relayDetail()}`)
            .fontSize(uiFontSize(12))
            .lineHeight(uiLineHeight(17))
            .fontColor($r('app.color.text_secondary'))
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .padding({ left: 4, right: 4 })
  }

  @Builder
  private otherSettingsRows() {
    PromptRecommendationSettings({ inlineInSettingsGroup: true })
    this.settingsDivider()
    UiListRow({ label: $r('app.string.settings_audit_language'),
      value: $r('app.string.settings_audit_simplified_chinese') })
  }

  @Builder
  private notificationsGroup() {
    UiListGroup({ outlined: true, heading: '', headingHidden: true }) {
      HarmonySettingsSwitchRow({
        label: $r('app.string.settings_audit_task_notifications'),
        detail: $r('app.string.settings_audit_task_notifications_detail'),
        value: this.taskCompletionPushEnabled,
        rowEnabled: !this.taskCompletionPushBusy,
        onInfo: () => this.showTaskCompletionPushInfo(),
        onChange: (enabled: boolean) => void this.setTaskCompletionPushEnabled(enabled),
      })
      this.settingsDivider()
      Column({ space: 8 }) {
        Text($r('app.string.v162_push_key')).fontSize(uiFontSize(14)).fontColor($r('app.color.text_primary'))
        Row({ space: 8 }) {
          TextInput({ text: this.pushPublicKey, placeholder: $r('app.string.v162_push_key') })
            .backgroundColor(Color.Transparent).fontSize(uiFontSize(13)).fontColor($r('app.color.text_primary'))
            .layoutWeight(1).onChange((value: string) => { this.pushPublicKey = value; })
            .onSubmit(() => void this.savePushKey())
          UiActionButton({ label: $r('app.string.v160_action_save'), onAction: () => void this.savePushKey() })
        }.width('100%')
        if (this.pushBridgeError === 'NOTIFICATION_PROVIDER_NOT_CONFIGURED') {
          Text($r('app.string.v162_push_missing')).fontSize(uiFontSize(12)).fontColor($r('app.color.text_secondary'))
        } else if (this.pushBridgeError) {
          Text(this.pushBridgeError === 'INVALID_PUBLIC_KEY' ? $r('app.string.v162_push_invalid') :
            $r('app.string.v162_push_failed', this.pushBridgeError))
            .fontSize(uiFontSize(12)).fontColor($r('app.color.text_secondary'))
        }
      }.alignItems(HorizontalAlign.Start).width('100%').padding({ left: 16, right: 16, top: 12, bottom: 12 })
      if (this.taskCompletionPushEnabled || this.taskCompletionPushStatus.length > 0) {
        Divider().color($r('app.color.border')).margin({ left: 16, right: 16 })
        Column({ space: 10 }) {
          Row() {
            Text('Push Token')
              .fontSize(uiFontSize(13))
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_primary'))
            Blank()
            if (this.taskCompletionPushStatus.length > 0) {
              Text(this.taskCompletionPushStatus)
                .fontSize(uiFontSize(12))
                .fontColor(this.taskCompletionPushStatus === '已开启'
                  ? $r('app.color.success') : $r('app.color.text_secondary'))
            }
          }
          .width('100%')
          if (this.taskCompletionPushToken.length > 0) {
            Text(this.taskCompletionPushToken)
              .fontSize(uiFontSize(12))
              .fontFamily('monospace')
              .fontColor($r('app.color.code_text'))
              .width('100%')
              .padding(12)
              .backgroundColor($r('app.color.bg_code'))
              .borderRadius(UI_RADIUS_CONTROL)
              .wordBreak(WordBreak.BREAK_ALL)
            Row({ space: 10 }) {
              Button($r('app.string.acct_groupChat_thread_copy'))
                .fontSize(uiFontSize(13))
                .fontColor($r('app.color.text_primary'))
                .backgroundColor($r('app.color.bg_chip'))
                .layoutWeight(1)
                .onClick(() => this.copyTaskCompletionPushToken())
              Button('重新获取')
                .fontSize(uiFontSize(13))
                .fontColor($r('app.color.text_primary'))
                .backgroundColor($r('app.color.bg_chip'))
                .layoutWeight(1)
                .enabled(!this.taskCompletionPushBusy)
                .onClick(() => void this.refreshTaskCompletionPushToken())
            }
            .width('100%')
          }
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 14, bottom: 16 })
      }
    }
  }

  @Builder
  private voiceGroup() {
    UiListGroup({ outlined: true,
      heading: '', headingHidden: true, footer: $r('app.string.settings_voice_local'),
    }) {
      VoiceSettingToggleRow({
        label: $r('app.string.settings_voice_input'), checkedValue: this.voiceInputEnabled,
        rowEnabled: !this.voiceSettingSaving,
        onChange: (value: boolean): void => { void this.changeVoiceSetting(true, value); },
      })
      this.settingsDivider()
      VoiceSettingToggleRow({
        label: $r('app.string.settings_voice_end_cue'), checkedValue: this.voiceEndCueAllowed,
        rowEnabled: !this.voiceSettingSaving && this.voiceInputEnabled,
        onChange: (value: boolean): void => { void this.changeVoiceSetting(false, value); },
      })
      this.settingsDivider()
      UiListRow({
        label: $r('app.string.settings_audit_dictionary'),
        detail: this.voiceStatus(),
        value: $r('app.string.settings_audit_dictionary_count', this.dictionaryEntries.length),
        showChevron: true,
        onRowClick: () => this.openVoiceDictionary(),
      })
    }
  }

  @Builder
  private deviceGroup() {
    UiListGroup({ outlined: true, heading: $r('app.string.settings_audit_device') }) {
      UiListRow({
        label: $r('app.string.settings_audit_device_name'),
        value: this.deviceName(),
        detail: '电脑端授权列表会显示这个名称。',
        showChevron: true,
        onRowClick: () => this.openRename(),
      })
      this.settingsDivider()
      UiListRow({
        label: '被控权限',
        value: '电脑端管理',
        detail: '手机只作为控制端。允许被控、撤销和恢复权限仍在电脑端设置里完成。',
      })
    }
  }

  @Builder
  private otherSettingsGroup() {
    UiListGroup({ outlined: true, heading: '', headingHidden: true }) {
      this.otherSettingsRows()
    }
  }

  @Builder
  private debugGroup() {
    UiListGroup({ outlined: true, heading: '', headingHidden: true }) {
      UiListRow({
        label: $r('app.string.acct_settings_debug_userId'),
        value: this.accountUserId(),
        showChevron: false,
        onRowClick: () => this.copyText(this.accountUserId()),
      })
      this.settingsDivider()
      UiListRow({
        label: $r('app.string.acct_devices_management_fields_deviceId'),
        value: this.deviceId.length > 0 ? this.deviceId : '初始化中',
        showChevron: false,
        onRowClick: () => this.copyText(this.deviceId),
      })
      this.settingsDivider()
      UiListRow({
        label: 'Auth Server',
        value: AppConfig.authApiBaseUrl,
        showChevron: false,
        onRowClick: () => this.copyText(AppConfig.authApiBaseUrl),
      })
      this.settingsDivider()
      UiListRow({ label: $r('app.string.acct_settings_debug_authRegion'), value: AppConfig.region === 'global' ? 'Global' : 'CN' })
      this.settingsDivider()
      UiListRow({
        label: 'Device Link',
        value: this.relayLabel(),
        detail: this.relayDetail(),
      })
    }
  }

  @Builder
  private aboutGroup() {
    UiListGroup({ outlined: true, heading: $r('app.string.settings_audit_about') }) {
      UiListRow({ label: $r('app.string.settings_audit_version'), value: AppConfig.appVersion })
      this.settingsDivider()
      UiListRow({ label: $r('app.string.settings_audit_platform'), value: 'HarmonyOS' })
      this.settingsDivider()
      UiListRow({ label: $r('app.string.settings_audit_usage'), value: $r('app.string.settings_audit_off') })
      this.settingsDivider()
      UiListRow({
        label: $r('app.string.settings_audit_privacy'), showChevron: true,
        onRowClick: () => this.openExternal(legalLink(true)),
      })
      this.settingsDivider()
      UiListRow({
        label: $r('app.string.settings_audit_agreement'), showChevron: true,
        onRowClick: () => this.openExternal(legalLink(false)),
      })
      this.settingsDivider()
      UiListRow({ label: $r('app.string.v167_onboarding_replay'), showChevron: true,
        onRowClick: (): void => { void router.pushUrl({ url: 'pages/OnboardingPage', params: { replay: true } }); } })
      this.settingsDivider()
      UiListRow({ label: $r('app.string.v151_official_feedback'),
        detail: $r('app.string.v151_official_feedback_hint'), showChevron: true,
        onRowClick: (): void => this.openOfficialFeedback() })
      if (AppConfig.region !== 'global') {
        this.settingsDivider()
        UiListRow({ label: $r('app.string.settings_audit_registration'), value: '沪ICP备11033765号-89A' })
      }
    }
  }

  @Builder
  private homeFooter() {
    if (this.deletionAvailable) {
      UiListGroup({ outlined: true, heading: $r('app.string.settings_audit_danger') }) {
        UiListRow({
          label: $r('app.string.settings_audit_delete'), destructive: true, showChevron: true,
          onRowClick: () => this.openDeletion(),
        })
      }
    }

    Column({ space: 10 }) {
      Text('退出只会清除这台手机上的登录态和本地远程镜像，不会影响电脑端任务。')
        .fontSize(uiFontSize(12))
        .lineHeight(uiLineHeight(17))
        .fontColor($r('app.color.text_secondary'))
        .width('100%')
        .padding({ left: 12, right: 12 })
      UiActionButton({ label: this.loggingOut ? $r('app.string.v160_accounts_out') : $r('app.string.v160_accounts_all'), kind: UiActionKind.Danger, actionEnabled: !this.loggingOut, onAction: () => this.logout() }).width('100%')
    }
  }

  private settingsSplit(): boolean {
    return settingsSplitLayout(this.pageWidth);
  }

  private categoryTitle(category: string): string {
    return harmonyV12String(this.getUIContext().getHostContext(), settingsCategoryTitleKey(category));
  }

  private openCategory(category: string): void {
    this.foldedUsageCategory = '';
    if (this.usageOverlayFormId) {
      this.usageOverlayFormId = '';
      this.screen = 'main';
    }
    this.directUsage = false;
    this.usageFormId = '';
    this.category = category;
    if (this.settingsSplit()) return;
    this.screen = settingsCategoryScreen(category);
  }

  @Builder
  private providerSharesPanel(embedded: boolean) {
    ProviderSharesPanel({ embedded: embedded, onClose: (): void => { this.screen = 'main'; },
      registerBack: (handler: (() => boolean) | undefined): void => { this.providerShareBack = handler; } })
  }

  private returnFromSubscreen(): void {
    this.screen = settingsReturnsToCategory(this.category) ? 'category' : 'main';
  }

  @Builder
  private categoryRow(category: string) {
    Column() {
      UiListRow({ label: this.categoryTitle(category), showChevron: !this.settingsSplit(),
        rowEnabled: category !== 'accounts' || !this.loggingOut,
        onRowClick: (): void => this.openCategory(category) })
    }
    .width('100%')
    .backgroundColor(this.settingsSplit() && this.category === category ? $r('app.color.bg_chip') : Color.Transparent)
    .accessibilitySelected(this.settingsSplit() && this.category === category)
  }

  @Builder
  private homeList() {
    Column({ space: 20 }) {
      this.accountHeader()
      UiCard({ inset: 0, outlined: true }) {
        this.categoryRow('accounts')
        ForEach(SETTINGS_SERVICE_CATEGORIES, (category: string) => {
          this.settingsDivider()
          this.categoryRow(category)
        }, (category: string) => category)
      }

      UiCard({ inset: 0, outlined: true }) {
        ForEach(SETTINGS_CATEGORIES, (category: string, index: number) => {
          if (index > 0) {
            this.settingsDivider()
          }
          this.categoryRow(category)
        }, (category: string) => category)
      }

      this.homeFooter()
    }
    .width('100%')
    .padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE, top: 12, bottom: 32 })
  }

  @Builder
  private categoryContent() {
    Column({ space: 20 }) {
      if (this.category === 'accounts') {
        AccountControls({ loggingOut: this.loggingOut })
      } else if (this.category === 'notifications') {
        this.notificationsGroup()
      } else if (this.category === 'appearance') {
        UiListGroup({ outlined: true, heading: $r('app.string.appearance_group_display') }) {
          AppearanceControls()
        }
        WallpaperControl({ inlineChoices: true })
        UiListGroup({ outlined: true, heading: $r('app.string.appearance_group_bubble') }) {
          UserBubblePanel({ showEditor: () => { this.bubbleOpen = true; } })
        }
        AppIconChoice()
        this.readingAppearanceGroup()
        UiListGroup({ outlined: true, heading: $r('app.string.v166_drawer_position') }) {
          UiListRow({ label: $r('app.string.v166_drawer_left'), checkedRow: !this.drawerRight,
            rowEnabled: !this.appearanceSaving, onRowClick: (): void => { void this.saveDrawerPosition(false); } })
          UiListRow({ label: $r('app.string.v166_drawer_right'), checkedRow: this.drawerRight,
            rowEnabled: !this.appearanceSaving, onRowClick: (): void => { void this.saveDrawerPosition(true); } })
        }
      } else if (this.category === 'voice') {
        VoiceSettingsGroup({ revision: this.settingsRevision, visible: this.pageVisible,
          hosts: (): PresenceSnapshot[] => this.desktopDevices() })
        this.voiceGroup()
      } else if (this.category === 'general') {
        NewPermissionGroup()
        this.otherSettingsGroup()
      } else if (this.category === 'connection') {
        RelaySettingsPanel({ hostsOtherSettings: false })
        this.deviceGroup()
      } else if (this.category === 'about') {
        this.aboutGroup()
      } else if (this.category === 'developer') {
        this.debugGroup()
      }
    }
    .width('100%')
    .padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE, top: 12, bottom: 32 })
  }

  @Builder
  private usagePanel(formId: string) {
    UsageDashboardPanel({ active: true, splitPane: this.settingsSplit() && !this.usageOverlayFormId, formId: formId,
      backLabel: uiAccessibleString(this.getUIContext(), $r('app.string.v139_home_back')),
      onBack: (): void => this.leaveUsage() })
      .width('100%').height('100%')
  }

  @Builder
  private categoryScreen() {
    Column() {
      this.pageHeader(null, () => { this.screen = 'main'; })
      Scroll() {
        this.categoryContent()
      }
      .width('100%')
      .layoutWeight(1)
      .align(Alignment.Top)
      .scrollBar(BarState.Auto)
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.bg_page'))
  }

  @Builder
  private settingsSidebar() {
    Column() {
      this.pageHeader($r('app.string.v160_settings_title'), () => router.back())
      Scroll() {
        this.homeList()
      }
      .width('100%')
      .layoutWeight(1)
      .align(Alignment.Top)
      .scrollBar(BarState.Auto)
    }
    .width(SETTINGS_SIDEBAR_WIDTH)
    .height('100%')
    Divider().vertical(true).color($r('app.color.border'))
  }

  private hostedPaneShown(): boolean {
    return settingsCategoryHostsPane(this.category) &&
      (this.screen === 'category' || (this.screen === 'main' && this.settingsSplit()));
  }

  private closeHostedPane(): void {
    if (this.settingsSplit()) this.openCategory(settingsInitialCategory(false));
    else this.screen = 'main';
  }

  @Builder
  private hostedPane() {
    if (this.category === 'devices') {
      DeviceManagementPanel({ paneVisible: this.pageVisible && !this.usageOverlayFormId, backHidden: this.settingsSplit(),
        onClose: (): void => this.closeHostedPane(),
        registerBack: (handler: () => boolean): void => { this.hostedPaneBacks['devices'] = handler; } })
    } else if (this.category === 'plugins') {
      PluginMarketPanel({ paneVisible: this.pageVisible && !this.usageOverlayFormId, backHidden: this.settingsSplit(),
        onClose: (): void => this.closeHostedPane(),
        registerBack: (handler: () => boolean): void => { this.hostedPaneBacks['plugins'] = handler; } })
    } else {
      GiftCardPanel({ backHidden: this.settingsSplit(), onClose: (): void => this.closeHostedPane(),
        registerBack: (handler: () => boolean): void => { this.hostedPaneBacks['giftCard'] = handler; } })
    }
  }

  @Builder
  private hostedScreen() {
    Row() {
      if (this.settingsSplit()) { this.settingsSidebar() }
      Column() { this.hostedPane() }.layoutWeight(1).height('100%')
    }
    .width('100%')
    .height('100%')
    .alignItems(VerticalAlign.Top)
    .backgroundColor($r('app.color.bg_page'))
  }

  @Builder
  private mainScreen() {
    Column() {
      if (this.settingsSplit()) {
        Row() {
          this.settingsSidebar()
          Column() {
            if (this.category === 'usage') {
              this.usagePanel(this.usageFormId)
            } else {
              Text(this.categoryTitle(this.category))
                .fontSize(readingFont(UI_FONT_TITLE_S, this.readingSize))
                .fontWeight(FontWeight.Bold)
                .fontColor($r('sys.color.font_primary'))
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .width('100%')
                .constraintSize({ minHeight: UI_TOUCH_TARGET_MIN })
                .padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE })
                .accessibilityLevel('yes')
              if (settingsCategoryOwnsScroll(this.category)) {
                Column() {
                  this.providerSharesPanel(true)
                }
                .width('100%')
                .layoutWeight(1)
              } else {
                Scroll() {
                  this.categoryContent()
                }
                .width('100%')
                .layoutWeight(1)
                .align(Alignment.Top)
                .scrollBar(BarState.Auto)
              }
            }
          }
          .layoutWeight(1)
          .height('100%')
        }
        .width('100%')
        .height('100%')
        .alignItems(VerticalAlign.Top)
      } else {
        this.pageHeader($r('app.string.v160_settings_title'), () => router.back())
        Scroll() {
          this.homeList()
        }
        .width('100%')
        .layoutWeight(1)
        .align(Alignment.Top)
        .scrollBar(BarState.Auto)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.bg_page'))
  }

  private accountUserId(): string {
    const id = AppServices.instance.auth.cacheAccountId;
    return id.length > 0 ? id : '未同步';
  }

  @Builder
  private settingsDivider() {
    Divider()
      .color($r('app.color.border'))
      .margin({ left: 16 })
  }

  @Builder
  private voiceScreen() {
    Column() {
      this.pageHeader($r('app.string.settings_audit_dictionary'), () => this.returnFromSubscreen())
      Column({ space: 12 }) {
        Column() {
          Row() {
            Text($r('app.string.settings_audit_dictionary_count', this.dictionaryEntries.length))
              .fontSize(uiFontSize(14))
              .fontColor($r('app.color.text_secondary'))
              .layoutWeight(1)
            Button(this.dictionaryRefreshing ? $r('app.string.settings_audit_refreshing') : $r('app.string.settings_audit_refresh'))
              .fontSize(uiFontSize(13))
              .fontColor($r('app.color.text_primary'))
              .backgroundColor($r('app.color.bg_chip'))
              .enabled(!this.dictionaryRefreshing)
              .onClick(() => void this.refreshVoiceDictionary())
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 12, bottom: 12 })

          if (this.dictionaryError) {
            Text($r('app.string.settings_audit_dictionary_error'))
              .fontSize(uiFontSize(12))
              .fontColor($r('app.color.warn'))
              .padding({ left: 16, right: 16, bottom: 10 })
          }
        }
        .width('100%')
        if (this.dictionaryEntries.length === 0) {
          UiEmptyState({ heading: $r('app.string.settings_audit_dictionary_empty'), message: this.voiceStatus(true) })
        } else {
          List({ space: 0 }) {
            ForEach(this.dictionaryEntries, (entry: VoiceDictionaryEntryView) => {
              ListItem() {
                Column({ space: 4 }) {
                  Text(entry.text)
                    .fontSize(uiFontSize(14))
                    .fontColor($r('app.color.text_primary'))
                    .width('100%')
                  if (entry.aliases.length > 0) {
                    Text(`常被听成：${entry.aliases.join('、')}`)
                      .fontSize(uiFontSize(12))
                      .lineHeight(uiLineHeight(17))
                      .fontColor($r('app.color.text_tertiary'))
                      .width('100%')
                  }
                }
                .width('100%')
                .padding({ left: 16, right: 16, top: 14, bottom: 14 })
                .border({ width: { bottom: 1 }, color: { bottom: $r('app.color.border') } })
              }
            }, (entry: VoiceDictionaryEntryView) => entry.key)
          }
          .width('100%')
          .layoutWeight(1)
          .backgroundColor($r('app.color.bg_card'))
          .border({ width: 1, color: $r('app.color.border') })
          .borderRadius(UI_RADIUS_CONTAINER)
          .scrollBar(BarState.Auto)
        }
      }
      .width('100%')
      .layoutWeight(1)
      .padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE, top: 12, bottom: 16 })
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.bg_page'))
  }

  @Builder
  private renameScreen() {
    Column() {
      this.pageHeader($r('app.string.settings_audit_device_name'), () => this.closeRename())
      Column({ space: 8 }) {
        Row({ space: 8 }) {
          TextInput({ placeholder: $r('app.string.settings_audit_device_name'), text: this.renameDraft })
            .backgroundColor(Color.Transparent)
            .fontSize(uiFontSize(16))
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
        .height(56)
        .padding({ left: 16, right: 12 })
        .backgroundColor($r('app.color.bg_chip'))
        .borderRadius(UI_RADIUS_PILL)
        Text(this.renameMessage.length > 0 ? this.renameMessage : $r('app.string.settings_audit_autosave'))
          .fontSize(uiFontSize(12))
          .lineHeight(uiLineHeight(17))
          .fontColor($r('app.color.text_tertiary'))
          .padding({ left: 16, right: 16 })
      }
      .width('100%')
      .padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE, top: 20 })
      Blank()
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.bg_page'))
  }

  @Builder
  private deletionScreen() {
    Column() {
      this.pageHeader($r('app.string.settings_audit_delete'), () => this.screen = 'main')
      Scroll() {
        Column({ space: 16 }) {
          if (this.deletionAvailabilityLoading) {
            Text('正在确认账号状态…')
              .fontSize(uiFontSize(13))
              .fontColor($r('app.color.text_secondary'))
              .padding(16)
          } else if (!this.deletionAvailable) {
            UiListGroup({ outlined: true, heading: '当前无法进行此操作' }) {
              Text('请返回设置页稍后重试。')
                .fontSize(uiFontSize(13))
                .fontColor($r('app.color.text_secondary'))
                .width('100%')
                .padding(16)
            }
          } else if (this.deletionChallenge !== null) {
            UiListGroup({ outlined: true, heading: '验证账号所有权' }) {
              Text(`验证码已发送至 ${this.deletionChallenge.maskedTarget}，10 分钟内有效。`)
                .fontSize(uiFontSize(13))
                .fontColor($r('app.color.text_secondary'))
                .width('100%')
                .padding({ left: 16, right: 16, top: 14 })
              TextInput({ placeholder: $r('app.string.acct_common_settings_contactChange_codePlaceholder'), text: this.deletionCode })
                .type(InputType.Number)
                .fontSize(uiFontSize(17))
                .fontColor($r('app.color.text_primary'))
                .width('calc(100% - 32vp)')
                .margin({ left: 16, right: 16, top: 8, bottom: 16 })
                .maxLength(6)
                .enabled(!this.deletionBusy)
                .onChange((value: string) => this.deletionCode = value.replace(/\D/g, ''))
            }
            Row({ space: 10 }) {
              Stack({ alignContent: Alignment.Center }) {
                if (this.deletionAcknowledged) {
                  SymbolGlyph($r('sys.symbol.checkmark'))
                    .fontSize(uiFontSize(15))
                    .fontColor([$r('app.color.chat_cta_text')])
                }
              }
              .width(24)
              .height(24)
              .backgroundColor(this.deletionAcknowledged ? $r('app.color.danger') : Color.Transparent)
              .border({ width: 1, color: this.deletionAcknowledged
                ? $r('app.color.danger') : $r('app.color.border') })
              .borderRadius(UI_RADIUS_CONTROL)
              Text('我已了解：这台手机会立即退出；30 天内重新登录可撤销；到期后账号将永久删除且无法恢复。')
                .fontSize(uiFontSize(12))
                .lineHeight(uiLineHeight(17))
                .fontColor($r('app.color.text_secondary'))
                .layoutWeight(1)
            }
            .width('100%')
            .padding({ left: 16, right: 16 })
            .onClick(() => this.deletionAcknowledged = !this.deletionAcknowledged)
            UiActionButton({ label: this.deletionBusy ? '确认中' : '确认注销账号', kind: UiActionKind.Danger, actionEnabled: !this.deletionBusy && this.deletionCode.length === 6 && this.deletionAcknowledged, onAction: () => void this.confirmDeletion() }).margin({ left: 16, top: 12 })
            UiActionButton({ label: $r('app.string.acct_common_settings_contactChange_resend'), actionEnabled: !this.deletionBusy, onAction: () => void this.requestDeletionChallenge() }).margin({ left: 16 })
          } else {
            UiListGroup({ outlined: true, heading: '注销前请确认' }) {
              Text('确认后，这台手机立即退出；其他客户端会在登录状态失效后退出。')
                .fontSize(uiFontSize(13))
                .fontColor($r('app.color.text_secondary'))
                .width('100%')
                .padding({ left: 16, right: 16, top: 14 })
              Text('账号进入 30 天等待期；期间重新登录即可取消注销。')
                .fontSize(uiFontSize(13))
                .fontColor($r('app.color.text_secondary'))
                .width('100%')
                .padding({ left: 16, right: 16, top: 8 })
              Text('等待期结束后，Cindy 登录账号将被永久删除。')
                .fontSize(uiFontSize(13))
                .fontColor($r('app.color.text_secondary'))
                .width('100%')
                .padding({ left: 16, right: 16, top: 8, bottom: 14 })
            }
            if (this.deletionAvailability?.manualAppleRevocationRequired === true) {
              Text('使用 Apple 登录的授权可能需要你在 Apple ID 设置中手动停止使用 Cindy。')
                .fontSize(uiFontSize(12))
                .lineHeight(uiLineHeight(17))
                .fontColor($r('app.color.text_secondary'))
                .width('100%')
                .padding({ left: 16, right: 16 })
            }
            Text(`验证码将发送至 ${this.deletionAvailability?.maskedTarget ?? ''}。`)
              .fontSize(uiFontSize(12))
              .fontColor($r('app.color.text_tertiary'))
              .width('100%')
              .padding({ left: 16, right: 16 })
            UiActionButton({ label: this.deletionBusy ? '发送中' : '发送验证码', kind: UiActionKind.Primary, actionEnabled: !this.deletionBusy, onAction: () => void this.requestDeletionChallenge() }).margin({ left: 16 })
          }
          if (this.deletionError.length > 0) {
            Text(this.deletionError)
              .fontSize(uiFontSize(12))
              .lineHeight(uiLineHeight(17))
              .fontColor($r('app.color.danger'))
              .width('100%')
              .padding({ left: 16, right: 16 })
          }
        }
        .width('100%')
        .padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE, top: 12, bottom: 32 })
      }
      .width('100%')
      .layoutWeight(1)
      .scrollBar(BarState.Auto)
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.bg_page'))
  }

  @State private bubbleOpen: boolean = false;
  @State private pageVisible: boolean = false;
  private hostedPaneBacks: Record<string, () => boolean> = {};

  onBackPress(): boolean {
    if (this.usageOverlayFormId) { this.leaveUsage(); return true; }
    if (this.bubbleOpen) { this.bubbleOpen = false; return true; }
    if (this.hostedPaneShown() && this.hostedPaneBacks[this.category]?.()) return true;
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
      if (this.pageWidth > 0) {
        Stack() { this.activeScreen() }.width('100%').height('100%')
          .accessibilityLevel(this.usageOverlayFormId ? 'no-hide-descendants' : 'auto')
      }
      if (this.usageOverlayFormId) {
        Row() {
          if (this.settingsSplit()) { this.settingsSidebar() }
          Column() { this.usagePanel(this.usageOverlayFormId) }.layoutWeight(1).height('100%')
        }.width('100%').height('100%').backgroundColor($r('app.color.bg_page'))
      }
    }
    .width('100%')
    .height('100%')
    .bindContentCover($$this.bubbleOpen, this.bubbleEditorOverlay(),
      uiWindowPaneSheetOptions((): void => { this.bubbleOpen = false; }))
    .onAreaChange((_old: Area, next: Area) => {
      this.resizeSettings(Number(next.width));
    })
    .backgroundColor($r('app.color.bg_page'))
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

  @Builder
  private activeScreen() {
    if (this.hostedPaneShown()) {
      this.hostedScreen();
    } else if (this.screen === 'category' && !this.settingsSplit()) {
      if (this.category === 'usage') { this.usagePanel(this.usageFormId) } else { this.categoryScreen(); }
    } else if (this.screen === 'provider_shares') {
      this.providerSharesPanel(false)
    } else if (this.screen === 'voice') {
      this.voiceScreen();
    } else if (this.screen === 'rename') {
      this.renameScreen();
    } else if (this.screen === 'deletion') {
      this.deletionScreen();
    } else {
      this.mainScreen();
    }
  }
}

@Component
struct HarmonySettingsSwitchRow {
  @StorageProp(READING_SIZE_KEY) private readingSize: number = DEFAULT_READING_SIZE;
  @Prop label: ResourceStr = '';
  @Prop detail: ResourceStr = '';
  @Prop value: boolean = false;
  @Prop rowEnabled: boolean = true;
  onInfo: () => void = () => {
  };
  onChange: (enabled: boolean) => void = (_enabled: boolean) => {
  };

  build() {
    Row({ space: 12 }) {
      Column({ space: 3 }) {
        Row({ space: 4 }) {
          Text(this.label)
            .fontSize(readingFont(UI_FONT_BODY, this.readingSize)).constraintSize({ maxWidth: '80%' })
            .fontColor($r('app.color.text_primary'))
          UiIconButton({ glyph: $r('sys.symbol.info_circle'), label: uiAccessibleString(this.getUIContext(), $r('app.string.settings_audit_notification_info')),
            onAction: this.onInfo })
        }
        if (this.detail !== '') {
          Text(this.detail)
            .fontSize(uiFontSize(12))
            .lineHeight(uiLineHeight(17))
            .fontColor($r('app.color.text_tertiary'))
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      Toggle({ type: ToggleType.Switch, isOn: this.value })
        .selectedColor($r('app.color.accent'))
        .enabled(this.rowEnabled)
        .onChange((enabled: boolean) => this.onChange(enabled))
    }
    .width('100%')
    .constraintSize({ minHeight: 52 })
    .padding({ left: 16, right: 12, top: 10, bottom: 10 })
  }
}

@Component
struct VoiceSettingToggleRow {
  @StorageProp(READING_SIZE_KEY) private readingSize: number = DEFAULT_READING_SIZE;
  @Require @Prop label: ResourceStr = '';
  @Prop checkedValue: boolean = true;
  @Prop rowEnabled: boolean = true;
  onChange: (value: boolean) => void = (_value: boolean): void => {};

  build() {
    Row({ space: UI_SPACE_INLINE }) {
      Text(this.label).fontSize(readingFont(UI_FONT_LIST_TITLE, this.readingSize)).fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary')).layoutWeight(1).accessibilityLevel('no')
      Toggle({ type: ToggleType.Switch, isOn: this.checkedValue })
        .selectedColor($r('app.color.accent'))
        .enabled(this.rowEnabled)
        .accessibilityText(uiAccessibleString(this.getUIContext(), this.label))
        .onChange(this.onChange)
    }
    .width('100%').constraintSize({ minHeight: UI_TOUCH_TARGET_MIN })
    .padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE, top: UI_SPACE_INLINE, bottom: UI_SPACE_INLINE })
  }
}
