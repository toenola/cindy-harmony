import { RemoteMessage, RemoteSession } from './TaskModels';

export function dispatchSnapshot(rows: RemoteMessage[], session: RemoteSession, older: boolean, previous: number,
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
  return previous < lo ? hi - offset : previous + 1;
}

export class OrcaMemberIdentity {
  role: string = '';
  label: string = '';

  constructor(role: string = '', label: string = '') {
    this.role = role;
    this.label = label;
  }
}

export class OrcaMemberChange {
  patch: Record<string, Object> = {};
  conflict: boolean = false;
}

export function memberChange(draft: OrcaMemberIdentity, base: OrcaMemberIdentity, latest: OrcaMemberIdentity): OrcaMemberChange {
  const change = new OrcaMemberChange();
  const role = draft.role.trim();
  if (role && role !== base.role.trim() && role !== latest.role.trim()) {
    change.patch['role'] = role;
    change.conflict = latest.role !== base.role;
  }
  const label = draft.label.trim().toLowerCase();
  if (label && label !== base.label.trim().toLowerCase() && label !== latest.label.trim().toLowerCase()) {
    change.patch['label'] = label;
    change.conflict = change.conflict || latest.label !== base.label;
  }
  return change;
}

export class OrcaPendingMember {
  readonly name: string;
  readonly device: string;
  readonly inTeam: boolean;

  constructor(name: string, device: string, inTeam: boolean) {
    this.name = name;
    this.device = device;
    this.inTeam = inTeam;
  }
}

export function orcaKeyPrefix(parts: string[]): string {
  return JSON.stringify(parts).slice(0, -1) + ',';
}

export class OrcaUnconfirmed {
  readonly assignments: Map<string, boolean> = new Map();
  readonly creations: Map<string, OrcaPendingMember> = new Map();
  readonly lastSnapshots: Map<string, number> = new Map();

  creationsOf(device: string, lead: string): string[] {
    const prefix = orcaKeyPrefix([device, lead]);
    return Array.from(this.creations.keys()).filter((key: string): boolean => key.startsWith(prefix));
  }

  assignmentsOf(device: string, lead: string, worker: string, task: string): string[] {
    const prefix = orcaKeyPrefix([device, lead, worker, task]);
    return Array.from(this.assignments.keys()).filter((key: string): boolean => key.startsWith(prefix));
  }

  endTeam(device: string, lead: string, opening: boolean): void {
    const prefix = orcaKeyPrefix([device, lead]);
    Array.from(this.assignments.keys()).filter((key: string): boolean => key.startsWith(prefix))
      .forEach((key: string): void => { this.assignments.delete(key); });
    this.creationsOf(device, lead).filter((key: string): boolean => opening || this.creations.get(key)?.inTeam === true)
      .forEach((key: string): void => { this.creations.delete(key); });
    this.lastSnapshots.delete(prefix);
  }
}
