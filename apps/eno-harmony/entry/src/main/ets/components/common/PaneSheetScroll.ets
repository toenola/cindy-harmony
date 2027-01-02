export class PaneSheetScrollConnection {
  private active?: Scroller;
  private viewport: number = 0;
  private lastDragOffset: number = 0;
  private blockFling: boolean = false;
  private panePan: boolean = false;
  private independentPreview: boolean = false;
  private contentExtent?: number;
  private readonly onMeasure: (content: number, viewport: number, independentPreview: boolean, chrome?: number) => void;
  private readonly onDrag: (offset: number, position: number) => number;
  private readonly onRelease: (velocity: number) => boolean;
  private readonly onCancel: () => void;

  constructor(onMeasure: (content: number, viewport: number, independentPreview: boolean, chrome?: number) => void, onDrag: (offset: number, position: number) => number,
    onRelease: (velocity: number) => boolean, onCancel: () => void) {
    this.onMeasure = onMeasure;
    this.onDrag = onDrag;
    this.onRelease = onRelease;
    this.onCancel = onCancel;
  }

  attach(scroller: Scroller): void {
    this.active = scroller;
  }

  detach(scroller: Scroller): void {
    if (this.active !== scroller) return;
    this.active = undefined;
    this.viewport = 0;
    this.lastDragOffset = 0;
    this.blockFling = false;
    this.onCancel();
  }

  resized(scroller: Scroller, height: number): void {
    this.active = scroller;
    this.viewport = height;
    this.measure();
  }

  setIndependentPreview(open: boolean): void {
    if (this.independentPreview === open) return;
    this.independentPreview = open;
    if (open) this.onMeasure(0, 0, true);
  }

  setContentExtent(extent: number): void {
    this.contentExtent = extent;
    this.measure();
  }

  measureStaticContent(extent: number): void {
    this.onMeasure(extent, 0, false, 0);
  }

  measure(): void {
    if (this.independentPreview) return;
    if (this.contentExtent !== undefined) {
      this.measureStaticContent(this.contentExtent);
    } else if (this.viewport > 0 && this.active !== undefined) {
      this.onMeasure(this.active.contentSize().height, this.viewport, false);
    }
  }

  matchesTarget(target: EventTargetInfo): boolean {
    return this.active?.getFrameNode()?.getUniqueId() === target.getUniqueId();
  }

  isAtEnd(): boolean {
    return this.active?.isAtEnd() ?? false;
  }

  setPanePan(active: boolean): void {
    this.panePan = active;
    if (active) this.blockFling = false;
  }

  offset(): number {
    return this.active?.offset()?.yOffset ?? 0;
  }

  scrollBy(offset: number): void {
    if (offset !== 0) this.active?.scrollBy(0, offset);
  }

  drag(scroller: Scroller, offset: number, source: ScrollSource): number {
    if (scroller !== this.active) return offset;
    if (this.panePan && (source === ScrollSource.DRAG || source === ScrollSource.FLING)) return 0;
    if (source === ScrollSource.FLING && this.blockFling) return 0;
    if (source !== ScrollSource.DRAG) return offset;
    this.blockFling = false;
    this.measure();
    if (offset !== 0) this.lastDragOffset = offset;
    return this.onDrag(offset, this.offset());
  }

  release(scroller: Scroller, velocity: number): void {
    if (scroller !== this.active || this.panePan) return;
    const touchVelocity = -Math.sign(this.lastDragOffset) * Math.abs(velocity);
    this.lastDragOffset = 0;
    const belowMaximum = this.onRelease(touchVelocity);
    this.blockFling = touchVelocity < 0 && belowMaximum;
  }

  cancel(scroller: Scroller): void {
    if (scroller !== this.active) return;
    this.lastDragOffset = 0;
    this.blockFling = false;
    this.onCancel();
  }
}

class PaneScrollModifier implements AttributeModifier<ScrollAttribute> {
  private readonly connection: PaneSheetScrollConnection | undefined;
  private readonly scroller: Scroller;

  constructor(connection: PaneSheetScrollConnection | undefined, scroller: Scroller) {
    this.connection = connection;
    this.scroller = scroller;
  }

  applyNormalAttribute(scroll: ScrollAttribute): void {
    const connection = this.connection;
    if (connection === undefined) return;
    scroll.edgeEffect(EdgeEffect.None, { alwaysEnabled: true });
    scroll.onAppear(() => connection.attach(this.scroller));
    scroll.onDisAppear(() => connection.detach(this.scroller));
    scroll.onSizeChange((_old: SizeOptions, size: SizeOptions) => connection.resized(this.scroller, Number(size.height)));
    scroll.onWillScroll((x: number, y: number, _state: ScrollState, source: ScrollSource): OffsetResult => {
      return { xOffset: x, yOffset: connection.drag(this.scroller, y, source) };
    });
    scroll.onWillStopDragging((velocity: number) => connection.release(this.scroller, velocity));
    scroll.onScrollStop(() => connection.cancel(this.scroller));
  }
}

class PaneListModifier<T extends ScrollableCommonMethod<T>> implements AttributeModifier<T> {
  private readonly connection: PaneSheetScrollConnection | undefined;
  private readonly scroller: Scroller;

  constructor(connection: PaneSheetScrollConnection | undefined, scroller: Scroller) {
    this.connection = connection;
    this.scroller = scroller;
  }

  applyNormalAttribute(list: T): void {
    const connection = this.connection;
    if (connection === undefined) return;
    list.edgeEffect(EdgeEffect.None, { alwaysEnabled: true });
    list.onAppear(() => connection.attach(this.scroller));
    list.onDisAppear(() => connection.detach(this.scroller));
    list.onSizeChange((_old: SizeOptions, size: SizeOptions) => connection.resized(this.scroller, Number(size.height)));
    list.onWillScroll((offset: number, _state: ScrollState, source: ScrollSource): ScrollResult => {
      return { offsetRemain: connection.drag(this.scroller, offset, source) };
    });
    list.onWillStopDragging((velocity: number) => connection.release(this.scroller, velocity));
    list.onScrollStop(() => connection.cancel(this.scroller));
  }
}

export function paneSheetScroll(connection: PaneSheetScrollConnection | undefined, scroller: Scroller):
  AttributeModifier<ScrollAttribute> {
  return new PaneScrollModifier(connection, scroller);
}

export function paneSheetList<T extends ScrollableCommonMethod<T>>(connection: PaneSheetScrollConnection | undefined, scroller: Scroller):
  AttributeModifier<T> {
  return new PaneListModifier<T>(connection, scroller);
}
