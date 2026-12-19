import { backgroundTaskManager } from '@kit.BackgroundTasksKit';
import { chatSendActivity } from '../chat/ChatSendActivity';
import { InputQueueStore } from './InputQueueStore';
import { NewSessionCreationStore } from '../tasks/NewSessionCreationStore';

export function backgroundSendBudget(grantMs: number): number {
  return Number.isFinite(grantMs) ? Math.max(0, Math.min(25000, grantMs)) : 0;
}

export class BackgroundSendWindow {
  expiresAt: number = 0;
  private onRelease?: () => void;
  private requestId: number | undefined;
  private timer: number = -1;
  private idleCheck: number = -1;
  private releaseQueue?: () => void;
  private releaseChat?: () => void;
  private releaseCreation?: () => void;

  begin(queue: InputQueueStore, creations: NewSessionCreationStore, onRelease: () => void): void {
    const pending = (): boolean => queue.hasBackgroundSend() || creations.hasBackgroundCreation() || chatSendActivity.pending();
    if (this.requestId !== undefined || !pending()) return;
    try {
      const grant = backgroundTaskManager.requestSuspendDelay('完成待发消息', (): void => this.end());
      this.requestId = grant.requestId;
      const budget = backgroundSendBudget(grant.actualDelayTime);
      this.expiresAt = Date.now() + budget;
      this.onRelease = onRelease;
      this.timer = setTimeout((): void => this.end(), budget);
      const check = (): void => {
        clearTimeout(this.idleCheck);
        this.idleCheck = setTimeout((): void => {
          if (!pending()) this.end();
        }, 0);
      };
      this.releaseChat = chatSendActivity.onIdle(check);
      this.releaseQueue = queue.onChanged(check);
      this.releaseCreation = creations.onChanged(check);
    } catch (_) { this.end(); }
  }

  end(): void {
    if (this.requestId === undefined) return;
    clearTimeout(this.timer);
    clearTimeout(this.idleCheck);
    this.releaseChat?.();
    this.releaseChat = undefined;
    this.releaseQueue?.();
    this.releaseCreation?.();
    this.releaseQueue = undefined;
    this.releaseCreation = undefined;
    try { backgroundTaskManager.cancelSuspendDelay(this.requestId); } catch (_) {}
    this.requestId = undefined;
    this.expiresAt = 0;
    this.onRelease?.();
    this.onRelease = undefined;
  }
}
