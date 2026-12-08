import { GLASS_CARD_SHEEN_STOP, GLASS_FLOAT_SHEEN_STOP, GLASS_LOCAL_SHADOW_OFFSET_Y, GLASS_LOCAL_SHADOW_RADIUS,
  GLASS_RIM_WIDTH, GLASS_SHADOW_OFFSET_Y, GLASS_SHADOW_RADIUS, UI_GLASS_BLUR_RADIUS, UI_GLASS_SATURATION,
  UI_RADIUS_CARD, UI_RADIUS_CONTENT, UI_RADIUS_NONE, UI_RADIUS_PILL, UI_RADIUS_SHEET_TOP } from './UiSurfaceTokens';

export function glassBackdrop(sheet: boolean): BackgroundEffectOptions {
  if (sheet) {
    return { radius: UI_GLASS_BLUR_RADIUS, saturation: UI_GLASS_SATURATION, color: $r('app.color.glass_l1_base_tint') };
  }
  return { radius: UI_GLASS_BLUR_RADIUS, saturation: UI_GLASS_SATURATION };
}

export function sheetSurfaceCorners(): BorderRadiuses {
  return { topLeft: UI_RADIUS_SHEET_TOP, topRight: UI_RADIUS_SHEET_TOP,
    bottomLeft: UI_RADIUS_NONE, bottomRight: UI_RADIUS_NONE };
}

function glassRim(floating: boolean): EdgeColors {
  const side = floating ? $r('app.color.glass_l1_float_rim_side') : $r('app.color.glass_rim_side');
  return {
    top: $r('app.color.glass_rim_top'), left: side, right: side,
    bottom: floating ? $r('app.color.glass_l1_float_rim_bottom') : $r('app.color.glass_rim_bottom')
  };
}

export function glassSurfaceShadow(floating: boolean): ShadowOptions {
  return { radius: GLASS_SHADOW_RADIUS, offsetX: 0, offsetY: GLASS_SHADOW_OFFSET_Y,
    color: floating ? $r('app.color.glass_l1_float_shadow') : $r('app.color.glass_shadow') };
}

export function glassSurfaceSheen(floating: boolean): LinearGradientOptions {
  const tint = floating ? $r('app.color.glass_l1_float_tint') : $r('app.color.glass_l2_card_tint');
  const sheen = floating ? $r('app.color.glass_l1_float_sheen') : $r('app.color.glass_l2_card_sheen');
  return {
    direction: GradientDirection.Bottom,
    colors: [[sheen, 0], [tint, floating ? GLASS_FLOAT_SHEEN_STOP : GLASS_CARD_SHEEN_STOP], [tint, 1]]
  };
}

export class SheetBase implements AttributeModifier<CommonAttribute> {
  enabled: boolean;
  constructor(enabled: boolean) { this.enabled = enabled; }

  applyNormalAttribute(target: CommonAttribute): void {
    if (this.enabled) {
      target.borderRadius(sheetSurfaceCorners());
      target.backgroundEffect(glassBackdrop(true));
      target.border({ width: { top: GLASS_RIM_WIDTH, left: GLASS_RIM_WIDTH,
        right: GLASS_RIM_WIDTH, bottom: 0 }, color: glassRim(false) });
      target.shadow(glassSurfaceShadow(false));
    } else {
      target.borderRadius(UI_RADIUS_NONE);
      target.backgroundEffect({ radius: 0 });
      target.border({ width: 0 });
      target.shadow({ radius: 0 });
    }
  }
}

export class FloatingGlass implements AttributeModifier<CommonAttribute> {
  applyNormalAttribute(target: CommonAttribute): void {
    target.backgroundEffect(glassBackdrop(false));
    target.linearGradient(glassSurfaceSheen(true));
    target.border({ width: GLASS_RIM_WIDTH, color: glassRim(true) });
    target.shadow(glassSurfaceShadow(true));
    target.borderRadius(UI_RADIUS_PILL);
  }
}

export class GlassCardStyle implements AttributeModifier<CommonAttribute> {
  applyNormalAttribute(target: CommonAttribute): void {
    target.linearGradient(glassSurfaceSheen(false));
    target.border({ width: GLASS_RIM_WIDTH, color: glassRim(false) });
    target.borderRadius(UI_RADIUS_CARD);
    target.shadow(glassSurfaceShadow(false));
  }
}

export class LocalControl implements AttributeModifier<CommonAttribute> {
  applyNormalAttribute(target: CommonAttribute): void {
    target.backgroundColor($r('app.color.glass_l3_control_tint'));
    target.border({ width: { top: GLASS_RIM_WIDTH, left: 0, right: 0, bottom: 0 },
      color: { top: $r('app.color.glass_l3_control_rim_top') } });
    target.shadow({ radius: GLASS_LOCAL_SHADOW_RADIUS, offsetX: 0, offsetY: GLASS_LOCAL_SHADOW_OFFSET_Y,
      color: $r('app.color.glass_l3_control_shadow') });
    target.borderRadius(UI_RADIUS_CONTENT);
  }
}
