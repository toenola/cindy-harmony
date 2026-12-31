import { RenderItem, RenderThinkingItem, RenderToolGroupItem, RenderWorkGroupItem } from './MessageRender';
import { projectToolUseActions } from './ToolUsePresentation';
import { readObj, readStr, recordOrEmpty } from '../tasks/TaskModels';

export type WorkRhythmLevel = 1 | 2 | 3 | 4;

export class WorkRhythmBeat {
  level: WorkRhythmLevel;
  error: boolean;

  constructor(level: WorkRhythmLevel, error: boolean) {
    this.level = level;
    this.error = error;
  }
}

export class WorkRhythmCounts {
  thinking: number = 0;
  looking: number = 0;
  acting: number = 0;
  editing: number = 0;
}

export class WorkRhythmPresentation {
  groupKey: string = '';
  running: boolean = false;
  clusters: WorkRhythmBeat[][] = [];
  counts: WorkRhythmCounts = new WorkRhythmCounts();
  totalSteps: number = 0;
  failedCount: number = 0;
  showRhythm: boolean = false;

  showOverview(expanded: boolean, awaitingDetails: boolean): boolean {
    return this.showRhythm && expanded && !awaitingDetails;
  }
}

class WorkRhythmStep {
  beat: WorkRhythmBeat;
  exploration: string;
  readKey: string;
  waitKey: string;

  constructor(beat: WorkRhythmBeat, exploration: string = '', readKey: string = '', waitKey: string = '') {
    this.beat = beat;
    this.exploration = exploration;
    this.readKey = readKey;
    this.waitKey = waitKey;
  }
}

function isLookingIntent(action: string): boolean {
  return ['read', 'list', 'search', 'inspect', 'inspectRepository', 'inspectEnvironment', 'fetch'].includes(action);
}

function descriptorLevel(descriptor: Record<string, Object>): WorkRhythmLevel {
  const kind = readStr(descriptor, 'kind');
  if (kind === 'file') return readStr(descriptor, 'action') === 'read' ? 2 : 4;
  if (kind === 'fileChange') return 4;
  if (kind === 'search' || kind === 'web' || kind === 'wait') return 2;
  return kind === 'command' && isLookingIntent(readStr(readObj(descriptor, 'intent'), 'action')) ? 2 : 3;
}

function collabWaitKey(name: string, inputRaw: string): string {
  if (!name.startsWith('collab:') || !['wait', 'waitagent', 'wait_agent'].includes(name.slice(7).toLowerCase())) return '';
  const input: Record<string, Object> = recordOrEmpty(inputRaw ? JSON.parse(inputRaw) as Object : undefined);
  const ids = new Set<string>();
  for (const key of ['receiverThreadIds', 'receiver_thread_ids', 'agentIds', 'agent_ids']) {
    const values = input[key];
    if (!Array.isArray(values)) continue;
    for (const value of values as Object[]) if (typeof value === 'string' && value.trim()) ids.add(value.trim());
  }
  for (const key of ['threadId', 'thread_id', 'agentId', 'agent_id', 'id']) {
    const id = readStr(input, key).trim();
    if (id) ids.add(id);
  }
  if (ids.size > 0) return JSON.stringify(Array.from(ids).sort());
  const count = input['targetCount'];
  return typeof count === 'number' && count > 0 ? 'count:' + String(count) : 'any';
}

function appendLocalSteps(children: RenderItem[], steps: WorkRhythmStep[]): void {
  for (const child of children) {
    if (child.type === 'work_group') {
      appendLocalSteps((child as RenderWorkGroupItem).children, steps);
    } else if (child.type === 'thinking') {
      const thought = child as RenderThinkingItem;
      if (!thought.redacted && thought.body.trim()) steps.push(new WorkRhythmStep(new WorkRhythmBeat(1, false), 'thinking'));
    } else if (child.type === 'tool_group') {
      for (const tool of (child as RenderToolGroupItem).tools) {
        for (const action of projectToolUseActions(tool.toolName, tool.inputRaw, tool.inputText, tool.hints)) {
          const error = tool.hasResult && tool.hasError;
          steps.push(new WorkRhythmStep(new WorkRhythmBeat(action.level as WorkRhythmLevel, error),
            action.explorationKind, action.readKey, error ? '' : collabWaitKey(tool.toolName, tool.inputRaw)));
        }
      }
    }
  }
}

