import { invokeErrorCode } from '../device-link/InvokeError';
import { normalizeTaskProjectPath } from './TaskProjectOrderStore';
import { recordOrEmpty } from './TaskModels';

export const PROJECT_CATALOG_CHANNEL = 'local-db:recent-workdirs:list';
export const PROJECT_CATALOG_AUTO_REFRESH_BASE_MS = 30000;
export const PROJECT_CATALOG_AUTO_REFRESH_MAX_MS = 300000;
export const PROJECT_CATALOG_MANUAL_RETRY_MIN_MS = 3000;

const UNSUPPORTED_CODES: string[] = ['CHANNEL_NOT_ALLOWED', 'REMOTE_DISABLED',
  'DEVICE_LINK_CHANNEL_NOT_ALLOWED', 'DEVICE_LINK_REMOTE_DISABLED'];
const TEAMMATE_PROJECT_PATH = /[\\/]owners[\\/][^\\/]+[\\/]bots[\\/]([^\\/]+)[\\/]workspace[\\/]*$/;

export class ProjectCatalogRow {
  path: string = '';
  lastUsedAt: string = '';
  exists: boolean = true;
}

export class CatalogProject {
  removable: boolean = false;
  exists: boolean = true;
  path: string = '';
  lastActivityAt: string = '';
}

export class ProjectCatalogPacing {
  lastStartedAt: number = -1;
  lastManualAt: number = -1;
  consecutiveFailures: number = 0;
}

export class ProjectCatalogView {
  rows: ProjectCatalogRow[] = [];
  hostRows: ProjectCatalogRow[] = [];
  authoritative: boolean = false;
  settled: boolean = false;
  incomplete: boolean = false;
  refreshing: boolean = false;
}

export function projectCatalogAutoRefreshIntervalMs(consecutiveFailures: number): number {
  const failures = Math.max(0, Math.floor(consecutiveFailures));
  return Math.min(PROJECT_CATALOG_AUTO_REFRESH_BASE_MS * Math.pow(2, failures), PROJECT_CATALOG_AUTO_REFRESH_MAX_MS);
}

function elapsedSince(since: number, now: number): number {
  if (since < 0) return Number.POSITIVE_INFINITY;
  const elapsed = now - since;
  return elapsed < 0 ? Number.POSITIVE_INFINITY : elapsed;
}

export function canAutoRefreshProjectCatalog(pacing: ProjectCatalogPacing, now: number): boolean {
  return elapsedSince(pacing.lastStartedAt, now) >= projectCatalogAutoRefreshIntervalMs(pacing.consecutiveFailures);
}

export function canManuallyRetryProjectCatalog(pacing: ProjectCatalogPacing, now: number): boolean {
  return elapsedSince(pacing.lastManualAt, now) >= PROJECT_CATALOG_MANUAL_RETRY_MIN_MS;
}

export function isProjectCatalogUnsupported(error: Error): boolean {
  return UNSUPPORTED_CODES.indexOf(invokeErrorCode(error)) >= 0 || error.message.includes('CHANNEL_NOT_ALLOWED');
}

function catalogRow(value: Object): ProjectCatalogRow | null {
  if (Array.isArray(value)) return null;
  const raw = recordOrEmpty(value);
  const path = raw['path'];
  const lastUsedAt = raw['lastUsedAt'];
  const exists = raw['exists'];
  if (typeof path !== 'string' || (path as string).trim().length === 0 || typeof lastUsedAt !== 'string') return null;
  if (exists !== undefined && typeof exists !== 'boolean') return null;
  const row = new ProjectCatalogRow();
  row.path = path as string;
  row.lastUsedAt = lastUsedAt as string;
  row.exists = exists !== false;
  return row;
}

export function parseProjectCatalog(value: Object | undefined): ProjectCatalogRow[] | null {
  if (!Array.isArray(value)) return null;
  const rows: ProjectCatalogRow[] = [];
  for (const item of value as Object[]) {
    const row = catalogRow(item);
    if (row === null) return null;
    rows.push(row);
  }
  return rows;
}

function registeredRows(value: Object | undefined): ProjectCatalogRow[] {
  if (!Array.isArray(value)) return [];
  const rows: ProjectCatalogRow[] = [];
  for (const item of value as Object[]) {
    const raw = recordOrEmpty(item);
    const path = raw['path'];
    const lastUsedAt = raw['lastUsedAt'];
    if (typeof path !== 'string' || (path as string).trim().length === 0 || typeof lastUsedAt !== 'string') continue;
    if (raw['exists'] === false) continue;
    const row = new ProjectCatalogRow();
    row.path = path as string;
    row.lastUsedAt = lastUsedAt as string;
    rows.push(row);
  }
  return rows;
}

export function isTeammateProjectPath(path: string): boolean {
  return TEAMMATE_PROJECT_PATH.test(path);
}

