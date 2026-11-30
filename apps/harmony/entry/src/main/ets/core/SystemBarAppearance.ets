import { ConfigurationConstant } from '@kit.AbilityKit';

// WindowManager takes a literal RGB value rather than an ArkUI resource.
// Match opaque light/dark system foregrounds over the theme-colored glass.
export function statusBarForeground(colorMode: number | undefined): string {
  return colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK ? '#FFFFFF' : '#182431';
}
