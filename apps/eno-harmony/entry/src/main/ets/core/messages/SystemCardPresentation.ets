/** 系统卡只消费结构化 metadata，禁止把内部 JSON 当普通消息正文展示。 */
import { readObj, TaskMove } from '../tasks/TaskModels';
import { formatWorkDuration } from './MessageSourcePresentation';

export class SystemCardRow {
  label: string = '';
  value: string = '';
}

export class SystemCardPresentation {
  title: string = '';
  summary: string = '';
  routeKind: string = '';
  handoffNotice: string = '';
  subtitle: string = '';
  body: string = '';
  rows: SystemCardRow[] = [];
  danger: boolean = false;
}

export type TaskMoveLocalizer = (key: string, args: string[]) => string;

export function taskMoveReadOnlyReason(move: TaskMove | undefined, text: TaskMoveLocalizer): string {
  if (move === undefined) return '';
  const deviceName = move.deviceName || text('v143_other_computer', []);
  return text(move.state === 'moved' ? 'v143_task_moved_readonly' : 'v143_task_moving_readonly', [deviceName]);
}

function defaultTaskMoveText(key: string, args: string[]): string {
  if (key === 'v143_task_move_title') return '已从 ' + args[0] + ' 移到 ' + args[1];
  if (key === 'v143_task_move_model') return '这里没有 ' + args[0] + '，改用 ' + args[1] + ' 继续';
  return '另一台电脑';
}

export function deriveSystemCardPresentation(
  type: string,
  data: Record<string, Object>,
  text: TaskMoveLocalizer = defaultTaskMoveText,
  effortLabel: (effort: string) => string = (effort: string): string => effort,
): SystemCardPresentation {
  const out = new SystemCardPresentation();
  if (type === 'goal-complete') {
    out.title = '目标已完成';
    out.body = firstString(data, ['reason', 'message', 'summary']);
    pushNumberRow(out, '执行轮次', data['turnsUsed']);
    pushDurationRow(out, data['elapsedMs']);
  } else if (type === 'goal-resumed') {
    out.title = readString(data, 'kind') === 'capacity-resumed' ? '目标已恢复推进' : '目标继续执行';
    out.body = firstString(data, ['message', 'reason', 'detail']);
  } else if (type === 'agent-switch') {
    out.title = 'Agent 已切换';
    const from = firstString(data, ['fromAgentKind', 'from']);
    const to = firstString(data, ['toAgentKind', 'to']);
    if (from.length > 0) pushRow(out, '原 Agent', agentLabel(from));
    if (to.length > 0) pushRow(out, '当前 Agent', agentLabel(to));
    const model = firstString(data, ['toModel', 'model']);
    if (model.length > 0) pushRow(out, '模型', model);
    out.subtitle = agentSwitchHistoryNotice(data, text);
  } else if (type === 'learn') {
    const runId = readString(data, 'runId');
    const error = readString(data, 'error');
    out.danger = error.length > 0;
    out.title = runId.length > 0 ? '技能学习已启动'
      : error === 'learn-busy' ? '已有技能学习正在进行' : '技能学习未启动';
    out.body = firstString(data, ['detail', 'message', 'input']);
    if (runId.length > 0) pushRow(out, '运行编号', runId.slice(0, 8));
  } else if (type === 'task-move') {
    const other = text('v143_other_computer', []);
    out.title = text('v143_task_move_title', [readString(data, 'from').trim() || other,
      readString(data, 'to').trim() || other]);
    const model = readObj(data, 'model');
    const from = readString(model, 'from').trim();
    const to = readString(model, 'to').trim();
    if (from && to) out.handoffNotice = text('v143_task_move_model', [from, to]);
  } else if (type === 'plugin-model-route') {
    const plugin = readString(data, 'pluginName').trim();
    const name = readString(data, 'modelName').trim();
    if (!plugin || !name) return out;
    const effort = readString(data, 'effort').trim();
    const model = effort ? name + ' · ' + effortLabel(effort) : name;
    const routed = data['outcome'] === 'routed';
    const why = readString(data, 'why');
    const key = routed ? 'v166_model_route_routed' : why === 'failed' ? 'v166_model_route_failed'
      : why === 'unavailable-route' ? 'v166_model_route_unavailable' : 'v166_model_route_no_opinion';
    out.title = text(key, [plugin, model]);
    const repeated = model.split(' · ').some((part: string): boolean => part.trim().toLowerCase() === plugin.toLowerCase());
    out.summary = routed ? ((repeated ? '' : plugin + ' · ') + model) : out.title;
    out.routeKind = !routed ? 'kept' : data['source'] === 'model-group' ? 'model-group' : 'plugin';
    out.body = routed ? readString(data, 'reason').trim() : '';
  } else if (type === 'compact') {
    out.title = compactBoundaryTitle(data);
  } else if (type === 'help') {
    out.title = '命令帮助';
    out.body = firstString(data, ['text', 'message', 'detail']);
  } else if (type === 'context') {
    out.title = '上下文状态';
    out.body = firstString(data, ['text', 'message', 'detail']);
  } else if (type === 'cost') {
    out.title = '本轮用量';
    out.body = firstString(data, ['text', 'message', 'detail']);
  } else if (type === 'pwd') {
    out.title = '当前工作目录';
    out.body = firstString(data, ['path', 'workingDir', 'text']);
  } else if (type === 'status') {
    out.title = '任务状态';
    out.body = firstString(data, ['text', 'message', 'status']);
  } else if (type === 'cmd') {
    out.title = '命令结果';
    out.body = firstString(data, ['text', 'message', 'detail']);
  } else {
    out.title = type.length > 0 ? type : '系统消息';
    out.body = firstString(data, ['text', 'message', 'detail', 'reason']);
    if (out.body.length === 0 && Object.keys(data).length > 0) {
      out.body = JSON.stringify(data).slice(0, 320);
    }
  }
  return out;
}

