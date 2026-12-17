import { WorkRhythmBeat, WorkRhythmCounts } from './WorkRhythmPresentation';

export const WORK_RHYTHM_BEAT_WIDTH = 2;
export const WORK_RHYTHM_BEAT_GAP = 2;
export const WORK_RHYTHM_CLUSTER_GAP = 6;
export const WORK_RHYTHM_BAR_HEIGHT = 14;

export class WorkRhythmBeatView {
  key: string = '';
  level: number = 1;
  error: boolean = false;
  gapBefore: number = 0;
}

export class WorkRhythmCountView {
  key: string = '';
  level: number = 1;
  error: boolean = false;
  label: string = '';
}

export function workRhythmBeatHeight(level: number): number {
  if (level >= 4) return 13;
  if (level === 3) return 9;
  if (level === 2) return 5;
  return 2;
}

export function encodeWorkRhythm(clusters: WorkRhythmBeat[][]): string {
  return clusters.map((cluster: WorkRhythmBeat[]): string => cluster.map((beat: WorkRhythmBeat): string =>
    String(beat.level) + (beat.error ? 'e' : '')).join('')).join('|');
}

export function decodeWorkRhythm(rhythm: string): WorkRhythmBeatView[] {
  const views: WorkRhythmBeatView[] = [];
  if (rhythm.length === 0) return views;
  const clusters = rhythm.split('|');
  for (let c = 0; c < clusters.length; c++) {
    const text = clusters[c];
    let first = true;
    for (let i = 0; i < text.length; i++) {
      const level = Number(text.charAt(i));
      if (!(level >= 1 && level <= 4)) continue;
      const view = new WorkRhythmBeatView();
      view.key = String(c) + ':' + String(i);
      view.level = level;
      view.error = text.charAt(i + 1) === 'e';
      view.gapBefore = views.length === 0 ? 0 : first ? WORK_RHYTHM_CLUSTER_GAP : WORK_RHYTHM_BEAT_GAP;
      first = false;
      views.push(view);
    }
  }
  return views;
}

export function workRhythmCountViews(counts: WorkRhythmCounts, failed: number, labels: string[]): WorkRhythmCountView[] {
  const values: number[] = [counts.thinking, counts.looking, counts.acting, counts.editing, failed];
  const views: WorkRhythmCountView[] = [];
  for (let i = 0; i < values.length; i++) {
    if (values[i] <= 0) continue;
    const view = new WorkRhythmCountView();
    view.key = String(i);
    view.level = i < 4 ? i + 1 : 3;
    view.error = i === 4;
    view.label = (i < labels.length ? labels[i] : '') + ' ' + String(values[i]);
    views.push(view);
  }
  return views;
}
