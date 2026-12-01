export type VoiceHoldTarget = 'insert' | 'cancel' | 'send';

export interface VoiceTargetBounds {
  left: number;
  top: number;
  width: number;
  height: number;
}

export const VOICE_HOLD_MAX_WIDTH = 292;

/** All values are vp. Return the left edge within the composer's padded content. */
export function voiceHoldRowLeft(windowX: number, contentWindowX: number, contentWidth: number, inset: number): number {
  const available = Math.max(0, contentWidth - 2 * inset);
  const rowWidth = Math.min(VOICE_HOLD_MAX_WIDTH, available);
  const desired = windowX - contentWindowX - rowWidth / 2;
  return Math.max(inset, Math.min(desired, inset + available - rowWidth));
}

function contains(bounds: VoiceTargetBounds | undefined, x: number, y: number, active: boolean): boolean {
  if (!bounds || bounds.width <= 0 || bounds.height <= 0) return false;
  const padding = active ? 16 : 10;
  return x >= bounds.left - padding && x <= bounds.left + bounds.width + padding &&
    y >= bounds.top - padding && y <= bounds.top + bounds.height + padding;
}

export function voiceTargetScale(active: boolean, reduceMotion: boolean): number {
  return active && !reduceMotion ? 1.08 : 1;
}

export class VoiceHoldFeedback {
  private active: VoiceHoldTarget = 'insert';
  cancelBounds?: VoiceTargetBounds;
  sendBounds?: VoiceTargetBounds;

  reset(): void {
    this.active = 'insert';
    this.cancelBounds = undefined;
    this.sendBounds = undefined;
  }

  targetAt(x: number, y: number): VoiceHoldTarget {
    if (contains(this.cancelBounds, x, y, this.active === 'cancel')) return 'cancel';
    if (contains(this.sendBounds, x, y, this.active === 'send')) return 'send';
    return 'insert';
  }

  update(x: number, y: number, onEnter: () => void): VoiceHoldTarget {
    const target = this.targetAt(x, y);
    if (target !== this.active && target !== 'insert') onEnter();
    this.active = target;
    return target;
  }
}
