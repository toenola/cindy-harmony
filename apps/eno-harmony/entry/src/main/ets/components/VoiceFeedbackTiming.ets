import { VoicePhase } from '../core/voice/VoiceContract';

export interface VoiceFeedbackPort {
  captureStarted(): void;
  captureStopped(): void;
  targetEntered?(): void;
}

/** Feedback follows actual capture, not taps or late network results. */
export class VoiceFeedbackTiming {
  private previous: VoicePhase = VoicePhase.Idle;
  private startPlayed: boolean = false;

  update(next: VoicePhase, elapsedMs: number, cueAllowed: boolean, port: VoiceFeedbackPort): void {
    const previous = this.previous;
    this.previous = next;
    if (next !== VoicePhase.Listening) this.startPlayed = false;
    if (next === VoicePhase.Listening && elapsedMs > 0 && !this.startPlayed) {
      this.startPlayed = true;
      port.captureStarted();
    }
    if (cueAllowed && previous === VoicePhase.Stopping && next === VoicePhase.Transcribing) port.captureStopped();
  }
}
