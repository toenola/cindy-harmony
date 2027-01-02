import { BackgroundUpload } from '../core/attachments/BackgroundUpload';
import { BackgroundSendWindow } from '../core/messages/BackgroundSendWindow';
import { AppAppearance } from '../core/settings/AppAppearance';
import { AbilityConstant, Configuration, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { router, window } from '@kit.ArkUI';
import { statusBarForeground } from '../core/SystemBarAppearance';
import { AppServices } from '../core/AppServices';
import { isIncomingShareWant } from '../core/incoming-share/HarmonyIncomingShare';
import {
  taskCompletedPushDataFromWant,
  taskSessionDeepLink,
} from '../core/notifications/TaskCompletionPushModels';
import { safeErrorMessage } from '../core/tasks/TaskModels';
import { UI_APP_FOREGROUND_STORAGE_KEY, UI_COLOR_MODE_STORAGE_KEY, setSystemFontSizeScale } from '../components/UiKit';
import { formInfo } from '@kit.FormKit';

const DOMAIN = 0x0000;

export default class EntryAbility extends UIAbility {
  private sendWindow: BackgroundSendWindow = new BackgroundSendWindow();
  private mainWindowStage: window.WindowStage | null = null;

  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    const reason = launchParam.lastExitReason;
    AppServices.instance.skipLastViewRestore = reason === AbilityConstant.LastExitReason.CPP_CRASH
      || reason === AbilityConstant.LastExitReason.JS_ERROR || reason === AbilityConstant.LastExitReason.APP_FREEZE
      || reason === AbilityConstant.LastExitReason.ABILITY_NOT_RESPONDING;
    BackgroundUpload.context = this.context.getApplicationContext();
    void AppServices.instance.receiveIncomingShare(this.context, want);
    this.acceptUsageCardWant(want);
    this.acceptDeepLinkWant(want);
    AppServices.instance.taskCompletionPush.attachAbility(this);
    try {
      AppAppearance.instance.initialize(this.context);
    } catch (err) {
      hilog.error(DOMAIN, 'CindyHarmony', 'Failed to set colorMode. Cause: %{public}s', safeErrorMessage(err));
    }
    hilog.info(DOMAIN, 'CindyHarmony', '%{public}s', 'Ability onCreate');
    // 首帧前先记录系统字体缩放，避免放大字号下模型元信息一开始就被截断。
    setSystemFontSizeScale(this.context.config.fontSizeScale);
  }

  onNewWant(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    if (isIncomingShareWant(want)) {
      void AppServices.instance.receiveIncomingShare(this.context, want).then((): void => {
        this.openHomeForWant(false);
      });
      return;
    }
    const card = this.acceptUsageCardWant(want);
    const services = AppServices.instance;
    if (!card && typeof want.uri === 'string' && services.acceptProviderShareUri(want.uri)) {
      const page = router.getState().name;
      if (page !== 'Index' && page !== 'ProviderShareInvitationPage' &&
        services.providerShareLinks.takePresentation(services.providerShareOwner)) {
        void router.pushUrl({ url: 'pages/ProviderShareInvitationPage' });
      }
      return;
    }
    if (card && services.visibleUsageSettings && router.getState().name === 'SettingsPage') {
      const target = services.consumeUsageCardTarget();
      if (target) {
        services.visibleUsageSettings(target.formId);
        return;
      }
    }
    if (card) {
      this.openHomeForWant(true);
      return;
    }
    const page = router.getState().name;
    const onScreen = this.homeOnScreen();
    if (this.acceptDeepLinkWant(want, !onScreen)) {
      if (onScreen && !services.hasPendingRelayLink()) return;
      if (page !== 'TaskListPage' && services.auth.isLoggedIn && !services.hasPendingRelayLink()) {
        if (router.getState().name === page) this.openHomeForWant(false);
        return;
      }
      router.replaceUrl({ url: services.auth.isLoggedIn
        ? (services.hasPendingRelayLink() ? 'pages/SettingsPage' : 'pages/TaskListPage')
        : 'pages/LoginPage', params: { replacing: true } });
    }
  }

  private homeOnScreen(): boolean {
    const services = AppServices.instance;
    return router.getState().name === 'TaskListPage' && services.auth.isLoggedIn && !services.hasPendingRelayLink()
      && !services.taskAccountTransition.active;
  }

  private openHomeForWant(refreshCurrent: boolean): void {
    if (!AppServices.instance.auth.isLoggedIn) {
      void router.replaceUrl({ url: 'pages/LoginPage' });
      return;
    }
    const home = 'pages/TaskListPage';
    if (router.getState().name === 'TaskListPage') {
      if (!refreshCurrent) return;
      if (this.homeOnScreen()) AppServices.instance.announceTarget();
      else void router.replaceUrl({ url: home });
    } else if (router.getStateByUrl(home).length > 0) {
      router.back({ url: home });
    } else {
      void router.replaceUrl({ url: home });
    }
  }

  onDestroy(): void {
    this.sendWindow.end();
    AppServices.instance.taskCompletionPush.detachAbility();
    hilog.info(DOMAIN, 'CindyHarmony', '%{public}s', 'Ability onDestroy');
  }

  private acceptUsageCardWant(want: Want): boolean {
    if (AppServices.instance.acceptQuickAction(want.parameters?.['quickAction'], want.parameters?.['quickForm'])) return true;
    const raw = want.parameters?.['usageCardId'] ?? want.parameters?.[formInfo.FormParam.EDIT_FORM_KEY]
      ?? want.parameters?.[formInfo.FormParam.IDENTITY_KEY] ?? want.parameters?.['formId'];
    return typeof raw === 'string' && AppServices.instance.acceptUsageCard(raw);
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    // Main window is created, set main page for this ability
    hilog.info(DOMAIN, 'CindyHarmony', '%{public}s', 'Ability onWindowStageCreate');
    this.mainWindowStage = windowStage;
    this.publishColorMode();

    windowStage.loadContent('pages/Index', (err) => {
      if (err.code) {
        hilog.error(DOMAIN, 'CindyHarmony', 'Failed to load the content. Cause: %{public}s', safeErrorMessage(err));
        return;
      }
      hilog.info(DOMAIN, 'CindyHarmony', 'Succeeded in loading the content.');
      void this.applySystemBarAppearance(windowStage);
    });
  }

  onWindowStageDestroy(): void {
    // Main window is destroyed, release UI related resources
    this.mainWindowStage = null;
    hilog.info(DOMAIN, 'CindyHarmony', '%{public}s', 'Ability onWindowStageDestroy');
  }

  onForeground(): void {
    // Ability has brought to foreground
    hilog.info(DOMAIN, 'CindyHarmony', '%{public}s', 'Ability onForeground');
    if (this.mainWindowStage !== null) {
      void this.applySystemBarAppearance(this.mainWindowStage);
    }
    // 回前台：立即重连（后台期间 WS 可能已断），并触发重连后的订阅恢复。
    AppServices.instance.onAppForeground();
    this.sendWindow.end();
    this.publishColorMode();
    AppStorage.setOrCreate<boolean>(UI_APP_FOREGROUND_STORAGE_KEY, true);
  }

  onConfigurationUpdate(configuration: Configuration): void {
    AppAppearance.instance.syncSystemLanguage();
    // 运行时切换深浅色：同步刷新系统状态栏/导航栏配色，避免图标与背景同色不可见。
    if (this.mainWindowStage !== null) {
      void this.applySystemBarAppearance(this.mainWindowStage, configuration.colorMode);
    }
    // 系统字体缩放变化后，随字号增长的容器上限要跟着更新，避免元信息被截断。
    setSystemFontSizeScale(this.context.config.fontSizeScale);
    // Canvas 绘制的富组件图形不会自动跟随资源色，靠这个代次触发重绘。
    this.publishColorMode(configuration.colorMode);
  }

  private publishColorMode(mode: number | undefined = this.context.config.colorMode): void {
    AppStorage.setOrCreate<number>(UI_COLOR_MODE_STORAGE_KEY, mode !== undefined ? mode : -1);
  }

  onBackground(): void {
    this.sendWindow.begin(AppServices.instance.inputQueue, AppServices.instance.newSessionCreations,
      (): void => AppServices.instance.releaseBackgroundSend());
    // Ability has back to background
    hilog.info(DOMAIN, 'CindyHarmony', '%{public}s', 'Ability onBackground');
    // 富组件视图值与 Mobile 一致：离开前台时落盘。
    void AppServices.instance.richAnswerMemory.flush();
    // 退后台释放分享位图与临时文件，避免长会话分享图在后台继续占用内存。
    AppServices.instance.onAppBackground(this.sendWindow.expiresAt);
    AppStorage.setOrCreate<boolean>(UI_APP_FOREGROUND_STORAGE_KEY, false);
  }

  private async applySystemBarAppearance(windowStage: window.WindowStage,
    colorMode: number | undefined = this.context.config.colorMode): Promise<void> {
    try {
      const resourceManager = this.context.resourceManager;
      // 状态栏保持透明，由 HdsNavigation 的沉浸材质连续绘制到屏幕顶端；
      // 底部导航栏仍使用页面语义背景，避免手势区透出不相关内容。
      const barColor = this.colorToHex(resourceManager.getColorByNameSync('bg_page'));
      const navigationBarContentColor = this.colorToHex(resourceManager.getColorByNameSync('text_primary'));
      const isDarkMode = colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
      // 系统栏背景越深，图标越需要亮色；浅色背景则用暗色图标。
      const lightIcon = isDarkMode;
      const mainWindow = await windowStage.getMainWindow();
      await mainWindow.setWindowSystemBarProperties({
        statusBarColor: '#00000000',
        statusBarContentColor: statusBarForeground(colorMode),
        navigationBarColor: barColor,
        navigationBarContentColor: navigationBarContentColor,
        isNavigationBarLightIcon: lightIcon,
      });
    } catch (err) {
      hilog.error(DOMAIN, 'CindyHarmony',
        'Failed to apply system bar appearance. Cause: %{public}s', safeErrorMessage(err));
    }
  }

  private acceptDeepLinkWant(want: Want, deferChatInvitation: boolean = false): boolean {
    if (typeof want.uri === 'string' && want.uri.length > 0) {
      if (AppServices.instance.acceptDeepLinkUri(want.uri, deferChatInvitation)) return true;
    }
    const pushData = taskCompletedPushDataFromWant(want);
    if (pushData === null) return false;
    if (pushData.group) {
      AppServices.instance.queueGroupPush(pushData.group);
      if (!deferChatInvitation) AppServices.instance.announceTarget();
      return true;
    }
    return AppServices.instance.acceptDeepLinkUri(taskSessionDeepLink(pushData));
  }

  private colorToHex(color: number): string {
    // Resource colors may arrive as signed ARGB32 values; normalize before formatting.
    const normalized = color >>> 0;
    let hex = normalized.toString(16);
    while (hex.length < 6) {
      hex = `0${hex}`;
    }
    return `#${hex.substring(hex.length - 6)}`;
  }
}
