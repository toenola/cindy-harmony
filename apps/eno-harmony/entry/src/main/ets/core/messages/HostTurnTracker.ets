import { readObj } from '../tasks/TaskModels';

class HostTurn {
  runtime: string = '';
  seq: number = 0;
  ended: boolean = false;
}

export type HostTurnObservation = 'unstamped' | 'unordered' | 'first' | 'current' | 'next' | 'replaced' | 'stale';

export class HostTurnTracker {
  private active: Map<string, HostTurn> = new Map();
  private retired: Map<string, string[]> = new Map();

  observe(sessionId: string, type: string, event: Record<string, Object>, starts: boolean,
    ends: boolean): HostTurnObservation {
    if (type !== 'status' && type !== 'done' && type !== 'error') return 'unstamped';
    const mark = readObj(event, 'hostTurn');
    const runtime = mark['runtime'];
    const seq = mark['seq'];
    if (typeof runtime !== 'string' || !/^[A-Za-z0-9_-]{1,64}$/.test(runtime)
      || typeof seq !== 'number' || !Number.isSafeInteger(seq) || seq <= 0) return 'unstamped';
    const current = this.active.get(sessionId);
    if (current !== undefined) {
      if (current.runtime === runtime) {
        if (seq < current.seq) return 'stale';
        if (seq === current.seq) {
          if (ends || starts) current.ended = ends;
          return 'current';
        }
      } else {
        const retired = this.retired.get(sessionId) ?? [];
        if (retired.includes(runtime)) return 'stale';
        if (!starts) return 'unordered';
        retired.push(current.runtime);
        if (retired.length > 64) retired.shift();
        this.retired.set(sessionId, retired);
      }
    }
    const turn = new HostTurn();
    turn.runtime = runtime;
    turn.seq = seq;
    turn.ended = ends;
    this.active.set(sessionId, turn);
    return current === undefined ? 'first' : current.ended ? 'next' : 'replaced';
  }

  forget(sessionId: string): void {
    this.active.delete(sessionId);
    this.retired.delete(sessionId);
  }

  clear(): void {
    this.active.clear();
    this.retired.clear();
  }
}
