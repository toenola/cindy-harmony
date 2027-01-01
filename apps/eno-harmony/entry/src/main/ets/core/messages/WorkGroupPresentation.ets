/**
 * 工作过程收起态的纯展示投影。
 *
 * 页面只负责渲染这里产出的行；嵌套工作组展开、探索工具归类、重复读取收敛
 * 和摘要文案都集中在这里，避免继续堆进 TaskPage。
 */

import {
  RenderItem,
  RenderThinkingItem,
  RenderToolGroupItem,
  RenderToolItem,
  RenderWorkGroupItem,
  summarizeText,
} from './MessageRender';
import { ToolActionPresentation, projectToolUseActions } from './ToolUsePresentation';
import { HistoryWorkPresentation } from './HistoryWorkPresentation';
import { readBool, readStr } from '../tasks/TaskModels';

const WORK_PREVIEW_LIMIT = 3;

export class WorkPreviewRow {
  key: string = '';
  kind: string = '';
  text: string = '';
  done: boolean = false;
  error: boolean = false;
  explorationKind: string = 'other';
  readKey: string = '';
  /** 活动收起态也要保留真实工具行，才能与完整工作组共享展开命令/结果状态。 */
  tool: RenderToolItem | null = null;
  action: ToolActionPresentation | null = null;
}

class WorkExplorationCount {
  reads: number = 0;
  searches: number = 0;
  lists: number = 0;
  unsupported: boolean = false;
}

function appendWorkPreviewRows(children: RenderItem[], rows: WorkPreviewRow[], waitingLabel: string): void {
  for (let i = 0; i < children.length; i++) {
    const child = children[i];
    if (child.type === 'work_group') {
      appendWorkPreviewRows((child as RenderWorkGroupItem).children, rows, waitingLabel);
    } else if (child.type === 'thinking') {
      const thinking = child as RenderThinkingItem;
      const row = new WorkPreviewRow();
      row.key = child.key;
      row.kind = 'thinking';
      row.text = thinking.body.trim().length > 0
        ? summarizeText(thinking.body, 120)
        : '思考中…';
      rows.push(row);
    } else if (child.type === 'tool_group') {
      const tools = (child as RenderToolGroupItem).tools;
      for (let j = 0; j < tools.length; j++) {
        const tool = tools[j];
        const actions = projectToolUseActions(tool.toolName, tool.inputRaw, tool.inputText, tool.hints, waitingLabel);
        for (let k = 0; k < actions.length; k++) {
          const action = actions[k];
          const row = new WorkPreviewRow();
          row.key = `${child.key}-${tool.seq}-action-${action.actionIndex}`;
          row.kind = 'tool';
          row.done = tool.hasResult;
          row.error = tool.hasError;
          row.text = action.label;
          row.explorationKind = action.explorationKind;
          row.readKey = action.readKey;
          row.tool = tool;
          row.action = action;
          rows.push(row);
        }
      }
    }
  }
}

/** 同一探索段的重复读取只保留最后一次。 */
function dedupeWorkRowsFromTail(rawRows: WorkPreviewRow[]): WorkPreviewRow[] {
  const keptReversed: WorkPreviewRow[] = [];
  const seenReads = new Set<string>();
  // 与 shared recent projection 一致：从尾部保留同一探索段里最后一次读取。
  for (let i = rawRows.length - 1; i >= 0; i--) {
    const row = rawRows[i];
    if (row.kind === 'tool' && row.explorationKind === 'other') seenReads.clear();
    if (row.kind === 'tool' && row.explorationKind === 'read' && row.readKey.length > 0) {
      if (seenReads.has(row.readKey)) continue;
      seenReads.add(row.readKey);
    }
    keptReversed.push(row);
  }
  return keptReversed.reverse();
}

export function currentWorkStep<T>(steps: T[], running: (step: T) => boolean): number {
  for (let i = steps.length - 1; i >= 0; i--) if (running(steps[i])) return i;
  return steps.length - 1;
}

function pickWorkPreview<T>(steps: T[], limit: number, running: (step: T) => boolean): T[] {
  if (limit <= 0 || steps.length <= limit) return steps;
  const start = steps.length - limit;
  const current = currentWorkStep(steps, running);
  if (limit > 1 && current < start) return [steps[current], ...steps.slice(start + 1)];
  return steps.slice(start);
}

export function isRunningWorkPreviewRow(row: WorkPreviewRow): boolean {
  return row.kind === 'tool' && !row.done;
}

export function isRunningHistoryWorkLine(line: Record<string, Object>): boolean {
  return readStr(line, 'kind') === 'tool' && readStr(line, 'status') === 'running';
}

export function historyWorkPreviewLines(lines: Record<string, Object>[]): Record<string, Object>[] {
  return pickWorkPreview(lines, WORK_PREVIEW_LIMIT, isRunningHistoryWorkLine);
}

export function runningHistoryWorkLines(works: HistoryWorkPresentation[]): Record<string, Object>[] {
  const lines: Record<string, Object>[] = [];
  for (const work of works) {
    if (!readBool(work.summary, 'hasRunningTools', false)) continue;
    for (const line of work.lines) if (isRunningHistoryWorkLine(line)) lines.push(line);
  }
  return lines.slice(-WORK_PREVIEW_LIMIT);
}

export function workPreviewRows(item: RenderWorkGroupItem, limit: number = WORK_PREVIEW_LIMIT,
  waitingLabel: string = '等待', keep?: (row: WorkPreviewRow) => boolean): WorkPreviewRow[] {
  const rawRows: WorkPreviewRow[] = [];
  appendWorkPreviewRows(item.children, rawRows, waitingLabel);
  const recent = pickWorkPreview(dedupeWorkRowsFromTail(rawRows), limit,
    (row: WorkPreviewRow): boolean => item.isStreaming && isRunningWorkPreviewRow(row));
  return keep ? rawRows.filter((row: WorkPreviewRow): boolean => recent.includes(row) || keep(row)) : recent;
}

export function runningWorkPreviewRows(item: RenderWorkGroupItem, waitingLabel: string = '等待'): WorkPreviewRow[] {
  const rows: WorkPreviewRow[] = [];
  appendWorkPreviewRows(item.children, rows, waitingLabel);
  return rows.filter(isRunningWorkPreviewRow).slice(-WORK_PREVIEW_LIMIT);
}

/** 活动预览已经覆盖全部步骤时，展开不会增加信息，不再展示无效入口。 */
export function workGroupHasHiddenRows(item: RenderWorkGroupItem): boolean {
  return !item.isStreaming || workPreviewRows(item, 0).length > WORK_PREVIEW_LIMIT;
}

export function workExplorationSummary(item: RenderWorkGroupItem): string {
  const count = new WorkExplorationCount();
  const rows = workPreviewRows(item, 0);
  for (let i = 0; i < rows.length; i++) {
    const row = rows[i];
    if (row.kind !== 'tool') continue;
    if (row.explorationKind === 'read') count.reads += 1;
    else if (row.explorationKind === 'search') count.searches += 1;
    else if (row.explorationKind === 'list') count.lists += 1;
    else count.unsupported = true;
  }
  if (count.unsupported || count.reads + count.searches + count.lists === 0) return '';
  const parts: string[] = [];
  if (count.reads > 0) parts.push(`读取 ${count.reads} 个文件`);
  if (count.searches > 0) parts.push(`搜索 ${count.searches} 次`);
  if (count.lists > 0) parts.push(`列出 ${count.lists} 次`);
  return parts.join(' · ');
}
