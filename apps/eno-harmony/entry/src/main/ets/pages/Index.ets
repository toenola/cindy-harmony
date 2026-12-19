import { coldStartup, STARTUP_PHASE, StartupSplash } from '../components/common/StartupSplash';
import { readAppIcons } from '../components/auth/AppIconChoice';
import { harmonyV12String } from '../core/HarmonyStrings';
/**
 * 入口页：初始化服务 + 会话恢复 → 路由到登录页或首页。
 */

import { router } from '@kit.ArkUI';
import { AppServices } from '../core/AppServices';
import { UiActionButton, UiActionKind } from '../components/common/UiActions';
import { UI_FONT_SECONDARY, UI_FONT_TITLE_M, UI_SPACE_PAGE } from '../components/UiKit';

@Entry
@Component
struct Index {
  @StorageProp(STARTUP_PHASE) phase: string = 'idle';
  @State booting: boolean = true;
  @State bootError: string = '';

  aboutToAppear(): void {
    coldStartup.start();
    void readAppIcons().catch((): void => {});
    this.bootstrap();
  }

  private async bootstrap(): Promise<void> {
    this.booting = true;
    this.bootError = '';
    try {
      await AppServices.instance.init(getContext(this));
      const restored = await AppServices.instance.auth.restoreSession();
      await AppServices.instance.accountClientsReady();
      if (restored) {
        // 先画 last-known 列表，再连 relay 用远端权威快照对账。
        await AppServices.instance.restoreTaskListSnapshot();
        AppServices.instance.client.start();
        router.replaceUrl({ url: 'pages/TaskListPage' });
      } else {
        coldStartup.finish();
        router.replaceUrl({ url: 'pages/LoginPage' });
      }
    } catch (e) {
      coldStartup.finish();
      this.bootError = harmonyV12String(getContext(this), 'v160_boot_failed');
      this.booting = false;
    }
  }

  onBackPress(): boolean {
    return this.phase === 'waiting' || this.phase === 'fading';
  }

  build() {
    Stack() {
      if (this.phase === 'waiting' || this.phase === 'fading') {
        StartupSplash()
      } else {
        Column({ space: UI_SPACE_PAGE }) {
          Text('Cindy Harmony')
            .fontSize(UI_FONT_TITLE_M)
            .fontWeight(FontWeight.Bold)
          if (this.booting) {
            LoadingProgress()
              .width(40)
              .height(40)
          }
          if (this.bootError.length > 0) {
            UiActionButton({ label: $r('app.string.v160_action_retry'), kind: UiActionKind.Primary, onAction: () => { void this.bootstrap(); } })
            Text(this.bootError)
              .fontSize(UI_FONT_SECONDARY)
              .fontColor($r('app.color.danger'))
          }
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .backgroundColor($r('app.color.bg_page'))
      }
    }.width('100%').height('100%')
  }
}
