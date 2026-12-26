import { systemDateTime } from '@kit.BasicServicesKit';

const TRUST_MS = 30 * 60 * 1000;

export class CatalogReadTime {
  wall: number = Date.now();
  mono: number = systemDateTime.getUptime(systemDateTime.TimeType.STARTUP);
}

/** The response's trust budget starts at the original read, never when a picker opens. */
export class CatalogDisplayLease {
  private scope: string = '';
  private wall: number = 0;
  private mono: number = 0;
  private timer: number = -1;
  private expire?: (timedOut: boolean) => void;

  begin(scope: string): void {
    if (scope !== this.scope) this.clear();
    else this.retain();
    this.scope = scope;
  }

  accept(raw: Object | undefined, start: CatalogReadTime, expire: (timedOut: boolean) => void): boolean {
    clearTimeout(this.timer);
    this.timer = -1;
    const stamp = raw ? (raw as Record<string, Object>)['providerContinuity'] : undefined;
    const fields = stamp && typeof stamp === 'object' ? stamp as Record<string, Object> : undefined;
    const remaining = fields?.['remainingMs'];
    let budget = TRUST_MS;
    if (stamp !== undefined) {
      budget = typeof fields?.['stale'] === 'boolean' && typeof remaining === 'number' && Number.isFinite(remaining)
        && remaining > 0 && remaining <= TRUST_MS ? remaining : 0;
    }
    this.wall = start.wall + budget;
    this.mono = start.mono + budget;
    this.expire = expire;
    if (stamp === undefined || this.hold()) return true;
    this.clear();
    return false;
  }

  retain(): boolean {
    if (!this.expire) return false;
    if (this.hold()) return true;
    this.release(true);
    return false;
  }

  active(): boolean { return this.expire !== undefined; }

  private hold(): boolean {
    const now = new CatalogReadTime();
    const remaining = Math.min(this.wall - now.wall, this.mono - now.mono);
    if (remaining <= 0) return false;
    if (this.timer < 0) this.timer = setTimeout(() => this.release(true), remaining);
    return true;
  }

  checkExpiry(): void {
    if (this.timer >= 0) this.retain();
  }

  clear(): void { this.release(false); }

  private release(timedOut: boolean): void {
    clearTimeout(this.timer);
    this.timer = -1;
    const expire = this.expire;
    this.expire = undefined;
    this.scope = '';
    expire?.(timedOut);
  }
}

const CATALOG_ACCESS_ERRORS: string[] = [
  'ACCESS_DENIED', 'ACCESS_REVOKED', 'PERMISSION_DENIED', 'REMOTE_DISABLED', 'CONTROL_DISABLED', 'DEVICE_REVOKED',
  'DEVICE_LINK_ACCESS_REVOKED', 'DEVICE_LINK_PERMISSION_DENIED', 'DEVICE_LINK_REMOTE_DISABLED',
  'DEVICE_LINK_CONTROL_DISABLED', 'DEVICE_LINK_SCOPE_CHANGED', 'REMOTE_ACCESS_REVOKED', 'SCOPE_CHANGED',
  'REMOTE_AGENT_PROVIDER_NOT_ALLOWED', 'REMOTE_AGENT_SHARE_UNAVAILABLE', 'REMOTE_AGENT_SHARE_PAUSED',
  'REMOTE_AGENT_MEMBER_BUDGET_PAUSED', 'REMOTE_AGENT_SHARE_REMOVED', 'REMOTE_AGENT_SHARE_LEGACY_DISABLED',
  'FORBIDDEN', 'UNAUTHORIZED', 'SUSPENDED', 'REVOKED', 'DENIED', 'PAUSED', 'REMOVED', 'DISABLED',
];

export function catalogAccessDenied(error: Object): boolean {
  const reported = (error as Record<string, Object>)['code'];
  if (typeof reported === 'string' && reported !== 'IPC_ERROR') return CATALOG_ACCESS_ERRORS.includes(reported);
  const message = (error instanceof Error ? error.message : String(error)).replace(/^(?:\[IPC_ERROR\]\s*)+/, '');
  const code = /^\[([A-Z0-9_]+)\]/.exec(message)?.[1] ?? message.trim();
  return CATALOG_ACCESS_ERRORS.includes(code);
}

/** Coalesce invalidations. If a read is in flight, run at most one trailing refresh. */
export class CatalogRefreshGate {
  private timer: number = -1;
  private generation: number = 0;
  private reading: boolean = false;
  private pending: boolean = false;

  busy(): boolean { return this.reading || this.timer >= 0; }

  request(read: () => Promise<void>): void {
    if (this.reading) { this.pending = true; return; }
    if (this.timer >= 0) return;
    const generation = this.generation;
    this.timer = setTimeout((): void => {
      this.timer = -1;
      this.reading = true;
      void read().finally((): void => {
        if (generation !== this.generation) return;
        this.reading = false;
        if (this.pending) { this.pending = false; this.request(read); }
      });
    }, 50);
  }

  reset(): void {
    ++this.generation;
    clearTimeout(this.timer);
    this.timer = -1;
    this.reading = false;
    this.pending = false;
  }
}
