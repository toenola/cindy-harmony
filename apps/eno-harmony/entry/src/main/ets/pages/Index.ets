import { coldStartup, STARTUP_PHASE, StartupSplash } from '../components/common/StartupSplash';
import { CURRENT_APP_ICON, readAppIcons } from '../components/auth/AppIconChoice';
import { harmonyV12String } from '../core/HarmonyStrings';
import { accessibility } from '@kit.AccessibilityKit';
import { UI_CURVE_EXIT } from '../components/common/UiSurfaceTokens';
import { router } from '@kit.ArkUI';
import { AppServices } from '../core/AppServices';
import { UI_ICON_SIZE_STANDARD } from '../components/UiKit';

@Entry
@Component
struct Index {
  @StorageProp(STARTUP_PHASE) phase: string = 'idle';
  @State openingLogin: boolean = false;
  @State retrying: boolean = false;
  @State bootError: string = '';

  aboutToAppear(): void {
    let reduced = false;
    try { reduced = accessibility.isAnimationReduceEnabledSync(); } catch (_) {}
    coldStartup.start(reduced);
    void readAppIcons().then(() => coldStartup.iconLoaded(AppStorage.get<string>(CURRENT_APP_ICON) ?? ''))
      .catch(() => coldStartup.iconLoaded(''));
    this.bootstrap();
  }

  private async bootstrap(): Promise<void> {
    this.retrying = this.bootError.length > 0;
    this.bootError = '';
    try {
      await AppServices.instance.init(getContext(this));
      const restored = await AppServices.instance.auth.restoreSession();
      await AppServices.instance.accountClientsReady();
      if (restored) {
        await AppServices.instance.restoreTaskListSnapshot();
        AppServices.instance.client.start();
        router.replaceUrl({ url: 'pages/TaskListPage', params: { coldSplash: true } });
      } else {
        this.openingLogin = this.phase === 'waiting';
        coldStartup.release(() => { router.replaceUrl({ url: 'pages/LoginPage', params: { coldSplash: this.openingLogin } }); });
      }
    } catch (e) {
      coldStartup.finish();
      this.bootError = harmonyV12String(getContext(this), 'v160_boot_failed');
    } finally {
      this.retrying = false;
    }
  }

  onBackPress(): boolean {
    return this.retrying || this.phase === 'waiting' || this.phase === 'fading';
  }

  pageTransition() {
    if (this.openingLogin) {
      PageTransitionExit({ type: RouteType.Push, duration: coldStartup.fadeMs, curve: UI_CURVE_EXIT }).opacity(0)
    } else {
      PageTransitionExit({ type: RouteType.Push, duration: 0 }).opacity(1)
    }
  }

  build() {
    Stack() {
      if (this.phase === 'done' && !this.openingLogin && !this.bootError && !this.retrying) {
        LoadingProgress().width(UI_ICON_SIZE_STANDARD).height(UI_ICON_SIZE_STANDARD).color($r('app.color.text_secondary'))
      } else {
        StartupSplash({ error: this.bootError, retrying: this.retrying, retry: () => { void this.bootstrap(); } })
      }
    }.width('100%').height('100%').backgroundColor($r('app.color.start_window_background'))
  }
}
