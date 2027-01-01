import { backgroundTaskManager } from '@kit.BackgroundTasksKit';
import { backgroundSendBudget } from '../messages/BackgroundSendWindow';

export class AuthorizationWindow {
  private requestId?: number;
  deadline: number = 0;
  private expires: number = 0;
  private timer: number = -1;
  private sendDeadline: number = 0;
  private release: () => void;
  private finish?: () => void;

  constructor(release: () => void) { this.release = release; }

  begin(expires: number): () => void {
    this.finish?.();
    this.expires = expires;
    const finish = (): void => {
      if (this.finish !== finish) return;
      this.cancelGrant();
      this.finish = undefined;
      this.deadline = 0;
      if (this.sendDeadline <= Date.now()) this.release();
    };
    this.finish = finish;
    return finish;
  }

  private cancelGrant(): void {
    clearTimeout(this.timer);
    if (this.requestId === undefined) return;
    const id = this.requestId;
    this.requestId = undefined;
    try { backgroundTaskManager.cancelSuspendDelay(id); } catch (_) {}
  }

  foreground(): void {
    this.cancelGrant();
    this.deadline = 0;
    this.sendDeadline = 0;
  }

  background(sendDeadline: number): number {
    this.sendDeadline = sendDeadline;
    if (this.finish && !this.deadline) {
      const now = Date.now();
      if (this.expires <= now) return sendDeadline;
      try {
        const grant = backgroundTaskManager.requestSuspendDelay('等待插件授权', this.finish);
        this.requestId = grant.requestId;
        this.deadline = Math.min(this.expires, now + backgroundSendBudget(grant.actualDelayTime));
        this.timer = setTimeout(this.finish, this.deadline - now);
      } catch (_) { this.finish(); }
    }
    return Math.max(sendDeadline, this.deadline);
  }

  sendFinished(): void {
    this.sendDeadline = 0;
    if (!this.deadline) this.release();
  }
}
