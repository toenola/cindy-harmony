import { GlassCardStyle } from './UiSurfaceModifiers';

@Component
export struct GlassCard {
  @Prop fillHeight: boolean = false;
  @BuilderParam content: () => void = this.empty;

  @Builder
  private empty() {}

  build() {
    Column() { this.content() }
      .width('100%')
      .height(this.fillHeight ? '100%' : undefined)
      .attributeModifier(new GlassCardStyle())
      .clip(true)
  }
}
