import { readStr, recordOrEmpty } from '../tasks/TaskModels';

export class OrcaDispatchTask {
  sessionId: string = '';
  title: string = '';
  workerRef: boolean = false;
  workerId: string = '';
}

export class OrcaDispatchCall {
  tool: string = '';
  input: Object | undefined = undefined;
}

function receiptRecord(value: Object | undefined): Record<string, Object> {
  if (typeof value === 'string') {
    try { return recordOrEmpty(JSON.parse(value) as Object); } catch (_) { return {}; }
  }
  return recordOrEmpty(value);
}

export function dispatchCall(name: string, input: string): OrcaDispatchCall | undefined {
  const prefix = name.startsWith('mcp:cindy_orca:') ? 'mcp:cindy_orca:'
    : name.startsWith('mcp__cindy_orca__') ? 'mcp__cindy_orca__' : '';
  if (!prefix) return undefined;
  const direct = name.slice(prefix.length);
  const envelope: Record<string, Object> = direct === 'call_tool' ? receiptRecord(input) : {};
  const tool = direct === 'call_tool' ? readStr(envelope, 'name') : direct;
  if (!['send_to_worker', 'create_worker', 'create_workers', 'interrupt_worker', 'list_workers'].includes(tool)) {
    return undefined;
  }
  const out = new OrcaDispatchCall();
  out.tool = tool;
  out.input = direct === 'call_tool' ? envelope['args'] : input;
  return out;
}

function unwrapReceipt(value: Object | undefined, depth: number = 0,
  error: boolean = false): Record<string, Object> | undefined {
  if (depth > 4 || value === undefined) return undefined;
  if (typeof value === 'string') {
    const text = value.trim();
    const open = '<tool_use_error>';
    const close = '</tool_use_error>';
    if (text.startsWith(open) && text.endsWith(close)) {
      const row = receiptRecord(text.slice(open.length, -close.length));
      return row['ok'] === false && readStr(row, 'errorCode').trim() ? row : undefined;
    }
    try { return unwrapReceipt(JSON.parse(text) as Object, depth + 1, error); } catch (_) { return undefined; }
  }
  if (Array.isArray(value)) {
    const rows = value as Object[];
    const part: Record<string, Object> = rows.length === 1 ? receiptRecord(rows[0]) : {};
    return part['type'] === 'text' ? unwrapReceipt(part['text'], depth + 1, error) : undefined;
  }
  const row = receiptRecord(value);
  const hasError = error || row['isError'] === true;
  if (row['ok'] === true) return hasError ? undefined : row;
  if (row['ok'] === false) return readStr(row, 'errorCode').trim() ? row : undefined;
  return unwrapReceipt(row['type'] === 'text' ? row['text'] : row['content'], depth + 1, hasError);
}

function confirmedBatchTasks(values: Object | undefined, single: boolean = false): OrcaDispatchTask[] {
  if (!Array.isArray(values)) return [];
  const out: OrcaDispatchTask[] = [];
  for (const value of values as Object[]) {
    const row = receiptRecord(value);
    const state = readStr(row, 'initial_task_state');
    const sessionId = readStr(row, 'worker_session_id').trim();
    if ((!single && row['status'] !== 'created') || (state !== 'delivered' && state !== 'queued') || !sessionId) continue;
    const task = new OrcaDispatchTask();
    task.sessionId = sessionId;
    task.title = readStr(row, 'label').trim() || readStr(row, 'role').trim();
    task.workerId = readStr(row, 'worker_id').trim();
    out.push(task);
  }
  return out;
}

export function collectOrcaDispatchTasks(call: OrcaDispatchCall, content: Object | undefined,
  pending: Set<string>): OrcaDispatchTask[] {
  const receipt = unwrapReceipt(content);
  if (receipt === undefined) return [];
  if (call.tool === 'create_workers') {
    const batch = receipt['ok'] === false ? receiptRecord(receipt['data']) : receipt;
    const id = readStr(receipt, 'batch_id').trim();
    if (receipt['ok'] === true && receipt['status'] === 'in_progress' && id) pending.add(id);
    return confirmedBatchTasks(batch['results'] ?? receiptRecord(batch['data'])['results']);
  }
  if (receipt['ok'] !== true) return [];
  if (call.tool === 'create_worker') return confirmedBatchTasks([receipt], true);
  if (call.tool === 'list_workers') {
    const id = readStr(receiptRecord(call.input), 'wait_for_batch').trim();
    const batches = receipt['creation_batches'];
    if (!id || !pending.has(id) || !Array.isArray(batches)) return [];
    for (const row of batches as Object[]) {
      const batch = receiptRecord(row);
      if (batch['batch_id'] === id && ['completed', 'in_progress', 'interrupted'].includes(readStr(batch, 'status'))) {
        return confirmedBatchTasks(batch['results']);
      }
    }
    return [];
  }
  const sessionId = readStr(receipt, 'target_session_id').trim();
  if (!sessionId) return [];
  const task = new OrcaDispatchTask();
  task.sessionId = sessionId;
  task.title = readStr(receipt, 'target_title').trim();
  task.workerRef = true;
  return [task];
}

export class OrcaDispatchTarget {
  key: string = '';
  sessionId: string = '';
  title: string = '';
  workerId: string = '';
}

export class OrcaDispatchWorker {
  id: string = '';
  leadSideSessionId: string = '';
  displayName: string = '';
}

export function resolveOrcaDispatchTargets(tasks: OrcaDispatchTask[], workers: OrcaDispatchWorker[]): OrcaDispatchTarget[] {
  const targets = new Map<string, OrcaDispatchTarget>();
  const createdSessions = new Set<string>();
  const createdByWorkerId = new Map<string, string>();
  for (const task of tasks) {
    if (task.workerRef) continue;
    createdSessions.add(task.sessionId);
    if (task.workerId) createdByWorkerId.set(task.workerId, task.sessionId);
  }
  for (const task of tasks) {
    const worker = workers.find((row: OrcaDispatchWorker): boolean => row.leadSideSessionId === task.sessionId)
      ?? (task.workerRef ? workers.find((row: OrcaDispatchWorker): boolean => row.id === task.sessionId) : undefined);
    const sessionId = worker?.leadSideSessionId ?? (!task.workerRef || createdSessions.has(task.sessionId)
      ? task.sessionId : createdByWorkerId.get(task.sessionId) ?? '');
    const key = sessionId || task.sessionId;
    const previous = targets.get(key);
    const target = new OrcaDispatchTarget();
    target.key = key;
    target.sessionId = sessionId || previous?.sessionId || '';
    target.workerId = worker?.id ?? previous?.workerId ?? '';
    target.title = (worker?.displayName || task.title || previous?.title || '').replace(/^Worker · /, '').trim();
    targets.set(key, target);
  }
  return Array.from(targets.values());
}

export const ORCA_DISPATCH_NAME_LIMIT = 3;

export function truncateOrcaDispatchName(title: string): string {
  const chars = Array.from(title);
  return chars.length > 24 ? chars.slice(0, 24).join('') + '…' : title;
}
