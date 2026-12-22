export const SETTINGS_SPLIT_MIN_WIDTH = 600;
export const SETTINGS_SIDEBAR_WIDTH = 280;
export const SETTINGS_CATEGORIES: string[] = [
  'usage', 'notifications', 'appearance', 'voice', 'general', 'connection', 'sharing', 'about', 'developer',
];

const SETTINGS_SERVICE_TITLES: Record<string, string> = {
  'devices': 'acct_devices_management_title', 'plugins': 'acct_plugins', 'giftCard': 'acct_giftCard_action',
};
export const SETTINGS_SERVICE_CATEGORIES: string[] = Object.keys(SETTINGS_SERVICE_TITLES);

export function settingsCategoryHostsPane(category: string): boolean {
  return SETTINGS_SERVICE_CATEGORIES.indexOf(category) >= 0;
}

export function settingsSplitLayout(width: number): boolean {
  return width >= SETTINGS_SPLIT_MIN_WIDTH;
}

export function settingsCategoryTitleKey(category: string): string {
  if (category === 'accounts') return 'acct_switch';
  if (settingsCategoryHostsPane(category)) return SETTINGS_SERVICE_TITLES[category];
  return SETTINGS_CATEGORIES.indexOf(category) >= 0 ? `v143_ui_settings_${category}` : '';
}

export function settingsInitialCategory(pendingRelayLink: boolean): string {
  return pendingRelayLink ? 'connection' : 'usage';
}

export function settingsReturnsToCategory(category: string): boolean {
  return settingsCategoryTitleKey(category) !== '';
}

export function settingsCategoryOwnsScroll(category: string): boolean {
  return category === 'sharing';
}

export type SettingsScreen = 'main' | 'category' | 'voice' | 'rename' | 'deletion' | 'provider_shares';

export function settingsCategoryScreen(category: string): SettingsScreen {
  return settingsCategoryOwnsScroll(category) ? 'provider_shares' : 'category';
}

export function settingsScreenAfterResize(wasSplit: boolean, split: boolean, screen: SettingsScreen,
  category: string): SettingsScreen {
  if (wasSplit && !split && screen === 'main') return settingsCategoryScreen(category);
  if (!wasSplit && split && screen === 'provider_shares' && settingsCategoryOwnsScroll(category)) return 'main';
  return screen;
}