function localBeats(group: RenderWorkGroupItem): WorkRhythmBeat[] {
  const steps: WorkRhythmStep[] = [];
  appendLocalSteps(group.children, steps);
  const kept: WorkRhythmBeat[] = [];
  const reads = new Set<string>();
  let nextWait = '';
  for (let i = steps.length - 1; i >= 0; i--) {
    const step = steps[i];
    if (step.exploration === 'other') reads.clear();
    if (step.readKey && reads.has(step.readKey)) continue;
    if (step.readKey) reads.add(step.readKey);
    if (step.waitKey && nextWait === step.waitKey) continue;
    nextWait = step.waitKey;
    kept.push(step.beat);
  }
  return kept.reverse();
}

function hostedBeats(lines: Record<string, Object>[]): WorkRhythmBeat[] {
  const beats: WorkRhythmBeat[] = [];
  for (const line of lines) {
    const kind = readStr(line, 'kind');
    if (kind === 'thinking' && readStr(line, 'text').trim()) beats.push(new WorkRhythmBeat(1, false));
    if (kind === 'tool') {
      beats.push(new WorkRhythmBeat(descriptorLevel(readObj(line, 'descriptor')),
        readStr(line, 'status') !== 'running' && line['hasError'] === true));
    }
  }
  return beats;
}

function sampleBeats(beats: WorkRhythmBeat[], count: number): WorkRhythmBeat[] {
  const sampled: WorkRhythmBeat[] = [];
  for (let i = 0; i < count; i++) {
    const from = Math.floor(i * beats.length / count);
    const to = Math.floor((i + 1) * beats.length / count);
    let level: WorkRhythmLevel = 1;
    let error = false;
    for (let j = from; j < to; j++) {
      level = Math.max(level, beats[j].level) as WorkRhythmLevel;
      error = error || beats[j].error;
    }
    sampled.push(new WorkRhythmBeat(level, error));
  }
  return sampled;
}

function compressClusters(clusters: WorkRhythmBeat[][], total: number): WorkRhythmBeat[][] {
  const cap = 40;
  if (total <= cap) return clusters;
  if (clusters.length > cap) {
    const flat: WorkRhythmBeat[] = [];
    for (const cluster of clusters) {
      for (const beat of cluster) flat.push(beat);
    }
    return [sampleBeats(flat, cap)];
  }
  const remaining = cap - clusters.length;
  const shares = clusters.map((cluster: WorkRhythmBeat[]): number =>
    (cluster.length - 1) * remaining / (total - clusters.length));
  const counts = shares.map((share: number): number => 1 + Math.floor(share));
  let left = cap - counts.reduce((sum: number, count: number): number => sum + count, 0);
  const order = shares.map((_share: number, index: number): number => index);
  order.sort((a: number, b: number): number =>
    (shares[b] - Math.floor(shares[b])) - (shares[a] - Math.floor(shares[a])));
  for (const index of order) {
    if (left === 0) break;
    if (counts[index] >= clusters[index].length) continue;
    counts[index]++;
    left--;
  }
  return clusters.map((cluster: WorkRhythmBeat[], index: number): WorkRhythmBeat[] => sampleBeats(cluster, counts[index]));
}

export function projectWorkRhythm(group: RenderWorkGroupItem,
  historyLines: (phase: RenderWorkGroupItem) => Record<string, Object>[] = (): Record<string, Object>[] => []): WorkRhythmPresentation {
  const out = new WorkRhythmPresentation();
  out.groupKey = group.key;
  out.running = group.isStreaming;
  const phases: RenderWorkGroupItem[] = [];
  for (const child of group.children) {
    if (child.type === 'work_group') phases.push(child as RenderWorkGroupItem);
  }
  if (phases.length === 0) phases.push(group);
  const clusters: WorkRhythmBeat[][] = [];
  for (const phase of phases) {
    const lines = historyLines(phase);
    const beats = lines.length > 0 ? hostedBeats(lines) : localBeats(phase);
    if (beats.length > 0) clusters.push(beats);
    for (const beat of beats) {
      out.totalSteps++;
      if (beat.error) out.failedCount++;
      if (beat.level === 1) out.counts.thinking++;
      else if (beat.level === 2) out.counts.looking++;
      else if (beat.level === 3) out.counts.acting++;
      else out.counts.editing++;
    }
  }
  out.clusters = compressClusters(clusters, out.totalSteps);
  out.showRhythm = out.totalSteps >= 2;
  return out;
}
