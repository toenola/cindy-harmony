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
  halfSpan: number = 30.5;
  angle: number = 180;
  length: number = 64;
}

export function splitHandleShape(progress: number): SplitHandleShape {
  const shape = new SplitHandleShape();
  const amount = Number.isFinite(progress) ? Math.min(1, Math.abs(progress)) : 0;
  shape.angle = 180 - 85 * amount;
  shape.length = 64 + 28 * amount;
  const arm = (shape.length - 3) / 2;
  const halfAngle = shape.angle * Math.PI / 360;
  shape.halfSpan = arm * Math.sin(halfAngle);
  shape.bend = amount === 0 ? 0 : Math.sign(progress) * arm * Math.cos(halfAngle);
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
