export const SPLIT_HANDLE_PREVIEW_VP = 16;
export const SPLIT_HANDLE_THRESHOLD_VP = 44;
export const SPLIT_HANDLE_KEY_STEP_VP = 16;

export type SplitHandleStep = 'narrow' | 'widen' | 'minimum' | 'maximum';

/** Discrete steps resize but never trigger a full-pane mode. That is a separate explicit action. */
export function splitHandleStep(widthVp: number, minVp: number, maxVp: number, action: SplitHandleStep): number {
  if (!Number.isFinite(widthVp) || !Number.isFinite(minVp) || !Number.isFinite(maxVp) || minVp > maxVp) {
    return widthVp;
  }
  const width = Math.min(maxVp, Math.max(minVp, widthVp));
  if (action === 'minimum') return minVp;
  if (action === 'maximum') return maxVp;
  const delta = action === 'narrow' ? -SPLIT_HANDLE_KEY_STEP_VP : SPLIT_HANDLE_KEY_STEP_VP;
  return Math.min(maxVp, Math.max(minVp, width + delta));
}

export function splitHandlePreviewProgress(overrunVp: number): number {
  if (!Number.isFinite(overrunVp)) return 0;
  return Math.min(1, Math.max(0,
    (Math.abs(overrunVp) - SPLIT_HANDLE_PREVIEW_VP) / (SPLIT_HANDLE_THRESHOLD_VP - SPLIT_HANDLE_PREVIEW_VP)));
}

export class SplitHandleShape {
  bend: number = 0;
  halfSpan: number = 14.5;
  stroke: number = 3;
}

export function splitHandleShape(progress: number): SplitHandleShape {
  const shape = new SplitHandleShape();
  const amount = Math.min(1, Math.abs(progress));
  const morph = Math.max(0, (amount - 0.55) / 0.45);
  const eased = morph * morph * (3 - 2 * morph);
  shape.bend = 16 * Math.sign(progress) * amount * (1 - eased);
  shape.halfSpan = Math.max(0.01, 14.5 * (1 - eased));
  shape.stroke = 3 + 11 * eased;
  return shape;
}

/** A 4vp re-arm band avoids repeated haptics from boundary jitter. */
export class SplitHandleHapticGate {
  private direction: number = 0;

  update(overrun: number): boolean {
    const direction = Math.sign(overrun);
    const distance = Math.abs(overrun);
    if (distance <= SPLIT_HANDLE_THRESHOLD_VP - 4 || this.direction !== direction) this.direction = 0;
    if (distance < SPLIT_HANDLE_THRESHOLD_VP || this.direction !== 0 || !Number.isFinite(distance)) return false;
    this.direction = direction;
    return true;
  }
}
