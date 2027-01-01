export class AuthorizationWindow {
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
      clearTimeout(this.timer);
      this.finish = undefined;
      this.deadline = 0;
      if (this.sendDeadline <= Date.now()) this.release();
    };
    this.finish = finish;
    return finish;
  }

  foreground(): void {
    clearTimeout(this.timer);
    this.deadline = 0;
    this.sendDeadline = 0;
  }

  background(sendDeadline: number): number {
    this.sendDeadline = sendDeadline;
    if (this.finish && !this.deadline) {
      const now = Date.now();
      this.deadline = Math.min(this.expires, now + 25000);
      this.timer = setTimeout(this.finish, this.deadline - now);
    }
    return Math.max(sendDeadline, this.deadline);
  }

  sendFinished(): void {
    this.sendDeadline = 0;
    if (!this.deadline) this.release();
  }
}
