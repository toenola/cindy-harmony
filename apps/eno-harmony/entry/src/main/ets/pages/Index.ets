import { coldStartup, STARTUP_PHASE, StartupSplash } from '../components/common/StartupSplash';
import { harmonyV12String } from '../core/HarmonyStrings';
import { accessibility } from '@kit.AccessibilityKit';
import { router } from '@kit.ArkUI';
import { AppServices } from '../core/AppServices';
import { UI_ICON_SIZE_STANDARD } from '../components/UiKit';

@Entry
@Component
struct Index {
  @StorageProp(STARTUP_PHASE) phase: string = 'idle';
  @State retrying: boolean = false;
  @State bootError: string = '';

  aboutToAppear(): void {
    let reduced = false;
    try { reduced = accessibility.isAnimationReduceEnabledSync(); } catch (_) {}
    coldStartup.start(reduced);
    this.bootstrap();
  }

  private async bootstrap(): Promise<void> {
    this.retrying = this.bootError.length > 0;
    this.bootError = '';
    try {
      await AppServices.instance.init(getContext(this));
      const restored = await AppServices.instance.auth.restoreSession();
      if (!restored) await AppServices.instance.composerDrafts.clearExisting();
      else if (AppServices.instance.usageCardOwner) {
        await AppServices.instance.composerDrafts.claimExisting().catch((): void => {});
      }
      await AppServices.instance.accountClientsReady();
      if (restored) {
        await AppServices.instance.restoreTaskListSnapshot();
        const landing = await AppServices.instance.landingPage();
        AppServices.instance.client.start();
        await router.replaceUrl({ url: landing, params: { coldSplash: true } });
      } else {
        const handoff = coldStartup.handOff();
        await router.replaceUrl({ url: 'pages/LoginPage', params: { coldSplash: handoff } });
      }
    } catch (e) {
      coldStartup.finish();
      this.bootError = harmonyV12String(getContext(this), 'v160_boot_failed');
    } finally {
      this.retrying = false;
    }
  }

  onBackPress(): boolean {
    return this.retrying || this.phase === 'waiting' || this.phase === 'fading' || this.phase === 'handoff';
  }

  pageTransition() {
    PageTransitionExit({ type: RouteType.Push, duration: 0 }).opacity(1)
  }

  build() {
    Stack() {
      if (this.phase === 'done' && !this.bootError && !this.retrying) {
        LoadingProgress().width(UI_ICON_SIZE_STANDARD).height(UI_ICON_SIZE_STANDARD).color($r('app.color.text_secondary'))
      } else {
        StartupSplash({ error: this.bootError, retry: () => { void this.bootstrap(); } })
      }
    }.width('100%').height('100%').backgroundColor($r('app.color.start_window_background'))
  }
}
