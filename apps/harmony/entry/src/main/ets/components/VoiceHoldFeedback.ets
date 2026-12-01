const CANCEL_UP_VP = 44;
const CANCEL_SIDE_VP = 68;
const CANCEL_RETURN_VP = 8;

function finiteDistance(value: number): number {
  return Number.isFinite(value) ? value : 0;
}

export interface VoiceHoldDrag {
  cancelArmed: boolean;
  offsetY: number;
  meterOpacity: number;
  targetScale: number;
  armedScale: number;
  animateTarget: boolean;
}

/** One gesture, with separate entry and return thresholds for both cancellation directions. */
export class VoiceHoldFeedback {
  private cancelArmed: boolean = false;

  reset(): void {
    this.cancelArmed = false;
  }

  /** Resolve release against the current hysteresis band without producing feedback. */
  shouldCancel(upward: number, sideways: number): boolean {
    const returnInset = this.cancelArmed ? CANCEL_RETURN_VP : 0;
    return finiteDistance(upward) >= CANCEL_UP_VP - returnInset
      || Math.abs(finiteDistance(sideways)) >= CANCEL_SIDE_VP - returnInset;
  }

  update(upward: number, sideways: number, reduceMotion: boolean, onArm: () => void): VoiceHoldDrag {
    const cancelArmed = this.shouldCancel(upward, sideways);
    const entered = cancelArmed && !this.cancelArmed;
    this.cancelArmed = cancelArmed;
    if (entered) onArm();

    const progress = reduceMotion ? 0 : Math.min(1, Math.max(0,
      finiteDistance(upward) / CANCEL_UP_VP, Math.abs(finiteDistance(sideways)) / CANCEL_SIDE_VP));
    const feedback: VoiceHoldDrag = {
      cancelArmed: cancelArmed,
      offsetY: -14 * progress,
      meterOpacity: 1 - 0.18 * progress,
      targetScale: 1 + 0.14 * progress,
      armedScale: cancelArmed && !reduceMotion ? 1.12 : 1,
      animateTarget: !reduceMotion,
    };
    return feedback;
  }
}
