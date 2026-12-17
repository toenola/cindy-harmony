import { extractRecentRefinedContext, splitLongDeltaForRefinement, joinRefinedSegments, stripLeadingJoinPunctuation, sliceUnrefinedDelta } from './portable/pauseRefinement';
import { getVoiceRefiner, HarmonyVoiceRefiner, VoiceRefinementResult } from './VoiceRefinement';
import { VoiceRefineRequest } from './VoiceContract';

function sentenceCount(text: string): number {
  return text.split(/[。！？!?]+|\.(?=\s|$)/u)
    .filter((part: string): boolean => /[\p{L}\p{N}]/u.test(part)).length;
}

function normalize(text: string): string { return text.replace(/\s+/g, ' ').trim(); }

export function voicePauseHasAdditionalSentence(previous: string, next: string): boolean {
  return sentenceCount(next) > sentenceCount(previous) &&
    next.replace(/[^\p{L}\p{N}]/gu, '').length > previous.replace(/[^\p{L}\p{N}]/gu, '').length;
}

/** One helper per run. The owner feeds actual PCM activity and raw ASR revisions. */
export class VoicePauseRefinement {
  private lastSoundAt: number = 0;
  private lastTextAt: number = 0;
  private latest: string = '';
  private frozenRaw: string = '';
  private frozenText: string = '';
  private submitted: string = '';
  private sessionId: string = '';
  private pending: Promise<VoiceRefinementResult> | undefined = undefined;
  private settled: boolean = true;
  private disposed: boolean = false;
  private readonly refiner: HarmonyVoiceRefiner;

  constructor(refiner: HarmonyVoiceRefiner = getVoiceRefiner()) { this.refiner = refiner; }

  noteTranscript(text: string, now: number): void {
    const next = normalize(text);
    if (next === this.latest) return;
    this.latest = next;
    this.lastTextAt = now;
  }

  noteSound(now: number): void { this.lastSoundAt = now; }

  tick(now: number, input: VoiceRefineRequest, onPreview: (text: string) => void): void {
    if (this.disposed || !input.isCurrent() || !input.sessionId) return;
    if (this.sessionId !== input.sessionId) {
      this.sessionId = input.sessionId;
      this.submitted = '';
      this.frozenRaw = '';
      this.frozenText = '';
      this.pending = undefined;
      this.settled = true;
    }
    if (!this.settled || now - this.lastSoundAt < 2000 || now - this.lastTextAt < 2000) return;
    const full = this.latest;
    const comparison = full.startsWith(this.submitted) ? this.submitted :
      (full.startsWith(this.frozenRaw) ? this.frozenRaw : '');
    if (!voicePauseHasAdditionalSentence(comparison, full)) return;
    const delta = sliceUnrefinedDelta(this.frozenRaw, full);
    const prefix = delta === null ? '' : this.frozenText;
    const tail = stripLeadingJoinPunctuation(delta ?? full, prefix);
    const text = splitLongDeltaForRefinement(tail)[0] ?? '';
    const index = full.indexOf(text, prefix ? this.frozenRaw.length : 0);
    if (!text || index < 0) return;
    const target = full.slice(0, index + text.length);
    if (target === this.submitted) return;
    const request: VoiceRefineRequest = {
      runId: input.runId, sessionId: input.sessionId, baseUrl: input.baseUrl,
      language: input.language, context: input.context, requestLimit: input.requestLimit,
      precedingRefinedText: extractRecentRefinedContext(prefix), transcript: text, accessToken: input.accessToken, isCurrent: input.isCurrent
    };
    this.submitted = target;
    this.settled = false;
    const pending = this.refiner.refineResult(request, false);
    this.pending = pending;
    void pending.then((result: VoiceRefinementResult): void => {
      if (this.pending !== pending) return;
      this.settled = true;
      const suffix = sliceUnrefinedDelta(target, this.latest);
      if (!this.disposed && input.isCurrent() && result.refined && suffix !== null) {
        this.frozenRaw = target;
        this.frozenText = joinRefinedSegments(prefix, result.text, text);
        onPreview(this.composePreview(this.latest, input.sessionId));
      }
    });
  }

  composePreview(raw: string, sessionId: string): string {
    if (this.disposed || !this.frozenText || sessionId !== this.sessionId) return raw;
    const delta = sliceUnrefinedDelta(this.frozenRaw, raw);
    if (delta === null) return raw;
    const tail = stripLeadingJoinPunctuation(delta, this.frozenText);
    return joinRefinedSegments(this.frozenText, tail, tail);
  }

  async finalize(input: VoiceRefineRequest): Promise<VoiceRefinementResult> {
    const fallback: VoiceRefinementResult = { text: input.transcript, refined: false, fallback: true };
    let previous = '';
    let remaining = normalize(input.transcript);
    if (this.pending && this.sessionId === input.sessionId) {
      await this.pending;
      const delta = sliceUnrefinedDelta(this.frozenRaw, remaining);
      if (delta !== null && this.frozenText) {
        previous = this.frozenText;
        remaining = stripLeadingJoinPunctuation(delta, previous);
      }
    }
    const chunks = splitLongDeltaForRefinement(remaining);
    const allowed = Math.min(chunks.length, this.refiner.remaining(input));
    let changed = previous.length > 0;
    for (let i = 0; i < chunks.length; i++) {
      if (this.disposed || !input.isCurrent()) return fallback;
      if (i >= allowed) {
        previous = joinRefinedSegments(previous, chunks[i], chunks[i]);
        continue;
      }
      const request: VoiceRefineRequest = {
        runId: input.runId, sessionId: input.sessionId, baseUrl: input.baseUrl,
        language: input.language, context: input.context, requestLimit: input.requestLimit,
        precedingRefinedText: extractRecentRefinedContext(previous), transcript: chunks[i], accessToken: input.accessToken, isCurrent: input.isCurrent
      };
      const result = await this.refiner.refineResult(request, i === allowed - 1);
      changed = changed || result.refined;
      previous = joinRefinedSegments(previous, result.refined ? result.text : chunks[i], chunks[i]);
    }
    if (!changed || this.disposed || !input.isCurrent()) return fallback;
    return { text: previous, refined: previous !== input.transcript, fallback: previous === input.transcript };
  }

  dispose(): void { this.disposed = true; this.pending = undefined; }
}
