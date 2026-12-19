import { VoiceFailure, VoicePhase } from './VoiceContract';
import type { VoiceContext, VoicePermission, VoiceService, VoiceSnapshot, VoiceStartOptions } from './VoiceContract';

interface VoiceAttachment { localId: string }

export class VoiceDraftRange {
  static attachmentIds(images: VoiceAttachment[], files: VoiceAttachment[]): string {
    return JSON.stringify([images.map((image: VoiceAttachment) => image.localId),
      files.map((file: VoiceAttachment) => file.localId)]);
  }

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

  static appendTo(current: string): VoiceDraftRange {
    const base = current.trim() ? current + (/\s$/.test(current) ? '' : '\n') : '';
    return new VoiceDraftRange(base, base.length, base.length);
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

export interface VoiceRecoveryUi {
  changed(retry: boolean, undo: boolean): void;
  draft(): string;
  restore(text: string): void;
  replaceHistory(from: string, to: string): void;
}

export class VoiceRecoveryCallbacks implements VoiceRecoveryUi {
  changed: (retry: boolean, undo: boolean) => void = (_retry: boolean, _undo: boolean): void => {};
  draft: () => string = (): string => '';
  restore: (text: string) => void = (_text: string): void => {};
  replaceHistory: (from: string, to: string) => void = (_from: string, _to: string): void => {};
}

/** One page owns its failure audio; no shared storage or serialization. */
class RecoveryAudio {
  frames: ArrayBuffer[] = [];
  bytes: number = 0;
  sound: boolean = false;
  expires: number = 0;

  append(pcm: ArrayBuffer): void {
    if (!pcm.byteLength) return;
    const cap = 9600000;
    const copy = pcm.slice(Math.max(0, pcm.byteLength - cap));
    this.frames.push(copy);
    this.bytes += copy.byteLength;
    while (this.bytes > cap) this.bytes -= this.frames.shift()!.byteLength;
    if (copy.byteLength % 2 !== 0) this.sound = true;
    if (this.sound) return;
    const samples = new Int16Array(copy);
    let energy = 0;
    for (let i = 0; i < samples.length; i++) {
      if (Math.abs(samples[i]) >= 128) { this.sound = true; return; }
      energy += samples[i] * samples[i];
    }
    this.sound = samples.length > 0 && energy >= samples.length * 1024;
  }
}

/** Owns one target's subscription. VoiceService owns the process-wide microphone reservation. */
export class VoicePageRun {
  private runId: number = 0;
  private generation: number = 0;
  private sendOnDone: boolean = false;
  private unsubscribe?: () => void;
  private service?: VoiceService;

  private ui?: VoiceRecoveryUi;
  private retry?: () => boolean;
  private undo?: () => boolean;
  private undoDraft: string = '';
  private recoveryTimer: number = -1;

  private notify(): void { this.ui?.changed(!!this.retry, !!this.undo); }

  clearRecovery(): void {
    clearTimeout(this.recoveryTimer);
    this.retry = undefined;
    this.undo = undefined;
    this.undoDraft = '';
    this.notify();
  }

  retryFailed(): boolean { return this.retry?.() ?? false; }
  undoRefinement(): boolean { return this.undo?.() ?? false; }
  inspectDraft(currentDraft: string): void {
    if (this.undo && currentDraft !== this.undoDraft) this.clearRecovery();
  }

  offerUndo(draft: string, start: number, raw: string, refined: string, current: () => boolean): void {
    const ui = this.ui;
    if (!ui || !current() || !raw.trim() || !refined.trim() || raw.trim() === refined.trim() ||
      ui.draft() !== draft || !Number.isInteger(start) || start < 0 || start + refined.length > draft.length || draft.slice(start, start + refined.length) !== refined) return;
    this.clearRecovery();
    this.undoDraft = draft;
    const expires = Date.now() + 6000;
    this.undo = (): boolean => {
      this.clearRecovery();
      if (!current() || ui.draft() !== draft || Date.now() >= expires) return false;
      ui.restore(draft.slice(0, start) + raw.trim() + draft.slice(start + refined.length));
      ui.replaceHistory(refined, raw.trim());
      return true;
    };
    this.recoveryTimer = setTimeout(() => this.clearRecovery(), 6000);
    this.notify();
  }

  active(): boolean { return this.runId > 0; }

  start(service: VoiceService, language: string, context: VoiceContext, permission: VoicePermission,
    current: () => boolean, observe: (state: VoiceSnapshot, send: boolean) => void, insert: (text: string) => void,
    loadContext?: (current: () => boolean) => Promise<VoiceContext>, recovery?: VoiceRecoveryUi): boolean {
    if (this.active() || !current()) return false;
    return this.begin(service, language, context, permission, current, observe, insert, loadContext,
      recovery ? new RecoveryAudio() : undefined, false, recovery);
  }

  private begin(service: VoiceService, language: string, context: VoiceContext, permission: VoicePermission,
    current: () => boolean, observe: (state: VoiceSnapshot, send: boolean) => void, insert: (text: string) => void,
    loadContext: ((current: () => boolean) => Promise<VoiceContext>) | undefined,
    audio: RecoveryAudio | undefined, replay: boolean, recovery?: VoiceRecoveryUi): boolean {
    if (this.active() || !current()) return false;
    const previous = this.generation;
    const generation = ++this.generation;
    let inserted = false;
    const active = (): boolean => generation === this.generation && current();
    const prepare = new VoicePagePermission(async (): Promise<boolean> => {
      if (!active() || (!replay && !await permission.request()) || !active()) return false;
      if (loadContext) {
        try {
          const loaded = await loadContext(active);
          if (active()) {
            loaded.beforeCursor = context.beforeCursor;
            loaded.afterCursor = context.afterCursor;
            options.context = loaded;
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
      replay: replay ? audio?.frames : undefined,
      onFrame: audio && !replay ? (pcm: ArrayBuffer): void => audio.append(pcm) : undefined,
      onInsert: (id: number, text: string): void => {
        if (generation !== this.generation || id !== this.runId || inserted || !current()) return;
        if (!text.trim()) return;
        inserted = true;
        insert(text.trim());
      },
    };
    const id = service.start(options);
    if (id <= 0) { this.generation = previous; return false; }
    if (!replay) {
      this.clearRecovery();
      this.ui = recovery;
    }
    this.runId = id;
    this.service = service;
    const off = service.subscribe((state: VoiceSnapshot): void => {
      if (generation !== this.generation || state.runId !== this.runId) return;
      if (!current()) { this.cancel(); return; }
      const send = state.phase === VoicePhase.Done && inserted && this.sendOnDone;
      if (send) this.sendOnDone = false;
      observe(state, send);
      if (generation !== this.generation || state.runId !== this.runId) return;
      if (state.phase === VoicePhase.Done || state.phase === VoicePhase.Error || state.phase === VoicePhase.Cancelled) {
        this.release();
        if (state.phase === VoicePhase.Error && audio && audio.sound && audio.bytes >= 3840 &&
          !state.transcript.trim() && (state.failure === VoiceFailure.Network ||
          state.failure === VoiceFailure.Recognition || state.failure === VoiceFailure.Empty)) {
          if (!audio.expires) audio.expires = Date.now() + 600000;
          if (audio.expires <= Date.now()) return;
          this.retry = (): boolean => {
            if (!active() || audio.expires <= Date.now()) { this.clearRecovery(); return false; }
            const retry = this.retry;
            this.clearRecovery();
            const started = this.begin(service, language, context, permission, current, observe, insert,
              loadContext, audio, true);
            if (!started && active() && Date.now() < audio.expires) {
              this.retry = retry;
              this.recoveryTimer = setTimeout(() => this.clearRecovery(), audio.expires - Date.now());
              this.notify();
            }
            return started;
          };
          this.recoveryTimer = setTimeout(() => this.clearRecovery(), audio.expires - Date.now());
          this.notify();
        }
      }
    });
    if (this.runId === id && this.generation === generation) this.unsubscribe = off;
    else off();
    return true;
  }

  stop(send: boolean = false): void {
    if (!this.active()) return;
    this.sendOnDone = send;
    this.service?.stop(this.runId);
  }

  cancel(): void {
    this.clearRecovery();
    this.ui = undefined;
    const id = this.runId;
    const service = this.service;
    ++this.generation;
    this.runId = 0;
    if (id > 0) service?.cancel(id);
    this.release();
  }

  private release(): void {
    this.sendOnDone = false;
    this.runId = 0;
    this.service = undefined;
    this.unsubscribe?.();
    this.unsubscribe = undefined;
  }
}
