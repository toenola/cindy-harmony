import { SURFACE_LIST_DIVIDER_END, SURFACE_LIST_DIVIDER_START, SURFACE_LIST_DIVIDER_WIDTH } from './UiSurfaceTokens';

export function glassListDividerColor(): Resource {
  return $r('app.color.border');
}

@Component
export struct GlassListDivider {
  @Prop start: number = SURFACE_LIST_DIVIDER_START;

  build() {
    Divider().strokeWidth(SURFACE_LIST_DIVIDER_WIDTH)
      .color(glassListDividerColor()).margin({ left: this.start, right: SURFACE_LIST_DIVIDER_END })
      .accessibilityLevel('no')
  }
}
