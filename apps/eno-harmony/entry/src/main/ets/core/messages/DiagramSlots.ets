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

  update(active: boolean, closed: boolean, visible: boolean, distance: number): void {
    this.distance = distance;
    this.visible = active && closed && visible;
    if (!active || !closed) this.dispose();
    else this.slots.change(this);
  }

  mount(value: boolean): void {
    if (this.mounted === value) return;
    this.mounted = value;
    this.render(value);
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

  change(row: DiagramSlot): void {
    if (!row.visible && !this.rows.has(row)) return;
    this.rows.add(row);
    this.schedule();
  }

  remove(row: DiagramSlot): void {
    if (this.rows.delete(row)) this.schedule();
  }

  private schedule(): void {
    clearTimeout(this.timer);
    if (!this.rows.size) return;
    this.timer = setTimeout((): void => {
      this.timer = -1;
      const visible = Array.from(this.rows).filter((row: DiagramSlot): boolean => row.visible);
      const chosen = visible.sort((a: DiagramSlot, b: DiagramSlot): number => a.distance - b.distance).slice(0, 3);
      this.rows.forEach((row: DiagramSlot): void => {
        if (!chosen.includes(row)) row.mount(false);
        if (!row.visible) this.rows.delete(row);
      });
      chosen.forEach((row: DiagramSlot): void => row.mount(true));
    }, this.delay);
  }
}
