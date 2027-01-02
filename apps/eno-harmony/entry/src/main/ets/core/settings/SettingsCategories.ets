export const SETTINGS_SPLIT_MIN_WIDTH = 600;
export const SETTINGS_SIDEBAR_MIN_WIDTH = 280;
export const SETTINGS_SIDEBAR_MAX_WIDTH = 440;
export const SETTINGS_SIDEBAR_RATIO = 0.4;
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

export function settingsFollowsCategory(category: string, selected: string): boolean {
  const service = settingsCategoryHostsPane(category);
  const rows = service ? ['accounts'].concat(SETTINGS_SERVICE_CATEGORIES) : SETTINGS_CATEGORIES;
  const index = rows.indexOf(category);
  return index > 0 && rows[index - 1] === selected;
}

export function settingsSplitLayout(width: number): boolean {
  return width >= SETTINGS_SPLIT_MIN_WIDTH;
}

export function settingsSidebarWidth(width: number): number {
  return Math.round(Math.min(SETTINGS_SIDEBAR_MAX_WIDTH, Math.max(SETTINGS_SIDEBAR_MIN_WIDTH, width * SETTINGS_SIDEBAR_RATIO)));
}

export function settingsCategoryIcon(category: string): Resource {
  switch (category) {
    case 'accounts': return $r('sys.symbol.person_2_fill');
    case 'devices': return $r('sys.symbol.computer_fill');
    case 'plugins': return $r('sys.symbol.puzzle_fill');
    case 'giftCard': return $r('sys.symbol.gift_fill');
    case 'usage': return $r('sys.symbol.gauge_with_dots_needle_33percent');
    case 'notifications': return $r('sys.symbol.bell_fill');
    case 'appearance': return $r('sys.symbol.paintpalette_fill');
    case 'voice': return $r('sys.symbol.mic_fill');
    case 'connection': return $r('sys.symbol.link');
    case 'sharing': return $r('sys.symbol.cloud_fill');
    case 'about': return $r('sys.symbol.info_circle_fill');
    case 'developer': return $r('sys.symbol.code');
    default: return $r('sys.symbol.gearshape_fill');
  }
}

export function settingsCategoryTint(category: string): Resource {
  switch (category) {
    case 'accounts':
    case 'connection': return $r('app.color.settings_icon_blue');
    case 'devices':
    case 'sharing': return $r('app.color.settings_icon_sky');
    case 'plugins':
    case 'notifications': return $r('app.color.settings_icon_purple');
    case 'giftCard':
    case 'appearance': return $r('app.color.settings_icon_coral');
    case 'usage': return $r('app.color.settings_icon_green');
    case 'voice': return $r('app.color.settings_icon_orange');
    default: return $r('app.color.settings_icon_gray');
  }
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

const SETTINGS_SUBSCREENS: SettingsScreen[] = ['voice', 'rename', 'deletion'];

export function settingsDetail(split: boolean, screen: SettingsScreen, category: string): string {
  return !split && (screen === 'main' || screen === 'deletion') ? 'home' : category;
}

export function settingsSubscreenOpen(screen: SettingsScreen): boolean {
  return SETTINGS_SUBSCREENS.indexOf(screen) >= 0;
}

export function settingsScreenAfterResize(wasSplit: boolean, split: boolean, screen: SettingsScreen,
  category: string): SettingsScreen {
  if (wasSplit && !split && screen === 'main') return settingsCategoryScreen(category);
  if (!wasSplit && split && screen === 'provider_shares' && settingsCategoryOwnsScroll(category)) return 'main';
  return screen;
}
