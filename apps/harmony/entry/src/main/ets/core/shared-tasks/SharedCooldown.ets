import { recordOrEmpty, readStr } from '../tasks/TaskModels';

export function sharedCommandCode(error: Object): string {
  const code = readStr(recordOrEmpty(error), 'code');
  if (code && code !== 'IPC_ERROR') return code;
  const message = error instanceof Error ? error.message : '';
  const refusal = /\[((?:DEVICE_LINK_)?(?:REMOTE_DISABLED|ACCESS_REVOKED|CONTROL_DISABLED))\]/.exec(message);
  return refusal?.[1] ?? (/^[A-Z_]+$/.test(message) ? message : (/\[([A-Z_]+)\]/.exec(message)?.[1] ?? code));
}

export function sharedRemoteRefusal(error: Object): boolean {
  return /^(DEVICE_LINK_)?(REMOTE_DISABLED|ACCESS_REVOKED|CONTROL_DISABLED)$/.test(sharedCommandCode(error));
}

interface CooldownEntry { failures: number; until: number; }

export class SharedCooldown {
  private entries: Map<string, CooldownEntry> = new Map();
  private now: () => number;
  constructor(now: () => number = (): number => Date.now()) { this.now = now; }
  clear(): void { this.entries.clear(); }
  recover(peer: string): boolean { return this.entries.delete(peer); }
  clearHostDevice(hostDeviceId: string): boolean {
    let cleared = this.recover(hostDeviceId);
    this.entries.forEach((_entry: CooldownEntry, key: string): void => {
      if (key.length <= 128) return;
      try {
        const parts = JSON.parse(key.replace(/~+$/, '')) as Object[];
        if (Array.isArray(parts) && parts.length === 4 && parts[1] === 'host' && parts[3] === hostDeviceId) {
          this.entries.delete(key); cleared = true;
        }
      } catch (_) { /* Non-scoped keys are unrelated. */ }
    });
    return cleared;
  }
  remaining(peer: string): number {
    const remaining = (this.entries.get(peer)?.until ?? 0) - this.now();
    return remaining > 0 && remaining <= 1800000 ? remaining : 0;
  }
  blocked(peer: string): boolean {
    return this.remaining(peer) > 0;
  }
  refuse(peer: string, presence: boolean = false): void {
    if (!peer || (presence && this.blocked(peer))) return;
    const previous = this.entries.get(peer);
    const failures = Math.min(4, (previous?.failures ?? 0) + (presence && previous ? 0 : 1));
    this.entries.delete(peer);
    if (this.entries.size >= 256) {
      const first = this.entries.keys().next();
      if (!first.done) this.entries.delete(first.value);
    }
    this.entries.set(peer, { failures, until: this.now() + Math.min(1800000, 300000 * 2 ** (failures - 1)) });
  }
}

// Only live, explicit remote-control state can establish or change this baseline.
export function recordSharedOwnerPresence(states: Map<string, boolean>, peer: string,
  online: boolean, known: boolean, enabled: boolean): boolean {
  if (!online || !known) return false;
  const previous = states.get(peer);
  states.set(peer, enabled);
  return enabled ? previous === false : previous !== false;
}
