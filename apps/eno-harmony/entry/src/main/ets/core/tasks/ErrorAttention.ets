const TTL = 4 * 60 * 60 * 1000;

export class ErrorAttention {
  occurredAt: number = 0;
  startedAt: number = 0;
  legacyReceipt: number = 0;
  expiresAt: number = 0;
}

export function errorDeadline(occurred: number, started: number, previous?: ErrorAttention,
  now: number = Date.now()): ErrorAttention {
  const result = new ErrorAttention();
  result.occurredAt = Number.isFinite(occurred) && occurred > 0 ? occurred : 0;
  result.startedAt = Number.isFinite(started) && started > 0 ? started : 0;
  if (previous && (result.occurredAt ? result.occurredAt === previous.occurredAt
    : result.startedAt <= (previous.startedAt || previous.expiresAt - TTL))) {
    result.occurredAt = previous.occurredAt;
    result.startedAt = previous.startedAt || result.startedAt;
    result.expiresAt = previous.expiresAt;
  } else {
    result.expiresAt = Math.min(result.occurredAt || now, now) + TTL;
  }
  if (!result.occurredAt) result.legacyReceipt = now;
  return result;
}

export function reconcileErrorDeadline(previous: ErrorAttention, started: number, ended: number): ErrorAttention {
  if (!previous.legacyReceipt || started <= 0 || ended < started || ended > previous.legacyReceipt
    || started <= (previous.startedAt || previous.expiresAt - TTL)) return previous;
  return errorDeadline(0, started, previous, previous.legacyReceipt);
}
