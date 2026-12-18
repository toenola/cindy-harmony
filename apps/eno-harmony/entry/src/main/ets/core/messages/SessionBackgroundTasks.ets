import { RemoteMessage, readStr, recordOrEmpty } from '../tasks/TaskModels';
import { AgentTaskUpdate, deriveAgentTaskStatus, findAgentTaskUpdate } from './AgentTaskStore';
import { parseToolUse, toolResultUseId } from './MessageRender';

export class BackgroundTaskRow {
  key: string = '';
  title: string = '';
  status: string = '';
  updatedAt: number = 0;
}

export class BackgroundTaskLists {
  running: BackgroundTaskRow[] = [];
  completed: BackgroundTaskRow[] = [];
}

export function backgroundTaskSnapshots(response: Object | undefined): AgentTaskUpdate[] {
  const tasks = recordOrEmpty(response)['tasks'];
  const snapshots: AgentTaskUpdate[] = [];
  if (!Array.isArray(tasks)) return snapshots;
  for (const task of tasks as Object[]) {
    const raw = recordOrEmpty(task);
    const update = new AgentTaskUpdate();
    update.taskId = readStr(raw, 'taskId');
    update.parentToolUseId = readStr(raw, 'toolUseId');
    update.taskType = readStr(raw, 'taskType');
    update.title = readStr(raw, 'title');
    snapshots.push(update);
  }
  return snapshots;
}

function compactTitle(value: string): string {
  const title = value.replace(/\s+/g, ' ').trim();
  return title.length > 96 ? title.slice(0, 95) + '…' : title;
}

function workflowId(result: string): string {
  const match = /"task_?id"\s*:\s*"([A-Za-z0-9_-]{4,64})"/i.exec(result)
    ?? /\bTask ID:\s*([A-Za-z0-9_-]{4,64})\b/.exec(result);
  return match ? match[1] : '';
}

function taskStatus(message: RemoteMessage, name: string, input: string, result: string, settled: boolean,
  update: AgentTaskUpdate | undefined, streaming: boolean): string {
  const pending = streaming ? 'running' : 'stopped';
  if (name === 'Workflow' || (name === 'Bash' && update?.taskType === 'local_bash')) {
    return update?.status ?? (settled ? 'completed' : pending);
  }
  if (message.agentTaskStatus) return message.agentTaskStatus;
  if ((name === 'Agent' || name === 'Task') && result.trim().startsWith('<tool_use_error>')
    && (!update || update.status === 'running')) return 'failed';
  if (!update) return settled ? 'completed' : pending;
  return deriveAgentTaskStatus(update.status, name, input, result);
}

export function listSessionBackgroundTasks(messages: RemoteMessage[], updates: Map<string, AgentTaskUpdate>,
  streaming: boolean, snapshots: AgentTaskUpdate[] = []): BackgroundTaskLists {
  const tasks = new Map<string, AgentTaskUpdate>(updates);
  for (const snapshot of snapshots) {
    const current = updates.get(snapshot.taskId) ?? updates.get(snapshot.parentToolUseId) ?? snapshot;
    tasks.set(snapshot.taskId, current);
    if (snapshot.parentToolUseId) tasks.set(snapshot.parentToolUseId, current);
  }
  const results = new Map<string, RemoteMessage>();
  for (const message of messages) {
    if (message.role === 'tool_result') results.set(toolResultUseId(message), message);
  }
  const lists = new BackgroundTaskLists();
  const seen = new Set<string>();
  const append = (key: string, title: string, status: string, update?: AgentTaskUpdate): void => {
    const item = new BackgroundTaskRow();
    item.key = key;
    item.title = compactTitle(title);
    item.status = status;
    item.updatedAt = Date.parse(update?.updatedAt ?? '') || 0;
    if (status === 'running') lists.running.push(item);
    else lists.completed.push(item);
  };
  for (let i = 0; i < messages.length; i++) {
    const message = messages[i];
    if (message.role !== 'tool_use') continue;
    const name = readStr(recordOrEmpty(message.content), 'toolName');
    if (name !== 'Agent' && name !== 'Task' && name !== 'subagent' && name !== 'acp:subagent'
      && !/^collab:spawn/i.test(name) && name !== 'Workflow' && name !== 'Bash') continue;
    const tool = parseToolUse(message);
    const input = tool.inputRaw ? recordOrEmpty(JSON.parse(tool.inputRaw) as Object) : recordOrEmpty(undefined);
    if (name === 'Bash' && input['run_in_background'] !== true) continue;
    let result = tool.toolUseId ? results.get(tool.toolUseId) : undefined;
    for (let j = i + 1; !result && j < messages.length && messages[j].role === 'tool_result'; j++) {
      if (!toolResultUseId(messages[j])) result = messages[j];
    }
    const content = result?.content;
    const text = typeof content === 'string' ? content : name === 'Workflow' && content ? JSON.stringify(content) : '';
    const id = name === 'Workflow' ? workflowId(text) : '';
    const update = findAgentTaskUpdate(tasks, tool.toolUseId, message.clientId) ?? tasks.get(id);
    const key = update?.taskId || id || tool.toolUseId || message.clientId;
    if (seen.has(key) || seen.has(tool.toolUseId)) continue;
    seen.add(key);
    if (tool.toolUseId) seen.add(tool.toolUseId);
    const title = update?.workflowName || update?.title || readStr(input, 'description') ||
      (name === 'Bash' ? readStr(input, 'command') : readStr(input, 'task') || readStr(input, 'name') || readStr(input, 'prompt'));
    append(key, title, taskStatus(message, name, tool.inputRaw, text, !!result, update, streaming), update);
  }
  tasks.forEach((update: AgentTaskUpdate): void => {
    if (seen.has(update.taskId) || seen.has(update.parentToolUseId) || (!streaming && update.status !== 'running')) return;
    seen.add(update.taskId);
    append(update.taskId, update.workflowName || update.title, update.status, update);
  });
  lists.completed.reverse().sort((a: BackgroundTaskRow, b: BackgroundTaskRow): number => b.updatedAt - a.updatedAt);
  return lists;
}

export function hasRunningBackgroundTasks(messages: RemoteMessage[], updates: Map<string, AgentTaskUpdate>,
  streaming: boolean): boolean {
  return listSessionBackgroundTasks(messages, updates, streaming).running.length > 0;
}
