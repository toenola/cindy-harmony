import { stackPageTransition } from '../components/common/StackPageTransition';
import { router } from '@kit.ArkUI';
import { GiftCardPanel } from '../components/gift-card/GiftCardPanel';

@Entry
@Component
struct GiftCardPage {
  pageTransition() {
    stackPageTransition(true)
  }

  private panelBack?: () => boolean;

  onBackPress(): boolean { return this.panelBack?.() ?? false; }

  build() {
    Column() {
      GiftCardPanel({ onClose: () => router.back(),
        registerBack: (handler: () => boolean): void => { this.panelBack = handler; } })
    }.width('100%').height('100%').backgroundColor($r('app.color.settings_page_surface'))
  }
}
