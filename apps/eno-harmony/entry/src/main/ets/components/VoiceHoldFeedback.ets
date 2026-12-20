import { VoicePhase } from '../core/voice/VoiceContract';

export const VOICE_HOLD_CANCEL_DISTANCE = 44;
export const VOICE_MIC_HOLD_MS = 320;

export type VoiceHoldRelease = 'insert' | 'cancel' | 'continue';
export type VoiceRecordingAction = 'finish' | 'send' | 'cancel';

export class VoiceHoldFeedback {
  private downY: number = 0;
  private cancelArmed: boolean = false;

  begin(displayY: number): void {
    this.downY = displayY;
    this.cancelArmed = false;
  }

  update(displayY: number, pulse: () => void): boolean {
    const armed = this.cancelsAt(displayY);
    if (armed !== this.cancelArmed) pulse();
    this.cancelArmed = armed;
    return armed;
  }

  private cancelsAt(displayY: number): boolean {
    return this.downY - displayY >= VOICE_HOLD_CANCEL_DISTANCE;
  }

  release(displayY: number, held: boolean): VoiceHoldRelease {
    if (this.cancelsAt(displayY)) return 'cancel';
    return held ? 'insert' : 'continue';
  }
}

export class VoicePressClick {
  private handled: boolean = false;

  begin(): void { this.handled = false; }

  handlePress(): void { this.handled = true; }

  consume(pointerClick: boolean): boolean {
    if (!pointerClick || !this.handled) return false;
    this.handled = false;
    return true;
  }
}

export type VoiceComposerPresentation = 'editor' | 'refiningHint' | 'recordingToolbar' | 'recordingCapsule';

export function voiceComposerPresentation(available: boolean, phase: VoicePhase, fullScreen: boolean): VoiceComposerPresentation {
  if (!available) return 'editor';
  if (phase === VoicePhase.Refining) return 'refiningHint';
  if (phase === VoicePhase.Preparing || phase === VoicePhase.Listening || phase === VoicePhase.Stopping ||
    phase === VoicePhase.Transcribing) return fullScreen ? 'recordingToolbar' : 'recordingCapsule';
  return 'editor';
}

export function voicePointerExpired(phase: VoicePhase, elapsedMs: number): boolean {
  return elapsedMs >= VOICE_MIC_HOLD_MS && (phase === VoicePhase.Idle || phase === VoicePhase.Done ||
    phase === VoicePhase.Error || phase === VoicePhase.Cancelled);
}

export function applyVoiceRecordingAction(action: VoiceRecordingAction, listening: boolean,
  stop: (send: boolean) => void, cancel: () => void): void {
  if (action === 'cancel') cancel();
  else if (listening) stop(action === 'send');
}
