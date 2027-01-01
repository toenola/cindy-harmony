import { AppServices } from '../AppServices';
import { RelayRoute } from '../device-link/RelayRoute';

export function permissionKey(): string {
  return 'new.permission.' + RelayRoute.instance.cacheScope(AppServices.instance.auth.cacheAccountId);
}

export async function readNewPermission(): Promise<string> {
  const key = permissionKey();
  const value = await AppServices.instance.privateClientStorage.get(key, '').catch((): string => 'unreadable');
  if (key !== permissionKey()) return 'unreadable';
  return ['', 'auto', 'bypassPermissions'].includes(value) ? value : 'unreadable';
}

export function startingPermission(picked: string, setting: string, previous: string, modes: string[],
  pluginDefault?: string): string {
  const remembered = setting === 'unreadable' && previous === 'bypassPermissions' ? 'auto' : previous;
  const requested = picked || (setting === 'unreadable' ? '' : setting) || remembered || 'auto';
  if (!modes.length) return pluginDefault === undefined ? requested : 'ask';
  const fallback = pluginDefault ?? 'ask';
  if (modes.includes(requested)) return requested;
  if (requested === 'default' && modes.includes('ask')) return 'ask';
  if (requested === 'ask' && modes.includes('default')) return 'default';
  if (fallback !== 'bypassPermissions' && modes.includes(fallback)) return fallback;
  if (modes.includes('ask')) return 'ask';
  if (modes.includes('default')) return 'default';
  return modes.find((id: string): boolean => id !== 'bypassPermissions') ?? 'ask';
}
