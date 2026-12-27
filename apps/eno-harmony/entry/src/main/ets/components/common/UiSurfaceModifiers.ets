import { ColorMetrics } from '@kit.ArkUI';
import { DRAWER_GLASS_LEVEL, FLOATING_GLASS_LEVEL, GlassLevel, glassBlurRadius, SHEET_GLASS_LEVEL, GLASS_CARD_SHEEN_STOP,
  PANE_GLASS_BRIGHTNESS_DARK, PANE_GLASS_BRIGHTNESS_LIGHT, PANE_GLASS_LEVEL,
  GLASS_LOCAL_SHADOW_OFFSET_Y, GLASS_LOCAL_SHADOW_RADIUS, GLASS_RIM_WIDTH, GLASS_SHADOW_OFFSET_Y, GLASS_SHADOW_RADIUS,
  LOCAL_STATUS_BORDER_WIDTH, STATUS_CAPSULE_BORDER_WIDTH, SURFACE_DISABLED_CONTENT_OPACITY,
  SURFACE_HOVER_OPACITY, SURFACE_PRESSED_OPACITY, SURFACE_SELECTED_OPACITY,
  UI_RADIUS_CARD, UI_RADIUS_CONTENT, UI_RADIUS_NONE, UI_RADIUS_PILL, UI_RADIUS_SHEET_TOP } from './UiSurfaceTokens';

const GLASS_TINTS: Resource[] = [
  $r('app.color.glass_tint_ultra_thin'),
  $r('app.color.glass_tint_thin'),
  $r('app.color.glass_tint_regular'),
  $r('app.color.glass_tint_thick'),
  $r('app.color.glass_tint_ultra_thick'),
];

const glassTintCache: Map<GlassLevel, string> = new Map();
let glassTintColorMode: number = -1;

export function glassTint(level: GlassLevel, colorMode: number): string {
  if (glassTintColorMode !== colorMode) {
    glassTintColorMode = colorMode;
    glassTintCache.clear();
  }
  const cached = glassTintCache.get(level);
  if (cached !== undefined) return cached;
  const tint = ColorMetrics.resourceColor(GLASS_TINTS[level - 1]);
  const color = ColorMetrics.rgba(tint.red, tint.green, tint.blue, tint.alpha / 255).color;
  glassTintCache.set(level, color);
  return color;
}

function applyGlassMaterial(target: CommonAttribute, level: GlassLevel | undefined): void {
  target.backgroundEffect(level === undefined ? { radius: 0 }
    : { radius: vp2px(glassBlurRadius(level)), color: GLASS_TINTS[level - 1] });
}

function applyPaneGlass(target: CommonAttribute, level: GlassLevel, tint: Resource, colorMode: number): void {
  target.backgroundEffect({ radius: vp2px(glassBlurRadius(level)),
    brightness: colorMode === 0 ? PANE_GLASS_BRIGHTNESS_DARK : PANE_GLASS_BRIGHTNESS_LIGHT,
    color: tint });
}

function applyGlassSurface(target: CommonAttribute, level: GlassLevel | undefined, underlayTint: string | undefined): void {
  if (underlayTint === undefined) {
    applyGlassMaterial(target, level);
  } else {
    applyGlassMaterial(target, undefined);
    target.backgroundColor(underlayTint);
  }
}

export class GlassMaterial implements AttributeModifier<CommonAttribute> {
  private level: GlassLevel | undefined;
  private underlayTint?: string;

  constructor(level: GlassLevel | undefined, underlayTint?: string) {
    this.level = level;
    this.underlayTint = underlayTint;
  }

  applyNormalAttribute(target: CommonAttribute): void {
    applyGlassSurface(target, this.level, this.underlayTint);
  }
}

export class ComposerInputSurface implements AttributeModifier<CommonAttribute> {
  private floating: boolean;

  constructor(floating: boolean) {
    this.floating = floating;
  }

  applyNormalAttribute(target: CommonAttribute): void {
    if (this.floating) {
      applyGlassMaterial(target, FLOATING_GLASS_LEVEL);
    } else {
      target.backgroundColor($r('app.color.composer_surface'));
    }
    target.border({ width: 1, color: this.floating
      ? $r('app.color.composer_dock_hairline') : $r('app.color.composer_border') });
  }
}

export function sheetSurfaceCorners(): BorderRadiuses {
  return { topLeft: UI_RADIUS_SHEET_TOP, topRight: UI_RADIUS_SHEET_TOP,
    bottomLeft: UI_RADIUS_NONE, bottomRight: UI_RADIUS_NONE };
}

function glassRim(floating: boolean): EdgeColors {
  const side = floating ? $r('app.color.glass_float_rim_side') : $r('app.color.glass_rim_side');
  return {
    top: $r('app.color.glass_rim_top'), left: side, right: side,
    bottom: floating ? $r('app.color.glass_float_rim_bottom') : $r('app.color.glass_rim_bottom')
  };
}

export function glassSurfaceShadow(floating: boolean): ShadowOptions {
  return { radius: GLASS_SHADOW_RADIUS, offsetX: 0, offsetY: GLASS_SHADOW_OFFSET_Y,
    color: floating ? $r('app.color.glass_float_shadow') : $r('app.color.glass_shadow') };
}

