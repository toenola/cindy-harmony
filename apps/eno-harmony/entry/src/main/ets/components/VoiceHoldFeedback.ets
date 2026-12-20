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
    const armed = this.downY - displayY >= VOICE_HOLD_CANCEL_DISTANCE;
    if (armed !== this.cancelArmed) pulse();
    this.cancelArmed = armed;
    return armed;
  }

  release(displayY: number, held: boolean, pulse: () => void): VoiceHoldRelease {
    if (this.update(displayY, pulse)) return 'cancel';
    return held ? 'insert' : 'continue';
  }
}

export function applyVoiceRecordingAction(action: VoiceRecordingAction, listening: boolean,
  stop: (send: boolean) => void, cancel: () => void): void {
  if (action === 'cancel') cancel();
  else if (listening) stop(action === 'send');
}
