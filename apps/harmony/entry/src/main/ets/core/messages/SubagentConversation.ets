import { invokeErrorCode } from '../device-link/InvokeError';
import { readStr, readNum, recordOrEmpty } from '../tasks/TaskModels';

export class SubagentEntry {
  id: string = '';
  sequence: number = 0;
  role: string = '';
  content: string = '';
  childId: string = '';
  childTitle: string = '';
  toolCallId: string = '';
  toolPhase: string = '';
  toolName: string = '';
  toolInputJson: string = '';
  isError: boolean = false;
}
export function parseSubagentEntries(value: Object): SubagentEntry[] {
  if (!Array.isArray(value)) return [];
  return (value as Object[]).map((raw: Object): SubagentEntry => {
    const row = recordOrEmpty(raw);
    const entry = new SubagentEntry();
    entry.id = readStr(row, 'id'); entry.sequence = readNum(row, 'sequence', 0);
    entry.role = readStr(row, 'role'); entry.content = readStr(row, 'content');
    entry.childTitle = readStr(row, 'childTitle'); entry.childId = readStr(row, 'childId'); entry.toolCallId = readStr(row, 'toolCallId');
    entry.toolPhase = readStr(row, 'toolPhase'); entry.toolName = readStr(row, 'toolName');
    entry.toolInputJson = readStr(row, 'toolInputJson'); entry.isError = row['isError'] === true;
    return entry;
  });
}
export class SubagentConversationRow {
  childId: string = '';
  childTitle: string = '';
  id: string = '';
  role: string = '';
  content: string = '';
  input: string = '';
  result: string = '';
  isError: boolean = false;
  done: boolean = false;
}
/** Mirrors maker-shared/subagentConversation: pair tools within a child, keep system noise separate. */
export function projectSubagentConversation(entries: SubagentEntry[]): SubagentConversationRow[] {
  const rows: SubagentConversationRow[] = [];
  const byCall = new Map<string, SubagentConversationRow>();
  const anonymous = new Map<string, SubagentConversationRow[]>();
  for (const entry of entries) {
    if (entry.role === 'system') continue;
    const key = JSON.stringify([entry.childId, entry.toolCallId]);
    const stack = anonymous.get(entry.childId) ?? [];
    if (entry.role === 'tool' && entry.toolPhase === 'end') {
      const paired = entry.toolCallId ? byCall.get(key) : stack[stack.length - 1];
      if (paired !== undefined) {
        paired.result = entry.content; paired.done = true; paired.isError = entry.isError;
        if (!paired.content) paired.content = entry.toolName;
        if (entry.toolCallId) byCall.delete(key); else stack.pop();
        continue;
      }
    }
    const row = new SubagentConversationRow();
    row.childId = entry.childId;
    row.childTitle = entry.childTitle; row.id = entry.id; row.role = entry.role; row.content = entry.content;
    row.isError = entry.isError;
    if (entry.role === 'tool') {
      row.content = entry.toolPhase === 'start' ? entry.content || entry.toolName : entry.toolName;
      row.input = entry.toolInputJson;
      row.done = entry.toolPhase !== 'start';
      if (row.done) row.result = entry.content;
      else if (entry.toolCallId) byCall.set(key, row);
      else { stack.push(row); anonymous.set(entry.childId, stack); }
    }
    rows.push(row);
  }
  return rows;
}
export type SubagentRead = (channel: string, args: Object[]) => Promise<Object | undefined>;
export class PiChild {
  id: string = '';
  title: string = '';
  task: string = '';
  status: string = '';
  output: string = '';
  resultReady?: boolean;
  identityAliases?: string[];
}

export function piActions(run: Record<string, Object>, child: PiChild | undefined, parentPi: boolean): string[] {
  if (run['provider'] !== 'pi') return [];
  const caps = recordOrEmpty(run['capabilities']);
  if (run['status'] !== 'running') return caps['resume'] && parentPi ? ['resume'] : [];
  if (child && !['running', 'queued'].includes(child.status)) return [];
  const actions: string[] = [];
  if (caps['steer']) {
    if (!(child?.resultReady ?? !!child?.output?.trim())) actions.push('steer');
    actions.push('follow_up');
  }
  if (caps['stop']) actions.push('stop');
  return actions;
}