export function mergeProjectCatalog(sessionProjects: CatalogProject[], view: ProjectCatalogView): CatalogProject[] {
  const byPath = new Map<string, CatalogProject>();
  for (const project of sessionProjects) {
    const copy = new CatalogProject();
    copy.path = project.path;
    copy.lastActivityAt = project.lastActivityAt;
    byPath.set(normalizeTaskProjectPath(project.path), copy);
  }
  for (const row of view.authoritative ? view.hostRows : view.rows) {
    const path = row.path.trim();
    if (path.length === 0 || isTeammateProjectPath(path)) continue;
    const key = normalizeTaskProjectPath(path);
    const current = byPath.get(key);
    if (current !== undefined) {
      current.removable = view.authoritative; current.exists = row.exists;
      if (row.lastUsedAt > current.lastActivityAt) current.lastActivityAt = row.lastUsedAt;
      continue;
    }
    const project = new CatalogProject();
    project.path = path; project.removable = view.authoritative; project.exists = row.exists;
    project.lastActivityAt = row.lastUsedAt;
    byPath.set(key, project);
  }
  const hostKeys = new Set<string>(view.hostRows.map((row: ProjectCatalogRow): string => normalizeTaskProjectPath(row.path)));
  const merged: CatalogProject[] = [];
  byPath.forEach((project: CatalogProject, key: string): void => {
    if (!view.authoritative || hostKeys.has(key)) merged.push(project);
  });
  return merged.sort((a: CatalogProject, b: CatalogProject): number => {
    if (a.lastActivityAt !== b.lastActivityAt) return a.lastActivityAt > b.lastActivityAt ? -1 : 1;
    return a.path === b.path ? 0 : a.path < b.path ? -1 : 1;
  });
}

class CatalogState {
  deviceId: string = '';
  rows: ProjectCatalogRow[] = [];
  hostRows: ProjectCatalogRow[] = [];
  authoritative: boolean = false;
  settled: boolean = false;
  lastReadFailed: boolean = false;
  unsupported: boolean = false;
}

class CatalogSnapshot {
  rows: ProjectCatalogRow[] = [];
  hostRows: ProjectCatalogRow[] = [];
}

class CatalogRead {
  promise: Promise<Object | undefined> = Promise.resolve(undefined);
  done: boolean = false;
  failed: boolean = false;
  cancelled: boolean = false;
  dirty: boolean = false;
}

export type ProjectCatalogInvoke = (deviceId: string) => Promise<Object | undefined>;

export class ProjectCatalogStore {
  private readonly invoke: ProjectCatalogInvoke;
  private readonly now: () => number;
  private readonly changed: () => void;
  private state: CatalogState | null = null;
  private reads: Map<string, CatalogRead> = new Map();
  private pacing: Map<string, ProjectCatalogPacing> = new Map();
  private lastComplete: Map<string, CatalogSnapshot> = new Map();
  private deviceId: string = '';
  private available: boolean = false;
  private generation: number = 0;

  constructor(invoke: ProjectCatalogInvoke, now: () => number, changed: () => void) {
    this.invoke = invoke;
    this.now = now;
    this.changed = changed;
  }

  sync(deviceId: string, available: boolean): void {
    if (deviceId === this.deviceId && available === this.available) return;
    this.deviceId = deviceId;
    this.available = available;
    this.run();
  }

  reset(): void {
    this.generation += 1;
    this.reads.forEach((read: CatalogRead): void => { read.cancelled = true; });
    this.reads = new Map();
    this.pacing = new Map();
    this.lastComplete = new Map();
    this.state = null;
    this.deviceId = '';
    this.available = false;
    this.changed();
  }

  dispose(): void {
    this.generation += 1;
    this.deviceId = '';
    this.available = false;
  }

  refreshOnOpen(): void {
    this.requestRead(false);
  }

  retry(): void {
    this.requestRead(true);
  }

  removed(device: string, path: string): void {
    if (device !== this.deviceId) return;
    const state = this.state;
    if (state && state.deviceId === device) {
      const keep = (row: ProjectCatalogRow): boolean => normalizeTaskProjectPath(row.path) !== normalizeTaskProjectPath(path);
      state.rows = state.rows.filter(keep); state.hostRows = state.hostRows.filter(keep);
      const snapshot = this.lastComplete.get(device);
      if (snapshot) { snapshot.rows = state.rows; snapshot.hostRows = state.hostRows; }
      this.changed();
    }
    this.refresh();
  }

  refresh(): void {
    if (this.deviceId.length === 0) return;
    const current = this.reads.get(this.deviceId);
    if (current !== undefined && !current.done) {
      current.dirty = true;
      return;
    }
    this.reads.delete(this.deviceId);
    this.run();
  }

