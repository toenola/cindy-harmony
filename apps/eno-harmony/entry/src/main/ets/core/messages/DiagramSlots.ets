export class DiagramSlot {
  distance: number = 0;
  visible: boolean = false;
  private mounted: boolean = false;
  private slots: DiagramSlots;
  private render: (active: boolean) => void;

  constructor(slots: DiagramSlots, render: (active: boolean) => void) {
    this.slots = slots;
    this.render = render;
  }

  update(active: boolean, visible: boolean, distance: number): void {
    if (!active) {
      this.dispose();
      return;
    }
    const changed = this.visible !== visible;
    this.distance = distance;
    this.visible = visible;
    this.slots.change(this, changed);
  }

  mount(value: boolean): boolean {
    if (this.mounted === value) return false;
    this.mounted = value;
    this.render(value);
    return true;
  }

  dispose(): void {
    this.visible = false;
    this.slots.remove(this);
    this.mount(false);
  }
}

export class DiagramSlots {
  private delay: number;
  private timer: number = -1;
  private rows: Set<DiagramSlot> = new Set();

  constructor(delay: number) { this.delay = delay; }

  add(render: (active: boolean) => void): DiagramSlot {
    return new DiagramSlot(this, render);
  }

  change(row: DiagramSlot, visibilityChanged: boolean): void {
    if (!row.visible && !this.rows.has(row)) return;
    this.rows.add(row);
    this.schedule(visibilityChanged);
  }

  remove(row: DiagramSlot): void {
    if (this.rows.delete(row)) this.schedule(true);
  }

  private schedule(reset: boolean): void {
    if (!reset && this.timer !== -1) return;
    clearTimeout(this.timer);
    this.timer = -1;
    if (!this.rows.size) return;
    this.timer = setTimeout((): void => {
      this.timer = -1;
      const visible = Array.from(this.rows).filter((row: DiagramSlot): boolean => row.visible);
      const chosen = visible.sort((a: DiagramSlot, b: DiagramSlot): number => a.distance - b.distance).slice(0, 3);
      let released = false;
      this.rows.forEach((row: DiagramSlot): void => {
        if (!chosen.includes(row) && row.mount(false)) released = true;
        if (!row.visible) this.rows.delete(row);
      });
      if (released) this.schedule(false);
      else chosen.forEach((row: DiagramSlot): void => { row.mount(true); });
    }, this.delay);
  }
}
