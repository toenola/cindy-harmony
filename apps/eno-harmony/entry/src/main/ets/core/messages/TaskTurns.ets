import { RenderItem } from './MessageRender';
import { TurnSummary, projectTaskTurns, turnHistory, turnSummary } from './portable/taskPresentation';
import { readStr } from '../tasks/TaskModels';

export class FileTurnItem extends RenderItem {
  summary: TurnSummary = { id: '', anchorClientId: '', fileCount: 0, additions: 0, deletions: 0, paths: [], fileNames: [], partial: false };
}

export class SilentTurnItem extends RenderItem {
  children: RenderItem[] = [];
  taskIds: string[] = [];
  turnIds: string[] = [];
  open: boolean = false;
  preview: string = '';
  count: number = 0;
}

export class TaskTurns {
  private history: TurnSummary[] = [];
  private updates: Map<string, TurnSummary> = new Map();
  private revision: number = 0;
  private shown: string[] = [];
  private opened: Set<string> = new Set();
  private unreadAt: number = -1;
  private session: string = '';

  enter(session: string, readAt: number): void {
    this.shown = [];
    this.opened.clear();
    this.unreadAt = readAt;
    if (session !== this.session) {
      this.session = session;
      this.updates.clear();
      this.history = [];
      this.revision++;
    }
  }

  async load(session: string, invoke: (channel: string, args: Object[]) => Promise<Object | undefined>,
    changed: () => void): Promise<void> {
    const generation = ++this.revision;
    const previous = new Map<string, TurnSummary>();
    for (const entry of this.history) previous.set(entry.id, entry);
    this.updates.forEach((entry: TurnSummary): void => { previous.set(entry.id, entry); });
    this.history = Array.from(previous.values());
    this.updates.clear();
    const payload: Record<string, Object> = { 'sessionId': session };
    const request: Record<string, Object> = { 'op': 'turn-list', 'payload': payload };
    const result = await invoke('git-review:remote-op', [request]);
    if (generation !== this.revision || !(result as Record<string, Object>)?.['ok']) return;
    this.history = turnHistory(result, session);
    if (previous.size || this.history.length || this.updates.size) changed();
  }

  receive(session: string, data: Object | undefined): boolean {
    const raw = data as Record<string, Object>;
    if (!raw || readStr(raw, 'sessionId') !== session) return false;
    const summary = turnSummary(raw['summary'], session);
    if (!summary) return false;
    this.updates.set(summary.id, summary);
    return true;
  }

  toggle(ids: string[], open: boolean): void {
    for (const id of ids) {
      if (open) this.opened.add(id);
      else this.opened.delete(id);
    }
  }

  project(rows: RenderItem[], companion: boolean, fold: boolean, target: string, initialLoadResolved: boolean = true): RenderItem[] {
    if (!companion && !this.history.length && !this.updates.size) return rows;
    const summaries = new Map<string, TurnSummary>();
    if (!companion) {
      for (const entry of this.history) summaries.set(entry.id, entry);
      this.updates.forEach((value: TurnSummary, key: string): void => { summaries.set(key, value); });
    }
    const result = projectTaskTurns(rows, Array.from(summaries.values()), companion && fold, Array.from(this.opened),
      target ? [target] : [], this.unreadAt, initialLoadResolved ? this.shown : []) as RenderItem[];
    for (const entry of result) {
      if (entry.type === 'silent_turns' && (entry as SilentTurnItem).open) {
        this.toggle((entry as SilentTurnItem).turnIds, true);
        this.unreadAt = -1;
      }
    }
    return result;
  }
}
