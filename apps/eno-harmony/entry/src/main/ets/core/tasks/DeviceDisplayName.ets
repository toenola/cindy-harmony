export function deviceDisplayName(deviceId: string, name: string, unnamed: string,
  devices: Map<string, string>): string {
  const readable = (id: string, value: string): string => {
    const trimmed = value.trim();
    return trimmed.length > 0 && trimmed !== id ? trimmed : '';
  };
  const label = readable(deviceId, name) || readable(deviceId, devices.get(deviceId) ?? '') || unnamed;
  if (label.length === 0) return '';
  const peers = new Set<string>();
  peers.add(deviceId);
  devices.forEach((value: string, id: string): void => {
    if ((readable(id, value) || unnamed).toLowerCase() === label.toLowerCase()) peers.add(id);
  });
  if (peers.size <= 1) return label;
  return label + ' (' + (Array.from(peers).sort().indexOf(deviceId) + 1).toString() + ')';
}

const UNKNOWN_DEVICE_LABELS: Set<string> = new Set<string>([
  'another computer', 'ein anderer computer', 'anderer computer', '別のコンピューター', 'otra computadora', 'un autre ordinateur', 'komputer lain',
  '別のパソコン', '다른 컴퓨터', 'outro computador', '另一台电脑', '另一台電腦', '另一机', '另一機',
  'unnamed computer', 'unbenannter computer', 'computadora sin nombre', 'ordinateur sans nom',
  'komputer tanpa nama', '名称未設定のパソコン', '이름 없는 컴퓨터', 'computador sem nome',
  '未命名电脑', '未命名電腦', '未名之机', '未名之機',
]);

export function isUnknownDevicePlaceholder(label: string): boolean {
  const base = label.replace(/\s+\(\d+\)$/, '').trim().toLowerCase();
  return base.length === 0 || base === 'unknown' || base === 'no' || UNKNOWN_DEVICE_LABELS.has(base);
}

function knownDeviceLabel(deviceId: string, name: string): string {
  const label = name.trim();
  return label.length > 0 && label !== deviceId && !isUnknownDevicePlaceholder(label) ? label : '';
}

export function mergeDeviceNameSources(sources: Map<string, string>[]): Map<string, string> {
  const merged = new Map<string, string>();
  for (const source of sources) {
    source.forEach((name: string, rawId: string): void => {
      const id = rawId.trim();
      if (id.length === 0 || (merged.get(id) ?? '').length > 0) return;
      const label = knownDeviceLabel(id, name);
      if (label.length > 0 || !merged.has(id)) merged.set(id, label);
    });
  }
  return merged;
}

export function knownDeviceName(deviceId: string, name: string, sources: Map<string, string>[]): string {
  const devices = mergeDeviceNameSources(sources);
  const resolved = knownDeviceLabel(deviceId, name) || (devices.get(deviceId) ?? '');
  return resolved.length > 0 ? deviceDisplayName(deviceId, resolved, '', devices) : '';
}
