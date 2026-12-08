export const GLASS_RIM_WIDTH = '1px';
export const GLASS_SHADOW_RADIUS = 24;
export const GLASS_SHADOW_OFFSET_Y = 6;

export function glassRimColors(): EdgeColors {
  return {
    top: $r('app.color.glass_rim_top'),
    left: $r('app.color.glass_rim_side'),
    right: $r('app.color.glass_rim_side'),
    bottom: $r('app.color.glass_rim_bottom'),
  };
}

export function glassChipRimColors(): EdgeColors {
  return {
    top: $r('app.color.glass_rim_top'),
    left: $r('app.color.glass_chip_rim_side'),
    right: $r('app.color.glass_chip_rim_side'),
    bottom: $r('app.color.glass_chip_rim_bottom'),
  };
}

export function glassChipShadow(): ShadowOptions {
  return { radius: GLASS_SHADOW_RADIUS, offsetX: 0, offsetY: GLASS_SHADOW_OFFSET_Y, color: $r('app.color.glass_chip_shadow') };
}

export function glassShadow(): ShadowOptions {
  return { radius: GLASS_SHADOW_RADIUS, offsetX: 0, offsetY: GLASS_SHADOW_OFFSET_Y, color: $r('app.color.glass_shadow') };
}

export function glassCardSheen(): LinearGradientOptions {
  return {
    direction: GradientDirection.Bottom,
    colors: [[$r('app.color.glass_content_card_sheen'), 0], [$r('app.color.glass_content_card'), 0.45],
      [$r('app.color.glass_content_card'), 1]],
  };
}

export function glassChipSheen(): LinearGradientOptions {
  return {
    direction: GradientDirection.Bottom,
    colors: [[$r('app.color.glass_floating_chip_sheen'), 0], [$r('app.color.glass_floating_chip'), 0.6],
      [$r('app.color.glass_floating_chip'), 1]],
  };
}
