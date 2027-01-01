/** Per-export cancellation and cleanup, independent of the HTTP and file APIs. */
export class WorkdirDownloadState {
  private active: boolean = true;
  private interrupt: (() => void) | undefined = undefined;
  private cleanup: (() => void) | undefined = undefined;

  constructor(cleanup: () => void) { this.cleanup = cleanup; }

  get current(): boolean { return this.active; }

  onCancel(interrupt: (() => void) | undefined): void {
    if (!this.active) { interrupt?.(); return; }
    this.interrupt = interrupt;
  }

  cancel(): void {
    if (!this.active) return;
    const interrupt = this.interrupt;
    this.end(interrupt);
  }

  finish(): void { this.end(undefined); }

  private end(interrupt: (() => void) | undefined): void {
    this.active = false;
    this.interrupt = undefined;
    const cleanup = this.cleanup;
    this.cleanup = undefined;
    try { interrupt?.(); } finally { cleanup?.(); }
  }
}

export function workdirDownloadPercent(received: number, total: number): number {
  if (!Number.isFinite(received) || !Number.isFinite(total) || total <= 0) return 0;
  return Math.min(100, Math.max(0, Math.floor(received / total * 100)));
}

export class FileDownloadSlot {
  private static waiting: Array<() => void> = [];
  private static active: boolean = false;

  static async take(): Promise<() => void> {
    if (FileDownloadSlot.active) {
      await new Promise<void>((resolve: () => void): void => { FileDownloadSlot.waiting.push(resolve); });
    }
    FileDownloadSlot.active = true;
    return (): void => {
      const next = FileDownloadSlot.waiting.shift();
      if (next) next();
      else FileDownloadSlot.active = false;
    };
  }
}
