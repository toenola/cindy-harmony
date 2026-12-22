import { audio } from '@kit.AudioKit';
import { VoiceCapture } from '../voice/VoiceCapture';

export interface VoiceCallAudio {
  start(send: (data: ArrayBuffer) => void): Promise<void>;
  play(id: string, pcm: Uint8Array, rate: number, done: boolean): Promise<void>;
  interrupt(): Record<string, Object> | undefined;
  close(): void;
}

export class DuplexAudio implements VoiceCallAudio {
  private capture = new VoiceCapture();
  private renderer?: audio.AudioRenderer;
  private revision: number = 0;
  private rate: number = 0;
  private queue: Promise<void> = Promise.resolve();
  private onInterrupt: () => void;
  private call: boolean;
  private started: number = 0;
  private item: string = '';

  constructor(call: boolean, onInterrupt: () => void) {
    this.call = call;
    this.onInterrupt = onInterrupt;
  }

  start(send: (data: ArrayBuffer) => void): Promise<void> {
    return this.capture.start(send, this.onInterrupt);
  }

  play(id: string, pcm: Uint8Array, rate: number, done: boolean): Promise<void> {
    const revision = this.revision;
    this.queue = this.queue.then(async (): Promise<void> => {
      if (revision !== this.revision) return;
      if (!this.renderer || this.rate !== rate) {
        const previous = this.renderer;
        this.renderer = undefined;
        await previous?.release();
        const output = await audio.createAudioRenderer({
          streamInfo: { samplingRate: rate as audio.AudioSamplingRate, channels: audio.AudioChannel.CHANNEL_1,
            sampleFormat: audio.AudioSampleFormat.SAMPLE_FORMAT_S16LE, encodingType: audio.AudioEncodingType.ENCODING_TYPE_RAW },
          rendererInfo: { usage: this.call ? audio.StreamUsage.STREAM_USAGE_VOICE_COMMUNICATION :
            audio.StreamUsage.STREAM_USAGE_MUSIC, rendererFlags: 0 }
        });
        if (revision !== this.revision) { await output.release(); return; }
        this.renderer = output;
        this.rate = rate;
        output.on('audioInterrupt', (event: audio.InterruptEvent): void => {
          if (this.renderer === output && (event.hintType === audio.InterruptHint.INTERRUPT_HINT_PAUSE ||
            event.hintType === audio.InterruptHint.INTERRUPT_HINT_STOP)) this.onInterrupt();
        });
        await output.start();
      }
      if (revision !== this.revision) return;
      if (this.item !== id) { this.item = id; this.started = Date.now(); }
      let offset = 0;
      const output = this.renderer;
      while (offset < pcm.byteLength && revision === this.revision) {
        const written = await output.write(pcm.slice(offset).buffer as ArrayBuffer);
        if (written <= 0) throw new Error('PLAYBACK_FAILED');
        offset += written;
      }
      if (done && revision === this.revision) await output.drain();
    });
    return this.queue;
  }

  interrupt(): Record<string, Object> | undefined {
    const position: Record<string, Object> = { 'itemId': this.item, 'playedMs': Date.now() - this.started };
    this.revision++;
    this.queue = Promise.resolve();
    this.item = '';
    const output = this.renderer;
    this.renderer = undefined;
    if (output) void output.release().catch((): void => {});
    return position['itemId'] ? position : undefined;
  }

  close(): void {
    this.interrupt();
    void this.capture.close().catch((): void => {});
  }
}
