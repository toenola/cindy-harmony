const HOLD_MS: number = 500;
const VERTICAL_SLOP: number = 8;
const HORIZONTAL_START: number = 16;
const PAGE_DISTANCE: number = 56;
const PAGE_VELOCITY: number = 500;

export class PreviewSwipe {
  private finger: number = -1;
  private x: number = 0;
  private y: number = 0;
  private time: number = 0;
  private horizontal: boolean = false;
  private yielded: boolean = false;

  yieldTouch(event: TouchEvent): void {
    if (event.type === TouchType.Down) this.yielded = true;
  }

  cancel(): void { this.finger = -1; }

  track(event: TouchEvent): number {
    const point = event.changedTouches[0];
    if (event.type === TouchType.Down) {
      const yielded = this.yielded;
      this.yielded = false;
      this.cancel();
      if (yielded || event.touches.length !== 1) return 0;
      this.finger = point.id;
      this.x = point.windowX;
      this.y = point.windowY;
      this.time = event.timestamp;
      this.horizontal = false;
      return 0;
    }
    if (event.type === TouchType.Cancel) this.cancel();
    if (this.finger < 0 || point.id !== this.finger) return 0;
    const dx = point.windowX - this.x;
    const dy = point.windowY - this.y;
    const elapsed = (event.timestamp - this.time) / 1000000;
    if (!this.horizontal) {
      if (Math.abs(dy) > VERTICAL_SLOP || elapsed > HOLD_MS) {
        this.cancel();
        return 0;
      }
      this.horizontal = Math.abs(dx) > HORIZONTAL_START;
    }
    if (event.type !== TouchType.Up) return 0;
    this.cancel();
    const velocity = Math.abs(dx) * 1000 / Math.max(1, elapsed);
    if (!this.horizontal || Math.abs(dy) > Math.abs(dx) / 2 ||
      (Math.abs(dx) < PAGE_DISTANCE && velocity < PAGE_VELOCITY)) return 0;
    return dx < 0 ? 1 : -1;
  }
}
