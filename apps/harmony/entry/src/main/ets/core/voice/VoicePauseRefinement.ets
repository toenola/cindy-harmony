import { getVoiceRefiner, HarmonyVoiceRefiner, VoiceRefinementResult } from './VoiceRefinement';
import { VoiceRefineRequest } from './VoiceContract';

function sentenceCount(text: string): number {
  return text.split(/[。！？!?]+|\.(?=\s|$)/u)
    .filter((part: string): boolean => /[\p{L}\p{N}]/u.test(part)).length;
}

function normalize(text: string): string { return text.replace(/\r\n?/g, '\n').trim(); }

export function voicePauseHasAdditionalSentence(previous: string, next: string): boolean {
  return sentenceCount(next) > sentenceCount(previous) &&
    next.replace(/[^\p{L}\p{N}]/gu, '').length > previous.replace(/[^\p{L}\p{N}]/gu, '').length;
}

/** One helper per run. The owner feeds actual PCM activity and raw ASR revisions. */
export class VoicePauseRefinement {
  private lastSoundAt: number = 0;
  private lastTextAt: number = 0;
  private latest: string = '';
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
      this.pending = undefined;
      this.settled = true;
    }
    if (!this.settled || now - this.lastSoundAt < 2000 || now - this.lastTextAt < 2000 ||
      !voicePauseHasAdditionalSentence(this.submitted, this.latest)) return;
    const text = this.latest;
    const request: VoiceRefineRequest = {
      runId: input.runId, sessionId: input.sessionId, baseUrl: input.baseUrl,
      language: input.language, context: input.context, requestLimit: input.requestLimit,
      transcript: text, accessToken: input.accessToken, isCurrent: input.isCurrent
    };
    this.submitted = text;
    this.settled = false;
    const pending = this.refiner.refineResult(request, false);
    this.pending = pending;
    void pending.then((result: VoiceRefinementResult): void => {
      if (this.pending !== pending) return;
      this.settled = true;
      if (!this.disposed && input.isCurrent() && result.refined && this.latest.startsWith(text)) {
        onPreview(result.text + this.latest.slice(text.length));
      }
    });
  }

  async finalize(input: VoiceRefineRequest): Promise<VoiceRefinementResult> {
    if (this.sessionId === input.sessionId && this.pending && this.submitted === normalize(input.transcript)) {
      const result = await this.pending;
      if (result.refined && !this.disposed && input.isCurrent()) return result;
    }
    return this.refiner.refineResult(input);
  }

  dispose(): void { this.disposed = true; this.pending = undefined; }
}
