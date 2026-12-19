/** Bounded retries belong to one resource; successful siblings are never replayed. */
export class RemoteReadRetries {
  private timers: Map<string, number> = new Map();
  private attempts: Map<string, number> = new Map();

  private delays: number[];

  constructor(delays: number[] = [2000, 4000, 8000]) {
    this.delays = delays;
  }

  protected startTimer(run: () => void, delay: number): number {
    return setTimeout(run, delay);
  }

  protected stopTimer(id: number): void {
    clearTimeout(id);
  }

  schedule(key: string, isCurrent: () => boolean, retry: () => void): void {
    if (this.timers.has(key) || !isCurrent()) return;
    const attempt = this.attempts.get(key) ?? 0;
    if (attempt >= this.delays.length) {
      this.attempts.set(key, this.delays.length + 1);
      return;
    }
    this.attempts.set(key, attempt + 1);
    const timer = this.startTimer(() => {
      this.timers.delete(key);
      if (isCurrent()) retry(); else this.cancel(key);
    }, this.delays[attempt]);
    this.timers.set(key, timer);
  }

  takeExhausted(key: string): boolean {
    if ((this.attempts.get(key) ?? 0) <= this.delays.length) return false;
    this.cancel(key);
    return true;
  }

  cancel(key: string): void {
    const timer = this.timers.get(key);
    if (timer !== undefined) this.stopTimer(timer);
    this.timers.delete(key);
    this.attempts.delete(key);
  }

  clear(): void {
    this.timers.forEach((timer: number) => this.stopTimer(timer));
    this.timers.clear();
    this.attempts.clear();
  }
}
