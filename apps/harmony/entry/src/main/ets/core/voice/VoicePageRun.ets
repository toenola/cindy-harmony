import { VoicePhase } from './VoiceContract';
import type { VoiceContext, VoicePermission, VoiceService, VoiceSnapshot, VoiceStartOptions } from './VoiceContract';

export class VoiceDraftRange {
  beforeCursor: string = '';
  afterCursor: string = '';

  constructor(text: string, start: number, end: number) {
    const left = Math.max(0, Math.min(start, text.length));
    const right = Math.max(left, Math.min(end, text.length));
    this.beforeCursor = text.slice(0, left);
    this.afterCursor = text.slice(right);
  }

  context(): VoiceContext {
    return { dictionary: [], history: [], beforeCursor: this.beforeCursor, afterCursor: this.afterCursor };
  }

  insertionStart(text: string): number {
    return this.beforeCursor.length + (/[a-z0-9]$/i.test(this.beforeCursor) && /^[a-z0-9]/i.test(text) ? 1 : 0);
  }

  insert(text: string): string {
    const left = this.beforeCursor;
    const right = this.afterCursor;
    const before = /[a-z0-9]$/i.test(left) && /^[a-z0-9]/i.test(text) ? ' ' : '';
    const after = /[a-z0-9]$/i.test(text) && /^[a-z0-9]/i.test(right) ? ' ' : '';
    return left + before + text + after + right;
  }
}

class VoicePagePermission implements VoicePermission {
  private readonly prepare: () => Promise<boolean>;

  constructor(prepare: () => Promise<boolean>) {
    this.prepare = prepare;
  }

  request(): Promise<boolean> {
    return this.prepare();
  }
}

/** Owns one target's subscription. VoiceService owns the process-wide microphone reservation. */
export class VoicePageRun {
  private runId: number = 0;
  private generation: number = 0;
  private unsubscribe?: () => void;
  private service?: VoiceService;

  active(): boolean { return this.runId > 0; }

  start(service: VoiceService, language: string, context: VoiceContext, permission: VoicePermission,
    current: () => boolean, observe: (state: VoiceSnapshot) => void, insert: (text: string) => void,
    loadContext?: (current: () => boolean) => Promise<VoiceContext>): boolean {
    if (this.active() || !current()) return false;
    const generation = ++this.generation;
    let inserted = false;
    const active = (): boolean => generation === this.generation && current();
    const prepare = new VoicePagePermission(async (): Promise<boolean> => {
      if (!active() || !await permission.request() || !active()) return false;
      if (loadContext) {
        try {
          const loaded = await loadContext(active);
          if (active()) {
            context.dictionary = loaded.dictionary;
            context.history = loaded.history;
          }
        } catch (_) {
          // Optional context never blocks dictation on a cache read failure.
        }
      }
      return active();
    });
    const options: VoiceStartOptions = {
      language: language, context: context, permission: prepare,
      onInsert: (id: number, text: string): void => {
        if (generation !== this.generation || id !== this.runId || inserted || !current()) return;
        inserted = true;
        if (text.trim()) insert(text.trim());
      },
    };
    const id = service.start(options);
    if (id <= 0) return false;
    this.runId = id;
    this.service = service;
    const off = service.subscribe((state: VoiceSnapshot): void => {
      if (generation !== this.generation || state.runId !== this.runId) return;
      if (!current()) { this.cancel(); return; }
      observe(state);
      if (state.phase === VoicePhase.Done || state.phase === VoicePhase.Error || state.phase === VoicePhase.Cancelled) {
        this.release();
      }
    });
    if (this.runId === id && this.generation === generation) this.unsubscribe = off;
    else off();
    return true;
  }

  stop(): void {
    if (this.runId > 0) this.service?.stop(this.runId);
  }

  cancel(): void {
    const id = this.runId;
    const service = this.service;
    ++this.generation;
    this.runId = 0;
    if (id > 0) service?.cancel(id);
    this.release();
  }

  private release(): void {
    this.runId = 0;
    this.service = undefined;
    this.unsubscribe?.();
    this.unsubscribe = undefined;
  }
}