export class SheetBase implements AttributeModifier<CommonAttribute> {
  private colorMode: number;

  constructor(colorMode: number) {
    this.colorMode = colorMode;
  }

  applyNormalAttribute(target: CommonAttribute): void {
    target.borderRadius(sheetSurfaceCorners());
    applyPaneGlass(target, PANE_GLASS_LEVEL, $r('app.color.pane_glass_tint'), this.colorMode);
    target.border({ width: { top: GLASS_RIM_WIDTH, left: GLASS_RIM_WIDTH,
      right: GLASS_RIM_WIDTH, bottom: 0 }, color: glassRim(false) });
    target.shadow(glassSurfaceShadow(false));
  }
}

export class FloatingGlass implements AttributeModifier<CommonAttribute> {
  private underlayTint?: string;
  private level: GlassLevel;

  constructor(underlayTint?: string, level: GlassLevel = FLOATING_GLASS_LEVEL) {
    this.underlayTint = underlayTint;
    this.level = level;
  }

  applyNormalAttribute(target: CommonAttribute): void {
    applyGlassSurface(target, this.level, this.underlayTint);
    target.border({ width: GLASS_RIM_WIDTH, color: glassRim(true) });
    target.shadow(glassSurfaceShadow(true));
    target.borderRadius(UI_RADIUS_PILL);
  }
}

export class FloatingGlassList implements AttributeModifier<CommonAttribute> {
  applyNormalAttribute(target: CommonAttribute): void {
    new FloatingGlass().applyNormalAttribute(target);
    target.borderRadius(UI_RADIUS_CARD);
  }
}

export class GlassCardStyle implements AttributeModifier<CommonAttribute> {
  private colorMode: number;

  constructor(colorMode: number) {
    this.colorMode = colorMode;
  }

  applyNormalAttribute(target: CommonAttribute): void {
    target.backgroundColor(glassTint(SHEET_GLASS_LEVEL, this.colorMode));
    target.linearGradient({ direction: GradientDirection.Bottom,
      colors: [[$r('app.color.glass_card_highlight'), 0], [Color.Transparent, GLASS_CARD_SHEEN_STOP], [Color.Transparent, 1]] });
    target.border({ width: GLASS_RIM_WIDTH, color: glassRim(false) });
    target.borderRadius(UI_RADIUS_CARD);
    target.shadow(glassSurfaceShadow(false));
  }
}

export class UiCardSurface implements AttributeModifier<CommonAttribute> {
  private onGlass: boolean;
  private outlined: boolean;
  private colorMode: number;

  constructor(onGlass: boolean, outlined: boolean, colorMode: number = -1) {
    this.onGlass = onGlass;
    this.outlined = outlined;
    this.colorMode = colorMode;
  }

  applyNormalAttribute(target: CommonAttribute): void {
    if (this.onGlass) {
      new GlassCardStyle(this.colorMode).applyNormalAttribute(target);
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
  private selected: boolean;
  private underlayTint?: string;

  constructor(underlayTint?: string, capsule: boolean = false, selected: boolean = false) {
    this.capsule = capsule;
    this.selected = selected;
    this.underlayTint = underlayTint;
  }

  private fill(): ResourceColor {
    if (this.selected) return surfaceSelectionFill(true);
    return this.underlayTint ?? Color.Transparent;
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

export type StatusSurfaceKind = 'turn' | 'thinking';

export class StatusSurface implements AttributeModifier<CommonAttribute> {
  private kind: StatusSurfaceKind;
  private underlayTint?: string;

  constructor(kind: StatusSurfaceKind, underlayTint?: string) {
    this.kind = kind;
    this.underlayTint = underlayTint;
  }

  applyNormalAttribute(target: CommonAttribute): void {
    target.borderRadius(UI_RADIUS_PILL);
    applyGlassSurface(target, GlassLevel.Thick, this.underlayTint);
    if (this.kind === 'turn') {
      target.border({ width: STATUS_CAPSULE_BORDER_WIDTH, color: $r('app.color.chat_fab_border') });
    } else if (this.kind === 'thinking') {
      target.border({ width: LOCAL_STATUS_BORDER_WIDTH, color: $r('app.color.composer_hairline') });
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
  private right: boolean;
  private colorMode: number;

  constructor(right: boolean, colorMode: number) {
    this.right = right;
    this.colorMode = colorMode;
  }

  applyNormalAttribute(target: CommonAttribute): void {
    target.borderRadius({ topLeft: this.right ? UI_RADIUS_SHEET_TOP : 0, bottomLeft: this.right ? UI_RADIUS_SHEET_TOP : 0,
      topRight: this.right ? 0 : UI_RADIUS_SHEET_TOP, bottomRight: this.right ? 0 : UI_RADIUS_SHEET_TOP });
    applyPaneGlass(target, DRAWER_GLASS_LEVEL, $r('app.color.drawer_glass_tint'), this.colorMode);
    target.shadow(glassSurfaceShadow(false));
    target.border({ width: { left: this.right ? GLASS_RIM_WIDTH : 0, right: this.right ? 0 : GLASS_RIM_WIDTH }, color: glassRim(false) });
    target.clip(true);
  }
}
