import { RemoteMessage, RemoteSession } from './TaskModels';

export function dispatchSnapshot(rows: RemoteMessage[], session: RemoteSession, older: boolean, used: Set<number>,
  now: number, salt: number): number {
  const times = rows.filter((row: RemoteMessage): boolean => ['user', 'assistant'].includes(row.role))
    .map((row: RemoteMessage): number => Date.parse(row.createdAt)).filter((ms: number): boolean => ms >= 0)
    .sort((a: number, b: number): number => a - b);
  const start = Math.max(0, times.length - 8);
  const fallback = [session.userSendAt, session.lastActivityAt, session.updatedAt, session.createdAt]
    .map((value: string): number => Date.parse(value)).find((ms: number): boolean => ms >= 0);
  let hi = Math.max(0, Math.min(times[start] ?? fallback ?? now, now - 1));
  let lo = Math.max(0, hi - 59999);
  let widest = 99;
  if (start > 0 || older) {
    for (let i = Math.max(1, start); i < times.length; i++) {
      const end = Math.max(0, Math.min(times[i], now - 1));
      const begin = Math.min(end, times[i - 1] + 1);
      const size = end - begin + 1;
      if (size > widest) { lo = begin; hi = end; widest = size; }
      if (size >= 1000) break;
    }
  }
  const span = hi - lo + 1;
  const offset = (Math.imul(now ^ salt, 2654435761) >>> 0) % span;
  for (let i = 0; i < span; i++) {
    const candidate = hi - ((offset + i) % span);
    if (!used.has(candidate)) return candidate;
  }
  while (lo > 0 && used.has(lo)) lo--;
  while (used.has(lo)) lo++;
  return lo;
}

export function memberPatch(role: string, label: string, originalRole: string, originalLabel: string): Record<string, Object> {
  const patch: Record<string, Object> = {};
  if (role.trim() && role.trim() !== originalRole.trim()) patch['role'] = role.trim();
  const name = label.trim().toLowerCase();
  if (name && name !== originalLabel.trim().toLowerCase()) patch['label'] = name;
  return patch;
}
