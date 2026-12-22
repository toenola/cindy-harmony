import { UI_RADIUS_SMALL_CONTROL } from '../UiKit';

@Component
export struct PluginIcon {
  @Prop @Watch('restart') sources: string[] = [];
  @Prop extent: number = 44;
  @State private failed: number = 0;

  private restart(): void { this.failed = 0; }

  build() {
    Stack() {
      if (this.failed < this.sources.length) {
        Image(this.sources[this.failed]).width('100%').height('100%').objectFit(ImageFit.Cover)
          .onError(() => { this.failed += 1; })
      } else {
        SymbolGlyph($r('sys.symbol.puzzle')).fontSize(this.extent / 2).fontColor([$r('app.color.text_secondary')])
      }
    }
    .width(this.extent).height(this.extent).flexShrink(0)
    .backgroundColor($r('app.color.bg_chip')).borderRadius(UI_RADIUS_SMALL_CONTROL).clip(true)
    .accessibilityLevel('no')
  }
}
