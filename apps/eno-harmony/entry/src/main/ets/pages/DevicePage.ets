import { stackPageTransition } from '../components/common/StackPageTransition';
import { router } from '@kit.ArkUI';
import { DeviceManagementPanel } from '../components/devices/DeviceManagementPanel';

@Entry
@Component
struct DevicePage {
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
      DeviceManagementPanel({ paneVisible: this.pageVisible, initialDeviceId: this.requestedDevice(), onClose: () => router.back(),
        registerBack: (handler: () => boolean): void => { this.panelBack = handler; } })
    }.width('100%').height('100%').backgroundColor($r('app.color.settings_page_surface'))
  }
}
