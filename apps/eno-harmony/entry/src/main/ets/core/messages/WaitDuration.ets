export function waitDuration(input: Record<string, Object> | null): string {
  const raw = input?.['durationMs'] ?? input?.['duration_ms'];
  if (typeof raw !== 'number' || !Number.isFinite(raw) || raw < 0) return '';
  if (raw > 0 && raw < 1000) return String(Math.round(raw)) + 'ms';
  const seconds = Math.round(raw / 1000);
  if (seconds < 60) return String(seconds) + 's';
  const minutes = Math.floor(seconds / 60);
  if (minutes < 60) return String(minutes) + 'm' + (seconds % 60 ? ' ' + String(seconds % 60) + 's' : '');
  return String(Math.floor(minutes / 60)) + 'h' + (minutes % 60 ? ' ' + String(minutes % 60) + 'm' : '');
}
