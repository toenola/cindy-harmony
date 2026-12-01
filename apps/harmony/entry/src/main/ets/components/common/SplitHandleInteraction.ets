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

export function splitHandleAtThreshold(overrunVp: number): boolean {
  return Number.isFinite(overrunVp) && Math.abs(overrunVp) >= SPLIT_HANDLE_THRESHOLD_VP;
}

export function splitHandlePreviewProgress(overrunVp: number, reduced: boolean): number {
  if (!Number.isFinite(overrunVp)) return 0;
  if (reduced) return splitHandleAtThreshold(overrunVp) ? Math.sign(overrunVp) : 0;
  const amount = (Math.abs(overrunVp) - SPLIT_HANDLE_PREVIEW_VP) / (SPLIT_HANDLE_THRESHOLD_VP - SPLIT_HANDLE_PREVIEW_VP);
  return Math.sign(overrunVp) * Math.min(1, Math.max(0, amount));
}

const MAX_BULGE_VP = 20;
export const SPLIT_HANDLE_CANVAS_HEIGHT = 80;

/** SVG coordinates are pixels. The quadratic midpoint travels half the control point's offset. */
export function splitHandlePath(progress: number, axisVp: number, pxPerVp: number): string {
  const centerY = SPLIT_HANDLE_CANVAS_HEIGHT / 2;
  const axis = axisVp * pxPerVp;
  const control = (axisVp + 2 * MAX_BULGE_VP * progress) * pxPerVp;
  return `M ${axis} ${(centerY - 32) * pxPerVp} Q ${control} ${centerY * pxPerVp} ${axis} ${(centerY + 32) * pxPerVp}`;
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
