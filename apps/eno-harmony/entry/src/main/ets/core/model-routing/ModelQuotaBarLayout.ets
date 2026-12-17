import { ModelQuotaPresentation } from '../messages/ModelQuotaPool';

export const MODEL_QUOTA_WARN_REMAINING = 30;
export const MODEL_QUOTA_CRIT_REMAINING = 10;

export class ModelQuotaBarLayout {
  visible: boolean = false;
  level: string = 'normal';
  nowWidth: number = 0;
  cycleWidth: number = 0;
  showCycle: boolean = false;
  recoveryWidth: number = 0;
  showRecovery: boolean = false;
  remainingPct: number = 0;
}

function clampPct(value: number | null): number {
  if (value === null || !Number.isFinite(value)) return 0;
  return Math.max(0, Math.min(100, value));
}

export function modelQuotaLevel(remaining: number): string {
  if (remaining <= MODEL_QUOTA_CRIT_REMAINING) return 'crit';
  if (remaining <= MODEL_QUOTA_WARN_REMAINING) return 'warn';
  return 'normal';
}

export function modelQuotaBarLayout(quota: ModelQuotaPresentation, width: number): ModelQuotaBarLayout {
  const layout = new ModelQuotaBarLayout();
  if (quota.state === 'loading') {
    layout.visible = true;
    return layout;
  }
  if (quota.state !== 'ready' || quota.usableNowPct === null) return layout;
  layout.visible = true;
  const now = clampPct(quota.usableNowPct);
  layout.remainingPct = Math.round(now);
  layout.level = modelQuotaLevel(now);
  layout.nowWidth = width * now / 100;
  if (quota.cycleRemainingPct !== null) {
    const cycle = clampPct(quota.cycleRemainingPct);
    layout.showCycle = cycle > now + 1;
    layout.cycleWidth = width * cycle / 100;
  }
  if (quota.shortThrottled && quota.recoveryTargetPct !== null) {
    const target = clampPct(quota.recoveryTargetPct);
    layout.showRecovery = target > 0;
    layout.recoveryWidth = width * target / 100;
    layout.showCycle = false;
  }
  return layout;
}
