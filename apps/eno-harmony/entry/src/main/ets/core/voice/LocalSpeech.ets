import { speechRecognizer } from '@kit.CoreSpeechKit';

const LOCAL_SPEECH_MAX_AUDIO_MS = 28800000;

export class LocalSpeech {
  private engine?: speechRecognizer.SpeechRecognitionEngine;
  private pending: ArrayBuffer[] = [];
  private frame: Uint8Array = new Uint8Array(640);
  private used: number = 0;
  private started: boolean = false;
  private stopped: boolean = false;
  private ending: boolean = false;
  private committed: string = '';
  private session: string;
  private preview: (text: string) => void;
  private complete: () => void = () => {};
  private done: Promise<void> = new Promise<void>((resolve) => { this.complete = resolve; });
  text: string = '';
  failed: boolean = false;

  private failure: () => void;

  constructor(id: number, preview: (text: string) => void, failure: () => void) {
    this.failure = failure;
    this.session = 'voice-' + id;
    this.preview = preview;
  }

  get ready(): boolean { return this.started && !this.failed && !this.stopped; }

  async start(): Promise<void> {
    try {
      const extra: Record<string, Object> = { 'recognizerMode': 'long' };
      const engine = await speechRecognizer.createEngine({ language: 'zh-CN', online: 1, extraParams: extra });
      if (this.stopped) { engine.shutdown(); return; }
      this.engine = engine;
      engine.setListener({
        onStart: () => {
          if (this.stopped) return;
          this.started = true;
          for (const chunk of this.pending) this.append(chunk);
          this.pending = [];
          if (this.ending) this.finishAudio();
        },
        onResult: (_id: string, result: speechRecognizer.SpeechRecognitionResult) => {
          if (this.stopped) return;
          this.text = this.committed + result.result;
          if (result.isFinal) this.committed = this.text;
          if (this.text) this.preview(this.text);
          if (result.isLast) this.complete();
        },
        onComplete: () => this.complete(),
        onEvent: () => {},
        onError: () => this.unavailable()
      });
      engine.startListening({ sessionId: this.session,
        audioInfo: { audioType: 'pcm', sampleRate: 16000, soundChannel: 1, sampleBit: 16 },
        extraParams: { 'maxAudioDuration': LOCAL_SPEECH_MAX_AUDIO_MS } as Record<string, Object> });
    } catch (error) {
      this.unavailable();
    }
  }

  append(pcm: ArrayBuffer): void {
    if (this.stopped) return;
    if (!this.started) { this.pending.push(pcm); return; }
    const bytes = new Uint8Array(pcm);
    let offset = 0;
    while (offset < bytes.length && !this.stopped) {
      const count = Math.min(bytes.length - offset, this.frame.length - this.used);
      this.frame.set(bytes.subarray(offset, offset + count), this.used);
      offset += count;
      this.used += count;
      if (this.used === this.frame.length) this.write();
    }
  }

  private write(): void {
    try {
      this.engine?.writeAudio(this.session, this.frame);
      this.frame = new Uint8Array(640);
      this.used = 0;
    } catch (error) {
      this.unavailable();
    }
  }

  private finishAudio(): void {
    if (this.used) this.write();
    try {
      this.engine?.finish(this.session);
    } catch (error) {
      this.unavailable();
    }
  }

  finish(): Promise<void> {
    this.ending = true;
    if (this.started && !this.stopped) this.finishAudio();
    return this.done;
  }

  private unavailable(): void {
    if (this.stopped) return;
    this.failed = true;
    this.failure();
    this.close();
  }

  close(): void {
    if (this.stopped) return;
    this.stopped = true;
    this.pending = [];
    this.complete();
    this.engine?.shutdown();
    this.engine = undefined;
  }
}

export async function speechBudget(work: Promise<void>, ms: number): Promise<boolean> {
  let timer = -1;
  const timeout = new Promise<boolean>((resolve) => { timer = setTimeout(() => resolve(false), ms); });
  try {
    return await Promise.race([work.then(() => true), timeout]);
  } finally {
    clearTimeout(timer);
  }
}
