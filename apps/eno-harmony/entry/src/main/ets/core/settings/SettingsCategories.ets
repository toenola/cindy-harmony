export const SETTINGS_SPLIT_MIN_WIDTH = 600;
export const SETTINGS_SIDEBAR_WIDTH = 280;
export const SETTINGS_CATEGORIES: string[] = [
  'usage', 'notifications', 'appearance', 'voice', 'general', 'connection', 'sharing', 'about', 'developer',
];

export function settingsSplitLayout(width: number): boolean {
  return width >= SETTINGS_SPLIT_MIN_WIDTH;
}

export function settingsCategoryTitleKey(category: string): string {
  if (category === 'accounts') return 'acct_switch';
  return SETTINGS_CATEGORIES.indexOf(category) >= 0 ? `v143_ui_settings_${category}` : '';
}

export function settingsInitialCategory(pendingRelayLink: boolean): string {
  return pendingRelayLink ? 'connection' : 'notifications';
}

export function settingsReturnsToCategory(category: string): boolean {
  return settingsCategoryTitleKey(category) !== '';
}

export function settingsCategoryOwnsScroll(category: string): boolean {
  return category === 'sharing';
}
