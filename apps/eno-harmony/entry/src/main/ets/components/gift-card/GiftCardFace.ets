import { util } from '@kit.ArkTS';
import { bundledGiftCardAmountLayout, GiftAmountLayout, giftCardAmountPath, GiftFace } from '../../core/management/portable';
import { UI_FONT_TITLE_L, UI_RADIUS_CONTENT, UI_SPACE_GROUP } from '../UiKit';

const DEFAULT_FACE = 'cindy';
const CARD_WIDTH = 1200;
const CARD_HEIGHT = 757;
const CARD_MAX_WIDTH = 420;

@Component
export struct GiftCardFace {
  @Prop faceCode: string = DEFAULT_FACE;
  @Prop face: GiftFace | null = null;
  @Prop amount: string = '';
  @Prop spoken: string = '';
  @State private loadedUrl: string = '';
  @State private failedUrl: string = '';

  private remote(): GiftFace | null { return this.face && this.face.code === this.faceCode ? this.face : null; }

  private remoteShown(): boolean {
    const remote = this.remote();
    return remote !== null && remote.imageUrl === this.loadedUrl;
  }

  private bundledImage(): Resource {
    switch (this.faceCode) {
      case 'cat': return $r('app.media.gift_card_cat');
      case 'bell': return $r('app.media.gift_card_bell');
      case 'leap': return $r('app.media.gift_card_leap');
      default: return $r('app.media.gift_card_cindy');
    }
  }

  private printedAmount(): string {
    const layout: GiftAmountLayout | null = this.remoteShown() ? this.remote()!.amount :
      bundledGiftCardAmountLayout(this.faceCode) ?? bundledGiftCardAmountLayout(DEFAULT_FACE);
    const art = giftCardAmountPath(layout, this.amount);
    if (!art) return '';
    const svg = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ' + CARD_WIDTH + ' ' + CARD_HEIGHT + '" width="' + CARD_WIDTH +
      '" height="' + CARD_HEIGHT + '"><path d="' + art.commands + '" fill="' + art.fill + '"/></svg>';
    return 'data:image/svg+xml;base64,' + new util.Base64Helper().encodeToStringSync(new util.TextEncoder().encodeInto(svg));
  }

  build() {
    Column({ space: UI_SPACE_GROUP }) {
      Stack() {
        Image(this.bundledImage()).width('100%').height('100%').objectFit(ImageFit.Cover)
        if (this.remote() && this.remote()!.imageUrl !== this.failedUrl) {
          Image(this.remote()!.imageUrl).width('100%').height('100%').objectFit(ImageFit.Cover)
            .opacity(this.remoteShown() ? 1 : 0)
            .onComplete(() => { this.loadedUrl = this.remote()?.imageUrl ?? ''; })
            .onError(() => { this.failedUrl = this.remote()?.imageUrl ?? ''; })
        }
        if (this.printedAmount()) {
          Image(this.printedAmount()).width('100%').height('100%').objectFit(ImageFit.Fill)
        }
      }
      .width('100%').aspectRatio(CARD_WIDTH / CARD_HEIGHT).constraintSize({ maxWidth: CARD_MAX_WIDTH })
      .borderRadius(UI_RADIUS_CONTENT).border({ width: 1, color: $r('app.color.border') }).clip(true)
      .accessibilityGroup(true).accessibilityText(this.spoken)
      if (!this.printedAmount()) {
        Text(this.amount).fontSize(UI_FONT_TITLE_L).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
          .accessibilityLevel('no')
      }
    }.width('100%').alignItems(HorizontalAlign.Center)
  }
}
