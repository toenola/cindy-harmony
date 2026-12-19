import { readStr } from '../tasks/TaskModels';

/** 会话底部活动条的纯展示逻辑；与工作组自身的 duration/startedAt 相互独立。 */

export function sessionActivityElapsedMs(nowMs: number, startedAtMs: number): number {
  if (!Number.isFinite(nowMs) || !Number.isFinite(startedAtMs) || startedAtMs <= 0) return 0;
  return Math.max(0, nowMs - startedAtMs);
}

/** iOS 活动条从 0s 起跳并向下取整；工作组历史时长继续使用原有四舍五入口径。 */
export function formatSessionActivityElapsed(elapsedMs: number): string {
  const time = sessionActivityDuration(elapsedMs);
  if (time.days > 0) return `${time.days}d ${time.hours}h ${time.minutes}m`;
  if (time.hours > 0) return `${time.hours}h ${time.minutes}m`;
  return time.minutes > 0 ? `${time.minutes}m ${time.seconds}s` : `${time.seconds}s`;
}

export function sessionActivityMetrics(elapsed: string, output: string, rate: string, showOutput: boolean): string {
  if (!showOutput || !output) return elapsed;
  return rate ? [elapsed, output, rate].join(' · ') : [elapsed, output].join(' · ');
}

export class SessionActivityRetry {
  phase: string = '';
  progress: string = '';
}

/** Same retry reason and attempt markers consumed by Mobile's maker-event projection. */
export function sessionActivityRetry(message: string, reason: string): SessionActivityRetry {
  const retry = new SessionActivityRetry();
  const rateLimited = reason === 'terminal-rate-limit-retry';
  let match = rateLimited
    ? /\(rate-limit-retry\s+(\d+)\s*\/\s*(\d+)\)\s*$/i.exec(message)
    : /\bReconnecting(?:\.{3}|…)\s*(\d+)\s*\/\s*(\d+)\b/i.exec(message);
  let phase = rateLimited ? 'rate_limit' : 'reconnect';
  if (!rateLimited && match === null) {
    match = /\(auto-retry\s+(\d+)\s*\/\s*(\d+)\)\s*$/i.exec(message);
    phase = 'overload';
  }
  if (match === null) return retry;
  const attempt = Number(match[1]);
  const total = Number(match[2]);
  if (!Number.isSafeInteger(attempt) || !Number.isSafeInteger(total) || attempt < 1 || total < attempt) return retry;
  retry.phase = phase;
  retry.progress = `${attempt}/${total}`;
  return retry;
}

/** Host-declared retry with structured counters and the legacy labels as fallback. */
export function modelRequestRetry(data: Record<string, Object>): SessionActivityRetry | null {
  if (data['willRetry'] !== true || data['isTerminal'] === true) return null;
  const message = readStr(data, 'message');
  const reason = readStr(data, 'reason');
  const status = Number(data['errorStatus'] ?? data['status']);
  const diagnostic = message + ' ' + readStr(data, 'sdkError');
  if (status === 401 || status === 402 || reason === 'acp-auth-required'
    || data['codexErrorInfo'] === 'usageLimitExceeded'
    || /\b401\b|\bunauthori[sz]ed\b|missing bearer|authentication_(?:error|failed)|invalid[\s_-]*api[\s_-]*key|api key not valid|payment required|account usage limit reached/i.test(diagnostic)) return null;
  const retry = sessionActivityRetry(message, reason);
  if (retry.phase.length === 0) {
    if (reason === 'terminal-rate-limit-retry' || status === 429) retry.phase = 'rate_limit';
    else if (reason === 'upstream-overload' || reason === 'UPSTREAM_OVERLOADED' || reason === 'acp-overloaded'
      || /\bat capacity\b|\bcurrently overloaded\b|\boverloaded_error\b|\b529\b/i.test(message)) retry.phase = 'overload';
    else retry.phase = 'retry';
  }
  const attempt = data['retryAttempt'];
  const total = data['maxRetries'];
  if (retry.progress.length === 0 && typeof attempt === 'number' && typeof total === 'number'
    && Number.isSafeInteger(attempt) && Number.isSafeInteger(total) && attempt >= 1 && total >= attempt) {
    retry.progress = attempt + '/' + total;
  }
  return retry;
}

export class SessionActivityDuration {
  days: number = 0;
  hours: number = 0;
  minutes: number = 0;
  seconds: number = 0;
}

export function sessionActivityDuration(elapsedMs: number): SessionActivityDuration {
  const total = Math.floor(Number.isFinite(elapsedMs) ? Math.max(0, elapsedMs) / 1000 : 0);
  const duration = new SessionActivityDuration();
  duration.days = Math.floor(total / 86400);
  duration.hours = Math.floor(total % 86400 / 3600);
  duration.minutes = Math.floor(total % 3600 / 60);
  duration.seconds = total % 60;
  return duration;
}
