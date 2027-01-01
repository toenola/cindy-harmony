import { FrameCallback } from '@kit.ArkUI';

class OpeningFrame extends FrameCallback {
  private run: () => void;
  constructor(run: () => void) {
    super();
    this.run = run;
  }
  onFrame(_time: number): void { this.run(); }
}

export class HomeOpening {
  private change: (key: string) => void;
  private serial: number = 0;
  private key: string = '';
  private timer: number = -1;
  constructor(change: (key: string) => void) { this.change = change; }

  private covered: boolean = false;

  cover(): void { this.covered = true; }

  clear(): void {
    this.covered = false;
    this.serial++;
    if (this.timer !== -1) clearTimeout(this.timer);
    this.timer = -1;
    this.key = '';
    this.change('');
  }

  touch(key: string, type: TouchType): void {
    if (type === TouchType.Down) {
      this.clear();
      this.key = key;
      this.change(key);
      const serial = this.serial;
      this.timer = setTimeout((): void => { if (serial === this.serial) this.clear(); }, 2000);
    } else if (this.key === key && (type === TouchType.Cancel || type === TouchType.Move)) this.clear();
  }

  open(context: UIContext, key: string, action: () => void): void {
    this.touch(key, TouchType.Down);
    const serial = this.serial;
    context.postFrameCallback(new OpeningFrame((): void => {
      if (serial !== this.serial) return;
      try {
        action();
      } catch (error) {
        this.clear();
        throw error as Error;
      }
      context.postFrameCallback(new OpeningFrame((): void => { if (!this.covered && serial === this.serial) this.clear(); }));
    }));
  }
}
