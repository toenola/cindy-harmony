import { stackPageTransition } from '../components/common/StackPageTransition';
import { router } from '@kit.ArkUI';
import { PluginMarketPanel } from '../components/plugin-market/PluginMarketPanel';

@Entry
@Component
struct PluginPage {
  pageTransition() {
    stackPageTransition(true)
  }

  @State private pageVisible: boolean = false;
  private panelBack?: () => boolean;

  onPageShow(): void { this.pageVisible = true; }

  onPageHide(): void { this.pageVisible = false; }

  onBackPress(): boolean { return this.panelBack?.() ?? false; }

  private requestedDevice(): string {
    return (router.getParams() as Record<string, string>)?.['deviceId'] ?? '';
  }

  build() {
    Column() {
      PluginMarketPanel({ paneVisible: this.pageVisible, initialDeviceId: this.requestedDevice(), onClose: () => router.back(),
        registerBack: (handler: () => boolean): void => { this.panelBack = handler; } })
    }.width('100%').height('100%').backgroundColor($r('app.color.settings_page_surface'))
  }
}
