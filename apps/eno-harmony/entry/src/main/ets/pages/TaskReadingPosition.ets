import { isProtectedMessageRow } from '../core/messages/MessageRetentionPolicy';
import { historyWorkSummary } from '../core/messages/HistoryWorkPresentation';
import { RemoteMessage, readNum, readStr } from '../core/tasks/TaskModels';

class TaskReadingEndpoint {
  clientId: string = '';
  storedId: string = '';
  rangeKey: string = '';
  rangeStart: string = '';
  rangeAnchor: string = '';
  rangeCount: number = 0;
}

export class TaskReadingTail {
  endpoint: TaskReadingEndpoint;
  preceding: TaskReadingEndpoint | undefined;

  constructor(endpoint: TaskReadingEndpoint, preceding: TaskReadingEndpoint | undefined) {
    this.endpoint = endpoint;
    this.preceding = preceding;
  }
}

function readingEndpoint(row: RemoteMessage): TaskReadingEndpoint | undefined {
  if (row.localOnly || row.id.startsWith('streaming-')) return undefined;
  const endpoint = new TaskReadingEndpoint();
  const summary = historyWorkSummary(row);
  const last = readStr(summary, 'lastMessageId');
  if (last) {
    if (last.startsWith('history-live:')) endpoint.clientId = last.slice('history-live:'.length);
    else endpoint.storedId = last;
    endpoint.rangeKey = readStr(summary, 'key');
    endpoint.rangeStart = readStr(summary, 'firstMessageId');
    endpoint.rangeAnchor = readStr(summary, 'anchorClientId');
    endpoint.rangeCount = readNum(summary, 'messageCount', 0);
  } else {
    endpoint.clientId = row.clientId;
    endpoint.storedId = row.id;
  }
  return endpoint.clientId || endpoint.storedId ? endpoint : undefined;
}

function sameEndpoint(a: TaskReadingEndpoint, b: TaskReadingEndpoint | undefined): boolean {
  return b !== undefined && ((a.clientId.length > 0 && a.clientId === b.clientId)
    || (a.storedId.length > 0 && a.storedId === b.storedId));
}

/** Bookmark the source tail, not the current render group or which details happen to be expanded. */
export function taskReadingTail(rows: RemoteMessage[]): TaskReadingTail | undefined {
  let endpoint: TaskReadingEndpoint | undefined;
  for (let index = rows.length - 1; index >= 0; index--) {
    const row = rows[index];
    const next = readingEndpoint(row);
    if (next === undefined) continue;
    if (endpoint === undefined) endpoint = next;
    else if (!sameEndpoint(endpoint, next)) return new TaskReadingTail(endpoint, next);
  }
  return endpoint === undefined ? undefined : new TaskReadingTail(endpoint, undefined);
}

function sameRangeStart(a: TaskReadingEndpoint, b: TaskReadingEndpoint): boolean {
  if (!a.rangeKey || a.rangeKey !== b.rangeKey) return false;
  if (a.rangeStart === b.rangeStart) return true;
  if (!a.rangeAnchor || a.rangeAnchor !== b.rangeAnchor) return false;
  const liveAnchor = 'history-live:' + a.rangeAnchor;
  return a.rangeStart === liveAnchor || b.rangeStart === liveAnchor;
}

/** Call only with a confirmed current window. A partial cache is not evidence of a new tail. */
export function taskReadingTailAdvanced(previous: TaskReadingTail | undefined, current: TaskReadingTail | undefined): boolean {
  if (previous === undefined || current === undefined) return false;
  const before = previous.endpoint;
  const after = current.endpoint;
  if (sameEndpoint(before, after) || sameEndpoint(after, previous.preceding)) return false;
  if (sameEndpoint(before, current.preceding)) return true;
  if (before.rangeCount !== after.rangeCount && sameRangeStart(before, after)) {
    return after.rangeCount > before.rangeCount;
  }
  return (before.clientId.length > 0 && after.clientId.length > 0)
    || (before.storedId.length > 0 && after.storedId.length > 0);
}

/** Mobile keeps at most eight per-process bookmarks. Never persist a viewport with the message cache. */
export class TaskReadingPosition {
  anchor: string = '';
  atBottom: boolean = false;
  replyKey: string = '';
  target: string = '';
  fresh: boolean = false;
  offset: number = 0;
  rowHeight: number = 0;
  width: number = 0;

  offsetAt(width: number, height: number): number {
    return width !== this.width && this.offset < 0 && this.rowHeight > 0 && height > 0
      ? this.offset * height / this.rowHeight : this.offset;
  }
  tail: TaskReadingTail | undefined;
  sessionKey: string = '';
  opened: boolean = false;
  private earlierId: string = '';
  private earlierClientId: string = '';
  private firstClientId: string = '';
  private pinned: boolean = false;
  firstId: string = '';
  hidden: number = 0;
  unrestricted: boolean = false;

  begin(target: string): void {
    this.fresh = !this.opened && !target;
    if (this.opened) return;
    this.opened = true;
    this.target = target;
    this.unrestricted = !!target;
  }

  visible(rows: RemoteMessage[], limit: number, confirmed: boolean): RemoteMessage[] {
    if (this.unrestricted) {
      this.hidden = 0;
      return rows;
    }
    const boundary = this.pinned ? rows.findIndex((row: RemoteMessage): boolean =>
      (!!this.firstId && row.id === this.firstId) || (!!this.firstClientId && row.clientId === this.firstClientId)) : -1;
    let start = boundary >= 0 ? boundary : Math.max(0, rows.length - limit);
    while (start < rows.length && (rows[start].isStreaming || isProtectedMessageRow(rows[start]))) start++;
    if (start === rows.length) {
      this.hidden = 0;
      if (confirmed && !rows.length) this.unrestricted = true;
      return rows;
    }
    this.hidden = start > 0 && rows.slice(0, start).some((row: RemoteMessage): boolean =>
      !row.isStreaming && !isProtectedMessageRow(row)) ? start : 0;
    this.pinned = confirmed || boundary >= 0;
    this.firstId = rows[start].id;
    this.firstClientId = rows[start].clientId;
    if (!this.hidden) return rows;
    const earlier = rows[Math.max(0, start - limit)];
    this.earlierId = earlier.id;
    this.earlierClientId = earlier.clientId;
    return rows.filter((row: RemoteMessage, index: number): boolean =>
      index >= start || row.isStreaming || isProtectedMessageRow(row));
  }

  revealEarlier(limit: number): number {
    const added = Math.min(limit, this.hidden);
    if (added === this.hidden) this.unrestricted = true;
    this.pinned = true;
    this.firstId = this.earlierId;
    this.firstClientId = this.earlierClientId;
    return added;
  }
}

export class RecentTaskReadingPositions {
  private owner: string = '';
  private entries: Map<string, TaskReadingPosition> = new Map();

  open(owner: string, device: string, session: string, visit: number, pane: string): TaskReadingPosition {
    if (owner !== this.owner) {
      this.entries.clear();
      this.owner = owner;
    }
    const key = JSON.stringify([visit, pane]);
    const sessionKey = JSON.stringify([device, session]);
    const previous = this.entries.get(key);
    const position = previous?.sessionKey === sessionKey ? previous : new TaskReadingPosition();
    position.sessionKey = sessionKey;
    this.entries.delete(key);
    this.entries.set(key, position);
    if (this.entries.size > 8) this.entries.delete(Array.from(this.entries.keys())[0]);
    return position;
  }
}

export const recentTaskReadingPositions = new RecentTaskReadingPositions();
