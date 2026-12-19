import { ColorMetrics } from '@kit.ArkUI';
import { COMPOSER_DOCK_BLUR_RADIUS, GLASS_CARD_SHEEN_STOP, GLASS_FLOAT_SHEEN_STOP, GLASS_LOCAL_SHADOW_OFFSET_Y, GLASS_LOCAL_SHADOW_RADIUS,
  GLASS_RIM_WIDTH, GLASS_SHADOW_OFFSET_Y, GLASS_SHADOW_RADIUS, UI_GLASS_BLUR_RADIUS, UI_GLASS_SATURATION,
  LOCAL_STATUS_BORDER_WIDTH, STATUS_CAPSULE_BORDER_WIDTH, SURFACE_DISABLED_CONTENT_OPACITY,
  SURFACE_HOVER_OPACITY, SURFACE_PRESSED_OPACITY, SURFACE_SELECTED_OPACITY,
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
  applyNormalAttribute(target: CommonAttribute): void {
    target.borderRadius(sheetSurfaceCorners());
    target.backgroundEffect(glassBackdrop(true));
    target.border({ width: { top: GLASS_RIM_WIDTH, left: GLASS_RIM_WIDTH,
      right: GLASS_RIM_WIDTH, bottom: 0 }, color: glassRim(false) });
    target.shadow(glassSurfaceShadow(false));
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

export class UiCardSurface implements AttributeModifier<CommonAttribute> {
  private onGlass: boolean;
  private outlined: boolean;

  constructor(onGlass: boolean, outlined: boolean) {
    this.onGlass = onGlass;
    this.outlined = outlined;
  }

  applyNormalAttribute(target: CommonAttribute): void {
    if (this.onGlass) {
      target.backgroundColor(Color.Transparent);
      new GlassCardStyle().applyNormalAttribute(target);
      target.clip(true);
    } else {
      target.backgroundColor($r('app.color.bg_card'));
      target.border({ width: this.outlined ? 1 : 0, color: $r('app.color.border') });
      target.borderRadius(this.outlined ? UI_RADIUS_CONTENT : UI_RADIUS_CARD);
    }
  }
}

export function surfaceSelectionFill(selected: boolean): ResourceColor {
  return selected ? brandOverlay(SURFACE_SELECTED_OPACITY) : Color.Transparent;
}

export function brandOverlay(opacity: number): ResourceColor {
  const brand = ColorMetrics.resourceColor($r('app.color.accent'));
  return ColorMetrics.rgba(brand.red, brand.green, brand.blue, opacity).color;
}

export class LocalControl implements AttributeModifier<CommonAttribute> {
  private capsule: boolean;
  private tinted: boolean;
  private selected: boolean;

  constructor(tinted: boolean = false, capsule: boolean = false, selected: boolean = false) {
    this.tinted = tinted;
    this.capsule = capsule;
    this.selected = selected;
  }

  private fill(): ResourceColor {
    if (this.selected) return surfaceSelectionFill(true);
    return this.tinted ? $r('app.color.glass_l3_control_tint') : Color.Transparent;
  }

  applyNormalAttribute(target: CommonAttribute): void {
    target.backgroundColor(this.fill());
    target.border({ width: { top: GLASS_RIM_WIDTH, left: 0, right: 0, bottom: 0 },
      color: { top: $r('app.color.glass_l3_control_rim_top') } });
    target.shadow({ radius: GLASS_LOCAL_SHADOW_RADIUS, offsetX: 0, offsetY: GLASS_LOCAL_SHADOW_OFFSET_Y,
      color: $r('app.color.glass_l3_control_shadow') });
    target.borderRadius(this.capsule ? UI_RADIUS_PILL : UI_RADIUS_CONTENT);
  }
}

export type StatusSurfaceKind = 'turn' | 'thinking' | 'recording';

export function statusSurfaceBlur(kind: StatusSurfaceKind, onDock: boolean): BlurStyle {
  if (onDock) return BlurStyle.NONE;
  return kind === 'thinking' ? BlurStyle.COMPONENT_THIN : BlurStyle.COMPONENT_REGULAR;
}

export class StatusSurface implements AttributeModifier<CommonAttribute> {
  private kind: StatusSurfaceKind;
  private onDock: boolean;

  constructor(kind: StatusSurfaceKind, onDock: boolean = false) {
    this.kind = kind;
    this.onDock = onDock;
  }

  applyNormalAttribute(target: CommonAttribute): void {
    target.borderRadius(UI_RADIUS_PILL);
    target.backgroundBlurStyle(statusSurfaceBlur(this.kind, this.onDock),
      { colorMode: ThemeColorMode.SYSTEM, adaptiveColor: AdaptiveColor.DEFAULT });
    if (this.kind === 'turn') {
      target.backgroundColor($r('app.color.chat_fab_surface'));
      target.border({ width: STATUS_CAPSULE_BORDER_WIDTH, color: $r('app.color.chat_fab_border') });
    } else if (this.kind === 'thinking') {
      target.backgroundColor($r('app.color.composer_glass_surface'));
      target.border({ width: LOCAL_STATUS_BORDER_WIDTH, color: $r('app.color.composer_hairline') });
    } else {
      target.backgroundColor($r('app.color.composer_dock_capsule'));
    }
  }
}

export function surfaceStateLayerOpacity(enabled: boolean, pressed: boolean, hovered: boolean): number {
  if (!enabled) return 0;
  if (pressed) return SURFACE_PRESSED_OPACITY;
  return hovered ? SURFACE_HOVER_OPACITY : 0;
}

export function surfaceContentOpacity(enabled: boolean): number {
  return enabled ? 1 : SURFACE_DISABLED_CONTENT_OPACITY;
}

export class DrawerSurface implements AttributeModifier<CommonAttribute> {
  applyNormalAttribute(target: CommonAttribute): void {
    target.borderRadius({ topRight: UI_RADIUS_SHEET_TOP, bottomRight: UI_RADIUS_SHEET_TOP });
    target.backdropBlur(COMPOSER_DOCK_BLUR_RADIUS);
    target.backgroundColor($r('app.color.composer_dock_capsule'));
    target.shadow(glassSurfaceShadow(false));
    target.border({ width: { right: GLASS_RIM_WIDTH }, color: glassRim(false) });
    target.clip(true);
  }
}
