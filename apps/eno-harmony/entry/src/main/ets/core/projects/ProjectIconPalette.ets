export const PROJECT_ICON_RICH_COLORS_VERSION: number = 11;
const SOFT: string[] = ["peach", "apricot", "butter", "lime", "mint", "aqua", "sky", "periwinkle", "lilac", "orchid", "sakura", "rosy"];
const SOLID: string[] = ["red", "orange", "yellow", "green", "teal", "blue", "purple", "pink", "gray"];
const GRADIENT: string[] = ["gradient-sunset", "gradient-glow", "gradient-grape", "gradient-ocean", "gradient-forest", "gradient-lime", "gradient-rainbow", "gradient-holo", "gradient-polar", "gradient-tropic"];

export function projectIconColors(version: number, letters: boolean): string[] {
  if (version < (letters ? 5 : 3)) return [];
  const rich = version >= PROJECT_ICON_RICH_COLORS_VERSION;
  return ['default'].concat(rich ? SOFT : [], SOLID, rich && !letters ? GRADIENT : []);
}

export function projectIconColorId(icon: string): string {
  return icon.split(':')[2] ?? '';
}

export function projectIconWithSelection(kind: string, name: string, color: string, version: number): string {
  return kind + ':' + name + (color && color !== 'default' && projectIconColors(version, kind === 'text').includes(color)
    ? ':' + color : '');
}

export function projectIconForeground(color: string): Resource {
  switch (color) {
    case 'peach': return $r('app.color.project_icon_peach');
    case 'apricot': return $r('app.color.project_icon_apricot');
    case 'butter': return $r('app.color.project_icon_butter');
    case 'lime': return $r('app.color.project_icon_lime');
    case 'mint': return $r('app.color.project_icon_mint');
    case 'aqua': return $r('app.color.project_icon_aqua');
    case 'sky': return $r('app.color.project_icon_sky');
    case 'periwinkle': return $r('app.color.project_icon_periwinkle');
    case 'lilac': return $r('app.color.project_icon_lilac');
    case 'orchid': return $r('app.color.project_icon_orchid');
    case 'sakura': return $r('app.color.project_icon_sakura');
    case 'rosy': return $r('app.color.project_icon_rosy');
    case 'red': return $r('app.color.project_icon_red');
    case 'orange': return $r('app.color.project_icon_orange');
    case 'yellow': return $r('app.color.project_icon_yellow');
    case 'green': return $r('app.color.project_icon_green');
    case 'teal': return $r('app.color.project_icon_teal');
    case 'blue': return $r('app.color.project_icon_blue');
    case 'purple': return $r('app.color.project_icon_purple');
    case 'pink': return $r('app.color.project_icon_pink');
    case 'gray': return $r('app.color.project_icon_gray');
    default: return $r('app.color.text_primary');
  }
}

export function projectIconGradient(color: string): Resource[] {
  switch (color) {
    case 'gradient-sunset': return [$r('app.color.project_icon_gradient_sunset_1'), $r('app.color.project_icon_gradient_sunset_2')];
    case 'gradient-glow': return [$r('app.color.project_icon_gradient_glow_1'), $r('app.color.project_icon_gradient_glow_2'), $r('app.color.project_icon_gradient_glow_3')];
    case 'gradient-grape': return [$r('app.color.project_icon_gradient_grape_1'), $r('app.color.project_icon_gradient_grape_2')];
    case 'gradient-ocean': return [$r('app.color.project_icon_gradient_ocean_1'), $r('app.color.project_icon_gradient_ocean_2')];
    case 'gradient-forest': return [$r('app.color.project_icon_gradient_forest_1'), $r('app.color.project_icon_gradient_forest_2')];
    case 'gradient-lime': return [$r('app.color.project_icon_gradient_lime_1'), $r('app.color.project_icon_gradient_lime_2')];
    case 'gradient-rainbow': return [$r('app.color.project_icon_gradient_rainbow_1'), $r('app.color.project_icon_gradient_rainbow_2'), $r('app.color.project_icon_gradient_rainbow_3'), $r('app.color.project_icon_gradient_rainbow_4')];
    case 'gradient-holo': return [$r('app.color.project_icon_gradient_holo_1'), $r('app.color.project_icon_gradient_holo_2'), $r('app.color.project_icon_gradient_holo_3'), $r('app.color.project_icon_gradient_holo_4')];
    case 'gradient-polar': return [$r('app.color.project_icon_gradient_polar_1'), $r('app.color.project_icon_gradient_polar_2'), $r('app.color.project_icon_gradient_polar_3'), $r('app.color.project_icon_gradient_polar_4')];
    case 'gradient-tropic': return [$r('app.color.project_icon_gradient_tropic_1'), $r('app.color.project_icon_gradient_tropic_2'), $r('app.color.project_icon_gradient_tropic_3')];
    default: return [];
  }
}
