import { AppServices } from '../../core/AppServices';
import { UI_RADIUS_PILL } from '../common/UiSurfaceTokens';
import { UI_FONT_BODY } from '../UiKit';

@Component
export struct AccountAvatar {
  @Prop name: string = '';
  @State private url: string = '';
  @State private failed: boolean = false;
  private unsubscribe?: () => void;

  aboutToAppear(): void {
    const auth = AppServices.instance.auth;
    this.url = auth.avatarUrl.trim();
    this.unsubscribe = auth.onChanged(() => {
      const url = auth.avatarUrl.trim();
      if (url === this.url) return;
      this.url = url;
      this.failed = false;
    });
  }

  aboutToDisappear(): void {
    this.unsubscribe?.();
  }

  build() {
    Stack() {
      Text((Array.from(this.name.trim())[0] ?? '?').toUpperCase())
        .fontSize(UI_FONT_BODY).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
      if (this.url && !this.failed) {
        Image(this.url).width('100%').height('100%').objectFit(ImageFit.Cover)
          .onError(() => { this.failed = true; })
      }
    }.width('100%').height('100%').backgroundColor($r('app.color.bg_chip')).borderRadius(UI_RADIUS_PILL).clip(true)
  }
}