export function handoffCoverageKey(data: Record<string, Object>): string {
  const coverage = readString(data, 'handoffCoverage');
  if (data['resumed'] === true && data['nativeHistory'] !== 'fallback') {
    if (coverage === 'complete') return 'v152_handoff_resumed_complete';
    if (coverage === 'condensed') return 'v152_handoff_resumed_condensed';
  }
  if (coverage === 'complete') return 'v152_handoff_coverage_complete';
  if (coverage === 'condensed') return 'v152_handoff_coverage_condensed';
  return '';
}

function agentSwitchHistoryNotice(data: Record<string, Object>, text: TaskMoveLocalizer): string {
  const coverage = handoffCoverageKey(data);
  if (coverage.length > 0) return text(coverage, []);
  if (data['nativeHistory'] === 'fallback') return text('v152_handoff_fallback', []);
  return data['resumed'] === true ? text('v152_handoff_resumed', []) : '';
}

/** 从小到大命中第一个四舍五入后仍不满 1000 的单位；999.95 起进位到上一档（对齐 shared formatCompactTokens）。 */
export function formatCompactTokens(n: number): string {
  if (n < 1000) return String(n);
  const divisors: number[] = [1000, 1000000, 1000000000];
  const suffixes: string[] = ['k', 'M', 'B'];
  for (let i = 0; i < divisors.length; i++) {
    const scaled = n / divisors[i];
    if (scaled < 999.95) return `${scaled.toFixed(1)}${suffixes[i]}`;
  }
  return `${(n / 1000000000).toFixed(1)}B`;
}

/**
 * 压缩分隔条文案（对齐 Mobile formatCompactCard）：先写手动或自动；
 * 压缩前后两个读数都已知、压缩后大于 0 且确实变小时才追加「前 → 后 tokens」，
 * Codex 报 0、插件引擎只知道压缩前时都不显示数字。
 */
export function compactBoundaryTitle(data: Record<string, Object>): string {
  const parts: string[] = [readString(data, 'trigger') === 'manual' ? '手动压缩' : '自动压缩'];
  const preTokens = nonNegativeNumber(data['preTokens']);
  const postTokens = nonNegativeNumber(data['postTokens']);
  if (preTokens !== undefined && postTokens !== undefined && postTokens > 0 && preTokens > postTokens) {
    parts.push(`${formatCompactTokens(preTokens)} → ${formatCompactTokens(postTokens)} tokens`);
  }
  const durationMs = nonNegativeNumber(data['durationMs']);
  if (durationMs !== undefined && durationMs > 0) {
    parts.push(durationMs >= 3600000 ? formatWorkDuration(durationMs) : `${(durationMs / 1000).toFixed(1)}s`);
  }
  return parts.join(' · ');
}

function nonNegativeNumber(value: Object | undefined): number | undefined {
  return typeof value === 'number' && Number.isFinite(value) && value >= 0 ? value as number : undefined;
}

function readString(data: Record<string, Object>, key: string): string {
  const value = data[key];
  return typeof value === 'string' ? value as string : '';
}

function firstString(data: Record<string, Object>, keys: string[]): string {
  for (let i = 0; i < keys.length; i++) {
    const value = readString(data, keys[i]);
    if (value.length > 0) return value.slice(0, 4000);
  }
  return '';
}

function pushRow(out: SystemCardPresentation, label: string, value: string): void {
  if (value.length === 0) return;
  const row = new SystemCardRow();
  row.label = label;
  row.value = value;
  out.rows.push(row);
}

function pushNumberRow(out: SystemCardPresentation, label: string, value: Object | undefined): void {
  if (typeof value === 'number' && Number.isFinite(value)) pushRow(out, label, `${Math.floor(value)}`);
}

function pushDurationRow(out: SystemCardPresentation, value: Object | undefined): void {
  if (typeof value !== 'number' || !Number.isFinite(value) || value < 0) return;
  const seconds = Math.max(1, Math.round(value / 1000));
  pushRow(out, '耗时', seconds < 60 ? `${seconds} 秒` : `${Math.floor(seconds / 60)} 分 ${seconds % 60} 秒`);
}

function agentLabel(value: string): string {
  if (value === 'cc' || value === 'claude-code') return 'Claude Code';
  if (value === 'codex') return 'Codex';
  if (value === 'pi') return 'Pi';
  return value;
}
