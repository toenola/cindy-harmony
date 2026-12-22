import { PeerSnapshot } from '../device-link/portable/index';
import { DeviceView, readNum, readObj } from '../tasks/TaskModels';
import { devicePlatform, signalBars } from './portable';

export enum DeviceRoute {
  None = 'none',
  Offline = 'offline',
  Pending = 'pending',
  Direct = 'direct',
  Relay = 'relay',
}

export enum DeviceTone {
  Neutral = 'neutral',
  Direct = 'direct',
  Attention = 'attention',
}

export class DeviceLink {
  route: DeviceRoute = DeviceRoute.None;
  encrypted: boolean = false;
  latency: string = '';
  bars: number = 0;
}

export class DeviceSections {
  online: DeviceView[] = [];
  offline: DeviceView[] = [];
}

export class DeviceSeen {
  key: string = '';
  count: number = 0;
}

export class DeviceMeter {
  kind: string = '';
  used: number = -1;
  free: number = -1;
  total: number = 0;
}

const DEVICE_GIB = 1073741824;
const DEVICE_CARD_MIN_WIDTH = 190;

export function deviceSections(rows: DeviceView[]): DeviceSections {
  const sections = new DeviceSections();
  sections.online = rows.filter((row: DeviceView): boolean => row.online);
  sections.offline = rows.filter((row: DeviceView): boolean => !row.online)
    .sort((left: DeviceView, right: DeviceView): number => right.lastSeenAt - left.lastSeenAt ||
      left.name.localeCompare(right.name) || left.deviceId.localeCompare(right.deviceId));
  return sections;
}

export function deviceLatency(rttMs: number | null): string {
  if (rttMs === null) return '';
  const rounded = Math.round(rttMs);
  return (rounded < 1 ? '<1' : String(rounded)) + ' ms';
}

export function deviceLink(row: DeviceView, controllable: boolean, encrypted: boolean, snapshot: PeerSnapshot | null): DeviceLink {
  const link = new DeviceLink();
  if (!row.online) {
    link.route = DeviceRoute.Offline;
  } else if (!controllable) {
    link.route = DeviceRoute.None;
  } else if (!encrypted) {
    link.route = DeviceRoute.Relay;
  } else if (snapshot === null) {
    link.route = DeviceRoute.Pending;
  } else {
    link.route = snapshot.path === 'direct' ? DeviceRoute.Direct : DeviceRoute.Relay;
    link.encrypted = true;
    link.latency = deviceLatency(snapshot.rttMs);
    link.bars = signalBars(snapshot.rttMs);
  }
  return link;
}

export function deviceTone(row: DeviceView, link: DeviceLink): DeviceTone {
  if (link.route === DeviceRoute.Offline || link.route === DeviceRoute.None) return DeviceTone.Neutral;
  if (row.busy || !row.remoteControlEnabled || link.route === DeviceRoute.Relay) return DeviceTone.Attention;
  return link.route === DeviceRoute.Direct ? DeviceTone.Direct : DeviceTone.Neutral;
}

export function deviceSystemName(deviceId: string, platform: string, cloud: string, unknown: string): string {
  switch (devicePlatform(deviceId, platform)) {
    case 'macos': return 'macOS';
    case 'windows': return 'Windows';
    case 'linux': return 'Linux';
    case 'cloud': return cloud;
    default: break;
  }
  switch (platform.toLowerCase()) {
    case 'ios': return 'iOS';
    case 'android': return 'Android';
    case 'harmonyos':
    case 'harmony': return 'HarmonyOS';
    default: return unknown;
  }
}

export function deviceSystemLabel(systemName: string, osVersion: string): string {
  if (!osVersion) return systemName;
  return /^\d/.test(osVersion) ? systemName + ' ' + osVersion : osVersion;
}

export function deviceSeen(lastSeenAt: number, now: number): DeviceSeen {
  const seen = new DeviceSeen();
  if (!(lastSeenAt > 0)) {
    seen.key = 'v167_dev_seen_unknown';
    return seen;
  }
  const minutes = Math.max(0, Math.floor((now - lastSeenAt) / 60000));
  const hours = Math.floor(minutes / 60);
  const days = Math.floor(hours / 24);
  if (minutes < 1) seen.key = 'v167_dev_seen_now';
  else if (days >= 7) seen.key = 'v167_dev_seen_date';
  else {
    seen.count = days || hours || minutes;
    seen.key = 'v167_dev_seen_' + (days ? 'days' : hours ? 'hours' : 'minutes') + (seen.count === 1 ? '_one' : '_other');
  }
  return seen;
}

export function deviceGridColumns(paneWidth: number, fontScale: number, gap: number, inset: number): number {
  return paneWidth >= 2 * DEVICE_CARD_MIN_WIDTH * fontScale + gap + 2 * inset ? 2 : 1;
}

function usedPercent(free: number, total: number): number {
  return free < 0 || total <= 0 ? -1 : Math.max(0, Math.min(100, Math.round((1 - free / total) * 100)));
}

export function deviceMeters(status: Record<string, Object>): DeviceMeter[] {
  const processor = readObj(status, 'cpu');
  const memory = readObj(status, 'memory');
  const disk = readObj(status, 'disk');
  const cpu = new DeviceMeter();
  cpu.kind = 'cpu';
  const busy = readNum(processor, 'busyPercent', -1);
  cpu.used = busy < 0 ? -1 : Math.min(100, Math.round(busy));
  cpu.total = readNum(processor, 'logicalCores', 0);
  const ram = new DeviceMeter();
  ram.kind = 'memory';
  ram.free = readNum(memory, 'availableBytes', -1);
  ram.total = readNum(memory, 'totalBytes', 0);
  ram.used = usedPercent(ram.free, ram.total);
  const meters = [cpu, ram];
  if (readNum(disk, 'totalBytes', 0) > 0) {
    const storage = new DeviceMeter();
    storage.kind = 'disk';
    storage.free = readNum(disk, 'freeBytes', -1);
    storage.total = readNum(disk, 'totalBytes', 0);
    storage.used = usedPercent(storage.free, storage.total);
    meters.push(storage);
  }
  return meters;
}

export function deviceBytes(value: number): string {
  return (value / DEVICE_GIB).toFixed(1) + ' GB';
}

export function deviceIdleKey(seconds: number): DeviceSeen {
  const idle = new DeviceSeen();
  const minutes = Math.floor(seconds / 60);
  if (minutes < 1) idle.key = 'v167_dev_active';
  else {
    idle.count = minutes < 60 ? minutes : Math.floor(minutes / 60);
    idle.key = minutes < 60 ? 'v167_dev_idle_minutes' : 'v167_dev_idle_hours';
  }
  return idle;
}
