import { DlError } from '../device-link/DlProtocol';

export function taskReadFailure(error: Object): string {
  const text = error instanceof DlError ? error.code : error instanceof Error ? error.message : '';
  if (/CHANNEL_NOT_ALLOWED/.test(text)) return 'confirm';
  if (/REMOTE_DISABLED|ACCESS_REVOKED|PERMISSION_DENIED/.test(text)) return 'rollback';
  return /DEVICE_UNRESPONSIVE|NOT_CONNECTED|LINK_NOT_OPEN|DEVICE_OFFLINE|DEVICE_LINK_TIMEOUT|INVOKE_TIMEOUT|REQUEST_TIMEOUT|NETWORK_UNAVAILABLE|BACKPRESSURE|DEVICE_LINK_BUSY|TASK_READ_SUPERSEDED/.test(text)
    ? 'replay' : 'rollback';
}

export function taskReadActivityMatches(readPhase: string, phase: string, readToken: string, token: string,
  readMarker: string, marker: string): boolean {
  if (phase !== readPhase) return false;
  if (token) return !!readToken && readToken === token;
  return !!readMarker && readMarker === marker;
}

export function taskReadSnapshotDecision(readPhase: string, phase: string, readToken: string, token: string,
  readMarker: string, marker: string, recovering: boolean, confirmed: boolean): string {
  if (phase !== readPhase) return 'discard';
  if (!token && !confirmed) {
    if (!recovering || (readMarker && !marker)) return 'hold';
  }
  return taskReadActivityMatches(readPhase, phase, readToken, token, readMarker, marker) ? 'verified' : 'discard';
}

export function taskMissingFromActiveSnapshot(complete: boolean, present: boolean, newerActivity: boolean): boolean {
  return complete && !present && !newerActivity;
}

export class TaskReadDwell {
  private connection: string = '';
  private attempted: boolean = false;
  private lastActivity: Object | null = null;
  private timer: number = -1;

  constructor(privateSchedule: (action: () => void, ms: number) => number = (action, ms) => setTimeout(action, ms),
    privateCancel: (timer: number) => void = (timer) => clearTimeout(timer)) {
    this.schedule = privateSchedule;
    this.cancel = privateCancel;
  }

  private schedule: (action: () => void, ms: number) => number;
  private cancel: (timer: number) => void;

  update(ready: boolean, connection: string, activity: Object | null, acknowledge: () => void): void {
    if (ready && connection !== this.connection) {
      this.reset();
      this.connection = connection;
    }
    if (!ready || (this.attempted && (activity === null || activity === this.lastActivity))) {
      this.stop();
      return;
    }
    if (this.timer !== -1 && activity === this.scheduledActivity) return;
    this.stop();
    this.scheduledActivity = activity;
    this.timer = this.schedule((): void => {
      this.timer = -1;
      this.attempted = true;
      this.lastActivity = activity;
      acknowledge();
    }, 200);
  }

  private scheduledActivity: Object | null = null;

  stop(): void {
    if (this.timer !== -1) this.cancel(this.timer);
    this.timer = -1;
  }

  reset(): void {
    this.stop();
    this.attempted = false;
    this.lastActivity = null;
  }
}
