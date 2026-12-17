export class VoiceLearningInsertion {
  draft: string = '';
  refinedText: string = '';
  rawTranscriptText: string = '';
  start: number = 0;
  end: number = 0;
  uiLanguage: string = '';
  sourceLanguage: string = '';
}

export class VoiceLearningContext {
  uiLanguage?: string;
  sourceLanguage?: string;
  selectionBefore?: string;
  selectionAfter?: string;
}

export class VoiceLearningEvidence {
  source: string = 'mobile';
  rawTranscriptText: string = '';
  beforeText: string = '';
  afterText: string = '';
  context: VoiceLearningContext = new VoiceLearningContext();
}

function normalized(text: string): string { return text.replace(/\s+/g, ' ').trim(); }

export function voiceLearningEvidence(input: VoiceLearningInsertion, next: string): VoiceLearningEvidence | null {
  const baseline = normalized(input.refinedText);
  if (!baseline || !normalized(input.rawTranscriptText) || input.start < 0 || input.end < input.start ||
    input.end > input.draft.length || input.draft.slice(input.start, input.end) !== baseline) return null;
  const prefix = input.draft.slice(0, input.start);
  const suffix = input.draft.slice(input.end);
  const end = next.length - suffix.length;
  if (!next.startsWith(prefix) || !next.endsWith(suffix) || end < prefix.length) return null;
  const changed = normalized(next.slice(prefix.length, end));
  if (!changed || changed === baseline) return null;
  const result = new VoiceLearningEvidence();
  result.rawTranscriptText = normalized(input.rawTranscriptText);
  result.beforeText = baseline;
  result.afterText = changed;
  result.context.uiLanguage = input.uiLanguage.trim() || undefined;
  result.context.sourceLanguage = input.sourceLanguage.trim() || undefined;
  result.context.selectionBefore = prefix.trim().slice(-600) || undefined;
  result.context.selectionAfter = suffix.trim().slice(0, 600) || undefined;
  return result;
}

export class VoiceDictionaryLearningTracker {
  private watched: VoiceLearningInsertion | null = null;
  private pending: VoiceLearningEvidence | null = null;
  private timer: number = -1;
  private readonly submit: (request: VoiceLearningEvidence) => Promise<void>;

  constructor(submit: (request: VoiceLearningEvidence) => Promise<void>) { this.submit = submit; }

  capture(input: VoiceLearningInsertion): void {
    this.dispose();
    this.watched = input;
  }

  inspectDraft(next: string): void {
    const watch = this.watched;
    if (!watch) return;
    if (this.timer >= 0) clearTimeout(this.timer);
    this.timer = -1;
    const prefix = watch.draft.slice(0, watch.start);
    const suffix = watch.draft.slice(watch.end);
    if (!next.startsWith(prefix) || !next.endsWith(suffix) ||
      !normalized(next.slice(prefix.length, next.length - suffix.length))) {
      this.dispose();
      return;
    }
    this.pending = voiceLearningEvidence(watch, next);
    if (this.pending) this.timer = setTimeout((): void => this.flush(), 15000);
  }

  flush(): void {
    const pending = this.pending;
    if (!pending) return;
    this.dispose();
    void this.submit(pending).catch((): void => {});
  }

  dispose(): void {
    if (this.timer >= 0) clearTimeout(this.timer);
    this.timer = -1;
    this.pending = null;
    this.watched = null;
  }
}
