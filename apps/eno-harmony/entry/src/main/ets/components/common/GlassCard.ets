import { UI_COLOR_MODE_STORAGE_KEY } from '../UiKit';
import { GlassCardStyle } from './UiSurfaceModifiers';

@Component
export struct GlassCard {
  @StorageProp(UI_COLOR_MODE_STORAGE_KEY) private glassColorMode: number = -1;
  @Prop fillHeight: boolean = false;
  @BuilderParam content: () => void = this.empty;

  @Builder
  private empty() {}

  build() {
    Column() { this.content() }
      .width('100%')
      .height(this.fillHeight ? '100%' : undefined)
      .attributeModifier(new GlassCardStyle(this.glassColorMode))
      .clip(true)
  }
}
