import { GlassCardStyle } from './UiSurfaceModifiers';

@Component
export struct GlassCard {
  @BuilderParam content: () => void = this.empty;

  @Builder
  private empty() {}

  build() {
    Column() { this.content() }
      .width('100%')
      .attributeModifier(new GlassCardStyle())
      .clip(true)
  }
}
