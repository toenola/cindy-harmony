export class MinuteClock {
  private listeners: Set<(now: number) => void> = new Set<(now: number) => void>();
  private timer: number = -1;
  private foreground: boolean = true;
  private now: () => number;
  private schedule: (callback: () => void, delayMs: number) => number;
  private cancel: (timer: number) => void;

  constructor(now: () => number = () => Date.now(),
    schedule: (callback: () => void, delayMs: number) => number =
      (callback: () => void, delayMs: number): number => setTimeout(callback, delayMs),
    cancel: (timer: number) => void = (timer: number): void => clearTimeout(timer)) {
    this.now = now;
    this.schedule = schedule;
    this.cancel = cancel;
  }

  subscribe(listener: (now: number) => void): () => void {
    this.listeners.add(listener);
    listener(this.now());
    if (this.listeners.size === 1) this.scheduleNext();
    return (): void => {
      if (this.listeners.delete(listener) && this.listeners.size === 0) this.stop();
    };
  }

  setForeground(foreground: boolean): void {
    this.foreground = foreground;
    if (foreground) this.publish();
    this.scheduleNext();
  }

  private publish(): void {
    const now = this.now();
    this.listeners.forEach((listener: (now: number) => void): void => listener(now));
  }

  private scheduleNext(): void {
    this.stop();
    if (!this.foreground || this.listeners.size === 0) return;
    this.timer = this.schedule((): void => {
      this.timer = -1;
      this.publish();
      this.scheduleNext();
    }, 60_000 - this.now() % 60_000);
  }

  private stop(): void {
    if (this.timer < 0) return;
    this.cancel(this.timer);
    this.timer = -1;
  }
}