export class SubagentConversationState {
  run: Record<string, Object> = {};
  full: boolean = false;
  loading: boolean = false;
  running: boolean = false;
  error: string = '';
  assignment: string = '';
  result: string = '';
  rows: SubagentConversationRow[] = [];
  system: SubagentEntry[] = [];
  hasMore: boolean = false;
}
export class SubagentConversationStore {
  state: SubagentConversationState = new SubagentConversationState();
  private entries: SubagentEntry[] = [];
  private cursor: string = '';
  private revision: string = '';
  private finished: string = '';
  private generation: number = 0;
  private busy: boolean = false;
  private read: SubagentRead;
  private session: string;
  private provider: string;
  private alias: string;
  private changed: (state: SubagentConversationState) => void;
  constructor(read: SubagentRead, session: string, provider: string,
    alias: string, changed: (state: SubagentConversationState) => void) {
    this.read = read; this.session = session; this.provider = provider;
    this.alias = alias; this.changed = changed;
  }
  cancel(): void { this.generation++; }
  async refresh(): Promise<void> {
    if (this.busy || !this.alias) return;
    const generation = this.generation;
    this.busy = true; this.state.loading = true; this.publish();
    try {
      const request: Record<string, Object> = {};
      request['sessionId'] = this.session; request['provider'] = this.provider; request['runIdOrAlias'] = this.alias;
      const reply = recordOrEmpty(await this.read('local-db:subagent-runs:detail', [request]));
      if (generation !== this.generation) return;
      const run = recordOrEmpty(reply['run']);
      this.state.full = reply['supported'] === true && readStr(run, 'provider') === this.provider
        && readStr(run, 'parentSessionId') === this.session
        && recordOrEmpty(run['capabilities'])['viewFullTranscript'] === true;
      this.state.run = this.state.full ? run : {};
      this.state.running = readStr(run, 'status') === 'running';
      this.state.error = '';
      if (!this.state.full) return;
      this.state.assignment = readStr(run, 'description');
      if (Array.isArray(run['children'])) {
        const assignments = (run['children'] as Object[]).map((child: Object): string => {
          const row = recordOrEmpty(child);
          return [readStr(row, 'title') || readStr(row, 'role'), readStr(row, 'task')].filter((text: string): boolean => text.length > 0).join('\n');
        }).filter((text: string): boolean => text.length > 0);
        if (assignments.length > 0) this.state.assignment = assignments.join('\n\n');
      }
      this.state.result = readStr(run, 'returnedResult');
      this.clearRepeatedSummary();
      const revision = readStr(run, 'transcriptRevision');
      const settled = revision || (readStr(run, 'status') !== 'running' ? `${run['updatedAt']}` : '');
      if (this.finished && this.finished === settled) return;
      const restart = revision.length > 0 && this.finished.length > 0;
      const cursor = restart ? '' : this.cursor;
      const pageRequest: Record<string, Object> = {};
      pageRequest['sessionId'] = this.session; pageRequest['provider'] = this.provider;
      pageRequest['runIdOrAlias'] = readStr(run, 'id'); pageRequest['limit'] = 25;
      if (cursor) pageRequest['cursor'] = cursor;
      const page = recordOrEmpty(await this.read('local-db:subagent-runs:transcript', [pageRequest]));
      if (generation !== this.generation) return;
      if (page['supported'] !== true) { this.state.full = false; return; }
      const entries = parseSubagentEntries(page['entries']);
      const previous = cursor ? this.entries : [];
      const byId = new Map<string, SubagentEntry>();
      for (const entry of previous) byId.set(entry.id, entry);
      for (const entry of entries) {
        if (this.provider === 'codex' || this.provider === 'acp' || !byId.has(entry.id)) byId.set(entry.id, entry);
      }
      this.entries = Array.from(byId.values());
      if (this.provider === 'codex' || this.provider === 'acp') this.entries.sort((a: SubagentEntry, b: SubagentEntry): number => a.sequence - b.sequence);
      if (!cursor) this.revision = revision;
      const next = readStr(page, 'nextCursor');
      this.cursor = next || readStr(page, 'tailCursor');
      this.state.hasMore = next.length > 0;
      this.finished = next ? '' : this.revision || settled;
      this.state.rows = projectSubagentConversation(this.entries);
      this.state.system = this.entries.filter((entry: SubagentEntry): boolean => entry.role === 'system');
      this.clearRepeatedSummary();
    } catch (error) {
      if (generation === this.generation) {
        const message = (error as Error).message.replace(/\[IPC_ERROR\]\s*/g, '');
        const effectiveCode = invokeErrorCode(error as Error);
        if (effectiveCode === 'CHANNEL_NOT_ALLOWED' || effectiveCode === 'UNSUPPORTED_CAPABILITY') this.state.full = false;
        else this.state.error = message;
      }
    } finally {
      this.busy = false;
      if (generation === this.generation) { this.state.loading = false; this.publish(); }
    }
  }
  private clearRepeatedSummary(): void {
    if (this.entries.some((entry: SubagentEntry): boolean => entry.role === 'parent')) this.state.assignment = '';
    if (this.entries.some((entry: SubagentEntry): boolean => entry.role === 'subagent' && entry.content.trim() === this.state.result.trim())) this.state.result = '';
  }
  private publish(): void {
    const next = new SubagentConversationState();
    next.run = this.state.run;
    next.running = this.state.running; next.full = this.state.full; next.loading = this.state.loading; next.error = this.state.error;
    next.assignment = this.state.assignment; next.result = this.state.result;
    next.rows = this.state.rows; next.system = this.state.system; next.hasMore = this.state.hasMore;
    this.state = next; this.changed(next);
  }
}