  view(): ProjectCatalogView {
    const view = new ProjectCatalogView();
    const state = this.state;
    if (state === null || state.deviceId !== this.deviceId) {
      view.settled = this.deviceId.length === 0 || !this.available;
      view.refreshing = !view.settled;
      return view;
    }
    view.rows = state.rows;
    view.hostRows = state.hostRows;
    view.authoritative = state.authoritative;
    view.settled = state.settled;
    view.incomplete = this.available && !state.unsupported && (!state.authoritative || state.lastReadFailed);
    view.refreshing = !state.settled;
    return view;
  }

  private pacingFor(deviceId: string): ProjectCatalogPacing {
    let pacing = this.pacing.get(deviceId);
    if (pacing === undefined) {
      pacing = new ProjectCatalogPacing();
      this.pacing.set(deviceId, pacing);
    }
    return pacing;
  }

  private requestRead(manual: boolean): void {
    const deviceId = this.deviceId;
    if (deviceId.length === 0 || !this.available) return;
    const current = this.reads.get(deviceId);
    if (current !== undefined && !current.done) return;
    const pacing = this.pacingFor(deviceId);
    const now = this.now();
    if (manual) {
      if (!canManuallyRetryProjectCatalog(pacing, now)) return;
      pacing.lastManualAt = now;
    } else if (!canAutoRefreshProjectCatalog(pacing, now)) {
      return;
    }
    pacing.lastStartedAt = now;
    this.reads.delete(deviceId);
    this.run();
  }

  private keepPrevious(deviceId: string, lastReadFailed: boolean): CatalogState {
    const next = new CatalogState();
    next.deviceId = deviceId;
    next.settled = true;
    const previous = this.state;
    if (previous !== null && previous.deviceId === deviceId) {
      next.rows = previous.rows;
      next.hostRows = previous.hostRows;
      next.authoritative = previous.authoritative;
      next.unsupported = previous.unsupported;
      next.lastReadFailed = lastReadFailed || previous.lastReadFailed;
      return next;
    }
    next.lastReadFailed = lastReadFailed;
    const complete = this.lastComplete.get(deviceId);
    if (complete !== undefined) {
      next.rows = complete.rows;
      next.hostRows = complete.hostRows;
      next.authoritative = true;
    }
    return next;
  }

  private start(deviceId: string): CatalogRead {
    const read = new CatalogRead();
    const pacing = this.pacingFor(deviceId);
    pacing.lastStartedAt = this.now();
    read.promise = this.invoke(deviceId).then((value: Object | undefined): Object | undefined => {
      read.done = true;
      pacing.consecutiveFailures = 0;
      return value;
    }, (error: Error): Object | undefined => {
      read.done = true;
      read.failed = true;
      if (!read.cancelled) pacing.consecutiveFailures += 1;
      throw error;
    });
    this.reads.set(deviceId, read);
    return read;
  }

  private run(): void {
    const generation = ++this.generation;
    const deviceId = this.deviceId;
    if (deviceId.length === 0) {
      this.changed();
      return;
    }
    if (!this.available) {
      const stale = this.reads.get(deviceId);
      if (stale !== undefined) {
        stale.cancelled = true;
        this.reads.delete(deviceId);
      }
      this.state = this.keepPrevious(deviceId, false);
      this.changed();
      return;
    }
    const cached = this.reads.get(deviceId);
    let read = cached !== undefined && !cached.failed ? cached : undefined;
    if (read === undefined) {
      const previous = this.state;
      if (previous !== null && previous.deviceId === deviceId && previous.settled) {
        const pending = this.keepPrevious(deviceId, false);
        pending.lastReadFailed = previous.lastReadFailed;
        pending.settled = false;
        this.state = pending;
      }
      read = this.start(deviceId);
    }
    this.changed();
    read.promise.then((value: Object | undefined): void => {
      if (generation !== this.generation) return;
      const strict = parseProjectCatalog(value);
      const next = new CatalogState();
      next.deviceId = deviceId;
      next.settled = true;
      if (strict !== null) {
        const complete = new CatalogSnapshot();
        complete.rows = strict.filter((row: ProjectCatalogRow): boolean => row.exists);
        complete.hostRows = strict;
        this.lastComplete.set(deviceId, complete);
        next.rows = complete.rows;
        next.hostRows = complete.hostRows;
        next.authoritative = true;
      } else {
        next.rows = registeredRows(value);
      }
      this.state = next;
      this.changed();
      this.followUpIfDirty(generation, deviceId);
    }, (error: Error): void => {
      if (generation !== this.generation) return;
      if (isProjectCatalogUnsupported(error)) {
        const next = new CatalogState();
        next.deviceId = deviceId;
        next.settled = true;
        next.unsupported = true;
        this.state = next;
      } else {
        this.state = this.keepPrevious(deviceId, true);
      }
      this.changed();
      this.followUpIfDirty(generation, deviceId);
    });
  }

  private followUpIfDirty(generation: number, deviceId: string): void {
    if (generation !== this.generation) return;
    const current = this.reads.get(deviceId);
    if (current === undefined || !current.dirty) return;
    current.dirty = false;
    this.reads.delete(deviceId);
    this.run();
  }
}
